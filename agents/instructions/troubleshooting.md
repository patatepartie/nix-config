# Troubleshooting

Recurring issues and how to resolve them. Apply only when the symptoms match exactly — do not generalize to similar-looking errors.

## Homebrew cask install fails: "existing App is different"

**Symptom.** `just switch` aborts with output like:

```
==> Adopting existing App at '/Applications/<App>.app'
Error: It seems the existing App is different from the one being installed.
Installing <cask> has failed!
`brew bundle` failed! 1 Brewfile dependency failed to install
```

**Cause.** An unmanaged copy of the `.app` already exists in `/Applications` (typically a manual install, or a leftover from a cask that was renamed/removed). Homebrew refuses to overwrite an app whose binary doesn't match the one in the cask, and rolls back the install.

**Resolution.** Remove the conflicting `.app(s)` and re-run `just switch`:

```sh
sudo rm -rf /Applications/<App>.app
just switch
```

Some casks bundle multiple apps under one cask name. If the failing cask is known to ship more than one app (e.g. `p4v` ships `p4v.app`, `p4merge.app`, `p4admin.app`), remove all of them.

**Before doing this:** confirm the `.app` is actually unmanaged. The exact `.app` named in the error is the one to remove — do not extend the cleanup to other apps unless they are explicitly listed as bundled by the same cask.

## Homebrew cask upgrade fails: "uninstall script does not exist"

**Symptom.** `just switch` prints an error mid-upgrade but reports success anyway, and the cask ends up not installed:

```
Upgrading <cask>
Upgrading <cask> has failed!
Error: <cask>: uninstall script /Library/Application Support/<vendor>/scripts/uninstall/remove_files.sh does not exist.
==> Purging files for version X.Y.Z of Cask <cask>
==> Upgraded 1 outdated package
<cask> A.B.C -> X.Y.Z
`brew bundle` complete!
```

Despite the "Upgraded" line, `brew info --cask <cask>` shows the old version `(does not exist)` and the app is not actually present.

**Cause.** The cask's uninstall step tries to run a script shipped by the old version's pkg (e.g. a driver kit uninstaller). If a previous failed upgrade or the app's own auto-updater already removed that script, Homebrew can't cleanly uninstall the old version, so the new pkg never installs. Homebrew's receipt DB still records the old version, causing subsequent `just switch` runs to attempt an upgrade (rather than a fresh install) and hit the same error in a loop.

**Resolution.** Remove the cask from `casks.nix`, apply to uninstall it, then restore it to reinstall fresh:

1. Comment out the cask in `hosts/<host>/modules/apps/casks.nix`
2. `just switch` — nix-homebrew's `brew bundle --cleanup` uninstalls it, skipping the missing scripts with warnings
3. Restore the cask in `casks.nix`
4. `just switch` — installs the new version cleanly

The app's user config (e.g. `~/.config/karabiner/`) is not touched by this process. After reinstall, macOS may prompt to re-approve a system extension if the app uses one.

## Auto-update fails a cask upgrade: "a terminal is required to read the password"

**Symptom.** The unattended rebuild on a MacBook fails at `brew bundle`, and the log ends in `Failed: darwin-rebuild switch failed`:

```
Upgrading google-drive has failed!
`brew bundle` failed! 1 Brewfile dependency failed to install
==> Uninstalling packages with `sudo` (which may request your password)...
sudo: a terminal is required to read the password; either use the -S option to read from standard input or configure an askpass helper
Error: google-drive: Failure while executing; `/usr/bin/sudo -u root -E -- /usr/bin/xargs -0 -- /bin/rm --` exited with 1.
```

Seen with `google-drive` on the 2018 MBP (2026-10-03, 2026-10-21) and on both MacBooks (2026-11-12), and with `karabiner-elements` on the 2023 MBP (2026-11-28, 2026-11-29), where the `sudo` call is the cask's `remove_files.sh` uninstall script. Any cask whose uninstall step removes pkg-installed files behaves the same.

**Cause.** brew runs as the user, and the cask's uninstall step calls `sudo` to remove root-owned files from the old version's pkg. The auto-update has no terminal to answer the password prompt, so the upgrade aborts and the rest of activation (home-manager included) is skipped. The cask stays at the old version, so the failure repeats on every run until someone runs it interactively. Nothing in the config is wrong.

**Resolution.** Run `just switch` in a terminal on the affected machine. It needs sudo, so on the other MacBook it is the user's to run.

**Dead end.** A sudoers `NOPASSWD` rule for the command brew runs (`xargs -0 -- /bin/rm --`) would let anything running as the user delete any file as root. Don't add it.

**Same failure from a Mac App Store app.** An app declared in `homebrew.masApps` fails the same way when the App Store has a new version of it, because `mas` runs the package installer through `sudo`:

```
Installing GarageBand
sudo: a terminal is required to read the password; either use the -S option to read from standard input or configure an askpass helper
Installing GarageBand has failed!
```

The app is **not** missing. `brew bundle` labels every `mas` action "Installing", upgrades included, so the log reads like a reinstall. Seen with GarageBand on the 2018 MBP (2026-04-24, 2026-11-20 and 2026-11-21), once per GarageBand release. `/var/log/install.log` on the host shows when the update finally went in. The resolution is the same interactive `just switch`.

To make it rarer, the 2018 MBP turns on the App Store's own automatic app updates (`CustomSystemPreferences` in `hosts/2018-macbook-pro/modules/system.nix`), which install as root without a prompt. That only narrows the window: a release the App Store has not installed yet when the rebuild runs still fails it.

## "Update available! Run: brew upgrade claude-code" banner persists

**Symptom.** Every claude-code shell session prints `Update available! Run: brew upgrade claude-code`, even sessions that were just started, even after `just switch` ran.

**Cause.** The banner is emitted by the claude-code binary itself, not by Homebrew. On startup, claude-code's `PackageManagerAutoUpdater` queries `https://formulae.brew.sh/api/cask/claude-code.json` (Homebrew's metadata API; typically updated shortly after a cask commits to upstream `Homebrew/homebrew-cask` master) and compares the result to the running version. If the API reports a newer version, claude-code prints the banner.

`brew bundle` — the Homebrew-side install path that nix-homebrew drives during `just switch` — is bound to the `homebrew-cask` rev locked in `flake.lock`. Until that rev advances past the new cask version, `brew bundle` won't install the upgrade. So the gap is:

- `formulae.brew.sh` — minutes behind upstream `homebrew-cask` master.
- `flake.lock`'s `homebrew-cask` rev — at most as fresh as the most recent "Upgrade flake" commit, pushed daily by the home-server. See `agents/instructions/working-in-this-repo.md` → "How auto-updates work" for the full pipeline.

Result: when upstream `homebrew-cask` ships a new `claude-code` cask version, the banner appears in every claude-code session until the home-server's daily update commits a new `flake.lock`, you pull that commit, and `just switch` (or the per-host auto-update daemon) installs the cask.

**The cask follows the stable channel, which lags the releases.** The `claude-code` cask's livecheck reads `https://downloads.claude.ai/claude-code-releases/stable`; `claude-code@latest` reads `…/latest`, which gets every release first. A release that is only on `latest`, such as one adding a new model, shows no banner until it reaches stable, since `formulae.brew.sh` advertises the stable version. A new model can still be used before then by its full ID: `claude --model <model-id>` worked on a binary older than the model's release; only the default and the picker wait for it. Staying on stable is a choice, not a constraint: `claude-code@latest` carries real versions too.

**Resolution.**

- *Just this machine, right now*: `just upgrade` (= `nix flake update && just switch`). Updates `flake.lock` locally and rebuilds. Note: this does NOT push, so other hosts are still on the old `flake.lock` until you commit and push.
- *Roll out to every host*: `just upgrade`, then `git add flake.lock && git commit -m "Upgrade flake" && git push`. Each host's auto-update daemon picks the new commit up at its next scheduled run; to skip the wait, run `just switch` on each host manually.
- *Diagnose the gap first*: `agents/scripts/cask-version-gap.sh claude-code` (from the repo root) prints the locked, upstream (`formulae.brew.sh`), and installed versions side by side. If you also want to know whether `flake.lock`'s `homebrew-cask` rev is behind upstream `homebrew-cask` master in general: `agents/scripts/flake-input-freshness.sh homebrew-cask`. Compare before "fixing" — sometimes the gap is already closed and the banner is just from a long-running session that hasn't been restarted.

## Third-party tap package frozen at an old version

**Symptom.** A package from a non-`homebrew/*` tap stays pinned at an old version indefinitely. `brew info <tap>/<pkg>` and `brew list --versions` both report the stale version, while `flake.lock` is at the tap's tip commit and the nightly Action is committing normally. Nothing errors — `just switch` reports success every time.

Observed with `gascity` stuck at 1.1.0 for ~3 months while the tap had shipped 1.4.0; `circleci` was silently affected too.

**Cause.** A mismatch between the `nix-homebrew.taps` attribute key and Homebrew's on-disk tap naming convention.

nix-homebrew uses the attribute key **verbatim** as a path — it splits on `/` only to get the namespace, then copies the tap to that exact path (`setupTaps` in nix-homebrew's `modules/default.nix`). There is no normalization of the second segment. But brew resolves a tap to `Library/Taps/<owner>/homebrew-<name>`. So a key written as:

```nix
"gastownhall/gascity" = homebrew-gascity;      # WRONG
```

creates `Library/Taps/gastownhall/gascity`, which **brew never reads**. Brew instead falls back to `Library/Taps/gastownhall/homebrew-gascity` — typically a hand-made `brew tap` clone predating the nix declaration, which nothing updates.

The two directories sit side by side, so the failure is invisible: the nix-managed copy refreshes on every `just switch` at a path nothing consults, while brew serves formulae from the frozen clone.

**Diagnosis.** List the tap's namespace directory:

```sh
ls -la /opt/homebrew/Library/Taps/<owner>/
```

Two entries (`<name>` and `homebrew-<name>`) confirms it. The mtimes are the tell: the correctly-named tap carries the timestamp of the last `just switch`, the vestigial one is stuck in the past. Compare against `homebrew/` in the same tree, which is always correct.

**Resolution.** Use the full repo name — including the `homebrew-` prefix — as the `taps` key in `hosts/<host>/default.nix`:

```nix
"gastownhall/homebrew-gascity" = homebrew-gascity;
```

Then `just switch` and verify with `brew list --versions <pkg>`.

**Do not apply the same prefix to `trust.taps`.** The two options are asymmetric on purpose. `taps` keys are filesystem paths and need the prefix; `trust.taps` entries are passed unmodified to `brew trust --tap`, which expects brew's short `owner/name` form. Leave `trust.taps = [ "gastownhall/gascity" ... ]` alone.

Once the key is fixed, the vestigial directory is orphaned and safe to remove (`sudo rm -rf`, since nix-homebrew created it root-owned). Removing it is optional tidying, not part of the fix.

**When adding any new third-party tap**, write the key as `<owner>/homebrew-<name>` from the start. Only the `homebrew/*` taps look "unprefixed", and that is because their repos are genuinely named `homebrew-core` / `homebrew-cask` — those keys already carry the prefix.

## `Untapping … Permission denied` after removing a tap

**Symptom.** After a tap is dropped from `nix-homebrew.taps`, every `just switch` prints, after `brew bundle`:

```
Untapping hashicorp/tap...
Error: Permission denied @ apply2files - /opt/homebrew/Library/Taps/hashicorp/homebrew-tap/NOTICES.txt
```

The switch still succeeds, and `brew tap` keeps listing the tap. Formulae from the tap are uninstalled normally.

**Cause.** nix-homebrew copies declared taps into `/opt/homebrew/Library/Taps/` during `sudo darwin-rebuild`, so their files are root-owned and read-only. When the tap is no longer declared, nix-homebrew leaves the directory in place, and `cleanup = "uninstall"` tries to untap it as the user, which cannot delete root-owned files. It retries on every activation, the unattended auto-update included.

**Resolution.** The user runs, for the tap's owner directory:

```sh
sudo rm -rf /opt/homebrew/Library/Taps/<owner>
```

Remove only the dropped tap's directory, and only after the switch that removed it from the config. Verify with `brew tap`. Observed on 2026-10-16 with `hashicorp/homebrew-tap`.

## `just switch` fails: formula "unreadable" / unknown DSL keyword or method

**Symptom.** `just switch` fails during `brew bundle`, with a formula reported as unreadable:

```
Warning: 'openssl@3' formula is unreadable: homebrew/core/openssl@3: unknown keyword: :overwrite
Upgrading awscli has failed!
`brew bundle` failed! 2 Brewfile dependencies failed to install
error: recipe `switch` failed on line 11 with exit code 1
```

Other forms of the same failure: `undefined local variable or method 'configure_clang_system'`, or any `unknown keyword:` / `undefined ... method` naming an InstallSteps DSL feature. The named formula is often a low-level dependency (`openssl@3`), so the packages that visibly fail are unrelated ones that depend on it.

**Cause.** Homebrew is migrating `homebrew-core` formulae to the declarative InstallSteps DSL and keeps adding methods and keywords to it. The nightly `nix flake update` Action advances `homebrew-core`/`homebrew-cask`, but **cannot** advance `brew` itself — `brew-src` is a hardcoded tag in `flake.nix` (see "Watch for pinned inputs" in `working-in-this-repo.md`). When a tap commit uses a DSL feature the pinned brew lacks, the formula fails to parse.

There is no version contract to catch this: `homebrew-core` declares no minimum brew version, so the only symptom is a parse failure. (`compatibility_version` exists in brew but concerns dependency-upgrade minimisation, not DSL gating — it is not relevant here.)

**Check `flake.nix` for a `brew-src` override first; its comment says what it works around and when to drop it.** Without one, brew follows `nix-homebrew`'s own `brew-src`, which matches the `bin/brew` wrapper it generates. An override that is not dropped once `nix-homebrew` catches up ends up pinning brew *behind* the wrapper, which is what breaks activation outright — see "`key not found: \"HOMEBREW_ORIGINAL_BREW_FILE\"`" below.

So reach for an override only if a formula genuinely fails to parse under the brew `nix-homebrew` ships, and then only forward, never back. The first thing to check is whether `nix-homebrew` has already moved:

```sh
agents/scripts/flake-input-freshness.sh nix-homebrew
curl -s https://raw.githubusercontent.com/zhaofengli/nix-homebrew/main/flake.nix | grep -A3 brew-src
```

If its `brew-src` is newer than what `flake.lock` holds, a plain `nix flake update` is the whole fix.

**Resolution, when an override really is needed.** Pin forward to the brew version that adds the missing feature.

1. Identify the failing keyword/method from the error (e.g. `:overwrite`).
2. Find the newest brew tag: `curl -s https://api.github.com/repos/Homebrew/brew/releases/latest | grep tag_name`
3. **Verify before bumping** that the candidate version actually adds the feature — do not assume newest is sufficient:
   ```sh
   curl -s https://raw.githubusercontent.com/Homebrew/brew/<TAG>/Library/Homebrew/install_steps.rb | grep -n -A6 "def <method>"
   ```
   For the `openssl@3` case: `def symlink` gained an `overwrite:` parameter in 6.0.15.

   Most InstallSteps DSL features live in `install_steps.rb`, but do not assume it. If that grep finds nothing, search the whole tree rather than concluding the version is wrong — the method may live elsewhere or be inherited:
   ```sh
   grep -rn "def <method>\|<keyword>:" $(readlink /opt/homebrew/Library/Homebrew)/
   ```
   That greps the *currently installed* brew. To check a candidate tag before bumping, clone shallowly to a temp dir and grep that, or browse the tag on GitHub. Only conclude the feature is absent after searching the whole `Library/Homebrew/` tree.
4. Add `nix-homebrew.inputs.brew-src.url` to `flake.nix` with that tag, and a comment recording the keyword it supplies and that the exit condition is `nix-homebrew` shipping a brew at least that new. Never point it at a tag older than `nix-homebrew`'s own.
5. Re-lock **only** that input, so the nightly Action's other updates are not swept in:
   ```sh
   nix flake lock --update-input nix-homebrew/brew-src
   ```
   Confirm it stayed scoped: `git diff flake.lock` should touch only the `brew-src` node. If other inputs moved, you ran a full `nix flake update` by mistake — revert and redo.
6. `just switch`, then confirm the previously-failing formula reads: `brew info --formula <name>`. Also check that the packages which failed actually upgraded — `brew bundle` reports success even when a formula was merely skipped.

If `just switch` still fails naming a *different* keyword or formula, repeat from step 1; each missing DSL feature may have landed in a different brew release.

If the newest brew tag does **not** yet contain the needed method, brew has not shipped it — wait for the next brew release rather than pinning the taps backwards.

**Trap: the store path name lies about the version.** `nix-homebrew`'s `flake.nix` derives the derivation name from its *own* `flake.lock` (`brewVersion = flakeLock.nodes.brew-src.original.ref`) while using the overridden `brew-src` contents. So an overridden brew still appears at a path like `/nix/store/...-brew-6.0.13-patched`, regardless of the tag actually in use. Never use that path name as evidence of the running version — check the contents instead:

```sh
grep -n -A3 "def symlink" $(readlink /opt/homebrew/Library/Homebrew)/install_steps.rb
```

**Unrelated noise.** `continuation.bundle: warning: callcc is obsolete; use Fiber instead` appears throughout this output. It comes from loading a Ruby 4.0 extension inside the nix-built brew; nothing calls `callcc`. It is harmless and is not a symptom of this or any other failure.

## Auto-update reports success but part of the config was never applied (macOS)

**Symptom.** The daily auto-update appears to have run, but changes are missing — most visibly, a later manual `just switch` upgrades Homebrew packages that "should" already have been updated. `sudo launchctl list | grep nix-auto-update` shows last exit status **0**, and no Telegram alert was sent. The tell is in the log:

```sh
tail -3 /var/log/nix-auto-update.log
```

A complete run ends with `Update complete`. A truncated run's last line is:

```
reloading service org.nixos.nix-auto-update
```

**Cause.** nix-darwin's activation reloads any launchd service whose plist changed, via `launchctl unload` then `load -w` (`nix-darwin/modules/system/launchd.nix:18-32`). `org.nixos.nix-auto-update` is itself such a service, and the running update script *is* that job's process — so activation kills the script that started it. The Nix generation lands (the system switch completes first), but everything after the kill is skipped: the Homebrew phase and home-manager activation.

Two signals mislead here, and both are expected:
- **Exit status 0** is meaningless: `launchctl load`/`unload` always return 0 except on usage errors, so launchd records the kill as a normal stop.
- **No notification.** The script is killed by a signal; its `trap ... ERR` does not fire on signal delivery (and SIGKILL cannot be trapped at all), so no `notify_failure` runs. Silence is not evidence of success.

This is intermittent — it only fires when the plist changes, which happens whenever `autoUpdateScript`'s derivation closure changes, not only when `auto-update.nix` is edited. Observed roughly monthly.

**Resolution.** **Fixed and verified on both MacBooks (2026-08-15).** The launchd job is now a thin launcher that detaches the real work (fork → `setsid` → `exec`, with a pipe handshake so the parent cannot exit before the child detaches) and exits immediately, so `unload` has nothing to kill. A marker file at `/var/lib/nix-auto-update/run-in-progress` records the run id, and the *next* run reports a previous run that died without notifying.

If you see this symptom again, first check the plist actually points at the current launcher (`plutil -p /Library/LaunchDaemons/org.nixos.nix-auto-update.plist`) — on the 2018 the fix had been committed but never applied, so the host was still running the old script. The diagnosis, the rejected `AbandonProcessGroup` approach (it governs orphaned children, not the job's own process — do not re-propose it), and both verification records are in `agents/docs/mbp-auto-update-self-kill.md`.

## Auto-update fails after `No process to signal.` (macOS)

**Symptom.** Telegram reports `darwin-rebuild switch failed`, and the run's output in `/var/log/nix-auto-update.log` ends with:

```
reloading nix-daemon...
No process to signal.
```

A manual `just switch` of the same commit, run around the same time, succeeds. It may print `error (ignored): SQLite database '/private/var/root/.cache/nix/eval-cache-v6/<hash>.sqlite' is busy`.

**Cause.** Two rebuilds ran at once: the unattended run and a manual `just switch`. When the update changes the nix-daemon's launchd plist (a Nix version bump does), the activation that gets there first unloads and reloads the daemon. If the other activation reaches nix-darwin's `launchctl kill HUP system/org.nixos.nix-daemon` (`modules/nix/default.nix`) inside that window, `launchctl` finds no process, exits 3, and `set -e` aborts that activation. The two runs share root's eval cache, hence the "busy" message, which is harmless.

The overlap happens when a run is frozen by sleep and resumes as the user opens the laptop and runs `just switch`. The runner holds `caffeinate -is` for this reason, so on AC power a run started in a maintenance wake now finishes before the lid opens.

**Resolution.** Nothing to repair: the manual switch applied the update. To confirm the overlap, look at launchd's log around the failure on the affected host; a `removing service: org.nixos.nix-daemon` initiated by `sudo` ← `just` ← the terminal is the manual switch:

```sh
/usr/bin/log show --start "<time>" --end "<time>" --predicate 'eventMessage CONTAINS "org.nixos.nix-daemon"' --style compact
```

A single system generation for that day does not rule out a manual switch: a second rebuild of the same commit produces the same system and adds no generation.

**Seen** on the 2018 MacBook on 2026-10-16, before the runner held a sleep assertion.

## Auto-update fails: "Truncated tar archive" after a download warning (macOS)

**Symptom.** Telegram reports an unknown warning and `darwin-rebuild switch failed`. The run's output in `/var/log/nix-auto-update.log` has a download retry, then an evaluation error while unpacking a Homebrew tap:

```
warning: unable to download 'https://cache.nixos.org/nar/<hash>.nar.zst': HTTP error 200 (curl error: Failure when receiving data from the peer); retrying from offset <n> …
…
error: cannot read file from tarball: Truncated tar archive detected while reading data
```

**Cause.** A flaky network during the fetch; nothing in the config. The cause of the slowness is unknown.

**Resolution.** Re-run `just switch`; the same commit applies cleanly. Do not accept the warning in `hosts/shared/accepted-warnings.txt`: it tends to come with a real failure.

**Seen** on MBP2023 on 2026-11-08: the run started at 07:39 and failed an hour later, so a download stalled for most of the run. If this recurs, the stall is the thing to investigate, and a single retry of the switch on a network error is the candidate fix.

## Rescheduling a home-server update timer fires it during the switch

**Symptom.** A switch that changes the `OnCalendar` of `nix-flake-update.timer` (`hosts/home-server/flake-update.nix`) also starts `nix-flake-update.service`: the switch output lists it under "the following new units were started", and an "Upgrade flake" commit lands on `main` minutes later, outside the daily schedule.
Changing the `OnCalendar` of `nix-auto-update.timer` (`hosts/home-server/auto-update.nix`) does the same with the weekly auto-update, so the server rebuilds from `main` and reboots right after the switch.

**Cause.** Both timers are `Persistent = true`, so systemd keeps the last trigger time and computes the next one from it when it reloads the unit. If the new time has already passed since that last trigger, the timer is overdue and fires during activation. The journal shows the service starting before the switch restarts the timer itself.

**Resolution.** Nothing to repair: each run is a normal scheduled one. Pull before editing, since your checkout is now behind `main`. The timers are back on their schedule afterwards; `systemctl list-timers nix-flake-update nix-auto-update` shows the next runs.

**Before switching a later auto-update time**, tell the user the server will rebuild and reboot during the switch.
Leaving the change to the next weekly auto-update does not avoid an extra run: that run installs the new timer, which then fires again at the new time the same day.

**Seen** on 2026-10-20, when the lock update moved later in the morning and the switch ran after the new time had passed.
Seen again on 2026-12-10, when both timers moved later and the user's `just switch` fired both, rebooting the server.

## Home server unreachable after an auto-update; desktop session gone

**Symptom.** The home server stops answering SSH and mDNS, often hours after a daily update, and needs a physical power-button press to come back. On return it shows the GDM login screen (unanswerable — no keyboard is attached). Shaking the attached mouse produces no display activity. `nix-auto-update.service` failed with exit code 1 and `switch-to-configuration` returned **4**; a Telegram alert *was* sent.

**Before assuming the machine is down:** a `Could not resolve hostname home-server.local` from a sandboxed Bash call is usually the sandbox, not the network — mDNS is unavailable there, and adding flags to the `ssh` invocation triggers it. Retry the plain documented form (see "SSH to home-server.local" in `working-in-this-repo.md`) before concluding anything.

**Cause.** Two separate things, in sequence:

1. The update restarts user units whose store paths changed. `switch-to-configuration` re-execs itself as the logged-in user and stops ~28 user units *including `dbus-broker.service`*, then cannot restart them because it just killed the bus it was using (`Failed to process dbus messages while waiting for jobs` → `warning: user activation for patate failed` → exit 4). The GNOME session dies. GDM is deliberately **not** restarted (it appears in the "NOT restarting the following changed units" list), so nothing renders to the screen at all.
2. A **greeter** session starts, and ~15 minutes later *its* power daemon suspends the machine to RAM: `suspend requested from client PID … ('.gsd-power-wrap') (unit user@60578.service)` → `PM: suspend entry (deep)`. avahi withdraws the address record, and the box vanishes from the network until physically woken.

UID 60578 is `gdm-greeter`, **not** the logged-in user. Anti-sleep dconf settings under `home.nix` apply to `patate` and are never seen by the greeter — which is why they do not prevent this.

**Diagnosis.** A suspended machine is indistinguishable from a powered-off one over the network. Confirm from the previous boot's journal rather than guessing:

```sh
ssh home-server.local journalctl -b -1 --no-pager | grep -iE 'PM: suspend entry|Waking up from system sleep|suspend requested'
```

`PM: suspend entry (deep)` followed later by `Waking up from system sleep state S3` means it slept. A clean `shutdown`/`reboot` pair in `last -x` immediately before a boot is consistent with a *graceful* power-button press, not a power cut.

## Chrome cannot reach `cash22.local` / `transmission.local`: `ERR_ADDRESS_UNREACHABLE`

**Symptom.** Chrome shows "This site can't be reached" with `ERR_ADDRESS_UNREACHABLE` for the home-server's `.local` sites, and for `http://192.168.0.17` too, while SSH and RDP to the server still work. It can start mid-session, with nothing changed on the server.

**Cause.** macOS Local Network privacy, not the network. Chrome updates itself on disk while the running browser keeps the old build. nehelper (the daemon that enforces Local Network permissions) keeps a cache of the allowed apps' executable UUIDs; when it rebuilds that cache, which can be triggered by an unrelated app, it reads the new build from disk, and the old running processes stop matching. Their local connections then fail at once with `EHOSTUNREACH`. Turning Chrome off and on in System Settings → Privacy & Security → Local Network only rebuilds the cache from disk again, so it does not help.

**Diagnosis.** Rule out the server first: from an unsandboxed Bash call, `/usr/bin/curl -sS -o /dev/null -w "%{http_code}\n" http://cash22.local/` should return 200. Apple's `/usr/bin` binaries are exempt from the check, so they succeed where the browser fails; the Nix `curl` on `PATH` is not exempt and can fail with `No route to host`, so don't use it to judge the server. Then compare Chrome's builds, also unsandboxed since the sandbox refuses `ps`:

```sh
ls "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Versions/"
ps -axo lstart,comm | grep "Google Chrome Framework"
```

Two version directories, with the running processes under the one that `Current` does not point to, confirm it. The cache rebuild shows in `log show --last 1h --predicate 'process == "nehelper"'` as `Clearing cached UUIDs and restarting session`.

**Resolution.** Restart Chrome (`chrome://restart` reopens the tabs).

**Seen** on MBP2023 on 2026-11-10: Chrome updated on disk at 07:59 but kept working until a Spotify prompt made nehelper rebuild its cache at 21:10. Starting gascity around the same time was a coincidence.

## Touch ID for sudo stops working after a macOS update (Intel/T2)

**Symptom.** sudo asks for a password instead of offering Touch ID — an **OS modal prompting for the password**, not a silent terminal prompt. It had been working on this machine, and still works on the other MacBook. Config is unchanged. Observed on the 2018 MBP after the macOS 15.7.9 update (2026-08-02); Touch ID for *unlock* and Apple Pay still work fine.

**Do not chase these — all were checked and are correct:** `security.pam.services.sudo_local.touchIdAuth` / `.reattach` in `hosts/<host>/modules/system.nix`, the generated `/etc/pam.d/sudo_local`, `/etc/pam.d/sudo` (the OS update rewrites all of `/etc/pam.d/`, but the `auth include sudo_local` line survives, and `sudo_local` is a nix symlink it cannot touch), Touch ID hardware/enrollment (`bioutil -r`, `bioutil -c`), and `biometrickitd`.

**Cause.** macOS now enforces Library Validation on `sudo`, which is a platform binary. `pam_reattach.so` is **completely unsigned**, so the kernel refuses to map it into `sudo`. Without the reattach, sudo stays in the background bootstrap namespace and Touch ID cannot present its UI, so PAM falls through to password auth.

Confirm with (note the absolute path — see the `log` gotcha below):

```sh
/usr/bin/log show --last 5m --predicate 'eventMessage CONTAINS[c] "pam_reattach"' --style compact | grep Rejecting
```

```
Library Validation failed: Rejecting '/nix/store/…/pam_reattach.so' (Team ID: none, platform: no)
for process 'sudo' (Team ID: N/A, platform: yes), reason: mapped file has no cdhash, completely unsigned?
```

The follow-on error in the same run is the real failure: `LACopyResultOfPolicyEvaluation -> (null), Error … Code=-1004 "User interaction is required."` — with `BiometryType=1` and `AvailableMechanisms=(1)`, i.e. Touch ID is present and available but cannot show its UI.

**Resolution.** None available. Both dead ends below were tested on the machine and **failed** — do not re-propose either:

- **Ad-hoc signing** (`codesign -s - pam_reattach.so`). Gives the module a cdhash, and the kernel error does change to `mapping process is a platform binary, but mapped file is not` — but sudo still falls back to a password. A platform binary needs more than an ad-hoc signature.
- **Switching to Homebrew's `pam-reattach`.** Its bottle is unsigned too (`code object is not signed at all`, verified by unpacking the bottle), the formula has no `codesign` step, and Intel bottles stop at `sonoma` while Apple Silicon has `sequoia`/`tahoe`. Identical failure, plus a needless dependency. Never tried in this repo's history, so it looks unexplored — it isn't.

A real fix needs a Developer ID signature, which only upstream can provide. No issue exists in [pam_reattach](https://github.com/fabianishere/pam_reattach) or nixpkgs as of 2026-08-15. Until then sudo in tmux prompts for a password. Dropping `reattach = true` does **not** help: it removes the module whose absence causes the `-1004`, and the tmux case is exactly the one that needs it.

The other MacBook is unaffected only because it is on an older macOS major version; expect the same break when it updates.

**Gotcha that wasted time here:** a zsh function/alias shadows `log`, so a bare `log show …` fails with `(eval):log:1: too many arguments` — which looks exactly like "the log is empty" and led to a wrong "no biometric errors" conclusion. Always use `/usr/bin/log`. Also, `log show` returns nothing useful from inside the Bash sandbox; run it with `dangerouslyDisableSandbox: true`.

**Resolution.** No fix is deployed yet. The verified fix for the suspend is `services.displayManager.gdm.autoSuspend = false` (it writes the anti-sleep keys into the greeter's own dconf profile), with `systemd.sleep.settings.Sleep.AllowSuspend = "no"` as a system-wide backstop. Note `AllowSuspend` belongs in `sleep.conf`, **not** `logind.conf`, where it silently does nothing. Full plan, including decoupling Transmission from the desktop session, in `agents/docs/home-server-session-decoupling.md`.

## `als` does not list an alias you know exists

**Symptom.** `als <keyword>` returns nothing, or omits an alias that is definitely declared in this repo. Two distinct causes, with the same surface symptom.

**Cause 1 — the shell is stale.** `als` is oh-my-zsh's `aliases` plugin: a wrapper that pipes the output of the `alias` builtin into `plugins/aliases/cheatsheet.py`. It reads the *running shell's* alias table and never touches any file, so an alias added by a `just switch` is invisible to every shell that was already open. Confirm with `alias | grep <name>`: empty in the old shell, present in a new one. Resolution: open a new shell (or re-source the profile). Nothing to fix in the config.

**Cause 2 — it is a function, not an alias.** `als` can only ever see real `alias` entries. Anything defined as a shell function is structurally invisible to it, no matter how alias-like it looks. The oh-my-zsh **tmux plugin is the trap here**: its README documents `ta`, `tad`, `to`, `ts`, `tkss` as aliases, but `tmux.plugin.zsh` builds them with `_build_tmux_alias`, which does `eval "function $1 { … }"` — functions, despite the helper's name. Only `tksv`, `tl`, `tmuxconf` are declared with `alias`, and only those three appear in `als` output. This is an upstream README inaccuracy, not a local misconfiguration — there is no knob to change it.

`als tmux` is doubly unhelpful for a second reason: the plugin also does `alias tmux=_zsh_tmux_plugin_run` and `alias tds=_tmux_directory_session`, so the surviving entries point at opaque function names rather than any text containing `tmux attach`.

**Before concluding a plugin was removed,** read the `plugins = [ … ]` array rather than grepping for the plugin name — a grep for `tmux` in `home.nix` returns dozens of resurrect/continuum hits and buries the one line that matters. All three hosts do list `tmux`: `hosts/2023-macbook-pro/home.nix` has the long list ending `"mise" "tmux" "gascity"`, and both `hosts/2018-macbook-pro/home.nix` and `hosts/home-server/home.nix` have `[ "aliases" "git" "tmux" ]`.

To find things `als` cannot show:

```sh
whence -v <name>          # says whether it is an alias, function, or binary
functions <name>          # prints a function's body
functions | grep -B5 'tmux attach'   # search function bodies by content
```

## An activation script silently never runs (nix-darwin)

**Symptom.** A `system.activationScripts.<name>` block is declared, `just switch` succeeds, and the thing it was supposed to do never happens. No error, no warning. `nix eval` on the attribute returns the script text, which makes it look correctly wired.

**Cause.** nix-darwin's `modules/system/activation-scripts.nix` builds the final script by interpolating a **fixed list of known attribute names** (`preActivation`, `checks`, `etc`, `homebrew`, `postActivation`, …). It does not iterate the attrset. A custom name is therefore evaluated, type-checked, and dropped.

This is easy to reach by accident: nix-darwin removed `preUserActivation` / `postUserActivation` / `extraUserActivation` when activation moved to running entirely as root. Those removed names trigger an assertion, so the tempting fix is to rename the block to something custom — which silences the error *and* the functionality. That happened here in "Update flake" (July 2025) and went unnoticed for 13 months.

**Resolution.** Never invent an attribute name.

- User-scoped work (anything under `$HOME` — editor extensions, per-user caches) belongs in home-manager: `home.activation.<name> = lib.hm.dag.entryAfter [ "writeBoundary" ] ''…''`. It runs as the user, so no `sudo -u` and no username literal. `writeBoundary` is required for anything with side effects.
- System-scoped work goes in `system.activationScripts.postActivation.text`. Fragments from multiple modules merge. It runs as root; `config.system.primaryUser` and `config.system.primaryUserHome` are available rather than a hardcoded name.

Homebrew's bundle runs before `postActivation`, and home-manager activation runs inside it, so both options are safely ordered after `brew` has installed and upgraded packages.

**Verifying a block actually runs.** Grep the built output — a dropped block is *absent*, which is exactly the signal the silent failure hides:

```sh
nix build .#darwinConfigurations.<host>.config.home-manager.users.<user>.home.activationPackage \
  --no-link --print-out-paths
grep -n '<a string from your block>' <that-path>/activate
```

home-manager blocks additionally honour `DRY_RUN` via the `run` helper, so they can be exercised without side effects:

```sh
DRY_RUN=1 <that-path>/activate
```

`system.activationScripts` has no equivalent dry run; grepping the built `activate` is the only check.

## `code --install-extension github.copilot` fails the switch

**Symptom.** VS Code extension installation aborts activation with:

```
Error while installing extension github.copilot-chat: Extension 'github.copilot-chat'
is a built-in extension with version 'X' and cannot be downgraded to version 'Y'.
```

**Cause.** `github.copilot` is deprecated as a standalone package. VS Code redirects the request to `GitHub.copilot-chat`, resolves the version compatible with the *deprecated* package, and then refuses to downgrade the copy it now ships built in. Confirm with `code --install-extension github.copilot --log trace`, which logs the redirect explicitly.

Copilot is not missing when this happens — it ships inside the VS Code app bundle (`/Applications/Visual Studio Code.app/Contents/Resources/app/extensions/copilot/`). Check the real state with `code --list-extensions --show-versions`; a bundled extension will not appear there.

**Resolution.** Remove `github.copilot` from the managed extension list. Do not suppress the error with `|| true`: the failure is a correct signal that a list entry is obsolete, and hiding it is what let this sit unnoticed.

Note `code --install-extension` exits non-zero on failure, but piping it (e.g. `| tail`) reports the pipe's status instead. Redirect to a file and check `$?` when testing by hand.

## Chrome will not start / a stuck headless Playwright browser

**Symptom.** Clicking Google Chrome does nothing — no window, no error. Often first noticed after a Chrome update that forced a quit.

**Cause.** `playwright-cli` defaults to the `chrome` channel, which drives `/Applications/Google Chrome.app` by design. It launches it with `--headless --no-startup-window`, and macOS LaunchServices then hands your click to that running instance, which has no window to show. `playwright-cli` keeps sessions alive in a background daemon between commands, so one can outlive its caller by days.

In `playwright-core`, an unspecified browser resolves to browserName `chromium` but channel `chrome`, and the channel wins:

```js
if (!browserName) {
  browserName = "chromium";
  if (browser.launchOptions.channel === void 0)
    browser.launchOptions.channel = "chrome";
}
```

Identify it by the temp profile in the command line:

```sh
ps aux | grep playwright_chromiumdev_profile | grep -v grep
```

**Resolution.** Run `playwright-cli kill-all` first, then `pkill -f playwright_chromiumdev_profile` and `pkill -f cliDaemon.js`. `kill-all` alone is not enough: it matches only daemon patterns, not the browser processes those daemons spawned, so an orphaned browser survives it and keeps blocking Chrome (upstream issue #388, closed without a fix). Then start Chrome normally.

**Prevention.** `~/.playwright/cli.config.json` sets `browser.browserName = "chromium"` for every session, so the flag is no longer needed. It is deployed by `hosts/2023-macbook-pro/modules/apps/playwright.nix` and is the lowest-precedence config the CLI reads, so a project's own `.playwright/cli.config.json` or an explicit `--browser` still wins. Confirm a session picked it up with `playwright-cli list`, which reports `browser-type: chromium`; the browser process must come from `~/Library/Caches/ms-playwright/`, never `/Applications`.

The config key and the flag do not share a vocabulary. `browserName` accepts `chromium`; the `--browser` flag does not list it — `--help` offers only `chrome`, `firefox`, `webkit`, `msedge` — though it accepts `chromium` and maps it to the `chrome-for-testing` channel.

An earlier note here said a config file could not clear the default channel (upstream issue #320) and that the flag was therefore unavoidable. That is fixed as of `playwright-cli` 0.1.22: the launched process carries no `--channel`. `PLAYWRIGHT_MCP_BROWSER` is still no use, since it applies only to sessions whose own caller had it set and each session spawns its own daemon.

**The browser must be installed** or selecting chromium fails hard, with no auto-download and no fallback. `hosts/2023-macbook-pro/modules/apps/playwright.nix` installs it on every activation via `home.activation.installPlaywrightBrowsers`:

```sh
playwright-cli install-browser chromium
```

It is a fast no-op when the right build is present, and resolves the required revision from the installed CLI, so a Homebrew bump of `playwright-cli` is picked up automatically on the next `just switch`. Verify the build is there — the path should be under `~/Library/Caches/ms-playwright/`, never `/Applications`:

```sh
ls ~/Library/Caches/ms-playwright/ | grep chromium
```

**Sessions leak by design.** `playwright-cli open` spawns a detached daemon that holds its browser until something sends `close`, and an agent that opens a session and exits never sends it (upstream issue #460, open). Close every session you open, including on failure.

Note this repo manages the `playwright-cli` CLI only. The Claude Code Playwright *plugin* (`npx @playwright/mcp`) was a second, independent entry point that could start the same fallback browser; it was uninstalled deliberately. If Chrome starts getting hijacked again, check whether a plugin or MCP server reintroduced it.

## `herdr server` shows high cumulative CPU

**Symptom.** `ps aux -r` ranks `herdr server` near the top by CPU time — hundreds of minutes accumulated over a few days, more than WindowServer. Instantaneous CPU sits around 9-18%.

**Cause.** Expected, given the working set. herdr holds one live PTY per pane, each paired with a tokio worker thread; a session with 23 workspaces and ~84 tabs runs ~108 PTY threads. The cost scales with how much output those panes produce, not with pane count alone — an idle pane is nearly free.

A `sample <pid>` profile confirms the shape: the main thread spends the overwhelming majority of its samples parked in `tokio::runtime::park` (measured 5746 parked vs 158 working, ~2.7% active), with the working portion in `render_retained_pty_update_and_stream` — reading dirty terminal cells via Ghostty, serializing frames with bincode, and streaming them to the client. That is the render path doing real work proportional to real output, not a busy-wait.

`sample` reports every thread at the full sample count regardless of activity, because blocked threads still get sampled. Read the *thread count* and the parked-vs-working split in the call graph, not the per-thread totals.

**Resolution.** None needed unless it grows out of proportion to the working set. To reduce it, close panes you are not using — the load is roughly linear in actively-producing panes.

Escalate only if the profile changes shape: the main thread no longer dominated by `park`, or CPU staying high with no pane producing output. Neither was true as of 2026-09-06.

## gascity burns CPU; `gc doctor` reports stale scheduled orders

**Symptom.** Activity Monitor shows sustained high CPU that tracks gascity activity rather than a specific busy process. `gc doctor` reports `✗ order-firing-current — scheduled orders are stale`. `gc` feels sluggish. A single `ps aux -r` snapshot often shows nothing: `gc supervisor run` sits near 1% CPU, which reads as innocent and is misleading.

Onset is delayed: a freshly started city usually looks healthy for a while before the CPU climbs, so a few minutes of clean sampling after a start proves nothing either way.

**Cause.** Upstream <https://github.com/gastownhall/gascity/issues/5164>. gascity's `version_compat` preflight gate requires an *exact* string match between the installed `bd` CLI version and the beads library version `gc` was compiled against. When `bd` is newer but semver-compatible the gate fails silently, and gascity falls back to BdStore — fork-per-operation mode. The cost lands in a storm of short-lived `bd` subprocesses (upstream measured 170+ forks/s against a 100/s threshold), not in any one long-lived process, which is exactly why a point-in-time `ps` misses it.

The skew is structural, not accidental: the Homebrew formula declares an unversioned `depends_on "beads"`, so `beads` always installs at its latest release and drifts ahead of the version `gc`'s `go.mod` pins. Every new beads release re-opens the gap.

Check for the skew with `brew list --versions gascity beads` plus `bd --version`. `gc version` prints only gascity's own version, not the linked beads library, and no `gc doctor` check reports the active store mode. The supervisor log does: `gc supervisor logs -n 200` prints `WARN native_store_unavailable gate=native_open reason=...` whenever gascity falls back to BdStore, with the reason. No such line after a successful start means the native store is in use.

**Resolution.** Fixed upstream in **gascity v1.5.0** (2026-10-05), which contains PR #5252: the gate now accepts a same-major `bd` at or above the library version (`newerSemverCompatibleBD` in `internal/beads/contract/preflight_checker.go`). v1.5.0 also pins beads `v1.3.1` in `go.mod`, matching Homebrew's `bd` 1.3.1 at release time. v1.4.2 and earlier do not contain the fix.

Upgrading gascity alone is not enough. The supervisor keeps running the old binary until it restarts, and a plain restart fails — see "gascity supervisor will not restart after a gascity upgrade" below. A bd upgrade can also leave the database schema behind — see "gascity city will not start after a bd upgrade" below.

If the symptom ever returns on v1.5.0 or later, the gate is no longer the explanation by itself: check the supervisor log for `native_store_unavailable` and read its reason. When `bd` is a newer minor series than the beads library `gc` links (bd 1.4 with gascity 1.5.2), gascity deliberately runs every store through the bd CLI, and `gc doctor`'s `beads-store` check says so; that is the same fork-per-operation path by design, until a gascity release links the newer library. Do not chase this by pinning or hand-installing beads at an older version: the redundant `"beads"` entry in `hosts/2023-macbook-pro/modules/apps/brews.nix` is a deliberate transitive-dep marker, and downgrading it would fight the formula on every update. `GC_BEADS_FORCE_FALLBACK` is not a workaround; it forces the slow path rather than avoiding it.

**A running city costs CPU even when idle, and that is not this bug.** With no `native_store_unavailable` in the log, `dolt sql-server` still averages roughly a third of a core, in bursts up to 200%, and `gc supervisor run` a few percent more. That is the scheduled orders: every one leaves an order-tracking bead (about 9,000 a day, kept 7 days), and `jsonl-export` dumps the whole store and pushes it on the order's cooldown (`gc order list`). Measure it as CPU time over minutes (`ps -o time=` twice), not one `top` sample. The user's choice so far is to `gc stop ~/Tech/pata-city` when not working in the city, rather than tune the orders.

## Telegram: "gascity … still runs an old version"

**Symptom.** After a MacBook auto-update, Telegram reports `gascity on <host> still runs an old version; restart the city when no repo is using bd:`, followed by one line per stale process: `gascity: X running, Y installed` for the supervisor, `dolt: X running, Y installed` for the city's Dolt server. The check is `hosts/shared/outdated-gascity.nix`.

**Cause.** Activation upgraded the formula, and `brew cleanup` deleted the old Cellar directory, but the long-running process still holds the old binary. Dolt usually arrives as a dependency of `beads`, so the auto-update log shows `Upgrading beads` and only a `Removing: /opt/homebrew/Cellar/dolt/<old>` line for Dolt.

**Fix, by line.**
- `dolt:` only: `gc stop ~/Tech/pata-city`, then `gc start ~/Tech/pata-city`. The supervisor stays up and needs nothing.
- `gascity:`: the supervisor needs `bootout` + `bootstrap`, see the next section.
- If `beads` was upgraded in the same run, check `gc doctor`'s `beads-schema-migration` first; a failure there means the migration procedure under "gascity city will not start after a bd upgrade".

**Verify against the running process, not `gc doctor`.** Its `dolt-version` check reports the installed CLI, so it shows the new version while the old server is still serving. Read the binary path with `lsof -a -p <pid> -d txt -Fn` (pids from `pgrep -fl "dolt sql-server|gc supervisor run"`, both outside the sandbox), and the supervisor's version from `/health`.

**Seen** on MBP2023 on 2026-12-22, `dolt` only, after a beads upgrade; the stop and start fixed it.
On 2026-12-31 with both lines, after gascity, Dolt and beads (1.5.1) upgraded in one run; the beads upgrade had left all three databases a schema behind and stopped every order, and the full procedure under "gascity city will not start after a bd upgrade" fixed it.

## gascity supervisor will not restart after a gascity upgrade

**Symptom.** Homebrew has upgraded gascity (through `just switch` or the daily auto-update), and macOS shows a "can run in the background" notification for `gc`. The supervisor keeps running the old binary, because nothing restarts it: the launch agent `~/Library/LaunchAgents/com.gascity.supervisor.plist` was installed by `gc supervisor` itself, not by `brew services` or nix-darwin, so activation does not know it exists. `launchctl kickstart -k gui/501/com.gascity.supervisor` kills the old process, but the new one never comes up. `launchctl print gui/501/com.gascity.supervisor` shows `last exit reason = OS_REASON_CODESIGNING`, `job state = spawn failed`, and `needs LWCR update` in its properties.

**Cause.** Not fully understood. After the upgrade, the job carries a system-managed launch constraint (LWCR) whose cdhash requirement is an *empty* list (`"cdhash" => { "$in" => [ ] }`), which no binary satisfies — so it is not simply pinned to the old binary. The likeliest reading is that macOS regenerated the constraint when it noticed the binary at the same path had changed, which would also explain the "can run in the background" notification. The new binary is validly signed (ad-hoc, linker-signed; `codesign --verify` passes) and not quarantined, and `sfltool dumpbtm` shows the `gc` item as `enabled, allowed`, so it is not a pending approval. Homebrew's own `brew services` restarts with `bootout` + `bootstrap` and never `kickstart`.

**Fix.** Unload and reload the agent so launchd recomputes the constraint:

```sh
launchctl bootout gui/501/com.gascity.supervisor
launchctl bootstrap gui/501 ~/Library/LaunchAgents/com.gascity.supervisor.plist
```

Both need `dangerouslyDisableSandbox`. Confirm with `launchctl print` (`state = running`, no `LWCR` properties). Then run `gc doctor --fix` and `gc doctor`: an upgrade can leave fixable warnings such as `packv2-import-state`, and `--fix` is safe here (see "Beads and backup" in `working-in-this-repo.md`). Whether a logout or reboot would clear the constraint on its own is untested.

`gc start` does try to handle this. Before registering the city it compares its own build ID with the running supervisor's `/health` build ID (`runStartDriftCheck` in `cmd/gc/cmd_start_drift.go`) and, on a mismatch, auto-restarts a launchd-managed supervisor with `launchctl kickstart -k` (`restartSupervisor` in `cmd/gc/drift.go`, same on main) — exactly the restart that fails on the stale constraint, so expect the old supervisor killed, the new one never spawned, and `gc start` failing after 5s (inferred from the source, not yet observed). Drift is only detected when both builds stamp a commit, which the gastownhall tap builds do. A second `gc start` then finds no supervisor and goes through `gc supervisor install`, which runs `launchctl unload` + `load`; that probably clears the constraint like `bootout` + `bootstrap`, but is unverified. The `drift=unknown` field in the `gc-start:` summary line is hardcoded and says nothing about this check. As of 2026-10-08 no upstream issue covers the codesign failure; related are gastownhall/gascity#4521 (macOS drift restart, open), #6724 (supervisor on a removed binary, open PR) and #7046 (version-based drift fallback, merged after v1.5.0).

## gascity city will not start after a bd upgrade

**Symptom.** `gc start <city-dir>` fails at `init city beads` with `table "i" does not have column "row_lock"` or `table "leases" does not have column "granted_node"`, and the supervisor log shows `native_store_unavailable ... refusing to auto-apply N pending schema migrations to a shared server database`. `gc doctor` fails or skips every store-backed check with the same column errors.

From bd 1.4 the city keeps running but every read and write fails with `schema version mismatch: database is at vN, binary expects vM`, and `gc doctor` fails `beads-schema-migration`, `beads-store` and `rig:<rig>:beads`. Run `gc doctor --verbose` for the full hint: it lists each store's migrate command and the oldest gascity allowed on a migrated store.

**Cause.** The city's Dolt databases were last written by an older bd, and the current bd needs a newer schema. bd normally migrates on open, but refuses on a shared Dolt server (it would lock out co-resident clients on the old schema) and on a database with a Dolt remote (two clones migrating independently fork the schema). The first applies here: `hq`, `cash22` and `pt` all share gc's Dolt server. None has a Dolt remote any more (see "Beads and backup" in `working-in-this-repo.md`); if one is ever re-added, its migration needs `bd migrate schema --force` from the single machine that migrates it, then `bd dolt push`. `bd migrate --inspect` shows the bd version that last wrote each database.

**Fix.** Migrate through `gc bd`, which supplies the Dolt port; a bare `bd -C <dir>` fails with `Dolt server unreachable at 127.0.0.1:0`. The Dolt server must be running, and `gc start` brings it up even when the beads init then fails.

1. Stop the city and the supervisor: `gc stop ~/Tech/pata-city`, then `launchctl bootout gui/501/com.gascity.supervisor`. A supervisor still on the previous gascity must not touch a migrated store, and after a gascity upgrade it only comes back on the new binary through `bootstrap` (see the section above).
2. Back up while stopped: `cp -a ~/Tech/pata-city/.beads/dolt` to a new folder under `~/Tech/pata-city/.gc/backups/`, which the city's git ignores; the user does not want backups in the home folder's root. That one folder holds `hq`, `cash22` and `pt`. Do it before anything runs the new bd against the stores — even `bd export` can trigger the migration, which makes its output useless as a pre-upgrade backup.
3. `gc --city ~/Tech/pata-city bd migrate schema`, then the same with `--rig cash22` and `--rig pata-track`; `gc bd` starts the Dolt server for it. On a shared server with no remote, the plain command is the consent bd asks for; `--force` is only for a remote-backed database. It prints `Schema already at vM` after applying the migrations, which is success. `bd migrate --inspect` still shows the old bd version afterwards, so judge by `gc doctor`'s `beads-schema-migration` check instead.
4. `bd recompute-blocked` on each database (`gc --city ~/Tech/pata-city bd recompute-blocked`, then with `--rig cash22` and `--rig pata-track`). The beads 1.3 upgrade notes prescribe it after a migration so a stale `is_blocked` flag cannot hide ready work; it is idempotent.
5. `launchctl bootstrap gui/501 ~/Library/LaunchAgents/com.gascity.supervisor.plist`, check that `/health` on the HTTP API port `gc doctor` reports shows the new version, then `gc start ~/Tech/pata-city`, `gc doctor --fix` and `gc doctor`. `--fix` cannot register the Dolt backups the city has decided against (see "Beads and backup" in `working-in-this-repo.md`), so run it. `order-firing-current` stays failed until the orders have each fired once after the restart.

The supervisor retries a failed start on its own and can contend with a manual migration for the schema migration lock (`schema migration lock unavailable: timeout` in the log). If a start right after the migration still reports a missing column, check the columns with `gc bd sql --json "SHOW COLUMNS FROM leases"` and retry the start before migrating again.

## gascity agent sessions time out at start, or die with `claude: not found`

**Symptom.** `gc supervisor logs` repeats `session lifecycle: op=start … outcome=deadline_exceeded duration=1m0…s … fresh start after stale key: context deadline exceeded` for a pool such as `bd.dog`, every few minutes. `gc doctor` fails `order-firing-current` and `startup-health-episodes`. gascity 1.5.1 and later add `session died during startup` with `exec: claude: not found` and write the pane output to `.gc/sessions/<session>/start-stderr.log`; 1.5.0 shows only the timeout.

**Cause.** gascity starts each session as `/bin/zsh -c "<command>"`, and nix-darwin's `/etc/zshenv` replaces `PATH` with `environment.systemPath` in every zsh, so the session never sees `/opt/homebrew/bin` unless that path is on the system path. Fixed on 2026-11-01 by adding it there; the reasoning and the rejected alternatives are in `agents/docs/adr/0002-put-homebrew-on-the-system-path.md`.

**If it returns,** check what a session sees, from a shell stripped like the launch agent's:

```sh
env -i HOME=$HOME USER=$USER /bin/zsh -c 'echo $PATH; command -v gc claude'
```

A missing tool means it lives outside the system path (`~/.local/bin` and mise's directories are not on it). Do not fix it in `city.toml`: a `PATH` in `[providers.<name>].env` is overwritten by the same `/etc/zshenv`.

## GNOME misbehaves after a daily update: greyed-out "Empty Trash", audio gone, portals broken

**Symptom.** Something in the GNOME session is subtly wrong, and only after an auto-update. The observed case: the trash contains items, but **"Empty Trash" is greyed out** in Nautilus's right-click menu, while deleting the same items individually works fine. `pkill nautilus` fixes it (D-Bus reactivates Nautilus on next use).

**Do not chase the individual symptom.** It is one visible instance of a class. Every successful `nixos-rebuild switch` restarts ~35 **user** services — gvfs, dconf, pipewire, the xdg portals, ibus, gcr-ssh-agent, evolution, localsearch — while deliberately **not** restarting `gnome-shell`, the session manager, or any `gsd-*` daemon. The session keeps talking to services that no longer exist.

Confirm with the switch log, which prints both lists verbatim:

```sh
ssh home-server.local journalctl -u nix-auto-update.service --no-pager | grep -E "stopping the following user units|NOT restarting the following user units"
```

Or by process start time — the running processes split into two cohorts, one from boot and one from the last update:

```sh
ssh home-server.local ps -eo lstart,cmd --sort=start_time
```

Other consequences to expect from the same cause, none yet confirmed: Chrome audio silently dead (pipewire restarted underneath it), file pickers and screen sharing broken (xdg portals), `SSH_AUTH_SOCK` pointing at a dead agent (gcr-ssh-agent), settings not sticking (dconf).

**Cause and fix.** The broken invariant is that the GNOME session outlives its supporting services. There is no per-service fix worth writing — see `agents/docs/home-server-session-decoupling.md` → "Work item 4" for the two options that address the class, and the test that gates them.

**Do NOT propose restarting the display manager as a routine fix or as a test.** `systemctl restart display-manager.service` is the logout-shaped path, which generally lands at a **GDM greeter** — a password prompt on a machine with no keyboard attached. It is acceptable only as failure recovery (work item 2b), where the alternative is a dark screen. Reboot is the mode with evidence behind it: autologin has fired at every boot.

**Stopgap.** `ssh home-server.local pkill nautilus` clears the trash case specifically. It is a stopgap, not the fix.

## New Ghostty tabs fail to launch after changing or removing a `command` setting

**Symptom.** Every new Ghostty tab and window dies immediately. The error names whatever the OLD `command` pointed at, in one of two forms:

```
bash: /nix/store/<hash>-ghostty-tab-init: No such file or directory
Ghostty failed to launch the requested command
```

```
zsh:1: command not found: tmux
Ghostty failed to launch the requested command:
/usr/bin/login -flp <user> /bin/bash --noprofile --norc -c exec -l zsh -l -c 'tmux new-session -As main'
```

Read the command in that second line: if it is not what the current config says, this is the entry you want.

**Cause.** The running Ghostty holds the previous config in memory. Ghostty reads `command` when launching a surface, not per keystroke, so the stale value survives until the process restarts — and the thing it names is now gone, either because `just switch` garbage-collected the store path, or because the same change removed the binary it invoked.

**Both machines hit this.** The 2023 MacBook on 2026-08-29 (GC'd `ghosttyTabInitScript` path) and the 2018 on 2026-09-06 (tmux removed in the same commit as the `command` that ran it). Whenever a switch changes `programs.ghostty.settings.command`, expect it and say so before applying — a full relaunch is a two-second fix only if you know that is what it is.

**Beware of what "restart Ghostty" means here.** Closing every window is not enough, and neither is exiting whatever was running inside them: the Ghostty process survives and keeps the stale value. That is exactly how the 2018 case presented — the user exited their tmux sessions, the windows went away, and the next launch still used the old command.

Nothing is wrong on disk. `cat ~/.config/ghostty/config` already shows the correct contents, and `ls -l ~/.config/ghostty/config` points at the current generation. Do not re-run `just switch` or go hunting for a broken store path — neither is the problem.

**Resolution.** Quit Ghostty fully with `Cmd+Q` and relaunch. Closing the window is not enough. `Cmd+Shift+,` reload-config may also work, but `command` is among the settings least likely to be re-read on reload, so the relaunch is the reliable path.

This is **transition-only**: once Ghostty restarts against a config with no `command` at all, there is nothing stale left to point anywhere, and it cannot recur.

If every window dies on launch and you have no working terminal left, use **Terminal.app** to check `cat ~/.config/ghostty/config` and to run `killall Ghostty`.

**One thing to know before quitting.** `Cmd+Q` ends every Claude session running in a Ghostty tab, so commit in-flight work first. On a machine where herdr or tmux holds the sessions, they survive independently of the client and come back on reattach.

The 2023 MacBook sets `quit-after-last-window-closed = true`, so there closing the last window does quit the process. The paragraph above still describes the 2018.

## Ghostty does not restore tabs after `window-save-state` changes

**Symptom.** `window-save-state = always` is in `~/.config/ghostty/config` and the config has been reloaded, yet `Cmd+Q` and relaunch brings back a single fresh window. On the 2023 MacBook that window runs herdr via `initial-command`, which makes it look as though restore worked and only the extra tabs went missing.

**Cause.** Ghostty does not save windows itself. On a config change it writes the macOS preference `NSQuitAlwaysKeepsWindows` (`defaults read com.mitchellh.ghostty NSQuitAlwaysKeepsWindows`), and AppKit decides at quit whether to keep window state. AppKit does not pick the new value up in the already-running process. Evidence from 2026-10-04: the preference read `1`, yet the quit logged `_setShouldRestoreStateOnNextLaunch: shouldRestore=0` and `discardAllPersistentStateAndClose`. The next launch logged `hasPersistentStateToRestore=0`.

Reload itself is not the problem and is silent on macOS. Confirm it happened with `/usr/bin/log show --info --start "<time>" --predicate 'process == "ghostty" AND eventMessage CONTAINS "config reload"'` (needs the sandbox disabled, and the full path because zsh has a `log` builtin).

**Resolution.** Nothing is wrong on disk. The first `Cmd+Q` after the change is the restart that makes the setting live, so it cannot itself be restored. Open the tabs again; from the next quit on they come back.

**Restore and the herdr command.** Restore recreates layout and working directories, not processes; every restored terminal runs the configured command again. With `command = herdr …` each restored tab attaches another herdr client and every notification doubles. With `initial-command` only the first terminal of the launch runs herdr, and in testing that was the first restored tab.

## `darwin-rebuild switch` raises an Input Monitoring prompt blamed on the terminal

**Symptom.** During a rebuild, macOS shows "<Terminal>.app would like to receive keystrokes from any application", where `<Terminal>` is whatever app the rebuild was launched from.

**Scope: 2018 MacBook only.** The 2023 MacBook relies on Karabiner (`hosts/2023-macbook-pro/dotfiles/karabiner`) for its Caps Lock mappings and no longer declares a `system.keyboard` block, so its activation does not run `hidutil` and no longer triggers the prompt. The 2023 block was a copy of the 2018 one and was redundant there: Karabiner already maps Caps Lock → fn on all keyboards and Caps Lock → Left Control on the external Apple keyboard, and `nonUS.remapTilde` only affects the ISO key next to left Shift, which neither the external US (ANSI) keyboard nor the built-in JIS keyboard has.

**Cause.** The nix-darwin activation script applies the `system.keyboard` remapping (Caps Lock → Left Control, and the ISO § key → backtick) by running `hidutil property --set '{"UserKeyMapping":[...]}'` as root. `hidutil` makes a non-preflight `kTCCServiceListenEvent` (Input Monitoring) request, and TCC charges it to the "responsible" process, which is the GUI app the rebuild was launched from, not to `hidutil` or root.

**Evidence (2026-10-03, 2023 MacBook).** System generation 601 was created at 18:35. The TCC log at 18:35:07 shows `Notifying for access kTCCServiceListenEvent for target PID[20073], responsiblePID[2830], responsiblePath: /Applications/Ghostty.app`, where PID 20073 was `/usr/bin/hidutil` running with euid 0. The dialog appeared only once; every later rebuild that evening made the same `hidutil` TCC checks with no new prompt.

**Response.** Deny. The terminal does not need Input Monitoring, and granting it would let every process launched from that terminal read keystrokes from all apps.

**Unverified.** Whether the remap still applies when Input Monitoring is denied has not been checked yet.

**Diagnosing it again.** Find the prompt in the TCC log (use `/usr/bin/log`, because zsh has a `log` builtin):

```
/usr/bin/log show --start "<time>" --end "<time>" --predicate 'process == "tccd" AND eventMessage CONTAINS "Notifying for access"' --style compact
```

Then match the target PID and its time against the generation timestamps in `ls -la /nix/var/nix/profiles/`.

## `just switch` dies at "setting up Homebrew": `key not found: "HOMEBREW_ORIGINAL_BREW_FILE"`

**Symptom.** `just switch` fails immediately after `setting up Homebrew (/opt/homebrew)...`, before any cask or formula is evaluated:

```
setting up Homebrew (/opt/homebrew)...
/nix/store/...-brew-7.0.4-patched/Library/Homebrew/startup/config.rb:36:in 'fetch': key not found: "HOMEBREW_ORIGINAL_BREW_FILE" (KeyError)
	from /opt/homebrew/Library/Homebrew/brew.rb:24:in '<main>'
error: recipe `switch` failed on line 11 with exit code 1
```

This is **not** the `brew bundle` formula failures documented above; it happens earlier and stops the switch before `brew bundle` runs at all. If both are present, this one masks the other — fix this first, then expect the bundle failures to appear behind it.

**Cause: a `brew-src` override pinning brew older than the wrapper.** nix-homebrew does not use brew's own `bin/brew`. It generates `<prefix>/bin/brew` from a hardcoded header plus a *vendored copy* of upstream's `bin/brew` tail (`modules/brew.tail.sh`), which exports `HOMEBREW_BREW_FILE`, `HOMEBREW_PREFIX`, `HOMEBREW_REPOSITORY`, `HOMEBREW_LIBRARY` and `HOMEBREW_USER_CONFIG_HOME` — and not `HOMEBREW_ORIGINAL_BREW_FILE`.

That tail matches the brew version nix-homebrew pins, so as shipped the pair is consistent. The mismatch appears only when `flake.nix` overrides `brew-src` to an **older** brew whose `startup/config.rb` still reads the variable with a hard `ENV.fetch`:

| brew | `config.rb` reads it | its own `bin/brew` exports it |
|---|---|---|
| 6.0.15 | yes, line 36 | yes |
| 7.0.4 | no | no |

Brew dropped the requirement in 7.x. So an override to 6.x pairs a brew that demands the variable with a wrapper generated from 7.x that never exports it, and every brew call aborts.

**Resolution: remove the `brew-src` override.** Letting it follow nix-homebrew's own pin restores the matched pair. Verified on 2026-10-03 — with no override and no `extraEnv`, `just switch` completes and `env -u HOMEBREW_ORIGINAL_BREW_FILE /opt/homebrew/bin/brew --version` succeeds, which is the real test because activation runs brew with a filtered env.

Upstream issue <https://github.com/zhaofengli/nix-homebrew/issues/187> is open with no comments, and public write-ups of it (including <https://github.com/dryvist/nix-darwin/pull/2567>) are right that the override is the cause. An earlier version of this entry claimed the opposite — that the `ENV.fetch` predated 7.0.4 and so dropping the override could not help. The first half is true of 6.0.15 and the conclusion was still wrong: 7.0.4 removed the read. Do not reinstate either the override or the `extraEnv` on that reasoning.

**If an override is unavoidable** for a DSL feature (see "formula unreadable" above), pin *forward* of nix-homebrew's own `brew-src`, never behind it. Should a future desync need the variable exported anyway, `extraEnv.HOMEBREW_ORIGINAL_BREW_FILE` in the host's `nix-homebrew` block does it, with two traps: the value must be a literal path, since `extraEnv` passes through `lib.escapeShellArg` and `"$HOMEBREW_BREW_FILE"` would be exported verbatim; and the path is per-host — MBP2023 is `/opt/homebrew/bin/brew`, MBP2018 is Intel-only and needs `/usr/local/bin/brew`. Confirm with:

```sh
nix eval --json '.#darwinConfigurations."<host>".config.nix-homebrew.prefixes' --apply 'p: builtins.mapAttrs (n: v: v.enable or null) p'
```

**Trap: the store path name lies about the version.** The failing path reads `brew-7.0.4-patched` even with `brew-src` overridden to 6.0.15, because nix-homebrew derives the name from its *own* `flake.lock` ref while using the overridden contents. Do not read it as evidence of which brew is running — same trap as in "formula unreadable" above.

**Side effect worth checking: a half-uninstalled cask.** A cask upgrade that fails *and* whose rollback also fails can leave the app gone entirely. It presents as `hdiutil: attach failed - Resource busy`, then `Warning: Rolling back the failed upgrade of <cask> also failed`, then `Purging files for version ...` for both versions — after which `/Applications/<App>.app` and `/opt/homebrew/Caskroom/<cask>/` are both empty. The `Resource busy` cause is a DMG left attached by an earlier run, mounted under `/private/tmp/homebrew-dmg*` rather than `/Volumes`, so it does not show up in `/Volumes` or Finder:

```sh
hdiutil info | grep -B4 'Caskroom\|downloads'   # find the stale image and its /dev/diskN
hdiutil detach /dev/diskN
```

`hdiutil detach` needs `dangerouslyDisableSandbox: true` — it fails with `Operation not permitted` inside the sandbox. Then re-run `just switch`; the cask reinstalls from the cached DMG. Check `ls /Applications` for the app before assuming the run only failed cosmetically.

## `just switch` fails after `brew bundle` complete: "Refusing to uninstall … because it is required by …"

**Symptom.** `brew bundle` upgrades a formula and reports `complete!`, then its cleanup fails and the switch exits 1 before home-manager runs:

```
Error: Refusing to uninstall /opt/homebrew/Cellar/<dep>/<version>
because it is required by <formula>, which is currently installed.
Error: Failed to uninstall formulae. Some may have been removed.
```

**Cause.** A Homebrew bug, triggered when the upgrade of a declared formula brings in a dependency its previous install did not have. `brew bundle` runs the upgrade as a separate `brew upgrade` process and does not clear its own in-memory cache of install receipts afterwards (its reinstall path does; `upgrade_formula!` in `Library/Homebrew/bundle/brew.rb` does not). The cleanup that follows (`homebrew.onActivation.cleanup = "uninstall"`) reads the cached receipt of the old version, finds no formula that needs the new dependency, and tries to uninstall it; `brew uninstall` refuses because the new version needs it.

**Resolution.** Re-run `just switch`. The new process reads the fresh receipt, keeps the dependency, and home-manager runs. Never uninstall the dependency by hand. On an unattended run the failure fixes itself on the next day's run, but that day's home-manager changes are missing until then.

**Seen** on MBP2023 on 2026-11-25, when `yt-dlp` 2026.11.23 brought in `curl-impersonate`.

## `just switch` fails at `brew bundle` with "no bottle available" / "Tier 3 configuration"

**Symptom.** Every `just switch` and every daily auto-update fails during `Homebrew bundle...`, with several formulae printing:

```
Error: <formula>: no bottle available!
This is a Tier 3 configuration:
  https://docs.brew.sh/Support-Tiers#tier-3
```

then ``` `brew bundle` failed! N Brewfile dependencies failed to install ```. The log stops logging `Update complete`; each next run reports `Previous run did not complete`.

**Cause.** Homebrew has dropped bottles for this macOS version (seen on MBP2023 on Sonoma 14.x, from 2026-09). Any formula upgrade whose bottle is gone fails, and `homebrew.onActivation.upgrade = true` retries them all on every activation. Nothing in the repo can make those bottles exist.

**Consequence that matters more than the failed upgrades.** Activation aborts at the Homebrew phase, so **home-manager never runs**. Dotfiles, aliases and user packages silently stay at whatever the last complete run deployed — on MBP2023 that was 2026-09-09, unnoticed for three weeks.

**Second consequence: broken linkage.** brew can still upgrade a library whose bottle exists while a dependent's matching rebuild has no bottle. The dependent keeps pointing at the old soname and dies at load time. Observed: `simdutf` 9.2.0 (`libsimdutf.36`) installed alongside `merve` 1.2.2_2 (wants `libsimdutf.35`), which broke Homebrew's `node` and therefore `playwright-cli`:

```
dyld: Library not loaded: /opt/homebrew/opt/simdutf/lib/libsimdutf.35.dylib
  Referenced from: /opt/homebrew/Cellar/merve/1.2.2_2/lib/libmerve.1.2.2.dylib
```

**Do not fix linkage with brew.** No `brew reinstall --build-from-source`, no `brew link`, and no hand-edited symlinks under `/opt/homebrew/opt` — the last is still a brew write. Work around it from the Nix side instead: `hosts/2023-macbook-pro/modules/apps/playwright.nix` runs the Homebrew `playwright-cli` script (plain JS) with `pkgs.nodejs` through a zsh alias. An alias rather than a package, because `/opt/homebrew/bin` precedes the Nix profiles in `PATH`.

**Applying home-manager changes while the switch keeps failing.** Commit and push first — the daily run does `git reset --hard origin/main` and will discard anything local. Then build and run the home-manager activation directly, as the user:

```sh
nix build .#darwinConfigurations.Cyrils-MacBook-Pro.config.home-manager.users.cyrilledru.home.activationPackage --no-link --print-out-paths
<printed path>/activate
```

This applies every home-manager change pending since the last complete run, not only yours. It needs `dangerouslyDisableSandbox: true`.

**Resolution.** Upgrade macOS to a version Homebrew still bottles for (see `agents/docs/macos-upgrade-nix-recovery.md`), then remove the Sonoma workarounds. Setting `homebrew.onActivation.upgrade = false` would let switches complete in the meantime, but it freezes brew versions — the user's call, not a default fix.

**Resolved on MBP2023 on 2026-10-03** by upgrading to macOS 27 (Golden Gate). The outdated-formula count went 24 → 6, and the `simdutf` / `merve` linkage healed on its own once both had bottles again, so the `pkgs.nodejs` indirection in `playwright.nix` is gone.

**The macOS upgrade alone does not fix it — reinstall the Command Line Tools first.** A major upgrade leaves the previous version's CLT in place, and brew refuses to build against it:

```
Error: Your Command Line Tools are too outdated.
You should download the Command Line Tools for Xcode 27.0.
```

That surfaces as a single formula failing (`Upgrading gastownhall/gascity/gascity has failed!`), which reads like a problem with that formula rather than with the toolchain — it is simply the first one in the Brewfile that needs a compiler. Check `pkgutil --pkg-info=com.apple.pkg.CLTools_Executables` against the new OS before investigating any individual formula. The fix needs a TTY for sudo, so it belongs to the user: `sudo rm -rf /Library/Developer/CommandLineTools` then `sudo xcode-select --install`.

## `git commit` fails: "insufficient permission for adding an object to repository database"

**Symptom.** A commit, or any git write, fails with `error: insufficient permission for adding an object to repository database .git/objects`. It may succeed when retried outside the sandbox, which makes it look like a sandbox problem.

**Cause.** A root-owned directory under `.git/objects`. `just switch` runs `sudo darwin-rebuild switch --flake .`, so Nix reads the repo as root, and with uncommitted changes in the tree it can write a loose object into `.git/objects` as root. The observed case, on 2026-10-03, was `.git/objects/e6/e69de29…` (git's empty-file blob), created by a switch on a dirty tree and touched again by the next one. Why Nix writes into `.git` here is unconfirmed; the timing against `/usr/bin/log` `sudo` entries is the evidence. It has happened once in the repo's history.

The read-only (`r--r--r--`) permission on every loose object is normal git behaviour, not part of this. Ownership is the signal:

```sh
find .git -not -user cyrilledru
```

**Resolution.** Needs sudo, so it is the user's to run: `sudo chown -R cyrilledru:staff <the paths find printed>`. It does not recur for that object: once it exists, a later root switch only updates its timestamp, not its owner.

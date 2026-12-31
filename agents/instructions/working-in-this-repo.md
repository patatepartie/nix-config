# Working in nix-config

## Before you act

Read the relevant section below before answering or running commands. The repo's mechanics are not obvious from the file tree.

| If the user mentions…                                       | Read this first                                                    |
|-------------------------------------------------------------|--------------------------------------------------------------------|
| auto-update, daily update, update lag, scheduled rebuild    | "How auto-updates work" (below)                                    |
| update / upgrade the system, refresh `flake.lock`           | "How auto-updates work" + `justfile` (`just upgrade` exists)       |
| brew / cask / homebrew                                      | "Homebrew" (below) — never run mutating brew commands              |
| claude-code banner ("Update available")                     | `agents/instructions/troubleshooting.md`                           |
| new Claude model not the default, no banner for a newer claude-code | `agents/instructions/troubleshooting.md` — the cask follows the stable channel |
| a tap package stuck at an old version, tap not updating     | `agents/instructions/troubleshooting.md` — check for a duplicate tap dir |
| removing a tap, `Untapping … Permission denied`              | `agents/instructions/troubleshooting.md` — root-owned tap dir; user runs `sudo rm -rf` |
| gascity / `gc`                                              | "gascity" (below)                                                  |
| gascity beads backup, `dolt push`, the JSONL archive, a Claude session gascity started | "gascity" (below) → "Beads and backup", "No order starts a Claude session" |
| `gc doctor` warnings (`dolt-backup`, `events-log-size`), whether `gc doctor --fix` is safe | "gascity" (below) → "Beads and backup" and the paragraph after it — both warnings are expected |
| gascity CPU usage, stale scheduled orders, `bd` version skew | `agents/instructions/troubleshooting.md` — fixed in gascity 1.5.0; onset is delayed |
| Telegram "gascity … still runs an old version", a stale Dolt server or supervisor | `agents/instructions/troubleshooting.md` — `dolt:` line: `gc stop` + `gc start`; `gascity:` line: `bootout` + `bootstrap` |
| gascity supervisor not restarting after an upgrade, "can run in the background" for `gc`, `OS_REASON_CODESIGNING` | `agents/instructions/troubleshooting.md` — `launchctl bootout` + `bootstrap`, not `kickstart` |
| gascity city won't start or beads unreadable after an update, `does not have column`, `schema version mismatch`, pending schema migrations | `agents/instructions/troubleshooting.md` — stop city and supervisor, back up, `gc bd migrate schema` |
| gascity sessions time out at start, `claude: not found`, a tool missing in a non-interactive zsh | `agents/instructions/troubleshooting.md` — `/etc/zshenv` resets `PATH`; Homebrew is on `environment.systemPath` |
| herdr high CPU, herdr server CPU time                        | `agents/instructions/troubleshooting.md` — expected, scales with live panes |
| `just switch` / bundler error, formula unreadable, DSL keyword | `agents/instructions/troubleshooting.md` — bump the pin, never remove it |
| `brew bundle` "no bottle available" / "Tier 3", dylib not loaded in a brew binary, home-manager changes not applied | `agents/instructions/troubleshooting.md` — home-manager never runs; fix from the Nix side, never with brew |
| `just switch` fails after `brew bundle` complete, "Refusing to uninstall … because it is required by" | `agents/instructions/troubleshooting.md` — Homebrew bug after an upgrade adds a dependency; re-run `just switch` |
| `just switch` dies at "setting up Homebrew", `HOMEBREW_ORIGINAL_BREW_FILE` | `agents/instructions/troubleshooting.md` — nix-homebrew bug; reverting the pin does NOT help |
| ssh / home-server or 2018 MacBook commands, host unreachable, `.local` not resolving | "Remote machines" + "SSH to home-server.local" (below) |
| auto-update finished but changes missing, brew not applied  | `agents/instructions/troubleshooting.md`                           |
| auto-update cask upgrade fails, "a terminal is required to read the password", google-drive, "Installing GarageBand has failed", a mas app | `agents/instructions/troubleshooting.md` — needs one interactive `just switch`; a mas app is being updated, not reinstalled |
| MacBook auto-update failed after `No process to signal.`, eval-cache "is busy" | `agents/instructions/troubleshooting.md` — overlapped with a manual `just switch`; nothing to repair |
| auto-update fails with "Truncated tar archive", `unable to download` warning | `agents/instructions/troubleshooting.md` — flaky network; re-run `just switch`, record the recurrence |
| changing a home-server timer's schedule, unexpected "Upgrade flake" commit or reboot after a switch | `agents/instructions/troubleshooting.md` — a persistent timer fires an overdue run; warn the user before the switch |
| server suspended / unreachable, GNOME session killed by update | `agents/instructions/troubleshooting.md`                        |
| `cash22.local` / `transmission.local` unreachable in the browser, `ERR_ADDRESS_UNREACHABLE`, SSH/RDP still fine | `agents/instructions/troubleshooting.md` — Chrome updated under a running browser; restart Chrome, not the server |
| trash won't empty, greyed-out Empty Trash, GNOME odd after an update | `agents/instructions/troubleshooting.md` — session outlives ~35 restarted user services |
| Touch ID not offered for sudo, password modal instead        | `agents/instructions/troubleshooting.md` — unsigned PAM module; no fix, two dead ends already tested |
| `als` missing an alias, alias not found in a running shell  | `agents/instructions/troubleshooting.md` — stale shell, or it's a function |
| activation script declared but never runs, adding an activation script | `agents/instructions/troubleshooting.md` — custom attribute names are silently dropped |
| vscode extensions, copilot install fails the switch          | `agents/instructions/troubleshooting.md` — github.copilot is deprecated |
| ghostty tab won't launch, "failed to launch the requested command", missing store path | `agents/instructions/troubleshooting.md` — stale in-memory config; quit and relaunch |
| ghostty tabs not restored after quit, `window-save-state`, doubled herdr notifications | `agents/instructions/troubleshooting.md` — new value needs a Ghostty restart; `command` re-runs in restored tabs |
| "would like to receive keystrokes", Input Monitoring prompt during a rebuild | `agents/instructions/troubleshooting.md` — `hidutil` key remap, blamed on the terminal; deny it; 2018 host only |
| playwright, chrome won't start, stuck browser process        | `agents/instructions/troubleshooting.md` — chromium is the configured default; kill-all leaves orphans |
| git "insufficient permission for adding an object"          | `agents/instructions/troubleshooting.md` — root-owned object from `sudo darwin-rebuild`; user runs `chown` |
| changing or testing the auto-update scripts, forcing an unattended run, `just test` | `agents/instructions/testing-auto-update-scripts.md` |
| a Telegram message about warnings from a rebuild, accepting a warning | "How auto-updates work" (below) → "Each run reports the warnings it does not know about" |
| checking a home-server change builds, from a Mac            | "Remote machines" (below) — `--store ssh-ng://`, never rsync the tree |
| a nixpkgs package fails to evaluate or build, "Refusing to evaluate package", marked broken | "How auto-updates work" (below) → "pin that package, not its dependencies" |
| commit message format / prefix                              | "Commit prefixes" (below)                                          |
| starting any edit in this repo                               | "Sync before editing" (below)                                      |
| a change for the home-server or the 2018 MacBook only        | "Changes for another host are tested on that host" (below) — user switches there, commit after |

`just --list` shows every recipe. `just upgrade` = `nix flake update && just switch`; it only updates the machine you run it on — other hosts won't pick up the new `flake.lock` until you commit and push.

## Sync before editing

Before making any change in this repo, run `git fetch` and check the local branch against `origin/main` (`git status` after fetching, or `git rev-list --count HEAD..@{u}`). If local is behind, pull (fast-forward) before editing.

The home-server's daily flake.lock update (see "How auto-updates work" below) pushes an "Upgrade flake" commit most days, often re-locking `flake.lock` inputs unrelated to whatever you're changing. Editing on a stale base and then hand-updating `flake.lock` for your own change can silently drop that commit's updates — there's no merge conflict to flag it, since `flake.lock` edits are usually non-overlapping. Fetching first avoids reconstructing the merge after the fact.

## Changes for another host are tested on that host before they are committed

A change that affects only the home-server or only the 2018 MacBook is switched and tested on that machine before it is committed, because most behaviour (a button, a default app, the Dock) can only be checked there.
The checkouts are `/home/patate/tech/nix-config` on the home-server and `/Users/cyrilledru/Tech/nix-config` on the 2018 MacBook.

1. Edit here with the normal tools, and evaluate or build here where possible (for the home-server, the `--store ssh-ng://` build under "Remote machines").
2. Pull the target's checkout (`ssh <host> git -C <checkout> pull --ff-only`) so both sides share a base.
3. Send the diff: `git diff -- <paths> | ssh <host> git -C <checkout> apply -v`, with `dangerouslyDisableSandbox: true` since the pipe puts `ssh` back in the sandbox. If the target already holds part of the change, send a patch with only the new hunks rather than resetting its files.
4. The user runs `just switch` there, since `sudo` does not work over SSH, and tests. Some settings only take effect after a reboot (logind's, for instance).
5. Once the user confirms it works, commit and push from here, then `ssh <host> git -C <checkout> pull --ff-only --autostash`, which drops the now-identical uncommitted edits without discarding anything.

Don't leave a tested change uncommitted: each host's auto-update resets its own checkout to `main` (daily on the MacBooks, weekly on the home-server), and its rebuild reverts anything that was only switched from the user's checkout.

## How auto-updates work

There are two independent mechanisms.

**1. `flake.lock` updates (home-server).** A systemd timer in `hosts/home-server/flake-update.nix` runs `nix flake update` daily, a few minutes before the hosts' rebuilds, and pushes an "Upgrade flake" commit if anything changed. It runs as the `nix-flake-update` system account, in its own checkout under `/var/lib/nix-flake-update/`, and pushes over SSH with a deploy key that has write access to this repo only. The auto-update checkout cannot be shared, because its rebuild skips when HEAD has not moved. This advances the locked revs of `nixpkgs`, `nix-darwin`, `home-manager`, `homebrew-cask`, `homebrew-core`, etc. It does NOT touch inputs that are hardcoded to a specific tag or revision in `flake.nix`; the comment above each says why it is pinned. This used to be a scheduled GitHub Action; it moved to the server in October 2026 because GitHub had started running it 3 to 5 hours late, after the MacBooks had already rebuilt.

**The lock update runs as late as the rebuilds allow.** Homebrew's automated cask bumps, `claude-code` among them, mostly reach its main branch in the half hour before the rebuilds. A lock taken earlier misses that morning's releases, which then wait a day while claude-code shows its "Update available" banner. The gap only has to cover the update itself, which takes under a minute, so moving the rebuilds means moving the lock with them. The merge times behind this came from the `merged_at` of `claude-code` PRs in `Homebrew/homebrew-cask`; the merge commit's own date is when the merge queue built it, minutes earlier.

**The deploy key is created on the server, never in the repo.** On its first run the service generates `/var/lib/nix-flake-update/id_ed25519`, prints the public key to its journal and exits. Register it with `gh repo deploy-key add <file> --allow-write --title home-server` (public key from `ssh home-server.local journalctl -u nix-flake-update --no-pager`). Until then every run fails at the clone and notifies on Telegram. To rotate it or recover from a leak: delete the deploy key on GitHub, delete the file on the server (as root), run the service once, and register the new key.

**2. System rebuild (launchd / systemd, per host).** Defined in:
- `hosts/shared/darwin-auto-update.nix` (one module, imported by both MacBooks)
- `hosts/home-server/auto-update.nix`

| Host           | Schedule (exact time in the module)                 | Action                                                    |
|----------------|-----------------------------------------------------|-----------------------------------------------------------|
| MBP 2023, 2018 | launchd `StartCalendarInterval`, **daily**, early morning (machine-local time) | `git fetch && git reset --hard origin/main && darwin-rebuild switch` |
| home-server    | systemd `OnCalendar`, **weekly**, early morning | `git fetch && git reset --hard origin/main && nixos-rebuild switch`, then **reboots** (falls back to `boot` if `switchInhibitors` blocks) |

**The two cadences now differ.** The flake.lock update still re-locks `flake.lock` **daily**; the home-server only *applies* it **weekly**, and reboots afterwards. So the server can be up to a week behind the committed lock, and applies a week's accumulated input updates in one run. The MacBooks are still daily. The weekly cadence and the reboot exist together for one reason — see `agents/docs/home-server-session-decoupling.md` work item 4 — and changing either without the other reintroduces the bug.

**The auto-update script does NOT run `nix flake update`.** It only applies whatever `flake.lock` is committed in the repo. Tap revisions are therefore at most as fresh as the most recent "Upgrade flake" commit; a `homebrew-cask` rev tagged after that run is invisible to every host until the next one.

**A run that looks successful may have applied only half the config.** On the MacBooks, exit status 0 does not mean the run finished — the daemon can be killed mid-activation, silently skipping the Homebrew phase and home-manager. Check the log ends with `Update complete`, not `reloading service org.nixos.nix-auto-update`. See `agents/instructions/troubleshooting.md`.

**Each run reports the warnings it does not know about.** After the rebuild, the script sends on Telegram every warning in the rebuild's output that matches no entry of `hosts/shared/accepted-warnings.txt`, and it does so again after every later rebuild until the warning is fixed or accepted. To accept one, add an entry to that file and push: each host reads the list from the checkout it has just reset to `main`, so the entry takes effect on the run that pulls it. The filter is `hosts/shared/unknown-warnings.nix`. Why it works this way, and what it does not catch, is in `agents/docs/adr/0001-report-unknown-warnings-from-unattended-rebuilds.md`.

**To force an immediate update on every host:** run `just upgrade` locally, then commit and push `flake.lock`. Each host's daemon will pick the new commit up on its next scheduled run. To skip the wait, also run `just switch` (or the underlying `darwin-rebuild` / `nixos-rebuild switch`) on each host. `just upgrade` alone only fixes the machine you ran it on.

**Watch for pinned inputs in `flake.nix`.** The comment above each says why it is pinned and, for a workaround, when to drop it. `nix-homebrew.inputs.brew-src.url`, when present, pins the `brew` CLI ahead of the one nix-homebrew ships, to pick up a brew fix early. It must only ever point forward of nix-homebrew's own `brew-src` — an override *behind* it desyncs brew from the `bin/brew` wrapper nix-homebrew generates and breaks activation outright — so drop it as soon as nix-homebrew catches up. Read `agents/instructions/troubleshooting.md` → "formula unreadable / unknown DSL keyword" and "`key not found: \"HOMEBREW_ORIGINAL_BREW_FILE\"`" before adding or changing a `brew-src` override.

When upstream regressions force a temporary pin (commit-pinned `nixpkgs.url`, an explicit `inputs.<name>.url` override on a sub-flake, etc.), the pin should carry a comment above the line explaining what it works around and the trigger to drop it. Treat any pin as a workaround that needs removing — not as established configuration. To check whether a pin can now be removed, run `agents/scripts/flake-input-freshness.sh [input-name]` and verify the upstream issue tracked by the pin's comment is resolved. It checks the lock on `main`; after editing a pin or `flake.lock` locally, add `--local` to check the unpushed lock instead.

**When one nixpkgs package breaks evaluation or its build, pin that package, not its dependencies.** Add a separate nixpkgs input locked to the last revision the host applied (the `nixpkgs` rev in the `flake.lock` of the commit the host last switched to), pass its `legacyPackages` to home-manager through `extraSpecialArgs`, and take only that package from it. `nixpkgs-azure` in `flake.nix` is the worked example. The pinned package is then the exact store path the host already has and the binary cache serves, so the fix builds nothing. An overlay that changes the package's dependencies instead (holding a Python library back, say) changes every dependent derivation, which the cache has never built: azure-cli on 2026-10-21 meant a local rebuild of azure-cli and its Python closure, plus a flaky upstream test along the way. Before applying any fix, run `nix build --dry-run` on the host's configuration and read the "will be built" list: for a package fix it should hold only the profile and activation derivations (`home-manager-path`, `etc`, `activation-*`, `darwin-system-*`). A real package in that list means the fix has left the cache. The pin can go once the unpinned package is cached again, which `flake-input-freshness.sh` cannot tell: take its store path with `nix eval --raw .#darwinConfigurations.<host>.pkgs.<package>.outPath` and fetch `https://cache.nixos.org/<hash>.narinfo`, where 200 means cached and 404 means it would build locally.

**Pins also live outside `flake.nix`.** A local derivation under `hosts/<host>/pkgs/` that fetches a fixed URL + hash is a pin too, and a less visible one: `flake-input-freshness.sh` reads only `flake.lock`, so it cannot see these at all, and the nightly Action can never advance them. They go stale silently — the package simply stays at its pinned version forever, with no banner and no error. Enumerate them with `ls hosts/*/pkgs/`; each file's header comment states what it works around and the condition for reverting to the nixpkgs package.

No packages are pinned this way at present.

## Diagnostic scripts

Under `agents/scripts/`. Run from the repo root.

- `agents/scripts/cask-version-gap.sh <cask-name>` — prints the cask version locked by `flake.lock` on GitHub's `main` (what the hosts' auto-updates apply, so a stale local checkout cannot skew it, and it says when the local lock differs), the version `formulae.brew.sh` is currently advertising (this is the source claude-code's banner compares against), and the locally-installed version. Used to diagnose "Update available" banners and similar version-skew symptoms without manually curling raw.githubusercontent.com.
- `agents/scripts/flake-input-freshness.sh [--local] [input-name]` — reports each input's staleness against its upstream default branch via the GitHub commits API. It reads the `flake.lock` on GitHub's `main` (what the hosts' auto-updates apply, so a stale local checkout cannot inflate the numbers) and names the inputs where the local lock differs; `--local` reads the checkout's lock instead, for unpushed edits. With no input name scans every input; with one scans only that one. Useful to verify whether `nixpkgs` / `nix-homebrew` pins can be dropped, and to gauge how far behind the committed lock is overall.

Both scripts use only read-only public endpoints (GitHub and `formulae.brew.sh`), no auth required. Prefer running them over ad-hoc `curl`s to `raw.githubusercontent.com` or similar.

**Reproduce a daemon's environment from `env -i`, not from your own shell.** The agent's shell is an interactive login environment and exports variables that a launchd job or a daemon's child never has, `__NIX_DARWIN_SET_ENVIRONMENT_DONE` among them, which makes `/etc/zshenv` skip its `PATH` reset. A test run from that shell can pass while the daemon fails. Start from `env -i HOME=$HOME USER=$USER …` and add only what the daemon's launch agent or unit sets.

## Docs and the context hook point at code, never copy it

Do not restate a value that lives in code (a schedule, a version, a pin, a path) in `agents/instructions/`, `CLAUDE.md` or `.claude/hooks/inject-context.sh`. Name the file that defines it instead, and describe only what the code cannot say: the cadence, the reason, the constraint.
A copied value goes stale silently when the code changes, and the hook is the worst place for it: its text is injected as authoritative on every matching prompt. A stale "22:00 UTC" there once sent an auto-update diagnosis down the wrong path.

## Homebrew

Never run `brew tap`, `brew install`, `brew uninstall`, `brew bundle`, or `brew cleanup`. All Homebrew config (taps, brews, casks) is managed declaratively through nix-darwin. To add a package, modify the appropriate nix file (`brews.nix`, `casks.nix`) and apply via `just switch`. Read-only commands (`brew list`, `brew info`, `brew outdated`) are fine.

**This is mechanical, not stylistic, and the distinction matters because it rules out the exception you are about to propose.** nix-homebrew owns the prefix: `brew bundle` reconciles the installed set against the Brewfile generated from `brews.nix` / `casks.nix` on every activation, and `homebrew.onActivation.cleanup = "uninstall"` removes whatever is not declared there. A hand-installed formula therefore does not survive — the next `just switch`, or the next daily auto-update, reverts it. Installing by hand is **futile**, not merely off-book.

So there is no "deliberate one-off to escape a wedged state", no "just to unblock this switch", and no temporary hand-install to be tidied up later. If a package cannot be installed declaratively, the answer is to change the declaration or to accept that it is unavailable — never to reach for `brew install` and plan to reconcile afterwards. The same reasoning kills hand-repair of brew state: `brew link`, `brew reinstall --build-from-source`, and hand-edited symlinks under `/opt/homebrew/opt` are all writes that activation will undo, so a broken linkage gets worked around from the Nix side instead (see `agents/instructions/troubleshooting.md` for a worked example).

Casks declared with `greedy = true` (see `hosts/2023-macbook-pro/modules/apps/casks.nix`) tell `brew upgrade` not to skip casks that have `auto_updates true` or `version :latest` in their cask file — i.e. casks Homebrew would normally leave alone because the app handles updates itself. For a cask with a pinned `version "X.Y.Z"` (no `auto_updates`), `greedy` is effectively a no-op: the cask is upgraded whenever the locked `homebrew-cask` rev in `flake.lock` advances past the pinned version. `claude-code` falls in this category — `greedy = true` is set defensively but doesn't change behavior today.

## tmux session save/restore — removed

There is none. tmux-resurrect, tmux-continuum and tmux-assistant-resurrect were removed on 2026-09-05 once herdr took over the working set; `~/.tmux/` is gone too.

**MBP2023 has no tmux configuration at all.** `programs.tmux`, the `tm` alias and the oh-my-zsh `tmux` plugin were all removed on 2026-09-06, so `~/.config/tmux/` does not exist and gascity's servers run stock tmux rather than a themed one. The binary is still present because the gascity Homebrew formula declares `depends_on "tmux"` — it is a transitive dependency, never declared in `brews.nix`, so removing the Nix config could not and did not uninstall it. Do not add tmux to `brews.nix` to "fix" its absence from the declared list; that is the expected state.

herdr handles this itself — one server writes `~/.config/herdr/sessions/<session>/session.json` continuously and restores from it on start, resuming Claude panes into their conversations. See `agents/docs/herdr-trial-plan.md` §8.

**The gascity second-saver hazard is gone with it.** That failure existed because tmux sources its config for every server whatever the socket, so a `tmux -L gascity` server loaded its own resurrect + continuum and fought over the shared state directory. With no config to source at all, there is nothing to duplicate. The socket guards in `home.nix` were removed as part of the same change.

**Recovering lost sessions.** Transcripts live in `~/.claude/projects/<slug>/<session-id>.jsonl` and survive independently of any multiplexer — a lost pane is almost never lost work. Sessions started from Agent View are forks whose own IDs may have no transcript; their history is under the parent session in `~/.claude/jobs/<short-id>/` (`state.json` has `sessionId`, `intent`, and `cwd`). Check there before concluding a session is unrecoverable.

## gascity

`gc` is the gascity CLI (Homebrew brew from the `gastownhall/gascity` tap). The city lives at `~/Tech/pata-city`; its rigs are `~/Tech/Perso/cash22` and `~/Tech/Perso/pata-track` (`gc --city /Users/cyrilledru/Tech/pata-city rig list`). Not managed by this repo — but two things here exist because of it.

**The `gc` name collides with oh-my-zsh.** The git plugin aliases `gc` to `git commit -v`, shadowing the binary. gascity cannot yield the name: it bakes `gc` into the hook commands it injects into agent panes, and its completion registers as `#compdef gc`. `dotfiles/oh-my-zsh/plugins/gascity/` drops the alias and adds `gci` for git commit. **That plugin must stay LAST in the `oh-my-zsh.plugins` list** — plugins are sourced in array order, so listing it alphabetically (before `git`) lets the git plugin recreate the alias immediately afterwards. This is documented at <https://docs.gascity.com/getting-started/troubleshooting#oh-my-zsh-git-plugin-hides-gc>, though the doc's `$ZSH_CUSTOM`-loads-last claim holds for loose `.zsh` files, not for a named custom plugin.

**`bd` version skew used to cost CPU.** The Homebrew formula's unversioned `depends_on "beads"` lets `beads` drift ahead of the version `gc` was built against, which tripped gascity's strict `version_compat` gate and dropped it into fork-per-op mode — high CPU plus `✗ order-firing-current` in `gc doctor`. gascity v1.5.0 relaxes the gate; v1.4.2 and earlier do not. See `agents/instructions/troubleshooting.md` → "gascity burns CPU" before investigating; a plain `ps` snapshot will look innocent and mislead you.

**A gascity, Dolt or bd upgrade needs follow-up by hand.** Activation upgrades the formulae but does not touch the running city; the MacBook auto-update only reports on Telegram, after each rebuild, that the supervisor or the Dolt server still runs an old version (`hosts/shared/outdated-gascity.nix`). The supervisor keeps the old binary, and restarting it needs a `launchctl bootout` + `bootstrap`; a bd upgrade can leave the city's databases on an older schema that blocks `gc start`. Both are in `agents/instructions/troubleshooting.md`.

**Running `gc` from this repo.** Outside the city directory most commands fail with `not in a city directory`; pass `gc --city /Users/cyrilledru/Tech/pata-city …`, in that literal form, which is what `.claude/settings.json` allows without a prompt (`doctor`, `order check`, `rig list`, `session list`, `supervisor logs`). `gc start /Users/cyrilledru/Tech/pata-city` and `gc stop /Users/cyrilledru/Tech/pata-city` are allowed too: when the user says to start or stop the city, run them rather than handing them back. `gc *` and `tmux -L gascity *` are sandbox-excluded, because nearly every `gc` command writes to the city directory or talks to the supervisor's socket; a `python3 -c` loop that calls them is still sandboxed. The city's own beads carry the prefix `pc` and live in the `hq` Dolt database; `gc doctor` prints the Dolt port. `curl http://127.0.0.1:<port>/health`, on the HTTP API port `gc doctor` reports, shows the version the supervisor is actually running, which differs from `gc version` until the supervisor is restarted after an upgrade.

**It starts tmux servers on its own socket**, named by `[session].socket` in `city.toml`. This used to be hazardous — see "tmux session save/restore" above — but is now unremarkable, since tmux no longer loads any plugins.

Interaction is **not** via tmux any more, despite what older setups suggest. As of 1.3 the Mayor is a *skill* loadable from any agent (invoke as `@mayor` from Claude Code in a rig folder), not a session you attach to; 1.4 moved observation to `gc dashboard`, a web UI served by the supervisor. `gc session attach <name>` exists and is preferable to raw `tmux attach` (it resumes or restarts a dead session), but you should not need a terminal attached to gascity's socket at all.

**No order starts a Claude session.** The city's `city.toml` disables `mol-dog-stale-db`, the only order that dispatched a formula to an agent, with an `[[orders.overrides]]` entry whose comment says why and how to run the check by hand.
Every order left in `gc --city /Users/cyrilledru/Tech/pata-city order list` is an `exec` script, run by the supervisor without an agent.
A session in `gc --city /Users/cyrilledru/Tech/pata-city session list` is therefore one someone started.

**Beads and backup.** Issue data lives in Dolt databases under `~/Tech/pata-city/.beads/dolt/`, one per bead prefix: `hq` (the city's own, `pc`), `cash22` and `pt` (pata-track).
Adopting cash22 into the city on 2026-05-11 moved its data out of the cash22 git repo and added `.beads/*` to its `.gitignore`, which silently ended the GitHub backup that had been working.
**The JSONL archive is the only backup of all three databases.**
The supervisor runs gascity's `jsonl-export` exec order, which exports every database with `gc bd export` into `~/Tech/pata-city/.gc/runtime/packs/maintenance/jsonl-archive`, a git repo, and commits and pushes it to `github.com/patatepartie/pata-city-archive`.
A run in which nothing changed makes no commit, so the archive's log is sparser than the order's cooldown.
`gc --city /Users/cyrilledru/Tech/pata-city order history jsonl-export` lists the runs; the tested restore procedure is `~/Tech/pata-city/patate/docs/restore-beads.md`.

There is no other backup, by decision: `~/Tech/pata-city/patate/decisions/2026-11-28-jsonl-archive-is-the-only-beads-backup.md` and `2026-11-28-disable-local-dolt-backup.md` give the reasons.
- **No Dolt remotes.** `cash22` and `pt` used to push to their rig's GitHub repo; the remotes were removed, and the `refs/dolt/data` left on GitHub are a frozen copy that nothing updates.
  Don't run `bd dolt push`.
- **No local Dolt backup.** `mol-dog-backup` is disabled in `city.toml`, so `gc doctor` warns `rig:cash22:dolt-backup` and `rig:pata-track:dolt-backup`; that is expected, and its hint to register a backup is not to be followed.
  `gc doctor --fix` is safe to run despite it: the check has no fix (`CanFix` is false in `internal/doctor/checks_dolt_backup.go`), because gascity treats registering a backup as the operator's call.
- `export.auto` and `backup.enabled` are `false` in all three `.beads/config.yaml`.

The city's decisions are recorded in `~/Tech/pata-city/patate/decisions/`; read them before re-enabling an order the city's `city.toml` disables.

**`gc doctor`'s `events-log-size` warning needs no action.** It fires below the size at which gascity's built-in rotation (`[events.rotation]`, on by default) archives `.gc/events.jsonl` on its own, so the warning clears itself. Don't suggest truncating, moving or force-rotating the file: truncating breaks the event sequence numbering and a hand-moved archive is invisible to gascity's queries.

## Commit prefixes

Prefix commit titles based on which hosts are affected:
- **MBP2018** — 2018 MacBook Pro only
- **MBP2023** — 2023 MacBook Pro only
- **MBPs** — both MacBook Pros
- **HomeServer** — home server only
- No prefix — all hosts or host-agnostic changes

## Nix rebuild output

After any `just switch` or nix eval, report all warnings to the user — don't silently ignore them.

**Except the accepted ones, which must not be reported again.** They are listed in `hosts/shared/accepted-warnings.txt`, each with its reason; read that file before reporting. They are permanent facts about this setup, not new information; repeating them is noise. Do not raise them, and do not suggest migrations or workarounds for them unless explicitly asked.

That file is also what silences a warning in the unattended rebuilds (see "How auto-updates work"), so accepting a warning is one entry there, never a second list here.

One exception lives here and not in the file, because it is expected in a session and would be worth hearing about from an unattended run:

- `Git tree '...' is dirty` — expected whenever the working tree has uncommitted changes, which is normal mid-task.

Genuinely new warnings still get reported.

## New files must be `git add`ed before `just switch`

This flake is a git repo, so nix copies only **tracked** files into the store. A new file — a dotfile, an oh-my-zsh plugin, a script — that is still untracked (`??` in `git status`) is invisible to the build: `just switch` reports success and deploys nothing, and the symptom is a stale store path with the old contents. `git add` the new path first, then switch. Cost a confusing debugging detour on 2026-08-09 when a new plugin appeared not to load.

## Interpreting the write sandbox

Bash tool calls are sandboxed to a write allowlist that covers this repo and a few tool dirs; the Edit/Write tools are not bound by it. So in a directory outside the allowlist (e.g. `~/Tech/pata-city`) editing a file can succeed while `rm` on the same path fails with `Operation not permitted`. That asymmetry is the sandbox, not a permissions bug on disk — don't go hunting for one.

`~/.gc` is on the allowlist; the city directory itself deliberately is not, so gascity operations that write there prompt.

## Remote machines

Cannot run `sudo` over SSH to remote machines. When an operation needs sudo on the home server or the other MacBook, tell the user what command to run rather than attempting it.

The 2018 MacBook is reachable from the 2023 one as `Cyrils-2018-MacBook-Pro.local` (Remote Login, key-only, declared in `hosts/2018-macbook-pro/modules/remote-login.nix`). Everything in "SSH to home-server.local" below applies to it unchanged: plain unquoted form, no flags, hostname not IP. It answers only while awake; "Connect to server" in Finder on the 2023 wakes it.

**Checking that a home-server change builds, before pushing.** The 2023 MBP cannot build x86_64-linux, but it can evaluate it. First evaluate locally, in the sandbox, which catches evaluation errors:
```
nix eval --raw .#nixosConfigurations.home-server.config.system.build.toplevel.drvPath
```
Then build on the server without copying the tree: evaluation stays on the Mac, and only the derivations go to the server's store, which builds them.
```
nix build --no-link --print-out-paths --eval-store auto --store ssh-ng://home-server.local .#nixosConfigurations.home-server.config.system.build.toplevel
```
This needs `dangerouslyDisableSandbox: true`: nix spawns its own `ssh`, which the `ssh home-server.local *` exclusion does not match, so inside the sandbox `.local` does not resolve. `patate` is not a trusted user on the server, and that is fine, because `.drv` files are content-addressed and an untrusted user may add them without signatures. It works from the uncommitted tree, but like any flake build it sees only tracked files, so `git add` new files first. It writes nothing on the server outside the Nix store, so there is nothing to clean up. Don't copy the tree there with rsync instead: that also needs the sandbox off, sends gitignored files along, and leaves a directory to delete. The same command against the 2018 MBP (`.#darwinConfigurations.Cyrils-2018-MacBook-Pro.system`, `ssh-ng://Cyrils-2018-MacBook-Pro.local`) has not been tried.

## SSH to home-server.local

Two independent mechanisms govern these commands, with different symptoms. Do not confuse them: **quoting** affects approval prompts; **flags** affect sandboxing and therefore DNS resolution.

### Quoting → approval prompts (`permissions.allow`)

Use unquoted form for read-only SSH commands so auto-approval rules match:
```
ssh home-server.local journalctl -u foo --no-pager     # auto-approved
ssh home-server.local "journalctl -u foo --no-pager"   # prompts (quoted form breaks prefix match)
```
For commands requiring shell metacharacters on the remote side (`*`, `|`, `>`, `;`), quoted form is fine — the resulting prompt is intentional.

### Flags → sandbox, and hence name resolution (`sandbox.excludedCommands`)

**Use the hostname, not an IP.** `home-server.local` resolves via mDNS and works. Do not "fix" a resolution failure by switching to a raw IP — see the next paragraph for the actual cause.

**Never add flags to an `ssh home-server.local` invocation.** Keep it plain. Persistent options belong in `~/.ssh/config` under the existing `Host home-server.local` block, where the plain command picks them up.

Why: `.claude/settings.json` lists `ssh home-server.local *` in `sandbox.excludedCommands`, so matching commands run **outside** the sandbox, where mDNS works. A flag between `ssh` and the hostname (`ssh -o ConnectTimeout=10 home-server.local uptime`) no longer matches that glob, so the command runs *inside* the sandbox — where `.local` cannot resolve, because mDNSResponder is reachable only over a Unix socket and the sandbox permits only the Nix daemon socket. The result is `Could not resolve hostname home-server.local`.

This is a **sandbox** boundary, not a permissions one. The `Bash(ssh home-server.local ...)` entries under `permissions.allow` only suppress approval prompts and have no effect on resolution — adding more of them cannot fix this.

Two consequences worth internalising:
- `Could not resolve hostname home-server.local` from a Bash call is almost always this, not a network or server fault. Verify with `dangerouslyDisableSandbox: true` before drawing any conclusion about the machine.
- Do not "work around" it by switching to `192.168.0.17`. That treats a sandbox artifact as a network fact. On 2026-08-14/15 a self-inflicted `-o ConnectTimeout=10` produced a resolution failure that was then read as evidence the server was down, sending the session into a subnet scan and two successive wrong diagnoses.

**Do not conclude "the machine is off" from an unreachable host.** A genuinely unreachable box may simply be suspended — indistinguishable from absent over the network. Rule out the sandbox first (above), then check the previous boot's journal for `PM: suspend entry`. See `agents/instructions/troubleshooting.md` → "Home server unreachable after an auto-update".

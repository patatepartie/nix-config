{ pkgs }:

# Prints the gascity processes that still run another version than the one installed under the Homebrew prefix ($1).
pkgs.writeShellScript "outdated-gascity" ''
  set -euo pipefail
  export PATH="$PATH:/usr/sbin"

  prefix="$1"

  report_outdated() {
    local formula="$1" pattern="$2" installed pid running
    [ -L "$prefix/opt/$formula" ] || return 0
    installed=$(basename "$(readlink "$prefix/opt/$formula")")

    for pid in $(pgrep -f "$pattern" || true); do
      # lsof still gives the path of a binary that Homebrew has deleted since.
      running=$(lsof -a -p "$pid" -d txt -Fn 2>/dev/null | sed -n "s|^n$prefix/Cellar/$formula/\([^/]*\)/bin/.*|\1|p") || true
      if [ -n "$running" ] && [ "$running" != "$installed" ]; then
        echo "$formula: $running running, $installed installed"
      fi
    done
  }

  report_outdated gascity 'gc supervisor run$'
  report_outdated dolt '^dolt sql-server'
''

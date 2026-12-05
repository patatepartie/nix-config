{ pkgs }:

let
  script = pkgs.writeShellApplication {
    name = "git-nth";
    text = ''
      usage() {
        cat <<'EOF'
      Usage: git nth [--base <branch>] [--forget-base]
             git nth [--base <branch>] N [git-show args...]

      Lists the commits of the current branch, oldest first and numbered from 1,
      or runs git show on commit N. Merge commits are counted and marked.
      The base is the branch the commits are counted from; it is detected,
      or set with --base, which saves it in branch.<name>.nthBase.

        --base <ref>    use <ref> as the base and save it for this branch
        --forget-base   drop the saved base
        -h, --help      show this help
      EOF
      }

      die() {
        echo "git nth: $*" >&2
        exit 1
      }

      usage_error() {
        echo "git nth: $*" >&2
        usage >&2
        exit 2
      }

      resolves() {
        git rev-parse --verify --quiet "$1^{commit}" >/dev/null
      }

      is_local_branch() {
        git show-ref --verify --quiet "refs/heads/$1"
      }

      base_arg=""
      forget=0
      while [ $# -gt 0 ]; do
        case $1 in
          -h | --help)
            usage
            exit 0
            ;;
          --base)
            [ $# -ge 2 ] || usage_error "--base needs a ref"
            base_arg=$2
            shift 2
            ;;
          --forget-base)
            forget=1
            shift
            ;;
          *) break ;;
        esac
      done

      git rev-parse --git-dir >/dev/null 2>&1 || die "not a git repository"
      resolves HEAD || die "no commits yet"

      cur=$(git symbolic-ref --short --quiet HEAD || true)
      base=""
      how=""

      if [ "$forget" = 1 ] && [ -n "$cur" ]; then
        if git config --get "branch.$cur.nthBase" >/dev/null; then
          git config --unset "branch.$cur.nthBase" ||
            echo "git nth: warning: could not remove the saved base" >&2
        fi
      fi

      if [ -n "$base_arg" ]; then
        resolves "$base_arg" || die "'$base_arg' is not a commit"
        base=$base_arg
        how=given
        if [ -n "$cur" ]; then
          if git config "branch.$cur.nthBase" "$base_arg" 2>/dev/null; then
            how=saved
          else
            echo "git nth: warning: could not save the base, using it for this call only" >&2
          fi
        fi
      fi

      if [ -z "$base" ] && [ -n "$cur" ]; then
        saved=$(git config --get "branch.$cur.nthBase" || true)
        if [ -n "$saved" ] && resolves "$saved"; then
          base=$saved
          how=saved
        fi
      fi

      if [ -z "$base" ] && [ -n "$cur" ]; then
        first=$(git reflog show --format=%gs "refs/heads/$cur" 2>/dev/null | tail -n 1 || true)
        from=''${first#"branch: Created from "}
        if [ "$from" != "$first" ] && [ "$from" != HEAD ] && [ "$from" != "$cur" ] && is_local_branch "$from"; then
          base=$from
          how=reflog
        fi
      fi

      # Branches not containing HEAD, nearest first. A branch's first-parent
      # distance is the index of the first commit of HEAD's first-parent chain
      # that it contains, and containment only grows down the chain, so a
      # binary search over the chain finds the smallest distance exactly.
      if [ -z "$base" ]; then
        mapfile -t chain < <(git rev-list --first-parent HEAD)
        nearest() {
          git for-each-ref --format='%(refname:lstrip=2)' \
            --contains "''${chain[$1]}" --no-contains HEAD refs/heads
        }
        lo=0
        hi=$((''${#chain[@]} - 1))
        if [ -n "$(nearest "$hi")" ]; then
          while [ "$lo" -lt "$hi" ]; do
            mid=$(((lo + hi) / 2))
            if [ -n "$(nearest "$mid")" ]; then
              hi=$mid
            else
              lo=$((mid + 1))
            fi
          done
          tied=$(nearest "$lo")
          if grep -qx master <<<"$tied"; then
            base=master
          elif grep -qx main <<<"$tied"; then
            base=main
          else
            base=$(LC_ALL=C sort <<<"$tied" | head -n 1)
          fi
          how=guessed
        fi
      fi

      if [ -z "$base" ]; then
        for b in master main; do
          if [ "$b" != "$cur" ] && is_local_branch "$b"; then
            base=$b
            how=default
            break
          fi
        done
      fi

      [ -n "$base" ] || die "cannot tell which branch this one started from, pass --base <branch>"

      mapfile -t lines < <(git log --reverse --first-parent --no-color --no-show-signature \
        --format='%H%x1f%h%x1f%p%x1f%s' "$base..HEAD")
      total=''${#lines[@]}

      if [ $# -gt 0 ]; then
        [[ $1 =~ ^[0-9]+$ ]] || usage_error "'$1' is not a commit number"
        n=$((10#$1))
        [ "$n" -ge 1 ] || usage_error "commit numbers start at 1"
        shift
        if [ "$n" -gt "$total" ]; then
          echo "git nth: no commit $n: there are $total commits since $base ($how)" >&2
          exit 1
        fi
        sha=''${lines[n - 1]%%$'\x1f'*}
        exec git show "$sha" "$@"
      fi

      echo "base: $base ($how), change with: git nth --base <branch>"
      if [ "$total" -eq 0 ]; then
        echo "no commits since $base"
        exit 0
      fi
      width=''${#total}
      i=0
      for line in "''${lines[@]}"; do
        i=$((i + 1))
        IFS=$'\x1f' read -r _ short parents subject <<<"$line"
        read -ra parent_list <<<"$parents"
        marker=""
        if [ "''${#parent_list[@]}" -gt 1 ]; then
          marker=" [merge]"
        fi
        printf '%*d  %s%s  %s\n' "$width" "$i" "$short" "$marker" "$subject"
      done
      if [ "$total" -eq 1 ]; then
        echo "1 commit"
      else
        echo "$total commits"
      fi
    '';
  };

  completion = pkgs.writeTextDir "share/zsh/site-functions/_git-nth" ''
    #compdef git-nth

    _git-nth () {
      _arguments -S \
        '(--forget-base)--base[use and save the base branch]:branch:__git_heads_local' \
        '(--base)--forget-base[drop the saved base]' \
        '(- *)'{-h,--help}'[show usage]' \
        '1:commit number:' \
        '*:git show argument:_files'
    }

    _git-nth "$@"
  '';
in
pkgs.symlinkJoin {
  name = "git-nth";
  paths = [ script completion ];
}

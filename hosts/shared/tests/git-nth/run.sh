# Sourced by default.nix inside the test derivation, with git and git-nth on PATH.
ROOT=$PWD
export HOME=$ROOT/home
mkdir -p "$HOME"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

init() {
  mkdir -p "$ROOT/repos/$1"
  cd "$ROOT/repos/$1"
  git init -q -b "${2:-master}"
}
c() {
  echo "$1" > "f_$1"
  git add .
  git commit -q -m "$1"
}
sw() { git switch -q "$@"; }
merge() { git merge -q --no-ff -m "$1" "$2"; }
# Commit numbers, merge markers and subjects; the abbreviated SHA varies.
nth() { git nth "$@" 2>&1 | sed -E 's/^( *[0-9]+)  [0-9a-f]+/\1/'; }
nthrc() {
  local out rc=0
  out=$(git nth "$@" 2>&1) || rc=$?
  printf '%s\nexit %s\n' "$out" "$rc"
}
section() {
  echo "== $1"
}

section A
init A; c m1; c m2; sw -c feat; c f1; c f2; sw master; c m3; c m4; sw feat
nth

section B1
init B1; c m1; c m2; sw -c feat; c f1; sw master; c m3; sw feat; merge merge1 master; c f2; c f3; sw master; c m4; sw feat
nth

section B2
init B2; c m1; c m2; sw -c feat; c f1; sw master; c m3; sw feat; merge merge1 master; c f2; sw master; c m4; sw feat; merge merge2 master; c f3; sw master; c m5; sw feat
nth

section C0
init C0; c m1; sw -c feat1; c a1; c a2; sw -c feat2; c g1; c g2
nth

section C1
init C1; c m1; sw -c feat1; c a1; c a2; sw -c feat2; c g1; c g2; sw feat1; c a3; c a4; sw feat2
nth

section C2
init C2; c m1; sw -c feat1; c a1; c a2; sw -c feat2; c g1; c g2; sw feat1; c a3; sw feat2; merge mergeF1 feat1; c g3
nth

section C3
init C3; c m1; sw -c feat1; c a1; c a2; sw -c feat2; c g1; c g2; sw master; c m2; sw feat1; merge mergeM master; c a3; sw feat2; merge mergeF1 feat1; c g3
nth

section D1
init D1; c m1; git branch fix-x; c m2; c m3; sw -c feat; c f1; c f2; sw master; c m4; c m5; sw feat
nth

section D2
init D2; c m1; c m2; c m3; git branch old; sw -c feat; c f1; c f2; sw master; c m4; c m5; sw feat
nth

section E1
init E1; c m1; c m2; git branch sib; sw -c feat; c f1; c f2; c f3; sw master; c m3; sw feat
nth

section E2
init E2; c m1; c m2; sw -c sib; c s1; sw master; sw -c feat; c f1; c f2; c f3; sw master; c m3; sw feat
nth

section G1
init G1; c m1; c m2; c m3; sw -c newb
nth

section G3
init G3; c m1; sw -c feat1; c a1; c a2; sw master; c m2; sw -c newb feat1
nth

section I
init I main; c m1; c m2; sw -c feat; c f1; c f2; sw main; c m3; sw feat
nth

section J1
init J1; c m1; c m2; sw -c topic; c t1; c t2; c t3; sw master; sw -c feat; c f1; merge mergeT topic; c f2; sw master; c m3; sw feat
nth

section "saved base, then forget"
init S; c m1; sw -c feat1; c a1; sw -c feat2; c g1; c g2
nth --base master
git config --get branch.feat2.nthBase
nth
nth --forget-base
git config --get branch.feat2.nthBase || echo "no saved base"
nth

section "saved base survives a rename"
git nth --base master > /dev/null
git branch -m renamed
git config --get branch.renamed.nthBase
nth

section "base that is not a commit"
nthrc --base nonsense

section "out of range and bad numbers"
init R; c m1; sw -c feat; c f1; c f2
nthrc 3
nthrc 0
nthrc abc
nthrc -1

section "show arguments"
git nth 2 --stat --format=%s
git nth 1 -w --format=%s --no-patch
git nth --base master 2 --format=%s --no-patch

section "detached HEAD"
init H; c m1; sw -c feat; c f1; c f2
git switch -q --detach
nth

pgrep() {
  [ -z "${STOPPED:-}" ] || return 1
  case "$2" in
    *supervisor*) echo 101 ;;
    *dolt*) echo 102 ;;
  esac
}

lsof() {
  case "$3" in
    101) printf 'p101\nftxt\nn%s\nftxt\nn/usr/lib/dyld\n' "$prefix/Cellar/gascity/$GASCITY/bin/gc" ;;
    102) printf 'p102\nftxt\nn%s\nftxt\nn/usr/lib/dyld\n' "$prefix/Cellar/dolt/$DOLT/bin/dolt" ;;
  esac
}

export -f pgrep lsof

prefix=$PWD/prefix
mkdir -p "$prefix/opt"

GASCITY=1.5.2 DOLT=2.8.2 "$outdatedGascity" "$prefix" > not-installed.txt
diff -u /dev/null not-installed.txt

ln -s ../Cellar/gascity/1.5.3 "$prefix/opt/gascity"
ln -s ../Cellar/dolt/2.8.4 "$prefix/opt/dolt"

GASCITY=1.5.2 DOLT=2.8.2 "$outdatedGascity" "$prefix" > outdated.txt
diff -u "$expected" outdated.txt

GASCITY=1.5.3 DOLT=2.8.4 "$outdatedGascity" "$prefix" > current.txt
diff -u /dev/null current.txt

STOPPED=1 "$outdatedGascity" "$prefix" > stopped.txt
diff -u /dev/null stopped.txt

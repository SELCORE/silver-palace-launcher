#!/bin/bash
# Putting things right after a change of Wine was cut off: the Swift side (core/WineRecovery.swift) and the shell side have to
# leave the very same files, from every mix of folders a cut can leave behind. Then the Swift side itself is killed at each of
# its file commands (linux, strace) and has to finish the next time. Temp folders, no Wine.
#   test/wine-recovery.sh      CORE_FILE=<silvercore>   STEP=<n> only every n-th state
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
if [ -z "${CORE_FILE:-}" ] && ! command -v swiftc >/dev/null 2>&1; then
  if [ -n "${CI:-}" ] || [ "$(uname)" = Darwin ]; then echo "FAIL no swiftc here"; exit 1; fi
  echo "skipped: no swiftc here, CI runs it"; exit 0
fi
if [ -z "${PART:-}" ]; then   # in four parts at once
  out="$(mktemp -d)"; core="${CORE_FILE:-$out/silvercore}"; rc=0
  [ -n "${CORE_FILE:-}" ] || STRICT=1 ./build-core.sh "$core" || { echo "FAIL core/ doesn't build"; exit 1; }
  for p in 0 1 2 3; do PART=$p CORE_FILE="$core" "$0" > "$out/$p.txt" 2>&1 & eval "p$p=$!"; done
  for p in 0 1 2 3; do eval "wait \$p$p" || rc=1; cat "$out/$p.txt"; done
  rm -rf "$out"; [ $rc = 0 ] && echo "all parts passed" || echo "FAILED"; exit $rc
fi
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/user" SILVER_HOME="$T/a home"; mkdir -p "$HOME"; unset SILVER_CORE SILVER_UI
cp "$CORE_FILE" "$T/silvercore"
./test/one-file.sh --lib > "$T/lib.sh"
H="$SILVER_HOME"; C="$H/prefix/drive_c"; PASS=0 FAIL=0
tree() { perl -MFile::Find -e 'chdir $ARGV[0] or exit; my @o; find({no_chdir => 1, wanted => sub { my $f = $_; if (-d $f && !-l $f) { push @o, "$f/" } else { my $t = ""; if (open(my $h, "<", $f)) { local $/; $t = <$h> // "" } $t =~ s/\n/ | /g; push @o, "$f: $t" } }}, "."); print map { "$_\n" } sort @o' "$H"; }
put() { mkdir -p "$1/deep/er"; echo "$2" > "$1/name"; echo "$2" > "$1/deep/er/file"; }   # <folder> <what it is>
state() { # <record> <wine old previous, like 101> <environment> <shader folders>
  rm -rf "$H"; mkdir -p "$C" "$H/cache"
  case "$1" in none) ;; *) printf '%s\n' "$1" > "$H/.runtime-swap" ;; esac
  case "$2" in 1??) put "$H/wine" new ;; esac; case "$2" in ?1?) put "$H/.runtime-old" old ;; esac; case "$2" in ??1) put "$H/wine-previous" previous ;; esac
  echo now > "$H/prefix/system.reg"; echo x > "$H/prefix/.update-timestamp"; echo x > "$H/prefix/.silver-applied"
  case "$3" in *w*) put "$C/windows" now ;; esac; case "$3" in *a*) put "$C/windows.arm64" aside ;; esac; case "$3" in *n*) put "$C/windows.new" new ;; esac
  case "$3" in *d*) put "$C/windows.drop" dropped ;; esac; case "$3" in *r*) echo aside > "$H/prefix/system.reg.arm64" ;; esac
  # A: the Windows folder is an arm64 one, b: the one from before is still there, B: the previous Wine is arm64 too
  case "$3" in *A*) put "$C/windows" arm64; mkdir "$C/windows/system32"; { head -c 60 /dev/zero; printf '\100\0\0\0PE\0\0\144\252'; } > "$C/windows/system32/kernel32.dll" ;; esac
  case "$3" in *b*) put "$H/prefix-before-arm64/windows" before; echo before > "$H/prefix-before-arm64/system.reg" ;; esac
  case "$3" in *B*) [ ! -d "$H/wine-previous" ] || printf 'name=x\narch=arm64\n' > "$H/wine-previous/.silver-wine" ;; esac
  case "$4" in *k*) put "$H/cache/kosmickrisp" now ;; esac; case "$4" in *o*) put "$H/cache/kosmickrisp.old" old ;; esac
  case "$4" in *s*) for d in wine wine-previous; do [ ! -d "$H/$d" ] || { mkdir -p "$H/$d/lib/external"; echo same > "$H/$d/lib/external/libvulkan_kosmickrisp.dylib"; }; done ;; esac   # s: both have the same driver
}
# <shell|only> <Wine runs, 0|1>  the same function main calls, in a process of its own like there
recover() { SILVER_CORE="$1" RUNS="$2" /bin/bash -c '. "$1"; SELF_DIR="${1%/*}"; change_marked() { return 1; }; prefix_stop() { :; }; wine_running() { [ "$RUNS" = 1 ]; }; RUNTIME_OWNER="- -"; runtime_recover' _ "$T/lib.sh" 2>/dev/null; }

echo "== every mix of what can be there"
n=0
for rec in none prefix "prefix 0 arm64 77 x.sh 0" "swap 1 x86_64 77 x.sh 1" "swap 0" "fit 1 none 77 x.sh 0" "return 0 arm64 77 x.sh 0" "" "??? 1 2 3 4 1"; do
  for f in 000 001 010 011 100 101 110 111; do for env in w wa ar wnar wd anr A Ab Aba AbB; do for kk in - k o ko ks; do for runs in 0 1; do
    n=$((n + 1)); [ $((n % (4 * ${STEP:-1}))) = "$PART" ] || continue
    state "$rec" $f $env $kk; recover shell $runs; a=$?; tree > "$T/a"
    state "$rec" $f $env $kk; recover only $runs; b=$?; tree > "$T/b"
    if cmp -s "$T/a" "$T/b" && [ $((a != 0)) = $((b != 0)) ]; then PASS=$((PASS + 1)); else
      FAIL=$((FAIL + 1)); [ $FAIL -gt 8 ] || { echo "  FAIL record '$rec', wine/old/previous $f, environment $env, shaders $kk, Wine runs $runs: exit $a and $b"; diff "$T/a" "$T/b" | head -6; }; fi
  done; done; done; done
done
echo "  $n mixes"

sorts=("prefix|100|wnar|k" "prefix|100|ar|-" "swap 1 arm64 7 x 1|010|war|o" "swap 1 x86_64|010|w|o" "swap 1 x86_64|110|w|-" "return 0 x86_64 7 x 0|001|wa|o" "return 0 x86_64|100|war|o" "return 0 arm64|010|w|-" "return 0 x86_64|110|wd|o" "return 0 arm64|101|Ab|k" "return 0 arm64|101|Aba|k" "return 0 arm64|111|A|ko")
settled() { tree | grep -av '\.tmp\.'; }
if [ "$PART" = 1 ]; then
  echo "== the shell side killed at each mv and rm, then run again"
  mkdir "$T/bin"; kills=0
  for c in mv rm; do printf '#!/bin/bash\nn=$(($(cat "%s") + 1)); echo $n > "%s"; [ $n != "$(cat "%s")" ] || { kill -9 $PPID; exit 1; }\nexec %s "$@"\n' "$T/n" "$T/n" "$T/at" "$(command -v $c)" > "$T/bin/$c"; chmod +x "$T/bin/$c"; done
  for s in "${sorts[@]}"; do
    IFS='|' read -r rec f env kk <<< "$s"
    state "$rec" "$f" "$env" "$kk"; recover shell 0; settled > "$T/a"
    for ((k = 1; k < 40; k++)); do
      state "$rec" "$f" "$env" "$kk"; echo 0 > "$T/n"; echo $k > "$T/at"
      ( PATH="$T/bin:$PATH" recover shell 0 ) >/dev/null 2>&1; [ "$(cat "$T/n")" -ge $k ] || break
      kills=$((kills + 1)); recover shell 0; settled > "$T/b"
      if cmp -s "$T/a" "$T/b"; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); echo "  FAIL '$s' killed at $k"; diff "$T/a" "$T/b" | head -6; fi
    done
  done
  if [ $kills -ge 30 ]; then PASS=$((PASS + 1)); echo "  killed $kills times"; else FAIL=$((FAIL + 1)); echo "  FAIL only $kills kills happened"; fi
fi
if [ "$PART" = 0 ] && command -v strace >/dev/null 2>&1; then
  echo "== killed at each file command, then run again"
  facts="$(/bin/bash -c '. "$1"; echo "$CORE_CONTRACT"' _ "$T/lib.sh")"; facts="contract=$facts"$'\037'"only_look=0"$'\037'"home=$H"$'\037'"wine_running=0"$'\037'"owner=- -"$'\037'"keep=0"
  kills=0
  for s in "${sorts[@]}"; do
    IFS='|' read -r rec f env kk <<< "$s"
    state "$rec" "$f" "$env" "$kk"; SILVER_FACTS="$facts" "$T/silvercore" recover-wine 2>/dev/null; want=$?; settled > "$T/a"
    for ((k = 1; k < 60; k++)); do
      state "$rec" "$f" "$env" "$kk"
      SILVER_FACTS="$facts" strace -qq -o /dev/null -e trace=rename,renameat,renameat2,unlink,unlinkat,rmdir -e inject=rename,renameat,renameat2,unlink,unlinkat,rmdir:signal=KILL:when=$k "$T/silvercore" recover-wine >/dev/null 2>&1; rc=$?
      [ $rc -ge 128 ] || break
      kills=$((kills + 1))
      SILVER_FACTS="$facts" "$T/silvercore" recover-wine 2>/dev/null; rc=$?; settled > "$T/b"
      if [ $rc = "$want" ] && cmp -s "$T/a" "$T/b"; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); echo "  FAIL '$s' killed at $k: exit $rc"; diff "$T/a" "$T/b" | head -6; fi
    done
  done
  if [ $kills -ge 30 ]; then PASS=$((PASS + 1)); echo "  killed $kills times"; else FAIL=$((FAIL + 1)); echo "  FAIL only $kills kills happened"; fi
fi
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]

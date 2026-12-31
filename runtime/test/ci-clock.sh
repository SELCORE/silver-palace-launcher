#!/bin/bash
# ci-clock.sh <wine folder>: do waits and timers go on when the system clock is set back or ahead by an hour while they run (sp-clock.c)?
# The clock is only changed for this Wine (ci-clock.c). Linux only, in a throwaway prefix. Exit code 0 = all fine.
set -uo pipefail
[ "$(uname)" = Linux ] || { echo "linux only" >&2; exit 2; }
HERE="$(cd "$(dirname "$0")" && pwd)"; WINE="$1/bin/wine"; SERVER="$1/bin/wineserver"
[ -x "$WINE" ] || { echo "no Wine in $1"; exit 2; }
TMP="$(mktemp -d)"; export WINEPREFIX="$TMP/prefix" WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml=;winemac.drv,winex11.drv="
trap '"$SERVER" -k 2>/dev/null; "$SERVER" -w 2>/dev/null; rm -rf "$TMP"' EXIT
gcc -O2 -Wall -shared -fPIC -o "$TMP/ci-clock.so" "$HERE/ci-clock.c" -ldl || exit 2
x86_64-w64-mingw32-gcc -O2 -Wall -static -o "$TMP/sp-clock.exe" "$HERE/sp-clock.c" -lwinmm -lsynchronization || exit 2
"$WINE" wineboot -i; "$SERVER" -w
failed=0
for way in stay BACK AHEAD; do
  echo "== clock: $way"
  env "CLOCK_$way=$TMP/$way" LD_PRELOAD="$TMP/ci-clock.so" "$WINE" "$TMP/sp-clock.exe" "Z:$TMP/$way" > "$TMP/out" || failed=1
  tr -d '\r' < "$TMP/out" | sed 's/^/   /'
  "$SERVER" -k; "$SERVER" -w
done
[ $failed = 0 ] && echo "all fine" || { echo "not fine"; exit 1; }

#!/bin/bash
# ci-padfreeze.sh <wine folder>: a connected pad must not stop a game's main thread, not even one whose rumble never comes back
# (sp-padfreeze.c, silver_pad_rumble). Pads without hardware: sp-fakepad.c. Linux only, in a throwaway prefix, needs patchelf.
# Exit code 0 = all fine.
set -uo pipefail
[ "$(uname)" = Linux ] || { echo "linux only" >&2; exit 2; }
HERE="$(cd "$(dirname "$0")" && pwd)"; WINE="$1/bin/wine"; SERVER="$1/bin/wineserver"
[ -x "$WINE" ] || { echo "no Wine in $1"; exit 2; }
TMP="$(mktemp -d)"; export WINEPREFIX="$TMP/prefix" WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml=;winemac.drv,winex11.drv="
trap '"$SERVER" -k 2>/dev/null; "$SERVER" -w 2>/dev/null; rm -rf "$TMP"' EXIT
real="$(ldconfig -p | awk '/libSDL2-2.0.so.0 .*x86-64/ { print $NF; exit }')"
[ -n "$real" ] || { echo "no SDL2"; exit 2; }
mkdir "$TMP/sdl"; cp "$real" "$TMP/sdl/libSDL2-real.so"; patchelf --set-soname libSDL2-real.so "$TMP/sdl/libSDL2-real.so" || exit 2
# shellcheck disable=SC2016
gcc -Wall -shared -fPIC -Wl,-soname,libSDL2-2.0.so.0 -o "$TMP/sdl/libSDL2-2.0.so.0" "$HERE/sp-fakepad.c" "$TMP/sdl/libSDL2-real.so" -Wl,-rpath,'$ORIGIN' || exit 2
x86_64-w64-mingw32-gcc -O2 -Wall -static -o "$TMP/sp-padfreeze.exe" "$HERE/sp-padfreeze.c" -luser32 || exit 2
"$WINE" wineboot -i; "$WINE" reg add 'HKCU\Software\Wine\Drivers' /v Graphics /d null /f >/dev/null; "$SERVER" -k; "$SERVER" -w
echo 1 > "$TMP/pads"; export LD_LIBRARY_PATH="$TMP/sdl" SP_FAKEPAD="$TMP/pads" SP_FAKEPAD_MOVE=1 SP_FAKEPAD_RUMBLE_LOG="$TMP/rumbles"
run() { # <rumble ms> [name=value]  prints what the test says, a main thread that stands still never ends it
  : > "$TMP/rumbles"
  env SP_FAKEPAD_RUMBLE_MS="$1" "${2:-X=}" timeout 20 "$WINE" "$TMP/sp-padfreeze.exe" 5 2>&1 | tr -d '\r' | grep -v ready
  "$SERVER" -k; "$SERVER" -w
}
bad=0
for ms in 0 20 600000; do
  out="$(run $ms)"; echo "rumble $ms ms: $out"
  case "$out" in *STUCK*|"") bad=1 ;; "pads 1 "*) ;; *) echo "no pad, nothing was tested"; bad=1 ;; esac
  [ $ms = 600000 ] || [ "$(tail -1 "$TMP/rumbles")" = "0 0" ] || { echo "the pad was left rumbling"; bad=1; }
done
out="$(run 600000 WINE_SILVER_PAD_RUMBLE=0)"; echo "the old way, it has to get stuck: $out"
case "$out" in *"STUCK in set"*) ;; *) echo "the test doesn't notice a stuck pad"; bad=1 ;; esac
[ $bad = 0 ] && echo "all fine" || { echo "not fine"; exit 1; }

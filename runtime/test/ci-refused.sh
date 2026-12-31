#!/bin/bash
# ci-refused.sh <wine folder>: a socket whose connection was refused says so and tries again, on a system that never lets it, as macOS
# does (ci-refused.c). Linux only, in a throwaway prefix. Exit code 0 = all fine.
set -uo pipefail
[ "$(uname)" = Linux ] || { echo "linux only" >&2; exit 2; }
HERE="$(cd "$(dirname "$0")" && pwd)"; WINE="$1/bin/wine"; SERVER="$1/bin/wineserver"
[ -x "$WINE" ] || { echo "no Wine in $1"; exit 2; }
TMP="$(mktemp -d)"; export WINEPREFIX="$TMP/prefix" WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml=;winemac.drv,winex11.drv="
trap '"$SERVER" -k 2>/dev/null; "$SERVER" -w 2>/dev/null; rm -rf "$TMP"' EXIT
gcc -O2 -Wall -shared -fPIC -o "$TMP/ci-refused.so" "$HERE/ci-refused.c" -ldl || exit 2
x86_64-w64-mingw32-gcc -O2 -Wall -static -o "$TMP/sp-netstorm.exe" "$HERE/sp-netstorm.c" -lws2_32 -lmswsock || exit 2
"$WINE" wineboot -i; "$SERVER" -w
LD_PRELOAD="$TMP/ci-refused.so" timeout 120 "$WINE" "$TMP/sp-netstorm.exe" 20 4 1 refused,again,late | tr -d '\r'
[ "${PIPESTATUS[0]}" = 0 ] && echo "all fine" || { echo "not fine"; exit 1; }

#!/bin/bash
# Builds dxmt-fixes.cpp (needs mingw-w64) and runs it in a Wine folder with a prefix of its own.
# usage: dxmt-fixes.sh <wine folder> [test [times]]
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
wine="$(cd "${1:?usage: dxmt-fixes.sh <wine folder> [test [times]]}" && pwd)"; shift
tmp="$(mktemp -d "${TMPDIR:-/tmp}/dxmt-fixes.XXXXXX")"
export WINEPREFIX="$tmp/prefix" WINEDEBUG="${WINEDEBUG:--all}" WINEDLLOVERRIDES="mscoree,mshtml="
export DYLD_FALLBACK_LIBRARY_PATH="$wine/lib:/usr/lib" ROSETTA_ADVERTISE_AVX=1
export DXMT_SHADER_CACHE_PATH="$tmp" DXMT_LOG_PATH="${DXMT_LOG_PATH:-none}"
trap '"$wine/bin/wineserver" -k 2>/dev/null || true; rm -rf "$tmp"' EXIT
x86_64-w64-mingw32-g++ -O2 -Wall -static -o "$tmp/dxmt-fixes.exe" "$here/dxmt-fixes.cpp" -ld3d11 -ldxguid
"$wine/bin/wine" wineboot -i >/dev/null 2>&1
"$wine/bin/wine" reg add 'HKCU\Software\Wine\WineDbg' /v ShowCrashDialog /t REG_DWORD /d 0 /f >/dev/null 2>&1
"$wine/bin/wine" "$tmp/dxmt-fixes.exe" "$@"

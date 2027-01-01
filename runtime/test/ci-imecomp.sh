#!/bin/bash
# ci-imecomp.sh <wine> <fixed msctf.dll> <folder for logs>: types korean, japanese and chinese with the Mac's own input methods into
# ci-imecomp.exe, with the msctf.dll this Wine has and with the fixed one. Picks input sources, so not for a Mac somebody uses.
set -uo pipefail
WINE="$1"; FIXED="$2"; LOGS="$3"; HERE="$(cd "$(dirname "$0")" && pwd)"; LIB="${WINE%/bin/wine}/lib"; failed=0
mkdir -p "$LOGS"; [ -x ./ci-inputsource ] || clang -o ci-inputsource "$HERE/ci-inputsource.c" -framework Carbon
export DYLD_FALLBACK_LIBRARY_PATH="$LIB:/usr/lib"
dll="$(find "$LIB" -path '*x86_64-windows/msctf.dll')"; [ -f "$dll" ] || { echo "no msctf.dll in $LIB"; exit 2; }
cp "$dll" "$LOGS/old.dll"

typed() { # <name> <keys> <text as hex> -> exit code of the program
  local pid i=60
  WINEDEBUG=+imm,+msctf "$WINE" ci-imecomp.exe "$2" "$3" > "$LOGS/$1.txt" 2> "$LOGS/$1.trace" & pid=$!
  sleep 3   # the input method only talks to the app in front, and a program started from a script isn't
  osascript -e "tell application \"System Events\" to set frontmost of (first process whose unix id is $pid) to true" || echo "could not bring $1 to the front"
  sleep 1; echo "in front: $(lsappinfo info -only name "$(lsappinfo front)")"
  sleep 5; screencapture -x "$LOGS/$1.png" || true
  while kill -0 $pid 2>/dev/null && [ $i -gt 0 ]; do sleep 1; i=$((i - 1)); done
  [ $i -gt 0 ] || { echo "no end in sight, killed"; kill $pid; }
  wait $pid
}
try() { # <name> <input source> <parent source> <keys> <text as hex>
  local rc
  ./ci-inputsource "$3" "$2"
  cp "$LOGS/old.dll" "$dll"; typed "$1-old" "$4" "$5"; rc=$?; sed 's/^/    /' "$LOGS/$1-old.txt"
  [ $rc = 1 ] && echo "ok    $1, old msctf.dll: fails as in the game" || { echo "BAD   $1, old msctf.dll: exit code $rc, should be 1"; failed=1; }
  cp "$FIXED" "$dll"; typed "$1-new" "$4" "$5"; rc=$?; sed 's/^/    /' "$LOGS/$1-new.txt"
  [ $rc = 0 ] && echo "ok    $1, fixed msctf.dll" || { echo "BAD   $1, fixed msctf.dll: exit code $rc"; failed=1; }
}
KO=com.apple.inputmethod.Korean JA=com.apple.inputmethod.Kotoeri.RomajiTyping ZH=com.apple.inputmethod.SCIM
try korean $KO.2SetKorean $KO GKSRMF_ d55cae000020
try korean-backspace $KO.2SetKorean $KO GKS\<_ d5580020
try japanese $JA.Japanese $JA KANA! 304b306a
try chinese $ZH.ITABC $ZH NI_ 4f60
cp "$LOGS/old.dll" "$dll"; rm "$LOGS/old.dll"
exit $failed

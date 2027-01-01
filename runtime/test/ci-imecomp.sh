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
  sleep 4   # the input method only talks to the app in front, and a program started from a script isn't
  osascript -e "tell application \"System Events\" to set frontmost of (first process whose unix id is $pid) to true" || echo "could not bring $1 to the front"
  sleep 1; echo "in front: $(lsappinfo info -only name "$(lsappinfo front)")"
  sleep 5; screencapture -x "$LOGS/$1.png" || true
  while kill -0 $pid 2>/dev/null && [ $i -gt 0 ]; do sleep 1; i=$((i - 1)); done
  [ $i -gt 0 ] || { echo "no end in sight, killed"; kill $pid; }
  wait $pid
}
one() { # <name> <old|new> <exit code it should have> <keys> <text as hex>
  local rc
  if [ "$2" = old ]; then cp "$LOGS/old.dll" "$dll"; else cp "$FIXED" "$dll"; fi
  typed "$1-$2" "$4" "$5"; rc=$?; sed 's/^/    /' "$LOGS/$1-$2.txt"
  [ $rc = "$3" ] && { echo "ok    $1, $2 msctf.dll: exit code $rc"; return; }
  echo "BAD   $1, $2 msctf.dll: exit code $rc, should be $3"; failed=1
  grep -E 'post_ime_update|im_set_text|ImeProcessKey himc|NotifyIME|SetOpenStatus|ImmAssociate' "$LOGS/$1-$2.trace" | cut -c1-170 | tail -50 | sed 's/^/      /'
}
try() { # <name> <input source> <parent source> <keys> <text as hex>
  ./ci-inputsource "$3" "$2"
  one "$1" old 1 "$4" "$5"; one "$1" new 0 "$4" "$5"
}
KO=com.apple.inputmethod.Korean JA=com.apple.inputmethod.Kotoeri.RomajiTyping ZH=com.apple.inputmethod.SCIM
try korean $KO.2SetKorean $KO GKSRMF_ d55cae000020
one korean-again new 0 GKSRMF_ d55cae000020
one korean-again-2 new 0 GKSRMF_ d55cae000020
try korean-backspace $KO.2SetKorean $KO GKS\<_ d5580020
try japanese $JA.Japanese $JA KANA! 304b306a
try chinese $ZH.ITABC $ZH NI_ 4f60
cp "$LOGS/old.dll" "$dll"; rm "$LOGS/old.dll"
exit $failed

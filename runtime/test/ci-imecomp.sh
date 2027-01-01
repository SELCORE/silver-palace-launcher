#!/bin/bash
# ci-imecomp.sh <wine> <folder with the fixed msctf.dll and imm32.dll> <folder for logs>: types korean, japanese and chinese with the
# Mac's own input methods into ci-imecomp.exe, with the two files this Wine has and with the fixed ones. Picks input sources, so not for a Mac somebody uses.
set -uo pipefail
WINE="$1"; FIXED="$2"; LOGS="$3"; HERE="$(cd "$(dirname "$0")" && pwd)"; LIB="${WINE%/bin/wine}/lib"; failed=0
mkdir -p "$LOGS"; [ -x ./ci-inputsource ] || clang -o ci-inputsource "$HERE/ci-inputsource.c" -framework Carbon
export DYLD_FALLBACK_LIBRARY_PATH="$LIB:/usr/lib"
dlls="$(dirname "$(find "$LIB" -path '*x86_64-windows/msctf.dll')")"; OLD="$(mktemp -d)"
use() { cp "$1/msctf.dll" "$1/imm32.dll" "$2/" || exit 2; }   # <from> <to>
use "$dlls" "$OLD"
"$WINE" reg add 'HKCU\Software\Wine\Mac Driver' /v ImeFallback /d y /f > /dev/null   # the launcher's game_hangul

front() { # <pid>: the input method only talks to the app in front, and a program started from a script isn't. The first start takes a while
  local i
  for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
    osascript -e "tell application \"System Events\" to set frontmost of (first process whose unix id is $1) to true" 2>/dev/null && return; sleep 0.5
  done
  echo "could not bring it to the front"
}
typed() { # <name> <keys> <text as hex> [ms] -> exit code of the program
  local pid i=90
  WINEDEBUG=+imm,+msctf "$WINE" ci-imecomp.exe "${@:2}" > "$LOGS/$1.txt" 2> "$LOGS/$1.trace" & pid=$!
  front $pid; sleep 1; echo "in front: $(lsappinfo info -only name "$(lsappinfo front)")"
  [ -z "${SWITCH:-}" ] || { ./ci-inputsource "$SWITCH"; osascript -e 'tell application "Finder" to activate'; sleep 1; front $pid; }   # switched after the game has started
  if [ -n "${PRESS:-}" ]; then
    until grep -q '^outside' "$LOGS/$1.txt" || ! kill -0 $pid 2>/dev/null; do sleep 0.2; done
    osascript -e "tell application \"System Events\"" -e "repeat with k in {$PRESS}" -e "key code k" -e "delay 0.15" -e "end repeat" -e "end tell"
  fi
  while kill -0 $pid 2>/dev/null && [ $i -gt 0 ]; do sleep 1; i=$((i - 1)); done
  [ $i -gt 0 ] || { echo "no end in sight, killed"; kill $pid; }
  wait $pid
}
one() { # <name> <old|new> <exit code it should have> <keys> <text as hex> [ms]
  local rc
  if [ "$2" = old ]; then use "$OLD" "$dlls"; else use "$FIXED" "$dlls"; fi
  typed "$1-$2" "${@:4}"; rc=$?; sed 's/^/    /' "$LOGS/$1-$2.txt"
  [ $rc = "$3" ] && { echo "ok    $1, $2 files: exit code $rc"; return; }
  echo "BAD   $1, $2 files: exit code $rc, should be $3"; failed=1
  grep -E 'post_ime_update|im_set_text|ImeProcessKey himc|NotifyIME|SetOpenStatus|ImmAssociate' "$LOGS/$1-$2.trace" | cut -c1-170 | tail -50 | sed 's/^/      /'
}
try() { # <name> <input source> <parent source> <keys> <text as hex>
  ./ci-inputsource "$3" "$2"
  one "$1" old 1 "$4" "$5"; one "$1" new 0 "$4" "$5"
}
KO=com.apple.inputmethod.Korean JA=com.apple.inputmethod.Kotoeri.RomajiTyping ZH=com.apple.inputmethod.SCIM
# The korean input method splits the first word after it was turned on for the first time, it sends the letters that way
./ci-inputsource $KO $KO.2SetKorean; use "$OLD" "$dlls"; typed warm-up GKSRMF_ 0; sed 's/^/    /' "$LOGS/warm-up.txt"
try korean $KO.2SetKorean $KO GKSRMF_ d55cae000020
one korean-backspace new 0 GKS\<_ d5580020
one korean-enter new 0 GKS! d55c000a
one korean-chat-dropped old 1 GK~S_ 31340020
one korean-chat-dropped new 0 GK~S_ 31340020
one korean-chat-closed new 0 GK=S_ d55831340020
PRESS="5, 40, 1, 49" one korean-real-keys new 0 '*' d55c0020
PRESS="13" one korean-walking old 1 '(*)GK_' d5580020   # w
PRESS="13" one korean-walking new 0 '(*)GK_' d5580020
one korean-fast new 0 GKSRMFGKSRMFGKSRMFGKSRMFGKSRMF_ d55cae00d55cae00d55cae00d55cae00d55cae000020 8
./ci-inputsource com.apple.keylayout.US
SWITCH=$KO.2SetKorean one korean-switched-later new 0 GKSRMF_ d55cae000020
try japanese $JA.Japanese $JA KANA! 304b306a
try chinese $ZH.ITABC $ZH NI_ 4f60
use "$OLD" "$dlls"; rm -r "$OLD"
exit $failed

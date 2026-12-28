#!/bin/bash
# sp-regbreak.sh <wine folder>: what is left of the settings when the Mac went down while Wine saved them. In a throwaway prefix it
# breaks system.reg and user.reg in every way that leaves (empty, cut short, zeros), starts Wine and looks for a value that was
# saved before and one that is saved after it. Then it kills the wineserver while it saves, again and again. Exit code 0 = all fine.
set -uo pipefail
WINE="$1/bin/wine"; SERVER="$1/bin/wineserver"
[ -x "$WINE" ] || { echo "no Wine in $1"; exit 2; }
TMP="$(mktemp -d)"; export WINEPREFIX="$TMP/prefix" WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml=;winemac.drv,winex11.drv="
[ "$(uname)" != Darwin ] || export DYLD_FALLBACK_LIBRARY_PATH="$1/lib"
trap '"$SERVER" -k 2>/dev/null; "$SERVER" -w 2>/dev/null; rm -rf "$TMP"' EXIT
failed=0
done_() { "$SERVER" -k; "$SERVER" -w; }   # -k saves too
put() { "$WINE" reg add "$1\\Software\\sp-regbreak" /v "$2" /d "$3" /f >/dev/null 2>&1; }
get() { "$WINE" reg query "$1\\Software\\sp-regbreak" /v "$2" 2>/dev/null | tr -d '\r' | awk -v v="$2" '$1 == v {print $3}'; }
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "BAD   $1: got '$2', not '$3'"; failed=$((failed + 1)); fi; }
old() { touch -t 202001010000 "$WINEPREFIX"/*.reg; }   # as if they were saved long ago

"$WINE" wineboot -i 2>/dev/null; "$SERVER" -w
put HKLM kept 1; put HKCU kept 1; done_; old
put HKLM last 1; put HKCU last 1; done_   # the files with kept are the backups now
cp -Rp "$WINEPREFIX" "$TMP/good"
for file in system user; do
  key=HKCU; [ $file = user ] || key=HKLM
  for how in empty half zeros cut; do
    rm -rf "$WINEPREFIX"; cp -Rp "$TMP/good" "$WINEPREFIX"
    reg="$WINEPREFIX/$file.reg"; size=$(wc -c < "$reg")
    case $how in
      empty) : > "$reg" ;;
      half) head -c $((size / 2)) "$TMP/good/$file.reg" > "$reg" ;;
      zeros) head -c "$size" /dev/zero > "$reg" ;;
      cut) sed '$d' "$TMP/good/$file.reg" > "$reg" ;;   # ends with a whole line, but not with the last one
    esac
    check "$file.reg $how: the value from the backup" "$(get $key kept)" 1
    put $key after 2; done_
    check "$file.reg $how: a value saved later" "$(get $key after)" 2; done_
  done
done
rm -rf "$WINEPREFIX"; cp -Rp "$TMP/good" "$WINEPREFIX"; rm "$WINEPREFIX"/*.bak; : > "$WINEPREFIX/user.reg"
put HKCU after 2; done_
check "user.reg empty, no backup: a value saved later" "$(get HKCU after)" 2; done_
rm -rf "$WINEPREFIX"; cp -Rp "$TMP/good" "$WINEPREFIX"
for f in system user; do sed -e '/^;; Complete/d' -e '/^;; End/d' "$TMP/good/$f.reg" > "$WINEPREFIX/$f.reg"; done
check "files of another Wine: the newest value" "$(get HKLM last)$(get HKCU last)" 11; done_

rm -rf "$WINEPREFIX"; cp -Rp "$TMP/good" "$WINEPREFIX"; bad=0
for i in $(seq 40); do
  old; put HKLM round "$i"; "$SERVER" -k 15 & sleep "0.0$((RANDOM % 10))"; "$SERVER" -k 9; wait; "$SERVER" -w
  for f in system user; do [ "$(tail -n 1 "$WINEPREFIX/$f.reg")" = ";; End" ] || bad=$((bad + 1)); done
done
check "killed 40 times while it saves: broken files" $bad 0
check "after that: the value from the start" "$(get HKLM kept)$(get HKCU kept)" 11
[ $failed = 0 ] && echo "all fine" || { echo "$failed failed"; exit 1; }

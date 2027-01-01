#!/bin/bash
# Apple's x64 translator for the arm64 Wine (setting arm64_apple, off by default): it goes in only when asked for, and whatever
# goes wrong ends on the translator the Wine comes with. Fake Wine and fake Apple files in temp folders, no game.
#   test/translator.sh            CTL=<other silverctl.sh>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'chmod -R u+w "$T"; rm -rf "$T"' EXIT
export HOME="$T/user" PATH="$T/bin:$PATH" SILVER_CORE=shell T; mkdir -p "$HOME" "$T/bin"
SILVER_HOME="$T/none" ./test/one-file.sh --lib "${CTL:-$PWD/silverctl.sh}" > "$T/lib.sh"
PASS=0 FAIL=0 N=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
printf '#!/bin/bash\n[ ! -e "$T/unsigned" ]\n' > "$T/bin/codesign"; chmod +x "$T/bin/codesign"
# a real game or launcher on the machine that runs this must not count
fn() { SILVER_HOME="$H" /bin/bash -c '. "$1"; set -e
  game_up() { [ -n "${GAME:-}" ]; }; launcher_up() { [ -n "${UP:-}" ]; }; wine_running() { [ -n "${BUSY:-}" ]; }; [ -z "${BUSY:-}" ] || sleep() { :; }
  spwin_exe() { echo spwin.exe; }
  # says it on stdout like the real one when there is no Info.plist
  /usr/libexec/PlistBuddy() { [ -f "$3" ] && cat "$3" || { echo "File Doesnt Exist, Will Create: $3"; echo "Print: Entry, Does Not Exist"; return 1; }; }; eval "$2"' _ "$T/lib.sh" "$1" 2>&1; }

# the fake Wine runs an x64 program only when the DLL the registry names is really there, like ntdll does
cat > "$T/wine" <<'W'
#!/bin/bash
[ "${1:-}" = spwin.exe ] || exit 0
echo run >> "$T/runs"
dll="$(LC_ALL=C awk '/^\[/ { on = /Wow64\\\\amd64\]/ } on && /^@=/ { gsub(/^@="|"$/, ""); print; exit }' "$WINEPREFIX/system.reg")"
w="$(dirname "$(dirname "$0")")"
[ -s "$WINEPREFIX/drive_c/windows/system32/${dll:-xtajit64.dll}" ] || exit 53
if [ "$dll" = libcrossarchitecture.dll ]; then
  [ -s "$w/lib/wine/aarch64-unix/libcrossarchitecture.so" ] && [ -s "$w/lib/external/CrossArchitecture.framework/CrossArchitecture" ] || exit 53
  [ ! -e "$T/apple-broken" ] || exit 53
  if [ -e "$T/apple-hangs" ]; then exec /bin/sleep 30; fi
fi
echo "gamewin=none"; exit 1
W
chmod +x "$T/wine"
apple() { # <folder> <text>: Apple's files as they are in the GPTK
  local l="$1/redist/lib" f; f="$l/external/CrossArchitecture.framework"
  mkdir -p "$f/Versions/A/Resources" "$l/wine/aarch64-windows" "$l/wine/aarch64-unix"
  echo "$2" > "$f/Versions/A/CrossArchitecture"; ln -s A "$f/Versions/Current"; ln -s Versions/Current/CrossArchitecture "$f/CrossArchitecture"
  echo "$2 dll" > "$l/wine/aarch64-windows/libcrossarchitecture.dll"; echo "$2 so" > "$l/wine/aarch64-unix/libcrossarchitecture.so"
}
apple "$T/gptk" one; apple "$T/gptk2" two; echo 2.0 > "$T/gptk2/redist/lib/external/CrossArchitecture.framework/Versions/A/Resources/Info.plist"
mkwine() { # <folder> <arch>
  mkdir -p "$1/bin" "$1/lib/external" "$1/lib/wine/aarch64-windows" "$1/lib/wine/aarch64-unix"
  cp "$T/wine" "$1/bin/wine"; printf '#!/bin/bash\nexit 0\n' > "$1/bin/wineserver"; chmod +x "$1/bin/wineserver"
  printf 'arch=%s\n' "$2" > "$1/.silver-wine"
}
reg() { # <lines of the amd64 key, - for no key>
  printf 'WINE REGISTRY Version 2\n;; All keys relative to \\\\Machine\n\n#arch=win64\n\n[Software\\\\Microsoft\\\\Other] 5\n#time=1\n@="keep"\n"Path"="C:\\\\x"\n\n'
  [ "$1" = - ] || printf '[Software\\\\Microsoft\\\\Wow64\\\\amd64] 7\n#time=2\n%s\n' "$1"
  printf '[Software\\\\Microsoft\\\\Wow64\\\\x86] 7\n#time=3\n@="xtajit.dll"\n\n[System\\\\Z] 9\n@="end"\n'
}
fresh() { # [arch] [registry lines]
  N=$((N + 1)); H="$T/데이터 $N"; W="$H/wine"; P="$H/prefix"; rm -f "$T/runs" "$T/unsigned" "$T"/apple-*
  mkwine "$W" "${1:-arm64}"; P="$(fn 'echo "$PREFIX"')"; W="$(fn 'echo "$WINE_DIR"')"; mkdir -p "$P/drive_c/windows/system32"
  [ -x "$W/bin/wine" ] || mkwine "$W" "${1:-arm64}"
  echo fex > "$P/drive_c/windows/system32/xtajit64.dll"; reg "${2:-@=\"xtajit64.dll\"}" > "$P/system.reg"
}
take() { fn "crossarch_take \"$T/${1:-gptk}/redist/lib\" || true"; }
on() { fresh "$@"; take; fn 'cmd_set arm64_apple 1' >/dev/null; }
now() { fn translator_now; }
apply() { fn translator_apply; }
runs() { cat "$T/runs" 2>/dev/null | grep -c run; }
rest() { grep -v -i 'libcross\|xtajit64' "$P/system.reg" | cksum; }   # everything but the one value

echo "== off unless asked for"
fresh; ok "default" "$(fn 'setting arm64_apple')" 0
b="$(cksum "$P/system.reg")"; take; apply; ok "files there, setting off: nothing changes" "$(now) $(cksum "$P/system.reg") $(runs)" "fex $b 0"
ok "no Apple file in the Wine" "$(find "$W" "$P" -name '*rossarch*' | wc -l | tr -d ' ')" 0

echo "== on and off again"
on; r="$(rest)"; ok "turning it on says nothing" "$(apply)" ""; ok "Apple's is in" "$(now) $(runs)" "apple 1"
ok "the rest of the registry is the same" "$(rest)" "$r"
apply; apply; ok "next starts don't try it again" "$(runs)" 1
ok "a program started now runs" "$(WINEPREFIX="$P" "$W/bin/wine" spwin.exe)" "gamewin=none"
fn 'cmd_set arm64_apple 0' >/dev/null; apply; ok "off: back" "$(now)" fex
ok "and the registry is byte for byte the old one" "$(cksum < "$P/system.reg")" "$(reg '@="xtajit64.dll"' | sed 's/^#time=2$/&/' | awk '/amd64\]/ { print; getline t; getline v; print v; print t; next } { print }' | cksum)"
fn 'cmd_set arm64_apple 1' >/dev/null; SILVER_OVERRIDE="arm64_apple=0" apply; ok "safe mode: this start without it" "$(now) $(fn 'setting arm64_apple')" "fex 1"
apply; ok "the next normal start with it" "$(now)" apple

echo "== registry files as they come"
on arm64 -; apply; ok "no key yet" "$(now) $(grep -c 'amd64\]' "$P/system.reg")" "apple 1"
on arm64 $'@="xtajit64.dll"\n"other"="1"'; apply; ok "other values of the key stay" "$(now) $(grep -c '"other"="1"' "$P/system.reg")" "apple 1"
on arm64 '"other"="1"'; apply; ok "key without a value" "$(now)" apple
on; LC_ALL=C sed 's/Wow64\\\\amd64/WOW64\\\\AMD64/' "$P/system.reg" > "$P/r"; mv "$P/r" "$P/system.reg"; apply; ok "capital letters" "$(now) $(grep -ci 'amd64\]' "$P/system.reg")" "apple 1"
on; printf '\n[Software\\\\X] 1\n"b"="\377\376\200"\n' >> "$P/system.reg"; apply; ok "bytes that are no utf-8 stay" "$(now) $(LC_ALL=C grep -c "$(printf '\377\376\200')" "$P/system.reg")" "apple 1"
on arm64 -; echo ";; End" >> "$P/system.reg"; apply; ok "no key yet, and a file that has its last line keeps it last" "$(now) $(tail -1 "$P/system.reg") $(grep -c "^;; End" "$P/system.reg")" "apple ;; End 1"
on; echo ";; End" >> "$P/system.reg"; apply; ok "the same with the key there" "$(now) $(tail -1 "$P/system.reg") $(grep -c "amd64\]" "$P/system.reg")" "apple ;; End 1"
on; rm "$P/system.reg"; ok "no registry file yet: quiet" "$(apply) $([ -e "$P/system.reg" ] && echo made)" " "

echo "== not the time for it"
on; GAME=1 apply; ok "game running" "$(now) $(runs)" "fex 0"
UP=1 apply; ok "official launcher running" "$(now) $(runs)" "fex 0"
BUSY=1 apply; ok "some Wine program running" "$(now) $(runs)" "fex 0"
apply; ok "after that it goes in" "$(now)" apple
on x86_64; b="$(cksum "$P/system.reg")"; apply; ok "standard Wine: never touched" "$(cksum "$P/system.reg") $(runs) $(find "$W" -name '*rossarch*' | wc -l | tr -d ' ')" "$b 0 0"

echo "== broken on purpose"
fresh; fn 'cmd_set arm64_apple 1' >/dev/null; ok "files never fetched: said, not Apple" "$(apply | grep -c '^주의: ') $(now)" "1 fex"
on; apply; rm -rf "$H/engines/crossarch"; ok "files deleted later: said, back" "$(apply | grep -c '^주의: ') $(now)" "1 fex"
on; touch "$T/apple-broken"; ok "programs don't start with it: said" "$(apply | grep -c '^주의: ')" 1; ok "back, and the setting is off" "$(now) $(fn 'setting arm64_apple')" "fex 0"
on; touch "$T/apple-hangs"; s=$SECONDS; fn 'eval "real_$(declare -f timed)"; timed() { [ "$1" != 90 ] || { shift; set -- 1 "$@"; }; real_timed "$@"; }; translator_apply' >/dev/null
ok "programs hang with it: back in time" "$(now) $(fn 'setting arm64_apple') $([ $((SECONDS - s)) -lt 20 ] && echo quick)" "fex 0 quick"
for f in "$H/x" lib/external/CrossArchitecture.framework/Versions/A/CrossArchitecture lib/wine/aarch64-windows/libcrossarchitecture.dll lib/wine/aarch64-unix/libcrossarchitecture.so; do
  case "$f" in lib/*) on; apply; echo junk > "$W/$f"; apply; ok "damaged ${f##*/} is put back" "$(now) $(grep -rl junk "$W" | wc -l | tr -d ' ')" "apple 0" ;; esac
done
on; apply; rm "$P/drive_c/windows/system32/libcrossarchitecture.dll"; apply; ok "gone from the Windows folder: put back" "$(now) $(cat "$P/drive_c/windows/system32/libcrossarchitecture.dll")" "apple one dll"
on; apply; take gptk2; apply; ok "newer files of Apple's go in" "$(cat "$W/lib/wine/aarch64-unix/libcrossarchitecture.so")" "two so"
on; ok "full disk while copying: said, not Apple" "$(fn 'cp() { return 1; }; translator_apply' | grep -c '^주의: ') $(now)" "1 fex"
on; apply; echo junk > "$W/lib/wine/aarch64-unix/libcrossarchitecture.so"; fn 'cp() { return 1; }; translator_apply' >/dev/null; ok "full disk with a damaged copy in use: back" "$(now)" fex
on; b="$(cksum "$P/system.reg")"; fn 'write_from() { return 1; }; translator_apply' >/dev/null; ok "full disk at the registry: file whole" "$(cksum "$P/system.reg")" "$b"
on; touch "$T/apple-broken"; fn 'cmd_set() { return 1; }; translator_apply' >/dev/null; ok "can't even turn the setting off: back all the same" "$(now)" fex

echo "== killed at every step"
# every file command of the switch kills the command once. After it, a program must start, and the next start finishes the switch
kills=0 dead=0 stuck=0
for way in on off; do for ((n = 1; n < 40; n++)); do
  on; if [ $way = off ]; then apply; fn 'cmd_set arm64_apple 0' >/dev/null; fi
  echo 0 > "$T/n"
  K=$n fn 'boom() { local n=$(($(cat "$T/n") + 1)); echo $n > "$T/n"; [ $n != "$K" ] || kill -9 $$; }
    did() { local rc=0; boom; command "$@" || rc=$?; boom; return $rc; }
    cp() { did cp "$@"; }; mv() { did mv "$@"; }; rm() { did rm "$@"; }; translator_apply' >/dev/null 2>&1
  [ "$(cat "$T/n")" -ge $n ] || break
  kills=$((kills + 1))
  [ "$(WINEPREFIX="$P" "$W/bin/wine" spwin.exe)" = "gamewin=none" ] || dead=$((dead + 1))
  apply >/dev/null; [ "$(now)" = "$([ $way = on ] && echo apple || echo fex)" ] || stuck=$((stuck + 1))
done; done
ok "programs start after each of $kills kills" "$dead" 0; ok "and the next start finishes it" "$stuck" 0; ok "there were kills" "$([ $kills -gt 10 ] && echo yes)" yes

echo "== changing the Wine"
on; apply; mkwine "$T/new$N" arm64; rm -rf "$W"; mv "$T/new$N" "$W"
fn 'prefix_wow' >/dev/null; ok "a new arm64 Wine gets the files before it starts" "$(now) $(WINEPREFIX="$P" "$W/bin/wine" spwin.exe)" "apple gamewin=none"
n="$(runs)"; apply; ok "and is tried once" "$(($(runs) - n))" 1
on; apply; mkwine "$T/new$N" arm64; rm -rf "$W"; mv "$T/new$N" "$W"; touch "$T/apple-broken"; fn 'prefix_wow' >/dev/null; apply >/dev/null; ok "new Wine that can't run it: back" "$(now) $(fn 'setting arm64_apple')" "fex 0"

echo "== getting Apple's files"
fresh; touch "$T/unsigned"; take; ok "not signed by Apple: not taken" "$([ -e "$H/engines/crossarch" ] && echo taken)" ""
rm "$T/unsigned"; take; ok "signed: taken" "$(fn 'first_line "$CROSSARCH/VERSION"; [ -n "$REPLY" ] && echo yes')" yes
ok "no version in it: ?" "$(cat "$H/engines/crossarch/VERSION")" "?"
fn "cp() { return 1; }; crossarch_take \"$T/gptk2/redist/lib\"" >/dev/null; ok "full disk: the old ones stay whole" "$(cat "$H/engines/crossarch/libcrossarchitecture.so") $([ -e "$H/engines/crossarch.new" ] && echo half)" "one so "
ok "never without a yes" "$(fn cmd_get_translator | grep -c '^오류: ')" 1
get='d3dmetal_license_file() { echo "$T/lic"; }; tar() { mkdir -p "$4"; command cp -R "$T/$SRC/redist" "$4/"; }; sha_of() { echo "$D3DMETAL_SHA256"; }; xattr() { :; }; macos_major_read() { REPLY=27; }
  mkdir -p "$CACHE_DIR"; touch "$CACHE_DIR/gptk-4.0b4-redist.tar.xz"; cmd_get_translator --accept'
echo license > "$T/lic"; mkdir -p "$T/old/redist/lib/external"
fresh; SRC=gptk fn "$get" >/dev/null; ok "fetched: files and license" "$(LC_ALL=C ls "$H/engines/crossarch" | tr '\n' ' ')" "CrossArchitecture.framework License.rtf VERSION libcrossarchitecture.dll libcrossarchitecture.so "
ok "D3DMetal is left alone" "$([ -e "$H/engines/d3dmetal" ] && echo changed) $(find "$H" -maxdepth 1 -name '.d3dmetal-new*' | wc -l | tr -d ' ')" " 0"
fresh; ok "archive without it: said" "$(SRC=old fn "$get" | grep -c '^오류: ') $([ -e "$H/engines/crossarch" ] && echo taken)" "1 "
echo "passed $PASS, failed $FAIL"; [ "$FAIL" = 0 ]

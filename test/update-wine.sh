#!/bin/bash
# An update closes the Wine that is still open by itself instead of telling the player to do it: always what nobody uses,
# after a click also the official launcher's window and Wine tools, a game only with --stop-game, a download never.
# Fake Wine and programs, a fake app and GitHub, temp folders.
#   test/update-wine.sh            SRC=<folder of another version> to run it against that one   ONLY=<a section name>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
command -v lsof >/dev/null 2>&1 || { echo "FAIL needs lsof"; exit 1; }
SRC="${SRC:-$PWD}"
if [ -z "${ONLY:-}" ]; then   # each section in its own process and temp folder, a few at a time
  out="$(mktemp -d)"; bad=0; sed -n 's/^if section "\([^"]*\)"; then.*/\1/p' test/update-wine.sh > "$out/list"
  tr '\n' '\0' < "$out/list" | xargs -0 -P 6 -I {} /bin/bash -c 'ONLY="$2" "$0" > "$1/$2.txt" 2>&1; echo "exit $?" >> "$1/$2.txt"' "$PWD/test/update-wine.sh" "$out" {}
  while IFS= read -r s; do cat "$out/$s.txt"; [ "$(tail -n 1 "$out/$s.txt")" = "exit 0" ] || bad=1; done < "$out/list"
  rm -rf "$out"; [ $bad = 0 ] && echo "all sections passed" || echo "FAILED"; exit $bad
fi
T="$(cd "$(mktemp -d)" && pwd -P)"; PIDS=""
trap 'kill -KILL $PIDS 2>/dev/null; pkill -KILL -f "$T/" 2>/dev/null; unserve; rm -rf "$T"' EXIT
S=""; unserve() { [ -z "$S" ] || { rm -f "$S/lock"; rmdir "$S" 2>/dev/null; }; S=""; }   # the folder Wine's server keeps in /tmp for this prefix
export HOME="$T/user" T PATH="$T/bin:$PATH" SILVER_HOME="$T/home with space" SILVER_WINE_WAIT=2; unset SILVER_UI SILVER_CORE WINEPREFIX
NAME="Silver Palace Launcher.app"; APP="$HOME/Applications/$NAME"; ID=io.github.selcore.silverpalace-launcher; C="$HOME/Library/Caches/$ID"
A="$SILVER_HOME"; W="$A/wine"; P="$A/prefix"; G="$P/drive_c/Games/SilverPalace"
mkdir -p "$HOME/Applications" "$T/bin" "$T/fake"
PASS=0 FAIL=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; sed 's/^/       /' "$T/out" | tail -4; fi; }
# the mac tools, small: Info.plist is key=value here and a signature is a file with the word "good"
printf '#!/bin/bash\nk="${2#Print :}"; sed -n "s/^$k=//p" "$3" | grep .\n' > "$T/bin/PlistBuddy"
printf '#!/bin/bash\nfor a; do :; done; grep -q good "$a/Contents/sig"\n' > "$T/bin/codesign"
printf '#!/bin/bash\n[ "$1" = -x ] && { mkdir -p "$4"; exec tar -xf "$3" -C "$4"; }; exec cp -R "$@"\n' > "$T/bin/ditto"
printf '#!/bin/bash\nexit 0\n' > "$T/bin/xattr"; printf '#!/bin/bash\necho 27.0\n' > "$T/bin/sw_vers"
printf '#!/bin/bash\nout=""; url=""; while [ $# -gt 0 ]; do case "$1" in -o) out="$2"; shift ;; https://*) url="$1" ;; esac; shift; done\n[ ! -f "$T/offline" ] || exit 6\ncase "$url" in https://api.github.com/*) cp "$T/fake/json" "$out" ;; *) cp "$T/fake/zip" "$out" ;; esac\n' > "$T/bin/curl"
printf '#!/usr/bin/env python3\nimport json, sys\nv = json.load(open(sys.argv[-1]))\ntry:\n    for k in sys.argv[2].split("."): v = v[int(k) if k.isdigit() else k]\nexcept Exception: sys.exit(1)\nprint(v)\n' > "$T/bin/plutil"
if [ "$(uname)" != Darwin ]; then
  printf '#!/bin/bash\n[ "$1" = -f%%z ] && { shift; exec /usr/bin/stat -c %%s "$@"; }; [ "$1 $2" = "-L -f" ] && { shift 2; exec /usr/bin/stat -L -c "$@"; }; exec /usr/bin/stat "$@"\n' > "$T/bin/stat"
  printf '#!/bin/bash\n[ "$1" = -r ] && { shift; exec tac "$@"; }; exec /usr/bin/tail "$@"\n' > "$T/bin/tail"
fi
# pgrep -f sees the whole machine: only what this section started counts, another one's game runs at the same time
real="$(PATH="${PATH#*:}" command -v pgrep)"
printf '#!/bin/bash\nr=1; while IFS= read -r p; do if grep -qx "${p%%%% *}" "$T/mine" || case "$(ps -p "${p%%%% *}" -o command= 2>/dev/null)" in *"$T"*) true ;; *) false ;; esac; then echo "$p"; r=0; fi; done < <("%s" "$@"); exit $r\n' "$real" > "$T/bin/pgrep"; : > "$T/mine"
section() { [ "$1" = "$ONLY" ] && echo "== $1"; }
chmod +x "$T/bin/"*
sha() { if command -v shasum >/dev/null; then shasum -a 256 "$1"; else sha256sum "$1"; fi | cut -d' ' -f1; }   # lint: ok not-on-mac the else is for linux
make_app() { # <folder> <version>
  local a="$1/$NAME" r; r="$a/Contents/Resources"; rm -rf "$a"; mkdir -p "$r"
  printf 'CFBundleIdentifier=%s\nCFBundleShortVersionString=%s\nLSMinimumSystemVersion=14.0\n' "$ID" "$2" > "$a/Contents/Info.plist"; echo good > "$a/Contents/sig"
  cp "$SRC/silverctl.sh" "$SRC/update-finish.sh" "$r/"; cp -R "$SRC/silverctl" "$r/"
  find "$r" -name '*.sh' -exec perl -pi -e 's{/usr/libexec/PlistBuddy}{PlistBuddy}g; s{^rosetta_ok\(\) .*}{rosetta_ok() { true; }}' {} +
}
make_wine() { # <folder> <name>  like Wine: -k ends its server, and the programs go with it
  mkdir -p "$1/bin" "$1/lib/wine/x86_64-windows" "$1/share/wine/nls"; echo nls > "$1/share/wine/nls/locale.nls"; echo "$2" > "$1/.silver-runtime"; echo dxmt > "$1/.silver-engine"; echo x > "$1/.silver-custom"
  printf 'name=%s\narch=x86_64\n' "$2" > "$1/.silver-wine"
  printf '#!/bin/bash\ncase "$1" in --version) echo wine-fake ;; *) echo "$*" >> "$T/ran" ;; esac\nexit 0\n' > "$1/bin/wine"
  cat > "$1/bin/wineserver" <<'X'
#!/bin/bash
case "$1" in
  -k*) echo "$1" >> "$T/asked"; [ ! -f "$T/stuck" ] || exit 0; while read -r p; do kill -KILL "$p" 2>/dev/null; done < "$T/pids"; : > "$T/pids" ;;
  -w) for _ in 1 2 3 4 5 6 7 8 9 10; do alive=0; while read -r p; do kill -0 "$p" 2>/dev/null && alive=1; done < "$T/pids"; [ $alive = 1 ] || exit 0; sleep 0.2; done; exit 1 ;;
esac
exit 0
X
  chmod +x "$1/bin/"*
}
make_wine "$T/p/wine" new; tar -cJf "$T/new.tar.xz" -C "$T/p" wine
make_app "$T/rel" 0.4.6; tar -cf "$T/fake/zip" -C "$T/rel" "$NAME"
printf '{"tag_name":"v0.4.6","assets":[{"name":"SilverPalaceLauncher.zip","digest":"sha256:%s","browser_download_url":"https://github.com/SELCORE/silver-palace-launcher/releases/download/v0.4.6/SilverPalaceLauncher.zip"}]}' "$(sha "$T/fake/zip")" > "$T/fake/json"
fresh() {
  [ -z "$PIDS" ] || kill -KILL $PIDS 2>/dev/null; PIDS=""; unserve; rm -rf "$C" "${A:?}" "$A".changing* "$T/offline" "$T/stuck" "$T/asked" "$T/ran"; : > "$T/pids"
  make_app "$HOME/Applications" 0.4.5; make_app "$C/previous.noindex" 0.4.4; make_wine "$W" old
  mkdir -p "$G" "$P/drive_c/windows/system32"; echo g > "$G/SilverPalaceClient.exe"; echo dll > "$P/drive_c/windows/system32/kernel32.dll"; echo 'WINE REGISTRY Version 2' | tee "$P/system.reg" > "$P/user.reg"
  printf 'manual=1\ngame=%s\nlauncher=%s\n' "$G/SilverPalaceClient.exe" "$G/SilverPalaceLauncherGlobal.exe" > "$A/exes.conf"
  # shellcheck disable=SC2046,SC2183  # stat prints two numbers
  S="$(printf '/tmp/.wine-%s/server-%x-%x' "$(id -u)" $(stat -L -f '%d %i' "$P"))"; mkdir -p "$S"
}
prog() { ( cd "$P/drive_c" && exec -a "$1" sleep 300 ) 7< "$W/share/wine/nls/locale.nls" 8> "$S/lock" & PIDS="$PIDS $!"; echo $! | tee -a "$T/pids" >> "$T/mine"; disown $!; sleep 0.1; }   # <command line>
SERVER="$W/bin/wineserver"; GAME='C:\Games\SilverPalace\SilverPalaceClient-Win64-Shipping.exe'; OFFICIAL='C:\Games\SilverPalaceLauncherGlobal.exe'
open() { # <what is still open>
  fresh; prog "$SERVER"
  case "$1" in
    left) prog 'C:\windows\system32\services.exe'; prog 'C:\windows\system32\svchost.exe -k x'; prog 'C:\windows\system32\explorer.exe /desktop'; prog 'C:\Games\SilverPalace\CrashReportClient.exe' ;;
    window) prog "$OFFICIAL"; : > "$A/.launcher-shown" ;;
    tool) prog 'C:\windows\system32\winecfg.exe' ;;
    program) prog 'C:\windows\system32\notepad.exe' ;;
    setup) prog 'C:\users\me\Downloads\SilverPalace_Setup.exe' ;;
    waiting) prog "$OFFICIAL"; echo x > "$G/SilverPalaceLauncherGlobal.exe" ;;
    game) prog "$OFFICIAL"; prog "$GAME" ;;
    download) prog "$OFFICIAL"; : > "$A/.launcher-shown"; mkdir -p "$G/Downloading/1_2"; echo part > "$G/Downloading/1_2/a.zip.001" ;;
  esac
}
ctl() { /bin/bash "$APP/Contents/Resources/silverctl.sh" "$@" > "$T/out" 2>&1; }
still() { local p n=0; for p in $PIDS; do case "$(ps -o stat= -p "$p" 2>/dev/null)" in ""|Z*) ;; *) n=$((n + 1)) ;; esac; done; if [ $n = 0 ]; then echo closed; elif [ $n = "$(echo $PIDS | wc -w | tr -d ' ')" ]; then echo open; else echo "$n left"; fi; }
ver() { sed -n 's/^CFBundleShortVersionString=//p' "$APP/Contents/Info.plist"; }
wine() { cat "$W/.silver-runtime"; }
each() { # <what is open> <option or ""> <went in|refused> <closed|open>
  local new=no; [ "$3" != "went in" ] || new=yes
  open "$1"; ctl self-update --app "$APP" $2;   ok "$1, launcher update $2" "$(ver) $(still)" "$([ $new = yes ] && echo 0.4.6 || echo 0.4.5) $4"
  open "$1"; ctl self-rollback --app "$APP" $2; ok "$1, launcher back $2" "$(ver) $(still)" "$([ $new = yes ] && echo 0.4.4 || echo 0.4.5) $4"
  open "$1"; ctl install-runtime $2 --from "$T/new.tar.xz"; ok "$1, new Wine $2" "$(wine) $(still)" "$([ $new = yes ] && echo new || echo old) $4"
}
if section "by itself, nobody uses it"; then each left "" "went in" closed; fi
if section "by itself, in use"; then for s in window tool program setup; do each $s "" refused open; done; fi
if section "by itself, a game or a download"; then for s in game download; do each $s "" refused open; done; fi
if section "the button, left over or a window"; then for s in left window; do each $s --stop-wine "went in" closed; done; fi
if section "the button, a tool or an installer"; then for s in tool setup; do each $s --stop-wine "went in" closed; done; fi
if section "the button, a game or a download"; then each game --stop-wine refused open; each download --stop-wine refused open; fi
if section "the game may be closed"; then
  each game --stop-game "went in" closed; each download --stop-game refused open
  for how in game:older:closed wine:old:open; do open game; make_wine "$A/wine-previous" older; ctl runtime-rollback --stop-${how%%:*}; w="${how#*:}"; ok "game, Wine back --stop-${how%%:*}" "$(wine) $(still)" "${w%:*} ${w#*:}"; done
fi
if section "broken on purpose"; then
  open game; : > "$T/offline"; ctl self-update --app "$APP" --stop-game; ok "no internet: the game isn't closed for nothing" "$(ver) $(still)" "0.4.5 open"
  open game; cp "$T/fake/zip" "$T/zip"; echo x >> "$T/fake/zip"; ctl self-update --app "$APP" --stop-game; ok "a damaged download: the same" "$(ver) $(still)" "0.4.5 open"; mv "$T/zip" "$T/fake/zip"
  open left; : > "$T/stuck"; ctl self-update --app "$APP" --stop-wine; ok "Wine that doesn't listen: ended anyway" "$(ver) $(still)" "0.4.6 closed"
  fresh; mkdir -p "$T/CrossOver/bin"; prog "$T/CrossOver/bin/wineserver"; ctl self-update --app "$APP" --stop-game; ok "another program's Wine isn't ours to close" "$(ver) $(still)" "0.4.6 open"
  fresh; prog "$SERVER"; ( exec -a "bash silverctl.sh play-watch" sleep 300 ) & w=$!; mkdir -p "$A/playtime"; echo $w > "$A/playtime/watch.pid"
  ctl self-update --app "$APP"; ok "a game that restarts itself is waited for" "$(ver) $(still)" "0.4.5 open"; kill $w
fi
if section "looking for a game patch"; then
  asked() { if grep -q 'SilverPalaceLauncherGlobal.exe' "$T/ran" 2>/dev/null; then echo "started $(still)"; else echo "not started $(still)"; fi; }
  open waiting; ctl game-update --check; sleep 1; ok "the one that waits for Game Start is closed and a new one looks" "$(asked)" "started closed"
  open waiting; ctl game-update; sleep 1; ok "without --check it stays" "$(asked)" "not started open"
  open waiting; : > "$A/.launcher-shown"; ctl game-update --check; sleep 1; ok "a window the player looks at: a new one looks and is shown too" "$(asked) $(ls "$A/.launcher-shown" | wc -l | tr -d ' ')" "started closed 1"
  open download; echo x > "$G/SilverPalaceLauncherGlobal.exe"; ctl game-update --check; sleep 1; ok "a download goes on" "$(asked)" "not started open"
  open waiting; : > "$T/offline"; SILVER_UI=1 ctl game-update --check; rc=$?; ok "no internet: said so, not called up to date" "$rc $(grep -c '^오류: .*인터넷' "$T/out") $(asked)" "1 1 not started open"
fi
if section "while a freeze is being written down"; then
  printf '#!/bin/bash\n[ "$1" = front ] && echo ASN:0x0-0x1 || echo "\\"pid\\"=$(cat "$T/front")"\n' > "$T/bin/lsappinfo"
  printf '#!/bin/bash\necho x >> "$T/sampled"; sleep 20; echo "Call graph:" > "$4"\n' > "$T/bin/sample"; printf '#!/bin/bash\nexit 0\n' | tee "$T/bin/caffeinate" > "$T/bin/taskpolicy"; chmod +x "$T/bin/"*
  freezes() { # the real watcher on a game that draws for a while and then stands still, until the record is being made
    local i; open game; rm -f "$T/sampled"; echo "${PIDS##* }" > "$T/front"; mkdir -p "$A/logs"; : > "$A/logs/launcher-1.log"
    /bin/bash "$APP/Contents/Resources/silverctl.sh" play-watch > "$T/watch" 2>&1 & w=$!
    for ((i = 1; i < 300; i++)); do [ -e "$T/sampled" ] && break; [ $i -gt 90 ] || echo "metal-HUD: $i,1,2,16.6,4.0" >> "$A/logs/launcher-1.log"; sleep 0.2; done; }
  record() { local f; f="$(ls "$A"/logs/freeze-*.txt 2>/dev/null)"; echo "$(grep -c '^Runtime old' "$f") $(sed -n 's/^After: //p' "$f") $(ls "$A/playtime" | grep -cE 'still|busy|watch.pid')"; }
  freezes; ctl install-runtime --from "$T/new.tar.xz"; ok "by itself: refused, the game stays" "$(wine) $(still)" "old open"
  ctl install-runtime --stop-game --from "$T/new.tar.xz"; ok "the game may be closed: the new Wine goes in" "$(wine) $(still)" "new closed"
  wait $w; ok "the record is whole and names the Wine it froze on" "$(record)" "1 the game ended while it stood still 0"
fi
if section "what the app is told"; then
  open left; ctl status; ok "what is left over doesn't keep an update waiting" "$(grep '^wine_busy=' "$T/out")" "wine_busy=0"
  open program; ctl status; ok "a program of the player does" "$(grep '^wine_busy=' "$T/out")" "wine_busy=1"
  open tool; ctl status; ok "a tool in use does" "$(grep '^wine_busy=' "$T/out")" "wine_busy=1"
fi
echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]

#!/bin/bash
# A new launcher that can't start must not stay: the old one comes back by itself, opens, and doesn't take that version again.
# A fake app (a bash script) with the real silverctl.sh and update-finish.sh in it, a fake GitHub, temp folders.
#   test/update-back.sh            SRC=<folder of another version> to run it against that one
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
SRC="${SRC:-$PWD}"
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'pkill -KILL -f "$T/" 2>/dev/null; rm -rf "$T"' EXIT
export HOME="$T/user" T PATH="$T/bin:$PATH" SILVER_WATCH=40; unset SILVER_HOME SILVER_UI
NAME="Silver Palace Launcher.app"; APP="$HOME/Applications/$NAME"; ID=io.github.selcore.silverpalace-launcher; C="$HOME/Library/Caches/$ID"
mkdir -p "$HOME/Applications" "$T/bin" "$T/fake"
PASS=0 FAIL=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
# the mac tools, small: Info.plist is key=value here and a signature is a file with the word "good"
printf '#!/bin/bash\nk="${2#Print :}"; sed -n "s/^$k=//p" "$3" | grep .\n' > "$T/bin/PlistBuddy"
printf '#!/bin/bash\nfor a; do :; done; [ ! -f "$T/late" ] || [ "${a%%/previous.noindex/*}" = "$a" ] || { : > "$T/late.now"; nohup /bin/bash "$HOME/Applications/Silver Palace Launcher.app/Contents/MacOS/launcher" >/dev/null 2>&1 & sleep 0.5; }; grep -q good "$a/Contents/sig"\n' > "$T/bin/codesign"
printf '#!/bin/bash\n[ "$1" = -x ] && { mkdir -p "$4"; exec tar -xf "$3" -C "$4"; }; exec cp -R "$@"\n' > "$T/bin/ditto"
printf '#!/bin/bash\nexit 0\n' > "$T/bin/xattr"; printf '#!/bin/bash\necho 27.0\n' > "$T/bin/sw_vers"
printf '#!/bin/bash\necho "$*" >> "$T/opened"; for a; do case "$a" in *.app) nohup /bin/bash "$a/Contents/MacOS/launcher" >/dev/null 2>&1 & ;; esac; done; [ "$1" != -W ] || wait\n' > "$T/bin/open"   # -W: until the app is gone
printf '#!/bin/bash\nout=""; url=""; while [ $# -gt 0 ]; do case "$1" in -o) out="$2"; shift ;; https://*) url="$1" ;; esac; shift; done\ncase "$url" in https://api.github.com/*) cp "$T/fake/json" "$out" ;; *) cp "$T/fake/zip" "$out" ;; esac\n' > "$T/bin/curl"
printf '#!/usr/bin/env python3\nimport json, sys\nv = json.load(open(sys.argv[-1]))\ntry:\n    for k in sys.argv[2].split("."): v = v[int(k) if k.isdigit() else k]\nexcept Exception: sys.exit(1)\nprint(v)\n' > "$T/bin/plutil"
chmod +x "$T/bin/"*
make_app() { # <folder> <version> <good|dies|crash|crash-once|slow|mute|quits|no-part|new-macos|late>
  local a="$1/$NAME" r; r="$a/Contents/Resources"; rm -rf "$a"; mkdir -p "$a/Contents/MacOS" "$r"
  printf 'CFBundleIdentifier=%s\nCFBundleShortVersionString=%s\nLSMinimumSystemVersion=%s\n' "$ID" "$2" "$([ "$3" = new-macos ] && echo 99.0 || echo 14.0)" > "$a/Contents/Info.plist"; echo good > "$a/Contents/sig"
  cp "$SRC/silverctl.sh" "$r/"; cp -R "$SRC/silverctl" "$r/"; [ ! -f "$SRC/update-finish.sh" ] || cp "$SRC/update-finish.sh" "$r/"
  find "$r" -name '*.sh' -exec perl -pi -e 's{/usr/libexec/PlistBuddy}{PlistBuddy}g; s{ps -axo comm=}{ps -axo command= | grep -v "grep -F"}g' {} +
  [ "$3" != no-part ] || rm "$r/silverctl/play.sh"
  { echo '#!/bin/bash'; echo 'read_result() { r="$(/bin/bash "$(dirname "$0")/../Resources/silverctl.sh" update-result)"; [ -z "$r" ] || echo "$r" >> "$T/read"; }'
    case "$3" in
      dies) echo 'exit 1' ;; crash) echo 'sleep 0.3; exit 1' ;; crash-once) echo '[ -f "$T/crashed" ] || { : > "$T/crashed"; exit 1; }; read_result; sleep 100' ;;
      slow) echo 'sleep 2.5; read_result; sleep 100' ;; mute) echo 'sleep 100' ;; quits) echo 'read_result; exit 0' ;; late) echo '[ -f "$T/late.now" ] || exit 1; sleep 100' ;; *) echo 'read_result; sleep 100' ;;
    esac; } > "$a/Contents/MacOS/launcher"; chmod +x "$a/Contents/MacOS/launcher"
}
sha() { if command -v shasum >/dev/null; then shasum -a 256 "$1"; else sha256sum "$1"; fi | cut -d' ' -f1; }   # lint: ok not-on-mac the else is for linux
ver() { sed -n 's/^CFBundleShortVersionString=//p' "$APP/Contents/Info.plist" 2>/dev/null || echo gone; }
kept() { sed -n 's/^CFBundleShortVersionString=//p' "$C/previous.noindex/$NAME/Contents/Info.plist" 2>/dev/null || true; }
go() { # <kind of new app> [option]  installed 0.4.5 updates to 0.4.6 while it runs, then quits
  pkill -KILL -f "$T/user" 2>/dev/null; rm -rf "$C" "$T/opened" "$T/read" "$T/crashed" "$APP"; : > "$T/opened"; : > "$T/read"
  make_app "$HOME/Applications" 0.4.5 good; make_app "$T/rel" 0.4.6 "$1"; tar -cf "$T/fake/zip" -C "$T/rel" "$NAME"
  printf '{"tag_name":"v0.4.6","assets":[{"name":"SilverPalaceLauncher.zip","digest":"sha256:%s","browser_download_url":"https://github.com/SELCORE/silver-palace-launcher/releases/download/v0.4.6/SilverPalaceLauncher.zip"}]}' "$(sha "$T/fake/zip")" > "$T/fake/json"
  sleep 60 & local p=$!; /bin/bash "$APP/Contents/Resources/silverctl.sh" self-update --app "$APP" --wait-pid $p ${2:+"$2"} > "$T/out" 2>&1; kill $p; wait $p 2>/dev/null
  for _ in $(seq 200); do pgrep -f "update/finish.sh $C" >/dev/null || break; sleep 0.1; done
}
told() { for _ in $(seq 100); do grep -q "$1" "$T/read" && break; sleep 0.1; done; tail -1 "$T/read"; }   # the reopened app reads it a moment after finish.sh ended
left() { ls -A "$HOME/Applications" | grep -c 'update-'; }
go good; ok "a good one stays" "$(ver) $(told result=ok) kept $(kept) $(left)" "0.4.6 update_result=ok 0.4.6 kept 0.4.5 0"
ok "  no open left waiting for it" "$(pgrep -f "$T/bin/open -W" | wc -l | tr -d ' ')" 0
go crash; ok "one that dies at start: the old one is back and told why" "$(ver) $(told result=back) $(left)" "0.4.5 update_result=back 0.4.5 0.4.6 0"
ok "  opened twice, then the old one" "$(wc -l < "$T/opened" | tr -d ' ')" 3
go crash --background; ok "the same without a window" "$(ver) $(tail -1 "$T/opened" | cut -c1-5)" "0.4.5 -g -j"
SECONDS=0; SILVER_WATCH=600 go dies; t=$SECONDS; ok "one that is gone at once, with the real time limits: back in seconds, not a minute" "$(ver) $(told result=back) $([ $t -lt 15 ] && echo soon || echo "after $t s")" "0.4.5 update_result=back 0.4.5 0.4.6 soon"
go crash-once; ok "one bad start is not enough" "$(ver) $(told result=ok)" "0.4.6 update_result=ok 0.4.6"
go slow; ok "a slow start is not a crash" "$(ver)" 0.4.6
go mute; ok "alive but never reads its result: left alone" "$(ver)" 0.4.6
go quits; ok "the player quits it right away: stays" "$(ver)" 0.4.6
: > "$T/late"; go late; rm -f "$T/late"; ok "it comes up just before the old one goes back: a running app is never swapped" "$(ver) $(kept) $(left)" "0.4.6 0.4.5 0"
go no-part; ok "one with a part missing never goes in" "$(ver) $(grep -c '오류' "$T/out")" "0.4.5 1"
go new-macos; ok "one for a newer macOS never goes in" "$(ver) $(grep -c '오류' "$T/out")" "0.4.5 1"
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]

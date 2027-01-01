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
# quit and log out at once: the signal comes while finish.sh is still starting (bash reads BASH_ENV first, that makes it slow here)
printf 'case "$0" in */finish.sh) sleep 1 ;; esac\n' > "$T/slow-start"
sleep 60 & w=$!   # stands for the app
pkill -KILL -f "$T/user" 2>/dev/null; rm -rf "$C" "$APP"; make_app "$HOME/Applications" 0.4.5 good
BASH_ENV="$T/slow-start" /bin/bash "$APP/Contents/Resources/silverctl.sh" self-update --app "$APP" --wait-pid $w > "$T/out" 2>&1
for s in HUP INT TERM; do pkill -$s -f "update/finish.sh $C"; done; { kill $w; wait $w; } 2>/dev/null
for _ in $(seq 200); do pgrep -f "update/finish.sh $C" >/dev/null || break; sleep 0.1; done
ok "a logout while the swap is only starting doesn't lose the update" "$(ver)" 0.4.6
go no-part; ok "one with a part missing never goes in" "$(ver) $(grep -c '오류' "$T/out")" "0.4.5 1"
go new-macos; ok "one for a newer macOS never goes in" "$(ver) $(grep -c '오류' "$T/out")" "0.4.5 1"

# the power goes out (SIGKILL) right before and right after every rename: there is always one whole launcher, and the next try works
REAL="${CORE_FILE:-$PWD/build/silvercore}"
if [ "$(uname)" = Darwin ] && [ -x "$REAL" ]; then export SWAP="$REAL"; echo "  (swap: the real silvercore)"; else
  export SWAP="$T/swap.py"; echo "  (swap: a stand-in in python)"
  printf '#!/usr/bin/env python3\nimport ctypes, os, sys\nl = ctypes.CDLL(None, use_errno=True); a, b = (os.fsencode(x) for x in sys.argv[2:4])\nr = l.renamex_np(a, b, 2) if sys.platform == "darwin" else l.renameat2(-100, a, -100, b, 2)\nsys.exit(0 if r == 0 else 3)\n' > "$SWAP"; chmod +x "$SWAP"
fi
MV="$(command -v mv)"; export MV
cat > "$T/bin/cut-here" <<'S'
#!/bin/bash
# counts the renames of finish.sh and kills it at number CUT ("3-" before it, "3+" after it)
n=$(($(cat "$T/count" 2>/dev/null || echo 0) + 1)); echo $n > "$T/count"
[ "$(cat "$T/cut")" != "$n-" ] || { kill -KILL $PPID; exit 1; }
"$@"; r=$?
[ "$(cat "$T/cut")" != "$n+" ] || kill -KILL $PPID
exit $r
S
printf '#!/bin/bash\ncase "$(ps -o command= -p $PPID)" in *finish.sh*) exec cut-here "$MV" "$@" ;; esac; exec "$MV" "$@"\n' > "$T/bin/mv"
printf '#!/bin/bash\nexec cut-here "$SWAP" "$@"\n' > "$T/fake/silvercore"
chmod +x "$T/bin/cut-here" "$T/bin/mv" "$T/fake/silvercore"
cut_all() { # <update|back>  prints "<cuts> <times there was no launcher> <times the next try failed>"
  local n=1 side gone=0 stuck=0 cuts=0 want r="Contents/Resources"
  while :; do for side in - +; do
    rm -rf "$C" "$APP" "$HOME/Applications"/.[!.]*; rm -f "$T/count"; : > "$T/cut"
    make_app "$HOME/Applications" 0.4.5 good; make_app "$C/previous.noindex" 0.4.4 good; make_app "$T/rel" 0.4.6 good
    cp "$T/fake/silvercore" "$APP/$r/"; cp "$T/fake/silvercore" "$T/rel/$NAME/$r/"; cp "$T/fake/silvercore" "$C/previous.noindex/$NAME/$r/"
    tar -cf "$T/fake/zip" -C "$T/rel" "$NAME"; printf '{"tag_name":"v0.4.6","assets":[{"name":"SilverPalaceLauncher.zip","digest":"sha256:%s","browser_download_url":"https://github.com/SELCORE/silver-palace-launcher/releases/download/v0.4.6/SilverPalaceLauncher.zip"}]}' "$(sha "$T/fake/zip")" > "$T/fake/json"
    run() { if [ "$1" = back ]; then /bin/bash "$APP/$r/silverctl.sh" self-rollback --app "$APP"; else /bin/bash "$APP/$r/silverctl.sh" self-update --app "$APP"; fi; }
    echo "$n$side" > "$T/cut"; run "$1" >/dev/null 2>&1
    [ "$(cat "$T/count" 2>/dev/null || echo 0)" -ge $n ] || { echo "$cuts $gone $stuck"; return; }
    cuts=$((cuts + 1)); [ -n "$(ver)" ] && [ "$(ver)" != gone ] && [ -f "$APP/Contents/sig" ] || { gone=$((gone + 1)); echo "    no launcher after $1 $n$side" >&2; continue; }
    : > "$T/cut"; rmdir "$C/update/swap.lock" 2>/dev/null   # the lock of the killed one is dropped by itself after two minutes
    run update >/dev/null 2>&1; [ "$(ver)" = 0.4.6 ] || { stuck=$((stuck + 1)); echo "    stuck at $(ver) after $1 $n$side" >&2; }
  done; n=$((n + 1)); done
}
r="$(cut_all update)"; ok "an update cut at every rename (${r%% *} cuts): never without a launcher, the next try goes through" "$([ "${r%% *}" -ge 6 ] && echo enough) ${r#* }" "enough 0 0"
r="$(cut_all back)"; ok "going back cut at every rename (${r%% *} cuts): the same" "$([ "${r%% *}" -ge 6 ] && echo enough) ${r#* }" "enough 0 0"
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]

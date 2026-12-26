#!/bin/bash
# Breaks the launcher's self update on purpose and checks the app always survives. macOS only.
#   test/self-update.sh [rounds of the race tests, default 10]
# CTL=<other silverctl.sh> tests that one instead (to see that a test fails without a fix).
# Everything happens in a temp folder used as HOME: a fake app, a fake GitHub (curl shim) and a fake `open`.
# The real launcher, its data and /Applications are never touched.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
CTL="${CTL:-$PWD/silverctl.sh}"; ROUNDS="${1:-10}"
T="$(cd "$(mktemp -d)" && pwd -P)"; export HOME="$T/home"
case "$HOME" in /private/var/folders/*|/private/tmp/*|/tmp/*) ;; *) echo "temp folder in an unexpected place: $T"; exit 1 ;; esac
unset SILVER_HOME
export FAKE="$T/fake" PATH="$T/bin:$PATH"
NAME="Silver Palace Launcher.app"; APP="$HOME/Applications/$NAME"
UP="$HOME/Library/Caches/io.github.selcore.silverpalace-launcher/update"
PIDS=""; IMG=""
cleanup() { for p in $PIDS; do kill -9 "$p" 2>/dev/null; done; [ -z "$IMG" ] || hdiutil detach -force "$IMG" >/dev/null 2>&1; chmod -R u+w "$T" 2>/dev/null; rm -rf "$T"; }
trap cleanup EXIT
mkdir -p "$T/bin" "$FAKE" "$HOME/Applications"
PASS=0 FAIL=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }

echo '#include <unistd.h>
int main(void) { sleep(600); return 0; }' > "$T/a.c"; cc -o "$T/a.out" "$T/a.c" || exit 1
make_app() { # <folder> <version>
  local a="$1/$NAME"; rm -rf "$a"; mkdir -p "$a/Contents/MacOS" "$a/Contents/Resources"
  cp "$T/a.out" "$a/Contents/MacOS/launcher"; head -c 3000000 /dev/urandom > "$a/Contents/Resources/blob"
  printf '<?xml version="1.0"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>io.github.selcore.silverpalace-launcher</string><key>CFBundleExecutable</key><string>launcher</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleShortVersionString</key><string>%s</string></dict></plist>' "$2" > "$a/Contents/Info.plist"
  printf '#!/bin/bash\nexit 0\n' > "$a/Contents/Resources/silverctl.sh"   # the updater runs its help before it takes a new app
  codesign -f -s - "$a" 2>/dev/null
}
release() { # <version>: what the fake GitHub calls the latest release
  make_app "$T/rel" "$1"; rm -f "$FAKE/zip"; ditto -c -k --keepParent "$T/rel/$NAME" "$FAKE/zip"
  printf '{"tag_name":"v%s","assets":[{"name":"SilverPalaceLauncher.zip","digest":"sha256:%s","browser_download_url":"https://github.com/SELCORE/silver-palace-launcher/releases/download/v%s/SilverPalaceLauncher.zip"}]}' \
    "$1" "$(shasum -a 256 "$FAKE/zip" | cut -d' ' -f1)" "$1" > "$FAKE/json"
}
cat > "$T/bin/curl" <<'SHIM'
#!/bin/bash
out="" url="" mode="$(cat "$FAKE/mode" 2>/dev/null)"
while [ $# -gt 0 ]; do case "$1" in -o) out="$2"; shift ;; https://*) url="$1" ;; esac; shift; done
[ "$mode" = offline ] && exit 6
case "$url" in
  https://api.github.com/*) cp "$FAKE/json" "$out" ;;
  *) echo x >> "$FAKE/downloads"
     case "$mode" in
       cut) head -c 1000000 "$FAKE/zip" > "$out"; exit 18 ;;
       wrong) head -c 1000000 "$FAKE/zip" > "$out" ;;
       slow) head -c 1000000 "$FAKE/zip" > "$out"; sleep 30 ;;
       *) cp "$FAKE/zip" "$out" || exit 23 ;;
     esac ;;
esac
SHIM
# a good app reads its result first thing after it opens (the updater waits for that, test/update-back.sh has the bad ones)
export UP; printf '#!/bin/bash\necho "$*" >> "$FAKE/opened"; mv "$UP/result" "$FAKE/result" 2>/dev/null; exit 0\n' > "$T/bin/open"; chmod +x "$T/bin/"*

ctl() { /bin/bash "$CTL" "$@" 2>&1; }
ver() { /usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist" 2>/dev/null || echo gone; }
whole() { codesign --verify --deep --strict "$APP" 2>/dev/null && echo yes || echo no; }
result() { local r; r="$(ctl update-result | sed -n 's/^update_result=//p')"; [ -n "$r" ] || r="$(cat "$FAKE/result" 2>/dev/null)"; rm -f "$FAKE/result"; echo "$r"; }
downloads() { wc -l < "$FAKE/downloads" 2>/dev/null | tr -d ' ' || echo 0; }
start_app() { "$APP/Contents/MacOS/launcher" & P=$!; PIDS="$PIDS $P"; disown; }
fresh() { # installed 0.4.5, GitHub has 0.4.6 (or $1)
  chmod -R u+w "$HOME" 2>/dev/null; rm -rf "$HOME/Library/Caches"/io.github* "$HOME/Applications"/.[!.]*; make_app "$HOME/Applications" 0.4.5
  release "${1:-0.4.6}"; rm -f "$FAKE/result"; : > "$FAKE/mode"; : > "$FAKE/downloads"; : > "$FAKE/opened"
}
prepare() { ctl self-update --app "$APP" --prepare; }
finishers() { pgrep -f "$UP/finish.sh" | wc -l | tr -d ' '; }
settle() { for _ in $(seq 150); do [ "$(finishers)" = 0 ] && break; sleep 0.1; done; }

echo "== which updates are quiet"
while read -r cur new want; do
  make_app "$HOME/Applications" "$cur"; sed "s/\"v[0-9.]*\"/\"v$new\"/" "$FAKE/json" > "$FAKE/j2" 2>/dev/null || { release "$new"; cp "$FAKE/json" "$FAKE/j2"; }
  mv "$FAKE/j2" "$FAKE/json"
  ok "$cur -> $new" "$(ctl check-update --app "$APP" | grep -v '^current=' | tr '\n' ' ' | sed 's/ $//')" "$want"
done <<'EOF'
0.4.5 0.4.6 update=0.4.6 update_quiet=1
0.4.5 0.4.12 update=0.4.12 update_quiet=1
0.4.9 0.4.10 update=0.4.10 update_quiet=1
0.4.5 0.5.0 update=0.5.0
0.4.5 0.5.1 update=0.5.1
0.4.5 1.4.6 update=1.4.6
0.4.5 0.4.5 update=none
0.4.6 0.4.5 update=none
0.4.5 0.4.5.1 update=0.4.5.1
0.4.5.10 0.4.5.11 update=0.4.5.11
0.4.5.10 0.4.6 update=0.4.6
0.0.0-abc 0.0.1 update=0.0.1
EOF

echo "== normal path"
fresh; ok "prepare" "$(prepare | tail -1)" "update-prepared=0.4.6"; prepare >/dev/null
ok "downloaded once" "$(downloads)" 1; ok "app untouched" "$(ver)" 0.4.5
start_app; ctl self-update --app "$APP" --wait-pid $P --on-quit >/dev/null; ok "waits for the app" "$(ver)" 0.4.5
kill $P; settle; ok "swapped on quit" "$(ver) $(whole)" "0.4.6 yes"; ok "not reopened" "$(cat "$FAKE/opened")" ""; ok "result" "$(result)" "ok 0.4.6"
fresh; prepare >/dev/null; start_app; ctl self-update --app "$APP" --wait-pid $P --background >/dev/null; kill $P; settle
ok "background swap" "$(ver) $(whole)" "0.4.6 yes"; ok "reopened without a window" "$(cat "$FAKE/opened")" "-W -g -j $APP --args --silver-background"

echo "== launcher opened again while the swap waits ($ROUNDS rounds)"
n=0; for ((round = 0; round < ROUNDS; round++)); do fresh; prepare >/dev/null; start_app; a=$P
  o="$(ctl self-update --app "$APP" --wait-pid $a --on-quit)"; start_app; b=$P; kill $a; settle
  [[ "$o" == *update-ready=* ]] && [ "$(ver)" = 0.4.5 ] && [ -z "$(result)" ] && n=$((n + 1)); kill $b; done
ok "not swapped under a running app" $n "$ROUNDS"
start_app; ctl self-update --app "$APP" --wait-pid $P --on-quit >/dev/null; kill $P; settle; ok "next quit still swaps" "$(ver) $(downloads)" "0.4.6 1"

echo "== cancelled"
fresh; prepare >/dev/null; start_app; o="$(ctl self-update --app "$APP" --wait-pid $P --background)"; ctl update-cancel; kill $P; settle
ok "swap was waiting" "$(echo "$o" | grep -c update-ready=)" 1; ok "not swapped" "$(ver)" 0.4.5; ok "not reopened" "$(cat "$FAKE/opened")" ""
start_app; ctl self-update --app "$APP" --wait-pid $P --on-quit >/dev/null; kill $P; settle; ok "works afterwards" "$(ver)" 0.4.6

echo "== logout signal while the swap waits"
fresh; prepare >/dev/null; start_app; ctl self-update --app "$APP" --wait-pid $P --on-quit >/dev/null
pkill -TERM -f "$UP/finish.sh"; pkill -HUP -f "$UP/finish.sh"; kill $P; settle; ok "app is whole" "$(ver) $(whole)" "0.4.6 yes"

echo "== two swaps at once ($ROUNDS rounds)"
n=0; for ((round = 0; round < ROUNDS; round++)); do fresh; prepare >/dev/null; start_app
  ctl self-update --app "$APP" --wait-pid $P --on-quit >/dev/null & ctl self-update --app "$APP" --wait-pid $P >/dev/null & wait %1 %2 2>/dev/null; sleep 0.3
  kill $P; settle; r="$(ver) $(whole) $(result)"; [ "$r" = "0.4.6 yes ok 0.4.6" ] && n=$((n + 1)) || echo "    $r"; done
ok "app is whole and new" $n "$ROUNDS"

echo "== bad downloads"
for m in offline cut wrong; do fresh; echo $m > "$FAKE/mode"; ok "$m: nothing prepared" "$(prepare | grep -c update-prepared)" 0
  ctl self-update --app "$APP" --on-quit >/dev/null; ok "$m: app untouched" "$(ver) $(whole)" "0.4.5 yes"
  : > "$FAKE/mode"; ok "$m: works later" "$(prepare | tail -1)" "update-prepared=0.4.6"; done
fresh; echo slow > "$FAKE/mode"; /bin/bash "$CTL" self-update --app "$APP" --prepare >/dev/null 2>&1 & k=$!; sleep 2; kill -9 $k; wait $k 2>/dev/null; pkill -9 -P $k 2>/dev/null
ctl self-update --app "$APP" --on-quit >/dev/null; ok "killed mid download: app untouched" "$(ver) $(whole)" "0.4.5 yes"
: > "$FAKE/mode"; ok "killed mid download: works later" "$(prepare | tail -1)" "update-prepared=0.4.6"
echo x >> "$UP/new.noindex/$NAME/Contents/Resources/blob"; ctl self-update --app "$APP" --on-quit >/dev/null; ok "damaged prepared app is not used" "$(ver)" 0.4.5
ok "damaged one is fetched again" "$(prepare | tail -1) $(downloads)" "update-prepared=0.4.6 3"

echo "== two downloads at once ($ROUNDS rounds)"
n=0; for ((round = 0; round < ROUNDS; round++)); do fresh; prepare >/dev/null & prepare >/dev/null & wait %1 %2 2>/dev/null
  prepare >/dev/null; ctl self-update --app "$APP" --on-quit >/dev/null; [ "$(ver) $(whole)" = "0.4.6 yes" ] && n=$((n + 1)); done
ok "app is whole and new" $n "$ROUNDS"

echo "== folder can't be written"
fresh; chmod a-w "$HOME/Applications"; ok "nothing prepared" "$(prepare | grep -c update-prepared)" 0; chmod u+w "$HOME/Applications"
prepare >/dev/null; start_app; ctl self-update --app "$APP" --wait-pid $P --on-quit >/dev/null; chmod a-w "$HOME/Applications"; kill $P; settle; chmod u+w "$HOME/Applications"
ok "locked at swap time: app untouched" "$(ver) $(whole)" "0.4.5 yes"; ok "locked at swap time: reported" "$(result | cut -c1-4)" fail

echo "== full disk"
fresh; mkdir -p "$HOME/Library/Caches"; hdiutil create -quiet -size 4m -fs HFS+ -volname sptest "$T/small.dmg" && hdiutil attach -quiet -nobrowse -mountpoint "$HOME/Library/Caches" "$T/small.dmg" && IMG="$HOME/Library/Caches"
if [ -n "$IMG" ]; then
  ok "nothing prepared" "$(prepare | grep -c update-prepared)" 0; ctl self-update --app "$APP" --on-quit >/dev/null; ok "app untouched" "$(ver) $(whole)" "0.4.5 yes"
  hdiutil detach -quiet -force "$IMG"; IMG=""; ok "works with space again" "$(prepare | tail -1)" "update-prepared=0.4.6"
else echo "  skipped: no disk image"; fi

echo "== rollback"
prepare >/dev/null; ctl self-update --app "$APP" --on-quit >/dev/null; ok "updated" "$(ver)" 0.4.6
ctl self-rollback --app "$APP" >/dev/null; ok "back" "$(ver) $(whole) $(result)" "0.4.5 yes back 0.4.5 0.4.6"

echo "== the kept launcher stays out of Spotlight (.noindex), also one that 0.5.0 and older left in previous/"
C="${UP%/update}"
kept() { ctl self-rollback --check | sed -n 's/^rollback=//p'; }
old_place() { rm -rf "$C/previous"; make_app "$C/previous" "$1"; }
seen() { find "$C" "$HOME/Applications" -name '*.app' -prune 2>/dev/null | grep -v '\.noindex/' | sed "s|$HOME/||" | tr '\n' ' '; }
fresh; prepare >/dev/null; ok "a waiting update can't be found" "$(seen)" "Applications/$NAME "
ctl self-update --app "$APP" --on-quit >/dev/null; ok "after an update: one app to find, old one kept" "$(seen)$(kept)" "Applications/$NAME 0.4.5"
fresh; old_place 0.4.4; ok "old place: found and moved" "$(kept) $(seen)" "0.4.4 Applications/$NAME "
ctl self-rollback --app "$APP" >/dev/null; ok "old place: goes back" "$(ver) $(whole) $(result) $(kept)" "0.4.4 yes back 0.4.4 0.4.5 none"
fresh; old_place 0.4.4; start_app; ctl self-rollback --app "$APP" --wait-pid $P >/dev/null; kill $P; settle; ok "old place: goes back when the app quits" "$(ver) $(whole)" "0.4.4 yes"
fresh; make_app "$C/previous.noindex" 0.4.3; old_place 0.4.4; ok "both places: the old one is newer, it wins" "$(kept) $(seen)" "0.4.4 Applications/$NAME "
fresh; old_place 0.4.3; prepare >/dev/null; ctl self-update --app "$APP" --on-quit >/dev/null; ok "update over an old place keeps the right one" "$(kept) $(seen)" "0.4.5 Applications/$NAME "
fresh; mkdir -p "$C/previous"; make_app "$C/previous.noindex" 0.4.4; ok "empty old folder changes nothing" "$(kept)" 0.4.4
fresh; old_place 0.4.4; echo x >> "$C/previous/$NAME/Contents/Resources/blob"; ctl self-rollback --app "$APP" >/dev/null; ok "damaged one in the old place: app untouched" "$(ver) $(whole)" "0.4.5 yes"
fresh; old_place 0.4.4; chmod a-w "$C"; ok "can't be moved: still found" "$(kept)" 0.4.4
ctl self-rollback --app "$APP" >/dev/null; chmod u+w "$C"; ok "can't be moved: app is whole" "$(whole)" yes
n=0; for ((round = 0; round < ROUNDS; round++)); do fresh; old_place 0.4.4; k=(); for _ in 1 2 3 4; do kept >/dev/null & k+=("$!"); done; wait "${k[@]}" 2>/dev/null; [ "$(kept) $(seen)" = "0.4.4 Applications/$NAME " ] && n=$((n + 1)); done
ok "four checks at once never lose it" $n "$ROUNDS"

echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]

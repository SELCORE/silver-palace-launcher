#!/bin/bash
# TEMP, GitHub runner only: drives the real app through quiet/loud updates
[ "${GITHUB_ACTIONS:-}" = true ] || exit 1
S="$1"; ID=io.github.selcore.silverpalace-launcher; NAME="Silver Palace Launcher.app"
A="$HOME/Applications/$NAME"; UP="$HOME/Library/Caches/$ID/update"; export FAKE=/tmp/fake; mkdir -p "$FAKE" "$HOME/Applications" /tmp/bin
case "$S" in loud) NEW=0.5.0 ;; *) NEW=0.4.6 ;; esac
ditto "build/$NAME" "$A"; mkdir -p /tmp/rel; ditto "build/$NAME" "/tmp/rel/$NAME"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $NEW" "/tmp/rel/$NAME/Contents/Info.plist"; codesign --force --deep -s - "/tmp/rel/$NAME"
ditto -c -k --keepParent "/tmp/rel/$NAME" $FAKE/zip
printf '{"tag_name":"v%s","assets":[{"name":"SilverPalaceLauncher.zip","digest":"sha256:%s","browser_download_url":"https://github.com/SELCORE/silver-palace-launcher/releases/download/v%s/SilverPalaceLauncher.zip"}]}' $NEW $(shasum -a 256 $FAKE/zip | cut -d' ' -f1) $NEW > $FAKE/json
sed -n "/^cat > .*bin\/curl/,/^SHIM/p" test/self-update.sh | sed '1d;$d' > /tmp/bin/curl; chmod +x /tmp/bin/curl
export PATH="/tmp/bin:$PATH"
defaults write $ID "$CHOSEN" -string en; defaults write $ID AppleLanguages -array en; defaults write $ID needSetupMode -bool false
ver() { /usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$A/Contents/Info.plist"; }
t0=$SECONDS; log() { echo "E2E $S +$((SECONDS - t0))s: $*"; }
state() { log "$1: installed=$(ver) running=[$(pgrep -fl MacOS/SilverPalaceLauncher | tr '\n' ' ')] ready=$(cat "$UP/ready" 2>/dev/null) defaults=$(defaults read $ID | grep autoUpdate | tr -d '\n ')"; }
shot() { screencapture -x /tmp/s.png && sips -Z 900 -s format jpeg -s formatOptions 45 /tmp/s.png --out /tmp/s.jpg >/dev/null; echo "SHOT $S-$1 $(base64 < /tmp/s.jpg | tr -d '\n')"; }
run() { "$A/Contents/MacOS/SilverPalaceLauncher" "$@" >/tmp/app.log 2>&1 & disown; }
quit() { osascript -e "tell application id \"$ID\" to quit" || log "quit failed"; }
gone() { for _ in $(seq 40); do pgrep -f MacOS/SilverPalaceLauncher >/dev/null || return 0; sleep 0.5; done; log "still running"; }
ready() { for _ in $(seq 60); do [ -f "$UP/ready" ] && break; sleep 0.5; done; sleep 4; }
case "$S" in
  quit) run; ready; state "found"; shot banner; quit; gone; sleep 4; state "after quit"; run; sleep 8; state "next start"; shot next; quit ;;
  loud) echo slow > $FAKE/mode; run; sleep 12; state "found"; shot banner ;;
  menubar) run; ready; state "found"; osascript -e 'tell application "System Events" to tell process "SilverPalaceLauncher" to click (first button of window 1 whose subrole is "AXCloseButton")' || osascript -e 'tell application "System Events" to keystroke "w" using command down'
    sleep 5; shot closed; sleep 75; state "80s after close"; ps -axo command | grep '[s]ilver-background'; shot hidden ;;
  killed) run; ready; state "found"; pkill -9 -f MacOS/SilverPalaceLauncher; gone; run; sleep 16; state "started again"; shot next ;;
  stuck) echo cut > $FAKE/mode; for i in 1 2 3; do run; sleep 11; state "run $i"; [ $i = 3 ] && shot banner; [ $i = 1 ] && shot first; quit; gone; done ;;
esac

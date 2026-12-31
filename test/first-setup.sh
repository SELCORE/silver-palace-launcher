#!/bin/bash
# The first screen of the app: one press has to be enough, and it has to fit in every language. Then the
# windows of Game Start and crashes: each comes once. And the bar with the download card goes through its states.
# And the one update button: what it runs, in which order, and that the app goes on after it was replaced and opened again.
# And the log window with its copy button. And every tab of Settings. And the controller check, with made up controllers.
# The app's own code with a fake silverctl.sh, own settings, nothing opens on the screen. Needs swiftc, so only a mac runs it.
#   test/first-setup.sh [folder for the pictures]
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
if ! command -v swiftc >/dev/null 2>&1; then
  if [ "$(uname)" = Darwin ]; then echo "FAIL no swiftc on this mac"; exit 1; fi
  echo "skipped: no swiftc here, the mac job runs it"; exit 0
fi
# the command line tools alone can't compile @State, xcode can (same check as build-app.sh)
if ! xcrun --find actool >/dev/null 2>&1 && [ -d /Applications/Xcode.app/Contents/Developer ]; then export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer; fi
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
SHOTS="${1:-$T/shots}"; A="$T/FirstSetup.app/Contents"
mkdir -p "$SHOTS" "$T/src" "$T/home" "$A/MacOS" "$A/Resources"
cp app/*.swift test/first-setup.swift "$T/src/"; sed -i '' 's/^@main$//' "$T/src/Launcher.swift"
swiftc -Onone -parse-as-library -target arm64-apple-macos14.0 -o "$A/MacOS/FirstSetup" "$T/src/"*.swift || exit 1
cp -R app/Localization/*.lproj "$A/Resources/"
cat > "$A/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>io.github.selcore.first-setup-test</string>
  <key>CFBundleExecutable</key><string>FirstSetup</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
</dict></plist>
P
cat > "$A/Resources/silverctl.sh" <<'C'
#!/bin/bash
echo "$*" >> "$SILVER_HOME/did"
case "$*" in
  status|settings) cat "$SILVER_HOME/$1" ;;
  perf-mode) cat "$SILVER_HOME/perf" 2>/dev/null || echo perf_mode=quiet ;;
  download-status) cat "$SILVER_HOME/$1" 2>/dev/null || true ;;
  mac-check) printf '%s\n' "spec_chip=Apple M4" spec_mem_gb=16 spec_gpu_cores=10 spec_macos=15.7 spec_air=1 rec_preset=quiet rec_perf=quiet rec_retina=0 rec_vram_cap=1 rec_runtime_flavor=standard rec_power_preset=1 rec_bg_fps=20 ;;
  install-runtime*) [ ! -f "$SILVER_HOME/fail" ] || { echo "오류: no network"; exit 1; }
    case "$*" in *--stop-*) ;; *) exit 0 ;; esac   # only the button's one puts it in, the automatic one leaves the page with a new Wine as it is
    sed -i '' -e '/^runtime_update=/d' -e 's/^runtime=.*/runtime=silver-wine-sp99/' "$SILVER_HOME/status" ;;
  check-update*) cat "$SILVER_HOME/check-update" 2>/dev/null || echo "update=unknown" ;;
  self-update*) [ ! -f "$SILVER_HOME/fail-launcher" ] || { echo "오류: bad signature"; exit 1; }; echo "update-ready=1" ;;
  update-result) cat "$SILVER_HOME/result" 2>/dev/null || true; rm -f "$SILVER_HOME/result" ;;
  "crash-fix rt") echo "crash_fix=rt" ;;
  redact) [ ! -f "$SILVER_HOME/fail" ] || exit 1; sed 's/secret/<hidden>/' ;;
  "mac-check --apply") sleep 0.7; [ ! -f "$SILVER_HOME/fail" ] || exit 1; echo "$* done" >> "$SILVER_HOME/did" ;;
esac
C
export SILVER_HOME="$T/home"
bad=0
"$A/MacOS/FirstSetup" flow || bad=1
"$A/MacOS/FirstSetup" download -AppleLanguages "(en)" || bad=1
rm -f "$SILVER_HOME/quit"; "$A/MacOS/FirstSetup" update || bad=1
if [ -f "$SILVER_HOME/quit" ]; then echo "  ok   the app quit for the new launcher"; else echo "  FAIL the app didn't quit for the new launcher"; bad=1; fi
cp "$A/Info.plist" "$T/old.plist"; sed -i '' 's|<string>0</string>|<string>1</string>|' "$A/Info.plist"; echo "update_result=ok 1" > "$SILVER_HOME/result"   # what the swap does
"$A/MacOS/FirstSetup" update-rest || bad=1; cp "$T/old.plist" "$A/Info.plist"
for l in app/Localization/*.lproj; do l="$(basename "$l" .lproj)"; "$A/MacOS/FirstSetup" shot "$SHOTS/$l.png" -AppleLanguages "($l)" || bad=1; "$A/MacOS/FirstSetup" bar "$SHOTS/download-$l" -AppleLanguages "($l)" || bad=1; "$A/MacOS/FirstSetup" update-card "$SHOTS/update-$l" -AppleLanguages "($l)" || bad=1; "$A/MacOS/FirstSetup" log "$SHOTS/log-$l" -AppleLanguages "($l)" || bad=1; "$A/MacOS/FirstSetup" pads "$SHOTS/pads-$l" -AppleLanguages "($l)" || bad=1; for o in 0 1; do SILVER_TEST_UNFOLD=$o "$A/MacOS/FirstSetup" settings "$SHOTS/settings-$l" -AppleLanguages "($l)" || bad=1; done; done
exit $bad

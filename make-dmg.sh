#!/bin/bash
# Packages build/app.noindex/Silver Palace Launcher.app for release:
#   build/SilverPalaceLauncher.dmg  install image (the app + a link to Applications)
#   build/SilverPalaceLauncher.zip  what the in-app updater downloads (silverctl.sh self-update);
#                                   "Silver Palace Launcher.app" must be at the top of the zip
# Usage: ./build-app.sh && ./make-dmg.sh
# CHANNEL=beta: build/app.noindex/Beta Silver Palace Launcher.app -> build/BetaSilverPalaceLauncher.dmg / .zip
set -euo pipefail
cd "$(dirname "$0")"
if [ "${CHANNEL:-stable}" = beta ]; then NAME="Beta Silver Palace Launcher"; else NAME="Silver Palace Launcher"; fi
APP="build/app.noindex/$NAME.app"
DMG="build/${NAME// /}.dmg"
ZIP="build/${NAME// /}.zip"
[ -d "$APP" ] || { echo "Build the app first: ./build-app.sh" >&2; exit 1; }

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
ditto --norsrc --noextattr "$APP" "$STAGE/$NAME.app"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname "$NAME" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
echo "Created $DMG"

rm -f "$ZIP"
ditto -c -k --norsrc --noextattr --keepParent "$APP" "$ZIP"
echo "Created $ZIP"

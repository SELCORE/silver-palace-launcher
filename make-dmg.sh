#!/bin/bash
# Packages build/Silver Palace Launcher.app for release:
#   build/SilverPalaceLauncher.dmg  install image (the app + a link to Applications)
#   build/SilverPalaceLauncher.zip  what the in-app updater downloads (silverctl.sh self-update);
#                                   "Silver Palace Launcher.app" must be at the top of the zip
# Usage: ./build-app.sh && ./make-dmg.sh
set -euo pipefail
cd "$(dirname "$0")"
APP="build/Silver Palace Launcher.app"
DMG="build/SilverPalaceLauncher.dmg"
ZIP="build/SilverPalaceLauncher.zip"
[ -d "$APP" ] || { echo "Build the app first: ./build-app.sh" >&2; exit 1; }

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
ditto --norsrc --noextattr "$APP" "$STAGE/Silver Palace Launcher.app"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname "Silver Palace Launcher" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
echo "Created $DMG"

rm -f "$ZIP"
ditto -c -k --norsrc --noextattr --keepParent "$APP" "$ZIP"
echo "Created $ZIP"

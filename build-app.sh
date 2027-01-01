#!/bin/bash
# Builds the launcher app: ./build-app.sh  ->  build/app.noindex/Silver Palace Launcher.app
# CHANNEL=beta ./build-app.sh  ->  build/app.noindex/Beta Silver Palace Launcher.app: own bundle id (.beta), own data folder
#   (a copy of the normal app's on first start), updates only from the private beta server (beta/README.md).
#   BETA_URL=https://... sets the server; default is the url beta/setup.sh saved in ~/.silver-beta/url.
# STRICT=1 (CI): compiler warnings stop the build. Off by default, a newer Xcode may warn about more.
set -euo pipefail
cd "$(dirname "$0")"
VERSION="${VERSION:-0.2.0}"
CHANNEL="${CHANNEL:-stable}"
case "$CHANNEL" in
  stable) APP_NAME="Silver Palace Launcher"; BUNDLE_ID="io.github.selcore.silverpalace-launcher" ;;
  beta) APP_NAME="Beta Silver Palace Launcher"; BUNDLE_ID="io.github.selcore.silverpalace-launcher.beta" ;;
  *) echo "CHANNEL must be stable or beta" >&2; exit 1 ;;
esac
# .noindex: macOS leaves such a folder out of Spotlight and Launch Services. in plain build/ every old clone added one more
# launcher to the search results.
APP="build/app.noindex/$APP_NAME.app"
SWIFT_STRICT=() C_STRICT=()
if [ "${STRICT:-0}" = 1 ]; then
  SWIFT_STRICT=(-warnings-as-errors) C_STRICT=(-Werror)
  # the texts the app really looks up, straight from the compiler (checked right after the build)
  rm -rf build/strings; mkdir -p build/strings; SWIFT_STRICT+=(-emit-localized-strings -emit-localized-strings-path "$PWD/build/strings")
fi
rm -rf "$APP" "build/$APP_NAME.app"   # lint: ok visible-app the second one is where older versions of this script put it
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc ${SWIFT_STRICT[@]+"${SWIFT_STRICT[@]}"} -O -parse-as-library -target arm64-apple-macos14.0 \
  -o "$APP/Contents/MacOS/SilverPalaceLauncher" app/*.swift
if [ "${STRICT:-0}" = 1 ]; then python3 app/Localization/check-strings.py --compiled build/strings; fi
cp silverctl.sh "$APP/Contents/Resources/silverctl.sh"; chmod +x "$APP/Contents/Resources/silverctl.sh"
app/licenses.sh "$APP/Contents/Resources/licenses"
cp update-finish.sh "$APP/Contents/Resources/update-finish.sh"
mkdir "$APP/Contents/Resources/silverctl"; cp silverctl/*.sh "$APP/Contents/Resources/silverctl/"
STRICT="${STRICT:-0}" ./build-core.sh "$APP/Contents/Resources/silvercore"   # the Swift side of silverctl
if [ "$CHANNEL" = beta ]; then
  echo beta > "$APP/Contents/Resources/channel"
  BETA_URL="${BETA_URL:-$(cat "$HOME/.silver-beta/url" 2>/dev/null || true)}"
  if [ -n "$BETA_URL" ]; then echo "${BETA_URL%/}" > "$APP/Contents/Resources/beta-url"
  else echo "warning: no BETA_URL (run beta/setup.sh first), the beta app won't find updates" >&2; fi
fi
# spvram.dylib: loaded into Wine on Macs with 16 GB or less so D3DMetal tells the game a smaller graphics memory budget
clang ${C_STRICT[@]+"${C_STRICT[@]}"} -O2 -Wall -fno-objc-arc -dynamiclib -arch x86_64 -arch arm64 -mmacosx-version-min=14.0 -lobjc \
  -o "$APP/Contents/Resources/spvram.dylib" app/spvram.m
# spsensors: CPU/GPU power (IOReport) and temperature (SMC) every 10 s while the game runs, no admin password (perf-series, main screen)
clang -O2 -Wall -arch arm64 -mmacosx-version-min=14.0 -framework IOKit -framework CoreFoundation \
  -o "$APP/Contents/Resources/spsensors" app/spsensors.c
# spdiscord: runs next to the game as silverpalace.exe so Discord notices the game
clang ${C_STRICT[@]+"${C_STRICT[@]}"} -O2 -Wall -fobjc-arc -arch arm64 -mmacosx-version-min=14.0 -framework AppKit \
  -o "$APP/Contents/Resources/spdiscord" app/spdiscord.m
# spnotch: switches the screen to the mode below the notch while the game runs (setting notch_fit)
clang ${C_STRICT[@]+"${C_STRICT[@]}"} -O2 -Wall -fobjc-arc -arch arm64 -mmacosx-version-min=14.0 -framework AppKit \
  -o "$APP/Contents/Resources/spnotch" app/spnotch.m
# Translations: app/Localization/<code>.lproj (Localizable.strings for the UI; the app name stays English)
for d in app/Localization/*.lproj; do [ -d "$d" ] && ditto "$d" "$APP/Contents/Resources/$(basename "$d")"; done
# spwin.exe: Win32 helper run inside Wine that hides the official launcher window (needs mingw-w64: brew install mingw-w64)
if command -v x86_64-w64-mingw32-gcc >/dev/null 2>&1; then
  x86_64-w64-mingw32-gcc ${C_STRICT[@]+"${C_STRICT[@]}"} -O2 -Wall -municode -mconsole -s -o "$APP/Contents/Resources/spwin.exe" app/spwin.c
  # spgfx.exe: graphics check-up run inside Wine with no game (./silverctl.sh gfx-probe; its output goes into problem reports)
  x86_64-w64-mingw32-gcc ${C_STRICT[@]+"${C_STRICT[@]}"} -O1 -Wall -mconsole -s -o "$APP/Contents/Resources/spgfx.exe" app/spgfx.c -ldxgi -ld3d11 -ldxguid -luuid
  # FSR frame generation -> MetalFX bridge, loaded as a Wine builtin only when the user turns on fsr_metalfx (app/fsrmfx/README.md)
  app/fsrmfx/build.sh "$PWD/$APP/Contents/Resources/fsrmfx/x86_64-windows"
else
  echo "Warning: x86_64-w64-mingw32-gcc not found; building without spwin.exe (the official launcher window will stay visible)." >&2
fi
# App icon: AppIcon.icon (Icon Composer) -> Assets.car for macOS 26+ when Xcode's actool can compile it,
# then AppIcon.png -> AppIcon.icns (Big Sur grid) for macOS 14/15. See app/Icon/README.md.
ICON_TMP="$(mktemp -d)"; ICON_NAME=""; : >"$ICON_TMP/actool.log"
# actool ships with Xcode, not the Command Line Tools: use Xcode even when xcode-select points at the CLT.
if ! xcrun --find actool >/dev/null 2>&1 && [ -d /Applications/Xcode.app/Contents/Developer ]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
compile_icon() {
  # 경로는 전부 절대 경로로: actool의 도우미(ibtoold)는 처음 쓴 빌드 폴더를 기준으로 상대 경로를 풀어요
  xcrun actool "$PWD/app/Icon/AppIcon.icon" --compile "$PWD/$APP/Contents/Resources" --platform macosx \
    --minimum-deployment-target 14.0 --app-icon AppIcon --output-partial-info-plist "$ICON_TMP/partial.plist" >"$ICON_TMP/actool.log" 2>&1 &&
    [ -f "$APP/Contents/Resources/Assets.car" ]
}
if xcrun --find actool >/dev/null 2>&1; then
  # actool's helper daemon (ibtoold) outlives a build and keeps that build's folder as its working directory;
  # once the folder is deleted every later call fails with "currentDirectoryPath is unexpectedly nil". Restart it once.
  if ! compile_icon && grep -q "currentDirectoryPath" "$ICON_TMP/actool.log"; then
    pkill -x ibtoold 2>/dev/null || true; sleep 1
    compile_icon || true
  fi
fi
if [ -f "$APP/Contents/Resources/Assets.car" ]; then
  ICON_NAME="<key>CFBundleIconName</key><string>AppIcon</string>"
else
  echo "Warning: no Assets.car (actool from Xcode 26+ could not compile app/Icon/AppIcon.icon); macOS 26+ will show the .icns icon in a frame." >&2
  sed 's/^/  actool: /' "$ICON_TMP/actool.log" >&2
fi
mkdir -p "$ICON_TMP/AppIcon.iconset"
for s in 16 32 128 256 512; do
  sips -z $s $s app/Icon/AppIcon.png --out "$ICON_TMP/AppIcon.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) app/Icon/AppIcon.png --out "$ICON_TMP/AppIcon.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICON_TMP/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$ICON_TMP"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>$APP_NAME</string>
  <key>CFBundleDisplayName</key><string>$APP_NAME</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>ko</string><string>en</string><string>ja</string><string>zh-Hans</string><string>zh-Hant</string><string>th</string><string>fr</string><string>de</string><string>es</string><string>ru</string><string>pt-BR</string><string>id</string></array>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleExecutable</key><string>SilverPalaceLauncher</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  $ICON_NAME
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.games</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
EOF
codesign --force --deep -s - "$APP"
echo "Built $APP"

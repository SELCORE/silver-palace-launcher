#!/bin/bash
# 실버 팰리스 런처 .app을 만들어요: ./build-app.sh  →  build/Silver Palace Launcher.app
set -euo pipefail
cd "$(dirname "$0")"
VERSION="${VERSION:-0.2.0}"
APP="build/Silver Palace Launcher.app"
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -parse-as-library -target arm64-apple-macos14.0 \
  -o "$APP/Contents/MacOS/SilverPalaceLauncher" app/Launcher.swift
cp silverctl.sh "$APP/Contents/Resources/silverctl.sh"; chmod +x "$APP/Contents/Resources/silverctl.sh"
# spwin.exe: Win32 helper run inside Wine that hides the official launcher window (needs mingw-w64: brew install mingw-w64)
if command -v x86_64-w64-mingw32-gcc >/dev/null 2>&1; then
  x86_64-w64-mingw32-gcc -O2 -Wall -municode -mconsole -s -o "$APP/Contents/Resources/spwin.exe" app/spwin.c
else
  echo "Warning: x86_64-w64-mingw32-gcc not found; building without spwin.exe (the official launcher window will stay visible)." >&2
fi
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Silver Palace Launcher</string>
  <key>CFBundleDisplayName</key><string>실버 팰리스 런처</string>
  <key>CFBundleIdentifier</key><string>io.github.selcore.silverpalace-launcher</string>
  <key>CFBundleExecutable</key><string>SilverPalaceLauncher</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.games</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
EOF
codesign --force --deep -s - "$APP"
echo "만들었어요: $APP"

#!/bin/bash
# Other apps that use a lot of memory, told before Game Start (app/HeavyApps.swift): when it's worth a window, and what the mac
# really says about a fake app with helper processes. The fake app holds 500 MB for a few seconds. Needs swiftc, so only a mac runs it.
set -euo pipefail
cd "$(dirname "$0")/.."
if ! command -v swiftc >/dev/null 2>&1; then
  if [ "$(uname)" = Darwin ]; then echo "FAIL no swiftc on this mac"; exit 1; fi
  echo "skipped: no swiftc here, the mac job runs it"; exit 0
fi
T="$(cd "$(mktemp -d)" && pwd -P)"
trap 'for p in $(cat "$T"/*.pid 2>/dev/null); do kill -9 "$p" 2>/dev/null || true; done; rm -rf "$T"' EXIT
swiftc -parse-as-library -warnings-as-errors -o "$T/heavy-apps" app/HeavyApps.swift app/GameUsage.swift test/heavy-apps.swift
fake() { # <folder> <name>  a Mac app that holds memory; its helper sits inside it, the loose one outside
  local a="$1/$2.app/Contents"
  mkdir -p "$a/MacOS" "$a/Helpers/Inner.app/Contents/MacOS"
  cp "$T/heavy-apps" "$a/MacOS/$2"; cp "$T/heavy-apps" "$a/Helpers/Inner.app/Contents/MacOS/Inner"; cp "$T/heavy-apps" "$1/loose"
  cat > "$a/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>io.github.selcore.test.$2</string><key>CFBundleName</key><string>$2</string>
  <key>CFBundleExecutable</key><string>$2</string><key>CFBundlePackageType</key><string>APPL</string><key>LSUIElement</key><true/>
</dict></plist>
P
  codesign -s - -f --deep "$1/$2.app" 2>/dev/null
}
mkdir -p "$T/ours"; fake "$T" Hog; fake "$T/ours" OurWine
"$T/heavy-apps" check "$T"

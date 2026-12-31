#!/bin/bash
# Which controllers are connected and how, for Settings > Game > Check Controller (app/PadInfo.swift). Made up hardware, no app, no
# window. On a mac it also reads the real list once. The window itself is in test/first-setup.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
if ! command -v swiftc >/dev/null 2>&1; then
  if [ "$(uname)" = Darwin ]; then echo "FAIL no swiftc on this mac"; exit 1; fi
  echo "skipped: no swiftc here, CI runs it"; exit 0
fi
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
swiftc -parse-as-library -warnings-as-errors -o "$T/pad-check" app/PadInfo.swift test/pad-check.swift
"$T/pad-check"

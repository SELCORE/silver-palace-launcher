#!/bin/bash
# What silverctl prints reaches the app whole, also when it ends right after printing (app/ToolOutput.swift). Runs tiny programs
# thousands of times, and the old way next to it to show the runner is busy enough to break it. No app and no window. Needs swiftc,
# so it only really runs on a mac.
set -euo pipefail
cd "$(dirname "$0")/.."
if ! command -v swiftc >/dev/null 2>&1; then
  if [ "$(uname)" = Darwin ]; then echo "FAIL no swiftc on this mac"; exit 1; fi
  echo "skipped: no swiftc here, the mac job runs it"; exit 0
fi
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
swiftc -parse-as-library -warnings-as-errors -o "$T/tool-output" app/ToolOutput.swift test/tool-output.swift
"$T/tool-output"

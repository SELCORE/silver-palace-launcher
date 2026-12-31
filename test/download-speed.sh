#!/bin/bash
# The download speed the app shows (app/Download.swift): bursts, silences, a clock that jumps, sleep, and the time left.
# Compiles it with a small test program, no app and no window. Needs swiftc, so only a mac runs it.
set -euo pipefail
cd "$(dirname "$0")/.."
if ! command -v swiftc >/dev/null 2>&1; then
  if [ "$(uname)" = Darwin ]; then echo "FAIL no swiftc on this mac"; exit 1; fi
  echo "skipped: no swiftc here, the mac job runs it"; exit 0
fi
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
swiftc -parse-as-library -warnings-as-errors -o "$T/download-speed" app/Download.swift test/download-speed.swift
"$T/download-speed"

#!/bin/bash
# The app's own count of starts that never got ready (app/StartGuard.swift): when it goes back to the previous launcher
# and when it must not. Compiles it with a small test program, no app and no window. Needs swiftc, so only a mac runs it.
set -euo pipefail
cd "$(dirname "$0")/.."
if ! command -v swiftc >/dev/null 2>&1; then
  if [ "$(uname)" = Darwin ]; then echo "FAIL no swiftc on this mac"; exit 1; fi
  echo "skipped: no swiftc here, the mac job runs it"; exit 0
fi
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
swiftc -parse-as-library -warnings-as-errors -o "$T/start-guard" app/StartGuard.swift test/start-guard.swift
"$T/start-guard"

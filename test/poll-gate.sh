#!/bin/bash
# The gate the app puts in front of its background status commands (app/Poll.swift): never two of the same at once,
# one more read when something changed meanwhile, slower when nothing is going on. Compiles the gate with a small test
# program, no app and no window. Needs swiftc, so it only really runs on a mac.
set -euo pipefail
cd "$(dirname "$0")/.."
if ! command -v swiftc >/dev/null 2>&1; then
  if [ "$(uname)" = Darwin ]; then echo "FAIL no swiftc on this mac"; exit 1; fi
  echo "skipped: no swiftc here, the mac job runs it"; exit 0
fi
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
swiftc -parse-as-library -warnings-as-errors -o "$T/poll-gate" app/Poll.swift test/poll-gate.swift
"$T/poll-gate"

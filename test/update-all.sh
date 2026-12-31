#!/bin/bash
# The one update button: launcher, Wine, game in turn, over the launcher's own restart, cut off anywhere, damaged notes
# (app/UpdateAll.swift). Compiles it with a small test program, no app and no window. Any swiftc will do, linux too.
set -euo pipefail
cd "$(dirname "$0")/.."
if ! command -v swiftc >/dev/null 2>&1; then
  if [ "$(uname)" = Darwin ] || [ -n "${CI:-}" ]; then echo "FAIL no swiftc here"; exit 1; fi
  echo "skipped: no swiftc here"; exit 0
fi
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
swiftc -parse-as-library -warnings-as-errors -o "$T/update-all" app/UpdateAll.swift test/update-all.swift
"$T/update-all"

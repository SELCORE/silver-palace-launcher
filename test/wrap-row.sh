#!/bin/bash
# The links under the title wrap instead of pushing the main window's buttons out (app/WrapRow.swift), measured with the real
# words of all 12 languages. Compiles it with a small test program, no app and no window. Needs swiftc, so only a mac runs it.
set -euo pipefail
cd "$(dirname "$0")/.."
if ! command -v swiftc >/dev/null 2>&1; then
  if [ "$(uname)" = Darwin ]; then echo "FAIL no swiftc on this mac"; exit 1; fi
  echo "skipped: no swiftc here, the mac job runs it"; exit 0
fi
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
swiftc -parse-as-library -warnings-as-errors -o "$T/wrap-row" app/WrapRow.swift test/wrap-row.swift
"$T/wrap-row"

#!/bin/bash
# The copy button of the log window: the real silverctl.sh masks the text, and nothing is copied when that breaks
# (app/LogCopy.swift with a test program, made up values, temp folders). Needs swiftc, so only a mac runs it.
#   test/log-copy.sh
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
if ! command -v swiftc >/dev/null 2>&1; then
  if [ "$(uname)" = Darwin ]; then echo "FAIL no swiftc on this mac"; exit 1; fi
  echo "skipped: no swiftc here, the mac job runs it"; exit 0
fi
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/user" SILVER_HOME="$T/home"; mkdir -p "$HOME" "$SILVER_HOME"
echo 'exit 1' > "$T/fails.sh"
echo 'exit 0' > "$T/silent.sh"
echo 'head -c 1000; exit 1' > "$T/half.sh"
echo 'cat; kill -9 $$' > "$T/killed.sh"
echo 'sleep 5' > "$T/hangs.sh"
swiftc -parse-as-library -warnings-as-errors -target arm64-apple-macos14.0 -o "$T/log-copy" app/LogCopy.swift test/log-copy.swift && "$T/log-copy" "$PWD/silverctl.sh" "$T"

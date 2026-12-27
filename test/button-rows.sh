#!/bin/bash
# The buttons of the GPU stall banner keep their full text and wrap into rows (app/ButtonRows.swift). Needs a Mac (SwiftUI).
set -u
cd "$(dirname "$0")/.." || exit 1
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
swiftc -parse-as-library -warnings-as-errors -target arm64-apple-macos14.0 -o "$T/button-rows" app/ButtonRows.swift test/button-rows.swift && "$T/button-rows"

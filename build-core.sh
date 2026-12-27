#!/bin/bash
# Builds silvercore, the Swift side of silverctl (core/*.swift):  ./build-core.sh [<file>]   default: build/silvercore
# On a mac for the launcher app, on linux only for the tests. STRICT=1: warnings stop the build.
set -euo pipefail
cd "$(dirname "$0")"
out="${1:-build/silvercore}"; opts=()
if [ "${STRICT:-0}" = 1 ]; then opts+=(-warnings-as-errors); fi
if [ "$(uname)" = Darwin ]; then opts+=(-target arm64-apple-macos14.0); fi
mkdir -p "$(dirname "$out")"
swiftc ${opts[@]+"${opts[@]}"} -O -o "$out" core/*.swift

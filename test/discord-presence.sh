#!/bin/bash
# The stand-in that lets Discord see the game (app/spdiscord.m, app/DiscordPresence.swift): it has what Discord looks for,
# runs once, and goes with the game, with the switch and with an update. The "games" are sleeps, Discord isn't needed.
# Needs swiftc and a logged in screen, so only a mac runs it.
set -euo pipefail
cd "$(dirname "$0")/.."
if ! command -v swiftc >/dev/null 2>&1; then
  if [ "$(uname)" = Darwin ]; then echo "FAIL no swiftc on this mac"; exit 1; fi
  echo "skipped: no swiftc here, the mac job runs it"; exit 0
fi
T="$(mktemp -d)"; T="$(cd "$T" && pwd -P)"; trap 'rm -rf "$T"' EXIT   # without its file a copy ends, so none is left behind
eval "$(sed -n '/^clang.*\\$/{N;/spdiscord\.m$/p;}' build-app.sh | sed "s|\$APP/Contents/Resources|$T|")"   # built as in the app
swiftc -parse-as-library -warnings-as-errors -o "$T/test" app/DiscordPresence.swift test/discord-presence.swift
"$T/test" "$T/spdiscord" "$T"

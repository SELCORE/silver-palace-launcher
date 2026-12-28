#!/bin/bash
# The app has to carry the license text of every piece of code in it that isn't ours (app/licenses.sh). Works on copies.
#   test/licenses.sh [<app>]      with a built app: the texts are really in it
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$T"' EXIT
PASS=0 FAIL=0 N=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
fresh() { N=$((N + 1)); R="$T/repo$N"; O="$T/out$N"; mkdir "$R"; cp -R app licenses LICENSE THIRD_PARTY_NOTICES.md "$R/"; }
run() { "$R/app/licenses.sh" "$O" >/dev/null 2>&1 && echo 0 || echo 1; }
fresh; ok "builds" "$(run)" 0
ok "amd's text is there, whole" "$(cmp "$O/3-AMD FidelityFX SDK.txt" app/fsrmfx/amd/LICENSE.md && echo same)" same
ok "every name starts with its place" "$(find "$O" -type f ! -name '[0-9]-*.txt' | wc -l | tr -d ' ')" 0
ok "no markdown tables or links left" "$(grep -cE '^\||\]\(' "$O/2-Third-party notices.txt")" 0
ok "table rows made it" "$(grep -cE '^(AMD FidelityFX SDK|SDL 2\.|Wine \(Code|winpthreads)' "$O/2-Third-party notices.txt")" 4
fresh; mkdir "$R/app/newlib"; echo x > "$R/app/newlib/COPYING.LIB"; ok "someone else's code without a line in the list stops it" "$(run)" 1
fresh; echo x > "$R/licenses/new.txt"; ok "so does a text nobody listed" "$(run)" 1
fresh; mv "$R/app/fsrmfx/amd/LICENSE.md" "$R/gone"; ok "a missing text stops it" "$(run)" 1
fresh; : > "$R/licenses/winpthreads.txt"; ok "an empty one too" "$(run)" 1
fresh; mv "$R/THIRD_PARTY_NOTICES.md" "$R/gone"; ok "and missing notices" "$(run)" 1
if [ -n "${1:-}" ]; then
  fresh; run >/dev/null; ok "the built app has the same texts" "$(diff -r "$O" "$1/Contents/Resources/licenses" && echo same)" same
fi
echo "passed $PASS, failed $FAIL"; [ "$FAIL" = 0 ]

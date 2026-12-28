#!/bin/bash
# silverctl.sh reads its parts from silverctl/ next to it. Every part is there and listed, a missing one is said out loud
# (never half a launcher that runs on), and a command that is already running doesn't care when the app is swapped.
#   test/parts.sh
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/user" SILVER_HOME="$T/home"; mkdir -p "$HOME" "$SILVER_HOME"; unset SILVER_UI
PASS=0 FAIL=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
A="$T/My App/Contents/Resources"; mkdir -p "$A"; copy() { rm -rf "$A/silverctl"; cp silverctl.sh "$A/"; cp -R silverctl "$A/"; }; copy
said() { grep -c '런처 파일 일부가 없어요' "$T/out"; }

listed="$(sed -n '/^SILVER_PARTS="/,/"$/p' silverctl.sh | sed 's/^SILVER_PARTS=//' | tr -d '"' | tr -s ' \n' '\n\n' | grep . | sort)"
ok "every file in silverctl/ is listed, and the other way round" "$listed" "$(for f in silverctl/*.sh; do f="${f##*/}"; echo "${f%.sh}"; done | sort)"
ok "the app gets them (build-app.sh)" "$(grep -c 'cp silverctl/\*.sh' build-app.sh) $(grep -c 'cp update-finish.sh' build-app.sh)" "1 1"

/bin/bash "$A/silverctl.sh" get engine > "$T/out" 2>&1; ok "runs from a folder with a space" "$? $(cat "$T/out")" "0 d3dmetal"
( cd "$A" && /bin/bash silverctl.sh get engine ) > "$T/out" 2>&1; ok "runs from its own folder" "$? $(cat "$T/out")" "0 d3dmetal"
/bin/bash "$A/silverctl.sh" help > "$T/out" 2>&1; ok "help" "$? $(grep -c 'self-update' "$T/out")" "0 1"

n=0; all=0
for p in silverctl/*.sh; do p="${p##*/}"; copy; rm "$A/silverctl/$p"; all=$((all + 1))
  /bin/bash "$A/silverctl.sh" get engine > "$T/out" 2>&1; rc=$?
  if [ $rc = 1 ] && [ "$(said)" = 1 ]; then n=$((n + 1)); else echo "    without $p: exit $rc, $(head -1 "$T/out")"; fi
done
ok "any one part gone: stops and says so" $n $all
copy; rm "$A/silverctl/base.sh"; SILVER_UI=1 /bin/bash "$A/silverctl.sh" status > "$T/out" 2>&1; ok "the app can translate it, even without base.sh" "$(grep -c '^오류: @런처 파일' "$T/out")" 1
copy; rm "$A/silverctl/update.sh"; SILVER_UI=1 /bin/bash "$A/silverctl.sh" status > "$T/out" 2>&1; ok "and with it" "$(grep -c '^오류: @런처 파일' "$T/out")" 1

copy; mkfifo "$T/go"   # a long command, and the app goes away under it
sed 's/^cmd_settings() {/cmd_settings() { read -r _ < "$GO"; /' silverctl/settings.sh > "$A/silverctl/settings.sh"
GO="$T/go" /bin/bash "$A/silverctl.sh" settings > "$T/out" 2>&1 & j=$!; sleep 1; rm -rf "$T/My App"; echo go > "$T/go"; wait $j
ok "a running command ends normally when the app is gone" "$? $(grep -c '^engine=' "$T/out")" "0 1"
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]

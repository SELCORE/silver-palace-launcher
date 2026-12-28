#!/bin/bash
# Game text language number in the game's Common.json. Temp folder, no Wine, no game.
#   test/game-lang.sh            CTL=<other silverctl.sh>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'chmod -R u+w "$T"; rm -rf "$T"' EXIT
export HOME="$T/user" SILVER_HOME="$T/home"; mkdir -p "$HOME"
./test/one-file.sh --lib "${CTL:-$PWD/silverctl.sh}" > "$T/lib.sh"
PASS=0 FAIL=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
fn() { /bin/bash -c '. "$1"; saved_dir() { echo "$SAVED"; }; eval "$2"' _ "$T/lib.sh" "$1" 2>&1; }
export SAVED="$T/게임 폴더/Saved"; J="$SAVED/LocalCache/Common.json"; mkdir -p "$(dirname "$J")" "$SILVER_HOME"
json() { printf '{\n\t"GameSetting":\n\t{\n\t\t"140000":\n\t\t{\n\t\t\t"value": 77\n\t\t},\n\t\t"140000":{\n\t\t\t"value":%s\n\t\t},\n\t\t"140001":{\n\t\t\t"value":4\n\t\t},\n\t\t"x":"한글"\n\t}\n}' "$1" | sed '4,7d'; }
lang() { echo "game_lang=$1" > "$SILVER_HOME/settings.conf"; }
num() { perl -0777 -ne 'print $1 if /"140000":\{\s*"value":\s*(\d+)/' "$J"; }

echo "== numbers (the game exe's EHeSDKLanguageCode + 1)"
for p in zh_CN:1 zh_TW:2 en_US:3 ja_JP:4 ko_KR:5 fr_FR:6 de_DE:7 ru_RU:8 th_TH:9 es_LA:10 id_ID:11 pt_BR:12; do
  json 99 > "$J"; lang "${p%:*}"; fn game_lang_apply >/dev/null; json "${p#*:}" > "$T/want"
  ok "${p%:*} is ${p#*:}, nothing else changes" "$(num) $(cmp -s "$J" "$T/want" && echo same)" "${p#*:} same"
done
ok "every app language has a number" "$(grep -oE '"[a-z]{2}_[A-Z]{2}"' app/Language.swift | tr -d '"' | sort -u | while read -r c; do fn "game_lang_index $c" >/dev/null || echo "$c"; done)" ""

echo "== states"
json 10 > "$J"; lang ru_RU; fn game_lang_apply >/dev/null; ok "russian left at 10 by an older launcher is fixed" "$(num)" 8
before="$(cksum "$J")"; ok "second run: nothing to do" "$(fn game_lang_apply)$(cksum "$J")" "$before"
json 10 > "$J"; lang ""; fn game_lang_apply; ok "switch off: the game's own pick stays" "$(num)" 10
lang xx_XX; ok "unknown code: untouched, no error" "$(fn 'game_lang_apply; echo rc=$?') $(num)" "rc=0 10"
lang ru_RU; rm "$J"; ok "no file yet: none is made" "$(fn 'game_lang_apply; echo rc=$?') $([ -e "$J" ] && echo made || echo none)" "rc=0 none"
for bad in '' '{"140000":{"value":' '{"140000":{"value":1},"140000":{"value":2}}' '{"140000":{"value":"ru"}}'; do
  printf '%s' "$bad" > "$J"; ok "odd file left alone: ${bad:-empty}" "$(fn 'game_lang_apply; echo rc=$?') $(cat "$J")" "rc=0 $bad"
done
head -c 5000 /dev/urandom > "$J"; before="$(cksum "$J")"; ok "garbage left alone" "$(fn 'game_lang_apply; echo rc=$?') $(cksum "$J")" "rc=0 $before"

echo "== broken on purpose"
json 10 > "$J"; before="$(cksum "$J")"
fn 'perl() { case "$*" in *-pe*) command perl "$@" | head -c 20; return 1 ;; *) command perl "$@" ;; esac; }; game_lang_apply || true' >/dev/null
ok "write cut short (full disk): file stays whole" "$(cksum "$J")" "$before"
fn 'mv() { kill -9 $$; }; game_lang_apply' >/dev/null 2>&1; ok "killed before the swap: file stays whole" "$(cksum "$J")" "$before"
fn game_lang_apply >/dev/null; ok "and the next start fixes it" "$(num)" 8
json 8 > "$T/want"; n=0
for i in $(seq 20); do json 10 > "$J"; for j in 1 2 3 4; do fn 'game_lang_apply || true' >/dev/null & done; wait; cmp -s "$J" "$T/want" || n=$((n + 1)); done
ok "4 at once, 20 rounds: broken files" "$n" 0
ok "no leftovers beside the file" "$(ls "$(dirname "$J")" | grep -v '^Common.json$' | wc -l | tr -d ' ')" 1   # the killed run's

echo "== the game's ini files, same way"
I="$SAVED/Engine.ini"; ini() { printf '[A]\r\nx=1\r\n[SystemSettings]\r\ny=2\r\n' > "$I"; cksum "$I"; }
cut='awk() { command awk "$@" | head -c 9; return 1; }'
before="$(ini)"; fn "$cut; ini_set '$I' SystemSettings y 3 || true" >/dev/null; ok "set cut short: file stays whole" "$(cksum "$I")" "$before"
before="$(ini)"; fn "$cut; ini_del '$I' SystemSettings y || true" >/dev/null; ok "delete cut short: file stays whole" "$(cksum "$I")" "$before"
ini >/dev/null; fn "ini_set '$I' SystemSettings y 3; ini_del '$I' A x"; ok "set and delete work, CRs stay" "$(tr '\r\n' '^/' < "$I")" "[A]^/[SystemSettings]^/y=3^/"
rm "$I"; fn "ini_set '$I' SystemSettings y 3"; ok "no file yet: made" "$(tr '\n' / < "$I")" "[SystemSettings]/y=3/"
echo "passed $PASS, failed $FAIL"; [ "$FAIL" = 0 ]

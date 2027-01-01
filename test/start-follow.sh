#!/bin/bash
# What the launcher makes of spwin.exe's lines while the game starts: the Swift side (core/GameStart.swift) and the shell side
# have to say the same, at once, and when Swift stops half way nothing may be lost. Made up lines, no Wine, no game.
#   test/start-follow.sh      CORE_FILE=<silvercore>   ROUNDS=<n> random starts (default 60)   SEED=<n>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/user" SILVER_HOME="$T/a home"; mkdir -p "$HOME"; unset SILVER_CORE SILVER_UI
both="shell only"
if [ -n "${CORE_FILE:-}" ]; then cp "$CORE_FILE" "$T/silvercore"
elif command -v swiftc >/dev/null 2>&1; then STRICT=1 ./build-core.sh "$T/silvercore" || { echo "FAIL core/ doesn't build"; exit 1; }
elif [ -n "${CI:-}" ] || [ "$(uname)" = Darwin ]; then echo "FAIL no swiftc here"; exit 1
else echo "no swiftc here: only the shell side"; both=shell; fi
./test/one-file.sh --lib > "$T/lib.sh"
SEED="${SEED:-$(date +%s)}"; RANDOM=$((SEED % 30000)); PASS=0 FAIL=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
follow() { # <shell|only|swift> [ui]  lines in, what the app hears out, then what came of it
  rm -rf "$SILVER_HOME"; mkdir -p "$SILVER_HOME/playtime"; [ -z "${NOLOG:-}" ] || mkdir "$SILVER_HOME/log"   # a folder there: no line can be written
  CORE_DIR="$T" SILVER_CORE="$1" SILVER_UI="${2:-0}" /bin/bash -c '. "$1"; SELF_DIR="$CORE_DIR"
    go() { local tw tc tg tgw clicks dialogs res; start_follow "$APP_HOME/log" 1000000; echo "$tw,$tc,$tg,$tgw,$clicks,$dialogs,$res"; }
    go; [ ! -e "$GAMEWIN_FLAG" ] || echo seen; [ -s "$APP_HOME/log" ] || rm -f "$APP_HOME/log"; ls -A "$APP_HOME" "$PLAY_DIR" | grep -vx logs; cat "$APP_HOME/log" 2>/dev/null' _ "$T/lib.sh" 2>/dev/null; }
good() { printf 'event=window ms=1001000\r\nevent=wnd ms=1001100 id=1 vis=1\r\nevent=click ms=1002000 n=1 id=5\r\nevent=dialog ms=1002500 id=7 n=1\r\nevent=dialog ms=1002600 id=7 n=2\r\nevent=click ms=1003000 n=2 id=5\r\nevent=game ms=1009000 n=1\r\nevent=gamewin ms=1025340 size=1920x1080\r\nresult=ok\r\n'; }

for core in $both; do
  echo "== a normal start ($core)"
  ok "times, presses and the end" "$(good | follow $core | sed -n 4p)" "1001000,1002000,1009000,1025340,2,1,ok"
  ok "what the terminal shows" "$(good | follow $core | sed -n 3p)" "progress=100 게임 창까지 25.3초 걸렸어요"
  ok "what the app gets" "$(good | follow $core 1 | sed -n 3p)" "progress=100 @게임 창까지 %s초 걸렸어요"$'\037'"25.3"
  ok "nothing at all" "$(follow $core < /dev/null | head -1)" ",,,,0,0,"
  ok "a window title that is no text: the time still counts" "$(printf 'event=window title=[\355] ms=77\n' | follow $core | sed -n 2p)" "77,,,,0,0,"
  ok "no room for the log: still heard to the end" "$(good | NOLOG=1 follow $core | grep '^[0-9]*,.*,')" "1001000,1002000,1009000,1025340,2,1,ok"
  { sleep 1; printf 'event=window ms=5\n'; sleep 3; } | follow $core > "$T/live" & sleep 2.5
  ok "a line is passed on while the rest is still to come" "$(cat "$T/live")" "progress=40 게임 시작을 누르는 중"; wait
done
if [ "$both" != shell ]; then
  echo "== random lines"
  one() { local n=$((RANDOM % $# + 1)); printf '%s' "${!n}"; }
  for ((i = 0; i < ${ROUNDS:-60}; i++)); do
    for ((n = RANDOM % 12; n >= 0; n--)); do
      printf '%s%s%s%b' "$(one event=window event=click event=dialog 'event=game ' event=gamewin result=ok result= 'result=no game' event=wnd event= '' junk)" "$(one ' ms=1000500' ' ms=1012345' ' ms=1012345' ' ms=' ' ms= ms=1000007' ' items=3' ms=1000050 '')" "$(one '' ' n=1' ' n=1' ' n=11' ' n=1 ')" "$(one '\n' '\r\n' '\r\n' '\0355\n' '')"
    done > "$T/in"
    ui=$((RANDOM % 2)); for core in shell only; do follow $core $ui < "$T/in" > "$T/$core"; done
    if cmp -s "$T/shell" "$T/only"; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); [ $FAIL -gt 4 ] || { echo "  FAIL round $i (SEED=$SEED)"; diff "$T/shell" "$T/only" | cat -v | head -8; }; fi
  done
  echo "== Swift stops half way"
  mv "$T/silvercore" "$T/core"; want="$(good | follow shell | tail -n +4)"
  # everything comes in one piece, and Swift is killed for a log over 1024 bytes. the line it had just read is the only one it may lose
  { printf 'x%.0s' $(seq 1023); printf '\nevent=wnd ms=1000100 id=1\n'; good; } > "$T/burst"
  printf '#!/bin/bash\nulimit -f 1; exec "%s" "$@"\n' "$T/core" > "$T/silvercore"; chmod +x "$T/silvercore"
  ok "killed in the middle of lines that came all at once: none of the rest is lost" "$(follow swift < "$T/burst" | grep '^[0-9]*,.*,')" "1001000,1002000,1009000,1025340,2,1,ok"
  for at in 0.3 0.9 1.5 2.1; do
    printf '#!/bin/bash\n"%s" "$@" <&0 & p=$!; ( sleep %s; kill -9 $p ) >/dev/null 2>&1 & wait $p\n' "$T/core" $at > "$T/silvercore"; chmod +x "$T/silvercore"
    ok "killed after $at s: the shell takes it from there" "$(good | while IFS= read -r l; do printf '%s\n' "$l"; sleep 0.25; done | follow swift | sed -n '/^[0-9]*,/,$p')" "$want"
  done
fi
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]

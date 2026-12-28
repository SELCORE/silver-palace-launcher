#!/bin/bash
# The Mac runs out of memory while the game is played and "lower graphics memory" is off: the watcher leaves a mark, once a
# game, and the app asks once (app/MemLow.swift). Fake game, fake memory numbers, temp folders. No Wine, no real game.
#   test/mem-low.sh            CTL=<other silverctl.sh>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'for p in $(cat "$T/pids" 2>/dev/null); do kill -9 "$p" 2>/dev/null; done; chmod -R u+w "$T"; rm -rf "$T"' EXIT
export HOME="$T/user" SILVER_HOME="$T/home" T; W="$SILVER_HOME/wine"; F="$SILVER_HOME/playtime"; M="$F/mem-low"; C="$SILVER_HOME/settings.conf"
mkdir -p "$HOME" "$F" "$W" "$SILVER_HOME/logs"
{ ./test/one-file.sh --lib "${CTL:-$PWD/silverctl.sh}"; cat <<'X2'
mac_memory_mb() { cat "$T/ram"; }; mem_pressure() { cat "$T/pressure"; }; wine_mem_sample() { echo "$(cat "$T/game_mb") 1 1 1"; }
eval "$1"
X2
} > "$T/lib.sh"
{ sed '$d' "$T/lib.sh"; cat <<'X2'
LIVE_EVERY=1; sleep() { command sleep 0.4; }   # the watcher sleeps 3 s a round
game_up() { kill -0 "$(cat "$T/game" 2>/dev/null)" 2>/dev/null; }; game_pid() { game_up && cat "$T/game" || true; }; wine_running() { game_up; }; launcher_up() { false; }
spwin() { :; }; gamewin_now() { return 1; }; front_pid() { echo 1; }; mem_guard_check() { return 1; }; gpu_live_start() { :; }; dl_state() { echo done; }
launcher_bg() { :; }; sensors_start() { :; }; keep_awake_on() { :; }; gpu_crash_scan() { :; }; crash_scan() { :; }
warm_running() { [ -e "$T/warm" ]; }
cmd_play_watch
X2
} > "$T/watch.sh"
fn() { /bin/bash "$T/lib.sh" "$1" 2>&1; }
PASS=0 FAIL=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
fresh() { rm -f "${F:?}"/* "$T/warm" "$W/.silver-wine"; : > "$C"; echo d3dmetal > "$W/.silver-engine"; echo 16384 > "$T/ram"; echo 2 > "$T/pressure"; echo 14349 > "$T/game_mb"; }

echo "== which games are watched"
w() { fn 'if mem_low_watched; then echo yes; else echo no; fi'; }
fresh; ok "16 GB, D3DMetal, switch off" "$(w)" yes
echo vram_cap=1 > "$C"; ok "switch already on" "$(w)" no
fresh; echo 24576 > "$T/ram"; ok "24 GB: the switch does nothing there" "$(w)" no
fresh; echo 8192 > "$T/ram"; ok "8 GB" "$(w)" yes
fresh; echo dxmt > "$W/.silver-engine"; ok "DXMT" "$(w)" no
fresh; echo arch=arm64 > "$W/.silver-wine"; ok "arm64 Wine has no D3DMetal" "$(w)" no
fresh; rm "$W/.silver-engine"; ok "no engine yet" "$(w)" no

echo "== when it counts (one letter a check: h high, n normal, s small game, ? game not measured)"
seq_() { fn 'mem_low_n=0; t=100; for a in '"$1"'; do case $a in n) echo 1 ;; c) echo 4 ;; *) echo 2 ;; esac > "$T/pressure"
  case $a in s) m=8191 ;; e) m=8192 ;; "?") m=- ;; *) m=14349 ;; esac; if mem_low_check $t $m; then break; fi; t=$((t + 10)); done; cat "$MEMLOW_FLAG" 2>/dev/null || echo none'; }
c() { fresh; ok "$1" "$(seq_ "$2")" "$3"; }
c "three in a row" "h h h h" "120 14349"
c "critical counts too" "c c c" "120 14349"
c "two and it's over" "h h n h h n" none
c "normal all the time" "n n n n n" none
c "the game is small, something else fills the mac" "s s s s" none
c "exactly half" "e e e" "120 8192"
c "a check without a number starts over" "h h ? h h" none
fresh; chmod 555 "$F"; ok "folder can't be written: goes on" "$(fn 'mem_low_n=2; mem_low_check 5 14349; echo rc=$?')" "rc=0"; chmod 755 "$F"

echo "== the whole watcher with a fake game"
play() { sleep "$1" & echo $! > "$T/game"; echo $! >> "$T/pids"; /bin/bash "$T/watch.sh" > "$T/o" 2>&1 & W1=$!; }
play_all() { play "$1"; sleep 1; [ "${2:-window}" != window ] || : > "$F/gamewin"; wait $W1; [ -s "$M" ] && cut -d' ' -f2 "$M" || echo none; }
fresh; ok "marked while playing, still there after the game" "$(play_all 9)" 14349
ok "the watcher ended by itself" "$([ -e "$F/watch.pid" ] && echo left || echo gone)" gone
echo 1 > "$T/pressure"; ok "the next game starts without the old mark" "$(play_all 5)" none
fresh; ok "no window yet: that's the memory guard's part" "$(play_all 9 none)" none
fresh; : > "$T/warm"; ok "preparing shaders is not playing" "$(play_all 9)" none
fresh; echo vram_cap=1 > "$C"; ok "switch on: nothing" "$(play_all 9)" none

echo "== status"
st() { fn cmd_status | grep '^mem_low='; }
fresh; ok "nothing" "$(st)" "mem_low="
echo "100 14349" > "$M"; ok "the mark" "$(st)" "mem_low=100 14349"
: > "$M"; ok "empty file" "$(st)" "mem_low="
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ] || exit 1

echo "== the app's part"
if ! command -v swiftc >/dev/null 2>&1; then
  if [ "$(uname)" = Darwin ]; then echo "FAIL no swiftc on this mac"; exit 1; fi
  echo "skipped: no swiftc here, the mac job runs it"; exit 0
fi
swiftc -parse-as-library -warnings-as-errors -o "$T/mem-low" app/MemLow.swift test/mem-low.swift && "$T/mem-low"

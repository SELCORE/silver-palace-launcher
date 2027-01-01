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
LIVE_EVERY=1; sleep() { /bin/sleep 0.4; }   # the watcher sleeps 3 s a round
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

echo "== the game itself got very big (71% of the mac's memory, 6 checks in a row)"
B="$F/mem-big"
# <mac GB> <pressure> <game MB>...
big() { local gb=$1 pr=$2; shift 2; echo $((gb * 1024)) > "$T/ram"; echo "$pr" > "$T/pressure"
  fn 'mem_big_n=0; t=100; for m in '"$*"'; do if mem_big_check $t $m; then break; fi; t=$((t + 10)); done; cat "$MEMBIG_FLAG" 2>/dev/null || echo none'; }
six() { echo "$1 $1 $1 $1 $1 $1"; }
b() { local what="$1" want="$2"; shift 2; ok "$what" "$(big "$@")" "$want"; }
# shellcheck disable=SC2046
{
fresh; b "24 GB at 17448 MB, no pressure" "150 17448" 24 1 $(six 17448)
fresh; b "24 GB, 1 MB less" none 24 2 $(six 17447)
fresh; b "24 GB, five and a load screen" none 24 1 18000 18000 18000 18000 18000 13500 18000
fresh; b "24 GB, a check without a number starts over" none 24 1 18000 18000 18000 18000 18000 - 18000
fresh; b "36 GB: 18 GB is nothing" none 36 2 $(six 18000)
fresh; b "36 GB, 27 GB and no pressure: never measured there" none 36 1 $(six 27648)
fresh; b "36 GB, 27 GB and pressure" "150 27648" 36 2 $(six 27648)
fresh; b "16 GB, 12 GB and pressure" "150 12288" 16 2 $(six 12288)
fresh; echo dxmt > "$W/.silver-engine"; b "24 GB with DXMT, no pressure: never measured" none 24 1 $(six 18000)
fresh; echo arch=arm64 > "$W/.silver-wine"; b "24 GB with arm64 Wine, no pressure: never measured" none 24 1 $(six 18000)
}

echo "== the whole watcher with a fake game"
play() { sleep "$1" & echo $! > "$T/game"; echo $! >> "$T/pids"; /bin/bash "$T/watch.sh" > "$T/o" 2>&1 & W1=$!; }
play_all() { play "$1"; sleep 1; [ "${2:-window}" != window ] || : > "$F/gamewin"; wait $W1; [ -s "$M" ] && cut -d' ' -f2 "$M" || echo none; }
fresh; ok "marked while playing, still there after the game" "$(play_all 9)" 14349
ok "the watcher ended by itself" "$([ -e "$F/watch.pid" ] && echo left || echo gone)" gone
echo 1 > "$T/pressure"; ok "the next game starts without the old mark" "$(play_all 5)" none
fresh; ok "no window yet: that's the memory guard's part" "$(play_all 9 none)" none
fresh; : > "$T/warm"; ok "preparing shaders is not playing" "$(play_all 9)" none
fresh; echo vram_cap=1 > "$C"; ok "switch on: nothing" "$(play_all 9)" none

big_after() { echo 24576 > "$T/ram"; echo 1 > "$T/pressure"; echo 18000 > "$T/game_mb"; play_all "$@" > /dev/null; [ -s "$B" ] && cut -d' ' -f2 "$B" || echo none; }
fresh; ok "24 GB, 18 GB game: marked" "$(big_after 12)" 18000
fresh; echo "5 18000" > "$B"; ok "a short game after it: the old mark is gone" "$(big_after 3)" none
fresh; ok "no window yet: not marked" "$(big_after 12 none)" none
fresh; : > "$T/warm"; ok "preparing shaders: not marked" "$(big_after 12)" none
fresh; echo 15000 > "$T/game_mb"; ok "16 GB: only the low mark, one notice a game" "$(play_all 12) $([ -e "$B" ] && echo both || echo one)" "15000 one"

echo "== the memory guard holds the game still while it looks for the window, and the watcher dies right then"
{ sed 's/mem_guard_check() { return 1; }; //; s/gamewin_now() { return 1; }/gamewin_now() { : > "$T\/looking"; \/bin\/sleep 2; [ -e "$T\/window" ]; }/' "$T/watch.sh" | sed '$d'
  echo 'game_pids_wine() { game_pid; }; wine_pids_lsof() { game_pid; }; wine_pids_all() { game_pid; }; incident_capture() { :; }; MEM_GUARD_EVERY=0; GAME_PAT="FakeHeld-'$$'-x"; cmd_play_watch'; } > "$T/guard.sh"
state() { ps -o state= -p "$(cat "$T/game")" 2>/dev/null | cut -c1; }
until_() { local i; for ((i = 0; i < 60; i++)); do eval "$1" && return 0; /bin/sleep 0.1; done; return 1; }
guard() { /bin/bash "$T/guard.sh" > "$T/o" 2>&1 & W1=$!; }
fresh; rm -f "$T/looking" "$T/window"; ( exec -a "FakeHeld-$$-x" sleep 30 ) & echo $! > "$T/game"; echo $! >> "$T/pids"; guard
until_ '[ -e "$T/looking" ] && [ "$(state)" = T ]'; ok "the game is held" "$(state)" T
kill -KILL $W1; wait $W1 2>/dev/null; echo 4000 > "$T/game_mb"   # and by now it uses less, so the guard has no reason to look again
sed -i.bak 's/wine_pids_lsof() { game_pid; }/wine_pids_lsof() { :; }/; s/game_pids_wine() { game_pid; }/game_pids_wine() { :; }/' "$T/guard.sh"   # lsof doesn't answer on a mac that is out of memory
guard; until_ '[ "$(state)" != T ]'; ok "the next watcher lets it go on" "$(state) $(ls "$F/mem-held" 2>/dev/null)" "S "
kill -KILL $W1; wait $W1 2>/dev/null
echo 14349 > "$T/game_mb"; : > "$T/window"; rm -f "$T/looking" "$F/gamewin"; mv "$T/guard.sh.bak" "$T/guard.sh"; guard; until_ '[ -e "$F/gamewin" ] && [ "$(state)" = S ]'; /bin/sleep 0.5
ok "there is a window: it goes on, nothing left behind" "$(state) $(ls "$F/mem-held" 2>/dev/null)" "S "
kill -KILL "$(cat "$T/game")" $W1 2>/dev/null; wait $W1 2>/dev/null

echo "== status"
stb() { fn cmd_status | grep '^mem_big='; }
fresh; ok "not big" "$(stb)" "mem_big="
echo "100 18000" > "$B"; ok "big" "$(stb)" "mem_big=100 18000"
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

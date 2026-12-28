#!/bin/bash
# macOS Game Mode is forced on while playing and has to go back to automatic whatever happens to the play watch.
# Fake gamepolicyctl and a fake game, temp folders. The mac's real Game Mode is never touched.
#   test/game-mode.sh            CTL=<other silverctl.sh>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'for p in $(cat "$T/pids" 2>/dev/null); do kill -9 "$p" 2>/dev/null; done; rm -rf "$T"' EXIT
export HOME="$T/user" SILVER_HOME="$T/home" T; mkdir -p "$HOME" "$SILVER_HOME/playtime" "$SILVER_HOME/wine" "$SILVER_HOME/logs"
F="$SILVER_HOME/playtime"; M="$F/game-mode-forced"; L="$SILVER_HOME/logs/game-mode.log"
cat > "$T/gpc" <<'X2'
#!/bin/bash
[ "$2" = set ] && echo "$3" >> "$T/calls"
if [ "$2" = status ]; then [ "$(cat "$T/mode")" = on ] && echo "Game mode is on. Game mode enablement policy is currently disabled. Game mode is forced always on." || echo "Game mode is on. Game mode enablement policy is currently automatic. The system must meet all specified requirements to enable game mode."; exit 0; fi
case "$(cat "$T/how" 2>/dev/null)" in fail) exit 1 ;; lies) exit 0 ;; esac
echo "$3" > "$T/mode"
X2
chmod +x "$T/gpc"
{ ./test/one-file.sh --lib "${CTL:-$PWD/silverctl.sh}"; cat <<'X2'
gamepolicyctl_bin() { [ -e "$T/notool" ] || echo "$T/gpc"; }
game_up() { kill -0 "$(cat "$T/game" 2>/dev/null)" 2>/dev/null; }; game_pid() { game_up && cat "$T/game" || true; }; wine_running() { game_up; }; launcher_up() { false; }
spwin() { :; }; gamewin_now() { return 1; }; front_pid() { echo 1; }; mem_guard_check() { return 1; }; wine_mem_sample() { echo "1 1 1 1"; }; gpu_live_start() { :; }; dl_state() { echo done; }
launcher_bg() { :; }; sensors_start() { :; }; keep_awake_on() { :; }; gpu_crash_scan() { :; }; crash_scan() { :; }
eval "$1"
X2
} > "$T/run.sh"
fn() { /bin/bash "$T/run.sh" "$1" 2>&1; }
PASS=0 FAIL=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
fresh() { rm -f "${F:?}"/* "$L" "$T/how" "$T/notool" "$T/calls"; echo auto > "$T/mode"; echo game_mode_force=1 > "$SILVER_HOME/settings.conf"; }
game() { sleep "$1" & echo $! > "$T/game"; echo $! >> "$T/pids"; }
mode() { cat "$T/mode"; }
poll() { fn play_close_stale > /dev/null; }   # what the open launcher does every few seconds

echo "== play"
fresh; game 5; fn cmd_play_watch > "$T/o" & w=$!; sleep 3; ok "on while playing" "$(mode)" on; wait $w; ok "automatic after it" "$(mode) $([ -e "$M" ] && echo marker)" "auto "
ok "both are in the log" "$(cut -d" " -f3- "$L" 2>/dev/null | tr "\n" "/")" "forced on/back to automatic/"
fresh; echo game_mode_force=0 > "$SILVER_HOME/settings.conf"; game 2; fn cmd_play_watch > /dev/null; ok "switch off: never touched" "$(cat "$T/calls" 2>/dev/null)" ""

echo "== broken on purpose"
fresh; game 6; fn cmd_play_watch > /dev/null & w=$!; sleep 3; kill -9 "$(cat "$F/watch.pid")" 2>/dev/null; wait $w 2>/dev/null; kill "$(cat "$T/game")" 2>/dev/null; sleep 0.5; poll; ok "watch killed during play, game gone" "$(mode)" auto
fresh; echo on > "$T/mode"; : > "$M"; rm -f "$T/game"; poll; ok "watch killed right after it closed the session" "$(mode) $([ -e "$M" ] && echo marker)" "auto "
fresh; echo on > "$T/mode"; echo fail > "$T/how"; : > "$M"; fn game_mode_force_end; ok "tool fails: remembered" "$(mode) $([ -e "$M" ] && echo marker)" "on marker"
: > "$T/calls"; for i in 1 2 3; do poll; done; ok "not asked again within a minute" "$(wc -l < "$T/calls" | tr -d ' ')" 0
rm "$T/how"; echo $(( $(date +%s) - 61 )) > "$M"; poll; ok "a minute later it works" "$(mode) $([ -e "$M" ] && echo marker)" "auto "
fresh; echo on > "$T/mode"; echo lies > "$T/how"; : > "$M"; fn game_mode_force_end; ok "tool says fine but it's still forced: remembered" "$([ -e "$M" ] && echo marker)" marker
fresh; echo on > "$T/mode"; touch "$T/notool"; : > "$M"; fn game_mode_force_end; rm "$T/notool"; echo 5 > "$M" 2>/dev/null; poll; ok "Xcode away for a while: done when it's back" "$(mode)" auto
for bad in 'x y' 99999999999999999999 -5 9999999999; do fresh; echo on > "$T/mode"; echo "$bad" > "$M"; poll; ok "odd marker '$bad'" "$(mode)" auto; done
fresh; echo on > "$T/mode"; : > "$M"; game 5; echo $$ > "$F/watch.pid"; poll; ok "still playing: left on" "$(mode)" on; kill "$(cat "$T/game")" 2>/dev/null
fresh; echo on > "$T/mode"; rm -f "$T/game"; poll; ok "forced by someone else: not ours, left alone" "$(mode) $(cat "$T/calls" 2>/dev/null)" "on "
fresh; for i in $(seq 205); do echo old; done > "$L"; echo on > "$T/mode"; : > "$M"; fn game_mode_force_end; ok "log stays short" "$(wc -l < "$L" | tr -d " ") $(tail -1 "$L" | cut -d" " -f3-)" "100 back to automatic"
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]

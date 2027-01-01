#!/bin/bash
# Nothing can be written for a while in the middle of a game (disk full, or the disk is slow to come back). The watcher has
# to stay: without it nobody notices a frozen game, and the play time of the session is lost. Fake game, no Wine. About 50 s.
#   test/watch-full.sh             CTL=<other silverctl.sh>   CORE_FILE=<silvercore>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
if [ "$(id -u)" = 0 ]; then   # root may write everywhere, so be somebody else
  command -v setpriv >/dev/null || { echo "FAIL run it as a normal user"; exit 1; }
  exec setpriv --reuid=65534 --regid=65534 --clear-groups env HOME=/tmp TMPDIR=/tmp CTL="${CTL:-}" CORE_FILE="${CORE_FILE:-}" SHOW="${SHOW:-}" /bin/bash "$PWD/test/watch-full.sh"
fi
CTL="${CTL:-$PWD/silverctl.sh}"
T="$(cd "$(mktemp -d)" && pwd -P)"
trap 'for p in $(cat "$T"/*/pids 2>/dev/null); do kill -KILL "$p" 2>/dev/null; done; chmod -R u+w "$T"; rm -rf "$T"' EXIT
export PATH="$T/bin:$PATH" RUN=$$; mkdir -p "$T/bin"
if [ "$(uname)" != Darwin ]; then
  printf '#!/bin/bash\ncase "$1" in -f%%z) shift; exec /usr/bin/stat -c %%s "$@" ;; -f%%m) shift; exec /usr/bin/stat -c %%Y "$@" ;; esac; exec /usr/bin/stat "$@"\n' > "$T/bin/stat"; chmod +x "$T/bin/stat"
fi
./test/one-file.sh --lib "$CTL" > "$T/lib.sh"
export CORE_DIR="" SILVER_CORE=shell; if [ -n "${CORE_FILE:-}" ]; then cp "$CORE_FILE" "$T/silvercore"; CORE_DIR="$T"; SILVER_CORE=only; fi
# the watcher and the app's status command, both real. a look every second, and a sign of life every 4
printf '%s\n' '. "$1"; GAME_PAT="FakeGame-$2-$RUN-x"; GAME_WINDOW_PAT="$GAME_PAT"; GAME_STARTER_PAT="$GAME_PAT"; LAUNCHER_PAT="FakeLauncher-$2-$RUN-x"; [ -z "$CORE_DIR" ] || SELF_DIR="$CORE_DIR"' \
  'wine_running() { game_up; }; spwin() { return 1; }; front_pid() { echo 1; }; SLEEP_GAP="${NAP:-90}"; PERF_EVERY=6; LIVE_EVERY=4; MEM_GUARD_EVERY=3; HANG_CHECKS=2; HANG_QUIET=2; GAME_RESPAWN_WAIT=2' \
  'wine_mem_sample() { echo "900 900 1 1"; }; game_pids_wine() { game_pid; }; wine_pids_lsof() { game_pid; }; mem_guard_over() { return 1; }; watch_start() { :; }' 'eval "$3"' > "$T/run.sh"
fn() { ( cd "$T/$1" && HOME="$T/$1/user" SILVER_HOME="$T/$1/home" /bin/bash "$T/run.sh" "$T/lib.sh" "$1" "$2" ) 2>&1; }
lock() { find "$T/$1/home" \( -type f -exec chmod a-w {} + \) -o -type d -exec chmod a-w {} +; }
free() { chmod -R u+w "$T/$1/home"; }
game() { # <name> <seconds>
  mkdir -p "$T/$1/user" "$T/$1/home/playtime" "$T/$1/home/logs" "$T/$1/home/wine" "$T/$1/home/cache"; : > "$T/$1/home/playtime/gamewin"
  ( exec -a "FakeGame-$1-$RUN-x" sleep "$2" ) & echo $! > "$T/$1/pids"; date +%s > "$T/$1/start"
}
watch() { fn "$1" cmd_play_watch > "$T/$1/out"; echo $? > "$T/$1/rc"; date +%s > "$T/$1/end"; }
alive() { local p; p="$(cat "$T/$1/home/playtime/watch.pid" 2>/dev/null)"; [ -n "$p" ] && kill -0 "$p" 2>/dev/null && echo alive || echo dead; }
played() { awk -v s="$(cat "$T/$1/start")" '{ n++; a = $1 - s; d = $2 - $1 } END { print n + 0, (a >= 0 && a <= 4 ? "from the start" : "from " a), d }' "$T/$1/home/playtime/sessions.log" 2>/dev/null || echo none; }

middle() { game middle 46; watch middle & sleep 7; lock middle; sleep 33; alive middle > "$T/middle/during"; cat "$T/middle/home/playtime/game.pid" > "$T/middle/seen"; free middle; wait; }   # over a sign of life (30 s)
end() { game end 38; watch end & sleep 34; lock end; wait; fn end cmd_status > "$T/end/status"; echo $? > "$T/end/status-rc"; fn end cmd_download_status > "$T/end/dl"; echo $? > "$T/end/dl-rc"; free end; fn end cmd_status > /dev/null; }
begin() { game begin 14; lock begin; watch begin & sleep 5; free begin; wait; }
# the lid is closed for a while: the whole mac stops, and so does the watcher
nap() { game nap 30; NAP=6; export NAP; watch nap & sleep 9; local p; p="$(cat "$T/nap/home/playtime/watch.pid")"; kill -STOP "$p"; sleep 12; kill -CONT "$p"; sleep 4; cat "$T/nap/home/playtime/open" > "$T/nap/seen"; wait; }
middle & end & begin & nap & wait

PASS=0 FAIL=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
ok "nothing can be written for half a minute: the watcher stays" "$(cat "$T/middle/during")" alive
ok "  it says which game it watches, and takes that back at the end" "$(cat "$T/middle/seen") $(ls "$T/middle/home/playtime/game.pid" 2>/dev/null)" "$(cat "$T/middle/pids") "
r="$(played middle)"; ok "  the session is in the record from its start, all of it ($r s)" "${r% *} $([ "${r##* }" -ge 38 ] 2>/dev/null && echo long)" "1 from the start long"
ok "  it ends clean" "$(cat "$T/middle/rc") $(grep -c '^오류' "$T/middle/out")" "0 0"
ok "still full when the game quits: the app's status keeps answering" "$(cat "$T/end/status-rc") $(grep -c '^game_running=0' "$T/end/status")" "0 1"
ok "  and the download status" "$(cat "$T/end/dl-rc")$(grep '^오류' "$T/end/dl")" 0
r="$(played end)"; ok "  the session is written down once there is room ($r s)" "${r% *}" "1 from the start"
[ -z "${SHOW:-}" ] || for n in middle end begin; do echo "--- $n"; cat "$T/$n/out"; ls -la "$T/$n/home/playtime"; done
r="$(played begin)"; ok "full when the game starts: the watcher comes as soon as there is room ($r s)" "$(cat "$T/begin/rc") ${r%% *}" "0 1"
r="$(awk '{ t += $2 - $1; if ($3 == "slept") s++; else n++ } END { print s + 0, n + 0, (t >= 11 && t <= 22 ? "without the sleep" : "played " t) }' "$T/nap/home/playtime/sessions.log")"
ok "the mac sleeps with the game open: that isn't play time" "$r" "1 1 without the sleep"
ok "  the game still began when it began" "$([ "$(cut -d' ' -f1 "$T/nap/seen")" -le $(($(cat "$T/nap/start") + 4)) ] && wc -w < "$T/nap/seen" | tr -d ' ')" 3
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]

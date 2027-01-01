#!/bin/bash
# One game gets one watcher and one line in the play time, also when the app asks for the status twice at the same moment (the
# timer and the refresh after a task) right after the watcher died. Two watchers wrote the same game down twice and both kept
# measuring next to it. Fake game, no Wine. About 20 seconds.
#   test/watch-twice.sh            CTL=<other silverctl.sh>   CORE_FILE=<silvercore>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"
trap 'kill -KILL $(cat "$T"/*/pids 2>/dev/null) 2>/dev/null; pkill -KILL -f "$T/.*/ctl.sh play-watch"; rm -rf "$T"' EXIT
export PATH="$T/bin:$PATH"; mkdir -p "$T/bin"
if [ "$(uname)" != Darwin ]; then
  printf '#!/bin/bash\ncase "$1" in -f%%z) shift; exec /usr/bin/stat -c %%s "$@" ;; -f%%m) shift; exec /usr/bin/stat -c %%Y "$@" ;; esac; exec /usr/bin/stat "$@"\n' > "$T/bin/stat"
fi
printf '#!/bin/bash\necho 1\n' > "$T/bin/lsappinfo"; printf '#!/bin/bash\nexit 0\n' > "$T/bin/caffeinate"; chmod +x "$T/bin/"*
./test/one-file.sh --lib "${CTL:-$PWD/silverctl.sh}" > "$T/lib.sh"
SIDE=shell; if [ -n "${CORE_FILE:-}" ]; then SIDE=only; fi
new() { # <name> <seconds the game runs>
  D="$T/$1"; P="$D/home/playtime"; mkdir -p "$D/user" "$P" "$D/home/logs" "$D/home/wine" "$D/home/cache"; [ $SIDE = shell ] || cp "$CORE_FILE" "$D/silvercore"
  { printf '. "%s"\nSELF="%s"; SELF_DIR="%s"; N="%s"\n' "$T/lib.sh" "$D/ctl.sh" "$D" "SilverPalaceClient-Fake-$1-$$-x"; cat <<'X'
GAME_PAT="$N"; GAME_WINDOW_PAT="$N"; GAME_STARTER_PAT="$N"; LAUNCHER_PAT="SilverPalaceLauncher-Fake-$N"; GAME_RESPAWN_WAIT=1
wine_running() { game_up; }; spwin() { return 1; }; wine_mem_sample() { echo "900 900 1 1"; }; game_pids_wine() { game_pid; }; wine_pids_lsof() { game_pid; }
case "$1" in play-watch) cmd_play_watch ;; status) cmd_status ;; esac
X
  } > "$D/ctl.sh"
  : > "$P/gamewin"; ( exec -a "SilverPalaceClient-Fake-$1-$$-x" sleep "$2" ) & echo $! > "$D/pids"
}
ctl() { HOME="$D/user" SILVER_HOME="$D/home" SILVER_CORE=$SIDE /bin/bash "$D/ctl.sh" "$1" > /dev/null 2>&1; }
watchers() { pgrep -f "$D/ctl.sh play-watch" | while read -r p; do [ "$(ps -o ppid= -p "$p" | tr -d ' ')" != "$(cat "$P/watch.pid")" ] && echo "$p"; done | wc -l | tr -d ' '; }   # its subshells don't count
PASS=0 FAIL=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }

new twice 14; s="$(date +%s)"; echo "$((s - 100)) $s" > "$P/open"
for j in 1 2 3 4 5 6; do ctl play-watch & done
sleep 7; ok "six watchers start at once: one stays" "$(watchers)" 1
sleep 12; ok "  the game is in the play time once" "$(wc -l < "$P/sessions.log" | tr -d ' ')" 1
ok "  and it's closed" "$(ls "$P" | grep -c '^open')" 0

disown -a
n=0; for i in 1 2 3 4 5 6; do
  new "gone$i" 0; : > "$D/pids"; s="$(date +%s)"; echo "$((s - 300)) $((s - 9))" > "$P/open"
  for j in 1 2 3 4; do ctl status & w[j]=$!; done; wait "${w[@]}"; n=$((n + $(wc -l < "$P/sessions.log")))
done
ok "the game and the watcher are gone, four status commands close it at once, 6 times: one line each" "$n" 6
ok "  nothing left that says a game is open or has a window" "$(ls "$P" | grep -c '^open\|^gamewin')" 0
new left 0; : > "$D/pids"; s="$(date +%s)"; echo "$((s - 300)) $((s - 9))" > "$P/open.99999"; echo "$((s - 900)) $((s - 800))" > "$P/open.99998"; echo "$((s - 900)) $((s - 800))" > "$P/sessions.log"
ctl status; ok "a command was killed while it closed a game: the next one writes it down, one that was written already isn't twice" "$(cut -d' ' -f1 "$P/sessions.log" | tr '\n' ' ')$(ls "$P" | grep -c '^open')" "$((s - 900)) $((s - 300)) 0"
new woke 0; : > "$D/pids"; echo "$((s - 9000)) $((s - 5000)) slept" > "$P/sessions.log"; echo "$((s - 9000)) $((s - 9)) $((s - 9))" > "$P/open"
ctl status; ok "the game quit right after the mac woke up: still a game" "$(grep -vc slept "$P/sessions.log")" 1
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]

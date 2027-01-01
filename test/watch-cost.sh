#!/bin/bash
# The watcher runs next to the game for the whole session and looks every 3 seconds, so every program it starts takes a
# bit of CPU away from the game, thousands of times an evening. This runs the real watcher on a fake game, counts what one
# look costs (strace, linux only) and fails above the limit. No Wine, no game. About 45 seconds.
#   test/watch-cost.sh             CTL=<other silverctl.sh>   CORE_FILE=<silvercore>   LIMIT=0 only shows the numbers
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
CTL="${CTL:-$PWD/silverctl.sh}"
if [ "$(uname)" = Darwin ]; then echo "needs strace, linux only"; exit 0; fi
command -v strace >/dev/null || { echo "FAIL no strace here, nothing gets counted"; exit 1; }
T="$(cd "$(mktemp -d)" && pwd -P)"
trap 'for p in $(cat "$T"/*/pids 2>/dev/null); do kill -KILL "$p" 2>/dev/null; done; rm -rf "$T"' EXIT
export PATH="$T/bin:$PATH"; mkdir -p "$T/bin"
printf '#!/bin/bash\ncase "$1" in -f%%z) shift; exec /usr/bin/stat -c %%s "$@" ;; -f%%m) shift; exec /usr/bin/stat -c %%Y "$@" ;; esac; exec /usr/bin/stat "$@"\n' > "$T/bin/stat"
printf '#!/bin/bash\n[ "$1" = front ] && echo ASN:0x0-0x1 || { read -r p < "$FRONT"; echo "\\"pid\\"=$p"; }\n' > "$T/bin/lsappinfo"
printf '#!/bin/bash\nexit 0\n' > "$T/bin/caffeinate"; cp "$T/bin/caffeinate" "$T/bin/taskpolicy"
printf '#!/bin/bash\nprintf "PID MEM #TH\\n%%s 1200M 90\\n" "$4"\n' > "$T/bin/top"
chmod +x "$T/bin/"*
./test/one-file.sh --lib "$CTL" > "$T/lib.sh"
printf '%s\n' '. "$1"; GAME_PAT="FakeGame-$2-$RUN-x"; GAME_WINDOW_PAT="$GAME_PAT"; GAME_STARTER_PAT="$GAME_PAT"; LAUNCHER_PAT="FakeLauncher-$2-$RUN-x"; [ -z "$CORE_DIR" ] || SELF_DIR="$CORE_DIR"' \
  'wine_running() { game_up; }; spwin() { :; }; incident_capture() { :; }; cmd_play_watch' > "$T/run.sh"
export RUN=$$ CORE_DIR="" SIDE=shell; if [ -n "${CORE_FILE:-}" ]; then cp "$CORE_FILE" "$T/silvercore"; CORE_DIR="$T"; SIDE=only; fi
# <name> <seconds between lines in the game's log, 0 = none> <is the game in front y/n>  prints "<programs and subshells> <looks>"
look() {
  local n="$1" every="$2" front="$3" D G S p w
  D="$T/$n"; G="$D/home/prefix/drive_c/Games/SilverPalaceLauncherGlobal/Silver Palace"; S="$G/SilverPalace/Saved/Logs"
  mkdir -p "$D/user" "$S" "$D/home/wine" "$D/home/playtime" "$D/home/logs"
  touch "$G/SilverPalaceClient.exe"; printf 'game=%s\nlauncher=\n' "$G/SilverPalaceClient.exe" > "$D/home/exes.conf"
  echo x > "$S/SilverPalace.log"; touch -d '5 minutes ago' "$S/SilverPalace.log"
  : > "$D/home/playtime/gamewin"
  # a game that works: some CPU, and a line in its log now and then
  ( exec -a "FakeGame-$n-$RUN-x" /bin/bash -c 'i=0; while :; do i=$((i + 1)); [ "$2" = 0 ] || [ $((i % (5 * $2))) != 0 ] || echo x >> "$1"; for ((k = 0; k < 9000; k++)); do :; done; read -r -t 0.2 <> <(:) || true; done' g "$S/SilverPalace.log" "$every" ) & p=$!
  echo $p > "$D/pids"; if [ "$front" = y ]; then echo $p > "$D/front"; else echo 1 > "$D/front"; fi
  ( cd "$D" && exec env FRONT="$D/front" HOME="$D/user" SILVER_HOME="$D/home" SILVER_CORE="$SIDE" \
      strace -f -qq -ttt -e trace=execve,clone,clone3,fork,vfork -o "$D/trace" /bin/bash "$T/run.sh" "$T/lib.sh" "$n" ) > "$D/out" 2>&1 & w=$!
  sleep 40; kill -KILL "$p" 2>/dev/null; kill -TERM "$(cat "$D/home/playtime/watch.pid" 2>/dev/null)" "$w" 2>/dev/null; wait $w 2>/dev/null
  # from the third look on, whole looks only: a look begins with its "sleep 3"
  awk '/execve\(.*"sleep", "3"\].* = 0/ { looks++; if (looks == 3) on = 1; if (on) last = n }
    on && /(clone|clone3|fork|vfork)\(.*= [0-9]+$/ { n++ } on && /(clone|clone3|fork|vfork) resumed.*= [0-9]+$/ { n++ }
    END { print last + 0, looks - 3 }' "$D/trace" > "$D/cost"
}
PASS=0 FAIL=0
look busy 2 y & look quiet 0 y & look behind 0 n & wait
limit() { # <name> <limit> <text>
  local n l; read -r n l < "$T/$1/cost"
  if [ "${l:-0}" -lt 5 ]; then FAIL=$((FAIL + 1)); echo "  FAIL $3: only ${l:-0} looks counted"; tail -3 "$T/$1/out"; return; fi
  n=$(( (n * 10 + l / 2) / l ))
  if [ "${LIMIT:-1}" = 0 ] || [ $n -le $(( $2 * 10 )) ]; then PASS=$((PASS + 1)); echo "  ok   $3: $((n / 10)).$((n % 10)) processes a look"
  else FAIL=$((FAIL + 1)); echo "  FAIL $3: $((n / 10)).$((n % 10)) processes a look, limit $2"; fi
}
echo "== programs and subshells the watcher starts every 3 seconds (every 10 s it also measures memory and FPS, that is in here)"
limit busy 20 "playing, the game writes its log"
limit quiet 20 "playing, the log is quiet"
limit behind 20 "game in the background"
[ -z "${KEEP:-}" ] || cp -R "$T" "$KEEP"
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]

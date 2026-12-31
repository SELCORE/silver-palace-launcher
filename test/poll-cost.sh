#!/bin/bash
# The app runs "download-status" and "status" every few seconds for as long as it is open, window closed or not, game
# running or not. Every helper program and subshell they start is paid again and again (on a mac about 2 ms a program,
# 1 ms a subshell, 12 ms a pgrep), so this counts them and fails when a command starts more than its limit.
# Fake home in a temp folder, fake processes, no Wine, no game.
#   test/poll-cost.sh              counts with strace (linux, CI). without strace (a mac) it only times the commands
#   CTL=<other silverctl.sh>       measure another version, RUNS=<n> timed runs per command (default 10)
#   SAME_AS=<other silverctl.sh>   also check that both versions print the same lines in every state here
#   QUIET=1                        only the first state, no fake processes: for a mac where the real launcher may be
#                                  open, it would take a fake process for the game
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
CTL="${CTL:-$PWD/silverctl.sh}"; RUNS="${RUNS:-10}"
T="$(cd "$(mktemp -d)" && pwd -P)"; PIDS=""
trap 'quit; rm -rf "$T"' EXIT
quit() { [ -z "$PIDS" ] || { kill $PIDS 2>/dev/null; wait $PIDS 2>/dev/null; }; PIDS=""; }   # ends the fake processes. wait: no "Terminated" lines in the log
export HOME="$T/user" SILVER_HOME="$T/home" PATH="$T/bin:$PATH"; mkdir -p "$HOME" "$T/bin"
if [ "$(uname)" != Darwin ]; then
  printf '#!/bin/bash\n[ "$1" = -f%%z ] && { shift; exec /usr/bin/stat -c %%s "$@"; }; [ "$1" = -f%%m ] && { shift; exec /usr/bin/stat -c %%Y "$@"; }; exec /usr/bin/stat "$@"\n' > "$T/bin/stat"
  # like the mac's: all three lines without an argument, one value with one
  printf '#!/bin/bash\ncase "${1:-}" in -productVersion) echo 27.0.1 ;; -buildVersion) echo 26A100 ;; *) printf "ProductName:\\t\\tmacOS\\nProductVersion:\\t\\t27.0.1\\nBuildVersion:\\t\\t26A100\\n" ;; esac\n' > "$T/bin/sw_vers"
  # date -j is the mac's: answer its "today 0:00" form so both systems start one program for it
  printf '#!/bin/bash\n[ "$1" = -j ] && exec /usr/bin/date -d "today 00:00" +%%s; exec /usr/bin/date "$@"\n' > "$T/bin/date"
  chmod +x "$T/bin/"*
fi
# a home like after a normal install and a few played games: Wine, graphics, Windows folder, game, records, a snapshot
H="$SILVER_HOME"; W="$H/wine"; L="$H/prefix/drive_c/Games/SilverPalaceLauncherGlobal"; G="$L/Silver Palace"; P="$H/playtime"; NOW="$(date +%s)"
mkdir -p "$W/bin" "$H/cache/installer" "$H/logs/incidents" "$P" "$H/engines/d3dmetal/external/D3DMetal.framework" "$G/SilverPalace/Saved/Version" \
  "$H/prefix/drive_c/windows/system32" "$H/wine-previous/bin" "$H/snapshots/20261220-101010-auto/windows/system32"
echo silver-wine-test-sp2 > "$W/.silver-runtime"; echo d3dmetal > "$W/.silver-engine"; echo ace=builtin > "$W/.silver-wine"; echo 4.0 > "$H/engines/d3dmetal/VERSION"
printf '#!/bin/bash\nexit 0\n' > "$W/bin/wine"; cp "$W/bin/wine" "$W/bin/wineserver"; cp "$W/bin/wine" "$H/wine-previous/bin/wine"; chmod +x "$W/bin/"* "$H/wine-previous/bin/wine"
echo silver-wine-test-sp1 > "$H/wine-previous/.silver-runtime"
printf 'WINE REGISTRY Version 2\n' > "$H/prefix/system.reg"; cp "$H/prefix/system.reg" "$H/prefix/user.reg"; echo x > "$H/prefix/drive_c/windows/system32/kernel32.dll"
echo x > "$G/SilverPalaceClient.exe"; echo x > "$L/Launcher.exe"; printf '1.0.1.13\r\n' > "$G/SilverPalace/Saved/Version/Version.txt"
printf 'game=%s\nlauncher=%s\n' "$G/SilverPalaceClient.exe" "$L/Launcher.exe" > "$H/exes.conf"
printf 'engine=d3dmetal\nmetalfx=1\nbg_fps=30\ngame_lang=ko\n' > "$H/settings.conf"
echo "$((NOW - 99999)) 0" > "$H/.metal4-reset"
printf '%s %s\n' "$((NOW - 90000))" "$((NOW - 86400))" "$((NOW - 7200))" "$((NOW - 3600))" > "$P/sessions.log"
printf '%s 118 60 30 12.5 20.1 80 70\n%s 90 40 10 - 15.0 - 60\n' "$((NOW - 86400))" "$((NOW - 3600))" > "$P/fps-history"
echo "$((NOW - 5000)) 1 0 crash" > "$P/gpu-hangs"; echo "$((NOW - 5000)) gpu 0" > "$P/bad-ends"
echo z > "$H/logs/incidents/report-20261224-101010-hang.zip"
printf 'kind=auto\nwhen=%s\ngame=1.0.1.0\nwine=silver-wine-test-sp1\narch=x86_64\nok=1\n' "$((NOW - 9999))" > "$H/snapshots/20261220-101010-auto/meta"
echo x > "$H/snapshots/20261220-101010-auto/windows/system32/kernel32.dll"
echo "1.0.1.13|silver-wine-test-sp2|d3dmetal|4.0|$(sw_vers -buildVersion 2>/dev/null || echo -)" > "$H/shader-warm"

PASS=0 FAIL=0
ms() { perl -MTime::HiRes=time -e 'printf "%d\n", time * 1000'; }
fake() { ( exec -a "$1" sleep 300 ) & PIDS="$PIDS $!"; }   # a process with this command line
if command -v strace >/dev/null 2>&1; then COUNT=1; else COUNT=0; fi
if [ $COUNT = 0 ] && [ "$(uname)" = Linux ] && [ -n "${CI:-}" ]; then FAIL=$((FAIL + 1)); echo "  FAIL no strace here, nothing gets counted"; fi
# <command> <limit>: one counted run, then RUNS timed ones
cost() {
  local c="$1" limit="$2" n="-" t0 t1 i cpu
  bash "$CTL" "$c" > "$T/out.txt" 2>&1 || { FAIL=$((FAIL + 1)); echo "  FAIL $c stopped with an error:"; tail -3 "$T/out.txt"; return; }
  if [ $COUNT = 1 ]; then
    strace -f -qq -e trace=execve,clone,clone3,fork,vfork -o "$T/trace" bash "$CTL" "$c" >/dev/null 2>&1
    n=$(( $(grep -cE '(clone|clone3|fork|vfork)\(.*= [0-9]+' "$T/trace") + 0 ))
  fi
  t0="$(ms)"; TIMEFORMAT='%U %S'
  cpu="$( { time (for ((i = 0; i < RUNS; i++)); do bash "$CTL" "$c" >/dev/null 2>&1; done); } 2>&1 | awk -v r="$RUNS" '{printf "%.0f", ($1 + $2) * 1000 / r}')"
  t1="$(ms)"
  printf '  %-16s %4s processes   %4d ms   %4s ms cpu\n' "$c" "$n" "$(( (t1 - t0) / RUNS ))" "$cpu"
  [ "$n" = - ] && return
  if [ "$n" -le "$limit" ]; then PASS=$((PASS + 1)); else
    FAIL=$((FAIL + 1)); echo "  FAIL $c starts $n processes, the limit is $limit. it runs every few seconds: read files with read / first_line, no \$( ) where REPLY does it"
    grep -oE 'execve\("[^"]*"' "$T/trace" | sort | uniq -c | sort -rn | head -8
  fi
}
same() { # <state>: both versions print the same
  [ -n "${SAME_AS:-}" ] || return 0
  local c
  for c in status download-status settings playtime; do
    if [ "$(bash "$SAME_AS" "$c" 2>&1)" = "$(bash "$CTL" "$c" 2>&1)" ]; then PASS=$((PASS + 1)); else
      FAIL=$((FAIL + 1)); echo "  FAIL $1, $c: not the same lines as $SAME_AS"; diff <(bash "$SAME_AS" "$c" 2>&1) <(bash "$CTL" "$c" 2>&1) | head -6; fi
  done
}
# <state> <game launcher wine named, 1 = running>: the one shared process lookup (proc_snap) has to answer like the
# separate lookups it replaced, and both like what really runs here
./test/one-file.sh --lib "$CTL" > "$T/lib.sh"
ASK='game_up && g=1 || g=0; launcher_up && l=1 || l=0; wine_running && w=1 || w=0; procs_named && n=1 || n=0; echo "$g $l $w $n $(launcher_pids | sort | tr "\n" " ")"'
procs() {
  local shared each
  grep -q '^proc_snap()' "$T/lib.sh" || return 0   # an older version: nothing shared yet
  shared="$(bash -c '. "$1"; proc_snap; eval "$2"' _ "$T/lib.sh" "$ASK" 2>&1)"; each="$(bash -c '. "$1"; eval "$2"' _ "$T/lib.sh" "$ASK" 2>&1)"
  if [ "$shared" = "$each" ] && [ "${shared:0:7}" = "$2" ]; then PASS=$((PASS + 1)); else
    FAIL=$((FAIL + 1)); echo "  FAIL $1: game launcher wine named should be $2. shared lookup says '$shared', separate lookups say '$each'"; fi
}
# sixty download-status at once, three times, on a download that stands still with the official launcher off. the sample
# file says since when, so every one of them has to answer "paused". written with a plain > the file is empty for a
# moment, and a command that reads it right then takes the download for a new one and answers "downloading"
atonce() {
  local r i ps bad=0 b t
  b=$(( $(du -sk "$G/Downloading" | cut -f1) * 1024 )); t=$(( $(date +%s) - 100 )); echo "$t $b $t" > "$H/cache/download-sample"
  for r in 1 2 3; do
    ps=""; for ((i = 0; i < 60; i++)); do bash "$CTL" download-status > "$T/at.$i" 2>&1 & ps="$ps $!"; done
    wait $ps
    for ((i = 0; i < 60; i++)); do { grep -qx 'state=paused' "$T/at.$i" && ! grep -q 'line [0-9]*:' "$T/at.$i"; } || bad=$((bad + 1)); done
  done
  if [ "$bad" = 0 ]; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); echo "  FAIL 60 download-status at once: $bad of 180 printed an error or a wrong state"; fi
}
# limits: what was counted on 2026-12-24 plus a little room. v0.5.0 was at 45 / 197 / 154 / 18 in the first state
echo "== installed, nothing running ($(basename "$CTL"), $(uname -s), bash ${BASH_VERSION%%(*})"
cost download-status 6; cost status 19; cost settings 5; cost update-result 0; same "nothing running"; procs "nothing running" "0 0 0 0"
if [ "${QUIET:-0}" = 1 ]; then echo; echo "$PASS passed, $FAIL failed (QUIET=1: only the first state)"; [ "$FAIL" = 0 ]; exit; fi
echo "== only look-alikes: another Wine's wineserver, one process with both the game's and the launcher's name"
fake "/Applications/Other.app/Contents/SharedSupport/wine/bin/wineserver"; sleep 0.3
procs "another wine" "0 0 0 0"
fake 'C:\x\SilverPalaceLauncherGlobal.exe --run SilverPalaceClient.exe'; sleep 0.3
procs "both names in one process: it is the game" "1 0 0 1"
quit; sleep 0.3
echo "== window open: the official launcher is kept ready, paused"
fake "$W/bin/wineserver"; fake 'C:\Games\SilverPalaceLauncherGlobal\SilverPalaceLauncherGlobal.exe'; sleep 0.3; : > "$H/.launcher-paused"
cost download-status 8; cost status 24; same "launcher kept ready"; procs "launcher kept ready" "0 1 1 1"
echo "== game running"
fake 'Z:\Games\Silver Palace\SilverPalace\Binaries\Win64\SilverPalaceClient-Win64-Shipping.exe -x'; sleep 0.3
echo "$((NOW - 600))" > "$P/open"; ( exec -a play-watch sleep 300 ) & echo $! > "$P/watch.pid"; PIDS="$PIDS $!"
echo "$(date +%s) 118 3500 71 65" > "$P/live"; rm -f "$H/.launcher-paused"
cost download-status 8; cost status 21; same "game running"; procs "game running" "1 1 1 1"
echo "== downloading a patch"
quit; rm -f "$P/open" "$P/watch.pid" "$P/live"; sleep 0.3
fake "$W/bin/wineserver"; fake 'C:\Games\SilverPalaceLauncherGlobal\SilverPalaceLauncherGlobal.exe'; sleep 0.3
mkdir -p "$G/Downloading/1.0.1.13_1.0.2.0"; head -c 300000 /dev/zero > "$G/Downloading/a.zip.001"
cost download-status 16; cost status 34; same "downloading"; procs "downloading" "0 1 1 1"
quit; sleep 0.3; atonce
# the data folder moved to another disk: the home is a link, Wine runs from the real path
mv "$H" "$T/real"; ln -s "$T/real" "$H"
fake "$T/real/wine/wine.app/Contents/SharedSupport/wine/lib/wine/../../bin/wineserver"; sleep 0.3
procs "home moved, wine at its real path" "0 0 1 0"
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]

#!/bin/bash
# The app runs "download-status" every 3 s and "status" every 6 s for as long as it is open, window closed or not, game
# running or not. Every helper program they start is paid again and again, so this counts them and fails when a command
# starts more than its limit. Fake home in a temp folder, no Wine, no game.
#   test/poll-cost.sh              counts with strace (linux, CI). without strace (a mac) it only times the commands
#   CTL=<other silverctl.sh>       measure another version, RUNS=<n> timed runs per command (default 10)
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
CTL="${CTL:-$PWD/silverctl.sh}"; RUNS="${RUNS:-10}"
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/user" SILVER_HOME="$T/home" PATH="$T/bin:$PATH"; mkdir -p "$HOME" "$T/bin"
if [ "$(uname)" != Darwin ]; then
  printf '#!/bin/bash\n[ "$1" = -f%%z ] && { shift; exec /usr/bin/stat -c %%s "$@"; }; exec /usr/bin/stat "$@"\n' > "$T/bin/stat"; chmod +x "$T/bin/stat"
fi
# a home like after a normal install: Wine, graphics, Windows folder, game, a few played games on record
H="$SILVER_HOME"; W="$H/wine"; G="$H/prefix/drive_c/Games/SilverPalace"
mkdir -p "$W/bin" "$H/cache" "$H/logs" "$H/playtime" "$H/engines/d3dmetal" "$G/SilverPalace/Saved/Version" "$H/prefix/drive_c/windows/system32"
echo silver-wine-test > "$W/.silver-runtime"; echo d3dmetal > "$W/.silver-engine"; echo ace=builtin > "$W/.silver-wine"; echo 4.0 > "$H/engines/d3dmetal/VERSION"
printf '#!/bin/bash\nexit 0\n' > "$W/bin/wine"; cp "$W/bin/wine" "$W/bin/wineserver"; chmod +x "$W/bin/wine" "$W/bin/wineserver"
printf 'WINE REGISTRY Version 2\n' > "$H/prefix/system.reg"; cp "$H/prefix/system.reg" "$H/prefix/user.reg"; echo x > "$H/prefix/drive_c/windows/system32/kernel32.dll"
echo x > "$G/SilverPalaceClient.exe"; echo 1.0.1.13 > "$G/SilverPalace/Saved/Version/Version.txt"
printf 'game=%s\nlauncher=\n' "$G/SilverPalaceClient.exe" > "$H/exes.conf"
printf 'engine=d3dmetal\nmetalfx=1\nbg_fps=30\ngame_lang=ko\n' > "$H/settings.conf"
printf '1766000000 1766003600\n1766100000 1766107200\n' > "$H/playtime/sessions.log"

PASS=0 FAIL=0
ms() { perl -MTime::HiRes=time -e 'printf "%d\n", time * 1000'; }
# <command> <limit>: one counted run, then RUNS timed ones
cost() {
  local c="$1" limit="$2" n="-" t0 t1 i cpu
  bash "$CTL" "$c" > "$T/out.txt" 2>&1 || { FAIL=$((FAIL + 1)); echo "  FAIL $c stopped with an error:"; tail -3 "$T/out.txt"; return; }
  if command -v strace >/dev/null 2>&1; then
    strace -f -qq -e trace=execve,clone,clone3,fork,vfork -o "$T/trace" bash "$CTL" "$c" >/dev/null 2>&1
    n=$(( $(grep -cE '(clone|clone3|fork|vfork)\(.*= [0-9]+' "$T/trace") + 0 ))
  fi
  t0="$(ms)"; TIMEFORMAT='%U %S'
  cpu="$( { time (for ((i = 0; i < RUNS; i++)); do bash "$CTL" "$c" >/dev/null 2>&1; done); } 2>&1 | awk -v r="$RUNS" '{printf "%.0f", ($1 + $2) * 1000 / r}')"
  t1="$(ms)"
  printf '  %-16s %4s processes   %4d ms   %4s ms cpu\n' "$c" "$n" "$(( (t1 - t0) / RUNS ))" "$cpu"
  [ "$n" = - ] && return
  if [ "$n" -le "$limit" ]; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); echo "  FAIL $c starts $n processes, the limit is $limit. it runs every few seconds: read the file with read, not cat/awk"; fi
}
echo "== what one run costs ($(basename "$CTL"), $(uname -s), bash ${BASH_VERSION%%(*})"
cost download-status "${LIMIT_DL:-9999}"
cost status "${LIMIT_STATUS:-9999}"
cost settings "${LIMIT_SETTINGS:-9999}"
cost update-result "${LIMIT_BASE:-9999}"
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]

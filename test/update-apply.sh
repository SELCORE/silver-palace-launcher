#!/bin/bash
# The official launcher must be left alone until a game update is really in place, and must not stay open forever.
# Real keeper and real signals on a fake official launcher (a bash process), temp folders, no Wine. About 3 minutes.
#   test/update-apply.sh            CTL=<other silverctl.sh>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"
trap 'for p in $(cat "$T"/*/pids 2>/dev/null); do kill -KILL "$p" 2>/dev/null; done; rm -rf "$T"' EXIT
export PATH="$T/bin:$PATH"; mkdir -p "$T/bin"
if [ "$(uname)" != Darwin ]; then
  printf '#!/bin/bash\n[ "$1" = -f%%z ] && { shift; exec /usr/bin/stat -c %%s "$@"; }; exec /usr/bin/stat "$@"\n' > "$T/bin/stat"; chmod +x "$T/bin/stat"
fi
./test/one-file.sh --lib "${CTL:-$PWD/silverctl.sh}" > "$T/lib.sh"
# the fake official launcher: <game folder> <what it does once the download folder is gone> <log>
cat > "$T/fake.sh" <<'F'
g="$1"; dl="$g/Downloading/1.0.0.0_1.0.1.0"; mkdir -p "$dl"
head -c 2000000 /dev/zero > "$dl/a.tmp"
until [ -s "$4" ]; do sleep 1; done; head -c 2000000 /dev/zero >> "$dl/a.tmp"; sleep 7   # the keeper has seen the download
rm -rf "$g/Downloading"; echo "$(date +%s) gone" >> "$3"
case "$2" in
  writes) for i in $(seq 17); do echo x >> "$g/pak.pak"; sleep 3; done ;;
  reads)  exec 5< "$g/old.pak"; sleep 80; exec 5<&- ;;
  saved)  exec 5>> "$g/launcher.log"; mkdir -p "$g/Logs"
          while :; do for f in SilverPalace/Saved/a.ini launcher.log Logs/main.txt; do echo x >> "$g/$f"; done; sleep 2; done ;;
  touches) while :; do echo x >> "$g/pak.pak"; sleep 2; done ;;
  holds)  exec 5< "$g/old.pak"; while :; do sleep 2; done ;;
  dies)   for i in 1 2 3; do echo x >> "$g/pak.pak"; sleep 2; done; exit 0 ;;
esac
echo "$(date +%s) finished" >> "$3"
while :; do sleep 1; done
F
mk() { # <name>  a throwaway launcher home with a game in it
  D="$T/$1"; L="$D/home/prefix/drive_c/Games/SilverPalaceLauncherGlobal"; G="$L/Silver Palace"; mkdir -p "$D/user" "$G/SilverPalace/Saved" "$D/home/wine"
  touch "$G/SilverPalaceClient.exe" "$L/Launcher.exe" "$G/old.pak"
  printf 'game=%s\nlauncher=%s\n' "$G/SilverPalaceClient.exe" "$L/Launcher.exe" > "$D/home/exes.conf"
}
# every case looks for its own process name, so they can run side by side
fn() { ( cd "$D" && HOME="$D/user" SILVER_HOME="$D/home" /bin/bash -c '. "$1"; LAUNCHER_PAT="FakeLauncher-$2-x"; GAME_PAT="FakeGame-$2-x"; eval "$3"' _ "$T/lib.sh" "$(basename "$D")" "$1" ) 2>&1; }
run() { # <name> <what> <open|closed> <seconds> [settings]  -> $D/result
  local lp kp ap t0 s; mk "$1"
  ( cd "$G" && exec -a "FakeLauncher-$1-x" /bin/bash "$T/fake.sh" "$G" "$2" "$D/log" "$D/home/cache/download-sample" ) & lp=$!
  sleep 300 & ap=$!; echo "$lp $ap" > "$D/pids"
  [ "$3" = open ] && echo "$ap" > "$D/home/.launcher-warm"
  fn "${5:-:}; cmd_launcher_keeper" > "$D/keeper.out" & kp=$!; echo "$kp" >> "$D/pids"
  t0=$(date +%s); s=running
  while [ $(( $(date +%s) - t0 )) -lt "$4" ]; do
    case "$(ps -o stat= -p "$lp" 2>/dev/null)" in T*) s=paused; break ;; ''|Z*) s=closed; break ;; esac; sleep 1
  done
  echo "$(grep -q finished "$D/log" && echo finished || echo unfinished) $s" > "$D/result"
  echo "$(( $(date +%s) - $(awk '/gone/ {print $1}' "$D/log") ))" > "$D/secs"
  if [ $s != paused ]; then sleep 15; kill -0 "$kp" 2>/dev/null && echo stays > "$D/keeper" || echo ended > "$D/keeper"; fi
  fn 'cmd_download_status' | awk -F= '$1=="state" {print $2}' > "$D/state"
}
PASS=0 FAIL=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }

run open writes open 200 & run closed writes closed 200 & run reads reads open 220 & run saved saved open 200 &
run touches touches open 200 'DL_APPLY_MAX=40' & run holds holds closed 200 'DL_APPLY_OPEN=20' & run dies dies open 200 &

echo "== marker file"
mk unit; M="$D/home/cache/download-applying"; mkdir -p "$D/home/cache"
st='game_up() { false; }; launcher_up() { true; }; launcher_has_open() { false; }'
s() { fn "$st; ${1:-:}; dl_state"; }
old() { touch -t 202001010000 "$G/pak"; }   # ctime is still new, so this must count as just written
old; ok "no download seen: nothing is scanned" "$(s)" "done"
echo "0 0" > "$M"; ok "unpacked file with an old date counts" "$(s)" installing
sleep 3; echo "0 0" > "$M"; ok "written 3 seconds ago still counts" "$(s)" installing
echo "  (one minute of cmin here: $([ -n "$(m=-1; find "$G/pak" -cmin "$m")" ] && echo sees it || echo "doesn't see it"))"
ok "launcher not running" "$(echo '0 0' > "$M"; s 'launcher_up() { false; }')" "done"
ok "game running: over, marker gone" "$(echo '0 0' > "$M"; s 'game_up() { true; }')$([ -e "$M" ] && echo ' left')" "done"
for bad in '' 'x y' '5' '-1 -1' '99999999999999999999 1' '9999999999 9999999999' '08 09x' '$(touch /tmp/pwned) 1'; do
  old; printf '%s\n' "$bad" > "$M"; ok "broken marker '$bad'" "$(s)" installing; done
echo "1000 1000" > "$M"; ok "very old marker: over" "$(s)$([ -e "$M" ] && echo ' left')" "done"
head -c 3000 /dev/urandom > "$M"; ok "random bytes" "$(s)" installing
rm "$G/SilverPalaceClient.exe"; old; echo "0 0" > "$M"; ok "first install, no game exe yet" "$(s)" installing
rm -f "$M"; ok "nothing there at all" "$(s)" none
touch "$G/SilverPalaceClient.exe"; mv "$D/home/cache" "$D/cache2"; ln -s "$D/cache2" "$D/home/cache"; old; echo "0 0" > "$M"; ok "cache on another disk" "$(s)" installing
old; echo "0 0" > "$M"; for i in $(seq 12); do s > "$D/p$i" & done; for j in $(jobs -p | tail -12); do wait "$j"; done
ok "12 checks at once agree" "$(cat "$D"/p* | sort -u)" installing; ok "no temp files left" "$(ls "$D/cache2" | grep -c 'applying\.')" 0

wait
echo "== real keeper"
r() { cat "$T/$1/result"; }
ok "app open: update finishes, then the launcher is paused" "$(r open)" "finished paused"
ok "app closed: update finishes, then the launcher is closed" "$(r closed) $(cat "$T/closed/keeper")" "finished closed ended"
ok "checking files without writing: also waited for" "$(r reads)" "finished paused"
ok "only logs and settings change: not waited for" "$(r saved)" "unfinished paused"
ok "files change forever: gives up at the limit" "$(r touches)" "unfinished paused"
ok "a file held open forever: gives up at the limit" "$(r holds)" "unfinished closed"
ok "official launcher dies halfway: nothing hangs" "$(r dies) $(cat "$T/dies/keeper" 2>/dev/null) $(cat "$T/dies/state")" "unfinished closed ended done"
echo "  seconds from folder gone to paused/closed:$(for n in open closed reads saved touches holds dies; do printf ' %s=%s' $n "$(cat "$T/$n/secs")"; done)"
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]

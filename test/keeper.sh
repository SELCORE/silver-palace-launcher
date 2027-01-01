#!/bin/bash
# The keeper of the hidden official launcher: only one at a time, it puts the waiting launcher to sleep and quits it when the app
# is gone or the download is done, also when its notes can't be written (full disk). Before, two keepers could stay side by side,
# and a full disk ended it without a word: the hidden launcher then kept a CPU core busy. Fake launcher, no Wine. About 20 seconds.
#   test/keeper.sh            CTL=<other silverctl.sh>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"
trap 'kill -KILL $(cat "$T"/*/pids 2>/dev/null) 2>/dev/null; pkill -KILL -f "$T/.*/ctl.sh launcher-keeper"; rm -rf "$T"' EXIT
export PATH="$T/bin:$PATH" SILVER_CORE=shell; mkdir -p "$T/bin"; printf '#!/bin/bash\nexit 0\n' > "$T/bin/caffeinate"
if [ "$(uname)" != Darwin ]; then
  printf '#!/bin/bash\ncase "$1" in -f%%z) shift; exec /usr/bin/stat -c %%s "$@" ;; -f%%m) shift; exec /usr/bin/stat -c %%Y "$@" ;; esac; exec /usr/bin/stat "$@"\n' > "$T/bin/stat"
fi
chmod +x "$T/bin/"*
./test/one-file.sh --lib "${CTL:-$PWD/silverctl.sh}" > "$T/lib.sh"
new() { # <name>  a launcher that is up, and a keeper command for it. six times as fast as the real one
  D="$T/$1"; H="$D/home"; mkdir -p "$D/user" "$H/playtime" "$H/logs" "$H/cache"; echo "done" > "$D/dl"
  { printf '. "%s"\nSELF="%s"; D="%s"\n' "$T/lib.sh" "$D/ctl.sh" "$D"; cat <<'X'
WARM_SETTLE=1; sleep() { /bin/sleep "$(awk -v s="$1" 'BEGIN { print s / 6 }')"; }
launcher_pids() { kill -0 "$(cat "$D/launcher")" 2>/dev/null && cat "$D/launcher" || true; }; launcher_up() { [ -n "$(launcher_pids)" ]; }; pid_ours() { :; }
game_up() { [ -e "$D/game" ]; }; dl_state() { cat "$D/dl"; }; device_note() { :; }; wine_running() { launcher_up; }; game_dir_read() { REPLY="$D"; }
case "$1" in launcher-keeper) cmd_launcher_keeper ;; ensure) keeper_ensure ;; *) eval "$1" ;; esac
X
  } > "$D/ctl.sh"
  sleep 90 & echo $! > "$D/launcher"; echo $! > "$D/pids"
}
ctl() { HOME="$D/user" SILVER_HOME="$H" /bin/bash "$D/ctl.sh" "$1" > /dev/null 2>> "$D/err"; }
keepers() { # its subshells don't count
  local all p n=0; all=" $(pgrep -f "$D/ctl.sh launcher-keeper" | tr '\n' ' ')"
  for p in $all; do case "$all" in *" $(ps -o ppid= -p "$p" | tr -d ' ') "*) ;; *) n=$((n + 1)) ;; esac; done; echo $n
}
launcher() { case "$(ps -o stat= -p "$(cat "$D/launcher")" 2>/dev/null)" in T*) echo asleep ;; ""|Z*) echo gone ;; *) echo awake ;; esac; }
soon() { local i; for i in $(seq 40); do [ "$($1)" != "$2" ] || break; sleep 0.2; done; $1; }   # <question> <answer>  up to 8 s
PASS=0 FAIL=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }

new one; echo downloading > "$D/dl"
for j in 1 2 3 4 5 6; do ctl launcher-keeper & disown; done
sleep 2; ok "six keepers start at once: one stays" "$(keepers)" 1
ctl launcher-keeper; ok "one more goes away at once" "$(keepers)" 1
( sleep 90 ) & app=$!; echo $app >> "$D/pids"; echo $app > "$H/.launcher-warm"; old="$(cat "$H/.launcher-keeper.pid")"
ctl 'echo 1 > "$KEEPER_PID"'; ctl ensure; sleep 2
ok "the launcher was opened again and has its own keeper: the old one leaves" "$(kill -0 "$old" 2>/dev/null && echo stays || echo left) $(keepers)" "left 1"
ok "  and doesn't take the notes of the new one along" "$(cat "$H/.launcher-warm")" "$app"

new warm; ( sleep 90 ) & app=$!; echo $app >> "$D/pids"; echo $app > "$H/.launcher-warm"; ctl ensure
ok "opened ahead of time: put to sleep once it has looked for updates" "$(soon launcher asleep)" asleep
ctl 'touch "$SHOW_FLAG"; launcher_resume'; sleep 1.5; ok "  the player opens its window: awake, and it stays awake" "$(launcher)" awake
ctl 'rm -f "$SHOW_FLAG"'; ok "  window closed: asleep again" "$(soon launcher asleep)" asleep
kill $app; ok "  the app is gone: so is the launcher" "$(soon launcher gone)" gone
ok "  and the keeper, with its notes" "$(soon keepers 0) $(ls -A "$H" | grep -c 'launcher-')" "0 0"

if [ -e /dev/full ]; then   # linux only: a file that says the disk is full
  new full; ( sleep 90 ) & app=$!; echo $app >> "$D/pids"; echo $app > "$H/.launcher-warm"; ln -s /dev/full "$H/.launcher-paused"; ctl ensure
  ok "no room for the note of who sleeps: the keeper stays, and does it once there is room" "$(soon launcher asleep) $(keepers)" "asleep 1"
  new ended; echo downloading > "$D/dl"; ln -s /dev/full "$H/cache/x"; ctl 'ln -s /dev/full "$DL_RESULT"'; ctl ensure; sleep 2; echo "done" > "$D/dl"
  ok "no room to say that the download is done: the launcher is quit all the same" "$(soon launcher gone) $(soon keepers 0)" "gone 0"
fi
disown -a
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]

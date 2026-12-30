#!/bin/bash
# The game quits itself after it downloaded a hotfix and the official launcher starts it again. The hidden launcher
# must still be there then, and if it isn't the game is started again once. But never after the player quit it.
# Real play watch on fake processes, temp folders, no Wine, no game. About 2 minutes.
#   test/hotfix-restart.sh         CTL=<other silverctl.sh>   CORE_FILE=<silvercore>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"
trap 'for p in $(cat "$T"/*/pids 2>/dev/null); do kill -KILL "$p" 2>/dev/null; done; chmod -R u+w "$T"; rm -rf "$T"' EXIT
export RUN=$$ PATH="$T/bin:$PATH"; mkdir -p "$T/bin"
if [ "$(uname)" != Darwin ]; then   # mac's stat -f and find -mtime -20s
  printf '#!/bin/bash\ncase "$1" in -f%%z) shift; exec /usr/bin/stat -c %%s "$@" ;; -f%%m) shift; exec /usr/bin/stat -c %%Y "$@" ;; esac; exec /usr/bin/stat "$@"\n' > "$T/bin/stat"
  printf '#!/bin/bash\na=(); while [ $# -gt 0 ]; do if [ "$1" = -mtime ] && [[ "$2" =~ ^-([0-9]+)s$ ]]; then a+=(-newermt "@$(( $(date +%%s) - ${BASH_REMATCH[1]} ))"); shift 2; else a+=("$1"); shift; fi; done; exec /usr/bin/find "${a[@]}"\n' > "$T/bin/find"
  chmod +x "$T/bin/stat" "$T/bin/find"
fi
# the "play" a restart runs only leaves a note
{ ./test/one-file.sh --lib "${CTL:-$PWD/silverctl.sh}"; echo 'if [ "${1:-}" = play ]; then echo played >> "$SILVER_HOME/played"; fi'
  echo 'again() { if update_restart_maybe 1000; then sleep 1; echo again; else echo no; fi; }'; } > "$T/lib.sh"

# <saved folder> <seconds it downloads> <seconds it runs after that> <exit code> [writes Version.txt after this many seconds]
cat > "$T/game.sh" <<'F'
s="$1"; [ "${5:-0}" = 0 ] || ( sleep "$5"; echo 1 > "$s/Version/Version.txt" ) &
for ((i = 1; i <= $2; i++)); do echo x >> "$s/PersistentDownloadDir/f$i"; sleep 1; done
sleep "$3"; exit "$4"
F
# starts the game, and again when it quit for an update (exit code 7), like the official launcher does
cat > "$T/launcher.sh" <<'F'
n="$1"; shift; g="$1"; s="$2"; shift 2
( exec -a "FakeGame-$n-$RUN-x" /bin/bash "$g" "$s" "$@" ); rc=$?
if [ $rc = 7 ]; then sleep 9; ( exec -a "FakeGame-$n-$RUN-x" /bin/bash "$g" "$s" 0 25 0 ); fi
while :; do sleep 1; done
F
mk() { # <name>
  D="$T/$1"; L="$D/home/prefix/drive_c/Games/SilverPalaceLauncherGlobal"; G="$L/Silver Palace"; S="$G/SilverPalace/Saved"
  mkdir -p "$D/user" "$S/PersistentDownloadDir" "$S/Paks" "$S/Version" "$D/home/wine" "$D/home/playtime" "$D/home/logs"
  touch "$G/SilverPalaceClient.exe" "$L/Launcher.exe"; touch -t 202601010000 "$S/Version/Version.txt" "$S/Paks/old.pak"
  printf 'game=%s\nlauncher=%s\n' "$G/SilverPalaceClient.exe" "$L/Launcher.exe" > "$D/home/exes.conf"
}
STUB='game_pid() { pgrep -f "$GAME_PAT" | head -1 || true; }; wine_running() { game_up || launcher_up; }; spwin() { :; }; gamewin_now() { return 1; }; front_pid() { echo 1; }
  mem_guard_check() { return 1; }; wine_mem_sample() { echo "1 1 1 1"; }; gpu_live_start() { :; }; dl_state() { echo done; }; launcher_bg() { :; }; LAUNCHER_CLOSE_MIN_UP=5'
# CORE_FILE: the Swift side looks (it alone, the shell doesn't take over)
export CORE_DIR=""; if [ -n "${CORE_FILE:-}" ]; then cp "$CORE_FILE" "$T/silvercore"; CORE_DIR="$T"; export SILVER_CORE=only; fi
# a file, not bash -c: BASH_SOURCE can be empty there in mac's bash 3.2
printf '%s\n' '. "$1"; LAUNCHER_PAT="FakeLauncher-$2-$RUN-x"; GAME_PAT="FakeGame-$2-$RUN-x"; GAME_WINDOW_PAT="$GAME_PAT"; GAME_STARTER_PAT="$GAME_PAT"; if [ -n "$CORE_DIR" ]; then SELF_DIR="$CORE_DIR"; fi' "$STUB" 'eval "$3"' > "$T/run.sh"
fn() { ( cd "$D" && HOME="$D/user" SILVER_HOME="$D/home" /bin/bash "$T/run.sh" "$T/lib.sh" "$(basename "$D")" "$1" ) 2>&1; }
play() { # <name> <launcher|alone> <game.sh arguments after the saved folder>
  mk "$1"; local n="$1" how="$2"; shift 2
  if [ "$how" = launcher ]; then ( cd "$G" && exec -a "FakeLauncher-$n-$RUN-x" /bin/bash "$T/launcher.sh" "$n" "$T/game.sh" "$S" "$@" ) & else ( cd "$G" && exec -a "FakeGame-$n-$RUN-x" /bin/bash "$T/game.sh" "$S" "$@" ) & fi
  echo $! > "$D/pids"; sleep 1
}
watch() { fn cmd_play_watch > "$D/watch.out"; date +%s > "$D/end"; }
up() { pgrep -f "Fake$1-$2-$RUN-x" > /dev/null && echo up || echo gone; }

# it quits 45 s in, the launcher used to be closed at 30 s
hotfix() { play hotfix launcher 42 3 7; watch & w=$!; sleep 40; up Launcher hotfix > "$D/launcher"; sleep 24; up Game hotfix > "$D/back"; wait $w; }
settled() { play settled launcher 0 75 0 5; watch & w=$!; sleep 70; up Launcher settled > "$D/launcher"; wait $w; }   # nothing to download
quits() { play quits launcher 0 12 0; watch; }                                   # the player quits, launcher still there
alone() { play alone alone 8 2 7; watch; }                                       # launcher already gone when it quits for the update
later() { play later alone 5 28 0; watch; }                                      # the player quits 28 s after the last file
stopped() { play stopped alone 30 0 0; watch & w=$!; sleep 8; fn 'wine_pids_lsof() { :; }; wine_orphans_kill() { :; }; cmd_stop' > "$D/stop.out"; wait $w; }
crashed() { play crashed alone 8 0 1; watch & w=$!; sleep 5; mkdir -p "$S/Crashes/UE-1"; echo '<x/>' > "$S/Crashes/UE-1/CrashContext.runtime-xml"; wait $w; }
again() { play again alone 8 0 7; date +%s > "$D/home/playtime/update-restart"; watch; }
CASES="hotfix settled quits alone later stopped crashed again"
for c in $CASES; do $c & done 2>/dev/null

PASS=0 FAIL=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
echo "== is the update check over"
mk unit; st='game_up() { true; }; game_age() { echo ${AGE:-60}; }; if update_settled; then echo yes; else echo no; fi'
ago() { fn "touch -t \$(date -r \$(( \$(date +%s) - $1 )) +%Y%m%d%H%M.%S 2>/dev/null || date -d '$1 seconds ago' +%Y%m%d%H%M.%S) '$2'"; }
V="$S/Version/Version.txt"
ok "version not checked yet" "$(fn "$st")" no
ago 30 "$V"; ok "checked 30 s ago, nothing downloaded" "$(fn "$st")" yes
ago 5 "$V"; ok "checked just now: wait a bit" "$(fn "$st")" no
ago 30 "$V"; touch "$S/PersistentDownloadDir/new"; ok "a file just landed" "$(fn "$st")" no
rm "$S/PersistentDownloadDir/new"; touch "$S/Paks/new.pak"; ok "same in Paks" "$(fn "$st")" no
ok "old file, long session" "$(ago 700 "$S/Paks/new.pak"; fn "AGE=900; $st")" yes
rm "$S/Paks/new.pak"; touch -t 202601010000 "$V"; ok "never checked: gives up after 10 min" "$(fn "AGE=601; $st")" yes
rm "$V"; ok "no version file at all: by time only" "$(fn "$st")" yes
ok "game already gone" "$(fn "AGE=0; $st")" no
rm -rf "$S"; ok "no saved folder: no error" "$(fn "$st")" yes
echo "== flags"
mk flags; R='game_up() { false; }; launcher_up() { false; }; again'
F="$D/home/playtime"
ok "started again" "$(fn "$R") $(cat "$D/home/played" 2>/dev/null)" "again played"
ok "not twice in 10 min" "$(fn "$R")" no
for bad in '' 'x y' '99999999999999999999' '$(touch /tmp/pwned)'; do rm -f "$F/update-restart"; echo "$bad" > "$F/stopped"; ok "broken stop flag '$bad'" "$(fn "$R")" again; done
rm -f "$F/stopped" "$F/update-restart"; ok "while Play is starting it" "$(fn "play_starting() { true; }; $R")" no
if [ "$(id -u)" != 0 ]; then chmod 555 "$F"; ok "can't write the once-only flag: not started" "$(fn "$R" | tail -1)" no; chmod 755 "$F"; fi

wait
echo "== real play watch"
f() { cat "$T/$1/$2" 2>/dev/null; }
sessions() { wc -l < "$T/$1/home/playtime/sessions.log" 2>/dev/null | tr -d ' '; }
ok "hotfix: the launcher is still there at 40 s" "$(f hotfix launcher)" up
ok "hotfix: the game comes back" "$(f hotfix back)" up
ok "hotfix: noted, not started twice" "$(grep -c 'restarted itself' "$T/hotfix/home/logs/play-restarts.log" 2>/dev/null) $(f hotfix home/played)" "1 "
ok "nothing to download: the launcher is closed as before" "$(f settled launcher)" gone
ok "launcher gone, quit for the update: started again once" "$(f alone home/played)" played
for c in settled quits later stopped crashed again; do ok "$c: not started again" "$(f $c home/played)" ""; done
for c in $CASES; do ok "$c: watch ended clean" "$(cat "$T/$c/watch.out")$([ -e "$T/$c/home/playtime/open" ] && echo ' still open')" ""; done
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]

#!/bin/bash
# What the watcher next to a running game looks at every 3 seconds (the game's process, its log, the GPU errors macOS wrote down) and
# whether a game update is coming in or done. The Swift side (core/Watching.swift) has to answer like the shell side.
# Temp folders, made up files, fake processes.
#   test/watching.sh      CORE_FILE=<silvercore>   ROUNDS=<n>   SHELL_ONLY=1 the shell side alone
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"; PIDS=""; trap 'for p in $PIDS; do kill "$p" 2>/dev/null; wait "$p" 2>/dev/null; done; rm -rf "$T"' EXIT
SIDES="shell only"
if [ "${SHELL_ONLY:-0}" = 1 ]; then SIDES=shell
elif [ -n "${CORE_FILE:-}" ]; then cp "$CORE_FILE" "$T/silvercore"
elif command -v swiftc >/dev/null 2>&1; then STRICT=1 ./build-core.sh "$T/silvercore" || { echo "FAIL core/ doesn't build"; exit 1; }
elif [ -n "${CI:-}" ] || [ "$(uname)" = Darwin ]; then echo "FAIL no swiftc here"; exit 1
else echo "no swiftc here: the shell side alone, CI runs both"; SIDES=shell; fi
mkdir -p "$T/bin"
if [ "$(uname)" != Darwin ]; then   # mac's stat -f and find -mtime -20s
  printf '#!/bin/bash\ncase "$1" in -f%%z) shift; exec /usr/bin/stat -L -c %%s "$@" ;; -f%%m) shift; exec /usr/bin/stat -c %%Y "$@" ;; esac; exec /usr/bin/stat "$@"\n' > "$T/bin/stat"
  printf '#!/bin/bash\na=(); while [ $# -gt 0 ]; do if [ "$1" = -mtime ] && [[ "$2" =~ ^-([0-9]+)s$ ]]; then a+=(-newermt "@$(( $(date +%%s) - ${BASH_REMATCH[1]} ))"); shift 2; else a+=("$1"); shift; fi; done; exec /usr/bin/find "${a[@]}"\n' > "$T/bin/find"
  chmod +x "$T/bin/stat" "$T/bin/find"; PATH="$T/bin:$PATH"
fi
export HOME="$T/user" SILVER_HOME="$T/a home" RUN=$$; H="$SILVER_HOME"; P="$H/playtime"; mkdir -p "$HOME"; unset SILVER_CORE SILVER_UI SILVER_OVERRIDE
G="$H/prefix/drive_c/Games/Silver Palace"; U="$H/prefix/drive_c/users"
./test/one-file.sh --lib > "$T/lib.sh"
PASS=0 FAIL=0
is() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); [ $FAIL -gt 10 ] || printf '  FAIL %s\n    got  %s\n    want %s\n' "$1" "$2" "$3"; fi; }
printf '%s\n' '. "$1"; SELF_DIR="$CORE_DIR"; GAME_WINDOW_PAT="FakeWindow-$RUN-x"; GAME_STARTER_PAT="FakeStarter-$RUN-x"' \
  'date() { case "$*" in +%s) echo "$AT" ;; *) command date "$@" ;; esac; }; game_age() { echo "$AGE"; }' 'eval "$2"' > "$T/run.sh"
run() { CORE_DIR="$T" SILVER_CORE="$1" AGE="${AGE:-0}" /bin/bash "$T/run.sh" "$T/lib.sh" "$2" 2>&1; }
export AT; AT="$(date +%s)"
LOOK='watch_look "$AT"; echo "pid=$look_pid log=$look_log quiet=$look_quiet fault=$look_fault ignored=$look_ignored bytes=$look_bytes"'
UPDATE='for w in 20 60 300 600; do if game_patching $w; then echo "patching $w"; fi; done; for AGE in 0 1 15 30 60 90 599 600 5000; do if update_settled; then echo "settled at $AGE"; fi; done'
both() { local c; for c in $SIDES; do run $c "$2" > "$T/r.$c"; done; for c in $SIDES; do is "$1, $c" "$(cat "$T/r.$c")" "$(cat "$T/r.shell")"; done; }
fresh() { rm -rf "$H"; mkdir -p "$P" "$G"; touch "$G/SilverPalaceClient.exe"; echo "game=$G/SilverPalaceClient.exe" > "$H/exes.conf"; }
put() { mkdir -p "$(dirname "$2")"; [ -e "$2" ] || echo x > "$2"; perl -e 'utime $ARGV[0], $ARGV[0], $ARGV[1]' $((AT - $1)) "$2"; }   # <seconds ago> <file>
start() { ( exec -a "$1-$RUN-x" sleep 300 ) & PIDS="$PIDS $!"; LAST=$!; sleep 0.3; }

fresh; both "an empty folder" "$LOOK; $UPDATE"
is "nothing seen" "$(head -n 1 "$T/r.shell")" "pid= log= quiet= fault=0 ignored=0 bytes=0"
is "a game without a version file: only the time counts" "$(grep -c settled "$T/r.shell")" 8
start FakeStarter; S=$LAST; both "only the starter" "$LOOK"; is "it is taken" "$(cut -d' ' -f1 "$T/r.shell")" "pid=$S"
start FakeWindow; W=$LAST; both "the one with the window too" "$LOOK"; is "that one goes first" "$(cut -d' ' -f1 "$T/r.shell")" "pid=$W"
put 40 "$G/SilverPalace/Saved/Logs/a.log"; put 12 "$U/a b/AppData/Local/SilverPalace/Saved/Logs/b.log"; put 1 "$G/SilverPalace/Saved/Logs/c.txt"; put 1 "$G/SilverPalace/Saved/Logs/.d.log"; put 1 "$U/.x/AppData/Local/SilverPalace/Saved/Logs/e.log"
both "two logs" "$LOOK"; is "the newer one" "$(sed 's/.*log=\(.*\) fault.*/\1/' "$T/r.shell")" "$U/a b/AppData/Local/SilverPalace/Saved/Logs/b.log quiet=12"
put -100 "$G/SilverPalace/Saved/Logs/f.log"; both "a log from the future" "$LOOK"

L='x kIOGPUCommandBufferCallbackErrorSubmissionsIgnored SubmissionsIgnored'
gpu() { echo 1 > "$P/gpu-live.pid"; printf "$1" > "$P/gpu-live.log"; both "gpu: $2" "$LOOK"; is "gpu: $2" "$(sed 's/.*fault=/fault=/' "$T/r.shell")" "$3"; }
gpu '' "empty" "fault=0 ignored=0 bytes=0"
gpu "$L\n$L\nother\n$L" "a line counts once, one without an end too" "fault=0 ignored=3 bytes=$((72 * 3 + 6 - 1))"
gpu 'SubmissionsIgnore\nSSubmissionsIgnored\n\0\377SubmissionsIgnored\n' "near misses and odd bytes" "fault=0 ignored=2 bytes=59"
gpu '[D3DMetal:x] bad\n' "a fault" "fault=1 ignored=0 bytes=17"
gpu '[D3DMetal] bad' "another" "fault=1 ignored=0 bytes=14"; gpu '[D3DMetalX] D3DMetal]' "no fault" "fault=0 ignored=0 bytes=21"
awk -v l="$L" 'BEGIN { for (i = 0; i < 120000; i++) print l }' > "$P/gpu-live.log"
for c in $SIDES; do s=$SECONDS; is "8 MB of them, $c" "$(run $c "$LOOK" | sed 's/.*ignored=\([0-9]*\) .*/\1/')" 120000; is "8 MB in time, $c" "$([ $((SECONDS - s)) -le 3 ] && echo yes)" yes; done
rm "$P/gpu-live.pid"; both "not watched any more" "$LOOK"; is "not watched any more" "$(sed 's/.*bytes=//' "$T/r.shell")" 0

echo "== memory"
hold() { ( exec -a "$1-$RUN-x" perl -e '$| = 1; my $x = "a" x ($ARGV[0] << 20); print "ready\n"; sleep 300' "$2" ) > "$T/hold" & PIDS="$PIDS $!"; LAST=$!; for i in $(seq 50); do [ -s "$T/hold" ] && break; sleep 0.1; done; rm -f "$T/hold"; }
near() { local a b i=0; read -ra a <<< "$2"; read -ra b <<< "$3"; is "$1: four numbers" "${#a[@]} ${#b[@]}" "4 4"   # MB may be off by 3 in 100 and 3 (mac's top rounds), the counts not at all
  for i in 0 1; do is "$1: $2 is close to $3" "$(( (a[i] > b[i] ? a[i] - b[i] : b[i] - a[i]) * 100 <= b[i] * 3 + 300 ))" 1; done; is "$1: processes, threads" "${a[2]} ${a[3]}" "${b[2]} ${b[3]}"; }
hold FakeWindow 300; A=$LAST; hold FakeOther 120; B=$LAST; MEM='GAME_PAT="$GAME_WINDOW_PAT"; wine_mem_sample'
for c in $SIDES; do near "memory, $c" "$(run $c "$MEM $A $B")" "$(run shell "$MEM $A $B")"; done
is "what was taken is in it" "$(read -r a g n _ <<< "$(run "${SIDES##* }" "$MEM $A $B")"; echo "$((a >= 420 && a < 480)) $((g >= 300 && g < 340)) $n")" "1 1 2"
for c in $SIDES; do is "gone and no processes, $c" "$(run $c "$MEM 99999999 $A" | cut -d' ' -f3) $(run $c "$MEM 99999999") $(run $c "$MEM")" "1 0 0 0 0 0 0 0 0"; done

echo "== updates"
settled() { is "$1" "$(run shell "$UPDATE" | grep settled | tr -dc '0-9\n' | tr '\n' ' ')" "$2"; both "$1" "$UPDATE"; }
D="$G/SilverPalace/Saved"; fresh; put 40 "$D/Version/Version.txt"; settled "looked 40 seconds ago, no files" "60 90 599 600 5000 "
put 5 "$D/PersistentDownloadDir/a/b/c.pak"; settled "a file 5 seconds ago" ""
fresh; put 10 "$D/Version/Version.txt"; settled "looked just now" "600 5000 "
fresh; put 5 "$T/elsewhere/x.pak"; mkdir -p "$D"; ln -s "$T/elsewhere" "$D/Paks"; settled "Paks is a link, not followed" "1 15 30 60 90 599 600 5000 "
round() { # <n>  the same every time
  fresh; perl -e 'srand($ARGV[0]); my @a = (3, 3, 100, 400, 800, 5000, 90000); my @v = (0, 19, 20, 21, 30, 59, 60, 61, 500, 700, -5);
    for my $s (@ARGV[1, 2]) { next if rand() < .3;
      print $v[rand @v], "\t$s/Version/Version.txt\n" if rand() < .7; print 5 + int(rand(90)), "\t$s/Logs/l$_.log\n" for 1 .. rand(3);
      for my $d ("PersistentDownloadDir", "StartupDownloadDir", "Paks", "Other") { print $a[1 + rand(@a - 1 + .4)] // 3, "\t$s/$d/", "d/" x rand(3), "f$_\n" for 1 .. rand(3) } }' "$1" "$D" "$U/me/AppData/Local/SilverPalace/Saved" > "$T/files"
  while IFS=$'\t' read -r ago f; do put "$ago" "$f"; done < "$T/files"; both "made up folder $1" "$LOOK; $UPDATE"
}
for ((r = 1; r <= ${ROUNDS:-40}; r++)); do AT="$(date +%s)"; round $r; done
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]

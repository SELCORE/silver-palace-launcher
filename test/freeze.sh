#!/bin/bash
# The game freezes: the watcher writes down where every thread stands (silverctl/freeze.sh) and the problem report carries it,
# never the login key. The real play watch with a fake game that prints Metal HUD lines, a fake sample, temp folders. No Wine, no real game.
# On a mac the real sample is tried on a small program of our own as well.
#   test/freeze.sh            CTL=<other silverctl.sh>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"
trap 'for p in $(cat "$T"/*/pids 2>/dev/null); do kill -KILL "$p" 2>/dev/null; done; [ -n "${KEEP:-}" ] || rm -rf "$T"' EXIT
export T RUN=$$ TMPDIR="$T/tmp" PATH="$T/bin:$PATH"; mkdir -p "$T/bin" "$T/tmp"
if [ "$(uname)" != Darwin ]; then
  printf '#!/bin/bash\ncase "$1" in -f%%z) shift; exec /usr/bin/stat -c %%s "$@" ;; -f%%m) shift; exec /usr/bin/stat -c %%Y "$@" ;; esac; exec /usr/bin/stat "$@"\n' > "$T/bin/stat"
  printf '#!/bin/bash\nd="${@: -2:1}"; o="${@: -1}"; mkdir -p "$(dirname "$o")"; rm -rf "$o"; cp -R "$d" "$o"\n' > "$T/bin/ditto"   # a folder in place of the zip
fi
KEY="abcDEF0123456789+abcDEF0123456789/abcDEF0123456789+abcDEF012345=="
LONG=_ZN8GameCore27VeryLongFunctionNameForATestD2Ev_plus_more_to_be_over_sixty
cat > "$T/sample.txt" <<X
Analysis of sampling wine (pid 4711) every 1 millisecond
Process:         wine [4711]
Path:            /Users/$(id -un)/Library/Application Support/wine
Command:         C:\\Games\\SilverPalaceClient-Win64-Shipping.exe SilverPalace -Key=$KEY -ClickId=
Other:           -key $KEY
----

Call graph:
    2000 Thread_100   DispatchQueue_1: com.apple.main-thread  (serial)
    + 2000 start  (in dyld) + 6076  [0x18b1]
    +   2000 $LONG  (in winemac.so) + 12  [0x1]
    +     1500 mach_msg2_trap  (in libsystem_kernel.dylib) + 8  [0x2]
    +     500 something_else  (in libsystem_kernel.dylib) + 8  [0x2]
    2000 Thread_101: GameThread
    + 2000 ???  (in <unknown binary>)  [0x140001000]
    +   2000 ???  (in <unknown binary>)  [0x140002000]
    +     ! 2000 NtWaitForSingleObject  (in ntdll.so) + 4  [0x3]
    2000 Thread_102
    + 2000 thread_start  (in libsystem_pthread.dylib) + 8  [0x4]
    +   2000 __psynch_cvwait  (in libsystem_kernel.dylib) + 8  [0x5]
    2000 Thread_103: Worker
    + 2000 thread_start  (in libsystem_pthread.dylib) + 8  [0x4]
    +   2000 __psynch_cvwait  (in libsystem_kernel.dylib) + 8  [0x5]

Total number in stack (recursive counted multiple, when >=5):
        5       thread_start  (in libsystem_pthread.dylib) + 8  [0x4]
Binary Images:
       0x100 - 0x200 +wine (0) <AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE> /Users/$(id -un)/wine
X
# fake sample: <pid> <seconds> -file <out>. what it does is in \$SILVER_HOME/sample-how
cat > "$T/bin/sample" <<'X'
#!/bin/bash
echo "$1 $2" >> "$SILVER_HOME/sampled"
case "$(cat "$SILVER_HOME/sample-how" 2>/dev/null)" in
  fails) echo "sample cannot examine process" >&2; exit 1 ;;
  hangs) exec sleep 600 ;;
  slow) sleep 4 ;;
  half) head -c 400 "$T/sample.txt" > "$4"; exit 0 ;;
esac
cp "$T/sample.txt" "$4"
X
chmod +x "$T/bin/"*
./test/one-file.sh --lib "${CTL:-$PWD/silverctl.sh}" > "$T/lib.sh"
cat > "$T/run.sh" <<'X'
. "$T/lib.sh"
N="${SILVER_HOME%/home}"; N="${N##*/}"; GAME_PAT="^FakeGame-$N-$RUN-x"; GAME_WINDOW_PAT="$GAME_PAT"; GAME_STARTER_PAT="$GAME_PAT"; LAUNCHER_PAT="NoLauncher-$RUN-x"
LIVE_EVERY=2; HANG_CPU="${HANG:-0}"; FREEZE_LIMIT="${LIMIT:-20}"; sleep() { case "$1" in 3|5) /bin/sleep 0.5 ;; *) /bin/sleep "$1" ;; esac; }
# the watcher sleeps 3 s a round. not "command sleep": in a function run with & the mac's bash 3.2 becomes that sleep and the rest is never done
front_pid() { if [ -e "$SILVER_HOME/behind" ]; then echo 1; else game_pid; fi; }
wine_pids_lsof() { cat "$SILVER_HOME/ours" 2>/dev/null || true; }
wine_running() { [ -e "$SILVER_HOME/again" ] || game_up; }; spwin() { :; }; gamewin_now() { return 1; }; mem_guard_check() { return 1; }; wine_mem_sample() { echo "1 1 1 1"; }; wine_orphans_kill() { :; }
gpu_live_start() { :; }; dl_state() { echo done; }; launcher_bg() { :; }; sensors_start() { :; }; keep_awake_on() { :; }; macos_gpu_log() { :; }
eval "$1"
X
PASS=0 FAIL=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
mk() { D="$T/$1"; export HOME="$D/user" SILVER_HOME="$D/home"; P="$SILVER_HOME/playtime"; L="$SILVER_HOME/logs"; mkdir -p "$HOME" "$P" "$L" "$SILVER_HOME/wine"; : > "$L/launcher-1.log"; }
fn() { /bin/bash "$T/run.sh" "$1" 2>&1; }
# the game: a line of the HUD every 0.2 s while the file "draws" is there, frame numbers from 1 like a new process. perl, because a
# shell starts a program for every sleep, and for a moment that one looks like a second game
cat > "$T/game.pl" <<'X'
my ($h, $n) = ($ENV{SILVER_HOME}, 1);
for (1 .. 400) { if (-e "$h/draws" and open my $f, ">>", "$h/logs/launcher-1.log") { print $f "metal-HUD: $n,1,2,16.6,4.0,16.6,4.0\n"; $n += 2 } select undef, undef, undef, 0.2 }
X
game() { ( exec -a "FakeGame-$1-$RUN-x" perl "$T/game.pl" "-Key=$KEY" ) & G=$!; echo $G >> "$D/pids"; disown; }
play() { mk "$1"; touch "$SILVER_HOME/draws"; echo "${2:-}" > "$SILVER_HOME/sample-how"; game "$1"; fn 'cmd_play_watch # play-watch' > "$D/out" & W=$!; sleep 6; }
over() { kill -KILL $G 2>/dev/null; wait $W; }
recs() { ls "$L"/freeze-*"$1".txt 2>/dev/null | wc -l | tr -d ' '; }
after() { sed -n 's/^After: //p' "$L"/freeze-*.txt 2>/dev/null | sed 's/about [0-9]* s/about N s/'; }
incs() { ls "$L/incidents" 2>/dev/null | grep -c "$1.txt\$"; }

echo "== what is in a record"
mk text; ( exec -a "FakeGame-text-$RUN-x" perl -e 'sleep 60' -- "-Key=$KEY" ) & echo $! > "$D/pids"; g=$!; disown
( exec -a "C:\\windows\\winedevice.exe-$RUN" sleep 60 ) & a=$!; ( exec -a "/other/bin/wineserver-$RUN" sleep 60 ) & b=$!; echo $a $b >> "$D/pids"; disown -a; sleep 0.3
echo "$a" > "$SILVER_HOME/ours"
fn 'freeze_save "$(freeze_name auto)" "a test" "$(game_pid)" 100' > "$D/out"; F="$(ls "$L"/freeze-*-auto.txt)"
ok "it says nothing itself" "$(cat "$D/out")" ""
ok "the login key is nowhere" "$(grep -c 'abcDEF' "$F")" 0
ok "the lines with it are hidden whole" "$(grep -c '^<hidden>$' "$F")" 4
ok "no user name in a path" "$(grep -c "/Users/$(id -un)" "$F")" 0
ok "a long function name stays readable" "$(grep -c "2000 $LONG  (in winemac.so)" "$F")" 2
ok "game and our winedevice, not another Wine's wineserver" "$(cut -d' ' -f1 "$SILVER_HOME/sampled" | sort -n | tr '\n' ' ')" "$(printf '%s\n' $g $a | sort -n | tr '\n' ' ')"
ok "mac's app thread first" "$(grep -m1 -A1 '^--- Where the threads of game' "$F" | tail -n 1)" "1x com.apple.main-thread 75%: mach_msg2_trap  (in libsystem_kernel.dylib) < $LONG  (in winemac.so) < start  (in dyld)"
ok "then the game's" "$(sed -n '/^1x GameThread/{p;q;}' "$F")" "1x GameThread 100%: NtWaitForSingleObject  (in ntdll.so) < ?? x2"
ok "threads at the same place are one line" "$(sed -n '/^2x/{p;q;}' "$F")" "2x Worker 100%: __psynch_cvwait  (in libsystem_kernel.dylib) < thread_start  (in libsystem_pthread.dylib)"
ok "nothing left behind" "$(ls -d "${TMPDIR:-/tmp}"/silver-freeze.* 2>/dev/null | wc -l | tr -d ' ')$(ls "$P")" 0
ok "a long token that is no function name stays hidden" "$(echo "x ${LONG}  in y ${LONG}" | fn redact)" "x <blob>  in y <blob>"
for how in fails hangs half; do rm "$L"/freeze-*; echo $how > "$SILVER_HOME/sample-how"; s=$SECONDS
  LIMIT=2 fn 'freeze_save "$(freeze_name auto)" "a test" "$(game_pid)" 100; echo rc=$?' > "$D/out"; ok "sample $how: a record all the same, in time" "$(tail -n 1 "$D/out") $(recs auto) $(grep -c '^Why: a test' "$L"/freeze-*.txt) $([ $((SECONDS - s)) -le 8 ] && echo yes)" "rc=0 1 1 yes"; done
rm "$L"/freeze-*; ok "the game is gone meanwhile" "$(fn 'freeze_save "$(freeze_name auto)" t 99999999; echo rc=$?') $(grep -c 'is gone' "$L"/freeze-*.txt)" "rc=0 1"
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13; do touch -t 2601010$((100 + i)) "$L/freeze-old$i.txt" 2>/dev/null; done; fn 'freeze_save "$(freeze_name auto)" t 99999999' > /dev/null; ok "only the newest ten stay" "$(ls "$L"/freeze-*.txt | wc -l | tr -d ' ')" 10
printf '#!/bin/bash\nexit 1\n' > "$T/bin/mktemp"; chmod +x "$T/bin/mktemp"; ok "no room for it: says it didn't work, no half file" "$(fn 'freeze_save "$LOG_DIR/freeze-x.txt" t 1 || echo rc=$?')$(ls "$L/freeze-x.txt" 2>/dev/null)" "rc=1"; rm "$T/bin/mktemp"
printf '#!/bin/bash\nhead -c 100\nexit 1\n' > "$T/bin/sed"; chmod +x "$T/bin/sed"; ok "masking breaks: nothing is written" "$(fn 'freeze_save "$LOG_DIR/freeze-x.txt" t 1 || echo rc=$?')$(ls "$L/freeze-x.txt" 2>/dev/null)" "rc=1"; rm "$T/bin/sed"
printf '#!/bin/bash\nexit 1\n' > "$T/bin/sed"; chmod +x "$T/bin/sed"; rm -f "$L"/freeze-*; o="$(fn 'freeze_save "$LOG_DIR/freeze-x.txt" t 1; echo not here')"; rm "$T/bin/sed"
ok "the same as the first record ever: what wasn't masked yet is gone too" "$(ls -d "${TMPDIR:-/tmp}"/silver-freeze.* 2>/dev/null | wc -l | tr -d ' ')$(ls "$P")$(echo "$o" | grep -c 'not here')" 00
kill $g $a $b 2>/dev/null

echo "== the whole watcher"
till() { local i; for ((i = 0; i < 300; i++)); do ! eval "$1" || return 0; sleep 0.1; done; }   # up to 30 s, a busy machine is slow
c_froze() { play froze; rm "$SILVER_HOME/draws"; till '[ "$(incs freeze)" = 1 ]'; cp -R "$P" "$D/then"; fn 'cmd_status' | grep '^game_hung' > "$D/hung"; over; }
c_back() { play back; rm "$SILVER_HOME/draws"; till '[ "$(recs auto)" = 1 ]'; touch "$SILVER_HOME/draws"; sleep 5; ls "$P" > "$D/then"; over; }
c_blip() { play blip; rm "$SILVER_HOME/draws"; sleep 1.5; touch "$SILVER_HOME/draws"; sleep 5; over; }
c_behind() { play behind; touch "$SILVER_HOME/behind"; rm "$SILVER_HOME/draws"; sleep 10; over; }
c_looked() { play looked; rm "$SILVER_HOME/draws"; till '[ -e "$P/picture-still" ]'; touch "$SILVER_HOME/behind"; sleep 8; over; }   # goes to the launcher while it's frozen
c_never() { mk never; game never; fn 'cmd_play_watch # play-watch' > "$D/out" & W=$!; sleep 12; over; }                 # no HUD lines at all (safe mode)
c_cpu() { mk cpu; game cpu; HANG=50 fn 'cmd_play_watch # play-watch' > "$D/out" & W=$!; till '[ "$(incs hang)" = 1 ]'; over; }        # the same, and it uses no CPU
c_quit() { play quit; sleep 2; over; }
c_again() { play again; sleep 4; touch "$SILVER_HOME/again"; kill -KILL $G; sleep 1; game again; sleep 9; ls "$P" > "$D/then"; rm "$SILVER_HOME/again"; over; }   # restarts itself, frame numbers start over
c_hangagain() { mk hangagain; game hangagain; HANG=50 fn 'cmd_play_watch # play-watch' > "$D/out" & W=$!; till '[ "$(recs hang)" = 1 ]'; till '[ ! -e "$P/freeze-busy" ]'; touch "$SILVER_HOME/again"; kill -KILL $G; sleep 1; game hangagain; till '[ -n "$(after | grep restarted)" ]'; after > "$D/then"; rm "$SILVER_HOME/again"; over; }   # the old rule found it, then the game restarted itself
c_next() { play next hangs; rm "$SILVER_HOME/draws"; till '[ -e "$P/freeze-busy" ]'; kill -KILL $G; sleep 6; [ -e "$P/freeze-busy" ] && [ ! -e "$P/watch.pid" ] && echo free > "$D/then"; : > "$P/gamewin"; wait $W; ls "$P" > "$D/later"; }   # the next game starts while the last record is still being made
c_stop() { play stop; rm "$SILVER_HOME/draws"; till '[ -e "$P/picture-still" ]'; s=$SECONDS; fn 'wine_pids_lsof() { game_pid; }; cmd_stop' > "$D/stop"; echo $((SECONDS - s)) > "$D/took"; over; }
c_stophang() { play stophang hangs; rm "$SILVER_HOME/draws"; till '[ -e "$P/picture-still" ]'; s=$SECONDS; fn 'wine_pids_lsof() { game_pid; }; cmd_stop' > "$D/stop"; echo $((SECONDS - s)) > "$D/took"; over; }
c_stopfine() { play stopfine; fn 'wine_pids_lsof() { game_pid; }; cmd_stop' > "$D/stop"; over; }
c_report() { play report; fn 'gfx_probe_exe() { false; }; cmd_report' > "$D/report"; over; }
CASES="froze back blip behind looked never cpu quit again hangagain next stop stophang stopfine report"
for c in $CASES; do ( c_$c ) 2>/dev/null & done; wait
at() { mk "$1"; }
at froze; ok "frozen: one record, one report" "$(recs auto) $(incs freeze)" "1 1"
ok "the mark was there meanwhile" "$([ -e "$D/then/picture-still" ] && echo yes)" yes
ok "not called hung, so nothing quits the game" "$(cat "$D/hung")" game_hung=0
ok "how it ended is in it" "$(after)" "the game ended while it stood still"
R="$(ls "$L"/incidents/*.txt)"; ok "the report shows where" "$(grep -c '^1x GameThread 100%: NtWaitForSingleObject' "$R")" 2
ok "near the top too (GitHub links are cut)" "$(grep -n -m1 '^1x GameThread' "$R" | cut -d: -f1 | awk '{ print ($1 < 60) }')" 1
ok "no login key in the report" "$(grep -c 'abcDEF' "$R")" 0
at back; ok "the picture comes back: noted, no report" "$(recs auto) $(incs freeze) $(after)" "1 0 the picture came back after about N s"
ok "and the mark is gone" "$(grep -c picture-still "$D/then")" 0
at blip; ok "a short stop is nothing" "$(recs '')" 0
at behind; ok "not in front: nothing" "$(recs '')" 0
at looked; ok "the player goes to the launcher while it's frozen: still counted" "$(recs auto)" 1
at never; ok "no HUD lines ever: nothing" "$(recs '')" 0
at cpu; ok "no HUD lines, no CPU, silent log: the old rule finds it, one record, one report" "$(recs hang) $(incs hang) $(after)" "1 1 the game ended while it stood still"
at quit; ok "a normal end" "$(recs '') $(incs freeze)" "0 0"
at again; ok "the game restarts itself: its pictures count from the start" "$(recs '') $(grep -c picture-still "$D/then")" "0 0"
at hangagain; ok "found by the old rule, then restarted: the record says so" "$(cat "$D/then")" "the game restarted itself"
at next; ok "a slow record doesn't keep the next game without a watcher" "$(cat "$D/then" 2>/dev/null)" free
ok "and its window mark isn't thrown away" "$(grep -c gamewin "$D/later")" 1
at stop; ok "force quit right after it froze: recorded first" "$(recs stop) $(grep -c '멈춘 곳을 기록' "$D/stop") $([ "$(cat "$D/took")" -le 15 ] && echo quick)" "1 1 quick"
at stophang; ok "sample hangs: the game still gets quit" "$(grep -c '멈춘 곳을 기록' "$D/stop")$(grep -c '모두 껐어요' "$D/stop") $([ "$(cat "$D/took")" -le 25 ] && echo quick)" "11 quick"
at stopfine; ok "force quit of a game that runs: no wait" "$(recs '') $(grep -c '멈춘 곳을 기록' "$D/stop")" "0 0"
at report; ok "a report while it runs has it as well" "$(recs report) $(grep -c '^1x GameThread' "$(sed -n 's/^report=//p' "$D/report")")" "1 2"
if [ -d "$(sed -n 's/^report_zip=//p' "$D/report")" ]; then Z="$(sed -n 's/^report_zip=//p' "$D/report")"; ok "the whole sample is in the zip, without the key" "$(grep -l '=== Full sample of game' "$Z"/logs/freeze-* "$Z"/report/logs/freeze-* 2>/dev/null | wc -l | tr -d ' ') $(grep -r abcDEF "$Z" | wc -l | tr -d ' ')" "1 0"; fi
for c in $CASES; do at $c; ok "$c: the watcher said nothing and left nothing" "$(cat "$D/out")$(ls "$P" | grep -E 'still|busy|^open|watch.pid')$(cat "$L/soft-errors.txt" 2>/dev/null)" ""; done

if [ "$(uname)" = Darwin ]; then
  echo "== the mac's own sample"
  rm "$T/bin/sample"; mk real
  printf '#include <unistd.h>\nvoid stands_still_here(void) { sleep(60); }\nint main(void) { stands_still_here(); return 0; }\n' > "$D/a.c"; cc -O0 -o "$D/a" "$D/a.c"
  ( exec -a "FakeGame-real-$RUN-x" "$D/a" "-Key=$KEY" ) & echo $! > "$D/pids"; sleep 0.5; s=$SECONDS
  fn 'freeze_save "$(freeze_name auto)" "a test" "$(game_pid)" 100'; F="$(ls "$L"/freeze-*-auto.txt)"; echo "    took $((SECONDS - s)) s"; sed '/^=== Full/,$d' "$F" | sed 's/^/    /'
  ok "it names the place" "$(sed '/^=== Full/,$d' "$F" | grep -c '100%: .*stands_still_here  (in a)')" 1
  ok "without the key" "$(grep -c abcDEF "$F")" 0
fi
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]

#!/bin/bash
# Why a game ended badly, in one word, from the flags, Wine's logs and the crash folders it left. The Swift side (core/CrashCause.swift)
# has to answer like the shell side, for whole records and for damaged ones. Temp folders, made up records.
#   test/crash-cause.sh      CORE_FILE=<silvercore>   ROUNDS=<n>   SHELL_ONLY=1 the shell side alone
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$T"' EXIT
SIDES="shell only"
if [ "${SHELL_ONLY:-0}" = 1 ]; then SIDES=shell
elif [ -n "${CORE_FILE:-}" ]; then cp "$CORE_FILE" "$T/silvercore"
elif command -v swiftc >/dev/null 2>&1; then STRICT=1 ./build-core.sh "$T/silvercore" || { echo "FAIL core/ doesn't build"; exit 1; }
elif [ -n "${CI:-}" ] || [ "$(uname)" = Darwin ]; then echo "FAIL no swiftc here"; exit 1
else echo "no swiftc here: the shell side alone, CI runs both"; SIDES=shell; fi
if [ "$(uname)" != Darwin ]; then mkdir -p "$T/bin"   # mac's stat -f
  printf '#!/bin/bash\ncase "$1" in -f%%z) shift; exec /usr/bin/stat -L -c %%s "$@" ;; -f%%m) shift; exec /usr/bin/stat -L -c %%Y "$@" ;; esac; exec /usr/bin/stat "$@"\n' > "$T/bin/stat"
  chmod +x "$T/bin/stat"; PATH="$T/bin:$PATH"
fi
export HOME="$T/user" SILVER_HOME="$T/a home"; H="$SILVER_HOME"; P="$H/playtime"; L="$H/logs"; mkdir -p "$HOME"; unset SILVER_CORE SILVER_UI SILVER_OVERRIDE
G="$H/prefix/drive_c/Games/Silver Palace"; C="$G/SilverPalace/Saved/Crashes"; U="$H/prefix/drive_c/users/me too/AppData/Local/SilverPalace/Saved/Crashes"
./test/one-file.sh --lib > "$T/lib.sh"
PASS=0 FAIL=0
is() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); [ $FAIL -gt 10 ] || printf '  FAIL %s\n    got  %s\n    want %s\n' "$1" "$2" "$3"; fi; }
printf '%s\n' '. "$1"; SELF_DIR="$CORE_DIR"; eval "$2"' > "$T/run.sh"
run() { CORE_DIR="$T" SILVER_CORE="$1" /bin/bash "$T/run.sh" "$T/lib.sh" "$2" 2>&1; }
S=1798000000   # the game started then
both() { local c; for c in $SIDES; do is "$1, $c" "$(run $c "crash_cause ${3:-$S}; echo end")" "${2:+$2$'\n'}end"; done; }   # <name> <word> [start]
fresh() { rm -rf "$H"; mkdir -p "$P" "$L" "$G"; touch "$G/SilverPalaceClient.exe"; echo "game=$G/SilverPalaceClient.exe" > "$H/exes.conf"; }
put() { mkdir -p "$(dirname "$2")"; printf "$3" > "$2"; perl -e 'utime $ARGV[0], $ARGV[0], $ARGV[1]' $((S + $1)) "$2"; }   # <seconds after the start> <file> <text>
crash() { put 90 "$L/crash-1.txt" "$1"; echo "$((S + 100)) $L/crash-1.txt" > "$P/crash"; }
RT='x [D3DMetal:FATAL] Unknown geometry type 2\n'

fresh; both "nothing left" ""; both "no start" "" ""; both "not a time" "" x5; both "two times that ran together" "" "$S$S"
crash 'macOS crash report: wine.ips\n'; both "wine died" wine; both "that was an older game" "" $((S + 101))
crash 'Unreal crash folder: UE\nErrorMessage: Fatal error\n'; both "the game died" game
crash 'macOS crash report: x\nerrormessage: Ran OUT OF Video Memory\n'; both "out of memory" oom
crash 'Note: out of memory\n'; both "only the error message counts" game
rm "$L/crash-1.txt"; both "its record is gone" game
for f in stopped gpu-crash auto-quit mem-quit; do echo "$((S + 5)) x" > "$P/$f"; both "$f says so itself" ""; echo "$((S - 5))" > "$P/$f"; both "$f of an older game" game; rm "$P/$f"; done
echo "$((S + 5))" > "$P/stopped"; put 5 "$P/gpu-live.log" "$RT"; both "ray tracing, closed by hand" rt
fresh; put 50 "$L/launcher-1.log" "old $RT"; both "in a log of Wine" rt
printf '%s\t%s\n' "$(wc -c < "$L/launcher-1.log" | tr -d ' ')" "$L/launcher-1.log" > "$P/gpu-log-marks"; both "it was there before the start" ""
printf '%s\t%s\n' 9999 "$L/launcher-1.log" > "$P/gpu-log-marks"; both "the log started over" rt
put -50 "$L/launcher-1.log" "$RT"; rm "$P/gpu-log-marks"; both "a log of an older game" ""
{ printf "$RT"; for i in $(seq 25); do echo "kIOGPUCommandBufferCallbackErrorTimeout $i"; done; } > "$L/launcher-1.log"; both "only the last 20 lines count" ""
fresh; put 9 "$L/launcher-2.log.tail-b" "$RT"; both "in the tail of a log" rt; mv "$L/launcher-2.log.tail-b" "$L/launcher-2.log.tail-c"; both "no log of ours" ""
fresh; put 9 "$L/gpu-crash-1.txt" "a\n$RT"; both "in the launcher's own record" rt; put -9 "$L/gpu-crash-1.txt" "$RT"; both "an older one" ""
fresh; put 9 "$C/UE-1/CrashContext.runtime-xml" '\377\376C\0r\0e\0a\0t\0e\0S\0t\0a\0t\0e\0O\0b\0j\0e\0c\0t\0\n\0'; both "Unreal's own, in UTF-16" rt
fresh; put 9 "$U/UE 2/CrashContext.runtime-xml" '<x>CreateStateObject</x>\r\n'; both "in the user's folder" rt; put 9 "$U/UE 2/CrashContext.runtime-xml" '<x>CreateState</x>'; both "something else" ""

round() { # <n>  the same every time
  local c; fresh; perl -e 'use File::Path; use File::Basename; srand($ARGV[0]); my ($P, $L, $C, $U, $S) = @ARGV[1 .. 5];
    my @t = ("[D3DMetal] Unknown geometry type 1", "kIOGPUCommandBufferCallbackErrorTimeout", "ErrorMessage: E_OUTOFMEMORY", "ErrorMessage: x", "macOS crash report: a", "CreateStateObject", "Unknown geometry", "", "\xff\0Unknown geometry type", "x" x 420 . "[D3DMetal] Unknown geometry type");
    my @when = (-500, -1, 0, 1, 60);
    for my $f ("$P/gpu-live.log", "$L/launcher-1.log", "$L/launcher-2.log", "$L/launcher-2.log.tail-a", "$L/play-1.log", "$L/play-1.txt", "$L/gpu-crash-7.txt", "$L/crash-9.txt", "$C/a/CrashContext.runtime-xml", "$U/b c/CrashContext.runtime-xml") {
      next if rand() < .6; mkpath(dirname($f)); open(my $h, ">", $f); my $n = 1 + int(rand(4)); print $h map { $t[rand() < .7 ? 1 + rand(7) : rand @t] . (rand() < .2 ? "\r\n" : "\n") } 1 .. $n; close $h; my $w = $S + $when[rand @when]; utime $w, $w, $f; }
    for my $f ("crash", "stopped", "gpu-crash", "auto-quit", "mem-quit") { next if rand() < ($f eq "crash" ? .2 : .85); open(my $h, ">", "$P/$f"); print $h (($S - 3, $S, $S + 9, "", "x", "1234567890123", " " . ($S + 1))[rand 7], " $L/crash-9.txt\n") }
    if (rand() < .5) { open(my $h, ">", "$P/gpu-log-marks"); print $h ((0, 10, 30, 99999, "x", "")[rand 6], "\t$_\n") for map { "$L/$_" } qw(launcher-1.log play-1.log launcher-2.log launcher-1.log) }' "$1" "$P" "$L" "$C" "$U" "$S"
  for c in $SIDES; do run $c "crash_cause $S; echo end" > "$T/r.$c"; is "made up records $1, $c" "$(cat "$T/r.$c")" "$(cat "$T/r.shell")"; done; head -n 1 "$T/r.shell" >> "$T/words"
}
for ((r = 1; r <= ${ROUNDS:-100}; r++)); do round $r; done
[ "${ROUNDS:-100}" -lt 100 ] || is "all kinds came up" "$(sort -u "$T/words" | tr '\n' ' ')" "end game oom rt wine "
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]

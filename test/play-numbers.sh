#!/bin/bash
# The numbers made from what was written down while a game ran: fps, power, heat, memory, play time, the comparison of games and the
# sentences in a problem report. The Swift side (core/Performance.swift) has to answer like the shell side, for whole records and
# for damaged ones. Temp folders, made up records.
#   test/play-numbers.sh      CORE_FILE=<silvercore>   ROUNDS=<n>   SHELL_ONLY=1 the shell side alone
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$T"' EXIT
SIDES="shell only"
if [ "${SHELL_ONLY:-0}" = 1 ]; then SIDES=shell
elif [ -n "${CORE_FILE:-}" ]; then cp "$CORE_FILE" "$T/silvercore"
elif command -v swiftc >/dev/null 2>&1; then STRICT=1 ./build-core.sh "$T/silvercore" || { echo "FAIL core/ doesn't build"; exit 1; }
elif [ -n "${CI:-}" ] || [ "$(uname)" = Darwin ]; then echo "FAIL no swiftc here"; exit 1
else echo "no swiftc here: the shell side alone, CI runs both"; SIDES=shell; fi
export HOME="$T/user" SILVER_HOME="$T/a home"; P="$SILVER_HOME/playtime"; mkdir -p "$HOME" "$P"; unset SILVER_CORE SILVER_UI SILVER_OVERRIDE SILVER_SAFE
./test/one-file.sh --lib > "$T/lib.sh"
PASS=0 FAIL=0
is() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); [ $FAIL -gt 10 ] || printf '  FAIL %s\n    got  %s\n    want %s\n' "$1" "$2" "$3"; fi; }
RUN='. "$1"; SELF_DIR="$CORE_DIR"; game_up() { return 1; }; play_close_stale() { :; }; if [ -n "${AT:-}" ]; then date() { case "$*" in +%s) echo "$AT" ;; *) command date "$@" ;; esac; }; fi; eval "$2"'
run() { CORE_DIR="$T" SILVER_CORE="$1" /bin/bash -c "$RUN" _ "$T/lib.sh" "$2" 2>&1; }
ALL='echo "- hud"; hud_fps "$PLAY_DIR/hud" 0 -1; hud_fps "$PLAY_DIR/hud" 300 -1; hud_fps "$PLAY_DIR/hud" 0 500; hud_fps "$PLAY_DIR/hud" 999999 7; hud_fps "$PLAY_DIR/none" 0 7
  echo "- sensors"; sensors_since 0; sensors_since 1798000300; echo "- history"; fps_history_add; tail -n 1 "$FPS_HISTORY" 2>/dev/null
  echo "- stats"; session_stats_line "$PERF_SERIES" 1798000000; SILVER_SAFE=1 session_stats_line "$PERF_SERIES" 5; echo "- compare"; cmd_compare; echo "- report"; perf_summary "$PERF_SERIES" 5; perf_report; echo "- time"; cmd_playtime'
rm -f "${P:?}"/*; run shell "$ALL" > "$T/a"; for core in $SIDES; do rm -f "${P:?}"/*; is "no records at all, $core" "$(run $core "$ALL")" "$(cat "$T/a")"; done

records() { # <round>  records with a word here and there that doesn't belong. the same ones every time
  rm -f "${P:?}"/*
  perl -e '
    my ($round, $dir, $now) = @ARGV; srand($round); my $bad = $round % 3 ? 0 : .04;
    my @odd = ("-", "", "x", "-5", "1.5", "007", "12abc", "1e2", "\xff", "0", "99999999999", ".", "a b");
    sub w { rand() < $bad ? $odd[rand @odd] : $_[0] }
    sub out { my $n = shift; open(my $h, ">", "$dir/$n"); print $h @_ }
    my @p = ("# 2026-12-30 10:00 +0900 engine=" . w("d3dmetal") . " dx=12 metalfx=1 runtime=sp17 game=1.0 d3dmetal=4.0\n", (rand() < .8 ? "# in game: resolution " . w("3456") . "x2234, frame limit 120\n" : "# in game: game settings file not found\n"));
    @p = () if rand() < .1; my $sensors = rand() < .7;
    for my $m (1 .. int(rand(40))) { my $ph = $m < 3 ? 0 : $m < 9 ? 1 : 2; my $hud = rand() < .8;
      push @p, join(" ", $m, "10:" . (10 + $m), w($ph), w(rand() < .8 ? "y" : "n"), w(int(rand(16000))), w(int(rand(900))), $hud ? (w(int(rand(120))), w(int(rand(60))), w(sprintf("%.1f", rand(20)))) : ("-", "-", "-"),
        $sensors ? map({ rand() < .2 ? "-" : w(sprintf("%.1f", rand(99))) } 1 .. 4) : ()) . (rand() < $bad ? " \r\n" : "\n") }
    out("perf-series", @p); chop $p[-1] if @p;
    my $f = 1; my @h = map { my $k = 1 + int(rand(9)); my $s = $round % 4 ? 1 : .001; my $l = "wine: something, else 1,2,3\n" x rand(3) . "pre metal-HUD: " . w($f) . ",1,2," . join(",", map { w(sprintf("%.6g", $s * (5 + rand(30)))) . "," . w(sprintf("%.6g", $s * rand(9))) } 1 .. $k) . (rand() < .2 ? ",3" : "") . (rand() < .1 ? "\r\n" : "\n"); $f += $k; $l } 1 .. int(rand(60));
    chop $h[-1] if @h && rand() < .3; out("hud", @h);
    out("sensors-series", map { join(" ", w(1798000000 + $_ * 10), map { rand() < .2 ? "-" : w(sprintf("%.1f", rand(99))) } 1 .. 4) . "\n" } 1 .. int(rand(60)));
    out("session-stats", map { join("|", w(1798000000 + int(rand(9)) * 100), (qw(sp16 sp17))[rand 2], (qw(d3dmetal dxmt))[rand 2], "12", "4.0", (qw(3456x2234 -))[rand 2], w(int(rand(50))), w(int(rand(120))), w(int(rand(60))), w(int(rand(16000))), w(int(rand(17000))), w(int(rand(900))), 0) . "\n" } 1 .. int(rand(45))) if rand() < .9;
    out("sessions.log", map { my $a = $now - int(rand(900000)); (rand() < $bad ? "$a$now" : w($a)) . " " . (rand() < $bad ? "${now}1" : w($a + int(rand(9000)))) . (rand() < .2 ? " " . w("slept") : "") . "\n" } 1 .. int(rand(20)));
    out("fps-history", map { join(" ", $now, w(int(rand(120))), w(int(rand(60))), w(int(rand(90))), rand() < .7 ? map({ rand() < .3 ? "-" : w(sprintf("%.1f", rand(90))) } 1 .. 4) : ()) . "\n" } 1 .. int(rand(9))) if rand() < .9;
    out("open", ($now - 500) . " " . $now . (rand() < .5 ? " " . w($now - 100) . (rand() < .3 ? " " . w("x") : "") : "") . "\n") if rand() < .3;' "$1" "$P" "$NOW"
}
NOW="$(date +%s)"
one() { # <round>
  local core
  for core in $SIDES; do records "$1"; find "$P" -type f -exec touch -t 202612300100 {} +; AT="$NOW" run $core "$ALL" > "$T/$1.$core"; done
  for core in $SIDES; do cmp -s "$T/$1.shell" "$T/$1.$core" || { echo "round $1, $core:"; diff "$T/$1.shell" "$T/$1.$core" | head -6; }; done > "$T/$1.diff"
}
for ((r = 1; r <= ${ROUNDS:-100}; r++)); do one $r; is "made up records $r" "$(cat "$T/$r.diff")" ""; done
is "they aren't empty" "$([ "$(cat "$T"/*.shell | grep -c '^cmp=')" -gt "${ROUNDS:-100}" ] && echo yes)" yes

rm -f "${P:?}"/*
printf '# 2026-12-30 10:00 +0900 engine=dxmt dx=11 runtime=sp17 d3dmetal=-\n# in game: resolution 1920x1080, frame limit 60\n1 10:01 0 y 1024 50 - - -\n2 10:02 2 y 2048 100 60 40 8.0 5.0 - 60 70\n3 10:03 2 y 4096 200 50 30 10.0 6.0 - 65 -\n4 10:04 2 n 9999 300 10 1 1.0\n' > "$P/perf-series"
printf '1 1,2,3\nmetal-HUD: 1,0,0,10,5,30,5\nmetal-HUD: 3,0,0,20,8\n' > "$P/hud"; printf '100 5.0 1.0 50 60\n200 7.0 - 55 -\n' > "$P/sensors-series"
for core in $SIDES; do
  is "$core: fps from the HUD's lines" "$(run $core 'hud_fps "$PLAY_DIR/hud" 0 -1; hud_fps "$PLAY_DIR/hud" 0 2; hud_fps "$PLAY_DIR/hud" 0 3' | tr '\n' ',')" "50 50 6.0 3,50 50 8.0 3,- - - 3,"
  is "$core: sensors" "$(run $core 'sensors_since 1; sensors_since 100; sensors_since 200' | tr '\n' ',')" "6.0 1.0 55 60,7.0 - 55 -,- - - -,"
  is "$core: a game in the comparison" "$(run $core 'session_stats_line "$PERF_SERIES" 9')" "9|sp17|dxmt|11|-|1920x1080|2|55|35|3072|4096|150|0"
  is "$core: a game in the averages" "$(run $core 'fps_history_lines; core_fact x y; core_answer fps-history fps_history_lines' | uniq)" "55 30 2 5.5 - 65 70"
  is "$core: a game in words" "$(run $core 'perf_summary "$PERF_SERIES" 5' | tail -n 1)" "After that (playing: field, combat): 3 min, game memory avg 5.3 GB, peak 9.8 GB, CPU avg 200% (100% = one core), power avg CPU 5.5 W GPU ? W, hottest CPU 65 C GPU 70 C, FPS avg 55, lowest second 30, GPU 9.0 ms a frame (2 min in front with Metal HUD)"
done
printf '%s\n' "1000 1600 slept" "9000 9300" > "$P/sessions.log"; echo "$((NOW - 9000)) $NOW $((NOW - 50))" > "$P/open"
for core in $SIDES; do is "$core: the mac slept with the game open: not play time, and still one game" "$(AT="$NOW" run $core cmd_playtime | sed -n 's/^playtime_\(total\|sessions\|last\)=//p' | tr '\n' ',')" "950,2,$NOW 50,"; done
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]

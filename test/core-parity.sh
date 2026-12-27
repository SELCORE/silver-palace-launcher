#!/bin/bash
# The Swift side (core/) and the shell side of silverctl have to give the same answer, line for line, before Swift may take
# a command over. Runs both on many fake homes: normal ones, odd ones, and ones with damaged record files.
# Temp folders, fake processes, no Wine, no game.
#   test/core-parity.sh        ROUNDS=<n> homes with random damage (default 80), SEED=<n> to repeat a run
#   QUIET=1                    no fake processes: for a mac where the real launcher may be open
#   CORE_FILE=<silvercore>     test this one instead of building it
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
if [ -z "${CORE_FILE:-}" ] && ! command -v swiftc >/dev/null 2>&1; then
  if [ -n "${CI:-}" ] || [ "$(uname)" = Darwin ]; then echo "FAIL no swiftc here"; exit 1; fi
  echo "skipped: no swiftc here, CI runs it"; exit 0
fi
ROUNDS="${ROUNDS:-80}"; SEED="${SEED:-$(date +%s)}"
T="$(cd "$(mktemp -d)" && pwd -P)"; PIDS=""
trap 'quit; rm -rf "$T"' EXIT
quit() { [ -z "$PIDS" ] || { kill $PIDS 2>/dev/null; wait $PIDS 2>/dev/null; }; PIDS=""; }
export HOME="$T/user" SILVER_HOME="$T/home" PATH="$T/bin:$PATH"; mkdir -p "$HOME" "$T/bin" "$T/app"
unset SILVER_CORE SILVER_OVERRIDE SILVER_UI
cp silverctl.sh "$T/app/"; cp -R silverctl "$T/app/"; CTL="$T/app/silverctl.sh"; CORE="$T/app/silvercore"
if [ -n "${CORE_FILE:-}" ]; then cp "$CORE_FILE" "$CORE"
else STRICT=1 ./build-core.sh "$CORE" || { echo "FAIL core/ doesn't build"; exit 1; }; fi
if [ "$(uname)" != Darwin ]; then
  printf '#!/bin/bash\n[ "$1" = -f%%z ] && { shift; exec /usr/bin/stat -c %%s "$@"; }; [ "$1" = -f%%m ] && { shift; exec /usr/bin/stat -c %%Y "$@"; }; exec /usr/bin/stat "$@"\n' > "$T/bin/stat"
  printf '#!/bin/bash\nprintf "ProductName:\\t\\tmacOS\\nProductVersion:\\t\\t27.0.1\\nBuildVersion:\\t\\t26A100\\n"\n' > "$T/bin/sw_vers"
  printf '#!/bin/bash\n[ "$2" = hw.memsize ] && echo 17179869184\n' > "$T/bin/sysctl"
  chmod +x "$T/bin/"*
fi
H="$SILVER_HOME"; W="$H/wine"; G="$H/prefix/drive_c/Games/SilverPalace"; P="$H/playtime"; NOW="$(date +%s)"
NAME="$(sed -n 's/^RUNTIME_NAME="\(.*\)"/\1/p' silverctl/config.sh)"
PASS=0 FAIL=0
good() { PASS=$((PASS + 1)); }
bad() { FAIL=$((FAIL + 1)); echo "  FAIL $1"; }
fake() { ( exec -a "$1" sleep 300 ) & PIDS="$PIDS $!"; }
home() {
  rm -rf "$H" "$T/real"; mkdir -p "$W/bin" "$H/cache" "$H/logs/incidents" "$P" "$H/engines/d3dmetal/external/D3DMetal.framework" "$G/SilverPalace/Saved/Version" "$H/prefix/drive_c/windows/system32"
  echo "$NAME" > "$W/.silver-runtime"; echo d3dmetal > "$W/.silver-engine"; echo ace=builtin > "$W/.silver-wine"; echo 4.0b4 > "$H/engines/d3dmetal/VERSION"
  printf '#!/bin/bash\nexit 0\n' > "$W/bin/wine"; cp "$W/bin/wine" "$W/bin/wineserver"; chmod +x "$W/bin/"*
  printf 'WINE REGISTRY Version 2\n' > "$H/prefix/system.reg"; cp "$H/prefix/system.reg" "$H/prefix/user.reg"; echo x > "$H/prefix/drive_c/windows/system32/kernel32.dll"
  echo x > "$G/SilverPalaceClient.exe"; echo x > "$G/Launcher.exe"; echo 1.0.1.13 > "$G/SilverPalace/Saved/Version/Version.txt"
  printf 'game=%s\nlauncher=%s\n' "$G/SilverPalaceClient.exe" "$G/Launcher.exe" > "$H/exes.conf"
  printf 'engine=d3dmetal\nmetalfx=1\nbg_fps=30\n' > "$H/settings.conf"; echo "$((NOW - 99999)) 0" > "$H/.metal4-reset"
}
# both sides see the same moment and the same facts: compare mode runs the two in one command and writes down what differs
same() { # <state>
  local c log="$H/logs/core-diff.log"
  rm -f "$log"
  for c in status settings; do
    SILVER_CORE=compare /bin/bash "$CTL" "$c" > "$T/out" 2> "$T/err" || { bad "$1, $c: stopped with an error: $(head -2 "$T/err")"; continue; }
    [ ! -s "$T/err" ] || { bad "$1, $c: $(head -2 "$T/err")"; continue; }
    if [ -f "$log" ]; then bad "$1, $c"; head -"${LINES_SHOWN:-8}" "$log" | cat -v; rm -f "$log"; else good; fi
  done
}

echo "== both sides on fake homes"
home; same "installed, nothing running"
for c in status settings; do
  SILVER_CORE=only /bin/bash "$CTL" $c > "$T/a" 2>&1; rc=$?; /bin/bash "$CTL" $c > "$T/b" 2>&1
  if [ $rc = 0 ] && [ "$(wc -l < "$T/a")" -gt 40 ] && cmp -s "$T/a" "$T/b"; then good; else bad "Swift alone, $c: exit $rc"; diff "$T/a" "$T/b" | head -5; fi
done
rm -rf "$H"; mkdir -p "$H"; same "empty folder"
rm -rf "$H"; same "no folder"
home; printf 'engine=dxmt\nvram_cap=1\n' > "$H/settings.conf"; echo dxmt > "$W/.silver-engine"; same "DXMT chosen"; : > "$H/.engine-auto"; same "DXMT, the launcher's choice"
home; printf 'engine=d3dmetal\nengine=dxmt\nvram_cap=1\nmetalfx\nretina=\nproxy=a=b=c\nextra_args= -x  y \nlow' > "$H/settings.conf"; same "odd settings file"
SILVER_OVERRIDE="metal4=0 raytracing=1 env_vars= engine=dxmt engine=x" same "settings for one game"
home; rm -rf "$H/engines"; same "no D3DMetal"
home; printf 'ace=builtin\narch=arm64\n' > "$W/.silver-wine"; echo runtime_flavor=arm64 > "$H/settings.conf"; same "arm64 Wine"
home; echo runtime_flavor=lite > "$H/settings.conf"; same "lite asked, standard installed"
home; echo silver-wine-old > "$W/.silver-runtime"; same "older Wine"; echo "$NAME" > "$H/.runtime-hold"; same "newer Wine put off"
home; : > "$W/.silver-custom"; echo mine > "$W/.silver-runtime"; same "own Wine"
home; mkdir -p "$H/wine-previous/bin"; cp "$W/bin/wine" "$H/wine-previous/bin/"; echo old > "$H/wine-previous/.silver-runtime"; echo 1 > "$H/.runtime-updated"; same "previous Wine"
echo old-lite > "$H/wine-previous/.silver-runtime"; same "previous Wine of another kind"; echo "$NAME" > "$H/wine-previous/.silver-runtime"; same "previous Wine, same version"; : > "$H/wine-previous/.silver-runtime"; same "previous Wine without a name"
home; rm -rf "$W"; same "no Wine"
home; rm -rf "$H/prefix"; same "no Windows folder"
home; : > "$H/prefix/drive_c/windows/system32/kernel32.dll"; same "empty kernel32.dll"
home; echo garbage > "$H/prefix/system.reg"; same "broken registry"; printf 'x\nWINE REGISTRY Version 2\n' > "$H/prefix/system.reg"; same "registry with a line in front"
printf '%080d\nWINE REGISTRY Version 2\n' 0 > "$H/prefix/system.reg"; same "registry, header too late"; rm "$H/prefix/system.reg"; same "one registry file missing"
home; : > "$H/.prefix-bring-back"; same "Windows folder half made"; home; : > "$H/prefix/.silver-broken"; same "Windows folder marked broken"
home; rm -f "$H/exes.conf"; same "exe list missing"; : > "$H/exes.conf"; same "exe list empty"
home; printf 'manual=1\ngame=/a\ngame=/b\nlauncher' > "$H/exes.conf"; same "exe list by hand, twice, no last newline"
home; for f in low-spec.saved .launcher-paused .safe-run engines/d3dmetal/.chosen playtime/hung playtime/game-mode-forced; do : > "$H/$f"; done; same "flags"
home; echo z > "$H/logs/incidents/report-20261224-101010-hang.zip"; echo z > "$H/logs/incidents/report-20261223-101010-gpu-stall.zip"; touch -t 202612231010 "$H/logs/incidents/report-20261223-101010-gpu-stall.zip"; same "incidents"
rm "$H"/logs/incidents/*hang.zip; same "older incident only"; echo z > "$H/logs/incidents/report-x.zip"; same "incident with a short name"
home; for f in "$W/.silver-runtime" "$W/.silver-engine" "$W/.silver-wine" "$H/settings.conf"; do perl -pi -e 's/\n/\r\n/' "$f"; done; same "Windows line ends"
home; chmod 000 "$H/settings.conf" "$W/.silver-runtime"; same "files that can't be read"; chmod 644 "$H/settings.conf" "$W/.silver-runtime"
home; mkdir -p "$H/snapshots/20261220-101010-auto/windows/system32"; echo x > "$H/snapshots/20261220-101010-auto/windows/system32/kernel32.dll"; printf 'when=%s\ngame=1.0\nwine=old\narch=x86_64\nok=1\n' "$NOW" > "$H/snapshots/20261220-101010-auto/meta"; same "a snapshot"
home; mv "$H" "$T/real"; ln -s "$T/real" "$H"; same "data folder moved"; rm "$H"

# every record file gets words that are nearly right: times from now and long ago, signs, decimals, letters, missing words,
# missing line ends, blanks in front, bytes that are not text
damage() { # <round>
  perl -e '
    my ($seed, $now, $home) = @ARGV; srand($seed);
    my @w = ($now, $now - 3, $now - 20, $now - 45, $now - 500, $now - 4000, $now - 90000, $now - 86400 * 13, $now - 86400 * 15, 0, 1, 1, 0, 60, 118, 45.5, "-", "-1", "007", "ok", "bad", "building", "settled",
             "gpu", "raytracing", "x", "1.", ".5", "1.2.3", "12abc", "1e3", "a=b", "\xed\x95\x9c", "\xff\xfe", "\$(id)", "*", "%s", "\\n");
    my @files = qw(open hung gpu-stall auto-quit mem-quit mem-low gpu-crash gpu-hangs crash crash-cause bad-ends shader-prep live sessions.log fps-history);
    my $line = sub { my $n = int(rand(10)); my $s = join((rand() < .9 ? " " : "\t"), map { $w[int(rand(@w))] } 1 .. $n); $s = " $s" if rand() < .05; $s .= " " if rand() < .05; $s .= "\r" if rand() < .03; $s };
    my $good = sub { my ($f) = @_; my $t = $w[int(rand(8))];
      return "$t building 1000 " . int(rand(500)) . " -5 1" if $f eq "shader-prep"; return "$t 118 3500 71 65" if $f eq "live";
      return ($now - int(rand(900000))) . " " . ($now - int(rand(500000))) if $f eq "sessions.log";
      return "$t " . int(rand(120)) . " " . int(rand(60)) . " " . int(rand(90)) . " " . (rand() < .3 ? "-" : sprintf("%.1f", rand(40))) . " " . sprintf("%.1f", rand(40)) . " 80 " . (rand() < .3 ? "-" : 71) if $f eq "fps-history";
      "$t gpu 1" };
    for my $f ((map { "playtime/$_" } @files), ".safe-result", ".rec-fps", ".metal4-reset", ".runtime-updated") {
      unlink "$home/$f"; next if rand() < .15;
      (my $b = $f) =~ s/.*\///; my $k = $b =~ /sessions|history|hangs|ends|cause/ ? int(rand(9)) : 1 + int(rand(2));
      my $s = join("\n", map { rand() < .5 ? $good->($b) : $line->() } 1 .. $k); $s .= "\n" if rand() < .85;
      open(my $o, ">", "$home/$f") or die; print $o $s; close $o;
    }' "$1" "$(date +%s)" "$H"
}
echo "== damaged record files, nothing running (SEED=$SEED)"
home; for ((i = 0; i < ROUNDS / 2; i++)); do damage $((SEED + i)); same "damage $((SEED + i))"; done
if [ "${QUIET:-0}" != 1 ]; then
  echo "== the game is running"
  fake "$W/bin/wineserver"; fake 'C:\Games\SilverPalace\SilverPalaceClient-Win64-Shipping.exe -x'
  ( exec -a play-watch sleep 300 ) & w=$!; PIDS="$PIDS $w"; sleep 0.3
  home; echo $w > "$P/watch.pid"; same "game running"
  for ((i = ROUNDS / 2; i < ROUNDS; i++)); do damage $((SEED + i)); same "game running, damage $((SEED + i))"; done
  quit; sleep 0.3
  home; fake 'C:\x\SilverPalaceLauncherGlobal.exe'; fake "$W/bin/wineserver"; sleep 0.3; same "launcher kept ready"; quit; sleep 0.3
fi

echo "== a Swift side that is gone, broken or from another version: the shell answers, whole"
home; /bin/bash "$CTL" settings > "$T/want"; mv "$CORE" "$T/core.good"
answers() { if SILVER_CORE=swift /bin/bash "$CTL" settings > "$T/out" 2>&1 && cmp -s "$T/want" "$T/out"; then good; else bad "$1: $(diff "$T/want" "$T/out" | head -3)"; fi; }
stand_in() { rm -f "$CORE"; printf '%s\n' "$1" > "$CORE"; chmod +x "$CORE"; }
answers "no silvercore"
stand_in 'exit 1'; answers "damaged silvercore"
stand_in '#!/bin/bash
kill -SEGV $$'; answers "silvercore crashes"
rm -f "$CORE"; cp "$T/core.good" "$CORE"
perl -pi -e 's/^CORE_CONTRACT=1/CORE_CONTRACT=99/' "$T/app/silverctl/core.sh"; answers "an older script with a newer silvercore"
if SILVER_CORE=only /bin/bash "$CTL" settings > "$T/out" 2>&1; then bad "silvercore took facts from another version"; else good; fi
cp silverctl/core.sh "$T/app/silverctl/"
echo swift > "$H/.core"; answers "turned on by the .core file"; rm "$H/.core"
echo "== the comparison itself notices a wrong answer"
stand_in '#!/bin/bash
echo engine=wrong'; SILVER_CORE=compare /bin/bash "$CTL" settings > "$T/out" 2>&1
if cmp -s "$T/want" "$T/out" && grep -q '^> engine=wrong' "$H/logs/core-diff.log"; then good; else bad "a wrong answer went unnoticed, or was shown"; fi
rm -f "$CORE"; cp "$T/core.good" "$CORE"

ms() { perl -MTime::HiRes=time -e 'printf "%d\n", time * 1000'; }
for c in status settings; do for m in shell swift shell swift; do
  t="$(ms)"; for ((i = 0; i < 15; i++)); do SILVER_CORE=$m /bin/bash "$CTL" $c >/dev/null 2>&1; done; echo "  $c $m: $(( ($(ms) - t) / 15 )) ms"
done; done
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]

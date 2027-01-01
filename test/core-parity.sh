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
# status closes a play that nobody closed and judges it in the background. compare mode asks Swift first and the shell a moment
# later, so on a busy mac one read bad-ends before that and the other after it. here it is done before anybody looks
perl -0pi -e 's/(rm -f "\$GPUSTALL_FLAG" \) >\/dev\/null 2>&1) &\n/$1\n/' "$T/app/silverctl/play-watch.sh"
if [ "$(diff silverctl/play-watch.sh "$T/app/silverctl/play-watch.sh" | grep -c '^>')" != 1 ]; then echo "FAIL play_close_stale looks different now, change the line above"; exit 1; fi
if [ -n "${CORE_FILE:-}" ]; then cp "$CORE_FILE" "$CORE"
else STRICT=1 ./build-core.sh "$CORE" || { echo "FAIL core/ doesn't build"; exit 1; }; fi
if [ "$(uname)" != Darwin ]; then
  printf '#!/bin/bash\n[ "$1" = -f%%z ] && { shift; exec /usr/bin/stat -c %%s "$@"; }; [ "$1" = -f%%m ] && { shift; exec /usr/bin/stat -c %%Y "$@"; }; exec /usr/bin/stat "$@"\n' > "$T/bin/stat"
  printf '#!/bin/bash\nprintf "ProductName:\\t\\tmacOS\\nProductVersion:\\t\\t27.0.1\\nBuildVersion:\\t\\t26A100\\n"\n' > "$T/bin/sw_vers"
  printf '#!/bin/bash\n[ "$2" = hw.memsize ] && echo 17179869184\n' > "$T/bin/sysctl"
  chmod +x "$T/bin/"*
fi
# the lock around settings.conf is a mkdir that only one of many can win. A mac's mkdir keeps to that. The one in ubuntu 26.04
# (uutils) didn't look like it: eight settings at once lost one on the runner, never with the GNU one. So count, and use GNU's.
two_in() { # <mkdir>  how often more than one of 6 made the same folder, out of 150
  local r p ps twice=0
  for ((r = 0; r < 150; r++)); do ps=""; rm -rf "$T/lk" "$T"/won.*; for p in 1 2 3 4 5 6; do { "$1" "$T/lk" 2>/dev/null && : > "$T/won.$p"; } & ps="$ps $!"; done; wait $ps; set -- "$1" "$T"/won.*; [ $# -le 2 ] || twice=$((twice + 1)); done
  echo "$twice"
}
if mkdir --version 2>/dev/null | grep uutils >/dev/null; then
  echo "  uutils mkdir let two in $(two_in "$(command -v mkdir)") times of 150"
  if command -v gnumkdir >/dev/null; then echo "  gnumkdir: $(two_in "$(command -v gnumkdir)") times"; ln -s "$(command -v gnumkdir)" "$T/bin/mkdir"; hash -r; fi
else echo "  mkdir let two in $(two_in "$(command -v mkdir)") times of 150"; fi
# lsof as the download check asks for it answers from a file ("hangs" in it: never). every other question goes to the real one
export LSOF_SAYS="$T/lsof.says"
cat > "$T/bin/lsof" <<'L'
#!/bin/bash
case " $* " in *" -Fa "*|*" -Ftn "*) grep -q hangs "$LSOF_SAYS" 2>/dev/null && sleep 60; cat "$LSOF_SAYS" 2>/dev/null; exit 0 ;; esac
for f in /usr/sbin/lsof /usr/bin/lsof; do [ ! -x "$f" ] || exec "$f" "$@"; done; exit 1
L
chmod +x "$T/bin/lsof"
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
same() { # <state> [commands]
  local c log="$H/logs/core-diff.log"
  rm -f "$log"
  for c in ${2:-status settings download-status}; do
    SILVER_CORE=compare /bin/bash "$CTL" "$c" > "$T/out" 2> "$T/err" || { bad "$1, $c: stopped with an error: $(head -2 "$T/err")"; continue; }
    [ ! -s "$T/err" ] || { bad "$1, $c: $(head -2 "$T/err")"; continue; }
    if [ -f "$log" ]; then bad "$1, $c"; head -"${LINES_SHOWN:-8}" "$log" | cat -v; rm -f "$log"; else good; fi
  done
}

echo "== both sides on fake homes"
home; same "installed, nothing running"
for c in status settings download-status; do
  SILVER_CORE=only /bin/bash "$CTL" $c > "$T/a" 2>&1; rc=$?; /bin/bash "$CTL" $c > "$T/b" 2>&1
  if [ $rc = 0 ] && [ "$(wc -l < "$T/a")" -gt 9 ] && cmp -s "$T/a" "$T/b"; then good; else bad "Swift alone, $c: exit $rc"; diff "$T/a" "$T/b" | head -5; fi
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
    my @files = qw(open hung gpu-stall auto-quit mem-quit mem-low mem-big gpu-crash gpu-hangs crash crash-cause bad-ends shader-prep live sessions.log fps-history);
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
home; for f in open auto-quit mem-quit mem-low mem-big gpu-crash gpu-hangs crash crash-cause bad-ends sessions.log fps-history; do printf '%s 5 \xff\xfe 3\n\xff\n%s %s 60\n' "$((NOW - 9000))" "$((NOW - 8000))" "$((NOW - 7000))" > "$P/$f"; done; cp "$P/crash" "$H/.safe-result"; same "bytes that are not text in every record"
SILVER_CORE=shell /bin/bash "$CTL" status > "$T/out" 2>/dev/null; if grep -aq '^playtime_total=[1-9]' "$T/out"; then good; else bad "playtime is gone when one record is damaged"; fi
# a record that was cut off before its line end, and the next one written right behind it
home; for f in open gpu-hangs crash-cause bad-ends sessions.log; do printf '%s%s gpu 1\n' "$((NOW - 40))" "$((NOW - 20))" > "$P/$f"; done; printf '%s %s%s\n' "$((NOW - 40))" "$((NOW - 30))" "$((NOW - 20))" >> "$P/sessions.log"; same "two times that ran together"
SILVER_CORE=shell /bin/bash "$CTL" status > "$T/out" 2>/dev/null; if grep -aqx 'bad_ends=' "$T/out" && grep -aqx 'gpu_hangs=' "$T/out" && grep -aqx 'playtime_total=0' "$T/out"; then good; else bad "two times that ran together are taken for one"; fi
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

# download-status also keeps files (its sample, and the note that something is being unpacked). Here the game belongs in a
# folder of its own under the official launcher, with nothing else in it. files_same runs each side on the same start and
# compares what they left behind; both have to land in the same second, so it tries again when they don't.
D="$H/prefix/drive_c/Launcher/Silver Palace"; S="$H/cache/download-sample"; M="$H/cache/download-applying"
dhome() { home; rm -f "$LSOF_SAYS"; mkdir -p "$D"; echo x > "$H/prefix/drive_c/Launcher/L.exe"; printf 'game=\nlauncher=%s\n' "$H/prefix/drive_c/Launcher/L.exe" > "$H/exes.conf"; }
part() { mkdir -p "$D/Downloading"; perl -e 'print "\0" x shift' "${2:-70000}" > "$D/Downloading/$1"; }   # <name> [bytes]
seen() { echo "$(( $(date +%s) - $1 )) $(( $(du -sk "$D/Downloading" | cut -f1) * 1024 + $2 )) $(( $(date +%s) - $3 ))" > "$S"; }   # <seconds ago> <bytes more than now> <last change, seconds ago>
is() { local s; s="$(sed -n 's/^state=//p' "$T/out")"; if [ "$s" = "$2" ]; then good; else bad "$1: state=$s, want $2"; fi; }
files_same() { # <state>
  local i
  rm -rf "$T/start"; cp -Rp "$H/cache" "$T/start"
  for ((i = 0; i < 8; i++)); do
    for m in shell only; do
      rm -rf "$H/cache" "$T/$m.cache"; cp -Rp "$T/start" "$H/cache"
      SILVER_CORE=$m /bin/bash "$CTL" download-status > "$T/$m.out" 2>&1; mv "$H/cache" "$T/$m.cache"
    done
    [ "$(cut -d' ' -f1 "$T/shell.cache/download-sample")" != "$(cut -d' ' -f1 "$T/only.cache/download-sample")" ] || break
  done
  cp -Rp "$T/start" "$H/cache"
  if diff -r "$T/shell.cache" "$T/only.cache" > "$T/diff" && cmp -s "$T/shell.out" "$T/only.out"; then good
  else bad "$1: other files or lines after it"; { cat "$T/diff"; diff "$T/shell.out" "$T/only.out"; } | head -8 | cat -v; fi
}
dsame() { files_same "$1"; same "$1" download-status; is "$1" "$2"; }   # <state> <the state it should be>
echo "== a download, the official launcher closed"
dhome; dsame "nothing there" none; echo x > "$D/SilverPalaceClient.exe"; dsame "game installed" "done"
dhome; part a.zip.001; dsame "first look" downloading
seen 10 -50000000 10; dsame "grown" downloading; seen 10 9000000 10; dsame "shrunk" installing; seen 0 -50000000 0; dsame "grown within a second" downloading
seen 3 0 20; dsame "still for 20 s" downloading; seen 3 0 45; dsame "still for 45 s" paused; seen 3 0 -500; dsame "a change in the future" downloading
part a.zip.002 300; part b.zip.x; part .c.zip.9 0; part d.zip.zip.0; mkdir -p "$D/Downloading/1.0.0.0_1.0.1.0/in/a.zip.7" "$D/Downloading/z_9"; part "1.0.0.0_1.0.1.0/in/패치 1.zip.12" 123456
ln "$D/Downloading/a.zip.001" "$D/Downloading/second.zip.3"; ln -s "$H" "$D/Downloading/l_1"; ln -s a.zip.001 "$D/Downloading/l.zip.5"; : > "$D/Downloading/0_file"; dsame "parts, a patch folder, links" downloading
[ "$(sed -n 's/^parts=//p;s/^from=//p;s/^target=//p' "$T/out" | tr '\n' ' ')" = "6 1.0.0.0 1.0.1.0 " ] && good || bad "parts and versions: $(grep -E '^(parts|from|target)' "$T/out" | tr '\n' ' ')"
for n in "1.0.1.0_1.0.1.0" _1.0.1.0 1.0.0.0_ "a b_c_d" "패치_1" '$(id)_*'; do dhome; mkdir -p "$D/Downloading/$n"; dsame "version folder '$n'" downloading
  [ "$(grep -E '^(from|target)=' "$T/out")" = "from=${n%%_*}"$'\n'"target=${n#*_}" ] && good || bad "versions of '$n': $(grep -E '^(from|target)' "$T/out" | tr '\n' ' ')"; done
: > "$H/.launcher-shown"; echo "failed 3" > "$H/cache/game-update.result"; printf 'dl_hours=1-7\ndl_limit=5\n' > "$H/settings.conf"; dsame "limits, launcher shown, last result" downloading
rm -rf "$D/Downloading"; mkdir "$T/elsewhere"; echo x > "$T/elsewhere/a.zip.1"; ln -s "$T/elsewhere" "$D/Downloading"; rm "$S"; dsame "the download folder is a link" downloading
dhome; part a; for b in '' x '1 2' "0 0 0" "089 0899 08" "5 5 5 5" "-1 5 5" "9999999999999 1 1" "1 9999999999999999999 1" '$(id) 1 1' "$(date +%s) 5 5 "; do printf '%s\n' "$b" > "$S"; files_same "sample '$b'"; same "sample '$b'" download-status; done
head -c 3000 /dev/urandom > "$S"; files_same "random bytes in the sample"; rm "$S"; mkdir "$S"; same "a folder in place of the sample" download-status
dhome; rm -rf "$H/cache"; mkdir -p "$D/Downloading"; same "no cache folder yet" download-status
dhome; echo "0 0" > "$M"; echo x > "$D/new.pak"; dsame "unpacking, launcher gone" none
if [ "${QUIET:-0}" != 1 ]; then
  echo "== a download, the official launcher open"
  fake 'C:\x\SilverPalaceLauncherGlobal.exe'; fake 'C:\x\SilverPalaceMonitorGlobal.exe'; sleep 0.3
  dhome; part a.zip.1; seen 3 0 60; dsame "still for 60 s" downloading; seen 3 0 100; dsame "still for 100 s" stalled
  printf 'p1\nf3\nar\n' > "$LSOF_SAYS"; dsame "parts being read" installing; printf 'p1\nf3\naw\nxar\n' > "$LSOF_SAYS"; dsame "parts being written" stalled
  echo hangs > "$LSOF_SAYS"; same "lsof hangs" download-status; is "lsof hangs" stalled; rm "$LSOF_SAYS"
  echo x > "$D/new.pak"; dsame "files appear next to the parts" installing; sleep 3; same "3 s later" download-status; is "3 s later" installing
  ( exec -a dl-govern sleep 300 ) & g=$!; PIDS="$PIDS $g"; sleep 0.2; echo $g > "$H/.dl-govern.pid"; echo 1 > "$H/.dl-held"; dsame "outside the hours" scheduled
  echo 1 > "$H/.dl-govern.pid"; seen 3 0 100; dsame "held, but nobody holds it" installing
  dhome; echo "0 0" > "$M"; dsame "folder gone, nothing written" none
  echo x > "$D/new.pak"; dsame "game files being written" installing
  sleep 3; echo "0 0" > "$M"; same "written 3 s ago" download-status; is "written 3 s ago" installing
  dhome; mkdir -p "$D/x/Saved" "$D/LOGS" "$D/Downloads" ; echo x > "$D/x/Saved/a"; echo x > "$D/LOGS/b"; echo x > "$D/c.LOG"; echo "0 0" > "$M"; dsame "only settings and logs" none
  says() { printf 'p1\nfcwd\ntDIR\nn%s\nf5\nt%s\nn%s\n' "$D" "$1" "$2" > "$LSOF_SAYS"; echo "0 0" > "$M"; }
  says REG "$D/a.pak"; dsame "a game file held open" installing; says DIR "$D/a.pak"; dsame "a folder held open" none; says REG "$D/Saved/x"; dsame "settings held open" none
  says REG "$D/Logs/x"; dsame "logs held open" none; says REG "$D/x.LOG"; dsame "a log held open" none; says REG "/other/a.pak"; dsame "another folder's file" none
  says REG "$D/a.pak"; for n in "1000 1000" "$(( $(date +%s) - 700 )) $(( $(date +%s) - 700 ))" "$(( $(date +%s) - 700 )) $(( $(date +%s) - 60 ))" "" "x y" "08 09" "5" "1 2 3" "9999999999 9999999999" "99999999999999 1"; do echo "$n" > "$M"; files_same "note '$n'"; same "note '$n'" download-status; done
  fake 'C:\Games\SilverPalace\SilverPalaceClient-Win64-Shipping.exe'; sleep 0.3; echo "0 0" > "$M"; dsame "the game started" none
  quit; sleep 0.3
  echo "== who counts as the game, the official launcher and our Wine"
  procs() { # <name> <game wine launchers>
    local got; got="$(SILVER_CORE=only /bin/bash -c '. "$1"; SELF_DIR="$2"; proc_snap; echo "$PROC_GAME $PROC_WINE $(printf %s "$PROC_LAUNCHERS" | grep -c . || true)"' _ "$T/lib.sh" "$T/app" 2>&1)"
    if [ "$got" = "$2" ]; then good; else bad "$1: '$got', want '$2'"; fi
    same "$1" "status download-status"
  }
  ./test/one-file.sh --lib "$CTL" > "$T/lib.sh"
  home; procs "nothing runs" "0 0 0"
  if CORE_FILE="$CORE" ./test/who-is-the-game.sh > "$T/who" 2>&1; then PASS=$((PASS + $(grep -c '^  ok' "$T/who"))); else bad "who-is-the-game with the Swift side"; grep -v '^  ok' "$T/who"; fi
  fake "/elsewhere/wine/bin/wineserver"; fake "$W-previous/bin/wineserver"; sleep 0.3; procs "another Wine" "0 0 0"
  fake "$W/lib/wine/../../bin/wineserver"; sleep 0.3; procs "our Wine" "0 1 0"; quit; sleep 0.3
  mv "$H" "$T/real"; ln -s "$T/real" "$H"; fake "$T/real/wine/wine.app/Contents/SharedSupport/wine/bin/wineserver"; sleep 0.3; procs "our Wine, data folder moved" "0 1 0"; quit; sleep 0.3; rm "$H"
  home; for i in 1 2 3; do fake "C:\\게임 $i\\SilverPalaceLauncherGlobal.exe"; done; sleep 0.3; procs "three launchers" "0 0 3"; quit; sleep 0.3
fi

echo "== changing a setting: what is refused, and what the file holds afterwards"
keep() { # <name> <value>  each side on the same start
  local m rc
  cp -p "$H/settings.conf" "$T/set.start"
  for m in shell only; do
    cp -p "$T/set.start" "$H/settings.conf"; SILVER_CORE=$m /bin/bash "$CTL" set "$1" "$2" > "$T/$m.out" 2>&1; rc=$?; echo "exit $rc" >> "$T/$m.out"; mv "$H/settings.conf" "$T/$m.conf"
  done
  cp -p "$T/set.start" "$H/settings.conf"
  if cmp -s "$T/shell.out" "$T/only.out" && cmp -s "$T/shell.conf" "$T/only.conf"; then good; else bad "set $1 '$2'"; diff "$T/shell.out" "$T/only.out" | head -4 | cat -v; diff "$T/shell.conf" "$T/only.conf" | head -4 | cat -v; fi
}
home; rm -rf "$H/engines"; printf 'engine=d3dmetal\nretina=1\nodd line\nretina=0\nbytes=\xff\xfe\nstart_preset=\xff\n\nproxy=a:1\nlast' > "$H/settings.conf"
# a value from every group for each setting would be 2000 starts: each setting gets one good and one bad value, the ones with rules of their own get more
while read -r k v; do keep "$k" "$v"; done <<'V'
retina 1
retina 2
engine d3dmetal
engine metal
dx 11
bg_fps 45
bg_fps 44
rec_fps off
rec_fps 1
dxmt_fps auto
dxmt_fps 31
fsr_fps auto
record light
record x
wine_log 2
wine_log 3
log_keep_days 14
log_keep_days 2
log_max_gb 10
log_max_gb 3
pad_icons ps
pad_icons PS
start_preset
start_preset loud
shader_warm auto
shader_warm 1
dl_limit 50
dl_limit 3
game_lang ko_KR
game_lang ko
runtime_flavor standard
runtime_flavor lite
runtime_flavor other
refresh_hz 0
refresh_hz 060
refresh_hz 23
refresh_hz 501
refresh_hz 99999999999999999999
dl_hours 1-7
dl_hours 08-9
dl_hours 7-07
dl_hours 24-1
dl_hours 1-2-3
proxy 127.0.0.1:7890
proxy socks5h://a-b.c:1
proxy ftp://a:1
proxy a:123456
proxy http://:80
proxy socks5://u:p@h:1
extra_args  -a "b c"  *
start_preset quiet
extra_args
env_vars A=1 _b= C=x=y
env_vars 1A=1
env_vars A=1 B
env_vars A-B=1
env_vars DYLD_X=1
env_vars LD_=1
env_vars XPATH=1 PATH=2
nothing 1
last 1
game_mode_tool 1
V
for k in metal_hud left_cmd_ctrl left_opt_alt metalfx game_hangul auto_quit tpshell launcher_bg launcher_close launcher_warm mem_guard metal4 vram_cap raytracing fsr_metalfx accounts pad_sdl display_auto rec_mode rec_hud notch_fit; do keep $k 1; keep $k yes; done
keep extra_args $'a\nengine=dxmt'; keep env_vars $'A=1\nDYLD_INSERT_LIBRARIES=x'; keep extra_args $'a\037b\rc'
for m in shell only; do
  cp -p "$T/set.start" "$H/settings.conf"; SILVER_CORE=$m /bin/bash "$CTL" set extra_args $'x\nengine=dxmt' >/dev/null 2>&1
  if [ "$(grep -ac '^engine=dxmt' "$H/settings.conf")" = 0 ] && LC_ALL=C grep -aq '^bytes=' "$H/settings.conf"; then good; else bad "$m: a line break in a value changed another setting, or lines were lost"; fi
  for round in 1 2 3 4 5 6 7 8; do
    printf 'a=1\n' > "$H/settings.conf"; ps=""; n=0; rm -f "$T"/at.*
    for kv in retina=1 dx=11 bg_fps=45 record=light wine_log=2 pad_icons=ps dl_limit=5 rec_fps=30; do SILVER_CORE=$m /bin/bash "$CTL" set "${kv%=*}" "${kv#*=}" > "$T/at.$kv" 2>&1 & ps="$ps $!"; done; wait $ps
    for kv in a=1 retina=1 dx=11 bg_fps=45 record=light wine_log=2 pad_icons=ps dl_limit=5 rec_fps=30; do if grep -qx "$kv" "$H/settings.conf"; then n=$((n + 1)); else echo "  $kv is gone, that one said: $(head -3 "$T/at.$kv" 2>/dev/null)"; fi; done
    if [ "$n" = 9 ] && [ ! -e "$H/settings.conf.lock" ]; then good; else bad "$m, eight at once: $n of 9 lines there: $(tr '\n' ' ' < "$H/settings.conf")"; fi
  done
  mkdir "$H/settings.conf.lock"; SILVER_CORE=$m /bin/bash "$CTL" set retina 0 >/dev/null 2>&1; if grep -qx retina=0 "$H/settings.conf"; then good; else bad "$m: a lock left behind"; fi
  mv "$H/settings.conf" "$T/x"; mkdir "$H/settings.conf"; if SILVER_CORE=$m /bin/bash "$CTL" set retina 1 > "$T/$m.out" 2>&1; then bad "$m: said it kept a setting it couldn't"; else good; fi; rmdir "$H/settings.conf"
  rm -rf "$H"; SILVER_CORE=$m /bin/bash "$CTL" set retina 1 >/dev/null 2>&1; if [ "$(cat "$H/settings.conf" 2>/dev/null)" = retina=1 ]; then good; else bad "$m: no data folder yet"; fi; home
done
if cmp -s "$T/shell.out" "$T/only.out"; then good; else bad "settings file can't be written: $(cat "$T/shell.out" "$T/only.out")"; fi
home; before="$(cat "$H/settings.conf")"; SILVER_CORE=compare /bin/bash "$CTL" set retina 1 > "$T/out" 2>&1; SILVER_CORE=compare /bin/bash "$CTL" set dx 9 >> "$T/out" 2>&1
if [ ! -f "$H/logs/core-diff.log" ] && [ "$(cat "$H/settings.conf")" = "$before"$'\nretina=1' ]; then good; else bad "set in compare mode: $(cat "$H/logs/core-diff.log" 2>/dev/null)"; fi

echo "== a Swift side that is gone, broken or from another version: the shell answers, whole"
home; /bin/bash "$CTL" settings > "$T/want"; mv "$CORE" "$T/core.good"
answers() { if SILVER_CORE=swift /bin/bash "$CTL" settings > "$T/out" 2>&1 && cmp -s "$T/want" "$T/out"; then good; else bad "$1: $(diff "$T/want" "$T/out" | head -3)"; fi; }
stand_in() { rm -f "$CORE"; printf '%s\n' "$1" > "$CORE"; chmod +x "$CORE"; }
answers "no silvercore"
stand_in 'exit 1'; answers "damaged silvercore"
stand_in '#!/bin/bash
kill -SEGV $$'; answers "silvercore crashes"
rm -rf "$H/logs"; answers "silvercore crashes, no logs folder yet"
if [ "$(grep -c " settings rc=139" "$H/logs/core-failed.log" 2>/dev/null)" = 1 ]; then good; else bad "a crash before there is a logs folder left no line"; fi
rm -f "$CORE"; answers "no silvercore"; stand_in 'exit 1'; answers "damaged silvercore"
if [ "$(grep -c " settings rc=" "$H/logs/core-failed.log" 2>/dev/null)" = 2 ]; then good; else bad "each way it failed (1 and 139) belongs in the log once: $(cat "$H/logs/core-failed.log" 2>/dev/null)"; fi
stand_in "#!/bin/bash
exec '$T/core.good' hang"; t0=$SECONDS; answers "silvercore never answers"; if [ $((SECONDS - t0)) -ge 15 ] && [ $((SECONDS - t0)) -le 40 ]; then good; else bad "silvercore never answers: took $((SECONDS - t0)) s"; fi
rm -f "$CORE"; cp "$T/core.good" "$CORE"
perl -pi -e 's/^CORE_CONTRACT=\d+/CORE_CONTRACT=99/' "$T/app/silverctl/core.sh"; answers "an older script with a newer silvercore"
if SILVER_CORE=only /bin/bash "$CTL" settings > "$T/out" 2>&1; then bad "silvercore took facts from another version"; else good; fi
cp silverctl/core.sh "$T/app/silverctl/"
echo swift > "$H/.core"; answers "turned on by the .core file"; rm "$H/.core"
echo "== the beta asks Swift by itself, the normal app doesn't, and .core turns it off again"
stand_in '#!/bin/bash
echo "from swift"'
who() { local r; if r="$(env -u SILVER_CORE /bin/bash "$CTL" settings 2>&1)" && [ "$r" = "from swift" ]; then r=swift; elif [ "$r" = "$(cat "$T/want")" ]; then r=shell; fi; if [ "$r" = "$2" ]; then good; else bad "$1: answered by '$(head -3 <<< "$r")', want $2"; fi; }
who "the normal app" shell; echo beta > "$T/app/channel"; who "the beta" swift
echo shell > "$H/.core"; who "the beta with it turned off" shell; rm "$H/.core"
stand_in 'exit 1'; who "the beta with a damaged silvercore" shell
rm -f "$CORE"; who "the beta without silvercore" shell; rm "$T/app/channel"
echo "== the comparison itself notices a wrong answer"
stand_in '#!/bin/bash
echo engine=wrong'; SILVER_CORE=compare /bin/bash "$CTL" settings > "$T/out" 2>&1
if cmp -s "$T/want" "$T/out" && grep -q '^> engine=wrong' "$H/logs/core-diff.log"; then good; else bad "a wrong answer went unnoticed, or was shown"; fi
rm -f "$CORE"; cp "$T/core.good" "$CORE"

ms() { perl -MTime::HiRes=time -e 'printf "%d\n", time * 1000'; }
for c in status settings download-status; do for m in shell swift shell swift; do
  t="$(ms)"; for ((i = 0; i < 15; i++)); do SILVER_CORE=$m /bin/bash "$CTL" $c >/dev/null 2>&1; done; echo "  $c $m: $(( ($(ms) - t) / 15 )) ms"
done; done
echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]

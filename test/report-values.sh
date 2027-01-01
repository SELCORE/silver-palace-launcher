#!/bin/bash
# What a problem report shows and hides: macOS GPU error names stay readable, private data stays masked, and power numbers
# that can't be true are left out (issue #22: "<blob> x14884" and a 592 W CPU). Made up values, temp folder, no Wine, no game.
#   test/report-values.sh            CTL=<other silverctl.sh>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/user" SILVER_HOME="$T/home"; mkdir -p "$HOME" "$SILVER_HOME"
./test/one-file.sh --lib "${CTL:-$PWD/silverctl.sh}" > "$T/lib.sh"
PASS=0 FAIL=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1: got '$2', want '$3'"; fi; }
fn() { /bin/bash -c '. "$1"; eval "$2"' _ "$T/lib.sh" "$1"; }
hide() { printf '%s\n' "$1" | fn redact; }
E40=abcdefghij0123456789ABCDEFGHIJ0123456789; K=kIOGPUCommandBufferCallbackError

echo "== GPU error names stay"
for n in Timeout SubmissionsIgnored InnocentVictim PageFault OutOfMemory; do ok "$n" "$(hide "x (00000002:$K$n) y")" "x (00000002:$K$n) y"; done
ok "counts line, two names" "$(hide "- errors: ${K}SubmissionsIgnored x14884, ${K}Timeout x17")" "- errors: ${K}SubmissionsIgnored x14884, ${K}Timeout x17"
ok "two names side by side, at both ends" "$(hide "${K}PageFault ${K}PageFault")" "${K}PageFault ${K}PageFault"

echo "== private data stays hidden"
ok "a long token" "$(hide "a $E40 b")" "a <blob> b"
ok "a token next to a name" "$(hide "$E40 ${K}PageFault $E40")" "<blob> ${K}PageFault <blob>"
ok "a token glued behind a name" "$(hide "${K}$E40")" "${K}<blob>"
ok "a token glued in front of a name" "$(hide "${E40}${K}PageFault")" "<blob>"
ok "a short token glued in front of a name" "$(hide "abc123${K}PageFault")" "<blob>"
ok "another long name" "$(hide "kIOGPUSomethingElse$E40")" "<blob>"
ok "launch key" "$(hide "game.exe -Key=abc123 -x")" "game.exe -Key=<hidden> -x"
ok "bearer" "$(hide "Bearer abc.def")" "Bearer <hidden>"
ok "token value" "$(hide '"token": "abc"')" '"token": "<hidden>"'
ok "mail" "$(hide "me someone@example.com")" "me <email>"
ok "home folder" "$(hide "$HOME/x" | tr "~" H)" "H/x"
ok "no marker is left behind" "$(hide "${K}Timeout" | LC_ALL=C tr -d '[:print:]\n' | wc -c | tr -d ' ')" 0

echo "== the copy button of the app's log (silverctl.sh redact)"
R="${CTL:-$PWD/silverctl.sh}"
copy() { /bin/bash "$R" redact 2>"$T/err"; }
printf 'eins %s/x\n\n$ silverctl account save Main 계정\n-Key=abc123\n끝' "$HOME" | copy | tr "~" H > "$T/out"
ok "masks, keeps every other line" "$(cat "$T/out")" "$(printf 'eins H/x\n\n$ silverctl account save <hidden>\n-Key=<hidden>\n끝')"
ok "other account lines stay" "$(echo '$ silverctl account use 20261228-1' | copy)" '$ silverctl account use 20261228-1'
rm -rf "$SILVER_HOME"; ln -s "$T/no-disk/home" "$SILVER_HOME"
ok "the disk with the data is unplugged: still copies" "$(echo "me@example.com" | copy) $?" "<email> 0"
rm "$SILVER_HOME"; ok "touches nothing in the data folder" "$(echo a | copy)$([ -e "$SILVER_HOME" ] && echo made)" a; mkdir -p "$SILVER_HOME"
awk 'BEGIN { for (i = 0; i < 6000; i++) print "[12:00:00] 게임 받는 중 " i " someone@example.com" }' > "$T/big"
ok "a full log, every line" "$(copy < "$T/big" | grep -c '게임 받는 중 .* <email>$')" 6000
mkdir -p "$T/broken"; printf '#!/bin/bash\nhead -c 100\nexit 1\n' > "$T/broken/sed"; chmod +x "$T/broken/sed"
PATH="$T/broken:$PATH" copy < "$T/big" > /dev/null; ok "masking breaks halfway: says it failed" "$([ $? != 0 ] && echo failed)" failed

echo "== downloads in the report (issue 25: the whole game came twice, nothing said what the second one was)"
mkdir -p "$SILVER_HOME/cache"; g="$SILVER_HOME/prefix/drive_c/Games/Silver Palace"; mkdir -p "$g/Downloading/1.0.0.0_1.0.1.0"; echo x > "$g/SilverPalaceClient.exe"; echo "game=$g/SilverPalaceClient.exe" > "$SILVER_HOME/exes.conf"
printf '2026-12-29 17:27:50 started, 1.0.0.0 -> 1.0.1.0, 1 MB\n' > "$SILVER_HOME/cache/download-history"
rep() { /bin/bash "$R" report >"$T/said" 2>&1; cat "$SILVER_HOME"/logs/report-*.txt 2>/dev/null; rm -f "$SILVER_HOME"/logs/report-*.txt; }
rep > "$T/rep"
ok "versions while it downloads" "$(grep -o 'from=[^ ]* target=[^ ]*' "$T/rep")" "from=1.0.0.0 target=1.0.1.0"
ok "the history" "$(grep -c '^2026-12-29 17:27:50 started, 1.0.0.0 -> 1.0.1.0, 1 MB$' "$T/rep")" 1
rm -r "$g/Downloading" "$SILVER_HOME/cache/download-history"; rep > "$T/rep"
ok "nothing downloaded: no empty names, no empty section" "$(grep -c 'from=\|Download history' "$T/rep")$(grep -c '^- Download: state=done' "$T/rep")" 01

echo "== power in the report"
row() { echo "0 0 2 n 100 300 - - - $1 $2 90 90"; }
sum() { printf '%s\n' "$@" > "$T/series"; fn "perf_summary '$T/series' 5" | grep -oE 'power avg [^,]*' || echo none; }
ok "both known" "$(sum "$(row 10.0 4.0)" "$(row 20.0 6.0)")" "power avg CPU 15.0 W GPU 5.0 W"
ok "no CPU number: the GPU one still shows" "$(sum "$(row - 4.0)" "$(row - 6.0)")" "power avg CPU ? W GPU 5.0 W"
ok "neither" "$(sum "$(row - -)")" none

echo "== power meter (app/power-meter.h, 10 s steps, joules in, watts out)"
cat > "$T/m.c" <<'C'
#include <stdio.h>
#include <stdlib.h>
#include "power-meter.h"
int main(int argc, char **argv)
{
    power_meter m = {0};
    int i;
    for (i = 1; i < argc; i++) printf("%s%.1f", i > 1 ? " " : "", power_meter_step(&m, atof(argv[i]), 10));
    printf("\n");
    return 0;
}
C
if cc -Wall -Werror -I app -o "$T/m" "$T/m.c"; then
  ok "steady: known from the second step" "$("$T/m" 200 200 210)" "-1.0 20.0 21.0"
  ok "frozen all the time" "$("$T/m" 0 0 0)" "-1.0 -1.0 -1.0"
  ok "frozen, then a jump with all the missed energy" "$("$T/m" 0 0 1170000 200 200)" "-1.0 -1.0 -1.0 20.0 20.0"
  ok "a jump small enough to look real" "$("$T/m" 200 200 0 3000 200)" "-1.0 20.0 -1.0 -1.0 20.0"
  ok "a jump out of nowhere" "$("$T/m" 200 200 1170000 200)" "-1.0 20.0 -1.0 20.0"
  ok "a counter that goes backwards" "$("$T/m" 200 -50 200 200)" "-1.0 -1.0 -1.0 20.0"
else ok "power-meter.h compiles" no yes; fi

echo "$PASS ok, $FAIL failed"
[ "$FAIL" = 0 ]

#!/bin/bash
# the game used to crawl back from ~35 fps for 10-18 s after its window was hidden: AMD's frame generation averages the
# last 10 real frames and the hidden window cap filled that. runs the real silver_pace_hidden out of the wine source
# in made-up time, with AMD's averaging rule behind it.
#   runtime/test/return-gap.sh <wine source>/dlls/winemac.drv/d3dmetal_objc.m
set -euo pipefail
SRC="${1:?d3dmetal_objc.m}"; T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
python3 -I - "$SRC" > "$T/pace.h" <<'PY'
import re
import sys
s = open(sys.argv[1], encoding='utf-8').read()
def cut(head):
    m = re.search(r'^static [^\n]*' + head + r'\([^\n]*\)\n\{\n.*?^\}\n', s, re.M | re.S)
    if not m:
        sys.exit('return-gap: no ' + head + ' in this source (no silver_return_gap edit)')
    print(m.group(0))
for f in ('silver_hidden_interval', 'silver_return_gap', 'silver_pace_hidden'):
    cut(f)
PY
cat > "$T/t.cpp" <<'CPP'
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <random>
struct CAMetalLayer {};
static double T, hidFrom, hidTo; // ms
#define CLOCK_UPTIME_RAW 0
static uint64_t clock_gettime_nsec_np(int) { return (uint64_t)((T + 1000) * 1e6); }
static void silver_wait(uint64_t ns) { T += ns / 1e6 + 1e-6; }
static bool silver_layer_hidden(CAMetalLayer *) { return T >= hidFrom && T < hidTo; }
#include "pace.h"
struct Avg { // AMD's SimpleMovingAverage<10>
    double h[10] = {}; unsigned i = 0, n = 0;
    double avg() { if (n < 10) return 0; double a = 0; for (double x : h) a += x; return a / 10; }
    double sd() { if (n < 10) return 0; double a = avg(), v = 0; for (double x : h) v += (x - a) * (x - a); return sqrt(v / 10); }
    void up(double x) { h[i] = x; i = (i + 1) % 10; n++; }
    void reset() { i = n = 0; }
};
// argv: ms hidden, gpu ms of a real frame, 1 = frame generation. prints shown fps before, in the first 3 s after and later
int main(int, char **v)
{
    double hid = atof(v[1]), g = atof(v[2]); bool fg = atoi(v[3]);
    hidFrom = 10000; hidTo = hidFrom + hid;
    CAMetalLayer l; uint64_t last = 0; unsigned held = 0; Avg A; std::mt19937 r(3); std::normal_distribution<double> N(0, 1);
    double ready = 0, interp = 0, real = 0, prev = 0, longest = 0, vb = 0; int a = 0, b = 0, c = 0;
    auto show = [&](double t) { T = std::max(t, vb); silver_pace_hidden(&l, &last, &held); vb = T; // the next one waits for this one
        if (T > hidTo) longest = std::max(longest, T - std::max(prev, hidTo));
        prev = T; if (T > 5000 && T < hidFrom) a++; if (T > hidTo && T < hidTo + 3000) b++; if (T > hidTo + 25000 && T < hidTo + 30000) c++; };
    while (ready < hidTo + 31000) {
        double w = std::max(2., g * (1 + .05 * N(r))), at = std::max(ready + (fg ? 0 : 2), std::max(interp, vb - 70) + .6) + w, d = at - ready;
        ready = at; if (d > 100) A.reset(); else A.up(d);
        double delta = std::max(0., A.avg() * .5 - .1 * A.sd() - .1);
        if (fg) { show(std::max(ready + .6, real + delta)); interp = T; show(std::max(interp + .6, interp + delta)); real = T; }
        else { show(ready); interp = T; }
    }
    printf("%.0f %.0f %.0f %.0f\n", a / 5., b / 3., c / 5., longest);
}
CPP
"${CXX:-c++}" -std=c++17 -O1 -w -I "$T" -o "$T/t" "$T/t.cpp"
bad=0
t() { # <what> <least % of the old speed in the first 3 s, or -most> <hidden ms> <gpu ms> <fg> [env...]
  local what="$1" want="$2" o a b c l; shift 2; local h="$1" g="$2" fg="$3"; shift 3
  o="$(env WINE_SILVER_HIDDEN_FPS=30 "$@" "$T/t" "$h" "$g" "$fg")"; read -r a b c l <<< "$o"
  local p=$((b * 100 / a)) ok=ok
  if [ "$want" -lt 0 ]; then [ "$p" -le $((-want)) ] || ok=FAIL; else { [ "$p" -ge "$want" ] && [ "$l" -le 175 ]; } || ok=FAIL; fi
  [ $ok = ok ] || bad=1
  printf '%-4s %-46s before %3d, first 3 s %3d (%d%%), later %3d fps, longest gap %d ms\n' $ok "$what" "$a" "$b" "$p" "$c" "$l"
}
t "back after 10 s, heavy scene" 90 10000 25 1
t "back after 10 s, light scene" 90 10000 14 1
t "back after 0.5 s" 90 500 25 1
t "back after 0.2 s" 90 200 25 1
t "hidden for one frame, nothing held" 90 40 25 1
t "no frame generation" 90 10000 16 0
t "cap 15" 90 10000 25 1 WINE_SILVER_HIDDEN_FPS=15
t "cap 60" 90 10000 14 1 WINE_SILVER_HIDDEN_FPS=60
t "cap off" 95 10000 25 1 WINE_SILVER_HIDDEN_FPS=0
t "broken value = the default" 90 10000 25 1 WINE_SILVER_RETURN_GAP=
t "switched off: the old crawl is back" -75 10000 25 1 WINE_SILVER_RETURN_GAP=0
exit $bad

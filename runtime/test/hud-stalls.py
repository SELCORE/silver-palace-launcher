#!/usr/bin/env python3
"""where a play session got stuck, from the metal hud lines in a launcher log.

hud-stalls.py <launcher log> [perf-series]: five minute table, then every freeze that came alone (no other within 6 s, so
no loading screen) with the memory the hud showed. Reads only, prints only numbers.
"""
import datetime
import re
import sys

LINE = re.compile(r'(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d\.\d+) .*metal-HUD: ([\d.,]+)')


def frames(path):
    """(end time, frame ms, gpu ms, process MB) of every frame"""
    out = []
    for line in open(path, encoding='utf-8', errors='replace'):
        m = LINE.match(line)
        if not m:
            continue
        end = datetime.datetime.strptime(m[1], '%Y-%m-%d %H:%M:%S.%f').timestamp()
        try:
            v = [float(x) for x in m[2].strip(',').split(',')]
        except ValueError:
            continue
        times, gpu = v[3::2], v[4::2]
        left = sum(times)
        for ms, g in zip(times, gpu):
            left -= ms
            out.append((end - left / 1000, ms, g, v[2]))
    return out


def clock(t):
    return datetime.datetime.fromtimestamp(t).strftime('%H:%M:%S')


def main():
    all_frames = frames(sys.argv[1])
    if not all_frames:
        sys.exit('no hud lines in ' + sys.argv[1])
    start = all_frames[0][0]
    print('%s to %s, %d frames' % (clock(start), clock(all_frames[-1][0]), len(all_frames)))
    print('time      frames  fps   p99  gpu p50  >50 >100 >400 ms  max MB')
    parts = {}
    for f in all_frames:
        parts.setdefault(int((f[0] - start) // 300), []).append(f)
    for k, p in sorted(parts.items()):
        ms = sorted(f[1] for f in p)
        gpu = sorted(f[2] for f in p)
        print('%s %7d %5.1f %5.1f %6.1f %6d %4d %4d %10d' % (
            clock(start + k * 300), len(p), 1000 * len(p) / sum(ms), ms[int(len(ms) * .99)], gpu[len(gpu) // 2],
            sum(x > 50 for x in ms), sum(x > 100 for x in ms), sum(x > 400 for x in ms), max(f[3] for f in p)))
    big = [f for f in all_frames if f[1] > 100]
    alone = [f for f in big if sum(abs(f[0] - g[0]) < 6 for g in big) == 1]
    print('freezes that came alone, by memory:   MB  over 100 ms  over 400 ms  minutes')
    for low in range(0, 32000, 500):
        here = [f for f in all_frames if low <= f[3] < low + 500]
        if here:
            a = [f for f in alone if low <= f[3] < low + 500]
            print('%41d %12d %12d %8.1f' % (low, len(a), sum(f[1] > 400 for f in a), sum(f[1] for f in here) / 60000))
    print('the long ones:')
    for f in alone:
        if f[1] > 400:
            print('  %s %4d ms, gpu %3d ms, %d MB' % (clock(f[0]), f[1], f[2], f[3]))
    if len(sys.argv) > 2:
        print(open(sys.argv[2], encoding='utf-8', errors='replace').read())


main()

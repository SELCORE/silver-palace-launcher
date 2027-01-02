#!/usr/bin/env python3
"""which kind of memory grew between two outputs of macos' footprint: mem-kinds.py <before> <after> [least KB]. only numbers and kinds."""
import sys

UNITS = {'B': 1 / 1024, 'KB': 1, 'MB': 1024, 'GB': 1048576}


def kinds(path):
    """kind: dirty KB"""
    out = {}
    for line in open(path, encoding='utf-8', errors='replace'):
        w = line.split()
        if len(w) > 7 and w[1] in UNITS and w[0].replace('.', '').isdigit():
            out[' '.join(w[7:])] = float(w[0]) * UNITS[w[1]]
    return out


before, after = kinds(sys.argv[1]), kinds(sys.argv[2])
least = float(sys.argv[3]) if len(sys.argv) > 3 else 300
for kind in sorted(after, key=lambda k: before.get(k, 0) - after[k]):
    if after[kind] - before.get(kind, 0) > least:
        print('   %-28s %9.0f -> %9.0f KB' % (kind, before.get(kind, 0), after[kind]))

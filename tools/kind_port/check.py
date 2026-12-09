#!/usr/bin/env python3
"""Runs the depth scenes of FridgeMuseumTests (DepthKindTests, KindRealDataTests) through the Python port of
KindClassifier.classify and checks the same expectations — a quick way to try a threshold change without the CI.
usage: python3 tools/kind_port/check.py   (needs numpy, scipy)"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np  # noqa: E402
from port import DepthMap, Rng  # noqa: E402
from synth import smap, dome, quad, SHEET  # noqa: E402
import classify as K  # noqa: E402

fails = 0


def expect(name, ok):
    global fails
    print(("ok   " if ok else "FAIL ") + name)
    fails += 0 if ok else 1


def table(x, y):
    return 1.0 if y < 0.3 else 1 / 0.4 + 1.5 * (y - 0.5)


def cup(x0, x1, y0, y1, z):
    def f(x, y):
        if x0 <= x <= x1 and y0 <= y <= y1:
            u = (x - (x0 + x1) / 2) / ((x1 - x0) / 2)
            return 1 / table(x, y) - (z + 0.03 * u * u)
        return 0.0
    return f


r = K.classify(smap(), None)
expect("level table is flat", r['kind'] == 'flat' and r['reason'] == 'level')
r = K.classify(smap(height=dome(0.5, 0.5, 0.15, 0.04)), None)
expect("bump is craft", r['kind'] == 'craft' and r['conf'] >= 0.75)
r = K.classify(smap(noise=0.006, holes=0.65), None)
expect("mostly holes: no opinion", r['kind'] is None and r['reason'] == 'holes')
book = smap(height=lambda x, y: 0.025 if 0.18 <= x <= 0.82 and 0.18 <= y <= 0.82 else 0)
expect("drawing on a book (outline): raisedSheet", K.classify(book, SHEET)['reason'] == 'raisedSheet')
expect("drawing on a book (no outline): slab", K.classify(book, None)['reason'] == 'slab')
hand = smap(height=lambda x, y: 0.05 if x < 0.25 and 0.4 < y < 0.6 else 0)
expect("hand at the edge", K.classify(hand, SHEET)['reason'] == 'edgeObject')
expect("floor beyond the table", K.classify(smap(table=lambda x, y: 1 / 1.2 if y < 0.2 else 1 / 0.35), None)['kind'] == 'flat')

m = smap(columns=120, rows=160, table=table, height=cup(0.36, 0.64, 0.22, 0.78, 0.28))
for trusted in (False, True):
    r = K.classify(m, quad(0.32, 0.15, 0.75, 0.55), trusted=trusted)
    s = r['s']
    expect(f"cup under a false outline measured (trusted={trusted})",
           r['kind'] == 'craft' and s.get('measured') and s['p98'] > 0.1 and abs(s['dist'] - 0.4) < 0.02 and s['bg'] > 0.1)
r = K.classify(m, quad(0.1, 0.02, 0.9, 0.32), trusted=False)
expect("rejected outline falls back to the middle (ask)", r['kind'] == 'craft' and r['conf'] <= 0.7 and r['s']['region'] == 'center')
for trusted in (False, True):
    r = K.classify(m, quad(0.3, 0.12, 0.7, 0.5), trusted=trusted)
    expect(f"outline on the cup never says flat (trusted={trusted})", r['kind'] != 'flat')
rng = Rng(9)
chaos = DepthMap(120, 160, np.array([1 + 3 * rng.unit() for _ in range(120 * 160)], dtype=np.float32))
r = K.classify(chaos, quad(0.2, 0.2, 0.8, 0.8))
expect("chaos: unsure, not measured", r['kind'] is None and not r['s'].get('measured'))
r = K.classify(DepthMap(120, 160, np.full(120 * 160, 2.5, dtype=np.float32)), None)
expect("constant map: flatMap", r['reason'] == 'flatMap')
low = smap(columns=120, rows=160, table=lambda x, y: 1 / 1.2 if y < 0.25 else 1 / 0.45 + 4 * (y - 0.5))
r = K.classify(low, None)
expect("wall behind a low-angle table is background", r['reason'] == 'level' and r['s']['bg'] > 0.1 and r['s']['edge'] == 0)
print("failures:", fails)
sys.exit(1 if fails else 0)

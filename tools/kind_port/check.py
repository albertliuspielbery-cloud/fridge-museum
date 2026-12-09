#!/usr/bin/env python3
"""Runs the depth scenes of FridgeMuseumTests (DepthKindTests, KindRealDataTests) through the Python port of
KindClassifier and checks the same expectations — a quick way to try a threshold change without the CI.
Also runs the photo-cue numbers of the owner's diagnostics cards (12/9: cups; A–E) through the cue rules.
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


def old_rules(fn):
    """Runs fn with the rules before 12/9 round 2 (plain 4-connected objects, no lower-margin table, no tallAtEdge)."""
    saved = K.LINK_JUMP, K.WEAK_INL, K.EDGE_TALL_PEAK
    K.LINK_JUMP, K.WEAK_INL, K.EDGE_TALL_PEAK = float('inf'), 2.0, float('inf')
    try:
        return fn()
    finally:
        K.LINK_JUMP, K.WEAK_INL, K.EDGE_TALL_PEAK = saved


# ---- DepthKindTests.KindClassifierTests ----
r = K.classify(smap(), None)
expect("level table is flat", r['kind'] == 'flat' and r['reason'] == 'level' and r['conf'] >= 0.75)
r = K.classify(smap(table=lambda x, y: 1 / 0.4 + 1.2 * (y - 0.5) + 0.3 * (x - 0.5)), None)
expect("tilted table is flat", r['kind'] == 'flat' and r['reason'] == 'level')
r = K.classify(smap(height=dome(0.5, 0.5, 0.15, 0.04)), None)
expect("bump is craft", r['kind'] == 'craft' and r['reason'] == 'tall' and r['conf'] >= 0.75 and r['s']['peak'] > 0.1)
r = K.classify(smap(height=dome(0.5, 0.5, 0.05, 0.06)), None)
expect("small tall object is craft", r['kind'] == 'craft' and r['conf'] >= 0.75)
r = K.classify(smap(noise=0.006, holes=0.25), None)
expect("noisy table with holes is flat", r['kind'] == 'flat' and 0.7 < r['s']['valid'] < 0.8)
r = K.classify(smap(noise=0.006, holes=0.65), None)
expect("mostly holes: no opinion", r['kind'] is None and r['reason'] == 'holes')
rng = Rng(11)
centres = []
for _ in range(40):
    cx = 0.22 + 0.56 * rng.unit()
    cy = 0.22 + 0.56 * rng.unit()
    centres.append((cx, cy))
stickers = smap(height=lambda x, y: 0.001 if any(abs(x - c[0]) < 0.02 and abs(y - c[1]) < 0.02 * 4 / 3 for c in centres) else 0)
r = K.classify(stickers, SHEET)
expect("stickers on a sheet: level", r['kind'] == 'flat' and r['reason'] == 'level')
expect("stickers without outline: flat", K.classify(stickers, None)['kind'] == 'flat')
balls = [dome(a, b, 0.05, 0.009) for a, b in [(0.3, 0.3), (0.45, 0.35), (0.6, 0.3), (0.7, 0.5), (0.35, 0.6), (0.55, 0.65), (0.4, 0.45), (0.65, 0.7)]]
cotton = smap(height=lambda x, y: max(b(x, y) for b in balls))
r = K.classify(cotton, SHEET)
expect("cotton on a sheet: lowRelief >= 0.75", r['kind'] == 'flat' and r['reason'] == 'lowRelief' and r['conf'] >= 0.75 and r['s']['raised'] > 0.05)
blobs = [dome(0.4, 0.42, 0.08, 0.03), dome(0.6, 0.5, 0.08, 0.03), dome(0.48, 0.65, 0.08, 0.03)]
clay = smap(height=lambda x, y: max(b(x, y) for b in blobs))
r = K.classify(clay, SHEET)
expect("clay on paper is craft (switch)", r['kind'] == 'craft' and r['conf'] >= 0.75)
expect("clay without outline is craft", K.classify(clay, None)['kind'] == 'craft')


def on_sheet(f):
    return lambda x, y: f(x, y) if 0.15 <= x <= 0.85 and 0.15 <= y <= 0.85 else 0.0


def curl(x, y):
    t = (abs(x - 0.5) - 0.2) / 0.15
    return 0.025 * t * t if t > 0 else 0.0


for name, shape in [("curled edges", curl), ("U bend", lambda x, y: 0.03 * ((x - 0.5) / 0.35) ** 2),
                    ("tent fold", lambda x, y: 0.03 * max(0, 1 - abs(x - 0.5) / 0.35))]:
    r = K.classify(smap(height=on_sheet(shape)), quad(0.15, 0.15, 0.85, 0.85))
    expect(f"bent paper ({name}) never craft, never switches", r['kind'] != 'craft'
           and K.action(r, 'flat') == 'keep' and K.action(r, 'craft') != 'switch')
book = smap(height=lambda x, y: 0.025 if 0.18 <= x <= 0.82 and 0.18 <= y <= 0.82 else 0)
r = K.classify(book, SHEET)
expect("drawing on a book (outline): raisedSheet, keep", r['reason'] == 'raisedSheet' and K.action(r, 'flat') == 'keep')
r = K.classify(book, None)
expect("drawing on a book (no outline): slab, ask", r['reason'] == 'slab' and K.action(r, 'flat') == 'suggest')
expect("floor beyond the table", K.classify(smap(table=lambda x, y: 1 / 1.2 if y < 0.2 else 1 / 0.35), None)['kind'] == 'flat')
hand = smap(height=lambda x, y: 0.05 if x < 0.25 and 0.4 < y < 0.6 else 0)
expect("hand at the edge (Vision outline): edgeObject", K.classify(hand, SHEET)['reason'] == 'edgeObject')
expect("hand at the edge (no outline): no opinion", K.classify(hand, None)['kind'] is None)
r = K.classify(hand, SHEET, trusted=False)
expect("hand at the edge (detector outline): still edgeObject", r['reason'] == 'edgeObject' and r['s']['edgePeak'] < K.EDGE_TALL_PEAK)
r = K.classify(smap(noise=0.015), None)
expect("noisy depth only asks", r['kind'] == 'flat' and r['conf'] < 0.75 and K.action(r, 'craft') == 'suggest')
r = K.classify(smap(noise=0.025), None)
expect("too noisy: no opinion", r['kind'] is None and r['reason'] == 'noisy')


# ---- KindRealDataTests.KindRealDepthTests (CupScene) ----
def table(x, y):
    return 1.0 if y < 0.3 else 1 / 0.4 + 1.5 * (y - 0.5)


def cup(x0, x1, y0, y1, z):
    def f(x, y):
        if x0 <= x <= x1 and y0 <= y <= y1:
            u = (x - (x0 + x1) / 2) / ((x1 - x0) / 2)
            return 1 / table(x, y) - (z + 0.03 * u * u)
        return 0.0
    return f


m = smap(columns=120, rows=160, table=table, height=cup(0.36, 0.64, 0.22, 0.78, 0.28))
for trusted in (False, True):
    r = K.classify(m, quad(0.32, 0.15, 0.75, 0.55), trusted=trusted)
    s = r['s']
    expect(f"cup under a false outline measured (trusted={trusted})",
           r['kind'] == 'craft' and r['reason'] == 'tall' and s.get('measured') and s['p98'] > 0.1
           and abs(s['dist'] - 0.4) < 0.02 and s['bg'] > 0.1)
r = K.classify(m, quad(0.1, 0.02, 0.9, 0.32), trusted=False)
expect("rejected outline falls back to the middle (ask)", r['kind'] == 'craft' and r['conf'] <= 0.7
       and r['s']['region'] == 'center' and r['s'].get('fallback', '').startswith('quad noPlane'))
for trusted in (False, True):
    r = K.classify(m, quad(0.3, 0.12, 0.7, 0.5), trusted=trusted)
    expect(f"outline on the cup never says flat (trusted={trusted})", r['kind'] != 'flat' and K.action(r, 'craft') == 'keep')
rng = Rng(9)
chaos = DepthMap(120, 160, np.array([1 + 3 * rng.unit() for _ in range(120 * 160)], dtype=np.float32))
r = K.classify(chaos, quad(0.2, 0.2, 0.8, 0.8))
expect("chaos: unsure, not measured", r['kind'] is None and not r['s'].get('measured'))
r = K.classify(DepthMap(120, 160, np.full(120 * 160, 2.5, dtype=np.float32)), None)
expect("constant map: flatMap", r['reason'] == 'flatMap')
low = smap(columns=120, rows=160, table=lambda x, y: 1 / 1.2 if y < 0.25 else 1 / 0.45 + 4 * (y - 0.5))
r = K.classify(low, None)
expect("wall behind a low-angle table is background", r['reason'] == 'level' and r['s']['bg'] > 0.1 and r['s']['edge'] == 0)
expect("…and the cup there is craft", K.classify(m, None)['kind'] == 'craft')
expect("bump (fov scene) without the fov gate switches",
       K.action(K.classify(smap(height=dome(0.5, 0.5, 0.15, 0.04)), None), 'flat') == 'switch')


# ---- 12/9 round 2: the owner's cards A–E (KindRealDataTests.KindCardTests) ----
# A: box-like pouch standing on a desk at 0.21 m, no outline (paper guess); maker note 1.00–1.62 (no longer a gate).
def a_table(x, y):
    return 1 / 0.21 + 3.0 * (y - 0.5)


cardA = smap(columns=120, rows=160, table=a_table,
             height=lambda x, y: 0.042 if 0.38 <= x <= 0.62 and 0.4 <= y <= 0.66 else 0.0)
r = K.classify(cardA, None)
expect("A: pouch on a desk is craft >= 0.75 (switch)", r['kind'] == 'craft' and r['reason'] == 'tall'
       and r['conf'] >= 0.75 and K.action(r, 'flat') == 'switch' and r['s']['edge'] == 0)


# B: tumbler sticking into a detector "sheet" on the desk; a laptop screen standing behind it runs off the top.
def b_table(x, y):
    return 1 / 0.28 + 3.0 * (y - 0.5)


def b_height(x, y):
    z = 1 / b_table(x, y)
    if y < 0.25 and x > 0.25:
        z = 1 / b_table(x, 0.25)
    if 0.35 <= x <= 0.65 and 0.2 <= y <= 0.7:
        u = (x - 0.5) / 0.15
        z = min(z, 1 / b_table(x, 0.7) - (0.7 - y) / 0.5 * 0.05 + 0.02 * u * u)
    return 1 / b_table(x, y) - z


cardB = smap(columns=120, rows=160, table=b_table, height=b_height)
B_QUAD = quad(0.1, 0.35, 0.81, 0.75)
r_old = old_rules(lambda: K.classify(cardB, B_QUAD, trusted=False))
expect("B (old rules): edgeObject, all high at the edge", r_old['reason'] == 'edgeObject' and r_old['s']['obj'] == 0)
saved = K.LINK_JUMP
K.LINK_JUMP = float('inf')
r = K.classify(cardB, B_QUAD, trusted=False)
K.LINK_JUMP = saved
expect("B (if the depth edge were not there): tallAtEdge still asks", r['reason'] == 'tallAtEdge'
       and K.action(r, 'flat') == 'suggest')
r = K.classify(cardB, B_QUAD, trusted=False)
s = r['s']
expect("B: tumbler is its own object, craft >= 0.75 (switch)", r['kind'] == 'craft' and r['reason'] == 'tall'
       and r['conf'] >= 0.75 and s['obj'] >= 0.1 and s['edge'] < 0.01 and s['p98'] > 0.2)
cuesB = K.image_cues('flat', dict(method='detector', guess=False, area=0.284),
                     dict(area=0.156, fill=0.78, sides=0, n=1, iou=0.23, mid=0.29))
expect("B: card cues still ask (objectAcrossOutline)", cuesB['reason'] == 'objectAcrossOutline')
expect("B: confident depth is kept over the cues", K.action(K.combine(r, cuesB), 'flat') == 'switch')


# C: closer, a desk fan (a jumble of depths) and a laptop behind; the detector "sheet" lies on the fan.
def c_table(x, y):
    return 1 / 0.25 + 4.0 * (y - 0.5)


def c_height(x, y):
    z = 1 / c_table(x, y)
    if x < 0.6 and y < 0.68:
        j = Rng(0xFA9 + int(x * 30) * 64 + int(y * 40)).unit()
        z = min(z, 1 / c_table(x, 0.68) * (1 + 0.3 * (j - 0.5)))
    elif x >= 0.6 and y < 0.6:
        z = min(z, 1 / c_table(x, 0.6))
    if 0.6 <= x <= 0.86 and 0.35 <= y <= 0.8:
        u = (x - 0.73) / 0.13
        z = min(z, 1 / c_table(x, 0.8) - (0.8 - y) / 0.45 * 0.05 + 0.02 * u * u)
    return 1 / c_table(x, y) - z


cardC = smap(columns=120, rows=160, table=c_table, height=c_height)
C_QUAD = quad(0.03, 0.04, 0.43, 0.6)
r_old = old_rules(lambda: K.classify(cardC, C_QUAD, trusted=False))
expect("C (old rules): outline rejected, middle rejected too (noPlane)", r_old['reason'] == 'noPlane'
       and r_old['s']['region'] == 'center' and 0.35 <= r_old['s']['inl'] < 0.45)
r = K.classify(cardC, C_QUAD, trusted=False)
s = r['s']
expect("C: table from the lower margin, measured, craft, ask", r['kind'] == 'craft' and r['reason'] == 'tall'
       and s['planeSource'] == 'lower' and s.get('weak') and s.get('measured') and r['conf'] <= 0.7
       and K.action(r, 'flat') == 'suggest' and abs(s['dist'] - 0.25) < 0.01)
c_paper = dict(method='detector', guess=False, area=0.224)
c_fg = dict(area=0.146, fill=0.78, sides=0, n=1, iou=0.03, mid=0.01)
cuesC = K.image_cues('flat', c_paper, c_fg)
expect("C: card cues ask (objectOnTable, beside)", cuesC['reason'] == 'objectOnTable')
expect("C: depth's question stands", K.action(K.combine(r, cuesC), 'flat') == 'suggest')
expect("C: cues ask even when depth has no opinion",
       K.action(K.combine(dict(kind=None, conf=0.0, reason='noPlane'), cuesC), 'flat', 'imageCues') == 'suggest')
o = K.overlap(c_fg, 0.224)
expect("C: out 0.93 unc 0.95", abs(o[0] - 0.926) < 0.005 and abs(o[1] - 0.952) < 0.005)
expect("C: with a Vision document in the photo, no beside-ask",
       K.image_cues('flat', dict(c_paper, document=True), c_fg)['kind'] is None)
expect("C: touching a photo side, no beside-ask", K.image_cues('flat', c_paper, dict(c_fg, sides=1))['kind'] is None)

# D: same tumbler at 0.5x, no depth.
cuesD = K.image_cues('flat', dict(method='detector', guess=False, area=0.185),
                     dict(area=0.049, fill=0.79, sides=0, n=1, iou=0.19, mid=0.57))
expect("D: asks (objectOnTable)", cuesD['reason'] == 'objectOnTable' and K.action(cuesD, 'flat', 'imageCues') == 'suggest')
# E: envelope, Vision paper 13.2 %: nothing asked (whatever the foreground).
for fg in (None, c_fg, dict(area=0.12, fill=0.9, sides=0, n=1, iou=0.9, mid=0.6)):
    expect(f"E: Vision paper is not asked about (fg {fg and fg['area']})",
           K.image_cues('flat', dict(method='vision', guess=False, area=0.132), fg)['kind'] is None)
# drawings that must stay unasked by the widened rule
sticker = dict(area=0.35, fill=0.7, sides=0, n=1, iou=0.5, mid=0.45)
for method in ('vision', 'detector'):
    expect(f"sticker-book cover ({method} 18 %) not asked",
           K.image_cues('flat', dict(method=method, guess=False, area=0.18), sticker)['kind'] is None)
expect("whole sheet (IoU 0.9) not asked", K.image_cues('flat', dict(method='detector', guess=False, area=0.3),
                                                       dict(area=0.29, fill=0.93, sides=0, n=1, iou=0.9, mid=0.56))['kind'] is None)
for iou in (0.65, 0.7, 0.75, 0.8, 0.85):
    for fill in (0.5, 0.6, 0.75):
        expect(f"tilted sheet (IoU {iou}, fill {fill}) not asked",
               K.image_cues('flat', dict(method='detector', guess=False, area=0.3),
                            dict(area=0.28, fill=fill, sides=0, n=1, iou=iou, mid=0.6))['kind'] is None)
# the earlier cups (no usable depth): asked
for q, fg in [(0.232, dict(area=0.169, fill=0.67, sides=0, n=1, iou=0.48, mid=0.53)),
              (0.399, dict(area=0.133, fill=0.71, sides=0, n=1, iou=0.10, mid=0.20))]:
    expect(f"cup {fg['area']}: asked", K.image_cues('flat', dict(method='detector', guess=False, area=q), fg)['kind'] == 'craft')


# A tall thing running in from the photo's edge into a detector outline: asks; into a Vision outline: no opinion.
def t_table(x, y):
    return 1 / 0.3 + 2.0 * (y - 0.5)


def bottle(x, y):
    if 0.4 <= x <= 0.6 and y <= 0.7:
        return 1 / t_table(x, y) - (1 / t_table(x, 0.7) - 0.2 * (0.7 - y) / 0.7)
    return 0.0


cut = smap(columns=120, rows=160, table=t_table, height=bottle)
r = K.classify(cut, quad(0.2, 0.4, 0.8, 0.9), trusted=False)
expect("tall thing from the edge into a detector outline: ask (tallAtEdge)", r['reason'] == 'tallAtEdge'
       and K.action(r, 'flat') == 'suggest' and r['s']['edgePeak'] >= K.EDGE_TALL_PEAK)
r = K.classify(cut, quad(0.2, 0.4, 0.8, 0.9), trusted=True)
expect("…into a Vision outline: edgeObject", r['reason'] == 'edgeObject' and K.action(r, 'flat') == 'keep')

print("failures:", fails)
sys.exit(1 if fails else 0)

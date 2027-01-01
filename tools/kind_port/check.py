#!/usr/bin/env python3
"""Runs the depth scenes of FridgeMuseumTests (DepthKindTests, KindRealDataTests) through the Python port of
KindClassifier and checks the same expectations — a quick way to try a threshold change without the CI.
Also runs the photo-cue numbers of the owner's diagnostics cards (12/9: cups; A–E) through the cue rules, the 12/9
third-round cards (lifted paper on a Vision sheet, crafts that switch) and the depth cut-out scenes (cutout.py).
1.6: the real-size table-top rule (box_from_above / coffee_table in synth.py, printed against the 1.5 rule) and, when
pillow-heif is installed, run_real.py's self-test on synthetic HEICs. fix/kind-tables: whole children's tables, big boxes
and what stands on or beside them, as rooms (synth.Room), printed against 1.5 and 1.6.0.
usage: python3 tools/kind_port/check.py   (needs numpy, scipy; pillow, pillow-heif for the run_real.py self-test)"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np  # noqa: E402
from port import DepthMap, Rng  # noqa: E402
from synth import smap, dome, quad, SHEET  # noqa: E402
import classify as K  # noqa: E402
import cutout as C  # noqa: E402
import paper as PP  # noqa: E402
from port import components, quad_area  # noqa: E402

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
expect("rejected outline → the middle of the photo; clean there (12/10 round 5: table 100 %, nothing at the edge, cup "
       "~17 cm) → switches", r['kind'] == 'craft' and r['conf'] >= 0.75 and K.action(r, 'flat') == 'switch'
       and r['s']['region'] == 'center' and r['s'].get('fallback', '').startswith('noPlane') and not r['s'].get('fallbackCapped'))


def cup_with_fold(x, y):
    fold = 0.02 if 0.84 <= y <= 0.88 else 0.0                      # a bed-sheet fold across the photo, to both sides
    return max(cup(0.36, 0.64, 0.22, 0.78, 0.28)(x, y), fold)


r = K.classify(smap(columns=120, rows=160, table=table, height=cup_with_fold), quad(0.1, 0.02, 0.9, 0.32), trusted=False)
expect("rejected outline, middle not clean (a fold running off the photo): still only asks", r['kind'] == 'craft'
       and r['conf'] <= 0.7 and K.action(r, 'flat') == 'suggest' and r['s'].get('fallbackCapped') and r['s']['edge'] > 0.01)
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



# ---- 12/9 third round (ce2ee55 on the device; KindRealDataTests.KindRound3Tests) ----
def sheet_scene(dist, q, noise, h0, a, cx, cy, c, s0, layers, extra=None):
    """A sheet Vision found (q) on a table at `dist`: lifted h0, rising a * r^2 from (cx, cy) and c * t^2 past u + v = s0
    (a curled corner), plus flat layers (u, v, half width, half height, thickness) — booklets, sleeves, collages."""
    x0, y0 = q[0]
    x1, y1 = q[2]

    def table(x, y):
        return 1 / dist + 2.0 * (y - 0.5)

    def height(x, y):
        if not (x0 <= x <= x1 and y0 <= y <= y1):
            return 0.0
        u, v = (x - x0) / (x1 - x0), (y - y0) / (y1 - y0)
        z = h0 + a * ((u - cx) ** 2 + (v - cy) ** 2)
        t = u + v - s0
        if t > 0:
            z += c * t * t
        for (lu, lv, lw, lh, lt) in layers:
            if abs(u - lu) < lw and abs(v - lv) < lh:
                z += lt
        return z if extra is None else z + extra(x, y)
    return smap(columns=120, rows=160, noise=noise, table=table, height=height)


PAPER_CARDS = [
    # name, outline (Vision), scene, card: peak / high / sheet p98
    ("collage 1 (0.32 m, old build: craft 0.70 tall)", quad(0.28, 0.33, 0.72, 0.77),
     (0.32, 0.005, 0.0036, 0.0062, 0.77, 0.40, 0.037, 1.24,
      [(0.27, 0.59, 0.26, 0.17, 0.0016), (0.17, 0.56, 0.02, 0.12, 0.002), (0.44, 0.27, 0.07, 0.02, 0.0018),
       (0.30, 0.82, 0.16, 0.17, 0.0015)])),
    ("contact book in a sleeve (0.37 m: craft 0.60 someRelief)", quad(0.23, 0.27, 0.77, 0.81),
     (0.37, 0.006, 0.0, 0.0248, 0.38, 0.44, 0.066, 1.56,
      [(0.78, 0.49, 0.20, 0.13, 0.0026), (0.77, 0.23, 0.10, 0.076, 0.0037), (1.0, 0.87, 0.095, 0.046, 0.0019)])),
    ("collage 2 (0.35 m: craft 0.60 someRelief)", quad(0.31, 0.36, 0.69, 0.735),
     (0.35, 0.004, 0.0033, 0.0161, 0.36, 0.56, 0.015, 1.27,
      [(0.74, 0.53, 0.11, 0.13, 0.006), (0.23, 0.35, 0.20, 0.062, 0.0014)])),
]
for name, q, (dist, noise, *rest) in PAPER_CARDS:
    m = sheet_scene(dist, q, noise, *rest)
    saved = K.PAPER_RAISED
    K.PAPER_RAISED = 2.0
    old = K.classify(m, q)
    K.PAPER_RAISED = saved
    r = K.classify(m, q)
    s = r['s']
    expect(f"{name}: before = craft, asked", old['kind'] == 'craft' and K.action(old, 'flat') != 'keep')
    expect(f"{name}: now liftedPaper, no question", r['kind'] == 'flat' and r['reason'] == 'liftedPaper'
           and K.action(r, 'flat') == 'keep' and s['peak'] < 0.12 and s['high'] <= 0.06 and s['sheetP98'] < 0.03)
    expect(f"{name}: a detector outline is not trusted that way", K.classify(m, q, trusted=False)['reason'] != 'liftedPaper')
# 12/9 review (NO-GO on 704b5db): small crafts on a lifted sheet were hidden (largest object's peak, p98 only).
NOTEBOOK = quad(0.3, 0.3, 0.7, 0.75)


def notebook(extra=None):
    return sheet_scene(0.35, NOTEBOOK, 0.003, 0.01, 0, 0, 0, 0, 9, [], extra)


clay3 = dome(0.5, 0.55, 0.03, 0.03)


def box25(x, y):
    return 0.025 if abs(x - 0.5) < 0.03 and abs(y - 0.55) < 0.04 else 0.0


def post10(x, y):
    return 0.10 if abs(x - 0.5) < 0.012 and abs(y - 0.55) < 0.012 else 0.0


book_q, (book_d, book_n, *book_p) = PAPER_CARDS[1][1], PAPER_CARDS[1][2]
coll_q, (coll_d, coll_n, *coll_p) = PAPER_CARDS[2][1], PAPER_CARDS[2][2]
for name, q, m in [("contact book + 3 cm clay", book_q, sheet_scene(book_d, book_q, book_n, *book_p, clay3)),
                   ("collage 2 + 3 cm clay", coll_q, sheet_scene(coll_d, coll_q, coll_n, *coll_p, clay3)),
                   ("1 cm notebook + 3 cm clay", NOTEBOOK, notebook(clay3)),
                   ("1 cm notebook + 2.5 cm box", NOTEBOOK, notebook(box25))]:
    saved = K.PAPER_RAISED
    K.PAPER_RAISED = 2.0
    old = K.classify(m, q)
    K.PAPER_RAISED = saved
    r = K.classify(m, q)
    expect(f"{name}: craft, switch (as before round 3: {old['reason']} {old['conf']:.2f})", r['kind'] == 'craft'
           and r['reason'] != 'liftedPaper' and K.action(r, 'flat') == 'switch' and K.action(old, 'flat') == 'switch'
           and r['s']['sheetP995'] >= 0.045)
r = K.classify(sheet_scene(book_d, book_q, book_n, *book_p, post10), book_q)
expect("contact book + 10 cm thin post: asked (the tallest object counts, not the largest one's peak)",
       r['kind'] == 'craft' and r['reason'] != 'liftedPaper' and K.action(r, 'flat') == 'suggest'
       and r['s']['tallest'] > r['s']['peak'] and r['s']['tallest'] >= K.PAPER_PEAK)
r = K.classify(notebook(), NOTEBOOK)
expect("1 cm notebook alone: liftedPaper, no question", r['reason'] == 'liftedPaper' and K.action(r, 'flat') == 'keep')
for name, q, (dist, noise, *rest) in PAPER_CARDS:
    r = K.classify(sheet_scene(dist, q, noise, *rest), q)
    expect(f"{name}: sheet p99.5 {r['s']['sheetP995'] * 100:.1f} % under the high line", r['s']['sheetP995'] < 0.045)
r = K.classify(smap(height=lambda x, y: max(b(x, y) for b in blobs)), SHEET)
expect("clay on a Vision sheet stays craft (high > 6 %)", r['kind'] == 'craft' and r['s']['high'] > 0.06)
for cx in (0.45, 0.25):
    r = K.classify(smap(height=dome(cx, 0.5, 0.06, 0.025)), SHEET)
    expect(f"a small clay ball on a flat Vision sheet (x {cx}) is still asked", r['kind'] == 'craft' and K.action(r, 'flat') == 'suggest')


def amber_table(x, y):
    return 1 / 0.22 + 3.0 * (y - 0.5)


def amber_height(x, y):
    if y < 0.08:
        return 1 / amber_table(x, y) - 1.0
    z = 1 / amber_table(x, y)
    if x < 0.45 and y < 0.4:
        j = Rng(0xA3B + int(x * 30) * 64 + int(y * 40)).unit()
        z = min(z, 1 / amber_table(x, 0.4) * (1.15 + 0.2 * (j - 0.5)) - (0.4 - y) * 0.5)
    if 0.35 <= x <= 0.65 and 0.3 <= y <= 0.75:
        u = (x - 0.5) / 0.15
        z = min(z, 1 / amber_table(x, 0.75) - (0.75 - y) / 0.45 * 0.075 + 0.02 * u * u)
    return 1 / amber_table(x, y) - z


r = K.classify(smap(columns=120, rows=160, table=amber_table, height=amber_height), quad(0.02, 0.08, 0.98, 0.977), trusted=False)
expect("amber cup (depth, detector 86 %): craft 0.92 tall, switch", r['reason'] == 'tall' and r['conf'] >= 0.75
       and r['s']['planeSource'] == 'all' and r['s']['split'] and K.action(r, 'flat') == 'switch')


def white_table(x, y):
    return 1 / 0.26 + 2.5 * (y - 0.5)


def white_cup(x, y):
    if 0.36 <= x <= 0.64 and 0.3 <= y <= 0.72:
        u = (x - 0.5) / 0.14
        return 1 / white_table(x, y) - (1 / white_table(x, 0.72) - (0.72 - y) / 0.42 * 0.11 + 0.02 * u * u)
    return 0.0


r = K.classify(smap(columns=120, rows=160, table=white_table, height=white_cup), None)
expect("white cup on wood: craft 0.92, switch", r['reason'] == 'tall' and K.action(r, 'flat') == 'switch')


def ipad_table(x, y):
    return 1 / 0.35 + 2.0 * (y - 0.5)


def ipad_height(x, y):
    if y < 0.14:
        return 1 / ipad_table(x, y) - 1.2
    z = 1 / ipad_table(x, y)
    if x <= 0.35 and 0.14 <= y <= 0.42:
        z = min(z, 1 / ipad_table(x, 0.42) - 0.04)
    if x >= 0.65 and 0.14 <= y <= 0.4:
        z = min(z, 1 / ipad_table(x, 0.4) - 0.025)
    if 0.28 <= x <= 0.72 and 0.25 <= y <= 0.7:
        z = min(z, 1 / ipad_table(x, 0.7) - (0.7 - y) / 0.45 * 0.11)
    return 1 / ipad_table(x, y) - z


r = K.classify(smap(columns=120, rows=160, table=ipad_table, height=ipad_height), quad(0.025, 0.14, 0.975, 0.967), trusted=False)
expect("iPad in its case (detector 79 %): craft 0.92, switch", r['reason'] == 'tall' and r['s']['planeSource'] == 'all'
       and K.action(r, 'flat') == 'switch')


def plant_table(x, y):
    return 1 / 0.25 + 3.0 * (y - 0.5)


def plant_height(x, y):
    z = 1 / plant_table(x, y)
    if y < 0.12:
        z = 1.0
    if x >= 0.5 and y < 0.5:
        z = min(z, 1 / plant_table(x, 0.5) * 1.3 - (0.5 - y) * 0.4)
    if 0.15 <= x <= 0.42 and 0.45 <= y <= 0.8:
        u = (x - 0.285) / 0.135
        z = min(z, 1 / plant_table(x, 0.8) - (0.8 - y) / 0.35 * 0.09 + 0.02 * u * u)
    return 1 / plant_table(x, y) - z


r = K.classify(smap(columns=120, rows=160, table=plant_table, height=plant_height), quad(0.55, 0.04, 0.93, 0.44), trusted=False)
cues = K.image_cues('flat', dict(method='detector', guess=False, area=0.152),
                    dict(area=0.112, fill=0.78, sides=0, n=1, iou=0.0, mid=0.0))
expect("amber cup, older card (detector outline on the plant): tallAtEdge asks", r['reason'] == 'tallAtEdge'
       and r['s']['edge'] > 0.7 and r['s']['obj'] < 0.01 and K.action(r, 'flat') == 'suggest')
expect("…and its photo cues ask too (objectOnTable, beside)", cues['reason'] == 'objectOnTable'
       and K.action(K.combine(dict(kind=None, conf=0.0, reason='edgeObject'), cues), 'flat', 'imageCues') == 'suggest')


def marker_table(x, y):
    return 1 / 0.39 + 1.5 * (y - 0.79)


r = K.classify(smap(table=marker_table, height=lambda x, y: 0.02 if 0.53 <= x <= 0.70 and 0.73 <= y <= 0.85 else 0.0),
               quad(0.05, 0.3, 0.75, 0.98), trusted=False)
expect("marker box on white marble (detector outline): craft, not silenced", r['kind'] == 'craft'
       and K.action(r, 'flat') != 'keep' and abs(r['s']['peak'] - 0.061) < 0.01)


# ---- depth cut-out (DepthKindTests.DepthCutoutTests) ----
W_, H_ = 400, 300


def rect_alpha(x0, y0, x1, y1):
    a = np.zeros(W_ * H_, dtype=np.uint8)
    for y in range(int(y0 * H_), int(y1 * H_)):
        a[y * W_ + int(x0 * W_): y * W_ + int(x1 * W_)] = 255
    return a


expect("cut-out: flat table has no raised region", C.raised_region(smap()) is None)
boxes = smap(height=lambda x, y: 0.03 if (0.35 <= x <= 0.65 and 0.35 <= y <= 0.65) or (0.86 <= x <= 0.96 and 0.08 <= y <= 0.2) else 0)
reg = C.raised_region(boxes)
w, h = reg['w'], reg['h']
u = C.union(rect_alpha(0.35, 0.35, 0.5, 0.65), W_, H_, reg)
k = u['keep'] if u else np.zeros(w * h)
expect("cut-out: the box's missing half is added, the table and the far box are not",
       C.at(k, w, h, 0.6, 0.5) and C.at(k, w, h, 0.63, 0.62) and not C.at(k, w, h, 0.8, 0.5) and not C.at(k, w, h, 0.91, 0.14))
speck = np.zeros(W_ * H_, dtype=np.uint8)
for y in range(135, 150):
    speck[y * W_ + 180: y * W_ + 200] = 255
expect("cut-out: a speck of mask doesn't pull in the whole box", C.union(speck, W_, H_, reg) is None)
rk = C.relief_keep(reg)
expect("cut-out: relief alone keeps the box, not the small far one",
       C.at(rk, w, h, 0.5, 0.5) and not C.at(rk, w, h, 0.8, 0.5) and not C.at(rk, w, h, 0.91, 0.14))
pouch = smap(table=lambda x, y: 1 / 0.35 + 1.5 * (y - 0.5),
             height=lambda x, y: 0.06 if 0.35 <= x <= 0.65 and 0.45 <= y <= 0.8 else (0.02 if 0.38 <= x <= 0.62 and 0.25 <= y <= 0.45 else 0))
reg = C.raised_region(pouch)
w, h = reg['w'], reg['h']
plain = components(reg['mask'], w, h)
lab = lambda c, fx, fy: int(c['labels'][int(fy * h) * w + int(fx * w)])
split = C.pieces(reg, np.float32(0))
expect("cut-out: box and the pouch behind it were one plain piece, two split ones",
       lab(plain, 0.5, 0.6) != 0 and lab(plain, 0.5, 0.6) == lab(plain, 0.5, 0.3)
       and split['count'] == 2 and lab(split, 0.5, 0.6) != lab(split, 0.5, 0.3))
u = C.union(rect_alpha(0.35, 0.45, 0.5, 0.8), W_, H_, reg)
k = u['keep'] if u else np.zeros(w * h)
expect("cut-out: the box's right half is added, the pouch behind is not",
       C.at(k, w, h, 0.56, 0.6) and C.at(k, w, h, 0.62, 0.76) and not C.at(k, w, h, 0.5, 0.3)
       and not C.at(k, w, h, 0.42, 0.28) and not C.at(k, w, h, 0.58, 0.42) and not C.at(k, w, h, 0.8, 0.6))
expect("cut-out: the whole box in the mask adds nothing", C.union(rect_alpha(0.35, 0.45, 0.65, 0.8), W_, H_, reg) is None)
rk = C.relief_keep(reg)
expect("cut-out: relief alone keeps the box, not the pouch behind", C.at(rk, w, h, 0.5, 0.6) and not C.at(rk, w, h, 0.5, 0.3))

ipad = smap(columns=120, rows=160, table=ipad_table, height=ipad_height)
reg = C.raised_region(ipad)
w, h = reg['w'], reg['h']
plain = components(reg['mask'], w, h)
expect("cut-out (iPad card): iPad, pouch and tray were one plain piece",
       lab(plain, 0.5, 0.5) != 0 and lab(plain, 0.15, 0.3) == lab(plain, 0.5, 0.5) == lab(plain, 0.85, 0.3))
W_, H_ = 300, 400
for mask in ((0.3, 0.27, 0.7, 0.68), (0.28, 0.25, 0.5, 0.7)):
    u = C.union(rect_alpha(*mask), W_, H_, reg)
    k = u['keep'] if u else np.zeros(w * h)
    expect(f"cut-out (iPad card, mask {mask}): the iPad completed, the pouch and the tray behind it not",
           u is not None and C.at(k, w, h, 0.5, 0.5) and C.at(k, w, h, 0.5, 0.26) and C.at(k, w, h, 0.6, 0.5)
           and not C.at(k, w, h, 0.15, 0.3) and not C.at(k, w, h, 0.32, 0.2) and not C.at(k, w, h, 0.85, 0.3))



# ---- 12/9 round 4 (3c4fb75 / d69ad8d on the device; KindRealDataTests.KindRound4Tests, DepthCutoutTests) ----
def heart_table(x, y):
    return 1 / 0.32 + 2.5 * (y - 0.5)


def heart_height(x, y):
    """A stuffed fabric heart, ~4.7 cm, flat-topped pillow (superellipse), on a black table at 0.32 m."""
    dx, dy = (x - 0.5) / 0.17, (y - 0.5) / 0.19
    r2 = dx * dx + dy * dy
    return 0.047 * math.sqrt(1 - r2 * r2 * r2) if r2 < 1 else 0.0


HEART_Q = quad(0.365, 0.35, 0.635, 0.65)          # the detector's 8.1 % outline on its top
heart = smap(columns=120, rows=160, table=heart_table, height=heart_height)
saved = K.OBJTOP_P50, K.OBJTOP_HEIGHT, K.FLOAT_MIN
K.OBJTOP_P50, K.OBJTOP_HEIGHT, K.FLOAT_MIN = 9.0, 9.0, 9.0
r_old = K.classify(heart, HEART_Q, trusted=False)
K.OBJTOP_P50, K.OBJTOP_HEIGHT, K.FLOAT_MIN = saved
expect("heart (before): raisedSheet vetoed by the middle → outlineDisagrees, nothing asked",
       r_old['reason'] == 'outlineDisagrees' and K.action(r_old, 'flat') == 'keep')
r = K.classify(heart, HEART_Q, trusted=False)
s4 = r['s']
expect("heart: the outline floats (p50 14 %, raised 98 %, ring 88 %) → object top, craft 0.92, switch",
       r['kind'] == 'craft' and r['reason'] == 'tall' and r['conf'] >= 0.75 and K.action(r, 'flat') == 'switch'
       and s4['objectTop'] and s4['p50'] >= K.OBJTOP_P50 and abs(s4['inl'] - 0.877) < 0.02)
expect("heart under a Vision outline: sheet checks as before (no object-top rule)",
       not K.classify(heart, HEART_Q, trusted=True)['s'].get('objectTop'))
for name, q, m in [("contact book", book_q, sheet_scene(book_d, book_q, book_n, *book_p)),
                   ("collage 2", coll_q, sheet_scene(coll_d, coll_q, coll_n, *coll_p)),
                   ("collage 1", PAPER_CARDS[0][1], sheet_scene(PAPER_CARDS[0][2][0], PAPER_CARDS[0][1], PAPER_CARDS[0][2][1], *PAPER_CARDS[0][2][2:])),
                   ("1 cm notebook", NOTEBOOK, notebook()),
                   ("drawing on a 2.5 cm book", SHEET, book)]:
    r = K.classify(m, q, trusted=False)
    expect(f"{name} under a detector outline: no object top (p50 {r['s'].get('p50', 0) * 100:.1f} %)",
           not r['s'].get('objectTop'))


def remote_table(x, y):
    return 1 / 0.22 + 2.0 * (y - 0.5)


def remote_height(x, y):
    return 0.0135 if abs(x - 0.5) < 0.1 and abs(y - 0.55) < 0.25 else 0.0


r = K.classify(smap(columns=120, rows=160, noise=0.008, table=remote_table, height=remote_height),
               quad(0.33, 0.21, 0.67, 0.957), trusted=False)
expect("A/C remote on a bed sheet (detector 25.4 %): craft 0.92, switch, unchanged", r['reason'] == 'tall'
       and K.action(r, 'flat') == 'switch' and not r['s']['objectTop'] and abs(r['s']['raised'] - 0.398) < 0.02)


def doll_table(x, y):
    return 1 / 0.34 + 2.0 * (y - 0.5)


def doll_height(x, y):
    dx, dy = (x - 0.5) / 0.16, (y - 0.5) / 0.3
    r2 = dx * dx + dy * dy
    return 0.074 * math.sqrt(1 - r2) if r2 < 1 else 0.0


r = K.classify(smap(columns=120, rows=160, noise=0.005, table=doll_table, height=doll_height),
               quad(0.33, 0.2, 0.67, 0.853), trusted=False)
expect("toy doll on a black table (detector 22.2 %): craft 0.92, switch, unchanged", r['reason'] == 'tall'
       and K.action(r, 'flat') == 'switch')


# the charger: a MagSafe puck on a white mat; a wall with a socket and plug, a lamp (pole + base) behind it; Vision's
# mask holds them all, joined by the cable
def charger_table(x, y):
    return 1 / 0.39 + 3.0 * (y - 0.5)


def charger_height(x, y):
    z = 1 / charger_table(x, y)
    if y < 0.33 and x < 0.5:
        z = 1 / charger_table(x, 0.33)
        if 0.08 <= x <= 0.38 and 0.03 <= y <= 0.2:
            z -= 0.03
    if 0.35 <= x <= 0.4 and y < 0.4:
        z = min(z, 1 / charger_table(x, 0.4) - 0.005)
    dx, dy = (x - 0.37) / 0.09, (y - 0.4) / 0.04
    if dx * dx + dy * dy < 1:
        z = min(z, 1 / charger_table(x, y) - 0.01)
    dx, dy = (x - 0.5) / 0.13, (y - 0.56) / 0.08
    if dx * dx + dy * dy < 1:
        z = min(z, 1 / charger_table(x, y) - 0.04)
    return 1 / charger_table(x, y) - z


def in_ellipse(fx, fy, cx, cy, ax, ay):
    dx, dy = (fx - cx) / ax, (fy - cy) / ay
    return dx * dx + dy * dy < 1


def charger_mask(fx, fy):
    return (in_ellipse(fx, fy, 0.5, 0.56, 0.13, 0.08)                         # the puck
            or (0.08 <= fx <= 0.38 and 0.03 <= fy <= 0.2)                       # socket + plug
            or (0.04 <= fx < 0.12 and fy <= 0.26)                               # a strip of the wall
            or (0.35 <= fx <= 0.4 and fy < 0.4)                                 # lamp pole
            or in_ellipse(fx, fy, 0.37, 0.4, 0.09, 0.04)                        # lamp base
            or (0.2 <= fy <= 0.36 and abs(fx - (0.25 + (fy - 0.2) / 0.16 * 0.05)) < 0.006)   # cable down the wall
            or (0.36 <= fy <= 0.49 and abs(fx - (0.3 + (fy - 0.36) / 0.13 * 0.25)) < 0.008))  # …and over the mat


def mask_alpha(W, H, f):
    a = np.zeros(W * H, dtype=np.uint8)
    for y in range(H):
        fy = (y + 0.5) / H
        for x in range(W):
            if f((x + 0.5) / W, fy):
                a[y * W + x] = 255
    return a


charger = smap(columns=120, rows=160, table=charger_table, height=charger_height)
reg = C.raised_region(charger)
w, h = reg['w'], reg['h']
t = C.trim_keep(mask_alpha(300, 400, charger_mask), 300, 400, reg)
k = t['keep'] if t else np.zeros(w * h)
expect("charger cut-out: only the puck stays (plug, wall, lamp pole and base, cable gone)",
       t is not None and C.at(k, w, h, 0.5, 0.56) and C.at(k, w, h, 0.6, 0.6) and not C.at(k, w, h, 0.25, 0.1)
       and not C.at(k, w, h, 0.08, 0.15) and not C.at(k, w, h, 0.375, 0.2) and not C.at(k, w, h, 0.33, 0.4)
       and not C.at(k, w, h, 0.42, 0.43)
       and k.sum() <= 1.05 * C.to_grid(mask_alpha(300, 400, lambda fx, fy: in_ellipse(fx, fy, 0.5, 0.56, 0.13, 0.08)), 300, 400, w, h).sum())
ipad = smap(columns=120, rows=160, table=ipad_table, height=ipad_height)
reg = C.raised_region(ipad)
w, h = reg['w'], reg['h']
rects = lambda *rs: (lambda fx, fy: any(x0 <= fx < x1 and y0 <= fy < y1 for (x0, y0, x1, y1) in rs))
t = C.trim_keep(mask_alpha(300, 400, rects((0.28, 0.25, 0.72, 0.7), (0.0, 0.14, 0.35, 0.42), (0.65, 0.14, 1.0, 0.4))), 300, 400, reg)
k = t['keep'] if t else np.zeros(w * h)
expect("iPad with the pouch and tray in Vision's mask: the iPad stays, they go",
       t is not None and C.at(k, w, h, 0.5, 0.5) and C.at(k, w, h, 0.5, 0.3) and not C.at(k, w, h, 0.15, 0.3)
       and not C.at(k, w, h, 0.85, 0.3))
expect("iPad alone in the mask: no trim", C.trim_keep(mask_alpha(300, 400, rects((0.3, 0.27, 0.7, 0.68))), 300, 400, reg) is None)
for name, m, rs in [("a craft running off both sides", smap(height=lambda x, y: 0.03 if 0.3 <= y <= 0.7 else 0), [(0.0, 0.3, 1.0, 0.7)]),
                    ("a hand from the edge at the craft's depth",
                     smap(height=lambda x, y: 0.03 if (0.4 <= x <= 0.6 and 0.4 <= y <= 0.6) or (x < 0.42 and 0.47 <= y <= 0.53) else 0),
                     [(0.4, 0.4, 0.6, 0.6), (0.0, 0.47, 0.42, 0.53)]),
                    ("a big craft off the edge beside a small thing",
                     smap(table=lambda x, y: 1 / 0.35 + 1.5 * (y - 0.5),
                          height=lambda x, y: 0.05 if x <= 0.45 and 0.3 <= y <= 0.7 else (0.03 if 0.55 <= x <= 0.65 and 0.45 <= y <= 0.6 else 0)),
                     [(0.0, 0.3, 0.45, 0.7), (0.55, 0.45, 0.65, 0.6)]),
                    ("a pompom on a plate running off the photo",
                     smap(height=lambda x, y: (0.015 + dome(0.4, 0.5, 0.06, 0.03)(x, y)) if x <= 0.7 and 0.2 <= y <= 0.8 else 0),
                     [(0.0, 0.2, 0.7, 0.8)]),
                    ("box and the pouch behind it (inside the photo, not far behind) both in the mask",
                     pouch, [(0.35, 0.45, 0.65, 0.8), (0.38, 0.25, 0.62, 0.45)])]:
    reg = C.raised_region(m)
    expect(f"no trim: {name}", reg is not None and C.trim_keep(mask_alpha(400, 300, rects(*rs)), 400, 300, reg) is None)



# ---- review of 654c6d4 (round 4 fixes) ----
def drawing_on_a_box(dist, box):
    return smap(columns=120, rows=160, table=lambda x, y: 1 / dist + 2.0 * (y - 0.5),
                height=lambda x, y: box if 0.2 <= x <= 0.8 and 0.25 <= y <= 0.75 else 0.0)


for dist, box in ((0.22, 0.025), (0.25, 0.03), (0.20, 0.02)):
    r = K.classify(drawing_on_a_box(dist, box), quad(0.2, 0.25, 0.8, 0.75), trusted=False)
    expect(f"drawing on a {box * 100:.1f} cm box at {dist} m (detector, p50 {r['s']['p50'] * 100:.1f} %): no object top, no switch",
           not r['s']['objectTop'] and abs(r['s']['objectTopHeight'] - box) < 0.002 and K.action(r, 'flat') != 'switch')
r = K.classify(heart, HEART_Q, trusted=False)
expect(f"heart: ~{r['s']['objectTopHeight'] * 100:.1f} cm >= 3.5 cm, still switches",
       r['s']['objectTopHeight'] >= K.OBJTOP_HEIGHT and K.action(r, 'flat') == 'switch')
r = K.classify(DepthMap(heart.w, heart.h, heart.d * 100), HEART_Q, trusted=False)
expect("heart with a non-metric disparity: object top by the relative 10 %, only asks",
       r['s']['objectTop'] and r['s'].get('objectTopHeight') is None and r['conf'] <= K.UNCERTAIN and K.action(r, 'flat') == 'suggest')


def skips_outline(r):
    """KindClassifier.flatRenderSkipsOutline (12/10 round 5; was outlineIsObjectTop): the flat preview doesn't warp to
    the outline (whole photo instead) — a craft verdict (switch or question) on a rejected or floating outline; not
    tallAtEdge (about something reaching in from the photo's edge, not the outline: review of 814b49b)."""
    sc = r['s']
    if r['kind'] != 'craft' or r['reason'] == 'tallAtEdge' or r['conf'] < 0.55:
        return False
    rejected = any(sc.get('fallback', '').startswith(x) for x in K.FALLBACK_REASONS)
    if r.get('basis', 'depth') != 'depth':
        return rejected                                   # 12/10 round 6: the photo's cues count on a rejected outline
    return bool(rejected or sc.get('objectTop') or (sc.get('objectTopHeight') or 0) >= K.FLOAT_MIN)


held = smap(columns=120, rows=160, table=lambda x, y: 1 / 0.3 + 2.0 * (y - 0.5),
            height=lambda x, y: 0.06 if (0.25 <= x <= 0.75 and 0.25 <= y <= 0.75) or (x < 0.25 and 0.45 <= y <= 0.6) else 0.0)
r = K.classify(held, quad(0.25, 0.25, 0.75, 0.75), trusted=False)
expect("hand-held drawing: floats (flag set) but no verdict (edgeObject) → still straightened to its outline",
       r['kind'] is None and r['reason'] == 'edgeObject' and r['s']['objectTop'] and not skips_outline(r)
       and r['s']['sheetP995'] < K.CURVED_TOP)
r = K.classify(heart, HEART_Q, trusted=False)
expect("heart: its outline is not warped to", skips_outline(r))
asked = dict(r, conf=K.UNCERTAIN)
expect("…nor when depth only asks (12/10 round 5)", skips_outline(asked))
expect("…but a weaker craft (0.5) is no verdict: warped", not skips_outline(dict(r, conf=0.5)))
T35 = lambda x, y: 1 / 0.35 + 1.5 * (y - 0.5)
left, right = dome(0.1, 0.5, 0.18, 0.03), dome(0.65, 0.5, 0.12, 0.04)
reg = C.raised_region(smap(table=T35, height=lambda x, y: max(left(x, y), right(x, y))))
expect("no trim: two clay pieces, the left one (3 cm) cut by the frame beside a 4 cm one",
       reg is not None and C.trim_keep(mask_alpha(400, 300, lambda fx, fy: left(fx, fy) > 0 or right(fx, fy) > 0), 400, 300, reg) is None)
piece = dome(0.7, 0.5, 0.06, 0.05)
reg = C.raised_region(smap(table=T35, height=lambda x, y: 0.02 if x <= 0.5 and 0.25 <= y <= 0.75 else max(0.0, piece(x, y))))
expect("no trim: a big 2 cm craft off the edge beside a 5 cm small piece",
       reg is not None and C.trim_keep(mask_alpha(400, 300, lambda fx, fy: (fx <= 0.5 and 0.25 <= fy <= 0.75) or piece(fx, fy) > 0),
                                       400, 300, reg) is None)



# ---- 12/10 round 5 (a6c4519 in a restaurant, 1x; KindRealDataTests.KindRound5Tests) ----
def a_table(x, y):
    return 1 / 0.5 + 2.5 * (y - 0.5)


def a_height(x, y):
    """A: a melamine bowl (~12 cm along the ray) at 0.5 m on a restaurant table; the room (2–3 m) above y = 0.22."""
    if y < 0.22:
        j = Rng(0x5A + int(x * 25) * 64 + int(y * 30)).unit()
        return 1 / a_table(x, y) - (2.0 + 1.0 * j)
    if 0.3 <= x <= 0.7 and 0.35 <= y <= 0.75:
        u = (x - 0.5) / 0.2
        return 1 / a_table(x, y) - (1 / a_table(x, 0.75) - (0.75 - y) / 0.4 * 0.12 + 0.03 * u * u)
    return 0.0


A_Q = quad(0.2, 0.02, 0.8, 0.355)                  # the detector's 20.1 % outline on the room behind
r = K.classify(smap(columns=120, rows=160, noise=0.004, table=a_table, height=a_height), A_Q, trusted=False)
expect("A: outline rejected (noPlane), the middle is clean (table ring, nothing at the edge, cm-tall) → switch, no warp",
       r['kind'] == 'craft' and r['reason'] == 'tall' and K.action(r, 'flat') == 'switch' and r['s']['region'] == 'center'
       and r['s'].get('fallback', '').startswith('noPlane') and not r['s'].get('fallbackCapped') and skips_outline(r)
       and r['s']['inl'] >= K.STRONG_INL and r['s']['edge'] < 0.01 and r['s']['obj'] >= K.STRONG_OBJ
       and r['s']['peakHeight'] >= K.STRONG_HEIGHT)


def b_table(x, y):
    return 1 / 0.28 + 3.0 * (y - 0.5)


def b_bowl(x, y):
    """B: a white bowl at 0.28 m — soup 5 cm, inside walls up to the 8.7 cm rim, the outside down to the table."""
    dx, dy = abs(x - 0.5) / 0.27, abs(y - 0.47) / 0.17
    rr = math.sqrt(math.sqrt(dx * dx * dx * dx + dy * dy * dy * dy))   # (Swift: same products, two square roots)
    if rr >= 1:
        return 0.0
    if rr < 0.55:
        return 0.05
    if rr < 0.85:
        return 0.05 + (rr - 0.55) / 0.3 * 0.037
    return 0.087 * math.sqrt(1 - (rr - 0.85) / 0.15)


def b_plates(x, y, joined):
    """Black plates (2.5 cm) either side, running off the photo; `joined`: the right one meets the bowl's side."""
    h = 0.025 if (x < 0.09 or x > 0.91) and 0.25 <= y <= 0.6 else 0.0
    if joined and x >= 0.75 and 0.4 <= y <= 0.54:
        h = max(h, 0.035)
    return h


B_Q = quad(0.27, 0.325, 0.73, 0.59)                 # the detector's 12.2 % outline on its inside
for joined in (False, True):
    m = smap(columns=120, rows=160, noise=0.008, table=b_table, height=lambda x, y, j=joined: max(b_bowl(x, y), b_plates(x, y, j)))
    r = K.classify(m, B_Q, trusted=False)
    if not joined:
        expect("B: the outline floats ~5.6 cm on the bowl; on its own → craft 0.92, switch, no warp",
               r['reason'] == 'tall' and K.action(r, 'flat') == 'switch' and r['s']['objectTop'] and skips_outline(r)
               and r['s']['objectTopHeight'] >= K.OBJTOP_HEIGHT)
    else:
        expect("B: the bowl joined to a plate off the photo (edgeObj, as on the card) → its curved floating top still asks, no warp",
               r['kind'] == 'craft' and r['reason'] == 'floatingTop' and K.action(r, 'flat') == 'suggest' and r['s']['objectTop']
               and r['s']['edge'] > 0.9 and r['s']['sheetP995'] >= K.CURVED_TOP and skips_outline(r))


def c_table(x, y):
    return 1 / 0.24 + 3.0 * (y - 0.5)


C_Q = quad(0.35, 0.4, 0.65, 0.693)                  # the detector's 8.8 % outline on its top
r = K.classify(smap(columns=120, rows=160, noise=0.002, table=c_table,
                    height=lambda x, y: 0.032 if 0.33 <= x <= 0.67 and 0.38 <= y <= 0.7 else 0.0), C_Q, trusted=False)
expect("C: a 3.2 cm power bank (2–3.5 cm band), the middle says craft → asks (0.7), no warp",
       r['kind'] == 'craft' and r['conf'] <= 0.7 and K.action(r, 'flat') == 'suggest' and r['s'].get('judgedOnMiddle')
       and not r['s']['objectTop'] and K.float_class(r) == 'band'
       and abs(r['s']['objectTopHeight'] - 0.032) < 0.002 and skips_outline(r))
r = K.classify(held, quad(0.25, 0.25, 0.75, 0.75), trusted=False)
expect("hand-held drawing: floats 6 cm but flat (no curved top) and its arm reaches the edge → no verdict, warped",
       r['kind'] is None and not skips_outline(r) and r['s']['sheetP995'] < K.CURVED_TOP)


def held_with(lift=0.06, dist=0.3, thumb=None):
    """KindRealDataTests.Round5Scene.handHeld: a drawing held `lift` above a table at `dist`, the arm to the photo's left
    edge, and a thumb pressing on its front (x0, x1, y0, y1 in the photo, its height above the sheet)."""
    def h(x, y):
        if thumb is not None and thumb[0] <= x <= thumb[1] and thumb[2] <= y <= thumb[3]:
            return lift + thumb[4]
        return lift if (0.25 <= x <= 0.75 and 0.25 <= y <= 0.75) or (x < 0.25 and 0.45 <= y <= 0.6) else 0.0
    return smap(columns=120, rows=160, table=lambda x, y: 1 / dist + 2.0 * (y - 0.5), height=h)


def thumb_on_sheet(share, high):
    """A thumb at the sheet's left edge (where the arm is), `share` of the 0.5 × 0.5 sheet, `high` above it."""
    half = share * 0.25 / 0.05 / 2
    return (0.25, 0.30, 0.525 - half, 0.525 + half, high)


# review of 814b49b: a thumb on a held sheet moved p99.5 to 3–6.5 % → floatingTop asked, whole-photo preview
HELD_Q = quad(0.25, 0.25, 0.75, 0.75)
grid = [(sh, hi, d) for sh in (0.007, 0.01, 0.02) for hi in (0.01, 0.015) for d in (0.3, 0.4)]
saved = K.CURVED_AREA
K.CURVED_AREA = 0.0
asked_before = sum(K.classify(held_with(dist=d, thumb=thumb_on_sheet(sh, hi)), HELD_Q, trusted=False)['reason'] == 'floatingTop'
                   for sh, hi, d in grid)
K.CURVED_AREA = saved
expect(f"held drawing + thumb, p99.5 only (814b49b): {asked_before} of {len(grid)} asked (floatingTop)", asked_before >= 6)
for sh, hi, d in grid:
    r = K.classify(held_with(dist=d, thumb=thumb_on_sheet(sh, hi)), HELD_Q, trusted=False)
    expect(f"held drawing + {sh * 100:.1f} % thumb {hi * 100:.1f} cm at {d} m (p99.5 {r['s']['sheetP995'] * 100:.1f} %, "
           f"area {r['s']['sheetRaised'] * 100:.1f} %): no verdict, warped",
           r['kind'] is None and r['reason'] == 'edgeObject' and not skips_outline(r))
r = K.classify(smap(columns=120, rows=160, noise=0.008, table=b_table, height=lambda x, y: max(b_bowl(x, y), b_plates(x, y, True))),
               B_Q, trusted=False)
expect(f"B joined: the curved top covers {r['s']['sheetRaised'] * 100:.0f} % of the outline (>= 8 %): still asks",
       r['reason'] == 'floatingTop' and r['s']['sheetRaised'] >= K.CURVED_AREA)
r = K.classify(held_with(lift=0.10), HELD_Q, trusted=False)
expect("a drawing held 10 cm up: tallAtEdge asks (as before), still straightened to its outline",
       r['kind'] == 'craft' and r['reason'] == 'tallAtEdge' and K.action(r, 'flat') == 'suggest' and r['s']['objectTop']
       and not skips_outline(r))
expect("heart: switches, not warped", skips_outline(K.classify(heart, HEART_Q, trusted=False)))
r = K.classify(drawing_on_a_box(0.22, 0.015), quad(0.2, 0.25, 0.8, 0.75), trusted=False)
expect("drawing on a 1.5 cm book at 0.22 m: below 2 cm, as before (no band, kept, warped)",
       K.float_class(r) is None and K.action(r, 'flat') == 'keep' and not skips_outline(r))
for dist, box in ((0.22, 0.025), (0.25, 0.03)):
    r = K.classify(drawing_on_a_box(dist, box), quad(0.2, 0.25, 0.8, 0.75), trusted=False)
    expect(f"drawing on a {box * 100:.1f} cm box at {dist} m: in the band, never switches (may ask now: {K.action(r, 'flat')})",
           K.float_class(r) == 'band' and K.action(r, 'flat') != 'switch')
for name, q, m in [("contact book", book_q, sheet_scene(book_d, book_q, book_n, *book_p)),
                   ("collage 2", coll_q, sheet_scene(coll_d, coll_q, coll_n, *coll_p)),
                   ("1 cm notebook", NOTEBOOK, notebook())]:
    r = K.classify(m, q, trusted=True)
    expect(f"{name} (Vision): no question, warped", K.action(r, 'flat') == 'keep' and not skips_outline(r))
    r = K.classify(m, q, trusted=False)
    expect(f"{name} (detector, as before round 5: {r['reason']}): never switched, warped",
           K.action(r, 'flat') != 'switch' and not skips_outline(r))


# ---- 12/10 round 6 (cards from the a6c4519 build, 1x; KindRealDataTests.Round6Scene / KindRound6Tests) ----
def round5(fn):
    """Runs fn with the rules of 2069f8d (round 5): every object counts for `tallest`, a split piece always caps
    without an outline, no table-top rule."""
    saved = K.TALLEST_INSIDE, K.TALLEST_MIN, K.SPLIT_SURE_OBJ, K.TABLE_TOP_HEIGHT
    K.TALLEST_INSIDE, K.TALLEST_MIN, K.SPLIT_SURE_OBJ, K.TABLE_TOP_HEIGHT = 0.0, 0.0, 9.0, 9.0
    try:
        return fn()
    finally:
        K.TALLEST_INSIDE, K.TALLEST_MIN, K.SPLIT_SURE_OBJ, K.TABLE_TOP_HEIGHT = saved


def r6_drawing_cotton(x, y):
    """(1) a drawing with cotton wool glued on, Vision 14 %, 0.43 m."""
    if not (0.31 <= x <= 0.69 and 0.36 <= y <= 0.73):
        return 0.0
    u, v = (x - 0.31) / 0.38, (y - 0.36) / 0.37
    h = 0.002 + 0.006 * ((u - 0.5) * (u - 0.5) + (v - 0.4) * (v - 0.4))
    if 0.2 <= u <= 0.8 and 0.15 <= v <= 0.7:
        h += 0.0075                                              # the cotton layer
    if 0.42 <= u <= 0.52 and 0.3 <= v <= 0.42:
        h += 0.013                                               # a thick tuft
    return h


R6_COTTON = smap(columns=120, rows=160, noise=0.003, table=lambda x, y: 1 / 0.43 + 2.0 * (y - 0.5), height=r6_drawing_cotton)
R6_COTTON_Q = quad(0.31, 0.36, 0.69, 0.73)


def r6_floor(x, y):
    return 1 / 0.94 + 0.6 * (y - 0.5)


def r6_table_top(x, y):
    return 1 / 0.66 + 2.0 * (y - 0.5)


def r6_on_table(x, y):
    return 0.205 <= y <= 0.875 and x <= 0.92 + 0.08 * (y - 0.21) / 0.66


def r6_living_room(x, y):
    """(2) a coffee table seen from standing height: the floor at ~0.94 m, the table top ~0.28 m above it (its own
    plane), off the photo's left edge, magazines (2 cm) at the left edge, a TV cabinet and a basket stool behind."""
    if y < 0.15:
        return 0.35
    if x > 0.84 and 0.06 <= y <= 0.3 and not r6_on_table(x, y):
        return 0.40
    if r6_on_table(x, y):
        h = 1 / r6_floor(x, y) - 1 / r6_table_top(x, y)
        if x < 0.1 and 0.4 <= y <= 0.62:
            h += 0.02
        return h
    return 0.0


R6_LIVING = smap(columns=120, rows=160, noise=0.009, table=r6_floor, height=r6_living_room)
R6_TABLE_Q = [(0.02, 0.22), (0.92, 0.21), (0.97, 0.85), (0.02, 0.87)]   # the detector's 57 % outline: the table top
R6_SHEET_Q = quad(0.33, 0.52, 0.707, 0.72)                               # the drawing on it


R6_CAT = smap(columns=120, rows=160, noise=0.004, table=lambda x, y: 1 / 0.69 + 1.5 * (y - 0.5), height=dome(0.42, 0.5, 0.22, 0.27))
R6_CAT_Q = quad(0.25, 0.3, 0.75, 0.78)
_folio = smap(columns=120, rows=160, noise=0.007, table=lambda x, y: 1 / 0.36 + 2.0 * (y - 0.5),
              height=lambda x, y: 0.002 if 0.35 <= x <= 0.65 and 0.4 <= y <= 0.79 else 0.0)
R6_FOLIO = DepthMap(_folio.w, _folio.h, _folio.d, low=True)
R6_FOLIO_Q = quad(0.35, 0.4, 0.65, 0.79)


def r6_cushion(x, y):
    """(8) a quilted cloud cushion (~4 cm) on a black desk at 0.30 m, a monitor stand along the top, a mat at the
    right."""
    h = dome(0.5, 0.52, 0.2, 0.039)(x, y)
    if y < 0.1:
        h = max(h, 0.05)
    if x > 0.92:
        h = max(h, 0.012)
    return h


R6_CUSHION = smap(columns=120, rows=160, noise=0.003, table=lambda x, y: 1 / 0.30 + 2.0 * (y - 0.5), height=r6_cushion)


def r6_counter(x, y):
    return 1 / 0.43 + 2.5 * (y - 0.5)


def r6_kitchen(x, y, tumbler=True, size=1.0):
    """(9) a tumbler (~20 cm) on a kitchen counter at 0.43 m; a clear cup off the left edge, a glass behind touching
    both in the photo, a jar off the right edge; the kitchen 1.5–2 m behind. `size` scales the tumbler's width."""
    t = 1 / r6_counter(x, y)
    if y < 0.3:
        j = Rng(0x9C + int(x * 20) * 64 + int(y * 30)).unit()
        return t - (1.5 + 0.5 * j)
    h = 0.0
    half = 0.17 * size
    if tumbler and 0.5 - half <= x <= 0.5 + half and 0.3 <= y <= 0.74:
        u = (x - 0.5) / half
        h = t - (1 / r6_counter(x, 0.74) + 0.02 * u * u)
    elif x < 0.17 and 0.36 <= y <= 0.72:
        h = t - (1 / r6_counter(x, 0.72) + 0.02)
    elif 0.15 <= x < 0.5 - half and 0.31 <= y <= 0.46:
        h = t - (1 / r6_counter(x, 0.46) + 0.01)
    elif x > 0.76 and 0.29 <= y <= 0.56:
        h = t - (1 / r6_counter(x, 0.56) + 0.01)
    return max(0.0, h)


def r6_folder(x, y, speck=True, beside=True):
    """(10) school papers in a clear folder (~1 cm) on a desk at 0.46 m (Vision 20.5 %), a bag beside its corner
    (10 cm, a sliver inside the outline) and a glare speck on the sleeve (1–2 readings at 10 cm)."""
    h = 0.0
    if 0.27 <= x <= 0.76 and 0.3 <= y <= 0.72:
        h = 0.0088 + 0.0035 * (x - 0.27) / 0.49
    if beside:
        h = max(h, dome(0.835, 0.255, 0.075, 0.10)(x, y))
    if speck and 0.300 <= x <= 0.310 and 0.680 <= y <= 0.688:
        h = 0.10
    return h


def r6_folder_map(speck=True, beside=True):
    return smap(columns=120, rows=160, noise=0.004, table=lambda x, y: 1 / 0.46 + 2.0 * (y - 0.5),
                height=lambda x, y: r6_folder(x, y, speck, beside))


R6_FOLDER_Q = quad(0.27, 0.3, 0.76, 0.72)

# (1) cotton-wool drawing: liftedPaper, no question — before and now
for name, fn in (("2069f8d", lambda: round5(lambda: K.classify(R6_COTTON, R6_COTTON_Q))), ("now", lambda: K.classify(R6_COTTON, R6_COTTON_Q))):
    r = fn()
    expect(f"(1) cotton-wool drawing ({name}): liftedPaper, no question",
           r['reason'] == 'liftedPaper' and K.action(r, 'flat') == 'keep' and r['s']['high'] > 0.01 and r['s']['raised'] >= 0.15)
# (2) the table top
r_old = round5(lambda: K.classify(R6_LIVING, R6_TABLE_Q, trusted=False))
expect(f"(2) table top as the outline, 2069f8d: floats ~{r_old['s']['objectTopHeight'] * 100:.0f} cm, edge "
       f"{r_old['s']['edge'] * 100:.0f} % → tallAtEdge asks", r_old['reason'] == 'tallAtEdge' and K.action(r_old, 'flat') == 'suggest')
r = K.classify(R6_LIVING, R6_TABLE_Q, trusted=False)
expect(f"(2) now: furniture-sized ({r['s'].get('tableTopHeight', 0) * 100:.0f} cm) → judged on the table top's plane: "
       f"{r['reason']} {r['conf']:.2f}, no question",
       r['kind'] == 'flat' and K.action(r, 'flat') == 'keep' and r['s']['planeSource'] == 'top'
       and r['s'].get('tableTopHeight', 0) >= K.TABLE_TOP_HEIGHT and not r['s'].get('objectTop') and not skips_outline(r))
r = K.classify(R6_LIVING, R6_SHEET_Q, trusted=False)
expect(f"(2) the drawing's own outline lies flat on the table: {r['reason']}, not floating, kept",
       r['kind'] != 'craft' and K.float_class(r) is None and not r['s'].get('fallback') and 'tableTopHeight' not in r['s'])
craft_on_table = smap(columns=120, rows=160, noise=0.009, table=r6_floor,
                      height=lambda x, y: r6_living_room(x, y) + dome(0.55, 0.55, 0.1, 0.08)(x, y))
r = K.classify(craft_on_table, R6_TABLE_Q, trusted=False)
expect(f"(2) an 8 cm craft standing on that table: craft {r['reason']} {r['conf']:.2f} (switch)",
       r['kind'] == 'craft' and K.action(r, 'flat') == 'switch' and r['s'].get('tableTopHeight'))
# not furniture: the heart, the bowls, the power bank, hand-held drawings, a tall box craft's top
for name, m, q in (("heart", heart, HEART_Q), ("hand-held drawing", held, quad(0.25, 0.25, 0.75, 0.75)),
                   ("drawing held 10 cm up", held_with(lift=0.10), HELD_Q)):
    r = K.classify(m, q, trusted=False)
    expect(f"{name}: no table top", 'tableTopHeight' not in r['s'])
box_craft = smap(columns=120, rows=160, noise=0.004, table=lambda x, y: 1 / 0.45 + 2.0 * (y - 0.5),
                 height=lambda x, y: 0.18 if 0.35 <= x <= 0.65 and 0.35 <= y <= 0.62 else 0.0)
r = K.classify(box_craft, quad(0.38, 0.38, 0.62, 0.6), trusted=False)
expect(f"an 18 cm box craft, the detector on its top (small, inside the photo): object top, {r['reason']} switch, no table",
       r['s'].get('objectTop') and 'tableTopHeight' not in r['s'] and K.action(r, 'flat') == 'switch')
# (4) cat, (6) folio, (8) cushion: unchanged
for name, fn, want in (("(4) cat on a rug", lambda: K.classify(R6_CAT, R6_CAT_Q, trusted=False), 'switch'),
                       ("(6) iPad folio", lambda: K.classify(R6_FOLIO, R6_FOLIO_Q, trusted=False), 'keep'),
                       ("(8) cloud cushion", lambda: K.classify(R6_CUSHION, None), 'switch')):
    r, o = fn(), round5(fn)
    expect(f"{name}: {r['kind']} {r['reason']} {r['conf']:.2f} → {want}, as with 2069f8d",
           K.action(r, 'flat') == want and K.action(o, 'flat') == want and r['reason'] == o['reason'])
r = K.classify(R6_FOLIO, R6_FOLIO_Q, trusted=False)
expect("(6) folio: flat level (low-quality map: 0.70), not skipped", r['reason'] == 'level' and not skips_outline(r))
# (9) the tumbler between a cup and a jar off the edges
m9 = smap(columns=120, rows=160, noise=0.003, table=r6_counter, height=r6_kitchen)
o = round5(lambda: K.classify(m9, None))
r = K.classify(m9, None)
expect(f"(9) tumbler, 2069f8d: split → craft 0.70, asked", o['s']['split'] and o['conf'] <= 0.7 and K.action(o, 'flat') == 'suggest')
expect(f"(9) now: obj {r['s']['obj'] * 100:.0f} %, ~{r['s']['peakHeight'] * 100:.0f} cm, split but sure → switch",
       r['s']['split'] and r['s']['splitSure'] and r['reason'] == 'tall' and K.action(r, 'flat') == 'switch'
       and r['s']['edge'] > 0.02)
r = K.classify(smap(columns=120, rows=160, noise=0.003, table=r6_counter, height=lambda x, y: r6_kitchen(x, y, tumbler=False)), None)
expect(f"(9) without the tumbler (only things off the edges): {r['reason']}, never a switch", K.action(r, 'flat') != 'switch')
r = K.classify(smap(columns=120, rows=160, noise=0.003, table=r6_counter, height=lambda x, y: r6_kitchen(x, y, size=0.3)), None)
expect(f"(9) a small split piece (obj {r['s']['obj'] * 100:.1f} %): still only asked",
       r['s']['split'] and not r['s']['splitSure'] and K.action(r, 'flat') != 'switch')
# (10) the folder of school papers
for speck, beside in ((True, True), (True, False), (False, True)):
    m10 = r6_folder_map(speck, beside)
    o = round5(lambda: K.classify(m10, R6_FOLDER_Q))
    r = K.classify(m10, R6_FOLDER_Q)
    tag = ("speck" if speck else "") + (" + bag beside" if beside else "")
    if speck:
        expect(f"(10) folder, {tag}, 2069f8d: top {o['s']['tallest'] * 100:.0f} % → asked ({o['reason']})",
               o['s']['tallest'] >= K.PAPER_PEAK and K.action(o, 'flat') == 'suggest')
    expect(f"(10) folder, {tag}, now: top {r['s']['tallest'] * 100:.1f} % → {r['reason']}, no question",
           r['s']['tallest'] < K.PAPER_PEAK and K.action(r, 'flat') == 'keep' and r['reason'] in ('liftedPaper', 'outlineDisagrees'))
# the round-3 review crafts on lifted sheets still count (a 10 cm post, 3 cm clay): checked above with the new rule
# (5) hairbrush, (7) globe: depth has no verdict on the rejected outline; the photo's cues ask → no warp
for name, fallback, paper_area, fg in (
        ("(5) hairbrush", "noisy ring 80.3%", 0.239, dict(area=0.079, fill=0.30, sides=0, n=1, iou=0.22, mid=0.49)),
        ("(7) globe", "noPlane ring 33.7%", 0.694, dict(area=0.201, fill=0.77, sides=0, n=1, iou=0.27, mid=0.79))):
    depth = dict(kind=None, conf=0.0, reason='noPlane', s=dict(fallback=fallback))
    cues = K.image_cues('flat', dict(method='detector', guess=False, area=paper_area, document=False), fg)
    final = dict(K.combine(depth, cues))
    final.setdefault('s', depth['s'])
    expect(f"{name}: cues {cues['reason']} ask; rejected outline → whole photo (2069f8d: depth alone, warped)",
           K.action(final, 'flat') == 'suggest' and skips_outline(final) and not skips_outline(depth))
    plain = dict(final, s=dict())
    expect(f"{name}: the same question on an outline that wasn't rejected: still straightened", not skips_outline(plain))
held_cues = dict(kind='craft', conf=0.6, reason='objectOnTable', basis='imageCues',
                 s=K.classify(held, quad(0.25, 0.25, 0.75, 0.75), trusted=False)['s'])
expect("hand-held drawing + a cue question (floating outline, not rejected): still straightened", not skips_outline(held_cues))


# ---- 12/11 round 7 (b2003df: a coloured A5 brochure on an office desk; PaperRound7Tests) ----
MW, MH = 480, 640                                          # Vision's foreground mask on the 640 px copy (portrait)
_ys, _xs = np.mgrid[0:MH, 0:MW]
_X, _Y = _xs + 0.5, _ys + 0.5


def m_rect(cx, cy, long, short, deg):
    c, s_ = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    u, v = (_X - cx) * c + (_Y - cy) * s_, -(_X - cx) * s_ + (_Y - cy) * c
    return ((np.abs(u) < long / 2) & (np.abs(v) < short / 2)).astype(np.uint8).reshape(-1) * 255


def m_disc(cx, cy, r):
    return (((_X - cx) ** 2 + (_Y - cy) ** 2) < r * r).astype(np.uint8).reshape(-1) * 255


def m_poly(q):
    qq = [(a * MW, b * MH) for a, b in q]
    sd = [(qq[(i + 1) % 4][0] - qq[i][0]) * (_Y - qq[i][1]) - (qq[(i + 1) % 4][1] - qq[i][1]) * (_X - qq[i][0]) for i in range(4)]
    inside = ((sd[0] >= 0) & (sd[1] >= 0) & (sd[2] >= 0) & (sd[3] >= 0)) | ((sd[0] <= 0) & (sd[1] <= 0) & (sd[2] <= 0) & (sd[3] <= 0))
    return inside.astype(np.uint8).reshape(-1) * 255


BROCHURE_A = [(0.548, 0.413), (0.699, 0.5), (0.486, 0.655), (0.322, 0.519)]   # card A's brochure, 0.5x from standing
FOCAL_05X = 13 * math.hypot(MW, MH) / 43.27                                   # 13 mm equivalent in mask pixels
masks7 = dict(sheet=m_rect(240, 330, 150, 106, 30), brochure=m_poly(BROCHURE_A), disc=m_disc(240, 330, 60),
              strip=m_rect(240, 330, 210, 70, 20),
              snowman=np.maximum(m_disc(240, 360, 55), m_disc(240, 280, 35)))
ms = {k: PP.mask_sheet(v, MW, MH, FOCAL_05X if k == 'brochure' else None) for k, v in masks7.items()}
expect(f"A5 sheet mask turned 30°: fit {ms['sheet']['fit']:.3f}, {ms['sheet']['aspect']:.3f}:1 → a sheet, long side on top",
       PP.is_sheet(ms['sheet']) and abs(ms['sheet']['aspect'] - 1.414) < 0.03 and ms['sheet']['fit'] > 0.95
       and math.hypot(ms['sheet']['quad'][1][0] - ms['sheet']['quad'][0][0], (ms['sheet']['quad'][1][1] - ms['sheet']['quad'][0][1]) * MH / MW) * MW > 140)
expect(f"card A's brochure (perspective, 0.5x focal): fit {ms['brochure']['fit']:.3f}, {ms['brochure']['aspect']:.3f}:1, "
       f"{ms['brochure']['area'] * 100:.1f} % → a sheet", PP.is_sheet(ms['brochure']) and ms['brochure']['area'] < 0.05)
for k in ('disc', 'strip', 'snowman'):
    expect(f"{k} mask: fit {ms[k]['fit']:.3f}, {ms[k]['aspect']:.2f}:1 → no sheet", not PP.is_sheet(ms[k]))
# the cue without a sheet: a flat rectangular mask is not asked about, other shapes still are
for k, want in (('sheet', 'noCue'), ('brochure', 'noCue'), ('disc', 'objectNoSheet'), ('snowman', 'objectNoSheet')):
    plain = PP.mask_sheet(*PP.cue_grid(masks7[k], MW, MH))    # ForegroundCues.measure: its 200 px grid, the default lens
    fg = dict(area=0.046, fill=0.50, sides=0, n=1, quadFit=plain['fit'], quadAspect=plain['aspect'])
    r = K.image_cues('flat', dict(method='none', guess=True, area=0.0), fg)
    expect(f"no sheet, one {k}-shaped foreground (quad {plain['fit']:.2f} {plain['aspect']:.2f}:1): {r['reason']}", r['reason'] == want)
r = K.image_cues('flat', dict(method='none', guess=True, area=0.0), dict(area=0.046, fill=0.50, sides=0, n=1))
expect("…card A's numbers without the quad measurement (as before): objectNoSheet", r['reason'] == 'objectNoSheet')
# card B: the detector's 7.8 % strip (det 0.42) inside the brochure
ASPECT = 270 / 360
B_BROCHURE = [(0.476, 0.382), (0.747, 0.454), (0.555, 0.707), (0.203, 0.58)]
B_STRIP = [(0.36, 0.47), (0.70, 0.50), (0.555, 0.707), (0.203, 0.58)]   # the orange part (its silver corner cut)
B_MAT = [(0.0, 0.18), (0.95, 0.12), (0.99, 0.62), (0.0, 0.78)]
expect(f"B: the strip ({PP.quad_area(B_STRIP) * 100:.1f} %, {PP.sheet_aspect(B_STRIP, ASPECT):.1f}:1, det 0.42) is doubtful",
       PP.detector_is_doubtful(B_STRIP, 0.42, ASPECT) and PP.detector_is_doubtful(B_STRIP, 0.8, ASPECT))
expect("…an A4-shaped detector outline at 0.8 is not", not PP.detector_is_doubtful([(0.2, 0.15), (0.8, 0.15), (0.8, 0.786), (0.2, 0.786)], 0.8, ASPECT))
alt = PP.sheet_around_detector(B_STRIP, [dict(quad=B_MAT, source='rectangles', score=0.25),
                                         dict(quad=B_BROCHURE, source='foreground', score=1.0)], ASPECT)
expect("B: the foreground sheet around the strip replaces it (not the desk mat around both)", alt is not None and alt['quad'] == B_BROCHURE)
expect("B: with only the desk mat (> 4x the strip): the strip stays",
       PP.sheet_around_detector(B_STRIP, [dict(quad=B_MAT, source='rectangles', score=0.25)], ASPECT) is None)
# review of ac483f5: a correct A4 detector outline that is only weak (det 0.45) on an A3 place mat Vision found
A4_DRAWING = quad(0.3, 0.3, 0.7, 0.7243)                    # 0.4 x 0.4243 of a 3:4 photo = A4
A3_MAT = quad(0.18, 0.1728, 0.82, 0.8517)                   # 2.56x it, also A-series
OWN = quad(0.304, 0.304, 0.696, 0.7198)                      # Vision's own box of the drawing, 0.96x
expect(f"A4 drawing, det 0.45 ({PP.sheet_aspect(A4_DRAWING, ASPECT):.3f}:1): doubtful by its score only",
       PP.detector_is_doubtful(A4_DRAWING, 0.45, ASPECT) and PP.aspect_score(PP.sheet_aspect(A4_DRAWING, ASPECT)) >= 0.9)
expect(f"…on an A3 mat ({PP.quad_area(A3_MAT) / PP.quad_area(A4_DRAWING):.2f}x): not swapped to the mat",
       PP.sheet_around_detector(A4_DRAWING, [dict(quad=A3_MAT, source='rectangles', score=0.8)], ASPECT) is None)
alt = PP.sheet_around_detector(A4_DRAWING, [dict(quad=A3_MAT, source='rectangles', score=0.8),
                                            dict(quad=OWN, source='document', score=0.78)], ASPECT)
expect(f"…with Vision's own box of the drawing ({PP.quad_area(OWN) / PP.quad_area(A4_DRAWING):.2f}x): that one",
       alt is not None and alt['quad'] == OWN)


# ---- 1.6 (fix/v16-kind): furniture by the outline's real size (KindV16Tests) ----
from synth import box_from_above, coffee_table, floor_dome, table_dome, F1X  # noqa: E402


def v15(fn):
    """Runs fn with the 1.5 table-top rule (12/10 round 6): >= 15 cm and (>= 40 % of the photo or off its edge); the
    middle-of-photo cross-check also on table tops."""
    K.V15_TABLE_RULE = True
    try:
        return fn()
    finally:
        K.V15_TABLE_RULE = False


def cm(v):
    return f"{v * 100:.0f}" if v is not None else "?"


# a big cardboard-box craft (16–20 cm, ~30 cm wide) seen from straight above, its top filling >= 40 % of the photo
for wd, ln, tall, top in ((0.30, 0.30, 0.18, 0.35), (0.30, 0.30, 0.16, 0.35), (0.30, 0.30, 0.20, 0.35),
                          (0.30, 0.40, 0.18, 0.40)):
    m, q = box_from_above(wd, ln, tall, top)
    fn = (lambda m=m, q=q: K.classify(m, q, trusted=False))
    o, r = v15(fn), fn()
    s_ = r['s']
    expect(f"box {cm(wd)}x{cm(ln)} cm, {cm(tall)} cm tall, from above (outline {quad_area(q) * 100:.0f} %): 1.5 "
           f"{o['reason']} {K.action(o, 'flat')}; now ~{cm(s_.get('outlineLong'))}x{cm(s_.get('outlineShort'))} cm → "
           f"{r['kind']} {r['reason']} {r['conf']:.2f} {K.action(r, 'flat')}",
           quad_area(q) >= K.TABLE_TOP_AREA and 'tableTopHeight' in o['s'] and K.action(o, 'flat') == 'keep'
           and 'tableTopHeight' not in s_ and s_.get('objectTop') and K.action(r, 'flat') == 'switch'
           and abs(s_['outlineLong'] - (max(wd, ln) - 0.02)) < 0.02 and abs(s_['outlineShort'] - (min(wd, ln) - 0.02)) < 0.02
           and skips_outline(r))
# the same box cut by the photo's edge: only part of it shows — still a table top (as in 1.5; known trade-off)
m, q = box_from_above(0.30, 0.30, 0.18, 0.35, shift=0.12)
r = K.classify(m, q, trusted=False)
expect(f"box running off the photo's left edge (outline {quad_area(q) * 100:.0f} %, ~{cm(r['s'].get('outlineLong'))}x"
       f"{cm(r['s'].get('outlineShort'))} cm of it in the photo): still a table top, as in 1.5 ({r['reason']})",
       'tableTopHeight' in r['s'] and r['s']['outlineLong'] < K.TABLE_TOP_SPAN and K.action(r, 'flat') == 'keep')
# a 70 x 45 cm coffee table, the whole of it in the photo, from standing height (13 % of the photo: a table top by its
# size alone, `tableTopBySize`) and crouching (47 %: round 6's rule). Both keep the middle-of-photo cross-check
# (coordinator's call): the middle sees the table itself → no verdict, the photo's cues decide (1.5 standing: switched)
A4 = (-0.20, -0.105, 0.097, 0.105)
for name, sin_t, cos_t, cam in (("standing (1.30 m, 53°)", 0.8, 0.6, 1.30), ("crouching (1.02 m, 74°)", 0.96, 0.28, 1.02)):
    def mags(u, v):
        return 0.02 if 0.22 <= u <= 0.33 and -0.12 <= v <= 0.1 else 0.0
    m, q, place = coffee_table(sin_t, cos_t, cam, things=mags)
    fn = (lambda m=m, q=q: K.classify(m, q, trusted=False))
    o, r = v15(fn), fn()
    s_ = r['s']
    by_size = quad_area(q) < K.TABLE_TOP_AREA
    want = r['kind'] is None and r['reason'] == 'outlineDisagrees' and s_['planeSource'] == 'top'
    if not by_size:
        want = want and o['reason'] == 'outlineDisagrees'
    expect(f"coffee table, {name} (outline {quad_area(q) * 100:.0f} %): 1.5 {o['kind']} {o['reason']} "
           f"{K.action(o, 'flat')}; now ~{cm(s_.get('outlineLong'))}x{cm(s_.get('outlineShort'))} cm, floats "
           f"~{cm(s_.get('tableTopHeight'))} cm → a table top{' by its size' if by_size else ''}: {r['kind']} {r['reason']} "
           f"{r['conf']:.2f}; 畫作 {K.action(r, 'flat')}, 勞作 {K.action(r, 'craft')}",
           want and K.action(r, 'flat') == 'keep' and K.action(r, 'craft') != 'switch'
           and s_.get('tableTopHeight', 0) >= K.TABLE_TOP_HEIGHT and bool(s_.get('tableTopBySize')) == by_size
           and not s_.get('objectTop') and not skips_outline(r)
           and abs(s_['outlineLong'] - 0.68) < 0.03 and abs(s_['outlineShort'] - 0.43) < 0.03
           and not (o['kind'] == 'flat' and K.action(o, 'flat') == 'keep' and by_size))
    a4 = place(*A4)
    if quad_area(a4) >= 0.05:   # (from standing, the A4 is under 5 % of the photo: no outline the check would use)
        sheet = K.classify(m, a4, trusted=False)
        expect(f"…the A4 drawing's own outline on it ({quad_area(a4) * 100:.0f} %) lies flat ({sheet['reason']}): "
               f"the render straightens that one",
               sheet['kind'] != 'craft' and K.float_class(sheet) is None and not sheet['s'].get('fallback')
               and 'tableTopHeight' not in sheet['s'])

    def craft(u, v):
        rr = math.sqrt((u - 0.08) * (u - 0.08) + v * v) / 0.1
        return mags(u, v) + (0.12 * math.sqrt(1 - rr * rr) if rr < 1 else 0.0)
    m2, q2, _ = coffee_table(sin_t, cos_t, cam, things=craft)
    r = K.classify(m2, q2, trusted=False)
    expect(f"…a 12 cm craft standing on it: {r['kind']} {r['reason']} {r['conf']:.2f} (switch)",
           r['kind'] == 'craft' and K.action(r, 'flat') == 'switch' and r['s'].get('tableTopHeight'))
# the lens: the photo's own (EXIF) when known, else the 1x camera's — the same here
m, q, _ = coffee_table(0.8, 0.6, 1.30)
for f_, tag in ((F1X, "the 1x lens"), (None, "no lens info (assumed 1x)")):
    r = K.classify(m, q, trusted=False, focal=f_)
    expect(f"coffee table, {tag}: ~{cm(r['s'].get('outlineLong'))} cm → table top", 'tableTopHeight' in r['s'])
# …a lens twice as long (48 mm EXIF): the same box from straight above (its corners at one distance) halves
m, q = box_from_above(0.30, 0.30, 0.18, 0.35)
a, b = K.classify(m, q, trusted=False), K.classify(m, q, trusted=False, focal=F1X * 2)
expect(f"box from above, 48 mm instead of 24 mm: ~{cm(b['s']['outlineLong'])} cm instead of ~{cm(a['s']['outlineLong'])}",
       abs(b['s']['outlineLong'] - a['s']['outlineLong'] / 2) < 0.002 and abs(b['s']['outlineShort'] - a['s']['outlineShort'] / 2) < 0.002)
# review of 1.6 (NO-GO): with the middle-of-photo cross-check gone on every table top, a flat 0.80–0.90 on the table
# switched 勞作 captures to 畫作 (a craft beside the table on the floor, low clay on it, a 55–60 cm box craft taken for a
# table). Now: flat on a table top only asks; the cross-check stays on round 6's table tops (off the photo's edge,
# >= 40 %); the size admits a table under 40 % only from 65 cm (55–60 cm boxes are crafts again, as in 1.5).
views = (("standing", 0.8, 0.6, 1.30), ("crouching", 0.96, 0.28, 1.02))
rev = []
for name, st, ct, cam in views:
    for fu, fv in ((0.55, 0.0), (0.0, -0.45), (0.45, -0.35)):
        rev.append((f"craft on the floor beside the whole table, {name}, at ({fu}, {fv}) m",
                    coffee_table(st, ct, cam, floor_things=floor_dome(fu, fv, sin_t=st))[:2]))
    for top, r0 in ((0.02, 0.05), (0.03, 0.05), (0.05, 0.08)):
        rev.append((f"{top * 100:.0f} cm dome on the whole table, {name}", coffee_table(st, ct, cam, things=table_dome(0, 0, r0, top))[:2]))
    rev.append((f"table off the photo's sides, craft on the floor in front, {name}",
                coffee_table(st, ct, cam, long=3.0, floor_things=floor_dome(0.0, -0.50, sin_t=st))[:2]))
for wd, ln, tall, top in ((0.55, 0.40, 0.20, 0.70), (0.60, 0.45, 0.25, 0.80), (0.55, 0.40, 0.20, 0.50)):
    rev.append((f"box {cm(wd)}x{cm(ln)}x{cm(tall)} from above at {top} m", box_from_above(wd, ln, tall, top)))
for tag, (m, q) in rev:
    fn = (lambda m=m, q=q: K.classify(m, q, trusted=False))
    o, r = v15(fn), fn()
    expect(f"review: {tag} (outline {quad_area(q) * 100:.0f} %): 1.5 {o['kind'] or 'unsure'} {o['reason']} {o['conf']:.2f} "
           f"(畫作 {K.action(o, 'flat')}, 勞作 {K.action(o, 'craft')}) → now {r['kind'] or 'unsure'} {r['reason']} "
           f"{r['conf']:.2f} (畫作 {K.action(r, 'flat')}, 勞作 {K.action(r, 'craft')}): a 勞作 capture is never switched to 畫作",
           K.action(r, 'craft') != 'switch')
for wd, ln, tall, top in ((0.55, 0.40, 0.20, 0.70), (0.60, 0.45, 0.25, 0.80)):
    m, q = box_from_above(wd, ln, tall, top)
    fn = (lambda m=m, q=q: K.classify(m, q, trusted=False))
    o, r = v15(fn), fn()
    expect(f"review: box {cm(wd)}x{cm(ln)}x{cm(tall)} ({quad_area(q) * 100:.0f} %, ~{cm(r['s'].get('outlineLong'))} cm) "
           f"as a 畫作 capture: {r['kind']} {r['reason']} {r['conf']:.2f} {K.action(r, 'flat')}, as in 1.5",
           (r['kind'], r['reason'], round(r['conf'], 2), K.action(r, 'flat')) == (o['kind'], o['reason'], round(o['conf'], 2), K.action(o, 'flat'))
           and K.action(r, 'flat') == 'switch' and 'tableTopHeight' not in r['s'])
# a flat verdict on a round-6 table top (off the photo's edge) switched 勞作 captures to 畫作 in 1.5 too: now it asks
m, q, _ = coffee_table(0.96, 0.28, 1.02, long=3.0)
r = K.classify(m, q, trusted=False)
expect(f"table off the photo's sides, nothing on it: flat {r['reason']} {r['conf']:.2f} → 畫作 {K.action(r, 'flat')}, 勞作 "
       f"{K.action(r, 'craft')} (1.5: switch)", r['kind'] == 'flat' and K.action(r, 'craft') == 'suggest' and K.action(r, 'flat') == 'keep')
# coordinator's call: a whole coffee table with a 2–5 cm dome on it, captured as 畫作, is never a sure flat (no verdict,
# a question, or a craft — the photo's cues may still ask)
for name, st, ct, cam in views:
    for top, r0 in ((0.02, 0.05), (0.03, 0.05), (0.05, 0.08)):
        m, q, _ = coffee_table(st, ct, cam, things=table_dome(0, 0, r0, top))
        r = K.classify(m, q, trusted=False)
        expect(f"whole coffee table + {top * 100:.0f} cm dome, {name}, as a 畫作 capture: {r['kind'] or 'unsure'} "
               f"{r['reason']} {r['conf']:.2f} — not a sure flat", not (r['kind'] == 'flat' and r['conf'] >= K.SWITCH))
# re-review: depth that reads 20 % short (disparity / 0.8) must not turn a drawing on a 55–63 cm children's table
# (>= 40 % of the photo, inside it) into a switch to 勞作 (tableTopSpan 0.40, was 0.50); 30 x 30 and 35 x 35 boxes still
# switch for depth reading 20 % short to 20 % long


def depth_scaled(m, k):
    d = m.d.astype(np.float64)
    return DepthMap(m.w, m.h, np.where(d > 0, d / k, 0.0).astype(np.float32))


for long_, deep, legs, cam in ((0.55, 0.40, 0.45, 0.90), (0.60, 0.40, 0.46, 0.95), (0.63, 0.46, 0.50, 1.02)):
    m, q, _ = coffee_table(0.96, 0.28, cam, legs=legs, long=long_, deep=deep)
    r = K.classify(depth_scaled(m, 0.8), q, trusted=False)
    expect(f"children's table {cm(long_)}x{cm(deep)} ({quad_area(q) * 100:.0f} %), depth 20 % short: ~{cm(r['s'].get('outlineLong'))} "
           f"cm → {r['kind'] or 'unsure'} {r['reason']}, 畫作 {K.action(r, 'flat')}",
           quad_area(q) >= K.TABLE_TOP_AREA and K.action(r, 'flat') != 'switch')
for wd, ln in ((0.30, 0.30), (0.35, 0.35)):
    m, q = box_from_above(wd, ln, 0.18, 0.35)
    acts = [(k, K.classify(depth_scaled(m, k), q, trusted=False)) for k in (0.8, 0.9, 1.0, 1.1, 1.2)]
    expect(f"box {cm(wd)}x{cm(ln)}, depth x0.8…x1.2: " + ", ".join(f"{cm(r['s'].get('outlineLong'))} cm {K.action(r, 'flat')}" for _, r in acts),
           all(K.action(r, 'flat') == 'switch' and r['kind'] == 'craft' for _, r in acts))
# no metric plane at the corners (disparity in other units): no size → the 1.5 area rule
big = DepthMap(m.w, m.h, m.d * 100)
expect("non-metric depth: no real size (outline_size → None)",
       K.outline_size(big.downsampled(K.MAP_EDGE), q, (np.ones(m.w * m.h, dtype=np.uint8)), F1X) is None)

# ---- 1.6: the owner's first batch of exported originals (12/30, 8 drawings + 8 crafts; run_real.py on his photos,
# which stay out of the repo — only the cue numbers from their JSON are here). With depth (5): all as the app
# (flat level / lowRelief; craft tall 0.92 switch; low clay craft tall 0.70 asked). Without depth: the drawings all had
# Vision's sheet (no cue is measured then: never asked); of the crafts only one (blocks on a table, no depth) was asked. The
# misses, judged as a 畫作 capture, against the guards that keep drawings unasked:
def detector_paper(area):
    return dict(method='detector', guess=False, area=area, document=False)


batch = (  # (name, paper, foreground, expected reason)
    ("blocks-on-table (28 mm, no depth)", detector_paper(0.275),
     dict(area=0.0687, fill=0.509, sides=0, n=1, iou=0.250, mid=0.821, quadFit=0.714, quadAspect=1.38), 'objectOnTable'),
    ("craft-centre-a (0.5x)", detector_paper(0.397),
     dict(area=0.0941, fill=0.629, sides=0, n=1, iou=0.237, mid=0.982, quadFit=0.715, quadAspect=1.18), 'noCue'),
    ("craft-centre-b (0.5x)", detector_paper(0.371),
     dict(area=0.0827, fill=0.462, sides=0, n=1, iou=0.223, mid=0.900, quadFit=0.706, quadAspect=1.30), 'noCue'),
    ("tiles-ipad (no sheet, 4 pieces)", dict(method='none', guess=True, area=0.0, document=False),
     dict(area=0.258, fill=0.352, sides=1, n=4, quadFit=0.786, quadAspect=1.85), 'noCue'),
)
for name, pp, fg, want in batch:
    r = K.image_cues('flat', pp, fg)
    expect(f"1.6 batch, {name}: {r['reason']} (as the app)", r['reason'] == want)
# why the two 0.5x misses stay unasked: the drawn-figure guard (DepthKindTests.drawingsAreNotAskedAboutWithoutDepth: a
# figure drawn in the middle of a sheet only the brightness detector found) has the same numbers
figure = dict(area=0.08, fill=0.45, sides=0, n=1, iou=0.22, mid=1.0)
expect("…the drawn-figure guard (detector 36 %, fg 8 %, fill 0.45, IoU 0.22, middle 1.0) is not asked either",
       K.image_cues('flat', detector_paper(0.36), figure)['kind'] is None)
b = batch[2][2]
expect(f"…craft-centre-b is that guard's twin (outline {batch[2][1]['area']:.3f}/0.36, fg {b['area']:.3f}/0.08, fill "
       f"{b['fill']:.2f}/0.45, IoU {b['iou']:.2f}/0.22; middle {b['mid']:.3f}/1.0): no rule on these numbers asks one "
       f"and not the other, except a middle threshold moved past 0.900 (no drawing data between 0.90 and 0.95)",
       all(abs(x / y - 1) < 0.1 for x, y in ((batch[2][1]['area'], 0.36), (b['area'], 0.08), (b['fill'], 0.45), (b['iou'], 0.22))))
# tiles-ipad: four pieces; the cap of three is what keeps a drawing whose sheet wasn't found, with a few drawn
# figures, from being asked — the same numbers with three pieces are asked
expect("…tiles-ipad with three pieces would be asked (objectNoSheet): only the piece count holds them",
       K.image_cues('flat', batch[3][1], dict(batch[3][2], n=3))['reason'] == 'objectNoSheet')

# ---- run_real.py (real photos, offline): its self-test on synthetic HEICs made from these scenes (needs pillow-heif)
try:
    import pillow_heif  # noqa: F401,E402
except ImportError:
    print("skip run_real.py self-test (pip install pillow-heif)")
else:
    import run_real  # noqa: E402
    expect("run_real.py: three synthetic HEICs (EXIF 6 / irot 3 / EXIF 8, 8-bit depth) read back upright and judged "
           "like their float maps; labels graded", run_real.selftest(verbose=False, keep=False) == 0)

# ---- fix/kind-tables: a whole children's table in the photo is a table, whatever the outline (KindV17Tests) ----
# Rooms through a pinhole camera (synth.Room): a table has legs and the floor shows under it, a box has sides.
from synth import Room  # noqa: E402

TABLES = ((0.55, 0.40, 0.42), (0.60, 0.40, 0.45), (0.63, 0.48, 0.52))             # children's tables, 42-52 cm high
LOOKS = (("standing", 0.8, lambda top: 1.30), ("crouching", 0.96, lambda top: top + 0.60))    # (the whole table shows)
RANK = {'keep': 0, 'suggest': 1, 'switch': 2}


def v16(fn):
    """Runs fn with the rules of 1.6.0 (9f7ea7a): under 40 % of the photo only 65 cm makes a table, no level surface."""
    saved = K.V16_TABLE_RULE, K.TABLE_TOP_BIG_SPAN
    K.V16_TABLE_RULE, K.TABLE_TOP_BIG_SPAN = True, 0.65
    try:
        return fn()
    finally:
        K.V16_TABLE_RULE, K.TABLE_TOP_BIG_SPAN = saved


def three(m, q, trusted=False):
    """The verdicts of 1.5, 1.6.0 and now."""
    fn = (lambda: K.classify(m, q, trusted=trusted))
    return v15(fn), v16(fn), fn()


def acts(rs, current='flat'):
    return [K.action(r, current) for r in rs]


def say(r):
    return f"{r['kind'] or 'unsure'} {r['reason']} {r['conf']:.2f}"


# 1. the drawing on a children's table, all of the table in the photo: the outline is the table top, the drawing (A4 is
# under 5 % of the photo from standing height: the middle decides; an 八開 sheet's ring is mostly the floor) or nothing
count = {}
for name, st, cam in LOOKS:
    for wx, wy, top in TABLES:
        room = Room(st, cam(top), top).table(wx, wy, top)
        outlines = (("table top", room.rect(0, 0, wx, wy, top, inset=0.01), False),
                    ("八開 sheet", room.rect(0, 0, 0.39, 0.27, top), False),
                    ("八開 sheet, Vision", room.rect(0, 0, 0.39, 0.27, top), True),
                    ("A4 sheet", room.rect(0, 0, 0.297, 0.21, top), False),
                    ("no outline", None, False))
        for scale in (0.8, 1.0, 1.2):
            m = room.map(scale=scale)
            for what, q, trusted in outlines:
                rs = three(m, q, trusted)
                c = count.setdefault((name, what), [0, 0, 0, 0, 0])
                c[0] += 1
                for k, a in enumerate(acts(rs)):
                    c[1 + k] += a == 'switch'
                c[4] += a != 'keep' or (K.action(rs[2], 'craft') == 'switch' and not trusted)
for (name, what), (n, a, b, c, bad) in count.items():
    expect(f"children's tables, {name}, outline = {what} ({n}: 3 sizes, depth x0.8/1/1.2): switched to craft in 1.5 {a}, "
           f"1.6.0 {b}, now {c}; no question, no switch to flat", c == 0 and bad == 0)
expect(f"…1.6.0 switched {sum(v[2] for v in count.values())} of {sum(v[0] for v in count.values())} of these",
       sum(v[2] for v in count.values()) >= 30)
# …and a 70 x 45 x 42 cm coffee table without the lucky outline (1.6.0 knew it only under its own outline)
room = Room(0.8, 1.30, 0.42).table(0.70, 0.45, 0.42)
for what, q in (("its top", room.rect(0, 0, 0.70, 0.45, 0.42, inset=0.01)), ("an A4 sheet on it", room.rect(0, 0, 0.297, 0.21, 0.42)),
                ("no outline", None)):
    for scale in (0.8, 1.0, 1.2):
        rs = three(room.map(scale=scale), q)
        expect(f"coffee table 70x45x42, standing, outline = {what}, depth x{scale}: {' → '.join(acts(rs))}; now {say(rs[2])}",
               acts(rs)[2] == 'keep' and K.action(rs[2], 'craft') != 'switch')

# 2. how high: straight up from the floor, not along the ray
for deg, st in ((45, 0.7071), (53, 0.8), (74, 0.96)):
    hs = []
    for top, thing in ((0.25, 'box'), (0.42, 'table')):
        room = Room(st, 1.30, top)
        room = room.box(0, 0, 0.60, 0.45, 0, top) if thing == 'box' else room.table(0.60, 0.45, top)
        m, q = room.map(), room.rect(0, 0, 0.60, 0.45, top, inset=0.01)
        r = K.classify(m, None)
        e = K.evaluate(m, q, dict(), False) if K.quad_area(q) >= 0.05 else None
        ring = K.fit(m, [i for i in range(m.w * m.h) if K.subject_mask(m.w, m.h, None)[i] == 0])
        t = K.level_surface(m, list(np.nonzero(K.subject_mask(m.w, m.h, q))[0]), ring['plane'], K.ASSUMED_FOCAL)
        hs.append((t['height'], t['long'], t['short'], t['solid']))
    (b, bl, bs, bsol), (h, tl, ts, tsol) = hs
    expect(f"level_surface, {deg}° down: a 60x45x25 box {b * 100:.1f} cm high, {cm(bl)}x{cm(bs)} cm, sides "
           f"{(bsol or 0) * 100:.0f} % solid; a 42 cm table {h * 100:.1f} cm, {cm(tl)}x{cm(ts)} cm, {(tsol or 0) * 100:.0f} %",
           abs(b - 0.25) < 0.01 and abs(h - 0.42) < 0.01 and abs(tl - 0.60) < 0.03 and abs(bl - 0.60) < 0.03)

# 3. cardboard-box crafts stay crafts: as in 1.5, depth 20 % short to 20 % long (60x45x25 read 20 % long was 1.6.0's table)
for wd, ln, tall, dist in ((0.55, 0.40, 0.20, 0.70), (0.60, 0.45, 0.25, 0.80), (0.30, 0.30, 0.18, 0.35), (0.35, 0.35, 0.20, 0.40)):
    m, q = box_from_above(wd, ln, tall, dist)
    got = [(k, three(depth_scaled(m, k), q)) for k in (0.8, 0.9, 1.0, 1.1, 1.2)]
    expect(f"box {cm(wd)}x{cm(ln)}x{cm(tall)} from above, depth x0.8…x1.2: 1.6.0 {[acts(r)[1] for _, r in got]}, now "
           + ", ".join(f"{say(r[2])} {acts(r)[2]}" for _, r in got[::4]),
           all(r[2]['kind'] == 'craft' and r[2]['reason'] == 'tall' and abs(r[2]['conf'] - 0.92) < 1e-9 and acts(r)[2] == 'switch'
               for _, r in got))
for wd, ln, tall in ((0.55, 0.40, 0.20), (0.60, 0.45, 0.25), (0.30, 0.30, 0.18), (0.35, 0.35, 0.25)):
    for name, st, cam in LOOKS:
        room = Room(st, cam(tall), tall).box(0, 0, wd, ln, 0, tall)
        q = room.rect(0, 0, wd, ln, tall, inset=0.01)
        for what, qq in (("its top", q), ("no outline", None)):
            got = [three(room.map(scale=k), qq) for k in (0.8, 1.0, 1.2)]
            expect(f"box {cm(wd)}x{cm(ln)}x{cm(tall)}, {name}, outline = {what}, depth x0.8/1/1.2: 1.5 {[acts(r)[0] for r in got]}, "
                   f"now {[acts(r)[2] for r in got]}",
                   all(acts(r)[2] == acts(r)[0] and 'tableHeight' not in r[2]['s'] for r in got))

# 4. as high and as big as a table, but solid down to the floor: a big box craft — asked (1.6.0 switched), never silent
# where its sides show; from straight above nobody can tell it from a table: no verdict (the photo's cues)
for wd, ln, tall in ((0.55, 0.40, 0.35), (0.60, 0.45, 0.40)):
    for name, st, cam in (("standing", 0.8, 1.30), ("45°", 0.7071, 1.35)):
        room = Room(st, cam, tall).box(0, 0, wd, ln, 0, tall)
        for what, q in (("its top", room.rect(0, 0, wd, ln, tall, inset=0.01)), ("no outline", None)):
            rs = three(room.map(), q)
            expect(f"big box {cm(wd)}x{cm(ln)}x{cm(tall)}, {name}, outline = {what}: {' → '.join(acts(rs))}; now {say(rs[2])}, sides "
                   f"{rs[2]['s'].get('tableSolid') or 0:.2f}", acts(rs)[2] == 'suggest' and rs[2]['reason'] == 'boxOrTable')
    room = Room(0.999, 1.45, tall).box(0, 0, wd, ln, 0, tall)
    rs = three(room.map(), None)
    expect(f"big box {cm(wd)}x{cm(ln)}x{cm(tall)} from straight above: {' → '.join(acts(rs))} ({say(rs[2])}): its sides don't show",
           acts(rs)[2] == 'keep' and rs[2]['s'].get('tableSolid') is None)
# …and a lower big top (65–75 cm) is a table only when it is seen to be open underneath (1.6.0: from 65 cm, always)
for what, build in (("coffee table", lambda r: r.table(0.70, 0.45, 0.30)), ("box", lambda r: r.box(0, 0, 0.70, 0.45, 0, 0.30))):
    room = build(Room(0.8, 1.30, 0.30))
    rs = three(room.map(), room.rect(0, 0, 0.70, 0.45, 0.30, inset=0.01))
    expect(f"a 70x45x30 cm {what}, standing: {' → '.join(acts(rs))}; now {say(rs[2])}",
           acts(rs)[2] == ('keep' if what == "coffee table" else 'switch'))
# …and a low folding table, as high and as big as a box craft but open underneath (20–32 cm, from 38 cm): asked about, not
# switched; a sheet Vision found on it: no question. From straight above it can't be told from the box: as in 1.6.0
for wd, ln, tall in ((0.60, 0.40, 0.27), (0.60, 0.45, 0.30), (0.45, 0.30, 0.27)):
    room = Room(0.8, 1.30, tall).table(wd, ln, tall)
    m = room.map()
    got = [three(m, room.rect(0, 0, wd, ln, tall, inset=0.01)), three(m, None), three(m, room.rect(0, 0, 0.297, 0.21, tall), True)]
    expect(f"low folding table {cm(wd)}x{cm(ln)}x{cm(tall)}, standing (outline = its top / none / Vision's A4 sheet on it): 1.6.0 "
           f"{[acts(r)[1] for r in got]}, now {[acts(r)[2] for r in got]}", [acts(r)[2] for r in got] == ['suggest', 'suggest', 'keep'])

# 5. a craft really standing on a children's table: as in 1.6.0, or surer (its own verdict now, not the table's)
CRAFTS = (("15 cm puppet", lambda r, z: r.cylinder(0.05, 0.03, 0.035, z, z + 0.15)),
          ("20 cm puppet", lambda r, z: r.cylinder(-0.10, 0.0, 0.04, z, z + 0.20)),
          ("25 cm puppet", lambda r, z: r.cylinder(0.05, 0.03, 0.045, z, z + 0.25)),
          ("20x15x15 cm bricks", lambda r, z: r.box(0.03, 0.0, 0.20, 0.15, z, z + 0.15)))
for name, st, cam in LOOKS:
    for what, put in CRAFTS:
        for wx, wy, top in TABLES[:2]:
            room = put(Room(st, cam(top), top).table(wx, wy, top), top)
            m = room.map()
            a, b = three(m, room.rect(0, 0, wx, wy, top, inset=0.01)), three(m, None)
            expect(f"{what} on a {cm(wx)}x{cm(wy)}x{cm(top)} table, {name}: outline = table {' → '.join(acts(a))}, no outline "
                   f"{' → '.join(acts(b))}", acts(a)[2] == 'switch' and RANK[acts(b)[2]] >= RANK[acts(b)[1]]
                   and K.action(a[2], 'craft') == K.action(b[2], 'craft') == 'keep')

# …a cardboard castle almost as big as the table (its own flat top, 38 cm, isn't taken for the table), and a big block on the
# table's near corner (it hides that corner and half the top, so it may as well stand beside the table: asked)
for what, put, want in (("38x30x25 cm castle", lambda r, z: r.box(0, 0, 0.38, 0.30, z, z + 0.25), 'switch'),
                        ("25x25x20 cm block on the near corner", lambda r, z: r.box(-0.15, -0.08, 0.25, 0.25, z, z + 0.20), 'suggest')):
    room = put(Room(0.8, 1.30, 0.42).table(0.55, 0.40, 0.42), 0.42)
    m = room.map()
    a, b = three(m, room.rect(0, 0, 0.55, 0.40, 0.42, inset=0.01)), three(m, None)
    expect(f"{what} on a 55x40x42 table, standing: outline = table {' → '.join(acts(a))}, no outline {' → '.join(acts(b))} "
           f"(beside it {b[2]['s'].get('besideTable', 0):.2f})", acts(a)[2] == want and acts(b)[2] == want)

# …from above that castle hides its table: its own top, 67 cm up and 38 cm long, is too narrow for a table as high as that
# (TALL_TABLE_SHAPE), so it is none — nor is a 40x30x60 cm cardboard robot on the floor; a 60 cm desk 70–76 cm high is one
for scale in (0.8, 1.0, 1.2):
    castle = Room(0.999, 1.45, 0.42).table(0.55, 0.40, 0.42).box(0, 0, 0.38, 0.30, 0.42, 0.67)
    robot = Room(0.8, 1.30, 0.60).box(0, 0, 0.40, 0.30, 0, 0.60)
    for what, room, q in (("that castle from straight above", castle, castle.rect(0, 0, 0.55, 0.40, 0.42, inset=0.01)),
                          ("a 40x30x60 cm robot, standing", robot, robot.rect(0, 0, 0.40, 0.30, 0.60, inset=0.01))):
        m = room.map(scale=scale)
        a, b = three(m, q), three(m, None)
        expect(f"{what}, depth x{scale:.1f}: outline = {'table' if room is castle else 'its top'} {' → '.join(acts(a))}, no outline "
               f"{' → '.join(acts(b))}", acts(a)[2] == acts(b)[2] == 'switch' and b[2]['s'].get('tableHeight') is None)
for wx, wy, top in ((0.60, 0.40, 0.70), (0.60, 0.45, 0.76)):
    got = []
    for scale in (0.8, 1.0, 1.2):
        room = Room(0.8, top + 0.75, top).table(wx, wy, top)
        m = room.map(scale=scale)
        got += [three(m, q) for q in (room.rect(0, 0, wx, wy, top, inset=0.01), room.rect(0, 0, 0.297, 0.21, top), None)]
    expect(f"drawing on a {cm(wx)}x{cm(wy)}x{cm(top)} desk, standing (outline = desk / A4 / none, depth x0.8, 1, 1.2): switched "
           f"{' → '.join(str(sum(acts(r)[i] == 'switch' for r in got)) for i in range(3))} of {len(got)}",
           all(acts(r)[2] == 'keep' and r[2]['s'].get('tableHeight') for r in got))
# …open underneath and too narrow for a table as high as that: a high stool, or a doll's house open to the front — asked
stool = Room(0.8, 1.45, 0.70).table(0.40, 0.40, 0.70)
house = Room(0.8, 1.30, 0.60).box(0, 0.14, 0.40, 0.02, 0, 0.60).box(0, 0, 0.40, 0.30, 0.58, 0.60)
house = house.box(-0.19, 0, 0.02, 0.30, 0, 0.60).box(0.19, 0, 0.02, 0.30, 0, 0.60)
for what, room, q in (("a 40x40x70 cm stool", stool, stool.rect(0, 0, 0.40, 0.40, 0.70, inset=0.01)),
                      ("a 40x30x60 cm doll's house, empty and open to the front", house, house.rect(0, 0, 0.40, 0.30, 0.60, inset=0.01))):
    m = room.map()
    a, b = three(m, q), three(m, None)
    expect(f"{what}, standing: outline = its top {' → '.join(acts(a))}, no outline {' → '.join(acts(b))}; now {say(b[2])}",
           acts(a)[2] == acts(b)[2] == 'suggest')

# 6. what stands beside the table, or beside the drawing on it
for what, put in (("a chair in front", lambda r, wx, wy: r.chair(0, -wy / 2 - 0.12, -1)),
                  ("chairs at both sides", lambda r, wx, wy: r.chair(-wx / 2 - 0.16, 0, -1).chair(wx / 2 + 0.16, 0.05, -1)),
                  ("a child beside it", lambda r, wx, wy: r.cylinder(wx / 2 + 0.16, 0.02, 0.13, 0, 0.95))):
    wx, wy, top = TABLES[1]
    room = put(Room(0.8, 1.30, top).table(wx, wy, top), wx, wy)
    m = room.map()
    got = [three(m, q) for q in (room.rect(0, 0, wx, wy, top, inset=0.01), room.rect(0, 0, 0.297, 0.21, top), None)]
    expect(f"drawing on a table with {what} (outline = table / A4 / none): 1.6.0 {[acts(r)[1] for r in got]}, now {[acts(r)[2] for r in got]}",
           all(acts(r)[2] != 'switch' for r in got))
wx, wy, top = TABLES[1]
room = Room(0.8, 1.30, top).table(wx, wy, top).cylinder(0.20, 0.06, 0.035, top, top + 0.10)
m = room.map()
for trusted in (False, True):
    rs = three(m, room.rect(-0.06, 0, 0.297, 0.21, top), trusted)
    expect(f"an A4 drawing and a cup on the table, the outline ({'Vision' if trusted else 'detector'}) on the drawing: "
           f"{' → '.join(acts(rs))}: asked at most", acts(rs)[1] == 'switch' and acts(rs)[2] == 'suggest')
room = Room(0.8, 1.30, top).table(wx, wy, top).box(0, 0, 0.25, 0.20, top, top + 0.15)
for trusted in (False, True):
    rs = three(room.map(), room.rect(0, 0, 0.23, 0.18, top + 0.15), trusted)
    expect(f"a 25x20x15 cm box craft on the table, the outline ({'Vision' if trusted else 'detector'}) on its top: {' → '.join(acts(rs))}",
           acts(rs)[2] == 'switch')

print("failures:", fails)
sys.exit(1 if fails else 0)

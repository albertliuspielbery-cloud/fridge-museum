#!/usr/bin/env python3
"""fix/kind-labels, fix/round4-kind: the cases of FridgeMuseumTests/KindLabelTests.swift and KindCuesReviewTests.swift on the
Python port (classify.image_cues with Vision's labels), without a Swift compiler:  python3 tools/kind_port/check_labels.py
The label scores are made up after what Vision says about public photos (tools/kind_eval); the geometry is the numbers of
the owner's first real batch (12/30, numbers only). check.py covers the same function without labels."""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import classify as K  # noqa: E402

fails = 0


def expect(name, ok):
    global fails
    print(("ok   " if ok else "FAIL ") + name)
    fails += 0 if ok else 1


def paper(area, method, document=False):
    return dict(method=method, guess=False, area=area, document=document)


NO_SHEET = dict(method='none', guess=True, area=0.0, document=False)
MIDDLE1 = (paper(0.397, 'detector'), dict(area=0.094, fill=0.629, sides=0, n=1, iou=0.237, mid=0.982, quadFit=0.715, quadAspect=1.184))
MIDDLE2 = (paper(0.371, 'detector'), dict(area=0.083, fill=0.462, sides=0, n=1, iou=0.223, mid=0.900, quadFit=0.706, quadAspect=1.297))
PIECES = (NO_SHEET, dict(area=0.258, fill=0.352, sides=1, n=4, quadFit=0.786, quadAspect=1.852))
BRICKS = (paper(0.275, 'detector'), dict(area=0.069, fill=0.509, sides=0, n=1, iou=0.25, mid=0.821, quadFit=0.714, quadAspect=1.381))
FIGURE = (NO_SHEET, dict(area=0.2, fill=0.5, sides=0, n=1, quadFit=0.6, quadAspect=1.5))
SHEET = (paper(0.3, 'vision'), dict(area=0.3, fill=0.95, sides=0, n=1, iou=0.95))
TOY = dict(toy=0.88, blocks=0.86, structure=0.3, wood_processed=0.29, document=0.03)
DRAWING = dict(art=0.9, illustrations=0.9, document=0.44, handwriting=0.44, toy=0.01)
UNKNOWN = dict(material=0.15, textile=0.14, structure=0.1, toy=0.06, document=0.02)


def cues(current, scene, labels):
    return K.image_cues(current, scene[0], scene[1], labels=labels)


def asks(r, current):
    return K.action(r, current, basis='imageCues')


# the port's copy of the two lists and the thresholds is KindLabels.swift's (that file's own lists: KindLabelTests)
HERE = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(HERE, "..", "..", "FridgeMuseum", "ProcessingKit", "KindLabels.swift"), encoding="utf-8") as f:
    SWIFT = f.read()


def swift_names(name):
    return tuple(re.findall(r'"(\w+)"', re.search(r"static let %s = \[(.*?)\]" % name, SWIFT, re.S).group(1)))


def swift_number(name):
    return float(re.search(r"static let %s = ([\d.]+)" % name, SWIFT).group(1))


expect(f"the lists are KindLabels.swift's: {len(K.CRAFT_LABELS)} made things, {len(K.FLAT_LABELS)} pictures and papers",
       K.CRAFT_LABELS == swift_names("craftNames") and K.FLAT_LABELS == swift_names("flatNames")
       and len(K.CRAFT_LABELS) == 9 and len(K.FLAT_LABELS) == 4)
expect("…and the thresholds", [K.LABEL_FLOOR, K.OBJECT_SCORE, K.PICTURE_SCORE, K.SURE_FLAT_SCORE, K.NO_PICTURE_SCORE]
       == [swift_number(n) for n in ("floor", "objectScore", "pictureScore", "sureFlatScore", "noPictureScore")])
expect("the best label of each kind", K.label_evidence(TOY) == (0.88, 0.03) and K.label_evidence(DRAWING) == (0.01, 0.9)
       and K.label_evidence({}) == (0.0, 0.0) and K.label_evidence(dict(toy=0.009)) == (0.0, 0.0))
expect("art, wood, textile, furniture say nothing",
       K.label_evidence(dict(art=0.9, wood_processed=0.9, structure=0.9, textile=0.8, furniture=0.7)) == (0.0, 0.0))
expect("object from 0.2 and above the picture", K.shows_object(dict(toy=0.2)) and not K.shows_object(dict(toy=0.19))
       and not K.shows_object(dict(toy=0.4, illustrations=0.4)) and K.shows_object(dict(jack_o_lantern=0.98, document=0.71)))
expect("picture from 0.1 and above the object", K.shows_picture(dict(document=0.1)) and not K.shows_picture(dict(document=0.09))
       and not K.shows_picture(dict(document=0.4, origami=0.4)))
expect("clearly a picture from 0.5 and twice the object", K.clearly_picture(dict(painting=0.5, toy=0.2))
       and not K.clearly_picture(dict(painting=0.49)) and not K.clearly_picture(dict(painting=0.5, toy=0.25)))
expect("no picture under 0.05", K.shows_no_picture(dict(illustrations=0.04)) and not K.shows_no_picture(dict(illustrations=0.05)))

for name, scene in (("middle 1", MIDDLE1), ("middle 2", MIDDLE2), ("four pieces", PIECES)):
    r = cues('flat', scene, TOY)
    expect(f"{name}: not asked without labels (as in 1.6), asked with a toy label, a drawing isn't",
           cues('flat', scene, None)['kind'] is None and r['reason'] == 'objectLabels' and asks(r, 'flat') == 'suggest'
           and r['conf'] < K.SWITCH and cues('flat', scene, DRAWING)['kind'] is None)
    expect(f"{name}: no picture label at all and one plain thing: asked; a little of a picture: not",
           cues('flat', scene, UNKNOWN)['reason'] == 'noPictureLabels'
           and cues('flat', scene, dict(structure=0.9, illustrations=0.06))['kind'] is None)
expect("a toy label needs no foreground", K.image_cues('flat', NO_SHEET, None, labels=TOY)['reason'] == 'objectLabels')
expect("no question on a sheet Vision found", all(K.image_cues('flat', paper(0.3, 'vision'), MIDDLE1[1], labels=l)['kind'] is None
                                                  for l in (TOY, UNKNOWN, DRAWING)))
expect("a sheet from the foreground mask is less sure", K.image_cues('flat', paper(0.3, 'foreground'), None, labels=TOY)['reason'] == 'objectLabels')
expect("bricks on a table: geometry's question stays",
       all(cues('flat', BRICKS, l)['reason'] == 'objectOnTable'
           for l in (None, TOY, UNKNOWN, dict(document=0.09), dict(document=0.8, toy=0.85))))
expect("…and is dropped for a picture", cues('flat', BRICKS, DRAWING) == dict(kind=None, conf=0.0, reason='pictureLabels', basis='imageCues'))
expect("a photo-filling drawing: asked by geometry, not with labels",
       cues('flat', FIGURE, None)['reason'] == 'objectNoSheet' and cues('flat', FIGURE, DRAWING)['kind'] is None)


def plain(area=0.1, sides=0, n=1, fit=0.7):
    return dict(area=area, fill=0.7, sides=sides, n=n, iou=0.25, mid=1, quadFit=fit, quadAspect=1.4)


expect("one plain thing: 2–70 %, two sides, four pieces, no sheet", K.looks_like_one_thing(plain())
       and not any(K.looks_like_one_thing(f) for f in (plain(0.01), plain(0.8), plain(sides=3), plain(n=5), plain(fit=0.95))))
odd = dict(small=plain(0.01), fills_the_photo=plain(0.8), three_sides=plain(sides=3), five_pieces=plain(n=5), sheet=plain(fit=0.95))
for name, scene in (("a detector outline", MIDDLE1[0]), ("no outline", NO_SHEET)):
    expect(f"nothing picture-like, {name}: the foreground's shape decides (one plain thing asks; {', '.join(odd)}, none: not)",
           cues('flat', (scene, dict(plain(), fill=0.8)), UNKNOWN)['reason'] == 'noPictureLabels'
           and all(cues('flat', (scene, dict(f, fill=0.8)), UNKNOWN)['kind'] is None for f in odd.values())
           and K.image_cues('flat', scene, None, labels=UNKNOWN)['kind'] is None)
expect("captured as 勞作, a picture: asked also without a sheet", cues('craft', PIECES, None)['kind'] is None
       and asks(cues('craft', PIECES, DRAWING), 'craft') == 'suggest'
       and all(cues('craft', PIECES, l)['kind'] is None for l in (TOY, UNKNOWN, dict(document=0.49))))
expect("captured as 勞作 with a sheet: as before, unless it shows a made thing",
       cues('craft', SHEET, None)['reason'] == 'sheetOnly' and cues('craft', SHEET, UNKNOWN)['reason'] == 'sheetOnly'
       and cues('craft', SHEET, TOY)['kind'] is None)
sure = dict(kind='flat', conf=0.9, reason='level', s={})
expect("depth goes first", K.combine(sure, cues('flat', MIDDLE1, TOY)) is sure
       and K.combine(dict(kind=None, conf=0.0, reason='edgeObject', s={}), cues('flat', MIDDLE1, TOY))['reason'] == 'objectLabels')

# ---- fix/round4-kind (KindCuesReviewTests) ----
# 1. labels don't choose the preview's outline: depth rejected it, geometry sees a thing (12/10 round 6's hairbrush and globe)
for name, fallback, area, fg in (("hairbrush", "noisy ring 80.3%", 0.239, dict(area=0.079, fill=0.30, sides=0, n=1, iou=0.22, mid=0.49)),
                                 ("globe", "noPlane ring 33.7%", 0.694, dict(area=0.201, fill=0.77, sides=0, n=1, iou=0.27, mid=0.79))):
    sheet, middle = paper(area, 'detector'), dict(fg, mid=1)
    for what, depth in (("no verdict", dict(kind=None, conf=0.0, reason='noPlane', s=dict(fallback=fallback))),
                        ("a weak flat one", dict(kind='flat', conf=0.6, reason='lowRelief', s=dict(fallback=fallback)))):
        def answer(f, labels):
            r = dict(K.combine(depth, K.image_cues('flat', sheet, f, labels=labels)))
            r.setdefault('s', depth['s'])
            return r

        def skips(f, labels):
            return K.render_skips_outline(depth, K.looks_like_a_thing(sheet, f), answer(f, labels))
        expect(f"{name}, depth has {what}: a picture label drops the question, the preview still uses the whole photo",
               asks(answer(fg, DRAWING), 'flat') == 'keep' and not K.skips_outline(answer(fg, DRAWING))
               and skips(fg, DRAWING) and skips(fg, None) and skips(fg, TOY))
        expect(f"{name}, depth has {what}, geometry sees nothing: whole photo when a label asks, else straightened",
               skips(middle, TOY) and skips(middle, UNKNOWN) and not skips(middle, DRAWING) and not skips(middle, None))
    expect(f"{name}: an outline depth didn't reject is straightened whatever the cues say",
           not K.render_skips_outline(dict(kind=None, conf=0.0, reason='edgeObject', s={}), True, answer(fg, TOY)))

# 2. a made thing on a printed sheet (a toy car on a map): geometry's question stays, the labels ask nothing
ON_A_MAP = dict(toy=0.48, vehicle_toy=0.48, document=0.93, map=0.93)
expect("a toy on a map: geometry's question stays; such labels ask nothing by themselves",
       not K.shows_picture(ON_A_MAP) and cues('flat', BRICKS, ON_A_MAP)['reason'] == 'objectOnTable'
       and cues('flat', (BRICKS[0], dict(BRICKS[1], mid=1)), ON_A_MAP)['kind'] is None and cues('craft', BRICKS, ON_A_MAP)['kind'] is None
       and K.shows_picture(dict(toy=0.19, document=0.93)) and not K.shows_picture(dict(toy=0.2, document=0.93)))

# 3. a whole table in the photo and nothing tall on it (fix/kind-tables): no shape asks, only a label
from synth import Room  # noqa: E402

TABLES = ((0.55, 0.40, 0.42), (0.60, 0.40, 0.45), (0.63, 0.48, 0.52))
LOOKS = (("standing", 0.8, lambda top: 1.30), ("crouching", 0.96, lambda top: top + 0.60))
TABLE_ITSELF = dict(area=0.17, fill=0.55, sides=0, n=1, quadFit=0.72, quadAspect=1.4)        # what Vision lifts out


def outlines(room, wx, wy, top, x=0.0, y=0.0):
    return (("none", None), ("its top", room.rect(0, 0, wx, wy, top, inset=0.01)), ("八開", room.rect(x, y, 0.39, 0.27, top)),
            ("A4", room.rect(x, y, 0.297, 0.21, top)))


def judged(room, q):
    """(depth's verdict, the cues' paper)"""
    return K.classify(room.map(), q, trusted=False), NO_SHEET if q is None else paper(K.quad_area(q), 'detector')


for name, st, cam in LOOKS:
    ok, old, n = True, [0, 0], 0
    for wx, wy, top in TABLES:
        room = Room(st, cam(top), top).table(wx, wy, top)
        for what, q in outlines(room, wx, wy, top):
            r, pd = judged(room, q)
            n += 1

            def table_cues(labels, known=True):
                return K.image_cues('flat', pd, TABLE_ITSELF, labels=labels, empty_table=known and bool(r['s'].get('emptyTable')))
            ok = ok and r['kind'] is None and r['s'].get('emptyTable') is True and table_cues(TOY)['reason'] == 'objectLabels' \
                and all(table_cues(l)['kind'] is None and table_cues(l)['reason'] == 'emptyTable' for l in (None, UNKNOWN, DRAWING))
            old[0] += table_cues(None, False)['kind'] is not None
            old[1] += table_cues(UNKNOWN, False)['kind'] is not None
    expect(f"a drawing on a children's table, {name}, the table itself as the foreground ({n}: 3 tables, outline none / top / 八開 / A4): "
           f"asked before {old[0]}, {old[1]} with unknown labels; now only a toy label asks", ok and old[1] == n)
wx, wy, top = TABLES[2]
for name, st, cam in LOOKS:
    got = []
    for radius, tall in ((0.035, 0.10), (0.045, 0.20)):
        room = Room(st, cam(top), top).table(wx, wy, top).cylinder(0.25, 0.10, radius, top, top + tall)
        got += [judged(room, q)[0] for what, q in outlines(room, wx, wy, top, -0.09, -0.03)[:3]]
    expect(f"…with a 10 cm cup or a 20 cm puppet on it, {name}, also beside the sheet the outline is on: not an empty table",
           all(r['kind'] == 'craft' or not r['s'].get('emptyTable') for r in got))
expect("the same photo without depth: as before", K.image_cues('flat', NO_SHEET, TABLE_ITSELF)['reason'] == 'objectNoSheet'
       and K.image_cues('flat', NO_SHEET, TABLE_ITSELF, labels=DRAWING)['kind'] is None)
print("failures:", fails)
sys.exit(1 if fails else 0)

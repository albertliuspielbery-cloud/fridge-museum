#!/usr/bin/env python3
"""fix/kind-labels: the cases of FridgeMuseumTests/KindLabelTests.swift on the Python port (classify.image_cues with
Vision's labels), without a Swift compiler:  python3 tools/kind_port/check_labels.py
The label scores are made up after what Vision says about public photos (tools/kind_eval); the geometry is the numbers of
the owner's first real batch (12/30, numbers only). check.py covers the same function without labels."""
import os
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


expect("the best label of each kind", K.label_evidence(TOY) == (0.88, 0.03) and K.label_evidence(DRAWING) == (0.01, 0.9)
       and K.label_evidence({}) == (0.0, 0.0) and K.label_evidence(dict(toy=0.009)) == (0.0, 0.0))
expect("art, wood, textile, furniture say nothing",
       K.label_evidence(dict(art=0.9, wood_processed=0.9, structure=0.9, textile=0.8, furniture=0.7)) == (0.0, 0.0))
expect("object from 0.2 and above the picture", K.shows_object(dict(toy=0.2)) and not K.shows_object(dict(toy=0.19))
       and not K.shows_object(dict(toy=0.4, illustrations=0.4)) and K.shows_object(dict(jack_o_lantern=0.98, document=0.71)))
expect("picture from 0.25 and above the object", K.shows_picture(dict(document=0.25)) and not K.shows_picture(dict(document=0.24))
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
           for l in (None, TOY, UNKNOWN, dict(document=0.24), dict(document=0.8, toy=0.85))))
expect("…and is dropped for a picture", cues('flat', BRICKS, DRAWING) == dict(kind=None, conf=0.0, reason='pictureLabels', basis='imageCues'))
expect("a photo-filling drawing: asked by geometry, not with labels",
       cues('flat', FIGURE, None)['reason'] == 'objectNoSheet' and cues('flat', FIGURE, DRAWING)['kind'] is None)


def plain(area=0.1, sides=0, n=1, fit=0.7):
    return dict(area=area, fill=0.7, sides=sides, n=n, iou=0.25, mid=1, quadFit=fit, quadAspect=1.4)


expect("one plain thing: 2–70 %, two sides, four pieces, no sheet", K.looks_like_one_thing(plain())
       and not any(K.looks_like_one_thing(f) for f in (plain(0.01), plain(0.8), plain(sides=3), plain(n=5), plain(fit=0.95))))
expect("captured as 勞作, a picture: asked also without a sheet", cues('craft', PIECES, None)['kind'] is None
       and asks(cues('craft', PIECES, DRAWING), 'craft') == 'suggest'
       and all(cues('craft', PIECES, l)['kind'] is None for l in (TOY, UNKNOWN, dict(document=0.49))))
expect("captured as 勞作 with a sheet: as before, unless it shows a made thing",
       cues('craft', SHEET, None)['reason'] == 'sheetOnly' and cues('craft', SHEET, UNKNOWN)['reason'] == 'sheetOnly'
       and cues('craft', SHEET, TOY)['kind'] is None)
sure = dict(kind='flat', conf=0.9, reason='level', s={})
expect("depth goes first", K.combine(sure, cues('flat', MIDDLE1, TOY)) is sure
       and K.combine(dict(kind=None, conf=0.0, reason='edgeObject', s={}), cues('flat', MIDDLE1, TOY))['reason'] == 'objectLabels')
print("failures:", fails)
sys.exit(1 if fails else 0)

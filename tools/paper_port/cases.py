"""Small deterministic scenes for the unit tests of PaperSides: the same shapes, drawn with the same arithmetic in Swift
(FridgeMuseumTests/PaperSidesTests.swift), so both sides must give the same numbers.

  python3 tools/paper_port/cases.py             check: every case gives what CASES says (also part of check.py)
  python3 tools/paper_port/cases.py --swift     the corners of the changed cases, for `expected` in PaperSidesTests.swift
  python3 tools/paper_port/cases.py --png DIR   the pictures with outline before (red), after (green), truth (blue)

Every scene is a list of layers, painted in order on a base colour: poly (convex), line (a capsule: strokes, fingers, an
arm), shade (a convex polygon that multiplies, `soft` px wide edge), stripes (wood grain / tiles). Coverage = the signed
distance clamped to one pixel, so no image library is involved."""
import math
import sys

import numpy as np

import detector as D
import sides as SD

W, H = 270, 360
SHEET = (238, 235, 228)
SKIN, SKIN2 = (196, 148, 122), (176, 128, 104)
INK, RED, BLUE, GREEN = (40, 42, 50), (204, 62, 58), (62, 104, 184), (70, 150, 84)
# a sheet held up: a little turned, in perspective
HELD = [(70, 66), (236, 48), (250, 292), (56, 284)]
FLAT = [(48, 70), (224, 62), (232, 300), (40, 308)]
TALL = [(150, 76), (254, 66), (260, 296), (140, 306)]


def poly(p, c):
    return ("poly", p, c)


def line(a, b, r, c):
    return ("line", [a, b], r, c)


def shade(p, k, soft=2.0):
    return ("shade", p, k, soft)


def stripes(dx, dy, period, c):
    """every second band of `period` px along (dx, dy) gets c added"""
    return ("stripes", (dx, dy), period, c)


def inset(p, d):
    """the polygon p moved d px towards its centre (each corner along both axes)"""
    cx, cy = sum(x for x, _ in p) / 4, sum(y for _, y in p) / 4
    return [(x + (d if x < cx else -d), y + (d if y < cy else -d)) for x, y in p]


# a house, a sun and two lines of scribble, for a sheet between (60, 60) and (240, 300)
DRAWING = [line((100, 190), (100, 240), 2, INK), line((100, 240), (160, 242), 2, INK), line((160, 242), (162, 190), 2, INK),
           line((94, 192), (130, 150), 2.5, RED), line((130, 150), (168, 190), 2.5, RED), line((196, 110), (198, 112), 13, (236, 186, 60)),
           line((86, 262), (214, 266), 2, GREEN), line((150, 100), (100, 108), 1.5, BLUE), line((180, 220), (206, 240), 3, BLUE)]
FLOWER = [line((196, 190), (200, 270), 2.5, GREEN), line((196, 176), (197, 178), 15, RED), line((170, 110), (230, 104), 2, BLUE),
          line((200, 236), (222, 220), 3, GREEN), line((168, 284), (236, 280), 2, INK)]
# the left hand holds the sheet: an arm from the corner of the photo, the thumb on the sheet, fingers behind it
HAND_BACK = [line((-10, 262), (38, 196), 24, SKIN), line((38, 196), (62, 150), 20, SKIN), line((52, 148), (74, 128), 9, SKIN2)]
THUMB = [line((40, 190), (84, 172), 9, SKIN)]
CORNER_HAND = [line((-10, 372), (40, 318), 26, SKIN), line((40, 318), (76, 284), 13, SKIN), line((52, 322), (92, 300), 9, SKIN2)]


def moved(p, **d):
    """p with some corners moved: a=(dx, dy) … d=(dx, dy), TL TR BR BL"""
    out = list(p)
    for k, (dx, dy) in d.items():
        i = "abcd".index(k)
        out[i] = (out[i][0] + dx, out[i][1] + dy)
    return out


def scene(name, back, layers, sheet, start, changed=(), hints=(), unsure=False, limit=1.5):
    """start: the outline to check (px); changed: the sides that must be refitted (0 top, 1 right, 2 bottom, 3 left);
    limit: % of the long edge each corner may be off afterwards (None: not checked)"""
    return dict(name=name, back=back, layers=layers, sheet=sheet, start=start, changed=list(changed), hints=list(hints),
                unsure=unsure, limit=limit)


def good(name, back, under, sheet, paper, over):
    """a right outline (½ px off) that must stay bit for bit what it is"""
    return scene(name, back, under + [poly(sheet, paper)] + over, sheet, moved(sheet, a=(0.5, 0.5), c=(-0.5, 0.5)))


CLOTH, WOOD, DESK = (74, 82, 104), (168, 128, 92), (206, 203, 198)
GRAIN = [stripes(0.08, 1, 7, (-9, -8, -7)), stripes(-0.05, 1, 23, (-7, -7, -6))]
VEINS = [line((-20, 40), (160, 380), 6, (196, 195, 193)), line((120, -20), (300, 170), 4, (190, 189, 188)), line((-20, 210), (290, 120), 3, (194, 193, 191))]

CASES = [
    # --- wrong outlines that are put right
    # Vision's typical mistake: three corners right, one slid along the sheet's own edge onto the wrist / into the drawing
    scene("cornerOnTheWrist", CLOTH, HAND_BACK + [poly(HELD, SHEET)] + DRAWING + THUMB, HELD, moved(HELD, a=(-44, 4.8)), [3]),
    scene("sideThroughTheDrawing", WOOD, GRAIN + [poly(HELD, SHEET)] + DRAWING + CORNER_HAND, HELD, moved(HELD, d=(46, 1.9)), [3]),
    scene("cornerUnderTheHand", CLOTH, [poly(HELD, SHEET)] + DRAWING + CORNER_HAND, HELD, moved(HELD, d=(-34, 42)), [3, 2]),
    scene("threeSides", CLOTH, HAND_BACK + [poly(HELD, SHEET)] + DRAWING + THUMB, HELD, moved(HELD, a=(-40, 26), c=(-4, -40)), [2, 0, 3]),
    # the corner is 110 px away on the arm: the side is turned about its other, good end
    scene("farOffOnTheArm", CLOTH, [line((-10, 20), (150, 172), 24, SKIN), poly(TALL, SHEET)] + FLOWER + [line((136, 176), (168, 170), 8, SKIN)],
          TALL, moved(TALL, a=(-112, 10)), [3]),
    # both left corners too far: only the other detector's outline tells where the sheet ends
    scene("toldByTheOtherDetector", CLOTH, [line((-30, 150), (110, 190), 40, SKIN), poly(TALL, SHEET)] + FLOWER + [line((120, 196), (168, 190), 8, SKIN)],
          TALL, moved(TALL, a=(-112, 10), d=(-106, 8)), [3], hints=[TALL]),
    scene("biggerThanThePhoto", WOOD, GRAIN + [poly([(60, 50), (330, 40), (336, 330), (48, 318)], SHEET)] + DRAWING,
          [(60, 50), (270, 42.2), (270, 327.3), (48, 318)], [(60, 50), (236, 43.5), (238, 326), (48, 318)], [1]),
    scene("drawnFrame", CLOTH, HAND_BACK + [poly(HELD, SHEET), poly(inset(HELD, 14), INK), poly(inset(HELD, 19), SHEET)] + DRAWING + THUMB,
          HELD, moved(HELD, a=(-44, 4.8)), [3]),
    # --- nothing clearly better: left alone, marked unsure
    scene("whiteOnWhite", (236, 234, 229), [poly(FLAT, SHEET)] + DRAWING, FLAT, moved(FLAT, a=(-30, 20)), [], unsure=True, limit=None),
    # --- right outlines: never touched
    good("good: hand on the side", CLOTH, HAND_BACK, HELD, SHEET, DRAWING + THUMB),
    good("good: hand on a corner", WOOD, GRAIN, HELD, SHEET, DRAWING + CORNER_HAND),
    good("good: white desk", DESK, [shade([(40, 72), (230, 64), (240, 310), (42, 316)], 0.93, 8.0)], FLAT, SHEET, DRAWING),
    good("good: pale marble", (222, 220, 216), VEINS, FLAT, SHEET, DRAWING),
    good("good: wooden table", WOOD, GRAIN, FLAT, SHEET, DRAWING),
    good("good: play mat", (120, 170, 190), [stripes(1, 0, 60, (70, -20, -90)), stripes(0, 1, 60, (-60, 30, 40))], FLAT, SHEET, DRAWING),
    good("good: dark shadow across", WOOD, GRAIN, FLAT, SHEET, DRAWING + [shade([(-40, 180), (300, 90), (300, 420), (-40, 420)], 0.55)]),
    good("good: drawn frame", WOOD, GRAIN, FLAT, SHEET, [poly(inset(FLAT, 9), INK), poly(inset(FLAT, 14), SHEET)] + DRAWING),
    good("good: painted to the edge", WOOD, GRAIN, FLAT, (88, 140, 196),
         [poly([(43, 220), (231, 214), (232, 300), (40, 308)], (96, 160, 90)), line((180, 110), (182, 112), 18, (240, 196, 70)), line((70, 150), (130, 146), 12, (236, 238, 240))]),
    good("good: coloured paper", DESK, [], FLAT, (232, 178, 190), DRAWING),
]


def distance(shape, X, Y):
    """signed distance of the pixel centres, < 0 inside"""
    if shape[0] == "line":
        (ax, ay), (bx, by) = shape[1]
        vx, vy = bx - ax, by - ay
        t = np.clip(((X - ax) * vx + (Y - ay) * vy) / (vx * vx + vy * vy), 0, 1)
        dx, dy = X - (ax + vx * t), Y - (ay + vy * t)
        return np.sqrt(dx * dx + dy * dy) - shape[2]
    p = shape[1]
    cx, cy = sum(x for x, _ in p) / len(p), sum(y for _, y in p) / len(p)
    out = np.full(X.shape, -1e9)
    for i in range(len(p)):
        (ax, ay), (bx, by) = p[i], p[(i + 1) % len(p)]
        nx, ny = by - ay, ax - bx
        ln = math.sqrt(nx * nx + ny * ny)
        nx, ny = nx / ln, ny / ln
        if (cx - ax) * nx + (cy - ay) * ny > 0:
            nx, ny = -nx, -ny
        out = np.maximum(out, (X - ax) * nx + (Y - ay) * ny)
    return out


def paint(case):
    Y, X = np.mgrid[0:H, 0:W].astype(float)
    X, Y = X + 0.5, Y + 0.5
    px = np.empty((H, W, 3))
    # a little light falling off to the lower right
    light = 1 - 0.06 * X / W - 0.05 * Y / H
    for k in range(3):
        px[..., k] = case["back"][k]
    for s in case["layers"]:
        if s[0] == "stripes":
            (dx, dy), period, c = s[1:]
            band = np.floor((X * dx + Y * dy) / period)
            m = (band % 2 == 0)[..., None]
            px = px + m * np.array(c, float)
        elif s[0] == "shade":
            cov = np.clip(0.5 - distance(s, X, Y) / s[3], 0, 1)[..., None]
            px = px * (1 - cov + cov * s[2])
        else:
            cov = np.clip(0.5 - distance(s, X, Y), 0, 1)[..., None]
            px = px * (1 - cov) + np.array(s[-1], float) * cov
    px = px * light[..., None]
    # camera noise: ±2, a linear congruential generator in reading order
    n, state = np.empty(W * H), 20261
    for i in range(W * H):
        state = (state * 1103515245 + 12345) % 2147483648
        n[i] = state // 65536 % 5 - 2
    return np.clip(np.floor(px + n.reshape(H, W, 1) + 0.5), 0, 255).astype(np.uint8)


def norm(q):
    return [(x / W, y / H) for x, y in q]


def run(case):
    pl = D.Planes(paint(case))
    d = {}
    out, changed, unsure = SD.refit(norm(case["start"]), pl, [norm(h) for h in case["hints"]], debug=d)
    off = [100 * math.hypot((a[0] - b[0]) * W, (a[1] - b[1]) * H) / max(W, H) for a, b in zip(out, norm(case["sheet"]))]
    return out, changed, unsure, off, d


def problems(case, out, changed, unsure, off):
    bad = []
    if changed != case["changed"]:
        bad.append(f"changed {changed}, expected {case['changed']}")
    if unsure != case["unsure"]:
        bad.append(f"unsure {unsure}")
    if case["limit"] is not None and max(off) > case["limit"]:
        bad.append(f"off by {max(off):.2f} %")
    if not case["changed"] and out != norm(case["start"]):
        bad.append("moved")
    return bad


def check():
    wrong = 0
    for c in CASES:
        out, changed, unsure, off, d = run(c)
        bad = problems(c, out, changed, unsure, off)
        wrong += bool(bad)
        q = lambda e: " ".join(f"{x.quality:.2f}" if x.measured else "  — " for x in e)
        print(f"{'FAIL' if bad else 'ok  '} {c['name']:28s} quality {q(d['first'])} → {q(d['last'])}  "
              f"corners off {max(off):.2f} %  {'; '.join(bad)}")
    return wrong


if __name__ == "__main__":
    if sys.argv[1:] == ["--swift"]:
        for c in CASES:
            if c["changed"]:
                print(f'        "{c["name"]}": [{", ".join(f"{v:.5f}" for p in run(c)[0] for v in p)}],')
    elif len(sys.argv) > 2 and sys.argv[1] == "--png":
        from PIL import Image, ImageDraw
        for c in CASES:
            out = run(c)[0]
            im = Image.fromarray(paint(c)).resize((W * 2, H * 2))
            d = ImageDraw.Draw(im)
            for q, col in ((norm(c["sheet"]), (60, 90, 255)), (norm(c["start"]), (255, 40, 40)), (out, (30, 200, 60))):
                p = [(x * W * 2, y * H * 2) for x, y in q]
                d.line(p + p[:1], fill=col, width=2)
            im.save(f"{sys.argv[2]}/{c['name'].replace(':', '').replace(' ', '_')}.png")
    else:
        sys.exit(1 if check() else 0)

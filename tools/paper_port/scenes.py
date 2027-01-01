"""Synthetic photos for the paper outline: a sheet (A4 / 八開 / square) in perspective, slightly bent when held, on many
backgrounds, with hands over a corner / the middle of a side / two corners, shadows, dim light. Everything is drawn here
from random numbers: no real photo is used or needed.

`scene(seed, kind)` → Scene(image uint8 h × w × 3, truth: four normalized corners, clamped to the frame, sides: which
sides are (partly) covered by a hand, tags). Also `starts(scene, rng)`: outlines like the ones Vision returns — near the
truth, or wrong the way the owner's two hand-held photos were (a corner pulled onto the hand, a side cutting into or out
of the sheet)."""
import math
from dataclasses import dataclass, field

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as ndi

SKINS = [(232, 190, 160), (214, 165, 132), (196, 145, 112), (160, 112, 82), (112, 76, 56), (240, 205, 182)]


@dataclass
class Scene:
    image: np.ndarray
    truth: list
    covered: list = field(default_factory=list)      # sides (0 top, 1 right, 2 bottom, 3 left) with a hand on them
    hands: list = field(default_factory=list)        # (hand point, arm direction) in normalized coordinates
    tags: dict = field(default_factory=dict)


def _noise(rng, h, w, cell, octaves=3):
    """Smooth value noise, about −1…1."""
    out = np.zeros((h, w))
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        c = max(2, cell / 2 ** o)
        gh, gw = int(h / c) + 3, int(w / c) + 3
        g = rng.uniform(-1, 1, (gh, gw))
        out += amp * ndi.zoom(g, (h / (gh - 2), w / (gw - 2)), order=1)[:h, :w]
        tot += amp
        amp *= 0.5
    return out / tot


def _flat(h, w, c):
    return np.ones((h, w, 3)) * np.array(c, float)


def _wood(rng, h, w, base, strength=14, planks=True):
    a = _noise(rng, h, max(4, w // 24), 12, 2)
    grain = ndi.zoom(a, (1, w / a.shape[1]), order=1)[:h, :w] if rng.random() < 0.5 else \
        ndi.zoom(_noise(rng, max(4, h // 24), w, 12, 2), (h / max(4, h // 24), 1), order=1)[:h, :w]
    im = _flat(h, w, base) + (grain * strength)[..., None] * np.array([1.0, 0.95, 0.8])
    if planks:
        n = rng.integers(2, 5)
        horiz = rng.random() < 0.5
        for k in range(1, n):
            p = int((h if horiz else w) * (k / n + rng.uniform(-0.05, 0.05)))
            if horiz:
                im[max(0, p - 1):p + 1] *= 0.72
            else:
                im[:, max(0, p - 1):p + 1] *= 0.72
    return im


def _marble(rng, h, w, base, veins=26):
    n = _noise(rng, h, w, w / 3, 4)
    v = np.exp(-(n / 0.05) ** 2)
    m = _noise(rng, h, w, w / 2, 2)
    v2 = np.exp(-((n + 0.35 * m) / 0.03) ** 2)
    return _flat(h, w, base) - ((v * veins + v2 * veins * 0.7)[..., None] * np.array([1.0, 0.92, 0.85])) + (m * 5)[..., None]


def _room(rng, h, w, dark):
    """A defocused room: wall, ceiling line, door frames, furniture, a window or a lamp."""
    wall = rng.uniform(40, 95) if dark else rng.uniform(130, 215)
    tint = np.array([1.0, rng.uniform(0.9, 1.0), rng.uniform(0.75, 1.0)])
    im = Image.fromarray(np.uint8(np.clip(_flat(h, w, (wall, wall, wall)) * tint, 0, 255)))
    d = ImageDraw.Draw(im)
    for _ in range(rng.integers(6, 13)):
        x0, y0 = rng.uniform(-0.1, 0.9) * w, rng.uniform(-0.1, 0.9) * h
        x1, y1 = x0 + rng.uniform(0.08, 0.5) * w, y0 + rng.uniform(0.08, 0.7) * h
        v = rng.uniform(15, 110) if dark else rng.uniform(50, 235)
        c = np.array([v, v * rng.uniform(0.8, 1.05), v * rng.uniform(0.65, 1.1)])
        k = rng.uniform(-0.12, 0.12)
        d.polygon([(x0, y0), (x1, y0 + k * (x1 - x0)), (x1 - k * (y1 - y0), y1), (x0 - k * (y1 - y0), y1)],
                  fill=tuple(int(min(255, max(0, t))) for t in c))
    if rng.random() < 0.3:
        x, y, r = rng.uniform(0.1, 0.9) * w, rng.uniform(0.02, 0.4) * h, rng.uniform(0.02, 0.07) * w
        d.ellipse([x - r, y - r, x + r, y + r], fill=(255, 246, 225))
    im = im.filter(ImageFilter.GaussianBlur(w * rng.uniform(0.002, 0.010)))
    return np.asarray(im, float)


def _mat(rng, h, w):
    """A play mat: coloured tiles with seams, or a checked / dotted cloth."""
    cols = [(236, 196, 120), (150, 200, 190), (226, 150, 140), (160, 180, 220), (240, 232, 214), (190, 205, 150)]
    rng.shuffle(cols)
    im = Image.new("RGB", (w, h), tuple(int(c) for c in cols[0]))
    d = ImageDraw.Draw(im)
    if rng.random() < 0.5:
        s = int(w * rng.uniform(0.18, 0.4))
        for i, y in enumerate(range(0, h, s)):
            for j, x in enumerate(range(0, w, s)):
                d.rectangle([x, y, x + s - 2, y + s - 2], fill=tuple(int(c) for c in cols[(i + j) % 3]))
    else:
        s = int(w * rng.uniform(0.03, 0.08))
        for i, y in enumerate(range(0, h, s)):
            for j, x in enumerate(range(0, w, s)):
                if (i + j) % 2:
                    d.rectangle([x, y, x + s, y + s], fill=tuple(int(c) for c in cols[1]))
    return np.asarray(im.rotate(0), float)


BACKGROUNDS = ["wood", "lightwood", "darkwood", "whitetable", "marble", "dimmarble", "black", "grey", "mat", "darkroom",
               "room", "whitewall", "floor"]


def background(rng, h, w, name):
    if name == "wood":
        return _wood(rng, h, w, (202, 164, 112))
    if name == "lightwood":
        return _wood(rng, h, w, (226, 205, 172), 9)
    if name == "darkwood":
        return _wood(rng, h, w, (96, 66, 44), 10)
    if name == "whitetable":
        return _flat(h, w, (226, 224, 219)) + (_noise(rng, h, w, w / 2, 2) * 4)[..., None]
    if name == "marble":
        return _marble(rng, h, w, (219, 220, 217), 60)
    if name == "dimmarble":
        return _marble(rng, h, w, (205, 200, 192), 24)
    if name == "black":
        return _flat(h, w, (38, 36, 38)) + (_noise(rng, h, w, w / 3, 3) * 6)[..., None]
    if name == "grey":
        return _flat(h, w, (128, 130, 134)) + (_noise(rng, h, w, w / 3, 3) * 8)[..., None]
    if name == "mat":
        return _mat(rng, h, w)
    if name == "floor":
        im = _wood(rng, h, w, (176, 150, 120), 12)
        x = int(w * rng.uniform(0.15, 0.85))
        im[:, x:] = _wood(rng, h, w, (228, 226, 222), 3, False)[:, x:]      # a white rug / table running through
        return im
    if name == "whitewall":
        return _flat(h, w, (214, 210, 202)) + (_noise(rng, h, w, w, 2) * 8)[..., None]
    return _room(rng, h, w, dark=(name == "darkroom"))


CONTENTS = ["lines", "shapes", "fullbleed", "blackframe", "coloured", "worksheet", "photo", "blank", "halfpaint"]


def sheet_texture(rng, W, H, content):
    """The sheet's own picture (W × H px), straight on."""
    paper = (244, 242, 236)
    if content == "coloured":
        paper = [(238, 140, 160), (120, 170, 220), (196, 160, 110), (250, 224, 120), (150, 200, 140), (52, 50, 54)][rng.integers(6)]
    im = Image.new("RGB", (W, H), tuple(int(c) for c in paper))
    d = ImageDraw.Draw(im)
    pal = [(40, 60, 170), (200, 40, 50), (240, 200, 40), (50, 150, 70), (130, 60, 150), (240, 130, 40), (90, 190, 230),
           (30, 30, 34), (235, 130, 180)]

    def blob(cx, cy, r, c, outline=None):
        n = 14
        pts = [(cx + r * rng.uniform(0.7, 1.2) * math.cos(2 * math.pi * k / n),
                cy + r * rng.uniform(0.7, 1.2) * math.sin(2 * math.pi * k / n)) for k in range(n)]
        d.polygon(pts, fill=c, outline=outline)

    def stroke(c, width, n=6):
        x, y = rng.uniform(0.1, 0.9) * W, rng.uniform(0.1, 0.9) * H
        pts = [(x, y)]
        for _ in range(n):
            x = min(0.95 * W, max(0.05 * W, x + rng.uniform(-0.2, 0.2) * W))
            y = min(0.95 * H, max(0.05 * H, y + rng.uniform(-0.2, 0.2) * H))
            pts.append((x, y))
        d.line(pts, fill=c, width=max(1, int(width * W)), joint="curve")
    if content in ("shapes", "coloured", "photo"):
        for _ in range(rng.integers(3, 8)):
            blob(rng.uniform(0.15, 0.85) * W, rng.uniform(0.15, 0.85) * H, rng.uniform(0.05, 0.2) * W,
                 pal[rng.integers(len(pal))], (40, 40, 60))
    if content in ("lines", "shapes", "coloured"):
        for _ in range(rng.integers(3, 9)):
            stroke(pal[rng.integers(len(pal))], rng.uniform(0.004, 0.012))
    if content == "fullbleed":
        # paint up to the edge: sky, ground and big patches
        d.rectangle([0, 0, W, H], fill=pal[rng.choice([0, 3, 4, 6, 5])])
        for _ in range(rng.integers(8, 18)):
            blob(rng.uniform(0, 1) * W, rng.uniform(0, 1) * H, rng.uniform(0.1, 0.35) * W, pal[rng.integers(len(pal))])
    if content == "halfpaint":
        # one painted half with a straight border across the sheet (sea / ground), paint up to three sides
        y = rng.uniform(0.3, 0.7) * H
        d.rectangle([0, y, W, H], fill=pal[rng.choice([0, 3, 6])])
        for _ in range(3):
            blob(rng.uniform(0.2, 0.8) * W, rng.uniform(0.1, 0.9) * H, rng.uniform(0.05, 0.12) * W, pal[rng.integers(len(pal))])
    if content == "blackframe":
        m = rng.uniform(0.03, 0.10) * W
        t = rng.uniform(0.008, 0.03) * W
        c = [(24, 24, 26), (200, 40, 50), (40, 60, 170)][rng.integers(3)]
        for k in range(max(1, int(t))):
            d.rectangle([m + k, m + k, W - m - k, H - m - k], outline=c)
        for _ in range(rng.integers(2, 5)):
            blob(rng.uniform(0.3, 0.7) * W, rng.uniform(0.3, 0.7) * H, rng.uniform(0.05, 0.15) * W, pal[rng.integers(len(pal))])
    if content == "worksheet":
        for k in range(rng.integers(8, 20)):
            y = H * (0.08 + 0.045 * k)
            if y > 0.95 * H:
                break
            x = 0.08 * W
            while x < 0.9 * W:
                ln = rng.uniform(0.02, 0.1) * W
                d.rectangle([x, y, x + ln, y + 0.008 * H], fill=(70, 70, 76))
                x += ln + 0.015 * W
    if content == "photo":
        x0, y0 = rng.uniform(0.1, 0.35) * W, rng.uniform(0.05, 0.4) * H
        d.rectangle([x0, y0, x0 + rng.uniform(0.35, 0.55) * W, y0 + rng.uniform(0.25, 0.4) * H], fill=(80, 52, 44))
    a = np.asarray(im, float)
    a += rng.normal(0, 1.2, a.shape[:2])[..., None]
    return a


def _project(rng, aspect, fill, tilt, roll, centre, size, focal):
    """Corners (TL, TR, BR, BL) in pixels of a sheet with long / short `aspect`, in perspective."""
    w, h = size
    short, long = 1.0, aspect
    sw, sh = (long, short) if rng.random() < 0.5 else (short, long)
    a, b = math.radians(rng.uniform(-tilt, tilt)), math.radians(rng.uniform(-tilt, tilt))
    r = math.radians(roll)
    Rx = np.array([[1, 0, 0], [0, math.cos(a), -math.sin(a)], [0, math.sin(a), math.cos(a)]])
    Ry = np.array([[math.cos(b), 0, math.sin(b)], [0, 1, 0], [-math.sin(b), 0, math.cos(b)]])
    Rz = np.array([[math.cos(r), -math.sin(r), 0], [math.sin(r), math.cos(r), 0], [0, 0, 1]])
    R = Rz @ Rx @ Ry
    f = focal * max(w, h)
    P = np.array([[-sw / 2, -sh / 2, 0], [sw / 2, -sh / 2, 0], [sw / 2, sh / 2, 0], [-sw / 2, sh / 2, 0]]) @ R.T
    near = 0.35 + float(np.max(np.abs(P[:, 2])))      # never behind (or right at) the lens
    lo, hi = near, 60.0
    for _ in range(50):       # distance for the wanted share of the frame
        z = (lo + hi) / 2
        q = np.stack([P[:, 0] * f / (P[:, 2] + z), P[:, 1] * f / (P[:, 2] + z)], axis=1)
        area = 0.5 * abs(np.dot(q[:, 0], np.roll(q[:, 1], -1)) - np.dot(q[:, 1], np.roll(q[:, 0], -1)))
        if area > fill * w * h:
            lo = z
        else:
            hi = z
    return q + np.array([centre[0] * w, centre[1] * h])


def _homography(src, dst):
    A = []
    for (x, y), (u, v) in zip(src, dst):
        A.append([x, y, 1, 0, 0, 0, -u * x, -u * y])
        A.append([0, 0, 0, x, y, 1, -v * x, -v * y])
    m = np.linalg.solve(np.array(A, float), np.array(dst, float).ravel())
    return np.append(m, 1).reshape(3, 3)


def _capsule(d, a, b, ra, rb, c):
    """A finger / arm piece: circle a (ra) to circle b (rb)."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    v = b - a
    n = np.array([-v[1], v[0]]) / max(1e-6, math.hypot(*v))
    d.polygon([tuple(a + n * ra), tuple(b + n * rb), tuple(b - n * rb), tuple(a - n * ra)], fill=c)
    for p, r in ((a, ra), (b, rb)):
        d.ellipse([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=c)


def _hand(rng, at, out, unit, size):
    """Two RGBA layers (behind the sheet, in front of it) of a hand gripping the sheet's edge at `at`, its arm leaving
    along `out` (unit vector away from the sheet). `unit`: the sheet's short side in px."""
    w, h = size
    skin = np.array(SKINS[rng.integers(len(SKINS))], float)
    back, front = Image.new("RGBA", size, (0, 0, 0, 0)), Image.new("RGBA", size, (0, 0, 0, 0))
    db, df = ImageDraw.Draw(back), ImageDraw.Draw(front)
    out = np.asarray(out, float)
    side = np.array([-out[1], out[0]])
    at = np.asarray(at, float)
    col = lambda k: tuple(int(min(255, max(0, v))) for v in skin * k) + (255,)
    s = unit * rng.uniform(0.85, 1.2)
    palm = at + out * s * rng.uniform(0.26, 0.36) + side * s * rng.uniform(-0.05, 0.05)
    bend = rng.uniform(-0.5, 0.5)
    arm_dir = out + side * bend
    arm_dir /= math.hypot(*arm_dir)
    wrist = palm + arm_dir * s * 0.28
    _capsule(db, wrist, wrist + arm_dir * s * 3, 0.13 * s, 0.17 * s, col(0.95))
    if rng.random() < 0.35:        # a sleeve
        c = tuple(int(v) for v in rng.integers(20, 230, 3)) + (255,)
        _capsule(db, wrist + arm_dir * s * 0.25, wrist + arm_dir * s * 3, 0.18 * s, 0.2 * s, c)
    _capsule(db, palm, wrist, 0.17 * s, 0.13 * s, col(0.97))
    # fingers behind the sheet: their roots show outside it
    for k in range(4):
        root = palm + side * s * (-0.15 + 0.1 * k)
        tip = at - out * s * 0.22 + side * s * (-0.17 + 0.11 * k)
        _capsule(db, root, tip, 0.06 * s, 0.05 * s, col(0.80 + 0.05 * (k % 2)))
    # the thumb lies on the sheet
    reach = rng.uniform(0.06, 0.22)
    tip = at - out * s * reach + side * s * rng.uniform(-0.1, 0.1)
    root = palm + side * s * rng.uniform(-0.12, 0.12)
    _capsule(df, root, tip, 0.078 * s, 0.056 * s, col(1.02))
    nail = tip + (root - tip) * 0.05
    _capsule(df, nail, tip + (root - tip) * 0.2, 0.034 * s, 0.034 * s, col(1.12))
    return back, front, tuple((palm + (wrist - palm) * 1.2) / np.array([w, h])), tuple(arm_dir)


def scene(seed, held=None, background_name=None, content=None, light=None, edge=720, grip=None, fill=None, off=None):
    """One photo. held: False (on a table) / True (a hand or two). grip: corner, side, twoCorners, twoSides.
    off: the sheet runs out of the frame (else all four corners are inside it)."""
    rng = np.random.default_rng(seed)
    held = bool(rng.random() < 0.6) if held is None else held
    landscape = rng.random() < 0.5
    w, h = (edge, edge * 3 // 4) if landscape else (edge * 3 // 4, edge)
    name = background_name or (rng.choice(BACKGROUNDS if not held else ["darkroom", "room", "darkroom", "room", "whitewall", "wood",
                                                                        "grey", "black", "floor", "marble", "mat", "lightwood"]))
    content = content or rng.choice(CONTENTS)
    light = light or rng.choice(["even", "gradient", "warmdim", "shadow", "hardshadow"])
    bg = background(rng, h, w, str(name))[:h, :w]

    aspect = float(rng.choice([math.sqrt(2), math.sqrt(2), 1.443, 1.294, 1.0]))
    fill = fill if fill is not None else float(rng.choice([rng.uniform(0.14, 0.35), rng.uniform(0.3, 0.6), rng.uniform(0.55, 0.95)]))
    tilt = 24 if held else 20
    roll = rng.normal(0, 7)
    c = (0.5 + rng.uniform(-0.1, 0.1), 0.5 + rng.uniform(-0.1, 0.1))
    off = bool(rng.random() < 0.12) if off is None else off
    q = _project(rng, aspect, fill, tilt, roll, c, (w, h), rng.uniform(0.32, 0.8))
    if off:        # one or two sides out of the frame: the sheet is bigger than the photo there
        m = q.mean(axis=0)
        q = m + (q - m) * max(1.0, math.sqrt(0.75 * w * h / max(1.0, 0.5 * abs(
            np.dot(q[:, 0], np.roll(q[:, 1], -1)) - np.dot(q[:, 1], np.roll(q[:, 0], -1))))))
        d = rng.integers(4)
        reach = rng.uniform(0.0, 0.08)
        if d == 0:
            q[:, 0] += -reach * w - q[:, 0].min()
        elif d == 1:
            q[:, 0] += w * (1 + reach) - q[:, 0].max()
        elif d == 2:
            q[:, 1] += -reach * h - q[:, 1].min()
        else:
            q[:, 1] += h * (1 + reach) - q[:, 1].max()
    else:
        ex = max((q[:, 0].max() - q[:, 0].min()) / (0.97 * w), (q[:, 1].max() - q[:, 1].min()) / (0.97 * h))
        m = q.mean(axis=0)
        q = m + (q - m) / max(1.0, ex)
        for a, n in ((0, w), (1, h)):
            q[:, a] += max(0.0, 0.01 * n - q[:, a].min()) - max(0.0, q[:, a].max() - 0.99 * n)
    # the sheet: a grid of cells warped one by one (bent when held)
    L1, L2 = math.dist(q[0], q[1]), math.dist(q[1], q[2])
    W, H = max(40, int(L1)), max(40, int(L2))
    tex = sheet_texture(rng, W, H, str(content))
    M = _homography([(0, 0), (W, 0), (W, H), (0, H)], q)
    bow = float(np.clip(rng.normal(0, 0.010), -0.026, 0.026)) * min(L1, L2) if held else rng.uniform(-0.003, 0.003) * min(L1, L2)
    bow2 = float(np.clip(rng.normal(0, 0.006), -0.016, 0.016)) * min(L1, L2) if held else 0.0
    nrm = (np.array(q[3]) + np.array(q[2]) - np.array(q[0]) - np.array(q[1])) / 2
    nrm /= math.hypot(*nrm)
    tan = np.array([-nrm[1], nrm[0]])
    yy, xx = np.mgrid[0:h, 0:w].astype(float)
    Mi = np.linalg.inv(M)

    def inverse(px, py):
        z = Mi[2, 0] * px + Mi[2, 1] * py + Mi[2, 2]
        return (Mi[0, 0] * px + Mi[0, 1] * py + Mi[0, 2]) / z, (Mi[1, 0] * px + Mi[1, 1] * py + Mi[1, 2]) / z
    px, py = xx + 0.5, yy + 0.5
    u, v = inverse(px, py)
    for _ in range(3):        # the bend moves points by bow·4t(1−t) — zero at the corners
        t, s = np.clip(u / W, -0.2, 1.2), np.clip(v / H, -0.2, 1.2)
        du = bow * 4 * t * (1 - t)
        dv = bow2 * 4 * s * (1 - s)
        u, v = inverse(px - nrm[0] * du - tan[0] * dv, py - nrm[1] * du - tan[1] * dv)
    inside = (u > 0) & (v > 0) & (u < W) & (v < H)
    tx = np.stack([ndi.map_coordinates(tex[..., k], [np.clip(v - 0.5, 0, H - 1), np.clip(u - 0.5, 0, W - 1)], order=1) for k in range(3)], axis=-1)
    if held and rng.random() < 0.5:      # creases: soft brightness folds
        tx = tx * (1 + 0.07 * _noise(rng, h, w, min(w, h) / 3, 2))[..., None]
    cover = ndi.gaussian_filter(inside.astype(float), 0.6)[..., None]

    hands, covered = [], []
    back = front = None
    if held:
        grip = grip or str(rng.choice(["corner", "corner", "side", "twoCorners", "twoSides"]))
        ctr = np.mean(q, axis=0)
        unit = min(L1, L2)
        spots = []
        if grip == "corner":
            k = int(rng.choice([0, 3, 2, 1], p=[0.4, 0.3, 0.15, 0.15]))
            spots = [(k, rng.uniform(0.0, 0.16))]
        elif grip == "side":
            spots = [(int(rng.choice([3, 1, 2])), rng.uniform(0.3, 0.7))]
        elif grip == "twoCorners":
            k = int(rng.integers(0, 4))
            spots = [(k, rng.uniform(0.02, 0.14)), ((k + 1) % 4, rng.uniform(0.02, 0.14))]
        else:
            spots = [(3, rng.uniform(0.3, 0.7)), (1, rng.uniform(0.3, 0.7))]
        layers = []
        for (k, t) in spots:
            # k: the side starting at corner k … for a corner grip the hand sits near corner k on one of its two sides
            if grip in ("corner", "twoCorners"):
                other = (k + 3) % 4
                use = k if rng.random() < 0.35 else other
                a, b = np.array(q[use]), np.array(q[(use + 1) % 4])
                p = a + (b - a) * (t if use == k else 1 - t)
            else:
                use = k
                a, b = np.array(q[use]), np.array(q[(use + 1) % 4])
                p = a + (b - a) * t
            n = np.array([b[1] - a[1], a[0] - b[0]])
            n /= math.hypot(*n)
            if np.dot((a + b) / 2 - ctr, n) < 0:
                n = -n
            if grip in ("corner", "twoCorners"):
                away = (np.array(q[k]) - ctr) / math.hypot(*(np.array(q[k]) - ctr))
                n = n * 0.75 + away * 0.25
                n /= math.hypot(*n)
            bk, fr, hp, ad = _hand(rng, p, n, unit, (w, h))
            layers.append((bk, fr))
            hands.append((hp, ad, use, k))
            covered.append(use)
        back = layers
    im = bg
    shade = np.ones((h, w))
    if light == "gradient":
        g = (xx / w - 0.5) * rng.uniform(-0.5, 0.5) + (yy / h - 0.5) * rng.uniform(-0.5, 0.5)
        shade = 0.9 + g
    elif light == "warmdim":
        shade = np.ones((h, w)) * rng.uniform(0.35, 0.6) * (1 - 0.25 * ((xx / w - 0.5) ** 2 + (yy / h - 0.5) ** 2) * 2)
    elif light in ("shadow", "hardshadow"):
        m = Image.new("L", (w, h), 0)
        d = ImageDraw.Draw(m)
        x0 = rng.uniform(0.1, 0.9) * w
        ang = rng.uniform(-0.6, 0.6)
        ww = rng.uniform(0.15, 0.5) * w
        d.polygon([(x0 - ang * h / 2, 0), (x0 + ww - ang * h / 2, 0), (x0 + ww + ang * h / 2, h), (x0 + ang * h / 2, h)], fill=255)
        if rng.random() < 0.5:
            r = rng.uniform(0.1, 0.25) * w
            d.ellipse([x0 - r, h * 0.5 - r, x0 + r, h * 0.5 + r], fill=255)
        m = m.filter(ImageFilter.GaussianBlur(w * (0.02 if light == "shadow" else 0.003)))
        shade = 1 - np.asarray(m, float) / 255 * rng.uniform(0.25, 0.6)
    # the sheet's own contact shadow on a table
    if not held:
        sh = rng.uniform(-0.006, 0.006, 2) * w
        blur = rng.uniform(0.002, 0.008) * w
        cs = ndi.gaussian_filter(ndi.shift(inside.astype(float), (sh[1], sh[0])), blur)
        im = im * (1 - 0.35 * cs[..., None] * rng.uniform(0.0, 1.0))
    if back:
        for bk, _ in back:
            a = np.asarray(bk.filter(ImageFilter.GaussianBlur(0.7)), float)
            al = a[..., 3:] / 255
            tone = 1 + 0.10 * _noise(rng, h, w, w / 12, 2)
            im = im * (1 - al) + a[..., :3] * al * tone[..., None]
    im = im * (1 - cover) + tx * cover
    if back:
        for _, fr in back:
            a = np.asarray(fr.filter(ImageFilter.GaussianBlur(0.7)), float)
            al = a[..., 3:] / 255
            tone = 1 + 0.08 * _noise(rng, h, w, w / 12, 2)
            sh = ndi.gaussian_filter(ndi.shift(al[..., 0], (0.006 * w, 0.006 * w)), 0.006 * w)
            im = im * (1 - 0.35 * sh[..., None] * (1 - al))
            im = im * (1 - al) + a[..., :3] * al * tone[..., None]
    im = im * np.clip(shade, 0.15, 1.3)[..., None]
    cast = np.array([1.0, rng.uniform(0.92, 1.0), rng.uniform(0.78, 1.0)]) if light == "warmdim" else \
        np.array([rng.uniform(0.97, 1.02), 1.0, rng.uniform(0.93, 1.04)])
    im = np.clip(im * cast, 0, 255)
    im = ndi.gaussian_filter(im, (rng.uniform(0.4, 1.0), rng.uniform(0.4, 1.0), 0))
    im += rng.normal(0, 3.5 if light == "warmdim" else 1.8, im.shape)
    truth = [(min(1, max(0, p[0] / w)), min(1, max(0, p[1] / h))) for p in order(q, w >= h)]
    sides = truth_sides(q, covered, w >= h)
    return Scene(np.uint8(np.clip(im, 0, 255)), truth, sides,
                 [(hp, ad) for hp, ad, _, _ in hands],
                 dict(background=str(name), content=str(content), light=str(light), held=held, grip=grip if held else None,
                      fill=fill, aspect=aspect, off=off, raw=[(p[0] / w, p[1] / h) for p in order(q, w >= h)], bow=float(abs(bow) / min(L1, L2))))


def order(q, landscape):
    import detector as D
    return [tuple(p) for p in D.order_quad([tuple(map(float, p)) for p in q], landscape)]


def truth_sides(q, covered, landscape):
    """The covered sides renumbered for the ordered corners."""
    o = order(q, landscape)
    idx = [min(range(4), key=lambda i: math.dist(q[i], p)) for p in o]
    return sorted({idx.index(k) for k in covered})


def small(image, edge=360):
    """The app's detection copy (Lanczos, floor sizes)."""
    h, w = image.shape[:2]
    s = min(1, edge / max(w, h))
    im = Image.fromarray(image)
    return np.asarray(im.resize((max(1, int(w * s)), max(1, int(h * s))), Image.LANCZOS)) if s < 0.999 else image


# MARK: starting outlines (what Vision might return)

def _clip(q):
    return [(min(1.0, max(0.0, float(p[0]))), min(1.0, max(0.0, float(p[1])))) for p in q]


def good_start(sc, rng, jitter=0.003):
    """Vision on a good day: the true corners (clamped to the frame) ± a few tenths of a percent of the long edge."""
    h, w = sc.image.shape[:2]
    L = max(w, h)
    return _clip([(p[0] + rng.normal(0, jitter) * L / w, p[1] + rng.normal(0, jitter) * L / h) for p in sc.truth])


BAD_KINDS = ["slide", "free", "cut", "out", "twoCorners"]


def bad_start(sc, rng, kind=None):
    """An outline that is wrong the way hand-held photos are: (quad, wrong sides, kind).
    slide: a corner at a gripped side slid along the neighbouring side onto the hand / the arm (53c4);
    free: that corner pulled towards the hand in any direction (both its sides turn);
    cut: a side turned or moved into the drawing (ee2e); out: a side moved outwards over the hand;
    twoCorners: two corners slid."""
    h, w = sc.image.shape[:2]
    L = max(w, h)
    S = np.array([w, h], float)
    q = [np.array(p) * S for p in good_start(sc, rng, 0.003)]
    c = sum(q) / 4
    kind = kind or str(rng.choice(BAD_KINDS, p=[0.35, 0.15, 0.25, 0.1, 0.15]))
    k = int(rng.choice(sc.covered)) if sc.covered else int(rng.integers(4))
    a, b = k, (k + 1) % 4                # the side k runs from corner a to corner b

    def slide(i, side):
        """corner i, an end of `side`, moved outwards along its other side."""
        other = (i + 3) % 4 if side == i else (i + 1) % 4        # the far end of its other side
        d = q[i] - q[other]
        d = d / math.hypot(*d)
        q[i] = q[i] + d * rng.uniform(0.07, 0.2) * L
    wrong = {k}
    if kind == "slide":
        slide(a if rng.random() < 0.5 else b, k)
    elif kind == "free":
        i = a if rng.random() < 0.5 else b
        hand = np.array(sc.hands[0][0]) * S if sc.hands else q[i] + (q[i] - c)
        d = hand - q[i]
        q[i] = q[i] + d / max(1e-6, math.hypot(*d)) * rng.uniform(0.06, 0.16) * L
        wrong = {i, (i + 3) % 4}
    elif kind == "cut":
        d = c - (q[a] + q[b]) / 2
        d = d / math.hypot(*d)
        m = rng.uniform(0.05, 0.13) * L
        t = rng.uniform(0, 0.35)
        i, j = (a, b) if rng.random() < 0.5 else (b, a)
        q[i] = q[i] + d * m
        q[j] = q[j] + d * m * t
    elif kind == "out":
        d = (q[a] + q[b]) / 2 - c
        d = d / math.hypot(*d)
        m = rng.uniform(0.06, 0.14) * L
        q[a] = q[a] + d * m * rng.uniform(0.5, 1)
        q[b] = q[b] + d * m * rng.uniform(0.5, 1)
    else:
        slide(a, k)
        o = int(rng.choice(sc.covered)) if sc.covered else (k + 2) % 4
        o = o if o != k else (k + 2) % 4
        slide(o if rng.random() < 0.5 else (o + 1) % 4, o)
        wrong |= {o}
    return _clip([p / S for p in q]), sorted(wrong), kind


def visible_iou(q, raw, w, h, edge=240):
    """IoU of an outline and the true sheet, both cut to the frame."""
    s = edge / max(w, h)
    W, H = int(round(w * s)), int(round(h * s))

    def mask(p):
        im = Image.new("1", (W * 3, H * 3))
        ImageDraw.Draw(im).polygon([((x + 1) * W, (y + 1) * H) for x, y in p], fill=1)
        return np.asarray(im)[H:2 * H, W:2 * W]
    a, b = mask(q), mask(raw)
    return float(np.sum(a & b)) / max(1, int(np.sum(a | b)))


def corner_errors(q, truth, w, h):
    """Per corner: distance in % of the long edge (both clamped to the frame)."""
    L = max(w, h)
    return [100 * math.hypot((a[0] - b[0]) * w, (a[1] - b[1]) * h) / L for a, b in zip(_clip(q), truth)]


def main():
    """scenes.py <folder> <from> <to>: writes the scenes as JPEG (for paper-eval on a Mac)."""
    import os
    import sys
    from multiprocessing import Pool
    folder, a, b = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
    os.makedirs(folder, exist_ok=True)
    with Pool() as p:
        p.starmap(_write, [(folder, s) for s in range(a, b)], chunksize=4)
    print(f"#scenes {a}…{b - 1}")


def _write(folder, seed):
    Image.fromarray(scene(seed, held=seed % 2 == 0).image).save(f"{folder}/{seed:05d}.jpg", quality=95)


if __name__ == "__main__":
    main()

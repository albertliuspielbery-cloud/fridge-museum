"""Port of the 12/11 round-7 paper geometry: PaperDetector.maskSheet (convexHull / hullQuad / orderQuad / inQuadMask,
PaperAspect.estimate without snapping), PaperCandidateScoring.aspectScore / sheetAspect / isSheet / contains, and
PaperDecision.detectorIsDoubtful / sheetAroundDetector — the same rules as the Swift, on synthetic masks (check.py)."""
import math
import numpy as np
from scipy import ndimage as ndi

RATIOS = [math.sqrt(2), 1.294, 4 / 3, 1, 1.443, 1.383]
NEARLY_FULL = 0.95
SUGGESTION = 0.1
MASK_SHEET_FIT = 0.88
MASK_SHEET_MIN_AREA = 0.02
DOUBTFUL_DETECTOR = 0.5
AROUND_MAX_GROWTH = 4.0
AROUND_SAME_SHEET = 1.3
AROUND_MIN_SHARE = 0.9


def _cross(o, a, b):
    return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])


def convex_hull(pts):
    pts = sorted(pts)
    if len(pts) < 3:
        return pts
    lo, up = [], []
    for p in pts:
        while len(lo) >= 2 and _cross(lo[-2], lo[-1], p) <= 0:
            lo.pop()
        lo.append(p)
    for p in reversed(pts):
        while len(up) >= 2 and _cross(up[-2], up[-1], p) <= 0:
            up.pop()
        up.append(p)
    return lo[:-1] + up[:-1]


def _tri(a, b, c):
    return abs((b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])) / 2


def hull_quad(hull):
    H = list(hull)
    while len(H) > 40:
        bi, bv = 0, float('inf')
        for i in range(len(H)):
            v = _tri(H[(i - 1) % len(H)], H[i], H[(i + 1) % len(H)])
            if v < bv:
                bv, bi = v, i
        H.pop(bi)
    n = len(H)
    if n < 4:
        return None
    best, bq = -1.0, None
    for i in range(n):
        for k in range(i + 2, max(i + 2, n)):
            b1, j1, b2, l1 = -1.0, -1, -1.0, -1
            for j in range(i + 1, k):
                v = _tri(H[i], H[j], H[k])
                if v > b1:
                    b1, j1 = v, j
            if k + 1 < n + i:
                for l in range(k + 1, n + i):
                    L = l % n
                    v = _tri(H[i], H[k], H[L])
                    if v > b2:
                        b2, l1 = v, L
            if j1 >= 0 and l1 >= 0 and b1 + b2 > best:
                best, bq = b1 + b2, [H[i], H[j1], H[k], H[l1]]
    return bq


def _dist(a, b):
    return math.hypot(a[0] - b[0], a[1] - b[1])


def order_quad(q, landscape):
    c = (sum(p[0] for p in q) / 4, sum(p[1] for p in q) / 4)
    q = sorted(q, key=lambda p: math.atan2(p[1] - c[1], p[0] - c[0]))
    up = []
    for i in range(4):
        a, b = q[i], q[(i + 1) % 4]
        d = _dist(a, b)
        up.append((b[0] - a[0]) / (d if d > 0 else 1))
    ordr = sorted(range(4), key=lambda i: (-up[i], i))
    s = ordr[0]
    if up[ordr[0]] - up[ordr[1]] < 0.17:
        def wide(i):
            return _dist(q[i], q[(i + 1) % 4]) >= _dist(q[(i + 1) % 4], q[(i + 2) % 4])
        if wide(ordr[1]) == landscape and wide(ordr[0]) != landscape:
            s = ordr[1]
    return [q[(s + k) % 4] for k in range(4)]


def in_quad_mask(q, w, h):
    ys, xs = np.mgrid[0:h, 0:w]
    X, Y = xs + 0.5, ys + 0.5

    def cr(a, b):
        return (b[0] - a[0]) * (Y - a[1]) - (b[1] - a[1]) * (X - a[0])
    s = [cr(q[i], q[(i + 1) % 4]) for i in range(4)]
    pos = (s[0] >= 0) & (s[1] >= 0) & (s[2] >= 0) & (s[3] >= 0)
    neg = (s[0] <= 0) & (s[1] <= 0) & (s[2] <= 0) & (s[3] <= 0)
    return (pos | neg).reshape(-1)


def aspect_estimate(q, iw, ih, focal=None):
    """PaperAspect.estimate(snap: false); q: TL, TR, BR, BL in pixels."""
    m1, m2, m4, m3 = [np.array([p[0], p[1], 1.0]) for p in (q[0], q[1], q[2], q[3])]
    sides = (_dist(q[0], q[1]) + _dist(q[3], q[2])) / (_dist(q[0], q[3]) + _dist(q[1], q[2]))
    with np.errstate(all='ignore'):
        k2 = np.dot(np.cross(m1, m4), m3) / np.dot(np.cross(m2, m4), m3)
        k3 = np.dot(np.cross(m1, m4), m2) / np.dot(np.cross(m3, m4), m2)
    r = float('nan')
    if np.isfinite(k2) and np.isfinite(k3):
        n2 = k2 * m2 - m1
        n3 = k3 * m3 - m1
        u0, v0, L = iw / 2, ih / 2, max(iw, ih)

        def ang(a, b, c, e):
            t1 = math.atan2(b[1] - a[1], b[0] - a[0])
            t2 = math.atan2(e[1] - c[1], e[0] - c[0])
            dd = math.fmod(abs(t1 - t2) * 180 / math.pi, 180)
            return min(dd, 180 - dd)
        conv = min(ang(q[0], q[1], q[3], q[2]), ang(q[0], q[3], q[1], q[2]))
        zz = n2[2] * n3[2]
        num = (n2[0] * n3[0] - (n2[0] * n3[2] + n2[2] * n3[0]) * u0 + zz * u0 * u0) \
            + (n2[1] * n3[1] - (n2[1] * n3[2] + n2[2] * n3[1]) * v0 + zz * v0 * v0)
        with np.errstate(all='ignore'):
            f2 = -num / (n2[2] * n3[2])
        trusted = conv > 3 and np.isfinite(f2) and (0.55 * L) ** 2 < f2 < (1.6 * L) ** 2
        if not trusted:
            f = focal if (focal is not None and 0.3 * L < focal < 4 * L) else 0.75 * L
            f2 = f * f

        def nn(n):
            a = n[0] - u0 * n[2]
            b = n[1] - v0 * n[2]
            return a * a / f2 + b * b / f2 + n[2] * n[2]
        with np.errstate(all='ignore'):
            r = math.sqrt(nn(n2) / nn(n3))
    if not math.isfinite(r) or r <= 0:
        r = sides
    if not math.isfinite(r) or r <= 0:
        r = 1.0
    return min(4.0, max(0.25, r))


def aspect_score(r):
    if not (math.isfinite(r) and r > 0):
        return 0.3
    lr = r if r >= 1 else 1 / r
    if lr > 2.3:
        return 0.3
    d = min(abs(math.log(lr / s)) for s in RATIOS)
    return 0.6 + 0.4 * math.exp(-(d / 0.08) * (d / 0.08))


def sheet_aspect(q, image_aspect):
    w = max(image_aspect, 1e-6)
    r = aspect_estimate([(p[0] * w, p[1]) for p in q], w, 1.0)
    return r if r >= 1 else 1 / r


def quad_area(q):
    s = 0.0
    for i in range(4):
        a, b = q[i], q[(i + 1) % 4]
        s += a[0] * b[1] - b[0] * a[1]
    return abs(s) / 2


def scaled(q, f):
    cx = sum(p[0] for p in q) / 4
    cy = sum(p[1] for p in q) / 4
    return [(cx + (p[0] - cx) * f, cy + (p[1] - cy) * f) for p in q]


def contains(outer, inner):
    def side(a, b, p):
        return (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0])
    o = outer
    orient = 1 if side(o[0], o[1], o[2]) > 0 else -1
    return all(side(o[k], o[(k + 1) % 4], p) * orient >= 0 for p in inner for k in range(4))


def mask_sheet(alpha, w, h, focal=None):
    """PaperDetector.maskSheet: (quad normalized, fit, aspect >= 1, area) of the mask's largest piece, or None."""
    m = np.asarray(alpha).reshape(h, w) > 128
    lab, n = ndi.label(m)
    if n == 0:
        return None
    sizes = ndi.sum(m, lab, range(1, n + 1))
    piece = ndi.binary_fill_holes(lab == (int(np.argmax(sizes)) + 1))
    edge = piece & ~ndi.binary_erosion(piece, border_value=0)
    ys, xs = np.nonzero(edge)
    pts = [(x + 0.5, y + 0.5) for x, y in zip(xs.tolist(), ys.tolist())]
    if len(pts) < 8:
        return None
    hq = hull_quad(convex_hull(pts))
    if hq is None:
        return None
    q = order_quad(hq, landscape=w >= h)
    inq = in_quad_mask(q, w, h)
    pm = piece.reshape(-1)
    fit = float(np.sum(pm & inq)) / max(1, int(np.sum(pm | inq)))
    r = aspect_estimate(q, w, h, focal)
    return dict(quad=[(p[0] / w, p[1] / h) for p in q], fit=fit, aspect=r if r >= 1 else 1 / r,
                area=float(np.sum(inq)) / (w * h))


def cue_grid(alpha, W, H):
    """ForegroundCues.measure's grid: every k-th reading (k = long side / 200), 255 / 0."""
    k = max(1, max(W, H) // 200)
    w, h = (W + k - 1) // k, (H + k - 1) // k
    A = np.asarray(alpha).reshape(H, W)
    ys = np.minimum(H - 1, np.arange(h) * k + k // 2)
    xs = np.minimum(W - 1, np.arange(w) * k + k // 2)
    return ((A[np.ix_(ys, xs)] > 128).astype(np.uint8) * 255).reshape(-1), w, h


def is_sheet(s):
    return s['fit'] >= MASK_SHEET_FIT and aspect_score(s['aspect']) >= 0.9 and MASK_SHEET_MIN_AREA <= s['area'] <= NEARLY_FULL


def detector_is_doubtful(quad, score, image_aspect):
    return score < DOUBTFUL_DETECTOR or aspect_score(sheet_aspect(quad, image_aspect)) < 0.9


def sheet_around_detector(detector, alternatives, image_aspect):
    """alternatives: dicts quad, source ('foreground' | 'document' | 'rectangles'), score (Vision's)."""
    best = None
    da = quad_area(detector)
    growth = AROUND_SAME_SHEET if aspect_score(sheet_aspect(detector, image_aspect)) >= 0.9 else AROUND_MAX_GROWTH
    for c in alternatives:
        a = quad_area(c['quad'])
        if not (a >= da * AROUND_MIN_SHARE and a <= da * growth and a <= NEARLY_FULL and contains(scaled(c['quad'], 1.06), detector)):
            continue
        if c['source'] != 'foreground' and (aspect_score(sheet_aspect(c['quad'], image_aspect)) < 0.9 or c['score'] < SUGGESTION):
            continue
        if best is None or a < quad_area(best['quad']):
            best = c
    return best

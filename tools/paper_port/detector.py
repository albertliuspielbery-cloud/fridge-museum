"""Port of FridgeMuseum/ProcessingKit/PaperDetector.swift (and the ImageOps it uses): the 360 px planes, the edge fit,
`refine` (what the app does with Vision's outline), the brightness detector `detectFull`, and `PaperDecision.legacy`.
Numbers match the Swift to rounding (check.py runs the unit tests' synthetic pictures through this port).

Images are uint8 arrays h × w × 3 (or 4), row 0 = top. Quads are lists of four (x, y), TL → TR → BR → BL;
"normalized" means 0…1 of the frame, everything else is in pixels of the small image."""
import math
import os
import sys

import numpy as np
from scipy import ndimage as ndi

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.append(os.path.join(HERE, "..", "kind_port"))
import paper as KP  # noqa: E402  (convexHull, hullQuad, orderQuad, inQuadMask, PaperAspect, aspectScore, contains)

DETECTION_EDGE = 360          # ImageProcessor.detectionEdge


# MARK: ImageOps

def box_blur(a, r):
    """ImageOps.boxBlur: clamped borders, separable, Float32 (the running sum's rounding differs by < 1e-3)."""
    a = np.asarray(a, np.float32)
    k = 2 * r + 1
    for axis in (1, 0):
        pad = [(0, 0), (0, 0)]
        pad[axis] = (r, r)
        p = np.pad(a.astype(np.float64), pad, mode="edge")
        c = np.cumsum(p, axis=axis)
        zero = np.zeros_like(np.take(c, [0], axis=axis))
        c = np.concatenate([zero, c], axis=axis)
        n = a.shape[axis]
        hi = np.take(c, np.arange(k, k + n), axis=axis)
        lo = np.take(c, np.arange(0, n), axis=axis)
        a = ((hi - lo) / k).astype(np.float32)
    return a


def morph(b, r, dilate):
    """Square dilate / erode with clamped borders (0/1 mask)."""
    f = ndi.maximum_filter if dilate else ndi.minimum_filter
    return f(b, size=2 * r + 1, mode="nearest")


def otsu(hist, total):
    s = float(np.sum(np.arange(256) * hist))
    sb = wb = best = 0.0
    th = 128
    for i in range(256):
        wb += hist[i]
        if wb == 0:
            continue
        wf = total - wb
        if wf == 0:
            break
        sb += i * hist[i]
        v = wb * wf * (sb / wb - (s - sb) / wf) ** 2
        if v > best:
            best, th = v, i
    return th


def quantile(a, f):
    s = np.sort(np.asarray(a).ravel())
    return float(s[min(len(s) - 1, max(0, int(len(s) * f)))]) if len(s) else 0.0


def median(a):
    s = np.sort(np.asarray(a).ravel())
    return float(s[len(s) >> 1]) if len(s) else 0.9


def span(n, lo, hi, step=1):
    a = int(n * lo)
    return range(a, max(a, math.ceil(n * hi)), step)


def grad_mag(R, G, B):
    h, w = R.shape
    g = np.zeros((h, w), np.uint8)
    if w <= 2 or h <= 2:
        return g
    m = np.zeros((h - 2, w - 2), np.float32)
    for A in (R, G, B):
        v = np.abs(A[1:-1, 2:] - A[1:-1, :-2]) + np.abs(A[2:, 1:-1] - A[:-2, 1:-1])
        m = np.maximum(m, v)
    g[1:-1, 1:-1] = np.minimum(255, m * 1.5).astype(np.uint8)
    return g


def flood(G, lab):
    """Marker watershed, weakest edge first (ImageOps.flood)."""
    h, w = G.shape
    g = G.ravel().tolist()
    L = lab.ravel().tolist()
    n = w * h
    q = [[] for _ in range(256)]
    for i in range(n):
        if L[i]:
            q[g[i]].append(i)
    for lv in range(256):
        t = 0
        ql = q[lv]
        while t < len(ql):
            p = ql[t]
            t += 1
            x = p % w
            v = L[p]
            for j, ok in ((p - 1, x > 0), (p + 1, x < w - 1), (p - w, p >= w), (p + w, p < n - w)):
                if ok and L[j] == 0:
                    L[j] = v
                    q[max(lv, g[j])].append(j)
        q[lv] = []
    return np.array(L, np.uint8).reshape(h, w)


def features(img):
    d = img[..., :3].astype(np.float32)
    r, g, b = d[..., 0], d[..., 1], d[..., 2]
    L = (r + g + b) / 3
    s = 90 / (L + 25)
    return np.stack([L * np.float32(0.35), (r - g) * s, ((r + g) / 2 - b) * s], axis=-1)


def distances(F, cs):
    d = np.full(F.shape[:-1], np.float32(3.4e38))
    for c in cs:
        d = np.minimum(d, np.sum((F - c) ** 2, axis=-1))
    return np.sqrt(d)


def kmeans4(pts, iterations=10):
    if not len(pts):
        return []
    P = np.asarray(pts, np.float32)
    cs = [P[min(len(P) - 1, int(f * len(P)))] for f in (0.0, 0.25, 0.5, 0.75)]
    for _ in range(iterations):
        D = np.stack([np.sum((P - c) ** 2, axis=1) for c in cs], axis=1)
        k = np.argmin(D, axis=1)
        cs = [P[k == j].mean(axis=0) if np.any(k == j) else cs[j] for j in range(len(cs))]
    return cs


def border_model(F, ring):
    """ImageOps.borderModel: the table's colours along the frame border (centers only)."""
    h, w = F.shape[:2]
    NS = 24
    ys, xs = np.mgrid[0:h, 0:w]
    on = (xs < ring) | (ys < ring) | (xs >= w - ring) | (ys >= h - ring)
    y, x = ys[on], xs[on]
    a = np.arctan2((y - h / 2) / h, (x - w / 2) / w)
    seg = np.minimum(NS - 1, ((a + math.pi) / (2 * math.pi) * NS).astype(int))
    f = F[on].astype(np.float64)
    mu = [f[seg == k].mean(axis=0) if np.any(seg == k) else None for k in range(NS)]
    md = []
    for i in range(NS):
        md.append(0.0 if mu[i] is None else
                  median([np.linalg.norm(mu[i] - mu[j]) for j in range(NS) if j != i and mu[j] is not None]))
    M = median([md[k] for k in range(NS) if mu[k] is not None])
    lim = max(12, M * 2.5)
    ok = np.array([mu[k] is not None and md[k] <= lim for k in range(NS)])
    use = ok.sum() >= NS * 0.4
    refs = np.array([mu[k] for k in range(NS) if (not use or ok[k]) and mu[k] is not None])
    dref = np.min(np.linalg.norm(f[:, None, :] - refs[None], axis=2), axis=1)
    own = [np.linalg.norm(f[j] - mu[seg[j]]) for j in range(0, len(f), 7) if mu[seg[j]] is not None]
    okd = [dref[j] for j in range(0, len(f), 3) if not use or ok[seg[j]]]
    pl = max(lim, 3 * median(own), quantile(okd, 0.85) if okd else 0)
    step = max(1, len(f) // 3000)
    good = (dref <= pl) & (np.ones(len(f), bool) if not use else ok[seg])
    idx = np.arange(len(f))
    border = f[good & (idx % step == 0)]
    if len(border) < 50:
        border = f[idx % step == 0]
    return kmeans4(border)


# MARK: PaperDetector

class Planes:
    """PaperDetector.Planes: box-blurred (r = 1) colour channels of the small image."""

    def __init__(self, img):
        self.h, self.w = img.shape[:2]
        self.R, self.G, self.B = (box_blur(img[..., c], 1) for c in range(3))
        self.stack = np.stack([self.R, self.G, self.B], axis=-1).astype(np.float64)


def sample(pl, x, y):
    """Bilinear, clamped to the frame (`at` in edgeFit); x, y arrays → … × 3."""
    x = np.clip(x, 0, pl.w - 1.001)
    y = np.clip(y, 0, pl.h - 1.001)
    xi, yi = x.astype(int), y.astype(int)
    fx, fy = (x - xi)[..., None], (y - yi)[..., None]
    A = pl.stack
    top = A[yi, xi] * (1 - fx) + A[yi, xi + 1] * fx
    bot = A[yi + 1, xi] * (1 - fx) + A[yi + 1, xi + 1] * fx
    return top * (1 - fy) + bot * fy


def _ts():
    out, t = [], 0.08
    while t < 0.93:
        out.append(t)
        t += 0.035
    return np.array(out)


TS = _ts()


def _side_scores(a, b, nrm, das, dbs, pl, robust):
    """sideScore for every pair of end offsets (das[i], dbs[i]) along nrm."""
    A = a[None] + nrm[None] * das[:, None]
    B = b[None] + nrm[None] * dbs[:, None]
    p = A[:, None] + (B - A)[:, None] * TS[None, :, None]
    o, i = p + nrm * 1.5, p - nrm * 1.5
    bad = (o[..., 0] < 0.5) | (o[..., 1] < 0.5) | (o[..., 0] > pl.w - 1.5) | (o[..., 1] > pl.h - 1.5)
    v = np.sum(np.abs(sample(pl, o[..., 0], o[..., 1]) - sample(pl, i[..., 0], i[..., 1])), axis=-1)
    cnt = np.sum(~bad, axis=1)
    if robust:
        s = np.sort(np.where(bad, np.inf, v), axis=1)
        k = (cnt * 0.3).astype(int)
        r = s[np.arange(len(s)), np.minimum(k, s.shape[1] - 1)]
    else:
        r = np.sum(np.where(bad, 0, v), axis=1) / np.maximum(cnt, 1)
    return np.where(cnt < 8, -1.0, r)


def line_intersection(a, b, c, d):
    r, s = b - a, d - c
    den = r[0] * s[1] - r[1] * s[0]
    if abs(den) < 1e-9:
        return None
    t = ((c[0] - a[0]) * s[1] - (c[1] - a[1]) * s[0]) / den
    return a + r * t


def outward_normal(a, b, c):
    nrm = np.array([b[1] - a[1], a[0] - b[0]], float)
    ln = math.hypot(*nrm)
    nrm /= ln if ln > 0 else 1
    return -nrm if float(np.dot((a + b) / 2 - c, nrm)) < 0 else nrm


def edge_fit(q, pl, snap, rng=0.02, robust=False):
    """PaperDetector.edgeFit: (quad, mean contrast over the measured sides, number of measured sides, per-side)."""
    q = [np.asarray(p, float) for p in q]
    c = sum(q) / 4
    L = max(pl.w, pl.h)
    lines, cons = [], []
    for k in range(4):
        a, b = q[k], q[(k + 1) % 4]
        nrm = outward_normal(a, b, c)
        best = float(_side_scores(a, b, nrm, np.zeros(1), np.zeros(1), pl, robust)[0])
        ba = bb = 0.0
        if snap and best >= 0:
            Rr = max(3, int(math.floor(L * rng + 0.5)))
            st = 2 if Rr > 10 else 1

            def sweep(das, dbs, best, ba, bb):
                s = _side_scores(a, b, nrm, das, dbs, pl, robust)
                for da, db, v in zip(das.tolist(), dbs.tolist(), s.tolist()):
                    if v > best * 1.02:
                        best, ba, bb = v, da, db
                return best, ba, bb
            g = np.arange(-Rr, Rr + 1, st, dtype=float)
            da, db = np.meshgrid(g, g, indexing="ij")
            best, ba, bb = sweep(da.ravel(), db.ravel(), best, ba, bb)
            if st > 1:
                g = np.array([-1.0, 0, 1])
                da, db = np.meshgrid(ba + g, bb + g, indexing="ij")
                best, ba, bb = sweep(da.ravel(), db.ravel(), best, ba, bb)
        lines.append((a + nrm * ba, b + nrm * bb))
        cons.append(best)
    out = q
    if snap:
        lim = L * max(0.06, rng * 2)
        out = []
        for k in range(4):
            l0, l1 = lines[(k + 3) % 4], lines[k]
            p = line_intersection(l0[0], l0[1], l1[0], l1[1])
            out.append(p if p is not None and math.hypot(*(p - q[k])) < lim else q[k])
    v = [x for x in cons if x >= 0]
    return out, (sum(v) / len(v) if v else -1.0), len(v), cons


def poly_area(q):
    a = (q[2][0] - q[0][0]) * (q[3][1] - q[1][1])
    b = (q[3][0] - q[1][0]) * (q[2][1] - q[0][1])
    return abs(a - b) / 2


def order_quad(q, landscape):
    return [np.asarray(p, float) for p in KP.order_quad([tuple(map(float, p)) for p in q], landscape)]


def normalize(q, w, h, shrink):
    c = sum(np.asarray(p, float) for p in q) / 4
    s = [c + (np.asarray(p, float) - c) * shrink for p in q]
    return [(min(1.0, max(0.0, p[0] / w)), min(1.0, max(0.0, p[1] / h))) for p in s]


def to_px(q, w, h):
    return [np.array([p[0] * w, p[1] * h], float) for p in q]


def is_convex(q):
    sign = 0.0
    for i in range(4):
        a, b, c = q[i], q[(i + 1) % 4], q[(i + 2) % 4]
        cr = (b[0] - a[0]) * (c[1] - b[1]) - (b[1] - a[1]) * (c[0] - b[0])
        if abs(cr) < 1e-9:
            return False
        if sign == 0:
            sign = cr
        elif (cr > 0) != (sign > 0):
            return False
    return True


def edge_measure(quad, pl):
    """PaperDetector.edgeMeasure: (robust colour change across the sides, −1 when < 2 of them can be measured; sides)"""
    if pl.w <= 8 or pl.h <= 8:
        return -1.0, 0
    _, con, sides, _ = edge_fit(to_px(quad, pl.w, pl.h), pl, snap=False, rng=0, robust=True)
    return (con if sides >= 2 else -1.0), sides


def refine(quad, pl):
    """PaperDetector.refine: ±2 % snap of a normalized outline; (quad, raw contrast, measured sides)."""
    w, h = pl.w, pl.h
    if w <= 8 or h <= 8:
        return quad, -1.0, 0
    q0 = to_px(quad, w, h)
    _, c0, s0, _ = edge_fit(q0, pl, snap=False, rng=0, robust=True)
    q1 = order_quad(edge_fit(q0, pl, snap=True)[0], w >= h)
    _, c1, s1, _ = edge_fit(q1, pl, snap=False, rng=0, robust=True)
    ratio = poly_area(q1) / max(1, poly_area(q0))
    if c1 > c0 * 1.05 and 0.9 < ratio < 1.1:
        r = normalize(q1, w, h, 1)
        if is_convex(r):
            return r, c1, s1
    return quad, c0, s0


def smooth_step(e0, e1, x):
    t = min(1.0, max(0.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


def _largest(b):
    lab, n = ndi.label(b)
    if n == 0:
        return None
    sizes = ndi.sum(np.ones_like(lab), lab, range(1, n + 1))
    return ndi.binary_fill_holes(lab == int(np.argmax(sizes)) + 1)


def _quad_candidate(m, pl):
    w, h = pl.w, pl.h
    er = ndi.binary_erosion(m, border_value=0)
    ys, xs = np.nonzero(m & ~er)
    if len(ys) < 8:
        return None
    hq = KP.hull_quad(KP.convex_hull([(x + 0.5, y + 0.5) for x, y in zip(xs.tolist(), ys.tolist())]))
    if hq is None:
        return None
    q = order_quad(edge_fit(order_quad(hq, w >= h), pl, snap=True)[0], w >= h)
    Q = KP.in_quad_mask([tuple(p) for p in q], w, h).reshape(h, w)
    I, U, A = int(np.sum(m & Q)), int(np.sum(m | Q)), int(np.sum(Q))
    af, fit = A / (w * h), I / max(1, U)
    con = edge_fit(q, pl, snap=False, rng=0, robust=True)[1]
    score = fit * (0.75 if con < 0 else smooth_step(5, 28, con)) * smooth_step(0.04, 0.12, af)
    return dict(q=q, fit=fit, con=con, af=af, score=score)


def detect_full(img):
    """PaperDetector.detectFull: dict quad (normalized), isGuess, score, candidate, fit, af."""
    h, w = img.shape[:2]
    full = [(0, 0), (1, 0), (1, 1), (0, 1)]
    guess = dict(quad=full, isGuess=True, score=0.0, candidate=None, fit=0.0, af=0.0)
    if w <= 8 or h <= 8:
        return guess
    d = img[..., :3].astype(np.float64)
    lum = 0.299 * d[..., 0] + 0.587 * d[..., 1] + 0.114 * d[..., 2]
    L = np.clip(lum - 1.5 * (d.max(axis=2) - d.min(axis=2)), 0, 255).astype(np.uint8)
    pl = Planes(img)
    Gm = grad_mag(pl.R, pl.G, pl.B)
    T = otsu(np.bincount(L.ravel(), minlength=256).astype(float), float(w * h))

    def clean(b):
        c = morph(morph(b, 3, True), 3, False)
        return morph(morph(c, 1, False), 1, True)
    a = clean((L > T).astype(np.uint8))
    masks = [a]
    F = features(img)
    ring = max(2, int(math.floor(min(w, h) * 0.03 + 0.5)))
    Dd = distances(F, border_model(F, ring))
    maxD = quantile(Dd.ravel()[:((w * h) >> 2) * 4:4], 0.99)
    if maxD <= 0:
        maxD = 1.0
    hd = np.bincount(np.minimum(255, (Dd / maxD * 255).astype(int)).ravel(), minlength=256).astype(float)
    TD = max(6.0, otsu(hd, float(w * h)) / 255 * maxD)
    masks.append(clean((Dd > TD).astype(np.uint8)))
    bp = int(a[0].sum() + a[-1].sum() + a[:, 0].sum() + a[:, -1].sum())
    bc = [(y, x) for y in span(h, 0.35, 0.65, 2) for x in span(w, 0.35, 0.65, 2) if L[y, x] > T]
    br = [(0, x) for x in range(0, w, 2)] + [(h - 1, x) for x in range(0, w, 2)] \
        + [(y, 0) for y in range(0, h, 2)] + [(y, w - 1) for y in range(0, h, 2)]
    br = [p for p in br if a[p]]

    def med_c(ix):
        r, g, b = (median([A[p] for p in ix]) for A in (pl.R, pl.G, pl.B))
        s = r + g + b + 1
        return np.array([r / s, g / s, b / s])
    cdiff = float(np.sum(np.abs(med_c(br) - med_c(bc)))) * 1000 if br and bc else 0.0
    border_is_paper = bp / (2 * (w + h)) > 0.5 and cdiff < 25
    lab = np.zeros((h, w), np.uint8)
    ys, xs = span(h, 0.3, 0.7), span(w, 0.3, 0.7)
    sl = (slice(ys.start, ys.stop), slice(xs.start, xs.stop))
    lb = quantile(L[sl].astype(np.float32), 0.5)
    lab[sl] = ((L[sl] >= lb) & (Gm[sl] < 12)).astype(np.uint8)
    lab[0], lab[-1], lab[:, 0], lab[:, -1] = 2, 2, 2, 2
    masks.append(morph((flood(Gm, lab) == 1).astype(np.uint8), 1, False))
    R = max(3, int(math.floor(max(w, h) * 0.016 + 0.5)))
    masks.append(morph(morph(a, R, False), R, True))
    masks.append(morph(morph(masks[2], R, False), R, True))
    best = None
    for j, mk in enumerate(masks):
        m = _largest(mk != 0)
        cq = _quad_candidate(m, pl) if m is not None else None
        if cq is None:
            continue
        if j in (1, 2, 4) and (cq["af"] > 0.9 or (border_is_paper and cq["fit"] < 0.95)):
            cq["score"] *= 0.5
        if best is None or cq["score"] > best["score"] + 0.02:
            best = cq
    if best is None:
        return guess
    if best["af"] < 0.96 and best["fit"] < 0.95:
        r0 = edge_fit(best["q"], pl, snap=False, rng=0, robust=True)[1]
        wq = order_quad(edge_fit(best["q"], pl, snap=True, rng=0.08, robust=True)[0], w >= h)
        r1 = edge_fit(wq, pl, snap=False, rng=0, robust=True)[1]
        ratio = poly_area(wq) / max(1, poly_area(best["q"]))
        if r1 > r0 * 1.15 and 0.8 < ratio < 1.3:
            best["q"] = order_quad(edge_fit(wq, pl, snap=True)[0], w >= h)
    q = normalize(best["q"], w, h, 0.994)
    if best["score"] < 0.4 or best["af"] > 0.96:
        return dict(quad=full, isGuess=True, score=best["score"], candidate=q if is_convex(q) else None, fit=best["fit"],
                    af=best["af"])
    return dict(quad=q, isGuess=False, score=best["score"], candidate=q, fit=best["fit"], af=best["af"])


def legacy(vision, det, pl):
    """PaperDecision.legacy with a Vision document outline `vision` (normalized, confidence ≥ 0.5) or None:
    (quad, method) — quad None when the whole photo stays."""
    if vision is not None and is_convex(vision) and KP.quad_area(vision) >= 0.12:
        q, con, _ = refine(vision, pl)
        if con < 5 or (con < 8 and not det["isGuess"] and det["score"] > 0.6):
            return (None, "none") if det["isGuess"] else (det["quad"], "detector")
        return q, "vision"
    return (None, "none") if det["isGuess"] else (det["quad"], "detector")

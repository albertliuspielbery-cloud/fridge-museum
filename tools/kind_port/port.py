"""Line-by-line port of FridgeMuseum TablePlane / DepthMap / ImageOps helpers (Swift) for tools/kind_port/check.py.
Same fixed-seed RANSAC (SplitMix64), so results match the Swift unit tests; numpy only where it doesn't change them."""
import math
import numpy as np

MASK64 = (1 << 64) - 1


class Rng:
    def __init__(self, seed):
        self.s = seed & MASK64

    def next(self):
        self.s = (self.s + 0x9E3779B97F4A7C15) & MASK64
        z = self.s
        z = ((z ^ (z >> 30)) * 0xBF58476D1CE4E5B9) & MASK64
        z = ((z ^ (z >> 27)) * 0x94D049BB133111EB) & MASK64
        return z ^ (z >> 31)

    def below(self, n):
        if n <= 1:
            return 0
        return self.next() % n

    def unit(self):
        return (self.next() >> 11) / float(1 << 53)


def valid(v):
    return np.isfinite(v) & (v > 0)


class DepthMap:
    def __init__(self, w, h, d, sw=None, sh=None, low=False):
        self.w, self.h = w, h
        self.d = np.asarray(d, dtype=np.float32).reshape(h * w)
        self.sw = sw or w
        self.sh = sh or h
        self.low = low

    def downsampled(self, max_edge):
        long = max(self.w, self.h)
        if max_edge <= 0 or long <= max_edge:
            return self
        k = int(math.ceil(long / max_edge))
        w = max(1, (self.w + k - 1) // k)
        h = max(1, (self.h + k - 1) // k)
        D = self.d.reshape(self.h, self.w)
        out = np.zeros(w * h, dtype=np.float32)
        for oy in range(h):
            y0, y1 = oy * k, min(self.h, oy * k + k)
            for ox in range(w):
                x0, x1 = ox * k, min(self.w, ox * k + k)
                blk = D[y0:y1, x0:x1]
                m = valid(blk)
                nv = int(m.sum())
                tot = blk.size
                if nv > 0 and nv * 3 >= tot:
                    out[oy * w + ox] = np.float32(blk[m].astype(np.float32).sum(dtype=np.float32) / np.float32(nv))
        return DepthMap(w, h, out, self.sw, self.sh, self.low)


def solve(A, b, n):
    A = np.array(A, dtype=float).reshape(n, n)
    b = np.array(b, dtype=float)
    try:
        if abs(np.linalg.det(A)) < 1e-300:
            return None
        x = np.linalg.solve(A, b)
    except np.linalg.LinAlgError:
        return None
    if not np.all(np.isfinite(x)):
        return None
    return x


def plane_through(pts):
    A = []
    B = []
    for (x, y, d) in pts:
        A += [x - 0.5, y - 0.5, 1]
        B.append(d)
    s = solve(A, B, 3)
    return None if s is None else (s[0], s[1], s[2])


def pdisp(p, x, y):
    return p[0] * (x - 0.5) + p[1] * (y - 0.5) + p[2]


def median(a):
    if len(a) == 0:
        return 0.0
    s = np.sort(np.asarray(a))
    return float(s[len(s) // 2])


RANSAC_IT = 160
TOL = 0.012
MINPTS = 60
SCORING = 3000
REFINE = 20000


def fit(m, points):
    w, h = m.w, m.h
    points = list(points)
    step = max(1, len(points) // REFINE)
    idx = np.array(points[::step], dtype=np.int64)
    idx = idx[(idx >= 0) & (idx < len(m.d))]
    v = m.d[idx]
    ok = valid(v)
    idx = idx[ok]
    xs = ((idx % w) + 0.5) / w
    ys = ((idx // w) + 0.5) / h
    ds = m.d[idx].astype(float)
    n = len(ds)
    if n < MINPTS:
        return None
    ev = max(1, n // SCORING)
    rng = Rng(0x464D444550544831)
    best = None
    bests = -math.inf
    exs, eys, eds = xs[::ev], ys[::ev], ds[::ev]
    for _ in range(RANSAC_IT):
        i0, i1, i2 = rng.below(n), rng.below(n), rng.below(n)
        if i0 == i1 or i1 == i2 or i0 == i2:
            continue
        area2 = abs((xs[i1] - xs[i0]) * (ys[i2] - ys[i0]) - (xs[i2] - xs[i0]) * (ys[i1] - ys[i0]))
        if not area2 > 0.004:
            continue
        p = plane_through([(xs[i0], ys[i0], ds[i0]), (xs[i1], ys[i1], ds[i1]), (xs[i2], ys[i2], ds[i2])])
        if p is None:
            continue
        r = (eds - pdisp(p, exs, eys)) / eds
        q = (r / TOL) ** 2
        score = float(np.sum(np.where(q < 1, 1 - q, 0)))
        if score > bests:
            bests = score
            best = p
    if best is None:
        return None
    p = best
    scale = TOL / 2
    for _ in range(8):
        r = np.abs((ds - pdisp(p, xs, ys)) / ds)
        inl = r[r < max(3 * scale, TOL)]
        if len(inl) < MINPTS:
            break
        scale = max(0.0015, 1.4826 * median(inl))
        cut = 4.685 * scale
        rr = (ds - pdisp(p, xs, ys)) / ds
        sel = np.abs(rr) < cut
        t = rr[sel] / cut
        wt = (1 - t * t) ** 2 / (ds[sel] ** 2)
        u = xs[sel] - 0.5
        vv = ys[sel] - 0.5
        d = ds[sel]
        A = [np.sum(wt * u * u), np.sum(wt * u * vv), np.sum(wt * u),
             np.sum(wt * u * vv), np.sum(wt * vv * vv), np.sum(wt * vv),
             np.sum(wt * u), np.sum(wt * vv), np.sum(wt)]
        s = solve(A, [np.sum(wt * u * d), np.sum(wt * vv * d), np.sum(wt * d)], 3)
        if s is None:
            break
        p = (s[0], s[1], s[2])
    rel = np.abs((ds - pdisp(p, xs, ys)) / ds)
    inner = rel[rel < max(3 * scale, TOL)]
    noise = 1.0 if len(inner) == 0 else 1.4826 * median(inner)
    band = max(3 * noise, TOL)
    inl = int(np.sum(rel < band))
    c = p[2]
    dist = None
    if c > 0:
        z = 1 / c
        dist = z if 0.08 <= z <= 2 else None
    return dict(plane=p, noise=noise, inliers=inl / n, n=n, dist=dist)


def relief(m, p):
    w, h = m.w, m.h
    ii = np.arange(w * h)
    x = ((ii % w) + 0.5) / w
    y = ((ii // w) + 0.5) / h
    d = m.d.astype(float)
    out = np.full(w * h, np.nan, dtype=np.float32)
    ok = valid(m.d)
    out[ok] = ((d[ok] - pdisp(p, x[ok], y[ok])) / d[ok]).astype(np.float32)
    return out


def morph(b, w, h, r, dilate):
    B = np.asarray(b, dtype=np.uint8).reshape(h, w)
    pad = np.pad(B, ((0, 0), (r, r)), mode='edge')
    if dilate:
        t = np.zeros_like(B)
        for k in range(2 * r + 1):
            t |= pad[:, k:k + w]
    else:
        t = np.ones_like(B)
        for k in range(2 * r + 1):
            t &= pad[:, k:k + w]
    pad2 = np.pad(t, ((r, r), (0, 0)), mode='edge')
    if dilate:
        o = np.zeros_like(B)
        for k in range(2 * r + 1):
            o |= pad2[k:k + h, :]
    else:
        o = np.ones_like(B)
        for k in range(2 * r + 1):
            o &= pad2[k:k + h, :]
    return (o != 0).astype(np.uint8).reshape(-1)


def components(b, w, h):
    from scipy import ndimage
    B = np.asarray(b).reshape(h, w) != 0
    lab, cnt = ndimage.label(B, structure=[[0, 1, 0], [1, 1, 1], [0, 1, 0]])
    # Swift labels in raster order of first pixel: scipy also labels in raster scan order.
    lab = lab.reshape(-1)
    x0 = [0] * (cnt + 1); y0 = [0] * (cnt + 1); x1 = [0] * (cnt + 1); y1 = [0] * (cnt + 1); area = [0] * (cnt + 1)
    objs = ndimage.find_objects(lab.reshape(h, w))
    for k, sl in enumerate(objs, start=1):
        y0[k], y1[k] = sl[0].start, sl[0].stop - 1
        x0[k], x1[k] = sl[1].start, sl[1].stop - 1
        area[k] = int(np.sum(lab == k))
    return dict(labels=lab, count=cnt, x0=x0, y0=y0, x1=x1, y1=y1, area=area)


def quad_contains(q, x, y):
    p = q
    pos = np.zeros_like(x, dtype=bool)
    neg = np.zeros_like(x, dtype=bool)
    for i in range(4):
        a, b = p[i], p[(i + 1) % 4]
        cross = (b[0] - a[0]) * (y - a[1]) - (b[1] - a[1]) * (x - a[0])
        pos |= cross > 1e-12
        neg |= cross < -1e-12
    return ~(pos & neg)


def quad_area(q):
    s = 0
    for i in range(4):
        a, b = q[i], q[(i + 1) % 4]
        s += a[0] * b[1] - b[0] * a[1]
    return abs(s) / 2


def rect(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]

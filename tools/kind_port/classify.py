"""Line-by-line Python port of FridgeMuseum/ProcessingKit/KindClassifier.classify (fix/kind-realdata), used to check
the unit-test expectations without a Swift compiler. Not shipped; keep in step with the Swift code when changing it.
Not ported: the field-of-view and focus-range gates (need PhotoInfo) and the image cues."""
import math
import numpy as np
from port import *  # noqa: F401,F403

MAP_EDGE = 160
RAISED_FLOOR, RAISED_NF = 0.02, 4.0
HIGH_FLOOR, HIGH_NF = 0.045, 6.0
LEVEL_P98 = 0.012
MAX_NOISE = 0.02
CONF_NOISE = 0.01
UNCERTAIN = 0.7
MIN_VALID = 0.5
MIN_INL = 0.45
CENTER_MARGIN = 0.12
BEHIND = -0.25
FAR_FACTOR = 2.0
HORIZON = 0.1
MIN_SPREAD = 0.003
FALLBACK_REASONS = ('noPlane', 'noisy', 'holes')


def unsure(reason, s):
    return dict(kind=None, conf=0.0, reason=reason, s=s)


def elongation(label, labels, w, h):
    ii = np.nonzero(labels == label)[0]
    n = len(ii)
    if n < 3:
        return 0.0
    x = (ii % w).astype(float); y = (ii // w).astype(float)
    mx, my = x.mean(), y.mean()
    dx, dy = x - mx, y - my
    xx, xy, yy = (dx * dx).mean(), (dx * dy).mean(), (dy * dy).mean()
    tr = xx + yy; det = xx * yy - xy * xy
    disc = math.sqrt(max(0, tr * tr / 4 - det))
    l1 = tr / 2 + disc; l2 = max(1e-6, tr / 2 - disc)
    return math.sqrt(l1 / l2)


def slab_share(m, labels, label, noise):
    idx = list(np.nonzero(labels == label)[0])
    top = fit(m, idx)
    if top is None:
        return 0.0
    r = relief(m, top['plane'])
    band = max(TOL, 3 * noise)
    rr = r[idx]
    ok = np.isfinite(rr)
    return float(np.sum(np.abs(rr[ok]) < band)) / max(1, int(ok.sum()))


def sheet_surface(m, subject, start, noise):
    w, h = m.w, m.h
    ii = np.nonzero(subject)[0]
    v = m.d[ii]
    ok = valid(v)
    ii = ii[ok]
    xs = ((ii % w) + 0.5) / w - 0.5
    ys = ((ii // w) + 0.5) / h - 0.5
    ds = m.d[ii].astype(float)
    n = len(ds)
    if n < 40:
        return None
    p = np.array([start[2], start[0], start[1], 0, 0, 0], dtype=float)
    rows = np.stack([np.ones(n), xs, ys, xs * xs, xs * ys, ys * ys], axis=1)
    scale = max(0.003, noise)
    for _ in range(8):
        model = rows @ p
        r = np.abs((ds - model) / ds)
        a1 = r[r < max(3 * scale, 0.02)]
        if len(a1) < 20:
            break
        scale = max(0.0015, 1.4826 * median(a1))
        cut = 4.685 * scale
        rr = (ds - model) / ds
        sel = np.abs(rr) < cut
        t = rr[sel] / cut
        wt = (1 - t * t) ** 2 / ds[sel] ** 2
        R = rows[sel]
        A = (R * wt[:, None]).T @ R
        B = (R * wt[:, None]).T @ ds[sel]
        sol = solve(A.reshape(-1), B, 6)
        if sol is None:
            break
        p = sol
    return p


def sheet_disp(p, x, y):
    u, v = x - 0.5, y - 0.5
    return p[0] + p[1] * u + p[2] * v + p[3] * u * u + p[4] * u * v + p[5] * v * v


def subject_mask(w, h, quad):
    ii = np.arange(w * h)
    fx = ((ii % w) + 0.5) / w
    fy = ((ii // w) + 0.5) / h
    if quad is not None:
        return quad_contains(quad, fx, fy).astype(np.uint8)
    return ((fx >= CENTER_MARGIN) & (fx <= 1 - CENTER_MARGIN) & (fy >= CENTER_MARGIN) & (fy <= 1 - CENTER_MARGIN)).astype(np.uint8)


def evaluate(m, quad, base):
    w, h, n = m.w, m.h, m.w * m.h
    s = dict(base)
    subject = subject_mask(w, h, quad)
    s['region'] = 'center' if quad is None else 'quad'
    sc0 = int(subject.sum())
    if sc0 < 40:
        return unsure('noSubject', s)
    sv = m.d[(subject != 0) & valid(m.d)]
    near_ref = float(np.median(sv)) if len(sv) else 0.0
    far_cut = near_ref / FAR_FACTOR
    if quad is not None:
        r = max(2, int(round(max(w, h) * 0.10)))
        grown = morph(subject, w, h, r, True)
        ring = list(np.nonzero((grown != 0) & (subject == 0))[0])
    else:
        ring = list(np.nonzero(subject == 0)[0])
    ring = [i for i in ring if not (valid(m.d[i]) and m.d[i] < far_cut)]
    ring_valid = int(np.sum(valid(m.d[ring]))) if ring else 0
    use_ring = ring_valid >= max(120, n // 12)
    s['planeSource'] = 'ring' if use_ring else 'all'
    allpts = [i for i in range(n) if not (valid(m.d[i]) and m.d[i] < far_cut)]
    f = fit(m, ring if use_ring else allpts)
    if f is None:
        return unsure('noPlane', s)
    s['inl'] = f['inliers']; s['noise'] = f['noise']; s['dist'] = f['dist']; s['plane'] = f['plane']
    rel = relief(m, f['plane'])
    # background: farther than FAR_FACTOR x the table under the subject, or past the plane's horizon
    ii = np.arange(n)
    xs_ = ((ii % w) + 0.5) / w; ys_ = ((ii // w) + 0.5) / h
    dpl = pdisp(f['plane'], xs_, ys_)
    sub0 = subject != 0
    dtab = float(np.median(dpl[sub0])) if sub0.any() else f['plane'][2]
    bg = valid(m.d) & ((m.d < dtab / FAR_FACTOR) | (dpl <= dtab * HORIZON))
    s['bg'] = float(np.sum(bg & sub0)) / sc0
    rel = np.where(bg, np.nan, rel).astype(np.float32)
    subject = (sub0 & ~bg).astype(np.uint8)
    sc = int(subject.sum())
    if sc < 40:
        return unsure('noSubject', s)
    s['measured'] = False
    sel = subject != 0
    rv = rel[sel]
    fin = np.isfinite(rv)
    validc = int(fin.sum())
    hs = rv[fin & (rv > BEHIND)]
    s['valid'] = validc / sc
    if not (s['valid'] >= MIN_VALID and len(hs) >= 40):
        return unsure('holes', s)
    if f['inliers'] < MIN_INL:
        return unsure('noPlane', s)
    if f['noise'] > MAX_NOISE:
        return unsure('noisy', s)
    tR = np.float32(max(RAISED_FLOOR, RAISED_NF * f['noise']))
    tH = np.float32(max(HIGH_FLOOR, HIGH_NF * f['noise']))
    finite = np.isfinite(rel)
    highAll = (finite & (rel > tH)).astype(np.uint8)
    cc = components(highAll, w, h)
    cnt = cc['count']
    lab = cc['labels']
    atEdge = [False] * (cnt + 1)
    for k in range(1, cnt + 1):
        atEdge[k] = cc['x0'][k] == 0 or cc['y0'][k] == 0 or cc['x1'][k] == w - 1 or cc['y1'][k] == h - 1
    sel = subject != 0
    rv = rel[sel]
    hs = rv[np.isfinite(rv) & (rv > BEHIND)]
    if len(hs) < 40:
        return unsure('noSubject', s)
    srt = np.sort(hs)
    q = lambda fr: float(srt[min(len(srt) - 1, max(0, int(len(srt) * fr)))])
    s['p50'], s['p90'], s['p98'] = q(0.5), q(0.9), q(0.98)
    s['measured'] = True
    total = float(len(hs))
    raisedCount = int(np.sum(sel & finite & (rel > tR)))
    s['raised'] = raisedCount / total
    inS = [0] * (cnt + 1)
    peak = [0.0] * (cnt + 1)
    hc = ec = 0
    for i in np.nonzero(sel & (highAll != 0))[0]:
        L = int(lab[i])
        hc += 1
        if atEdge[L]:
            ec += 1
        inS[L] += 1
        peak[L] = max(peak[L], float(rel[i]))
    s['high'] = hc / total
    s['edge'] = ec / total
    largest = 0
    for k in range(1, cnt + 1):
        if not atEdge[k] and inS[k] > (0 if largest == 0 else inS[largest]):
            largest = k
    s['obj'] = s['peak'] = s['elong'] = 0.0
    if largest > 0:
        s['obj'] = inS[largest] / total
        s['peak'] = peak[largest]
        s['elong'] = elongation(largest, lab, w, h)
    ownHigh = s['high'] - s['edge']
    s['rim'] = 0.0
    if raisedCount > 0:
        band = max(1, int(round(math.sqrt(sc) * 0.12)))
        interior = morph(subject, w, h, band, False)
        rim = int(np.sum(sel & (interior == 0) & finite & (rel > tR)))
        s['rim'] = rim / raisedCount
    s['sheetRaised'] = None; s['sheetP98'] = None
    if quad is not None and s['raised'] > 0.02:
        starts = [f['plane']]
        sidx = list(np.nonzero(sel)[0])
        own = fit(m, sidx)
        if own is not None:
            starts.append(own['plane'])
        ii = np.array(sidx)
        xs = ((ii % w) + 0.5) / w; ys = ((ii // w) + 0.5) / h
        dd = m.d[ii].astype(float); vv = rel[ii]
        ok = valid(m.d[ii]) & np.isfinite(vv) & (vv > BEHIND)
        for st in starts:
            sh = sheet_surface(m, subject, st, f['noise'])
            if sh is None:
                continue
            r2 = ((dd[ok] - sheet_disp(sh, xs[ok], ys[ok])) / dd[ok]).astype(np.float32)
            if len(r2) == 0:
                continue
            rs = float(np.sum(r2 > tR)) / len(r2)
            if s['sheetRaised'] is not None and s['sheetRaised'] <= rs:
                continue
            sr = np.sort(r2)
            s['sheetP98'] = float(sr[min(len(sr) - 1, int(len(sr) * 0.98))])
            s['sheetRaised'] = rs
    cap = 1.0 if (f['noise'] <= CONF_NOISE and not m.low) else UNCERTAIN

    def verdict(k, c, why):
        return dict(kind=k, conf=min(c, cap), reason=why, s=s)
    if s['p98'] < max(LEVEL_P98, 3 * f['noise']) and s['raised'] < 0.02 and s['obj'] < 0.003 and s['edge'] < 0.02:
        return verdict('flat', 0.9, 'level')
    tallArea = ownHigh >= 0.04 and s['obj'] >= 0.02
    tallPeak = s['peak'] >= 0.10 and s['obj'] >= 0.008
    if tallArea or tallPeak:
        if quad is not None:
            sr, sp = s['sheetRaised'], s['sheetP98']
            if sr is not None and sp is not None and sr < 0.01 and sp < float(tR):
                return verdict('flat', 0.65, 'bentSheet') if s['raised'] <= 0.85 else verdict('flat', 0.6, 'raisedSheet')
            if s['rim'] >= 0.8 and s['raised'] * (1 - s['rim']) < 0.01:
                return verdict('flat', 0.65, 'curledEdges')
            if s['elong'] >= 4 and s['peak'] < 0.10:
                return verdict('flat', 0.6, 'fold')
        elif s['obj'] >= 0.3 and slab_share(m, lab, largest, f['noise']) >= 0.9:
            return verdict('craft', 0.7, 'slab')
        strong = ownHigh >= 0.10 or s['peak'] >= 0.10
        return verdict('craft', 0.92 if strong else 0.8, 'tall')
    if s['edge'] >= 0.02:
        return unsure('edgeObject', s)
    if s['high'] < 0.01 and s['obj'] < 0.003 and s['raised'] < 0.25:
        return verdict('flat', 0.8 if quad is not None else 0.6, 'lowRelief')
    return verdict('craft', 0.6, 'someRelief')


def map_stats(m):
    v = m.d[valid(m.d)]
    if len(v) < 40:
        return None
    srt = np.sort(v)
    q = lambda f: float(srt[min(len(srt) - 1, int(len(srt) * f))])
    med = q(0.5)
    return dict(median=med, spread=(q(0.98) - q(0.02)) / med, near=q(0.98), far=q(0.02))


def classify(depth, paper_quad, trusted=True, focus=None):
    m = depth.downsampled(MAP_EDGE)
    base = dict(size=f"{m.w}x{m.h}")
    ms = map_stats(m)
    if ms is None:
        return unsure('holes', base)
    base['spread'] = ms['spread']; base['mapDist'] = 1 / ms['median']
    if ms['spread'] < MIN_SPREAD:
        return unsure('flatMap', base)
    quad = paper_quad if (paper_quad is not None and 0.05 <= quad_area(paper_quad) <= 0.97) else None
    r = evaluate(m, quad, base)
    if quad is not None:
        if r['kind'] is None and r['reason'] in FALLBACK_REASONS:
            c = evaluate(m, None, base)
            c['s']['fallback'] = f"quad {r['reason']} {r['s'].get('inl', 0):.2f}"
            if c['kind'] is not None:
                c['conf'] = min(c['conf'], UNCERTAIN)
            r = c
        elif r['kind'] == 'flat':
            c = evaluate(m, None, base)
            if c['kind'] == 'craft' and c['conf'] >= (0.75 if trusted else UNCERTAIN):
                r = dict(kind=None, conf=0.0, reason='outlineDisagrees', s=r['s'])
                r['s']['cross'] = f"{c['reason']} {c['conf']:.2f}"
    return r


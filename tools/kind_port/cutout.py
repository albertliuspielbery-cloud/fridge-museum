"""Port of FridgeMuseum/ProcessingKit/DepthCutout (raisedRegion, union, reliefAlpha) down to the low-resolution keep
mask — the painted, upsampled alpha is not ported (inside a kept piece it is 255, well outside it the input alpha).
Used by check.py for the DepthCutoutTests scenes. Keep in step with the Swift code."""
import numpy as np
from scipy import ndimage
from port import fit, relief, morph, components, valid, pdisp  # noqa: F401
from classify import linked_components, FAR_FACTOR, HORIZON

MAP_EDGE = 512
RAISED_FLOOR, RAISED_NF = 0.025, 5.0
BORDER = 0.12
REACH = 0.01
MIN_OVERLAP = 0.25
LINK_JUMP = 0.05
FAR_Q = 0.1
DEPTH_MARGIN = 0.08
MIN_SUBJECT = 16
MAX_GROWTH, MAX_COVERAGE = 3.0, 0.7


def fill_small_holes(m, w, h, max_area):
    M = np.asarray(m).reshape(h, w) != 0
    filled = ndimage.binary_fill_holes(M, structure=[[0, 1, 0], [1, 1, 1], [0, 1, 0]])
    holes = (filled & ~M).astype(np.uint8).reshape(-1)
    cc = components(holes, w, h)
    out = np.asarray(m, dtype=np.uint8).reshape(-1).copy()
    for i in np.nonzero(cc['labels'])[0]:
        if cc['area'][int(cc['labels'][i])] <= max_area:
            out[i] = 1
    return out


def raised_region(depth):
    m = depth.downsampled(MAP_EDGE)
    w, h, n = m.w, m.h, m.w * m.h
    mx, my = int(w * BORDER), int(h * BORDER)
    ii = np.arange(n)
    xs, ys = ii % w, ii // w
    ring = ii[(xs < mx) | (xs >= w - mx) | (ys < my) | (ys >= h - my)]
    ring_valid = int(np.sum(valid(m.d[ring])))
    support = list(ring) if ring_valid >= max(200, n // 12) else list(range(n))
    f = fit(m, support)
    if f is None or f['inliers'] < 0.4 or f['noise'] > 0.025:
        return None
    rel = relief(m, f['plane'])
    t = np.float32(max(RAISED_FLOOR, RAISED_NF * f['noise']))
    middle = pdisp(f['plane'], 0.5, 0.5)
    fx, fy = (xs + 0.5) / w, (ys + 0.5) / h
    p = pdisp(f['plane'], fx, fy)
    raised = np.isfinite(rel) & (rel > t)
    if middle > 0:
        raised &= ~((m.d.astype(float) < middle / FAR_FACTOR) | (p <= middle * HORIZON))
    mm = raised.astype(np.uint8)
    mm = morph(morph(mm, w, h, 1, False), w, h, 1, True)
    mm = fill_small_holes(mm, w, h, max(1, n // 100))
    cc = components(mm, w, h)
    min_area = max(4, n * 15 // 10000)
    anyk = False
    for i in np.nonzero(cc['labels'])[0]:
        if cc['area'][int(cc['labels'][i])] < min_area:
            mm[i] = 0
        else:
            anyk = True
    if not anyk:
        return None
    return dict(w=w, h=h, mask=mm, d=m.d, fit=f, t=float(t))


def far_limit(region, subject):
    v = region['d'][(np.asarray(subject) != 0) & valid(region['d'])]
    if len(v) < MIN_SUBJECT:
        return None
    s = np.sort(v)
    return np.float32(s[min(len(s) - 1, int(len(s) * FAR_Q))] * np.float32(1 - DEPTH_MARGIN))


def pieces(region, far):
    d = region['d']
    b = ((region['mask'] != 0) & valid(d) & (d >= far)).astype(np.uint8)
    return linked_components(b, d, region['w'], region['h'], LINK_JUMP)


def to_grid(alpha, W, H, w, h):
    A = np.asarray(alpha).reshape(H, W)
    sy = np.minimum(H - 1, ((np.arange(h) + 0.5) * H / h).astype(int))
    sx = np.minimum(W - 1, ((np.arange(w) + 0.5) * W / w).astype(int))
    return (A[sy][:, sx] > 128).astype(np.uint8).reshape(-1)


def union(alpha, W, H, region):
    """None, or (keep mask on the region grid, added count) — the Swift union before painting."""
    w, h, n = region['w'], region['h'], region['w'] * region['h']
    fg = to_grid(alpha, W, H, w, h)
    if fg.sum() == 0:
        return None
    far = far_limit(region, fg & region['mask'])
    if far is None:
        return None
    cc = pieces(region, far)
    if cc['count'] == 0:
        return None
    r = max(1, int(round(max(w, h) * REACH)))
    near = morph(fg, w, h, r, True)
    lab = cc['labels']
    on = np.bincount(lab[(lab != 0) & (near != 0)], minlength=cc['count'] + 1)
    joins = [on[k] > 0 and on[k] >= MIN_OVERLAP * cc['area'][k] for k in range(cc['count'] + 1)]
    kept = np.array([1 if lab[i] != 0 and joins[lab[i]] else 0 for i in range(n)], dtype=np.uint8)
    kept = fill_small_holes(kept, w, h, max(1, n // 100))
    added = int(np.sum((kept != 0) & (fg == 0)))
    if added == 0:
        return None
    fgc = int(fg.sum())
    if added > fgc * MAX_GROWTH or fgc + added > n * MAX_COVERAGE:
        return None
    return dict(keep=np.maximum(kept, fg), added=added)


def relief_keep(region):
    w, h, n = region['w'], region['h'], region['w'] * region['h']
    cc = pieces(region, np.float32(0))
    if cc['count'] == 0:
        return None
    big = 1
    for k in range(1, cc['count'] + 1):
        if cc['area'][k] > cc['area'][big]:
            big = k
    lab = cc['labels']
    far = far_limit(region, (lab == big).astype(np.uint8))
    far = 0.0 if far is None else float(far)
    sums = np.bincount(lab, weights=region['d'].astype(float), minlength=cc['count'] + 1)
    keep = np.zeros(n, dtype=np.uint8)
    for i in np.nonzero(lab)[0]:
        k = lab[i]
        if cc['area'][k] * 100 >= cc['area'][big] * 15 and sums[k] / cc['area'][k] >= far:
            keep[i] = 1
    return fill_small_holes(keep, w, h, max(1, n // 100))


def at(mask, w, h, fx, fy):
    return int(np.asarray(mask).reshape(-1)[int(fy * h) * w + int(fx * w)])

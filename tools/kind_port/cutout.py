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


# ---- 12/9 round 4: trim things standing behind the craft out of Vision's mask (DepthCutout.trimBackground) ----
MAIN_MIN_SHARE = 0.003      # of the grid
MAIN_MIN_OF_BIGGEST = 0.1   # of the biggest candidate
FAR_BEHIND = 0.2            # a central piece this much farther (disparity) than the main's far side is background
EDGE_BEHIND = 0.08          # a piece running off the photo this much farther than the main's FAR SIDE is background
RING_RAISED = 0.5           # the main's surroundings this raised: it sits on / in something raised → no trim
MIN_TRIM = 0.005            # of the mask: less than this removed → no change


def _touches(c, k, w, h):
    return c['x0'][k] == 0 or c['y0'][k] == 0 or c['x1'][k] == w - 1 or c['y1'][k] == h - 1


def trim_keep(alpha, W, H, region):
    """None, or the kept cells on the region grid (Swift: DepthCutout.trimBackground before painting)."""
    w, h, n = region['w'], region['h'], region['w'] * region['h']
    d = region['d']
    fg = to_grid(alpha, W, H, w, h)
    fgc = int(fg.sum())
    if fgc == 0:
        return None
    bin_ = ((region['mask'] != 0) & valid(d)).astype(np.uint8)
    cc = linked_components(bin_, d, w, h, LINK_JUMP)
    cnt = cc['count']
    if cnt == 0:
        return None
    plain = components(bin_, w, h)
    lab = cc['labels']
    area = cc['area']
    over = np.bincount(lab[(lab != 0) & (fg != 0)], minlength=cnt + 1)
    sums = np.bincount(lab, weights=d.astype(float), minlength=cnt + 1)
    plain_of = np.zeros(cnt + 1, dtype=np.int64)
    for i in np.nonzero(lab)[0]:
        plain_of[lab[i]] = plain['labels'][i]
    edge = [False] + [_touches(cc, k, w, h) for k in range(1, cnt + 1)]
    edge_linked = [False] + [edge[k] or _touches(plain, int(plain_of[k]), w, h) for k in range(1, cnt + 1)]
    mean = [0.0] + [sums[k] / area[k] for k in range(1, cnt + 1)]
    cand = [k for k in range(1, cnt + 1) if not edge[k] and area[k] >= MAIN_MIN_SHARE * n
            and over[k] >= MIN_OVERLAP * area[k]]
    if not cand:
        return None
    biggest = max(area[k] for k in cand)
    cand = [k for k in cand if area[k] >= MAIN_MIN_OF_BIGGEST * biggest]
    main = max(cand, key=lambda k: (mean[k], -k))     # the nearest
    main_cells = (lab == main).astype(np.uint8)
    far = far_limit(region, main_cells)
    if far is None:
        return None
    ring = (morph(main_cells, w, h, 2, True) != 0) & (main_cells == 0)
    if int(np.sum(ring & (bin_ != 0))) >= RING_RAISED * max(1, int(ring.sum())):
        return None
    far_side = float(far) / (1 - DEPTH_MARGIN)          # the main's far side (its 10th percentile)
    edge_behind = far_side * (1 - EDGE_BEHIND)
    far_behind = far_side * (1 - FAR_BEHIND)
    background = [False] * (cnt + 1)
    for k in range(1, cnt + 1):
        if k == main or over[k] == 0:
            continue
        if (edge_linked[k] and mean[k] < edge_behind) or mean[k] < far_behind:
            background[k] = True
    back = np.array([1 if lab[i] != 0 and background[lab[i]] else 0 for i in range(n)], dtype=np.uint8)
    ii = np.arange(n)
    middle = pdisp(region['fit']['plane'], 0.5, 0.5)
    if middle > 0:
        p = pdisp(region['fit']['plane'], (ii % w + 0.5) / w, (ii // w + 0.5) / h)
        farbg = valid(d) & ((d.astype(float) < middle / FAR_FACTOR) | (p <= middle * HORIZON))
        back = np.maximum(back, (farbg & (fg != 0)).astype(np.uint8))
    if int(np.sum((back != 0) & (fg != 0))) < max(4, MIN_TRIM * fgc):
        return None
    keep_raised = np.array([1 if lab[i] != 0 and not background[lab[i]] else 0 for i in range(n)], dtype=np.uint8)
    R = ((fg != 0) & (back == 0)).astype(np.uint8)
    near_back = morph(back, w, h, 1, True)
    rc = components(R, w, h)
    adj = np.zeros(rc['count'] + 1, dtype=bool)
    for i in np.nonzero((rc['labels'] != 0) & (near_back != 0))[0]:
        adj[rc['labels'][i]] = True
    # glued to what was removed: keep its raised (non-background) cells and what is thickly joined to them
    E = morph(R, w, h, 1, False) & R
    seeds = E & morph((keep_raised & R).astype(np.uint8), w, h, 1, True)
    T = np.zeros(n, dtype=np.uint8)
    st = list(np.nonzero(seeds)[0])
    for i in st:
        T[i] = 1
    while st:
        q = st.pop()
        x, y = q % w, q // w
        for j, ok in ((q - 1, x > 0), (q + 1, x < w - 1), (q - w, y > 0), (q + w, y < h - 1)):
            if ok and E[j] and not T[j]:
                T[j] = 1
                st.append(j)
    Tg = morph(T, w, h, 1, True) & R
    keep = np.zeros(n, dtype=np.uint8)
    for i in np.nonzero(R)[0]:
        if not adj[rc['labels'][i]] or keep_raised[i] or Tg[i]:
            keep[i] = 1
    return dict(keep=keep, fg=fg, back=back, main=main)

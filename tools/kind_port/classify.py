"""Line-by-line Python port of FridgeMuseum/ProcessingKit/KindClassifier (fix/kind-realdata), used to check the unit-test
expectations without a Swift compiler. Not shipped; keep in step with the Swift code when changing it.
Ported: classify (depth, incl. 12/9 round 3 liftedPaper) and the photo's cues (image_cues, needs_image_cues, combine). Not ported: the field-of-view
gate (needs PhotoInfo; run_real.py does it from the file's EXIF / XMP). The Apple maker-note "focus" field is diagnostics only since 12/9 (no gate to port).
1.6: classify(..., focal=) takes the lens (focal length / long side of the frame) for the outline's real size
(outline_size, TABLE_TOP_SPAN); None = ASSUMED_FOCAL, as KindClassifier.assumedFocal."""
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
# 12/9 card C (middle of the photo only): when the margin gives < 45 %, a clean plane fitted on its lower half
# (>= 45 % there, noise <= 1 %) that covers >= 35 % of the whole margin, shows in >= 15 % of the subject and has
# <= 20 % of the margin behind it is the table — its verdicts only ask
LOWER_FROM = 0.5
WEAK_INL = 0.35
WEAK_ON_SUBJECT = 0.15
WEAK_MAX_BEHIND = 0.2
# 12/9 card B: high neighbours are one object only within this relative disparity step
LINK_JUMP = 0.08
# ...but a piece split off that way from something running off the photo's edge is its own object only when it is big
SPLIT_MIN_SHARE = 0.02
# untrusted (detector) outline: a tall thing running in from the photo edge asks
EDGE_TALL_SHARE = 0.10
EDGE_TALL_PEAK = 0.35
# 12/9 round 3 (a contact book in a sleeve, two layered collages, all on a sheet Vision found): low things on a Vision
# sheet are paper unless something clearly stands above the sheet's own smooth surface (KindClassifier.paperPeak ...);
# review fix: the TALLEST object (not the largest one's peak) and the sheet residual's p99.5 count too
PAPER_PEAK = 0.12
PAPER_HIGH = 0.06
PAPER_RESIDUAL = 0.03
PAPER_RAISED = 0.15
CURL_RIM = 0.5
CURL_P90 = 0.05
# 12/9 round 4 (a stuffed heart under a detector outline): an untrusted outline whose whole inside floats above the
# ring's table (p50 >= 10 % of the distance, >= 80 % raised) is the top of an object, not a sheet
OBJTOP_P50 = 0.10
OBJTOP_RAISED = 0.8
# review: the route needs a real height — p50 x the table's distance under the subject >= 3.5 cm (the heart ~4.5 cm);
# without a metric distance the relative 10 % stands but only asks (UNCERTAIN)
OBJTOP_HEIGHT = 0.035
# 12/10 round 5: an outline floating 2–3.5 cm (a 3 cm power bank's top) only asks, judged on the middle of the photo;
# a rejected outline's middle-of-photo verdict may switch when that analysis is clean (STRONG_*)
FLOAT_MIN = 0.02
STRONG_INL = 0.7
STRONG_OBJ = 0.05
STRONG_HEIGHT = 0.035
# a floating outline (>= 3.5 cm) the middle of the photo can't judge (its object is joined to something off the photo)
# but whose surface is clearly not a sheet (the smooth-surface residual's p99.5 >= 3 %: a bowl's soup and walls) asks
CURVED_TOP = 0.03
# …over a large part of it (review of 814b49b: a thumb on a held sheet moves p99.5 too, but covers ~1–2 % of it)
CURVED_AREA = 0.08
# 12/10 round 6 (cards from the a6c4519 build):
# - the tallest object on a sheet only counts when it is ON the sheet: >= TALLEST_INSIDE of its high pixels inside the
#   outline and >= TALLEST_MIN of the outline (not a sliver of something beside it, not a glare speck on a sleeve)
TALLEST_INSIDE = 0.5
TALLEST_MIN = 0.001
# - without an outline, a big object kept apart from an edge object only by a depth step may switch when it is clearly
#   tall (a tumbler between a cup and a jar that run off the photo)
SPLIT_SURE_OBJ = 0.10
SPLIT_SURE_HEIGHT = 0.05
# - a floating untrusted outline that is furniture-sized (>= 15 cm, and >= 40 % of the photo or running off its edge)
#   is a table top, not an object's top: what lies on it is judged, on the table top's own plane
TABLE_TOP_HEIGHT = 0.15
TABLE_TOP_AREA = 0.4
TABLE_TOP_EDGE = 0.5
# 1.6 (fix/v16-kind): "furniture-sized" is the outline's REAL size when it can be worked out — its corners on the plane
# of its own readings, through the lens's field of view (focal length / long side of the frame: the photo's EXIF, else
# the depth camera's calibration, else ASSUMED_FOCAL = the 1x camera, 24 mm equivalent): a table top when its longer
# side is >= TABLE_TOP_SPAN (a coffee table ~70 cm, a 55–63 cm children's table; a big cardboard-box craft ~30 cm). An outline that runs off the
# photo (edge >= TABLE_TOP_EDGE) shows only part of itself: still a table top, as before. No real size (the plane isn't
# metric at its corners): the old area rule (>= TABLE_TOP_AREA of the photo).
# 40 cm, not 50 (re-review): depth measuring 20 % short reads a 55 x 40 cm children's table (>= 40 % of the photo) as
# ~42 cm and at 50 its drawing switched to craft; a 30 x 40 cm box read >= 10 % long now misses (no verdict, as in 1.5)
TABLE_TOP_SPAN = 0.40
# review of 1.6: an outline under TABLE_TOP_AREA that doesn't run off the photo is a table top only from this real
# longer side (55–60 cm box crafts measure ~53–58 cm and were crafts in 1.5; a whole 70 x 45 cm coffee table ~68 cm);
# the middle-of-photo cross-check stays on every table top (coordinator's call)
# (0.65 in 1.6.0; fix/kind-tables: a 60 x 45 cm box read 20 % long is 70-72 cm. Between the two only what is seen to be
# open underneath is a table: TABLE_TOP_OPEN_SPAN, OPEN_SIDES)
TABLE_TOP_BIG_SPAN = 0.75
TABLE_TOP_OPEN_SPAN = 0.65
OPEN_SIDES = 0.5
# fix/kind-tables: a whole children's table (55-63 cm) in the photo, from standing height, was a 45 cm tall object: its
# drawing switched to craft -- whatever the outline was (the table top, the drawing, none). A table is told from a
# cardboard-box craft of its size (20-25 cm tall) by how high its top is: `level_surface` = the level surface under the
# outline (or the top of the big thing in the middle of the photo), from TALL_TABLE_SPAN and TALL_TABLE_HEIGHT --
# straight up from the floor, not along the ray (a 25 cm box seen at 45 degrees is 36 cm along the ray). A 42 cm table
# read 20 % short is 33.6 cm, a 25 cm box read 20 % long 30 cm; 55 cm read 20 % short is 44 cm, less its blurred edges
TALL_TABLE_HEIGHT = 0.32
TALL_TABLE_SPAN = 0.38
# ...and at least this long for its height (a ratio: depth's scale doesn't matter), unless it is seen to be open underneath:
# tables are 0.79 (a 60x40 cm desk 76 cm high) and up, children's tables 1.06; the flat top of a cardboard castle on a
# children's table (it hides the table when seen from above) 0.49-0.63, a 40x30x60 cm cardboard robot 0.67
TALL_TABLE_SHAPE = 2 / 3
# ...parallel to the floor (within 20 degrees), filling this much of its rectangle (not a thin band of something curved)
SURFACE_LEVEL = math.cos(math.radians(20))
SURFACE_FILL = 0.4
# ...(under something big standing on it: most of it is hidden)
HIDDEN_FILL = 0.2
# ...the outline is that table's top when they overlap this much (intersection / union), else a sheet lying on it
OUTLINE_IS_TABLE = 0.6
# a table is open underneath, a big box (also >= 32 cm tall) is not: where at least this share of the readings below
# the near side of such a top (`solidShare`) is a side going down, not the floor, the photo is asked about (tables
# 0.02-0.31, with storage bins or a chair in front up to 0.84; boxes 0.98-1)
SOLID_SIDES = 0.85
# ...and a lower top (20-32 cm) of a box craft's size that is seen to be open underneath (<= OPEN_SIDES) is a low folding
# table -- or a box craft open to the front: asked about too, not switched
LOW_TABLE_HEIGHT = 0.20
# ...and so is a big thing right beside such a top (its readings at least this share of the top's, all of it in the photo):
# a big craft that hides the corner it stands on, or a child next to the table
BESIDE_TABLE = 0.5
ASSUMED_FOCAL = 24 * 1.25 / 43.27
# port only (check.py's "as in 1.5" / "as in 1.6.0" runs): 1.5: no real size (the area rule), 1.5's action(); 1.6.0: no
# level surface
V15_TABLE_RULE = False
V16_TABLE_RULE = False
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


def linked_components(b, d, w, h, jump):
    """KindClassifier.linkedComponents: 4-connected, neighbours linked only when |d1 - d2| <= jump * max(d1, d2);
    labels in raster order of each component's first pixel (same as ImageOps.components / scipy when jump = inf)."""
    n = w * h
    B = np.asarray(b).reshape(-1) != 0
    D = np.asarray(d, dtype=np.float32).reshape(-1)
    lab = np.zeros(n, dtype=np.int64)
    x0 = [0]; y0 = [0]; x1 = [0]; y1 = [0]; area = [0]
    cnt = 0
    J = np.float32(jump) if math.isfinite(jump) else None
    for i in range(n):
        if not B[i] or lab[i] != 0:
            continue
        cnt += 1
        lab[i] = cnt
        st = [i]
        a = 0; mnx, mny, mxx, mxy = w, h, 0, 0
        while st:
            p = st.pop()
            a += 1
            x, y = p % w, p // w
            mnx = min(mnx, x); mxx = max(mxx, x); mny = min(mny, y); mxy = max(mxy, y)
            for q, okq in ((p - 1, x > 0), (p + 1, x < w - 1), (p - w, y > 0), (p + w, y < h - 1)):
                if not okq or not B[q] or lab[q] != 0:
                    continue
                if J is not None and not (abs(D[p] - D[q]) <= J * max(D[p], D[q])):
                    continue
                lab[q] = cnt
                st.append(q)
        area.append(a); x0.append(mnx); y0.append(mny); x1.append(mxx); y1.append(mxy)
    return dict(labels=lab, count=cnt, x0=x0, y0=y0, x1=x1, y1=y1, area=area)


def plane_share(m, f, pts):
    """Share of the valid readings at `pts` within max(3 noise, TOL) of the fit's plane (its inlier band)."""
    if not pts:
        return 0.0
    r = relief(m, f['plane'])[np.array(pts, dtype=np.int64)]
    r = r[np.isfinite(r)]
    band = np.float32(max(3 * f['noise'], TOL))
    return float(np.sum(np.abs(r) < band)) / len(r) if len(r) else 0.0


def subject_mask(w, h, quad):
    ii = np.arange(w * h)
    fx = ((ii % w) + 0.5) / w
    fy = ((ii // w) + 0.5) / h
    if quad is not None:
        return quad_contains(quad, fx, fy).astype(np.uint8)
    return ((fx >= CENTER_MARGIN) & (fx <= 1 - CENTER_MARGIN) & (fy >= CENTER_MARGIN) & (fy <= 1 - CENTER_MARGIN)).astype(np.uint8)


def outline_size(m, quad, subject, focal):
    """KindClassifier.outlineSize: the outline's real size in metres (longer side, shorter side) — its corners on the
    plane fitted to the readings inside it, through a pinhole camera whose focal length over the frame's long side is
    `focal` (principal point in the middle). Opposite sides are averaged. None when the plane can't be fitted or isn't
    metric (5 cm … 10 m) at a corner."""
    f = fit(m, list(np.nonzero(subject)[0]))
    if f is None or not focal or focal <= 0:
        return None
    w, h = m.w, m.h
    L = float(max(w, h))
    pts = []
    for (x, y) in quad:
        d = pdisp(f['plane'], x, y)
        if not d > 0:
            return None
        z = 1 / d
        if not (0.05 <= z <= 10):
            return None
        pts.append(((x - 0.5) * (w / L) / focal * z, (y - 0.5) * (h / L) / focal * z, z))

    def side(i):
        a, b = pts[i], pts[(i + 1) % 4]
        dx, dy, dz = a[0] - b[0], a[1] - b[1], a[2] - b[2]
        return math.sqrt(dx * dx + dy * dy + dz * dz)
    sides = [side(i) for i in range(4)]
    a, b = (sides[0] + sides[2]) / 2, (sides[1] + sides[3]) / 2
    return max(a, b), min(a, b)


def plane_normal(p, w, h, focal):
    """KindClassifier.planeNormal: a disparity plane as n.P = 1 in camera space (metres); 1 / |n| is the camera's
    distance from it (its height above a floor)."""
    L = float(max(w, h))
    return p[0] * focal / (w / L), p[1] * focal / (h / L), p[2]


def level_surface(m, seeds, floor, focal, fill=None):
    """KindClassifier.levelSurface: the flat surface most of the readings at `seeds` lie on, grown over every reading on
    it that is connected to them (a drawing on a table: the whole table top). `long` and `short`: the rectangle with the
    same second moments, in metres; `height`: how high it lies above `floor`, straight up (the median); `on`: its
    readings; `over`: 1 where a reading lies on it or in the space straight above the smallest rectangle around it (what
    stands on a table, also where it hides a corner of it). None: no plane, not metric, not parallel to `floor`, or not
    a solid surface."""
    w, h = m.w, m.h
    seeds = [int(i) for i in seeds]
    f = fit(m, seeds)
    if f is None or not focal or focal <= 0:
        return None
    n0, n = plane_normal(floor, w, h, focal), plane_normal(f['plane'], w, h, focal)
    l0, l1 = math.sqrt(sum(a * a for a in n0)), math.sqrt(sum(a * a for a in n))
    if not (l0 > 0 and l1 > 0) or sum(a * b for a, b in zip(n0, n)) < SURFACE_LEVEL * l0 * l1:
        return None
    rel = relief(m, f['plane'])
    band = np.float32(max(3 * f['noise'], TOL))
    flat = np.isfinite(rel) & (np.abs(rel) < band)
    seen = np.zeros(w * h, dtype=bool)
    st = []
    for i in seeds:
        if flat[i] and not seen[i]:
            seen[i] = True
            st.append(i)
    while st:
        p = st.pop()
        x, y = p % w, p // w
        for q, ok in ((p - 1, x > 0), (p + 1, x < w - 1), (p - w, y > 0), (p + w, y < h - 1)):
            if ok and flat[q] and not seen[q]:
                seen[q] = True
                st.append(q)
    idx = np.nonzero(seen)[0]
    if len(idx) < MINPTS:
        return None
    L = float(max(w, h))
    ax, ay = w / L, h / L
    ii = np.arange(w * h)
    xs, ys = ((ii % w) + 0.5) / w, ((ii // w) + 0.5) / h
    rx, ry = (xs - 0.5) * ax / focal, (ys - 0.5) * ay / focal           # each pixel's ray: X/Z, Y/Z
    d = pdisp(f['plane'], xs, ys)
    if not (np.all(d[idx] > 0) and np.all(1 / d[idx] >= 0.05) and np.all(1 / d[idx] <= 10)):
        return None
    z = 1 / d[idx]
    # two axes in the plane; a reading's share of the surface's real area goes with z^3
    u0 = [a / l1 for a in n]
    e1 = [1 - u0[0] * u0[0], -u0[0] * u0[1], -u0[0] * u0[2]]
    k = math.sqrt(sum(a * a for a in e1))
    if not k > 0:
        return None
    e1 = [a / k for a in e1]
    e2 = [u0[1] * e1[2] - u0[2] * e1[1], u0[2] * e1[0] - u0[0] * e1[2], u0[0] * e1[1] - u0[1] * e1[0]]
    u = z * (rx[idx] * e1[0] + ry[idx] * e1[1] + e1[2])
    v = z * (rx[idx] * e2[0] + ry[idx] * e2[1] + e2[2])
    wt = z * z * z
    W = float(wt.sum())
    mu, mv = float((wt * u).sum()) / W, float((wt * v).sum()) / W
    uu, vv = float((wt * (u - mu) ** 2).sum()) / W, float((wt * (v - mv) ** 2).sum()) / W
    uv = float((wt * (u - mu) * (v - mv)).sum()) / W
    disc = math.sqrt(max(0.0, (uu - vv) * (uu - vv) / 4 + uv * uv))
    long_ = math.sqrt(12 * ((uu + vv) / 2 + disc))
    short = math.sqrt(12 * max(0.0, (uu + vv) / 2 - disc))
    area = W * l1 * (ax / w / focal) * (ay / h / focal)
    if not (long_ > 0 and short > 0) or area < (SURFACE_FILL if fill is None else fill) * long_ * short:
        return None
    up = np.sort(1 - pdisp(floor, xs[idx], ys[idx]) * z)
    # the space straight above the smallest rectangle around it (turned in steps of 2 degrees), thin strips left out (a
    # chair's back beside the table is on its plane where it passes the table's height): moving along the normal changes
    # neither coordinate
    strip = max(1, int(math.floor(float(band) * focal * L / 2 + 0.5)))      # (about half of what such a strip is wide)
    core = morph(morph(seen.astype(np.uint8), w, h, strip, False), w, h, strip, True)[idx] != 0
    if not np.any(core):
        return None
    best = None
    for k in range(45):
        c, s_ = math.cos(k * math.pi / 90), math.sin(k * math.pi / 90)
        a, b = u[core] * c + v[core] * s_, v[core] * c - u[core] * s_
        box = (float(a.min()), float(a.max()), float(b.min()), float(b.max()), c, s_)
        size = (box[1] - box[0]) * (box[3] - box[2])
        if best is None or size < best[0]:
            best = (size, box)
    a0, a1, b0, b1, c, s_ = best[1]
    ok = np.isfinite(rel) & (rel > -band)
    zz = np.where(ok, 1 / np.where(ok, m.d.astype(float), 1.0), 0.0)
    pu, pv = zz * (rx * e1[0] + ry * e1[1] + e1[2]), zz * (rx * e2[0] + ry * e2[1] + e2[2])
    a, b = pu * c + pv * s_, pv * c - pu * s_
    over = ok & (a >= a0) & (a <= a1) & (b >= b0) & (b <= b1)
    height = float(up[len(up) // 2]) / l0
    return dict(long=long_, short=short, height=height, on=idx, over=(over | seen).astype(np.uint8),
                solid=solid_share(m, seen, z, rx[idx], ry[idx], floor, n0, l0, height, ax / focal, ay / focal))


def solid_share(m, seen, z, rx, ry, floor, n0, l0, height, sx, sy):
    """KindClassifier.solidShare: what is straight below a level surface (its readings `seen`, at z along their rays),
    where its near side lets us look: points 50 % and 70 % of the way down to the floor, in the photo beside it (two
    cells clear of its edge). The share of their readings that stand above the floor (a box's side) -- under a table the
    floor shows, but for its legs. None when too few can be seen (from straight above)."""
    w, h = m.w, m.h
    near = morph(seen.astype(np.uint8), w, h, 2, True)
    total = solid = 0
    for f in (0.5, 0.7):
        drop = f * height / l0
        X, Y, Z = rx * z + drop * n0[0], ry * z + drop * n0[1], z + drop * n0[2]
        ok = Z > 0
        px = np.floor((0.5 + X[ok] / Z[ok] / sx) * w).astype(int)
        py = np.floor((0.5 + Y[ok] / Z[ok] / sy) * h).astype(int)
        ok = (px >= 0) & (px < w) & (py >= 0) & (py < h)
        j = py[ok] * w + px[ok]
        j = j[(near[j] == 0) & valid(m.d[j])]
        up = (1 - pdisp(floor, (j % w + 0.5) / w, (j // w + 0.5) / h) / m.d[j].astype(float)) / l0
        total += len(j)
        solid += int(np.sum(up >= 0.5 * (1 - f) * height))
    return solid / total if total >= 40 else None


def table_shaped(t):
    """LevelSurface.isTableShaped: table-high, and as long as a table of that height is."""
    return t['height'] >= TALL_TABLE_HEIGHT and t['long'] >= max(TALL_TABLE_SPAN, TALL_TABLE_SHAPE * t['height'])


def is_table(t):
    """KindClassifier.isTable: a level surface that is furniture -- shaped like a table (`table_shaped`); any other one (from
    TABLE_TOP_HEIGHT) from TABLE_TOP_BIG_SPAN, or, when it is seen to be open underneath, from TABLE_TOP_OPEN_SPAN or (from
    LOW_TABLE_HEIGHT) from TALL_TABLE_SPAN."""
    if t is None or t['height'] < TABLE_TOP_HEIGHT:
        return False
    if table_shaped(t) or t['long'] >= TABLE_TOP_BIG_SPAN:
        return True
    return t['solid'] is not None and t['solid'] <= OPEN_SIDES and (
        t['long'] >= TABLE_TOP_OPEN_SPAN or (t['height'] >= LOW_TABLE_HEIGHT and t['long'] >= TALL_TABLE_SPAN))


def evaluate(m, quad, base, trusted=True, on_top=False, focal=None, found=None, table=None):
    """KindClassifier.evaluate. `found` (a list): gets the table the outline floats with, or that stands in the middle
    of the photo, when there is one (`is_table`); the verdict itself doesn't know about it. `table` (a level_surface):
    the outline lies on it, or (no outline) what stands on it is the subject; its readings are the plane, and only things
    mostly above it count."""
    w, h, n = m.w, m.h, m.w * m.h
    s = dict(base)
    subject = subject_mask(w, h, quad) if quad is not None or table is None else table['over'].copy()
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
    pts = ring if use_ring else allpts
    if on_top:
        # 12/10 round 6: the outline is a table top — its own readings are the plane
        pts = [i for i in np.nonzero(subject != 0)[0] if not (valid(m.d[i]) and m.d[i] < far_cut)]
        s['planeSource'] = 'top'
    if table is not None:
        pts = [int(i) for i in table['on']]
        s['planeSource'] = 'top'
    f = fit(m, pts)
    if f is None:
        return unsure('noPlane', s)
    inl = f['inliers']
    weak = False
    if quad is None and table is None and inl < MIN_INL:
        # 12/9 card C: a tall object in the middle leaves the table only part of the margin, with the room behind it
        # in the rest: fit the table on the lower half of the margin (the near table in an upright photo).
        lower = [i for i in pts if ((i // w) + 0.5) / h >= LOWER_FROM]
        lf = fit(m, lower)
        if lf is not None and lf['inliers'] >= MIN_INL and lf['noise'] <= CONF_NOISE:
            share = plane_share(m, lf, pts)
            if share >= WEAK_INL:
                f, inl, weak = lf, share, True
                s['planeSource'] = 'lower'
    s['inl'] = inl; s['noise'] = f['noise']; s['dist'] = f['dist']; s['plane'] = f['plane']
    rel = relief(m, f['plane'])
    band = np.float32(max(3 * f['noise'], TOL))
    rp = rel[np.array(pts, dtype=np.int64)] if pts else np.zeros(0, dtype=np.float32)
    rp = rp[np.isfinite(rp)]
    s['behind'] = float(np.sum(rp < -band)) / len(rp) if len(rp) else 0.0
    # background: farther than FAR_FACTOR x the table under the subject, or past the plane's horizon
    ii = np.arange(n)
    xs_ = ((ii % w) + 0.5) / w; ys_ = ((ii // w) + 0.5) / h
    dpl = pdisp(f['plane'], xs_, ys_)
    sub0 = subject != 0
    # the table under the subject: the upper median of the plane's disparity there (Swift: under[under.count / 2])
    srt_under = np.sort(dpl[sub0])
    dtab = float(srt_under[len(srt_under) // 2]) if len(srt_under) else 0.0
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
    s['onPlane'] = float(np.sum(fin & (np.abs(np.where(fin, rv, 0)) < band))) / validc if validc else 0.0
    if not (s['valid'] >= MIN_VALID and len(hs) >= 40):
        return unsure('holes', s)
    if weak and (s['onPlane'] < WEAK_ON_SUBJECT or s['behind'] > WEAK_MAX_BEHIND):
        return unsure('noPlane', s)
    if inl < (WEAK_INL if weak else MIN_INL):
        return unsure('noPlane', s)
    if f['noise'] > MAX_NOISE:
        return unsure('noisy', s)
    s['accepted'] = True
    s['weak'] = weak
    tR = np.float32(max(RAISED_FLOOR, RAISED_NF * f['noise']))
    tH = np.float32(max(HIGH_FLOOR, HIGH_NF * f['noise']))
    finite = np.isfinite(rel)
    highAll = (finite & (rel > tH)).astype(np.uint8)
    plain = components(highAll, w, h)
    cc = linked_components(highAll, m.d, w, h, LINK_JUMP)
    cnt = cc['count']
    lab = cc['labels']

    def touches(c, k):
        return c['x0'][k] == 0 or c['y0'][k] == 0 or c['x1'][k] == w - 1 or c['y1'][k] == h - 1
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
    plainOf = [0] * (cnt + 1)
    for i in np.nonzero(highAll != 0)[0]:
        L = int(lab[i])
        plainOf[L] = int(plain['labels'][i])
        if sel[i]:
            inS[L] += 1
    atEdge = [False] * (cnt + 1)
    split = [False] * (cnt + 1)
    onTable = None if table is None else np.bincount(lab[(highAll != 0) & (table['over'] != 0)], minlength=cnt + 1)
    s['besideTable'] = 0.0
    for k in range(1, cnt + 1):
        joined = not touches(cc, k) and touches(plain, plainOf[k])
        atEdge[k] = touches(cc, k) or (joined and inS[k] < SPLIT_MIN_SHARE * total)
        if onTable is not None and onTable[k] < TALLEST_INSIDE * cc['area'][k]:
            atEdge[k] = True                             # stands beside the table (a chair's back, a child)
            if not touches(cc, k):
                s['besideTable'] = max(s['besideTable'], cc['area'][k] / len(table['on']))
        split[k] = joined and not atEdge[k]
    peak = [0.0] * (cnt + 1)
    hc = ec = 0
    s['edgePeak'] = 0.0
    for i in np.nonzero(sel & (highAll != 0))[0]:
        L = int(lab[i])
        hc += 1
        if atEdge[L]:
            ec += 1
            s['edgePeak'] = max(s['edgePeak'], float(rel[i]))
        peak[L] = max(peak[L], float(rel[i]))
    s['high'] = hc / total
    s['edge'] = ec / total
    largest = 0
    for k in range(1, cnt + 1):
        if not atEdge[k] and inS[k] > (0 if largest == 0 else inS[largest]):
            largest = k
    s['obj'] = s['peak'] = s['elong'] = 0.0
    # the tallest object inside the subject that doesn't run off the photo (not just the largest one's peak); round 6:
    # only one that lies on it (most of it inside, not a speck)
    s['tallest'] = max([peak[k] for k in range(1, cnt + 1) if not atEdge[k] and inS[k] >= TALLEST_INSIDE * cc['area'][k]
                        and inS[k] >= TALLEST_MIN * total] + [0.0])
    s['split'] = largest > 0 and split[largest]
    if largest > 0:
        s['obj'] = inS[largest] / total
        s['peak'] = peak[largest]
        s['elong'] = elongation(largest, lab, w, h)
    zt = 1 / dtab if dtab > 0 else None
    s['peakHeight'] = s['peak'] * zt if (zt is not None and 0.05 <= zt <= 10) else None
    ownHigh = s['high'] - s['edge']
    s['rim'] = 0.0
    if raisedCount > 0:
        band = max(1, int(round(math.sqrt(sc) * 0.12)))
        interior = morph(subject, w, h, band, False)
        rim = int(np.sum(sel & (interior == 0) & finite & (rel > tR)))
        s['rim'] = rim / raisedCount
    s['sheetRaised'] = None; s['sheetP98'] = None; s['sheetP995'] = None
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
            s['sheetP995'] = float(sr[min(len(sr) - 1, int(len(sr) * 0.995))])
            s['sheetRaised'] = rs
    big_split = s['split'] and s['obj'] >= SPLIT_SURE_OBJ and (s['peakHeight'] or 0) >= SPLIT_SURE_HEIGHT
    s['splitSure'] = big_split
    cap = 1.0 if (f['noise'] <= CONF_NOISE and not m.low and not weak
                  and not (quad is None and s['split'] and not big_split)) else UNCERTAIN

    def verdict(k, c, why):
        return dict(kind=k, conf=min(c, cap), reason=why, s=s)
    # liftedPaper: on a sheet Vision found, low relief its smooth surface explains (booklet, sleeve edge, collage layers)
    paper = False
    sp = s['sheetP98']
    if quad is not None and trusted and sp is not None and s['tallest'] < PAPER_PEAK and s['high'] <= PAPER_HIGH \
            and s['obj'] <= PAPER_HIGH and s['raised'] >= PAPER_RAISED and s['sheetP995'] < float(tH):
        paper = sp < PAPER_RESIDUAL or (s['rim'] >= CURL_RIM and s['p90'] < CURL_P90 and sp < float(tH))
    if s['p98'] < max(LEVEL_P98, 3 * f['noise']) and s['raised'] < 0.02 and s['obj'] < 0.003 and s['edge'] < 0.02:
        return verdict('flat', 0.9, 'level')
    tallArea = ownHigh >= 0.04 and s['obj'] >= 0.02
    tallPeak = s['peak'] >= 0.10 and s['obj'] >= 0.008
    s['objectTop'] = False
    objtop_unsure = False
    if found is not None:
        # fix/kind-tables: a table with the outline on it (the whole outline floats: the ring is the floor), or the big
        # thing standing in the region
        z = 1 / dtab if dtab > 0 else None
        floats = s['p50'] * z if quad is not None and z is not None and 0.05 <= z <= 10 else 0.0
        t = None
        if floats >= TABLE_TOP_HEIGHT:
            t = find_table(m, np.nonzero(subject)[0], f['plane'], focal)
        elif tallArea or tallPeak:
            t = find_table(m, np.nonzero(lab == largest)[0], f['plane'], focal)
        if t is not None:
            t['floats'] = floats
            both = int(np.sum((t['over'] != 0) & (subject != 0)))
            t['outline'] = both / max(1, int(t['over'].sum()) + int(subject.sum()) - both)
            found.append(t)
    if quad is not None and not trusted and s['raised'] >= OBJTOP_RAISED:
        z = 1 / dtab if dtab > 0 else None
        if z is not None and 0.05 <= z <= 10:
            s['objectTopHeight'] = s['p50'] * z
            s['objectTop'] = s['p50'] * z >= OBJTOP_HEIGHT
        elif s['p50'] >= OBJTOP_P50:
            s['objectTop'] = True
            objtop_unsure = True
        h = s.get('objectTopHeight')
        if h is not None and h >= TABLE_TOP_HEIGHT and table is None:
            # 12/10 round 6: furniture-sized — a table top (the floor is the ring), not an object's top. 1.6: by its
            # real size (TABLE_TOP_SPAN) when known; running off the photo still counts; else the old area rule
            size = None if V15_TABLE_RULE else outline_size(m, quad, subject, focal)
            if size is not None:
                s['outlineLong'], s['outlineShort'] = size
            s['tableTopBySize'] = False
            if s['edge'] >= TABLE_TOP_EDGE:
                furniture = True
            elif size is not None:
                if size[0] < TABLE_TOP_SPAN:
                    furniture = False
                elif quad_area(quad) >= TABLE_TOP_AREA:
                    furniture = True
                else:
                    furniture = size[0] >= TABLE_TOP_BIG_SPAN
                    s['tableTopBySize'] = furniture
            else:
                furniture = quad_area(quad) >= TABLE_TOP_AREA
            if furniture:
                s['objectTop'] = False
                s['tableTopHeight'] = h
                return unsure('tableTop', s)
    if tallArea or tallPeak:
        if quad is not None and s['objectTop']:
            # the outline is the top of an object (round 4): judged as that object, no sheet checks
            c = 0.92 if (ownHigh >= 0.10 or s['peak'] >= 0.10) else 0.8
            return verdict('craft', min(c, UNCERTAIN) if objtop_unsure else c, 'tall')
        if quad is not None:
            sr, sp = s['sheetRaised'], s['sheetP98']
            if sr is not None and sp is not None and sr < 0.01 and sp < float(tR):
                return verdict('flat', 0.65, 'bentSheet') if s['raised'] <= 0.85 else verdict('flat', 0.6, 'raisedSheet')
            if s['rim'] >= 0.8 and s['raised'] * (1 - s['rim']) < 0.01:
                return verdict('flat', 0.65, 'curledEdges')
            if s['elong'] >= 4 and s['peak'] < 0.10:
                return verdict('flat', 0.6, 'fold')
            if paper:
                return verdict('flat', 0.65, 'liftedPaper')
        elif s['obj'] >= 0.3 and not (table is not None and (s['peakHeight'] or 0) >= SPLIT_SURE_HEIGHT) \
                and slab_share(m, lab, largest, f['noise']) >= 0.9:
            return verdict('craft', 0.7, 'slab')
        strong = ownHigh >= 0.10 or s['peak'] >= 0.10
        return verdict('craft', 0.92 if strong else 0.8, 'tall')
    if s['edge'] >= 0.02:
        if quad is not None and not trusted and s['edge'] >= EDGE_TALL_SHARE and s['edgePeak'] >= EDGE_TALL_PEAK:
            return verdict('craft', 0.6, 'tallAtEdge')
        return unsure('edgeObject', s)
    if s['high'] < 0.01 and s['obj'] < 0.003 and s['raised'] < 0.25:
        return verdict('flat', 0.8 if quad is not None else 0.6, 'lowRelief')
    if paper:
        return verdict('flat', 0.65, 'liftedPaper')
    return verdict('craft', 0.6, 'someRelief')


def tables_known():
    return not V15_TABLE_RULE and not V16_TABLE_RULE


def on_table(r, old, t, in_middle=False):
    """KindClassifier.onTable: a verdict judged on the table `t`, carrying the table's numbers. Never surer of a craft
    than the verdict that didn't know the table (`old`): the table only ever takes confidence away."""
    if r['kind'] == 'craft':
        r['conf'] = min(r['conf'], old['conf'])
    r['s']['tableLong'], r['s']['tableShort'], r['s']['tableHeight'] = t['long'], t['short'], t['height']
    r['s']['tableSolid'] = t['solid']
    r['s']['tableInMiddle'] = in_middle
    return r


def find_table(m, seeds, floor, focal):
    """KindClassifier.findTable: the table most of the readings at `seeds` lie on (`is_table`), if any. When what was
    found is itself the flat top of something standing on a larger table (a 40 cm cardboard castle on a children's
    table), that table: the height most of the other readings have (in 2 cm steps, table-high and clearly lower)."""
    t = level_surface(m, seeds, floor, focal)
    if not is_table(t):
        return None
    w, h = m.w, m.h
    on = np.zeros(w * h, dtype=bool)
    on[t['on']] = True
    rest = np.array([i for i in seeds if not on[i] and valid(m.d[i])], dtype=np.int64)
    n0 = plane_normal(floor, w, h, focal)
    up = (1 - pdisp(floor, (rest % w + 0.5) / w, (rest // w + 0.5) / h) / m.d[rest].astype(float)) / math.sqrt(sum(a * a for a in n0))
    step = np.floor(up / 0.02).astype(int)
    table_high = (up >= TALL_TABLE_HEIGHT) & (up <= t['height'] - OBJTOP_HEIGHT)
    if not np.any(table_high):
        return t
    most = int(np.argmax(np.bincount(step[table_high])))
    lower = level_surface(m, rest[(step >= most - 1) & (step <= most + 1)], floor, focal, HIDDEN_FILL)
    if lower is not None and lower['height'] >= TALL_TABLE_HEIGHT and is_table(lower) \
            and lower['height'] <= t['height'] - OBJTOP_HEIGHT and np.sum(lower['over'][t['on']] != 0) >= TALLEST_INSIDE * len(t['on']):
        return lower
    return t


def box_or_table(r, t):
    """KindClassifier.boxOrTable: nothing stands on that top, and it may be a craft all the same -- its sides are solid
    down to the floor (a big box; or a chest with a drawing on it), it is open underneath but not shaped like a table (a
    low folding table or a high stool; or a box open to the front), or something big stands right beside it (or on its
    hidden corner): ask."""
    solid = t['solid'] is not None and t['solid'] >= SOLID_SIDES
    odd = not table_shaped(t) and t['long'] < TABLE_TOP_OPEN_SPAN
    beside = (r['s'].get('besideTable') or 0) >= BESIDE_TABLE
    if r['kind'] != 'craft' and (solid or odd or beside):
        return dict(kind='craft', conf=0.6, reason='boxOrTable', s=r['s'])
    return r


def middle(m, base, focal, outline=None, trusted=True):
    """KindClassifier.middle: the middle of the photo's verdict where it is the answer (no outline, one too small to
    judge alone -- `outline` --, a rejected one). A whole table standing there is no craft (fix/kind-tables): what
    stands on it is judged, on its own plane; nothing there = no verdict ('onTable': the photo's cues decide). A small
    outline is judged on that table too; when it lies flat on it, a craft elsewhere on the table only asks. (The
    cross-check of a flat verdict keeps `evaluate`.)"""
    found = [] if tables_known() else None
    old = evaluate(m, None, base, focal=focal, found=found)
    if not found:
        return old
    t = found[0]
    r = evaluate(m, None, base, focal=focal, table=t)
    sheet = False
    if outline is not None:
        o = evaluate(m, outline, base, trusted, focal=focal, table=t)
        sheet = o['kind'] != 'craft' and o['s'].get('raised', 1.0) < 0.5      # it lies flat on the table
        if r['kind'] != 'craft' or (o['kind'] == 'craft' and o['conf'] >= r['conf']):
            r = o
        elif sheet:
            r['conf'] = min(r['conf'], UNCERTAIN)
    r = on_table(r, old, t, True)
    if r['kind'] == 'craft':
        return r
    r = unsure('onTable', r['s'])
    r['s']['emptyTable'] = True                               # fix/round4-kind: nothing tall on it
    return r if sheet and trusted else box_or_table(r, t)


def strong_center(c):
    """The middle of the photo, judged after the outline was rejected, is clean enough to switch (12/10 round 5)."""
    s = c['s']
    return (c['kind'] == 'craft' and c['reason'] == 'tall' and c['conf'] >= SWITCH_CONF and s.get('accepted')
            and not s.get('weak') and s['inl'] >= STRONG_INL and s['edge'] < 0.01 and s['obj'] >= STRONG_OBJ
            and (s.get('peakHeight') or 0) >= STRONG_HEIGHT)


def float_class(r):
    """'top' (floats >= 3.5 cm, or by the relative 10 % without a distance), 'band' (2–3.5 cm), None."""
    s = r['s']
    if s.get('objectTop'):
        return 'top'
    h = s.get('objectTopHeight')
    return 'band' if h is not None and h >= FLOAT_MIN else None


def judged_on_middle(c, r):
    """The middle of the photo's verdict, carrying what the floating outline showed."""
    out = dict(c)
    out['s'] = dict(c['s'])
    out['s']['objectTop'] = r['s'].get('objectTop', False)
    out['s']['objectTopHeight'] = r['s'].get('objectTopHeight')
    out['s']['judgedOnMiddle'] = True
    return out


def map_stats(m):
    v = m.d[valid(m.d)]
    if len(v) < 40:
        return None
    srt = np.sort(v)
    q = lambda f: float(srt[min(len(srt) - 1, int(len(srt) * f))])
    med = q(0.5)
    return dict(median=med, spread=(q(0.98) - q(0.02)) / med, near=q(0.98), far=q(0.02))


def classify(depth, paper_quad, trusted=True, focus=None, focal=None):
    """`focal`: focal length / long side of the frame (PhotoInfo.focalOverLongSide, else the depth calibration's);
    None = ASSUMED_FOCAL (the 1x camera)."""
    focal = focal or ASSUMED_FOCAL
    m = depth.downsampled(MAP_EDGE)
    base = dict(size=f"{m.w}x{m.h}")
    ms = map_stats(m)
    if ms is None:
        return unsure('holes', base)
    base['spread'] = ms['spread']; base['mapDist'] = 1 / ms['median']
    if ms['spread'] < MIN_SPREAD:
        return unsure('flatMap', base)
    quad = paper_quad if (paper_quad is not None and 0.05 <= quad_area(paper_quad) <= 0.97) else None
    table = None
    if quad is None:
        small = paper_quad if paper_quad is not None and quad_area(paper_quad) < 0.05 else None
        r = middle(m, base, focal, small, trusted)
    else:
        found = [] if tables_known() else None
        r = evaluate(m, quad, base, trusted, focal=focal, found=found)
        if r['reason'] == 'tableTop':
            t = evaluate(m, quad, base, trusted, on_top=True, focal=focal)
            t['s']['tableTopHeight'] = r['s']['tableTopHeight']
            for k in ('outlineLong', 'outlineShort', 'tableTopBySize'):
                if k in r['s']:
                    t['s'][k] = r['s'][k]
            t['s']['emptyTable'] = t['kind'] == 'flat'        # fix/round4-kind
            r = t
        elif found and r['kind'] == 'craft':
            # fix/kind-tables: a craft -- or the table under the outline, standing on the ring's floor: judged on that table
            table, old = found[0], r
            r = on_table(evaluate(m, quad, base, trusted, focal=focal, table=table), old, table)
            for k in ('outlineLong', 'outlineShort'):
                if k in old['s']:
                    r['s'][k] = old['s'][k]
            if table['floats'] >= TABLE_TOP_HEIGHT and table['outline'] >= OUTLINE_IS_TABLE:
                r['s']['tableTopHeight'], r['s']['tableTopBySize'] = table['floats'], True   # its top, not a sheet on it
    if quad is not None:
        if r['kind'] is None and r['reason'] in FALLBACK_REASONS:
            c = middle(m, base, focal)
            c['s']['fallback'] = f"{r['reason']} ring {r['s'].get('inl', 0) * 100:.1f}%"
            # (on a table: only when the middle was that clean without knowing it)
            if c['kind'] is not None and not (strong_center(c) and (not c['s'].get('tableInMiddle')
                                                                    or strong_center(evaluate(m, None, base)))):
                c['conf'] = min(c['conf'], UNCERTAIN)
                c['s']['fallbackCapped'] = True
            r = c
        else:
            fc = float_class(r)
            if fc is not None:
                c = middle(m, base, focal)
                if fc == 'top' and r['kind'] != 'craft' and c['kind'] == 'craft':
                    r = judged_on_middle(c, r)
                    if c['reason'] != 'tall':
                        r['conf'] = min(r['conf'], UNCERTAIN)
                elif (fc == 'top' and r['kind'] != 'craft' and (r['s'].get('sheetP995') or 0) >= CURVED_TOP
                      and (r['s'].get('sheetRaised') or 0) >= CURVED_AREA):
                    r = dict(kind='craft', conf=0.6, reason='floatingTop', s=r['s'])
                elif fc == 'band':
                    if r['kind'] == 'craft':
                        r['conf'] = min(r['conf'], UNCERTAIN)
                    elif c['kind'] == 'craft' and c['conf'] >= SUGGEST:
                        r = judged_on_middle(c, r)
                        r['conf'] = min(r['conf'], UNCERTAIN)
            # (1.6, coordinator's call: on every table top too — no sure flat with something tall in the middle)
            if r['kind'] == 'flat':
                c = evaluate(m, None, base)
                if c['kind'] == 'craft' and c['conf'] >= (0.75 if trusted else UNCERTAIN):
                    r = dict(kind=None, conf=0.0, reason='outlineDisagrees', s=r['s'])
                    r['s']['cross'] = f"{c['reason']} {c['conf']:.2f}"
    if table is not None:
        if r['kind'] == 'flat':
            r = unsure('onTable', r['s'])             # (as in the middle of the photo: never a flat verdict by it)
        if not trusted:
            r = box_or_table(r, table)
    if r['kind'] is None:
        # fix/round4-kind: no verdict because of a table: is anything tall on it, not only under the outline (a sheet with a
        # craft beside it)? The outline's ring may have been the table itself: then the middle of the photo knows it.
        if table is not None:
            r['s']['emptyTable'] = evaluate(m, None, base, focal=focal, table=table)['kind'] != 'craft'
        elif r['reason'] == 'outlineDisagrees':
            whole = middle(m, base, focal)
            if whole['s'].get('tableHeight') is not None:
                r['s']['emptyTable'] = whole['kind'] is None
    if V15_TABLE_RULE:
        r['v15'] = True                         # action() as in 1.5 too (check.py's comparisons)
    return r



# ---- the photo's own cues (KindClassifier.imageCues and friends) ----
# paper: dict(method='vision'|'detector'|'none', guess=bool, area=float, document=bool)
# fg (ForegroundCues): dict(area, fill, sides, n, iou=None, mid=None, doc=None)
TABLE_MIN_AREA, TABLE_MAX_AREA = 0.01, 0.35
TABLE_MAX_IOU, TABLE_AREA_RATIO, TABLE_MAX_CENTRAL = 0.3, 3.0, 0.9
BESIDE_AREA_RATIO, BESIDE_MIN_OUTSIDE = 1.0, 0.85
SHEET_DOC_IOU = 0.5
ACROSS_MIN_AREA, ACROSS_MAX_AREA, ACROSS_MAX_FILL = 0.03, 0.5, 0.8
ACROSS_MIN_IOU, ACROSS_MAX_IOU, ACROSS_MIN_OUT, ACROSS_MIN_UNC = 0.05, 0.6, 0.12, 0.2
SWITCH, SUGGEST = 0.75, 0.55
SWITCH_CONF = SWITCH


def overlap(fg, q):
    """ForegroundCues.overlap(quadArea:): (share of the mask outside the outline, share of the outline off the mask)."""
    iou, a = fg.get('iou'), fg['area']
    if iou is None or a <= 0 or q <= 0:
        return None
    inter = min(min(a, q), max(0.0, iou * (a + q) / (1 + iou)))
    return (a - inter) / a, (q - inter) / q


def looks_like_object_on_table(paper, fg):
    if paper['guess'] or paper['method'] != 'detector':
        return False
    if not (fg['n'] <= 3 and fg['sides'] <= 1 and TABLE_MIN_AREA <= fg['area'] <= TABLE_MAX_AREA):
        return False
    iou = fg.get('iou')
    if iou is None or not iou < TABLE_MAX_IOU:
        return False
    q = paper['area']
    much_bigger = q >= TABLE_AREA_RATIO * fg['area']
    o = overlap(fg, q)
    beside = (not paper.get('document')) and fg['n'] == 1 and fg['sides'] == 0 and q >= BESIDE_AREA_RATIO * fg['area'] \
        and (o[0] if o else 0) >= BESIDE_MIN_OUTSIDE
    if not (much_bigger or beside):
        return False
    mid = fg.get('mid')
    if mid is None or not mid < TABLE_MAX_CENTRAL:
        return False
    doc = fg.get('doc')
    return not (doc is not None and doc >= SHEET_DOC_IOU)


def looks_like_object_across_outline(paper, fg):
    if paper['guess'] or paper['method'] != 'detector':
        return False
    if not (fg['n'] == 1 and fg['sides'] == 0 and ACROSS_MIN_AREA <= fg['area'] <= ACROSS_MAX_AREA
            and fg['fill'] < ACROSS_MAX_FILL):
        return False
    iou = fg.get('iou')
    o = overlap(fg, paper['area'])
    if iou is None or not (ACROSS_MIN_IOU <= iou < ACROSS_MAX_IOU) or o is None \
            or not (o[0] >= ACROSS_MIN_OUT and o[1] >= ACROSS_MIN_UNC):
        return False
    mid = fg.get('mid')
    if mid is not None and mid >= TABLE_MAX_CENTRAL:
        return False
    doc = fg.get('doc')
    return not (doc is not None and doc >= SHEET_DOC_IOU)


SHEET_FIT, SHEET_MAX_ASPECT = 0.88, 2.0

# ---- fix/kind-labels: Vision's labels (KindLabels.swift; labels = {name: score 0..1}) ----
CRAFT_LABELS = ("toy", "origami", "statue", "jack_o_lantern", "pumpkin", "easter_egg", "christmas_decoration",
                "gingerbread", "snowman")
FLAT_LABELS = ("illustrations", "painting", "graffiti", "document")
LABEL_FLOOR = 0.01
OBJECT_SCORE, PICTURE_SCORE, SURE_FLAT_SCORE, NO_PICTURE_SCORE = 0.2, 0.1, 0.5, 0.05
ONE_THING_MIN_AREA, ONE_THING_MAX_AREA = 0.02, 0.7


def label_evidence(labels):
    """(KindLabels.craft, KindLabels.flat): the best made-thing label, the best picture / paper label."""
    def best(names):
        return max([v for n, v in labels.items() if n in names and v >= LABEL_FLOOR], default=0.0)
    return best(CRAFT_LABELS), best(FLAT_LABELS)


def shows_object(labels):
    craft, flat = label_evidence(labels)
    return craft >= OBJECT_SCORE and craft > flat


def shows_picture(labels):
    craft, flat = label_evidence(labels)
    return flat >= PICTURE_SCORE and flat > craft and craft < OBJECT_SCORE   # fix/round4-kind: not with a made thing on it


def clearly_picture(labels):
    craft, flat = label_evidence(labels)
    return flat >= SURE_FLAT_SCORE and flat > 2 * craft


def shows_no_picture(labels):
    return label_evidence(labels)[1] < NO_PICTURE_SCORE


def labels_may_ask(current, paper):
    return current == 'craft' or paper['guess'] or paper['method'] != 'vision'


def looks_like_one_thing(fg):
    return ONE_THING_MIN_AREA <= fg['area'] <= ONE_THING_MAX_AREA and fg['sides'] <= 2 and fg['n'] <= 4 \
        and not looks_like_a_sheet(fg)


def looks_like_a_sheet(fg):
    """ForegroundCues.looksLikeASheet: the mask's main piece fills its quadrilateral and isn't a strip."""
    return (fg.get('quadFit') or 0) >= SHEET_FIT and (fg.get('quadAspect') if fg.get('quadAspect') is not None else math.inf) <= SHEET_MAX_ASPECT


def object_shape(paper, fg):
    """KindClassifier.objectShape: the geometry's word for a thing (flat capture), or None."""
    if paper['guess']:
        # 12/11 round 7: not a flat rectangular thing (ForegroundCues.looksLikeASheet)
        if 0.03 <= fg['area'] <= 0.6 and fg['sides'] <= 1 and fg['fill'] < 0.62 and fg['n'] <= 3 and not looks_like_a_sheet(fg):
            return 'objectNoSheet'
        return None
    if looks_like_object_on_table(paper, fg):
        return 'objectOnTable'
    return 'objectAcrossOutline' if looks_like_object_across_outline(paper, fg) else None


def looks_like_a_thing(paper, fg):
    """KindClassifier.looksLikeAThing: geometry alone, whatever the labels or depth say (for the flat render)."""
    return fg is not None and object_shape(paper, fg) is not None


def image_cues(current, paper, fg, labels=None, empty_table=False):
    """KindClassifier.imageCues. `labels` None: Vision's labels aren't to be had (or the rules up to 1.6). `empty_table`:
    KindScores.emptyTable (classify's s['emptyTable']: depth saw a table and nothing tall on it) -- shapes don't ask then."""
    def no(reason='noCue'):
        return dict(kind=None, conf=0.0, reason=reason, basis='imageCues')

    def ask(kind, reason):
        return dict(kind=kind, conf=0.6, reason=reason, basis='imageCues')

    if current == 'flat':
        if paper is None:
            return no()
        shapes = None if empty_table else fg
        shape = object_shape(paper, shapes) if shapes is not None else None
        if shape is not None:
            return no('pictureLabels') if labels is not None and shows_picture(labels) else ask('craft', shape)
        if labels is not None and labels_may_ask('flat', paper):
            if shows_object(labels):
                return ask('craft', 'objectLabels')
            if shows_no_picture(labels) and shapes is not None and looks_like_one_thing(shapes):
                return ask('craft', 'noPictureLabels')
        return no('emptyTable') if empty_table else no()
    if labels is not None and shows_object(labels):
        return no()
    if paper is not None and not paper['guess'] and paper['method'] == 'vision' and paper['area'] >= 0.2 \
            and (fg is None or (fg.get('iou') or 0) >= 0.8):
        return ask('flat', 'sheetOnly')
    if labels is not None and clearly_picture(labels):
        return ask('flat', 'pictureLabels')
    return no()


def outline_rejected(s):
    """KindClassifier.outlineRejected (`s`: a result's scores)."""
    return any((s.get('fallback') or '').startswith(x) for x in FALLBACK_REASONS)


def skips_outline(r):
    """KindClassifier.flatRenderSkipsOutline (12/10 round 5; was outlineIsObjectTop): the flat preview doesn't warp to
    the outline (whole photo instead) — a craft verdict (switch or question) on a rejected or floating outline; not
    tallAtEdge (about something reaching in from the photo's edge, not the outline: review of 814b49b)."""
    sc = r['s']
    if r['kind'] != 'craft' or r['reason'] == 'tallAtEdge' or r['conf'] < SUGGEST:
        return False
    rejected = outline_rejected(sc)
    if r.get('basis', 'depth') != 'depth':
        return rejected                                   # 12/10 round 6: the photo's cues count on a rejected outline
    return bool(rejected or sc.get('objectTop') or (sc.get('objectTopHeight') or 0) >= FLOAT_MIN)


def render_skips_outline(depth, thing, answer):
    """KindClassifier.flatRenderSkipsOutline(depth:thing:answer:) (fix/round4-kind): with the photo's cues — depth rejected
    the outline and has no sure verdict. Geometry alone (`thing`) or the editor's `answer` keeps the render off it."""
    if not (outline_rejected(depth['s']) and needs_image_cues(depth)):
        return skips_outline(depth)
    return thing or skips_outline(answer)


def needs_image_cues(d):
    return d['kind'] is None or d['conf'] < SUGGEST or (d['kind'] == 'flat' and d['conf'] < SWITCH)


def combine(depth, cues):
    if not (needs_image_cues(depth) and (cues['kind'] is not None or depth['kind'] is None)):
        return depth
    return cues


def action(sug, current, basis='depth'):
    """KindSuggestion.action(current:): 'keep' / 'switch' / 'suggest'. 1.6: a flat verdict on a table top
    (tableTopHeight) only asks."""
    k = sug['kind']
    if k is None or k == current:
        return 'keep'
    if sug.get('basis', basis) == 'depth' and sug['conf'] >= SWITCH:
        if k == 'flat' and (sug.get('s') or {}).get('tableTopHeight') is not None and not sug.get('v15'):
            return 'suggest'
        return 'switch'
    return 'suggest' if sug['conf'] >= SUGGEST else 'keep'

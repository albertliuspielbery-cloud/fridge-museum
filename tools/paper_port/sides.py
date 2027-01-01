"""Side check + refit of a found paper outline — the reference of FridgeMuseum/ProcessingKit/PaperSides.swift (same steps,
same numbers).

Why: with the sheet in one hand, Vision's document outline is often right on three sides and wrong on one — a corner on
the wrist (the side leaves the sheet) or a side cutting through the drawing — and its confidence does not tell.

1. Every side is unrolled (48 scanlines, the 360 px planes). An edge piece = a step that runs along the side over ±3
   scanlines with one sign, a narrow local maximum. `quality` of a side: the share of it with such a piece under it
   (paper inside, something else or a clear step outside), averaged with its longest unbroken run.
2. A side with pieces under ≥ 80 % of its length, or of quality ≥ 0.6, is never touched.
3. Otherwise straight lines are collected: the pieces' own votes up to ±30 % / ±32° away, lines through a good corner
   turned by up to 42° (the other corner may be far off, on an arm), the matching sides of the other detectors' outlines
   (`hints`), and the photo's border when the sheet is bigger than the photo. Each is scored by its own quality, the old
   side's, whether what lies beyond it still is paper, whether the neighbouring sides' edges run exactly to the new
   corners, how far it is and the sheet's proportions.
4. The best line over all sides is taken when it is clearly better (`acceptable`, `choices`); then the sides are checked
   again. A side that stays below 0.6 makes the outline "unsure".

Changing something: here and in PaperSides.swift alike, then check.py, `cases.py --swift` (the numbers in
PaperSidesTests.swift) and evaluate.py (before / after)."""
import math

import numpy as np

import detector as D
import paper as KP  # tools/kind_port (aspect_score, sheet_aspect)

N = 48                   # scanlines per side
HALF = 3                 # an edge piece spans ±3 scanlines
LO, HI = 0.04, 0.96      # the part of the side that is looked at (its ends belong to the neighbours too)
U = LO + (HI - LO) * (np.arange(N) + 0.5) / N
J = np.arange(N)
MARGIN = 6               # columns beyond the search range
NEAR = 9                 # search range of a check
CHECK_SLOPES = (-0.12, -0.06, 0.0, 0.06, 0.12)
VOTE_SLOPES = 6          # ± steps of 0.1
TURN = 9                 # a side turned about its good end: ± steps of 0.1 (42°)

P = dict(
    minStep=3.0,         # an edge piece's step, sum of the three channels (a shadowless white-on-white edge ≈ 5–9)
    coherent=0.72,       # |mean step| / mean |step| over the piece
    peak=1.4,            # above what is 4 px further (a shading is not an edge)
    shift=3,             # px from the line that still count as "under it" (sheets held in the air are bent)
    chroma=11.0, darker=0.55, brighter=0.35,      # same paint / paper
    keep=0.8,            # pieces under this much of a side: never touched
    bad=0.6,             # … nor a side with this quality: only what is clearly not on an edge is replaced; a side that
                         # stays below it makes the outline "unsure"
    gain=0.3,            # the new side's quality − the old one's, at least
    veto=0.25,           # neighbours that agree less than this reject a line …
    vetoBeyond=0.35,     # … unless what lies beyond it is clearly not paper
    far=0.7,             # a line further away than this (`dist`) needs neighbours that do not disagree (≥ 0.5)
    almost=0.45, close=0.1,      # a side of at least this quality with such a line right next to it: nothing further away
    teach=0.5,           # … under this much: its two sides teach the paper's and the background's colours
    range=0.3, angle=32.0,
    hinge=12,            # px a good end may still move while the side turns about it
    accept=0.0,          # score of an accepted candidate (see `score`)
)
# score = WEIGHTS · (1, new quality, old quality, paper beyond, neighbours, proportions, distance): logistic fit on the
# app's own outlines (Vision on a Mac, paper-eval) of 1200 scenes
WEIGHTS = (-0.41, 0.73, -0.36, -0.42, 0.09, 0.13, -0.155)


def feature(c):
    """ImageOps.feature: brightness and two chroma axes scaled up in the dark."""
    r, g, b = c[..., 0], c[..., 1], c[..., 2]
    L = (r + g + b) / 3
    s = 90 / (L + 25)
    return np.stack([L * 0.35, (r - g) * s, ((r + g) / 2 - b) * s], -1)


def ramp(x, a, b):
    return np.clip((x - a) / (b - a), 0, 1)


def iround(x):
    return np.floor(np.asarray(x) + 0.5).astype(int)


class Strip:
    """The surroundings of the line a → b unrolled: P[j, i] = colour at scanline j, i − i0 px outwards."""

    def __init__(s, pl, a, b, c, reach):
        s.a, s.b = np.asarray(a, float), np.asarray(b, float)
        s.n = D.outward_normal(s.a, s.b, c)
        s.len = math.hypot(*(s.b - s.a))
        s.reach, s.i0 = reach, reach + MARGIN
        s.dj = s.len * (HI - LO) / N
        o = np.arange(-s.i0, s.i0 + 1)
        X = s.a + (s.b - s.a) * U[:, None, None] + s.n * o[None, :, None]
        s.P = D.sample(pl, X[..., 0], X[..., 1])
        s.val = (X[..., 0] >= 0.5) & (X[..., 1] >= 0.5) & (X[..., 0] <= pl.w - 1.5) & (X[..., 1] <= pl.h - 1.5)
        W = s.width = s.P.shape[1]
        m = np.arange(3, W - 3)
        s.inner, s.outer, s.ok = np.zeros_like(s.P), np.zeros_like(s.P), np.zeros((N, W), bool)
        s.inner[:, m] = (s.P[:, m - 2] + s.P[:, m - 3]) / 2
        s.outer[:, m] = (s.P[:, m + 2] + s.P[:, m + 3]) / 2
        s.ok[:, m] = s.val[:, m - 3] & s.val[:, m + 3]
        s.D = np.where(s.ok[..., None], s.outer - s.inner, 0)
        s.E = np.abs(s.D).sum(-1)
        s.F = feature(s.P)

    def pieces(s, slope):
        """(edge, m): m = size of the mean signed step over ±3 scanlines along `slope` (px / px); edge = see P."""
        acc, cnt, en = np.zeros_like(s.D), np.zeros(s.ok.shape), np.zeros(s.ok.shape)
        W = s.width
        for i in range(-HALF, HALF + 1):
            d = int(math.floor(slope * i * s.dj + 0.5))
            j0, j1 = max(0, -i), min(N, N - i)
            x0, x1 = max(0, -d), min(W, W - d)
            if j1 <= j0 or x1 <= x0:
                continue
            to = (slice(j0, j1), slice(x0, x1))
            fr = (slice(j0 + i, j1 + i), slice(x0 + d, x1 + d))
            o = s.ok[fr]
            acc[to] += s.D[fr] * o[..., None]
            en[to] += s.E[fr] * o
            cnt[to] += o
        m = np.where((cnt >= 4) & s.ok, np.abs(acc / np.maximum(cnt, 1)[..., None]).sum(-1), 0)
        en = en / np.maximum(cnt, 1)
        p = np.pad(m, ((0, 0), (4, 4)))

        def at(k):
            return p[:, 4 + k:4 + k + W]
        e = (m >= P["minStep"]) & (m >= P["coherent"] * en) & (m >= at(-1)) & (m >= at(1)) & (m >= at(-2)) & (m >= at(2)) \
            & (m >= P["peak"] * np.minimum(at(-4), at(4)))
        return e, m

    def along(s):
        """per scanline: is there an edge piece ≤ `shift` px from the line; its step; is the scanline inside the frame"""
        on, step = np.zeros(N, bool), np.zeros(N)
        sl = slice(s.i0 - P["shift"], s.i0 + P["shift"] + 1)
        for k in CHECK_SLOPES:
            e, m = s.pieces(k)
            on |= e[:, sl].any(1)
            step = np.maximum(step, np.where(e[:, sl], m[:, sl], 0).max(1))
        v = s.ok[:, s.i0]
        return on & v, step, v


def distance(F, c):
    """< 1: the same paint / paper — chroma within `chroma`, brightness −55 % … +35 %."""
    dc = np.hypot(F[..., 1] - c[1], F[..., 2] - c[2])
    r = F[..., 0] / max(1.0, c[0])
    return np.maximum(dc / P["chroma"], np.where(r < 1, (1 - r) / P["darker"], (r - 1) / P["brighter"]))


class Palette:
    """Colours covering most of the samples, the densest first until 88 % are covered: white paper needs one or two (a
    finger on its edge stays out), paint up to the edge up to six."""

    def __init__(p, F):
        p.colours, left = [], np.ones(len(F), bool)
        st = max(1, len(F) // 64)
        while len(p.colours) < 6 and left.sum() > 0.12 * len(F):
            best, near = 0, None
            for i in range(0, len(F), st):
                if left[i]:
                    m = left & (distance(F, F[i]) < 0.6)
                    k = int(m.sum())
                    if k > best:
                        best, near = k, m
            if best == 0 or best < 0.06 * len(F):
                break
            c = F[near].mean(0)
            p.colours.append(c)
            left &= ~(distance(F, c) < 1)
        p.share = 1 - float(left.sum()) / max(1, len(F))

    def d(p, F):
        out = np.full(F.shape[:-1], 1e9)
        for c in p.colours:
            out = np.minimum(out, distance(F, c))
        return out


class Colours:
    """What the trusted sides teach: the paper (just inside them) and the background (just outside)."""

    def __init__(s, strips, checks):
        a, b = [], []
        for st, (on, _, v) in zip(strips, checks):
            if v.sum() < 0.3 * N or on[v].mean() < P["teach"]:
                continue
            for d in (-3, -5, -8):
                a.append(st.F[on, st.i0 + d])
            for d in (3, 6, 9):
                b.append(st.F[on & st.val[:, st.i0 + d], st.i0 + d])
        a = np.concatenate(a) if a else np.zeros((0, 3))
        b = np.concatenate(b) if b else np.zeros((0, 3))
        s.paper = Palette(a) if len(a) >= 20 else None
        s.back = Palette(b) if len(b) >= 20 else None
        if s.paper is not None and not s.paper.colours:
            s.paper = None
        # colours the palette does not know count a little when much of the sheet's edge is painted
        s.unknown = 0.7 * float(np.clip((0.95 - s.paper.share) / 0.35, 0, 1)) if s.paper else 0.0

    def inside(s, F, d):
        """0…1: how well a strip (colours F, distance d to the paper's colours) fits the inside of a side."""
        k = 1 - ramp(d, 1.0, 2.5)
        if s.unknown > 0 and s.back is not None:
            k = np.maximum(k, s.unknown * (s.back.d(F) >= 1))
        return k


class Evidence:
    """share: of the visible side with an edge piece under it; good: per scanline, weighted by what lies inside and
    outside; quality: mean of the good share and the longest run (gaps of ≤ 2 scanlines allowed)."""

    def __init__(s, st, col):
        on, step, v = st.along()
        s.visible = int(v.sum())
        n = max(1, s.visible)
        s.on, s.step, s.v = on, step, v
        s.share = float(on.sum()) / n
        s.paper_inside = np.ones(N)
        good = on.astype(float)
        if col is not None and col.paper is not None:
            i0 = st.i0
            FI, FO = feature(st.inner[:, i0]), feature(st.outer[:, i0])
            dI = np.minimum(np.minimum(col.paper.d(FI), col.paper.d(st.F[:, i0 - 5])), col.paper.d(st.F[:, i0 - 6]))
            dO = np.maximum(col.paper.d(FO), col.paper.d(st.F[:, i0 + 5]))
            s.paper_inside = col.inside(FI, dI)
            good = on * s.paper_inside * np.maximum(ramp(dO, 0.6, 1.2), ramp(step, 8, 32))
        s.good = float(good.sum()) / n
        best = cur = gap = 0
        for j in range(N):
            if not v[j]:
                continue
            if on[j]:
                cur += 1 + gap
                gap = 0
                best = max(best, cur)
            elif cur > 0:
                gap += 1
                if gap > 2:
                    cur = gap = 0
        s.run = best / n
        s.quality = (s.good + s.run) / 2


def vote(st, col):
    """Candidate lines (da, db): px moved outwards at a and at b, the most voted first, ≥ 6 px apart."""
    i0, R = st.i0, st.reach
    sl = slice(i0 - R, i0 + R + 1)
    FI = feature(st.inner[:, sl])
    w = col.inside(FI, np.minimum(col.paper.d(FI), col.paper.d(st.F[:, i0 - R - 5:i0 + R + 1 - 5])))
    maps = []
    for t in range(-VOTE_SLOPES, VOTE_SLOPES + 1):
        x = np.pad(st.pieces(t * 0.1)[0][:, sl] * w, ((0, 0), (2, 2)))
        maps.append(np.maximum(np.maximum(np.maximum(x[:, 1:-3], x[:, 2:-2]), x[:, 3:-1]), 0.6 * np.maximum(x[:, :-4], x[:, 4:])))
    maps = np.stack(maps)
    ok = st.ok[:, sl]
    step = 2 if R > 30 else 1
    g = np.arange(-(R // step) * step, R + 1, step)
    da, db = (x.ravel() for x in np.meshgrid(g, g, indexing="ij"))
    k = (db - da) / st.len
    keep = np.abs(k) <= math.tan(math.radians(P["angle"]))
    da, db, k = da[keep], db[keep], k[keep]
    t = np.clip(iround(k / 0.1), -VOTE_SLOPES, VOTE_SLOPES) + VOTE_SLOPES
    off = iround(da[:, None] + (db - da)[:, None] * U[None]) + R
    votes = maps[t[:, None], J[None], off].sum(1)
    seen = ok[J[None], off].sum(1)
    sc = np.where(seen >= 0.35 * N, votes / np.maximum(seen, 0.6 * N), 0)
    out = []
    for i in np.argsort(-sc, kind="stable"):
        if sc[i] < 0.35 or len(out) >= 8:
            break
        if all(abs(da[i] - x) + abs(db[i] - y) > 6 for x, y in out):
            out.append((int(da[i]), int(db[i])))
    return out


def turned(st, col, end):
    """Like `vote` for a side whose end `end` (0: a, 1: b) is a good corner: lines through it (± `hinge` px), turned by up
    to 42° — the other corner may be far off, on an arm."""
    i0, W = st.i0, st.width
    FI = feature(st.inner)
    shifted = np.zeros_like(st.F)
    shifted[:, 5:] = st.F[:, :-5]
    w = col.inside(FI, np.minimum(col.paper.d(FI), col.paper.d(shifted)))
    v = U if end == 0 else 1 - U                     # 0 at the good end
    lines = []
    for t in range(-TURN, TURN + 1):
        x = np.pad(st.pieces((t if end == 0 else -t) * 0.1)[0] * w, ((0, 0), (2, 2)))
        m = np.maximum(np.maximum(np.maximum(x[:, 1:-3], x[:, 2:-2]), x[:, 3:-1]), 0.6 * np.maximum(x[:, :-4], x[:, 4:]))
        for third in (-1, 0, 1):
            k = t * 0.1 + third / 30.0
            for d in range(-P["hinge"], P["hinge"] + 1, 2):
                o = iround(d + k * st.len * v) + i0
                inside = (o >= 3) & (o < W - 3)
                oc = np.clip(o, 0, W - 1)
                seen = int((st.ok[J, oc] & inside).sum())
                if seen < 0.35 * N:
                    continue
                sc = float((m[J, oc] * inside).sum()) / max(seen, 0.6 * N)
                far = d + k * st.len
                lines.append((sc, d, far))
    out = []
    for i in sorted(range(len(lines)), key=lambda i: -lines[i][0]):
        sc, d, far = lines[i]
        if sc < 0.35 or len(out) >= 4:
            break
        if all(abs(d - x) + abs(far - y) > 6 for x, y in out):
            out.append((float(d), float(far)))
    return [(d, f) if end == 0 else (f, d) for d, f in out]


def polish(st, da, db):
    """The line through the edge pieces within ~3 px (least squares, three rounds); for a bent edge the straight line
    that is equally far from its middle and its ends."""
    i0 = st.i0
    bend = 0.0
    for it in range(3):
        e, m = st.pieces((db - da) / st.len)
        t = da + (db - da) * U
        xs, ys = [], []
        for j in range(N):
            c = int(math.floor(t[j] + 0.5)) + i0
            best = None
            for o in range(max(4, c - 3), min(st.width - 4, c + 4)):
                if e[j, o] and (best is None or m[j, o] > m[j, best]):
                    best = o
            if best is None:
                continue
            l, mid, r = m[j, best - 1], m[j, best], m[j, best + 1]
            den = l - 2 * mid + r
            o = best - i0 + (0.0 if abs(den) < 1e-9 else min(0.5, max(-0.5, 0.5 * (l - r) / den)))
            if abs(o - t[j]) <= 3.5 - 0.5 * it:
                xs.append(U[j])
                ys.append(o)
        if len(xs) < 8:
            break
        xs, ys = np.array(xs), np.array(ys)
        mx, my = xs.mean(), ys.mean()
        vx = ((xs - mx) ** 2).sum()
        if vx < 0.02:
            break
        k = ((xs - mx) * (ys - my)).sum() / vx
        da, db = my - k * mx, my + k * (1 - mx)
        bend = sagitta(xs, ys) if len(xs) >= 0.6 * N and xs.max() - xs.min() >= 0.7 else 0.0
    # least squares leaves a parabola's ends 2/3 of its height away, the middle 1/3: meet half-way
    return da - bend / 6, db - bend / 6


def sagitta(xs, ys):
    """Height of the least-squares parabola over its chord (u = 0…1), at most ±8 px; 0 when it is flat (< 1 px)."""
    A = np.stack([np.ones_like(xs), xs, xs * xs], 1)
    try:
        c = np.linalg.solve(A.T @ A, A.T @ ys)
    except np.linalg.LinAlgError:
        return 0.0
    h = -float(c[2]) / 4
    return 0.0 if abs(h) < 1 else min(8.0, max(-8.0, h))


def swept(st, col, da, db):
    """0…1: the area between the old side and the new line looks as it should — paper where the line moves out, not paper
    where it moves in; colours that are both (or neither) say little. None: hardly any area."""
    p = col.paper.d(st.F) < 1
    b = col.back.d(st.F) < 1 if col.back is not None else np.zeros_like(p)
    like = np.where(p & ~b, 1.0, np.where(b & ~p, 0.0, np.where(p, 0.5, 0.25)))
    good = tot = 0.0
    for j in range(N):
        o = da + (db - da) * U[j]
        if abs(o) < 4:
            continue
        x0, x1 = (2, int(o) - 2) if o > 0 else (-int(-o) + 2, -2)
        for x in range(x0, x1 + 1):
            i = st.i0 + x
            if 0 <= i < st.width and st.val[j, i]:
                tot += 1
                good += like[j, i] if o > 0 else 1 - like[j, i]
    return good / tot if tot >= 12 else None


def neighbour(pl, far, old, new, c, col):
    """How the neighbour side's edge (paper inside) agrees with its new end: it must run on to it when the corner moves
    out, and must not run on past it when it moves in. (agreement 0…1, px moved) or None (a small move, not visible)."""
    v = old - far
    L = math.hypot(*v)
    if L < 20:
        return None
    v = v / L
    t = float(np.dot(new - far, v))
    lo, hi = min(t, L), max(t, L)
    if hi - lo < 7 or t < 0.3 * L:
        return None
    top = hi + 10
    st = Strip(pl, far, far + v * (top / HI), c, NEAR)
    e = Evidence(st, col)
    p = U * top / HI
    m = e.v & (p >= lo + 2) & (p <= hi - 1)
    if m.sum() < 2:
        return None
    x = float((e.on * e.paper_inside)[m].mean())
    return (x if t > L else 1 - x), hi - lo


def hint_lines(st, hints):
    """(da, db) of the other detectors' outlines' sides (px quads) that face the same way (≤ 45° off), at most one side
    length away."""
    out = []
    for q in hints:
        m = sum(q) / 4
        for i in range(4):
            p, r = q[i], q[(i + 1) % 4]
            if float(np.dot(D.outward_normal(p, r, m), st.n)) < 0.7:
                continue
            x = D.line_intersection(p, r, st.a, st.a + st.n)
            y = D.line_intersection(p, r, st.b, st.b + st.n)
            if x is None or y is None:
                continue
            da, db = float(np.dot(x - st.a, st.n)), float(np.dot(y - st.b, st.n))
            if abs(db - da) <= st.len and max(abs(da), abs(db)) <= st.len:
                out.append((da, db))
    return out


def beyond(st, e, col):
    """0…1: how much the strip 7–11 px outside the new line still looks like paper (a line of text, a drawn frame, a crease
    or the edge of a shadow: the sheet goes on behind it). None: not visible."""
    good = n = 0.0
    for o in (7, 9, 11):
        m = e.on & st.val[:, st.i0 + o]
        if m.any():
            F = st.F[m, st.i0 + o]
            p = col.paper.d(F) < 1
            b = col.back.d(F) < 1 if col.back is not None else np.zeros_like(p)
            good += float(np.where(p & ~b, 1.0, np.where(b & ~p, 0.0, np.where(p, 0.5, 0.25))).sum())
            n += int(m.sum())
    return good / n if n >= 12 else None


def score(new, old, out, nb, prop, dist):
    f = (1.0, new, old, 0.3 if out is None else out, 0.5 if nb is None else nb, prop, dist)
    return sum(a * b for a, b in zip(WEIGHTS, f))


def acceptable(c):
    nb, out = 0.5 if c["nb"] is None else c["nb"], 0.3 if c["beyond"] is None else c["beyond"]
    return c["score"] >= P["accept"] and c["new"] - c["old"] >= P["gain"] \
        and not (nb < P["veto"] and out > P["vetoBeyond"]) and not (nb < 0.5 and c["dist"] > P["far"])


def choices(found, old):
    """The lines that may replace a side of quality `old`: a side that is nearly on an edge goes to the edge next to it."""
    ok = [c for c in found if acceptable(c)]
    beside = [c for c in ok if c["dist"] < P["close"]] if old >= P["almost"] else []
    return beside or ok


def proportions(q, w, h):
    n = D.normalize(q, w, h, 1)
    return KP.aspect_score(KP.sheet_aspect(n, w / h)) if D.is_convex(n) else 0.0


def candidates(pl, q, k, ev, col, hints=()):
    """Scored candidates for side k of q: dicts score, corners (the two new corners), line (a, b) + the features."""
    w, h = pl.w, pl.h
    L = max(w, h)
    c = sum(q) / 4
    pr, nx, op = (k + 3) % 4, (k + 1) % 4, (k + 2) % 4
    a, b = q[k], q[nx]
    R = int(iround(min(P["range"] * L, max(10.0, P["range"] * max(math.dist(a, b), math.dist(q[nx], q[op]))))))
    st = Strip(pl, a, b, c, R)
    lines = [(st, v) for v in vote(st, col)]
    told = hint_lines(st, hints)
    if told or ev[pr].trusted or ev[nx].trusted:
        wide = Strip(pl, a, b, c, int(math.ceil((TURN + 0.5) * 0.1 * st.len)) + P["hinge"])
        lines += [(wide, v) for end, t in ((0, ev[pr].trusted), (1, ev[nx].trusted)) if t for v in turned(wide, col, end)]
        lines += [(wide, v) for v in told if abs(v[0]) + abs(v[1]) > 8]
    prop0 = proportions(q, w, h)
    out, tried = [], []
    for st, (da, db) in lines:
        x, y = polish(st, da, db)
        if any(abs(x - i) + abs(y - j) < 0.5 for i, j in tried):
            continue                     # two starting lines ended on the same edge
        tried.append((x, y))
        na, nb = a + st.n * x, b + st.n * y
        ca = D.line_intersection(na, nb, q[pr], q[k])
        cb = D.line_intersection(na, nb, q[nx], q[op])
        far = max(2.2 * R, st.len)
        if ca is None or cb is None or math.dist(ca, a) > far or math.dist(cb, b) > far or math.dist(ca, cb) < 20:
            continue
        # the neighbours keep their direction and ≥ 40 % of their length (not the sheet's other side)
        if float(np.dot(ca - q[pr], a - q[pr])) < 0.4 * math.dist(a, q[pr]) ** 2 \
                or float(np.dot(cb - q[op], b - q[op])) < 0.4 * math.dist(b, q[op]) ** 2:
            continue
        near = Strip(pl, ca, cb, c, NEAR)
        e = Evidence(near, col)
        if e.visible < 0.3 * N or e.good < 0.45:
            continue
        ends = []
        if ev[pr].trusted:
            ends.append(neighbour(pl, q[pr], a, ca, c, col))
        if ev[nx].trusted:
            ends.append(neighbour(pl, q[op], b, cb, c, col))
        ends = [z for z in ends if z is not None]
        agree = sum(z[0] * z[1] for z in ends) / sum(z[1] for z in ends) if ends else None
        nq = list(q)
        nq[k], nq[nx] = ca, cb
        dist = (abs(x) + abs(y)) / 2 / R
        prop = proportions(nq, w, h) - prop0
        past = beyond(near, e, col)
        out.append(dict(score=score(e.quality, ev[k].quality, past, agree, prop, dist), corners=(ca, cb), line=(na, nb),
                        new=e.quality, good=e.good, run=e.run, old=ev[k].quality, beyond=past, nb=agree, prop=prop, dist=dist))
    return out


def frame_line(pl, q, k, ev, col):
    """The sheet is bigger than the photo on side k: nothing but paper between the side and the frame's border, and the
    neighbours' edges run on to the border. Same dict as in `candidates`, or None."""
    w, h = pl.w, pl.h
    c = sum(q) / 4
    pr, nx, op = (k + 3) % 4, (k + 1) % 4, (k + 2) % 4
    a, b = q[k], q[nx]
    n = D.outward_normal(a, b, c)
    if abs(n[0]) >= abs(n[1]):
        x = float(w) if n[0] > 0 else 0.0
        na, nb = np.array([x, 0.0]), np.array([x, float(h)])
    else:
        y = float(h) if n[1] > 0 else 0.0
        na, nb = np.array([0.0, y]), np.array([float(w), y])
    ca = D.line_intersection(na, nb, q[pr], q[k])
    cb = D.line_intersection(na, nb, q[nx], q[op])
    if ca is None or cb is None:
        return None
    x, y = float(np.dot(ca - a, n)), float(np.dot(cb - b, n))
    R = P["range"] * max(w, h)
    if min(x, y) < -1 or max(x, y) < 5 or max(x, y) > R:
        return None
    st = Strip(pl, a, b, c, int(math.ceil(max(x, y))))
    sw = swept(st, col, x, y)
    if sw is None or sw < 0.85:
        return None
    ends = []
    if ev[pr].trusted:
        ends.append(neighbour(pl, q[pr], a, ca, c, col))
    if ev[nx].trusted:
        ends.append(neighbour(pl, q[op], b, cb, c, col))
    ends = [z for z in ends if z is not None]
    if not ends:
        return None
    agree = sum(z[0] * z[1] for z in ends) / sum(z[1] for z in ends)
    nq = list(q)
    nq[k], nq[nx] = ca, cb
    dist = (abs(x) + abs(y)) / 2 / R
    prop = proportions(nq, w, h) - proportions(q, w, h)
    return dict(score=score(sw, ev[k].quality, None, agree, prop, dist), corners=(ca, cb), line=(na, nb), new=sw, good=sw, run=1.0,
                old=ev[k].quality, beyond=None, nb=agree, prop=prop, dist=dist, frame=True)


def settle(pl, q, k, col):
    """After side k moved: its neighbours' lines through their own edge pieces (≤ 4 px away), so that the two new corners
    are as good as the new side."""
    c = sum(q) / 4
    lines = [(q[i], q[(i + 1) % 4]) for i in range(4)]
    for i in ((k + 3) % 4, (k + 1) % 4):
        st = Strip(pl, lines[i][0], lines[i][1], c, NEAR)
        on, _, v = st.along()
        if v.sum() < 0.3 * N or on[v].mean() < P["keep"]:
            continue
        x, y = polish(st, 0.0, 0.0)
        if abs(x) <= 4 and abs(y) <= 4:
            lines[i] = (st.a + st.n * x, st.b + st.n * y)
    out = []
    for i in range(4):
        l0, l1 = lines[(i + 3) % 4], lines[i]
        p = D.line_intersection(l0[0], l0[1], l1[0], l1[1])
        out.append(q[i] if p is None or math.dist(p, q[i]) > 12 else p)
    return out


def measure(pl, q):
    c = sum(q) / 4
    strips = [Strip(pl, q[k], q[(k + 1) % 4], c, NEAR) for k in range(4)]
    checks = [s.along() for s in strips]
    col = Colours(strips, checks)
    ev = [Evidence(s, col) for s in strips]
    for e in ev:
        e.measured = e.visible >= 0.3 * N        # else: on the frame's edge
        e.trusted = e.measured and e.share >= 0.6
    return ev, col


def refit(quad, pl, hints=(), debug=None):
    """(outline, changed sides, unsure): `quad` normalized TL, TR, BR, BL; pl = Planes of the 360 px image; hints: the
    other detectors' outlines (normalized)."""
    w, h = pl.w, pl.h
    if w <= 8 or h <= 8 or not D.is_convex(quad):
        return quad, [], False
    q = D.to_px(quad, w, h)
    hints = [D.to_px(x, w, h) for x in hints if D.is_convex(x)]
    area0 = D.poly_area(q)
    changed, tried = [], []
    ev, col = measure(pl, q)
    first = ev
    while len(changed) < 4 and col.paper is not None:
        best = None
        for k in range(4):
            if k in changed or not ev[k].measured or ev[k].share >= P["keep"] or ev[k].quality >= P["bad"]:
                continue
            found = candidates(pl, q, k, ev, col, hints)
            border = frame_line(pl, q, k, ev, col)
            found += [border] if border else []
            tried += [(k, cand) for cand in found]
            for cand in choices(found, ev[k].quality):
                if best is None or cand["score"] > best[1]["score"]:
                    nq = list(q)
                    nq[k], nq[(k + 1) % 4] = cand["corners"]
                    r = D.poly_area(nq) / max(1, area0)
                    if D.is_convex(D.normalize(nq, w, h, 1)) and 0.4 < r < 1.8:
                        best = (k, cand, nq)
        if best is None:
            break
        changed.append(best[0])
        q = settle(pl, best[2], best[0], col)
        if not D.is_convex(D.normalize(q, w, h, 1)):        # never seen
            q = best[2]
        ev, col = measure(pl, q)
    unsure = any(e.measured and e.quality < P["bad"] for e in ev)
    if debug is not None:
        debug.update(first=first, last=ev, tried=tried, colours=col)
    return (D.normalize(q, w, h, 1) if changed else quad), changed, unsure

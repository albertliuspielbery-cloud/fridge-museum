import math
import numpy as np
from port import Rng, DepthMap


def smap(columns=160, rows=120, noise=0.003, holes=0.0, seed=7, table=lambda x, y: 1 / 0.35, height=lambda x, y: 0.0):
    rng = Rng(seed)
    w, h = columns, rows
    d = np.zeros(w * h, dtype=np.float32)
    for y in range(h):
        for x in range(w):
            fx, fy = (x + 0.5) / w, (y + 0.5) / h
            z = 1 / table(fx, fy) - height(fx, fy)
            if noise > 0:
                u1 = max(1e-12, rng.unit()); u2 = rng.unit()
                z *= 1 + noise * math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2)
            if holes > 0 and rng.unit() < holes:
                continue
            d[y * w + x] = np.float32(1 / z)
    return DepthMap(w, h, d)


def dome(cx, cy, r, top):
    def f(x, y):
        dx, dy = x - cx, (y - cy) / (4 / 3)
        q = math.sqrt(dx * dx + dy * dy) / r
        return top * math.sqrt(1 - q * q) if q < 1 else 0.0
    return f


def quad(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


SHEET = quad(0.2, 0.2, 0.8, 0.8)


# ---- 1.6 (fix/v16-kind): scenes built through a pinhole camera (KindV16Tests.V16Scene), so an outline's real size is
# known: the lens is KindClassifier.assumedFocal (focal length / long side of the frame, the 1x camera, 24 mm eq.)
F1X = 24 * 1.25 / 43.27


def p_ray(x, y, w, h, focal=F1X):
    """Normalized photo point → the ray's X/Z, Y/Z (principal point in the middle, square pixels)."""
    L = max(w, h)
    return (x - 0.5) * (w / L) / focal, (y - 0.5) * (h / L) / focal


def p_proj(X, Y, Z, w, h, focal=F1X):
    L = max(w, h)
    return 0.5 + X / Z * focal / (w / L), 0.5 + Y / Z * focal / (h / L)


def box_from_above(width, length, tall, top, cols=120, rows=160, inset=0.01, noise=0.004, shift=0.0):
    """A cardboard-box craft `width` x `length` (across x, along y), `tall` metres, seen from straight above: its top
    `top` metres from the camera, the table `top + tall`, its centre `shift` metres left of the optical axis. Returns
    the map and the detector's outline on its top (`inset` in from the edges, cut at the photo's edges)."""
    zt = top + tall

    def height(x, y):
        xn, yn = p_ray(x, y, cols, rows)
        return tall if abs(xn * top + shift) <= width / 2 and abs(yn * top) <= length / 2 else 0.0
    m = smap(columns=cols, rows=rows, noise=noise, table=lambda x, y: 1 / zt, height=height)
    hx, hy = width / 2 - inset, length / 2 - inset
    q = [p_proj(-hx - shift, -hy, top, cols, rows), p_proj(hx - shift, -hy, top, cols, rows),
         p_proj(hx - shift, hy, top, cols, rows), p_proj(-hx - shift, hy, top, cols, rows)]
    return m, [(min(1.0, max(0.0, a)), min(1.0, max(0.0, b))) for a, b in q]


def coffee_table(sin_t, cos_t, cam, legs=0.42, long=0.70, deep=0.45, cols=160, rows=120, things=None, noise=0.006,
                 floor_things=None):
    """A `long` x `deep` table top `legs` high, the camera `cam` above the floor pitched down (sin_t, cos_t), the table
    centred on the optical axis, its long side across the photo. `things(u, v)`: extra height on the top (u across,
    v away from the camera, metres from its centre). `floor_things(u, v)`: the same on the floor, from the point where
    the optical axis meets it (the review of 1.6: a craft standing beside the table). Returns the map, the detector's
    outline on the top (1 cm in, cut at the photo's edges) and a function placing a rectangle (u0, v0, u1, v1) of the
    top in the photo."""
    ht = cam - legs
    z0 = ht / sin_t
    zf0 = cam / sin_t

    def floor(x, y):
        xn, yn = p_ray(x, y, cols, rows)
        return (cos_t * yn + sin_t) / cam

    def height(x, y):
        xn, yn = p_ray(x, y, cols, rows)
        den = cos_t * yn + sin_t
        if den <= 0:
            return 0.0
        z = ht / den
        u = z * xn
        v = -z * yn * sin_t + (z - z0) * cos_t
        if abs(u) > long / 2 or abs(v) > deep / 2:
            if floor_things is None:
                return 0.0
            zf = cam / den
            return floor_things(zf * xn, -zf * yn * sin_t + (zf - zf0) * cos_t)
        return 1 / floor(x, y) - z + (things(u, v) if things else 0.0)
    m = smap(columns=cols, rows=rows, noise=noise, table=floor, height=height)

    def place(u0, v0, u1, v1):
        def at(u, v):
            return p_proj(u, -v * sin_t, z0 + v * cos_t, cols, rows)
        return [at(u0, v1), at(u1, v1), at(u1, v0), at(u0, v0)]
    q = place(-long / 2 + 0.01, -deep / 2 + 0.01, long / 2 - 0.01, deep / 2 - 0.01)
    return m, [(min(1.0, max(0.0, a)), min(1.0, max(0.0, b))) for a, b in q], place


def floor_dome(fu, fv, r=0.12, top=0.25, sin_t=0.8):
    """A dome craft standing on the floor (for coffee_table's floor_things), as the review's scenes model it."""
    def f(u, v):
        rr = math.sqrt((u - fu) * (u - fu) + (v - fv) * (v - fv)) / r
        return top * math.sqrt(1 - rr * rr) / max(0.3, sin_t) if rr < 1 else 0.0
    return f


def table_dome(cu, cv, r, top):
    """A dome on the table top (for coffee_table's things)."""
    def f(u, v):
        rr = math.sqrt((u - cu) * (u - cu) + (v - cv) * (v - cv)) / r
        return top * math.sqrt(1 - rr * rr) if rr < 1 else 0.0
    return f

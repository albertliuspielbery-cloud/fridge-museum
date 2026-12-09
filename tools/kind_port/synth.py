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

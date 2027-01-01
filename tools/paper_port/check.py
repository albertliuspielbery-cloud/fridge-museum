"""python3 tools/paper_port/check.py — quick self-test (≈ 15 s): the Python port against the unit tests' own pictures and
limits (FridgeMuseumTests: DetectorPortTests, PaperCandidateTests), then the small scenes of PaperSidesTests (cases.py).
Needs numpy and scipy. Exit status 1 when something differs."""
import math
import sys

import numpy as np

import cases
import detector as D


def fill(w, h, c):
    return np.full((h, w, 3), c, np.uint8)


def turned_sheet():
    """DetectorPortTests.findsTurnedSheet: a light sheet turned by 12° on a brown table"""
    im = fill(300, 225, (120, 80, 50))
    a = math.radians(12)
    y, x = np.mgrid[0:225, 0:300]
    dx, dy = x + 0.5 - 150, y + 0.5 - 112
    u, v = dx * math.cos(a) + dy * math.sin(a), -dx * math.sin(a) + dy * math.cos(a)
    im[(abs(u) < 90) & (abs(v) < 64)] = (240, 238, 232)
    want = [((150 + s * 90 * math.cos(a) - t * 64 * math.sin(a)) / 300, (112 + s * 90 * math.sin(a) + t * 64 * math.cos(a)) / 225)
            for s, t in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    return im, want


def box(w, h, back, rects):
    im = fill(w, h, back)
    for x0, y0, x1, y1, c in rects:
        im[y0:y1, x0:x1] = c
    return im


def marble():
    """PaperCandidateTests.marbleWithSheet: a sheet 3 levels brighter than its veined table"""
    im = fill(360, 270, (205, 200, 192))
    y, x = np.mgrid[0:270, 0:360]
    sheet = (x >= 90) & (x < 270) & (y >= 72) & (y < 199)
    im[((x + (y * 0.6).astype(int)) % 37 < 3) & ~sheet] = (183, 179, 174)
    im[sheet] = (208, 203, 195)
    return im


def quad(x0, y0, x1, y1, w, h):
    return [(x0 / w, y0 / h), (x1 / w, y0 / h), (x1 / w, y1 / h), (x0 / w, y1 / h)]


def near(a, b, tol):
    return all(abs(p[0] - q[0]) < tol and abs(p[1] - q[1]) < tol for p, q in zip(a, b))


def pictures():
    """the unit tests' pictures, by name (also used to compare the numbers with a local Swift build)"""
    return {
        "turned": turned_sheet()[0],
        "coloured": box(240, 180, (170, 160, 150), [(50, 40, 190, 140, (60, 110, 200))]),
        "plain": box(240, 180, (120, 80, 50), [(50, 40, 190, 140, (240, 238, 232))]),
        "empty": fill(200, 150, (120, 80, 50)),
        "white": fill(240, 180, (246, 244, 240)),
        "tray": box(360, 270, (190, 185, 175), [(40, 25, 320, 245, (80, 70, 60)), (100, 70, 260, 200, (245, 243, 238))]),
        "marble": marble(),
    }


def main():
    wrong = 0

    def expect(ok, what):
        nonlocal wrong
        wrong += not ok
        print("ok  " if ok else "FAIL", what)

    im = pictures()
    r = D.detect_full(im["turned"])
    expect(not r["isGuess"] and near(r["quad"], turned_sheet()[1], 0.03), "a sheet turned by 12° is found")
    r = D.detect_full(im["coloured"])
    expect(not r["isGuess"] and abs(r["quad"][0][0] - 50 / 240) < 0.03 and abs(r["quad"][2][1] - 140 / 180) < 0.03, "a coloured sheet")
    r = D.detect_full(im["plain"])
    expect(not r["isGuess"] and r["candidate"] == r["quad"] and r["fit"] > 0.8, "a plain sheet: its outline is the candidate")
    expect(D.detect_full(im["empty"])["isGuess"], "an empty table is a guess")
    expect(D.detect_full(im["white"])["isGuess"], "an all-white photo is a guess")
    pl = D.Planes(im["marble"])
    truth = quad(90, 72, 270, 199, 360, 270)
    grown = [(0.5 + (x - 0.5) * 1.12, 135.5 / 270 + (y - 135.5 / 270) * 1.12) for x, y in truth]
    a, b = D.edge_measure(truth, pl)[0], D.edge_measure(grown, pl)[0]
    expect(a > 4 and b < a / 2, f"a faint sheet edge ({a:.2f}) beats marble veins ({b:.2f})")
    expect(D.edge_measure([(0, 0), (0.5, 0), (0.5, 0.5), (0, 0.5)], pl)[1] == 2, "sides on the frame's edge are not measured")
    expect(near(D.refine(truth, pl)[0], truth, 0.015), "refine stays on the sheet")
    print()
    wrong += cases.check()
    print("all right" if wrong == 0 else f"{wrong} wrong")
    return wrong


if __name__ == "__main__":
    sys.exit(1 if main() else 0)

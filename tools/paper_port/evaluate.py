#!/usr/bin/env python3
"""Before / after of the side check (sides.py) on synthetic photos (scenes.py).

Every scene gets an outline like Vision's: the true corners ± 0.3 % ("good"), and for two in three scenes outlines that
are wrong the way hand-held photos are (`scenes.bad_start`: a corner slid onto the hand, a side cutting into or out of
the sheet, two corners). Both go through what the app does today (`detector.refine`) and then through `sides.refit`.

  python3 evaluate.py [from to] [--cache file.pkl] [--list]      default: seeds 5000 … 5700 (not used for tuning)

Errors: the largest of the four corners' distances to the true corners, in % of the photo's long edge. Sheets running
out of the frame are listed apart (their corners are not in the photo; what counts there is the overlap)."""
import os
import pickle
import sys
from multiprocessing import Pool

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import detector as D  # noqa: E402
import scenes as S  # noqa: E402
import sides as SD  # noqa: E402


def make(seed):
    held = seed % 3 != 0
    sc = S.scene(seed, held=held)
    sc.tags["off"] = any(not (-0.005 <= c <= 1.005) for p in sc.tags["raw"] for c in p)
    rng = np.random.default_rng(seed + 10 ** 6)
    bad = [S.bad_start(sc, rng) for _ in range(2 if held else (1 if seed % 9 == 0 else 0))]
    return seed, S.small(sc.image), sc.truth, sc.covered, sc.tags, S.good_start(sc, rng), bad


def judge(r):
    seed, im, truth, _, tags, good, bad = r
    h, w = im.shape[:2]
    pl = D.Planes(im)
    rows = []
    for kind, start in [("good", good)] + [(b[2], b[0]) for b in bad]:
        q = D.refine(start, pl)[0]
        n, changed, unsure = SD.refit(q, pl)
        rows.append(dict(seed=seed, kind=kind, before=max(S.corner_errors(q, truth, w, h)), after=max(S.corner_errors(n, truth, w, h)),
                         overlap0=S.visible_iou(q, tags["raw"], w, h), overlap1=S.visible_iou(n, tags["raw"], w, h),
                         changed=len(changed), unsure=unsure, moved=max(S.corner_errors(n, q, w, h)) if changed else 0.0,
                         **{k: tags[k] for k in ("background", "content", "light", "grip", "off", "held")}))
    return rows


def worse(r):
    """Made worse: the corners by > 1 % of the long edge (off the frame: the overlap by > 2 %)."""
    return r["overlap1"] < r["overlap0"] - 0.02 if r["off"] else r["after"] > r["before"] + 1


def line(name, rows):
    if not rows:
        return
    b, a = np.array([r["before"] for r in rows]), np.array([r["after"] for r in rows])
    q = lambda x, f: float(np.quantile(x, f))
    print(f"{name:34s}{len(rows):5d} | {q(b, .5):6.2f} {q(b, .9):6.2f} {b.max():6.2f} | {q(a, .5):6.2f} {q(a, .9):6.2f} {a.max():6.2f} |"
          f" {100 * np.mean(b < 2.5):4.0f}% {100 * np.mean(a < 2.5):4.0f}% | {sum(map(worse, rows)):4d} | {100 * np.mean([r['unsure'] for r in rows]):4.0f}%")


def table(rows):
    print(f"{'':34s}{'n':>5s} | {'before: median / 90% / max':^20s} | {'after: median / 90% / max':^20s} | {'< 2.5 %':^10s} | worse | unsure")
    off = [r for r in rows if r["off"]]
    rows = [r for r in rows if not r["off"]]
    good, bad = [r for r in rows if r["kind"] == "good"], [r for r in rows if r["kind"] != "good"]
    line("good outlines", good)
    line("  on a table", [r for r in good if not r["held"]])
    line("  held in a hand", [r for r in good if r["held"]])
    for k in ("fullbleed", "halfpaint", "coloured", "blackframe"):
        line(f"  {k}", [r for r in good if r["content"] == k])
    for k in ("whitetable", "marble", "dimmarble", "whitewall", "mat", "wood"):
        line(f"  on {k}", [r for r in good if r["background"] == k])
    line("  dim / shadow across", [r for r in good if r["light"] in ("warmdim", "shadow", "hardshadow")])
    line("wrong outlines", bad)
    for k, n in (("slide", "corner slid onto the hand"), ("free", "corner pulled away"), ("cut", "side cuts the drawing"),
                 ("out", "side outside the sheet"), ("twoCorners", "two corners slid")):
        line(f"  {n}", [r for r in bad if r["kind"] == k])
    for k, n in (("corner", "hand on a corner"), ("side", "hand on a side"), ("twoCorners", "hands on two corners"), ("twoSides", "hands on two sides")):
        line(f"  {n}", [r for r in bad if r["grip"] == k])
    for k in ("even", "gradient", "warmdim", "shadow", "hardshadow"):
        line(f"  light: {k}", [r for r in bad if r["light"] == k])
    line("good, off the frame", [r for r in off if r["kind"] == "good"])
    line("wrong, off the frame", [r for r in off if r["kind"] != "good"])
    if off:
        print(f"  overlap with the sheet, off the frame: {np.mean([r['overlap0'] for r in off]):.3f} → {np.mean([r['overlap1'] for r in off]):.3f}")
    still = [r for r in bad if r["after"] >= 2.5]
    print(f"wrong outlines left ≥ 2.5 %: {len(still)}, of them marked unsure {sum(r['unsure'] for r in still)}; "
          f"good outlines marked unsure {sum(r['unsure'] for r in good)} of {len(good)}")


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    cache = None
    if "--cache" in sys.argv:
        cache = sys.argv[sys.argv.index("--cache") + 1]
        args.remove(cache)
    a, b = (int(args[0]), int(args[1])) if len(args) >= 2 else (5000, 5700)
    with Pool() as p:
        if cache and os.path.exists(cache):
            with open(cache, "rb") as f:
                data = pickle.load(f)
        else:
            data = p.map(make, range(a, b), chunksize=8)
            if cache:
                with open(cache, "wb") as f:
                    pickle.dump(data, f)
        rows = [r for x in p.imap(judge, data, chunksize=8) for r in x]
    table(rows)
    if "--list" in sys.argv:
        for r in rows:
            if worse(r):
                print("worse", r["seed"], r["kind"], f"{r['before']:.1f} → {r['after']:.1f} %, overlap {r['overlap0']:.3f} → {r['overlap1']:.3f}",
                      r["background"], r["content"], r["light"], r["grip"], "off" if r["off"] else "")
    return rows


if __name__ == "__main__":
    main()

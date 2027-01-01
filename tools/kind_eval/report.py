#!/usr/bin/env python3
"""kind_eval step 3: scores of the no-depth 畫作／勞作 check on the public photos (numbers only, no photo needed).

  python3 tools/kind_eval/report.py <result files…> [--half tune|check] [--wrong] [--labels]

Result files: the job logs of a "Kind Eval" run (`gh api repos/…/actions/jobs/<id>/logs`) or its artifacts; the "R|…"
lines are read, everything else is skipped. `manifest.tsv` (beside this file) says what each photo is.

Two answers are scored for every photo:
  app    what the compiled app code said on the Mac (Swift, the current branch)
  port   tools/kind_port/classify.py on the recorded numbers (so a rule can be tried here, without a Mac):
         with the labels, and without them (the rules up to 1.6)
Ids "syn/…" are the drawings compose.py laid on table surfaces (same half as the drawing).
多問 = a 畫作 that was asked 「這張像是立體勞作嗎？」; 抓到 = a 勞作 (captured as 畫作) that was asked.
"""
import collections
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "kind_port"))
import classify as K  # noqa: E402


def manifest(path=os.path.join(HERE, "manifest.tsv")):
    rows, head = {}, None
    with open(path, encoding="utf-8") as f:
        for line in f:
            if line.startswith("#") or not line.strip():
                continue
            cells = line.rstrip("\n").split("\t")
            if head is None:
                head = cells
                continue
            rows[cells[0]] = dict(zip(head, cells))
    return rows


def results(paths):
    rows = {}
    for p in paths:
        with open(p, encoding="utf-8", errors="replace") as f:
            for line in f:
                k = line.find("R|{")
                if k >= 0:
                    d = json.loads(line[k + 2:])
                    rows[d["id"]] = d
    return rows


def about(i, M):
    """The manifest's entry of a result (made photos: the drawing's, group "on a table (made)")."""
    if i.startswith("syn/"):
        m = M.get(i[4:])
        return dict(m, group="on a table (made)") if m else None
    return M.get(i)


def paper_of(d):
    return dict(method=d["paper"] if d["paper"] != "guess" else "none", guess=d["paper"] == "guess", area=d["area"],
                document=d.get("doc") is not None)


def fg_of(d):
    f = d.get("fg")
    if not f:
        return None
    return dict(area=f["area"], fill=f["fill"], sides=f["touchedSides"], n=f["instances"], iou=f.get("iouWithQuad"),
                mid=f.get("centralShare"), doc=f.get("iouWithDocument"), quadFit=f.get("quadFit"),
                quadAspect=f.get("quadAspect"))


def port(d, current="flat", labels=True):
    """The port's answer for a photo captured as `current`: (asked, reason)."""
    paper, fg = paper_of(d), fg_of(d)
    # the app only measures the foreground where it can matter (ImageProcessor.foregroundCues)
    wanted = (paper["guess"] or paper["method"] == "detector") if current == "flat" else not paper["guess"]
    r = K.image_cues(current, paper, fg if wanted else None, **(dict(labels=d["whole"]) if labels else {}))
    return K.action(r, current, basis="imageCues") == "suggest", r["reason"]


def pct(a, b):
    return f"{a}/{b} = {100 * a / b:.1f}%" if b else "—"


def table(rows, M, answer, title):
    print(f"\n== {title}")
    for kind, name in (("flat", "畫作 多問"), ("craft", "勞作 抓到")):
        groups = collections.OrderedDict()
        for i, d in rows.items():
            if M[i]["kind"] == kind:
                groups.setdefault(M[i]["group"], []).append(answer(d)[0])
        everything = [a for v in groups.values() for a in v]
        print(f"{name}: {pct(sum(everything), len(everything))}   "
              + "  ".join(f"{g} {sum(v)}/{len(v)}" for g, v in sorted(groups.items())))


def main():
    args = sys.argv[1:]
    half = args[args.index("--half") + 1] if "--half" in args else None
    files = [a for a in args if not a.startswith("--") and a != half]
    listed = manifest()
    found = results(files)
    M = {i: m for i in found if (m := about(i, listed))}
    rows = {i: d for i, d in found.items() if i in M and (half is None or M[i]["half"] == half)}
    print(f"{len(rows)} photos ({half or 'both halves'}): "
          + str(dict(collections.Counter(M[i]["kind"] for i in rows))))
    print("paper: " + "; ".join(
        f"{k} " + str(dict(collections.Counter(d["paper"] for i, d in rows.items() if M[i]["kind"] == k)))
        for k in ("flat", "craft")))
    table(rows, M, lambda d: (d["flat"].startswith(("ask", "switch")), d["flat"]), "app (Swift)")
    table(rows, M, lambda d: port(d, labels=False), "port, without labels (1.6 rules)")
    if "--labels" in args:
        table(rows, M, lambda d: port(d), "port, with labels")
    if "--wrong" in args:
        for i, d in rows.items():
            asked, why = port(d, labels="--labels" in args)
            if asked and M[i]["kind"] == "flat":
                top = sorted(d["whole"].items(), key=lambda t: -t[1])[:6]
                print(f"多問 {i} {M[i]['group']} {why} {d['paper']} {top}")


if __name__ == "__main__":
    main()

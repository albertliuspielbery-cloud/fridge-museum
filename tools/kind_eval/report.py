#!/usr/bin/env python3
"""kind_eval step 3: scores of the no-depth 畫作／勞作 check on the public photos (numbers only, no photo needed).

  python3 tools/kind_eval/report.py <result files…> [--half tune|check] [--wrong]

Result files: the job log of a "Kind Eval" run (`gh api repos/…/actions/jobs/<id>/logs`, readable once the job is done);
its "R|…" lines are read, everything else is skipped. `manifest.tsv` (beside this file) says what each photo is.

Answers that are scored for every photo:
  1.6    the rules without labels (Swift's own answer when the log has it, else the port's)
  now    tools/kind_port/classify.py on the recorded numbers, with the labels: a rule can be tried here without a Mac
  Swift  what the compiled app code said on the Mac; "differs" lists photos where it isn't the port's answer
and for both captures:
  as 畫作   多問 = a 畫作 asked 「這張像是立體勞作嗎？」; 抓到 = a 勞作 asked it
  as 勞作   多問 = a 勞作 asked 「這張像是平面畫作嗎？」; 抓到 = a 畫作 asked it
Ids "syn/…" are the drawings compose.py laid on table surfaces (the drawing's half); --wrong lists the 多問.
"""
import collections
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "kind_port"))
import classify as K  # noqa: E402

TABLE = "on a table (made)"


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
        return dict(m, group=TABLE) if m else None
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


def swift(d, current="flat", labels=True):
    """The compiled app's answer: (asked, reason); nil when this log doesn't have it."""
    text = d.get(current if labels else current + "NoLabels")
    if text is None:
        return None
    what, _, reason = text.partition(" ")
    return what != "keep", reason


def pct(a, b):
    return f"{a}/{b} = {100 * a / b:.1f}%" if b else "—"


def table(rows, M, answer, title, current="flat"):
    print(f"\n== {title}")
    wrong, right = ("flat", "craft") if current == "flat" else ("craft", "flat")
    for kind, name in ((wrong, "多問"), (right, "抓到")):
        groups = collections.defaultdict(list)
        for i, d in rows.items():
            if M[i]["kind"] == kind:
                groups[M[i]["group"]].append(answer(d)[0])
        made = groups.pop(TABLE, None)
        everything = [a for v in groups.values() for a in v]
        who = "畫作" if kind == "flat" else "勞作"
        print(f"{who} {name}: {pct(sum(everything), len(everything))}   "
              + "  ".join(f"{g} {sum(v)}/{len(v)}" for g, v in sorted(groups.items())))
        if made:
            print(f"{who} {name}, {TABLE}: {pct(sum(made), len(made))}")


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
    with_depth = [i for i, d in rows.items() if d.get("depth")]
    if with_depth:  # a Portrait photo: Swift's answer is depth's
        print(f"left out, the file has a depth map: {with_depth}")
        rows = {i: d for i, d in rows.items() if i not in with_depth}
    print("paper: " + "; ".join(
        f"{k} " + str(dict(collections.Counter(d["paper"] for i, d in rows.items() if M[i]["kind"] == k)))
        for k in ("flat", "craft")))
    for current, name in (("flat", "captured as 畫作"), ("craft", "captured as 勞作")):
        table(rows, M, lambda d: swift(d, current, labels=False) or port(d, current, labels=False),
              f"{name}, 1.6 (no labels)", current)
        table(rows, M, lambda d: port(d, current), f"{name}, now (with labels)", current)
        has = {i: d for i, d in rows.items() if d.get(current + "NoLabels") is not None}
        if has:  # a log of the compiled code with labels
            bad = [(i, swift(d, current), port(d, current)) for i, d in has.items()
                   if swift(d, current) != port(d, current)]
            print(f"Swift = port on {len(has) - len(bad)} of {len(has)}")
            for i, s, p in bad[:20]:
                print(f"  differs {i}: Swift {s}, port {p}")
    if "--wrong" in args:
        print()
        for current, kind in (("flat", "flat"), ("craft", "craft")):
            for i, d in sorted(rows.items()):
                asked, why = port(d, current)
                if asked and M[i]["kind"] == kind:
                    top = sorted(d["whole"].items(), key=lambda t: -t[1])[:6]
                    print(f"多問 as {current}: {i} {M[i]['group']} {why} {d['paper']} {top}")


if __name__ == "__main__":
    main()

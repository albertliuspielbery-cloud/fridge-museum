#!/usr/bin/env python3
"""冰箱美術館 1.6：用實拍照片離線跑「畫作／勞作」判斷（Python 移植版，tools/kind_port/classify.py）。

輸入：一個資料夾，放 App 測試工具「匯出原始照片（含深度）」匯出的檔案——
  FridgeMuseum-<日期>-<時間>-<id>-original.heic（相機原樣的 HEIC，深度圖在 HEIC 的輔助影像裡）
  FridgeMuseum-<日期>-<時間>-<id>-capture.json（同一次匯出的 JSON：鏡頭、紙張外框、App 當時的判斷）
JSON 可以沒有；沒有時只看畫面中間（App 會用的紙張外框是 Vision／亮度偵測器找的，這裡跑不了）。

輸出：每張一列（結果：畫作／勞作／問勞作／問畫作、信心、理由、主要分數、App 當時的結果、深度自檢），
寫成 <資料夾>/kind_results.csv（Excel 可直接開）和 kind_results.md，表格也印在畫面上。
加 --labels labels.csv（兩欄：檔名, 正確答案（畫作／勞作））會算正確率、列出判錯的。

照片是孩子的作品：只放在自己的電腦，不要放進 repo。

用法：
  pip install numpy scipy pillow pillow-heif
  python3 tools/kind_port/run_real.py <資料夾> [--labels labels.csv] [--current flat|craft] [--preview] [--dump-xmp]
  python3 tools/kind_port/run_real.py --selftest      # 用程式產生的合成 HEIC 自我測試（不需要任何照片）
"""
import argparse
import csv
import json
import os
import struct
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import numpy as np  # noqa: E402
import classify as K  # noqa: E402
import heic_depth as HD  # noqa: E402
from port import DepthMap, quad_area  # noqa: E402

KIND_ZH = {"flat": "畫作", "craft": "勞作"}
ANSWERS = {"畫作": "flat", "平面": "flat", "畫": "flat", "flat": "flat", "drawing": "flat", "f": "flat",
           "勞作": "craft", "立體": "craft", "勞": "craft", "craft": "craft", "c": "craft"}
DEPTH_READER_MAX_EDGE = 1024          # DepthReader.maxEdge
FOV_TOLERANCE = 1.25                  # KindClassifier.fovTolerance


def key_of(name):
    """Matching key for a file / label name: lower-case stem without -original / -capture."""
    base = os.path.basename(name.strip())
    stem = base.rsplit(".", 1)[0] if "." in base else base
    for suffix in ("-original", "-capture"):
        if stem.lower().endswith(suffix):
            stem = stem[:-len(suffix)]
    return stem.lower()


def sidecar(path):
    """The export's JSON next to the HEIC (…-capture.json, or <stem>.json), or None. Raises ValueError (with the file's
    name) when it is there but can't be read."""
    folder, base = os.path.split(path)
    stem = base.rsplit(".", 1)[0]
    cands = []
    if stem.lower().endswith("-original"):
        cands.append(stem[:-len("-original")] + "-capture.json")
    cands.append(stem + ".json")
    for c in cands:
        p = os.path.join(folder, c)
        if os.path.exists(p):
            try:
                with open(p, encoding="utf-8-sig") as f:
                    js = json.load(f)
            except (OSError, UnicodeDecodeError, json.JSONDecodeError) as e:
                raise ValueError(f"{c} 讀不到：{e}") from e
            if not isinstance(js, dict):
                raise ValueError(f"{c} 不是 App 匯出的 JSON")
            return js
    return None


def _sidecar_or_none(path):
    try:
        return sidecar(path)
    except ValueError:
        return None


REPO = os.path.normcase(os.path.realpath(os.path.join(HERE, "..", "..")))
IS_REPO = all(os.path.exists(os.path.join(REPO, x)) for x in ("project.yml", "FridgeMuseum", "tools"))


def inside_repo(path):
    """True when `path` (a folder or an output prefix's folder) lies in this repository (when this script runs from its
    clone): the owner's photos and anything made from them (results, preview PNGs) must never land in the public repo."""
    if not IS_REPO:
        return False
    p = os.path.normcase(os.path.realpath(path))
    return p == REPO or p.startswith(REPO.rstrip(os.sep) + os.sep)


def quad_from_json(q):
    try:
        return [(float(q[k]["x"]), float(q[k]["y"])) for k in ("topLeft", "topRight", "bottomRight", "bottomLeft")]
    except (KeyError, TypeError, ValueError):
        return None


def is_convex(q):
    sign = 0.0
    for i in range(4):
        a, b, c = q[i], q[(i + 1) % 4], q[(i + 2) % 4]
        cross = (b[0] - a[0]) * (c[1] - b[1]) - (b[1] - a[1]) * (c[0] - b[0])
        if abs(cross) < 1e-9:
            return False
        if sign == 0:
            sign = cross
        elif (cross > 0) != (sign > 0):
            return False
    return True


def map_distance(dm):
    """KindScores.mapDistance: median of the 160 px map's readings as metres (5 cm … 10 m), else None."""
    m = dm.downsampled(K.MAP_EDGE)
    v = np.sort(m.d[np.isfinite(m.d) & (m.d > 0)])
    if len(v) < 40:
        return None
    med = float(v[min(len(v) - 1, int(len(v) * 0.5))])
    z = 1 / med if med > 0 else 0
    return z if 0.05 <= z <= 10 else None


def judge(read, js, current):
    """Runs the port like ImageProcessor.suggestKind (depth, then the photo's cues when depth needs them), with the
    paper outline and foreground cues the app recorded in its JSON. `read` None: no depth (only the cues, as the app).
    Returns (result, info)."""
    info = {"quad": None}
    if read is None:
        return _cues(dict(kind=None, conf=0.0, reason="noDepth", basis="nothing", s={}), js, current), info
    d = read.disparity
    h, w = d.shape
    dm = DepthMap(w, h, d.reshape(-1), low=(str(read.quality).lower() == "low")).downsampled(DEPTH_READER_MAX_EDGE)
    photo = (js or {}).get("photo") or {}
    f35 = read.exif.get("focal35mm") or photo.get("focal35mm")
    pw, ph = read.photo_size or (photo.get("pixelWidth"), photo.get("pixelHeight"))
    photo_focal = HD.photo_focal_over_long_side(f35, pw, ph)
    depth_focal = read.depth_focal or ((js or {}).get("capture") or {}).get("depthFocal")
    info["focal"] = photo_focal or depth_focal
    aligned = True
    if photo_focal and depth_focal:
        ratio = depth_focal / photo_focal
        info["fov"] = ratio
        aligned = 1 / FOV_TOLERANCE <= ratio <= FOV_TOLERANCE
    paper = (js or {}).get("paper")
    quad, trusted = None, True
    if paper and not paper.get("isGuess"):
        q = quad_from_json(paper.get("quad"))
        if q and is_convex(q):
            quad, trusted = q, paper.get("method") == "vision"
    info["quad"] = quad
    r = K.classify(dm, quad if aligned else None, trusted=trusted, focal=info["focal"])
    if not aligned:
        if quad is not None:
            r["s"]["fallback"] = f"fov x{info['fov']:.2f}"
        if r["kind"] is not None:
            r["conf"] = min(r["conf"], K.UNCERTAIN)
    r = _cues(dict(r, basis="depth"), js, current)
    info["mapDistance"] = map_distance(dm)
    info["size"] = (w, h)
    return r, info


def _cues(r, js, current):
    """The photo's cues (`KindClassifier.imageCues`) from the JSON's paper and foreground numbers, when the depth
    verdict needs them; `combine` as the app. (The app measures the foreground only where it can matter for the kind
    it judged against — `ImageProcessor.foregroundCues` — so a JSON from a 勞作 capture with no sheet has none.)"""
    paper = (js or {}).get("paper")
    if paper is None or not K.needs_image_cues(r):
        return r
    fg = ((js or {}).get("scores") or {}).get("foreground")
    pd = dict(method=paper.get("method", "none"), guess=bool(paper.get("isGuess")),
              area=0.0 if paper.get("isGuess") else float(paper.get("area") or 0), document=paper.get("document") is not None)
    f = None if fg is None else dict(
        area=fg.get("area", 0), fill=fg.get("fill", 0), sides=fg.get("touchedSides", 0), n=fg.get("instances", 0),
        iou=fg.get("iouWithQuad"), mid=fg.get("centralShare"), doc=fg.get("iouWithDocument"),
        quadFit=fg.get("quadFit"), quadAspect=fg.get("quadAspect"))
    # the app measures the foreground only where it can matter; its test tools export it always (`withAllCues`)
    if not ((pd["guess"] or pd["method"] == "detector") if current == "flat" else not pd["guess"]):
        f = None
    cues = K.image_cues(current, pd, f, labels=labels_of(js), empty_table=bool(r.get("s", {}).get("emptyTable")))
    final = K.combine(r, cues)
    if final is cues:
        return dict(cues, s=r.get("s", {}), depth=f"{r['kind'] or 'unsure'} ({r['reason']})")
    return r


def labels_of(js):
    """Vision's labels in the export ({name: score}), or None (exported before fix/kind-labels, or none to be had)."""
    listed = ((js or {}).get("scores") or {}).get("labels")
    if not isinstance(listed, list):
        return None
    return {str(x.get("name")): float(x.get("score") or 0) for x in listed if isinstance(x, dict)}


def labels_text(js, n=5):
    """"勞作 0.88 畫作 0.03：toy 0.88、blocks 0.86…" for the table."""
    labels = labels_of(js)
    if labels is None:
        return ""
    craft, flat = K.label_evidence(labels)
    top = sorted(labels.items(), key=lambda t: -t[1])[:n]
    return f"勞作 {craft:.2f} 畫作 {flat:.2f}：" + "、".join(f"{k} {v:.2f}" for k, v in top)


def outcome(r, current):
    """(結果 text, final kind or 'ask:<kind>', action) relative to the kind the photo was taken as."""
    a = K.action(r, current)
    if a == "switch":
        return KIND_ZH[r["kind"]], r["kind"], a
    if a == "suggest":
        return "問" + KIND_ZH[r["kind"]], "ask:" + r["kind"], a
    return KIND_ZH[current], current, a


def app_action_text(a, kind):
    return {"switch": f"switchTo {kind}", "suggest": f"ask {kind}", "keep": "keep"}[a]


def pct(v):
    return f"{v * 100:.1f}%" if isinstance(v, (int, float)) else "?"


def scores_text(r):
    s = r.get("s", {})
    parts = []
    if s.get("dist"):
        parts.append(f"{s['dist']:.2f}m")
    if "inl" in s:
        parts.append(f"桌{s['inl'] * 100:.0f}%")
    if s.get("measured"):
        parts.append(f"p50 {pct(s.get('p50'))} p98 {pct(s.get('p98'))}")
        parts.append(f"raised {pct(s.get('raised'))} high {pct(s.get('high'))} edge {pct(s.get('edge'))}")
        parts.append(f"obj {pct(s.get('obj'))} peak {pct(s.get('peak'))}" + (f" top {pct(s.get('tallest'))}" if s.get('tallest', 0) > s.get('peak', 0) else ""))
        if s.get("peakHeight"):
            parts.append(f"~{s['peakHeight'] * 100:.1f}cm")
    if s.get("objectTopHeight") is not None:
        parts.append(f"浮{s['objectTopHeight'] * 100:.1f}cm")
    if s.get("outlineLong") is not None:
        parts.append(f"外框{s['outlineLong'] * 100:.0f}x{s['outlineShort'] * 100:.0f}cm")
    if s.get("tableTopHeight") is not None:
        parts.append("桌面")
    if s.get("tableHeight") is not None:
        solid = "" if s.get("tableSolid") is None else f" 側面實心{s['tableSolid'] * 100:.0f}%"
        parts.append(f"桌子高{s['tableHeight'] * 100:.0f}cm {s['tableLong'] * 100:.0f}x{s['tableShort'] * 100:.0f}cm{solid}"
                     + ("（照片中間）" if s.get("tableInMiddle") else "") + ("，桌上沒有高的東西" if s.get("emptyTable") else ""))
    if s.get("fallback"):
        parts.append(f"外框退回({s['fallback']})")
    if s.get("cross"):
        parts.append(f"中間說{s['cross']}")
    if r.get("depth"):
        parts.append(f"深度:{r['depth']}")
    return " ".join(parts)


def self_check(read, info, js):
    """Does our reading of the depth match the app's (its JSON)? Size (orientation) and the map's median distance."""
    if not js:
        return ""
    sc = js.get("scores") or {}
    notes = []
    ds = sc.get("depthSize") or ""
    if "(" in ds:
        try:
            src = ds[ds.index("(") + 1:ds.index(")")].replace("x", "×").split("×")
            app_wh = (int(src[0]), int(src[1]))
            ours = (read.disparity.shape[1], read.disparity.shape[0])
            notes.append("尺寸一致" if app_wh == ours else f"尺寸不同 {ours[0]}x{ours[1]} / App {app_wh[0]}x{app_wh[1]}（方向？）")
        except (ValueError, IndexError):
            pass
    app_d, our_d = sc.get("mapDistance"), info.get("mapDistance")
    if isinstance(app_d, (int, float)) and our_d:
        diff = our_d / app_d - 1
        notes.append(f"距離一致 {our_d:.2f}m" if abs(diff) < 0.03 else f"距離不同 {our_d:.2f}m / App {app_d:.2f}m")
    return "；".join(notes)


def read_labels(path):
    for enc in ("utf-8-sig", "cp950", "latin-1"):
        try:
            with open(path, encoding=enc, newline="") as f:
                rows = list(csv.reader(f))
            break
        except UnicodeDecodeError:
            continue
    out = {}
    for row in rows:
        if len(row) < 2 or not row[0].strip():
            continue
        ans = ANSWERS.get(row[1].strip().lower()) or ANSWERS.get(row[1].strip())
        if ans is None:
            continue                     # header or an unknown answer
        out[key_of(row[0])] = ans
    return out


def grade(final, label):
    """'對' / '問對' / '多問' / '錯'."""
    if final.startswith("ask:"):
        return "問對" if final[4:] == label else "多問"
    return "對" if final == label else "錯"


def preview(path, read, quad, out_png):
    """A local picture to eyeball one file: the upright photo and its depth map side by side, the outline on both."""
    from PIL import Image, ImageDraw
    import pillow_heif
    photo = pillow_heif.open_heif(path).to_pillow().convert("RGB")
    if read.orientation_source.startswith("EXIF"):
        photo = Image.fromarray(HD.exif_upright(np.asarray(photo), read.exif.get("orientation", 1)).copy())
    d = read.disparity
    ok = d > 0
    lo, hi = (np.percentile(d[ok], 1), np.percentile(d[ok], 99)) if ok.any() else (0, 1)
    t = np.clip((d - lo) / max(1e-9, hi - lo), 0, 1)
    rgb = np.stack([t, 1 - np.abs(t - 0.5) * 2, 1 - t], -1)          # near = red, middle = green, far = blue
    rgb[~ok] = 0
    dimg = Image.fromarray((rgb * 255).astype(np.uint8))
    H = 480
    photo = photo.resize((max(1, round(photo.width * H / photo.height)), H))
    dimg = dimg.resize((max(1, round(dimg.width * H / dimg.height)), H), Image.NEAREST)
    canvas = Image.new("RGB", (photo.width + dimg.width + 8, H), "white")
    canvas.paste(photo, (0, 0))
    canvas.paste(dimg, (photo.width + 8, 0))
    if quad:
        dr = ImageDraw.Draw(canvas)
        for ox, im in ((0, photo), (photo.width + 8, dimg)):
            pts = [(ox + x * im.width, y * im.height) for x, y in quad]
            dr.line(pts + [pts[0]], fill=(255, 220, 0), width=3)
    canvas.save(out_png)


PHOTO_EXTS = (".heic", ".heif", ".jpg", ".jpeg")
FOLDER_ANSWERS = {"draw": "flat", "draws": "flat", "drawing": "flat", "drawings": "flat", "flat": "flat",
                  "畫作": "flat", "平面": "flat", "craft": "craft", "crafts": "craft", "勞作": "craft", "立體": "craft"}


def collect(folder):
    """The photos in `folder` and in its direct subfolders (relative names, sorted). A JPEG counts only with its
    export JSON (no depth is read from JPEGs: without the JSON there is nothing to judge)."""
    out = []
    for name in sorted(os.listdir(folder)):
        p = os.path.join(folder, name)
        if os.path.isdir(p) and not name.startswith("."):
            out += [os.path.join(name, f) for f in sorted(os.listdir(p)) if f.lower().endswith(PHOTO_EXTS)]
        elif name.lower().endswith(PHOTO_EXTS):
            out.append(name)
    return [f for f in out if not f.lower().endswith((".jpg", ".jpeg"))
            or _sidecar_or_none(os.path.join(folder, f)) is not None]


def app_matches(r, js):
    """Our verdict against the app's (its JSON: kind, reason, confidence, action with kindNow)."""
    now = js.get("kindNow", "flat")
    ours = app_action_text(K.action(r, now), r["kind"])
    same = (ours == js.get("action") and (r["kind"] or None) == (js.get("kind") or None)
            and r["reason"] == js.get("reason") and abs(r["conf"] - float(js.get("confidence") or 0)) < 0.005)
    if same:
        return "一致"
    return f"不同（這裡 {r['kind'] or 'unsure'} {r['conf']:.2f} {r['reason']} → {ours}）"


def run(folder, labels_path=None, current=None, out=None, want_preview=False, dump_xmp=False, quiet=False,
        answer_by_folder=False):
    """Judges every photo in `folder` (and its direct subfolders); writes the CSV / Markdown; returns the rows.
    `current`: the kind every photo was taken as; None = each JSON's kindNow (畫作 without a JSON)."""
    out = out or os.path.join(folder, "kind_results")
    for p, what in ((folder, "照片資料夾"), (os.path.dirname(os.path.abspath(out)), "輸出資料夾")):
        if inside_repo(p):
            raise SystemExit(f"{what} {p} 在 repo 裡面。照片和結果（含 --preview 的圖）不能放進公開 repo，"
                             f"請把資料夾放在 repo 外面（例如 C:\\Users\\Albert\\kind-photos）。")
    files = collect(folder)
    labels = read_labels(labels_path) if labels_path else {}
    if answer_by_folder:
        for name in files:
            sub = os.path.dirname(name)
            ans = FOLDER_ANSWERS.get(sub.lower()) or FOLDER_ANSWERS.get(sub)
            if ans:
                labels.setdefault(key_of(name), ans)
    rows = []
    for name in files:
        row = dict(檔名=name)
        try:
            _judge_file(folder, name, row, labels, current, out, want_preview, dump_xmp)
        except Exception as e:  # noqa: BLE001 — one bad file must not stop the batch
            row.update(結果="—", 理由="讀取失敗", 自檢=f"{type(e).__name__}: {e}")
        rows.append(row)
    write_outputs(rows, labels, out, quiet)
    return rows


def _judge_file(folder, name, row, labels, current, out, want_preview, dump_xmp):
    """One photo: fills `row` (see COLUMNS)."""
    path = os.path.join(folder, name)
    notes = []
    try:
        js = sidecar(path)
    except ValueError as e:
        js = None
        notes.append(str(e))
    cur = current or (js or {}).get("kindNow") or "flat"
    if cur not in ("flat", "craft"):
        cur = "flat"
    read, why = None, ""
    if name.lower().endswith((".heic", ".heif")):
        try:
            read = HD.read_depth(path)
        except (HD.HeifError, OSError, ValueError, struct.error) as e:
            why = str(e)
    else:
        why = "JPEG：這支工具不讀 JPEG 的深度"
    if dump_xmp:
        try:
            print(f"--- {name}\n{HD.describe(path)}\n")
        except Exception as e2:  # noqa: BLE001 — only a diagnostic
            print(f"--- {name}: {e2}")
    r, info = judge(read, js, cur)
    text, final, _ = outcome(r, cur)
    row.update(結果=text, 信心=f"{r['conf']:.2f}", 理由=r["reason"], 依據=r.get("basis", "depth"),
               外框=("—" if info["quad"] is None else
                     f"{(js.get('paper') or {}).get('method', '?')} {quad_area(info['quad']) * 100:.0f}%"),
               主要分數=scores_text(r), 標籤=labels_text(js), _final=final, _r=r)
    if read is not None:
        row.update(深度=f"{read.disparity.shape[1]}x{read.disparity.shape[0]} {read.accuracy or ''}".strip(),
                   自檢=self_check(read, info, js), 方向=read.orientation_source)
        if read.notes:
            row["自檢"] = "；".join([x for x in [row["自檢"]] + read.notes if x])
    else:
        row.update(深度="無", 自檢=f"沒有深度（{why}）" if why else "沒有深度")
        if js and (js.get("scores") or {}).get("hasDepth"):
            row["自檢"] += "；但 App 有讀到深度"
    if notes:
        row["自檢"] = "；".join([x for x in [row.get("自檢", "")] + notes if x])
    row["拍成"] = KIND_ZH[cur]
    if js and js.get("verdict"):
        now = js.get("kindNow", cur)
        r_app = r if now == cur else judge(read, js, now)[0]
        row["App"] = f"{js.get('kindNow', '?')}：{js.get('action', '')} ({js.get('reason', '')} {float(js.get('confidence') or 0):.2f})"
        row["一致"] = app_matches(r_app, js)
    lab = labels.get(key_of(name))
    if lab:
        row["正確答案"] = KIND_ZH[lab]
        row["對錯"] = grade(final, lab)
    if want_preview and read is not None:
        try:
            png = out + "-" + key_of(name) + ".png"
            preview(path, read, info["quad"], png)
            row["預覽"] = os.path.basename(png)
        except Exception as e:  # noqa: BLE001 — a preview is optional
            row["預覽"] = f"（失敗：{e}）"


COLUMNS = ["檔名", "拍成", "結果", "信心", "理由", "依據", "深度", "外框", "主要分數", "標籤", "App", "一致", "自檢", "方向",
           "正確答案", "對錯", "預覽"]
MD_COLUMNS = ["檔名", "拍成", "結果", "信心", "理由", "主要分數", "標籤", "App", "一致", "自檢", "正確答案", "對錯"]


def summary(rows, labels):
    graded = [r for r in rows if r.get("對錯")]
    if not labels:
        return []
    n = len(graded)
    cnt = {g: sum(1 for r in graded if r["對錯"] == g) for g in ("對", "問對", "多問", "錯")}
    lines = [f"有答案的照片：{n} 張（labels.csv 共 {len(labels)} 列）"]
    if n:
        lines.append(f"正確率：{cnt['對']}/{n} = {cnt['對'] / n * 100:.0f}%（自動切對或維持對）")
        lines.append(f"對或問對：{cnt['對'] + cnt['問對']}/{n} = {(cnt['對'] + cnt['問對']) / n * 100:.0f}%"
                     f"（問對 {cnt['問對']}、多問 {cnt['多問']}、錯 {cnt['錯']}）")
    nodepth = [r["檔名"] for r in rows if r.get("深度") == "無"]
    if nodepth:
        lines.append(f"沒有深度（只看照片線索）：{len(nodepth)} 張")
    missing = [k for k in labels if k not in {key_of(r["檔名"]) for r in rows}]
    if missing:
        lines.append("labels.csv 裡找不到照片的：" + "、".join(missing))
    bad = [r for r in graded if r["對錯"] in ("錯", "多問")]
    if bad:
        lines.append("")
        lines.append("判錯的：")
        for r in bad:
            lines.append(f"- {r['檔名']}：答案 {r['正確答案']}，結果 {r['結果']}（{r['理由']} {r.get('信心', '')}）{r.get('主要分數', '')}")
    return lines


def write_outputs(rows, labels, out, quiet=False):
    with open(out + ".csv", "w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(COLUMNS)
        for r in rows:
            w.writerow([r.get(c, "") for c in COLUMNS])
    md = ["| " + " | ".join(MD_COLUMNS) + " |", "|" + "---|" * len(MD_COLUMNS)]
    for r in rows:
        md.append("| " + " | ".join(str(r.get(c, "")).replace("|", "/") for c in MD_COLUMNS) + " |")
    summ = summary(rows, labels)
    text = "\n".join(md + ([""] + summ if summ else [])) + "\n"
    with open(out + ".md", "w", encoding="utf-8") as f:
        f.write(text)
    if not quiet:
        print(text)
        print(f"寫好了：{out}.csv、{out}.md")


# ---- self-test: synthetic HEICs (made here from the port's synthetic depth scenes; no photo of anyone)
def _synthetic_file(folder, stem, depth_map, quad, method, orientation=6, irot=None):
    """Writes <stem>-original.heic (the map quantized to 8 bits like the camera's, stored turned by `orientation` /
    `irot`) and <stem>-capture.json (as DiagnosticsExport writes it, with the float map's own verdict as the app's)."""
    from PIL import Image
    up = depth_map.d.reshape(depth_map.h, depth_map.w).astype(np.float64)
    ok = up > 0
    fmin, fmax = float(up[ok].min()), float(up[ok].max())
    codes = np.where(ok, np.round((up - fmin) / (fmax - fmin) * 254) + 1, 0).astype(np.uint8)
    imin, imax = 1, 255
    # store it the way the sensor sees it: undo the upright turn
    if irot is not None:
        stored = np.rot90(codes, k=-irot)
    else:
        stored = {1: codes, 3: np.rot90(codes, 2), 6: np.rot90(codes, k=1), 8: np.rot90(codes, k=-1)}[orientation]
    sh, sw = stored.shape
    yy, xx = np.mgrid[0:sh * 4, 0:sw * 4]
    photo = Image.fromarray(np.stack([(xx // 8) % 256, (yy // 8) % 256, np.full_like(xx, 128)], -1).astype(np.uint8))
    xmp = ('<x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">'
           '<rdf:Description rdf:about="" xmlns:apdi="http://ns.apple.com/pixeldatainfo/1.0/" '
           'xmlns:depthData="http://ns.apple.com/depthData/1.0/" apdi:NativeFormat="1751411059" '
           f'depthData:FloatMinValue="{fmin!r}" depthData:FloatMaxValue="{fmax!r}" '
           f'depthData:IntMinValue="{imin}" depthData:IntMaxValue="{imax}" depthData:Accuracy="relative" '
           'depthData:Filtered="true" depthData:Quality="high"/></rdf:RDF></x:xmpmeta>')
    tiff = HD.exif_tiff_bytes(orientation if irot is None else 1, 24, 6.86)
    path = os.path.join(folder, stem + "-original.heic")
    HD.write_heic(path, photo, stored, xmp, exif_tiff=tiff, photo_irot=irot)
    m = depth_map.downsampled(K.MAP_EDGE)
    js = dict(app="selftest (synthetic)", kindNow="flat", originalFile=os.path.basename(path),
              photo=dict(focal35mm=24, pixelWidth=photo.width, pixelHeight=photo.height,
                         orientation=orientation if irot is None else 1),
              scores=dict(depthSize=f"{m.w}×{m.h} ({depth_map.w}×{depth_map.h})", mapDistance=map_distance(depth_map)))
    if quad is not None:
        qd = dict(zip(("topLeft", "topRight", "bottomRight", "bottomLeft"), ({"x": x, "y": y} for x, y in quad)))
        js["paper"] = dict(method=method, isGuess=False, quad=qd, area=quad_area(quad))
    # the app's verdict on the float map: depth, then the photo's cues (none recorded here) as suggestKind does
    float_r = _cues(dict(K.classify(depth_map, quad, trusted=(method == "vision")), basis="depth"), js, "flat")
    act = K.action(float_r, "flat")
    js.update(kind=float_r["kind"], reason=float_r["reason"], confidence=float_r["conf"],
              action=app_action_text(act, float_r["kind"]), verdict=f"→ {float_r['kind']} {float_r['conf']:.2f}")
    with open(os.path.join(folder, stem + "-capture.json"), "w", encoding="utf-8") as f:
        json.dump(js, f, ensure_ascii=False, indent=2)
    return float_r


def selftest(verbose=True, keep=True):
    """Writes three synthetic HEICs (+ JSON, labels.csv) to a temporary folder, runs `run` on it and checks that each
    reads back (orientation, distance) and is judged like its float map. Returns the number of failures."""
    from synth import smap, box_from_above, coffee_table, quad as rq
    import shutil
    tmp = tempfile.mkdtemp(prefix="kind_selftest_")
    try:
        return _selftest(tmp, smap, box_from_above, coffee_table, rq, verbose)
    finally:
        if keep:
            print(f"(files in {tmp})")
        else:
            shutil.rmtree(tmp, ignore_errors=True)


def _selftest(tmp, smap, box_from_above, coffee_table, rq, verbose):
    cases = []
    box, box_q = box_from_above(0.30, 0.30, 0.18, 0.35)
    cases.append(("FridgeMuseum-20261230-120000-b0x1", box, box_q, "detector", dict(orientation=6), "craft"))
    table, table_q, _ = coffee_table(0.96, 0.28, 1.02)
    cases.append(("FridgeMuseum-20261230-120100-tab1", table, table_q, "detector", dict(irot=3), "flat"))
    sheet = smap(columns=120, rows=160, noise=0.003, table=lambda x, y: 1 / 0.35 + 1.5 * (y - 0.5))
    cases.append(("FridgeMuseum-20261230-120200-shee", sheet, rq(0.2, 0.2, 0.8, 0.8), "vision", dict(orientation=8), "flat"))
    floats = {}
    for stem, m, q, method, turn, _ in cases:
        floats[stem] = _synthetic_file(tmp, stem, m, q, method, **turn)
    with open(os.path.join(tmp, "labels.csv"), "w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(["檔名", "正確答案"])
        for stem, *_, ans in cases:
            w.writerow([stem + "-original.heic", KIND_ZH[ans]])
    rows = run(tmp, os.path.join(tmp, "labels.csv"), quiet=True)
    fails = 0
    for row in rows:
        stem = key_of(row["檔名"])
        want = next(c for c in cases if c[0].lower() == stem)
        f = floats[want[0]]
        ok = (row.get("一致") == "一致" and row.get("對錯") == "對" and row.get("自檢", "").startswith("尺寸一致")
              and "距離一致" in row.get("自檢", ""))
        if verbose or not ok:
            print(("ok   " if ok else "FAIL ") + f"{row['檔名']}: {row.get('結果')} {row.get('理由')} {row.get('信心')} "
                  f"(float map: {f['kind']} {f['reason']} {f['conf']:.2f}) · {row.get('自檢')} · {row.get('方向')}")
        fails += 0 if ok else 1
    with open(os.path.join(tmp, "kind_results.md"), encoding="utf-8") as fh:
        md = fh.read()
    ok = "正確率：3/3 = 100%" in md and len(rows) == len(cases)
    if verbose or not ok:
        print(("ok   " if ok else "FAIL ") + "labels.csv graded: "
              + (md.split("正確率：")[1].split("\n")[0] if "正確率：" in md else "?"))
    fails += 0 if ok else 1
    if verbose:
        print("selftest failures:", fails)
    return fails


def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(errors="replace")
    ap = argparse.ArgumentParser(description="冰箱美術館：用實拍 HEIC 離線跑畫作／勞作判斷（Python 移植版）")
    ap.add_argument("folder", nargs="?", help="放 HEIC（和 -capture.json）的資料夾")
    ap.add_argument("--labels", help="labels.csv：檔名, 正確答案（畫作／勞作）")
    ap.add_argument("--current", choices=("flat", "craft"), default=None,
                    help="當成每張都拍成這一種（flat＝畫作、craft＝勞作）來算「自動切／問」；不給就用每張 JSON 的 kindNow"
                         "（沒有 JSON 當畫作）")
    ap.add_argument("--out", help="輸出檔名（不含副檔名），預設 <資料夾>/kind_results")
    ap.add_argument("--preview", action="store_true", help="每張另存一張照片＋深度圖的 PNG（只在本機看）")
    ap.add_argument("--dump-xmp", action="store_true", help="印出深度圖的 XMP（讀不到深度範圍時用）")
    ap.add_argument("--answer-by-folder", action="store_true",
                    help="子資料夾的名稱就是正確答案（draw／畫作 → 畫作，craft／勞作 → 勞作）")
    ap.add_argument("--selftest", action="store_true", help="用合成 HEIC 自我測試")
    a = ap.parse_args()
    if a.selftest:
        sys.exit(1 if selftest() else 0)
    if not a.folder:
        ap.error("請給資料夾（或 --selftest）")
    run(a.folder, a.labels, a.current, a.out, a.preview, a.dump_xmp, answer_by_folder=a.answer_by_folder)


if __name__ == "__main__":
    main()

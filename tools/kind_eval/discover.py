#!/usr/bin/env python3
"""kind_eval step 0: what public photos are there? (runs on a GitHub runner, prints text only — no image is downloaded)

Prints candidates for the evaluation set of `tools/kind_eval` (see HANDOFF.md 第 4 節「1.7 標籤評估」):
  O|class|MID|val+|test+                      Open Images V7 classes whose name matches, human-verified positives
  I|class|set/id|license|title|other labels   images of the classes in OI_LIST (validation / test sets)
  K|category|files|subcats                    Wikimedia Commons categories
  F|category|pageid|WxH|mime|license|camera|title   their files (camera = EXIF make/model: a photo, not a scan)

Usage: python3 discover.py oi|commons [out.txt]
"""
import csv
import io
import json
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

UA = {"User-Agent": "kind-eval/1.0 (offline image-classifier evaluation)"}
OI = "https://storage.googleapis.com/openimages/"
CLASSES = OI + "v7/oidv7-class-descriptions.csv"
HUMAN = {"validation": OI + "v7/oidv7-val-annotations-human-imagelabels.csv",
         "test": OI + "v7/oidv7-test-annotations-human-imagelabels.csv"}
IMAGES = {"validation": OI + "2018_04/validation/validation-images-with-rotation.csv",
          "test": OI + "2018_04/test/test-images-with-rotation.csv"}
OI_MATCH = re.compile(r"\b(art|arts|draw|drawing|drawn|paint|painting|sketch|doodle|illustrat|color|coloring|crayon|"
                      r"watercolor|paper|origami|craft|handicraft|toy|toys|lego|block|blocks|clay|dough|play-doh|"
                      r"plasticine|pottery|ceramic|sculpture|statue|figurine|doll|puppet|plush|stuffed|teddy|lantern|"
                      r"jack-o|pumpkin|carving|cardboard|carton|box|model|ornament|decoration|wreath|pinwheel|kite|"
                      r"mask|crochet|knit|amigurumi|felt|yarn|pom|bead|puzzle|magnet|gingerbread|easter|snow|robot|"
                      r"handwriting|document|letter|calligraphy|notebook|book|poster|collage|sticker|whiteboard|"
                      r"blackboard|chalk|mandala|card|greeting|envelope|stationery)", re.I)
OI_LIST = ["Child art", "Drawing", "Sketch", "Coloring book", "Doodle", "Watercolor paint", "Origami", "Origami paper",
           "Art paper", "Construction paper", "Craft", "Creative arts", "Toy block", "Lego", "Stuffed toy", "Plush",
           "Teddy bear", "Doll", "Figurine", "Action figure", "Clay", "Play-doh", "Jack-o'-lantern", "Paper lantern",
           "Cardboard", "Amigurumi", "Puppet", "Gingerbread house", "Christmas ornament", "Easter egg", "Wooden block",
           "Educational toy", "Baby toys", "Construction set toy", "Toy vehicle", "Papier-mâché", "Pinwheel",
           "Paper product", "Pottery", "Handwriting", "Calligraphy", "Greeting card", "Notebook", "Scale model"]
SEEDS_FLAT = ["Child art", "Drawings by children", "Paintings by children", "Children drawing", "Heads with legs",
              "Crayon drawings", "Colored pencil drawings", "Coloured pencil drawings", "Finger painting",
              "Coloring books", "Doodles", "Sketchbooks", "Pencil drawings", "Felt-tip pen drawings", "Marker drawings",
              "Watercolor paintings", "Handmade greeting cards", "Collages", "Paper cutting", "Handprint art",
              "Children's paintings", "Children painting", "School drawings", "Letters to Santa Claus",
              "Drawings on paper", "Mandala drawings"]
SEEDS_CRAFT = ["Origami", "Paper craft", "Papercraft", "Paper models", "Paper flowers", "Paper lanterns",
               "Plasticine", "Play-Doh", "Modelling clay", "Clay animation figures", "Polymer clay", "Salt dough",
               "Lego", "Lego creations", "Lego MOCs", "Lego Duplo", "Toy blocks", "Wooden toy blocks", "Cardboard",
               "Cardboard art", "Cardboard sculptures", "Cardboard crafts", "Egg cartons", "Toys made of recycled materials",
               "Recycled art", "Handmade toys", "Homemade toys", "Handicrafts by children", "Jack-o'-lanterns",
               "Carved pumpkins", "Magnetic construction toys", "Geomag", "Magformers", "Magna-Tiles", "Hama beads",
               "Pom-poms", "Sock puppets", "Finger puppets", "Hand puppets", "Papier-mâché", "Pinwheels (toy)",
               "Paper planes", "Paper boats", "Easter eggs", "Gingerbread houses", "Pipe cleaners", "Dioramas",
               "Paper masks", "Felt toys", "Amigurumi", "Crocheted toys", "Stuffed toys", "Teddy bears", "Wooden toys",
               "K'Nex", "Kapla", "Chestnut animals", "Straw stars", "Ice cream stick crafts", "Snow globes",
               "Christmas crafts", "Nativity scenes made by children", "Robots made by children", "Toy houses",
               "Paper hats", "Paper dolls", "Scale models made of matchsticks", "Yarn crafts", "Rag dolls"]


def get(url, tries=8):
    for k in range(tries):
        wait = 3 * (k + 1)
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            if k == tries - 1 or e.code not in (429, 500, 502, 503, 504):
                raise
            after = e.headers.get("Retry-After", "")
            wait = max(wait, 20 * (k + 1), int(after) if after.isdigit() else 0) if e.code == 429 else wait
            print(f"#retry {k} HTTP {e.code}, waiting {wait} s")
        except Exception as e:  # noqa: BLE001
            if k == tries - 1:
                raise
            print(f"#retry {k} {type(e).__name__} {str(e)[:80]}")
        time.sleep(wait)


def clean(s):
    return re.sub(r"[|\s]+", " ", str(s or "")).strip()


def open_images(out):
    names = {}
    for row in csv.reader(io.StringIO(get(CLASSES).decode("utf-8"))):
        if len(row) >= 2 and row[0].startswith("/"):
            names[row[0]] = row[1]
    wanted = {m: n for m, n in names.items() if n in OI_LIST}
    print(f"#classes {len(names)}; listed {len(wanted)}: {sorted(wanted.values())}", file=out)
    counts, pos = {}, {}
    for part, url in HUMAN.items():
        text = get(url).decode("utf-8")
        head = None
        for row in csv.reader(io.StringIO(text)):
            if head is None:
                head = {k: i for i, k in enumerate(row)}
                continue
            if float(row[head["Confidence"]]) < 1:
                continue
            m, i = row[head["LabelName"]], row[head["ImageID"]]
            counts.setdefault(m, {}).setdefault(part, 0)
            counts[m][part] += 1
            pos.setdefault((part, i), set()).add(m)
    for m, c in sorted(counts.items(), key=lambda t: -sum(t[1].values())):
        n = names.get(m, "?")
        if OI_MATCH.search(n) and sum(c.values()) >= 8:
            print(f"O|{clean(n)}|{m}|{c.get('validation', 0)}|{c.get('test', 0)}", file=out)
    meta = {}
    for part, url in IMAGES.items():
        head = None
        for row in csv.reader(io.StringIO(get(url).decode("utf-8"))):
            if head is None:
                head = {k: i for i, k in enumerate(row)}
                print(f"#image columns {part}: {row}", file=out)
                continue
            i = row[head["ImageID"]]
            if pos.get((part, i), set()) & set(wanted):
                meta[(part, i)] = (row[head["License"]], row[head["Title"]], row[head.get("Rotation", 0)])
    for (part, i), labels in sorted(pos.items()):
        hit = labels & set(wanted)
        if not hit or (part, i) not in meta:
            continue
        lic, title, rot = meta[(part, i)]
        others = ",".join(sorted(clean(names.get(m, m)) for m in labels))
        print(f"I|{part[0]}/{i}|{clean(lic.replace('https://creativecommons.org/licenses/', 'cc:'))}|{rot}|"
              f"{clean(title)[:60]}|{others}", file=out)


def api(**q):
    q.update(format="json", formatversion="2", maxlag="5")
    url = "https://commons.wikimedia.org/w/api.php?" + urllib.parse.urlencode(q)
    for k in range(5):
        time.sleep(0.8)
        d = json.loads(get(url))
        if d.get("error", {}).get("code") == "maxlag":
            time.sleep(5)
            continue
        return d
    return {}


def camera(info):
    vals = {}
    for m in info.get("commonmetadata") or []:
        if m.get("name") in ("Make", "Model", "DateTimeOriginal"):
            vals[m["name"]] = clean(m.get("value"))
    make, model = vals.get("Make", ""), vals.get("Model", "")
    return (model if model.startswith(make) else f"{make} {model}").strip()


def files(category, limit=400):
    seen, cont = 0, {}
    while seen < limit:
        d = api(action="query", generator="categorymembers", gcmtitle="Category:" + category, gcmtype="file",
                gcmlimit="50", prop="imageinfo", iiprop="size|mime|extmetadata|commonmetadata",
                iiextmetadatafilter="LicenseShortName", **cont)
        for p in d.get("query", {}).get("pages", []):
            ii = (p.get("imageinfo") or [{}])[0]
            if ii.get("mime") not in ("image/jpeg", "image/png"):
                continue
            lic = (ii.get("extmetadata") or {}).get("LicenseShortName", {}).get("value", "")
            seen += 1
            yield p["pageid"], ii.get("width"), ii.get("height"), ii["mime"][6:], clean(lic), camera(ii), clean(p["title"][5:])
        cont = d.get("continue") or {}
        if not cont:
            return


def commons(out):
    done = set()
    for group, seeds in (("flat", SEEDS_FLAT), ("craft", SEEDS_CRAFT)):
        todo = [(s, 0) for s in seeds]
        while todo:
            cat, depth = todo.pop(0)
            if cat in done:
                continue
            done.add(cat)
            d = api(action="query", titles="Category:" + cat, prop="categoryinfo")
            info = (d.get("query", {}).get("pages") or [{}])[0].get("categoryinfo")
            if not info:
                print(f"K|{group}|{cat}|0|0|missing", file=out)
                continue
            subs = []
            if depth == 0 and info["subcats"]:
                s = api(action="query", list="categorymembers", cmtitle="Category:" + cat, cmtype="subcat", cmlimit="60")
                subs = [m["title"][9:] for m in s.get("query", {}).get("categorymembers", [])]
            print(f"K|{group}|{cat}|{info['files']}|{info['subcats']}|{'; '.join(subs)[:1500]}", file=out)
            for f in files(cat):
                print("F|" + clean(cat) + "|" + "|".join(str(v) for v in f), file=out)
            out.flush()


if __name__ == "__main__":
    what = sys.argv[1]
    sink = open(sys.argv[2], "w", encoding="utf-8") if len(sys.argv) > 2 else sys.stdout
    (open_images if what == "oi" else commons)(sink)
    sink.flush()

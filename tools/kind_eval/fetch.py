#!/usr/bin/env python3
"""kind_eval step 1: downloads the public photos of `manifest.tsv` into a temporary folder on the runner and writes the
list `kind-eval run` reads. Nothing is kept: the workflow deletes the folder when it is done (no photo goes into the
repo, an artifact or the log — only ids).

  python3 fetch.py <manifest.tsv> <out dir> <list.tsv> [--shard 0/3] [--groups kidscan,childart]

manifest.tsv (tab separated, one header line): id, kind (flat / craft), group, half (tune / check), license, title.
ids: `oi/<t|v>/<image id>` Open Images V7 (test / validation; images as hosted by CVDF, ≤ 1024 px long side);
`wc/<page id>` Wikimedia Commons (the camera's original file, as the app would get it; above MAX_PIXELS the 1920 px
thumbnail. Thumbnails are rendered on demand and rate-limited hard, originals are not).
"""
import argparse
import concurrent.futures
import json
import os
import time
import urllib.error
import urllib.parse
import urllib.request

UA = {"User-Agent": "kind-eval/1.0 (offline image-classifier evaluation)"}
OI = {"t": "test", "v": "validation"}
WIDTH = 1920
MAX_PIXELS = 30e6


def get(url, tries=7):
    for k in range(tries):
        wait = 2 * (k + 1)
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=90) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            if e.code == 429:
                after = e.headers.get("Retry-After", "")
                wait = max(15 * (k + 1), int(after) if after.isdigit() else 0)
            elif e.code in (403, 404) or k == tries - 1:
                raise
        except Exception:  # noqa: BLE001
            if k == tries - 1:
                raise
        time.sleep(wait)
    raise OSError("too many tries")


def read_manifest(path):
    rows = []
    with open(path, encoding="utf-8") as f:
        head = None
        for line in f:
            if line.startswith("#") or not line.strip():
                continue
            cells = line.rstrip("\n").split("\t")
            if head is None:
                head = cells
                continue
            rows.append(dict(zip(head, cells)))
    return rows


def commons_urls(pageids):
    urls = {}
    for k in range(0, len(pageids), 50):
        q = dict(action="query", format="json", formatversion="2", maxlag="5", prop="imageinfo", iiprop="url|size",
                 iiurlwidth=str(WIDTH), pageids="|".join(pageids[k:k + 50]))
        for _ in range(6):
            d = json.loads(get("https://commons.wikimedia.org/w/api.php?" + urllib.parse.urlencode(q)))
            if d.get("error", {}).get("code") != "maxlag":
                break
            time.sleep(5)
        for p in d.get("query", {}).get("pages", []):
            ii = (p.get("imageinfo") or [{}])[0]
            big = (ii.get("width") or 0) * (ii.get("height") or 0) > MAX_PIXELS
            urls[str(p.get("pageid"))] = (ii.get("thumburl") if big else None) or ii.get("url")
        time.sleep(0.5)
    return urls


def pages(ids, out):
    """Wikimedia Commons pages (compose.py's table surfaces)."""
    os.makedirs(out, exist_ok=True)
    for page, url in commons_urls(ids).items():
        try:
            with open(os.path.join(out, f"wc_{page}.jpg"), "wb") as f:
                f.write(get(url))
        except Exception as e:  # noqa: BLE001
            print(f"M|wc/{page}|{type(e).__name__}")
        time.sleep(0.5)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("manifest")
    ap.add_argument("out")
    ap.add_argument("listing")
    ap.add_argument("--shard", default="0/1")
    ap.add_argument("--groups", default="")
    a = ap.parse_args()
    out, listing = a.out, a.listing
    i, n = (int(v) for v in a.shard.split("/"))
    only = set(filter(None, a.groups.split(",")))
    rows = [r for r in read_manifest(a.manifest) if not only or r["group"] in only]
    rows = [r for k, r in enumerate(rows) if k % n == i]
    os.makedirs(out, exist_ok=True)
    commons = commons_urls([r["id"].split("/")[1] for r in rows if r["id"].startswith("wc/")])

    def one(r):
        source, *rest = r["id"].split("/")
        path = os.path.join(out, r["id"].replace("/", "_") + ".jpg")
        if source == "oi":
            url = f"https://open-images-dataset.s3.amazonaws.com/{OI[rest[0]]}/{rest[1]}.jpg"
        else:
            url = commons.get(rest[0])
        if not url:
            return r["id"], None, "no url"
        try:
            data = get(url)
        except Exception as e:  # noqa: BLE001
            return r["id"], None, f"{type(e).__name__} {getattr(e, 'code', '')}"
        with open(path, "wb") as f:
            f.write(data)
        if source == "wc":
            time.sleep(0.25)
        return r["id"], path, ""

    got, missing = {}, 0
    groups = ([r for r in rows if r["id"].startswith("oi/")], 8), ([r for r in rows if r["id"].startswith("wc/")], 2)
    for part, workers in groups:
        with concurrent.futures.ThreadPoolExecutor(workers) as pool:
            for k, (name, path, why) in enumerate(pool.map(one, part)):
                if path:
                    got[name] = path
                else:
                    missing += 1
                    print(f"M|{name}|{why}")
                if k % 50 == 49:
                    print(f"#{k + 1}/{len(part)}", flush=True)
    with open(listing, "w", encoding="utf-8") as f:
        for r in rows:
            if r["id"] in got:
                f.write(f"{r['id']}\t{got[r['id']]}\n")
    print(f"#fetched {len(got)} of {len(rows)} (shard {i}/{n}), missing {missing}")


if __name__ == "__main__":
    main()

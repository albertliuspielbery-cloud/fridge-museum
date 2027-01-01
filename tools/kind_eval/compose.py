#!/usr/bin/env python3
"""kind_eval step 1b: 「畫作放在桌上」 test photos, made on the runner from public scans and public table surfaces.

  python3 compose.py <manifest.tsv> <photo dir> <list.tsv>          (after fetch.py; needs pillow and numpy)

Every full-frame drawing of the groups in GROUPS is laid on a table surface as a phone would see it: turned, a little
perspective, 12–60 % of the photo, a faint paper shadow, uneven (often dim, warm) light, sensor noise, JPEG. Half of the
surfaces are pale (white paper on a white table: the case where no detector finds the sheet). Seeded by the photo's id, so
every run makes the same pictures. Appends "syn/<id> <tab> path" lines to the list; nothing leaves the temporary folder.
"""
import hashlib
import itertools
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from fetch import pages, read_manifest

GROUPS = ("kidscan", "childart", "drawnoctx")
# Wikimedia Commons page ids, looked at on contact.html: pale surfaces, then wood / dark ones
PALE = ["83490136", "77182474", "63931373", "41461622", "95084426", "12091590"]
OTHER = ["24919548", "24920527", "24920529", "104377474", "19280837", "24920538", "33641695", "47569583", "24920537",
         "22732155"]


def homography(src, dst):
    """Coefficients for Image.transform(PERSPECTIVE): maps output points `dst` back to input points `src`."""
    rows, rhs = [], []
    for (x, y), (u, v) in zip(dst, src):
        rows += [[x, y, 1, 0, 0, 0, -u * x, -u * y], [0, 0, 0, x, y, 1, -v * x, -v * y]]
        rhs += [u, v]
    return np.linalg.solve(np.array(rows, float), np.array(rhs, float))


def surface(img, size, rng):
    W, H = size
    img = img.convert("RGB")
    turn = int(rng.integers(0, 4)) * 90
    img = img.rotate(turn, expand=True)
    k = max(W / img.width, H / img.height) * rng.uniform(1.0, 1.5)
    img = img.resize((max(W, round(img.width * k)), max(H, round(img.height * k))), Image.LANCZOS)
    x, y = int(rng.integers(0, img.width - W + 1)), int(rng.integers(0, img.height - H + 1))
    return img.crop((x, y, x + W, y + H))


def compose(sheet, table, rng):
    W, H = (1200, 1600) if rng.random() < 0.75 else (1600, 1200)
    photo = surface(table, (W, H), rng)
    sheet = sheet.convert("RGB")
    w, h = sheet.size
    # the sheet's outline: `area` of the photo, turned, its far side shorter (tilted phone), corners a little off
    area = rng.uniform(0.12, 0.6)
    s = (area * W * H / (w * h)) ** 0.5
    s = min(s, 0.94 * W / w, 0.94 * H / h) if rng.random() < 0.9 else s
    a = np.deg2rad(rng.normal(0, 9))
    hw, hh = w * s / 2, h * s / 2
    far = 1 - abs(rng.normal(0, 0.09))
    pts = np.array([[-hw * far, -hh], [hw * far, -hh], [hw, hh], [-hw, hh]])
    pts = pts @ np.array([[np.cos(a), np.sin(a)], [-np.sin(a), np.cos(a)]])
    room = [max(8, (W - np.ptp(pts[:, 0])) / 2), max(8, (H - np.ptp(pts[:, 1])) / 2)]
    pts += [W / 2 + rng.uniform(-0.7, 0.7) * room[0], H / 2 + rng.uniform(-0.7, 0.7) * room[1]]
    pts += rng.normal(0, 0.006 * max(W, H), pts.shape)
    quad = [tuple(p) for p in pts]
    # 4 px of the sheet's own edge around it, so no black of "outside the picture" bleeds into its border
    px = np.pad(np.asarray(sheet), ((4, 4), (4, 4), (0, 0)), mode="edge")
    warped = Image.fromarray(px).transform(
        (W, H), Image.PERSPECTIVE, homography([(4, 4), (w + 4, 4), (w + 4, h + 4), (4, h + 4)], quad), Image.BICUBIC)
    mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(mask).polygon(quad, fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(0.8))
    shadow = Image.new("L", (W, H), 0)
    dx, dy = rng.uniform(-7, 7), rng.uniform(1, 8)
    ImageDraw.Draw(shadow).polygon([(x + dx, y + dy) for x, y in quad], fill=255)
    shadow = np.asarray(shadow.filter(ImageFilter.GaussianBlur(rng.uniform(3, 12))), float) / 255 * rng.uniform(0.08, 0.35)
    base = np.asarray(photo, float) * (1 - shadow[..., None])
    m = np.asarray(mask, float)[..., None] / 255
    paper = np.asarray(warped, float) * rng.uniform(0.86, 0.98)        # a scan's 255 white is no paper in a room
    out = base * (1 - m) + paper * m
    # light: a slope across the photo, exposure, a tint (warm lamps more often than cool ones), noise
    yy, xx = np.mgrid[0:H, 0:W]
    t = rng.uniform(0, 2 * np.pi)
    slope = ((xx / W - 0.5) * np.cos(t) + (yy / H - 0.5) * np.sin(t)) * rng.uniform(0, 0.45)
    light = (1 + slope) * rng.uniform(0.55, 1.0)
    tint = np.array([1, 1 - rng.uniform(-0.02, 0.10), 1 - rng.uniform(-0.05, 0.28)])
    out = out * light[..., None] * tint
    out = out + rng.normal(0, rng.uniform(1.5, 5), (H, W, 1)) + rng.normal(0, 1.5, (H, W, 3))
    img = Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))
    return img.filter(ImageFilter.GaussianBlur(rng.uniform(0.3, 1.1)))


def main():
    manifest, photos, listing = sys.argv[1:4]
    surfaces = os.path.join(photos, "surfaces")
    # taking turns, so both kinds are there when Commons gets slow (pages() stops after a while)
    pages([p for two in itertools.zip_longest(PALE, OTHER) for p in two if p], surfaces)
    tables = {}
    for p in PALE + OTHER:
        f = os.path.join(surfaces, f"wc_{p}.jpg")
        if os.path.exists(f):
            with Image.open(f) as im:
                im.draft("RGB", (2400, 2400))
                tables[p] = im.convert("RGB")
    pale, other = [p for p in PALE if p in tables], [p for p in OTHER if p in tables]
    print(f"#surfaces {len(pale)} pale, {len(other)} other")
    made = 0
    with open(listing, "a", encoding="utf-8") as f:
        for r in read_manifest(manifest):
            if r["group"] not in GROUPS or not (pale and other):
                continue
            path = os.path.join(photos, r["id"].replace("/", "_") + ".jpg")
            if not os.path.exists(path):
                continue
            rng = np.random.default_rng(int(hashlib.sha256(r["id"].encode()).hexdigest()[:12], 16))
            table = str(rng.choice(pale if rng.random() < 0.5 else other))
            try:
                with Image.open(path) as im:
                    im.draft("RGB", (1800, 1800))
                    sheet = im.convert("RGB")
                sheet.thumbnail((1800, 1800))
                out = os.path.join(photos, "syn_" + r["id"].replace("/", "_") + ".jpg")
                compose(sheet, tables[table], rng).save(out, quality=int(rng.integers(82, 94)))
            except (OSError, ValueError) as e:
                print(f"M|syn/{r['id']}|{type(e).__name__}")
                continue
            f.write(f"syn/{r['id']}\t{out}\n")
            print(f"S|syn/{r['id']}|{table}|{'pale' if table in pale else 'other'}")
            made += 1
    print(f"#composed {made}")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Subsets the two OFL CJK fonts to keep the app small.

Keeps: ASCII + Latin-1 + general/CJK punctuation + full-width forms, the 5,401 common Big5 hanzi (常用字),
Zhuyin, and every character used in the app's sources/string catalogs. Characters outside the subset
(rare names) fall back to the system font automatically (Core Text font cascade).
Chiron GoRound TC is a variable font (wght 200–900); we instance it to static 400 / 700.

Usage: python3 tools/subset_fonts.py <Huninn-Regular.ttf> <ChironGoRoundTC[wght].ttf> <out dir> <repo root>
       python3 tools/subset_fonts.py --punctuation <dir with the bundled .ttf files>
       (only redoes the punctuation on files this script already made, in place; nothing else changes)
"""
import copy
import glob
import os
import sys
from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer


MARKS = "，。、；："


def full_width_punctuation(font, chars=MARKS, advance=1000):
    """Taiwan's ，。、；： : a full em wide, the mark in the middle. Both source fonts draw them like that (within about
    12 units); this makes it exact, so running this script again gives the files in the repo.

    Up to 1.6 this step narrowed them to 540, because running text looked loose ("處理 ， 不會"). That was the missing
    half-width forms below, not the width: a text with a Chinese language (SwiftUI's `Text("…")`) came out at 540 + half
    an em, about right, and every `Text(String)` at 540 — two widths on one screen. Don't narrow them again; a line that
    gets too long is a line-break question (Theme.swift, CJKType)."""
    cmap = font.getBestCmap()
    glyf, hmtx = font["glyf"], font["hmtx"]
    for ch in chars:
        name = cmap.get(ord(ch))
        if not name:
            continue
        g = glyf[name]
        if g.isComposite() or g.numberOfContours <= 0:
            continue
        g.recalcBounds(glyf)
        width = g.xMax - g.xMin
        g.coordinates.translate((int(round((advance - width) / 2 - g.xMin)), 0))
        g.recalcBounds(glyf)
        hmtx[name] = (advance, g.xMin)


def half_width_forms(font, chars=MARKS + "！？"):
    """The same marks in the middle of half an em, as the font's half-width forms (GSUB `hwid`).

    How iOS sets a mark in a text that has a Chinese language (measured on 26.5 and 27.2): it takes the half-width form
    from the font and puts a quarter of an em on each side — one em in all. A mark without a half-width form keeps its
    own width and gets the two quarters as well: Chiron has none for ，。、 and Huninn none for ，；：！？, so those took an
    em and a half. Forms that are there can be drawn differently (Chiron's ；： sit lower than the full-width ones), so all
    of them get the full-width mark itself: with a language or without, the text looks the same (PunctuationWidthTests).
    PingFang has these forms, which is why only the bundled fonts showed it."""
    cmap = font.getBestCmap()
    glyf, hmtx, vmtx, gsub = font["glyf"], font["hmtx"], font["vmtx"], font["GSUB"].table
    lookups = {i for r in gsub.FeatureList.FeatureRecord if r.FeatureTag == "hwid" for i in r.Feature.LookupListIndex}
    tables = [getattr(t, "ExtSubTable", t) for i in sorted(lookups) for t in gsub.LookupList.Lookup[i].SubTable]
    forms = [t for t in tables if t.LookupType == 1]
    assert forms, "no hwid substitutions to add to"
    for ch in chars:
        name = cmap.get(ord(ch))
        if not name:
            continue
        em = hmtx[name][0]
        half = copy.deepcopy(glyf[name])
        half.coordinates.translate((-em // 4, 0))
        half.recalcBounds(glyf)
        assert half.xMin >= 0 and half.xMax <= em // 2, f"{ch} doesn't fit half an em"
        now = next((t.mapping[name] for t in forms if name in t.mapping), None)
        if now and hmtx[now][0] == em // 2 and glyf[now].coordinates == half.coordinates:
            continue   # done by an earlier run
        new = name + ".half"
        font.setGlyphOrder(font.getGlyphOrder() + [new])
        glyf[new] = half
        hmtx[new] = (em // 2, half.xMin)
        vmtx[new] = vmtx[name]
        for t in forms:
            t.mapping.pop(name, None)
        forms[0].mapping[name] = new


if sys.argv[1:2] == ["--punctuation"]:
    for path in sorted(glob.glob(os.path.join(sys.argv[2], "*.ttf"))):
        f = TTFont(path, recalcTimestamp=False)
        full_width_punctuation(f)
        half_width_forms(f)
        f.save(path)
        print(f"{os.path.basename(path)}: {MARKS} full width, with half-width forms")
    sys.exit()

huninn, chiron, out, repo = sys.argv[1:5]

chars = set(chr(c) for c in range(0x20, 0x7F))
chars |= set(chr(c) for c in range(0xA0, 0x100))
for lo, hi in [(0x2000, 0x206F), (0x2190, 0x21FF), (0x2460, 0x24FF), (0x25A0, 0x25FF), (0x2600, 0x26FF),
               (0x3000, 0x303F), (0x3100, 0x312F), (0xFF00, 0xFFEF)]:
    chars |= set(chr(c) for c in range(lo, hi + 1))
for hi in range(0xA4, 0xC7):          # Big5 level-1 hanzi: A440–C67E
    for lo in list(range(0x40, 0x7F)) + list(range(0xA1, 0xFF)):
        if (hi, lo) < (0xA4, 0x40) or (hi, lo) > (0xC6, 0x7E):
            continue
        try:
            chars.add(bytes([hi, lo]).decode("big5"))
        except UnicodeDecodeError:
            pass
for root, _, files in os.walk(os.path.join(repo, "FridgeMuseum")):
    for f in files:
        if f.endswith((".swift", ".xcstrings", ".md")):
            with open(os.path.join(root, f), encoding="utf-8") as fh:
                chars |= set(fh.read())
text = "".join(sorted(c for c in chars if c.isprintable()))


def run(font, dst):
    opts = subset.Options()
    opts.layout_features = ["*"]
    opts.name_IDs = ["*"]
    opts.name_languages = ["*"]
    opts.notdef_outline = True
    opts.glyph_names = False
    opts.hinting = False
    sub = subset.Subsetter(opts)
    sub.populate(text=text)
    sub.subset(font)
    full_width_punctuation(font)
    half_width_forms(font)
    font.save(dst)
    print(f"{os.path.basename(dst)}: {os.path.getsize(dst) / 1e6:.2f} MB")


os.makedirs(out, exist_ok=True)
run(TTFont(huninn), os.path.join(out, "Huninn-Regular.ttf"))
for wght, style in [(400, "Regular"), (700, "Bold")]:
    f = instancer.instantiateVariableFont(TTFont(chiron), {"wght": wght}, updateFontNames=True)
    name = f["name"]
    family, ps = "Chiron GoRound TC", f"ChironGoRoundTC-{style}"
    for rec in list(name.names):
        if rec.nameID in (1, 16):
            rec.string = family
        elif rec.nameID in (2, 17):
            rec.string = style
        elif rec.nameID == 4:
            rec.string = f"{family} {style}"
        elif rec.nameID == 6:
            rec.string = ps
    f["OS/2"].usWeightClass = wght
    f["OS/2"].fsSelection = (f["OS/2"].fsSelection & ~0b1100001) | (0b100000 if wght == 700 else 0b1000000)
    f["head"].macStyle = 1 if wght == 700 else 0
    run(f, os.path.join(out, f"ChironGoRoundTC-{style}.ttf"))

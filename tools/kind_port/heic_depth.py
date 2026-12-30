"""Reads what iOS stores in a camera HEIC for the 1.5 depth check: the depth (disparity) map — an auxiliary image of the
primary photo, written by AVCapturePhoto.fileDataRepresentation() with embedsDepthDataInPhoto (CameraController) and
read back in the app by ImageIO + AVDepthData (DepthReader) — and the camera facts (EXIF orientation, focal lengths).
Used by tools/kind_port/run_real.py; also writes synthetic test files (write_heic). Pure Python for the container
(ISO BMFF / HEIF boxes); pillow-heif (libheif) only decodes the HEVC pixels. Nothing here leaves the computer.

How the app's camera files look (Apple's layout, read here without assuming more than needed):
- the primary item (often a 'grid' of HEVC tiles) with EXIF (an 'Exif' item, cdsc → primary) and/or irot / imir;
- an auxiliary image item (iref 'auxl' → primary) whose auxC type names depth (MPEG "urn:mpeg:hevc:2015:auxid:2"; any
  type containing "depth" / "disparity" is accepted), stored as a monochrome HEVC image in the SENSOR orientation (the
  app turns it upright with the photo's orientation: DepthReader.read → applyingExifOrientation);
- its own XMP (a 'mime' item application/rdf+xml, cdsc → the depth item) with how the integers map back to floats:
  Float/Int Min/Max values and the native pixel format (disparity 'hdis'/'fdis' or depth 'hdep'/'fdep'), plus the
  depth camera's calibration (intrinsic matrix, reference size) when Apple writes it.
The exact XMP names are matched by local name in any namespace; when the float range isn't found, the file is
reported (run_real.py --dump-xmp prints the XMP) instead of guessing.
Checked on real files (12/30, iPhone 16 Pro at 1×, the owner's exports — not in the repo): the primary is a 'grid' with
irot 3; the depth is item "urn:mpeg:hevc:2015:auxid:2", 768 × 576, 8-bit, with its OWN irot 3 (libheif applies it);
its XMP has NativeFormat 'hdis', Float/Int Min/Max, Accuracy relative, Filtered, Quality, IntrinsicMatrix (+ reference
size) — the map's size, median distance, field-of-view ratio (×1.07) and the verdicts came out exactly as the app's.
There is also an HDR gain-map auxiliary image (urn:com:apple:photo:2020:aux:hdrgainmap), ignored."""
import io
import math
import re
import struct
import xml.etree.ElementTree as ET

import numpy as np

DEPTH_URNS = ("urn:mpeg:hevc:2015:auxid:2", "urn:mpeg:mpegB:cicp:systems:auxiliary:depth")
# CoreVideo four-character codes as numbers (apdi NativeFormat is written as a decimal number)
FOURCC = {"hdis": 0x68646973, "fdis": 0x66646973, "hdep": 0x68646570, "fdep": 0x66646570}


class HeifError(Exception):
    pass


def _boxes(data, start, end):
    """(type, payload_start, box_end) for each box in data[start:end]."""
    p = start
    while p + 8 <= end:
        size, = struct.unpack_from(">I", data, p)
        typ = data[p + 4:p + 8].decode("latin-1")
        head = 8
        if size == 1:
            size, = struct.unpack_from(">Q", data, p + 8)
            head = 16
        elif size == 0:
            size = end - p
        if size < head or p + size > end:
            raise HeifError(f"bad box '{typ}' at {p}")
        yield typ, p + head, p + size
        p += size


def _cstring(data, p, end):
    q = data.find(b"\0", p, end)
    if q < 0:
        return data[p:end].decode("utf-8", "replace"), end
    return data[p:q].decode("utf-8", "replace"), q + 1


def _uint(data, p, n):
    if n == 0:
        return 0
    return int.from_bytes(data[p:p + n], "big")


class Heif:
    """The items of a HEIF file: types, locations, references, properties (ipma order)."""

    def __init__(self, data):
        self.data = data
        self.items = {}      # id -> dict(type, name, content_type, hidden)
        self.locs = {}       # id -> (method, [(offset, length)])
        self.refs = []       # (type, from, [to])
        self.props = []      # [(type, value)], 1-based in ipma
        self.assoc = {}      # id -> [(index, essential)]
        self.primary = None
        self.idat = b""
        meta = None
        for typ, a, b in _boxes(data, 0, len(data)):
            if typ == "meta":
                meta = (a, b)
        if meta is None:
            raise HeifError("no 'meta' box (not a HEIF file?)")
        for typ, a, b in _boxes(data, meta[0] + 4, meta[1]):
            if typ == "pitm":
                v = data[a]
                self.primary = _uint(data, a + 4, 2 if v == 0 else 4)
            elif typ == "iinf":
                self._iinf(a, b)
            elif typ == "iloc":
                self._iloc(a, b)
            elif typ == "iref":
                self._iref(a, b)
            elif typ == "iprp":
                self._iprp(a, b)
            elif typ == "idat":
                self.idat = data[a:b]

    def _iinf(self, a, b):
        d = self.data
        v = d[a]
        p = a + 4 + (2 if v == 0 else 4)
        for typ, x, y in _boxes(d, p, b):
            if typ != "infe":
                continue
            ver, flags = d[x], _uint(d, x + 1, 3)
            if ver < 2:
                continue
            q = x + 4
            iid = _uint(d, q, 2 if ver == 2 else 4)
            q += 2 if ver == 2 else 4
            q += 2                                   # protection index
            itype = d[q:q + 4].decode("latin-1")
            q += 4
            name, q = _cstring(d, q, y)
            ctype = None
            if itype == "mime":
                ctype, q = _cstring(d, q, y)
            self.items[iid] = dict(type=itype, name=name, content_type=ctype, hidden=bool(flags & 1))

    def _iloc(self, a, b):
        d = self.data
        v = d[a]
        p = a + 4
        off_size, len_size = d[p] >> 4, d[p] & 15
        base_size, idx_size = d[p + 1] >> 4, (d[p + 1] & 15 if v in (1, 2) else 0)
        p += 2
        n = _uint(d, p, 2 if v < 2 else 4)
        p += 2 if v < 2 else 4
        for _ in range(n):
            iid = _uint(d, p, 2 if v < 2 else 4)
            p += 2 if v < 2 else 4
            method = 0
            if v in (1, 2):
                method = _uint(d, p, 2) & 15
                p += 2
            p += 2                                   # data reference index
            base = _uint(d, p, base_size)
            p += base_size
            ext = _uint(d, p, 2)
            p += 2
            extents = []
            for _ in range(ext):
                p += idx_size
                off = _uint(d, p, off_size)
                p += off_size
                ln = _uint(d, p, len_size)
                p += len_size
                extents.append((base + off, ln))
            self.locs[iid] = (method, extents)

    def _iref(self, a, b):
        d = self.data
        v = d[a]
        w = 2 if v == 0 else 4
        for typ, x, y in _boxes(d, a + 4, b):
            frm = _uint(d, x, w)
            cnt = _uint(d, x + w, 2)
            to = [_uint(d, x + w + 2 + i * w, w) for i in range(cnt)]
            self.refs.append((typ, frm, to))

    def _iprp(self, a, b):
        d = self.data
        for typ, x, y in _boxes(d, a, b):
            if typ == "ipco":
                for ptyp, px, py in _boxes(d, x, y):
                    self.props.append((ptyp, self._prop(ptyp, px, py)))
            elif typ == "ipma":
                v, flags = d[x], _uint(d, x + 1, 3)
                p = x + 4
                n = _uint(d, p, 4)
                p += 4
                for _ in range(n):
                    iid = _uint(d, p, 2 if v < 1 else 4)
                    p += 2 if v < 1 else 4
                    cnt = d[p]
                    p += 1
                    lst = []
                    for _ in range(cnt):
                        if flags & 1:
                            raw = _uint(d, p, 2)
                            p += 2
                            lst.append((raw & 0x7FFF, bool(raw & 0x8000)))
                        else:
                            raw = d[p]
                            p += 1
                            lst.append((raw & 0x7F, bool(raw & 0x80)))
                    self.assoc.setdefault(iid, []).extend(lst)

    def _prop(self, typ, a, b):
        d = self.data
        if typ == "ispe":
            return struct.unpack_from(">II", d, a + 4)
        if typ == "irot":
            return d[a] & 3
        if typ == "imir":
            return d[a] & 1
        if typ == "auxC":
            urn, q = _cstring(d, a + 4, b)
            return dict(urn=urn, subtype=d[q:b])
        if typ == "pixi":
            n = d[a + 4]
            return list(d[a + 5:a + 5 + n])
        if typ == "clap":
            wn, wd, hn, hd = struct.unpack_from(">IIII", d, a)
            return dict(w=wn / max(1, wd), h=hn / max(1, hd), raw=d[a:b])
        return d[a:b]                                # hvcC and anything else: raw payload

    # ---- queries
    def item_props(self, iid):
        """[(type, value)] in ipma order."""
        out = []
        for idx, _ in self.assoc.get(iid, []):
            if 1 <= idx <= len(self.props):
                out.append(self.props[idx - 1])
        return out

    def prop(self, iid, typ):
        for t, v in self.item_props(iid):
            if t == typ:
                return v
        return None

    def item_data(self, iid):
        method, extents = self.locs[iid]
        src = self.data if method == 0 else self.idat
        return b"".join(src[o:o + n] for o, n in extents)

    def refs_from(self, typ, frm):
        return [t for (ty, f, to) in self.refs if ty == typ and f == frm for t in to]

    def refs_to(self, typ, to_id):
        return [f for (ty, f, to) in self.refs if ty == typ and to_id in to]

    def transforms(self, iid):
        """The item's irot / imir in ipma order: [('irot', quarter turns anticlockwise) / ('imir', axis)]."""
        return [(t, v) for t, v in self.item_props(iid) if t in ("irot", "imir")]

    def aux_items(self, master):
        """[(id, urn)] of the auxiliary images of `master`."""
        out = []
        for iid in self.refs_to("auxl", master):
            c = self.prop(iid, "auxC")
            out.append((iid, c["urn"] if c else ""))
        return out

    def depth_item(self):
        """(id, urn) of the primary's depth / disparity auxiliary image, or None."""
        for iid, urn in self.aux_items(self.primary):
            low = urn.lower()
            if urn in DEPTH_URNS or "depth" in low or "disparity" in low:
                return iid, urn
        return None

    def xmp_for(self, iid):
        """The XMP packets describing item `iid` (mime items, cdsc → it)."""
        out = []
        for m in self.refs_to("cdsc", iid):
            it = self.items.get(m, {})
            if it.get("type") == "mime" and "rdf+xml" in (it.get("content_type") or ""):
                out.append(self.item_data(m).decode("utf-8", "replace"))
        return out

    def exif(self):
        """The primary's EXIF TIFF bytes (from 'Exif' items, cdsc → primary), or None."""
        for m in self.refs_to("cdsc", self.primary):
            if self.items.get(m, {}).get("type") == "Exif":
                raw = self.item_data(m)
                if len(raw) < 4:
                    continue
                off, = struct.unpack_from(">I", raw, 0)
                return raw[4 + off:]
        return None


# ---- XMP
def xmp_values(packets):
    """Every element / attribute in the XMP packets by local name → text (lists for rdf:Seq / rdf:Bag)."""
    out = {}
    for pkt in packets:
        s = pkt[pkt.find("<"):] if "<" in pkt else pkt
        s = re.sub(r"<\?xpacket[^>]*\?>", "", s)
        try:
            root = ET.fromstring(s)
        except ET.ParseError:
            continue
        for el in root.iter():
            for k, v in el.attrib.items():
                out.setdefault(k.split("}")[-1], v)
            name = el.tag.split("}")[-1]
            lis = [li.text.strip() for li in el.iter() if li.tag.split("}")[-1] == "li" and li.text]
            if lis and name not in ("Seq", "Bag", "Alt", "li"):
                out.setdefault(name, lis)
            elif el.text and el.text.strip() and name not in ("li",):
                out.setdefault(name, el.text.strip())
    return out


def _num(v):
    try:
        return float(v)
    except (TypeError, ValueError):
        return None


def _native_format(v):
    """apdi NativeFormat as a four-character code: a decimal number, or the code itself."""
    if v is None:
        return None
    n = _num(v)
    if n is not None:
        n = int(n)
        try:
            return n.to_bytes(4, "big").decode("latin-1")
        except OverflowError:
            return None
    return str(v)[:4]


# ---- EXIF
def exif_facts(tiff):
    """Orientation, focal lengths, lens, make / model from EXIF TIFF bytes (PIL's parser)."""
    from PIL import Image
    facts = dict(orientation=1)
    if not tiff:
        return facts
    ex = Image.Exif()
    try:
        ex.load(b"Exif\x00\x00" + tiff if not tiff.startswith(b"Exif") else tiff)
    except Exception:  # noqa: BLE001 — a broken EXIF just means no facts
        return facts
    facts["orientation"] = int(ex.get(0x0112, 1) or 1)
    facts["make"] = ex.get(0x010F)
    facts["model"] = ex.get(0x0110)
    try:
        sub = ex.get_ifd(0x8769)
    except Exception:  # noqa: BLE001
        sub = {}
    f35 = sub.get(0xA405)
    facts["focal35mm"] = float(f35) if f35 else None
    fl = sub.get(0x920A)
    facts["focalLength"] = float(fl) if fl else None
    facts["lensModel"] = sub.get(0xA434)
    return facts


# ---- pixels
def _decode_with_pillow_heif(path, depth_id, depth_size):
    """The depth item's pixels as a numpy array (stored orientation, plus its own irot/imir as libheif applies them)
    and its bit depth, through pillow-heif: its depth-image list, else its auxiliary images by type."""
    import pillow_heif
    pillow_heif.options.DEPTH_IMAGES = True
    if hasattr(pillow_heif.options, "AUX_IMAGES"):
        pillow_heif.options.AUX_IMAGES = True
    hf = pillow_heif.open_heif(path, convert_hdr_to_8bit=False)
    img = next((im for im in hf if im.info.get("primary")), hf[0])
    cands = list(img.info.get("depth_images") or [])
    if not cands and img.info.get("aux"):
        for urn, ids in img.info["aux"].items():
            low = urn.lower()
            if urn in DEPTH_URNS or "depth" in low or "disparity" in low:
                cands += [img.get_aux_image(i) for i in ids]
    if not cands:
        return None
    pick = cands[0]
    for c in cands:
        if depth_size and tuple(c.size) in (tuple(depth_size), tuple(depth_size[::-1])):
            pick = c
            break
    pim = pick.to_pillow()
    arr = np.asarray(pim)
    if arr.ndim == 3:
        arr = arr[..., 0]
    bits = 16 if arr.dtype == np.uint16 else 8
    if bits == 16 and pim.mode.startswith("I;16"):
        # pillow-heif scales >8-bit samples up to 16 bits: find the stored bit depth from the largest value
        bits = int(pick.info.get("bit_depth", 16)) if hasattr(pick, "info") else 16
    return arr, bits


def _apply(arr, ops):
    """Applies HEIF transforms (irot: quarter turns anticlockwise; imir: 0 = mirror about the vertical axis)."""
    for t, v in ops:
        if t == "irot":
            arr = np.rot90(arr, k=v)
        elif t == "imir":
            arr = arr[:, ::-1] if v == 0 else arr[::-1, :]
    return arr


def exif_upright(arr, orientation):
    """Turns a stored array upright by EXIF orientation 1…8 (as ImageOps.exif_transpose / ImageIO do)."""
    o = orientation
    if o == 2:
        return arr[:, ::-1]
    if o == 3:
        return arr[::-1, ::-1]
    if o == 4:
        return arr[::-1, :]
    if o == 5:
        return arr.T
    if o == 6:
        return np.rot90(arr, k=-1)
    if o == 7:
        return arr[::-1, ::-1].T
    if o == 8:
        return np.rot90(arr, k=1)
    return arr


class DepthRead:
    """Everything run_real.py needs from one file (None fields: not found)."""

    def __init__(self):
        self.disparity = None        # float32 (rows, cols), upright, 1/metres when metric, 0 = no reading
        self.stored_size = None      # (w, h) as stored
        self.photo_size = None       # (w, h) upright
        self.urn = None
        self.native = None           # 'hdis' / 'fdis' / 'hdep' / 'fdep'
        self.float_range = None      # (min, max)
        self.int_range = None
        self.accuracy = None
        self.filtered = None
        self.quality = None
        self.depth_focal = None      # focal / long side of the depth camera's reference frame (calibration)
        self.exif = {}
        self.orientation_source = ""
        self.notes = []
        self.xmp = []


def read_depth(path):
    """Reads one HEIC: the upright disparity map and the camera facts (see DepthRead). Raises HeifError when the file
    has no depth or its integers can't be turned back into floats."""
    with open(path, "rb") as f:
        data = f.read()
    h = Heif(data)
    r = DepthRead()
    r.exif = exif_facts(h.exif())
    if h.primary is None:
        raise HeifError("no primary item")
    ispe = h.prop(h.primary, "ispe")
    clap = h.prop(h.primary, "clap")
    if ispe and clap:
        ispe = (round(clap["w"]), round(clap["h"]))
    found = h.depth_item()
    if found is None:
        kinds = ", ".join(u or "?" for _, u in h.aux_items(h.primary)) or "none"
        raise HeifError(f"no depth image (auxiliary images: {kinds})")
    did, r.urn = found
    dsize = h.prop(did, "ispe")
    r.xmp = h.xmp_for(did)
    xv = xmp_values(r.xmp)
    dec = _decode_with_pillow_heif(path, did, dsize)
    if dec is None:
        raise HeifError("pillow-heif found no depth / auxiliary image to decode (update pillow-heif?)")
    raw, bits = dec
    r.stored_size = (raw.shape[1], raw.shape[0])

    # integers → floats
    fmin, fmax = _num(xv.get("FloatMinValue")), _num(xv.get("FloatMaxValue"))
    imin, imax = _num(xv.get("IntMinValue")), _num(xv.get("IntMaxValue"))
    r.native = _native_format(xv.get("NativeFormat"))
    r.accuracy, r.filtered, r.quality = xv.get("Accuracy"), xv.get("Filtered"), xv.get("Quality")
    if fmin is None or fmax is None:
        raise HeifError("the depth image's XMP has no FloatMinValue / FloatMaxValue (run with --dump-xmp)")
    if imin is None:
        imin = 0.0
    if imax is None:
        imax = float((1 << bits) - 1)
    if imax <= imin:
        raise HeifError(f"odd integer range {imin}…{imax}")
    r.float_range, r.int_range = (fmin, fmax), (imin, imax)
    vals = fmin + (raw.astype(np.float64) - imin) / (imax - imin) * (fmax - fmin)
    vals = np.where(raw < imin, 0.0, vals)          # below the integer range: no reading
    if r.native in ("hdep", "fdep"):
        with np.errstate(divide="ignore"):
            vals = np.where(vals > 0, 1.0 / vals, 0.0)
        r.notes.append("stored as depth (m), turned into disparity")
    elif r.native not in (None, "hdis", "fdis"):
        r.notes.append(f"native format {r.native!r} — read as disparity")
    vals = np.where(np.isfinite(vals) & (vals > 0), vals, 0.0).astype(np.float32)

    # upright: libheif applied the depth item's own irot / imir; otherwise the photo's turn applies (HEIF transforms on
    # the primary, else its EXIF orientation), as the app does (DepthReader: applyingExifOrientation)
    own, prim = h.transforms(did), h.transforms(h.primary)
    if own:
        r.orientation_source = "depth item's own irot/imir"
    elif prim:
        vals = _apply(vals, prim)
        r.orientation_source = "photo irot/imir " + " ".join(f"{t}={v}" for t, v in prim)
    else:
        vals = exif_upright(vals, r.exif.get("orientation", 1))
        r.orientation_source = f"EXIF orientation {r.exif.get('orientation', 1)}"
    r.disparity = np.ascontiguousarray(vals)
    if ispe:
        w, hh = ispe
        if prim:
            for t, v in prim:
                if t == "irot" and v % 2 == 1:
                    w, hh = hh, w
        elif r.exif.get("orientation", 1) in (5, 6, 7, 8):
            w, hh = hh, w
        r.photo_size = (w, hh)
        pa, ma = w / hh, r.disparity.shape[1] / r.disparity.shape[0]
        if abs(ma / pa - 1) >= 0.03:
            r.notes.append(f"depth aspect {ma:.3f} ≠ photo {pa:.3f}: the app would not use this map")

    # the depth camera's calibration (for the field-of-view check), when the XMP has it
    m = xv.get("IntrinsicMatrix")
    rw, rh = _num(xv.get("IntrinsicMatrixReferenceWidth")), _num(xv.get("IntrinsicMatrixReferenceHeight"))
    if isinstance(m, list) and len(m) >= 9 and rw and rh:
        k = [_num(v) for v in m[:9]]
        if all(v is not None for v in k) and k[0] > 0 and k[4] > 0:
            r.depth_focal = (k[0] + k[4]) / 2 / max(rw, rh)
    return r


def describe(path):
    """A text description of the file's layout for --dump-xmp: the primary's transforms and EXIF facts, its auxiliary
    images (type, size, transforms) and every XMP packet attached to them. Works when read_depth fails."""
    with open(path, "rb") as f:
        h = Heif(f.read())
    lines = [f"primary item {h.primary} ({h.items.get(h.primary, {}).get('type')}), ispe {h.prop(h.primary, 'ispe')}, "
             f"transforms {h.transforms(h.primary)}, EXIF {exif_facts(h.exif())}"]
    for iid, urn in h.aux_items(h.primary):
        lines.append(f"aux item {iid}: {urn!r} ispe {h.prop(iid, 'ispe')} pixi {h.prop(iid, 'pixi')} "
                     f"transforms {h.transforms(iid)}")
        for pkt in h.xmp_for(iid):
            lines.append(pkt)
    return "\n".join(lines)


def photo_focal_over_long_side(focal35, w, h):
    """PhotoInfo.focalOverLongSide: from the 35 mm equivalent (defined on the 43.27 mm diagonal)."""
    if not focal35 or focal35 <= 0 or not w or not h:
        return None
    long, short = max(w, h), min(w, h)
    return focal35 * math.sqrt(1 + (short / long) ** 2) / 43.27


# ---- writing (synthetic test files only)
def _box(typ, payload):
    return struct.pack(">I", 8 + len(payload)) + typ.encode("latin-1") + payload


def _full(typ, version, flags, payload):
    return _box(typ, bytes([version]) + flags.to_bytes(3, "big") + payload)


def _single_hevc(pil_image, lossless):
    """Encodes one image with pillow-heif; returns its property boxes (hvcC, ispe, clap when the encoder padded it) and
    its coded data."""
    import pillow_heif
    buf = io.BytesIO()
    pillow_heif.from_pillow(pil_image).save(buf, quality=-1 if lossless else 90)
    h = Heif(buf.getvalue())
    pid = h.primary
    if h.items[pid]["type"] != "hvc1":
        raise HeifError(f"the encoder wrote a '{h.items[pid]['type']}' item, expected hvc1")
    boxes = [_box("hvcC", h.prop(pid, "hvcC")), _full("ispe", 0, 0, struct.pack(">II", *h.prop(pid, "ispe")))]
    clap = h.prop(pid, "clap")
    if clap:
        boxes.append(_box("clap", clap["raw"]))
    return boxes, h.item_data(pid)


def write_heic(path, photo, depth_codes, xmp_depth, exif_tiff=None, photo_irot=None, depth_urn=DEPTH_URNS[0]):
    """Writes a HEIC like the camera's (for tests): `photo` (PIL RGB, stored orientation) as the primary, `depth_codes`
    (uint8 numpy, stored orientation) as its depth auxiliary image (lossless), `xmp_depth` (str) as that image's XMP,
    `exif_tiff` (TIFF bytes) as the primary's EXIF, and optionally an irot on the primary."""
    from PIL import Image
    p1, d1 = _single_hevc(photo, lossless=False)
    p2, d2 = _single_hevc(Image.fromarray(np.asarray(depth_codes, dtype=np.uint8), mode="L"), lossless=True)
    items = [(1, "hvc1", b"", False), (2, "hvc1", b"", True)]
    blobs = {1: d1, 2: d2}
    nxt = 3
    if exif_tiff is not None:
        items.append((nxt, "Exif", b"", True))
        blobs[nxt] = struct.pack(">I", 0) + exif_tiff
        exif_id = nxt
        nxt += 1
    else:
        exif_id = None
    xmp_id = nxt
    items.append((xmp_id, "mime", b"application/rdf+xml\0", True))
    blobs[xmp_id] = xmp_depth.encode("utf-8")

    infe = b""
    for iid, typ, extra, hidden in items:
        infe += _full("infe", 2, 1 if hidden else 0,
                      struct.pack(">HH", iid, 0) + typ.encode("latin-1") + b"\0" + extra)
    iinf = _full("iinf", 0, 0, struct.pack(">H", len(items)) + infe)
    refs = _box("auxl", struct.pack(">HHH", 2, 1, 1))
    if exif_id:
        refs += _box("cdsc", struct.pack(">HHH", exif_id, 1, 1))
    refs += _box("cdsc", struct.pack(">HHH", xmp_id, 1, 2))
    iref = _full("iref", 0, 0, refs)
    props = list(p1)
    a1 = [(1, True)] + [(i + 1, p1[i][4:8] == b"clap") for i in range(1, len(p1))]
    props += p2
    a2 = [(len(p1) + 1, True)] + [(len(p1) + i + 1, p2[i][4:8] == b"clap") for i in range(1, len(p2))]
    props += [_full("auxC", 0, 0, depth_urn.encode() + b"\0"), _full("pixi", 0, 0, bytes([1, 8]))]
    a2 += [(len(props) - 1, True), (len(props), False)]
    if photo_irot is not None:
        props.append(_box("irot", bytes([photo_irot & 3])))
        a1.append((len(props), True))
    ipma_p = struct.pack(">I", 2)
    for iid, lst in ((1, a1), (2, a2)):
        ipma_p += struct.pack(">HB", iid, len(lst)) + bytes((i | (0x80 if e else 0)) for i, e in lst)
    iprp = _box("iprp", _box("ipco", b"".join(props)) + _full("ipma", 0, 0, ipma_p))
    hdlr = _full("hdlr", 0, 0, b"\0\0\0\0pict" + b"\0" * 12 + b"\0")
    pitm = _full("pitm", 0, 0, struct.pack(">H", 1))
    ftyp = _box("ftyp", b"heic" + struct.pack(">I", 0) + b"mif1heicmiaf")
    order = [iid for iid, *_ in items]

    def iloc_for(base):
        p = struct.pack(">BBH", 0x44, 0x00, len(order))
        off = base
        for iid in order:
            p += struct.pack(">HHHII", iid, 0, 1, off, len(blobs[iid]))
            off += len(blobs[iid])
        return _full("iloc", 0, 0, p)
    meta_wo = lambda il: _full("meta", 0, 0, hdlr + pitm + il + iinf + iref + iprp)  # noqa: E731
    size = len(ftyp) + len(meta_wo(iloc_for(0))) + 8
    meta = meta_wo(iloc_for(size))
    mdat = _box("mdat", b"".join(blobs[i] for i in order))
    with open(path, "wb") as f:
        f.write(ftyp + meta + mdat)


def exif_tiff_bytes(orientation, focal35, focal=None, make="Apple", model="iPhone (synthetic)"):
    """A small EXIF TIFF block (big-endian) with Orientation, Make, Model and an Exif IFD with the focal lengths."""
    from PIL import Image
    ex = Image.Exif()
    ex[0x0112] = orientation
    ex[0x010F] = make
    ex[0x0110] = model
    sub = {0xA405: int(focal35)}
    if focal:
        sub[0x920A] = focal
    ex[0x8769] = sub
    raw = ex.tobytes()
    return raw[6:] if raw.startswith(b"Exif\x00\x00") else raw

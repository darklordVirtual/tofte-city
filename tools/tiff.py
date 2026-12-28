"""Minimal reader for the uncompressed single-band float32 GeoTIFFs that
Kartverket's WCS returns. Standard library only."""
import struct
from array import array


def read_float32(path):
    """Return (width, height, array('f') in row-major order, north row first)."""
    with open(path, "rb") as f:
        data = f.read()
    bo = {b"II": "<", b"MM": ">"}[data[:2]]
    if struct.unpack(bo + "H", data[2:4])[0] != 42:
        raise ValueError("not a classic TIFF: " + path)
    off = struct.unpack(bo + "I", data[4:8])[0]
    n = struct.unpack(bo + "H", data[off:off + 2])[0]
    tags = {}
    sizes = {1: 1, 2: 1, 3: 2, 4: 4, 5: 8, 11: 4, 12: 8, 16: 8}
    fmts = {1: "B", 3: "H", 4: "I", 11: "f", 12: "d", 16: "Q"}
    for i in range(n):
        tag, typ, cnt, val = struct.unpack(bo + "HHI4s", data[off + 2 + 12 * i: off + 14 + 12 * i])
        if typ not in fmts:
            continue
        size = sizes[typ] * cnt
        raw = val[:size] if size <= 4 else data[struct.unpack(bo + "I", val)[0]:][:size]
        tags[tag] = struct.unpack(bo + fmts[typ] * cnt, raw)
    w, h = tags[256][0], tags[257][0]
    if tags.get(259, (1,))[0] != 1:
        raise ValueError("compressed TIFF not supported")
    if tags[258][0] != 32 or tags.get(339, (1,))[0] != 3:
        raise ValueError("expected 32-bit float samples")
    out = array("f")
    if 273 in tags:  # strips
        for o, c in zip(tags[273], tags[279]):
            out.frombytes(data[o:o + c])
    elif 324 in tags:  # tiles
        tw, th = tags[322][0], tags[323][0]
        out = array("f", [float("nan")]) * (w * h)
        across = (w + tw - 1) // tw
        for idx, (o, c) in enumerate(zip(tags[324], tags[325])):
            if c == 0:  # sparse file: an all-nodata tile (open sea) is not stored
                continue
            tile = array("f")
            tile.frombytes(data[o:o + c])
            tx, ty = (idx % across) * tw, (idx // across) * th
            for r in range(min(th, h - ty)):
                cw = min(tw, w - tx)
                out[(ty + r) * w + tx:(ty + r) * w + tx + cw] = tile[r * tw:r * tw + cw]
    else:
        raise ValueError("no strips or tiles")
    import sys
    if (bo == ">") != (sys.byteorder == "big"):
        out.byteswap()
    if len(out) != w * h:
        raise ValueError("size mismatch")
    return w, h, out

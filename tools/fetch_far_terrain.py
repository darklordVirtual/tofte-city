#!/usr/bin/env python3
"""Coarse terrain for 4 km around Tofte, so the land does not end at the edge
of the detailed area.

Source: Kartverket DTM (NHM, NLOD) through the same WCS as tools/elevation.py,
asked for at 20 m per pixel in one request. Resampled to a 40 m grid in the
game's local frame and written to data/far_height_40m.bin:
header '<4sIIfff' (magic TFAR, cols, rows, x0, z0, step), then cols*rows
little-endian float32, rows going south. Sea and missing data are -8.
"""
import math
import os
import struct
import sys
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import elevation  # noqa: E402
import geo  # noqa: E402
import tiff  # noqa: E402

ROOT = os.path.dirname(HERE)
OUT = os.path.join(ROOT, "data", "far_height_40m.bin")
REACH = 4000.0
STEP = 40.0
PIX = 20  # metres per source pixel
SEA = -8.0


def main():
    url, cov = elevation.SERVICES["dtm"]
    corners = [geo.local_to_utm33(x, z) for x in (-REACH - 100, REACH + 100) for z in (-REACH - 100, REACH + 100)]
    e0 = math.floor(min(c[0] for c in corners) / PIX) * PIX
    n0 = math.floor(min(c[1] for c in corners) / PIX) * PIX
    e1 = math.ceil(max(c[0] for c in corners) / PIX) * PIX
    n1 = math.ceil(max(c[1] for c in corners) / PIX) * PIX
    w, h = (e1 - e0) // PIX, (n1 - n0) // PIX
    path = os.path.join(elevation.CACHE, "far_dtm_%d_%d_%d_%d.tif" % (e0, n0, e1, n1))
    if not os.path.exists(path):
        os.makedirs(elevation.CACHE, exist_ok=True)
        q = ("%s?service=WCS&version=1.0.0&request=GetCoverage&coverage=%s&crs=EPSG:25833"
             "&bbox=%d,%d,%d,%d&width=%d&height=%d&format=GeoTIFF" % (url, cov, e0, n0, e1, n1, w, h))
        with urllib.request.urlopen(q, timeout=300) as r:
            body = r.read()
        if body[:2] not in (b"II", b"MM"):
            raise SystemExit("not a TIFF: " + body[:200].decode("utf8", "replace"))
        with open(path, "wb") as f:
            f.write(body)
        print("fetched", len(body), "bytes")
    tw, th, a = tiff.read_float32(path)

    def px(ie, in_):
        if not (0 <= ie < tw and 0 <= in_ < th):
            return None
        v = a[(th - 1 - in_) * tw + ie]
        return None if (v != v or v < -1000.0) else v

    def sample(x, z):
        E, N = geo.local_to_utm33(x, z)
        fe, fn = (E - e0) / PIX - 0.5, (N - n0) / PIX - 0.5
        ie, in_ = math.floor(fe), math.floor(fn)
        te, tn = fe - ie, fn - in_
        acc = ws = 0.0
        for de, dn, wt in ((0, 0, (1 - te) * (1 - tn)), (1, 0, te * (1 - tn)), (0, 1, (1 - te) * tn), (1, 1, te * tn)):
            v = px(ie + de, in_ + dn)
            if v is not None and wt > 0:
                acc += v * wt
                ws += wt
        return acc / ws if ws > 0.5 else SEA

    n = int(2 * REACH / STEP) + 1
    vals = []
    for r in range(n):
        for c in range(n):
            vals.append(sample(-REACH + c * STEP, -REACH + r * STEP))
    with open(OUT, "wb") as f:
        f.write(struct.pack("<4sIIfff", b"TFAR", n, n, -REACH, -REACH, STEP))
        f.write(struct.pack("<%df" % len(vals), *vals))
    land = sum(1 for v in vals if v > 0.3)
    print("grid %dx%d, land cells %d, highest %.0f m, file %d bytes" % (n, n, land, max(vals), os.path.getsize(OUT)))


if __name__ == "__main__":
    main()

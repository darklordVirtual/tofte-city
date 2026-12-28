"""Kartverket DTM and DOM at 1 m for the play area, through the WCS service.

Data (c) Kartverket, CC BY 4.0. Tiles are cached in data/cache/ and are not
committed. Standard library only.

Usage: python3 tools/elevation.py        (fetches missing tiles)
"""
import math
import os
import time
import urllib.request

import geo
import tiff

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CACHE = os.path.join(ROOT, "data", "cache")
SERVICES = {
    "dtm": ("https://wcs.geonorge.no/skwms1/wcs.hoyde-dtm-nhm-25833", "nhm_dtm_topo_25833"),
    "dom": ("https://wcs.geonorge.no/skwms1/wcs.hoyde-dom-nhm-25833", "nhm_dom_topo_25833"),
}
# Local extent to cover: the 20 m terrain grid plus a margin.
LOCAL = (-440.0, -440.0, 500.0, 340.0)  # x0, z0, x1, z1
TILE = 500  # metres and pixels per tile side
NODATA_BELOW = -1000.0


def utm_extent():
    x0, z0, x1, z1 = LOCAL
    pts = [geo.local_to_utm33(x, z) for x in (x0, x1) for z in (z0, z1)]
    e0 = math.floor(min(p[0] for p in pts) / TILE) * TILE
    n0 = math.floor(min(p[1] for p in pts) / TILE) * TILE
    e1 = math.ceil(max(p[0] for p in pts) / TILE) * TILE
    n1 = math.ceil(max(p[1] for p in pts) / TILE) * TILE
    return e0, n0, e1, n1


def tile_path(kind, e, n):
    return os.path.join(CACHE, "%s_%d_%d.tif" % (kind, e, n))


def fetch(kind):
    os.makedirs(CACHE, exist_ok=True)
    url, cov = SERVICES[kind]
    e0, n0, e1, n1 = utm_extent()
    for e in range(e0, e1, TILE):
        for n in range(n0, n1, TILE):
            path = tile_path(kind, e, n)
            if os.path.exists(path):
                continue
            q = ("%s?service=WCS&version=1.0.0&request=GetCoverage&coverage=%s&crs=EPSG:25833"
                 "&bbox=%d,%d,%d,%d&width=%d&height=%d&format=GeoTIFF"
                 % (url, cov, e, n, e + TILE, n + TILE, TILE, TILE))
            for attempt in range(4):
                try:
                    with urllib.request.urlopen(q, timeout=120) as r:
                        body = r.read()
                    if body[:2] not in (b"II", b"MM"):
                        raise IOError("not a TIFF: " + body[:200].decode("utf8", "replace"))
                    with open(path + ".part", "wb") as f:
                        f.write(body)
                    os.replace(path + ".part", path)
                    print("fetched", os.path.basename(path), len(body))
                    break
                except Exception as ex:  # back off and retry
                    print("retry", kind, e, n, ex)
                    time.sleep(3 * (attempt + 1))
            else:
                raise SystemExit("could not fetch %s %d %d" % (kind, e, n))
            time.sleep(0.3)


class Raster:
    """Mosaic of cached tiles with bilinear sampling in local coordinates."""

    def __init__(self, kind):
        self.e0, self.n0, self.e1, self.n1 = utm_extent()
        self.tiles = {}
        for e in range(self.e0, self.e1, TILE):
            for n in range(self.n0, self.n1, TILE):
                w, h, a = tiff.read_float32(tile_path(kind, e, n))
                if (w, h) != (TILE, TILE):
                    raise ValueError("unexpected tile size")
                self.tiles[(e, n)] = a

    def cell(self, ie, in_):
        """Value of the 1 m cell whose south-west corner is (ie, in_) in UTM, or None."""
        e = (ie // TILE) * TILE
        n = (in_ // TILE) * TILE
        a = self.tiles.get((e, n))
        if a is None:
            return None
        v = a[(TILE - 1 - (in_ - n)) * TILE + (ie - e)]
        if v != v or v < NODATA_BELOW:
            return None
        return v

    def sample_utm(self, E, N):
        # cell centres sit at +0.5
        fe, fn = E - 0.5, N - 0.5
        ie, in_ = math.floor(fe), math.floor(fn)
        te, tn = fe - ie, fn - in_
        acc = wsum = 0.0
        for de, dn, w in ((0, 0, (1 - te) * (1 - tn)), (1, 0, te * (1 - tn)),
                          (0, 1, (1 - te) * tn), (1, 1, te * tn)):
            v = self.cell(ie + de, in_ + dn)
            if v is not None and w > 0:
                acc += v * w
                wsum += w
        return acc / wsum if wsum > 0 else None

    def sample(self, x, z):
        E, N = geo.local_to_utm33(x, z)
        return self.sample_utm(E, N)


if __name__ == "__main__":
    fetch("dtm")
    fetch("dom")

#!/usr/bin/env python3
"""Bushes and hedges from the surface model (Kartverket DOM1 and DTM1, NLOD).

data/tofte.json holds canopy points for vegetation of 4 m and more. This adds
what is lower: every place where the surface stands 0.8 to 3.9 m above the
ground, outside buildings and roads. In gardens that is mostly hedges and
bushes; it also catches parked cars, sheds missing from the map and walls,
which cannot be told apart from height alone. The game puts a bush at each
point, as tall as measured.

Writes data/low_vegetation.json: [x, z, height] on a 1.5 m grid, strongest
point per cell, inside the play bounds only.

Usage: python3 tools/low_vegetation.py
"""
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import elevation  # noqa: E402

ROOT = os.path.dirname(HERE)
STEP = 1.5
LOW, HIGH = 0.8, 3.9
BUILDING_MARGIN = 2.0
ROAD_MARGIN = 0.8


def inside(poly, x, z):
    hit = False
    n = len(poly)
    for i in range(n):
        a, b = poly[i], poly[i - 1]
        if (a[1] > z) != (b[1] > z) and x < (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1]) + a[0]:
            hit = not hit
    return hit


def seg_dist(p, a, b):
    ex, ez = b[0] - a[0], b[1] - a[1]
    ll = ex * ex + ez * ez
    t = 0.0 if ll == 0 else max(0.0, min(1.0, ((p[0] - a[0]) * ex + (p[1] - a[1]) * ez) / ll))
    return math.hypot(p[0] - a[0] - ex * t, p[1] - a[1] - ez * t)


def main():
    d = json.load(open(os.path.join(ROOT, "data", "tofte.json"), encoding="utf8"))
    dtm = elevation.Raster("dtm")
    dom = elevation.Raster("dom")
    pb = d["meta"]["play_bounds"]
    x0, x1, z0, z1 = pb["x0"], pb["x1"], pb["z0"], pb["z1"]
    cell = 12.0
    bgrid, rgrid = {}, {}
    for b in d["buildings"]:
        fp = b["footprint"]
        xs = [p[0] for p in fp]
        zs = [p[1] for p in fp]
        for cx in range(int((min(xs) - BUILDING_MARGIN) // cell), int((max(xs) + BUILDING_MARGIN) // cell) + 1):
            for cz in range(int((min(zs) - BUILDING_MARGIN) // cell), int((max(zs) + BUILDING_MARGIN) // cell) + 1):
                bgrid.setdefault((cx, cz), []).append(fp)
    for r in d["roads"]:
        hw = r["assumed_width_m"] * 0.5 + ROAD_MARGIN
        pts = r["points"]
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            for cx in range(int((min(a[0], b[0]) - hw) // cell), int((max(a[0], b[0]) + hw) // cell) + 1):
                for cz in range(int((min(a[1], b[1]) - hw) // cell), int((max(a[1], b[1]) + hw) // cell) + 1):
                    rgrid.setdefault((cx, cz), []).append((a, b, hw))
    out = []
    nx = int((x1 - x0) / STEP)
    nz = int((z1 - z0) / STEP)
    for iz in range(nz):
        for ix in range(nx):
            best = None
            for ox, oz in ((0.25, 0.25), (0.75, 0.25), (0.25, 0.75), (0.75, 0.75)):   # 4 samples per cell
                x = x0 + (ix + ox) * STEP
                z = z0 + (iz + oz) * STEP
                g, s = dtm.sample(x, z), dom.sample(x, z)
                if g is None or s is None or g < 0.6:
                    continue
                h = s - g
                if LOW <= h <= HIGH and (best is None or h > best[2]):
                    best = (x, z, h)
                elif h > HIGH:
                    best = None   # under or beside a tree crown: the canopy points cover it
                    break
            if best is None:
                continue
            x, z, h = best
            key = (int(x // cell), int(z // cell))
            if any(seg_dist((x, z), a, b) < hw for a, b, hw in rgrid.get(key, [])):
                continue
            near_building = False
            for fp in bgrid.get(key, []):
                if inside(fp, x, z) or any(seg_dist((x, z), fp[i], fp[(i + 1) % len(fp)]) < BUILDING_MARGIN
                                           for i in range(len(fp))):
                    near_building = True
                    break
            if near_building:
                continue
            out.append([round(x, 2), round(z, 2), round(h, 2)])
    doc = {"meta": {"source": "Kartverket DOM1 minus DTM1 (NLOD), tools/low_vegetation.py",
                    "what": "surface 0.8 to 3.9 m above ground, outside buildings and roads; [x, z, height_m]",
                    "grid_m": STEP},
           "points": out}
    with open(os.path.join(ROOT, "data", "low_vegetation.json"), "w", encoding="utf8") as f:
        json.dump(doc, f, separators=(",", ":"))
        f.write("\n")
    print("low vegetation points:", len(out))


if __name__ == "__main__":
    main()

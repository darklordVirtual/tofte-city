#!/usr/bin/env python3
"""Audit of every building: what is real, what is generated, what was checked.

Writes docs/building-audit.md. For each building in data/tofte.json:

- size: the footprint is checked against Kartverket's surface model. Inside a
  real building nearly every 1 m cell stands at least 1.8 m over the ground.
  A low share means the footprint does not match what the laser saw (building
  gone, moved, or much smaller than mapped).
- height: measured ridge or a default by type.
- roof: shape fitted to the surface model, or a generated gable.
- colour: read from a road photo, or generated.
- facade: number of walls carrying a rectified road photo (real windows, doors
  and details), out of the walls longer than 3 m.

Run: python3 tools/audit_buildings.py
"""
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import elevation  # noqa: E402
from rebuild_dataset import point_in_polygon  # noqa: E402

ROOT = os.path.dirname(HERE)


def load(name, default):
    p = os.path.join(ROOT, "data", name)
    return json.load(open(p, encoding="utf8")) if os.path.exists(p) else default


def coverage(fp, dtm, dom):
    xs = [p[0] for p in fp]
    zs = [p[1] for p in fp]
    n = hit = 0
    x = math.floor(min(xs)) + 0.5
    while x < max(xs):
        z = math.floor(min(zs)) + 0.5
        while z < max(zs):
            if all(point_in_polygon(fp, x + ox, z + oz) for ox, oz in ((0.5, 0), (-0.5, 0), (0, 0.5), (0, -0.5))):
                a, g = dom.sample(x, z), dtm.sample(x, z)
                if a is not None and g is not None:
                    n += 1
                    hit += a - g > 1.8
            z += 1.0
        x += 1.0
    return (hit / n if n else None), n


def area(fp):
    return abs(sum(fp[i][0] * fp[(i + 1) % len(fp)][1] - fp[(i + 1) % len(fp)][0] * fp[i][1]
                   for i in range(len(fp)))) / 2


def main():
    data = load("tofte.json", None)
    overrides = load("overrides.json", {"buildings": {}})["buildings"]
    facades = load("facades.json", {"buildings": {}})["buildings"]
    dtm = elevation.Raster("dtm")
    dom = elevation.Raster("dom")
    rows = []
    for b in data["buildings"]:
        fp = b["footprint"]
        cov, n = coverage(fp, dtm, dom)
        walls = sum(1 for i in range(len(fp))
                    if math.hypot(fp[(i + 1) % len(fp)][0] - fp[i][0], fp[(i + 1) % len(fp)][1] - fp[i][1]) >= 3.0)
        roof = b.get("roof")
        rows.append({
            "id": b["id"], "type": b["type"], "area": area(fp), "cov": cov, "cells": n,
            "height": b["ridge_height_m"], "roof": roof["shape"] if roof else None,
            "parts": len(b["parts"]) if b.get("parts") else 1,
            "parts_trusted": (all(p["roof"] for p in b["parts"]) if b.get("parts") else roof is not None),
            "pitch": roof["pitch_deg"] if roof else None,
            "colour": b["id"] in overrides or b["id"] in facades,
            "photo_walls": len(facades.get(b["id"], [])), "walls": walls,
        })
    total = len(rows)
    size_ok = [r for r in rows if r["cov"] is not None and r["cov"] >= 0.6]
    size_bad = [r for r in rows if r["cov"] is not None and r["cov"] < 0.6]
    size_unknown = [r for r in rows if r["cov"] is None]
    out = []
    w = out.append
    w("# Building audit")
    w("")
    w("Written by `tools/audit_buildings.py`. Do not edit by hand.")
    w("")
    w("What can be checked from open data, for all %d buildings, and what cannot." % total)
    w("")
    w("| Property | Checked against real data | Not checked (generated or assumed) |")
    w("|---|---|---|")
    w("| Footprint and size | %d agree with the laser surface model | %d disagree, %d too small to test |"
      % (len(size_ok), len(size_bad), len(size_unknown)))
    w("| Height | %d measured ridge | %d default by type |"
      % (sum(r["height"] is not None for r in rows), sum(r["height"] is None for r in rows)))
    w("| Roof shape and pitch | %d fitted to the surface model | %d generated gable or flat |"
      % (sum(r["roof"] is not None for r in rows), sum(r["roof"] is None for r in rows)))
    w("| Volumes | %d buildings are cut into %d volumes with a roof each (footprint shape and surface model) | %d are one volume |"
      % (sum(r["parts"] > 1 for r in rows), sum(r["parts"] for r in rows if r["parts"] > 1), sum(r["parts"] == 1 for r in rows)))
    w("| Roof on every volume | %d buildings have a fitted roof on every volume | %d have at least one volume with a generated roof |"
      % (sum(r["parts_trusted"] for r in rows), sum(not r["parts_trusted"] for r in rows)))
    w("| Wall colour | %d read from road photos | %d generated |"
      % (sum(r["colour"] for r in rows), sum(not r["colour"] for r in rows)))
    w("| Windows, doors, details | %d buildings with at least one photographed wall (%d walls) | %d buildings fully generated |"
      % (sum(r["photo_walls"] > 0 for r in rows), sum(r["photo_walls"] for r in rows),
         sum(r["photo_walls"] == 0 for r in rows)))
    w("")
    w("Road photos (Statens vegvesen, Vegbilder) exist only along Fv281. Buildings that")
    w("cannot be seen from Fv281 have no open image source, so their colour, windows,")
    w("doors and details cannot be checked and stay generated.")
    w("")
    if size_bad:
        w("## Footprints that disagree with the surface model")
        w("")
        w("Share of the footprint standing at least 1.8 m over the ground. Low values mean")
        w("the mapped footprint is probably wrong or the building is gone.")
        w("")
        w("| Building | Type | Area m2 | Share over 1.8 m |")
        w("|---|---|---|---|")
        for r in sorted(size_bad, key=lambda r: r["cov"]):
            w("| %s | %s | %.0f | %.0f %% |" % (r["id"], r["type"], r["area"], r["cov"] * 100))
        w("")
    w("## All buildings")
    w("")
    w("| Building | Type | Area m2 | Size check | Ridge m | Roof | Volumes | Colour | Photo walls |")
    w("|---|---|---|---|---|---|---|---|---|")
    for r in rows:
        w("| %s | %s | %.0f | %s | %s | %s | %s | %s | %d of %d |" % (
            r["id"], r["type"], r["area"],
            "-" if r["cov"] is None else "%.0f %%" % (r["cov"] * 100),
            "default" if r["height"] is None else "%.1f" % r["height"],
            "generated" if r["roof"] is None else "%s %.0f°" % (r["roof"], r["pitch"]),
            "%d%s" % (r["parts"], "" if r["parts_trusted"] or r["parts"] == 1 else " (not all fitted)"),
            "photo" if r["colour"] else "generated", r["photo_walls"], r["walls"]))
    with open(os.path.join(ROOT, "docs", "building-audit.md"), "w", encoding="utf8") as f:
        f.write("\n".join(out) + "\n")
    print("buildings %d; size ok %d, disagree %d, untestable %d" % (total, len(size_ok), len(size_bad), len(size_unknown)))
    print("worst:", [(r["id"], r["type"], round(r["cov"], 2)) for r in sorted(size_bad, key=lambda r: r["cov"])[:12]])


if __name__ == "__main__":
    main()

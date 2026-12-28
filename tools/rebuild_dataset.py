"""Rebuild data/tofte.json (SDD Appendix A) from the prototype's data.js and
fresh Kartverket measurements.

The original data/tofte.json was not available (docs/decisions.md D-003), so:
  - layout (buildings, roads, areas, coast, nodes, 20 m terrain, land cover) is
    decoded from reference/browser-prototype/data.js, which is quantised to 0.5 m;
  - ridge heights and canopy points are measured again from DOM1 minus DTM1;
  - a 2 m height grid for the game terrain is written to data/height_2m.bin.

Output is deterministic for the same inputs. Standard library only.

Usage: python3 tools/elevation.py && python3 tools/rebuild_dataset.py
"""
import json
import math
import os
import struct

import elevation
import roof_fit
import roof_parts
import geo
import prototype_data as proto

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "data", "tofte.json")
OUT_H = os.path.join(ROOT, "data", "height_2m.bin")

MIN_RIDGE = 2.2          # SDD Appendix A: null below this
RIDGE_QUANTILE = 0.95    # robust against tree crowns overhanging a roof
CANOPY_STEP = 6.0
CANOPY_MIN = 4.0
CANOPY_CLASSES = (("a", 4.0), ("b", 8.0), ("c", 14.0))  # lower bounds
BUILDING_MARGIN = 1.5

POI_KINDS = {"Uno-X": "fuel", "Vinmonopolet": "retail", "Tofte legesenter": "health",
             "Hurum folkebibliotek": "library", "Extra · Posten": "retail", "Coop Byggmix": "retail",
             "Kiwi": "retail", "Boots apotek": "pharmacy", "Tofte skole": "school",
             "Doktorgården barnehage": "kindergarten", "Apotekerstranda": "beach",
             "Saltkraftverket": "industrial"}


def r3(v):
    return round(v, 3)


def pts(p):
    return [[r3(a), r3(b)] for a, b in p]


def point_in_polygon(poly, x, z):
    inside = False
    n = len(poly)
    for i in range(n):
        a, b = poly[i], poly[i - 1]
        if (a[1] > z) != (b[1] > z) and x < (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1]) + a[0]:
            inside = not inside
    return inside


def ridge_is_measured(height_m):
    """SDD Appendix A: a ridge lower than MIN_RIDGE is not a measurement (tests/test_bounds.py)."""
    return height_m >= MIN_RIDGE


def measure_ridge(fp, dtm, dom):
    xs = [p[0] for p in fp]
    zs = [p[1] for p in fp]
    v = []
    x = math.floor(min(xs)) + 0.5
    while x < max(xs):
        z = math.floor(min(zs)) + 0.5
        while z < max(zs):
            if point_in_polygon(fp, x, z):
                a, g = dom.sample(x, z), dtm.sample(x, z)
                if a is not None and g is not None:
                    v.append(a - g)
            z += 1.0
        x += 1.0
    if not v:
        return None, None
    v.sort()
    return v[min(len(v) - 1, int(RIDGE_QUANTILE * len(v)))], v[-1]


def main():
    d = proto.load()
    dtm = elevation.Raster("dtm")
    dom = elevation.Raster("dom")
    t = d["terrain"]
    B = proto.BOUNDS

    buildings = []
    boxes = []
    for i, b in enumerate(d["buildings"]):
        ridge, raw = measure_ridge(b["footprint"], dtm, dom)
        e = {"id": "b%03d" % (i + 1), "type": b["type"], "osm_levels": b["osm_levels"],
             "ridge_height_m": r3(ridge) if ridge is not None and ridge_is_measured(ridge) else None,
             "ridge_height_raw_m": r3(raw) if raw is not None else None,
             "footprint": pts(b["footprint"])}
        if "rect" in b:
            e["rect"] = {k: (round(v, 6) if k.startswith("axis") else r3(v)) for k, v in b["rect"].items()}
        fp = b["footprint"]
        e["roof"] = roof_fit.fit(e, dom, lambda x, z, fp=fp: point_in_polygon(fp, x, z)) \
            if e["ridge_height_m"] is not None else None
        cx = sum(q[0] for q in fp) / len(fp)
        cz = sum(q[1] for q in fp) / len(fp)
        g0 = dtm.sample(cx, cz)
        e["eave_height_m"] = roof_fit.eave_height(e, dom, lambda x, z, fp=fp: point_in_polygon(fp, x, z), g0) \
            if e["ridge_height_m"] is not None and g0 is not None else None
        # volumes with their own roofs (tools/roof_parts.py); None for a single volume
        e["parts"] = roof_parts.parts_for(e, dom, lambda x, z, fp=fp: point_in_polygon(fp, x, z)) \
            if e["ridge_height_m"] is not None else None
        buildings.append(e)
        xs = [p[0] for p in b["footprint"]]
        zs = [p[1] for p in b["footprint"]]
        boxes.append((min(xs) - BUILDING_MARGIN, max(xs) + BUILDING_MARGIN,
                      min(zs) - BUILDING_MARGIN, max(zs) + BUILDING_MARGIN))

    roads = []
    for i, r in enumerate(d["roads"]):
        roads.append({"id": "r%03d" % (i + 1), "class": r["class"], "name": r["name"],
                      "ref": "Fv281" if r["class"] == "primary" else None, "flags": r["flags"],
                      "assumed_width_m": r["assumed_width_m"], "points": pts(r["points"])})

    # Fv281: the measured carriageway width from NVDB (tools/fetch_nvdb.py), where
    # that file exists, replaces the prototype's assumed 7 m.
    nvdb_path = os.path.join(os.path.dirname(OUT), "nvdb.json")
    if os.path.exists(nvdb_path):
        widths = sorted(w["width"] for w in json.load(open(nvdb_path, encoding="utf8"))["road_widths"])
        if widths:
            for r in roads:
                if r["class"] == "primary":
                    r["assumed_width_m"] = round(widths[len(widths) // 2], 1)
                    r["width_source"] = "NVDB median"

    def landcover(x, z):
        c = min(t["cols"] - 1, max(0, round((x - t["x0"]) / t["step_m"])))
        r = min(t["rows"] - 1, max(0, round((z - t["z0"]) / t["step_m"])))
        return t["landcover"][r][c]

    canopy = []
    x = float(B["x0"])
    while x < B["x1"]:
        z = float(B["z0"])
        while z < B["z1"]:
            best = (-1.0, 0.0, 0.0)
            for i in range(int(CANOPY_STEP)):
                for j in range(int(CANOPY_STEP)):
                    px, pz = x + i + 0.5, z + j + 0.5
                    a, g = dom.sample(px, pz), dtm.sample(px, pz)
                    if a is not None and g is not None and a - g > best[0]:
                        best = (a - g, px, pz)
            h, px, pz = best
            if (h >= CANOPY_MIN and landcover(px, pz) != "H"
                    and not any(b[0] <= px <= b[1] and b[2] <= pz <= b[3] for b in boxes)):
                cls = [c for c, lo in CANOPY_CLASSES if h >= lo][-1]
                canopy.append({"x": px, "z": pz, "height_class": cls, "height_m_approx": round(h, 1)})
            z += CANOPY_STEP
        x += CANOPY_STEP

    def bilinear20(x, z):
        fx = min(max((x - t["x0"]) / t["step_m"], 0), t["cols"] - 1.001)
        fz = min(max((z - t["z0"]) / t["step_m"], 0), t["rows"] - 1.001)
        ix, iz = int(fx), int(fz)
        tx, tz = fx - ix, fz - iz
        hm = t["heights_m"]
        return ((hm[iz][ix] * (1 - tx) + hm[iz][ix + 1] * tx) * (1 - tz)
                + (hm[iz + 1][ix] * (1 - tx) + hm[iz + 1][ix + 1] * tx) * tz)

    # 2 m height grid for the game terrain: DTM1 on land, the 20 m grid's depth at sea.
    step = 2.0
    hx0, hz0 = float(t["x0"]), float(t["z0"])
    cols = int((t["cols"] - 1) * t["step_m"] / step) + 1
    rows = int((t["rows"] - 1) * t["step_m"] / step) + 1
    heights = []
    for r in range(rows):
        for c in range(cols):
            x, z = hx0 + c * step, hz0 + r * step
            v = dtm.sample(x, z)
            if v is None or v <= 0.02:
                v = min(-0.3, bilinear20(x, z))
            heights.append(v)
    with open(OUT_H, "wb") as f:
        f.write(struct.pack("<4sIIfff", b"TH2M", cols, rows, hx0, hz0, step))
        f.write(struct.pack("<%df" % len(heights), *heights))

    out = {
        "meta": {
            "title": "Tofte sentrum",
            "reconstructed": True,
            "reconstruction_note": "Rebuilt by tools/rebuild_dataset.py. Layout decoded from "
                                   "reference/browser-prototype/data.js (0.5 m quantisation). Ridge heights "
                                   "and canopy points re-measured from Kartverket DOM1 minus DTM1. "
                                   "See docs/decisions.md D-003 and D-011.",
            "crs": {
                "frame": "x east, z south, y up, metres",
                "origin_lat": geo.LAT0, "origin_lon": geo.LON0,
                "origin_note": "Junction of Vestre Strandvei, Østre Strandvei and Skoledalen",
                "m_per_deg_lat": round(geo.M_PER_DEG_LAT, 4),
                "m_per_deg_lon": round(geo.M_PER_DEG_LON, 4),
                "to_wgs84": "lat = origin_lat - z / m_per_deg_lat; lon = origin_lon + x / m_per_deg_lon",
            },
            "play_bounds": dict(B),
            "sources": [
                {"what": "buildings, roads, areas, coastline, nodes, POIs",
                 "source": "OpenStreetMap contributors", "licence": "ODbL 1.0"},
                {"what": "terrain, ridge heights, canopy points, land cover",
                 "source": "Kartverket (DTM1, DOM1)", "licence": "CC BY 4.0"},
            ],
            "height_grid": {"file": "data/height_2m.bin", "step_m": step, "cols": cols, "rows": rows,
                            "x0": hx0, "z0": hz0,
                            "format": "24 byte header '<4sIIfff' (magic TH2M, cols, rows, x0, z0, step) "
                                      "then cols*rows little-endian float32, rows going south"},
        },
        "street_names": sorted(proto.NAMES),
        "pois": [{"name": n, "kind": POI_KINDS[n], "x": x, "z": z} for n, x, z in proto.POIS],
        "buildings": buildings,
        "roads": roads,
        "areas": [{"kind": a["kind"], "closed": a["closed"], "points": pts(a["points"])} for a in d["areas"]],
        "coastline": {"land_side": "for a segment a to b with d = (dx, dz), land is on the side n = (dz, -dx)",
                      "chains": [pts(c) for c in d["coast"]]},
        "bus_stops": pts(d["bus_stops"]),
        "pedestrian_crossing_nodes": pts(d["crossings"]),
        "terrain": {"x0": t["x0"], "z0": t["z0"], "step_m": t["step_m"], "cols": t["cols"], "rows": t["rows"],
                    "heights_m": t["heights_m"], "landcover": t["landcover"],
                    "landcover_classes": {"T": "built-up", "A": "open", "S": "forest", "H": "sea",
                                          "I": "industrial", "N": "unknown"}},
        "canopy_points": {"grid_m": CANOPY_STEP, "min_height_m": CANOPY_MIN,
                          "classes": {c: lo for c, lo in CANOPY_CLASSES}, "points": canopy},
    }
    with open(OUT, "w", encoding="utf8") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
        f.write("\n")
    measured = sum(1 for b in buildings if b["ridge_height_m"] is not None)
    print("buildings %d, measured ridge %d, roads %d, canopy points %d, height grid %dx%d"
          % (len(buildings), measured, len(roads), len(canopy), cols, rows))


if __name__ == "__main__":
    main()

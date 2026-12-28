"""Describe each annotated wall without its photo (run inside Blender, for numpy).

  Blender -b -P tools/facade_describe.py

Reads the rectified wall photos (data/cache/facades_work, from bake_facades.py)
and data/facade_elements.json, and writes into that file, per wall:

  zones    horizontal bands of the wall with a material class (set by hand in
           CLASSES below, after looking at every photo) and an albedo estimated
           from the photo: the median colour of the band outside openings, signs
           and painted-out areas, corrected for light. Whether the wall was in sun
           or shade is worked out from the wall's direction and the sun's position
           when the photos were taken (31 July 2024, about 15:45: south-west, 38
           degrees up). Sunlit colours are kept; shaded ones are lifted and their
           blue cast removed. This is an estimate, not a measurement.
  trim     colour of window and door casings (median of a ring around the openings)
  per door its leaf colour; per window a pane layout guessed from its size
           (marked GENERATED) unless already given by hand
and per building into data/overrides.json the roof covering seen in the photos.
"""
import json
import math
import os
import sys

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORK = os.path.join(ROOT, "data", "cache", "facades_work")
ELEMENTS = os.path.join(ROOT, "data", "facade_elements.json")
OVERRIDES = os.path.join(ROOT, "data", "overrides.json")
SUN = (-0.82, 0.57)   # horizontal direction to the sun in (x east, z south)

# Material class per wall, bottom to top: (from height in metres above the wall's
# base, class). Classes: timber (horizontal boards), timber_v (upright boards),
# render, brick, concrete, steel (corrugated), panel (flat metal or fibre-cement
# panels with joints). Read by eye from the photos.
T, TV, R, P = "timber", "timber_v", "render", "panel"
CLASSES = {
    "b099": [(0, R)], "b189/12": [(0, P), (3.15, T), (3.5, "steel")], "b189": [(0, T)],
    "b194/1": [(0, R), (3.2, TV)], "b194": [(0, TV)], "b196/2": [(0, P)], "b196": [(0, R)],
    "b411/3": [(0, R), (2.9, TV)], "b411": [(0, R)], "b180": [(0, TV)], "b198": [(0, T), (3.2, T)],
    "b192": [(0, "brick")], "b178": [(0, T)], "b202": [(0, T)], "b213": [(0, T)], "b391": [(0, T)],
    "b089": [(0, T)], "b094": [(0, R)], "b097": [(0, TV)], "b233": [(0, T)], "b234": [(0, R), (2.2, T)],
    "b238": [(0, T)], "b240": [(0, T)], "b241": [(0, T)], "b292/1": [(0, R), (4.6, R)], "b292": [(0, R)],
    "b294": [(0, TV)], "b298": [(0, R)], "b302": [(0, TV)], "b306": [(0, TV)], "b313": [(0, T)],
    "b319": [(0, R), (2.3, TV)], "b379": [(0, T)], "b015": [(0, TV), (3.3, T)], "b096": [(0, P)],
}


def albedo(rgb, lit):
    r, g, b = [float(v) for v in rgb]
    if lit == "shade":
        r, g, b = r * 1.12 * 1.7, g * 1.7, b * 0.90 * 1.7
        m = max(r, g, b)
        if m > 0.92:
            r, g, b = r * 0.92 / m, g * 0.92 / m, b * 0.92 / m
    # Colours with little saturation cannot be told from the light they were photographed
    # in: read as a paint class (white, light grey) rather than taken literally.
    hi, lo = max(r, g, b), min(r, g, b)
    lm = 0.3 * r + 0.6 * g + 0.1 * b
    if hi - lo < 0.20 * hi or (b >= r and hi - lo < 0.34 * hi):
        if lm >= 0.42:
            return [0.90, 0.89, 0.85]
        if lm >= 0.30:
            return [0.64, 0.65, 0.64]
    return [round(min(v, 0.95), 3) for v in (r, g, b)]


def main():
    doc = json.load(open(ELEMENTS, encoding="utf8"))
    roofs = {}
    for key, wall in sorted(doc["walls"].items()):
        path = os.path.join(WORK, key.replace("/", "_") + ".npz")
        if not os.path.exists(path):
            continue
        z = np.load(path)
        img = z["img"].astype(np.float32) / 255.0
        mask = z["mask"]
        m = json.loads(str(z["meta"]))
        a, b = m["a"], m["b"]
        wl = math.hypot(b[0] - a[0], b[1] - a[1])
        wh = m["y1"] - m["y0"]
        hh, ww = img.shape[:2]
        free = mask.copy()
        rings = np.zeros_like(free)
        for e in wall["elements"]:
            if "x0" not in e or "y0" not in e or e["kind"] in ("steps",):
                continue
            x0, x1 = int(e["x0"] / wl * ww), int(e["x1"] / wl * ww)
            y0, y1 = int((1 - e["y1"] / wh) * hh), int((1 - e["y0"] / wh) * hh)
            pad = int(0.15 / wl * ww) + 1
            if e["kind"] in ("window", "door"):
                rings[max(0, y0 - pad):y1 + pad, max(0, x0 - pad):x1 + pad] = True
                rings[max(0, y0):y1, max(0, x0):x1] = False
                if e["kind"] == "door":
                    leaf = img[max(0, y0):y1, max(0, x0):x1].reshape(-1, 3)
                    if len(leaf):
                        e["color"] = [round(float(v), 3) for v in np.median(leaf, axis=0)]
            free[max(0, y0 - pad):y1 + pad, max(0, x0 - pad):x1 + pad] = False
        # which way the wall faces: the outward normal is the side the camera was on;
        # facades.json does not keep it, so use the footprint order via the stored photo side
        nx, nz = (b[1] - a[1]) / wl, -(b[0] - a[0]) / wl
        side = m.get("normal")
        if side:
            nx, nz = side
        lit = "sun" if nx * SUN[0] + nz * SUN[1] > 0.2 else "shade"
        # a simpler and safer test where the normal's sign is unknown: bright walls are sunlit
        wallpix = img[free]
        if len(wallpix) > 50:
            lum = float(np.median(wallpix @ np.array([0.3, 0.6, 0.1], np.float32)))
            bluish = float(np.median(wallpix[:, 2]) / (np.median(wallpix[:, 0]) + 1e-3))
            lit = "shade" if (lum < 0.62 and bluish > 1.08) else "sun"
        cls = CLASSES.get(key) or CLASSES.get(key.split("/")[0]) or [(0, "render")]
        # the wall ends at the eave: above it the photo shows roof, not wall. Without a
        # measured eave here, sample no higher than a little above the highest opening.
        tops = [e["y1"] for e in wall["elements"] if e["kind"] in ("window", "door", "sign")]
        wall_top = min(wh, (max(tops) + 0.4) if tops else wh * 0.6)
        zones = []
        for i, (y_from, c) in enumerate(cls):
            y_to = cls[i + 1][0] if i + 1 < len(cls) else wh
            y_samp = min(y_to, max(wall_top, y_from + 0.5))
            r0, r1 = int((1 - min(y_samp, wh) / wh) * hh), int((1 - y_from / wh) * hh)
            pix = img[r0:r1][free[r0:r1]]
            if len(pix) < 30:
                pix = wallpix if len(wallpix) else img.reshape(-1, 3)
            med = np.median(pix, axis=0)
            # A band also holds bits of roof, neighbours and shadow. If a good share of it
            # is clearly coloured (ochre, red, blue ...), that is the paint: take the median
            # of the coloured texels instead of everything.
            sat = (pix.max(axis=1) - pix.min(axis=1)) / (pix.max(axis=1) + 1e-3)
            coloured = pix[(sat > 0.28) & (pix.max(axis=1) > 0.25)]
            if len(coloured) > 0.25 * len(pix):
                med = np.median(coloured, axis=0)
            zones.append({"y0": round(y_from, 2), "y1": round(y_to, 2), "class": c, "lit": lit,
                          "photo_rgb": [round(float(v), 3) for v in med], "albedo": albedo(med, lit)})
        wall["zones"] = zones
        ring = img[rings & mask]
        if len(ring) > 30:
            bright = ring[ring.sum(axis=1) >= np.median(ring.sum(axis=1))]
            wall["trim"] = albedo(np.median(bright, axis=0), lit)
        else:
            wall["trim"] = [0.93, 0.93, 0.91]
        for e in wall["elements"]:
            if e["kind"] == "window" and e.get("layout_source", "GENERATED") == "GENERATED":
                w, h = e["x1"] - e["x0"], e["y1"] - e["y0"]
                if e.get("style") == "shop":
                    e["layout"] = {"cols": max(1, int(round(w / 1.4))), "rows": 1}
                else:
                    e["layout"] = {"cols": 1 if w < 0.95 else (2 if w < 1.7 else 3), "rows": 1, "t_post": bool(h > 1.15 and w > 0.9)}
                e["layout_source"] = "GENERATED"
        # roof covering: the texels above the top zone that are not sky
        top_row = int((1 - min(zones[-1]["y1"], wh * 0.72) / wh) * hh)
        roofpix = img[:top_row][mask[:top_row]]
        if len(roofpix) > 400:
            rr, gg, bb = np.median(roofpix, axis=0)
            if rr > bb * 1.35 and rr > 0.30:
                roofs.setdefault(key.split("/")[0], []).append("red_tile")
            elif rr + gg + bb < 1.2:
                roofs.setdefault(key.split("/")[0], []).append("dark_tile")
    json.dump(doc, open(ELEMENTS, "w", encoding="utf8"), indent=1)
    ov = json.load(open(OVERRIDES, encoding="utf8"))
    for bid, votes in sorted(roofs.items()):
        ov["buildings"].setdefault(bid, {})["roof_cover"] = max(set(votes), key=votes.count)
    # a clear photo overrides the surface-model fit (see docs/facade-review.md)
    ov["buildings"].setdefault("b238", {})["roof"] = {"shape": "gable", "ridge_along": "long", "pitch_deg": 38.0,
                                                       "source": "road photo: tiled pitched roof"}
    json.dump(ov, open(OVERRIDES, "w", encoding="utf8"), indent=1, sort_keys=True)
    print("described", sum(1 for w in doc["walls"].values() if "zones" in w), "walls; roof cover for", len(roofs), "buildings")


main()

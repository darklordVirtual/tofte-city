#!/usr/bin/env python3
"""Facade colours, materials and roofs read BY EYE from the road photos.

The automatic colour estimate (tools/facade_describe.py) called almost every
wall white or grey. Here each described wall is given what a person sees in its
photo: the paint colour of each band as a neutral-light albedo (so a white house
is white, ochre is ochre, falu red is red under the game's sun), the frame and
trim colours, front gables, and for the building the roof shape, which way the
ridge runs relative to the photographed wall, and the covering. These are
judgements from photographs (Statens vegvesen Vegbilder 2024, NLOD), not
measurements; they are marked "by_eye" in the data.

Run after facade_describe.py (it rewrites what that tool estimated):
    python3 tools/facade_byeye.py
Patches data/facade_elements.json (zones, trim, frame, gable elements) and
data/overrides.json (roof, roof_cover).
"""
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import roof_fit  # noqa: E402

ROOT = os.path.dirname(HERE)

W = (0.93, 0.92, 0.89)        # white paint
CREAM = (0.90, 0.86, 0.74)
PALE = (0.90, 0.87, 0.77)     # pale cream render
OCHRE = (0.82, 0.60, 0.26)
OCHRE_L = (0.84, 0.72, 0.42)
YELLOW_L = (0.90, 0.84, 0.56)
RED = (0.56, 0.13, 0.12)      # falu red
LGREY = (0.74, 0.75, 0.73)
GREY = (0.62, 0.62, 0.60)
DGREY = (0.20, 0.21, 0.22)
PBLUE = (0.84, 0.89, 0.92)
BLUEGREY = (0.74, 0.80, 0.84)
GREYGREEN = (0.58, 0.62, 0.60)
SAGE = (0.72, 0.75, 0.68)
BEIGE = (0.72, 0.71, 0.66)
STEEL = (0.76, 0.78, 0.79)
DKRED_FRAME = (0.45, 0.12, 0.14)
TURQ = (0.45, 0.74, 0.71)
BROWN_DOOR = (0.45, 0.28, 0.16)

# wall key -> what the photo shows.
#   zones: bands from the ground up, (top of band in metres or None for "to the top", class, colour)
#   trim: casings, corner boards; frame: window frames if different from trim
#   gables: front gables as (left, right) fractions of the wall AS SEEN from outside, optional "arch"
WALLS = {
    "b015/0": dict(zones=[(3.3, "timber_v", W), (None, "timber", OCHRE)], trim=W, frame=W, gables=[(0.27, 0.68, "steep")]),
    "b089/5": dict(zones=[(None, "timber", SAGE)], trim=W, frame=DKRED_FRAME),
    "b094/0": dict(zones=[(None, "render", W)], trim=W),
    "b094/13": dict(zones=[(None, "render", W)], trim=W),
    "b096/3": dict(zones=[(3.4, "panel", BEIGE), (None, "panel", GREY)], trim=DGREY, frame=DGREY,
                   lettering=[(0.44, 0.71, 5.7, "bibliotek", (0.10, 0.42, 0.38))]),
    "b097/3": dict(zones=[(None, "timber", W)], trim=W),
    "b097/4": dict(zones=[(None, "timber_v", PBLUE)], trim=W, frame=TURQ),
    "b099/0": dict(zones=[(None, "render", CREAM)], trim=W, frame=W),
    "b099/1": dict(zones=[(None, "render", CREAM)], trim=W, frame=W),
    "b099/3": dict(zones=[(None, "render", CREAM)], trim=W, frame=W),
    "b099/4": dict(zones=[(None, "render", CREAM)], trim=W, frame=W, gables=[(0.33, 0.67, "arch")]),
    "b178/2": dict(zones=[(None, "timber", W)], trim=W, frame=W),
    "b178/3": dict(zones=[(None, "timber", W)], trim=W, frame=W),
    "b180/1": dict(zones=[(None, "timber_v", BLUEGREY)], trim=W, frame=W),
    "b189/0": dict(zones=[(None, "timber", RED)], trim=W, frame=W),
    "b189/1": dict(zones=[(0.9, "render", W), (None, "timber", RED)], trim=W, frame=W),
    "b189/11": dict(zones=[(None, "timber", RED)], trim=W),
    "b189/12": dict(zones=[(3.15, "panel", DGREY), (3.5, "timber", RED), (None, "steel", STEEL)], trim=DGREY, frame=DGREY),
    "b192/1": dict(zones=[(None, "render", (0.50, 0.49, 0.45))], trim=(0.30, 0.30, 0.30), frame=W,
                   patches=[(0.38, 0.55, 0.0, 7.0, "brick", (0.58, 0.28, 0.20)), (0.55, 0.92, 3.9, 6.3, "brick", (0.58, 0.28, 0.20))]),
    "b194/1": dict(zones=[(3.2, "render", LGREY), (None, "timber_v", W)], trim=W, frame=DGREY),
    "b194/8": dict(zones=[(None, "timber_v", (0.80, 0.80, 0.76))], trim=W),
    "b196/2": dict(zones=[(None, "panel", (0.80, 0.82, 0.84))], trim=(0.25, 0.42, 0.55), frame=(0.25, 0.42, 0.55), glass="blue"),
    "b196/3": dict(zones=[(None, "render", W)], trim=W),
    "b198/0": dict(zones=[(3.2, "timber", LGREY), (None, "timber", OCHRE_L)], trim=W, frame=W),
    "b198/2": dict(zones=[(3.2, "timber", W), (None, "timber", OCHRE_L)], trim=W, frame=W),
    "b198/3": dict(zones=[(3.2, "timber", BEIGE), (None, "timber", OCHRE_L)], trim=W, frame=W),
    "b202/2": dict(zones=[(None, "timber", W)], trim=W, frame=W),
    "b202/3": dict(zones=[(None, "timber", W)], trim=W, frame=W, gables=[(0.28, 0.72, "wing")]),
    "b213/3": dict(zones=[(None, "timber", W)], trim=W, frame=W, gables=[(0.22, 0.78, "wing")]),
    "b233/2": dict(zones=[(None, "timber", W)], trim=W, frame=W),
    "b234/0": dict(zones=[(2.2, "render", W), (None, "timber", W)], trim=W, frame=W, gables=[(0.38, 0.72, "box")]),
    "b234/1": dict(zones=[(2.2, "render", W), (None, "timber", W)], trim=W, frame=W),
    "b238/0": dict(zones=[(None, "timber", W)], trim=W, frame=W),
    "b240/0": dict(zones=[(None, "timber", (0.70, 0.72, 0.70))], trim=W, frame=W),
    "b240/4": dict(zones=[(None, "timber_v", (0.90, 0.89, 0.81))], trim=W, frame=W),
    "b241/1": dict(zones=[(None, "timber", W)], trim=W, frame=W, gables=[(0.25, 0.72, "wing")]),
    "b292/1": dict(zones=[(4.6, "render", LGREY), (None, "render", (0.86, 0.80, 0.62))], trim=W, frame=W),
    "b292/2": dict(zones=[(None, "render", PALE)], trim=W, frame=W, gables=[(0.31, 0.53)]),
    "b294/1": dict(zones=[(None, "timber_v", W)], trim=W, frame=W),
    "b298/7": dict(zones=[(None, "render", (0.84, 0.78, 0.58))], trim=W, frame=(0.30, 0.45, 0.50)),
    "b298/9": dict(zones=[(None, "render", (0.84, 0.78, 0.58))], trim=W, frame=(0.30, 0.45, 0.50)),
    "b302/1": dict(zones=[(None, "timber_v", PBLUE)], trim=W),
    "b302/10": dict(zones=[(None, "timber_v", GREYGREEN)], trim=W, frame=W),
    "b306/1": dict(zones=[(None, "timber", W)], trim=W),
    "b306/2": dict(zones=[(None, "timber", W)], trim=W, frame=W, gables=[(0.18, 0.86, "wing")]),
    "b306/3": dict(zones=[(None, "timber", W)], trim=W, frame=W),
    "b313/5": dict(zones=[(None, "timber", RED)], trim=W),
    "b313/6": dict(zones=[(None, "timber", RED)], trim=W, frame=W),
    "b319/4": dict(zones=[(2.3, "render", LGREY), (None, "timber_v", W)], trim=W, frame=W, gables=[(0.30, 0.62, "box")]),
    "b379/1": dict(zones=[(None, "timber", W)], trim=W, frame=W),
    "b379/7": dict(zones=[(None, "timber", W)], trim=W, frame=W),
    "b391/9": dict(zones=[(None, "timber", (0.82, 0.83, 0.80))], trim=W, frame=LGREY),
    "b411/2": dict(zones=[(None, "render", W)], trim=W, frame=W),
    "b411/3": dict(zones=[(2.9, "render", (0.88, 0.86, 0.76)), (None, "timber", W)], trim=W, frame=W,
                   gables=[(0.08, 0.44, "wing"), (0.54, 0.92, "wing")]),
}

# Window pane layout and door type as seen, one judgement per wall (not per window):
# (columns, rows, top light) for ordinary windows; shop panes keep their own grid.
WIN = {
    "b015/0": (3, 1, False), "b089/5": (1, 1, False), "b094/13": (1, 1, False), "b096/3": (1, 2, False),
    "b097/3": (1, 1, False), "b097/4": (2, 1, False), "b099/0": (2, 1, True), "b099/1": (2, 1, True),
    "b099/3": (2, 1, True), "b099/4": (2, 1, True), "b178/2": (2, 1, False), "b178/3": (1, 1, False),
    "b189/0": (2, 1, False), "b189/1": (1, 1, False), "b192/1": (2, 1, False), "b194/1": (1, 1, False),
    "b196/2": (2, 1, False), "b196/3": (2, 1, False), "b198/0": (2, 1, False), "b198/2": (2, 1, False),
    "b198/3": (2, 1, False), "b202/2": (2, 1, True), "b202/3": (3, 1, True), "b213/3": (2, 1, False),
    "b233/2": (2, 1, False), "b234/0": (2, 1, False), "b234/1": (2, 1, False), "b238/0": (3, 1, False),
    "b240/0": (1, 1, False), "b240/4": (1, 1, False), "b241/1": (2, 1, False), "b292/1": (2, 1, True),
    "b292/2": (2, 1, True), "b294/1": (3, 1, False), "b298/7": (2, 1, False), "b298/9": (2, 1, False),
    "b302/10": (1, 1, False), "b306/2": (2, 1, False), "b306/3": (1, 1, False), "b313/6": (2, 1, False),
    "b319/4": (2, 1, False), "b379/1": (2, 1, False), "b379/7": (1, 1, False), "b391/9": (2, 1, True),
    "b411/2": (2, 1, False), "b411/3": (2, 1, False),
}
# doors: (colour, glazed)
DOORS = {
    "b099/4": (W, True), "b099/0": (W, True), "b015/0": ((0.45, 0.12, 0.12), False), "b189/0": (W, True),
    "b189/12": (DGREY, True), "b194/1": (DGREY, True), "b196/2": ((0.25, 0.42, 0.55), True), "b096/3": (DGREY, True),
    "b313/6": (DGREY, True), "b391/9": (BROWN_DOOR, False), "b411/3": (W, True), "b292/1": (W, True),
    "b292/2": (W, False), "b234/1": (W, False), "b178/2": (W, True), "b198/3": (W, True), "b298/7": (DGREY, True),
}
# Pane layout read window by window where the pair sheets show it clearly, keyed by
# the window's (x0, y0) in the wall: (columns, rows, T-post). Two rows stand for a
# row of top lights over the casements. Only these four walls have been read this
# way; every other window still has its wall's single judgement.
PER_WINDOW = {
    "b202/3": {(4.6, 4.2): (4, 2, False), (4.45, 1.2): (4, 2, False), (1.35, 1.1): (3, 2, False), (7.85, 1.0): (2, 2, False)},
    "b015/0": {(5.6, 4.45): (3, 2, False), (2.15, 4.85): (2, 1, False), (2.15, 1.55): (1, 1, False)},
    "b198/3": {(2.65, 4.85): (1, 1, False), (5.5, 4.85): (3, 1, False), (8.85, 4.85): (3, 1, False), (13.05, 4.85): (1, 1, False)},
    "b213/3": {(3.6, 4.0): (4, 1, False), (1.5, 1.25): (1, 1, False), (6.85, 1.3): (1, 1, False)},
}

# front gables that show a window in the gable itself
GABLE_WINDOWS = {"b099/4", "b015/0", "b241/1"}
# bargeboards and fascia of front gables where they are not the trim colour
BARGE = {"b015/0": DKRED_FRAME}

# building -> roof as the photos show it.
#   shape: gable | hip | flat (None: keep the surface-model fit or the built default)
#   wall + side: which photographed wall the judgement refers to, and whether that wall is a
#   "gable_end" (ridge runs away from it) or an "eave" side (ridge runs along it)
#   cover: red_tile | dark_tile | grey | brown
ROOFS = {
    "b015": dict(cover="grey"),
    "b089": dict(shape="gable", wall=5, side="gable_end", cover="dark_tile"),
    "b094": dict(shape="flat"),
    "b096": dict(shape="flat"),
    "b097": dict(shape="gable", wall=3, side="gable_end", cover="dark_tile"),
    "b178": dict(shape="gable", wall=3, side="gable_end", cover="dark_tile"),
    "b180": dict(shape="gable", wall=1, side="gable_end", cover="dark_tile", pitch=20),
    "b189": dict(cover="dark_tile"),
    "b192": dict(cover="dark_tile"),
    "b194": dict(shape="flat"),
    "b196": dict(shape="flat"),
    "b198": dict(shape="gable", wall=3, side="eave", cover="dark_tile"),
    "b202": dict(shape="gable", wall=2, side="gable_end", cover="red_tile"),
    "b213": dict(shape="gable", wall=3, side="eave", cover="grey"),
    "b233": dict(shape="gable", wall=2, side="eave", cover="grey"),
    "b234": dict(shape="gable", wall=1, side="gable_end", cover="dark_tile"),
    "b238": dict(shape="gable", wall=0, side="eave", cover="brown", pitch=38),
    "b240": dict(shape="gable", wall=0, side="gable_end", cover="dark_tile"),
    "b241": dict(shape="gable", wall=1, side="eave", cover="brown"),
    "b292": dict(cover="red_tile"),
    "b294": dict(cover="dark_tile"),
    "b298": dict(cover="dark_tile"),
    "b302": dict(shape="flat"),
    "b306": dict(shape="gable", wall=1, side="gable_end", cover="dark_tile"),
    "b313": dict(cover="dark_tile"),
    "b319": dict(shape="gable", wall=4, side="eave", cover="dark_tile"),
    "b379": dict(shape="gable", wall=1, side="gable_end", cover="red_tile"),
    "b391": dict(shape="flat"),
    "b411": dict(shape="gable", wall=2, side="gable_end", cover="dark_tile"),
}


def main():
    fe_path = os.path.join(ROOT, "data", "facade_elements.json")
    ov_path = os.path.join(ROOT, "data", "overrides.json")
    fe = json.load(open(fe_path, encoding="utf8"))
    ov = json.load(open(ov_path, encoding="utf8"))
    data = json.load(open(os.path.join(ROOT, "data", "tofte.json"), encoding="utf8"))
    facades = json.load(open(os.path.join(ROOT, "data", "facades.json"), encoding="utf8"))["buildings"]
    blds = {b["id"]: b for b in data["buildings"]}

    for key, spec in WALLS.items():
        wall = fe["walls"].get(key)
        if wall is None:
            print("not described:", key)
            continue
        bid, edge = key.split("/")
        ph = next(p for p in facades[bid] if int(p["edge"]) == int(edge))
        top = round(float(ph["y1"]) - float(ph["y0"]), 2)
        zones, y = [], 0.0
        for zt, cls, rgb in spec["zones"]:
            y1 = top if zt is None else zt
            zones.append({"y0": y, "y1": y1, "class": cls, "albedo": [round(c, 3) for c in rgb], "source": "by_eye"})
            y = y1
        wall["zones"] = zones
        wall["trim"] = list(spec["trim"])
        if "frame" in spec:
            wall["frame"] = list(spec["frame"])
        wall["elements"] = [e for e in wall["elements"] if e["kind"] not in ("gable", "patch", "lettering")]
        if "glass" in spec:
            wall["glass"] = spec["glass"]
        if key in BARGE:
            wall["barge"] = list(BARGE[key])
        for e in wall["elements"]:
            if e["kind"] == "window" and e.get("style") != "shop" and key in WIN:
                c, r, t = WIN[key]
                e["layout"] = {"cols": c, "rows": r, "t_post": t}
                e["layout_source"] = "by_eye, one judgement for the wall"
            if e["kind"] == "window" and (e["x0"], e["y0"]) in PER_WINDOW.get(key, {}):
                c, r, t = PER_WINDOW[key][(e["x0"], e["y0"])]
                e["layout"] = {"cols": c, "rows": r, "t_post": t}
                e["layout_source"] = "by_eye, this window"
                e.pop("style", None)
            elif e["kind"] == "door" and key in DOORS:
                e["color"] = list(DOORS[key][0])
                e["glazed"] = DOORS[key][1]
                e["door_source"] = "by_eye, one judgement for the wall"
        # fractions as seen from outside -> metres along the wall from its start vertex
        a, b = ph["a"], ph["b"]
        ln = math.hypot(b[0] - a[0], b[1] - a[1])
        dx, dz = (b[0] - a[0]) / ln, (b[1] - a[1]) / ln
        fp = blds[bid]["footprint"]
        cx = sum(p[0] for p in fp) / len(fp)
        cz = sum(p[1] for p in fp) / len(fp)
        nx, nz = dz, -dx
        if nx * ((a[0] + b[0]) / 2 - cx) + nz * ((a[1] + b[1]) / 2 - cz) < 0:
            nx, nz = -nx, -nz
        mirrored = dx * nz + dz * (-nx) < 0   # the viewer's right is (nz, -nx)
        for g in spec.get("gables", []):
            f0, f1 = (1 - g[1], 1 - g[0]) if mirrored else (g[0], g[1])
            el = {"kind": "gable", "x0": round(f0 * ln, 2), "x1": round(f1 * ln, 2), "source": "by_eye"}
            # a front gable reaches about to the ridge (surface model), but no steeper than 60 degrees
            half = (f1 - f0) * ln / 2
            eave_h, ridge_h = blds[bid].get("eave_height_m"), blds[bid].get("ridge_height_m")
            if len(g) > 2 and g[2] == "wing":
                el["to_ridge"] = True       # a cross wing: full height, its own ridge near the main one
            if len(g) > 2 and g[2] == "box":
                el["box"] = True            # flat-roofed box dormer
                el["window"] = True
                el["rise"] = 1.5
            elif el.get("arch"):
                el["rise"] = round(half * 0.75, 2)
            elif len(g) > 2 and g[2] == "steep":
                el["rise"] = round(half * 1.55, 2)
            elif eave_h and ridge_h and ridge_h > eave_h:
                el["rise"] = round(max(min((ridge_h - eave_h) * 0.92, half * 1.7), half * 0.85), 2)
            else:
                el["rise"] = round(half * 1.2, 2)
            if len(g) > 2 and g[2] == "arch":
                el["arch"] = True
            if key in GABLE_WINDOWS:
                el["window"] = True
            wall["elements"].append(el)
        for f0, f1, y0, y1, cls, rgb in spec.get("patches", []):
            a0, a1 = (1 - f1, 1 - f0) if mirrored else (f0, f1)
            wall["elements"].append({"kind": "patch", "x0": round(a0 * ln, 2), "x1": round(a1 * ln, 2), "y0": y0, "y1": y1,
                                     "class": cls, "color": list(rgb), "source": "by_eye"})
        for f0, f1, yc, text, rgb in spec.get("lettering", []):
            a0, a1 = (1 - f1, 1 - f0) if mirrored else (f0, f1)
            h = (a1 - a0) * ln / (0.52 * len(text))   # letter height that makes the word about this wide
            wall["elements"].append({"kind": "lettering", "x0": round(a0 * ln, 2), "x1": round(a1 * ln, 2),
                                     "y0": round(yc - h / 2, 2), "y1": round(yc + h / 2, 2), "text": text,
                                     "color": list(rgb), "source": "by_eye"})

    for bid, spec in ROOFS.items():
        rec = ov["buildings"].setdefault(bid, {})
        if "cover" in spec:
            rec["roof_cover"] = spec["cover"]
        shape = spec.get("shape")
        if shape is None:
            continue
        b = blds[bid]
        roof = {"shape": shape, "pitch_deg": 0.0, "source": "road photo, by eye"}
        if shape == "gable":
            c, u, v, hl, hw = roof_fit.obb(b)
            ph = next(p for p in facades[bid] if int(p["edge"]) == int(spec["wall"]))
            ln = math.hypot(ph["b"][0] - ph["a"][0], ph["b"][1] - ph["a"][1])
            wx, wz = (ph["b"][0] - ph["a"][0]) / ln, (ph["b"][1] - ph["a"][1]) / ln
            wall_along_long = abs(wx * u[0] + wz * u[1]) > 0.7
            ridge_long = wall_along_long if spec["side"] == "eave" else not wall_along_long
            roof["ridge_along"] = "long" if ridge_long else "short"
            half = hw if ridge_long else hl
            pitch = spec.get("pitch")
            if pitch is None:
                eave = b.get("eave_height_m")
                ridge = b.get("ridge_height_m")
                pitch = math.degrees(math.atan((ridge - eave) / half)) if eave and ridge and ridge > eave else 32.0
            roof["pitch_deg"] = round(min(max(pitch, 14.0), 48.0), 1)
        rec["roof"] = roof

    for path, doc in ((fe_path, fe), (ov_path, ov)):
        with open(path, "w", encoding="utf8") as f:
            json.dump(doc, f, indent=1, sort_keys=True)
            f.write("\n")
    print("walls described by eye:", len(WALLS), "roofs:", len(ROOFS))


if __name__ == "__main__":
    main()

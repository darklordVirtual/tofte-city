"""Decoder for reference/browser-prototype/data.js, a port of parse() in world.js.

Returns plain Python structures in the local frame ([x, z], x east, z south).
Standard library only.
"""
import math
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA_JS = os.path.join(ROOT, "reference", "browser-prototype", "data.js")

# From world.js
NAMES = ['Barlindveien', 'Smerlingveien', 'Skjæraveien', 'Måkeveien', 'Myrveien', 'Klokkeveien',
         'Ringveien', 'Lindeveien', 'Hageveien', 'Vidsynveien', 'Skoledalen', 'Kyststien',
         'Vestre Strandvei', 'Østre Strandvei']
BOUNDS = {"x0": -396, "x1": 456, "z0": -396, "z1": 296}
POIS = [("Uno-X", 6, -20), ("Vinmonopolet", 103, -28), ("Tofte legesenter", -44, 54),
        ("Hurum folkebibliotek", -30, 42), ("Extra · Posten", 318, -212), ("Coop Byggmix", 306, -192),
        ("Kiwi", 276, -158), ("Boots apotek", 251, -114), ("Tofte skole", -150, -54),
        ("Doktorgården barnehage", -312, 50), ("Apotekerstranda", -255, 160),
        ("Saltkraftverket", 443, -314)]
DEM = {"x0": -420, "y0": -320, "st": 20, "nx": 46, "ny": 38}
ROADW = {"P": 7, "U": 6, "R": 5, "S": 3.6, "F": 2, "C": 2.6, "T": 1.6, "X": 1.8}

BUILDING_TYPES = {"h": "house", "g": "outbuilding", "t": "terrace", "a": "apartments", "r": "retail",
                  "i": "industrial", "c": "civic", "k": "religious", "s": "school", "o": "office"}
ROAD_CLASSES = {"P": "primary", "U": "unclassified", "R": "residential", "S": "service",
                "F": "footway", "C": "cycleway", "T": "path", "X": "steps"}
ROAD_FLAGS = {"g": "gravel", "d": "driveway", "a": "parking_aisle", "z": "crossing",
              "o": "oneway", "b": "bridge"}
# Area kinds are single letters in data.js. The mapping is inferred from how the
# prototype draws each kind (colours on its map) and from the counts in SDD 4.1.
AREA_KINDS = {"b": "beach", "o": "bare_rock", "k": "parking", "i": "sports_pitch", "g": "playground",
              "s": "school_grounds", "m": "pier", "w": "breakwater", "n": "industrial_landuse",
              "f": "fitness_station"}


def _dec(n, u):
    x, y = n[0], n[1]
    p = [[x * u, -y * u]]
    for i in range(2, len(n), 2):
        x += n[i]
        y += n[i + 1]
        p.append([x * u, -y * u])
    return p


def load(path=DATA_JS):
    with open(path, encoding="utf8") as f:
        raw = f.read()
    raw = raw[raw.index("`") + 1:raw.rindex("`")]
    sec = {k: [] for k in "BRAWNHK"}
    cur = None
    for line in raw.strip().split("\n"):
        if line.startswith("#"):
            cur = line[1]
            continue
        sec[cur].append(line)

    buildings = []
    for l in sec["B"]:
        t = l.split(" ")
        m = re.fullmatch(r"([a-zA-Z])(\d*)", t[0])
        n = [float(v) for v in t[1:]]
        code = m.group(1)
        b = {"type": BUILDING_TYPES[code.lower()], "osm_levels": int(m.group(2)) if m.group(2) else None}
        if code.islower():  # rectangle: centre, length, width, angle
            cx, cz, length, width = n[0] / 4, -n[1] / 4, n[2] / 10, n[3] / 10
            a = math.radians(n[4])
            ux, uz = math.cos(a), -math.sin(a)
            vx, vz = -uz, ux
            hl, hw = length / 2, width / 2
            b["footprint"] = [[cx + sx * hl * ux + sy * hw * vx, cz + sx * hl * uz + sy * hw * vz]
                              for sx, sy in ((1, 1), (-1, 1), (-1, -1), (1, -1))]
            b["rect"] = {"cx": cx, "cz": cz, "length_m": length, "width_m": width,
                         "axis_x": ux, "axis_z": uz}
        else:
            b["footprint"] = _dec(n, 0.5)
        buildings.append(b)

    roads = []
    for l in sec["R"]:
        t = l.split(" ")
        m = re.fullmatch(r"([A-Z])(\d*)([a-z]*)", t[0])
        cls, fl = m.group(1), m.group(3)
        w = ROADW[cls]
        if "d" in fl:
            w = 3
        if "a" in fl:
            w = 5
        roads.append({"class": ROAD_CLASSES[cls], "name": NAMES[int(m.group(2))] if m.group(2) else None,
                      "flags": [ROAD_FLAGS[c] for c in fl], "assumed_width_m": w,
                      "points": _dec([float(v) for v in t[1:]], 0.5)})

    areas = []
    for l in sec["A"]:
        t = l.split(" ")
        areas.append({"kind": AREA_KINDS[t[0][1]], "closed": t[0][0] == "A",
                      "points": _dec([float(v) for v in t[1:]], 0.5)})

    coast = []
    for l in sec["W"]:
        n = [float(v) for v in l.split(" ")[1:]]
        coast.append(_dec(n, 0.5))  # stored north-positive in data.js, _dec flips to z south

    bus, cross = [], []
    for l in sec["N"]:
        t = l.split(" ")
        (bus if t[0] == "Nb" else cross).append([float(t[1]) / 2, -float(t[2]) / 2])

    # DEM rows in data.js run from south to north. Flip so row 0 is the north edge.
    rows = []
    for l in sec["H"]:
        v, row = 0.0, []
        for i, s in enumerate(l.split(" ")):
            v = float(s) if i == 0 else v + float(s)
            row.append(v * 0.25)
        rows.append(row)
    rows.reverse()
    cls_rows = []
    for l in sec["K"]:
        cls_rows.append("".join(ch * int(c) for c, ch in re.findall(r"(\d+)([A-Z])", l)))
    cls_rows.reverse()
    z0 = -(DEM["y0"] + DEM["st"] * (DEM["ny"] - 1))
    terrain = {"x0": DEM["x0"], "z0": z0, "step_m": DEM["st"], "cols": DEM["nx"], "rows": DEM["ny"],
               "heights_m": rows, "landcover": cls_rows}
    return {"buildings": buildings, "roads": roads, "areas": areas, "coast": coast,
            "bus_stops": bus, "crossings": cross, "terrain": terrain}

#!/usr/bin/env python3
"""Fetch real roadside objects for the Tofte area from NVDB into data/nvdb.json.

Source: Nasjonal vegdatabank (NVDB), Statens vegvesen, API Les V4, open without a
key. Licence: Norsk lisens for offentlige data (NLOD).

Positions are in the game's local frame (x east, z south, metres). An object's
own surveyed geometry is used when it has one inside the area ("exact": true).
Otherwise the object is only known as a position along the road centreline plus
a side (left or right of the road link's direction); it is then moved sideways
from the centreline using the NVDB road network's own direction, and marked
"exact": false. How far sideways is decided by the world build, not here.

Run: python3 tools/fetch_nvdb.py
"""
import datetime
import json
import math
import os
import re
import sys
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import geo  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "data", "nvdb.json")
API = "https://nvdbapiles.atlas.vegvesen.no"
HEADERS = {"X-Client": "asset-fetch", "Accept": "application/json"}

# The area of the dataset's height grid, with a small margin.
X0, X1, Z0, Z1 = -420.0, 480.0, -420.0, 320.0

# NVDB object type ids (checked against the catalogue 2026-12-27).
T_GUARDRAIL, T_FENCE, T_KERB, T_SHELTER, T_SIDEWALK, T_WALL = 5, 7, 9, 25, 48, 62
T_LIGHT, T_SIGNPOST, T_SIGN, T_HUMP, T_SPEED, T_DIVIDER, T_CROSSING, T_WIDTH = 87, 95, 96, 103, 105, 172, 174, 838
T_LOWERED_KERB, T_BIN, T_MANHOLE, T_MAST, T_BOARD, T_TACTILE = 10, 27, 83, 181, 766, 859


def get(url):
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=90) as r:
        return json.load(r)


def bbox_wgs84():
    lats, lons = [], []
    for x in (X0, X1):
        for z in (Z0, Z1):
            lat, lon = geo.local_to_wgs84(x, z)
            lats.append(lat)
            lons.append(lon)
    return "%.6f,%.6f,%.6f,%.6f" % (min(lons), min(lats), max(lons), max(lats))


def fetch_all(url):
    out = []
    while url:
        page = get(url)
        objs = page.get("objekter", [])
        out.extend(objs)
        nxt = page.get("metadata", {}).get("neste")
        if not objs or not nxt:
            break
        url = nxt["href"]
        if "/api/v4/" not in url:  # the href leaves out the API prefix
            url = re.sub(r"^https://[^/]+/", lambda m: m.group(0), url)
            url = url.replace(API + "/vegobjekter/", API + "/vegobjekter/api/v4/vegobjekter/", 1)
            url = url.replace(API + "/veglenkesekvenser/", API + "/vegnett/api/v4/veglenkesekvenser/", 1)
    return out


def parse_wkt(wkt):
    """WKT to (kind, [(x, z), ...]) in the local frame. The API gives WGS84 as
    lon lat in some places and lat lon in others; latitude here is always the
    value near 59.5."""
    if not wkt:
        return None, []
    kind = wkt.split("(")[0].strip().split(" ")[0].upper()
    pts = []
    for m in re.finditer(r"(-?\d+\.?\d*)\s+(-?\d+\.?\d*)(?:\s+-?\d+\.?\d*)?", wkt):
        a, b = float(m.group(1)), float(m.group(2))
        if 57.0 < a < 62.0 and 8.0 < b < 13.0:
            lat, lon = a, b
        elif 57.0 < b < 62.0 and 8.0 < a < 13.0:
            lat, lon = b, a
        else:
            return kind, []  # not a position in this part of the country
        x, z = geo.wgs84_to_local(lat, lon)
        pts.append((x, z))
    return kind, pts


def inside(p, margin=0.0):
    return X0 - margin <= p[0] <= X1 + margin and Z0 - margin <= p[1] <= Z1 + margin


def rnd(pts):
    out = []
    for p in pts:
        q = [round(p[0], 2), round(p[1], 2)]
        if not out or out[-1] != q:
            out.append(q)
    return out


def props(o):
    return {e["navn"]: e.get("verdi") for e in o.get("egenskaper", [])}


class Network:
    """Road link geometry, to turn 'left/right of the link' into a direction."""

    def __init__(self, bbox):
        self.links = {}
        url = "%s/vegnett/api/v4/veglenkesekvenser/segmentert?kartutsnitt=%s&srid=4326" % (API, bbox)
        for seg in fetch_all(url):
            _, pts = parse_wkt(seg.get("geometri", {}).get("wkt"))
            if len(pts) < 2:
                continue
            self.links.setdefault(seg["veglenkesekvensid"], []).append(
                (float(seg["startposisjon"]), float(seg["sluttposisjon"]), pts))

    def left_normal(self, link_id, rel, near):
        """Unit vector to the left of the link's direction at the place on the
        link closest to `near`, or None."""
        best = None
        for a, b, pts in self.links.get(link_id, []):
            if not (a - 1e-6 <= rel <= b + 1e-6):
                continue
            for i in range(len(pts) - 1):
                p, q = pts[i], pts[i + 1]
                dx, dz = q[0] - p[0], q[1] - p[1]
                ln = math.hypot(dx, dz)
                if ln < 0.01:
                    continue
                t = max(0.0, min(1.0, ((near[0] - p[0]) * dx + (near[1] - p[1]) * dz) / (ln * ln)))
                dist = math.hypot(near[0] - p[0] - dx * t, near[1] - p[1] - dz * t)
                if best is None or dist < best[0]:
                    # x east, z south: left of direction (dx, dz) is (dz, -dx)
                    best = (dist, (dz / ln, -dx / ln))
        return best[1] if best else None


def placement(o, net):
    """(points, exact, side, left) for an object."""
    g = o.get("geometri", {})
    kind, pts = parse_wkt(g.get("wkt"))
    exact = bool(g.get("egengeometri")) and bool(pts) and any(inside(p, 30.0) for p in pts)
    lok = o.get("lokasjon", {})
    _, cpts = parse_wkt(lok.get("geometri", {}).get("wkt"))
    side = ""
    left = None
    st = lok.get("stedfestinger", [])
    if st:
        side = st[0].get("sideposisjon") or ""
        if cpts and net is not None:
            rel = st[0].get("relativPosisjon", st[0].get("startposisjon", 0.0))
            left = net.left_normal(st[0].get("veglenkesekvensid"), float(rel), cpts[0])
    if not exact:
        pts = cpts
    return pts, exact, side, left, cpts


def main():
    bbox = bbox_wgs84()
    net = Network(bbox)

    def objs(tid):
        url = "%s/vegobjekter/api/v4/vegobjekter/%d?kartutsnitt=%s&srid=4326&inkluder=egenskaper,geometri,lokasjon,relasjoner" % (
            API, tid, bbox)
        return sorted(fetch_all(url), key=lambda o: o["id"])

    def point_layer(tid, extra):
        out = []
        for o in objs(tid):
            pts, exact, side, left, cpts = placement(o, net)
            if not pts or not inside(pts[0]):
                continue
            rec = {"id": o["id"], "x": round(pts[0][0], 2), "z": round(pts[0][1], 2), "exact": exact}
            if cpts:
                rec["road"] = [round(cpts[0][0], 2), round(cpts[0][1], 2)]
            rec["side"] = side
            if left is not None:
                rec["left"] = [round(left[0], 3), round(left[1], 3)]
            rec.update(extra(o, props(o)))
            out.append(rec)
        return out

    def line_layer(tid, extra, want_kind=None):
        out = []
        for o in objs(tid):
            pts, exact, side, left, _ = placement(o, net)
            pts = [p for p in pts if inside(p, 40.0)]
            if len(pts) < 2:
                continue
            rec = {"id": o["id"], "exact": exact, "points": rnd(pts)}
            if not exact:
                rec["side"] = side
            rec.update(extra(o, props(o)))
            out.append(rec)
        return out

    def poly_layer(tid, extra):
        out = []
        for o in objs(tid):
            kind, pts = parse_wkt(o.get("geometri", {}).get("wkt"))
            exact = bool(o.get("geometri", {}).get("egengeometri")) and kind == "POLYGON"
            _, cpts = parse_wkt(o.get("lokasjon", {}).get("geometri", {}).get("wkt"))
            if not exact:
                pts = cpts[:1]
            if not pts or not inside(pts[0]):
                continue
            rec = {"id": o["id"], "exact": exact, "points": rnd(pts)}
            rec.update(extra(o, props(o)))
            out.append(rec)
        return out

    def sign_extra(o, p):
        full = p.get("Skiltnummer") or ""
        no = full.split(" - ")[0].strip()
        post = None
        for rel in o.get("relasjoner", {}).get("foreldre", []):
            if rel.get("type", {}).get("id") == T_SIGNPOST and rel.get("vegobjekter"):
                post = rel["vegobjekter"][0]
        rec = {"no": no, "name": full.split(" - ", 1)[1] if " - " in full else "", "post": post,
               "facing": p.get("Ansiktsside, rettet mot") or ""}
        for key in ("Tekst", "Fartsgrense", "Størrelse"):
            if p.get(key) is not None:
                rec[key.lower().replace("ø", "o")] = p[key]
        return rec

    def num(v):
        try:
            return float(v)
        except (TypeError, ValueError):
            return None

    # Mast type, visible length and arm come from the Lysmast objects, matched
    # to the lighting points by their place on the road centreline.
    masts = []
    for o in objs(T_MAST):
        _, cpts = parse_wkt(o.get("lokasjon", {}).get("geometri", {}).get("wkt"))
        if cpts:
            pr = props(o)
            masts.append((cpts[0], pr.get("Type") or "", num(pr.get("Mastelengde, synlig")), pr.get("Utligger") or ""))

    def light_extra(o, p):
        rec = {"owner": p.get("Eier") or ""}
        _, cpts = parse_wkt(o.get("lokasjon", {}).get("geometri", {}).get("wkt"))
        if cpts:
            best = min(masts, key=lambda m: math.hypot(m[0][0] - cpts[0][0], m[0][1] - cpts[0][1]), default=None)
            if best and math.hypot(best[0][0] - cpts[0][0], best[0][1] - cpts[0][1]) < 1.5:
                rec["mast"] = best[1]
                if best[2] is not None:
                    rec["height"] = best[2]
                if best[3]:
                    rec["arm"] = best[3] == "Ja"
        return rec

    data = {
        "meta": {
            "source": "Nasjonal vegdatabank (NVDB), Statens vegvesen, API Les V4",
            "url": API,
            "licence": "NLOD (Norsk lisens for offentlige data)",
            "fetched": datetime.date.today().isoformat(),
            "frame": "x east, z south, metres; same origin as data/tofte.json",
            "area": [X0, Z0, X1, Z1],
            "note": "exact=true: the object's own surveyed geometry. exact=false: only a place along the "
                    "road centreline and a side (V left, H right of the link direction; 'left' is that "
                    "direction's unit normal).",
        },
        "lights": point_layer(T_LIGHT, light_extra),
        "signs": point_layer(T_SIGN, sign_extra),
        "humps": point_layer(T_HUMP, lambda o, p: {"type": p.get("Type") or ""}),
        "kerbs": line_layer(T_KERB, lambda o, p: {"material": p.get("Materialtype") or ""}),
        "sidewalks": line_layer(T_SIDEWALK, lambda o, p: {"width": num(p.get("Bredde, gjennomsnitt")),
                                                          "surface": p.get("Belegning") or ""}),
        "guardrails": line_layer(T_GUARDRAIL, lambda o, p: {"type": p.get("Rekkverkstype") or "",
                                                            "height": num(p.get("Høyde, dimensjonerende"))}),
        "fences": line_layer(T_FENCE, lambda o, p: {"type": p.get("Type") or "",
                                                    "height": num(p.get("Høyde, gjennomsnitt"))}),
        "walls": line_layer(T_WALL, lambda o, p: {"type": p.get("Type") or "",
                                                  "height": num(p.get("Høyde, synlig, gjennomsnitt"))}),
        "dividers": line_layer(T_DIVIDER, lambda o, p: {"width": num(p.get("Bredde")),
                                                        "surface": p.get("Belegning") or ""}),
        "speed_limits": line_layer(T_SPEED, lambda o, p: {"kmh": p.get("Fartsgrense")}),
        "road_widths": line_layer(T_WIDTH, lambda o, p: {"width": num(p.get("Dekkebredde")) or num(p.get("Kjørebanebredde"))}),
        "crossings": poly_layer(T_CROSSING, lambda o, p: {"raised": p.get("Hevet") == "Ja",
                                                          "island": p.get("Trafikkøy") == "Ja"}),
        "manholes": point_layer(T_MANHOLE, lambda o, p: {"cover": p.get("Lokk/rist, type") or "",
                                                         "place": p.get("Plassering") or ""}),
        "lowered_kerbs": point_layer(T_LOWERED_KERB, lambda o, p: {"length": num(p.get("Lengde"))}),
        "bins": point_layer(T_BIN, lambda o, p: {"type": p.get("Type") or ""}),
        "timetables": point_layer(T_BOARD, lambda o, p: {"mount": p.get("Oppsettingsutstyr") or ""}),
        "tactile": line_layer(T_TACTILE, lambda o, p: {"use": p.get("Bruksområde") or ""}),
        "shelters": poly_layer(T_SHELTER, lambda o, p: {"material": p.get("Materialtype") or ""}),
    }
    with open(OUT, "w", encoding="utf8") as f:
        json.dump(data, f, ensure_ascii=False, separators=(",", ":"), sort_keys=False)
        f.write("\n")
    for k, v in data.items():
        if k == "meta":
            continue
        exact = sum(1 for r in v if r.get("exact"))
        print("%-13s %4d  (%d with own geometry)" % (k, len(v), exact))
    print(os.path.getsize(OUT), "bytes ->", OUT)


if __name__ == "__main__":
    main()

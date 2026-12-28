"""Resolve the anchored poses in tests/poses.json to fixed coordinates, once,
from data/tofte.json (docs/test-plan.md). Poses that already have x and z are
left alone. Standard library only."""
import json
import math
import os
import struct

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
D = json.load(open(os.path.join(ROOT, "data", "tofte.json"), encoding="utf8"))
with open(os.path.join(ROOT, "data", "height_2m.bin"), "rb") as f:
    _, COLS, ROWS, X0, Z0, STEP = struct.unpack("<4sIIfff", f.read(24))
    H = struct.unpack("<%df" % (COLS * ROWS), f.read())


def ground(x, z):
    c = min(COLS - 1, max(0, round((x - X0) / STEP)))
    r = min(ROWS - 1, max(0, round((z - Z0) / STEP)))
    return H[r * COLS + c]


def bearing(a, b):
    """Compass bearing from a to b: 0 = north (-z), 90 = east (+x)."""
    return round(math.degrees(math.atan2(b[0] - a[0], -(b[1] - a[1]))) % 360, 1)


def poi(name):
    p = next(p for p in D["pois"] if p["name"].startswith(name))
    return (p["x"], p["z"])


B = D["meta"]["play_bounds"]


def inside(p, margin=20):
    return B["x0"] + margin <= p[0] <= B["x1"] - margin and B["z0"] + margin <= p[1] <= B["z1"] - margin


def road_points(name=None, cls=None):
    """(point, next, previous) for every vertex inside the play area."""
    return [q for q in _road_points(name, cls) if inside(q[0])]


def _road_points(name=None, cls=None):
    out = []
    for r in D["roads"]:
        if (name and r["name"] == name) or (cls and r["class"] == cls):
            pts = r["points"]
            for i, p in enumerate(pts):
                out.append((tuple(p), tuple(pts[min(i + 1, len(pts) - 1)]), tuple(pts[max(i - 1, 0)])))
    return out


def centroid(pts):
    return (sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts))


def resolve(pose):
    n = pose["name"]
    if n == "vestre_strandvei_beach":
        beaches = [centroid(a["points"]) for a in D["areas"] if a["kind"] == "beach"]
        p, nxt, _ = min(road_points("Vestre Strandvei"),
                        key=lambda q: min(math.dist(q[0], b) for b in beaches))
        b = min(beaches, key=lambda b: math.dist(p, b))
        return p, (bearing(p, nxt) + bearing(p, b)) / 2 if abs(bearing(p, nxt) - bearing(p, b)) < 180 else bearing(p, nxt)
    if n == "ostre_strandvei_shops":
        k = poi("Kiwi")
        cands = [q for q in road_points("Østre Strandvei") if 50 < math.dist(q[0], k) < 90]
        p = min(cands, key=lambda q: q[0][0])[0]
        return p, bearing(p, k)
    if n == "skoledalen_crest":
        p, nxt, prv = max(road_points("Skoledalen"), key=lambda q: ground(*q[0]))
        return p, bearing(p, (0.0, 0.0))  # the road runs down to the origin junction
    if n == "tofte_skole":
        s = poi("Tofte skole")
        cands = [q[0] for q in road_points(cls="residential") + road_points(cls="primary")
                 if 35 < math.dist(q[0], s) < 60]
        p = min(cands, key=lambda q: abs(math.dist(q, s) - 45))
        return p, bearing(p, s)
    if n == "ringveien_gardens":
        pts = road_points("Ringveien")
        p, nxt, _ = pts[len(pts) // 2]
        return p, bearing(p, nxt)
    if n == "apotekerstranda_shore":
        s = poi("Apotekerstranda")
        best = None
        for dx in range(-30, 31, 2):
            for dz in range(-30, 31, 2):
                q = (s[0] + dx, s[1] + dz)
                g = ground(*q)
                if 0.3 < g < 1.2 and (best is None or math.dist(q, s) < math.dist(best, s)):
                    best = q
        p = best or s
        return p, bearing(p, (p[0] + 40, p[1] + 25))
    if n == "pier":
        piers = [a["points"] for a in D["areas"] if a["kind"] == "pier"]
        length = lambda pts: sum(math.dist(pts[i], pts[i + 1]) for i in range(len(pts) - 1))
        pts = max(piers, key=length)
        a, b = tuple(pts[0]), tuple(pts[-1])
        sea, land = (a, b) if ground(*a) < ground(*b) else (b, a)
        return sea, bearing(sea, land)
    if n == "west_hill_path":
        cands = [q[0] for q in road_points(cls="path") if q[0][0] < -150]
        p = max(cands, key=lambda q: ground(*q))
        return p, 100.0
    return None


def main():
    path = os.path.join(ROOT, "tests", "poses.json")
    doc = json.load(open(path, encoding="utf8"))
    for pose in doc["poses"]:
        if pose.get("x") is not None:
            continue
        p, yaw = resolve(pose)
        pose["x"], pose["z"], pose["yaw_deg"] = round(p[0], 1), round(p[1], 1), round(yaw, 1)
        print(pose["id"], pose["name"], pose["x"], pose["z"], pose["yaw_deg"])
    doc["status"] = "coordinates fixed. Poses 3 to 10 were resolved from data/tofte.json by tools/resolve_poses.py."
    with open(path, "w", encoding="utf8") as f:
        json.dump(doc, f, ensure_ascii=False, indent=2)
        f.write("\n")


if __name__ == "__main__":
    main()

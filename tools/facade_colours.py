#!/usr/bin/env python3
"""Real wall colours from Statens vegvesen's 360 degree road photos.

Source: Vegbilder (Statens vegvesen), licence NLOD. The photos cover Fv281
through Tofte, one every 5 m, with position and heading. For each building
with a wall that faces the road and is not hidden behind another building,
the wall is located in the nearest panorama and its dominant colour is read.

Only the colour (three numbers per building) goes into data/overrides.json.
The photos stay in data/cache/vegbilder/ and are not committed.

Uses macOS `sips` to decode JPEG (no Python image library is installed).
Run: python3 tools/facade_colours.py [--debug DIR]
"""
import json
import math
import os
import struct
import subprocess
import sys
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import elevation  # noqa: E402
import geo  # noqa: E402

ROOT = os.path.dirname(HERE)
CACHE = os.path.join(ROOT, "data", "cache", "vegbilder")
OUT = os.path.join(ROOT, "data", "overrides.json")
WFS = ("https://ogckart-sn1.atlas.vegvesen.no/vegbilder_1_0/ows?service=WFS&version=2.0.0"
       "&request=GetFeature&typeNames=vegbilder_1_0:%s&outputFormat=application/json"
       "&srsName=EPSG:4326&count=5000&bbox=%f,%f,%f,%f,urn:ogc:def:crs:EPSG::4326")
LAYER = "Vegbilder_360_2024"
CAMERA_HEIGHT_M = 2.4     # assumed: camera on the roof of the survey car
MAX_DIST_M = 55.0
MIN_DIST_M = 6.0
PANO_W, PANO_H = 2048, 1024


def http(url):
    req = urllib.request.Request(url, headers={"User-Agent": "asset-fetch/1.0"})
    with urllib.request.urlopen(req, timeout=180) as r:
        return r.read()


def load_index(bounds):
    lat1, lon0 = geo.local_to_wgs84(bounds[0], bounds[3])
    lat0, lon1 = geo.local_to_wgs84(bounds[1], bounds[2])
    d = json.loads(http(WFS % (LAYER, min(lat0, lat1), lon0, max(lat0, lat1), lon1)))
    panos = []
    for f in d["features"]:
        p = f["properties"]
        lon, lat = f["geometry"]["coordinates"][:2]
        x, z = geo.wgs84_to_local(lat, lon)
        name = p["URL"].split("?")[0].rsplit("/", 1)[1]
        panos.append({"x": x, "z": z, "heading": p["RETNING"], "url": p["URL"], "name": name})
    panos.sort(key=lambda q: q["name"])
    return panos


def load_pano(p):
    os.makedirs(CACHE, exist_ok=True)
    jpg = os.path.join(CACHE, p["name"])
    bmp = jpg[:-4] + ".bmp"
    if not os.path.exists(bmp):
        if not os.path.exists(jpg):
            with open(jpg, "wb") as f:
                f.write(http(p["url"]))
        subprocess.run(["sips", "-z", str(PANO_H), str(PANO_W), "-s", "format", "bmp", jpg, "--out", bmp],
                       check=True, capture_output=True)
        os.remove(jpg)  # keep the small copy only
    b = open(bmp, "rb").read()
    off, = struct.unpack_from("<I", b, 10)
    w, h, _, bpp = struct.unpack_from("<iiHH", b, 18)
    step = bpp // 8
    row = (w * step + 3) & ~3
    return {"b": b, "off": off, "w": w, "h": abs(h), "flip": h > 0, "step": step, "row": row}


def pixel(img, u, v):
    x = int(u * img["w"]) % img["w"]
    y = min(max(int(v * img["h"]), 0), img["h"] - 1)
    if img["flip"]:
        y = img["h"] - 1 - y
    i = img["off"] + y * img["row"] + x * img["step"]
    return img["b"][i + 2], img["b"][i + 1], img["b"][i]


def project(p, cam_y, x, y, z):
    """World point -> (u, v) in the panorama. The image centre looks along the heading."""
    dx, dz = x - p["x"], z - p["z"]
    bearing = math.degrees(math.atan2(dx, -dz))
    dist = math.hypot(dx, dz)
    elev = math.degrees(math.atan2(y - cam_y, dist))
    return (0.5 + (bearing - p["heading"]) / 360.0) % 1.0, 0.5 - elev / 180.0


def seg_hit(a, b, c, d):
    def o(p, q, r):
        return (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0])
    return o(a, b, c) * o(a, b, d) < 0 and o(c, d, a) * o(c, d, b) < 0


def dominant(samples):
    """Mean of the most common colour among the samples (windows and trim are fewer)."""
    bins = {}
    for r, g, b in samples:
        bins.setdefault((r // 32, g // 32, b // 32), []).append((r, g, b))
    best = max(bins.values(), key=len)
    key = (best[0][0] // 32, best[0][1] // 32, best[0][2] // 32)
    group = []
    for k, v in bins.items():
        if all(abs(k[i] - key[i]) <= 1 for i in range(3)):
            group += v
    n = len(group)
    return [sum(c[i] for c in group) / n for i in range(3)], n / len(samples)


def corrected(rgb):
    """A wall in shade photographs blue-grey. Colours with little saturation are
    read as a paint class instead of taken literally: white, light grey or dark.
    This is a judgement, not a measurement."""
    r, g, b = [v / 255.0 for v in rgb]
    hi, lo = max(r, g, b), min(r, g, b)
    lum = 0.3 * r + 0.6 * g + 0.1 * b
    if hi - lo < 0.26 * hi or (b >= r and hi - lo < 0.34 * hi):
        if lum >= 0.40:
            return [0.93, 0.92, 0.88]
        if lum >= 0.30:
            return [0.66, 0.67, 0.66]
        return [round(lum * 1.1, 3)] * 3
    k = min(1.25, 0.95 / hi) if lum < 0.5 else 1.0   # lift colours photographed in shade a little
    return [round(min(v * k, 1.0), 3) for v in (r, g, b)]


def main():
    debug = sys.argv[sys.argv.index("--debug") + 1] if "--debug" in sys.argv else None
    only = set(os.environ.get("ONLY", "").split(",")) - {""}
    data = json.load(open(os.path.join(ROOT, "data", "tofte.json"), encoding="utf8"))
    dtm = elevation.Raster("dtm")
    t = data["terrain"]
    bounds = (t["x0"], t["x0"] + (t["cols"] - 1) * t["step_m"], t["z0"], t["z0"] + (t["rows"] - 1) * t["step_m"])
    panos = load_index(bounds)
    print("panoramas in the area:", len(panos))
    blds = data["buildings"]
    cens = [(sum(p[0] for p in b["footprint"]) / len(b["footprint"]),
             sum(p[1] for p in b["footprint"]) / len(b["footprint"])) for b in blds]
    images = {}
    out = {}
    for bi, b in enumerate(blds):
        if b["ridge_height_m"] is None or (only and b["id"] not in only):
            continue
        fp = b["footprint"]
        cx, cz = cens[bi]
        cands = []
        for i in range(len(fp)):
            a, c = fp[i], fp[(i + 1) % len(fp)]
            ex, ez = c[0] - a[0], c[1] - a[1]
            ln = math.hypot(ex, ez)
            if ln < 3.0:
                continue
            mx, mz = (a[0] + c[0]) / 2, (a[1] + c[1]) / 2
            nx, nz = ez / ln, -ex / ln
            if nx * (mx - cx) + nz * (mz - cz) < 0:
                nx, nz = -nx, -nz
            for pi, p in enumerate(panos):
                dx, dz = p["x"] - mx, p["z"] - mz
                dist = math.hypot(dx, dz)
                if not MIN_DIST_M < dist < MAX_DIST_M:
                    continue
                cosi = (dx * nx + dz * nz) / dist
                if cosi < 0.4:
                    continue
                cands.append((dist / cosi, pi, i))
        cands.sort()
        tried = set()
        for score, pi, i in cands:
            if (pi // 3, i) in tried or len(tried) >= 4:
                continue
            tried.add((pi // 3, i))
            p = panos[pi]
            a, c = fp[i], fp[(i + 1) % len(fp)]
            mid = ((a[0] + c[0]) / 2, (a[1] + c[1]) / 2)
            blocked = False
            for bj, o in enumerate(blds):
                if bj == bi or math.hypot(cens[bj][0] - mid[0], cens[bj][1] - mid[1]) > 80:
                    continue
                of = o["footprint"]
                if any(seg_hit((p["x"], p["z"]), mid, of[k], of[(k + 1) % len(of)]) for k in range(len(of))):
                    blocked = True
                    break
            if blocked:
                continue
            ground = dtm.sample(cx, cz)
            cam_ground = dtm.sample(p["x"], p["z"])
            if ground is None or cam_ground is None:
                continue
            if p["name"] not in images:
                try:
                    images[p["name"]] = load_pano(p)
                except Exception as e:  # a photo that cannot be fetched is skipped
                    print("skip", p["name"], str(e)[:80])
                    images[p["name"]] = None
            img = images[p["name"]]
            if img is None:
                continue
            cam_y = cam_ground + CAMERA_HEIGHT_M
            wall_h = max(2.2, b["ridge_height_m"] * 0.62)
            samples = []
            for st in range(11):
                tt = 0.12 + 0.76 * st / 10
                wx, wz = a[0] + (c[0] - a[0]) * tt, a[1] + (c[1] - a[1]) * tt
                for sh in range(6):
                    wy = ground + wall_h * (0.30 + 0.55 * sh / 5)
                    u, v = project(p, cam_y, wx, wy, wz)
                    samples.append(pixel(img, u, v))
            rgb, share = dominant(samples)
            r, g, bl = rgb
            if g > r * 1.06 and g > bl * 1.12:
                continue  # foliage in front of the wall
            if bl > r * 1.25 and bl > g * 1.08 and bl > 150:
                continue  # sky: the wall is lower than assumed or hidden
            if share < 0.35:
                continue
            out[b["id"]] = {"wall_rgb": corrected(rgb), "raw_rgb": [round(v / 255.0, 3) for v in rgb],
                            "share": round(share, 2),
                            "distance_m": round(math.hypot(p["x"] - mid[0], p["z"] - mid[1]), 1),
                            "photo": p["name"]}
            if debug:
                os.makedirs(debug, exist_ok=True)
                u, v = project(p, cam_y, mid[0], ground + wall_h * 0.5, mid[1])
                x0 = int(u * 8192) - 500
                y0 = int(v * 4096) - 350
                jpg = os.path.join(CACHE, "full_" + p["name"])
                if not os.path.exists(jpg):
                    open(jpg, "wb").write(http(p["url"]))
                subprocess.run(["sips", "-c", "700", "1000", "--cropOffset", str(max(y0, 0)), str(max(x0, 0)), jpg,
                                "--out", os.path.join(debug, b["id"] + ".jpg")], capture_output=True)
            break
    doc = {"meta": {"what": "Per-building corrections to the generated appearance.",
                    "wall_rgb": "Dominant wall colour (sRGB 0..1) read from Statens vegvesen Vegbilder 360, 2024, "
                                "licence NLOD, by tools/facade_colours.py. Colours include the light of the "
                                "photo (sun or shade); they are not calibrated."},
           "buildings": {k: out[k] for k in sorted(out)}}
    # keys written by other tools or by hand (roof, roof_cover) are kept
    if os.path.exists(OUT):
        for bid, old in json.load(open(OUT, encoding="utf8")).get("buildings", {}).items():
            for k, v in old.items():
                if k in ("roof", "roof_cover"):
                    doc["buildings"].setdefault(bid, {})[k] = v
    if only:
        print(json.dumps(out, indent=1))
        return
    with open(OUT, "w", encoding="utf8") as f:
        json.dump(doc, f, indent=1, sort_keys=True)
        f.write("\n")
    print("buildings with a measured wall colour:", len(out), "photos used:", sum(1 for v in images.values() if v))


if __name__ == "__main__":
    main()

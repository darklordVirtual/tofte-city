"""Wall textures from Statens vegvesen's 360 degree road photos (run inside Blender).

  Blender -b -P tools/bake_facades.py -- [--sheet DIR] [--only b015,b094]

Source: Vegbilder (Statens vegvesen), licence NLOD 2.0. For each wall that
faces Fv281 and is not hidden behind another building, the wall rectangle
(along the footprint edge, from the ground to the ridge height) is projected
into the nearest frontal panorama and resampled to a flat texture. Walls that
show mostly foliage or sky are rejected. Shops are included, signs and all, at
the owner's request; walls with prominent people are dropped by hand.

Writes assets/facades/atlas_N.jpg, data/facades.json and rows in
assets/MANIFEST.csv. The photos themselves stay in data/cache/vegbilder/.
Blender is used only for its bundled numpy and image reading and writing.
"""
import csv
import datetime
import hashlib
import json
import math
import os
import sys
import urllib.request

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import elevation  # noqa: E402
import geo  # noqa: E402
import roof_fit  # noqa: E402

ROOT = os.path.dirname(HERE)
CACHE = os.path.join(ROOT, "data", "cache", "vegbilder")
OUT_DIR = os.path.join(ROOT, "assets", "facades")
INDEX = os.path.join(ROOT, "data", "facades.json")
MANIFEST = os.path.join(ROOT, "assets", "MANIFEST.csv")
SERVICE = "https://ogckart-sn1.atlas.vegvesen.no/vegbilder_1_0/ows"
WFS = (SERVICE + "?service=WFS&version=2.0.0&request=GetFeature&typeNames=vegbilder_1_0:%s"
       "&outputFormat=application/json&srsName=EPSG:4326&count=5000"
       "&bbox=%f,%f,%f,%f,urn:ogc:def:crs:EPSG::4326")
REF_LAYER = "Vegbilder_360_2024"
OTHER_LAYERS = ("Vegbilder_360_2021", "Vegbilder_360_2023")   # the 2026 photos are listed but not served (404)
WORK = os.path.join(ROOT, "data", "cache", "facades_work")
MIN_VIEWS = 3
CAMERA_HEIGHT_M = 2.4      # camera above the road; checked against roof lines (see decisions)
HEADING_OFFSET_DEG = 0.0
MAX_DIST_M = 38.0
MIN_DIST_M = 5.0
MIN_COS = 0.55
MIN_WALL_M = 4.0
PPM_MAX = 44.0
PPM_MIN = 18.0
ATLAS = 4096
PAD = 4
SKIP_TYPES = ()   # the owner asked for shops with their real signs (2026-12-27)
SKIP_BUILDINGS = ("b417",)   # the fuel station canopy has no walls in the game
# Walls dropped by hand after looking at the contact sheets (docs/facade-review.md).
MANUAL_REJECT = set()
# The walls that passed the review by eye of every candidate (docs/facade-review.md):
# nothing loose in front of them (parasols, cars, bins, people, fences, poles, large
# bushes). Automatic removal of such things from several photos was tried and was
# not good enough, so the selection is by hand and only these walls are baked.
# Vegvesen's anonymising blobs (people) that sit on a kept wall, as x0, y0, x1, y1
# fractions of the wall texture. Inside each box the flat blob is painted over from
# the texels to its left and right, so a blob behind glass becomes glass.
BLOB_PATCHES = {
    "b189/0": [(0.635, 0.63, 0.775, 0.81), (0.772, 0.63, 0.85, 0.81)],
    "b189/12": [(0.27, 0.62, 0.37, 0.79), (0.92, 0.87, 1.0, 1.0)],
    "b411/3": [(0.19, 0.84, 0.38, 1.0), (0.79, 0.83, 0.97, 1.0)],
}
KEEP = set("""
b313/5 b319/4 b213/3 b178/3 b180/1 b178/2 b198/0 b189/12 b198/3 b189/0 b198/2 b189/1 b192/1 b411/3
b194/8 b194/1 b241/1 b411/2 b391/9 b379/7 b202/3 b202/2 b099/3 b298/9 b099/4 b099/0 b099/1 b097/4
b097/3 b302/10 b292/1 b292/2 b306/3 b306/2 b302/1 b306/1 b094/13 b294/1 b094/0 b089/5 b240/0 b240/4
b238/0 b233/2 b234/0 b234/1
""".split())
# Walls with things standing in front of them that are annotated in
# data/facade_elements.json: the loose things are painted out of the texture and
# built as separate objects, so these walls can be used after all.
NEEDS_ANNOTATION = set("b188/10 b188/7 b196/1 b196/2 b196/3 b161/0 b313/6 b096/3 b298/7 b015/0 b379/1 b189/11".split())
KEEP |= NEEDS_ANNOTATION   # baked for annotation; packed into the atlas only once annotated


def http(url):
    req = urllib.request.Request(url, headers={"User-Agent": "asset-fetch/1.0"})
    with urllib.request.urlopen(req, timeout=240) as r:
        return r.read()


def load_index(bounds, layer):
    lat1, lon0 = geo.local_to_wgs84(bounds[0], bounds[3])
    lat0, lon1 = geo.local_to_wgs84(bounds[1], bounds[2])
    d = json.loads(http(WFS % (layer, min(lat0, lat1), lon0, max(lat0, lat1), lon1)))
    panos = []
    for f in d["features"]:
        p = f["properties"]
        if p.get("RETNING") is None:
            continue  # no heading recorded: the photo cannot be placed
        lon, lat = f["geometry"]["coordinates"][:2]
        x, z = geo.wgs84_to_local(lat, lon)
        panos.append({"x": x, "z": z, "heading": p["RETNING"], "url": p["URL"],
                      "name": layer[-4:] + "_" + p["URL"].split("?")[0].rsplit("/", 1)[1]})
    panos.sort(key=lambda q: q["name"])
    return panos


_panos = {}


def load_pano(p):
    """The panorama as bytes, row 0 at the top. A few are kept in memory."""
    if p["name"] in _panos:
        _panos[p["name"]] = _panos.pop(p["name"])
        return _panos[p["name"]]
    os.makedirs(CACHE, exist_ok=True)
    jpg = os.path.join(CACHE, "full_" + p["name"])
    if not os.path.exists(jpg) and p["name"].startswith("2024_") and os.path.exists(
            os.path.join(CACHE, "full_" + p["name"][5:])):
        os.rename(os.path.join(CACHE, "full_" + p["name"][5:]), jpg)
    if not os.path.exists(jpg):
        with open(jpg, "wb") as f:
            f.write(http(p["url"]))
    img = bpy.data.images.load(jpg)
    w, h = img.size
    a = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(a)
    bpy.data.images.remove(img)
    out = (np.clip(a.reshape(h, w, 4)[::-1, :, :3], 0, 1) * 255 + 0.5).astype(np.uint8)
    del a
    while len(_panos) >= 8:
        _panos.pop(next(iter(_panos)))
    _panos[p["name"]] = out
    return out


def save_image(arr, path, quality=88, fmt="JPEG"):
    h, w = arr.shape[:2]
    img = bpy.data.images.new("out", w, h, alpha=False)
    rgba = np.ones((h, w, 4), np.float32)
    rgba[:, :, :3] = arr[::-1]
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw = path
    img.file_format = fmt
    bpy.context.scene.render.image_settings.quality = quality
    img.save(filepath=path, quality=quality)
    bpy.data.images.remove(img)


def seg_hit(a, b, c, d):
    def o(p, q, r):
        return (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0])
    return o(a, b, c) * o(a, b, d) < 0 and o(c, d, a) * o(c, d, b) < 0


def rectify(pano, p, cam_y, a, c, y0, y1, ppm):
    """The wall a->c between heights y0 and y1 as an image, row 0 at the top."""
    ln = math.hypot(c[0] - a[0], c[1] - a[1])
    w = max(8, int(round(ln * ppm)))
    h = max(8, int(round((y1 - y0) * ppm)))
    s = (np.arange(w, dtype=np.float32) + 0.5) / w
    yy = y1 - (np.arange(h, dtype=np.float32) + 0.5) / h * (y1 - y0)
    wx = a[0] + (c[0] - a[0]) * s
    wz = a[1] + (c[1] - a[1]) * s
    dx = wx - p["x"]
    dz = wz - p["z"]
    dist = np.hypot(dx, dz)
    bearing = np.degrees(np.arctan2(dx, -dz))
    u = (0.5 + (bearing - p["heading"] - HEADING_OFFSET_DEG) / 360.0) % 1.0
    elev = np.degrees(np.arctan2(yy[:, None] - cam_y, dist[None, :]))
    v = 0.5 - elev / 180.0
    ph, pw = pano.shape[:2]
    fx = u[None, :] * pw - 0.5 + np.zeros_like(v)
    fy = np.clip(v * ph - 0.5, 0, ph - 1.001)
    x0 = np.floor(fx).astype(np.int64)
    y0i = np.floor(fy).astype(np.int64)
    tx = (fx - x0)[..., None]
    ty = (fy - y0i)[..., None]
    x1 = (x0 + 1) % pw
    x0 %= pw
    k = np.float32(1.0 / 255.0)
    top = pano[y0i, x0] * k * (1 - tx) + pano[y0i, x1] * k * tx
    bot = pano[y0i + 1, x0] * k * (1 - tx) + pano[y0i + 1, x1] * k * tx
    return (top * (1 - ty) + bot * ty).astype(np.float32)


def judge(img, wall_frac):
    """Shares of foliage, sky and darkness, and the contrast, in the part of a
    texture that the game puts on the wall (below the eave)."""
    h = img.shape[0]
    part = img[int(h * (1.0 - wall_frac * 0.92)):int(h * 0.94)]
    r, g, b = part[..., 0], part[..., 1], part[..., 2]
    lum = 0.3 * r + 0.6 * g + 0.1 * b
    green = (g > r * 1.06) & (g > b * 1.10)
    sky = (b > r * 1.45) & (b > g * 1.12) & (b > 0.5)   # a white wall in shade is bluish, but less so
    return float(green.mean()), float(sky.mean()), float((lum < 0.16).mean()), float(lum.std())


def paint_colour(rgb):
    """The colour for the building's other, generated walls. A wall photographed in
    shade is blue-grey: colours with little saturation are read as white, light
    grey or dark paint rather than taken literally (as in facade_colours.py)."""
    r, g, b = [float(v) for v in rgb]
    hi, lo = max(r, g, b), min(r, g, b)
    lm = 0.3 * r + 0.6 * g + 0.1 * b
    if hi - lo < 0.26 * hi or (b >= r and hi - lo < 0.34 * hi):
        if lm >= 0.40:
            return [0.93, 0.92, 0.88]
        if lm >= 0.30:
            return [0.66, 0.67, 0.66]
        return [round(lm * 1.1, 3)] * 3
    return [round(v, 3) for v in (r, g, b)]


def box_blur(a, r):
    """Mean over a (2r+1) square, edges repeated."""
    p = np.pad(a, ((r, r), (r, r)), mode="edge")
    c = np.cumsum(np.cumsum(p, axis=0), axis=1)
    c = np.pad(c, ((1, 0), (1, 0)))
    n = 2 * r + 1
    return (c[n:, n:] - c[:-n, n:] - c[n:, :-n] + c[:-n, :-n]) / (n * n)


def lum(img):
    return 0.3 * img[..., 0] + 0.6 * img[..., 1] + 0.1 * img[..., 2]


def phase_shift(a, b, max_px):
    """(dx, dy, strength): rolling b by (dy, dx) lays it on a."""
    fa = np.fft.rfft2(a)
    fb = np.fft.rfft2(b)
    r = fa * np.conj(fb)
    r /= np.abs(r) + 1e-6
    c = np.fft.irfft2(r, s=a.shape)
    h, w = a.shape
    my, mx = min(max_px, h // 3), min(max_px, w // 3)
    win = np.full_like(c, -1.0)
    for ys in (slice(0, my + 1), slice(h - my, h)):
        for xs in (slice(0, mx + 1), slice(w - mx, w)):
            win[ys, xs] = c[ys, xs]
    iy, ix = np.unravel_index(np.argmax(win), win.shape)
    return (ix if ix <= mx else ix - w), (iy if iy <= my else iy - h), float(win[iy, ix])


def align(ref, view, max_px):
    """Lay `view` on `ref`. The recorded positions of the photos are a metre or so
    off, which moves and slightly stretches the wall in the texture: first one shift
    for the whole wall, then shifts for a grid of blocks, through which an affine
    correction is fitted (blocks covered by something in front of the wall do not
    fit and are left out). Uncovered texels become NaN."""
    a = lum(ref)
    b = lum(view)
    a = a - box_blur(a, 12)
    b = b - box_blur(b, 12)
    gx, gy, _ = phase_shift(a, b, max_px)
    b2 = np.roll(b, (gy, gx), axis=(0, 1))
    h, w = a.shape
    pts, sh, wt = [], [], []
    ny, nx = 3, max(3, min(8, w // 160))
    for iy in range(ny):
        for ix in range(nx):
            ys = slice(iy * h // ny, (iy + 1) * h // ny)
            xs = slice(ix * w // nx, (ix + 1) * w // nx)
            if a[ys, xs].std() < 0.01:
                continue
            dx, dy, strength = phase_shift(a[ys, xs], b2[ys, xs], 18)
            pts.append(((xs.start + xs.stop) / 2, (ys.start + ys.stop) / 2))
            sh.append((dx, dy))
            wt.append(strength)
    coef = np.zeros((3, 2))
    if len(pts) >= 6:
        P = np.array([(1.0, x / w, y / h) for x, y in pts])
        S = np.array(sh, dtype=np.float64)
        keep = np.ones(len(pts), bool)
        for _ in range(3):
            if keep.sum() < 5:
                break
            coef, *_ = np.linalg.lstsq(P[keep], S[keep], rcond=None)
            res = np.abs(P @ coef - S).max(axis=1)
            keep = res < max(2.5, np.median(res[keep]) * 2.5)
        if keep.sum() < 5:
            coef = np.zeros((3, 2))
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    lx = coef[0, 0] + coef[1, 0] * xx / w + coef[2, 0] * yy / h
    ly = coef[0, 1] + coef[1, 1] * xx / w + coef[2, 1] * yy / h
    sx = xx - gx - lx
    sy = yy - gy - ly
    ok = (sx >= 0) & (sx <= w - 1.001) & (sy >= 0) & (sy <= h - 1.001)
    sx = np.clip(sx, 0, w - 1.001)
    sy = np.clip(sy, 0, h - 1.001)
    x0 = sx.astype(np.int64)
    y0 = sy.astype(np.int64)
    tx = (sx - x0)[..., None]
    ty = (sy - y0)[..., None]
    out = (view[y0, x0] * (1 - tx) + view[y0, x0 + 1] * tx) * (1 - ty) \
        + (view[y0 + 1, x0] * (1 - tx) + view[y0 + 1, x0 + 1] * tx) * ty
    out[~ok] = np.nan
    return out.astype(np.float32), (int(gx), int(gy))


def consensus(views, rows):
    """views[0] is the sharpest frontal photo. Things in front of the wall sit in a
    different place in each photo (parallax) or are gone in another year, so the
    per-texel median of the aligned photos approximates the bare wall. Returns the
    single photo closest to it, the disagreement map, the share of the wall rows
    where that photo still disagrees (clutter), and which photo was picked."""
    ref = views[0]
    stack = [ref]
    shifts = []
    for v in views[1:]:
        gain = np.clip(np.median(ref.reshape(-1, 3), axis=0) / (np.median(v.reshape(-1, 3), axis=0) + 1e-3), 0.5, 2.0)
        al, sh = align(ref, np.clip(v * gain, 0, 1), 70)
        stack.append(al)
        shifts.append(sh)
    st = np.stack(stack)
    with np.errstate(all="ignore"):
        med = np.nanmedian(st, axis=0)
        mad = np.nanmedian(np.abs(st - med), axis=0).mean(axis=2)
    # One whole photo is used, never a patchwork: mixing texels from photos taken
    # in different years and light gave blotches and doubled windows (tried, see
    # docs/facade-review.md). The photo that agrees best with the median has the
    # least in front of the wall. The frontal 2024 photo wins unless another is
    # clearly cleaner.
    costs = [box_blur(np.nan_to_num(np.abs(v - med).mean(axis=2), nan=0.3), 7) for v in stack]
    score = [float(c[rows].mean()) for c in costs]
    pick = 0
    for k in range(1, len(stack)):
        if score[k] < score[pick] * (0.75 if pick == 0 else 1.0) and np.isnan(stack[k]).mean() < 0.04:
            pick = k
    out = np.where(np.isnan(stack[pick]), ref, stack[pick])
    clutter = float((costs[pick][rows] > 0.11).mean())
    return out.astype(np.float32), np.nan_to_num(mad, nan=1.0), clutter, pick


def wall_mask(img):
    """1 where the texture shows the building, 0 where it shows sky above or beside it.
    Sky is found from the top edge downwards, so a blue or white wall is not cut."""
    r, g, b = img[..., 0], img[..., 1], img[..., 2]
    # A white wall in shade is bluish too (it ate part of b319 once): sky must be clearly bluer.
    sky = (b > r * 1.38) & (b >= g) & (b - r > 0.20) & (b > 0.45)
    h = img.shape[0]
    cloud = (img.min(axis=2) > 0.85) & (img.max(axis=2) - img.min(axis=2) < 0.08)
    cloud[int(h * 0.4):] = False
    sky |= cloud
    reach = np.logical_and.accumulate(sky, axis=0)
    for _ in range(1500):  # around poles, wires and roof corners, until nothing more is reached
        grown = reach.copy()
        grown[1:] |= reach[:-1]
        grown[:, 1:] |= reach[:, :-1]
        grown[:, :-1] |= reach[:, 1:]
        grown[:-1] |= reach[1:]
        grown &= sky
        if (grown == reach).all():
            break
        reach = grown
    return (~reach).astype(np.float32)


def visible(cam, a, c, nx, nz, mid, blds, cens):
    for bj, o in enumerate(blds):
        if math.hypot(cens[bj][0] - mid[0], cens[bj][1] - mid[1]) > 70:
            continue
        of = o["footprint"]
        for tgt in ((a[0] * 0.9 + c[0] * 0.1, a[1] * 0.9 + c[1] * 0.1), mid,
                    (a[0] * 0.1 + c[0] * 0.9, a[1] * 0.1 + c[1] * 0.9)):
            tg = (tgt[0] + nx * 0.15, tgt[1] + nz * 0.15)
            if any(seg_hit(cam, tg, of[k], of[(k + 1) % len(of)]) for k in range(len(of))):
                return False
    return True


def pick_views(a, c, nx, nz, layers, blds, cens):
    """The frontal photo first, then two from the same drive some 10 m to either
    side, then the best frontal photo from each other year."""
    mid = ((a[0] + c[0]) / 2, (a[1] + c[1]) / 2)
    ln = math.hypot(c[0] - a[0], c[1] - a[1])
    tx, tz = (c[0] - a[0]) / ln, (c[1] - a[1]) / ln

    def cands(layer, min_cos, max_dist):
        out = []
        for p in layers[layer]:
            dx, dz = p["x"] - mid[0], p["z"] - mid[1]
            dist = math.hypot(dx, dz)
            if not MIN_DIST_M < dist < max_dist:
                continue
            cosi = (dx * nx + dz * nz) / dist
            if cosi >= min_cos:
                out.append((dist / (cosi * cosi), p, dist, cosi, dx * tx + dz * tz))
        out.sort(key=lambda q: q[0])
        return out

    ref = None
    for q in cands(REF_LAYER, MIN_COS, MAX_DIST_M):
        if visible((q[1]["x"], q[1]["z"]), a, c, nx, nz, mid, blds, cens):
            ref = q
            break
    if ref is None:
        return []
    views = [ref]
    for sign in (1, -1):
        side = [q for q in cands(REF_LAYER, 0.3, 48.0) if 7.0 <= (q[4] - ref[4]) * sign <= 18.0]
        side.sort(key=lambda q: abs(abs(q[4] - ref[4]) - 11.0))
        for q in side[:4]:
            if visible((q[1]["x"], q[1]["z"]), a, c, nx, nz, mid, blds, cens):
                views.append(q)
                break
    for layer in OTHER_LAYERS:
        for q in cands(layer, 0.5, 42.0)[:4]:
            if visible((q[1]["x"], q[1]["z"]), a, c, nx, nz, mid, blds, cens):
                views.append(q)
                break
    return views


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    sheet = argv[argv.index("--sheet") + 1] if "--sheet" in argv else None
    only = set(argv[argv.index("--only") + 1].split(",")) if "--only" in argv else None
    data = json.load(open(os.path.join(ROOT, "data", "tofte.json"), encoding="utf8"))
    blds = data["buildings"]
    if "--pack" not in argv:
        bake(data, blds, only, sheet, "--all" in argv)
    if "--nopack" not in argv and not only:
        pack(blds)


def bake(data, blds, only, sheet, every):
    dtm = elevation.Raster("dtm")
    t = data["terrain"]
    bounds = (t["x0"], t["x0"] + (t["cols"] - 1) * t["step_m"], t["z0"], t["z0"] + (t["rows"] - 1) * t["step_m"])
    layers = {layer: load_index(bounds, layer) for layer in (REF_LAYER,) + OTHER_LAYERS}
    print({k: len(v) for k, v in layers.items()})
    cens = [(sum(q[0] for q in b["footprint"]) / len(b["footprint"]),
             sum(q[1] for q in b["footprint"]) / len(b["footprint"])) for b in blds]
    os.makedirs(WORK, exist_ok=True)
    if not only:
        for f in os.listdir(WORK):
            os.remove(os.path.join(WORK, f))
    jobs = []
    for bi, b in enumerate(blds):
        if b["ridge_height_m"] is None or b["type"] in SKIP_TYPES or (only and b["id"] not in only):
            continue
        fp = b["footprint"]
        cx, cz = cens[bi]
        for i in range(len(fp)):
            a, c = fp[i], fp[(i + 1) % len(fp)]
            ex, ez = c[0] - a[0], c[1] - a[1]
            ln = math.hypot(ex, ez)
            if ln < MIN_WALL_M or b["id"] in SKIP_BUILDINGS or not (every or "%s/%d" % (b["id"], i) in KEEP):
                continue
            nx, nz = ez / ln, -ex / ln
            if nx * ((a[0] + c[0]) / 2 - cx) + nz * ((a[1] + c[1]) / 2 - cz) < 0:
                nx, nz = -nx, -nz
            views = pick_views(a, c, nx, nz, layers, blds, cens)
            if views:
                jobs.append((views[0][1]["name"], bi, i, views))
    jobs.sort(key=lambda j: (j[0], j[1], j[2]))
    print("walls to try:", len(jobs))
    rejected = {}
    review = []
    pairs = []
    for _, bi, i, views in jobs:
        b = blds[bi]
        fp = b["footprint"]
        a, c = fp[i], fp[(i + 1) % len(fp)]
        ground = dtm.sample(*cens[bi])
        ga, gc = dtm.sample(a[0], a[1]), dtm.sample(c[0], c[1])
        if None in (ground, ga, gc):
            continue
        ref = views[0]
        ppm = min(PPM_MAX, 8192.0 / (2 * math.pi * ref[2]) * ref[3])
        key = "%s/%d" % (b["id"], i)

        def drop(reason, n=0):
            rejected[reason] = rejected.get(reason, 0) + 1
            review.append({"key": key, "kept": False, "why": reason, "views": n})

        if ppm < PPM_MIN:
            drop("low resolution")
            continue
        y0 = min(ga, gc, ground) - 0.2
        y1 = ground + b["ridge_height_m"] + 0.1
        roof = b.get("roof") or {}
        eave_h = b["ridge_height_m"] * 0.62
        if roof.get("shape") == "flat":
            eave_h = b["ridge_height_m"]
        elif roof.get("shape") in ("gable", "hip"):
            box = roof_fit.obb(b)
            run = box[4] if roof.get("ridge_along", "long") == "long" else box[3]
            eave_h = max(2.0, b["ridge_height_m"] - math.tan(math.radians(roof["pitch_deg"])) * run)
        wall_frac = min(1.0, (eave_h + ground - y0) / (y1 - y0))
        imgs = []
        for q in views:
            try:
                pano = load_pano(q[1])
            except Exception as e:
                print("skip", q[1]["name"], str(e)[:80])
                continue
            cg = dtm.sample(q[1]["x"], q[1]["z"])
            if cg is None:
                continue
            imgs.append(rectify(pano, q[1], cg + CAMERA_HEIGHT_M, a, c, y0, y1, ppm))
            if len(imgs) == 1:
                green, sky, dark, contrast = judge(imgs[0], wall_frac)
                if every and (green > 0.45 or sky > 0.3 or dark > 0.5 or contrast < 0.03):
                    break  # hopeless already in the frontal photo: do not fetch the others
        if not imgs:
            continue
        h, w = imgs[0].shape[:2]
        rows = slice(int(h * (1.0 - wall_frac * 0.9)), int(h * 0.92))
        if len(imgs) >= MIN_VIEWS:
            img, mad, clutter, pick = consensus(imgs, rows)
        else:  # too few photos to compare: the frontal one as it is
            img, mad, clutter, pick = imgs[0], np.zeros((h, w), np.float32), 0.0, 0
        mask = wall_mask(img)
        # trim the ends: columns where the photos do not agree or that show sky are not this wall
        bad = ((mad[rows] > 0.10) | (mask[rows] < 0.5)).mean(axis=0) > 0.6
        lo, hi = 0, w
        while lo < w * 0.2 and bad[lo]:
            lo += 1
        while hi > w * 0.8 and bad[hi - 1]:
            hi -= 1
        img, mad, mask, ref_img = img[:, lo:hi], mad[:, lo:hi], mask[:, lo:hi], imgs[0][:, lo:hi]
        green, sky, dark, contrast = judge(img * mask[..., None] + (1 - mask[..., None]) * 0.5, wall_frac)
        unsure = float((mad[rows] > 0.12).mean())
        if green > 0.18:
            drop("foliage against the wall", len(imgs))
            continue
        if dark > 0.5 or contrast < 0.03:
            drop("dark or blank", len(imgs))
            continue
        review.append({"key": key, "kept": True, "views": len(imgs), "clutter": round(clutter, 2),
                       "photo": views[pick][1]["name"][:4],
                       "unsure": round(unsure, 2), "trim_m": [round(lo / ppm, 1), round((w - hi) / ppm, 1)],
                       "green": round(green, 2)})
        np.savez_compressed(os.path.join(WORK, key.replace("/", "_") + ".npz"),
                            img=(img * 255 + 0.5).astype(np.uint8), mask=(mask > 0.5), ref=(ref_img * 255).astype(np.uint8),
                            meta=json.dumps({"id": b["id"], "edge": i, "a": a, "b": c, "y0": round(y0 - ground, 3),
                                             "y1": round(y1 - ground, 3), "photo": views[pick][1]["name"],
                                             "distance_m": round(ref[2], 1), "views": len(imgs)}))
        pairs.append((key, imgs[0][:, lo:hi], img * mask[..., None] + (1 - mask[..., None]) * np.array([1.0, 0.0, 1.0])))
        print(key, "views", len(imgs), "picked", views[pick][1]["name"][:4], "clutter %.2f unsure %.2f trim %s"
              % (clutter, unsure, review[-1]["trim_m"]), flush=True)
    print("kept", len(pairs), "rejected", rejected)
    json.dump(review, open(os.path.join(WORK, "review.json" if not only else "review_only.json"), "w"), indent=1)
    if sheet:
        os.makedirs(sheet, exist_ok=True)
        cell_w, cell_h, per = 320, 200, 15
        for s0 in range(0, len(pairs), per):
            chunk = pairs[s0:s0 + per]
            page = np.zeros((cell_h * 5, cell_w * 6, 3), np.float32)
            for k, (key, before, after) in enumerate(chunk):
                r, cc = divmod(k, 3)
                for j, im in enumerate((before, after)):
                    ys = (np.arange(cell_h) * im.shape[0] / cell_h).astype(int)
                    xs = (np.arange(cell_w) * im.shape[1] / cell_w).astype(int)
                    x = (cc * 2 + j) * cell_w
                    page[r * cell_h:(r + 1) * cell_h, x:x + cell_w] = im[ys][:, xs]
                    page[r * cell_h:(r + 1) * cell_h, x] = 1.0 if j == 0 else 0.0
                    page[r * cell_h, x:x + cell_w] = 1.0
            save_image(page, os.path.join(sheet, "sheet_%02d.jpg" % (s0 // per)), 82)
            print("sheet", s0 // per, [key for key, _, _ in chunk])


def pack(blds):
    accepted = []
    ep = os.path.join(ROOT, "data", "facade_elements.json")
    elements = json.load(open(ep, encoding="utf8"))["walls"] if os.path.exists(ep) else {}
    for f in sorted(os.listdir(WORK)):
        if not f.endswith(".npz"):
            continue
        z = np.load(os.path.join(WORK, f))
        e = json.loads(str(z["meta"]))
        if "%s/%d" % (e["id"], e["edge"]) in MANUAL_REJECT:
            continue
        if "%s/%d" % (e["id"], e["edge"]) in NEEDS_ANNOTATION and "%s/%d" % (e["id"], e["edge"]) not in elements:
            continue  # clutter in front and not annotated yet: stays out of the game
        e["img"] = z["img"].astype(np.float32) / 255.0
        e["mask"] = z["mask"].astype(np.float32)
        key = "%s/%d" % (e["id"], e["edge"])
        wl = math.hypot(e["b"][0] - e["a"][0], e["b"][1] - e["a"][1])
        wh = e["y1"] - e["y0"]
        for el in elements.get(key, {}).get("elements", []):
            if el["kind"] != "erase":
                continue  # a loose thing in front of the wall: painted out from the wall beside it
            im = e["img"]
            hh, ww = im.shape[:2]
            x0, x1 = max(2, int(el["x0"] / wl * ww)), min(ww - 3, int(el["x1"] / wl * ww))
            y0, y1 = max(0, int((1 - el["y1"] / wh) * hh)), min(hh, int((1 - el["y0"] / wh) * hh))
            if x1 - x0 < 2 or y1 - y0 < 1:
                continue
            if el.get("fill") == "u":  # from the row of wall just above (nothing usable beside or below)
                if y0 >= 3:
                    im[y0:y1, x0:x1] = im[y0 - 3:y0 - 1, x0:x1].mean(axis=0, keepdims=True)
                continue
            if el.get("fill") == "v":  # from the rows above and below (the thing spans the wall)
                y0, y1 = max(3, y0), min(hh - 4, y1)
                t = ((np.arange(y0, y1) - y0 + 0.5) / max(1, y1 - y0))[:, None, None]
                above = im[y0 - 3:y0 - 1, x0:x1].mean(axis=0, keepdims=True)
                below = im[y1 + 1:y1 + 3, x0:x1].mean(axis=0, keepdims=True)
                im[y0:y1, x0:x1] = above * (1 - t) + below * t
                continue
            t = ((np.arange(x0, x1) - x0 + 0.5) / (x1 - x0))[None, :, None]
            left = im[y0:y1, max(0, x0 - 4):x0 - 1].mean(axis=1, keepdims=True)
            right = im[y0:y1, x1 + 1:x1 + 4].mean(axis=1, keepdims=True)
            im[y0:y1, x0:x1] = left * (1 - t) + right * t
        for fx0, fy0, fx1, fy1 in BLOB_PATCHES.get(key, []):
            im = e["img"]
            hh, ww = im.shape[:2]
            x0, x1 = max(2, int(fx0 * ww)), min(ww - 3, int(fx1 * ww))
            y0, y1 = int(fy0 * hh), min(hh, int(fy1 * hh))
            l = lum(im)
            flat = box_blur(np.abs(l - box_blur(l, 2)), 3)[y0:y1, x0:x1] < 0.012
            flat = box_blur(flat.astype(np.float32), 3) > 0.15
            t = ((np.arange(x0, x1) - x0 + 0.5) / max(1, x1 - x0))[None, :, None]
            fill = im[y0:y1, x0 - 2:x0 - 1] * (1 - t) + im[y0:y1, x1 + 1:x1 + 2] * t
            im[y0:y1, x0:x1] = np.where(flat[..., None], fill, im[y0:y1, x0:x1])
        accepted.append(e)
    # shelf packing, tallest first
    os.makedirs(OUT_DIR, exist_ok=True)
    for f in os.listdir(OUT_DIR):
        if f.startswith("atlas_") and not f.endswith(".import"):
            os.remove(os.path.join(OUT_DIR, f))
    accepted.sort(key=lambda e: (-e["img"].shape[0], e["id"], e["edge"]))
    atlases = []
    masks = []
    x = y = shelf = 0
    cur = None
    for e in accepted:
        h, w = e["img"].shape[:2]
        if w > ATLAS - 2 * PAD:
            keep = (np.arange(ATLAS - 2 * PAD) * w / (ATLAS - 2 * PAD)).astype(int)
            e["img"] = e["img"][:, keep]
            e["mask"] = e["mask"][:, keep]
            w = e["img"].shape[1]
        if cur is None or x + w + PAD > ATLAS:
            x = 0
            y += shelf + PAD if cur is not None else PAD
            shelf = 0
        if cur is None or y + h + PAD > ATLAS:
            cur = np.full((ATLAS, ATLAS, 3), 0.5, np.float32)
            atlases.append(cur)
            masks.append(np.ones((ATLAS, ATLAS), np.float32))
            x, y, shelf = 0, PAD, 0
        x += PAD
        cur[y:y + h, x:x + w] = e["img"]
        masks[-1][y:y + h, x:x + w] = e["mask"]
        cur[y - 1, x:x + w] = e["img"][0]       # one texel of bleed against mipmap seams
        cur[y + h, x:x + w] = e["img"][-1]
        cur[y:y + h, x - 1] = e["img"][:, 0]
        cur[y:y + h, x + w] = e["img"][:, -1]
        e["atlas"] = len(atlases) - 1
        e["rect"] = [round(x / ATLAS, 6), round(y / ATLAS, 6), round(w / ATLAS, 6), round(h / ATLAS, 6)]
        hh = e["img"].shape[0]
        wall = e["img"][int(hh * 0.45):int(hh * 0.85)].reshape(-1, 3)
        wall = wall[e["mask"][int(hh * 0.45):int(hh * 0.85)].reshape(-1) > 0.5] if e["mask"].any() else wall
        e["mean_rgb"] = paint_colour(np.median(wall, axis=0))
        x += w
        shelf = max(shelf, h)
    rows = []
    today = datetime.date.today().isoformat()
    for k, arr in enumerate(atlases):
        path = os.path.join(OUT_DIR, "atlas_%d.jpg" % k)
        save_image(arr, path)
        sha = hashlib.sha256(open(path, "rb").read()).hexdigest()
        rows.append(["assets/facades/atlas_%d.jpg" % k, SERVICE, "Statens vegvesen (Vegbilder)", "NLOD 2.0", sha, today])
        mpath = os.path.join(OUT_DIR, "atlas_%d_mask.png" % k)
        save_image(np.repeat(masks[k][:, :, None], 3, axis=2), mpath, fmt="PNG")
        sha = hashlib.sha256(open(mpath, "rb").read()).hexdigest()
        rows.append(["assets/facades/atlas_%d_mask.png" % k, SERVICE, "Statens vegvesen (Vegbilder)", "NLOD 2.0", sha, today])
    walls = {}
    for e in sorted(accepted, key=lambda e: (e["id"], e["edge"])):
        walls.setdefault(e["id"], []).append({k: e[k] for k in (
            "edge", "a", "b", "y0", "y1", "atlas", "rect", "photo", "distance_m", "views", "mean_rgb")})
    doc = {"meta": {"what": "Wall textures from Statens vegvesen Vegbilder 360 (2021 to 2026), licence NLOD 2.0, "
                            "each the consensus of several photos so that things in front of the wall drop out, "
                            "by tools/bake_facades.py. rect is x, y, width, height in the atlas (0..1, y down). "
                            "The texture spans the footprint edge a->b and the heights y0..y1 (metres above the ground "
                            "at the footprint's centre).",
                    "atlases": len(atlases), "camera_height_m": CAMERA_HEIGHT_M},
           "buildings": walls}
    with open(INDEX, "w", encoding="utf8") as f:
        json.dump(doc, f, indent=1, sort_keys=True)
        f.write("\n")
    other = []
    if os.path.exists(MANIFEST):
        with open(MANIFEST, newline="", encoding="utf8") as f:
            other = [r for r in list(csv.reader(f))[1:] if r and not r[0].startswith("assets/facades/")]
    with open(MANIFEST, "w", newline="", encoding="utf8") as f:
        w = csv.writer(f, lineterminator="\n")
        w.writerow(["path", "source_url", "author", "licence", "sha256", "date"])
        w.writerows(other + rows)
    print("wrote", len(atlases), "atlases,", len(accepted), "walls on", len(walls), "buildings")


main()

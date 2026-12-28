"""Roof shape from the surface model (Kartverket DOM1, NLOD).

For each footprint the 1 m surface heights inside it are compared with a few
simple roof shapes in the footprint's bounding-box frame: flat, gable (ridge
along the long or the short side), hipped and mono-pitch. The best fit gives
shape, ridge direction and pitch. Trees over a roof and dormers disturb the
fit, so the worst 15 % of samples are dropped and a poor fit returns None.
"""
import math

MAX_RMS_M = 0.90       # a worse fit than this is not trusted
MIN_SAMPLES = 14
MIN_PITCH_DEG = 7.0    # flatter than this counts as flat
TRIM = 0.15


def is_pitched(pitch_deg):
    """The limit between a flat and a pitched roof (tests/test_bounds.py)."""
    return pitch_deg >= MIN_PITCH_DEG


def obb(building):
    """Same box as the game's world builder: long axis u, short axis v."""
    fp = building["footprint"]
    dirs = []
    if "rect" in building:
        dirs.append((building["rect"]["axis_x"], building["rect"]["axis_z"]))
    else:
        for i in range(len(fp)):
            a, b = fp[i], fp[(i + 1) % len(fp)]
            ex, ez = b[0] - a[0], b[1] - a[1]
            n = math.hypot(ex, ez)
            if n > 0.5:
                dirs.append((ex / n, ez / n))
    best = None
    for ux, uz in dirs:
        vx, vz = -uz, ux
        us = [p[0] * ux + p[1] * uz for p in fp]
        vs = [p[0] * vx + p[1] * vz for p in fp]
        su, sv = max(us) - min(us), max(vs) - min(vs)
        if best is None or su * sv < best[0]:
            mu, mv = (max(us) + min(us)) / 2, (max(vs) + min(vs)) / 2
            c = (ux * mu + vx * mv, uz * mu + vz * mv)
            if su >= sv:
                best = (su * sv, c, (ux, uz), (vx, vz), su / 2, sv / 2)
            else:
                best = (su * sv, c, (vx, vz), (-ux, -uz), sv / 2, su / 2)
    return best[1:] if best else None


def eave_height(building, dom, inside, ground):
    """Height of the eave above `ground`: the low end of the surface heights in a
    band 0.7 to 2 m inside the footprint's outline. Independent of the shape fit,
    so it also exists for roofs the fit gives up on (mansards, dormers, wings)."""
    fp = building["footprint"]
    xs = [p[0] for p in fp]
    zs = [p[1] for p in fp]
    hs = []
    x = math.floor(min(xs)) + 0.25
    while x < max(xs):
        z = math.floor(min(zs)) + 0.25
        while z < max(zs):
            near = all(inside(x + ox, z + oz) for ox, oz in ((0.7, 0), (-0.7, 0), (0, 0.7), (0, -0.7)))
            deep = all(inside(x + ox, z + oz) for ox, oz in ((2.0, 0), (-2.0, 0), (0, 2.0), (0, -2.0)))
            if near and not deep:
                a = dom.sample(x, z)
                if a is not None and a - ground > 1.5:
                    hs.append(a - ground)
            z += 0.5
        x += 0.5
    if len(hs) < 8:
        return None
    hs.sort()
    return round(hs[int(len(hs) * 0.25)], 2)


def _regress(f, h):
    """Least squares h = top - k f. Returns top, k, residuals."""
    n = len(h)
    mf, mh = sum(f) / n, sum(h) / n
    sff = sum((a - mf) ** 2 for a in f)
    k = 0.0 if sff < 1e-9 else -sum((a - mf) * (b - mh) for a, b in zip(f, h)) / sff
    top = mh + k * mf
    return top, k, [b - (top - k * a) for a, b in zip(f, h)]


def _fit(f, h):
    top, k, res = _regress(f, h)
    order = sorted(range(len(h)), key=lambda i: abs(res[i]))
    keep = order[: max(3, int(len(h) * (1.0 - TRIM)))]
    top, k, res = _regress([f[i] for i in keep], [h[i] for i in keep])
    return k, math.sqrt(sum(r * r for r in res) / len(res))


def fit(building, dom, inside):
    """inside(x, z) -> bool for the footprint. Returns a dict or None."""
    box = obb(building)
    if box is None:
        return None
    c, u, v, hl, hw = box
    fp = building["footprint"]
    xs = [p[0] for p in fp]
    zs = [p[1] for p in fp]
    du, dv, h = [], [], []
    x = math.floor(min(xs)) + 0.25
    while x < max(xs):
        z = math.floor(min(zs)) + 0.25
        while z < max(zs):
            if all(inside(x + ox, z + oz) for ox, oz in ((0.6, 0), (-0.6, 0), (0, 0.6), (0, -0.6))):
                a = dom.sample(x, z)
                if a is not None:
                    du.append((x - c[0]) * u[0] + (z - c[1]) * u[1])
                    dv.append((x - c[0]) * v[0] + (z - c[1]) * v[1])
                    h.append(a)
            z += 0.5
        x += 0.5
    if len(h) < MIN_SAMPLES:
        return None
    shapes = {
        "flat": [0.0] * len(h),
        "gable_long": [abs(a) for a in dv],
        "gable_short": [abs(a) for a in du],
        "hip": [max(abs(b), abs(a) - (hl - hw)) for a, b in zip(du, dv)],
        "shed_v": dv,
        "shed_u": du,
    }
    res = {}
    for name, f in shapes.items():
        k, rms = _fit(f, h)
        if name in ("gable_long", "gable_short", "hip") and k <= 0:
            continue
        res[name] = (k, rms)
    flat_rms = res["flat"][1]
    name = min(res, key=lambda n: res[n][1])
    # prefer the simpler shape unless the other is clearly better
    if name == "hip" and "gable_long" in res and res["gable_long"][1] < res["hip"][1] * 1.15:
        name = "gable_long"
    if name.startswith("shed"):
        g = min((n for n in res if n.startswith("gable") or n == "hip"), key=lambda n: res[n][1], default=None)
        if g and res[g][1] < res[name][1] * 1.2:
            name = g
    k, rms = res[name]
    pitch = math.degrees(math.atan(abs(k)))
    if name == "flat" or not is_pitched(pitch) or rms > flat_rms * 0.8:
        if flat_rms > 0.35:
            return None  # neither clearly pitched nor clearly flat
        return {"shape": "flat", "pitch_deg": 0.0, "fit_rms_m": round(flat_rms, 2), "samples": len(h)}
    if rms > MAX_RMS_M:
        return None
    out = {"pitch_deg": round(min(pitch, 55.0), 1), "fit_rms_m": round(rms, 2), "samples": len(h)}
    if name == "gable_long":
        out.update(shape="gable", ridge_along="long")
    elif name == "gable_short":
        out.update(shape="gable", ridge_along="short")
    elif name == "hip":
        out.update(shape="hip", ridge_along="long")
    else:
        axis = v if name == "shed_v" else u
        s = 1.0 if k > 0 else -1.0   # h falls along +axis when k > 0
        out.update(shape="shed", down_dir=[round(axis[0] * s, 4), round(axis[1] * s, 4)])
    return out

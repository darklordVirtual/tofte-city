"""Split a building footprint into volumes, each with its own roof.

A house with a cross wing, a lower side wing or an annexe is not one box under
one roof. The footprint is cut along its own edge directions into rectangles
(largest first), rectangles under 8 m2 are joined to a neighbour, and a single
rectangle is cut in two where Kartverket's 1 m surface model (DOM1, NLOD) shows
a step in roof height along its length. Each part then gets its own roof fit
(tools/roof_fit.py) and its own height.

Output per building: None for a single volume, else a list of parts, largest
first:
  rects      one or more rectangles (four [x, z] corners each); the part is the
             footprint inside them. Sides that face the outside are pushed out
             1 m so slightly skew footprint edges stay inside.
  area_m2    area of the rectangles before they are pushed out
  rel_top_m  the part's top relative to the building's highest part (<= 0)
  roof       the fit for this part with "ridge_dir" / "down_dir" as world
             vectors, or None where no fit can be trusted (the game then builds
             its generated default for that part)
Everything is deterministic: same input, same output.
"""
import math

import roof_fit

MIN_PART_M2 = 8.0
CLUSTER_M = 0.6
PUSH_OUT_M = 1.0
STEP_M = 1.5          # a height step this large along a rectangle splits it
STEP_SHARP_M = 1.0    # ... if it happens within one metre
MIN_SPLIT_LEN_M = 3.0
MIN_SPLIT_M2 = 12.0
MAX_PARTS = 6


def _cluster(values):
    out = []
    for v in sorted(values):
        if out and v - out[-1][-1] <= CLUSTER_M:
            out[-1].append(v)
        else:
            out.append([v])
    return [sum(g) / len(g) for g in out]


def _pip(poly, x, y):
    inside = False
    n = len(poly)
    for i in range(n):
        a, b = poly[i], poly[i - 1]
        if (a[1] > y) != (b[1] > y) and x < (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1]) + a[0]:
            inside = not inside
    return inside


def _rectangles(cells, nu, nv, us, vs):
    """Greedy cover of the inside cells by the largest rectangles. Returns [(i0, i1, j0, j1)]."""
    free = set(cells)
    out = []
    while free:
        best = None
        for i0 in range(nu):
            for j0 in range(nv):
                if (i0, j0) not in free:
                    continue
                j_max = nv
                for i1 in range(i0, nu):
                    j1 = j0
                    while j1 < j_max and (i1, j1) in free:
                        j1 += 1
                    if j1 == j0:
                        break
                    j_max = j1
                    area = (us[i1 + 1] - us[i0]) * (vs[j_max] - vs[j0])
                    key = (round(area, 3), -i0, -j0, -i1)
                    if best is None or key > best[0]:
                        best = (key, (i0, i1, j0, j_max - 1))
        i0, i1, j0, j1 = best[1]
        for i in range(i0, i1 + 1):
            for j in range(j0, j1 + 1):
                free.discard((i, j))
        out.append((i0, i1, j0, j1))
    return out


def _percentile(v, q):
    v = sorted(v)
    return v[min(len(v) - 1, int(q * len(v)))]


def parts_for(building, dom, inside):
    box = roof_fit.obb(building)
    if box is None:
        return None
    c, u, v, hl, hw = box
    fp = building["footprint"]
    loc = [((p[0] - c[0]) * u[0] + (p[1] - c[1]) * u[1], (p[0] - c[0]) * v[0] + (p[1] - c[1]) * v[1]) for p in fp]

    def world(a, b):
        return [round(c[0] + u[0] * a + v[0] * b, 3), round(c[1] + u[1] * a + v[1] * b, 3)]

    us = _cluster([p[0] for p in loc])
    vs = _cluster([p[1] for p in loc])
    if len(us) < 2 or len(vs) < 2:
        return None
    nu, nv = len(us) - 1, len(vs) - 1
    cells = [(i, j) for i in range(nu) for j in range(nv)
             if _pip(loc, (us[i] + us[i + 1]) / 2, (vs[j] + vs[j + 1]) / 2)]
    if not cells:
        return None
    cellset = set(cells)
    # parts as lists of rectangles in local coordinates: [a0, a1, b0, b1, open sides]
    groups = []
    for i0, i1, j0, j1 in _rectangles(cells, nu, nv, us, vs):
        def outside(side):
            if side == "a0":
                return all((i0 - 1, j) not in cellset for j in range(j0, j1 + 1))
            if side == "a1":
                return all((i1 + 1, j) not in cellset for j in range(j0, j1 + 1))
            if side == "b0":
                return all((i, j0 - 1) not in cellset for i in range(i0, i1 + 1))
            return all((i, j1 + 1) not in cellset for i in range(i0, i1 + 1))
        groups.append([{"a0": us[i0], "a1": us[i1 + 1], "b0": vs[j0], "b1": vs[j1 + 1],
                        "open": {s: outside(s) for s in ("a0", "a1", "b0", "b1")}}])

    def area(g):
        return sum((r["a1"] - r["a0"]) * (r["b1"] - r["b0"]) for r in g)

    def touch(r, s):
        """Length of the border two rectangles share."""
        if abs(r["a1"] - s["a0"]) < 1e-6 or abs(s["a1"] - r["a0"]) < 1e-6:
            return max(0.0, min(r["b1"], s["b1"]) - max(r["b0"], s["b0"]))
        if abs(r["b1"] - s["b0"]) < 1e-6 or abs(s["b1"] - r["b0"]) < 1e-6:
            return max(0.0, min(r["a1"], s["a1"]) - max(r["a0"], s["a0"]))
        return 0.0

    # join rectangles under MIN_PART_M2 to the neighbour they share most border with
    changed = True
    while changed and len(groups) > 1:
        changed = False
        order = sorted(range(len(groups)), key=lambda k: (area(groups[k]), k))
        k = order[0]
        if area(groups[k]) < MIN_PART_M2:
            best, best_len = None, 0.0
            for m in range(len(groups)):
                if m == k:
                    continue
                ln = sum(touch(r, s) for r in groups[k] for s in groups[m])
                if ln > best_len + 1e-9:
                    best, best_len = m, ln
            if best is None:
                best = order[1]
            groups[best] += groups[k]
            del groups[k]
            changed = True

    def cells_of(g, step=1.0):
        pts = []
        for r in g:
            a = r["a0"] + step / 2
            while a < r["a1"]:
                b = r["b0"] + step / 2
                while b < r["b1"]:
                    x, z = c[0] + u[0] * a + v[0] * b, c[1] + u[1] * a + v[1] * b
                    if inside(x, z):
                        h = dom.sample(x, z)
                        if h is not None:
                            pts.append((a, b, h))
                    b += step
                a += step
        return pts

    # cut a single rectangle where the surface model shows a step along its length
    split = []
    for g in groups:
        if len(g) != 1:
            split.append(g)
            continue
        r = g[0]
        along_a = (r["a1"] - r["a0"]) >= (r["b1"] - r["b0"])
        lo, hi = (r["a0"], r["a1"]) if along_a else (r["b0"], r["b1"])
        width = (r["b1"] - r["b0"]) if along_a else (r["a1"] - r["a0"])
        n = int(hi - lo)
        cut = None
        if n >= 2 * int(MIN_SPLIT_LEN_M) and width >= 2.5:
            bins = [[] for _ in range(n)]
            for a, b, h in cells_of(g):
                t = (a if along_a else b) - lo
                bins[min(n - 1, int(t))].append(h)
            tops = [_percentile(bn, 0.9) if bn else None for bn in bins]
            if all(t is not None for t in tops):
                best = 0.0
                for s in range(int(MIN_SPLIT_LEN_M), n - int(MIN_SPLIT_LEN_M) + 1):
                    left, right = sorted(tops[:s]), sorted(tops[s:])
                    diff = abs(left[len(left) // 2] - right[len(right) // 2])
                    if diff >= STEP_M and abs(tops[s - 1] - tops[s]) >= STEP_SHARP_M and diff > best \
                            and s * width >= MIN_SPLIT_M2 and (n - s) * width >= MIN_SPLIT_M2:
                        best, cut = diff, lo + s
        if cut is None:
            split.append(g)
            continue
        k0, k1 = ("a0", "a1") if along_a else ("b0", "b1")
        first = dict(r, open=dict(r["open"]))
        second = dict(r, open=dict(r["open"]))
        first[k1] = cut
        first["open"][k1] = False
        second[k0] = cut
        second["open"][k0] = False
        split += [[first], [second]]
    groups = split
    if len(groups) < 2 or len(groups) > MAX_PARTS:
        return None  # one volume, or a footprint too irregular to cut sensibly

    out = []
    for g in groups:
        main = max(g, key=lambda r: (r["a1"] - r["a0"]) * (r["b1"] - r["b0"]))
        rects = []
        for r in g:
            a0 = r["a0"] - (PUSH_OUT_M if r["open"]["a0"] else 0.0)
            a1 = r["a1"] + (PUSH_OUT_M if r["open"]["a1"] else 0.0)
            b0 = r["b0"] - (PUSH_OUT_M if r["open"]["b0"] else 0.0)
            b1 = r["b1"] + (PUSH_OUT_M if r["open"]["b1"] else 0.0)
            rects.append([world(a0, b0), world(a1, b0), world(a1, b1), world(a0, b1)])

        def in_part(x, z, g=g):
            if not inside(x, z):
                return False
            a = (x - c[0]) * u[0] + (z - c[1]) * u[1]
            b = (x - c[0]) * v[0] + (z - c[1]) * v[1]
            return any(r["a0"] - 0.3 <= a <= r["a1"] + 0.3 and r["b0"] - 0.3 <= b <= r["b1"] + 0.3 for r in g)

        corners = [world(main["a0"], main["b0"]), world(main["a1"], main["b0"]),
                   world(main["a1"], main["b1"]), world(main["a0"], main["b1"])]
        fit = roof_fit.fit({"footprint": corners}, dom, in_part)
        if fit is not None and fit["shape"] in ("gable", "hip"):
            pc, pu, pv, _, _ = roof_fit.obb({"footprint": corners})
            d = pu if fit["ridge_along"] == "long" else pv
            fit["ridge_dir"] = [round(d[0], 4), round(d[1], 4)]
        hs = [h for _, _, h in cells_of(g)]
        out.append({"rects": rects, "area_m2": round(area(g), 1),
                    "top_abs": _percentile(hs, 0.95) if hs else None, "roof": fit})
    tops = [p["top_abs"] for p in out if p["top_abs"] is not None]
    if not tops:
        return None
    high = max(tops)
    for p in out:
        t = p.pop("top_abs")
        p["rel_top_m"] = round(min(0.0, (t if t is not None else high) - high), 2)
    out.sort(key=lambda p: (-p["area_m2"], p["rects"][0][0]))
    return out

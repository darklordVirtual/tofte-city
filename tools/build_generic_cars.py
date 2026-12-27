"""Build generic everyday cars (hatchback, estate, SUV, van) in Blender.

GENERATED models, not copies of any make: a body lofted through cross-sections
and smoothed with a subdivision surface, window openings inset to leave pillars
and frames, wheel-arch pockets cut with booleans, lathe-turned wheels, lamps,
mirrors and plates. Made because no realistic everyday car could be found under
CC0 or CC BY without an account (docs/asset-survey.md, "Cars, second survey").

Run: Blender -b --python tools/build_generic_cars.py -- <out_dir>

Each car is written as <name>.glb with a body mesh and four wheel nodes
(wheel_fl, wheel_fr, wheel_rl, wheel_rr; origins at the wheel centres), front
toward glTF +Z, ground at y = 0, plus <name>.json with wheel positions, radius
and size for src/vehicles/car.gd. Material names are the contract with car.gd:
paint, glass, trim, tyre, rim, lamp_front, lamp_rear, plate.
"""
import json
import math
import os
import sys

import bmesh
import bpy
import mathutils

CARS = {
    # L, W, H overall; hood length and height; belt (window sill) height; ground
    # clearance; rear window run; wheel radius; axle positions from the ends
    "hatchback": dict(L=4.28, W=1.79, H=1.46, hood=1.02, hood_h=0.98, belt=0.95, clear=0.17, rake=0.62,
                      tail=0.52, r=0.315, front_axle=0.88, rear_axle=0.74, windows=2),
    "estate": dict(L=4.68, W=1.83, H=1.47, hood=1.08, hood_h=0.97, belt=0.95, clear=0.16, rake=0.64,
                   tail=0.34, r=0.32, front_axle=0.90, rear_axle=1.02, windows=3),
    "suv": dict(L=4.55, W=1.86, H=1.68, hood=1.05, hood_h=1.12, belt=1.10, clear=0.23, rake=0.55,
                tail=0.36, r=0.36, front_axle=0.90, rear_axle=0.88, windows=3),
    "van": dict(L=4.95, W=1.92, H=1.95, hood=0.62, hood_h=1.14, belt=1.16, clear=0.19, rake=0.34,
                tail=0.12, r=0.34, front_axle=0.92, rear_axle=1.05, windows=1),
}
MATS = {}
BODY_MATS = ["paint", "glass", "trim", "lamp_front", "lamp_rear"]


def mat(name, color, metallic=0.0, rough=0.5, emission=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Metallic"].default_value = metallic
    b.inputs["Roughness"].default_value = rough
    if emission:
        b.inputs["Emission Color"].default_value = (*emission, 1.0)
        b.inputs["Emission Strength"].default_value = 1.0
    MATS[name] = m
    return m


def stations(p):
    L, H = p["L"], p["H"]
    yf, yb = -L / 2, L / 2
    c, hh, bl = p["clear"], p["hood_h"], p["belt"]
    ws_base = yf + p["hood"]
    ws_top = ws_base + (H - hh) / max(p["rake"], 0.05) * 0.62
    tail = yb - 0.20
    roof_end = tail - p["tail"]
    st = [
        (yf, 0.70, c + 0.16, hh - 0.30, hh - 0.27),
        (yf + 0.09, 0.93, c + 0.04, hh - 0.15, hh - 0.10),
        (yf + 0.50, 0.985, c, hh - 0.08, hh - 0.02),
        (ws_base, 1.0, c, bl - 0.03, hh + 0.05),
        (ws_top, 1.0, c, bl, H - 0.035),
    ]
    n = p["windows"]
    for k in range(1, n + 1):  # a station at every pillar behind the front door
        t = k / (n + 0.0)
        y = ws_top + (roof_end - ws_top) * t
        if k < n:
            st.append((y, 1.0, c, bl + 0.01, H))
    st += [
        (roof_end, 1.0, c, bl + 0.01, H - 0.03),
        (tail, 0.965, c + 0.03, bl, bl + 0.07),
        (yb - 0.07, 0.92, c + 0.05, bl - 0.12, bl - 0.06),
        (yb, 0.70, c + 0.17, bl - 0.32, bl - 0.29),
    ]
    return st, ws_base, ws_top, roof_end, tail


def ring(w, floor, belt, top):
    g = max(0.0, min(1.0, (top - belt) / 0.45))
    z5 = (belt + 0.7 * (top - belt)) * (1 - g) + (top - 0.05) * g
    half = [
        (0.0, floor), (0.80 * w, floor), (0.97 * w, floor + 0.10), (w, floor + 0.55 * (belt - floor)),
        (0.975 * w, belt), (w * (0.82 - 0.05 * g), z5), (0.42 * w, top), (0.0, top + 0.015),
    ]
    return half + [(-x, z) for x, z in half[6:0:-1]]


def build_body(name, p):
    st, ws_base, ws_top, roof_end, tail = stations(p)
    bm = bmesh.new()
    rings = []
    for (y, wf, floor, belt, top) in st:
        rings.append([bm.verts.new((x, y, z)) for x, z in ring(p["W"] / 2 * wf, floor, belt, top)])
    n = len(rings[0])
    regions = {}

    def seg_kind(k, y0, y1):
        kk = k if k < 7 else 13 - k          # mirror: segments 7..13 map to 6..0
        mid = (y0 + y1) / 2
        if kk <= 1:
            return "trim", None
        if kk == 3 and y1 <= st[2][0] + 1e-6:
            return "lamp_front", None      # lamps flush in the front corners
        if kk == 3 and y0 >= st[-3][0] - 1e-6:
            return "lamp_rear", None
        if kk == 4 and ws_base - 1e-6 <= mid <= tail:
            if mid < ws_top:
                return "glass", ("side0", k < 7)
            idx = 0
            for i, s in enumerate(st):
                if s[0] <= mid:
                    idx = i
            return "glass", ("side%d" % idx, k < 7)
        if kk in (5, 6) and ws_base <= mid <= ws_top:
            return "glass", ("screen", True)
        if kk in (5, 6) and roof_end <= mid <= tail:
            return "glass", ("rear", True)
        return "paint", None

    # the front quarter (between the screen base and its top) belongs to the front door window
    first_side = None
    for s in range(len(rings) - 1):
        for k in range(n):
            a, b = rings[s][k], rings[s][(k + 1) % n]
            c, d = rings[s + 1][(k + 1) % n], rings[s + 1][k]
            f = bm.faces.new((a, d, c, b))
            kind, reg = seg_kind(k, st[s][0], st[s + 1][0])
            f.material_index = BODY_MATS.index(kind)
            if reg:
                key = reg
                if reg[0].startswith("side"):
                    if st[s][0] < ws_top + 1e-6 and reg[0] != "side0":
                        key = ("side0", reg[1])
                    if first_side is None and reg[0] != "side0":
                        first_side = reg[0]
                regions.setdefault(key, []).append(f)
    # the first window behind the screen top joins the front quarter
    for side in (True, False):
        if first_side and (first_side, side) in regions and ("side0", side) in regions:
            regions[("side0", side)] += regions.pop((first_side, side))
    bm.faces.new(list(reversed(rings[0]))).material_index = 2
    bm.faces.new(rings[-1]).material_index = 2
    crease = bm.edges.layers.float.get("crease_edge") or bm.edges.layers.float.new("crease_edge")
    # crisp character lines along the sill, the belt and the roof edge
    for s in range(len(rings) - 1):
        for k, c in ((2, 0.55), (4, 0.7), (5, 0.45), (12, 0.55), (10, 0.7), (9, 0.45)):
            e = bm.edges.get((rings[s][k], rings[s + 1][k]))
            if e:
                e[crease] = c
    for faces in regions.values():
        res = bmesh.ops.inset_region(bm, faces=faces, thickness=0.045, use_even_offset=True, use_boundary=True)
        glass = set(faces)
        for f in res["faces"]:
            f.material_index = 2
            for e in f.edges:
                e[crease] = 1.0 if any(g in glass for g in e.link_faces) else max(e[crease], 0.6)
    for f in bm.faces:  # lamps get a sharp outline too
        if f.material_index >= 3:
            for e in f.edges:
                e[crease] = max(e[crease], 0.9)
    bm.normal_update()
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name + "_body")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("body", me)
    bpy.context.collection.objects.link(ob)
    for m in BODY_MATS:
        me.materials.append(MATS[m])
    for poly in me.polygons:
        poly.use_smooth = True
    mod = ob.modifiers.new("sub", "SUBSURF")
    mod.levels = 2
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_apply(modifier="sub")
    return ob


def cut_arches(body, p, wheels_y):
    for y in wheels_y:
        for sx in (1, -1):
            bpy.ops.mesh.primitive_cylinder_add(vertices=28, radius=p["r"] + 0.07, depth=0.62,
                                                location=(sx * (p["W"] / 2 - 0.05), y, p["r"] + 0.02),
                                                rotation=(0, math.pi / 2, 0))
            cutter = bpy.context.active_object
            cutter.data.materials.append(MATS["trim"])
            mod = body.modifiers.new("arch", "BOOLEAN")
            mod.operation = "DIFFERENCE"
            mod.object = cutter
            mod.solver = "EXACT"
            mod.material_mode = "TRANSFER"
            bpy.context.view_layer.objects.active = body
            bpy.ops.object.modifier_apply(modifier="arch")
            bpy.data.objects.remove(cutter, do_unlink=True)


def build_wheel(name, r, width=0.215):
    # lathe profile (distance from the axle, position across the wheel); +x is the outer face
    hw = width / 2
    prof = [
        (0.0, hw * 0.55, "rim"), (r * 0.16, hw * 0.60, "rim"), (r * 0.20, hw * 0.35, "rim"),
        (r * 0.56, hw * 0.50, "spoke"), (r * 0.62, hw * 0.92, "rim"), (r * 0.66, hw * 0.95, "rim"),
        (r * 0.70, hw * 1.00, "tyre"), (r * 0.90, hw * 1.02, "tyre"), (r * 0.985, hw * 0.78, "tyre"),
        (r, hw * 0.40, "tyre"), (r, -hw * 0.40, "tyre"), (r * 0.985, -hw * 0.78, "tyre"),
        (r * 0.90, -hw * 1.02, "tyre"), (r * 0.70, -hw * 1.0, "tyre"), (r * 0.62, -hw * 0.9, "rim"),
        (0.0, -hw * 0.9, "rim"),
    ]
    seg = 30
    bm = bmesh.new()
    cols = []
    for i in range(seg):
        a = math.tau * i / seg
        cols.append([bm.verts.new((x, d * math.cos(a), d * math.sin(a))) if d > 0 else None for d, x, _ in prof])
    axis = [bm.verts.new((prof[0][1], 0, 0)), bm.verts.new((prof[-1][1], 0, 0))]
    order = ["tyre", "rim", "trim"]
    for i in range(seg):
        j = (i + 1) % seg
        for k in range(len(prof) - 1):
            v = [cols[i][k], cols[j][k], cols[j][k + 1], cols[i][k + 1]]
            if v[0] is None:
                v = [axis[0], cols[j][k + 1], cols[i][k + 1]]
            elif v[2] is None:
                v = [cols[i][k], cols[j][k], axis[1]]
            f = bm.faces.new(v)
            kind = prof[k + 1][2] if prof[k][2] != "spoke" else "spoke"
            if prof[k + 1][2] == "spoke" or prof[k][2] == "spoke":
                kind = "trim" if (i % 6) in (0, 1, 2, 3) else "rim"   # five spokes with dark openings between
            f.material_index = order.index(kind if kind != "spoke" else "rim")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for m in order:
        me.materials.append(MATS[m])
    for poly in me.polygons:
        poly.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    return ob


def blob(name, loc, size, material, parent_list):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=1.0, location=loc)
    o = bpy.context.active_object
    o.scale = size
    o.data.materials.append(MATS[material])
    for poly in o.data.polygons:
        poly.use_smooth = True
    parent_list.append(o)


def box(name, loc, size, material, parent_list):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    o = bpy.context.active_object
    o.scale = size
    o.data.materials.append(MATS[material])
    parent_list.append(o)


def build(name, p, out_dir):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    MATS.clear()
    mat("paint", (0.6, 0.6, 0.62), metallic=0.6, rough=0.3)
    mat("glass", (0.03, 0.04, 0.05), metallic=0.9, rough=0.06)
    mat("trim", (0.012, 0.012, 0.014), rough=0.35)
    mat("tyre", (0.025, 0.025, 0.025), rough=0.9)
    mat("rim", (0.42, 0.43, 0.45), metallic=0.9, rough=0.38)
    mat("lamp_front", (0.78, 0.80, 0.82), metallic=0.6, rough=0.08)
    mat("lamp_rear", (0.5, 0.02, 0.02), rough=0.2, emission=(0.8, 0.04, 0.04))
    mat("plate", (0.92, 0.92, 0.9), rough=0.5)
    L, W, hh, bl = p["L"], p["W"], p["hood_h"], p["belt"]
    yf, yb = -L / 2, L / 2
    axles = [yf + p["front_axle"], yb - p["rear_axle"]]
    body = build_body(name, p)
    cut_arches(body, p, axles)
    extras = []
    for sx in (1, -1):
        blob("mirror", (sx * (W / 2 + 0.07), yf + p["hood"] + 0.22, bl + 0.06), (0.09, 0.05, 0.065), "paint", extras)
        box("mirror_arm", (sx * (W / 2 + 0.0), yf + p["hood"] + 0.22, bl + 0.02), (0.10, 0.04, 0.03), "trim", extras)
    box("grille", (0, yf + 0.03, hh - 0.40), (W * 0.46, 0.06, 0.13), "trim", extras)
    box("plate_f", (0, yf - 0.005, hh - 0.56 if hh - 0.56 > p["clear"] + 0.2 else p["clear"] + 0.22), (0.50, 0.02, 0.11), "plate", extras)
    box("plate_r", (0, yb + 0.005, bl - 0.34), (0.50, 0.02, 0.11), "plate", extras)
    bpy.ops.object.select_all(action="DESELECT")
    for o in extras + [body]:
        o.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    body = bpy.context.view_layer.objects.active
    body.name = "body"
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    wheels = {}
    info = {"wheels": {}, "radius": p["r"], "size": [round(W, 3), round(p["H"], 3), round(L, 3)]}
    track = W / 2 - 0.115
    for key, y, sx in (("fl", axles[0], 1), ("fr", axles[0], -1), ("rl", axles[1], 1), ("rr", axles[1], -1)):
        w = build_wheel("wheel_" + key, p["r"])
        if sx < 0:
            w.rotation_euler = (0, 0, math.pi)
        w.location = (sx * track, y, p["r"])
        wheels[key] = w
        info["wheels"][key] = [round(sx * track, 3), round(p["r"], 3), round(-y, 3)]  # glTF axes
    tri = 0
    for o in [body] + list(wheels.values()):
        o.data.calc_loop_triangles()
        tri += len(o.data.loop_triangles)
    info["triangles"] = tri
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=os.path.join(out_dir, "generic_%s.glb" % name), export_format="GLB",
                              use_selection=True, export_apply=True)
    with open(os.path.join(out_dir, "generic_%s.json" % name), "w") as f:
        json.dump(info, f, indent=1, sort_keys=True)
        f.write("\n")
    print("CARINFO", name, json.dumps(info))


def main():
    out_dir = sys.argv[sys.argv.index("--") + 1]
    for name, p in CARS.items():
        build(name, p, out_dir)


main()

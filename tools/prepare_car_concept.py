"""Prepare the Khronos "Car Concept" sample model for the game.

Source: KhronosGroup/glTF-Sample-Assets, Models/CarConcept, CC BY 4.0, made from
the public-domain "Free Concept Car 004" by Unity Fan. The Khronos logos are
excluded from that licence, so every image whose name starts with "Khronos" is
dropped here, along with the licence plate texture.

Run: Blender -b --python tools/prepare_car_concept.py -- <CarConcept.glb> <out.glb> <out.json>

Output: one body mesh and four wheel nodes (wheel_fl, wheel_fr, wheel_rl,
wheel_rr) with their origins at the wheel centres; front toward glTF +Z; the
ground at y = 0; a JSON file with wheel positions and radius for car.gd.
"""
import json
import sys

import bpy
import mathutils

SCALE = 0.90          # the model is 2.2 m wide; a real sports car is about 2.0 m
DROP = ("InteriorPedal", "Engine", "BodyHoodInterior", "BodyHoodUnder", "InteriorSteeringEmblem",
        "BodyWindshieldWipers", "InteriorFloormats", "BrakePad")
TARGET = {  # decimate ratio by name prefix; default by size below
    "Wheel": 0.10, "BodyWindshieldWipers": 0.05,
}


def tris(o):
    o.data.calc_loop_triangles()
    return len(o.data.loop_triangles)


def world_bounds(objs):
    lo = mathutils.Vector((1e9, 1e9, 1e9))
    hi = -lo
    for o in objs:
        for c in o.bound_box:
            p = o.matrix_world @ mathutils.Vector(c)
            lo = mathutils.Vector(map(min, lo, p))
            hi = mathutils.Vector(map(max, hi, p))
    return lo, hi


def main():
    src, out, out_json = sys.argv[sys.argv.index("--") + 1:][:3]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    scene = bpy.context.scene
    # no logos, no plate
    for m in bpy.data.materials:
        if not m.use_nodes:
            continue
        for n in list(m.node_tree.nodes):
            if n.type == "TEX_IMAGE" and n.image and (n.image.name.startswith("Khronos") or m.name == "License"):
                m.node_tree.nodes.remove(n)
    for o in list(scene.objects):
        if o.type == "MESH" and (o.name.startswith(DROP) or "BrakePad" in o.name):
            bpy.data.objects.remove(o, do_unlink=True)
    meshes = [o for o in scene.objects if o.type == "MESH"]
    # bake transforms
    for o in meshes:
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    # decimate
    for o in meshes:
        n = tris(o)
        ratio = 1.0
        if o.name.startswith("Wheel") or o.name.startswith("Mesh_"):
            ratio = 0.12 if n > 2000 else 1.0
        elif n > 6000:
            ratio = 0.22
        elif n > 2000:
            ratio = 0.40
        if ratio < 1.0:
            mod = o.modifiers.new("dec", "DECIMATE")
            mod.ratio = ratio
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier="dec")
    # wheels: group by position
    wheel_parts = {"fl": [], "fr": [], "rl": [], "rr": []}
    body = []
    for o in meshes:
        lo, hi = world_bounds([o])
        c = (lo + hi) * 0.5
        is_wheel = o.name.startswith("Wheel") or o.name.startswith("Mesh_")
        if is_wheel:
            key = ("f" if c.y < 0 else "r") + ("l" if c.x > 0 else "r")
            wheel_parts[key].append(o)
        else:
            body.append(o)

    def join(objs, name):
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        if len(objs) > 1:
            bpy.ops.object.join()
        j = bpy.context.view_layer.objects.active
        j.name = name
        return j

    body_o = join(body, "body")
    wheels = {k: join(v, "wheel_" + k) for k, v in wheel_parts.items()}
    for o in list(scene.objects):
        if o.type != "MESH":
            bpy.data.objects.remove(o, do_unlink=True)
    everything = [body_o] + list(wheels.values())
    # scale, ground at z = 0, centre between the axles
    for o in everything:
        o.scale = (SCALE, SCALE, SCALE)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.context.view_layer.update()
    lo, hi = world_bounds(everything)
    info = {"wheels": {}}
    centres = {}
    for k, w in wheels.items():
        wl, wh = world_bounds([w])
        centres[k] = (wl + wh) * 0.5
        info["radius"] = round(max(wh.z - wl.z, wh.y - wl.y) * 0.5, 3)
    mid_y = sum(c.y for c in centres.values()) / 4.0
    shift = mathutils.Vector((-(lo.x + hi.x) * 0.5, -mid_y, -lo.z))
    for o in everything:
        o.location += shift
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.transform_apply(location=True)
    for k, w in wheels.items():
        wl, wh = world_bounds([w])
        c = (wl + wh) * 0.5
        bpy.context.scene.cursor.location = c
        bpy.ops.object.select_all(action="DESELECT")
        w.select_set(True)
        bpy.context.view_layer.objects.active = w
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
        # Blender (x, y, z) -> glTF (x, z, -y)
        info["wheels"][k] = [round(c.x, 3), round(c.z, 3), round(-c.y, 3)]
    lo, hi = world_bounds(everything)
    info["size"] = [round(hi.x - lo.x, 3), round(hi.z - lo.z, 3), round(hi.y - lo.y, 3)]
    info["triangles"] = sum(tris(o) for o in everything)
    info["materials"] = sorted({m.name for o in everything for m in o.data.materials if m})
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_apply=True,
                              export_image_format="JPEG", export_jpeg_quality=85)
    with open(out_json, "w") as f:
        json.dump(info, f, indent=1, sort_keys=True)
        f.write("\n")
    print("CARINFO", json.dumps(info))


main()

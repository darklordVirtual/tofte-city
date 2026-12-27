"""Export a real, simplified mesh of each scanned tree for close range (run inside Blender).

  Blender -b -P tools/export_near_trees.py -- <tree id> [<tree id> ...]

The big Poly Haven scans carry their own reduced versions; the lightest
("_a_LOD2") is taken, simplified further to a triangle budget, moved so the
trunk stands on the origin, and written with its 1k textures to
assets/trees/<id>/near.glb. The game shows it for the few trees nearest the
camera and the baked impostor for all others.
"""
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bake_tree_impostors as bake  # noqa: E402

# Only the scans that ship their own reduced versions are exported. Reducing
# the broadleaf scans (1 to 2 million triangles of single leaves) this far
# turns the leaves into loose triangles; tried and rejected.
BUDGET = {"default": 30000, "pine_tree_01": 45000}


def export(tid):
    sc = bake.load(tid)
    bake.keep_only(sc, bake.NEAR)
    objs = bake.mesh_objects(sc)
    if not objs:
        raise SystemExit("%s: no mesh" % tid)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:   # a scan in several parts (trunk, leaves): one object
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    n = len(o.data.vertices)
    co = np.empty(n * 3, dtype=np.float32)
    o.data.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    zmin = co[:, 2].min()
    low = co[co[:, 2] < zmin + 0.03 * (co[:, 2].max() - zmin)]
    co -= np.array([low[:, 0].mean(), low[:, 1].mean(), zmin], dtype=np.float32)
    o.data.vertices.foreach_set("co", co.ravel())
    o.data.update()
    o.data.calc_loop_triangles()
    tris = len(o.data.loop_triangles)
    budget = BUDGET.get(tid, BUDGET["default"])
    if tris > budget:
        m = o.modifiers.new("simplify", "DECIMATE")
        m.ratio = budget / tris
        m.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=m.name)
        o.data.calc_loop_triangles()
    print("NEAR", tid, "triangles %d -> %d" % (tris, len(o.data.loop_triangles)), flush=True)
    for mat in bpy.data.materials:   # no displacement in a game mesh
        if mat.use_nodes:
            for node in mat.node_tree.nodes:
                if node.type == "OUTPUT_MATERIAL" and node.inputs["Displacement"].is_linked:
                    mat.node_tree.links.remove(node.inputs["Displacement"].links[0])
    out = os.path.join(bake.ROOT, "assets", "trees", tid, "near.glb")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_apply=True,
                              export_image_format="JPEG", export_jpeg_quality=85, export_yup=True,
                              export_tangents=False, export_materials="EXPORT", export_cameras=False,
                              export_lights=False, export_animations=False)
    print("WROTE", out, os.path.getsize(out) // 1000, "kB", flush=True)


if __name__ == "__main__":
    for tid in sys.argv[sys.argv.index("--") + 1:]:
        export(tid)

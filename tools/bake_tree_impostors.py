"""Bake impostor atlases from the scanned tree models (run inside Blender).

  Blender -b -P tools/bake_tree_impostors.py -- <tree id> [<tree id> ...]

Reads data/cache/trees/<id>/*.gltf (tools/fetch_trees.py) and writes
assets/trees/<id>/albedo.png, normal.png and impostor.json.

Each atlas holds three side views (azimuth 0, 60, 120 degrees) and one view
from straight above. Albedo is the unlit base colour darkened by ambient
occlusion, so the game lights it. The normal map is in the space of the card
the view is put on: x right, y up, z towards the viewer.
"""
import json
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
AZIMUTHS = (0.0, 60.0, 120.0)
SAMPLES = 24
MARGIN = 1.03


def find_gltf(tid):
    d = os.path.join(ROOT, "data", "cache", "trees", tid)
    for f in os.listdir(d):
        if f.endswith(".gltf"):
            return os.path.join(d, f)
    raise SystemExit("no glTF for " + tid)


def world_points():
    chunks = []
    for o in bpy.context.scene.objects:
        if o.type != "MESH":
            continue
        n = len(o.data.vertices)
        co = np.empty(n * 3, dtype=np.float32)
        o.data.vertices.foreach_get("co", co)
        m = np.array(o.matrix_world, dtype=np.float32)
        chunks.append(co.reshape(-1, 3) @ m[:3, :3].T + m[:3, 3])
    return np.concatenate(chunks)


def source(sock):
    return sock.links[0].from_socket if sock.is_linked else None


def prepare_material(mat):
    """Adds an unlit albedo branch and a normal branch; returns a switch."""
    nt = mat.node_tree
    out = next((n for n in nt.nodes if n.type == "OUTPUT_MATERIAL" and n.is_active_output), None)
    bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if out is None or bsdf is None:
        return None
    N = nt.nodes.new
    L = nt.links.new

    # albedo * ambient occlusion
    ao = N("ShaderNodeAmbientOcclusion")
    ao.samples = 8
    ao.inputs["Distance"].default_value = 0.35
    shade = N("ShaderNodeMath")
    shade.operation = "MULTIPLY_ADD"
    L(ao.outputs["AO"], shade.inputs[0])
    shade.inputs[1].default_value = 0.7
    shade.inputs[2].default_value = 0.3
    mul = N("ShaderNodeVectorMath")
    mul.operation = "SCALE"
    col = source(bsdf.inputs["Base Color"])
    if col:
        L(col, mul.inputs[0])
    else:
        mul.inputs[0].default_value = bsdf.inputs["Base Color"].default_value[:3]
    L(shade.outputs[0], mul.inputs["Scale"])
    em_a = N("ShaderNodeEmission")
    L(mul.outputs[0], em_a.inputs["Color"])

    # normal in camera space, z folded towards the viewer
    xf = N("ShaderNodeVectorTransform")
    xf.vector_type = "NORMAL"
    xf.convert_from = "WORLD"
    xf.convert_to = "CAMERA"
    nrm = source(bsdf.inputs["Normal"])
    if nrm is None:
        geo = N("ShaderNodeNewGeometry")
        nrm = geo.outputs["Normal"]
    L(nrm, xf.inputs[0])
    sep = N("ShaderNodeSeparateXYZ")
    L(xf.outputs[0], sep.inputs[0])
    ab = N("ShaderNodeMath")
    ab.operation = "ABSOLUTE"
    L(sep.outputs["Z"], ab.inputs[0])
    comb = N("ShaderNodeCombineXYZ")
    L(sep.outputs["X"], comb.inputs["X"])
    L(sep.outputs["Y"], comb.inputs["Y"])
    L(ab.outputs[0], comb.inputs["Z"])
    enc = N("ShaderNodeVectorMath")
    enc.operation = "MULTIPLY_ADD"
    L(comb.outputs[0], enc.inputs[0])
    enc.inputs[1].default_value = (0.5, 0.5, 0.5)
    enc.inputs[2].default_value = (0.5, 0.5, 0.5)
    em_n = N("ShaderNodeEmission")
    L(enc.outputs[0], em_n.inputs["Color"])

    # alpha cut-out, if the material has one
    transp = N("ShaderNodeBsdfTransparent")
    mix = N("ShaderNodeMixShader")
    alpha = source(bsdf.inputs["Alpha"])
    if alpha:
        L(alpha, mix.inputs[0])
    else:
        mix.inputs[0].default_value = bsdf.inputs["Alpha"].default_value
    L(transp.outputs[0], mix.inputs[1])
    L(mix.outputs[0], out.inputs["Surface"])

    def switch(kind):
        L((em_a if kind == "albedo" else em_n).outputs[0], mix.inputs[2])
    return switch


def render(path, w, h, kind, switches):
    sc = bpy.context.scene
    sc.render.resolution_x = w
    sc.render.resolution_y = h
    sc.view_settings.view_transform = "Standard" if kind == "albedo" else "Raw"
    for s in switches:
        s(kind)
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    img = bpy.data.images.load(path)
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    bpy.data.images.remove(img)
    os.remove(path)
    return px.reshape(h, w, 4)


def dilate(rgb, alpha, passes=24):
    """Bleeds colour into transparent pixels so mipmaps get no dark fringe."""
    known = alpha > 0.5
    mean = rgb[known].mean(axis=0) if known.any() else np.zeros(3, np.float32)
    rgb = np.where(known[..., None], rgb, 0.0)
    for _ in range(passes):
        acc = np.zeros_like(rgb)
        cnt = np.zeros(known.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            acc += np.roll(rgb * known[..., None], (dy, dx), (0, 1))
            cnt += np.roll(known, (dy, dx), (0, 1))
        new = (~known) & (cnt > 0)
        rgb[new] = acc[new] / cnt[new][:, None]
        known = known | new
    rgb[~known] = mean
    return rgb


def save(path, px):
    h, w, _ = px.shape
    img = bpy.data.images.new("out", w, h, alpha=True)
    img.pixels.foreach_set(np.clip(px, 0, 1).astype(np.float32).ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def bake(tid):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=find_gltf(tid))
    sc = bpy.context.scene
    # A package can hold several trees side by side; bake the first one.
    meshes = sorted((o for o in sc.objects if o.type == "MESH"), key=lambda o: o.name)
    for o in meshes[1:]:
        bpy.data.objects.remove(o, do_unlink=True)
    pts = world_points()
    zmin = float(pts[:, 2].min())
    height = float(pts[:, 2].max()) - zmin
    low = pts[pts[:, 2] < zmin + 0.03 * height]
    axis = low[:, :2].mean(axis=0)
    radius = float(np.sqrt(((pts[:, :2] - axis) ** 2).sum(axis=1)).max())
    width = 2.0 * radius
    tris = sum(len(o.data.polygons) for o in sc.objects if o.type == "MESH")
    print("TREE", tid, "height %.2f width %.2f polys %d" % (height, width, tris))
    del pts, low

    wide = width / height > 0.75
    tw, th = (1024, 1024) if wide else (512, 1024)
    # atlas tiles: left to right, top to bottom
    cols = 2 if wide else 4
    rows = 2 if wide else 1
    aw, ah = cols * tw, rows * th

    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = SAMPLES
    sc.cycles.use_denoising = False
    sc.cycles.max_bounces = 0
    sc.cycles.transparent_max_bounces = 32
    sc.render.film_transparent = True
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.look = "None"
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.0
    sc.world = world

    switches = [s for s in (prepare_material(m) for m in bpy.data.materials if m.use_nodes) if s]
    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.clip_start = 0.01
    cam_data.clip_end = 1000.0
    cam = bpy.data.objects.new("cam", cam_data)
    sc.collection.objects.link(cam)
    sc.camera = cam

    albedo = np.zeros((ah, aw, 4), np.float32)
    normal = np.zeros((ah, aw, 4), np.float32)
    tmp = os.path.join(bpy.app.tempdir, "tile.png")
    tiles = []

    def place(ix, a_px, n_px):
        c, r = ix % cols, ix // cols
        h, w, _ = a_px.shape
        # pixel rows are bottom-up; tile row 0 is the top of the atlas
        y0 = ah - (r + 1) * th + (th - h)
        x0 = c * tw
        albedo[y0:y0 + h, x0:x0 + w] = a_px
        normal[y0:y0 + h, x0:x0 + w] = n_px
        # uv with v down: left, top, right, bottom
        return [x0 / aw, 1.0 - (y0 + h) / ah, (x0 + w) / aw, 1.0 - y0 / ah]

    # side views: the tile's bottom edge is the ground
    scale = max(height, width * th / tw) * MARGIN
    for i, az in enumerate(AZIMUTHS):
        a = math.radians(az)
        cam_data.ortho_scale = scale
        cam.location = Vector((axis[0] + math.sin(a) * 100.0, axis[1] - math.cos(a) * 100.0,
                               zmin + scale * 0.5))
        cam.rotation_euler = (math.radians(90.0), 0.0, a)
        a_px = render(tmp, tw, th, "albedo", switches)
        n_px = render(tmp, tw, th, "normal", switches)
        tiles.append({"azimuth_deg": az, "uv": place(i, a_px, n_px),
                      "width_m": scale * tw / th, "height_m": scale})

    # view from above
    top_scale = width * MARGIN
    cam_data.ortho_scale = top_scale
    cam.location = Vector((axis[0], axis[1], zmin + height + 100.0))
    cam.rotation_euler = (0.0, 0.0, 0.0)
    a_px = render(tmp, tw, tw, "albedo", switches)
    n_px = render(tmp, tw, tw, "normal", switches)
    top = {"uv": place(3, a_px, n_px), "size_m": top_scale}

    alpha = albedo[..., 3]
    albedo[..., :3] = dilate(albedo[..., :3], alpha)
    normal[..., :3] = dilate(normal[..., :3], alpha)
    normal[..., 3] = 1.0
    # where the canopy is: used to place the top card and the crown centre
    out_dir = os.path.join(ROOT, "assets", "trees", tid)
    os.makedirs(out_dir, exist_ok=True)
    save(os.path.join(out_dir, "albedo.png"), albedo)
    save(os.path.join(out_dir, "normal.png"), normal)
    with open(os.path.join(out_dir, "impostor.json"), "w", encoding="utf8") as f:
        json.dump({"id": tid, "source": "https://polyhaven.com/a/" + tid, "licence": "CC0 1.0",
                   "source_polygons": tris, "height_m": round(height, 4), "width_m": round(width, 4),
                   "sides": tiles, "top": top}, f, indent=1)
        f.write("\n")
    print("BAKED", tid, aw, ah)


if __name__ == "__main__":
    for tid in sys.argv[sys.argv.index("--") + 1:]:
        bake(tid)

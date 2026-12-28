"""Bake view-dependent impostor atlases from the scanned tree models (run inside Blender).

  Blender -b -P tools/bake_tree_impostors.py -- <tree id> [<tree id> ...]

Reads data/cache/trees/<id>/ (a .blend or .gltf from tools/fetch_trees.py) and
writes assets/trees/<id>/albedo.png, normal.png and impostor.json.

The atlas is a hemi-octahedral impostor: FRAMES x FRAMES orthographic views of
the tree from directions spread over the upper hemisphere (horizon to
zenith). In the game one camera-facing card per tree shows the views nearest
to the direction it is seen from (src/shaders/tree_impostor.gdshader), so the
silhouette is right from the street and from the air.

Albedo is the unlit base colour darkened by ambient occlusion, so the game
lights it. The normal map is in the view's own space: x right, y up, z
towards the viewer. Directions are in the game's frame (y up); Blender's
(x, y, z) is the game's (x, -z, y).
"""
import json
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FRAMES = 6
SAMPLES = 16
MARGIN = 1.04
# The big scans hold three trees (a, b, c), each at three levels of detail,
# plus the parts they were assembled from. Bake variant "a" at full detail.
PICK = {}
# A dense garden bush put together from the thin plants of a shrub scan:
# output id -> source package. GENERATED arrangement, scanned plants.
COMPOSE = {"bush_01": "shrub_02"}
VARIANT = "_a_LOD0"
NEAR = "_a_LOD2"


def find_source(tid):
    d = os.path.join(ROOT, "data", "cache", "trees", tid)
    for ext in (".blend", ".gltf"):
        for f in sorted(os.listdir(d)):
            if f.endswith(ext):
                return os.path.join(d, f)
    raise SystemExit("no model for " + tid)


def load(tid):
    path = find_source(tid)
    if path.endswith(".blend"):
        bpy.ops.wm.open_mainfile(filepath=path)
    else:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=path)
    sc = bpy.context.scene
    for o in list(sc.objects):
        if o.type in ("LIGHT", "CAMERA"):
            bpy.data.objects.remove(o, do_unlink=True)
    return sc


def keep_only(sc, suffix):
    """In a package with variants, removes everything but the one wanted."""
    chosen = [o for o in bpy.data.objects if o.type == "MESH" and o.name.endswith(suffix)]
    if not chosen:
        return
    for o in list(bpy.data.objects):
        if o is not chosen[0]:
            bpy.data.objects.remove(o, do_unlink=True)
    if chosen[0].name not in sc.collection.all_objects:
        sc.collection.objects.link(chosen[0])


def mesh_objects(sc):
    return sorted((o for o in sc.objects if o.type == "MESH" and not o.hide_render), key=lambda o: o.name)


def world_points(sc, limit=400000):
    """Vertices of the evaluated scene (modifiers and instances applied), subsampled."""
    dg = bpy.context.evaluated_depsgraph_get()
    chunks = []
    total = 0
    for inst in dg.object_instances:
        o = inst.object
        if o.type != "MESH" or len(o.data.vertices) == 0:
            continue
        n = len(o.data.vertices)
        total += len(o.data.polygons)
        co = np.empty(n * 3, dtype=np.float32)
        o.data.vertices.foreach_get("co", co)
        co = co.reshape(-1, 3)
        step = max(1, n // 20000)
        m = np.array(inst.matrix_world, dtype=np.float32)
        chunks.append(co[::step] @ m[:3, :3].T + m[:3, 3])
    pts = np.concatenate(chunks)
    if len(pts) > limit:
        pts = pts[:: len(pts) // limit]
    return pts, total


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

    ao = N("ShaderNodeAmbientOcclusion")
    ao.samples = 8
    ao.inputs["Distance"].default_value = 0.6
    shade = N("ShaderNodeMath")
    shade.operation = "MULTIPLY_ADD"
    L(ao.outputs["AO"], shade.inputs[0])
    shade.inputs[1].default_value = 0.75
    shade.inputs[2].default_value = 0.25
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
    ab = N("ShaderNodeMath")       # Blender's camera looks along -z: fold towards the viewer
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

    transp = N("ShaderNodeBsdfTransparent")
    mix = N("ShaderNodeMixShader")
    alpha = source(bsdf.inputs["Alpha"])
    if alpha:
        L(alpha, mix.inputs[0])
    else:
        mix.inputs[0].default_value = bsdf.inputs["Alpha"].default_value
    L(transp.outputs[0], mix.inputs[1])
    L(mix.outputs[0], out.inputs["Surface"])
    if out.inputs["Displacement"].is_linked:
        nt.links.remove(out.inputs["Displacement"].links[0])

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


def dilate(rgb, alpha, passes=16):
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


def frame_dir(i, j):
    """Game-space direction (y up) from the tree towards the camera of frame (i, j)."""
    px = 2.0 * i / (FRAMES - 1) - 1.0
    py = 2.0 * j / (FRAMES - 1) - 1.0
    x = (px + py) * 0.5
    z = (px - py) * 0.5
    y = 1.0 - abs(x) - abs(z)
    v = Vector((x, max(y, 0.0), z))
    return v.normalized()


def camera_basis(d):
    """Blender-space right, up, forward-to-viewer for a game-space direction."""
    f = Vector((d.x, -d.z, d.y))
    up = Vector((0.0, 0.0, 1.0))
    r = up.cross(f)
    r = Vector((1.0, 0.0, 0.0)) if r.length < 1e-3 else r.normalized()
    return r, f.cross(r), f


def compose(sc):
    """Copies of the package's plants, turned and scaled, packed into one bush."""
    import random
    rnd = random.Random(7)
    plants = mesh_objects(sc)
    for o in plants:   # stand each plant on the origin first
        bpy.context.view_layer.objects.active = o
        co = np.empty(len(o.data.vertices) * 3, dtype=np.float32)
        o.data.vertices.foreach_get("co", co)
        co = co.reshape(-1, 3)
        m = np.array(o.matrix_world, dtype=np.float32)
        w = co @ m[:3, :3].T + m[:3, 3]
        low = w[w[:, 2] < w[:, 2].min() + 0.05]
        o.location.x -= float(low[:, 0].mean())
        o.location.y -= float(low[:, 1].mean())
        o.location.z -= float(w[:, 2].min())
    bpy.context.view_layer.update()
    for k in range(34):
        src = plants[k % len(plants)]
        c = src.copy()
        sc.collection.objects.link(c)
        r = 0.62 * math.sqrt(rnd.random())
        a = rnd.random() * math.tau
        c.location = (src.location.x + r * math.cos(a), src.location.y + r * math.sin(a), src.location.z - 0.05)
        c.rotation_mode = "XYZ"
        c.rotation_euler = (rnd.uniform(-0.25, 0.25), rnd.uniform(-0.25, 0.25), rnd.random() * math.tau)
        sc_ = rnd.uniform(0.55, 0.95)
        c.scale = (src.scale[0] * sc_, src.scale[1] * sc_, src.scale[2] * sc_ * rnd.uniform(0.8, 1.0))
    for o in plants:
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.context.view_layer.update()


def bake(tid):
    sc = load(COMPOSE.get(tid, tid))
    if tid in COMPOSE:
        compose(sc)
    keep_only(sc, VARIANT)
    if tid in PICK:   # a package of separate plants side by side: bake one
        objs = mesh_objects(sc)
        for o in objs:
            if o is not objs[PICK[tid]]:
                bpy.data.objects.remove(o, do_unlink=True)
    pts, polys = world_points(sc)
    zmin = float(pts[:, 2].min())
    height = float(pts[:, 2].max()) - zmin
    low = pts[pts[:, 2] < zmin + 0.03 * height]
    axis = low[:, :2].mean(axis=0)                      # where the trunk meets the ground
    mid = (pts[:, :2].min(axis=0) + pts[:, :2].max(axis=0)) * 0.5
    centre = Vector((float(mid[0]), float(mid[1]), zmin + height * 0.5))
    rel = pts - np.array(centre, dtype=np.float32)
    width = 2.0 * float(np.sqrt((rel[:, :2] ** 2).sum(axis=1)).max())
    # the view centre relative to the trunk foot, in the game's axes (x, z)
    offset = [float(mid[0] - axis[0]), -float(mid[1] - axis[1])]
    print("TREE", tid, "height %.2f width %.2f polys %d" % (height, width, polys), flush=True)

    # extent of the tree in every view
    half_w = half_h = 0.0
    for j in range(FRAMES):
        for i in range(FRAMES):
            r, u, _ = camera_basis(frame_dir(i, j))
            half_w = max(half_w, float(np.abs(rel @ np.array(r, dtype=np.float32)).max()))
            half_h = max(half_h, float(np.abs(rel @ np.array(u, dtype=np.float32)).max()))
    tall = half_h > 1.45 * half_w
    tw, th = (340, 680) if tall else (340, 340)
    fh = max(2.0 * half_h, 2.0 * half_w * th / tw) * MARGIN
    fw = fh * tw / th
    aw, ah = FRAMES * tw, FRAMES * th

    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = SAMPLES
    sc.cycles.use_adaptive_sampling = False
    sc.cycles.use_denoising = False
    sc.cycles.max_bounces = 0
    sc.cycles.transparent_max_bounces = 48
    sc.cycles.pixel_filter_type = "BLACKMAN_HARRIS"
    sc.render.use_persistent_data = True
    sc.render.film_transparent = True
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.render.use_compositing = False
    sc.render.use_sequencer = False
    sc.view_settings.look = "None"
    sc.view_settings.exposure = 0.0
    sc.view_settings.gamma = 1.0
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.0
    sc.world = world

    switches = [s for s in (prepare_material(m) for m in bpy.data.materials if m.use_nodes) if s]
    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.clip_start = 0.01
    cam_data.clip_end = 1000.0
    cam_data.ortho_scale = max(fw, fh)
    cam = bpy.data.objects.new("cam", cam_data)
    sc.collection.objects.link(cam)
    sc.camera = cam

    albedo = np.zeros((ah, aw, 4), np.float32)
    normal = np.zeros((ah, aw, 4), np.float32)
    tmp = os.path.join(bpy.app.tempdir, "tile.png")
    for j in range(FRAMES):
        for i in range(FRAMES):
            r, u, f = camera_basis(frame_dir(i, j))
            m = Matrix((r, u, f)).transposed().to_4x4()
            m.translation = centre + f * 300.0
            cam.matrix_world = m
            y0 = ah - (j + 1) * th   # pixel rows are bottom-up; frame row 0 is the top of the atlas
            x0 = i * tw
            albedo[y0:y0 + th, x0:x0 + tw] = render(tmp, tw, th, "albedo", switches)
            normal[y0:y0 + th, x0:x0 + tw] = render(tmp, tw, th, "normal", switches)
        print("row", j, flush=True)

    alpha = albedo[..., 3]
    albedo[..., :3] = dilate(albedo[..., :3], alpha)
    normal[..., :3] = dilate(normal[..., :3], alpha)
    normal[..., 3] = 1.0
    # the normal map at half size: lighting detail matters less than colour
    nh = normal.reshape(ah // 2, 2, aw // 2, 2, 4).mean(axis=(1, 3))
    out_dir = os.path.join(ROOT, "assets", "trees", tid)
    os.makedirs(out_dir, exist_ok=True)
    save(os.path.join(out_dir, "albedo.png"), albedo)
    save(os.path.join(out_dir, "normal.png"), nh)
    with open(os.path.join(out_dir, "impostor.json"), "w", encoding="utf8") as fjs:
        json.dump({"id": tid, "source": "https://polyhaven.com/a/" + COMPOSE.get(tid, tid), "licence": "CC0 1.0",
                   "source_polygons": polys, "height_m": round(height, 4), "width_m": round(width, 4),
                   "frames": FRAMES, "frame_w_m": round(fw, 4), "frame_h_m": round(fh, 4),
                   "centre_y_m": round(height * 0.5, 4),
                   "centre_x_m": round(offset[0], 4), "centre_z_m": round(offset[1], 4)}, fjs, indent=1)
        fjs.write("\n")
    print("BAKED", tid, aw, ah, flush=True)


if __name__ == "__main__":
    for tid in sys.argv[sys.argv.index("--") + 1:]:
        bake(tid)

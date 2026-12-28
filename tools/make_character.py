"""Generate the player character with MPFB (MakeHuman for Blender) and export glb.

Run headless:
  /Applications/Blender.app/Contents/MacOS/Blender -b --python tools/make_character.py -- OUT.glb

Needs the MPFB extension (`Blender -b --online-mode --command extension install -e mpfb`,
add-on code GPL-3) and the "MakeHuman system assets" pack (CC0) unpacked into
MPFB's user data folder. Generated characters and the pack's skins, hair and
clothes are CC0. The figure is a generic adult, not a likeness of anyone.
"""
import os
import sys

import bpy
from bl_ext.blender_org.mpfb.services.exportservice import ExportService
from bl_ext.blender_org.mpfb.services.humanservice import HumanService
from bl_ext.blender_org.mpfb.services.locationservice import LocationService
from bl_ext.blender_org.mpfb.services.targetservice import TargetService

OUT = sys.argv[sys.argv.index("--") + 1]
SKIN = "skins/young_caucasian_male/young_caucasian_male.mhmat"
PARTS = [  # (file under MPFB user data, asset type)
    ("eyes/low-poly/low-poly.mhclo", "Eyes"),
    ("eyebrows/eyebrow001/eyebrow001.mhclo", "Eyebrows"),
    ("eyelashes/eyelashes01/eyelashes01.mhclo", "Eyelashes"),
    ("hair/short02/short02.mhclo", "Hair"),
    ("clothes/male_casualsuit06/male_casualsuit06.mhclo", "Clothes"),
    ("clothes/shoes04/shoes04.mhclo", "Clothes"),
]


# The pack's T-shirt carries the MakeHuman emblem. It is painted out: each
# column of the print is replaced by a blend of the cloth just above and below.
PRINT_RECTS = [(380, 235, 620, 335), (890, 240, 1290, 425), (1490, 315, 1550, 370)]  # x0, y0, x1, y1, y down


def _remove_shirt_print():
    import numpy as np
    for img in bpy.data.images:
        if "casualsuit06_diffuse" not in img.name:
            continue
        w, h = img.size
        px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1].copy()
        k = w / 2048.0
        for x0, y0, x1, y1 in PRINT_RECTS:
            x0, y0, x1, y1 = [int(v * k) for v in (x0, y0, x1, y1)]
            top = px[y0 - 6:y0 - 1, x0:x1].mean(axis=0)
            bottom = px[y1 + 1:y1 + 6, x0:x1].mean(axis=0)
            t = np.linspace(0.0, 1.0, y1 - y0)[:, None, None]
            px[y0:y1, x0:x1] = top[None] * (1 - t) + bottom[None] * t
        img.pixels = px[::-1].ravel()
        img.pack()
        print("PRINT REMOVED", img.name)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    data = LocationService.get_user_data()
    macro = TargetService.get_default_macro_info_dict()
    macro.update(gender=1.0, age=0.5, muscle=0.55, weight=0.5, height=0.55)
    macro["race"] = {"asian": 0.0, "caucasian": 1.0, "african": 0.0}
    base = HumanService.create_human(scale=0.1, macro_detail_dict=macro)
    HumanService.set_character_skin(os.path.join(data, SKIN), base, skin_type="GAMEENGINE")
    rig = HumanService.add_builtin_rig(base, "game_engine")
    for rel, kind in PARTS:
        path = os.path.join(data, rel)
        if not os.path.exists(path):
            print("MISSING", path)
            continue
        HumanService.add_mhclo_asset(path, base, asset_type=kind, subdiv_levels=0, material_type="GAMEENGINE")
    # Bake the body shape into the mesh (otherwise the exporter writes the
    # unshaped base body with morph targets), then remove the helper geometry
    # and the skin hidden under the clothes.
    TargetService.bake_targets(base)
    ExportService.bake_modifiers_remove_helpers(base, bake_masks=True, bake_subdiv=False, remove_helpers=True)
    _remove_shirt_print()
    tris = 0
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.data.calc_loop_triangles()
            tris += len(o.data.loop_triangles)
            print("MESH", o.name, len(o.data.loop_triangles), [m.name for m in o.data.materials])
    print("TRIANGLES", tris)
    print("BONES", [(b.name, b.parent.name if b.parent else None) for b in rig.data.bones])
    print("HEIGHT", max((o.matrix_world @ v.co).z for o in bpy.data.objects if o.type == "MESH" for v in o.data.vertices))
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=False, export_animations=False,
                              export_image_format="JPEG", export_jpeg_quality=85, export_yup=True)


main()

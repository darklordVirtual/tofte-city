# Engine pin and feature verification

SDD 6.1 asks that every renderer feature the SDD names is checked against the
documentation of the pinned version before it is relied on. This is that check, read
from `docs.godotengine.org/en/stable/` (which is the 4.8 branch) and the 4.8 release
notes on 2026-12-27. Nothing here has been benchmarked. Performance on the target Mac
is measured in Stage 2 (risk R3).

## Pin

| | |
|---|---|
| Version | Godot 4.8-stable, build `4.8.stable.official.6b1d9928d` |
| Released | 2026-12-10. No 4.8.1 exists yet. 4.9-dev1 exists and is not used. |
| Install | `brew install --cask godot` (binary `godot` on PATH, app in `/Applications/Godot.app`) |
| Direct download | `https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_macos.arm64.zip` |
| Checksums | `SHA512-SUMS.txt` in the same GitHub release |
| Renderer | Forward+ on the Metal driver (default on Apple Silicon; setting `rendering/rendering_device/driver.macos`) |
| Minimum macOS | 13, with 14 recommended. The target Mac runs 14.6.1. |

From 4.8 the macOS editor is a separate download per architecture, there is no
universal build. Move to a 4.8.x patch release when one appears, in its own commit.

## Features the SDD names

"Docs" paths are relative to `https://docs.godotengine.org/en/stable/`.

| Feature (SDD reference) | In 4.8 Forward+ on macOS | What the documentation warns about | Docs |
|---|---|---|---|
| Real-time GI: SDFGI (5.2, App. C) | Available | One of the most demanding GI techniques. On integrated graphics the settings must be lowered for reasonable performance. Cascade shifts are visible as the camera moves, worse when it moves fast, which a driving game does. No dynamic occluders. | `tutorials/3d/global_illumination/using_sdfgi.html` |
| VoxelGI | Available | Baked, for small and medium scenes, at most 8 nodes drawn. Not suited to a streamed open world. | `tutorials/3d/global_illumination/using_voxel_gi.html` |
| Baked lightmaps: LightmapGI (App. C) | Available, baked on the GPU | Faster on a dedicated GPU. The engine may crash if the lightmap texture gets too large. Not meant for procedural levels. Nothing is stated about baking on an 8 GB Mac. | `tutorials/3d/global_illumination/using_lightmap_gi.html` |
| Reflection probes | Available | 64 by default, up to 256. "Once" update mode is described as suited to integrated graphics. | `tutorials/3d/global_illumination/reflection_probes.html` |
| SSR on water and glass | Available | Half resolution by default. Reflects opaque geometry only, so water and glass reflect the scene but are not themselves reflected. | `tutorials/3d/environment_and_post_processing.html` |
| SSAO, SSIL | Available | 4.8 adds a multi-bounce SSAO approximation, on by default in new projects. | same |
| Contact shadows (R-REND-03) | Available | New screen-space contact shadows in 4.8, Forward+ only, "moderate GPU performance cost". | `tutorials/3d/lights_and_shadows.html` |
| Sun with 4 cascades (App. C) | Available, 4 is the maximum | Slowest directional mode, large objects are drawn once per split. Shadow atlas 4096 by default, 2048 suggested for low-end GPUs. | `classes/class_directionallight3d.html` |
| Volumetric fog | Available | Tunable through project settings. | `tutorials/3d/volumetric_fog.html` |
| TAA | Available | "The implementation is not complete yet". Ghosting on skinned meshes and particles, which means pedestrians. | `tutorials/3d/3d_antialiasing.html` |
| Upscaling (App. C, R2) | FSR 1, FSR 2.2, MetalFX spatial and temporal | FSR 2 is the slowest and may cost too much on slow GPUs. MetalFX only exists on the Metal driver and has no performance guidance in the docs. | `tutorials/3d/resolution_scaling.html`, `classes/class_viewport.html` |
| Tone mapping: Filmic or AgX | Both available, also ACES | AgX is the slowest tonemapper. | `classes/class_environment.html` |
| Auto exposure | Available through CameraAttributes | | `classes/class_cameraattributes.html` |
| Bloom | Available | Bicubic upscale can be costly on integrated graphics. | `tutorials/3d/environment_and_post_processing.html` |
| Physical sky | `PhysicalSkyMaterial` available | Slightly slower than the procedural sky. | `classes/class_physicalskymaterial.html` |
| Occlusion culling | Available, off by default | CPU rasteriser, occluders baked in the editor. The docs say large open scenes gain more from mesh LOD and visibility ranges. MultiMesh is not part of the bake. | `tutorials/3d/occlusion_culling.html` |
| Mesh LOD | Automatic on import for glTF and similar | Procedural meshes get no automatic LOD. The build step must call `ImporterMesh.generate_lods()` or produce its own. | `tutorials/3d/mesh_lod.html` |
| Visibility ranges | Available, also on MultiMeshInstance3D | Alpha fade only. | `tutorials/3d/visibility_ranges.html` |
| MultiMesh scatter | Available | The whole MultiMesh is culled as one unit, so scatter must be split per chunk. | `tutorials/performance/using_multimesh.html` |
| Terrain | No built-in terrain node | `HeightMapShape3D` exists for collision. Visual terrain is `ArrayMesh` chunks built by `tools/build_world`. | `tutorials/3d/procedural_geometry/index.html` |
| `VehicleBody3D` (6.4) | Available | See below. | `classes/class_vehiclebody3d.html` |
| Navigation | `NavigationRegion3D` baking from script, chunked baking, `AStar3D` | Scene-tree geometry parsing runs on the main thread. | `tutorials/navigation/navigation_using_navigationmeshes.html` |
| Headless | `--headless`, `--import`, `-s script`, `--quit-after`, `--write-movie` | Headless disables all rendering. Screenshots need a real window. | `tutorials/editor/command_line_tutorial.html` |

Nothing the SDD names is documented as missing on macOS or Apple Silicon.

## Where the documentation and the SDD pull apart

### Vehicles

The class reference says `VehicleBody3D` "has known issues and isn't designed to provide
realistic 3D vehicle physics", and it has no gears. The feature list calls it arcade
physics. The SDD (6.4, R-VEH-01) asks for a torque curve, gears, brake bias, handbrake,
tyre slip and body roll.

Proposal: keep `VehicleBody3D` and its ray-cast wheels for suspension and contact, and
put the drivetrain (torque curve, gearbox, brake bias, handbrake) in GDScript on top,
feeding `engine_force` and `brake` per wheel. Judge it in Stage 5 against R-VEH-01. If
its tyre model cannot give believable slip, the fallback is a custom ray-cast wheel on
`RigidBody3D`, still GDScript. That would be a decision for the Stage 5 report, not a
silent swap.

### Physics engine

Projects created in 4.6 or later get Jolt as the 3D physics engine. The docs do not say
whether `VehicleBody3D` is supported on Jolt. The source uses only the generic physics
API, so it should work, but it has not been run. Stage 5 starts by testing the same car
on both engines and picking one.

### Global illumination

The docs' own advice for integrated graphics is reflection probes in "Once" mode and
baked lightmaps, and it warns about SDFGI. The world here is generated by a build step
and static, so baking is possible in principle, but baking 417 buildings plus terrain
on an 8 GB machine is unproven and lightmaps are not designed for procedural worlds.
Stage 2 measures three candidates on a test scene, as the SDD says (R3):

1. SDFGI at reduced settings (half resolution, fewer cascades).
2. No real-time GI: sky light plus SSIL plus reflection probes, with strong SSAO.
3. LightmapGI for buildings and terrain if the bake fits in memory.

R-REND-02 requires GI at the High preset. If only option 2 holds 30 fps, the report
says so and the owner decides whether SSIL plus probes counts as GI for this project.

### Anti-aliasing

TAA ghosts on skinned meshes. MetalFX temporal upscaling is the native alternative on
this GPU and gives resolution scaling at the same time. Both are compared in Stage 2.

## Test tooling

| Tool | Version | Licence | 4.8 status |
|---|---|---|---|
| In-repo GDScript runner | n/a | n/a | Chosen for now, no dependency (decision D-007) |
| GUT | 9.7.1 | MIT | README lists 4.7.x, no 4.8 row yet |
| gdUnit4 | 6.2.3 | MIT | Lists up to 4.7.1; 4.8 support is on unreleased master |
| `chickensoft-games/setup-godot` | 2.5.0 | MIT | Supports the per-architecture 4.8 macOS builds |
| `barichello/godot-ci` | 4.8-stable | MIT | Docker image for Linux runners |

CI (Stage 1) runs headless on a Linux runner. Whether GitHub's macOS runners can render
is unverified, so golden screenshots and performance runs are done on the target Mac.

## Not verified

- Any frame rate. No scene exists yet.
- `VehicleBody3D` on Jolt, in practice.
- Lightmap baking memory use on 8 GB.
- That viewport capture fails under `--headless`. The docs say rendering is disabled,
  they do not say what the capture call returns.
- Terrain3D (MIT GDExtension, 1.1.0) against 4.8-stable. It is not proposed: the SDD
  rules out GDExtension without a profiled need.

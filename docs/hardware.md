# Target hardware (R-PERF-01)

Recorded 2026-12-27 with `system_profiler SPHardwareDataType SPDisplaysDataType`
(serial numbers and hardware UUIDs left out on purpose, this repository is public).

| Item | Value |
|---|---|
| Model | MacBook Air (MacBookAir10,1, model number MGN63H/A), fanless |
| Chip | Apple M1, 8 CPU cores (4 performance, 4 efficiency) |
| GPU | Apple M1 integrated, 7 cores, Metal 3 |
| Memory | 8 GB unified (shared between CPU and GPU) |
| Display | Built-in Retina LCD, 2560 x 1600, 60 Hz |
| Desktop as seen by Godot | 2880 x 1800 backing at scale 2.0 (a "looks like 1440 x 900" scaled mode) |
| macOS | 14.6.1 (23G93) |
| Free disk | 30 GB of 228 GB (85 % used) |

## What the engine selects

Measured by running a throwaway Forward+ project with the pinned engine:

```
Godot Engine v4.8.stable.official.6b1d9928d
Metal 3.1 - Forward+ - Using Device #0: Apple - Apple M1 (Apple7)
rendering driver: metal      rendering method: forward_plus
```

## Consequences for the plan

These are constraints, not results. Nothing has been benchmarked yet.

- **8 GB unified memory is the tightest limit.** macOS, the editor and the game share it
  with the GPU. Texture budget has to be planned (mostly 1K/2K, 4K only for a few hero
  surfaces), and vegetation must use shared meshes through MultiMesh.
- **7-core M1 GPU, no fan.** R-PERF-02 asks for 30 fps at 1440 x 900 with GI, AO and
  reflections on. That resolution is a quarter of the native panel, which helps, but
  real-time GI on this GPU is unproven. Risk R2/R3 are rated high in `docs/risk-review.md`.
- **30 GB free disk.** The SDD's 3 GB asset ceiling fits. Blender (about 1 GB) fits.
  The `.godot/` import cache will grow with assets and needs watching.

# Risk review (Stage 0)

The SDD's six risks, re-rated with what Stage 0 found, plus three new ones.
Likelihood and impact are judgements, not measurements.

| ID | Risk | Likelihood | Impact | What Stage 0 found | Mitigation and when it is settled |
|---|---|---|---|---|---|
| R0 (new) | **`data/tofte.json` is missing** (the prototype arrived during Stage 0, the reference photo has not) | Certain today | Blocks Stage 1 | The prototype's `data.js` has the layout at 0.5 m precision but no measured ridge heights and no canopy points (decision D-003). | Owner supplies the file. Fallback on the owner's go-ahead: rebuild it from `data.js` plus Kartverket DOM1 minus DTM1, with a count diff against SDD 4.1. |
| R1 | No realistic CC0 cars or animated people | **Confirmed** | High for realism, low for gameplay | No realistic car under CC0 or CC BY. 5 realistic scanned people, not 8, and they are scans of real persons. No enter-car clip. Mixamo is outside the policy. See `asset-survey.md`. | Owner decision before Stage 5: low-poly CC BY cars, procedural Blender cars, or a licence exception. MakeHuman plus CC0 animation for people. |
| R2 | The Mac cannot hold the High preset thermally | High | High | The Mac is a fanless M1 with 7 GPU cores and 8 GB (weaker than the "Apple Silicon" the SDD leaves open). | Measure from Stage 2 with a smoke run, not only at Stage 8. Render at 1440 x 900 with MetalFX or FSR upscaling. R-PERF-04 already allows trading High preset features; the trade is reported. |
| R3 | Dynamic GI too slow or noisy | High | Medium | The 4.8 docs warn about SDFGI on integrated graphics and about cascade shifts when the camera moves fast. | Three-way measurement in Stage 2 (`engine.md`). If only SSIL plus probes holds 30 fps, the owner decides whether that satisfies R-REND-02. |
| R4 | Ground looks synthetic without orthophoto | Medium | Medium | Unchanged. No imagery has been downloaded. | Splat materials, dense clutter. Orthophoto only with written approval of source and terms. |
| R5 | OSM or elevation out of date | Medium | Low | Not assessable without the dataset. | Owner walk-through at Stage 4, `data/overrides.json`. |
| R6 | Scope creep | Medium | Medium | The list of extra sources (see `data-sources.md`) is a first instance: each adds work and several need licence exceptions. | Section 7 stays the definition of done. New sources enter through a decision, one at a time. |
| R7 (new) | 8 GB memory: textures, GI data and the editor together exceed it | High | High | Poly Haven sources are 8K to 16K, tree scans run to 17 million polygons. | Texture budget (1K and 2K, compressed), decimation and impostors in the build step, memory logged in every perf capture. |
| R8 (new) | `VehicleBody3D` cannot deliver the "motion truth" the SDD asks for | Medium | Medium | Its own documentation says it is not designed for realistic vehicle physics and has no gears. Behaviour on the Jolt physics engine is undocumented. | Drivetrain in GDScript on top. Stage 5 opens with a test of both physics engines. Custom ray-cast wheels as a reported fallback. |
| R9 (new) | Pink granite and several tree species have no clean scanned source | Certain | Medium | See the gaps in `asset-survey.md`. | Shader tint as a documented procedural step, or the owner's own photos of the rock. |

## The honest ceiling, restated for this Mac

SDD 2.1 says the ceiling is set by assets. On this machine it is set by assets and by
the GPU together. What can be expected, if the plan works:

- Geometry, layout and heights: true to the data. This is the strong side.
- Materials on buildings, roads and ground: scanned PBR, convincing at street level.
- Light: good sun and sky, contact shadows, ambient occlusion. Real-time bounce light
  is the part most likely to be cut down.
- Trees: fine from the road, visibly game-like close up.
- Cars and people: recognisably game assets. This is where "photographed in daylight"
  will not hold, unless the licence policy changes or the Blender work turns out well.

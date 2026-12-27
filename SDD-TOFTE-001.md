# SDD-TOFTE-001: Tofte open world in Godot

| | |
|---|---|
| Document | SDD-TOFTE-001 |
| Version | 0.1 (draft for owner review) |
| Date | 2026-12-27 |
| Owner | Stian Skogbrott |
| Implementer | Claude Code |
| Method | Spec-driven, test-driven, staged PRs. No automatic merges. |

## 1. Purpose

Build a third-person open-world game set in the real centre of Tofte (Asker municipality, Norway) in Godot 4, running natively on the owner's Apple Silicon MacBook Air. The player walks, drives, takes delivery jobs between the real shops and evades police, in the genre of modern open-world crime games.

The defining requirement is **realism**: a person who knows Tofte must recognise the place from any street, and the image must read as a real place photographed in summer daylight, not as a stylised or low-poly game.

A browser prototype already exists (`reference/browser-prototype/`). It proves the data and the gameplay loop. Its graphics are the thing this project replaces.

## 2. What "realistic" means here

Realism is defined by measurable targets, in priority order. When they conflict, the higher one wins.

1. **Geometric truth.** Every building, road, path, pier and shoreline sits where it does in reality, at real height. Terrain follows the 1 m national elevation model.
2. **Material truth.** Surfaces use physically based materials built from scanned or photographed sources (albedo, normal, roughness, AO, displacement where it pays). No flat colours, no procedural noise standing in for a surface that has a real scanned equivalent.
3. **Light truth.** One physically plausible sun, sky lighting that matches it, indirect light, contact shadows, correct exposure. Nothing is lit by a constant ambient term.
4. **Density truth.** The eye must not find empty lawn. Real places have fences, hedges, kerbs, signs, wires, bins, gutters, parked cars, garden furniture, boats. Detail density near the camera is a requirement, not polish.
5. **Motion truth.** Vehicles have suspension, weight transfer and tyre grip. People walk with real animation, not swinging capsules. Water, foliage and clouds move.

### 2.1 Honest ceiling

This project will not match a AAA title with hundreds of artists. The ceiling is set by assets, not by the engine. The plan in section 5 exists to raise that ceiling as far as free, legally clean assets and procedural generation allow. Where a target cannot be met, Claude Code reports the gap with a screenshot and a reason. It does not quietly ship a placeholder and call the requirement done.

### 2.2 Reference

`reference/tofte-flyfoto.jpg` is an aerial photo of the area looking north-east along Vestre Strandvei. It is the visual acceptance reference: palette, roof materials, vegetation density, shoreline, water. It is for local comparison only. Do not ship it, publish it, or use it as a texture (its licence is unknown).

Observations to match:

- Houses are mostly white painted timber cladding. Roofs are orange-red clay tile or dark grey/black tile. Many roofs are half-hipped.
- Tofte skole is a large red-brick building with a red tile roof.
- The west hill is steep, with sparse pine on exposed grey rock.
- The shoreline alternates beige sand beach and pink-orange granite slabs (svaberg).
- Shallow water is green and clear with dark seaweed patches, turning deep blue within about 40 m.
- Gardens are lush and full of deciduous trees and hedges. There is little bare lawn.
- Cars park along Vestre Strandvei. A grass strip separates road and beach.

## 3. Scope

In scope:

- The village centre, play area 852 m x 692 m (see `meta.play_bounds` in the dataset).
- On-foot and driving gameplay, traffic, pedestrians, police response, delivery missions, HUD with radar and full map.
- macOS on Apple Silicon as the only required platform.

Out of scope:

- Building interiors, weapons, multiplayer, story cutscenes, voice acting.
- Any asset, name, logo, font or UI layout copied from an existing game.
- Depicting real, identifiable private individuals. Pedestrians are generic.

Real shop names appear as plain text labels on the map and as neutral signage. Do not reproduce brand logos or trade dress.

## 4. Ground truth data

### 4.1 Supplied dataset

`data/tofte.json` (235 kB) is the authoritative layout. Schema is in Appendix A. Contents:

| Item | Count | Source |
|---|---|---|
| Buildings with footprints | 417 (185 houses, 189 outbuildings, 14 terraces, 10 retail, 5 civic, 4 religious, 3 industrial, 3 apartments, 3 school, 1 office) | OpenStreetMap |
| Measured ridge height above ground | 379 of 417 | Kartverket DOM1 minus DTM1 |
| Road and path polylines | 199, 13.2 km (3 primary, 15 residential, 2 unclassified, 116 service, 35 footway, 10 cycleway, 17 path, 1 steps) | OpenStreetMap |
| Street names | 14 | OpenStreetMap |
| Coastline chains | 6 | OpenStreetMap |
| Areas (beach, rock, parking, pitch, playground, school grounds, pier, breakwater, industrial) | 21 | OpenStreetMap |
| Bus stops / crossing nodes | 8 / 6 | OpenStreetMap |
| Terrain grid | 46 x 38 at 20 m, -6 m to 132.75 m | Kartverket DTM1 |
| Land cover class per terrain cell | 1748 | Kartverket |
| Measured tree canopy points | 1048 on a 6 m grid | Kartverket DOM1 minus DTM1 |
| Points of interest | 12 | OpenStreetMap |

Coordinate frame: x = east, z = south, y = up, in metres. Origin is the junction of Vestre Strandvei, Østre Strandvei and Skoledalen at 59.5415 N, 10.5570 E. This matches Godot's axes with north = -Z. Conversion to WGS84 is in `meta.crs`.

### 4.2 What the dataset does not know

Be explicit about these. They are generated, and must be labelled as generated in code and in the in-game credits:

- Wall colour, cladding type, roof material and roof shape per building.
- Window and door positions.
- Fences, hedges, garden contents, street furniture.
- Tree species.
- Road widths (the dataset carries an assumed width per class).
- Anything that changed after the survey dates.

38 buildings have no usable measured height (`ridge_height_m` is null). Use a type default and flag them.

### 4.3 Data upgrades Claude Code must fetch (Stage 2)

The 20 m terrain grid is a fallback. Replace it:

- **Terrain at 1 m.** Kartverket elevation API, `GET https://ws.geonorge.no/hoydedata/v1/datakilder/dtm1/punkt?koordsys=4258&geojson=false&punkter=[[lon,lat],...]`, at most 50 points per request. Sea points return depth from `dybdekurver` via the plain `/punkt` endpoint. Licence CC BY 4.0. Cache every response on disk. Be polite: at most 6 concurrent requests, back off on errors. A 1 m grid of the play area is about 590 000 points (11 800 requests); fetch 2 m first (148 000 points) and refine near roads and the shoreline. If a bulk GeoTIFF download from hoydedata.no is practical, prefer it and document the steps.
- **Surface model at 1 m.** Same API with `dom1`. Use DOM minus DTM to place trees and hedges at real positions and to refine roof heights (eave versus ridge).
- **Orthophoto (optional, local only).** Aerial imagery would be the single largest realism gain for ground colour. Norwegian orthophotos are not freely redistributable. Do not download or use any imagery until the owner has confirmed a source and its terms in writing in the PR. If approved, keep it out of git and out of any published build.

Re-fetching OSM is allowed (Overpass API, ODbL). If counts drift from the table above, report the diff instead of silently replacing the dataset.

### 4.4 Attribution

The game's credits screen and the repository README must state:

- Map data © OpenStreetMap contributors, ODbL 1.0.
- Elevation and surface data © Kartverket, CC BY 4.0.
- Every third-party asset with author, source URL and licence, generated from `assets/MANIFEST.csv`.

## 5. Realism strategy

### 5.1 Asset policy

- Licences allowed: CC0 and CC BY. Nothing else without owner approval.
- Candidate sources, to be verified at fetch time: Poly Haven (HDRIs, PBR textures, scanned models), ambientCG (PBR textures). Stylised packs are allowed only as temporary stand-ins and must be tracked as open defects.
- Every downloaded file gets a row in `assets/MANIFEST.csv`: path, source URL, author, licence, SHA-256, date.
- Ask the owner before any single download over 200 MB or a total asset footprint over 3 GB.
- No AI-upscaled copies of copyrighted textures. No assets ripped from other games.

### 5.2 Layers and how each one gets real

| Layer | Approach |
|---|---|
| Terrain | 1 m heightmap, chunked mesh with LOD. Splat-mapped PBR materials (lawn, meadow, forest floor, sand, granite, gravel, asphalt) driven by land cover, slope, height above sea and distance to roads. Tri-planar on cliffs. |
| Roads | Mesh strips fitted to the terrain with proper cross-fall, kerbs on the primary road, asphalt PBR with wear, patches and edge break-up. Yellow dashed centre line and white edge lines on Fv281 (Norwegian convention). Zebra crossings at the mapped nodes. |
| Buildings | Procedural from footprint plus measured ridge height: timber-clad walls with real board geometry in the normal map, window and door modules with depth (recessed glass, frames, sills), corner boards, barge boards, gutters and downpipes, foundations, chimneys, tile roofs with ridge caps. Roof type chosen by footprint shape (gable, half-hip, hip, flat). Glass uses reflections. Brick for the school. |
| Vegetation | Trees at measured canopy points first, then infill in forest cells. Real tree models with leaf cards and wind, LOD to impostors. Hedges along garden boundaries, shrubs, grass tufts and flowers scattered near the camera with MultiMesh. Scots pine on the west hill, birch, rowan, maple and fruit trees in gardens. |
| Shore and sea | Sand and granite materials, scattered rocks and seaweed at the tide line. Water with depth-based colour and transparency, refraction, reflections, foam at the shore, wind-driven normals. Piers and breakwater from the dataset. Moored small boats. |
| Sky and light | Physical sky or HDRI with a matching directional sun, summer midday to early evening at 59.5 N. Dynamic global illumination, volumetric fog for aerial perspective, cloud shadows. Optional time-of-day. |
| Vehicles | A small set of believable cars typical of a Norwegian village (estate cars, small SUVs, vans, one tractor is a plus). Clear-coat paint, glass, lights, licence plates with generic numbers, interior visible through glass. |
| People | Rigged humanoids with walk, run, idle, enter-car and fall animations. At least 8 visibly different pedestrians. |
| Clutter | Street lights (already placed along Fv281 in the prototype logic), bus shelters at the 8 stops, road signs, bins, benches, fences, mailbox racks, boats on trailers, garden furniture. |
| Post | Tone mapping, auto exposure within limits, subtle bloom, SSAO/SSIL, screen-space reflections, temporal anti-aliasing, mild colour grading towards the reference photo. No heavy filters used to hide weak assets. |

### 5.3 The known weak point

Free, realistic, legally clean cars and animated people are scarce. This is the largest risk to the realism goal (risk R1). Stage 0 must end with a short asset survey listing concrete candidates with licences, and a fallback plan (for example modelling cars procedurally in Blender via scripts). The owner decides before Stage 5.

## 6. Technical architecture

### 6.1 Engine and renderer

- Godot 4, latest stable 4.x at project start (4.7.x was current in mid-2026). Pin the exact version in `README.md` and `.godot-version`. Do not use dev or beta builds.
- Forward+ renderer. Record the graphics driver the engine selects on the target Mac.
- GDScript for gameplay. C# is not used. GDExtension only if a profiled hotspot demands it and the owner agrees.
- Verify every renderer feature named in this document against the documentation for the pinned version before relying on it. If a feature is missing or unusable on Apple Silicon, say so and propose the alternative.

### 6.2 Repository layout

```
project.godot
SDD-TOFTE-001.md          this document
CLAUDE.md                 working rules for Claude Code
data/tofte.json           supplied dataset (do not edit by hand)
data/cache/               fetched elevation tiles (git-ignored if large)
tools/                    Python or GDScript importers and fetchers
world/                    generated resources (.res, .scn), reproducible from data/
src/world/                terrain, roads, buildings, vegetation, water, sky
src/vehicles/             car physics, AI drivers
src/characters/           player, pedestrians, animation
src/game/                 missions, wanted level, save, economy
src/ui/                   HUD, radar, map, menus, credits
assets/                   third-party assets + MANIFEST.csv
tests/                    automated tests and golden screenshots
docs/                     stage reports, asset survey, decisions
reference/                browser prototype and aerial photo (not shipped)
```

### 6.3 World build pipeline

Generation is an offline, deterministic build step, not runtime work:

1. `tools/build_world` reads `data/tofte.json` and the elevation cache.
2. It writes terrain chunks, road meshes, building meshes, collision shapes, navigation data, the road graph and scatter lists to `world/`.
3. Same inputs and same seed give byte-identical outputs. The build is runnable headless and is part of CI.
4. The game loads `world/` and streams chunks around the camera.

Port the proven logic from the prototype rather than reinventing it: coastline signed distance (`coastSD`), terrain smoothing under roads, oriented bounding box roof fitting, the road graph, Dijkstra path points and the building colour inheritance for garages. All of it is in `reference/browser-prototype/world.js`.

### 6.4 Runtime systems

- **Player:** `CharacterBody3D`, third-person orbit camera with collision, walk, run, jump, swim, enter and exit vehicles.
- **Vehicles:** `VehicleBody3D` with ray-cast wheels. Tuned per vehicle class. Engine torque curve, gears, brake bias, handbrake, tyre slip, body roll, damage as deformation-free dents (decals) at minimum.
- **Traffic:** follows the drivable road graph, keeps right, obeys spacing, gives way at junctions, stops for pedestrians on crossings, reroutes around blockage.
- **Pedestrians:** navigation on footways, paths and road edges. React to danger. Knocked down, they get up again. No gore.
- **Police:** wanted level 0 to 5, response scales with level, pursuit along the road graph with direct chase at close range, arrest when the player is stopped. Decays out of sight.
- **Missions:** delivery jobs between real POIs (seven are defined in the prototype's `JOBS` table), with timer bonus. Data-driven so more can be added.
- **UI:** money, wanted stars, health, current street name from the road data, rotating radar, full map with street and POI labels, objective text, settings with quality presets, credits.
- **Audio:** engine tied to RPM and load, tyres, collisions, sirens, sea and wind ambience, footsteps by surface. CC0 or CC BY sources only.
- **Save:** money, mission progress, position.

## 7. Requirements

Each requirement has an ID. Tests and stage reports cite these IDs.

### World

- **R-WORLD-01** All 417 footprints are present. Each wall vertex is within 0.5 m of the dataset position.
- **R-WORLD-02** For the 379 measured buildings, the roof ridge is within 0.5 m of `ridge_height_m` above local ground.
- **R-WORLD-03** Terrain height error against DTM1 is at most 0.3 m RMS on land, sampled at 2000 random points (excluding the smoothed road corridors).
- **R-WORLD-04** The shoreline (y = 0 contour) is within 2 m of the OSM coastline along its whole length inside the play area.
- **R-WORLD-05** Every road centreline is within 0.5 m of the dataset. Drivable roads have no terrain poking through and no visible gap at the edges.
- **R-WORLD-06** At least 95% of the 1048 canopy points have a tree within 3 m.
- **R-WORLD-07** The 12 POIs are labelled on the map and findable in the world.
- **R-WORLD-08** Standing anywhere on a road and turning 360 degrees, no view is free of clutter objects within 30 m (fences, hedges, signs, poles, cars, furniture).

### Rendering

- **R-REND-01** All surfaces use PBR materials with at least albedo, normal and roughness from scanned or photographed sources, or a documented procedural equivalent approved in a stage report.
- **R-REND-02** Global illumination, ambient occlusion and reflections are active at the High preset.
- **R-REND-03** Sun shadows are stable when the camera moves (no swimming), with contact shadows under cars and eaves.
- **R-REND-04** Water shows depth colour, reflection of sky and shore, and shoreline foam.
- **R-REND-05** Golden-image comparison: for the 10 fixed camera poses in `tests/poses.json` (one approximates the aerial reference photo, the rest are street level), a reviewer checklist is filled in per stage with screenshots attached. Automated check: no pose regresses by more than the agreed perceptual threshold without a note.
- **R-REND-06** No object pops in within 60 m of the camera at the High preset.

### Vehicles, characters, AI

- **R-VEH-01** Cars use suspension-based physics. A car driven at 50 km/h over the Skoledalen hill crest stays controllable and shows visible suspension travel.
- **R-VEH-02** At least 4 distinct car models plus a police car.
- **R-CHAR-01** Player and pedestrians use skeletal animation with blended walk, run and idle. Feet do not slide by more than 5 cm per step at walk speed.
- **R-AI-01** 20 minutes of unattended simulation produces no permanently stuck traffic car and no pedestrian inside a building.
- **R-AI-02** A police car spawned 200 m away reaches a stationary player by road in under 40 s.

### Game

- **R-GAME-01** All seven delivery jobs can be completed start to finish.
- **R-GAME-02** Wanted level rises on hitting pedestrians or police cars, and decays when unseen.
- **R-GAME-03** Driving into the fjord ends the car, not the session. The player swims out.
- **R-UI-01** HUD text is Norwegian. The street name updates within 1 s of changing street.

### Performance (target: the owner's MacBook Air, Apple Silicon)

- **R-PERF-01** Record the exact chip, RAM and display in `docs/hardware.md` at Stage 0 (`system_profiler SPHardwareDataType SPDisplaysDataType`).
- **R-PERF-02** High preset: at least 30 fps average, 1% low at least 24 fps, at native-scaled 1440 x 900 or higher, during a scripted 3-minute drive through the centre.
- **R-PERF-03** Medium preset: at least 50 fps average on the same route.
- **R-PERF-04** No thermal collapse: after 15 minutes at High, fps stays within 20% of the first-minute average. If the fanless chassis cannot hold it, tune the High preset until it can and report what was traded.
- **R-PERF-05** Cold start to playable in under 20 s.

### Quality and legal

- **R-QA-01** `godot --headless` import and test run exit 0 in CI on every PR.
- **R-QA-02** World build is deterministic (hash of `world/` stable across two runs).
- **R-LEGAL-01** `assets/MANIFEST.csv` covers every third-party file. A test fails if a file under `assets/` has no row.
- **R-LEGAL-02** No brand logos, no content from other games, no real persons.
- **R-LEGAL-03** Credits screen shows the attributions in section 4.4.

## 8. Stages

One PR per stage. Each PR includes a stage report in `docs/` with screenshots from the fixed poses, measured numbers against the requirement IDs, known defects and the next stage's plan. The owner merges. Claude Code never merges its own PR.

| Stage | Content | Exit criteria |
|---|---|---|
| 0 | Docs only. Hardware record, engine version pin, asset survey with licences, risk review, refined plan, test plan, pose list. No game code. | Owner approves the asset plan and answers the open questions in section 10. |
| 1 | Project skeleton, data loader, blockout world from `tofte.json` (grey boxes at real positions and heights), fly camera, automated data tests. | R-WORLD-01, 02, 05 (positions), R-QA-01, R-QA-02. |
| 2 | Terrain at 1 to 2 m, shoreline, sea, sky and sun, base terrain materials. | R-WORLD-03, 04, R-REND-04. |
| 3 | Roads, markings, kerbs, crossings, piers, street lights, bus shelters. | R-WORLD-05 complete. |
| 4 | Building generator with real materials, roofs, windows, doors, trim. Vegetation from canopy points and infill. Clutter pass. | R-WORLD-06, 08, R-REND-01, 02, 03, 06. |
| 5 | Vehicles and player on foot. Camera. Enter and exit. | R-VEH-01, 02, R-CHAR-01 (player). |
| 6 | Traffic, pedestrians, police, wanted level. | R-AI-01, 02, R-GAME-02, R-CHAR-01. |
| 7 | Missions, HUD, radar, map, audio, save, settings, credits. | R-GAME-01, 03, R-UI-01, R-LEGAL-03. |
| 8 | Realism and performance pass against the reference photo and the perf route. Defect burn-down. | R-REND-05, all R-PERF, all open defects triaged. |

Stage 1 must be playable in the editor within the first working session so the owner can see real geometry early.

## 9. Verification

- **Unit and data tests** run headless: dataset invariants (counts in section 4.1), coordinate conversion round-trip, footprint and ridge checks, road graph connectivity (every drivable edge reachable from the origin junction), deterministic build hash, asset manifest coverage.
- **Golden screenshots:** a test scene loads each pose in `tests/poses.json`, waits for streaming and GI to settle, and saves a PNG. Stage reports embed them next to the previous stage's image. Pose 1 approximates the reference photo: camera near x = -420, y = 230, z = 330, looking north-east along Vestre Strandvei.
- **Perf capture:** a scripted drive along Vestre Strandvei, Østre Strandvei, up Skoledalen and back via Ringveien logs frame times to CSV. The report gives average, 1% low and a frame-time plot.
- **Soak:** the 20-minute unattended run for R-AI-01 logs stuck agents.
- Claude Code looks at its own screenshots before claiming a visual requirement is met, and says plainly when something looks wrong.

## 10. Risks and open questions

| ID | Risk | Mitigation |
|---|---|---|
| R1 | No realistic CC0 cars or animated people available | Asset survey in Stage 0, owner decision, procedural Blender fallback |
| R2 | MacBook Air cannot hold High preset thermally | Presets, dynamic resolution, upscaling, baked lighting option |
| R3 | Dynamic GI too slow or too noisy on this GPU | Compare the engine's GI options on a test scene in Stage 2 and choose by measurement |
| R4 | Ground looks synthetic without orthophoto | Strong splat materials plus dense clutter and vegetation. Revisit imagery if the owner secures a licence |
| R5 | OSM or elevation data out of date against reality | Owner walk-through review at Stage 4, corrections file `data/overrides.json` |
| R6 | Scope creep from "realistic" | Requirements in section 7 are the definition of done |

Questions for the owner, to answer in the Stage 0 PR:

1. Exact Mac model, RAM and free disk space? Is installing Blender (free, about 1 GB) acceptable as a build tool?
2. Is a paid asset budget available for cars and characters, or CC0 only?
3. Fixed summer afternoon, or full day and night cycle?
4. Should pedestrians and traffic be denser than real Tofte for gameplay, or true to a quiet village?
5. Is there a licensed source of orthophoto you can provide?
6. Do you want local corrections (house colours you know, fences, your own landmarks) entered in an overrides file?

## 11. Working rules for Claude Code

- Read this document and `CLAUDE.md` first. Stage 0 is docs only.
- Tests before or with the code they verify. A requirement without a test or a screenshot is not done.
- Small commits with plain messages. No "Co-Authored-By" or other AI attribution lines in commits or files.
- Never commit downloaded elevation tiles over 50 MB, orthophotos, the reference photo into a published build, or secrets.
- Ask before: installing software, downloading over 200 MB, adding a dependency, changing a requirement.
- When a library, engine feature or data endpoint behaves differently from this document, trust what you observe, record it in `docs/decisions.md`, and continue.
- Report honestly. If a stage misses a criterion, the report says which, shows it and proposes what to do.

---

## Appendix A. Dataset schema (`data/tofte.json`)

All coordinates are metres in the local frame, `[x, z]` pairs, x east and z south.

- `meta.crs`: origin and conversion to WGS84. `meta.play_bounds`: playable rectangle. `meta.sources`: provenance and licences.
- `street_names`: the 14 names.
- `pois[]`: `name`, `kind`, `x`, `z`.
- `buildings[]`: `id`, `type` (house, outbuilding, terrace, apartments, retail, industrial, civic, religious, school, office), `osm_levels` (usually null), `ridge_height_m` (measured, null if below 2.2 m or missing), `ridge_height_raw_m`, `footprint` (ring without closing point), `rect` (present for 173 rectangular footprints: `cx`, `cz`, `length_m`, `width_m`, unit axis `axis_x`, `axis_z`).
- `roads[]`: `id`, `class` (primary, unclassified, residential, service, footway, cycleway, path, steps), `name`, `ref`, `flags` (`gravel`, `driveway`, `parking_aisle`, `crossing`, `oneway`, `bridge`), `assumed_width_m`, `points`. Vertices shared between polylines have identical coordinates and form the junctions of the road graph.
- `areas[]`: `kind` (beach, bare_rock, parking, sports_pitch, playground, school_grounds, pier, breakwater, industrial_landuse, fitness_station), `closed` (false means a centreline, used for piers), `points`.
- `coastline.chains[]`: polylines. For a segment a to b with d = (dx, dz), land is on the side n = (dz, -dx).
- `bus_stops[]`, `pedestrian_crossing_nodes[]`: points.
- `terrain`: 20 m grid. `x0`, `z0` is the north-west corner, `heights_m[row][col]` with rows going south. `landcover[row]` is a string with one class letter per column: T built-up, A open, S forest, H sea, I industrial, N unknown.
- `canopy_points.points[]`: `x`, `z`, `height_class` (a, b, c), `height_m_approx`.

Known quirks:

- Building near (6.5, -17.5) is the fuel station canopy (a roof on posts), not a walled building. A service lane passes under it.
- The buildings at the eastern edge belong to the industrial site visible at the top of the reference photo. OSM names one of them "Statkraft Hurum saltkraftverk". Only the part inside the bounds is in the dataset, and its current state should be confirmed by the owner.
- Fv281 (Vestre and Østre Strandvei) is the only road class with centre and edge markings.

## Appendix B. Missions carried over from the prototype

| From | To | Cargo | Base pay (kr) |
|---|---|---|---|
| Extra (Posten) | Tofte skole | parcel | 400 |
| Kiwi | Apotekerstranda | barbecue food | 450 |
| Boots apotek | Tofte legesenter | urgent medicine | 350 |
| Coop Byggmix | Saltkraftverket | tools | 500 |
| Hurum folkebibliotek | Doktorgården barnehage | children's books | 300 |
| Uno-X | Kiwi | screen wash | 250 |
| Vinmonopolet | Ringveien | goods for a garden party | 450 |

## Appendix C. Baseline renderer settings to evaluate in Stage 2

Starting point, to be tuned by measurement on the target Mac and verified against the pinned engine version:

- Directional sun with 4 shadow cascades, soft shadows, shadow distance about 250 m.
- Sky: physical sky material or a CC0 HDRI with the sun aligned to the directional light.
- Tone mapping: filmic or AgX. Exposure fixed per time of day, small auto range.
- Global illumination: evaluate the engine's real-time option against baked lightmaps plus probes.
- Volumetric fog at low density for aerial perspective.
- SSAO and SSIL on at High, SSR on water and glass.
- Temporal anti-aliasing, with resolution scaling or the platform upscaler at Medium.
- LOD and visibility ranges on all scattered meshes. Occlusion culling in the built-up centre.

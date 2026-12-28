# Stage 1 report

Date 2026-12-27. Stage 1 plus the parts the owner asked to have early: a runnable,
drivable game on the real layout. It is a blockout. Nothing in it is a final asset.

**Update, same day:** after the owner's feedback a first visual pass was added on top
of the blockout (decision D-016). The screenshots below are from after that pass. The
defect list has been updated to match.

## Run it

```
godot --path .
```

WASD to walk or drive, mouse to look, Shift to run, Space to jump (handbrake in a
car), F to get in or out of a car, R to put the car back on the road, Tab for the
fly camera, Esc to release the mouse.

## What exists

- `data/tofte.json`, rebuilt from the prototype and Kartverket (D-011), and a 2 m
  height grid from DTM1.
- A deterministic world build (`tools/build_world.gd`) into `world/`: terrain, 417
  buildings as prisms at measured ridge height, 199 roads and paths as strips,
  piers and breakwater, the road graph.
- The game: terrain and building collision, a player on foot who can swim, five
  drivable cars with suspension and a scripted gearbox, third-person camera with
  collision, fly camera, POI labels, street name and speed on a Norwegian HUD. A car
  driven into the fjord is lost and the player is put in the water (first cut of
  R-GAME-03).
- Tests and CI.

## Measured against the exit criteria

| Requirement | Result | Evidence |
|---|---|---|
| R-WORLD-01 footprints | **Met.** 417 present, worst wall vertex error 0.000 m | `test_r_world_01_footprints`. Measured against the rebuilt dataset, which is itself quantised to 0.5 m (D-011). |
| R-WORLD-02 ridge height | **Met** for the 393 measured buildings, worst error 0.000 m. 24 use a type default. | `test_r_world_02_ridge`. A flat top at ridge height, not a roof. |
| R-WORLD-05 positions | **Met.** Worst centreline error 0.000 m. | `test_r_world_05_road_centrelines`. The "no terrain poking through, no gap" half is Stage 3 and is **not** met, see defects. |
| R-QA-01 | **Met.** Import, build, tests and smoke run exit 0 locally and in GitHub Actions on this PR. The first two CI runs failed and found real faults: the Godot container has no Python, and a `.gitignore` rule had kept `src/world/` out of the commit. Both fixed. | `.github/workflows/ci.yml` |
| R-QA-02 | **Met.** Two builds give the same SHA-256. | `test_r_qa_02_deterministic_build` |
| R-LEGAL-01 | Met trivially: no assets, empty manifest. | `test_r_legal_01_manifest` |
| Dataset invariants | Met, except the two re-measured counts (393 for 379, 2243 for 1048), reported in D-011. | `test_dataset.gd` |
| Coordinate round trip | Met, under 1 cm. | `tests/test_geo.py` |
| Road graph connectivity | Met inside the play area. 9 roads are cut off by the dataset edge (D-015). | `test_road_graph_connectivity` |

18 tests: 13 in Godot, 5 in Python, all passing. The headless smoke run checks that
the player and a car rest on the terrain and that the car drives 44 m in 4 s.

Not measured: performance. A windowed run held 60 fps (the display's refresh rate)
at the start position, which only says the blockout is light.

## Screenshots

The 10 poses in `tests/poses.json`, captured on the target Mac at 1440 x 900.
All poses now have fixed coordinates.

| | |
|---|---|
| ![1](stage-1/pose_01_aerial_reference.png) 1 aerial | ![2](stage-1/pose_02_origin_junction.png) 2 origin junction |
| ![3](stage-1/pose_03_vestre_strandvei_beach.png) 3 Vestre Strandvei | ![4](stage-1/pose_04_ostre_strandvei_shops.png) 4 Østre Strandvei |
| ![5](stage-1/pose_05_skoledalen_crest.png) 5 Skoledalen | ![6](stage-1/pose_06_tofte_skole.png) 6 Tofte skole |
| ![7](stage-1/pose_07_ringveien_gardens.png) 7 Ringveien | ![8](stage-1/pose_08_apotekerstranda_shore.png) 8 Apotekerstranda |
| ![9](stage-1/pose_09_pier.png) 9 pier | ![10](stage-1/pose_10_west_hill_path.png) 10 west hill |

What they show, plainly: from the air it now reads as Tofte, with tile roofs, forest
on the west hill and green shallows. At street level the ground, roads and walls have
real scanned materials, but trees, cars and the player are plainly generated, and the
gardens are empty. It does not meet the realism goal yet.

![play](stage-1/play_car_and_player.png)

Pose 1 has not been compared with the reference photo. The photo is still not on the
Mac.

## Known defects

| # | Defect | Fix in |
|---|---|---|
| 1 | Roads now lie in levelled terrain, but junctions are overlapping strips, there are no kerbs, and markings run straight through junctions. | Stage 3 |
| 2 | The terrain is 2 m, not 1 m, and is not checked against DTM1 or the OSM coastline. | Stage 2 |
| 3 | Buildings have generated gable roofs, colours, windows and doors, but no trim, eaves, gutters or chimneys, and glass reflects nothing. | Stage 4 |
| 4 | The sea has depth colour, refraction and foam, but no reflection of the shore. | Stage 2 |
| 5 | The player is a box figure with swinging limbs and the car an extruded profile. Car handling is a first guess. No engine sound. | Stage 5 |
| 6 | Trees stand at the measured canopy points but are generated lumpy crowns, clearly game-like. No hedges, fences or street furniture. | Stage 4 |
| 7 | No traffic, pedestrians, police, missions, map or save. | Stages 6 and 7 |
| 8 | Pose 8 is resolved on a coarse search and may not stand exactly at the waterline. | Stage 2 |

## Next

Stage 2 as in the SDD: 1 m terrain with a check against DTM1 (R-WORLD-03), shoreline
against the OSM coast (R-WORLD-04), sea shader, sky and sun, base ground materials,
and the three-way GI measurement on this Mac. The Stage 0 questions (asset policy,
Blender, cars) still need answers before Stage 4 and 5.

## Second visual pass (2026-12-27)

After the owner said the graphics still did not resemble the real place. See
decisions D-018 to D-020. Screenshots in `docs/stage-1/` are from this pass.

- Done: roof overhang, fascia, corner boards, chimneys, better windows and doors,
  shop fronts, parapets; bare rock along the shore with a pink tint; hedges and
  fences along roads; photographed sky; sun moved to the south-west; trees baked
  from scanned models.
- Tests: 13 of 13 in Godot, 5 of 5 in Python, smoke run passed. 60 fps at the start
  position (one position only).
- Still wrong, by our own screenshots: it still looks like a game, not like Tofte.
  The ground has no aerial imagery (not permitted, D-018). Houses are generated from
  footprint and ridge height, so no individual house looks like its real self.
  Pines are scaled-up saplings. Hedges are plain boxes with a moss texture, and
  short pieces stand alone. Cars and the player are still simple generated shapes.
  No kerbs, pavements, signs or street lights.

## Third pass: real data for roofs, colours and roadside (2026-12-27)

See D-022 and D-023. Roof shapes for 314 buildings are fitted to Kartverket's
surface model; wall colours for 76 buildings along Fv281 are read from Statens
vegvesen's road photos; street lights, signs, kerbs, pavements, walls and more are
placed from NVDB. Tests: 14 of 14 in Godot, 5 of 5 in Python, smoke run passed;
59 to 60 fps at the start position (one position only). Norge i bilder aerial
photos are still not used (rights holder's permission missing).

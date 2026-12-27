# Test plan

How each requirement in SDD section 7 is verified, and at which stage the check first
exists. "Auto" runs headless in CI. "Mac" needs a real window on the target Mac,
because headless Godot has no renderer. "Review" is a human checklist with screenshots.

## Tooling

- **Test runner:** a small GDScript runner in `tests/run_tests.gd`, started with
  `godot --headless --path . -s tests/run_tests.gd`. It discovers `tests/test_*.gd`,
  runs every `test_*` method, prints one line per test and exits non-zero on failure.
  No third-party test framework is proposed, so no dependency needs approval. If the
  suite outgrows this, GUT or gdUnit4 (both MIT) are the candidates, see
  `docs/engine.md`.
- **Python tools** (`tools/`): standard library only, tested with `python3 -m unittest`.
- **CI:** GitHub Actions on every PR: import, world build twice (hash compare), test
  run (R-QA-01, R-QA-02). Added in Stage 1 with the first code.
- **Mac-only captures** (golden screenshots, perf, soak) are run locally by Claude Code
  with `tools/capture.sh` and their outputs are committed under `docs/stage-N/`.

## Requirement to test map

| ID | Method | Kind | First stage |
|---|---|---|---|
| R-WORLD-01 | Count footprints in the built world (417). For every wall base vertex, distance to the dataset vertex is at most 0.5 m. | Auto | 1 |
| R-WORLD-02 | For the 379 measured buildings, max roof y minus ground y at the footprint centroid is within 0.5 m of `ridge_height_m`. The 38 unmeasured ones are listed in the report with the default used. | Auto | 1 |
| R-WORLD-03 | 2000 seeded random land points outside road corridors: built terrain height against the cached DTM1 sample, RMS at most 0.3 m. | Auto | 2 |
| R-WORLD-04 | Extract the y = 0 contour from the built terrain. Sample every 1 m along each OSM coastline chain inside the bounds and take the distance to the contour: max at most 2 m. | Auto | 2 |
| R-WORLD-05 | Road mesh centreline against dataset polyline, at most 0.5 m (Stage 1). Stage 3 adds: terrain height below the road surface at every road vertex, and edge vertices within 2 cm of the terrain (no gap). | Auto + Review | 1, 3 |
| R-WORLD-06 | For each of the 1048 canopy points, nearest tree in the scatter list within 3 m, at least 95 %. | Auto | 4 |
| R-WORLD-07 | 12 POI labels exist in the map data and each has a world marker node. | Auto + Review | 7 |
| R-WORLD-08 | Every 10 m along every road: split the horizon in 8 sectors of 45 degrees, each sector must contain a clutter object within 30 m. Report the failing points on a map. | Auto | 4 |
| R-REND-01 | Walk all materials in `world/` and `assets/`: each has albedo, normal and roughness textures whose files are in the manifest, or is on an approved procedural list in the stage report. | Auto | 4 |
| R-REND-02 | Assert the High preset's environment has GI, SSAO and reflections enabled. Screenshot pair with and without. | Auto + Mac | 4 |
| R-REND-03 | Capture 60 frames while the camera translates 10 m. Frame-to-frame difference inside static shadow regions stays under a threshold. Reviewer looks at the clip. | Mac + Review | 4 |
| R-REND-04 | Poses 8 and 9, checklist: depth colour, sky and shore reflection, foam. | Mac + Review | 2 |
| R-REND-05 | Capture the 10 poses. Compare with the previous stage's goldens using SSIM computed in a GDScript image tool. Threshold agreed with the owner once Stage 4 goldens exist. A regression needs a note in the report. | Mac + Review | every stage from 1 |
| R-REND-06 | Fly-through at walking speed. Log every instance whose visibility range begins closer than 60 m. Static check of visibility-range settings plus a recorded clip. | Auto + Review | 4 |
| R-VEH-01 | Scripted drive over the Skoledalen crest at 50 km/h. Log wheel suspension length and heading error. Pass if suspension travel exceeds 3 cm, the car lands upright and heading error stays under 15 degrees. | Mac (physics is deterministic enough to also run headless) | 5 |
| R-VEH-02 | Count distinct vehicle scenes: at least 4 plus police. | Auto | 5 |
| R-CHAR-01 | Play the walk cycle at walk speed on flat ground. Track the planted foot bone in world space: drift at most 5 cm per step. | Auto | 5, 6 |
| R-AI-01 | 20 minute soak at fixed timestep, sped up headless. Log any traffic car that moves less than 2 m in 60 s without a legal reason, and any pedestrian inside a building footprint. | Auto (nightly, too slow for every PR) | 6 |
| R-AI-02 | Spawn police at 200 m road distance from a stationary player. Time to within 8 m, under 40 s. Repeated from 5 start points. | Auto | 6 |
| R-GAME-01 | Scripted playthrough of the seven jobs by an autopilot using the road graph. | Auto | 7 |
| R-GAME-02 | Unit tests on the wanted-level state machine plus one integration run. | Auto | 6 |
| R-GAME-03 | Drive into the fjord: car is disabled, player state becomes swimming, session continues. | Auto | 7 |
| R-UI-01 | All HUD strings come from a Norwegian string table (test fails on a missing key). Teleport across a street boundary: label changes within 1 s. | Auto | 7 |
| R-PERF-01 | `docs/hardware.md`. | Done | 0 |
| R-PERF-02, 03 | Scripted 3 minute drive, frame times to CSV. Report average, 1 % low, plot. | Mac | 8 (smoke runs from 2) |
| R-PERF-04 | 15 minute run at High, compare the last minute with the first. | Mac | 8 |
| R-PERF-05 | Time from process start to first interactive frame, cold (after reboot or purge). | Mac | 8 (tracked from 1) |
| R-QA-01 | CI job. | Auto | 1 |
| R-QA-02 | Build `world/` twice into clean directories, compare SHA-256 over sorted file list. | Auto | 1 |
| R-LEGAL-01 | Every file under `assets/` has a manifest row with matching SHA-256, and every row's licence is CC0 or CC BY. | Auto | 1 (empty manifest passes) |
| R-LEGAL-02 | Manifest review plus reviewer checklist per stage. No automated logo detection is claimed. | Review | every stage |
| R-LEGAL-03 | Credits scene text contains the two data attributions and one line per manifest row. | Auto | 7 |

## Dataset invariants (Stage 1, first tests written)

From SDD 4.1, checked against `data/tofte.json`:

- 417 buildings, with the per-type counts in the table; 379 with `ridge_height_m`.
- 199 road polylines with the per-class counts; total length 13.2 km within 0.1 km.
- 14 street names, 6 coastline chains, 21 areas, 8 bus stops, 6 crossing nodes, 12 POIs.
- Terrain grid 46 x 38, min -6 m, max 132.75 m; 1748 land cover cells; 1048 canopy points.
- Local to WGS84 and back: round-trip error under 1 cm; origin maps to 59.5415 N, 10.5570 E.
- Road graph: every drivable edge is reachable from the origin junction.

## Golden poses

`tests/poses.json` holds the 10 poses. Poses 1 and 2 have fixed coordinates. Poses 3 to
10 are defined by an anchor (street name, POI name or area kind plus a rule) because
their coordinates have to come from the road and area geometry in the dataset, which
is not in the repository yet (decision D-003).
Stage 1 resolves the anchors once, writes the numbers into `poses.json` and from then on
the coordinates are fixed.

Pose 1's yaw, pitch and field of view are a first guess and get adjusted against the
reference photo locally in Stage 1. The photo itself never enters git.

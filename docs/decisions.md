# Decisions and observations

Where reality differed from SDD-TOFTE-001, or a choice had to be made. Newest last.

## D-001 Engine pinned to Godot 4.8-stable (2026-12-27)

The SDD says "latest stable 4.x at project start (4.7.x was current in mid-2026)".
On 2026-12-27 Homebrew's `godot` cask installs `4.8.stable.official.6b1d9928d`. That
is the pinned version (`.godot-version`, README). Installed at the owner's request with
`brew install --cask godot`. Feature verification against the 4.8 documentation is in
`docs/engine.md`.

## D-002 Graphics driver is Metal (2026-12-27)

Forward+ on the target Mac selects the native Metal driver (`Metal 3.1 - Forward+ -
Apple M1 (Apple7)`), not Vulkan through MoltenVK. Recorded in `docs/hardware.md`.

## D-003 The dataset file is missing; the prototype arrived during Stage 0 (2026-12-27)

At the start of Stage 0 the GitHub repository had no commits and the local folder was
empty. During Stage 0 the owner pushed the browser prototype to `main`
(`reference/browser-prototype/`: `index.html`, `game.js`, `world.js`, `data.js`) and a
README. The Stage 0 branch is rebased on that commit.

Still missing:

- `data/tofte.json`, the 235 kB dataset of SDD 4.1 and Appendix A.
- `reference/tofte-flyfoto.jpg` (local only, never committed).

What the prototype's `data.js` does contain, read from `parse()` in `world.js`:
417 building footprints, the roads with class, name index and flags, areas, coastline
chains, bus stop and crossing nodes, the 46 x 38 terrain grid and the land cover
classes. `world.js` also carries the 14 street names, the 12 POIs and the play bounds
(x -396 to 456, z -396 to 296, which is 852 x 692 m).

What it does not contain:

- The 379 measured ridge heights. The prototype README lists building heights as
  generated. R-WORLD-02 cannot be tested without them.
- The 1048 canopy points (R-WORLD-06).
- `meta.crs` and the provenance block.
- Full coordinate precision. `data.js` quantises polygon vertices to 0.5 m and
  rectangles to 0.25 m with whole-degree angles. R-WORLD-01 measures against the
  dataset at 0.5 m tolerance, so the quantised copy is not a safe reference.

Consequences:

- Stage 0 is not affected.
- **Stage 1 needs `data/tofte.json`.** Preferred: the owner adds the original file.
- Fallback, on the owner's go-ahead: `tools/` rebuilds `data/tofte.json` from
  `data.js` for the layout, and re-measures ridge heights and canopy points from
  Kartverket DOM1 minus DTM1 (CC BY 4.0, the Stage 2 fetcher brought forward). The
  result is checked against the counts in SDD 4.1 and the differences are reported.
  Positions would carry the 0.5 m quantisation unless OSM is fetched again.

## D-004 SDD enters through the Stage 0 PR (2026-12-27)

`main` now has the owner's prototype commit as its base. The SDD and `.gitignore`
are part of the Stage 0 PR. The prototype README is kept and extended, not replaced.

## D-005 Kartverket elevation API behaves as the SDD says (2026-12-27)

Probed with two points:

- `/datakilder/dtm1/punkt` with `punkter=[[10.5570,59.5415],[10.5560,59.5400]]`
  returns `z = 9.76` for the origin junction and `z = null` for the sea point.
- `/punkt?nord=59.5400&ost=10.5560` returns `z = -3.9`, `datakilde = "dybdekurver"`,
  `terreng = "Havflate"` for the sea point.

So land comes from `dtm1`, and null points are re-queried on the plain endpoint for
depth. Depth from `dybdekurver` is interpolated from contour lines and is coarse; the
seabed near the shore will need smoothing towards the coastline (Stage 2).

## D-006 Target Mac is an M1 with 8 GB (2026-12-27)

Answers part of open question 1. See `docs/hardware.md`. This raises R2 and R3 and
shapes the texture and GI plan, see `docs/risk-review.md`.

## D-007 No third-party test framework for now (2026-12-27)

Tests use a small in-repo GDScript runner (`docs/test-plan.md`). Adding GUT or gdUnit4
is a dependency and would need the owner's approval; it is not needed yet.

## D-008 Pull request footer (2026-12-27)

SDD section 11 forbids AI attribution lines in commits and files. Commits in this
repository carry none. The rule does not mention pull request descriptions; say so in
the PR if you want those kept clean as well.

## D-009 Bulk elevation through WCS replaces point-by-point fetching (2026-12-27)

SDD 4.3 plans about 11 800 requests of 50 points to the elevation API for a 1 m grid,
and says to prefer a bulk GeoTIFF if practical. It is. Kartverket's WCS service
returned a 1 km2 DTM at 1 m for Tofte (bbox 248400,6608200,249400,6609200 in
EPSG:25833) as a single 1000 x 1000 float32 GeoTIFF of 3.1 MB. DOM is served the same
way. Stage 2 uses WCS for both and keeps the point API for spot checks and for sea
depth. The tiles are in UTM zone 33 and are resampled to the local frame with the
conversion in `meta.crs`. Reading GeoTIFF with the Python standard library alone
means a small uncompressed-TIFF reader in `tools/`; whether the service can return
uncompressed output is checked in Stage 2.

## D-010 Extra sources proposed by the owner (2026-12-27)

A list of further sources was checked, see `docs/data-sources.md`. None is adopted
yet. Several are outside SDD 5.1 and adopting them changes a requirement, which is
the owner's decision.

## D-011 Dataset rebuilt on the owner's instruction (2026-12-27)

The owner asked for `data/tofte.json` to be rebuilt from `data.js` and Kartverket
(fallback in D-003). `tools/rebuild_dataset.py` does it, deterministically.

Checked before trusting it:

- **Alignment.** The local frame is a tangent plane at the origin
  (`tools/geo.py`). The prototype's 20 m terrain grid was compared with the new 1 m
  DTM at its 1195 land nodes while shifting the DTM by up to 6 m in each direction.
  The error is smallest at zero shift, 0.15 m RMS (the grid is stored in 0.25 m
  steps), and already 0.29 to 0.39 m at a 1 m shift. So the frame matches the
  original to well under a metre.
- **Counts against SDD 4.1.** Identical for everything decoded from `data.js`: 417
  buildings with the same split by type, 173 rectangles, 199 roads with the same
  split by class, 13.18 km, 14 names, 6 coastline chains, 21 areas, 8 bus stops,
  6 crossings, 12 POIs, 46 x 38 terrain from -6 m to 132.75 m, 1748 land cover cells.

Differences from the original, which the SDD says to report:

| Item | SDD 4.1 | Rebuilt | Why |
|---|---|---|---|
| Measured ridge heights | 379 | 393 | Re-measured. Ridge is the 95th percentile of DOM1 minus DTM1 over 1 m samples inside the footprint, null below 2.2 m. The original method is not known. 24 buildings use a type default instead of 38. |
| Canopy points | 1048 | 2243 | Re-measured. Highest DOM1 minus DTM1 sample in each 6 m cell of the play area, kept if at least 4 m, not sea, and not within 1.5 m of a building's bounding box. The original thresholds are not known, and it probably left out the forest: 1209 of the new points are in forest cells. |
| Coordinates | full precision | 0.5 m steps (0.25 m and whole degrees for rectangles) | `data.js` is quantised. R-WORLD-01 is therefore measured against the rebuilt dataset, not against OSM. A fresh Overpass fetch would remove this. |
| Area kinds | named | inferred | `data.js` stores one letter per kind. The mapping to names comes from the prototype's map colours and the counts, see `tools/prototype_data.py`. `bare_rock`, `playground` and `industrial_landuse` are the uncertain ones. |
| POI kinds, road `ref` | given | generated | `kind` is assigned by hand per POI; `ref` is "Fv281" on the three primary roads. |

R-WORLD-06 names 1048 canopy points. With the rebuilt set the same 95 % rule applies
to 2243 points. If the original file turns up, drop it in and rerun the tests.

## D-012 A 2 m height grid and playable placeholders brought forward (2026-12-27)

The owner asked for a runnable game as fast as possible. Stage 1 therefore contains
more than the SDD's blockout and fly camera:

- **Terrain from DTM1 at 2 m** (`data/height_2m.bin`, 451 x 371, 669 kB, CC BY 4.0),
  fetched in bulk over WCS (D-009). This is Stage 2 material, brought forward because
  buildings and roads sit wrong on the 20 m grid. Sea cells take their depth from the
  20 m grid. R-WORLD-03 and 04 are not claimed yet.
- **A player on foot and five drivable cars**, as capsule and boxes. This is Stage 5
  material in placeholder form. R-VEH and R-CHAR are not claimed.
- **Third-person camera, Norwegian HUD with street name and speed.**

The raw 1 m tiles (16 MB) stay in `data/cache/`, which is not committed.

## D-013 Physics engine and vehicle orientation, observed (2026-12-27)

`VehicleBody3D` works on Jolt in 4.8: in the headless smoke test the car rests on
its suspension and reaches 66 km/h in 4 s. Positive `engine_force` drives towards
local +Z, so the car model faces +Z. `HeightMapShape3D` for the terrain, scaled to
2 m cells, collides correctly on Jolt (player and car rest on the visible surface).
This settles the open point in `docs/engine.md` for the blockout; Stage 5 still
compares tyre behaviour properly.

## D-014 The world is built at first start if `world/` is missing (2026-12-27)

`world/` (about 14 MB) is not committed. `tools/build_world.gd` builds it headless in
about 0.3 s, and the game builds it on first start if it is absent. Layers are stored
as Godot binary variants, one file each, and the SHA-256 over them is stable between
runs (R-QA-02).

## D-015 Nine drivable roads are cut off by the dataset edge (2026-12-27)

`r008` (the north end of Klokkeveien), `r129`, `r130`, `r133`, `r134` in the north and
`r027`, `r028`, `r030`, `r031` at the industrial site in the east connect to the rest
of the network only outside the dataset. They cannot be reached by road inside the
play area. The connectivity test accepts a disconnected group only if it leaves the
play area, and lists it. Traffic and missions must not route to them.

## D-016 First visual pass, on the owner's feedback (2026-12-27)

The owner called the blockout's quality terrible, which it was. A visual pass was
done at once instead of waiting for Stages 2 to 4. What it uses:

- **Ten CC0 material sets from ambientCG at 1K** (39 MB, `tools/fetch_assets.py`,
  all in `assets/MANIFEST.csv`): painted timber, two roof tiles, brick, asphalt,
  gravel, lawn, forest floor, sand, rock. The files are committed, so a clone runs
  without a fetch step. Open question F from Stage 0 (keep assets out of git) still
  stands for the larger sets to come.
- **Terrain** levelled under every road and blended into the natural ground beside
  it, with a splat shader over four scanned materials.
- **Buildings** with generated gable roofs along the footprint's long axis (the ridge
  is still exactly the measured height), generated colours, windows and doors.
- **Roads** with asphalt and gravel materials, Fv281 markings and zebra stripes.
- **Trees** at the measured canopy points, as generated meshes.
- **Sea** with depth colour, refraction, moving normals and shore foam.

What is generated and therefore not real, in the sense of SDD 4.2: every roof shape,
wall colour, window, door, marking position, tree species and tree shape.

What is still far from the realism goal, stated plainly:

- Trees are lumpy generated crowns. They read as a game, not as trees.
- The car is an extruded profile and the player is a box figure.
- Glass does not reflect its surroundings (no reflection probes yet), walls have no
  trim, eaves or gutters, roofs have no overhang, gardens are bare lawn: no hedges,
  fences or street furniture (R-WORLD-08 not started).
- The svaberg is grey, not pink. No scanned source exists (asset survey).
- Real-time GI is off. Lighting is sun, sky light, SSAO and SSIL.
- Tree trunks and pier piles have no collision.

## D-017 First performance measurements, and what they cost (2026-12-27)

Measured with `godot --path . --print-fps` at the start position, 1440 x 900, on the
target Mac. One camera position only, so these are indications, not R-PERF results.

| Configuration | fps |
|---|---|
| Blockout, vertex colours only | 60 (display limit) |
| Visual pass as first written: MSAA 2x, SSAO, SSIL, glow, 4 shadow splits to 250 m, trees with 12 x 8 crowns, textures without mipmaps | 18 to 19 |
| Same without tree shadows | 26 |
| Same without trees | 34 |
| Without trees and water | 37 |
| Then MSAA off | 44 |
| Then SSAO and glow off | 60 |
| **Chosen:** FXAA, SSAO at lowest quality and half size, no glow, no SSIL, shadows to 160 m, lighter trees in 120 m cells, textures imported with mipmaps and GPU compression | **59** |

What this says about the plan:

- MSAA, SSIL and glow are each expensive on the M1. FXAA replaces MSAA for now.
  Temporal upscaling is still to be tried in Stage 2.
- Uncompressed textures without mipmaps cost about 20 fps and caused moiré on brick.
  `project.godot` now sets mipmaps and VRAM compression as the import default.
- Real-time GI has not been switched on. With SSIL alone already too expensive,
  R3 (dynamic GI too slow) looks likely, and R-REND-02 will probably need the baked
  or probe-based route.
- Retina rendering is off (`allow_hidpi=false`); the game renders at the logical
  1440 x 900 that R-PERF-02 names.

## D-018 Owner decisions on Blender, assets and aerial imagery (2026-12-27)

The owner said the graphics still do not resemble the real place, and answered three
open questions from the Stage 0 report in the session:

- **Blender: approved.** Installed with `brew install --cask blender`. Used headless
  for asset processing only (`tools/bake_tree_impostors.py`).
- **Assets: a private local layer is allowed** in addition to CC0 and CC BY. Private
  assets (for example Megascans from Fab, bought car models) stay on the owner's Mac
  and out of the public repository; the repository must still build and run with
  CC0 and CC BY assets alone. Nothing from a private layer is in use yet. This
  changes SDD R-LEGAL in practice and should be written into the SDD by the owner.
- **Aerial imagery: check the terms first.** Checked, and the answer is no for now:
  - Every Norge i bilder WMS and WMTS record in Geonorge is marked "Norge digitalt
    begrenset", not open data, licence "Norge digitalt-lisens". Not NLOD, not CC BY.
  - Kartverket's terms of use (kartverket.no/api-og-data/vilkar-for-bruk) say all
    aerial photos on norgeskart.no and norgeibilder.no are licensed products, and
    that Geovekst data in the map services may not be copied or otherwise used
    without special permission from the rights holders (post@kartverket.no).
  - The services refuse requests without a token.
  - Tofte is covered at 0.10 m (Asker - Bærum 2026, photographed 2026-04-21), so
    the imagery exists; only the permission is missing.
  - No imagery was downloaded. Using it as a ground texture needs written
    permission from Kartverket/Geovekst, which only the owner can ask for.
- The 200 MB single-download limit still applies. The mature Poly Haven pine and fir
  (627 MB and 275 MB) were not fetched for that reason.

## D-019 Second visual pass: houses, ground, gardens, sky (2026-12-27)

The owner picked houses, ground and trees/gardens as what looked most wrong.

- **Houses.** Roofs overhang the walls (0.5 m, outbuildings 0.3 m) with soffit and
  white fascia and bargeboards; the ridge is still at the measured height and the
  walls stop 0.16 m under the roof covering. Timber houses have corner boards,
  windows with frame, glazing bars and sill, a door with steps and a small canopy,
  and a chimney. Flat-roofed buildings have a parapet with metal capping. Shops
  have a glazed front with a plain sign board (no brands). Rendered walls, steel
  cladding and concrete foundations use three more ambientCG sets. All of this is
  GENERATED (SDD 4.2): the dataset knows footprint and ridge height, nothing else.
- **Ground.** Sand only inside the mapped beach areas and on the seabed; the rest
  of the shore below about 2.4 m is bare rock, tinted towards the pink-red of the
  local granite. Where the shore really is rock and where it is lawn or quay is
  not in the dataset, so this is a GENERATED rule. Grass is less saturated.
- **Gardens.** A new world layer, `gardens`: hedges and board fences along the road
  in front of houses, with gaps at junctions and at the way in. The dataset has no
  property boundaries; which house has a hedge, a fence or nothing is invented.
  The hedge material is a moss scan standing in for a hedge scan.
- **Sky.** A CC0 sky photograph from Poly Haven replaces the procedural gradient.
  It is turned so that its sun matches the directional light.
- **Sun direction was wrong.** The light's yaw put the sun in the north-west, which
  cannot happen at 59.5 N in the afternoon. It is now built from an azimuth
  (225 degrees, south-west) and the elevation of the sun in the sky photograph
  (47.9 degrees).

## D-020 Trees are baked impostors of scanned Poly Haven trees (2026-12-27)

- `tools/fetch_trees.py` fetches four CC0 glTF trees into `data/cache/trees/`
  (257 MB together, each under 200 MB, not in git). `tools/bake_tree_impostors.py`
  renders each in headless Blender (three side views and a top view, albedo with
  alpha and a normal map) into `assets/trees/` (17 MB, in git, in the manifest).
- In the game a tree is a cross of three cards with that texture
  (`src/shaders/tree_impostor.gdshader`), scaled to the measured canopy height.
- What is wrong with them, seen in our own screenshots:
  - The "pine" is a 1.3 m sapling scaled up to 10 to 20 m. It is bushy to the
    ground and has no bare red trunk, so it is not a mature Scots pine. The mature
    scans are 627 MB and 275 MB and need the owner's go-ahead (200 MB rule).
  - The broadleaf scans are South African trees, not birch or maple.
  - Up close the cards are visibly flat and the leaves pixelate. Trees cast
    shadows but do not receive them.
- Performance: 60 fps (display limit) at the start position with houses, gardens,
  sky and trees of this pass. A lower figure (36) measured during the work was
  taken while a second copy of the game was running and is not valid. Still one
  camera position only, not an R-PERF result.

## D-021 Fuel station modelled after the owner's reference photo (2026-12-27)

The owner linked a press photo of the station as "roughly what it looks like". It
was viewed locally as reference only; it is not in the repository and nothing from
it is used as a texture. From it: a flat grey roof slab with a yellow band on round
steel columns, a white lit underside, yellow pumps on concrete islands, an asphalt
forecourt and a yellow price pylon by the road (`_fuel_station` in the world
builder). Footprint and roof height are from the dataset; column, pump and pylon
positions and all sizes are GENERATED. The brand name, logo and the red stripe are
left out (SDD: no brand logos or trade dress). The yellow colour alone is kept;
the owner should say if that is still too close.

The photo also shows two neighbours that the generated houses do not match: a
yellow rendered two-storey building with a black hipped roof, and a cream building
with a black mansard roof and arched gables. Per-building colour and roof type
need `data/overrides.json`, which does not exist yet.

## D-022 Owner permits aerial photos and "everything you can"; what was used (2026-12-27)

The owner wrote that the graphics are still far too poor and gave permission to use
aerial photos and everything available to get better detail on houses and correct
detail along the roads. Read as: NLOD sources are now inside the licence policy,
and imagery may be used locally. What this did and did not unlock:

- **Norge i bilder aerial photos: still not used.** The owner's permission covers the
  SDD's own rule, but the photos belong to Geovekst, and Kartverket's terms require
  the rights holders' permission; the services also refuse requests without a
  token (D-018). That permission is not the owner's to give and was not worked
  around. The owner can ask post@kartverket.no.
- **Roof shapes from Kartverket's surface model (NLOD).** `tools/roof_fit.py` fits
  flat, gable (ridge along the long or short side), hipped and mono-pitch roofs to
  the 1 m surface heights inside each footprint and stores shape, ridge direction
  and pitch in `data/tofte.json` (`roof`). Result: 218 gable, 36 hipped, 32
  mono-pitch, 28 flat, 103 without a trustworthy fit (complex roofs, trees over
  the roof). Those 103 keep the generated gable. The world builder builds what was
  measured, including hipped ends.
- **Wall colours from Statens vegvesen's Vegbilder (NLOD).** 360 degree photos from
  2024 cover Fv281 through Tofte every 5 m, with position and heading.
  `tools/facade_colours.py` finds, for each building with an unobstructed wall
  facing the road, that wall in the nearest panorama and reads its dominant
  colour into `data/overrides.json`. 76 buildings got a colour. Checked by eye on
  six crops: the right walls were hit. Limits: only Fv281 is covered, so most
  houses on side streets keep generated colours; walls in shade photograph
  blue-grey, so colours with little saturation are classed as white, light grey or
  dark rather than taken literally (19 "light grey" may really be white). Photos
  stay in `data/cache/vegbilder/` (654 MB, not in git); only the colours are
  committed.
- **Roadside objects from NVDB (NLOD):** see D-023.
- The Vegbilder host in older notes (`ogc.vegbilder.atlas.vegvesen.no`) fails
  certificate validation; the working host is `ogckart-sn1.atlas.vegvesen.no`.

## D-023 Real roadside objects from NVDB (2026-12-27)

`tools/fetch_nvdb.py` reads Statens vegvesen's NVDB API Les V4 (NLOD, no key) into
`data/nvdb.json` (116 kB, committed). `src/world/street_builder.gd` builds a new
world layer, `street`, from it. Coverage here is good, municipal streets included.

| Type | Real, from NVDB | Generated |
|---|---|---|
| Street lights | 118 of 119 built | 10 on streets with none |
| Sign plates | 100 | 0 |
| Kerbs | 53 lines, about 2.4 km | 0 |
| Pavements | 13 | 0 |
| Retaining walls | 14 | 0 |
| Fences | 6 | 0 |
| Traffic dividers | 10 | 0 |
| Speed humps | 10 (drawn, no collision) | 0 |
| Guard rails | 1 | 0 |
| Bus shelters | 1 | 0 |
| Crossings | 8 in NVDB; only those the dataset lacks are drawn | 0 |

Positions and lines are real. GENERATED: pole heights, lamp and shelter shapes,
simplified sign faces (street-name and direction signs show a bar, not text).
Fv281's carriageway width is now the NVDB median (about 6.2 m) instead of the
prototype's 7 m. Stored but unused: 83 speed-limit stretches.

Wrong in our own screenshots: on Østre Strandvei a real pavement still lies partly
inside the drawn carriageway (the centreline from the dataset and NVDB's pavement
do not agree); retaining walls are plain grey boxes that do not hold the slope;
fences are flat panels.

## D-024 Owner lifts the logo rule for photographed shop fronts, and the download limit for two trees (2026-12-27)

- The owner asked for everything to be made as photorealistic as possible and,
  when told that road photos of shops contain signs and logos, wrote "få med
  butikker og logoer også". Shop fronts are therefore photo-textured from
  Vegbilder with their real signs. This overrides the SDD line "Do not reproduce
  brand logos or trade dress" for what the road photos show; the owner should
  amend the SDD. Trademarks remain their owners'; the repository is public, and
  that exposure is the owner's decision. Recognisable people are still left out.
- The same message ("se på alle muligheter") was read as approval to fetch the
  two mature Poly Haven tree scans over 200 MB (pine 627 MB, fir 275 MB) that had
  been asked about twice. They are CC0 and stay in the git-ignored cache.

## D-025 Brand sign on the fuel station, from the road photos (2026-12-27)

The owner asked for the logo on the fuel station too, and then for the sign to be
taken from the road photos so that it is exactly alike. `tools/rectify_sign.py`
(run with Blender's Python) rectifies the price pylon's face from Vegbilder
FV00281 S3D1 m07240 (and m07210 for the shaded face) into
`assets/signs/fuel_pylon.png` (NLOD, in the manifest). The south-west, sunlit face
is used on both sides of the pylon, with the prices of 31 July 2024, and its logo
part on a sign box on each long side of the canopy. The source is about 140 pixels
wide, so the sign is soft at close range. The pylon's position (10, -12) and
facing are triangulated from two photos, good to a metre or two; the canopy also
has the orange-red stripe. This is the owner's exception to the SDD's logo rule,
as in D-024.

## D-026 Numeric limits checked with the owner's MGAV (2026-12-27)

The owner asked for MGAV (darklordVirtual/REMORA-vault, private) to be used to make
sure all mathematical limits are correct. What MGAV's server can and cannot do
here: it validates a rule written as a family (finite integer domains and
predicates), by checking that two independent evaluators agree on every case and
that always-true and always-false controls fail. It does not run the game; its
claim level for this is SYNTHETIC_DEVELOPMENT_ONLY.

Five limits were written as families and validated (all VALID_CANDIDATE, no
evaluator disagreement): the play area, the height grid's index range, the pitch
at which a fitted roof counts as pitched (7.0 degrees), the lowest ridge that
counts as measured (2.2 m), and the depth at which a car is lost (below -1.2 m).
They are in `data/bounds_families.json` with MGAV's spec hashes. Nothing was
written to MGAV's ledger (`propose_family` was not called).

`tests/test_bounds.gd` and `tests/test_bounds.py` then run the game's own
functions on every case of every family (102 cases, each value at, just inside
and just outside its limit). All agree.

Found while doing this: **the play area was not enforced at all.** The player and
the car could leave it. `main.gd` now holds the player and the driven car inside
(`inside_play` in `tofte_data.gd`).

Not covered: limits that are not simple comparisons (the coordinate
transformation, the terrain interpolation, the roof fit itself). The coordinate
frame was checked earlier against Kartverket's terrain (D-011, RMS 0.15 m).

## D-027 Photorealism round: what the six tracks delivered and what is still wrong (2026-12-28)

After the owner asked for everything to be made as photorealistic as possible and
then listed faults (objects painted on facades, every building to be reviewed,
asphalt, pavements, signs, lighting, landscape, figure, cars).

- **Facades.** Walls along Fv281 carry rectified Vegbilder photos. Removing
  foreground objects automatically (median over several photos and years) did
  not work: recorded photo positions differ by up to 1.3 m, which gave blur and
  doubled windows. All 103 candidate walls were therefore reviewed by eye;
  46 walls on 27 buildings are kept, each with its verdict in
  `docs/facade-review.md`. Kiwi, Sparebanken and the kiosk were dropped because
  of cars, people and parasols in front.
- **Every building** is listed in `docs/building-audit.md` (size against the laser
  model, height, roof, colour, photographed walls). 378 buildings cannot be seen
  from Fv281 and have no open image source.
- **Lighting and ground.** AgX tonemap, sun and sky rebalanced, weathered asphalt
  and worn markings (shaders), 3D grass around the camera, wet sand, calmer sea.
  SSIL and SDFGI were measured and rejected (about 3.6 ms each): shade has no
  bounced light.
- **Street.** 70 of 100 sign plates have the official drawing (Wikimedia Commons,
  public domain), 22 their real text; lowered kerbs, manholes, bins, real mast
  types, retaining walls that hold the slope.
- **Vegetation.** Mature pine and fir (Poly Haven, CC0) as hemi-octahedral
  impostors with real meshes within 24 m; 29 010 bushes where the surface model
  shows low vegetation. Broadleaf trees are still two South African scans.
- **Player.** MakeHuman figure (CC0 assets, MPFB add-on GPL-3 installed in
  Blender) with Quaternius animations (CC0).
- **Cars.** One realistic CC BY model (Khronos CarConcept); four generated
  everyday cars. No realistic everyday car is available under CC0 or CC BY
  without a login; candidates for the owner to download are in
  `docs/asset-survey.md`.
- **Process.** Background jobs opened too many game windows at once;
  `tools/one_godot.sh` now lets one through at a time.

Tests on the combined state: 17 of 17 in Godot, 7 of 7 in Python, smoke run
passed; 60 fps at the start position on a quiet machine (one position only).

Wrong in our own screenshots of the combined state:
- The cream corner building's photographed wall is taller than the real wall, so
  the photo's roof and sky show on it, and a fascia board crosses it.
- Grey anonymising blobs show in shop windows; a painted eave line shows on the
  gable of a photographed house.
- Black bands run along some kerbs.
- A pavement end stands up as a white wedge on Østre Strandvei.
- The sports car is out of place; the generated cars are plain.

## D-028 Second photorealism round, toward a large open-world game's look (2026-12-28)

The owner asked for it to come as near to GTA 6 as possible. That standard is out
of reach here (hand-built assets by a very large team, far stronger hardware; this
world is generated from open map data and road photos and must run on a fanless
M1 with 8 GB), and the owner was told so. What was done to close the distance:

- **Buildings.** The corner building in the centre (b099) has a mansard roof with
  dormers and its photos are clipped at the measured eave. All generated walls
  have 3D detail on a non-colliding `trim` surface: window and door casings with
  recessed panes, sills, glazing bars, gutters, downpipes, ridge capping, porches,
  balconies, garage doors, lamps, heat pumps; shops get plinth, framed glazing and
  awning. A building shader adds splash zone, streaks under eaves and moss.
  Building triangles 95 397 to 208 179; collision mesh 90 323 to 52 463.
- **Rendering.** Quality levels (F3: low, medium, high, ultra, saved in
  `user://graphics.cfg`) and time of day (F4: afternoon, golden hour, overcast with
  wet roads). Reflection probes, ground-bounce light, cloud shadows, a filmic
  grade. Far terrain to 4 km from Kartverket's DTM
  (`tools/fetch_far_terrain.py`). Roads, pavements and speed humps collide as
  drawn. The black bands along kerbs were the road mesh's own shadow.
- **Life** (`src/ai/`): 8 traffic cars on the two-lane roads obeying NVDB speed
  limits and give-way signs, 95 parked cars, 8 pedestrians on pavements and
  paths, 12 gulls. Tests in `tests/test_ai.gd`.

Measured on a quiet machine at the start position, 1440 x 900: low 60 fps
(display limit), medium 45 to 53, high 27. Medium is therefore under the 60 the
SDD asks for (R-PERF) at one position, and a route has still not been measured.
Tests: 22 of 22 in Godot, 7 of 7 in Python, smoke run passed.

Wrong in our own screenshots: a white corner board or downpipe still crosses the
photographed front of b099; moss on roofs is blotchy and too green; all
pedestrians are the same man; generated cars are plain; photographed walls are
flat (the owner's next request, D-029, is about exactly that).

## D-029 Photographed fronts converted to 3D elements, first six walls (2026-12-28)

The owner asked for entrance doors and shop fronts to be built as in the photos,
with the building separated from what stands in front, and windows, doors, steps,
signs, parasols, chairs and extensions converted properly.

Method: each wall is annotated by eye on a metre-grid image of its rectified
photo into `data/facade_elements.json` (windows, doors, signs, canopies, loose
objects, areas to paint out). The builder cuts real openings with reveals; panes
and door leaves sit back and keep the photo's pixels; signs stand off the wall
with their photo crop; loose objects are painted out of the wall and placed as
props. Positions are read to about 0.15 m. Every depth (recess, stand-off) is
GENERATED: one photo gives no depth.

Done so far: 6 walls on 5 buildings (the pharmacy and the red shop row, b189;
Vinmonopolet, b194; the shop front of the Sparebanken block, b196, which was
brought back; the corner building's long front, b099; the hairdresser, b411):
44 windows, 10 doors, 7 signs, 1 canopy, 10 props. The other 41 photographed
walls are still flat photos, and 11 cluttered walls (Kiwi, the kiosk and others)
stay out of the game until they are annotated.

Wrong in our own captures: props are crude boxes; Vinmonopolet's wall is taller
than in the photo; masked people remain in some panes; the red row's porch roof
shows twice (photo on the wall behind the new canopy); the photo resolution is
low at arm's length.

Update, same day: all 51 photographed walls now in the game (28 buildings) are
annotated; four had nothing to convert. 190 windows, 26 doors, 11 signs, 5
canopies, 3 glazed porch roofs, 4 balconies, 3 steps, 2 awnings, 2 extensions and
35 props (chairs, urns, bins, A-boards, tables, parasols, a flagpole, a bike
rack), now proper small models (`src/world/prop_meshes.gd`). Four cluttered walls
came back; seven stay out (Kiwi's front and side, the kiosk, the bank block's
café side: blurred, masked or hidden in every photo; three were not annotated).
The per-building differences from the photos are in `docs/facade-review.md`; the
worst are the café b379 (invented ground floor behind the parasols, stray window
casings), a strip of photographed sky under some eaves, and the roof of b238
(fitted mono-pitch, tiled in the photo). Medium quality measured 50 fps at the
start position on a quiet machine. Tests 22 of 22, smoke run passed.

## D-030 Facades built in 3D instead of carrying the photo: first attempt, not yet alike (2026-12-28)

The owner asked that the photo no longer be laid on the facade, and that a facade
identical to the photo be built in 3D. All 54 annotated walls on 30 buildings now
build from geometry and scanned materials tinted to a colour estimated from the
photo (`tools/facade_describe.py`): bands with a material class, openings with
frame, glazing bars, pane, casing and sill. The photo remains only on sign faces
and one mural (a sign is an image), and as a reference layer on F6.

Our own photo-against-game pairs (`tests/out/cap_build6/pairs_*.jpg`, all 30
looked at) show this first attempt is **less like the real buildings than the
photo-textured version was**:
- colours are too grey or dark almost everywhere (automatic median of wall
  pixels, weak colours classed as white or grey);
- pane layouts are generated from opening size, not read from the photo;
- gables, dormers, side roofs and wings on the fronts are not described, so many
  fronts are flat walls with openings under the wrong roof;
- for about ten buildings the check view looks at the wrong wall, so those are
  not verified at all;
- panes reflect orange.
It is committed because the owner asked for the method, with the faults stated;
work continues building by building.

## D-031 Described facades: verification fixed, colours and roofs by eye (2026-12-28)

Follow-up to D-030. See "Photo against game, wall by wall" in
`docs/facade-review.md` for what was wrong and the per-building verdicts. In
short: the pair check was looking at the wrong walls and is replaced by
`tests/capture_walls.gd` (orthographic, framed as the photo); 19 described walls
had silently been built as plain walls and openings above the eave were dropped
(fixed, with a test); colours, pane layouts, doors, roof shape and covering are
now written by eye in `tools/facade_byeye.py`; front gables are built. By our own
pairs 6 buildings are close to their photo, 20 recognisable with listed
differences, 4 poor. Not reached: "identical". The largest remaining differences
are full-height cross wings (built as small roof gables), dormers, per-window pane
detail, and walls in shade reading much darker than their sunny photo.

## D-032 Buildings as several volumes, each with its own roof (2026-12-28)

Until now every building was one volume with one eave height and one roof, which
cannot show a lower side wing, an annexe or a lean-to. `tools/roof_parts.py`
(called from `tools/rebuild_dataset.py`, result in `data/tofte.json` as `parts`)
cuts each footprint along its own edge directions into rectangles, largest first,
joins rectangles under 8 m2 to a neighbour, and cuts a single rectangle in two
where Kartverket's 1 m surface model shows a step of 1.5 m or more within one
metre along its length. Each part gets its own roof fit and its own height
relative to the building's highest part. Footprints that fall into more than six
parts stay one volume.

- Dataset: 178 of 417 buildings are offered 460 parts. The game builds 138 of
  them as 356 volumes; 40 stay one volume (mansard, a flat roof seen in a road
  photo, parts that do not tile the footprint within 2 %, or the eight described
  buildings in `SINGLE_VOLUME`, where one volume looked better next to the photo).
- Builder: each volume has walls to its own eave and its own roof; a roof does
  not reach in over another volume; where a volume stands higher than its
  neighbour's roof its wall shows above that roof. Roofs do not form valleys: a
  wing's roof stops at the main volume's wall. A flat low wing takes the main
  roof's covering.
- Buildings with a fitted roof on every volume: 316 (314 had a single fit
  before). The gain is small by that count; the visible gain is that wings and
  annexes now stand lower than the main house instead of under one big roof.
- R-WORLD-01 and R-WORLD-02 still pass (the highest volume stands at the measured
  ridge). New test `test_building_volumes`.
- Not solved: a cross wing on a plain rectangular footprint (b202, b213, b241,
  b411) is invisible to both the footprint and the step test, so those keep the
  gable drawn on the roof. Steps found by the surface model can be false where a
  tree overhangs a roof; they were looked at only on twelve houses and the
  described buildings.
- Pane layout is now read window by window on four walls (b015/0, b198/3, b202/3,
  b213/3; 14 windows). The other windows of the 30 described buildings still
  have one judgement per wall.

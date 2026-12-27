# Asset survey (Stage 0, SDD 5.3)

Surveyed 2026-12-27. Policy: CC0 and CC BY only (SDD 5.1). Nothing was downloaded.
That means rigs, Godot import, separable wheels and the contents of each archive are
unchecked, and every candidate is checked again at fetch time before it gets a row in
`assets/MANIFEST.csv`.

How each licence was confirmed:

- **A**: licence wording read on the source page.
- **B**: licence read from the site's API (all Sketchfab entries; its pages did not
  render to the fetcher). Sketchfab's "CC Attribution" is CC BY, version not shown.
- Appearance was judged from preview thumbnails for about 20 assets only. "Not viewed"
  means the name and tags suggest a fit, nothing more.

## Verdict per category

| Category | Verdict | Effect on the realism goal |
|---|---|---|
| Cars | **No realistic CC0 or CC BY car found.** Generic low-poly CC BY models exist. | Largest gap. Owner decision needed (R1). |
| People | **5 realistic scanned people (CC BY), not 8. No enter-car animation anywhere.** | Second largest gap. Owner decision needed (R1). |
| Trees | Realistic pine and maple with LODs (CC BY). Birch, Scots pine and fruit trees only as low-poly. No rowan. | Acceptable at distance, weak close up. |
| PBR textures | Realistic CC0 for everything except natural pink granite. | Good. One gap. |
| HDRI skies | Realistic CC0, none Nordic. | Good. |
| Props | Partial. No Norwegian signs, post boxes or modern bus shelter. | Build procedurally. |
| Audio | CC0 on Freesound, per sound. | Good. |

## 1. Cars

The best legally clean set is two packs of generic low-poly cars by one author. At
third-person distance they will read as an older game, not as a photograph. That is a
miss against SDD 5.2 ("clear-coat paint, interior visible through glass") and it is
stated here, not hidden.

| Candidate | Author | Licence | Size | Notes |
|---|---|---|---|---|
| [Generic passenger car pack](https://sketchfab.com/3d-models/generic-passenger-car-pack-20f9af9b8a404d5cb022ac6fe87f21f5) | Comrade1280 | CC BY (B) | 10 cars, 6k to 8k triangles each, 27 MB, 2K textures | Sedan, estate, hatchback, compact, minivan, pickup, SUV, off-roader. Author states they are designed to resemble no real car. Covers R-VEH-02's four models. |
| [Generic civil service vehicles pack](https://sketchfab.com/3d-models/generic-civil-service-vehicles-pack-8ff2a13f30914932a70c7950cfa58465) | Comrade1280 | CC BY (B) | 10 vehicles, 6k to 13k triangles, 56 MB | Police sedan, postal van, bus, taxi. US police livery, must be repainted to a neutral one. |
| [Sigil '07](https://sketchfab.com/3d-models/sigil-07-low-poly-model-22abe5284d4c4b55920b8462eb24a8c1), [Kiri '94](https://sketchfab.com/3d-models/kiri-94-low-poly-model-b92072c8cd9d4ee6b3c0be45de48223c), [Tozzo '98](https://sketchfab.com/3d-models/tozzo-98-low-poly-model-d43bb748da364af2b3f0a9348365f0fb), [Shvan '92](https://sketchfab.com/3d-models/shvan-92-low-poly-model-09d718c9cf72401b8534d265a06a803f) | Daniel Zhabotinsky | CC BY (B), checked per model | 15k to 23k faces, 11 to 13 MB each | Fictional brands, a step more detailed. Mostly American or Japanese shapes. |
| [Old tractor, Ferguson TE20](https://sketchfab.com/3d-models/old-tractor-ferguson-te20-604cb70b362846ba8a3e835bff65ae7b) | Fredrik Johansen | CC BY (B) | 206k faces, 119 MB, 4K | Realistic and right for Norway, but a real brand and model (see below) and heavy. |
| [Kenney Car Kit](https://kenney.nl/assets/car-kit), [Quaternius Cars](https://quaternius.com/packs/cars.html) | Kenney, Quaternius | CC0 (A) | small | Stylised. Stand-ins only, tracked as defects if used. |

Rejected:

- Sketchfab uploads labelled CC BY whose own descriptions say they come from mods of an
  existing game. The uploader cannot grant that licence, and SDD 5.1 forbids them.
- Real-brand models (a late-1970s Mercedes-style van, a John Deere-tagged tractor, CC0
  3D-print models of a Renault 5, Golf and Peugeot 205). The mesh licence does not cover
  the manufacturer's trademark or design. The Ferguson tractor has the same problem.

**Fallback (SDD 5.3):** model 4 or 5 generic cars procedurally with Blender Python
scripts: lofted body from side, top and front profile curves, separate wheels, doors and
glass, a simple interior, clear-coat material. This gives licence-clean cars of unknown
quality. A realistic estimate is that they land between the low-poly packs and a real
scan, at the cost of most of a stage. Blender is not installed and needs approval.

## 2. People

| Candidate | Author | Licence | Size | Notes |
|---|---|---|---|---|
| [Eric](https://sketchfab.com/3d-models/eric-rigged-001-rigged-3d-business-man-a46bc9f67aaa415bb4f3241eef900e7f), [Carla](https://sketchfab.com/3d-models/carla-rigged-001-rigged-3d-business-women-acf520f450d14dd799f98a6fede3edf5), [Claudia](https://sketchfab.com/3d-models/claudia-rigged-002-3d-rigged-business-women-c659bd0accab47c6bbe390cf822a2b92) (rigged) | Renderpeople | CC BY (B) | about 20k faces, 37 to 65 MB, 8K textures | Realistic scans, business clothes, rigged without animation. Textures must be reduced for 8 GB. |
| [Nathan](https://sketchfab.com/3d-models/nathan-animated-003-walking-3d-man-143a2b1ea5eb4385ae90a73657aca3bc), [Sophia](https://sketchfab.com/3d-models/sophia-animated-003-animated-3d-woman-dc448c3be0e74f96a55fb475a13433cf) (one baked animation each) | Renderpeople | CC BY (B) | 16k to 21k faces, 13 to 20 MB | Casual clothes. No control rig, retargeting unproven. |
| [MakeHuman](https://static.makehumancommunity.org/about/license.html) / MPFB2 | MakeHuman Community | Core assets and exports CC0 (A) | generated | The only route to 8 or more distinct CC0 pedestrians. It is work, not a download. Community clothes and hair can be CC BY and are checked one by one. MPFB2 runs inside Blender. |
| [Universal Animation Library](https://quaternius.com/packs/universalanimationlibrary.html) 1 and 2 | Quaternius | CC0 (A) | 120+ and 130+ clips in the full kits | Locomotion in 8 directions, jog, sprint, swim, death. Only part of each kit is free and the free clip list is unconfirmed. No driving or enter-car clip. |
| [Mesh2Motion](https://mesh2motion.org/) | mesh2motion.org | Animations CC0, code MIT (A) | 170+ clips | Browser auto-rigger, could rig MakeHuman exports. Clip names not listed. |
| [Universal Base Characters](https://quaternius.com/packs/universalbasecharacters.html), Kenney animated characters | Quaternius, Kenney | CC0 (A) | small | Stylised. Stand-ins only. |

Two cautions on the Renderpeople scans. They are scans of real people (models who posed
for the vendor), which sits uneasily with "pedestrians are generic" in SDD section 3.
And Renderpeople's own site terms were not read and may be stricter than the label on
Sketchfab. Both are checked before any of them is used.

**Mixamo does not fit the policy.** Adobe's FAQ grants royalty-free use in games. It is
not CC0 or CC BY and is silent on redistribution; a community FAQ copy says raw files
may not be distributed. This repository is public, so committing Mixamo files would be
exactly that.

**Enter-car animation** was not found under any allowed licence. Options: author one
clip in Blender on the shared skeleton, or replace it with a short door-open plus fade.
R-CHAR-01 does not require it; SDD 5.2 lists it.

**Proposed route:** MakeHuman bodies with varied build, age, clothes and hair for the 8
pedestrians and the player, on one shared skeleton, animated with the Quaternius and
Mesh2Motion CC0 clips retargeted in Godot. Risk: MakeHuman characters look like clean
3D figures, not scanned people, and retargeting quality (foot sliding, R-CHAR-01) is
unproven until tried.

## 3. Trees and vegetation

| Candidate | Author | Licence | Size | Notes |
|---|---|---|---|---|
| [Pine trees pack with LODs](https://sketchfab.com/3d-models/pine-trees-pack-lowpoly-game-ready-lods-e1e9c07b8e2e445c943fec660beefba2) | LOLIPOP | CC BY (B) | 15 trees, 10k to 12k triangles at LOD0, billboards, 46 MB | Best fit for the hardware. |
| [Maple trees pack with LODs](https://sketchfab.com/3d-models/maple-trees-pack-lowpoly-game-ready-lods-b5d2833c258f4054a01ee2b4ef85adf0) | LOLIPOP | CC BY (B) | 12 trees, 60 MB | Garden deciduous trees. |
| [Gravel Rally tree pack](https://sketchfab.com/3d-models/gravel-rally-tree-pack-27-trees-3-seasons-65da19fc1a4449a988f8dbaf2513ae59) | deni_spa | CC BY (B) | 27 trees, 2k to 24k triangles, 40 MB | Has Scots pine, birch, fruit tree, hazel, juniper in summer form. Low-poly with alpha cards. |
| Poly Haven `pine_tree_01`, `fir_tree_01` | Tuytel, Cilliers | CC0 (A) | 17 million and 8 million polygons | Unusable as they are on this Mac. Possible source for baked impostors. |
| Poly Haven `fern_02`, `nettle_plant`, `dandelion_01`, `moss_01`, `grass_medium_01/02`, `shrub_01` to `04` | various | CC0 (A) | 6k to 1.7M polygons | Ground cover. The heavy ones are reduced to cards in the build step. |
| Poly Haven `coast_rocks_01` to `05`, `boulder_01`, `rock_moss_set_01/02` | various | CC0 (A) | 23k to 2.9M polygons | Shore rocks after decimation. |
| [Hedge](https://sketchfab.com/3d-models/hedge-green-fence-617f53a453ff4eb3be95d0e5bbe6a882) | Kirill Chechin | CC BY (B) | 153k faces | Heavy photoscan. Hedges are better generated as a box mesh with leaf cards. |

Gaps: no rowan, no realistic birch or fruit tree, no birch bark texture. Two CC0 uploads
of Scots pine and birch exist but are AI-generated with unknown provenance; they are not
proposed.

## 4. PBR textures

All CC0. Poly Haven IDs resolve at `https://polyhaven.com/a/<id>`, ambientCG at
`https://ambientcg.com/a/<ID>`. Plan for 1K and 2K downloads (roughly 5 to 40 MB per
material); a full set of about 25 materials stays well under 1 GB.

| Surface | First choice | Alternatives | Fit |
|---|---|---|---|
| White painted timber, horizontal | ambientCG `Planks010` | `WoodSiding009` tinted | Viewed: white boards with light wear. Good. |
| Painted timber, vertical | Poly Haven `white_planks_clean` tinted | | Viewed: beige-grey, needs tint. |
| Clay tile, orange-red | ambientCG `RoofingTiles011A`, `012A`, `014A` | Poly Haven `clay_roof_tiles_03` | Viewed: clean pantile, closest to Norwegian roofs. |
| Tile, dark | ambientCG `RoofingTiles013A` | Poly Haven `roof_tiles_14`, `grey_roof_tiles_02` | Viewed: clean black. Good. |
| Red brick (school) | Poly Haven `red_brick_03` | `red_bricks_04`, ambientCG `Bricks020` | Not viewed. |
| Asphalt with wear and patches | ambientCG `Road001` to `005`, `Asphalt026B` | Poly Haven `worn_asphalt`, `road_damaged_clean` | Not viewed. |
| Gravel | Poly Haven `gravel_road` | ambientCG `Gravel022`, `Gravel040` | Not viewed. |
| Lawn | ambientCG `Grass004` | Poly Haven `leafy_grass`, `sparse_grass` | |
| Meadow | Poly Haven `grass_path_2` | ambientCG `Ground037` | Weakest match. Relies on grass meshes on top. |
| Forest floor | Poly Haven `forest_ground_04` | `forest_leaves_04`, ambientCG `Ground024` | |
| Beach sand | Poly Haven `damp_beach_sand`, `coast_sand_04` | ambientCG `Ground055S` | |
| Grey sea-worn rock | ambientCG `Rock020` | Poly Haven `rock_face_03`, `gray_rocks` | Viewed: smooth grey, plausible. |
| **Pink-orange granite (svaberg)** | **none found** | | **Gap.** ambientCG's granites are polished countertops. |
| Pine bark | Poly Haven `pine_bark` | | No birch bark found. |

The svaberg gap matters: the reference photo's shoreline is defined by it. Options are
tinting `Rock020` towards pink in the shader (a documented procedural step under
R-REND-01), or the owner photographing the real rock at Tofte, which would give a
texture nobody else has and that he owns outright.

## 5. HDRI skies (Poly Haven, CC0)

Sky-only HDRIs have no baked horizon, so they do not put a foreign landscape behind the
fjord: `kloofendal_48d_partly_cloudy_puresky` (midday, partly cloudy, first choice),
`kloofendal_43d_clear_puresky`, `autumn_field_puresky` (afternoon),
`syferfontein_18d_clear_puresky`. Download at 4K or 8K, not the 16K source.

None is Nordic. A sun at 59.5 N in summer peaks near 54 degrees elevation; the HDRI's
sun height has to be checked against that. `PhysicalSkyMaterial` with a computed sun
position is the alternative and is compared in Stage 2.

## 6. Props

Poly Haven, CC0: `street_lamp_01`, `street_lamp_02` (urban style, may not suit),
`modular_electricity_poles`, `metal_trash_can`, `painted_wooden_bench`,
`outdoor_table_chair_set_01`, `plastic_monobloc_chair_01`, `modular_wooden_pier`,
`ocean_buoy`, `lifebuoy`, `planter_box_01` to `03`, `utility_box_01/02`.

CC BY (B): [Victorian Row Boat](https://sketchfab.com/3d-models/victorian-row-boat-3e9093b6f0ce474da4d8cfea7e01f420) (Ashley Aslett),
[FishingBoat](https://sketchfab.com/3d-models/fishingboat-cc4200e4018843f28ddca72adc61e887) (Godot2000),
[Park Bench](https://sketchfab.com/3d-models/park-bench-2ee2bc87756d4bf0932d83ab860ddb8f) (RBG_illustrations),
[Trash can](https://sketchfab.com/3d-models/trash-can-3836ff67877248c2a820e6a969984aac) (bazz4r).

Generated by the build step, because nothing suitable exists and the shapes are simple:
Norwegian road signs (standard geometric shapes and colours, drawn as vector textures,
no third-party artwork), bus shelters, picket and board fences, mailbox racks, kerbs,
street light poles of the plain Norwegian roadside type, hedges, small plastic boats.

## 7. Audio

Freesound licences are per sound and each is checked at download. One page was read in
full: ["car idle"](https://freesound.org/people/seth-m/sounds/269771/) by seth-m, CC0,
seamless loop. The CC0 search filter returned candidates for every need: engine loops
(48), tyre skid (29), collisions (125), sirens (244), sea (683, including
["Waves at Baltic Sea shore"](https://freesound.org/people/pulswelle/sounds/339517/)),
gulls (415), footsteps on asphalt (53). Kenney's Impact Sounds (CC0) covers placeholder
impacts.

Sirens found are foreign patterns, not the Norwegian one. A synthesised two-tone siren
is simple and avoids the question.

**Sonniss GDC bundles do not fit the policy:** a custom EULA that forbids supplying the
sounds to others, which a public repository does.

## Footprint estimate

| Group | Estimate |
|---|---|
| Textures, about 25 materials at 1K to 2K | 0.5 to 0.8 GB |
| HDRIs, 2 at 4K to 8K | 0.1 to 0.3 GB |
| Trees and vegetation | 0.2 GB |
| Cars and props | 0.2 GB |
| People and animation | 0.2 to 0.4 GB |
| Audio | under 0.1 GB |
| **Total** | **about 1.3 to 2 GB**, under the 3 GB ceiling. No single download is over 200 MB. |

Git is a poor place for 2 GB of binaries. Proposal for the Stage 1 PR: keep assets out
of git, and have `tools/fetch_assets` download them from the manifest's URLs and verify
each SHA-256. The manifest stays in git and R-LEGAL-01 still holds. This also means the
public repository redistributes nothing.

## Could not be verified

- CMU motion capture terms (site timed out). Rokoko not checked.
- Which Quaternius clips are in the free download; what is in Kenney's Car Kit.
- Freesound searches for wind, gravel footsteps and car doors (rate limited).
- Renderpeople's own licence terms. MPFB2's licence page (404).
- Everything that needs the file in hand: rigs, import into Godot 4.8, wheel separation.

## Decision needed from the owner before Stage 5 (R1)

1. **Cars:** (a) generic low-poly CC BY packs, accepted as a known realism miss;
   (b) procedural Blender cars; (c) a paid or otherwise licensed source, which changes
   SDD 5.1. Recommendation: start with (a) so Stage 5 and 6 gameplay is not blocked,
   and attempt (b) for the player's car in Stage 8 if the result looks worth it.
2. **People:** MakeHuman plus CC0 animation libraries as proposed above, or a licensed
   source outside the current policy.
3. **Blender:** both fallbacks and MPFB2 need it (about 1 GB, free, GPL; a build tool
   only, nothing of it ships).

## Cars, second survey (2026-12-27)

Asked for by the owner ("realistiske biler"). Checked for realistic cars under CC0 or
CC BY that can be fetched without an account:

| Source | Found | Usable without login |
|---|---|---|
| Poly Haven (API, category vehicles) | nothing; `covered_car` is a car under a tarpaulin | - |
| Khronos glTF-Sample-Assets `CarConcept` | realistic concept sports car, CC BY 4.0 (Khronos logos excluded from the licence), made from the public-domain "Free Concept Car 004" by Unity Fan | yes, used |
| Sketchfab search API, CC0, cars | 1:24 scale models of real makes by Nozich (Renault 12, Renault 5, VW Golf Mk1, Peugeot 205, Tofaş Şahin) | no: download answers 401 without a token |
| Sketchfab search API, CC BY, cars | "Generic passenger car pack" and "Generic civil service vehicles pack" by Comrade1280 (unbranded modern cars); fictional makes by Daniel Zhabotins (estates, vans, pickups, about 20k triangles each) | no: needs a Sketchfab login |
| OpenGameArt, itch.io, Quaternius, Kenney | CC0 cars exist but are low-poly or stylised, not realistic | not used |
| three.js example `ferrari.glb` | a real make (Ferrari 458), CC BY | not used: a branded supercar |

Result: one realistic model could be used (the concept car). No realistic everyday
car (estate, hatchback, SUV, van) is available under these licences without an
account. Four generic everyday cars are therefore GENERATED in Blender
(`tools/build_generic_cars.py`); they have the right proportions and proper
wheels but are plain, without door lines, interiors or detailed lamps.

Best candidates for the owner to download (Sketchfab login, free), into
`assets_private/vehicles/` (git-ignored; `car.gd` prefers that folder):

- Generic passenger car pack, Comrade1280, CC BY 4.0:
  https://sketchfab.com/3d-models/20f9af9b8a404d5cb022ac6fe87f21f5
- Generic civil service vehicles pack, Comrade1280, CC BY 4.0:
  https://sketchfab.com/3d-models/8ff2a13f30914932a70c7950cfa58465
- Fairheaven SW '84 (estate), Daniel Zhabotins, CC BY 4.0:
  https://sketchfab.com/3d-models/aa0becb6e854422596cac6b21bf79787
- Shvan '92 (van), Daniel Zhabotins, CC BY 4.0:
  https://sketchfab.com/3d-models/09d718c9cf72401b8534d265a06a803f

Licences above are as the Sketchfab API reported them; check each page before use.
A downloaded model needs the same preparation as `tools/prepare_car_concept.py`
does (a `body` mesh, `wheel_fl|fr|rl|rr` nodes centred on the wheels, front toward
+Z, ground at y = 0, and a `<name>.json` with wheel positions, radius and size).

# Further data sources

The owner supplied a list of extra sources during Stage 0. Each licence was looked up
on 2026-12-27. Nothing was downloaded for use; a few services were queried to see what
they return for Tofte.

Two different questions are kept apart, because this repository is public:

- **Shipped:** may the material be inside a distributed game build?
- **Raw in repo:** may original or derived files be committed here?

## Inside the current policy (CC0 or CC BY)

| Source | Licence | What it gives | Access | Catch |
|---|---|---|---|---|
| Kartverket DTM and DOM at 1 m, bulk | CC BY 4.0 | Terrain and surface for the whole play area in one request | WCS `https://wcs.geonorge.no/skwms1/wcs.hoyde-dtm-nhm-25833` (coverage `nhm_dtm_topo_25833`) and `wcs.hoyde-dom-nhm-25833` (`nhm_dom_topo_25833`), GeoTIFF in EPSG:25833 | See decision D-009. |
| Laser point cloud (LAZ), hoydedata.no | CC BY 4.0 | Real roof shapes and individual trees | Export tool on hoydedata.no, delivered by e-mail. No public API confirmed. | Manual order by the owner. Some projects need a Norge digitalt login. Size not measured. |
| Kartverket depth data | CC BY 4.0 | Seabed | Geonorge download, vector charts and 50 m grids | Coarse. Finer depth in territorial waters is classified. |
| Kartverket water level API | CC BY 4.0 | Tide and water level at a point | `https://vannstand.kartverket.no/tideapi_en.html` | Only matters if the sea level is animated. Low priority. |
| MakeHuman / MPFB2 | CC0 for core assets and exports | Pedestrian and player bodies | Blender extension | Needs Blender. Community clothes are CC0 or CC BY per item. |
| Poly Haven, ambientCG | CC0 | Materials, skies, some models | see `asset-survey.md` | |

## Open, but not CC0 or CC BY: needs a policy decision

| Source | Licence | What it gives | Found for Tofte | Catch |
|---|---|---|---|---|
| Statens vegvesen **Vegbilder** | NLOD | Street-level photos along Fv281: facades, fences, signs, gardens | 317 to 887 images per year in a box around the centre, planar 2018 to 2020 and 360-degree 2021 to 2026. Newest sampled image: 2026-07-08. All sampled images were on Fv281. | WFS `https://ogckart-sn1.atlas.vegvesen.no/vegbilder_1_0/ows`. Image URLs expire after about 10 hours. |
| **NVDB** API Les V4 | NLOD | Measured road width, sign plates, lighting points, guard rails | 220 sign plates, 247 lighting points, 19 guard rails, 31 width segments. One Fv281 sample: carriageway 5.56 m, total 6.43 m. | Position accuracy varies, about 1 m on the sampled sign. |
| NIBIO **SR16** | NLOD (record links version 1.0) | Dominant tree species per 16 m cell | not queried | Too coarse for single trees. Good for pine against spruce on the west hill. |
| Widerøe oblique aerials, Nasjonalbiblioteket | Public domain mark per item | Historical reference views | 3 items of the Tofte cellulose factory marked public domain | Reference only. Each item is checked. |

NLOD is Norway's open government licence. It allows copying and distribution with
attribution. Its section 9 names CC BY 4.0 as compatible for adapted and combined
works, so a texture or a data file *derived* from NLOD material could be released as
CC BY 4.0. Unmodified files stay NLOD. So NLOD is close to the policy in effect, but it
is not one of the two licences SDD 5.1 allows, and adding it is a change to a
requirement.

**Recommendation: allow NLOD by name.** NVDB is the most valuable item on the whole
list for the least work: it replaces the SDD's assumed road widths (4.2) and the
prototype's guessed street light positions with measured ones.

Vegbilder needs more care than the licence alone:

- The images show private houses, gardens and possibly people. Vegvesenet anonymises
  automatically; that was not checked by opening images. NLOD excludes personal data.
- Proposed use: **local reference only**, as the SDD already treats the aerial photo.
  Claude Code looks at them to choose wall colours, roof types and fence styles per
  building, and writes those choices into `data/overrides.json`. No image goes into
  git or the build, and no facade is used as a texture.
- That also answers open question 6 partly: overrides could be filled from Vegbilder
  along Fv281 instead of from memory.

## Outside the policy and not possible in a public repository

| Source | Claim in the list | What the licence says | Verdict |
|---|---|---|---|
| **Megascans on Fab** | Free again since November 2026, usable in any engine | Both true. But the Fab Standard License (section 5a) forbids distributing the content standalone except to collaborators through a *private* repository. Section 4c allows shipping only in object code and requires that end users be restricted from extracting it. Section 6a forbids combining it with GPL or CC BY-SA content. | **Raw in repo: no. Shipped: only with care.** A Godot `.pck` is trivial to unpack, so the extraction clause is a real question for any published build. Usable for a build that stays on the owner's Mac. |
| **MetaHuman** | Usable in other engines since June 2025, free under 1 million USD | Epic's licence page still says so. But the Unreal Engine EULA was updated on 2026-12-10 (update 23): the terms were renamed and the threshold moved, and Epic's FAQ still links the superseded text. Whether a Godot game with MetaHuman assets is covered is **not resolved** by the current text. Creating one also requires Unreal Engine 5.6 or later on a machine that can run it. | **Do not rely on it** without a written answer from Epic. Raw in repo: not under this policy. |
| **Mixamo** | Animations | Royalty-free use in games. Redistribution of raw files is not addressed by Adobe officially; a community FAQ says it is not allowed. | Raw in repo: no. Outside the policy. |
| **Mapillary** | CC BY-SA | Confirmed. ShareAlike would bind derived textures, and cannot be combined with Fab content. | Outside the policy. Reference viewing only. Coverage at Tofte not determined. |
| **Norge i bilder** orthophoto | Restricted | Confirmed: WMS and WMTS require authentication under the Norge digitalt licence. No open national orthophoto service was found. | Closed, as SDD 4.3 expects. Unchanged. |
| Fab, Sketchfab, CGTrader cars | Licence varies | True, and real makes are trademarks. | Per model. See `asset-survey.md`. |

The realism these would add is real, and so is the cost: Megascans and MetaHuman would
turn this from a repository anyone can build into one where the best-looking assets
exist only on the owner's machine. That is a legitimate choice, but it is the owner's,
and it would need the asset fetch to support a private, uncommitted asset tier.

## Owner's own material

Own phone photos of facades, ground and the pink svaberg, and own drone footage, are
the only sources that give Tofte-specific textures with rights the owner holds
outright. The svaberg has no clean scanned equivalent (`asset-survey.md`), so a dozen
straight-on photos of the rock on an overcast day would close a gap nothing else can.
Drone flight rules (Luftfartstilsynet) are the owner's to check.

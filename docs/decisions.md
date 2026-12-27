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

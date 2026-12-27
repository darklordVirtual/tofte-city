# Stage 0 report

Date 2026-12-27. Docs only, no game code, as SDD section 8 requires.

## Deliverables

| SDD item | Where | State |
|---|---|---|
| Hardware record (R-PERF-01) | `docs/hardware.md` | Done |
| Engine version pin | `.godot-version`, `README.md`, `docs/engine.md` | Done: Godot 4.8-stable, installed, Forward+ on Metal confirmed by running it |
| Renderer features verified against the pinned docs (6.1) | `docs/engine.md` | Done from documentation. No performance measured. |
| Asset survey with licences (5.3) | `docs/asset-survey.md` | Done. Nothing downloaded, so nothing import-tested. |
| Extra data sources | `docs/data-sources.md` | Done |
| Risk review | `docs/risk-review.md` | Done |
| Test plan | `docs/test-plan.md` | Done |
| Pose list | `tests/poses.json` | **Partly.** 10 poses defined. 2 have coordinates, 8 are anchors to be resolved from the dataset. |
| Working rules | `CLAUDE.md` | Done |
| Decisions | `docs/decisions.md` | D-001 to D-010 |

Stage 0 has no screenshots: there is nothing to render yet.

## Findings that change the plan

1. **`data/tofte.json` is not in the repository.** The prototype is, and its `data.js`
   holds the layout, but not the measured ridge heights or the canopy points, and at
   0.5 m precision (D-003). Stage 1 cannot meet R-WORLD-02 without the heights.
2. **The Mac is an M1 Air with 8 GB.** R-PERF-02 with GI, AO and reflections on is the
   requirement most at risk (R2, R3, R7). It will be measured from Stage 2, not left
   to Stage 8.
3. **Risk R1 is confirmed.** No realistic car exists under CC0 or CC BY. Realistic
   people exist as 5 scans of real persons, not 8, and no enter-car animation exists.
4. **Bulk elevation works.** One WCS request returns the play area at 1 m as a few
   megabytes, instead of 11 800 API calls (D-009).
5. **`VehicleBody3D` is documented as not meant for realistic vehicle physics** and
   has no gears. The drivetrain is written in GDScript on top (R8).
6. **No scanned source for the pink svaberg**, rowan, birch or fruit trees (R9).
7. **Of the extra sources the owner listed:** NVDB and Vegbilder are open (NLOD) and
   valuable but need the policy to name NLOD. Megascans, MetaHuman and Mixamo cannot
   be placed in a public repository, and the MetaHuman terms changed on 2026-12-10 in
   a way that leaves use outside Unreal unresolved.

## Questions for the owner

Stage 0 exits when these are answered (SDD section 8). The first one blocks Stage 1.

**New, from Stage 0**

| # | Question | Recommendation |
|---|---|---|
| A | Can you add the original `data/tofte.json`? If not, may it be rebuilt from `data.js` plus fresh Kartverket measurements, with a diff report against SDD 4.1? | Original file if it exists. |
| B | May NLOD be added to the allowed licences in SDD 5.1 (NVDB road widths, signs and lights; SR16 tree species)? | Yes. |
| C | May Vegbilder be used as local-only reference for filling `data/overrides.json`, never committed and never as texture? | Yes. |
| D | Cars: generic low-poly CC BY packs (a known realism miss), procedural Blender cars, or a licence exception? | Low-poly packs first so gameplay is not blocked; try Blender for the player's car later. |
| E | Do you want a private, uncommitted asset tier (Megascans and similar) that only exists on your Mac? It means the public repository builds a plainer game than yours. | Not now. Revisit at Stage 8 if the CC0 result disappoints. |
| F | Keep third-party asset files out of git and fetch them from the manifest with checksum verification? | Yes. |
| G | If real-time GI cannot hold 30 fps on this Mac, does SSIL plus reflection probes count as GI for R-REND-02? | Decide when Stage 2 has numbers. |
| H | Can you photograph the svaberg and a few typical facades yourself? | Yes, if convenient. |

**From SDD section 10**

| # | Question | Status |
|---|---|---|
| 1 | Mac model, RAM, disk. Blender as a build tool? | Model answered: MacBook Air M1, 8 GB, 30 GB free. **Blender: needs your yes.** Both asset fallbacks and MakeHuman depend on it. |
| 2 | Paid asset budget, or CC0 only? | Open. Tied to D and E. |
| 3 | Fixed summer afternoon, or day and night cycle? | Open. Recommendation: fixed afternoon. It allows baked lighting and is far cheaper on this GPU. |
| 4 | Denser traffic and pedestrians than real Tofte? | Open. |
| 5 | Licensed orthophoto source? | Open. None is freely available; confirmed closed. |
| 6 | Local corrections in an overrides file? | Open. See C. |

## Plan for Stage 1

Unchanged from the SDD, with these additions:

- Dataset in place first (question A).
- `project.godot` created with 4.8, Forward+, and the physics engine left for Stage 5
  to decide by test.
- `tools/build_world` as a headless GDScript, blockout boxes at measured heights, fly
  camera, the in-repo test runner, dataset invariant tests, R-WORLD-01, 02, 05
  (positions), R-QA-01 with a GitHub Actions workflow on a Linux runner, R-QA-02.
- Resolve the 8 pose anchors to coordinates and capture the first goldens on the Mac.
- Port from `world.js`: `parse()` as a cross-check of the dataset, `coastSD`, the road
  graph.

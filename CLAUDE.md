# Working rules for Claude Code in this repository

Read `SDD-TOFTE-001.md` first. It is the specification. This file is the short version
of how to work, plus things learned along the way.

## Process

- One PR per stage (SDD section 8). The owner merges. Never merge your own PR.
- Stage 0 is docs only. Do not start a stage before the previous stage's exit criteria
  are met and the owner has approved.
- Tests before or with the code they verify. A requirement without a test or a
  screenshot is not done. Cite requirement IDs (R-WORLD-01 ...) in tests and reports.
- Look at your own screenshots before claiming a visual requirement is met. Say plainly
  when something looks wrong. A missed criterion goes in the stage report with evidence.
- When the engine, a library or a data endpoint behaves differently from the SDD, trust
  what you observe, record it in `docs/decisions.md`, and continue.

## Commits

- Small commits, plain messages.
- No `Co-Authored-By` and no other AI attribution lines in commits or files.

## Ask the owner before

- Installing software (Godot 4.8 is approved and installed; Blender is not yet approved).
- Any single download over 200 MB, or a total asset footprint over 3 GB.
- Adding a dependency (including Godot addons and test frameworks).
- Changing a requirement in the SDD.
- Downloading or using any orthophoto or other aerial imagery.

## Never commit

- `reference/tofte-flyfoto.jpg` or any other imagery of unknown licence.
- Orthophotos, elevation tiles over 50 MB, secrets.
- Assets that are not CC0 or CC BY, or any file under `assets/` without a row in
  `assets/MANIFEST.csv`.
- Brand logos, content from other games, depictions of real persons.

## Engine

- Godot `4.8-stable` (see `.godot-version`), Forward+ renderer, Metal driver on the
  target Mac. GDScript only. No C#, no GDExtension without owner agreement.
- Installed with `brew install --cask godot`; the binary is `godot` on PATH.
- Headless: `godot --headless --path . --import` then the test runner. Headless has no
  real renderer, so golden screenshots need a windowed run on the Mac.

## Data

- `data/tofte.json` is the authoritative layout. Do not edit it by hand. Local
  corrections go in `data/overrides.json`.
- Coordinates: x east, z south, y up, metres. North is -Z. Origin is the junction of
  Vestre Strandvei, Østre Strandvei and Skoledalen.
- Everything the dataset does not know (SDD 4.2) is generated and must be labelled as
  generated in code and in the credits.
- World generation is an offline deterministic build into `world/`, not runtime work.

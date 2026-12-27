# tofte-city

An open-world game set in the real centre of Tofte (Asker, Norway), built from open map and elevation data.

**Status:** Stage 1 of [SDD-TOFTE-001](SDD-TOFTE-001.md): a playable blockout in Godot.
The real street layout, terrain and building heights, with placeholder boxes for
buildings, cars and the player. See [docs/stage-1-report.md](docs/stage-1-report.md).

## Run the game

```
brew install --cask godot      # Godot 4.8-stable
godot --path .
```

WASD to walk or drive, mouse to look, Shift to run, Space to jump (handbrake in a car),
F to get in or out of a car, R to put the car back on the road, Tab for the fly camera,
Esc to release the mouse.

## Tests

```
python3 -m unittest discover -s tests -p 'test_*.py'
godot --headless --path . --import
godot --headless --path . -s tests/run_tests.gd
godot --headless --path . -s tests/smoke_run.gd
```

## Contents

- `SDD-TOFTE-001.md`: the specification for the Godot game.
- `docs/`: stage reports, hardware record, engine verification, asset survey, data
  sources, risks, test plan and decisions.
- `data/tofte.json`: the layout dataset, rebuilt by `tools/rebuild_dataset.py`.
  `data/height_2m.bin`: terrain heights from Kartverket DTM1.
- `src/`, `project.godot`: the Godot game. `tools/`: dataset and world build.
- `tests/`: automated tests and `poses.json`, the 10 fixed camera poses.

- `reference/browser-prototype/`: a playable three.js prototype. Walk, drive, traffic, pedestrians, police and delivery jobs on the real street layout and terrain. It is the reference implementation for the data handling and the gameplay loop. Its graphics are stylised, not the final target.

## Engine

Godot **4.8-stable** (`4.8.stable.official.6b1d9928d`), pinned in `.godot-version`.
Forward+ renderer on the Metal driver, macOS on Apple Silicon, GDScript only.

## Run the prototype

The prototype is static files. It needs a web server because it uses ES modules, and it loads three.js 0.160 from the jsDelivr CDN.

```
cd reference/browser-prototype
python3 -m http.server 8000
```

Then open http://localhost:8000.

Controls: WASD or arrow keys to move and drive, drag to look around, F to enter or leave a car, Shift to run, Space to jump (handbrake in a car), M for the map. Touch controls appear on phones and tablets.

## What is real and what is generated

Real: 417 building footprints, all roads and paths, the coastline, piers, bus stops, crossings and the terrain.

Generated: wall colours, roof shapes, building heights, trees and all models.

## Data and attribution

- Map data © OpenStreetMap contributors, licensed under ODbL 1.0.
- Elevation data © Kartverket, licensed under CC BY 4.0.

The map data is embedded in `data.js` in a compact text format. The decoder is `parse()` in `world.js`.

Third-party assets for the Godot game: none yet. Each will be listed in
`assets/MANIFEST.csv` with author, source URL and licence.

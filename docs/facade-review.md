# Facade review

Walls photographed from Fv281 (Statens vegvesen Vegbilder 360, NLOD) and put on the
buildings by `tools/bake_facades.py`. This file is the review by eye that decides
which walls are used. The owner's requirement (2026-12-27): nothing that stands
outside a building (parasols, cars, people, bins, fences, poles, bushes) may be
painted on its wall, and each building is to be accurate rather than many roughly
right.

## Method, and what did not work

- **Tried: remove foreground objects from several photos.** Each wall was rectified
  from up to five photos (the frontal 2024 photo, two from the same drive about
  10 m to either side, the frontal photos from 2021 and 2023), aligned with a
  whole-wall shift plus an affine correction fitted through a grid of blocks, and
  combined per texel (median; then "frontal photo, patched from another where it
  disagrees"; then "the single photo closest to the median").
- **Result: not good enough.** The recorded photo positions are a metre or more
  off (shifts of up to 58 texels, 1.3 m, between photos of the same wall), and an
  affine fit does not remove the remaining perspective error. The median was
  blurred, patched walls got doubled windows and colour blotches (light and paint
  differ between years), and objects close to the wall stayed. The automatic
  "clutter" score kept walls with fences and anonymising blobs and rejected clean
  ones. It is not used to decide anything.
- **The 2026 photos** are listed by the service but return 404.
- **Used instead: selection by hand.** All 103 candidate walls were looked at on
  contact sheets. A wall is kept only if nothing loose stands in front of it,
  apart from the small faults noted below. Kept walls use the one frontal 2024
  photo. The several photos are still used for one thing: columns at the wall's
  ends where the photos disagree or show sky are trimmed away.
- Sky above and beside the building is cut out with a mask.

## Verdict per building

`kept` lists footprint edge numbers. 46 walls on 27 buildings are kept; 57
candidate walls are dropped.

| Building | Type | Kept | Dropped, and why | Remaining faults on kept walls |
|---|---|---|---|---|
| b015 | terrace | none | 0: parasols and railing; 1: lamp post and bush | |
| b016 | house | none | 3: hedge over the lower half | |
| b081 | shop | none | 0: bins in front | |
| b089 | house | 5 | 3: fence | |
| b091 | religious (Betel) | none | 1, 3, 4: board fence over the lower half | |
| b093 | house | none | 4: fence | |
| b094 | house | 0, 13 | 10: tree; 11: crossing sign and post | 0 is seen at an angle, soft |
| b096 | civic | none | 3: masked people and objects at the door | |
| b097 | house | 3, 4 | 8: shows other buildings | |
| b099 | apartments (mansard) | 0, 1, 3, 4 | | low bush at the foot of 3; the photos are clipped at the measured eave and the roof is built as a mansard with generated dormers (their number and places are not the real ones) |
| b161 | kiosk | none | 0, 10, 11: blur, mask, banner | |
| b169 | house | none | 4: fence and bush | |
| b175 | house | none | 2, 3: fence, rock | |
| b178 | house | 2, 3 | 1: fence | ramp railing on 3 is fixed to the building |
| b179 | outbuilding | none | 1: poles and a sign | |
| b180 | shop (pizza) | 1 | | a shrub at the right-hand corner |
| b187 | house | none | 1: rock outcrop in front | |
| b188 | shop (Kiwi) | none | 0, 7: masked cars; 9: bin and block; 10: blurred, mask | |
| b189 | shops (pharmacy row) | 0, 1, 12 | 11: flagpole and flower basket | small masked figure behind glass on 0 and 12; a plant at the door on 12 |
| b192 | religious | 1 | 2, 6: bush, tree | |
| b194 | shop (Vinmonopolet) | 1, 8 | | railing on 1 is fixed to the building |
| b196 | office and shops | none | 1: parasol and masked people; 2: masked people and boards; 3: mask | |
| b198 | shop | 0, 2, 3 | | low fence at the foot of 0 |
| b202 | house | 2, 3 | | small bush on 2 |
| b203 | outbuilding | none | 6: tree | |
| b206 | house | none | 1: poles and crossing sign | |
| b213 | house | 3 | | low bush at the left corner |
| b221 | house | none | 0: whole wall masked | |
| b231 | house | none | 1: pole and bush | |
| b233 | house | 2 | | |
| b234 | house | 0, 1 | 2: bush | small mask at the foot of 0 |
| b238 | house | 0 | 1: fence and tree; 5: blur; 8: bins | |
| b240 | house | 0, 4 | 5: railing and fence in front | |
| b241 | house | 1 | 0: mask | small bush |
| b292 | industrial | 1, 2 | | |
| b294 | terrace | 1 | 0: mask along the foot | |
| b298 | civic | 9 | 6: large mask; 7: lamp post | |
| b302 | house | 1, 10 | 11: masked person and chair | |
| b306 | house | 1, 2, 3 | | bush at the foot of 2 |
| b307 | shop | none | 2: mask along the foot | |
| b313 | house (Saltkraftverket) | 5 | 6: garden furniture and a board; 7: bins and bush | |
| b317 | house | none | 3: only foliage visible | |
| b319 | house | 4 | 3: mask along the foot | |
| b325 | house | none | 3: garage roof and fence | |
| b358 | shop | none | 0: blur; 3: many masked people | |
| b379 | house | 7 | 1, 8: parasols | small mask at the foot |
| b391 | house | 9 | 10: bush | |
| b408 | apartments | none | 6: outside stairs flattened onto the wall; 8, 12, 16: fence, hedge, pole, mask | |
| b411 | shop | 2, 3 | | 3 has small masked figures and a board at the door |
| b413 | house | none | 0: only trees visible | |
| b417 | fuel station canopy | none | no walls in the game | |

## Known faults that apply to all kept walls

- Wall ends are trimmed by at most 20 % of the wall's length; where the footprint
  from OpenStreetMap is longer or shorter than the real wall by more, a strip at
  the corner is wrong.
- Roofs in the photos are not used. The game's roof is the fitted shape, or a
  generated hip with its eave at the height measured from the surface model
  where no fit exists. On gables the photo stops at the eave and the triangle
  above it is generated cladding, so photographed bargeboards never cross the
  built roof line (and the attic window in the photo is lost).
- Anonymising blobs behind shop glass on b189 and at the foot of b411 are painted
  over from the texels beside them (`BLOB_PATCHES`); a faint smear remains.
- A wall seen at an angle is softer than one seen head-on.
- Side and back walls are generated. They take the photographed wall's colour;
  their windows are not matched to the photo.

## Converted to 3D (data/facade_elements.json)

The owner asked (2026-12-28) that entrances and shop fronts be built as in the
photos: what is building is separated from what stands in front of it, and
windows, doors, steps, signs, parasols, chairs and extensions become geometry.

How it is done:

- Each wall is annotated by eye on a metre-grid image of its rectified photo
  (`tests/out/facade/grid/`, not committed). Positions and sizes are read to about
  0.15 m. Every depth is GENERATED, because one view does not give it: window
  recess 0.10 m (shop panes 0.07 m), door recess 0.16 m, sign stand-off 0.04 to
  0.10 m, canopy reach 1.5 m, how far props stand from the wall.
- The builder cuts the wall along the edges of the annotated windows and doors.
  Each opening gets reveals and a pane or door leaf set back, carrying the photo's
  own texels; panes are smooth and reflect. Signs are boxes standing off the wall
  with the photo crop on the front. Canopies and awnings are solid.
- Loose things are painted out of the wall texture ("erase" rectangles, filled
  from the wall to their left and right) and rebuilt as props from a small generic
  library made in code: parasol, table, chair, bench, urn with plant, bin or crate,
  A-board, flagpole, post. Type, place and colour come from the photo; the shapes
  do not. Each prop has a box collider.
- Not done with a second view: depth was not measured from neighbouring
  panoramas. The earlier attempt to align several photos of one wall was not
  accurate enough to trust for this (see above).

Annotated: all 51 walls that are in the game, on 28 buildings (4 of them were
looked at and have nothing to convert). Counts are elements per wall; "erase"
areas are loose things painted out of the wall texture.

| Wall | Built in 3D | Notes: what stays flat, what is not known |
|---|---|---|
| b089/5 | 3 window | Gable end. The satellite dish stays painted. |
| b094/0 | 1 balcony, 1 door | Balcony over the door. Shrubs and a parked car at the foot stay painted. |
| b094/13 | 3 window | Narrow wall with three small windows. |
| b097/3 | 3 window | Gable end. The satellite dish stays painted. |
| b097/4 | 4 window | Four windows. |
| b099/0 | 2 door, 2 urn, 3 window (2 areas painted out) | Corner building, short side. Two potted conifers by the doors are props. |
| b099/1 | 1 balcony, 6 window | Corner building, back. The balcony is built (depth GENERATED) and its photo also stays on the wall. The fire ladder and the shrubs at the foot stay painted. |
| b099/3 | 6 window (2 areas painted out) | Corner building, gable end to the junction. Shrubs hide the foot of the wall and stay painted on it (nothing to fill from). |
| b099/4 | 4 door, 1 sign, 8 window (1 areas painted out) | The corner building's long front. A lamp post and its shadow that were painted on the wall near the right end are painted out (the real post is a street light from NVDB standing in front). |
| b178/2 | 2 door, 1 rail, 1 relief, 6 window (1 areas painted out) | White house with a name in iron letters. The white fence in front is a railing and is painted out of the foot of the wall. The ladder stays painted. |
| b178/3 | 1 window | Gable end. The outside stair and its railing stay painted. |
| b180/1 | 1 door, 1 sign, 2 window | Pizza place: low resolution photo, read to about 0.25 m. |
| b189/0 | 1 canopy, 2 crate, 1 door, 7 window (2 areas painted out) | Red shop row. The porch roof along the front is a canopy on posts (reach GENERATED) and is painted out of the wall behind it. Two crates in front are props. |
| b189/1 | 1 door, 1 extension, 1 wheelie, 1 window (1 areas painted out) | Red end wall. The bank of letterboxes on its plinth is built as a shallow extension; a waste bin is a prop. |
| b189/11 | 1 flagpole, 1 sign (2 areas painted out) | Back of the pharmacy row, brought back. A flagpole and a hanging flower basket stood in front: painted out, the flagpole is a prop. |
| b189/12 | 1 door, 2 sign, 1 urn, 5 window (2 areas painted out) | Pharmacy and funeral office. Fascia signs stand off the corrugated band. The canopy beam under the fascia is left flat. Depths GENERATED. |
| b192/1 | 1 door, 1 relief, 2 window | Parish house. The fence at the right stays painted. |
| b194/1 | 1 door, 2 sign, 1 top, 6 window | Vinmonopolet and an electrician. The railing and ramp in front are left painted on the wall (not measurable from one view). |
| b194/8 | nothing | Looked at: a plain wall, or nothing that can be read reliably. Stays a flat photo. |
| b196/2 | 2 aboard, 2 chair, 2 door, 3 porch_glass, 1 sign, 1 table, 1 urn, 14 window (7 areas painted out) | Shops under offices. The three glazed porch roofs are built as glass gables on steel frames (reach and exact shape GENERATED) and painted out of the wall. Panes whose photo held a masked person have a generated interior instead. Cafe furniture and A-boards are props. |
| b196/3 | 1 relief, 2 sign, 1 window (2 areas painted out) | Bank side wall, brought back. A masked car across the foot of the wall is painted out from the wall above it; a street-name sign on a post in front is painted out. |
| b198/0 | 1 door, 3 window | Gable end. The chain-link fence in front stays painted. |
| b198/2 | 1 canopy, 1 door, 1 steps, 2 window (1 areas painted out) | Gable with the entrance: porch roof as a canopy (painted out of the wall), steps with railings. The ramp railing at the left stays painted. |
| b198/3 | 1 canopy, 1 urn, 7 window (1 areas painted out) | Long side with shop windows under a porch roof (canopy, painted out of the wall). Two panes held masked people: generated interior. |
| b202/2 | 3 window | Gable end; shrubs at the left stay painted. |
| b202/3 | 4 window | Front with a central gable. The wings' roofs in the photo stay painted. |
| b213/3 | 2 awning, 1 balcony, 3 window | French balcony and two windows with small awnings. |
| b233/2 | 3 window | Narrow wall. |
| b234/0 | 2 window (2 areas painted out) | Masked figures at both ends of the foot are painted out from the wall above. |
| b234/1 | 1 door, 8 window (1 areas painted out) | Gable front. The roof terrace at the right stays painted. People or flags at the door are painted out. |
| b238/0 | 2 window | Two windows under the eave. |
| b240/0 | 1 extension, 3 window | Gable end with a lean-to in front, built as an extension (depth GENERATED). The greenhouse stays painted. |
| b240/4 | 4 window | Gable end. |
| b241/1 | 2 window | Front gable. The large shrub at the right stays painted. |
| b292/1 | 1 door, 6 window | Old shop front. |
| b292/2 | 1 balcony, 1 bikerack, 1 door, 1 urn, 4 wheelie, 12 window (2 areas painted out) | Long side with a raised deck (balcony element, painted out of the wall), waste bins, a bike and flower boxes as props. The low wing at the right stays painted. |
| b294/1 | 3 window | Three upper windows. The boarded lower openings and the ramp railing stay painted. |
| b298/9 | 1 steps, 8 window | Seen at an angle, so positions are less sure (about 0.3 m). Wide steps at the foot. |
| b302/1 | nothing | Looked at: a plain wall, or nothing that can be read reliably. Stays a flat photo. |
| b302/10 | 1 window | One window; heat pump and downpipe stay painted. |
| b306/1 | nothing | Looked at: a plain wall, or nothing that can be read reliably. Stays a flat photo. |
| b306/2 | 3 window | Front gable. |
| b306/3 | 2 window | Gable end. |
| b313/5 | nothing | Looked at: a plain wall, or nothing that can be read reliably. Stays a flat photo. |
| b313/6 | 2 aboard, 1 canopy, 2 chair, 1 door, 1 table, 1 wheelie, 5 window (4 areas painted out) | Saltkraftverket front, brought back. Sign boards, garden chairs and a table stood in front: painted out from the wall above them and built as props. The small entrance roof is a canopy on posts. |
| b319/4 | 1 door, 4 window | Front with dormer (the dormer and roof stay in the photo above the eave and are not used). |
| b379/1 | 4 chair, 2 parasol, 2 table, 4 window (1 areas painted out) | Cafe front, brought back. Two parasols hide the whole ground floor in every photo: what is behind them is NOT KNOWN and is painted as plain wall from above; door and ground-floor windows are missing. Parasols, tables and chairs are props (number of tables and chairs GENERATED). |
| b379/7 | 1 window (1 areas painted out) | Gable end; a masked area at the foot is painted out. Heat pumps stay painted. |
| b391/9 | 1 canopy, 1 door, 1 steps, 9 window | Entrance with a canopy and steps with railings. |
| b411/2 | 1 window | Painted gable. Only the window is cut in. |
| b411/3 | 1 aboard, 1 door, 1 sign, 4 window (3 areas painted out) | Hairdresser and bar. A parking sign on a post and a banner in front of the door are painted out; an A-board stands in for them. |

Walls baked but still out of the game, and why:

| Wall | Why |
|---|---|
| b188/10 Kiwi front | 5 m wide, blurred, half of it under a mask; too little to read |
| b188/7 Kiwi side | two masked cars over 11 m of the foot, and the roof line slopes across the texture: the wall is not where the footprint puts it |
| b196/1 bank block, cafe side | a parasol, plants and masked people cover the lower half in every photo |
| b161/0 kiosk | blurred and masked |
| b096/3 | masked people at the entrance; 29 m wall not annotated |
| b298/7 | lamp post across the wall; not annotated |
| b015/0 | parasols and a railing across the ground floor; not annotated |

Seen in the captures of all 28 buildings (`tests/out/cap_build5/`, one street-level
view each, compared with the grid photos):

- Good match of openings, signs and canopies: b099/4, b178/2, b189/0, b194/1,
  b198/3, b313/6, b391/9, b411/3, b213/3, b202/3.
- b379/1 (cafe): wrong. Window casings of the generated side wall float in the air
  beside the photographed wall, and the ground floor behind the parasols is
  invented plain wall.
- b196/2: the glazed porch roofs read as flat coloured triangles, and panes with a
  generated interior look like grey and orange panels.
- b238/0: the fitted mono-pitch roof does not match the tiled roof in the photo.
- b192/1: the building stands on a mound of terrain that pokes through its foot.
- b292/2: the capture viewpoint was under the fuel station canopy; this building
  was not checked.
- b194/1: plain cladding closes the gap above the real wall top, but a patch of
  photographed sky is still there.
- Second panoramas were not used to measure depth for any wall.

## Built without the photo (owner's instruction, 2026-12-28)

The owner asked that the photo is no longer laid on the wall: the same facade is to
be built in 3D. Since then a described wall is geometry and materials only:

- `tools/facade_describe.py` adds to each wall in `data/facade_elements.json`:
  `zones` (horizontal bands with a material class set by hand after looking at the
  photo: timber, timber_v, render, brick, steel, panel), an `albedo` per band, a
  `trim` colour, a colour per door, and a pane layout per window.
- **How colours are derived:** the median of the band's texels outside openings,
  signs and painted-out areas, no higher than a little above the highest opening.
  If a quarter or more of those texels are clearly coloured, the median of the
  coloured ones is used instead (the band also holds roof and neighbours).
  Colours with little saturation cannot be told from the light they were
  photographed in and are read as a paint class (white, light grey). Sun or shade
  is guessed from brightness and blue cast. This is an estimate: no colour here is
  measured.
- **Pane layouts are GENERATED** from the size of the opening (1, 2 or 3 lights,
  a T-post on taller windows). They were not read pane by pane from the photos.
- The builder (`_photo_wall`) makes the bands from the scanned material sets tinted
  to the albedo, with weathering; openings with reveal, frame, glazing bars, pane
  (window shader), casing and sill; door leaves with panels or glass; and the
  canopies, balconies, steps, railings, glazed porch roofs and props as before.
- **Still an image:** sign faces and one mural (b411/2), because a sign is an image.
  The road photos are otherwise only a hidden reference layer; F6 shows them over
  the walls for comparison.
- A clear photo overrides the surface-model roof fit for b238 (`data/overrides.json`,
  `roof`); roof covering (red or dark tiles) follows the photos for 12 buildings
  (`roof_cover`).

### Photo against game, all 30 buildings (`tests/out/cap_build6/pairs_*.jpg`)

This does NOT yet meet "the same facade as the photo". What the pairs show:

| Building | Verdict |
|---|---|
| b015 | bands right (white upright boards below, ochre boards above), openings in place; the central gable, the side roofs and the red trim are missing; roof is red tile, the photo shows dark |
| b089 | the capture shows a plain grey wall: either the wrong side or the wall fell back to plain cladding; not verified |
| b094 | windows present; grey render instead of white; shapes differ |
| b096 | capture taken from inside another wall: not verified |
| b097 | boards read as horizontal bricks-like pattern, should be white upright boards; windows missing in the view |
| b099 | openings and sign in place, mansard and dormers; render is grey, the photo is cream; no cornices, arched gable missing; panes glow orange |
| b178 | openings, sign and railing in place; boards light grey, photo white; doors blue, photo white with glass |
| b180 | shape, sign, door and windows in place; colour bluer and darker than the photo |
| b189 | the capture shows a plain red wall without the shop front: not verified from the right side |
| b192 | shows a black block on a mound: wrong colour (brick read as near black) and not the annotated wall |
| b194 | upright boards, signs, shop panes and door in place; lower storey grey, photo white; panes orange |
| b196 | panel front, window band, three glazed porch roofs, props; panels grey, photo light blue-grey; panes orange |
| b198 | two-tone cladding and canopy in place; lower band far too dark, upper too pale |
| b202 | windows in place on a plain box; the gable and the red side roofs are missing |
| b213 | windows, awnings and balcony in place; grey instead of white; gable missing |
| b233, b234 | views do not show the annotated openings: not verified |
| b238 | windows in place; roof now pitched but dark, the photo shows brown tiles |
| b240 | extension and one window; poor match |
| b241 | two windows on a plain box; gable and red roof missing |
| b292 | capture inside a wall: not verified |
| b294 | windows in place, white upright boards: fair match; ochre neighbour wrong |
| b298 | plain dark wall, no openings in the view: not verified |
| b302 | grey upright boards and window: fair match |
| b306 | plain white box, openings not in the view |
| b313 | plain near-black wall, the photo is a red house front with porch: wrong side or not built; colour far too dark |
| b319 | openings and door in place; lower storey and boards grey, photo white; dormer missing |
| b379 | parasols, tables and chairs in place; a white slab stands in front of the wall (a fault); ground floor is GENERATED |
| b391 | openings, canopy, steps and railings in place; fair match, greyer than the photo |
| b411 | sign, shop panes and door in place; walls grey, photo white and yellow; twin gables missing; panes orange |

Faults common to many:

- Wall colours come out too grey or too dark. The albedo estimate is weak, and
  walls in shade in the game are darker than the sunlit photo.
- Window panes show an orange reflection.
- Gables, dormers, side roofs and wings that the photo shows on the front are not
  part of the description: only flat walls with openings are built.
- For about ten buildings the check view did not show the described wall, so those
  are not verified at all. Whether the wall is built wrongly or only viewed from
  the wrong side was not established.
- The café (b379) has a stray white slab in front of it.

## Photo against game, wall by wall, after describing by eye (2026-12-28)

Tool: `tests/capture_walls.gd` (through `tools/one_godot.sh`). For every wall in
`data/facades.json` it renders an orthographic view square on the wall, framed
exactly as the rectified road photo, and puts the two side by side
(`tests/out/walls/pairs_NN.png`; `big` gives one pair per image; `f6` lays the
reference photos over the walls as the F6 key does — checked, it works).

What was wrong before:
- **The check looked at the wrong thing.** The earlier pairs used hand-typed
  perspective cameras; for about ten buildings they showed another wall or the
  inside of a wall. The walls themselves were not mirrored or misplaced.
- **19 described walls were not built as described at all.** A wall whose top
  sloped (mono-pitch roof, hip split) failed an "is the top level" test and fell
  back to a plain wall with no openings. Openings above the eave were dropped on
  every wall. Both are fixed; `test_described_walls_are_built` guards the first.
- **Colours** came from an automatic median that called 44 of 54 walls the same
  white. They are now set by eye per band (`tools/facade_byeye.py`), with frame,
  trim and door colours, pane layout (one judgement per wall, not per window),
  roof shape and ridge direction relative to the photographed wall, and roof
  covering (red tile, dark tile, grey, brown).
- **Shape:** front gables (also the arched one on b099) are built on the wall with
  a small roof running back; gable-end walls carry their upper windows.
- **Panes** reflected orange from the reflection probes; they now mirror a sky
  computed in the shader.

Verdicts from the pairs (all 54 looked at; sheets 02, 03, 06 and 07 before the
last change to front gables and panes, which does not touch their walls' bands):

| Verdict | Buildings | What still differs |
|---|---|---|
| Close: same colours, materials, opening count and place, roof shape and covering | b089, b097, b189, b198, b238, b313 | pane details; b189 has a hipped roof where the photo shows a low flat edge |
| Recognisable, with differences | b015, b096, b099, b178, b180, b194, b196, b202, b213, b233, b234, b241, b292, b294, b298, b306, b319, b379, b391, b411 | b015: the flat-roofed bay on the right and the lower wing are missing. b099: the arch is narrower than the real one, windows lack their small top panes, dormers are generated. b096: right colour class but darker; the "bibliotek" lettering on the glazing is missing. b196: glazing is not blue, porch roofs are simple. b194: wall higher than in the photo. b202, b213, b241, b306, b411: the front gable is a small gable on the roof, where the real one is a full-height wing with its own ridge. b234, b319: the box dormer is missing. b379: the ground floor behind the parasols is invented. b391, b178: in shade the white reads grey. |
| Poor | b094, b192, b240, b302 | b094: plain white walls, balcony only. b192: the brick part is one render colour. b240, b302: walls in deep shade read near black; colours unverified |

Limits that apply to every wall: depths are generated; pane layout is one
judgement per wall; colours are judged from one sunny photo; a wall facing away
from the game's afternoon sun is much darker than its photo.

### Second pass on the differences (2026-12-28, later)

Added: cross wings whose gable is taken up towards the main ridge, flat-roofed
box dormers (b234, b319), b099's arch at its real width with a window, blue
curtain-wall glazing on b196, the "bibliotek" lettering on the library's glazing
(written as text in the engine's typeface, not a photo), a brick pier and band on
b192, a stronger fill-light term so a white wall in shade reads white, generated
side and back walls taking the described front's frame colour. All nine pair
sheets were looked at after these changes; the last two tweaks (a browner brown
roof tile, a lighter grey-green on b302) were made after that and are not seen.

A building counts as matching only if opening count and place, colours, material
class, roof shape and covering all agree in the pair.

| Verdict | Buildings |
|---|---|
| Matching | b089, b097, b189, b198, b313 |
| Differing | b015, b094, b096, b099, b178, b180, b192, b194, b196, b202, b213, b233, b234, b238, b240, b241, b292, b294, b298, b306, b319, b379, b391, b411 |
| Poor | b302 |

Why the differing ones differ:
- **Cross wings (b202, b213, b241, b306, b411):** in reality the wing is a full
  two-storey volume and the main roof starts lower beside it. The game has one
  eave height per building, taken from the wing, so the wing can only be a gable
  on the roof. It needs a building made of two volumes, which the footprint data
  does not give.
- **b238, b241:** brown tiles were rendering red; changed, not re-checked.
- **b099:** dormer rhythm is generated; windows lack their small top panes.
- **b015:** the flat-roofed bay and the lower wing on the right are not built.
- **b096:** right layout and lettering; the panels are darker than in the photo.
- **b196:** the pyramid porch roofs are simple; upper panes are single blue
  fields.
- **b192:** the brick pier is there but its place and tone are approximate.
- **b194:** the wall stands higher than in the photo.
- **b094, b233, b294, b298, b178, b180, b391, b240, b292, b234, b319, b379:**
  layout and colours agree, but pane layouts and door types are still one
  judgement per wall. Reading each of about 190 windows and 26 doors from its
  photo was not done in this pass.
- **b302 (poor):** one wall is in deep shade in the game and its colour is not
  verified.

## Volumes and per-window layouts (2026-12-28, D-032)

Pairs re-captured into `tests/out/walls_parts/` and all nine sheets looked at.

- Five described buildings are now built as several volumes: b089, b178, b189,
  b306, b313. Eight are held to one volume because the parts looked worse than
  one volume next to the photo: b097 (a false step in its flat roof), b234 (a
  stray slab above the roof), b292 (a grey gable volume in front of the yellow
  front), and b192, b238, b240, b319, b379.
- Pane layout read per window on b015/0, b198/3, b202/3 and b213/3. In the pairs
  b198/3 now shows single, triple, triple, single panes upstairs as in the photo;
  b202/3 shows four casements with top lights; b213/3 its wide upper window.
- The verdict counts are unchanged: 5 matching (b089, b097, b189, b198, b313),
  24 differing, 1 poor (b302). No building moved to matching: the cross wings on
  b202, b213, b241 and b411 are on plain rectangular footprints and are still
  gables on the roof, and panes still render flat grey in the square-on view.

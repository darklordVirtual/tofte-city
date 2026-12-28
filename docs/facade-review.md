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

Annotated so far: 6 walls on 5 buildings. All other photographed walls are still
flat photos.

| Wall | Converted to 3D | Left flat, and why |
|---|---|---|
| b189/12 pharmacy and funeral office | 5 shop panes, 1 door, 2 fascia signs standing off, plant in a pot as a prop | the beam under the fascia; the corrugated band's relief |
| b189/0 red shop row | 3 upper windows, 4 shop panes, 1 door, the porch roof as a canopy on 4 posts, 2 crates as props | the porch roof's photo also stays on the wall behind the canopy; entrance recess at the left end |
| b194/1 Vinmonopolet | 4 upper windows, 2 shop panes, double door, 2 signs standing off | railing and ramp in front (not measurable from one view) |
| b196/2 shops under offices (brought back) | 8 upper windows, 6 shop panes, 2 doors, 1 sign band, 2 A-boards, cafe table with 2 chairs, flower urn | the three glazed pyramid porch roofs (too large to paint out, shape not measurable); masked people inside the window panes remain in the pane photo |
| b099/4 corner building, long front | 5 upper windows, 3 shop panes, 4 doors, the name sign; a painted lamp post is painted out | cornice and string courses; the dormers are generated, not the photographed ones |
| b411/3 hairdresser and bar | 2 upper windows, 2 shop panes, 1 door, the sign; post sign and banner painted out, an A-board stands in | the two gables and the small roof between them |

Brought back by this method: b196/2. Baked for annotation but not annotated yet,
and therefore still out of the game: b188/7 and b188/10 (Kiwi), b196/1 and
b196/3, b161/0 (kiosk), b313/6, b096/3, b298/7, b015/0, b379/1, b189/11
(`NEEDS_ANNOTATION` in `tools/bake_facades.py`).

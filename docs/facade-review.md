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

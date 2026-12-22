# gx_t5_allied_heavy: Allied heavy T5 garage pieces (hull, turret, heavy gun, howitzer)

- Date: 2026-12-22
- Made by: modeller group `gx_t5_allied_heavy`, task garage-t5 (likeness gate, then round 2)
- What: garage-only cosmetic models for the tier 5 Allied heavy slots of the [modular garage](../../specs/modular_garage.md)
  ([ADR 0071](../../decisions/0071-garage-t4-game-design-models.md)). Original scripted game art, no external mesh, no traced or projected photo; no sim, data,
  roster or match change, no existing model file changed.
- Inspiration: the American T30 heavy tank of 1945-47 (hull family shared with the T29). Its photos are eyes-only references and are not in the repository.
- Status: likeness gate and two later critics passed (final 2026-12-22); live in the garage, David's look pending (A72).

| Id / part | Garage slot (Allies) | File |
|---|---|---|
| `gx_al_heavy5` `Hull` + tracks / wheels | hull heavy T5 | `assets/models/tanks/gx_al_heavy5.glb` |
| `gx_al_heavy5` `Turret` | turret heavy T5 | same |
| `gx_al_heavy5` `Gun` (= `Gun_gx_heavy_al5` in the variants glb) | gun heavy T5 | same |
| `Gun_gx_how_al5` (+ `Muzzle_gx_how_al5`) | gun howitzer T5 | `assets/models/tanks/gx_al_heavy5_variants.glb` |

Display names: hull and turret "Titan heavy (game design)", gun "Titan great gun (game design)", howitzer "Titan howitzer (game design)".
The heavy casemate `gx_al_heavy5_cm` belongs to another group ([gx_t5_allied_heavy_cm](../gx_t5_allied_heavy_cm/README.md)).

## Tier step T4 -> T5

| | T4 `gx_al_heavy4` | T5 |
|---|---|---|
| hull | wide upper hull, skirts over the track tops, stepped engine deck | narrow cast bow between two bare tracks, flat fenders with a deep lip, deck nearly level with them, 8 dished wheels with a wider first gap, raised idler |
| turret | box with ears and a rear bin | long cast turret, rounded nose, flat rear face, roof climbing to the rear |
| heavy gun | thin tube, big double-baffle brake | much thicker tube, compact oval muzzle with one port a side |
| howitzer | box brake, cradle housing on top | very fat stepped tube, long sleeve, twin recoil cylinders on top, flared open muzzle; no brake, no housing |

## Hull redesign: method and how far it can be trusted

The hull of the chosen illustration was rejected, so nothing of it was used, nor of `gx_al_heavy4`. The hull is measured from photographs: four camera
positions and focal lengths were solved together with about 30 shared hull dimensions (least squares over wheel outlines, fender lines, bow corners). The model
was then rendered through the same cameras and laid over the photos.

- Overall width 3.80 m, length 7.6 m and wheel radius 0.33 m went into the solve as weak constraints. Agreement with them proves nothing.
- Landmarks of the final model against the photos: the 16 that also served the camera solve are off by 3.3 cm (median, largest 8.6 cm). The 17 others are off by
  5.3 cm (median, largest 13.2 cm). Several of those parts were moved towards the photos during the work, so this is a consistency check, not an accuracy proof.
- The photos show different vehicles (prototype, T30, T30E1, T29). No true side photo of a T30 was available: side view and running gear follow a T29.
- Ring position, overall height and gun-forward length come from published sizes.

| Proportion | Photo | Model |
|---|---|---|
| Hull tub / overall width | 0.52 | 0.53 |
| One track / overall width | 0.18 | 0.19 |
| Deck above the fenders / overall width | 0.82 | 0.82 |
| Fender top / overall height (photo height / published 3.20 m) | 0.45 | 0.46 |
| Fender lip depth / fender height | 0.21 | 0.21 |
| Chin to deck lip / overall height (as above) | 0.23 | 0.24 |
| Chin / fender top height | 0.60 | 0.60 |
| Road wheel diameter / wheelbase | 0.12 | 0.12 |
| First wheel gap / other gaps | 1.23 | 1.23 |
| Turret casting / hull length | 0.50-0.53 | 0.50 |
| Turret / overall width | 0.67-0.71 | 0.67 |
| Muzzle width / height | 1.35 | 1.39 |
| Gun forward / hull length (published sizes) | 1.43 | 1.43 |

Sizes (m, y forward of the hull centre): hull 7.60 x 3.80, turret roof 2.55-2.95, cupola 3.18 high; chin y 3.66 z 0.87; glacis 37 deg above the horizontal; fender top
z 1.45, lip to 1.15; road wheels y 2.78, 1.86, then every 0.75; idler y 3.38 z 0.86; turret ring (0, 0.68, 1.67); trunnion y 1.64, gun axis z 2.30; muzzles y 7.10
(heavy gun) and 4.98 (howitzer).

## Designed parts and exceptions

- The howitzer is an arcade invention; both guns are cosmetic outer shapes only.
- Tail plate with doors, pintle and tow eyes: no reference shows it, designed.
- Return rollers (7) and sprocket detail: estimated.
- Gun tube about 20 % thicker than on the photos so that it reads at the game camera (declared exaggeration).
- Travel lock lower than the real one, so the reversed gun rests in it.
- Bow machine-gun ball: only the prototype's front photo shows it. The machine gun on the roof post: only on the T29 photo.
- Round cover on the right rear of the turret roof: seen on the photos, use unknown.
- Stars and the number 27 are invented.

## Sources

| Photo | Author | Licence |
|---|---|---|
| [Prototype T30 at the Aberdeen Proving Ground](https://commons.wikimedia.org/wiki/File:Prototype_T30_at_the_Aberdeen_Proving_Ground.webp) | U.S. Army Armor & Cavalry Collection | CC0 |
| [T30E1 at the Aberdeen Proving Ground](https://commons.wikimedia.org/wiki/File:T30E1_heavy_tank_at_the_Aberdeen_Proving_Ground.webp) | U.S. Army Armor & Cavalry Collection | CC0 |
| [T30 in the travel position](https://commons.wikimedia.org/wiki/File:Heavy_tank_T30_is_in_the_travel_position.jpg) | U.S. Army Armor & Cavalry Collection | CC0 |
| [T29](https://commons.wikimedia.org/wiki/File:AD1116719-190-T29.jpg) | US Army | Public domain |
| [T30 No. 5, Fort Knox, 1948](https://commons.wikimedia.org/wiki/File:T30_No.5_during_mobility_trials,_Fort_Knox,_1948.jpg) | U.S. Army Armor & Cavalry Collection | CC0 |
| [T30, Aberdeen, 1947](https://commons.wikimedia.org/wiki/File:T30_Heavy_Tank_in_Aberdeen_1947.jpg) | United States | Public domain |

## Rebuild

```bash
python3 assets/source/tanks/gen_gx_t5_allied_heavy.py      # writes specs/gx_al_heavy5.json and gx_al_heavy5_variants.json
B="blender -b --factory-startup -P assets/source/tanks/build_gx_t5_allied_heavy.py -- --spec assets/source/tanks/specs/gx_al_heavy5.json"
$B --out assets/models/tanks/gx_al_heavy5.glb
$B --variants assets/source/tanks/specs/gx_al_heavy5_variants.json --out assets/models/tanks/gx_al_heavy5_variants.glb
blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank gx_al_heavy5 --device CUDA --gpu-lock --gpu-min-free-mib 4096
tools/tank_texture_imports.sh gx_al_heavy5 && godot --headless --path . --import
```

`build_gx_t5_allied_heavy.py` is a thin module over `build_m24.py` / `build_stuart.py` (both unchanged): own track, wheels and turret check.
Bake config: `assets/source/tanks/bake/gx_al_heavy5.json` (unified garage olive; `edge_angle_deg` 38 keeps wear off the facet lines of the castings).

## Checks

All on the final baked files.

| Check | Result |
|---|---|
| Builder CHECK lines | all `ok` (the data file warning is expected for a garage-only id) |
| Two builds, base and variants | byte-identical |
| Triangles (baked) | base **16,636**: Hull 5,308, Turret 2,184, Gun 904, tracks 2 x 1,656, wheels 2 x 2,464; howitzer 1,254 |
| Bake | 2048 atlas, about 107 px/m; exit 0, no out-of-memory line, health check `ok`; tool `texture_bake.py` sha256 `65aa1935...`; peak VRAM 1,212 MiB |
| `check_loose_parts.py` | exit 0: no hanging part, track part or gear piece, 0 NEAR; 4 END warnings, all allowed kinds (two exhaust tips, both ends of the roof machine gun) |
| Track parts on the belt (signed mesh distance) | 145 raised parts per track, all rooted in the belt, none standing off at the bends |
| `check_bake_uv.py`, base and variants | OK, 0 solid faces off (Turret: 32 of 668 thin triangles off, inside the tool's limit) |
| `check_textures.gd` | 0 failures, 16.0 MB VRAM (21.3 MB with the camo albedo) |
| `check_weathering.gd` mean alpha | Hull 0.79, Turret 0.94, Gun 0.96, tracks 0.31, wheels 0.64 |
| `check_attached.py` (all parts and markings) | 0 FAIL, 0 FREE, 16 WARN (all "overhang", 0 mm gap; largest: tail door hinges 35 cm2, sunk 5 mm, where the check's inward ray misses the thin plate they sit in), 28 declared stand-offs, markings 4 of 4 ok (counts include the base copies in the variants glb) |
| Olive (albedo median, sRGB) | (73, 67, 37) hue 50; `m4_75` (77, 71, 40) hue 50 |
| Garage assembly (`GarageBuilder` + `GarageFit`, measures of the seam test, T0-T5) | 69 builds, 0 failures: hull with 11 turrets, turret on 11 hulls, 19 guns on the turret, both guns on older turrets and 8 casemates; nothing capped |

## Critique log

- **Likeness gate** (critic, 2026-12-22): pass with fixes; hull identity confirmed, David's objection resolved. All 8 fix-now items applied: low pillow-shaped rear covers
  (outer wall 9 cm); flatter turret sides with a broad flat rear face; closed bow sides with flat lamp plates; oval muzzle with a through port; turret front about
  10 cm lower; upright proud bow MG ring with a full ball; stowage box ahead of the round port; thin close-set track connectors. Backlog items also done: rounded front lip
  corner, lower and wider roof cover, travel-lock joints, engine doors with a dark centre strip, split tyres, sprocket 7 cm further back.
- **Round 2** (modeller): howitzer, markings, detail, attachment fixes (34 parts and 1 marking failed before), bake. Lessons of other groups applied: no wear inside castings,
  mantlets reach further into the turret, collars deep in the mantlet. Closed after the loose-parts check: travel-lock post, both spare-shoe straps, bow cable, idler
  arm. Track: belt points now follow the bends and joint parts sit on the curve (before, 46 of 145 parts per track stood off by up to 3.9 cm).
- **Critic round 2** (2026-12-22): tank identity and style yes, David's objection resolved, howitzer ready; small geometry round. Fixed: inner legs of both lamp guards
  stand on the lamp plates (front) and in the glacis (rear); the right fender cable lies on the fender, front end in the bow, rear end in its eye; the 14 suspension arms and
  the 2 idler arms are now swing arms rooted in the hull wall and flanged through the wheel discs; tail doors, their hinges and the spare shoes sunk 5-7 mm. Found by measuring
  both ends of all bent rods and closed too: travel-lock spokes, turret front hooks, outer lamp-guard legs, bow cable ends. Belt flats re-spaced to stay on the shoes' curve.
  A 5 cm slab inside the tub gives the tail plate thickness behind the doors. Paint: darker bore, no rust over the glass (vision blocks, lamps), dark arms between track and bow. Left as S4: travel lock a little low, turret roof front and cupola
  a few cm off the T30E1 photo, faceted wheels.

## Known limits

- The bore is a flat dark disc with a worn rim: paint is near-black, but it still reflects some sky, so it looks dark grey; black needs a recessed bore.
- 16.6k triangles: under the 17k ceiling, over the 15k target; the exposed chevron track and 18 dished wheels take half of them.
- Wheels have 16 segments: their outline is faceted close up.
- The garage never elevates guns: no clearance table.

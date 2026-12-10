# sdkfz251_9
- Date: 2026-12-10
- Made by: modeller (German side) for task wave-models (ADR 0063, light siege slot)
- What: Sd.Kfz. 251/9 Ausf. D "Stummel", late version, 7.5 cm KwK 37 L/24 in the raised Aufbau
- Source / licence: own scripted geometry (`assets/source/units/wave2_de.py`, `specs/sdkfz251_9.json`), project palette,
  baked in group `units_de2`. Drawings and photos are proportion references only, not shipped.
- Status: round 1, pending critic and David

## Variant modelled and why
Late 251/9 Ausf. D (1944-45): the gun in a self-contained raised mount ("Aufbau") on the front of the fighting
compartment, offset to the right, as on the Munster vehicle (Commons photos), the US-owned restored vehicle
(photo_stummel, CC BY 4.0) and sheet 69992 (front view: gun right of centre). The early Ausf. C mount (sheets
72581 / 72583, gun through the cut roof) is not used.

## References
`/data/art/cache/wave_models/sdkfz251_9/`; list in `/data/art/cache/wave_models/SOURCES_de.md`.

## Scale check
Sheet 69992 side view (front at right) at 54.5 px/m from the length 5.80 m; front wheel r 0.42 m (spec 0.425). Small
preview (500 px for two views), art-scale. Munster plate: 5.98 x 2.01 x 2.07 m (2.07 m = 0.32 m over the 1.75 m 251/1).

## Measured dimensions (model)
| Item | Value |
|---|---|
| Chassis | sdkfz251_1 spec numbers (5.82 x 2.11 m) |
| Height (Aufbau roof / gun box top) | 2.03 m / 2.13 m (Munster 2.07) |
| Gun pivot (traverse) | x +0.25 (right; round 1 0.30), y +0.40, z 1.84 |
| Muzzle at rest | x +0.25, y +1.28, z 1.84 (sheet muzzle y +1.28) |
| Aufbau | round 2: closed box, front plate y 0.62, roof (z 2.0) back to y -0.40, sloped rear plate to the rim at y -0.58; gun box 0.50 x 0.45 x 0.62 m |

## Drawing vs data
Data muzzle_height 2.0 / offset 1.2; model 1.84 / 1.28 (x +0.25 lateral offset, not simulated). Data shape 6.0 x
2.15 x 2.2; model 5.82 x 2.11 x 2.05. Proposal: muzzle_height 1.84 (or keep), footprint_m [2.1, 5.8].

## Overlay
Side p50 1.8 / p95 14.1 cm: the Aufbau and gun stand ~0.15 m higher than the small sheet draws them, deliberately
(photos and the published 2.07 m height); the rest is the shared 251 chassis. The sheet's front view is too small to
register and is not used.

## Designed / simplified parts
- Round 2: the Aufbau roof is one flat plate (the photos show a closed box; its exact roof plates and hatches are not
  readable), with a cut-out on the right for the traversing gun box; Dunkelgelb (`base_plain`) for the far read. The
  team plate lies flat on its left half (0.44 x 0.34 m at z 2.036).
- Gun box 0.50 x 0.45 x 0.62 m Dunkelgelb, tube dark and thickened (r 0.082, sleeve 0.125; real ~0.055); gun offset
  0.25 m right (photos ~0.3) so the box clears the right cheek at +-45 deg.

## Clearance
Data arc 90 (+-45) in 5 deg steps: no overlap, also after the round 2 roof and gun box (round 1 fixed a mantlet-vs-left-plate clip at +35..+45 deg by widening
the gun notch to x -0.10 and lowering its plate to 1.66 m).

## Triangles
Live 7,832 (Body 2,404, Gun 384, wheels 2 x 1,780, tracks 2 x 720, marker 44); Wreck 2,640.

## Known gaps
The Aufbau's internal gun cradle, ammunition racks and the rear MG are not modelled; the vision flap is a block.
Round 2 closed the Aufbau (photo_stummel / Munster). Paint: `units_de2_body` / `units_de2_super_body`.

## Critique log
- Round 1 (2026-12-10): submitted.
- Round 2 (critic R1: fix round, S3 open Aufbau / far merge, S3 gun box too small and dark): closed Aufbau with a
  Dunkelgelb roof over the full bay width from the front plate back to y -0.40, sloped rear plate; the roof leaves a
  cut-out on the right for the gun box (clear +-45 deg, scripted). Gun box 0.50 x 0.45 x 0.62 m Dunkelgelb (photo ~0.55,
  5 cm narrower and the gun 5 cm further left so it clears the right cheek at +-45), dark tube. Team plate flat on the
  roof's left half (0.44 x 0.34 m at z 2.036). Live 7,920 tris. Far zoom heading 0: the roof is a pale block (L 150-178)
  over the front of the bay, the dark bay visibly shorter than on the 251/22 and 251/17.

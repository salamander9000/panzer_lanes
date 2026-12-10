# sdkfz251_17
- Date: 2026-12-10
- Made by: modeller (German side) for task wave-models (ADR 0063, autocannon slot)
- What: Sd.Kfz. 251/17 Ausf. D with the 2 cm Flak 38 on the raised mount with the small box shield
- Source / licence: own scripted geometry (`assets/source/units/wave2_de.py`, `specs/sdkfz251_17.json`), project palette,
  baked in group `units_de2`. Drawings and photos are proportion references only, not shipped.
- Status: round 1, pending critic and David

## Variant modelled and why
The 251/17 Ausf. D of 1944/45 as drawn on the-blueprints 72573 / 72574 and seen in the US ETO Report 166 photo: Flak 38
on a raised pedestal in the middle of the open bay, small three-sided shield (sloped front plate, side plates, open top
and rear) standing above the bay rim. Chosen because two sheets and one wartime photo agree on it. The rear MG 34 of the
drawing is left off (clear 360 deg traverse; no MG read on the autocannon slot).

## References
`/data/art/cache/wave_models/sdkfz251_17/` (72573.jpg, 72574.jpg, eto166.png public domain); list in
`/data/art/cache/wave_models/SOURCES_de.md`.

## Scale check
Sheet 72574 side view at 84.8 px/m (the same series and scale as the 251_1 sheet 72568): length 5.80 m, front wheel
r 0.39-0.42 m, bay rim 1.65 m (251_1 spec 1.67). Art-scale preview.

## Measured dimensions (model)
| Item | Value |
|---|---|
| Chassis | sdkfz251_1 spec numbers via `h.halftrack(weapon=False)` (5.82 x 2.11 m) |
| Height (barrel tip / shield top) | 2.35 m / 2.12 m (sheet shield 1.99; round 2 game exception) |
| Traverse centre (Gun node) | x 0, y -0.41 (sheet top view); node origin at the elevated muzzle height z 2.279 |
| Trunnion / level gun axis | 1.82 m (sheet); rest elevation 13 deg (round 2) |
| Muzzle at rest | y +1.578, z 2.279 (level on the sheet: y +1.63, z 1.82) |
| Shield | round 2: 1.05 m wide at the rim, 0.82 m at the top, 0.73 m long, 0.45 m above the rim, plates 0.07 m (sheet 0.91 / 0.67 / 0.33) |

## Drawing vs data
Data muzzle_height 2.0 / offset 1.5; model (round 2, elevated) 2.28 / 1.58. Data shape 6.0 x 2.15 x 2.15; model 5.82 x 2.11 x
2.00. Proposal: muzzle_height 2.28, muzzle_offset 1.58 (or keep the slot value); footprint_m [2.1, 5.8].

## Overlay
`overlay_wave2_de.py` (scratch r1/overlay): side p50 1.2 / p95 7.1 cm, top 5.9 / 24.8 cm, front 3.5 / 9.4 cm. The top
and front differences are the shared 251 chassis (its art-scale spec from sheet 72568: the rear and fenders of this
sheet's top view sit ~10-20 cm shorter) and the left-off rear MG; the Flak, shield and gun axis follow the side view.

## Designed / game-camera exceptions
- Barrel thickened to r 0.052 / flash hider 0.074 (real ~0.022) and dark.
- Round 2: shield, carriage, turntable and a raised platform deck (r 0.45 m, level with the rim; the sheet's platform)
  Dunkelgelb; shield enlarged to 1.05 m x 0.45 m over the rim with 0.07 m plates; built-in rest elevation 13 deg
  (the game only yaws the Gun: node origin on the traverse axis at the muzzle height); bare-metal flash-hider tip 0.15 m.

## Clearance
360 deg in 5 deg steps: only the constant turntable-on-platform contact (32 tri pairs at every yaw).

## Triangles
Live 7,972 (Body 2,240, Gun 688, wheels 2 x 1,780, tracks 2 x 720, marker 44); Wreck 2,624 (shared 251 wreck + bent
barrel).

## Team plate
As the 251_1: [-0.43, 0.44, 1.679], 0.50 x 0.36 m on the cab roof plate; the Flak barrel passes 0.14 m above it.

## Known gaps
Rear MG 34 left off; magazine, sight and seats simplified; no ammunition racks in the bay.

## Critique log
- Round 1 (2026-12-10): submitted.
- Round 2 (critic R1 `critic_round1.md`: fix round, S3 far-zoom merge with 251/22 / 251/9, S3 h90 / h270 gun line):
  Dunkelgelb shield + carriage + turntable + platform deck, shield 1.05 m wide / 0.45 m over the rim / 0.07 m plates,
  rest elevation 13 deg, pale flash-hider tip. Live 7,952 tris (Gun 632, Body 2,276). Clearance 360 deg: constant
  turntable contact only. Measured on the native far-zoom crop at heading 0: the mount area is ~120-140 L against the
  bay floor ~100-110 (+15-30 %), about 4 x 5 px; the open-topped shield shows mostly its shaded inside from above, so the
  "pale square" is weaker than the 251/9 roof (150-178). From the side (h90 / h270) the cocked barrel and the taller
  shield read. Super paint repaints the shield Olivgruen (shared recipe). Left: rear MG (backlog).

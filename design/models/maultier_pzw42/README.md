# maultier_pzw42
- Date: 2026-12-10
- Made by: modeller (German side) for task wave-models (ADR 0063, heavy siege slot)
- What: 15 cm Panzerwerfer 42 (Zehnling) auf Selbstfahrlafette Sd.Kfz. 4/1 "Maultier"
- Source / licence: own scripted geometry (`assets/source/units/wave2_de.py`, `specs/maultier_pzw42.json`), project
  palette, baked in group `units_de2`. Drawings and photos are proportion references only, not shipped.
- Status: round 1, pending critic and David

## Variant modelled and why
The armoured Opel Maultier with the 10-tube launcher (2 rows of 5) on the roof traverse ring: angular armoured bonnet with
the louvred radiator plate, high driver's cab, lower rear body with three stowage bins per side, Blitz front wheels and
the Maultier track unit (four large road wheels on two bogies, front sprocket, rear idler). Sheet the-blueprints 79981
(4 views with a 2 m scale bar), photos Kubinka, Saumur, a third museum vehicle.

## References
`/data/art/cache/wave_models/maultier_pzw42/`; list in `/data/art/cache/wave_models/SOURCES_de.md`.

## Scale check
Sheet 79981 scale bar 2 m = 156.5 px -> 78.2 px/m. Length 6.07 m (published 6.00), width over the body 2.20 m (2.20),
cab roof 2.05 m, front wheel r 0.47 m (Blitz 0.49), launcher 0.92 m wide.

## Measured dimensions (model)
| Item | Value |
|---|---|
| Length / width | 6.03 m / 2.22 m (bins) |
| Height: cab roof / launcher top (rest pose) | 2.06 m / 2.68 m (2.48 with the tubes level) |
| Launcher traverse axis | x 0, y -1.65 (top view turntable centre), ring r 0.60 on the 1.70 m roof |
| Gun node origin | on the traverse axis at the height of the mouth centre: (0, -1.65, 2.507) |
| Muzzle (centre of the 10 mouths) at rest | y -0.98, z 2.51 |

## Drawing vs data
Data muzzle_height 2.2 / offset +1.0 forward; model 2.51 / -0.98 (the launcher sits behind the hull centre; the mouths
of the forward-pointing launcher are 0.98 m behind the origin). Data shape 6.5 x 2.2 x 2.5; model 6.03 x 2.22 x 2.68.
Proposal: muzzle_height 2.5, muzzle_offset -0.98 (or keep; the rocket spawn point would sit ~2 m ahead of the
launcher), shape length 6.0, footprint_m [2.2, 6.0]. If `recoil_m` applies to units, the launcher node slides back:
propose 0 for this slot.

## Designed parts / game exceptions
- Rest pose: the launcher points forward and is elevated 15 deg (the real mount traversed 270 deg and travelled
  pointing rearward, level). The game only yaws the Gun, so the elevation is built into the node; its origin sits on
  the vertical traverse axis at the mouth-centre height so the Muzzle lies on its local axis.
- Tubes Olivgruen with dark band frames and black mouths so the 10 tubes read from above.
The overlay covers body, running gear and the launcher position; not the elevated pose.

## Overlay
Side p50 1.3 / p95 7.7 cm, top 3.8 / 11.5 cm, front 2.6 / 5.1 cm (the launcher pose and the omitted roof MG and
antennas are the outliers).

## Clearance
Data arc 120 (+-60) in 5 deg steps: only the constant pedestal / turntable contact (66 tri pairs at every yaw).

## Triangles
Live 7,788 (Body 2,244, Gun 1,140, wheels 2 x 1,452, tracks 2 x 728, marker 44); Wreck 2,220 (shared half-track
wreck + the toppled tube bundle).

## Team plate
(0, -0.50, 1.739), 0.50 x 0.36 m on the roof hatches between the cab and the launcher ring.

## Known gaps
Rivets, roof MG 34, antennas, bogie springs and return rollers not modelled; road wheels are the plain disc type of
the 251 builder.

## Critique log
- Round 1 (2026-12-10): submitted.
- Critic round 1: ready for David. Backlog S4: plain disc road wheels (drawing: spoked on bogies), roof MG / antennas;
  taste: super-paint patch scale. Round 2: geometry unchanged (builder SHA identical); rebaked with the group.

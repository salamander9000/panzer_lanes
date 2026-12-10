# kubelwagen
- Date: 2026-12-10
- Made by: modeller (German side) for task wave-models (ADR 0063, fast slot)
- What: VW Kübelwagen Typ 82 with an MG 34 on a pintle post
- Source / licence: own scripted geometry (`assets/source/units/wave2_de.py`, `specs/kubelwagen.json`), project palette,
  baked in group `units_de2`. Drawings and photos are proportion references only, not shipped.
- Status: round 1, pending critic and David

## Look at these first
Critic pack (scratch): `/data/art/work/panzer_lanes/wave_models/de/r1/INDEX.md`. Model-only renders here after approval.

## Variant modelled and why
Typ 82 Kübelwagen (1940-45 production), open, windscreen folded forward onto the bonnet (kept low so the MG reads),
canvas top folded on the engine deck, spare wheel on the bonnet lid. MG 34 on a post between the front seats: a field
fit (designed, below). Must read as a small open car with an MG, not as the Sd.Kfz. 222 armoured car.

## References
`/data/art/cache/wave_models/kubelwagen/`, list with URL / author / licence in `/data/art/cache/wave_models/SOURCES_de.md`:
the-blueprints 71569 (4-view, main), 3004 / 25918 / 1173 (side checks), Commons photos (Pietsch, Joshbaumgartner,
HGM Wien; CC BY-SA 4.0).

## Scale check
Sheet 71569 side view scaled from the published wheelbase 2.40 m = 121.7 px/m. Then: length drawn 3.71 m (published
3.74), width over the fenders (top view) 1.56 m (1.60), wheel radius 0.33 m (5.25-16 tyre 0.345). Art-scale preview.

## Measured dimensions (model)
| Item | Value |
|---|---|
| Length over bumpers | 3.81 m (footprint 3.74 + bumpers) |
| Width over fenders | 1.64 m |
| Height: body / with MG | 1.00 m / 1.475 m |
| Wheelbase / track | 2.40 m / 1.37 m |
| Pintle (Turret pivot) | x 0, y +0.20, z 1.30 |
| Gun pivot (MG axis) | z 1.42 |
| Muzzle at rest | y +1.30, z 1.42 (round 2) |

## Drawing vs data
`data/units/kubelwagen.json`: shape 3.5 x 1.6 x 1.7, muzzle_height 1.5, muzzle_offset 0.9. Model: 3.74 x 1.60 x 1.48,
muzzle 1.42 / 1.30. Proposal: shape length 3.74, height 1.5 (MG top); muzzle 1.42 / 1.30 if the
orchestrator wants the model point; footprint_m [1.6, 3.74].

## Designed parts
- Pintle post (r 0.032 m) from the floor between the front seats, swivel head (Turret, yaw 360), fork. Borrowed from
  the period MG 34 pintle / Dreifuss-post field fits; no single drawing.
- MG 34 with the 50-round belt drum on the left, receiver, butt, bipod folded. Jacket thickened to r 0.040 (real ~0.025)
  and dark (`steel_dark` / black) for the read.
- Folded canvas top as a simple bundle with straps (the drawing's folded top stack), carries the team plate
  (0.56 x 0.34 m, the largest flat the car offers).
The overlay covers the body, wheels, fenders, spare wheel and folded top; not the MG fit.

## Clearance
Traverse 360 in 5 deg steps (`tools/clearance.py`, scratch): only the constant contact of the swivel sleeve on the post
(20 tri pairs at every yaw), no yaw-dependent overlap. No elevation in the game view.

## Triangles
Live 5,722 (Body 3,422, Turret 124, Gun 260, wheels 2 x 936, marker 44); Wreck 872 (shared car wreck + the
toppled post).

## Paint and readability
Dunkelgelb with the builder's ger_late patches (baked `units_de2`), canvas `british_green` as the Opel Blitz canvas,
seats `wood_dark`, MG dark. Super paint = `units_de2_super` (Olivgruen base + Rotbraun / Dunkelgelb patches).

## Known gaps
No doors modelled open, no tool rack, no Notek, steering wheel simplified; MG thicker than real; the folded-top bundle
is a box. Mud band of `units_de` (mud to 1.0 m) covers the whole low body (taste).

## Rebuild
```bash
/data/hotf/tools/blender.sh -b --factory-startup --python-exit-code 1 -P assets/source/units/build_units.py -- \
    --only kubelwagen,sdkfz251_17,sdkfz251_9,maultier_pzw42 --out <scratch>
# then the group bake units_de2 + units_de2_super (assets/source/units/README.md), write_imports.py units_de2 units_de2_super
```

## Critique log
- Round 1 (2026-12-10): submitted.
- Critic round 1: ready for David. Backlog S4: MG hard to see from above (dark over the dark cockpit), folded top reads
  as a crate; taste: mud band.
- Round 2 (orchestrator: the cheap S4 only): MG barrel lengthened, muzzle y +1.00 -> +1.30 so it shows over the pale
  bonnet (exaggeration ~0.3 m, `_doc_mg`). Rebaked with the group; triangles unchanged (5,722). Folded top left as is.

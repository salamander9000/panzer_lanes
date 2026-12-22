# jagdpanther
- Date: 2026-12-03 (round 3)
- Made by: modeller for tier3-tanks
- What: Jagdpanther (Sd.Kfz. 173, late production; tier 3 German TD, casemate, 8.8 cm PaK 43/3 L/71) as a conversion
  in `assets/models/tanks/jagdpanther_variants.glb` (ADR 0037 / 0038): `Hull_jagdpanther`, `Turret_jagdpanther` (the gun
  mount, origin on the traverse pivot), `Gun_pak43_3_l71_jagdpanther` (+ `Muzzle_pak43_3_l71`); running gear and tracks
  are the former Panther's (`jagdpanther.glb`, same chassis; until 2026-12-22 that file was `panther.glb` and also the
  game's Panther: [chassis_former_panther](chassis_former_panther/README.md), now the Jagdpanther's base only)
- Source / licence: own work; references linked only, never committed
- Status: critic-expert round 2 (final bar): ready for David; round 3 polish (no critic) done, ready for the bake

## Look at these first (model only)

1. `game_view_default.png` / `game_view_far.png`: Godot game camera (assembled loadout, duel light, Xvfb), 103 / 154.5 m,
   headings 0 / 35 / 90 / 150 / 180 / 270 / 320, native px. `team_plate.png`: the plate proposal on the casemate roof.
2. `closeup_front34.png`, `closeup_front.png`, `closeup_mantlet.png`, `closeup_rear34.png`, `closeup_side.png`, `closeup_top.png` (Blender approval light, weathering
   preview); `poses.png` (gun arc 11 left / +14, 11 right / -8, front -8, side).
3. `compare_photos.png` (the model at four museum photo angles; the side-by-side stays local), `lineup_game.png` (Godot
   game camera: Panther, Jagdpanther, Jagdpanzer IV, Tiger I at one scale, default / far), `lineup.png` (Blender, round 1),
   `blueprint_ortho.png`. `closeup_side.png` / `closeup_top.png` are orthographic and show the whole gun and brake.

## Variant modelled and why

Late production as the Bovington vehicle (G2-type in museum usage): the bolted "Topfblende" pot mantlet (no Saukopf),
the two-piece PaK 43/3 barrel with the double-baffle brake, no Zimmerit, no Schürzen fitted (the rails are on the
sponsons), Panther G chassis and engine deck. The 79940 sheet draws the same late mantlet (and Schürzen, left off: the
data has no Jagdpanther kit; Bovington has none). Saumur "123" is an early G1 (Saukopf): used for the hull only.

## References

All in `/data/art/cache/jagdpanther/` (outside git), list in `sources.md`. Proportions and shapes only.

- **Primary drawing**: `blueprints/tb_79940.png`, the-blueprints.com 79940 "Sd.Kfz. 173 Jagdpanther" 4-view, 3286 x
  3201 px, Dr Dan Saranga; author and licence unknown, check. Views: `/data/art/work/panzer_lanes/jagdpanther/tools/views.py`
  (`blueprints/views/views.json`, 332 px/m).
- **Second drawing**: `blueprints/tb_75352.png` (the-blueprints.com 75352 "Sd.Kfz. 173 Jagdpanther 1944", 1638 x 1996,
  Saranga, unknown, check): gun length cross-check. `tb_38740.png`, `tb_41102.png`: not used.
- **Photos** (Wikimedia Commons): Bovington: Morio front-right / rear-left / rear-right (CC BY-SA 4.0), Simon Q x4 (CC BY
  2.0), Paul Hermans (CC BY-SA 4.0), Alan Wilson "411" (CC BY-SA 2.0); Munster (Darkone, CC BY-SA 2.5) x3; IWM London
  front (ReiAbreu, CC BY 3.0); Saumur "123" (Alan Wilson, CC BY-SA 2.0); Thun (Chlempi, CC BY-SA 2.5); Koblenz
  (Joshua06, CC BY-SA 4.0).

## Scale check

The conversion must sit on the Panther model's chassis, so the sheet is registered on it: road-wheel stations 1..8 at
side x 1349 .. 2655 (pitch 186.6 px = the model's 0.562 m -> 332 px/m), front view track outer faces 1073 px = 3.27 m ->
328 px/m, rear 1088 px -> 333. The sheet's own 1 m bar reads 353 px/m and disagrees with all three (6 %): not used.
Heights from the drawn track bottom (y 975): casemate deck h 1.94 against the Panther's 1.93. Sheet faults found: its
side-view rear hull is ~0.3 m short of its own top view and of the Panther sheet (the Panther hull rear is kept), and
its gun is 0.14 m shorter than on sheet 75352.

## Measured dimensions (casemate, MODEL_GUIDE section 3)

Metres, y forward of the hull centre (the Panther origin), h above the ground.

| Item | Value | Data key | Notes |
|---|---|---|---|
| Hull length overall | 6.64 | `shape.hull.length_m` | the Panther's (track front 3.32 .. rear plate -3.314); exhausts / rear boxes outside |
| Width | 3.29 | `shape.hull.width_m` | sponson lower edges, as the Panther |
| Casemate roof | 2.67 (rear edge), 2.49 at the front edge | `shape.hull.height_m` | side 90 / 148 px; roof rises 5 deg rearward; hatches to 2.72 (published 2.715) |
| Front: lean starts / inset at the roof | 1.0 / 2.31 | `front_inset_from_m`, `front_top_inset_m` | the glacis plane (54 deg) from the nose h 1.04 to the roof front edge y 1.26 h 2.49, extrapolated to h 2.67 |
| Rear: lean starts / inset at the roof | 1.93 / 2.55 | `rear_inset_from_m`, `rear_top_inset_m` | casemate rear plate 36 deg from the roof rear edge y -0.77 to the deck y -1.30; the line leaves an air wedge over the deck (a step cannot be represented) |
| Casemate side lean; roof half-widths | 29.7 deg; 0.99 front / 0.87 rear | none | top view 1326 / 1984 px; one plate from the sponson floor to the roof (data 50 @ 30) |
| Gun mount pivot (traverse, = trunnion) | x +0.09, y 1.70, h 2.05 | Turret_ origin | gun axis side 294 px (data fire height 1.96); the glacis meets the axis at y 1.86. Lateral +0.09 (79940 top 0.08, front 0.10-0.12; IWM front photo): **modelled, not simulated** (the sim puts the casemate muzzle on the centre line, as StuG / Jagdpanzer IV) |
| Hull centre -> muzzle | 6.26 | configuration `gun_88` `shape.muzzle.barrel_length_m` | round 2 (orchestrator: published lengths win when they agree): Jagdpanther 9.87 vs Panther G 8.86 m overall on one chassis = +1.01 m over the Panther model's muzzle 5.25. The sheets give 5.99 (79940) / 6.13 (75352); the front tube is 0.27 m longer than drawn |
| Mantlet collar | 1.10 wide, h 1.55 .. 2.51 (1.64 m along the glacis, 1.33 in plan), 0.13 proud at the top, 0.27 at the lower lip | none | 79940 front / top views, Bovington |
| Pot (mantlet block) | 0.71 wide, h 1.81 .. 2.51, tapering in plan to 0.45 at the sleeve y 2.36 | none | rounded rectangle, corner r 0.11-0.14 |
| Muzzle height | 2.05 | `shape.muzzle.height_m` | |
| Gun arc | +-11 deg | `turret.gun_arc_deg` 11 | data / sources (11 left, 11 right); the pot clears its collar at the extremes |
| Elevation | +14 / -8 | gun file | |

## Data proposal

`assets/source/tanks/specs/jagdpanther_variants.json` key `data_proposal_jagdpanther.tank` (also written as the provisional
tank file `/data/art/work/panzer_lanes/jagdpanther/jagdpanther_data.json`):

```json
"shape": {"hull": {"length_m": 6.64, "width_m": 3.29, "height_m": 2.67, "front_inset_from_m": 1.0, "front_top_inset_m": 2.31,
                   "rear_inset_from_m": 1.93, "rear_top_inset_m": 2.55},
          "muzzle": {"barrel_length_m": 6.26, "height_m": 2.05}}
```
plus configuration `gun_88`: `"model": {"hull": "jagdpanther", "turret": "jagdpanther"}` and the same `shape.muzzle`.
The gun sits 0.09 m right of the centre line in the model; the data has no key for it (not simulated).
`turret.casemate` true and `gun_arc_deg` 11 stay as in the data. No `shape.turret` (casemate).

## Method as applied

Same method as the Panther (ADR 0017): views cut and registered on the Panther chassis -> measurements above -> the
`hulls` / `turrets` / `mount_guns` blocks in `specs/jagdpanther_variants.json`, generated by the scratch
`/data/art/work/panzer_lanes/jagdpanther/tools/make_jp.py` (the JSON is the source of truth) -> `build_jagdpanther.py`
(`build_variants` hands them to `build_pz4g.build_conversions` and finalizes them with the Panther's parts). The hull
is the Panther hull minus its sponsons and roof fittings plus: the casemate (one convex: front = the glacis plane, 29.7
deg sides, sloped roof, 36 deg rear), the engine-deck sponsons at the casemate lean, the raised mantlet collar on the
glacis, the high bow MG ball, the driver's slot, headlight, travel-lock base plate, roof hatches / periscopes / sight hood
from the top view, the casemate rear hatch, rail, cleaning-rod tube, tow cable and spare links. Round 2: the late bolted mantlet as drawn: the collar (one convex,
thick lower lip, four bolt bosses at the lip and two at the top edge, in the Hull node so it takes the glacis camo) and
the pot as a rounded-rectangle loft (cast recipe) with a short sleeve, gun group 0.09 m right. The pot mantlet is part
of the Gun node (it elevates with the gun; a vertex shade keeps it hull dunkelgelb while the tube stays x0.45); the mount
(`Turret_jagdpanther`) is its bolted ring.

Overlay (assembled loadout over the 79940 sheet, model edge -> nearest drawn line, p50 / p95 cm; round 2): side 0.6 /
12.7, top 1.5 / 5.4, front 1.2 / 13.0, rear 0.9 / 10.8. The tails: the gun 0.27 m longer than drawn (published lengths,
round 2; was side p95 9.9), the sheet's Schürzen (side and front / rear outlines), its 0.3 m short side-view rear, the
drawn wheels 4.6 cm high, the exhausts.

## Designed parts

None.

## Variants / kits

The Jagdpanther has no kit in the data; `Kit_schuerzen_hull` is for the Panther hull only (`for: base`).

## Clearance (`clearance_jp.py`: gun points outside the pot vs the hull below, gap in m)

| Mount yaw | +14 | 0 | -4 | -6 | -8 (limit) | -10 |
|---|---|---|---|---|---|---|
| -11 / +11 | 1.17 | 0.82 | 0.71 | 0.65 | 0.60 | 0.54 |
| 0 | 1.19 | 0.84 | 0.73 | 0.67 | 0.62 | 0.56 |

The pot's lower front edge sits inside the collar's thick lip at every elevation (8 cm at 0, 17 cm at -8 deg): the pot
stands in the collar opening, no gap shows (`poses.png` bottom right: 11 right, -8).

Clear over the whole arc and elevation range (the gun projects well beyond the nose).

## Godot check

`check_variants.gd -- jagdpanther --data /data/art/work/panzer_lanes/jagdpanther/jagdpanther_data.json`, run from a
scratch copy of the script that maps `jagdpanther` to `panther.glb` (the `data/view/models.json` entry is not there yet):
1 combination, 0 failures, casemate mode, muzzle 6.260 from the hull centre at h 2.050, lateral +0.090, pivot (x +0.09,
h 2.05, fwd 1.70) (round 2).
With the models.json entry below the stock script runs the same check.

## Triangles

Assembled 13,664 (round 2; Hull_jagdpanther 4,076, mount 60, gun + pot 796, tracks 2 x 1,450, wheels 2 x 2,916).

## Paint and readability

The Panther scheme (dunkelgelb, `ger_late_patches`, mud scaled to the 1.93 m deck); gun tube plain dunkelgelb x0.45, the
pot hull-coloured; a Balkenkreuz on each casemate side (Bovington). It reads apart from the Panther at far zoom by the
missing turret (one sloped block), the gun 0.46 m longer and the pot at the glacis.

## Team plate

On the casemate roof, middle, between the gunner's sight hood, the front-right hatch and the vent: 0.45 x 0.40 at hull
(0.09, 0.45), h 2.60 (roof 2.56 there: 4 cm over it), hung on the mount (casemate rule; Turret frame [0, 0.55, 1.25]
with the pivot at x +0.09, so it follows the gun group): it swings +-0.24 m sideways over the +-11 deg arc and stays
clear of the hatches and the sight hood (`team_plate.png`). Proposal (unchanged in round 2):

```json
"jagdpanther": {"scene": "res://assets/models/tanks/jagdpanther.glb", "offset_m": [0.0, 0.0, 0.0],
                "team_plate_position_m": [0.0, 0.55, 1.25], "team_plate_size_m": [0.45, 0.40]}
```

## Known gaps

- No Zimmerit; no Schürzen (none in the data); the cupola-less roof follows the 79940 top view, hatch details simplified.
- The rear hull is the Panther's (the 79940 side view draws it 0.3 m shorter); no JP-specific engine deck changes
  (Bovington's raised fan housing on the left deck is not modelled).
- The gun 0.27 m longer than both sheets (published lengths win, round 2); the lateral gun offset is not simulated.
- Collar close-up polish (critic-expert R2 backlog), proposed BUGS rows:
  `art | S4 | jagdpanther: the collar has no well under the gun sleeve between the pot and the lower lip (Bovington has a deep recess; the model fills it) - close-ups only (design/models/jagdpanther/closeup_mantlet.png vs bov_simonq_4 / Hermans photo)`;
  `art | S4 | jagdpanther: collar lip bolts are raised bosses; Bovington shows four countersunk bolt holes - close-ups only (closeup_mantlet.png)`.
- The sheet's raised travel-lock A-frame is not built (only the base plate, as every museum photo).

## Rebuild

```bash
python3 /data/art/work/panzer_lanes/panther/tools/make_spec.py      # (scratch) former Panther spec + variants; writes the old specs/panther*.json names
python3 /data/art/work/panzer_lanes/jagdpanther/tools/make_jp.py    # (scratch) the conversion blocks
blender -b --factory-startup -P assets/source/tanks/build_jagdpanther.py -- --spec assets/source/tanks/specs/jagdpanther.json \
    --variants assets/source/tanks/specs/jagdpanther_variants.json --out assets/models/tanks/jagdpanther_variants.glb
godot --headless --path . --import
godot --headless --path . --script res://assets/source/tanks/check_variants.gd -- jagdpanther --data <provisional json>
```

## Critique log

- Round 1 (2026-12-03): built. Critic-expert round 1 (`/data/art/work/panzer_lanes/jagdpanther/critic_round1.md`, final
  bar): fix round. Identity mostly, style mostly; proportions on the sheet except the mantlet group; game camera reads
  at every heading, apart from the Panther and the Jagdpanzer IV; clearance and build fine. Fix now: [S3] the mantlet
  group is not the late bolted mantlet (collar too small, no lip / bolts; pot a round lathe; gun group on the centre line
  instead of 0.09 right); [S4] headlight and driver's slot too high. Backlog: roof blocks take camo as blocks (B167),
  rear hatch too small, round bow-MG dome. Gun length: not a look fault, a data question (6.06 vs ~6.25).
- Round 2 (2026-12-03), changed: (1a) collar 1.10 x 1.64 m along the glacis (h 1.55 .. 2.51), lip 0.27 / top 0.13 proud,
  four + two bolt bosses, hull camo; (1b) pot as a rounded-rectangle loft 0.71 wide, h 1.81 .. 2.51, tapering to 0.45 at
  the sleeve, side profile kept; (1c) gun, pot, collar and pivot x +0.09 (modelled, not simulated), team plate follows;
  (2) headlight at x -1.23, lamp centre h ~1.72, lens a small disc inside a hull-coloured rim; driver's slot h 1.92 ..
  2.05; (3) muzzle 6.26 from the hull centre (Panther + 1.01 m, orchestrator's call: published lengths); (4) backlog:
  rear hatch 0.6 x 0.75 with a round port to its right, bow MG housing an oval 0.51 x 0.36. Travel lock moved down to
  h 1.33 below the new lip.
- Round 2 critic-expert (`/data/art/work/panzer_lanes/jagdpanther/critic_round2.md`, final bar): ready for David, no
  fix-now. Backlog: the folded travel-lock plank reads as a door stop; the mount ring shows as a camo hoop on the plain
  pot; collar close-up polish (well under the sleeve, countersunk bolts).
- Round 3 (2026-12-03, before the bake, no critic): the mount ring (`Turret_jagdpanther`) is nearly flush with the pot
  (1 cm proud) and plain dunkelgelb like it (turret block `camo_node` "Gun": build_panther gives it the gun's paint and
  shading, a spec vertex shade restores the x0.45); the travel lock is only its small base plate (Bovington);
  `closeup_side.png` / `closeup_top.png` re-rendered orthographic with the whole gun; `lineup_game.png` (Panther,
  Jagdpanther, Jagdpanzer IV, Tiger I, Godot). Measurements unchanged; the Panther base glb byte-identical. Panther base and the Panther variant nodes unchanged (glb SHA / node hashes).

## Texture (baked 2026-12-03 with the Panther family, TEXTURE_GUIDE / ADR 0039)

- Baked in the former Panther's atlas (now `bake/jagdpanther.json`, textures `assets/textures/tanks/jagdpanther/`;
  details and numbers in chassis_former_panther/README.md
  "Texture"): dunkelgelb + `ger_late_patches`, camo option `spray3`, a Balkenkreuz on each casemate side. The pot
  shares the Gun node with the tube, so it gets no cast grain (as the Tiger I mantlet); the mount ring takes the gun's
  plain paint (`camo_node` Gun) and reads as part of the pot. 14-segment tube: no facet wear at the default edge angle.
- Checks: `check_variants -- jagdpanther` 1 / 0 failures, 13,604 tris (decal geometry deleted, was 13,664);
  `check_weathering` Hull_jagdpanther 0.81, gun 0.95, mount 0.96; `check_textures` takes a glb named after the id, so it
  is covered by `check_textures -- jagdpanther` (0 failures, all Jagdpanther nodes on `jagdpanther_body.tres`).
- Shots (Xvfb / llvmpipe): `baked_close.png` (front 3/4), `baked_game.png` (game camera lineup, the Jagdpanther third).
- Seen: a thin cream wear line with dark chips along the mantlet collar edge (close up only); the small plate right of
  the collar and some roof rings take a patch colour as a block (B167 class); camo staircase close up (B166 class);
  crosses whole.

## Taste for David

- Camo: the Panther's three-colour patches (Bovington shows ambush dots).

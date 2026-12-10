# m15a1
- Date: 2026-12-10
- Made by: modeller (US side) for task wave-models (ADR 0063 autocannon slot)
- What: M15A1 Combination Gun Motor Carriage: M3 half-track with the M54 mount (37 mm M1A2 + two .50 M2 HB) in its
  rotating open armour box
- Source / licence: own scripted geometry (`assets/source/units/wave2_us.py`, spec `specs/m15a1.json`), tank palette;
  drawings and photos are proportion references only, never shipped
- Status: critic round 1: ready for David; pending David

## Look at these first

Model-only renders here: `closeup_front34.jpg` (baked, approval light), `inspection.jpg` (side, plan, wreck, rear 3/4, weapon poses at the data arc). Critic packs (scratch): round 1 `/data/art/work/panzer_lanes/wave_models/us/r1/INDEX.md`, round 2 `.../us/r2/INDEX.md`.

## Variant modelled and why

M15A1 (1943-44 production, 1,652 built): the M54 mount puts the 37 mm and the two M2 at nearly one level (TM 9-710:
"common level"; the M15 had the cannon below the MGs). The armour box rotates with the guns (the drawing shows it
turned to the rear for travel), so it is in the `Gun` node (data arc 360): Body > Gun > Muzzle, Gun at the mount centre
on the 37 mm axis, Muzzle at the 37 mm muzzle. The rear body is the low deck of the photos; the cab is closed at the back.

## References

| File (local cache `/data/art/cache/wave_models/m15a1/`) | What | URL | Author | Licence |
|---|---|---|---|---|
| `66936.jpg` | 4-view preview (side, plan, front, rear), guns to the rear | https://www.the-blueprints.com/blueprints/tanks/tanks-m/66936/view/m15a1_half_truck_multiple_gun_motor_carriage/ | Dr Dan Saranga (per site) | unknown, check |
| `78042.jpg` | end-production sheet (2 sides, front, rear, plan, shield development) | https://www.the-blueprints.com/blueprints/tanks/tanks-m/78042/view/m15a1_half_truck_multiple_gun_motor_carriage_end_production/ | Dr Dan Saranga (per site) | unknown, check |
| `jblm_34.jpg`, `jblm_side.jpg`, `jblm_top.jpg` | museum vehicle, Joint Base Lewis-McChord | https://commons.wikimedia.org/wiki/File:M-15A1_Combination_Gun_Motor_Carriage_JBLM.jpg (and `_side_view`, `_top_view`) | Articseahorse | CC BY-SA 4.0 |
| `mabel.jpg` | museum vehicle | https://commons.wikimedia.org/wiki/File:M-15A1_Combination_Gun_Motor_Carriage.jpg | Joe Mabel | CC BY-SA 3.0 |

Chassis numbers: `specs/m3_halftrack.json` (sheet 42700).

## Scale check

Published (Tank Encyclopedia, TM 9-2800): length 6.18 m with the roller, wheelbase 3.44 m, height 2.64 m (M15). Sheet
66936: 46.3 px/m on the 6.18 m length; its cab top reads 2.14 m (vertical ~7 % large). Photo `jblm_side` (near
orthogonal, 175 px/m on the length): box 2.37 m long, 1.23-2.40 m high, front face 0.70 m behind the centre with the
guns forward, 37 mm 1.14 m beyond the box. The model follows the photo for the box heights, the drawing for the plan.

## Measured dimensions (model)

| Item | Value | Data | Notes |
|---|---|---|---|
| Length x width x height (live, guns forward) | 6.18 x 2.25 x 2.42 m | shape 6.0 x 2.15 x 2.15 | box top 2.42 m; box 2.10 m wide overhangs the 1.92 m deck |
| Mount centre (Gun) | (0, -1.85, 2.05) | | |
| Muzzle (37 mm) | z 2.05, y +0.58 | muzzle_height_m 2.0, muzzle_offset_m 1.5 | proposal: offset 0.6 |
| Box | 2.37 x 2.10 m, z 1.22-2.42, open top, gun window z 1.91-2.27 | | |
| Triangles | live 7,918 (Body 2,008, Gun 1,154, wheels 2 x 1,716, tracks 2 x 640, plate 44), wreck 2,100 | | |

## Designed parts

None. Read exaggeration (spec `_doc`): 37 mm tube radius 0.040 (real ~0.033), M2 barrels 0.030 (real ~0.016).

## Clearance

Guns over the cab at rest: 37 mm bottom 2.01 m, MG bottom 1.91 m vs cab back 1.93 m (MG muzzles end at y +0.07, behind
the windscreen at +0.75). The box sweeps a 1.63 m radius round the mount: nothing on the deck above 1.22 m; at 90 deg it
overhangs the hull side by ~0.15 m as the real one does.

## Team plate

0.40 x 0.30 m on the bonnet, as the M3 (marker [-0.38, 1.33, 1.408]).

## Known gaps

Mount simplified (cradle block, clip feed, ammo chests, two seats); no sights, folding front flaps, travel lock or
counterweights; no canvas cover. Box side star from the JBLM photo.

## Texture bake and checks

Group bake `units_us2` (`assets/source/units/bake/units_us2.json`, a copy of the units_us paint, weathering and wreck
config except `olive_drab_worn`, kept and toned pale 130/124/88 for the weapon parts (round 2); one 2048 atlas for the four US wave2 units, 72 px/m) and the super paint `units_us2_super` (copy of
units_us_super, brown_black_r2). Materials: `units_us2_body` (`assets/textures/units/units_us2/units_us2_body.tres`),
super `units_us2_super_body.tres`; TeamMarker on the shared white `team_marker.tres`. `check_units.gd` and
`check_baked.gd` pass for this id. Builder glb SHA-256 (two fresh builds identical, before the bake):
`0ad2c4f108cb89d87e892543059369dd71007029654beaeaf526554625d4abd3` (unchanged in round 2).

## Critique log

- Round 1 (2026-12-10): submitted; overlay (66936, guns posed to the rear) side p50 2.2 / p95 12.6 cm, plan p50 5.0 /
  p95 24.6 cm (wings and bumper ends of the preview).
- Critic R1: ready for David, no changes (geometry byte-identical in round 2; re-baked with the group). Backlog (S4): the
  box tilts with gun elevation in the art poses (the real box only traverses); invisible while the game only yaws.

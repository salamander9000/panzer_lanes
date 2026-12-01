# jagdpanzer_iv
- Date: 2026-12-01
- Made by: modeller for models-t2, round 1
- What: Jagdpanzer IV (Sd.Kfz. 162) with the 7.5 cm PaK 39 L/48, a conversion of the pz4g family (configuration
  `jagdpanzer_iv`, ADR 0038): `Hull_jagdpanzer_iv`, `Turret_jagdpanzer_iv` (gun mount, ADR 0037),
  `Gun_kwk40_l48_jagdpanzer_iv`, kits `Kit_schuerzen_hull_jagdpanzer_iv`, `Kit_track_links_jagdpanzer_iv` in
  `assets/models/tanks/pz4g_variants.glb`; running gear and tracks are the base pz4g nodes
- Since 2026-12-01 its own family `jagdpanzer_iv` ([ADR 0026 amendment 2026-12-01](../../decisions/0026-roster-families-configurations.md#amendment-2026-12-01-david-own-role-conversions-are-their-own-tanks)); `data/view/models.json` draws it from `pz4g.glb` + `pz4g_variants.glb`
- Source / licence: own work; references linked only, never committed
- Status: round 3 (touch-up) done; critic-expert round 2: ready for David with fixes (done here)

## Look at these first (model only; no third-party image in git)

1. `closeup_front34.png`, `closeup_rear34.png` (approval light), `kits_front34.png` (Schürzen + nose link rack).
2. `game_view_default.png`, `game_view_close.png`, `game_view_far.png`: native pixels, headings 35 / 140 / 250 / 320,
   pz4g | stug3 | jagdpanzer_iv | brummbaer at the same scale (hull 74-86 px at default zoom); `game_view_kits.png`:
   jagdpanzer_iv bare / with kits, brummbaer bare / with kits.
3. `poses.png`: gun mount at the arc and elevation extremes (+12 / +15, -12 / -8, +12 / -8, -12 / +15).
4. `closeup_mantlet.png` (Saukopf in its collar, snout ring), `closeup_brake.png` (round 3).
5. `ortho_side.png`, `ortho_top.png`, `ortho_front.png` (the version over the drawing is in the critic pack / review).

## Chosen variant and why

**1944 production as the Saumur vehicle**: PaK 39 L/48 **with the double-baffle muzzle brake** (round 3: every
reference held shows it: Saumur, Munster, Thun, the Bundesarchiv photo and both drawings; rounds 1-2 left it off on a
wrong reading of the Saumur photo, see the critique log), the cast **"Saukopf" mantlet** in its fixed collar, the
pointed two-plate nose, 60 mm front, **no Zimmerit** (as our Pz IV G; Saumur has none), no spare-link rack on the nose
(the Munster vehicle's rack is the `track_links` kit). The brake was deleted on later production (from about May 1944,
from memory: no brake-less photo in the cache), so the brake-less gun is not modelled.

The real gun sits **0.19 m right of the centre line** (front view 0.19, top view 0.195): modelled real, the mount
pivot is at x +0.19 (the sim's muzzle stays on the centre line).

## References

All in `/data/art/cache/jagdpanzer_iv/` (outside git; `photos/SOURCES.tsv`). Proportions only.

**Primary drawing**: `blueprints/onwar_bradford_jagdpanzer4.jpg` (1200x1800), George R. Bradford 4-view (side, top,
front, rear) from <https://onwar.com/wwii/tanks/germany/ge010jagdpanzer4p.html>; licence: unknown, check. Cut views
`blueprints/views/{side,top,front,rear}.png` + `views.json`.

- Scale: **151.3 px/m** from the road-wheel pitch (pz4g wheels 1-8 over 3.52 m); origin = the pz4g hull centre
  (wheel 1 at y +1.88). Checks: width over the tracks 2.88 (front view 436 px; published 2.88), rear fender tip
  -2.99 (pz4g -2.96), idler y -2.39 / h 0.61 (pz4g -2.36 / 0.56), roof 1.87-1.89 (published height 1.85),
  wheel hubs 0.28 (pz4g 0.31: the drawn running gear sits 2-3 cm low).
- Variant check: L/48 Jagdpanzer IV with the early muzzle brake and a link rack on the nose; Saukopf mantlet.
- Second drawing: `blueprints/wd_p4.jpg` (wardrawings.be side profile with a scale bar, (c) Vincent Bourguignon
  2019, <https://wardrawings.be/WW2/Files/1-Vehicles/Axis/1-Germany/04-Panzerjaegers/Jagdpanzer4/Jagdpanzer4.htm>;
  cross-check only: 203 px/m from the wheels, nose point (3.07, 0.72), front-plate corner 1.18 / 1.86, muzzle with
  brake 4.38, roof 1.86). `wd_*.jpg` model photos from the same site.

**Photos** (`photos/`, Wikimedia Commons, licences in `SOURCES.tsv`):

- Saumur (brake, no Zimmerit; the chosen standard): `Sdkfz_162_Jagdpanzer_IV_Mus_e_des_Blind_s_France_pic-1..4.JPG`
  (Alf van Beem, CC0), `Jagdpanzer_IV_Saumur.JPG` (Matthias Holländer, CC0).
- Munster (Zimmerit, brake, nose link rack, Schürzen): `Jagdpanzer_IV_27337123669_.jpg`, `_39076252842_`,
  `_39076257292_` (Triple-green, CC BY-SA 2.0), `Panzermuseum_Munster_2010_0445/0449/0452.JPG` (Banznerfahrer,
  CC BY-SA 3.0).
- Thun (brake, side view of the engine compartment): `Jagdpanzer_IV_Tank_Destroyer_pic01..05.JPG` (Alf van Beem,
  CC0), `Jagdpanzer_IV_48_Thun_1/2.jpg` (Chlempi, CC BY-SA 2.5).
- Wartime: `Bundesarchiv_Bild_101I-479-2198-26A...jpg` (CC BY-SA 3.0 de); manual sketch `D._653-39...png` (PD).

## Measured dimensions

Model coordinates = the pz4g chassis frame: y metres forward of the hull centre, z height, x right. Reading
accuracy about ±3 cm (the drawing's lines are 2-3 px); "est." = inferred.

| Item | Value (m) |
|---|---|
| Chassis (running gear, tracks, fenders, rear plate, muffler) | pz4g, unchanged (base nodes / base hull parts) |
| Nose point | y 3.05, z 0.74 (Bradford side 3.06 / 0.72, wardrawings 3.07 / 0.72) |
| Lower nose plate | nose point -> belly (2.50, 0.40): 58 deg from vertical (published 50 mm @ 55) |
| Upper nose plate | nose point -> (2.00, 1.27): 64 deg (top view plate edge at y 2.00; published 60 @ 45: the drawing is flatter) |
| Casemate front plate | (y 2.00, z 1.27, \|x\| <= 1.10) -> roof (y 1.25, \|x\| <= 0.80): 51 deg (published 60 @ 50) |
| Roof | z 1.87, half width 1.13 (front view 2.25), chamfered front corners (1.25, 0.80) -> (1.00, 1.13), rear edge y -0.77 |
| Casemate sides | 30 deg: from x 1.44 at z 1.30 (on the fenders; front view 2.91 over the drawn tracks) to 1.13 at the roof; base y 1.67 -> -0.92 |
| Engine compartment | sides sloped like the casemate (half width 1.28 -> 1.00), deck top 1.80 at y -0.86 falling to 1.68 at -2.20 (Bradford side line 1.86 -> 1.66, Thun photo) |
| Gun axis / lateral | z 1.45 (side 1.45, front 1.44), x +0.19 |
| Gun mount pivot (`Turret`) | (0.19, 1.66, 1.45): 11 cm behind the front plate on the gun axis (est.); trunnion = pivot |
| Saukopf | back on the plate (ellipse 0.84 x 0.60), top 1.86 at y 1.8-2.0, widest 0.86 at y 1.95, blunt snout Ø 0.27 at y 2.49 (round 2: rounder, shorter dome as the Saumur casting; drawn widest 0.72, snout 2.53) |
| Mount collar | fixed cast collar round the Saukopf base on the front plate: x -0.30..0.72, roof edge (z 1.87) to the plate foot (1.275), 1.02 x 0.60 in the front view, chamfered corners, 5 cm proud (round 3; Bradford front view x -0.28..0.74, Saumur pic-1) |
| Front plate details | driver's visor block 0.46 x 0.20 (8 cm proud, two ports) at x -0.535, z 1.45; two **closed** conical MG port covers Ø 0.30 in the upper corners x ±0.86, z 1.63 (Bradford front view: two closed covers at x ±0.88, z 1.56; Saumur: conical cover). Round 3: no MG stub |
| Muzzle brake | pz4g L/48 family: collar Ø 0.176 y 3.86-4.03, two chambers Ø 0.24 (4.04-4.17, 4.22-4.36), two side ports per chamber |
| Muzzle | **y 4.36** with the brake (Bradford 4.36, wardrawings 4.38); the tube end without it would be 3.97 |
| Spare wheels | two, upright at the rear deck end, x ±0.60, y -2.45..-2.62, centre z 1.74 (side / rear views) |
| Hatches | commander's (rect.) left rear x -0.53 y -0.30, loader's round x 0.66 y -0.20, sight cover over the gun y 0.86 (top view) |

Hull length: 6.01 m from the nose point (3.05) to the rear fender (-2.96). **The data's 6.85 m is the length with
the gun** (with the brake 4.36 + 2.96 = 7.32; Bradford 7.35).

## Team plate (for `data/view/models.json` `configurations.jagdpanzer_iv`)

`team_plate_position_m` **[-0.19, 0.44, 1.36]**, `team_plate_size_m` **[0.60, 0.45]** (Turret = gun-mount frame: pivot
(x 0.19, h 1.45, y 1.66); the plate lies 2 cm over the casemate roof on the centre line at hull y 0.25, between the
sight cover / periscope (front) and the hatches (rear); at ±12 deg yaw it swings ±0.29 m sideways and stays on the roof
clear of the hatches). The pz4g default [0, 0.64, -0.3] would float 0.2 m over the plate ahead of the roof.

## Data proposal

`specs/pz4g_variants.json` `data_proposal.tank.configurations` (applied by `check_variants.gd -- pz4g --proposal
res://assets/source/tanks/specs/pz4g_variants.json`); `data/` is not changed.

| Key (configuration `jagdpanzer_iv`) | Data | Measured | Note |
|---|---|---|---|
| model | - | `{"hull": "jagdpanzer_iv", "turret": "jagdpanzer_iv"}` | ADR 0038 |
| shape.hull.length_m | 6.85 | **6.0** | 6.85 is with the gun |
| shape.hull.width_m | 2.88 | 2.88 | casemate base = track width; with Schürzen 3.17 (plates) / 3.27 (hangers) |
| shape.hull.height_m | 1.75 | **1.87** | roof; hatches + 4-6 cm |
| shape.hull.front_inset_from_m / front_top_inset_m | 0.5 / 1.45 | **0.74 / 1.25** | lean from the nose point to y 1.75 at the roof (covers the Saukopf top) |
| shape.hull.rear_inset_from_m / rear_top_inset_m | - | **1.55 / 2.0** | engine deck falling from the casemate |
| shape.muzzle.barrel_length_m (hull centre to muzzle) | 3.97 (round 2 value) | **4.36** | round 3: with the brake |
| shape.muzzle.height_m | 1.25 | **1.45** | |
| muzzle lateral offset | 0 | +0.19 right | not in the sim |

Kit `pz4_schuerzen` on this hull: width over the plates 3.17 (Achtung Panzer 3.17), over the hangers 3.27.

## Kits on this hull

| Kit (data) | Model part | Fits? | Built |
|---|---|---|---|
| `pz4_schuerzen` | `schuerzen_hull` | yes (all JgPz IV had rails for them) | `Kit_schuerzen_hull_jagdpanzer_iv`: 5 plates per side y 2.30 -> -2.48, top 1.62, outer face x 1.525 -> 1.585, rail and arms from the casemate side |
| `pz4_schuerzen` | `schuerzen_turret` | **no** (no turret) | none by design: `Turret_jagdpanzer_iv` extras `no_kit_parts: ["schuerzen_turret"]` (round 2) |
| `pz4_front_plates` | `track_links` | yes (Munster: link rack across the upper nose plate) | `Kit_track_links_jagdpanzer_iv`: 13 links in a rack |
| `pz4_front_plates` | `front_plates` | **no** (the bolted Pz IV plates have no place on the JgPz front; the later 80 mm front is a thicker plate, invisible) | none by design: `Hull_jagdpanzer_iv` extras `no_kit_parts: ["front_plates"]` (round 2); the kit stays buyable, its armour counts |

## Designed parts

None; everything follows the drawings and photos (round 3: the muzzle brake is real and drawn; it is no longer left
off). Not covered by the overlay: the Schürzen kit (photos: Munster; the drawing shows the rails only). Game-camera
exceptions (not designed parts): tube +12 % thicker and a darker plain paint; the snout ring painted in the dome's
camo green (olivgruen).

## Overlay (silhouette edge -> nearest drawn line, cm)

| View | p50 | p95 | max | Where it is off |
|---|---|---|---|---|
| side | 0.7 | 5.9 | 13.2 | the drawn front mudguard and stowage, Saukopf underside (round 3 adds the drawn brake: overlay figures are round 2's) |
| top | 2.0 | 11.2 | 12.6 | drawn Schürzen rails outside the fenders, nose link rack, spare-wheel brackets |
| front | 0.7 | 5.3 | 8.6 | rails / hangers, rack |
| rear | 0.0 | 5.3 | 7.3 | rails, spare wheel tyres |

Antenna left out. Overlays: critic pack `11_*`.

## Godot check

Round 2, with the coder's muzzle rule (`Muzzle_<variant>` or the gun part's single `Muzzle_*` child: Godot imports the
second `Muzzle_kwk40_l48` as `Muzzle_kwk40_l482`) and `no_kit_parts`:

- Round 3, `check_variants.gd -- pz4g` (data as committed in d69e1d2, barrel 3.97): 16 combinations, **4 failures,
  all the jagdpanzer_iv muzzle only** (model 4.360 vs data 3.970: the brake, data change pending); everything else ok.
- `--proposal res://assets/source/tanks/specs/pz4g_variants.json` (barrel 4.36): **16 combinations, 0 failures**;
  jagdpanzer_iv muzzle 4.360, height 1.450, lateral +0.190, pivot (0.19, h 1.45, fwd 1.66); kit loadouts "ok (none by
  design: pz4_front_plates/front_plates, pz4_schuerzen/schuerzen_turret)".
- `check_weathering.gd -- pz4g_variants`: Hull_jagdpanzer_iv alpha mean 0.77, Turret 0.86, Gun 0.90, skirts 0.76.

## Triangles

| Node | Round 1 | Round 2 | Round 3 |
|---|---|---|---|
| Hull_jagdpanzer_iv | 2,152 | 2,652 (visor block, MG ports, fender stowage, lifting eyes) | 2,688 (collar plate, conical covers, no stub) |
| Turret_jagdpanzer_iv (Saukopf) | 188 | 228 | 158 (no bevel on the round casting, + snout ring) |
| Gun_kwk40_l48_jagdpanzer_iv | 284 | 284 | 620 (muzzle brake) |
| Kit_schuerzen_hull_jagdpanzer_iv / Kit_track_links_jagdpanzer_iv | 1,376 / 424 | same | same |
| **Loadout (Godot count)** | **10,444** (12,244 with both kits) | **10,984**; both kits **12,784** | **11,286**; + links 11,710; + Schürzen 12,662; both **13,086** |

## Paint and readability

pz4g scheme: dunkelgelb, `ger_late_patches` on the hull and the Saukopf (the mount continues the hull's camo),
the tube in **plain dunkelgelb shaded x0.45** (round 2, the art_style "contrast tube" game-camera exception: a value
step against the hull; vertex colour multiplies in linear space, so about x0.70 in sRGB) and **+12 % thicker toward
the muzzle** (drawn Ø 0.15-0.165 against a real ~0.11 at the thread ring) so the gun line reads at far zoom, running gear fixed colours, edge wear, weathering on (palette defaults). Vertex shade:
lower hull, nose and deck x0.86 under the casemate; Saukopf x0.84 so it separates from the front plate; soot round
the exhaust. Crosses: high on both casemate sides (z 1.70, size 0.30, so they stay visible above the Schürzen) and
on the rear plate (as pz4g); no number (none on most JgPz IV).

Game camera (default zoom, 74-86 px): the low wedge with the long gun out of a bulbous mantlet reads apart from the
pz4g (turret) and the stug3 (boxier, shorter nose) at every heading; round 2: the darker plain tube reads as a line over the hull at headings 250 / 320 and far zoom; at heading 140 (gun toward the camera) the tube
is a short light stub. Far zoom (~32 px): a flat lozenge with a gun line.

## Rebuild

```bash
python3 /data/art/work/panzer_lanes/models_t2/pz4conv/tools/gen_conv.py   # writes the conversion keys into specs/pz4g_variants.json
blender -b --factory-startup -P assets/source/tanks/build_pz4g.py -- --spec assets/source/tanks/specs/pz4g.json \
    --variants assets/source/tanks/specs/pz4g_variants.json --out assets/models/tanks/pz4g_variants.glb
godot --headless --path . --import
godot --headless --path . --script res://assets/source/tanks/check_variants.gd -- pz4g --proposal res://assets/source/tanks/specs/pz4g_variants.json
```

The JSON is the source (the generator is a convenience in the work dir, like stug3's `gen_spec.py`). `pz4g.glb` is
not rebuilt (byte-identical: sha256 c1a3076e...). Review tools: `/data/art/work/panzer_lanes/models_t2/pz4conv/tools/`
(`gen_conv.py`, `build.sh`, `pack.sh`, `assemble_export.py`, `rv_conv.py`, `render_ortho.py`, `overlay.py`, `ovz.py`,
`game_sheet.py`, `grid.py`, `commons_dl.py`).

## Open points

- Data: `model` + measured `shape` (table above); the team plate (above).
- Not modelled: Zimmerit, the brake-less late gun, the MG 42 in its port / close-defence weapon, tools on the casemate.
- Saukopf shape (critic-expert round 2, for David): the real casting is two-stage, a rounded-box pot against the plate
  and a ~0.4 m cone to the barrel; the model's dome is the rounder round-2 "egg", ~10 cm wider / 9 cm taller than drawn
  (it reads well as a green ball at the game camera). Kept as is in round 3 on request.
- The Saukopf is on `Turret` and does not elevate; at +15 / -8 deg the tube leaves the dome off-centre (the game never
  elevates; the wreck droop moves the tube root ~9 cm in the Ø 0.27 snout).
- Snout ring paint is the fixed swatch olivgruen (the dome's camo patch there); a palette / camo change would need a look.
- The engine deck reading (sloping from 1.80) follows the Bradford side line and the Thun photo; the published plans
  of the Pz IV H deck sit at 1.67-1.73: worth a second drawing.

## Critique log

- **Round 1** (modeller, 2026-12-01): built from the Bradford 4-view + wardrawings profile + Saumur / Munster / Thun
  photos.
- **Round 1 critic** (`/data/art/work/panzer_lanes/models_t2/critic_round1.md`): **ready for David**; identity yes,
  style mostly. Three S3 items: Saukopf too conical; detail density below pz4g / stug3; the tube a hairline in the
  hull's colour at far zoom. Backlog: plain roof field from above, faint nose link rack, the rear "face", drawing
  licence, data adoption.
- **Round 2** (modeller, fix round): Saukopf a rounder, shorter dome (+5 cm radius at y 1.95, base ellipse kept, blunt
  snout at 2.49); front plate driver's visor block, two MG port covers with an MG stub, a tool box on the right front
  fender, a jack and a wooden block on the rear fenders, four lifting eyes on the roof edges; tube +12 % toward the
  muzzle and plain dunkelgelb x0.45 (value step); extras `no_kit_parts` on the hull / mount; team plate proposal. Base
  pz4g.glb unchanged; check_variants 16 / 0 with the proposal. Left: the S4 backlog rows (roof relief, link rack
  value, rear "face"), Zimmerit / brake not modelled.
- **Round 2 critic-expert** (`/data/art/work/panzer_lanes/models_t2/critic_round2.md`): **ready for David with
  fixes**. Reversed round 1 on the brake (the Saumur vehicle has one; every reference does) and on the Saukopf
  direction (a pot + cone, not an egg: a question for David). Fixes: README brake claim, the collar swallowed by the
  dome (pale bevel dashes), the MG stub in the wrong port pointing up.
- **Round 3** (modeller, touch-up, last round): muzzle brake added (pz4g L/48 family, muzzle 4.36, data value to
  change); a raised chamfered mount collar 1.02 x 0.60 (front view) round the Saukopf base, 5 cm proud; no bevel on
  the round Saukopf (its facet-edge bevels drew the pale dashes); both MG port covers closed and conical (Ø 0.30), no
  stub; snout ring moved to the casting and painted its camo green; visor block narrowed / moved 3.5 cm left to clear
  the collar. Saukopf shape unchanged. pz4g.glb byte-identical; only the Jagdpanzer nodes changed in the variants glb.

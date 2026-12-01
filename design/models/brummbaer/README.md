# brummbaer
- Date: 2026-12-01
- Made by: modeller for models-t2, round 1
- What: Sturmpanzer IV "Brummbär" (Sd.Kfz. 166), series IV, 15 cm StuH 43 L/12 in a ball mount, a conversion of the
  pz4g family (configuration `brummbaer`, ADR 0038): `Hull_brummbaer`, `Turret_brummbaer` (the ball = gun mount,
  ADR 0037), `Gun_stuh43_150`, kits `Kit_schuerzen_hull_brummbaer`, `Kit_track_links_brummbaer`,
  `Kit_front_plates_brummbaer` in `assets/models/tanks/pz4g_variants.glb`; running gear and tracks are the base pz4g
  nodes
- Since 2026-12-01 its own family `brummbaer` ([ADR 0026 amendment 2026-12-01](../../decisions/0026-roster-families-configurations.md#amendment-2026-12-01-david-own-role-conversions-are-their-own-tanks)); `data/view/models.json` draws it from `pz4g.glb` + `pz4g_variants.glb`
- Source / licence: own work; references linked only, never committed
- Status: round 2 (fix round) done; critic round 1: ready for David

## Look at these first (model only; no third-party image in git)

1. `closeup_front34.png`, `closeup_rear34.png` (approval light), `kits_front34.png` (Schürzen, glacis / nose links,
   nose plate).
2. `game_view_default.png`, `game_view_close.png`, `game_view_far.png`: pz4g | stug3 | jagdpanzer_iv | brummbaer at the
   same scale, headings 35 / 140 / 250 / 320; `game_view_kits.png` (bare / with kits).
3. `poses.png`: ball mount at ±12 deg yaw and +15 / -8 deg elevation.
4. `ortho_side.png`, `ortho_top.png`, `ortho_front.png`.

## Chosen variant and why

**Series IV (June 1944 - March 1945)**, the vehicle of Bradford's "final version" drawing and of the Saumur and Munster
museum vehicles: the lower series IV casemate, the **Kugelblende MG 34** in a block on the upper left of the front
plate, the **driver's periscope hood** (no Fahrersehklappe), the **StuG III G cupola** on the roof, the redesigned gun
collar, StuH 43/1. **No Zimmerit** (applied until September 1944; later vehicles had none, and our Pz IV G has none).
Schürzen were on all vehicles: kit `pz4_schuerzen` (`Kit_schuerzen_hull_brummbaer`), the bare hull shows the
running gear like every other base model.

The Pz IV G chassis of the family is kept (4 return rollers, horizontal muffler, G nose / glacis with the spare links,
two brake hatches): series IV used the Ausf. J chassis, which until late 1944 still had 4 return rollers; Bradford's
rear view draws the same horizontal muffler.

The gun sits **0.18 m right of the centre line** (front view 0.20, top view 0.16): modelled real (pivot x +0.18).

## References

All in `/data/art/cache/brummbaer/` (outside git; `photos/SOURCES.tsv`). Proportions only.

**Primary drawing**: `blueprints/onwar_bradford_brummbar_final.jpg` (1500x1800), George R. Bradford 1995 4-view
"Sturmpanzer IV, Brummbar (SdKfz 166) (final version)" (side with Schürzen, top, front, rear) from
<https://onwar.com/wwii/tanks/germany/ge004brummbarp.html>; licence: unknown, check. Cut views
`blueprints/views/{side,top,front,rear}.png` + `views.json`.

- Scale: **151.0 px/m** from the road-wheel pitch (pz4g wheels over 3.52 m); origin = the pz4g hull centre (wheel 1 at
  y +1.88). Checks: wheel Ø 0.46 (0.47), hub height 0.30 (0.31), width over the tracks 2.93 front / 2.89 rear (2.88),
  fender level 1.30 (pz4g 1.295), fender tips 2.96 (top view; pz4g 2.96).
- Variant check: series IV (MG ball, periscope hood, cupola with MG, Schürzen).
- Inconsistency: the side view draws the casemate front almost vertical in its upper half (roof front corner at
  y 1.25); the top view (front-plate side edges ending at y 0.83, the collar drawn as an ellipse 0.73 m long = a
  Ø 1.16 ring on a 39 deg plate) and the front view agree on a **single 39 deg plate** (published 100 mm @ 40). The
  model follows top + front; the side overlay shows the difference (≤ 13 cm at mid height).
- Second drawing: `blueprints/ddb_brummbar-sturmpanzer.gif` (drawingdatabase, <https://drawingdatabase.com/brummbar/>,
  series I/II with the Fahrersehklappe; unknown, check): chassis cross-check only.

**Photos** (`photos/`, Wikimedia Commons, licences in `SOURCES.tsv`):

- Saumur (series IV with Zimmerit): `SdKfz_166_Brummb_r_Mus_e_des_Blind_s_France_pic-1..8` (Alf van Beem, CC0 /
  public domain), `Sturmpanzer_Brummbaer_2.JPG` (Matthias Holländer, CC0).
- Munster (series IV): `Panzermuseum_Munster_2010_0302/0304.JPG` (Banznerfahrer, CC BY-SA 3.0),
  `Sturmpanzer_IV_Brummb_r_24246759267_.jpg` / `_39083383982_` (Triple-green, CC BY-SA 2.0),
  `Sturmpanzer_IV_Brummbaer.jpg` (Darkone, CC BY-SA 2.5).
- Aberdeen / Fort Sill: `Sturmpanzer_IV_Grizzly_Bear.jpg` (Marc Palumbo, CC BY 2.0); Kubinka (early series):
  `Sturmpanzer_IV_38_outline_-_Patriot_Museum_Kubinka_26553356059_.jpg` (Alan Wilson, CC BY-SA 2.0).

## Measured dimensions

Model coordinates = the pz4g chassis frame (y forward of the hull centre, z height, x right). Reading accuracy about
±3 cm; "est." = inferred.

| Item | Value (m) |
|---|---|
| Chassis (lower hull, glacis, nose, fenders, deck, running gear) | pz4g, unchanged (base parts / nodes) |
| Casemate front plate | foot y 1.87 / z 1.31 (top view 1.85; the Pz IV driver plate line 1.89), top y 0.83 at the roof: **39 deg** |
| Roof | flat z 2.58 (front view 2.60; side 2.48 front -> 2.59 rear), half width 1.14 (front view 2.32) |
| Casemate sides | 15 deg: from x 1.44 at z 1.31 (over the fenders; front view 3.0 over the drawn 2.96 tracks, kept to 2.88) to 1.14 at the roof |
| Casemate rear | roof edge y -0.78 (side -0.73, top -0.90), foot y -1.05 (12 deg); two-leaf door |
| Gun axis / lateral | z 2.03 (front view), x +0.18 |
| Ball mount (`Turret`, pivot = trunnion) | ball Ø 0.59, centre (0.18, 1.358, 2.03), 6 cm ahead of the plate on the gun axis |
| Gun collar | outer ring R 0.58, raised inner ring R 0.41 (front view 0.58 / 0.40); plain dunkelgelb (round 2) |
| StuH 43 tube | cone from the ball (Ø 0.50) to Ø 0.34 at y 1.92, tube Ø 0.34 with a Ø 0.37 muzzle lip; **muzzle y 2.42** (top 2.38, side 2.50) |
| MG block | x -0.52..-1.06, z 1.94-2.50 (front view -0.50..-1.30 / 1.89-2.54, clipped to the casemate side), ball at (-0.79, 2.24) |
| Driver's hood | x -0.14..-0.77, z 1.31-1.72, front face y 1.93-1.97 (front / top views) |
| Cupola | centre (-0.52, -0.43), Ø 0.74, 0.12 high (top / side) |
| Front mudguards | each front fender y 2.52-3.00, z 0.98-1.33 (top / front views, Saumur) |

Hull length: 6.0 m (mudguards 3.00 to the rear fender -2.96; the published 5.93 is the Pz IV hull without them).

## Team plate (for `data/view/models.json` `configurations.brummbaer`)

`team_plate_position_m` **[0.07, 0.57, 1.31]**, `team_plate_size_m` **[0.60, 0.45]** (Turret = ball-mount frame: pivot
(x 0.18, h 2.03, y 1.358)); the plate lies 2 cm over the roof (2.58) at hull (x 0.25, y 0.05), clear of the cupola
(left rear), the two roof covers (rear), the fan and the loader's hatch (front); at ±10 deg yaw it swings ±0.23 m. The
pz4g default [0, 0.64, -0.3] would sit in the air ahead of the front plate.

## Data proposal

`specs/pz4g_variants.json` `data_proposal.tank.configurations`; `data/` is not changed.

| Key (configuration `brummbaer`) | Data | Measured | Note |
|---|---|---|---|
| model | - | `{"hull": "brummbaer", "turret": "brummbaer"}` | ADR 0038 |
| shape.hull.length_m | 5.93 | 6.0 | front mudguards; 5.93 is fine |
| shape.hull.width_m | 2.88 | 2.88 | Schürzen: 3.33 over the plates, 3.43 over the hangers |
| shape.hull.height_m | 2.35 | **2.58** | roof (cupola 2.70); the published 2.52 overall is the taller early series' figure as far as the drawing goes: **question** |
| shape.hull.front_inset_from_m / front_top_inset_m | 1.05 / 1.70 | **1.0 / 2.13** | nose top to the roof front edge y 0.83 |
| shape.hull.rear_inset_from_m / rear_top_inset_m | - | **1.75 / 2.18** | deck to the casemate rear |
| shape.muzzle.barrel_length_m (hull centre to muzzle) | 2.6 | **2.42** | |
| shape.muzzle.height_m | 1.8 | **2.03** | |
| muzzle lateral offset | 0 | +0.18 right | not in the sim |

## Kits on this hull

| Kit (data) | Model part | Fits? | Built |
|---|---|---|---|
| `pz4_schuerzen` | `schuerzen_hull` | yes (all vehicles) | `Kit_schuerzen_hull_brummbaer`: 5 plates per side at Bradford's divisions (y 2.37 / 1.40 / 0.44 / -0.48 / -1.51 / -2.41), top 1.83, x 1.55 -> 1.665; arms from the casemate side; no cross on the plates (the casemate crosses stay visible above them) |
| `pz4_schuerzen` | `schuerzen_turret` | **no** (no turret) | none by design: `Turret_brummbaer` extras `no_kit_parts: ["schuerzen_turret"]` (round 2) |
| `pz4_front_plates` | `track_links` | yes (glacis / nose links as on the Pz IV; Saumur carries glacis links) | `Kit_track_links_brummbaer` = the pz4g kit without the driver-plate links |
| `pz4_front_plates` | `front_plates` | partly: the nose plate yes, the cheek plates belonged on the Pz IV driver plate | `Kit_front_plates_brummbaer` = the nose plate only |

## Designed parts

None. Not covered by the overlay: the tube's cone / lip proportions (photos: Saumur, Munster; the drawing's side and
top views disagree on them).

## Overlay (silhouette edge -> nearest drawn line, cm; model without Schürzen, the side view draws them)

| View | p50 | p95 | max | Where it is off |
|---|---|---|---|---|
| side | 0.7 | 7.3 | 23.8 | drawn Schürzen (bare model), casemate front at mid height (see the inconsistency above), cupola MG |
| top | 3.3 | 11.9 | 21.9 | drawn Schürzen outside the fenders, muffler / rear details |
| front | 0.7 | 5.3 | 6.6 | Schürzen hangers |
| rear | 0.7 | 4.0 | 4.6 | |

## Godot check

- `check_variants.gd -- pz4g` (data as is): 8 combinations, 0 failures; `brummbaer` SKIPped (no `model.hull` yet).
- `--proposal res://assets/source/tanks/specs/pz4g_variants.json` (round 2, with `no_kit_parts`): **16 combinations, 0
  failures**; brummbaer muzzle 2.420 (data 2.420), height 2.030, lateral +0.180, pivot (0.18, h 2.03, fwd 1.358); the
  Schürzen loadouts "ok (none by design: pz4_schuerzen/schuerzen_turret)".
- `check_weathering.gd -- pz4g_variants`: Hull_brummbaer alpha mean 0.78, Turret 0.93, Gun 0.94, skirts 0.78.

## Triangles

| Node | Round 1 |
|---|---|
| Hull_brummbaer | 2,944 |
| Turret_brummbaer (ball) | 284 |
| Gun_stuh43_150 | 252 |
| Kit_schuerzen_hull_brummbaer / Kit_track_links_brummbaer / Kit_front_plates_brummbaer | 1,360 / 648 / 44 |
| **Loadout (Godot count)** | **11,300**; + front kit 11,992; + Schürzen 12,660; both 13,352 |

## Paint and readability

pz4g scheme: dunkelgelb, `ger_late_patches` on the hull and the ball, `ger_late_turret` on the tube, running gear fixed
colours, edge wear, weathering on; the gun collar rings in plain dunkelgelb (round 2: the box-projected camo drew
bullseye bands on them). Vertex shade: hull and deck x0.86 under the casemate, the ball x0.78 (a dark
ring round the gun from above), soot round the exhaust. Crosses on both casemate sides (z 2.12) and the rear plate.

Game camera: the tall box with the short fat tube in its front reads apart from the pz4g, the stug3 and the
jagdpanzer_iv at every heading; the tube is Ø 0.34 (real), 2.3x the L/48's drawn Ø 0.15, and 1.6 m shorter in the
silhouette. At heading 140 (gun toward the camera) it is a short dark-mouthed stub on the box.

## Rebuild

Same as [jagdpanzer_iv](../jagdpanzer_iv/README.md#rebuild) (one variants glb for both).

## Open points

- Data: `model` + measured `shape` (table above); the roof height question (2.58 drawn vs 2.35 / 2.52 in the data);
  the team plate (above).
- Render tool: `render_variants.py` parks the unused variant parts at z -100, and the ground-less `ortho` / `silhouette`
  views show them through the floor (round 1's "nose tow pin" ahead of the mudguards was the parked L/48 tube, not part
  of the model; the work-dir copy hides parked parts since round 2). Proposed BUGS row.
- Not modelled: Zimmerit, the MG 34 on the cupola, tools / jack on the fenders, the ventilator details.

## Critique log

- **Round 1** (modeller, 2026-12-01): built from the Bradford series IV 4-view + Saumur / Munster photos.
- **Round 1 critic** (`/data/art/work/panzer_lanes/models_t2/brummbaer/critic_round1.md`): **ready for David**, no
  fix-now. Backlog: plain casemate sides, tube cone / muzzle ring, bullseye camo on the collar rings, roof height (data),
  check the nose tow pin.
- **Round 2** (modeller, fix round): collar rings plain dunkelgelb; the "nose tow pin" was a render artefact (a parked
  variant gun seen through the ground-less ortho view; nothing in the model or the kits pokes through, base glb
  unchanged); extras `no_kit_parts: ["schuerzen_turret"]` on the mount; team plate proposal. check_variants 16 / 0 with
  the proposal. Left: the S4 backlog rows (casemate side relief, tube cone / ring), the roof height question.

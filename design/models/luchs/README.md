# luchs
- Date: 2026-12-01 (round 2)
- Made by: modeller for models-t2
- What: Panzer II Ausf. L "Luchs" (Sd.Kfz. 123, VK 13.03; tier 2 German light), reference-driven model built with the
  blueprint-plane method: `assets/models/tanks/luchs.glb` (base, 2 cm KwK 38 in the Luchs turret) and
  `assets/models/tanks/luchs_variants.glb` (ADR 0025: `Turret_l`, `Turret_l_50` (designed), `Gun_kwk38_l55_20`,
  `Gun_kwk39_l60` (designed fit), `Kit_front_plates`, `Kit_front_plates_turret_l`, `Kit_front_plates_turret_l_50`)
- Source / licence: own work; references linked only, never committed
- Status: critic round 1: ready for David (no fix-now); round 2 backlog polish done. For David: `/data/panzer_lanes/review/models_t2_2026-12-01/60_luchs_vs_photos.png`, `61_luchs_game_camera.png`, `62_luchs_variants.png`

## Look at these first (model only)

1. `game_view_default.png` / `game_view_far.png`: Godot captures with the shared tank surface shader and the duel light
   (`/data/art/work/panzer_lanes/models_t2/luchs/tools/capture_game.gd`), follow camera pitch 55 deg, fov 40, 103 m /
   154.5 m, three headings; top row the 2 cm base, bottom row the designed 5 cm; native pixels x2. The Luchs is about
   80-90 px long at the default zoom.
2. `variants.png`: 2 cm (real) vs 5 cm (designed) at 3/4, side, mantlet close-up and the game camera.
3. `closeup_front34.png`, `closeup_rear34.png`, `closeup_side.png`, `closeup_top.png` (approval light, Blender, weathering
   preview). `compare_photos.png`: the model at the angles of the reference photos (the side-by-sides with the photos are
   local only, see the critic pack).
4. `kits.png` (luchs_front_plate on both turrets), `poses.png` (traverse / elevation extremes), `lineup.png` (between the
   Pz II F and the Pz IV G at the same scale), `blueprint_ortho.png` (model orthos; the overlay on the drawing stays out
   of git: the drawing's licence is unknown).

## References

All files in `/data/art/cache/luchs/` (outside git), list with URLs in `/data/art/cache/luchs/sources.txt`. Proportions
and shapes only; never traced mesh-for-mesh or shipped.

**Primary drawing**: `blueprints/findbp_l.png`, findblueprints.com "Pz.Kpfw.II Ausf.L" 4-view (side, top, front, rear on
one sheet), 661 x 492 px preview, <https://findblueprints.com/catalog/tanks/man-tanks/pz-kpfw-ii-ausf-l>; author: unknown,
check; licence: site says "Creative Commons" without a version: unknown, check. Views and origins in
`blueprints/views.json` (49.6 px/m; the overlays use a x4 LANCZOS upscale). Low resolution: one pixel is 2 cm, so
readings are +-2 to 4 cm. **Second drawing** (same layout, shows the X-braced side boxes and the turret smoke
dischargers): `blueprints/findbp_luchs.gif`, <https://findblueprints.com/catalog/tanks/man-tanks/pz-kpfw-ii-ausf-l-luchs>,
unknown, check.

**Photos**:

- `blueprints/d600_luchs.png`: Heereswaffenamt, D 600 "Panzerspähwagen II (2 cm Kw. K. 38) (Sd. Kfz. 123)", 6 July 1943,
  public domain, <https://commons.wikimedia.org/wiki/File:D._600,_Panzersp%C3%A4hwagen_II_(2_cm_Kw._K._38)_(Sd._Kfz._123).png>
  (a near-orthographic left side: turret facets, boxes, running gear; perspective, so not used for numbers).
- `photos/jarrett_luchs_cc0.png`: US Army / George B. Jarrett collection "FMCV 99 Lynx", CC0,
  <https://commons.wikimedia.org/wiki/File:Panzerkampfwagen_II_Ausf._L_%22Luchs%22.png> (front left, wartime).
- Bovington (chassis "4121"): `bov_morio_front_left.jpg`, `bov_morio_rear_right.jpg` (Morio, CC BY-SA 4.0),
  `bov_highbury.jpg` (David Holt, CC BY-SA 2.0, front), `bov_simonq_1/2.jpg` (Simon Q, CC BY 2.0), `bov_gaylard.jpg`
  (Michael Gaylard, CC BY 2.0), `bov_wilson_4121.jpg` (Alan Wilson, CC BY-SA 2.0), `bov_hermans.jpg` (Paul Hermans, CC BY-SA
  4.0), `bov_makizox.jpg` (Makizox, CC BY-SA 4.0).
- Saumur: `saumur_hollaender_cc0.jpg` (Matthias Holländer, CC0, left side), `saumur_totorvdr59.jpg` (CC BY-SA 4.0),
  `saumur_wilson_1/2.jpg` (Alan Wilson, CC BY-SA 2.0), `saumur_brodrecht.jpg` (Uwe Brodrecht, CC BY-SA 2.0). URLs in
  `sources.txt`.

**Published dimensions** (data/tanks/germany/luchs.json, Wikipedia "Luchs (tank)"): 4.63 x 2.48 x 2.21 m, road wheel
735 mm, ground clearance 0.40 m.

## Scale check

At 49.6 px/m the drawing's overall length (front mudguard tip 229.5 px to the rear end 459.5 px) is **4.64 m** (published
4.63), the width over the fenders in the top and front views 124 px = **2.50 m** (published 2.48), the road wheel 36-38 px
= 0.73-0.77 m (published 0.735) and the ground to wheel hub 0.40 m (published ground clearance 0.40). The heights differ
by 3 px between the side and the front view (front view higher); the model takes the side view (turret roof 2.08, hatch
tops 2.165 m; published overall height 2.21 "with the commander's hatch", 4.5 cm more).

## Measured dimensions

From the side / top / front views unless noted; y = metres forward of the origin (the midpoint of the overall length,
side view x 344.5 px), h = height above the ground; reading accuracy about +-2-4 cm (1 px = 2 cm); "est." = inferred.

| Item | Value (m) |
|---|---|
| Overall length | 4.64 (y +2.32 front mudguard tip / -2.32 muffler; model 4.645) |
| Width over fenders / over tracks | 2.50 / 2.46 (tracks 0.86-1.22 from the centre line, 0.36 wide, est. from the front view) |
| Lower hull | 1.50 wide (front view 228..301 px), belly h 0.40; lower nose plate to y 2.07 h 0.86, upper nose to y 2.10 h 1.08 (front view 393 / 380 px), glacis to the superstructure front at h 1.20 |
| Superstructure + engine compartment | 1.64 wide (front view 225..306 px), front plate y 1.24 -> 1.21, roof h 1.55 (side 95.5 px) to y -1.34, engine deck down to h 1.47 at y -2.17, upper rear plate overhanging back from its lower edge at y -1.86 h 0.89 |
| Fenders | |x| 0.75-1.25, h 1.24 (side 110.5 px), curved front mudguard to the tip (y 2.32, h 0.79), rear mud flaps sloping to y -2.15 h 0.76 |
| Stowage boxes | left: three X-braced boxes y +0.39..-0.61 and -0.82..-1.32 (D 600 photo, drawings), right: one long box +0.53..-1.48 (top view), |x| 0.83-1.23, top h 1.54 / 1.50 |
| Visor bar | three blocks across the superstructure front, 0.43 / 0.41 / 0.44 wide, 0.155 tall at h 1.28-1.43 (Bovington front photo) |
| Turret ring | y +0.05, x 0, h 1.55 (ring not drawn: middle of the turret base, side 303..382 px) |
| Turret | base y +0.84..-0.76 (1.60), 1.78 wide (front view 222..309 px, top 201..289 px), roof h 2.08 (0.53 above the ring), roof 1.32 wide; flat front plate 1.28 wide leaning back 12 deg; sides leaning in ~25 deg with triangular corner facets (drawing V-lines, D 600 photo); rear plate leaning in ~29 deg |
| Gun (2 cm KwK 38) | axis h 1.75 (side 85.5 px), 0.10 right of the centre line (top view; photos: gun right of centre, MG left), muzzle y 2.25 (drawing 2.21) = ring + 2.20 |
| Road wheels | dia 0.735, centres h 0.405, y +1.19, +0.645, +0.10, -0.445, -0.99 (hubs 285.5-394.5 px); wheels 1, 3, 5 inner row (x 0.925), 2, 4 outer row (x 1.135) |
| Sprocket (front) | y 1.76, h 0.625, teeth dia 0.80 (side 257 / 141 px), 16 teeth, six spokes |
| Idler (rear) | y -1.58, h 0.47, dia 0.58, eight spokes (side 422.5 / 148.5 px) |
| Track | 0.36 wide (est.), link pitch 0.10 (est., ~5 px), top run straight sprocket -> idler with 4 cm sag, above the wheel tops as drawn; loop 8.85 m = 88 links |

## Drawing-measured vs data (data/tanks/germany/luchs.json, estimates)

| Value | Model (drawing) | Data now | Data proposal (`luchs_variants.json` `data_proposal`) |
|---|---|---|---|
| Hull length x width x height | 4.64 x 2.50 x 1.55 | 4.63 x 2.48 x 1.40 | 4.64 x 2.50 x 1.55 |
| Hull front inset (ADR 0030) | front mudguard tip h 0.79 at y 2.32, nose 2.10 at h 1.08, superstructure front 1.21 at h 1.55 | from 0.7, top 0.7 | `front_inset_from_m` 0.85, `front_top_inset_m` 0.95 (slant from the mudguard tip to 0.16 m ahead of the superstructure front; the nose top sits 9 cm outside it) |
| Hull rear inset | rear: upper plate overhangs (top y -2.17, lower edge -1.86), muffler to -2.32 | none | `rear_inset_from_m` 0, `rear_top_inset_m` 0 (vertical) |
| Ring: pivot / height | +0.05 / 1.55 | -0.25 / 1.40 | +0.05 / 1.55 |
| Turret box (2 cm, tank `shape.turret`) | 1.60 x 1.78 x 0.53, centre -0.01 from the pivot (front plate to rear plate; hatches, smoke dischargers and gun collar outside) | 1.95 x 1.65 x 0.62, offset -0.05 | 1.60 x 1.78 x 0.53, `box_offset_m` -0.01 |
| Muzzle height / ring-to-muzzle (2 cm) | 1.75 / 2.20 (drawing 2.16) | 1.62 / 2.2 (gun file) | `shape.muzzle` height 1.75, barrel 2.2 (no configuration override needed) |
| gun_50 configuration | `Turret_l_50`, box 2.05 x 1.84 x 0.58 centre -0.045 (Saukopf nose y 1.03 to the rear plate -1.02), muzzle h 1.84, ring-to-muzzle 3.35 | turret 2.4 x 1.95 x 0.65 offset -0.2, muzzle h 1.72, barrel 3.6 (gun file) | `"model": {"turret": "l_50"}`, `shape.turret` {2.05, 1.84, 0.58, `box_offset_m` -0.045}, `shape.muzzle` {height 1.84, barrel 3.35} |
| Kit luchs_front_plate | hull plates + a turret plate per turret | `model_parts` ["front_plates"] | `model_parts` ["front_plates", "front_plates_turret"] (VariantAssembly takes one `Kit_` node per model part, so the turret plate needs its own part name) |

`build_luchs.py` applies the proposal over the data file in memory and prints `DATA file ...` lines where the file
differs; `check_variants.gd -- luchs --proposal res://assets/source/tanks/specs/luchs_variants.json` does the same.

## Modelling method (as applied)

1. The findblueprints sheet cut into side / top / front / rear with one scale (49.6 px/m) and origin (`views.json`); metric
   grid crops (`/data/art/work/panzer_lanes/models_t2/luchs/tools/grid.py`) for reading coordinates.
2. Every part placed on the views and written as coordinates into `assets/source/tanks/specs/luchs.json` by a scratch
   generator (`/data/art/work/panzer_lanes/models_t2/luchs/tools/make_spec.py`): side profiles extruded across the hull
   (lower hull, superstructure), the turret shells as convex hulls of measured base / roof points (the side and the
   designed turret's planes also place the smoke dischargers, the jerrycan rack and the turret numbers), boxes on the
   sloped plates, lathes and cylinders. Shapes the drawing does not show come from the photos (visor bar, muffler on the
   left of the rear plate, rack on the turret left rear, hub caps of the inner wheel row).
3. `assets/source/tanks/build_luchs.py` turns the spec into the glbs (headless; two builds are byte-identical). It imports
   `build_pz4g.py` (part types, track loop, checks, B047 / B053 fixes) and `build_pz2.py` (data proposal, finalize) and adds
   the VK 13.03 running gear (interleaved wheels in two rows, torsion-bar arms, spoked sprocket and idler, no return
   rollers), the part key `edge_wear: false` and the variants build with designed turrets, per-gun trunnion / axis and kits.
4. Overlay of orthographic renders on the drawing (x4 upscale, 198.4 px/m), distance from every model silhouette pixel to
   the nearest drawn line: **side p50 1.0 / p95 9.6 cm, top 3.0 / 22.7, front 1.5 / 16.1, rear 2.0 / 16.1**. The p95 tails:
   the muffler (photos: on the left of the upper rear plate; the drawing has a round silencer at the rear top and its
   exhaust in the middle of the rear plate), the smoke dischargers (not on this sheet, on the second one), the turret
   jerrycan rack (photos), the front mudguard curve (3-5 cm), the drawn antennas and the right rear fender stowage (not
   modelled).

## Designed parts (the 5 cm fit, never built)

The `gun_50` configuration is a game fit: the 5 cm KwK 39 L/60 was ordered for the Luchs from vehicle 101 (April 1943) in a
new Daimler-Benz turret, and none was completed. Designed small, everything else stays on the drawing:

- **Turret `Turret_l_50`** (DESIGNED): a sloped hexagonal welded turret, 2.00 long and 1.84 wide at the base, roof h 2.13
  (0.58 above the ring; the Luchs turret 1.60 x 1.78 x 0.53), front plate 30 deg, sides 22 deg, rear 15 deg, on the same
  ring and pivot. Borrowed from the nearest relative: the Daimler-Benz turret of the VK 16.02 Leopard that became the
  Sd.Kfz. 234/2 Puma turret (the 1943 Daimler-Benz design for the same 5 cm KwK 39/1 on a reconnaissance vehicle: sloped
  hexagonal plan, cast Saukopf mantlet, three smoke dischargers per side), in the Luchs turret's language (flat welded
  plates, the same roof hatches and jerrycan rack, the same smoke-discharger layout). References for the borrowed
  pieces: Wikipedia "Sd.Kfz. 234" (Puma, 5 cm KwK 39/1 L/60), "VK 16.02 Leopard" (the Daimler-Benz turret). The 5 cm gun's
  breech and recoil sit behind the ring centre as in the Puma; the hull (incl. the hatches valka.cz says moved forward)
  is unchanged.
- **Gun `Gun_kwk39_l60`** (DESIGNED fit of the real gun, extras `turret` l_50): 5 cm KwK 39/1 L/60 as on the Puma: 3.0 m
  tube (60 calibres) with the Puma's double-baffle muzzle brake, in a cast Saukopf (convex part, 0.41 long, r 0.24 at the
  front plate to 0.09 at the nose, flat lower chin 0.165 below the bore as on the Puma, dunkelgelb); axis h 1.84 (higher
  than the 2 cm's 1.75 so the Saukopf clears the hull roof at -10 deg); muzzle = ring + 3.35 (1.08 m past the mudguard tip).
  **Readability exception (guns read apart, round 2)**: tube r 0.065 -> 0.058, brake r 0.092 (real tube ~0.045), so on the
  same hull the 5 cm is clearly thicker than the 2 cm (r 0.056) as well as 1.15 m longer; dark steel. At the game camera
  the 5 cm is a long thick dark line with a brake knob over a bigger, sloped turret, the 2 cm a short stub at the hull nose.
- **Kit `Kit_front_plates_turret_l_50`**: two 20 mm cheek plates either side of the Saukopf (designed for the designed
  turret).
- Not covered by the overlay (no drawing): the whole 5 cm turret, gun and its kit plates.

## Kit (luchs_front_plate)

`Kit_front_plates` (Hull): 20 mm plates over the superstructure front (the visor bar stands proud), the upper nose and the
front of the glacis, with bolts on the nose plate; `Kit_front_plates_turret_l` (Turret, for `l`): a plate over the turret
front plate (gun collar and MG pass through). Source: Wikipedia "Luchs (tank)" (20 mm plates on the front in some units);
plate shapes estimated. All kit plates are one value step darker (vertex shade x0.78, `luchs_variants.json`
`vertex_shade`: bolted-on plates in other paint) so the kit shows in close-ups (at the game camera it is not readable, as the pz4g cheek plates; B158). Hit-box effect: the hull front moves 2 cm (y 2.124 at the nose plate) and the turret front 2 cm:
no data change proposed.

## Clearance (gun vs hull / tracks / wheels, 5 deg traverse steps)

`/data/art/work/panzer_lanes/models_t2/luchs/tools/clearance.py`:

- 2 cm (-9.5 / +20): clear at 0, +20 and down to -6 deg everywhere. At -9.5 deg it grazes the superstructure roof front
  corners at 40 / 330 deg (about 1 cm) and touches the engine deck / rear boxes over the rear arc 130-230 deg.
- 5 cm (-10 / +20): clear at 0, +20 and down to -6 deg everywhere. At -10 deg the tube touches the rear deck over the rear
  arc from 160 deg (round 2: the flat chin removed the hidden roof contact inside the turret).
- Proposal for the sim / data (not this task): limit depression over the rear arc (130-230 deg) to -6 deg for both guns,
  or accept the contact (not visible at the game camera).

## Godot check

`godot --headless --path . --import`, then:

```
godot --headless --path . --script res://assets/source/tanks/check_variants.gd -- luchs --proposal res://assets/source/tanks/specs/luchs_variants.json
COMBO gun_20/kwk38_l55_20 no kits              hull base  turret l     tris  11276  muzzle 2.200 (data 2.200)  ok
COMBO gun_20/kwk38_l55_20 luchs_front_plate    hull base  turret l     tris  11552  muzzle 2.200 (data 2.200)  ok
COMBO gun_50/kwk39_l60 no kits                 hull base  turret l_50  tris  11668  muzzle 3.350 (data 3.350)  ok
COMBO gun_50/kwk39_l60 luchs_front_plate       hull base  turret l_50  tris  11988  muzzle 3.350 (data 3.350)  ok
CHECK luchs: 4 combinations, 0 failures, 0 configurations skipped (no model yet)
```

Without the proposal: 4 / 4 failures, all from the data (ring 1.40 @ -0.25 vs 1.55 @ +0.05; gun_50 without
`model.turret` l_50 and with the gun file's 3.6 barrel). `check_weathering.gd -- luchs luchs_variants`: Hull alpha mean
0.72, tracks 0.33-0.34, wheels 0.30, turret 0.90, gun 0.95, variants alike (kit hull plates 0.60). Build CHECK lines (ring
y / h, gun axis, muzzle, hull roof, turret height, 5 cm gun axis) all ok against the proposal. The `.glb.import` files map
`tank_palette` / `tank_track` to the shared materials as pz2's.

## Triangles

| Node | Count |
|---|---|
| Hull | 1,760 |
| Turret (Turret_l / Turret_l_50) | 1,048 / 1,152 |
| Gun (2 cm / 5 cm) | 356 / 644 |
| TrackL / TrackR | 1,508 each |
| WheelsL / WheelsR | 2,548 each |
| Kits (hull / turret l / turret l_50) | 232 / 44 / 88 |
| **Total** | **11,276** (5 cm 11,668; with the kit 11,552 / 11,988) |

## Paint and readability

pz4g scheme as pz2 / pz3: dunkelgelb with `ger_late_patches` on the hull, `ger_late_turret` on the turret (shift 1.9 m),
plain running gear, edge highlights from the bevels (none on thin straps / plates: part key `edge_wear: false`),
`paint.weathering` with the palette defaults, the muffler in `exhaust_rust`. Vertex shade: dark band at the turret base
(x0.4 up to 0.14 m), guns x0.85, hull roof / deck x0.8 against the turret roof. Balkenkreuz on the middle left box, on the
right long box and on the right half of the upper rear plate (the muffler stands on the left); "112" on both turret sides.
**Guns (readability exception)**: the 2 cm as the pz2's (tube r 0.056, sleeve 0.07, collar 0.105, flash-hider block 0.07;
real tube r 0.0225); the 5 cm r 0.065 -> 0.058 (round 2), thicker than the 2 cm on the same hull.

## Team plate proposals (`data/view/models.json`, Turret node frame: x right, y up from the ring, z = -forward)

- `l` (base, `luchs`): on the flat roof between the two hatches and in front of them: `team_plate_position_m`
  [0.0, 0.535, -0.18], `team_plate_size_m` [0.60, 0.22] (the periscope moved onto the sloped front roof for it).
- `l_50` (`configurations.gun_50`): on the flat roof ahead of the hatches, between the periscopes:
  `team_plate_position_m` [0.0, 0.585, -0.07], `team_plate_size_m` [0.60, 0.24].

## Known gaps (round 1)

- The drawing is a 661 px preview: readings +-2-4 cm; heights from the side view (the front view reads 5 cm higher).
- Gun lateral offset: the top view and the Bovington photos put the gun right of the centre line, the front view of the
  sheet shows it left; built 0.10 right (the sim ignores it, B067).
- The track's top run is straight above the wheels as drawn; on the museum tanks it rests on the wheels.
- Muffler from the Bovington photos (left of the upper rear plate), not the drawing's.
- Smoke dischargers (second drawing, data `model_dims_m`) are not on the museum tanks; they make the turret read wider
  from above.
- No antennas (they cross the gun's sweep), no tools / jack / spare links.

## Rebuild

```bash
python3 /data/art/work/panzer_lanes/models_t2/luchs/tools/make_spec.py   # scratch generator -> specs/luchs*.json
blender -b --factory-startup -P assets/source/tanks/build_luchs.py -- --spec assets/source/tanks/specs/luchs.json --out assets/models/tanks/luchs.glb
blender -b --factory-startup -P assets/source/tanks/build_luchs.py -- --spec assets/source/tanks/specs/luchs.json \
    --variants assets/source/tanks/specs/luchs_variants.json --out assets/models/tanks/luchs_variants.glb
godot --headless --path . --import
```

Review renders and sheets: `/data/art/work/panzer_lanes/models_t2/luchs/tools/` (`renders.py`, `overlay.py`, `sheets.py`,
`capture_game.gd`, `clearance.py`, `grid.py`); work dir, not in git.

## Critique log

- Round 1 (modeller): first build. Critic pack `/data/art/work/panzer_lanes/models_t2/luchs/critic_r1/`.
- **Critic round 1** (`/data/art/work/panzer_lanes/models_t2/critic_round1_luchs.md`): ready for David (2 cm and the designed
  5 cm), no fix-now. Backlog (S4): 5 cm tube thinner than the 2 cm; Saukopf reads as a ball on a plate; kit not readable at
  the game camera; rack a solid box; inner hub caps ~10 cm proud. Taste for David: smoke dischargers, photo muffler, Puma-style
  turret (critic recommends keeping it).
- **Round 2** (modeller, orchestrator's list; the Puma-style turret, smoke dischargers and photo muffler stay as questions
  for David): 5 cm tube r 0.065 -> 0.058, brake r 0.092; Saukopf 0.1 m shorter (nose y 1.03) as a convex part with a flat
  chin 0.165 below the bore (gun_50 turret box 2.05 long, offset -0.045); kit plates one value step darker (x0.78); the
  turret rack an open frame (rails, posts) with two jerrycans on both turrets; inner-row hub caps end at x 1.11 (were 1.16,
  inside the outer row's disc face now, as on the photos). 11,276 / 11,668 tris (max 11,988 with the kit). Checks 4 / 0,
  two builds byte-identical. Critic pack `/data/art/work/panzer_lanes/models_t2/luchs/critic_r2/`.

## Texture bake (2026-12-03, texture-rollout)

Baked, painted, weathered textures as pz4g / m4_75 ([ADR 0039](../../decisions/0039-baked-tank-textures.md), recipe
[TEXTURE_GUIDE](../../process/TEXTURE_GUIDE.md)), base and every variant part in one 2048² atlas
(`assets/textures/tanks/luchs/`, `assets/source/tanks/bake/luchs.json`). pz4g scheme (Dunkelgelb + the spec's patches), crosses and "112" painted in (also on the designed `Turret_l_50`, from the base spec's turret markings); camo option pz4g spray3 (off); pz4g chips; cast Saukopf (`Gun_kwk39_l60`). Mud band as pz3 (deck 1.55 m): `mud_z` [0.4, 1.1], `splash_z` 1.4, `film.z` [0.4, 1.4], `top_cut_z` [1.55, 2.1, 0.45]. 166 px/m. On screen (175,158,121). Tris 11276 / 11552 / 11668 / 11988 -> 11078 / 11354 / 11578 / 11898. check_textures 0 failures (16.0 MB VRAM,
21.3 with the camo albedo; 7-9 draw calls), check_variants unchanged; critic tier 2: ready. Review: `review/texture_rollout_2026-12-02/` `30_luchs_closeup.png`, `70_luchs_camo.png`.

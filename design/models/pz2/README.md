# pz2
- Date: 2026-12-01 (round 1, fix round 2)
- Made by: modeller for models-t0
- What: Panzer II Ausf. F (tier 0 German light), reference-driven model built with the blueprint-plane method:
  `assets/models/tanks/pz2.glb` (base, 2 cm KwK 30/38) and `assets/models/tanks/pz2_variants.glb` (ADR 0025: `Turret_f`,
  `Turret_f_37`, `Gun_kwk38_l55_20`, `Gun_kwk36_l45_37`)
- Source / licence: own work; references linked only, never committed
- Status: ready for David (critic round 2, critic-expert); final touches done

**For David** (side-by-side sheets with the photos, local only, not in git):
`/data/panzer_lanes/review/models_t0_2026-11-30/pz2_01_compare_photos.png` (look at this first), `pz2_02`-`pz2_08`,
`pz2_lineup.png` (next to the Pz IV G and the M4 at the same scale).

## Look at these first (model only)

1. `compare_photos.png`: the Bovington Ausf. F photo angles (front right, rear right); with the photos:
   `.../models_t0_2026-11-30/pz2_01_compare_photos.png`.
2. `game_view_default.png`: follow camera pitch 55 deg, fov 40, 103 m (same camera as pz4g: a 5.92 m hull ~100 px at
   2560x1440); the Pz II is 79-91 px long. `game_view_far.png`: 155 m, 52-61 px. Since the realism opt-in both are
   Godot captures with the shared tank surface shader and the duel light
   (`/data/art/work/panzer_lanes/pz2/tools/capture_game.gd`); the close-ups and `variants.png` are Blender renders with
   the weathering preview (`render_views.py --weathering preview`, a hint of the shader only).
3. `closeup_front34.png`, `closeup_rear34.png`, `closeup_side.png`, `closeup_top.png` (approval light).
4. `blueprint_overlay.png`: orthographic side / top / front / rear of the model with dimension lines (model only: the
   drawings' licences are unknown, so the version over the drawing with the silhouette distances is only in the review
   folder, `.../models_t0_2026-11-30/pz2_06_blueprint_overlay.png`).
5. `variants.png`: 20 mm (real) vs 37 mm (designed) at 3/4, side, mantlet close-up and the game camera.
6. `poses.png`: turret and gun at the traverse and elevation extremes. `lineup.png`: next to pz4g and m4_75.

## References

All files in `/data/art/cache/pz2/` (outside git), list with URLs in `/data/art/cache/pz2/sources.txt`. Proportions
only; never traced mesh-for-mesh or shipped.

**Primary drawing**: `blueprints/ddb_pz2c.gif`, 1013x1412, Pz.Kpfw. II **Ausf. C** 4-view with a scale bar (side, top,
front, rear on one sheet), <https://drawingdatabase.com/panzer-ii/>; author and licence: unknown, check. The C shares
the F's running gear, hull sides, rear, turret shell and gun; it does **not** show the F parts (one-piece superstructure
front, flat nose plate, cupola, turret bin; the bin is no longer modelled, see "Turret bin removed"): those come from the Ausf. F sources below. Views cut and aligned in
`blueprints/views.json` (200 px/m, origin = midpoint of the overall length on the ground).

**Ausf. F drawings** (secondary, small): `blueprints/findbp_pz2f.jpg` (findblueprints.com 4-view preview, 661x492, licence
"Creative Commons" unspecified: unknown, check), `blueprints/wh_f_views.png` (warhistory.org book colour plate of a 6th
Panzer Division F, top / front / rear / side; unknown, check), `blueprints/warhistory_c_f_comparison.png` (C vs F upper hull
and turret; unknown, check).

**Photos** (Wikimedia Commons, the Bovington Tank Museum Ausf. F, chassis 28434):

- front right: `photos/bovington_wilson_28434.jpg`, Alan Wilson, CC BY-SA 2.0,
  <https://commons.wikimedia.org/wiki/File:Panzer_II_Aus_F_(Chassis_No_28434)_(35738634874).jpg>
- front right, mantlet and visors: `photos/bovington_vauxford_nobg.jpg`, Vauxford, CC BY-SA 4.0,
  <https://commons.wikimedia.org/wiki/File:Panzer_II_Tank_Ausf_F_noBG.jpg>
- rear right: `photos/simonq_1.jpg`, Simon Q, CC BY 2.0,
  <https://commons.wikimedia.org/wiki/File:Sd_Kfz_121_Panzerkampfwagen_II_Ausf_F_(Panzer_II)_(4536135405).jpg>
- extra: `simonq_2.jpg` (Simon Q, CC BY 2.0), `bovington_hermans.jpg` (Paul Hermans, CC BY-SA 4.0), `bovington_llewelyn.jpg`
  (Hugh Llewelyn, CC BY-SA 2.0), `alamein_awm_pd.jpg` (captured Pz II, El Alamein 1942, public domain).

**Published dimensions** (wardrawings.be PzKpfw II Ausf. F page, panzernet.net, tanks-encyclopedia.com): 4.81 x 2.28 x
2.15 m, ground clearance 0.34, road wheel 550 mm, track 300 mm wide, 90 mm pitch, 106 links, ground contact 2.40 m.

## Scale check

The sheet's printed scale bar reads 199.5 px/m; the running gear confirms **200 px/m**: road wheel 110 px = 0.55 m
(published 550 mm), track pitch ~18.3 px = 0.090 m (90 mm), first to last wheel centre 475 px = 2.38 m (ground contact
2.40), and the track loop built round the measured sprocket, idler, wheels and rollers is **9.540 m = 106.0 links of
0.090 m** (published 106 links). Width over the tracks 444 px = 2.22 m (Ausf. C published 2.22).

At that scale the sheet's overall length is **4.60 m** (published 4.81) and the C's turret top 1.90 m (published C 1.99,
F with cupola 2.15). The length and height are 4 % short of the published figures while four running-gear dimensions
fit. Round 1 followed the C sheet (4.62 m, 1.965 m with the cupola). Round 2 follows the Ausf. F side drawing
(`wh_f_views.png`, ~190 px/m from the wheel pitch, the critic's reading, +-4 cm) where it differs: turret roof 1.88
(C sheet 1.81), cupola top 2.025, and 0.10 m more tail behind the idler: **4.72 x 2.20 x 2.025 m** against the published
4.81 x 2.28 x 2.15. Running gear, hull front and superstructure stay on the C sheet.

## Measured dimensions

From the primary drawing unless noted; y = metres forward of the hull centre, h = height above ground; reading accuracy
about +-2 cm; "F" = from the Ausf. F photos / drawings, "est." = inferred.

| Item | Value (m) |
|---|---|
| Overall length (fender to fender) | 4.72 (y +2.31 / -2.41; the C sheet 4.60, the rear lengthened 0.10 after the F side drawing, round 2); model 4.735 with the muffler. Origin kept on the C sheet's midpoint, so the hull box centre is 5 cm behind it |
| Track front / rear (outside the track) | y +2.19 / -2.25 |
| Width over fenders / over tracks | 2.20 / 2.17 (tracks 0.785-1.085 from the centreline, 0.30 wide) |
| Lower hull width / belly | 1.41 / h 0.355 |
| Nose plate (F) | flat, 13 deg, top edge y +2.22 h 0.98, lower nose back to the belly at y +1.95 (F photos; armour tables) |
| Glacis | from the nose top to the superstructure front, 6.6 deg (F drawing / photos) |
| Superstructure front plate (F) | one plate across 1.89, y +1.38 (base h 1.06) to +1.33 (roof h 1.37), 9 deg; driver's visor left (centre x -0.51) and dummy visor right (x +0.10), each 0.55 x 0.15 (Bovington photos, 6.4:1 plate) |
| Fighting compartment | 1.89 wide (front view: left side at -0.945), overhangs the tracks, to y -0.55 (top view), roof h 1.37 (side 1.36, F drawing 1.40) |
| Engine compartment | 1.48 wide (top view +-0.74), roof slopes from h 1.37 at y -0.68 to the 1.30 deck at -1.26; deck to -2.07, sloped rear plate to y -2.25 h 1.10 (round 2: +0.10, F side drawing ~0.58 m of tail behind the idler centre) |
| Fenders | h 1.10 front to y -1.1, down to 1.03 at -2.15 and 0.965 at the rear end (-2.41); the front section drops to 0.955 at y +2.31, a web closes it to the glacis |
| Turret ring centre | y +0.22, x -0.06 (top view: turret 6 cm left of the centreline), h 1.37 (ring not drawn: middle of the turret base) |
| Turret | base 1.27 wide, from y +0.50 (lower front plate) / +0.97 (mantlet drum front) to -0.47; roof h 1.88 (0.51 above the ring; C sheet 1.81, Ausf. F side drawing ~1.90, round 2), roof sides +-0.47, 18 deg sides, long rear chamfers |
| Mantlet drum | horizontal drum r 0.135 round y +0.835 h 1.645, 1.06 wide; flat mantlet face h 1.525-1.755; gun 12 cm left of the ring centre, MG34 30 cm right of it (Bovington photos) |
| Cupola (F) | Ø 0.60, centre y -0.03 on the turret centreline, top h 2.025 (F drawing ~2.0), 8 periscopes |
| Turret bin (F) | not modelled since 2026-12-02 (David); was y -0.36 to -0.95, h 1.46-1.83, 0.80 wide (both F drawings; the Bovington tank has none) |
| Turret rear plate | 14.8 deg, base y -0.47 (0.76 wide) to roof y -0.335 (0.56 wide); vision flap with slit centred on it, 0.275 x 0.175, centre h 1.69 (C sheet rear view and C turret plan; the side ports' height band) |
| Gun axis / muzzle | h 1.62 / y +1.80 (flash hider tip; sleeve with rings 0.98-1.33, tube, flash hider 1.675-1.80) |
| Road wheels | Ø 0.55, centres h 0.32, y +1.128, +0.533, -0.058, -0.653, -1.248 (pitch 0.595) |
| Return rollers | Ø 0.22, y/h +1.034/0.881, +0.259/0.890, -0.417/0.860, -1.119/0.831 |
| Sprocket (front) | centre y +1.78 h 0.618, disc Ø 0.66, teeth Ø 0.77, track wrap Ø 0.83; dished disc with a bolt ring (F photos) |
| Idler (rear) | centre y -1.90 h 0.559, Ø 0.60; dished disc on the F (Bovington; the C drawing is spoked) |
| Track | 0.30 wide, belt 0.045, upper run top h 1.035; guide horns hang 6 cm below the upper run |

## Drawing-measured vs data (data/tanks/germany/pz2.json, origin/main 64b2db9, estimates)

| Value | Model (drawing) | Data now | Data proposal (`pz2_variants.json` `data_proposal`) |
|---|---|---|---|
| Hull length x width x height | 4.72 x 2.20 x 1.37 (overall height 2.025 with the cupola) | 4.81 x 2.28 x 1.30 | 4.72 x 2.20 x 1.37 |
| Turret length x width x height | 1.435 (shell rear -0.47 to mantlet face +0.965; with the old bin 1.91) x 1.27 x 0.51 | 1.75 x 1.55 x 0.62 | 1.435 x 1.27 x 0.51, `box_offset_m` +0.028 (was 1.91 / -0.215 with the bin; the data file took those since) |
| Ring: pivot / height | +0.22 / 1.37 | -0.10 / 1.30 | +0.22 / 1.37 |
| Muzzle height | 1.62 | 1.58 | 1.62 |
| Ring to muzzle, 20 mm (`kwk38_l55_20`) | 1.58 | 2.2 | 1.58 |
| Ring to muzzle, 37 mm (`kwk36_l45_37`) | 2.08 (designed) | 2.3 | 2.08 |
| gun_37 configuration | uses `Turret_f_37` | no `model` | `"model": {"turret": "f_37"}` |

The build applies the proposal over the data file in memory and prints `DATA file ...` lines where the file differs;
`check_variants.gd -- pz2 --proposal res://assets/source/tanks/specs/pz2_variants.json` does the same (the proposal's
`tank` keys replace the file's). Without the proposal the contract check fails on the ring (1.30 vs the model's 1.37)
and the barrel lengths. The 20 mm data length 2.2 is the visible length guess of the historical notes plus the old
pivot; the drawing's muzzle is 1.58 m from the ring. The 37 mm is 0.50 m longer than the 20 mm (the real KwK 36 tube is
0.6 m longer than the KwK 30's), not 0.2 m as the configuration note says.

## Modelling method (as applied)

1. The C sheet cut into side / top / front / rear with one scale (200 px/m) and origin (`views.json`); metric grid crops
   of each view (`/data/art/work/panzer_lanes/pz2/tools/grid.py`) for reading coordinates.
2. Every part placed on the views (top, side, front / rear) and written as coordinates into
   `assets/source/tanks/specs/pz2.json` by a scratch generator (`/data/art/work/panzer_lanes/pz2/tools/make_spec.py`):
   side profiles extruded across the hull (lower hull, fighting and engine compartments), the turret shell as a convex
   hull of measured base / mid / roof points, boxes on the sloped plates, lathes and cylinders. The F parts come from the
   F drawings and the Bovington photos.
3. `assets/source/tanks/build_pz2.py` turns the spec into the glb (headless, deterministic: two builds are
   byte-identical). It imports `build_pz4g.py` for the part types, the track loop, checks and B047 fixes and adds the
   Pz II running gear (5 swing-arm wheels with quarter-elliptic leaf springs, single-ring sprocket on a dished disc,
   dished idler, 4 return rollers, one guide-horn row).
4. Overlay of orthographic renders on the drawing at 200 px/m, distance from every model silhouette pixel to the nearest
   drawn line (round 2): side p50 1.5 / p95 17.4 cm, top 1.0 / 18.0, front 1.5 / 11.5, rear 1.0 / 12.0 (round 1: 1.0 /
   12.0, 1.0 / 12.5, 1.5 / 10.5, 1.0 / 9.5). The p95 tails are the parts that deliberately leave the C sheet: the F
   parts it lacks (one-piece front plate, cupola, bin, flat nose), the round-2 taller turret and longer rear (Ausf. F
   side drawing), the thicker guns, the fender stowage boxes and headlights.

## Designed parts (the 37 mm fit, never built)

No Panzer II carried a 3.7 cm gun; the game's `gun_37` configuration is a fictional fit, designed small:

- **Gun `Gun_kwk36_l45_37`**: the real 3.7 cm KwK 36 L/45 of the Pz III Ausf. E-G (the PaK 36 tube): 1.72 m tube, muzzle
  1.30 m out of the mantlet (y +2.30, the fender tip), no muzzle brake (as on the real gun), heavy recoil sleeve
  r 0.10 for 0.36 m, tube r 0.08 -> 0.072 (readability exception like the 20 mm's: clearly thicker and longer than the
  20 mm from above), dark steel like the base gun. Borrowed from: Wikipedia "3.7 cm KwK 36" (tube length, no brake), Saumur Pz III Ausf. F photos on Commons
  (`File:Panzer III Ausf.F '125 red'. Musée des Blindés, Saumur ...`), PaK 36 photos (`File:Pak 35-36 Saumur 1.JPG`).
- **Turret `Turret_f_37`**: the base turret with a reinforced mantlet: face 4 cm thicker and 10 cm taller over the gun,
  a bolted cover plate (0.34 x 0.24, six bolts) round the larger gun opening (collar r 0.125), the sight block and MG34
  moved 9 / 3 cm to the right. Borrowed from the Pz III Ausf. E-G 3.7 cm mantlet (flat bolted plate, round sleeve opening). Same turret
  shell, drum and ring: the gun sits in the 2 cm gun's place (trunnion unchanged), the breech fits the Pz II's 1.0 m
  ring only in the game.
- Plausibility: clearance checked numerically (`/data/art/work/panzer_lanes/pz2/tools/clearance.py`: gun mesh vs Hull,
  tracks and wheels, every 5 deg of traverse at the data depression and elevation). 20 mm (-9.5 / +20): clear
  everywhere. 37 mm (-10 / +25): clear over the front and both sides (no contact with the fender stowage boxes); over the
  rear deck (traverse 150-210 deg) the muzzle ring touches the engine deck / louvres at -10 deg by up to ~3 cm; -8 deg
  clears everywhere. Proposal for the sim / data: limit depression over the rear arc to -8 deg (as real turrets had), or
  accept the 3 cm contact (not visible at the game camera). Reading: the 37 is 0.5 m longer and visibly thicker, both
  in dark steel; at the game camera it shows past the hull nose (`variants.png` bottom row).
- Not covered by the overlay (no drawing): the whole 37 mm gun and mantlet; also the F parts listed above (F drawings /
  photos only).

## Turret bin removed (David, 2026-12-02)

David: "The Pz II should not have that box on the turret; it can be removed." The spec parts `bin`, `bin_lid`,
`bin_latch` are gone from `specs/pz2.json` (the variants spec has no bin parts of its own, so `Turret_f` and
`Turret_f_37` lose it too). The turret rear is the plain shell rear plate of the C sheet (14.8 deg, unchanged points)
with the part the bin covered: a **vision flap with slit** centred on the rear plate (`rear_vision_flap`,
`rear_vision_slit`; ddb C sheet rear view 0.275 x 0.175 m, C turret plan "Sehklappe mit Sehschlitz"), at h 1.69 like the
side ports (raised with them in round 2; the C sheet has it at 1.57 under its lower roof). The turret number "213"
(0.14 high, was 0.15 on the bin) moved to both rear side plates, centred at h 1.65 on their diagonal fold (two
triangles 10 deg apart; marking frame = their bisector); none on the rear plate (the flap is there). Nothing else
moved: every node transform, muzzle and every mesh except `Turret` / `Turret_f` / `Turret_f_37` is identical to the
previous build (checked per node). Triangles: Turret 1,096 -> 962, f_37 1,172 -> 1,038, total 9,972 -> 9,838
(37 mm 10,048 -> 9,914). Side-view overlay of the turret rear on the C sheet: p50 0.5 / max 3.5 cm (with the bin
11 / 30); whole side view p50 1.5 / p95 13.5 cm (was 17.4); top / front / rear unchanged. Measured turret box (data
`shape.turret`): length 1.435, width 1.27, height 0.51, `box_offset_m` +0.028 (in the `data_proposal`). Team plate:
the old position on the bin lid now hangs behind the turret; proposal on the front roof between the cupola and the
front edge, `team_plate_position_m` [0.0, 0.53, -0.25], `team_plate_size_m` [0.34, 0.30] (clear of the vent and the
signal port by 1-2 cm, 5 cm ahead of the cupola). Renders before / after:
`/data/art/work/panzer_lanes/texture_rollout/pz2_bin/` (work dir). The model renders in this folder still show the
bin until they are refreshed; the baked glbs need a re-bake.

## Godot check

`godot --headless --path . --import`, then:

```
godot --headless --path . --script res://assets/source/tanks/check_variants.gd -- pz2 --proposal res://assets/source/tanks/specs/pz2_variants.json
COMBO gun_20/kwk38_l55_20 no kits   hull base  turret f     tris   9972  muzzle 1.580 (data 1.580)  ok
COMBO gun_37/kwk36_l45_37 no kits   hull base  turret f_37  tris  10048  muzzle 2.080 (data 2.080)  ok
CHECK pz2: 2 combinations, 0 failures
```

Node tree (`/data/art/work/panzer_lanes/pz2/tools/check_glb.gd`): `pz2 > Hull > {TrackL, TrackR, Turret (-0.06, 1.37,
-0.22) > Gun (-0.12, 0.25, -0.615) > Muzzle (0, 0, -0.965), WheelsL, WheelsR}`, Muzzle global (-0.18, 1.62, -1.80)
(unchanged in round 2);
tracks on `tank_track.tres`, the rest on `tank_palette.tres` (the `.glb.import` files map the shared materials like
pz4g's). Build CHECK lines (ring y / h, gun axis, muzzle, hull roof, turret height) all ok against the proposal.

## Triangles

| Node | Round 1 | Round 2 |
|---|---|---|
| Hull | 1,992 | 2,008 |
| Turret (base / f_37) | 1,096 / 1,172 | 1,096 / 1,172 |
| Gun (20 mm / 37 mm) | 356 / 308 | 308 / 308 |
| TrackL / TrackR | 1,708 each | 1,672 each |
| WheelsL / WheelsR | 1,788 each | 1,608 each |
| **Total** | **10,436** (37 mm 10,464) | **9,972** (37 mm 10,048) |

Cuts: round 1 12-sided road wheels, one guide-horn row, 60 track points, no wheel bolts; round 2 10-sided road wheels
(as pz4g), 54 track points, 2 instead of 3 leaf-spring parts per wheel, 10-sided muffler, 4 louvre slats; the fender
web (round 2) added 48.

## Paint and readability

Same as pz4g: dunkelgelb with `ger_late_patches` on the hull, `ger_late_turret` on the turret and gun (shift 1.9 m),
plain running gear, edge highlights from the bevels. Vertex shade: dark band at the turret base (x0.34 up to 0.16 m),
darker mantlet face (x0.74), gun x0.72, hull roof / deck x0.76 against the turret roof. Balkenkreuz on both
superstructure sides and on the left half of the rear plate under the muffler (clear of the tailpipe), "213" (0.14 high) on both rear side plates of the turret (on the bin sides and rear until 2026-12-02).

**Guns (readability exception, round 2)**: both tubes in `steel_dark` (x0.85), the Bovington tank's barrel is black.
20 mm: sleeve r 0.075 with rings, tube r 0.056, a 0.18 m flash-hider block r 0.07 (real tube r 0.0225); 37 mm: sleeve
r 0.10, tube r 0.08 -> 0.072. At the default game camera both are >= 2 px wide; the 20 mm ends at the hull nose
(the real gun has no overhang), the 37 mm 0.5 m further, past the nose.

## Realism pass (opt-in, 2026-12-01)

Opted in like pz4g ([art_style "Realism pass"](../../specs/art_style.md#realism-pass-2026-12-01)): `paint.weathering`
with the palette defaults (dust / mud mask in the vertex alpha); the `.glb.import` files already map `tank_palette` /
`tank_track` to the shared ShaderMaterials on `tank_surface.gdshader` (same settings as pz4g's); the 64 px link track
texture and the B053 bevel rule (normals before the bevel) come from the shared builder (`build_pz2.py` used
`deterministic()` from the start). No shape or paint changes. `check_weathering.gd`: Hull alpha min / mean / max
0.20 / 0.66 / 0.96, tracks 0.34, wheels 0.34-0.35, turret 0.86, gun 0.94 (pz4g: hull 0.77, tracks 0.36, wheels 0.37,
turret 0.89). The hull is muddier than pz4g's because the whole Pz II hull side sits in the default `mud_high` band
(up to 1.3 m, tuned on the 1.74 m Pz IV): in the Blender preview the camo on the hull sides and the dark tyres wash out
to tan; in Godot (`/data/art/work/panzer_lanes/pz2/r4/gclose/`) the camo and the darker tyres still read. A per-tank
`paint.weathering` override (e.g. `mud_high` [0.45, 0.6, 1.0]) is the lever if David finds it too dirty; not changed.
Recipe points not applied (no look changes this step): small studs remain on the sprocket / idler hubs and the 37 mm
gun plate, flat port marks on the visors; `edge_wear: false` on thin parts is an m4 module key, not in this builder.

## Known gaps (round 1)

- Turret bin: on both F drawings, not on the Bovington tank; removed from the model 2026-12-02 (David), the turret now matches the Bovington tank.
- The turret's rear side plates carry no vision flaps (the C turret plan draws one on each); the side ports sit further forward (round 1 placement, unchanged).
- Model height 2.025 m vs the published 2.15 (see Scale check); length 4.72 vs 4.81.
- Rear-deck stowage simplified to two fender boxes per side (Bovington); no tools, jack, spare links, Notek light.
- At the game camera the 20 mm gun lies over the hull and ends at the nose: it reads as a dark line, not as an overhang.
- 37 mm at -10 deg over the rear deck: 3 cm contact (see Designed parts).
- The origin stays on the C sheet's midpoint; after the longer rear the hull box centre is 5 cm behind it.

## Rebuild

```bash
blender -b --factory-startup -P assets/source/tanks/build_pz2.py -- --spec assets/source/tanks/specs/pz2.json --out assets/models/tanks/pz2.glb
blender -b --factory-startup -P assets/source/tanks/build_pz2.py -- --spec assets/source/tanks/specs/pz2.json \
    --variants assets/source/tanks/specs/pz2_variants.json --out assets/models/tanks/pz2_variants.glb
godot --headless --path . --import
```

Review renders and sheets: `/data/art/work/panzer_lanes/pz2/tools/` (`renders.py`, `overlay.py`, `sheets.py`,
`grid.py`, `make_spec.py`); work dir, not in git.

## Critique log

- Round 1 (modeller): first build.
- **Critic round 1** (fresh critic, `/data/art/work/panzer_lanes/critic/pz2_r1/critic_round1.md`): fix round. Identity yes,
  style yes, variants read apart close up only. Fix now: (1) S3 the gun invisible from the game camera, 20 / 37 mm look
  the same; (2) S3 turret 6-10 cm low against the Ausf. F side drawing; (3) S4 dark slit at the dropped front fenders;
  (4) S4 hull rear ~10 cm short; (5) S4 37 mm vs the fender boxes at 90 deg / -10 deg unclear; (6) tris over 10k. Taste
  for David: the turret bin, the 37 mm cover plate size, the track look, the visor slit marks (unchanged).
- **Round 2** (modeller): (1) thick dark-steel guns (20 mm r 0.056 + flash-hider block r 0.07, 37 mm r 0.072-0.08 +
  sleeve r 0.10, mantlet collars 0.09 / 0.125); both read at three headings; (2) turret roof 1.81 -> 1.88, cupola top
  1.955 -> 2.025, drum r 0.135 at h 1.645, side ports, bin and roof parts raised (gun axis 1.62 unchanged); (3) a web
  plate closes the fender / glacis slot; (4) rear plate, deck, fenders, muffler, tow points +0.10 m (length 4.72); (5)
  clearance checked numerically: no contact with the fender boxes; the 37 mm touches the rear deck at -10 deg (3 cm, -8
  deg clears), the antenna moved to the rear deck corner so neither gun nor the bin sweeps it; the top fender boxes
  lowered 4 cm (the 20 mm muzzle grazed them at -9.5 deg); (6) 9,972 triangles. Renders in place.
- **Critic round 2** (critic-expert, `/data/art/work/panzer_lanes/critic/pz2_r2/critic_round2.md`): ready for David.
  Final touches asked: the rear Balkenkreuz half hidden by the muffler tailpipe; the repo's `blueprint_overlay.png`
  showed the drawing (licence unknown); the team plate position for the small turret roof. Question for David (not
  changed): gun thickness, see the critic's A/B mock
  `/data/panzer_lanes/review/models_t0_2026-11-30/pz2_09_gun_thickness_AB.jpg`.
- **Final touches** (modeller): rear cross to the left half of the rear plate under the muffler (x -0.25, h 0.715, 0.20);
  `blueprint_overlay.png` here is now model-only with dimension lines (the overlay on the drawing stays in the review
  folder as `pz2_06`); renders refreshed. Team plate proposal for `data/view/models.json` (Turret node frame: x right,
  y up from the ring, z = -forward): on the bin lid `team_plate_position_m` [0.0, 0.49, 0.90], `size_m` [0.70, 0.50]
  (flat 0.80 x 0.59 top, clear of the cupola), or on the front roof between the cupola and the front edge [0.0, 0.53,
  -0.25], `size_m` [0.36, 0.30] (between the signal port and the vent). 9,972 triangles.
- **Realism opt-in** (modeller, after the rebase on model-realism): `paint.weathering` (palette defaults) as pz4g; import
  / material settings already as pz4g's; rebuilt (base and variants byte-identical between two builds), 9,972 triangles
  (unchanged); game views re-captured in Godot with the surface shader, close-ups and variants re-rendered with the
  weathering preview. Checks: `check_weathering.gd -- pz2` ok; `check_variants.gd -- pz2 --proposal ...` 2 / 0 failures;
  without the proposal 2 / 2 failures (the data mismatch: ring 1.30 @ -0.10 vs the model's 1.37 @ +0.22, barrel 2.2 / 2.3
  vs 1.58 / 2.08, gun_37 without `model.turret` f_37).
- **Turret bin removed** (modeller, 2026-12-02, David's request): see the section above; no critic round.

## Texture bake (2026-12-03, texture-rollout)

Baked, painted, weathered textures as pz4g / m4_75 ([ADR 0039](../../decisions/0039-baked-tank-textures.md), recipe
[TEXTURE_GUIDE](../../process/TEXTURE_GUIDE.md)), base and every variant part in one 2048² atlas
(`assets/textures/tanks/pz2/`, `assets/source/tanks/bake/pz2.json`), baked on the bin-less model above. pz4g scheme
(Dunkelgelb + the spec's patches; panzer grey is a question for David), crosses and "213" painted in; camo option pz4g
spray3 (off; its Rotbraun reads broad on this small turret, B219); pz4g chips. Lowest mud band of all (deck 1.37 m):
`mud_z` [0.4, 1.0], `splash_z` 1.3, `film.z` [0.4, 1.3], `top_cut_z` [1.5, 2.05, 0.45]. 201 px/m. On screen (174,158,121).
Tris 9592 (2 cm) / 9810 (3.7 cm). Team plate moved to the front turret roof ([0, 0.53, -0.25], 0.34 x 0.30; it sat on
the bin lid); data `shape.turret` now the measured shell (1.435 long, `box_offset_m` +0.028; was 1.91 / -0.215 with
the bin). check_textures 0 failures (16.0 MB VRAM, 21.3 with the camo albedo; 7 draw calls), check_variants 0
failures; critic tier 0: ready. Review: `review/texture_rollout_2026-12-02/` `10_pz2_closeup.png`,
`12_pz2_turret_bin_removed.png`, `50_pz2_camo.png`.

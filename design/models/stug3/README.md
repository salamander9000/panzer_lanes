# stug3
- Date: 2026-12-01
- Made by: modeller (Modeller C) for models-t1, rounds 1-2
- What: StuG III Ausf. G (Sd.Kfz. 142/1, early 1943 production: StuK 40 L/48 in the box mantlet), reference-driven
  model with the blueprint-plane method on the Pz III chassis: `assets/models/tanks/stug3.glb`, variants
  `assets/models/tanks/stug3_variants.glb` (L/48, designed L/24 fit, StuH 42, Schürzen kit)
- Source / licence: own work; references linked only, never committed
- Status: final (critic round 1 and critic-expert round 2: all four ready for David); touch-up after round 2 done; awaiting David

**For David** (local only, not in git): `/data/panzer_lanes/review/models_t1_2026-12-01/20_stug3_vs_photos.png`
(model beside the museum / manual photos), `21_stug3_game_view.png` (game camera default and far, 4 headings, beside pz3
and pz4g at the same scale), `22_stug3_variants.png` (L/48, L/24, StuH 42, Schürzen: close-ups, poses, default / close /
far zoom strips incl. heading 140), `23_stug3_overlay.png` (silhouette over the drawing).

## Look at these first (model only; no third-party image in git)

1. `closeup_front34.png`, `closeup_rear34.png`: approval light, front-right / rear-left.
2. `game_view_default.png` (zoom rect 130 x 88 m at 2560x1440, hull 74-83 px), `game_view_far.png` (~31-35 px):
   native pixels, headings 35 / 140 / 250 / 320, stug3 | pz3 | pz4g at the same scale, recommended in-game light.
3. `variants_closeup.png` (L/48, L/24, StuH 42, L/48 + Schürzen), `variants_game_view.png` (per heading the same four).
4. `blueprint_overlay.png`: orthographic side / front / top / rear of the glb with the measured lines (the version over
   the drawing is the review file `23_stug3_overlay.png`).

## Chosen variant and why

**Ausf. G, early 1943 production** (the brief's base, configuration `long_75`): StuK 40 L/48 with the double-baffle
brake in the **box mantlet (Kastenblende)**, the widened G superstructure with the panniers over the fenders, the
commander's cupola (from Dec 1942), the loader's MG shield with an MG 34, the bolted 50 + 30 mm front (bolt rows on the
front plate), no Schürzen on the base (kit `stug3_schuerzen`), no Zimmerit, no rear stowage rack, two spare road wheels
on the rear deck. The data's stock configuration is `short_75` (the cheapest line), but the base glb is `long_75`: the
classic G look; the other guns are parts in the variants glb (ADR 0025).

**Question for David**: the base uses the early box mantlet; the cast "Saukopf" mantlet (from Oct 1943, the look of most
museum G's: Bovington '802', Saumur, Parola, Kubinka) would be a second Gun part with the same mount. Built: box only.

## Casemate convention (models-t1 orchestrator)

- `Hull` = the whole casemate (body, panniers, roof, cupola, hatches, MG shield) + chassis.
- `Turret` = the gun mount: origin on the gun traverse pivot **(x +0.11, y 1.20, z 1.245)** = vertical axis under the
  trunnion; its mesh is the gun box round the mantlet opening (44 tris), turning with the gun so the opening stays
  closed at ±10° (no daylight). The pivot height is free on a vertical axis: the hull top (1.245) was chosen.
- `Gun` = trunnion (y 1.20, z 1.58, x +0.11) with the mantlet inside the Gun mesh (it elevates); `Muzzle` at the tip.
- The gun sits **0.11 m right of the centreline** (front views of both G sheets: 0.11 / 0.113; top view 0.094; Ausf. C
  sheet 0.13): the lateral offset of the model's muzzle is +0.11 (the sim's muzzle is on the centreline).
- Checked at ±10° traverse and -6 / +20° elevation (`r2/pose/`, sheet 22): the mantlet box stays in front of the gun
  box, the gun box stays over the steep roof-front plate (round 2: 0.86 wide, was 0.72, so no step shows beside it at
  ±10°), no gap, no clipping through the front plate.
- Team plate proposal (`data/view/models.json` `team_plate_position_m`, Turret frame): **[-0.11, 0.75, 0.88]** = on the
  casemate roof on the centreline at hull y 0.32 (between the gunner's sight hatch, the MG shield and the cupola), 1.5 cm
  over the roof; with ±10° gun yaw it swings ±0.15 m sideways. The gun box top (y 1.16-1.40) is too small for it.

## References

All in `/data/art/cache/stug3/` (outside git, `blueprints/SOURCES.txt`, `photos/SOURCES.tsv`). Proportions only.

**Primary drawing**: `blueprints/tankafv_blueprints_StuG_III_G.jpg` (1552x2156), Czech 1:35 4-view "StuG III Ausf. G
posledních sérií" (late G: Saukopf, rear stowage rack, skirt hangers), from
<https://tank-afv.com/ww2/germany/Sturmgeschutz-III.php>; author and licence: unknown, check. Cut views:
`blueprints/views/{side,top,front,rear}.png`, `views.json`.

- Scale: 223 px/m from the road-wheel pitch (Pz III chassis 0.571 m; 1:35 at 200 dpi would be 225). Checks: width over
  the tracks 2.92 (front view; published 2.95), cupola top 2.17 (published height 2.16), road wheel 0.515 (0.52),
  muzzle 3.98 ahead of the hull centre with the fender tip at 2.72 (published 6.77 overall: 4.07; see the data table).
- Variant check: the sheet draws the late G (Saukopf); the box mantlet, the L/48 mount and the Schürzen come from the
  second sheet. Its upper running gear is drawn ~6 cm high (return rollers 1.0, fender 1.29) against the Pz III J sheet
  (0.93 / 1.235) and the StuG F sheet (0.95 / 1.21): the shared Pz III chassis is kept.
- Second sheet: `blueprints/ddb_sdkfz142.gif` (drawingdatabase, <https://drawingdatabase.com/sturmgeschutz-iii/>, G with
  the **box mantlet**, L/48, Schürzen; 221.5 px/m; unknown, check): mantlet box, sleeve, gun length, Schürzen layout.
- Cross-checks: `ddb_StuG_III.gif` (Russian G sheet, low resolution), `ddb_stug-iii-ausf-f.gif` (Ausf. F, chassis),
  `ddb_stug3dch1.jpg` (early StuG B/C) and `tankafv_blueprints_stug-iii-ausf-c.png` (Ausf. C: L/24 mount, 210 px/m).

**Photos** (`photos/`, Wikimedia Commons, licences in `SOURCES.tsv`):

- Box mantlet, early G: `StuG_III_Ausf.G_early_-_Vadim_Zadorozhny_Technical_Museum_25097308838_.jpg`, Alan Wilson,
  CC BY-SA 2.0, <https://commons.wikimedia.org/wiki/File:StuG_III_Ausf.G_(early)_-_Vadim_Zadorozhny_Technical_Museum_(25097308838).jpg>
- G side profile: `StuG-III-AusfG-Parola.jpg`, Rayshade, CC BY-SA 3.0; G with Schürzen: `StuG_III_Ausf.G_802_45296964112_.jpg`
  (Tankfest, Alan Wilson, CC BY-SA 2.0); US Army Armor & Cavalry Collection G (Schierbecker, CC BY-SA 4.0, 2 views);
  Overloon (Paul Hermans, CC BY-SA 4.0); Saumur (Alan Wilson, CC BY-SA 2.0); Kubinka (public domain).
- StuH 42: manual `D._2002_10_5_cm_Sturmhaubitze_42.png` (Heereswaffenamt 1943, public domain: StuH 42 with the muzzle
  brake); Saumur (Matthias Holländer, CC0), Kubinka (public domain), Bovington '114' (Alan Wilson, CC BY-SA 2.0),
  Skarżysko (Zala, CC BY-SA 4.0).
- Early StuG (L/24 relatives): `StuG_III_Ausf.D_TankFest_2019.jpg` (Alan Wilson, CC BY-SA 2.0), `StuG_III_Ausf_C-D.jpg` /
  IWM STT 4459 (public domain), `Seitenansicht_StuG_III_Ausf_A.jpg` (Peter Mueller, CC BY-SA 2.0 de).

## Measured dimensions

Model coordinates = the Pz III chassis frame (`specs/pz3_chassis.json`): y = metres forward of the hull centre (road
wheel 1 at y +1.33), z = height, x = right. Reading accuracy about ±2 cm on the primary sheet; "ddb" = second sheet;
"est." = inferred.

| Item | Value (m) |
|---|---|
| Chassis (lower hull, fenders, running gear) | Pz III J/L, unchanged (`design/models/pz3`): fender tip 2.72, fender 1.235, wheels 6 x Ø 0.525; G front mudguard over it: flat to y 2.64 at 1.25, down-turned lip to 2.745 / 1.02 (round 2) |
| Superstructure front plate | 80 mm (50 + 30 bolted), 10°: y 1.64 (z 1.245, on the glacis top) -> 1.57 (z 1.64); front view top edge 1.64 |
| Ledge / steep roof-front plate | flat ledge 1.57 -> 1.43 at z 1.64; steep plate 54° from horizontal to the roof at y 1.14 (side view 1.42/1.62 -> 1.14/2.0) |
| Casemate body | x ±0.97 (front / top views), roof 1.98 (front view 1.97-2.0; cupola 2.17 = published 2.16), rear wall y -0.72 |
| Panniers | floor 1.42, outer wall x 1.245 -> 1.15 at the top edge 1.905 (11.6°, front view), front plate edge y 1.33 (z 1.42) -> 0.84 (z 1.905), rear flush with the casemate |
| Engine deck | 1.60 (Pz III) to the rear plate; hatches y -0.85..-1.74, x 0.09..0.90; side grilles; spare wheels at (±0.62, -2.20) |
| Driver's visor | x -0.36..-0.86, z 1.40-1.57 (front view) on the front plate |
| Cupola | centre (x -0.67, y -0.13), ring Ø 0.66, top 2.17, 7 periscopes |
| Loader's MG shield | x 0.38-0.90, z 1.97-2.33 (front view 0.41-0.87, top 2.32), hatch behind (y -0.55..-0.02) |
| Gun axis | z 1.58 (primary side 1.585 / front 1.61, ddb 1.574), x +0.11 (right) |
| Box mantlet (ddb) | front face trapezoid 0.56 wide at z 1.96, 0.27 at z 1.42, at y 1.60 -> 1.56 (top), box top flat to y 1.18; built 4 cm prouder in round 2 (0.64 / 0.32 wide, top 2.00, face y 1.64 -> 1.60) toward the Zadorozhny wedge |
| L/48 (ddb + primary) | sleeve Ø 0.29 y 1.57-2.10, bolted collar to 2.17, tube, double-baffle brake 3.66-3.99; **muzzle y 3.99** (both sheets 3.98-3.99) |
| Trunnion / traverse pivot | y 1.20 (est.: under the mantlet box's top rear edge 1.18, 0.4 behind its face) |
| StuH 42 | muzzle y 3.35 (est.: published overall 6.14 m vs the G's 6.77; L/28 tube 2.94 vs L/48 3.6) |
| L/24 (designed) | muzzle y 2.05 (Ausf. C sheet 2.03 = data) |

## Method as applied

1. The primary sheet cut into four views with one scale and origin each (`views.json`); metric grid crops (0.1 m) of
   every view (`tools/grid.py`), values read top view first (casemate plan, panniers, cupola, deck), then side (profiles,
   roof, gun), then front and rear (widths, heights, plate slopes); the mantlet, gun and Schürzen from the second sheet.
2. The coordinates go into `assets/source/tanks/specs/stug3.json` (includes `specs/pz3_chassis.json`: lower hull,
   fenders, chassis details, running gear) and `specs/stug3_variants.json` through a small helper (`tools/gen_spec.py`,
   work dir) that computes the rotations of parts on sloped plates; the JSON is the source.
3. `assets/source/tanks/build_stug3.py` runs `pz3_common.py` (not edited: pz3.glb / pz3_variants.glb rebuilt to scratch
   are byte-identical with the committed ones) and swaps in two casemate data checks for its own process (no ring;
   muzzle from the hull centre).
4. Overlay: orthographic renders at 223 px/m over each view, distance from every silhouette-edge pixel to the nearest
   drawn line (antenna left out).

**Overlay**, silhouette edge -> drawn line, cm (round 1 / round 2; round 2 adds the prouder box mantlet against the
drawn Saukopf and the G mudguard lip):

| View | p50 | p95 | max | Where it is off |
|---|---|---|---|---|
| side | 0.4 | 5.8 / 7.6 | 18.8 / 21.5 | box mantlet vs the drawn Saukopf, front mudguard flaps (drawn longer and 6 cm higher), cupola deflector / late roof MG |
| top | 1.3 | 8.1 / 9.4 | 12.6 | nose (drawn ~0.2 further forward than the Pz III chassis), mantlet, late rear stowage rack, skirt hangers |
| front | 0.9 | 3.6 | 7.6 | fenders (drawn 1.29 vs 1.235), mantlet face, late skirt hangers |
| rear | 0.4 | 4.5 | 10.3 | late stowage rack, spare wheels |

Parts the drawing does not cover (late G sheet): the box mantlet and gun (second sheet), the Schürzen (second sheet),
the L/24 mount (designed), the StuH 42 (photos). Chassis differences the drawing shows but the model does not follow
(the Pz III J and StuG F sheets agree with the shared chassis): nose ~0.15-0.2 further forward in the top view, sprocket
y 2.12 (chassis 2.20), return rollers / fenders ~6 cm higher. Open for round 2 if the critic wants the nose moved.

## Blueprint (drawing) vs data

The data file is an estimate (BUGS B108); the drawing wins (ADR 0017). The build prints:

```
CHECK gun_axis_z       drawing/model 1.580 data 1.550 diff +0.030 WARN
CHECK hull_centre_to_muzzle drawing/model 3.990 data 4.120 diff -0.130 WARN
CHECK gun_lateral_offset drawing/model +0.110 (sim: muzzle on the hull centreline; casemate pivot x)
CHECK hull_length      drawing/model 5.370 data 5.400 diff -0.030 WARN
CHECK hull_width       drawing/model 2.900 data 2.950 diff -0.050 WARN
CHECK hull_height      drawing/model 1.980 data 1.950 diff +0.030 WARN
CHECK barrel kwk40_l48 drawing/model 3.990 data 4.120 diff -0.130 WARN   (variants build)
CHECK barrel kwk37_l24 drawing/model 2.050 data 2.050 diff +0.000 ok
CHECK barrel stuh42_105 drawing/model 3.350 data 3.100 diff +0.250 WARN
```

**Data proposal** (`data/tanks/germany/stug3.json` `shape`, guns):

| Key | Data | Measured | Note |
|---|---|---|---|
| hull.length_m | 5.40 | 5.37 | model extent: G mudguard lip 2.745 to the rear tow coupling -2.62; 5.40 published is fine |
| hull.width_m | 2.95 | 2.90 | over the fenders (tracks 2.86, panniers 2.49) |
| hull.height_m | 1.95 | 1.98 | casemate roof; cupola 2.17, MG shield 2.33 |
| hull.front_inset_from_m / front_top_inset_m | 0.95 / 0.55 | **1.0 / 1.1** | nose top 1.0; at the roof the mantlet box face is at y 1.56 (steep plate top 1.14): 2.70 - 1.6 |
| hull.rear_inset_from_m / rear_top_inset_m | - | **1.60 / 1.95** | engine deck 1.60 from the rear to the casemate rear wall y -0.72 (roof 1.98) |
| muzzle.height_m | 1.55 | 1.58 | |
| kwk40_l48 barrel_length_m (from the hull centre) | 4.12 | **3.99** | both drawings; shared gun file (pz4g ring-to-muzzle 4.12 is right there): needs a per-tank / per-configuration override |
| kwk37_l24 | 2.05 | 2.05 | matches |
| stuh42_105 | 3.10 | **3.35** | estimate from the published 6.14 m overall; gun file is stug3-only |
| muzzle lateral offset | 0 | +0.11 right | the sim has no lateral muzzle offset: the shell starts 0.11 left of the drawn muzzle (fine at the game camera) |

Kit `stug3_schuerzen` `shape_override.hull.width_m` 3.41 vs the kit mesh: **3.39** over the hanger lips (3.32 over the plates).

## Godot check

`godot --headless --path . --import`, then `check_variants.gd -- stug3` (extended for casemates in this round: no ring
check; muzzle forward of the hull centre, with height, lateral offset and pivot printed; pz4g / pz3 / m4_75 output
identical to the previous script):

- with `data/tanks/germany/stug3.json`: 6 combinations, 4 failures, only from the data barrel lengths (L/48 3.99 vs
  4.12, StuH 3.35 vs 3.10 in both kit states); the kit is found and attached;
- with `--proposal /data/art/work/panzer_lanes/models_t1/stug3/stug3_proposal.json` (kwk40_l48 3.99, stuh42_105 3.35):
  **6 combinations, 0 failures** (muzzle height 1.58, lateral +0.11, pivot x +0.11 / h 1.245 / fwd 1.20).

Node contract: `Hull` > `Turret` (gun mount, pivot) > `Gun` (trunnion) > `Muzzle`; `TrackL/R`, `WheelsL/R` under
`Hull`; shared materials through `stug3.glb.import` / `stug3_variants.glb.import` (pz4g mapping). Determinism: two
builds of `stug3.glb` and `stug3_variants.glb` are byte-identical (sha256). Weathering (`check_weathering.gd`): Hull
alpha mean 0.75, Gun 0.92, Turret 0.92, tracks 0.36, wheels 0.37 (pz3: 0.66 / 0.95 / 0.89 / 0.36 / 0.37).

## Triangles

| Node | Round 1 | Round 2 |
|---|---|---|
| Hull | 2,152 | 2,192 (G mudguard); 2,212 after the touch-up (Notek stalk) |
| Turret (gun box) | 44 | 44 |
| Gun (L/48 + box mantlet) | 876 | 876 |
| TrackL / TrackR | 1,560 each | 1,560 each |
| WheelsL / WheelsR | 2,400 each (Pz III chassis) | 2,400 each |
| **Total (base, long_75)** | **10,992** | **11,032**; **11,052** after the touch-up |

Parts in `stug3_variants.glb` (final): `Gun_kwk40_l48` 876, `Gun_kwk37_l24` 518, `Gun_stuh42_105` 620,
`Kit_schuerzen_hull` 1,092. Loadouts (Godot count, `check_variants.gd`): L/48 11,052 / 12,144 with Schürzen; L/24
10,694 / 11,786; StuH 42 10,796 / 11,888.

## Paint and readability

pz4g scheme: `dunkelgelb` base, `ger_late_patches` on the hull and the gun box, `ger_late_turret` on the gun and mantlet,
running gear in fixed colours, edge wear, weathering opt-in (`paint.weathering`, palette defaults). Vertex shade: gun
and mantlet x0.80; engine deck and lower hull x0.86 against the casemate (casemate block reads on its own). Markings:
Balkenkreuz on both pannier walls (y -0.10) and on the rear plate; no numbers (StuG units seldom carried them).

Game camera (default zoom, 74-83 px): the low turretless block with the gun straight out of the front tells it from the
pz3 and pz4g at every heading; the cupola, the MG shield and the spare wheels on the deck read as light / dark dots. Far
zoom (~31 px): a flat lozenge with a gun; the missing turret is what is left. The gun reads as a thin line from above
like the other tanks' guns.

## Designed parts

- **`Gun_kwk37_l24` (configuration `short_75`, game fit)**: the 7.5 cm StuK 37 L/24 in an early-style mount on the G
  casemate (the real short-gun StuGs were the Ausf. A-E with a different superstructure). Borrowed: the early mantlet
  front (Ausf. C 4-view and the early StuG B/C sheet: a box with chamfered corners and a ring-faced gun port, 0.50 wide,
  0.44 high), the StuK 37 tube as drawn on the Ausf. C and seen on the Bovington Ausf. D (thick stepped sleeve, collar,
  thinner end, no brake, 0.45 m out of the mantlet), sized to the G's gun opening (same trunnion 1.20, axis 1.58,
  0.11 right) so the G's gun box closes round it. Muzzle 2.05 = data. References: the Ausf. C / B-C sheets above,
  `StuG_III_Ausf.D_TankFest_2019.jpg`, IWM STT 4459 (Ausf. C/D). Not covered by the overlay (no drawing of this fit).
- Everything else is real: the G casemate and chassis (drawings), the box mantlet + L/48 (second sheet, photos), the
  StuH 42 with its box mantlet and early brake (manual D 2002, museum photos; real on the G chassis from March 1943).
- Game shortcut: the StuH 42 uses the StuG's mantlet box with its own fatter cradle sleeve (the real StuH box was the
  same type; its sleeve proportions are read off the D 2002 photo, no drawing).

## Variants (ADR 0025)

`stug3_variants.glb`: `Gun_kwk40_l48` (+ `Muzzle_kwk40_l48`, extras base) = the base gun incl. the box mantlet;
`Gun_kwk37_l24` (+ `Muzzle_kwk37_l24`): designed early mount, slim stubby tube (round 2: radii -15 %, sleeve Ø 0.19,
tube Ø 0.14, on the Ausf. C sheet's values; touch-up: plain dunkelgelb sleeve and collar, dark muzzle ring and bore
face, the same value step as the StuH 42, dimensions unchanged); `Gun_stuh42_105` (+ `Muzzle_stuh42_105`): box mantlet, round 2 bolder for the game camera: cradle sleeve
Ø 0.38 to y 2.24, end ring Ø 0.42, tube Ø 0.22, brake a block Ø 0.35 x 0.33 with large dark ports; sleeve, ring and
brake in plain dunkelgelb (`base_plain`, no camo) as a value step against the camo tube (like the Matilda's light gun
tubes); all on the same trunnion in the base Turret (gun mount) frame. They read apart by length (3.99 / 2.05 / 3.35)
and thickness; at heading 140 (gun toward the camera) the L/24 nearly vanishes while the StuH 42 shows a fat light
stub with the brake block (sheet 22, default and far strips).

**Schürzen kit** (`Kit_schuerzen_hull`, attach Hull, data kit `stug3_schuerzen`): per side a front plate (front edge
y 2.12, z 0.60-1.44, top sloping to 1.93 at y 1.0), two middle columns split at z 1.30, a rear plate (top 1.93 from
y -1.05 sloping to 1.45 at -2.02); outer face x 1.62 -> 1.66, 20 mm drawn (5 mm real), inner faces plain sand; hung on
a rail at z 1.85 (y 0.98..-1.58) with hangers, arms from the pannier walls and braces from the fender edge; a cross on
the third column; kit `camo_scale` 1.5 (pattern coordinates x1.5, folded back into the slot): on the big flat plates it renders as larger, higher-contrast patches than the hull camo, not smaller (taste for David). Reference: the ddb sdkfz142 side / front views (G with skirts).

Gun ids come from one mapping (`gun_ids` in `specs/stug3.json`).

## Known gaps

- Nose / sprocket / upper running gear follow the shared Pz III chassis, not the late-G sheet (see the overlay table).
- No Saukopf (question for David); no Zimmerit, no late roof MG / close-defence weapon, no rear stowage rack.
- The cupola has no deflector; the roof fan is a simple disc.
- Muzzle lateral offset +0.11 is not in the sim.

## Rebuild

```bash
blender -b --factory-startup -P assets/source/tanks/build_stug3.py -- --spec assets/source/tanks/specs/stug3.json \
    --out assets/models/tanks/stug3.glb [--blend <scratch.blend>] [--strict]
blender -b --factory-startup -P assets/source/tanks/build_stug3.py -- --spec assets/source/tanks/specs/stug3.json \
    --variants assets/source/tanks/specs/stug3_variants.json --out assets/models/tanks/stug3_variants.glb
godot --headless --path . --import
godot --headless --path . --script res://assets/source/tanks/check_variants.gd -- stug3
```

Review tools (work dir, not in git): `/data/art/work/panzer_lanes/models_t1/stug3/tools/` (`gen_spec.py`, `build.sh`,
`grid.py`, `render_ortho.py`, `overlay.py`, `ovz.py`, `game_sheet.py`, `var.sh`, `sheets.py`, `commons_dl.py`); round
files in `.../stug3/r1/`.

## Critique log

- **Round 1** (fresh critic, 2026-12-01, `/data/art/work/panzer_lanes/models_t1/stug3/critic_round1.md`): **all four
  ready for David** (base L/48 with box mantlet, the designed L/24 fit, StuH 42, Schürzen kit), no fix-now. Keep the
  Pz III chassis (the late-G sheet's nose offset is only the mudguard flange; two other drawings agree; 5.40 published).
  Backlog: L/24 vs StuH 42 hard to tell apart at far zoom and heading 140; box mantlet smaller / less proud than the
  real wedge; G mudguard lip; small step beside the gun box at ±10°; Schürzen camo scale; data proposal; drawing
  licences; no nation mark from above (team plate); muzzle lateral offset not in the sim.
- **Round 2** (modeller, 2026-12-01; brief: rows 1-4): StuH 42 sleeve / ring / tube / brake bolder and in plain
  dunkelgelb (value step), the brake a clear block; L/24 slimmer; box mantlet 4 cm prouder (face, top, cheeks); gun box
  0.86 wide (no step at ±10°); G front mudguard with the down-turned lip (hull length 5.37). pz3.glb / pz3_variants.glb
  rebuilt to scratch: byte-identical; stug3 builds deterministic; check_weathering ok; check_variants 6 / 6 with the
  measured proposal (4 data-only failures without). Base 11,032 tris. Left for the critic-expert and David: the taste
  items below and the backlog rows.

- **Round 2** (critic-expert, final, 2026-12-01, `/data/art/work/panzer_lanes/models_t1/stug3/critic_round2.md`): **all
  four ready for David**; round 2's four fixes landed (box mantlet clear of the sleeve, L/48 vs StuH apart at every
  heading incl. 140 and at far zoom, no step beside the gun box, mudguard lip). The L/24 measures onto the Ausf. C sheet.
  Found: the Notek floated 14-17 cm over the glacis; the stock `short_75` shows no gun from the rear quarters at the
  game camera (geometry: 0.45 m of tube behind its own mantlet); StuH sleeve ~25-30 % over the real one (taste); the
  README's Schürzen camo wording was wrong.
- **Touch-up** (modeller, 2026-12-01; no further critic round): Notek on a stalk on the left front fender (bottom on
  the stalk, fender top 1.235); L/24 value step (plain dunkelgelb sleeve and collar, dark muzzle ring / bore face,
  dimensions unchanged); StuH sleeve left as is; Schürzen camo wording fixed. pz3 / pz3_variants rebuilt to scratch:
  byte-identical; stug3 deterministic; check_weathering ok; check_variants 4 data-only failures / 0 with the proposal;
  base 11,052 tris; renders and review files 20-23 refreshed.

### Taste for David

- **Stock StuG gunless from behind**: `short_75` (the stock, first-seen StuG) shows no gun from the rear quarters at the
  game camera, a short light stub from the front quarters (a real short StuG would look the same). Accept (aim line),
  keep the touch-up's value step, or make a longer gun the stock line (roster matter).
- **StuH 42 sleeve**: Ø 0.38 / ring 0.42 reads very well from above but is ~25-30 % over the real one and a little
  toy-like in close-up; trimming to ~0.33-0.34 / 0.37 keeps the far-zoom read.
- **Saukopf vs box mantlet** as the base (box = early 1943, correct; Saukopf = the museum look).
- **Schürzen camo** larger and higher in contrast than the hull's (real skirts did carry bigger stripes, 802 photo).
- **Pale, low-contrast casemate roof** at the game camera (same light as pz3 / pz4g: a style-wide matter).

### Backlog (proposed `design/BUGS.md` rows)

- `art | S3 | stug3 data: apply the README data proposal (kwk40_l48 3.99 as a per-tank / per-configuration override because pz4g's 4.12 is right there; stuh42_105 3.35; hull 5.40 / 2.90 / 1.98, muzzle height 1.58, front / rear insets). Without it 4 of 6 check_variants combinations fail.`
- `art | S4 | stug3: the two drawings (tank-afv G, ddb sdkfz142) have author / licence "unknown, check": settle the source terms or note "proportions only, not committed" in CREDITS.md before the repo goes public.`
- `art | S4 | stug3: no nation / team mark from above (crosses on the pannier walls and rear only); wire team_plate_position_m [-0.11, 0.75, 0.88] in data/view/models.json and check it at the game camera.`
- `art | S4 | stug3: the sim's casemate muzzle is on the centreline; the model's gun is 0.11 m right (shells start 0.11 m left of the drawn muzzle). Fine at the game camera.`
- `art | S3 | stug3 short_75 (stock): no gun visible from the rear quarters at the game camera (headings 35 / 320, default zoom), a short stub from the front quarters; inherent to a 0.45 m tube on a casemate. Touch-up added a value step (plain sleeve, dark muzzle); the HUD aim line carries the rest. David decides (taste list).`
- `art | S4 | stug3: Saukopf mantlet as a second Gun part (if David wants the museum look), Zimmerit, cupola deflector: not built.`

## Texture bake (2026-12-02, texture-rollout)

Baked, painted, weathered textures as pz4g / m4_75 ([ADR 0039](../../decisions/0039-baked-tank-textures.md), recipe
[TEXTURE_GUIDE](../../process/TEXTURE_GUIDE.md)), base and every variant part in one 2048² atlas
(`assets/textures/tanks/stug3/`, `assets/source/tanks/bake/stug3.json`). pz4g scheme, camo option pz4g spray3 (off; `node_shift` on the gun mount `Turret`, ADR 0037); pz4g chips; same mud band as pz3 (shared chassis). 149 px/m. On screen (176,160,123). Tris 10694 -> 10604 .. 12144 -> 11994. check_textures 0 failures (16.0 MB VRAM,
21.3 with the camo albedo; 7-9 draw calls), check_variants unchanged. Review: `review/texture_rollout_2026-12-02/` `21_stug3_closeup.png`, `61_stug3_camo.png`.

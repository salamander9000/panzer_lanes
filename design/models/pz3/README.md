# pz3
- Date: 2026-12-01
- Made by: modeller (Modeller A) for models-t1, rounds 1-2
- What: Pz.Kpfw. III Ausf. L (1942, 5 cm KwK 39 L/60, no Schürzen), reference-driven model with the blueprint-plane
  method: `assets/models/tanks/pz3.glb`, variants `assets/models/tanks/pz3_variants.glb` (L/60, Ausf. N L/24, Schürzen kit)
- Source / licence: own work; references linked only, never committed
- Status: round 2 done (critic round 1: ready for David, no fix-now); final critic-expert round next

**For David** (local only, not in git): `/data/panzer_lanes/review/models_t1_2026-12-01/10_pz3_vs_photos.png`
(model beside the Bovington L / N photos), `11_pz3_game_view.png` (game camera default and far, 4 headings, pz4g at
the same scale), `12_pz3_variants.png` (L/60 vs L/24, with / without Schürzen), `13_pz3_overlay.png` (silhouette over the drawing).

## Look at these first (model only; no third-party image in git)

1. `closeup_front34.png`, `closeup_rear34.png`: approval light, front-right / rear-left.
2. `game_view_default.png` (zoom rect 130 x 88 m at 2560x1440, hull 74-83 px), `game_view_far.png` (310 x 210 m,
   ~31 px): native pixels, headings 35 / 140 / 250 / 320 deg, pz3 left, approved pz4g right, recommended in-game light.
3. `variants_closeup.png` (L/60, L/24, both with Schürzen), `variants_game_view.png` (per heading: L/60, L/24,
   L/60 + Schürzen, L/24 + Schürzen).
4. `blueprint_overlay.png`: orthographic side / front / top / rear of the glb with the measured lines (the version
   over the drawing is the review file `13_pz3_overlay.png`).

## Chosen variant and why

**Ausf. L, early production (mid 1942)**: the brief's base. The best drawing found is a J (same hull and turret as
the L); the L differences come from the Bovington Ausf. L photos (the running "7" K1615 and the museum shots):

- 20 mm spaced plate across the superstructure front (MG ball and driver's visor in their cut-outs);
- L/60 gun with the internal curved mantlet and the 20 mm spaced mantlet plate (box shape, front face leaning forward);
- two rows of spare track links on the lower nose, longer front mudguard flaps (fender tip 2.72 instead of the J drawing's 2.60);
- kept from the drawing (the L had them early in production, Bovington L too): hull side escape hatches, turret side
  hatches (two-piece doors), rear stowage bin ("Rommelkiste"), spare road wheels on the left fender.
- Not modelled: smoke dischargers (late L / M), Zimmerit. Schürzen are the kit `pz3_schuerzen` (variants glb), not
  on the base (lesson from pz4h: keep the running gear visible).

## References

All in `/data/art/cache/pz3/` (outside git, `SOURCES.tsv` / `SOURCES.txt` there). Proportions only.

**Primary drawing**: `blueprints/ddb_pz3_2.gif` (2256x2826), Russian magazine 4-view of a Pz III **Ausf. J** with the
5 cm KwK 38 L/42 (Kugelblende 50 MG mount, Fahrersehklappe 50, 40 cm tracks, 8-hole sprocket, spoked idler), from
<https://drawingdatabase.com/panzer-iii/> (`https://drawingdatabase.com/wp-content/uploads/2014/04/pz3_2.gif`);
author and licence: unknown, check. Cut views and origins: `blueprints/views/{side,top,front,rear}.png`, `views.json`.

- Scale: the sheet's 0-3 m bar is 950 px = **316.7 px/m** (side, top, front, rear share it). Checks against
  published values: height over the cupola 2.49 (side) / 2.51 (front) vs 2.50; road wheel 0.527 vs 0.520; width over
  the fenders 2.89 vs 2.91-2.95; length fender tip to smoke-candle rack 5.45 (5.52 with the L's longer mudguards) vs
  5.52 (J, Jentz) / 5.56; ground clearance (belly) 0.39 vs 0.385-0.39. Agreement within 1-2 %.
- Variant check: the sheet draws the J with the short L/42 and the external mantlet, so the L/60, the L mantlet and the
  spaced plates come from the photos (as the pz4g took its L/48 from secondary sources).
- Secondary: `blueprints/ddb_pz3_1.gif` (same site, side views of a late L/M with the L/60 and an N with Schürzen;
  its proportions differ from sheet 2, used for the gun and mantlet shapes only); `wardrawings/*.jpg` (The War'tist,
  colour profiles with scale bars of the J L/60, L and N, all rights reserved,
  <https://www.wardrawings.be/WW2/Files/1-Vehicles/Axis/1-Germany/02-mPanzers/PzKpfw3/>): L/24 length check.

**Photos** (`photos/`, Wikimedia Commons):

- Side (left), near orthographic, the L reference: `Panzer_III_Ausf_L_K1615_7_31470184198.jpg`, Bovington L "7",
  Alan Wilson, CC BY-SA 2.0, <https://commons.wikimedia.org/wiki/File:Panzer_III_Ausf.L_%E2%80%98K1615_7%E2%80%99_(31470184198).jpg>
  (and the four other K1615 photos by him: front, 3/4 views).
- 3/4 front right: `Panzer_III_Ausf_L_Tank_Museum_Bovington_18_05_2017_15_55_39.jpg`, Paul Hermans, CC BY-SA 4.0,
  <https://commons.wikimedia.org/wiki/File:Panzer_III_Ausf._L_-_Tank_Museum_Bovington_18-05-2017_15-55-39.JPG>
- Front: `Panzer_III_Ausf_L_tankfest_2021.jpg`, Geni, CC BY-SA 4.0, <https://commons.wikimedia.org/wiki/File:Panzer_III_Ausf_L_tankfest_2021.JPG>
- Ausf. N (L/24 and its mantlet): `Bovington_Tank_Museum_Panzer_III_Ausf_N_tank_geograph_org_uk.jpg`, Michael Garlick,
  CC BY-SA 2.0, <https://commons.wikimedia.org/wiki/File:Bovington_Tank_Museum,_Panzer_III_%27Ausf_N%27_tank_-_geograph.org.uk_-_6647219.jpg>;
  `Panzer_III_54434391788.jpg` (N side, Michael Gaylard, CC BY 2.0); `Sd_Kfz_141_2_Panzerkampfwagen_III_Ausf_N.jpg`
  (Mightyhansa, CC BY-SA 3.0); `PzKpfw_III_Ausf_N_SdKfz_141_6083339186.jpg` (Sinsheim N, Hugh Llewelyn, CC BY-SA 2.0).
- Period: `D_652_52_Pz_Kpfw_III_Ausf_L_mit_5_cm_Kw_K_L_60.png` (manual D 652/52, public domain).
- Extra: J "24" Kubinka (Alan Wilson), J Zadorozhny museum, Bovington general views (licences in `SOURCES.tsv`).

## Measured dimensions

Model coordinates: y = metres forward of the hull centre (midpoint of the drawing's front fender tip 2.67 and rear
fender flap 2.53 behind it, so model y = drawing x - 0.07), z = height above ground, x = right. Reading accuracy
about ±2 cm on the drawing; "est." = inferred; "photo" = from the Bovington photos scaled on the road-wheel pitch.

| Item | Value (m) |
|---|---|
| Fender tip / rear fender flap / smoke-candle rack | y +2.72 (photo, J drawing +2.60) / -2.60 / -2.80 |
| Lower nose plate | 21 deg: z 0.47 at y 2.20 to z 1.00 at y 2.41 (top edge = glacis front) |
| Glacis (brake hatches) | y 2.41 z 1.00 -> y 1.66 z 1.245, 19 deg from horizontal |
| Superstructure front plate | 9 deg, y 1.66 (z 1.245) -> 1.604 (z 1.60); L spaced plate 0.11 ahead (photo, est. gap) |
| Roof / engine deck | z 1.62 (to y -0.77) / 1.60 (to the rear plate y -2.43) |
| Hull rear | upper plate y -2.43 (z 1.60) -> -2.515 (z 1.245); lower -2.52 (z 1.0) -> -2.42 (z 0.47) |
| Belly | z 0.39 |
| Hull width | lower hull 1.91 (front / rear view 1.90-1.94), superstructure 1.88 |
| Fenders | x 0.955-1.45 (width over fenders 2.90), top z 1.235 |
| Track | x 1.03-1.43 (0.40 wide, 2.86 over the tracks), pitch 0.12, top run z ~1.12 |
| Road wheels | 6, Ø 0.525, centres z 0.317, y +1.33, +0.762, +0.19, -0.383, -0.954, -1.525 (pitch 0.571) |
| Return rollers | 3, Ø 0.29, y +1.205, -0.07, -1.08, z 0.93 |
| Sprocket (front) | y 2.20, z 0.70, teeth tip Ø 0.81 (21 teeth) |
| Idler (rear) | y -2.19, z 0.77, rim Ø 0.62, 8 spokes |
| Dampers | y +1.56 and -1.30, z 0.50-1.0 |
| Turret ring | y +0.10 (est. ±5 cm: ring Ø 1.52 centred under the turret base y -0.77..+0.97), z 1.62 |
| Turret base plan (z 1.625) | front plate 1.60 wide at y 0.97; cheeks to 1.86 wide at y 0.66; sides parallel to y 0.20, then converging to 1.40 wide at y -0.64; rear corners to the rear plate y -0.77 (1.00 wide) |
| Turret plates | front 12 deg (face y 0.916 at the gun axis), cheeks / sides 25 deg, rear 15-20 deg; roof z 2.19, front roof plate down to 2.12; roof 1.33 wide (front view 1.24-1.33) |
| Cupola | centre on the turret axis y -0.34, Ø 0.75, top 2.50 |
| Rear bin | y -0.60 to -1.40, 0.96 wide, rounded rear, z 1.73 to 2.17 -> 2.08 |
| Gun axis / trunnion | z 1.88 (side and front view) / y 0.78 (est.) |
| L/60 gun (photo) | protrudes 2.39 from the turret front: spaced mantlet box front y 1.27, collar 1.20-1.33 Ø 0.25, sleeve 1.33-1.66 Ø 0.19, tube to the **muzzle y 3.30** (0.89 ahead of the nose; published overhang 0.85) |
| L/24 gun (Ausf. N photo, wardrawings) | protrudes 1.24: mantlet to 1.13, collar 1.13-1.26, sleeve block 1.26-1.52 Ø 0.25, tube 1.52-1.91 Ø 0.15, thin end to the **muzzle y 2.15** |

## Method as applied

1. Sheet 2 cut into four views with one scale and origin each (`views.json`); metric grid crops (0.1 m) of every view
   (grid helper in `/data/art/work/panzer_lanes/models_t1/pz3/tools/`), values read top view first (plan of hull and
   turret, fenders), then side (profiles, running gear centres), then front and rear (widths, heights, plate slopes).
2. The coordinates are written into `assets/source/tanks/specs/pz3_chassis.json` (lower hull, fenders, chassis
   details, running gear: shared with the StuG III) and `specs/pz3.json` (superstructure, Ausf. L details, turret,
   guns, paint) by a small helper (`tools/gen_spec.py`, work dir) that computes the rotations of plates lying on sloped
   faces (turret hatches, glacis hatches, nose links) from the plate planes; the JSON is the source.
3. `assets/source/tanks/build_pz3.py` (thin) -> `pz3_common.py` builds the glb, headless and deterministic.
4. Overlay: orthographic renders at 316.7 px/m over each view, distance from every silhouette-edge pixel to the nearest
   drawn line (antenna left out). Round 2 values are the same as round 1 (the base changed only in small details).

**Overlay (round 1)**, silhouette edge -> drawn line, cm:

| View | p50 | p95 | max | Where it is off |
|---|---|---|---|---|
| side | 0.6 | 7.9 | 18.9 | the L/60 (drawing: L/42), longer L mudguard flaps, front spare wheels moved forward to the L photo position |
| top | 0.6 | 11.7 | 18.9 | L/60 tube and L mantlet box, spare wheels, rear fender ends (the drawing's fenders reach -2.74 in plan) |
| front | 0.9 | 3.5 | 7.3 | spaced plate / mantlet box (L parts), fender flaps |
| rear | 0.6 | 3.2 | 8.2 | spare wheels, smoke rack |

Parts the drawing does not cover (from photos): L spaced plates, L/60 and its mantlet, nose track links, mudguard
flap length, the Ausf. N L/24 and mantlet.

## Blueprint (drawing) vs data

The data file is an estimate (BUGS B108); the drawing wins (ADR 0017). The build prints:

```
CHECK ring_y(pivot)    drawing/model 0.100 data 0.000 diff +0.100 WARN
CHECK ring_z           drawing/model 1.620 data 1.650 diff -0.030 WARN
CHECK gun_axis_z       drawing/model 1.880 data 1.900 diff -0.020 WARN
CHECK ring_to_muzzle   drawing/model 3.200 data 3.600 diff -0.400 WARN
CHECK hull_length      drawing/model 5.520 data 5.560 diff -0.040 WARN
CHECK hull_width       drawing/model 2.900 data 2.950 diff -0.050 WARN
CHECK hull_height      drawing/model 1.620 data 1.650 diff -0.030 WARN
CHECK turret_length    drawing/model 2.370 data 2.300 diff +0.070 WARN
CHECK turret_width     drawing/model 1.860 data 2.050 diff -0.190 WARN
CHECK turret_height    drawing/model 0.570 data 0.550 diff +0.020 ok
CHECK turret_box_off   drawing/model -0.315 data -0.120 diff -0.195 WARN
CHECK barrel kwk39_l60 drawing/model 3.200 data 3.600 diff -0.400 WARN   (variants build)
CHECK barrel kwk37_l24 drawing/model 2.050 data 2.050 diff -0.000 ok
```

**Data proposal** (`data/tanks/germany/pz3.json` `shape`, `data/guns/kwk39_l60.json`):

| Key | Data | Measured | Note |
|---|---|---|---|
| hull.length_m | 5.56 | 5.52 | fender tip 2.72 to smoke rack -2.80 (origin 0.04 behind the box centre); fender to fender 5.32 |
| hull.width_m | 2.95 | 2.90 | over the fenders (tracks 2.86) |
| hull.height_m | 1.65 | 1.62 | roof |
| turret.pivot_offset_m | 0.0 | +0.10 | est. ±5 cm (ring not drawn) |
| turret.ring_height_m | 1.65 | 1.62 | |
| turret.length_m / box_offset_m | 2.3 / -0.12 | 2.37 / -0.315 | shell front 0.97 to bin rear -1.40 (the mantlet box adds 0.30 forward; with it 2.67 / -0.165) |
| turret.width_m | 2.05 | 1.86 | base; roof 1.33 |
| turret.height_m | 0.55 | 0.57 | roof 2.19 (cupola 0.88) |
| muzzle.height_m | 1.9 | 1.88 | |
| muzzle.barrel_length_m / kwk39_l60 barrel_length_m | 3.6 | 3.20 | ring to muzzle (muzzle y 3.30) |
| kwk37_l24 barrel_length_m | 2.05 | 2.05 | matches (muzzle y 2.15 on the pz3) |

Kit `pz3_schuerzen` `shape_override` (data, estimated) vs the kit meshes (build HITBOX lines): hull width 3.4 vs
**3.39** over the hanger lips (3.32 over the plates): fine. Turret box width 2.45 / length 2.6 / offset -0.2 vs
**2.43 / 2.55 / -0.39** over the turret skirt (y -1.665..+0.881 from the ring; skirt top 0.55 above the ring, under
the turret roof): proposal: offset -0.39 (the skirt wraps the rear bin, so it sits behind the ring).

Note: `kwk37_l24` is shared with the pz4g, where 2.05 is also the ring-to-muzzle; on the pz3 it matches by chance of
geometry, so no per-tank override is needed.

## Godot check

`godot --headless --path . --import`, then `check_variants.gd -- pz3`:

- round 2, with `data/tanks/germany/pz3.json`: 4 combinations, 4 failures, only from the data (ring 1.65 / pivot 0.0
  vs the model's 1.62 / 0.10 in all four; L/60 barrel 3.6 vs 3.20); the kit parts are found and attached;
- round 2, with the measured values (`--data /data/art/work/panzer_lanes/models_t1/pz3/pz3_measured.json --proposal
  .../pz3_proposal.json`): **4 combinations, 0 failures** (gun_50 / short_75 x no kits / pz3_schuerzen; muzzle 3.200
  and 2.050).

Node contract: `Hull` > `Turret` (1.62 / ring y 0.10) > `Gun` (trunnion y 0.78, z 1.88) > `Muzzle`; `TrackL/R`,
`WheelsL/R` under `Hull`; shared materials through `pz3.glb.import` / `pz3_variants.glb.import` (pz4g mapping).
Determinism: two builds of `pz3.glb` and `pz3_variants.glb` are byte-identical (sha256 checked, rounds 1 and 2).

## Triangles

| Node | Round 1 | Round 2 |
|---|---|---|
| Hull | 2,356 | 2,500 (second row of nose links) |
| Turret | 1,296 | 1,296 |
| Gun (L/60 + mantlet + spaced plate) | 528 | 528 |
| TrackL / TrackR | 1,560 each | 1,560 each |
| WheelsL / WheelsR | 2,504 each | 2,400 each (rollers 8 sides, 6-sided arm hubs, 5-sided sprocket holes) |
| **Total (base, gun_50)** | **12,308** | **12,244** |

Parts in `pz3_variants.glb`: `Gun_kwk39_l60` 528, `Gun_kwk37_l24` 544, `Kit_schuerzen_hull` 1,324,
`Kit_schuerzen_turret` 752. Loadouts (Godot count, `check_variants.gd`):

| Gun | no kits | + pz3_schuerzen |
|---|---|---|
| L/60 (gun_50, base) | 12,244 | 14,320 |
| L/24 (short_75) | 12,260 | 14,336 |

## Paint and readability

pz4g scheme: `dunkelgelb` base, `ger_late_patches` on the hull, `ger_late_turret` on turret and gun (shift 1.9 m),
running gear in fixed colours (no camo), edge wear on. Vertex shade: dark band at the turret base (x0.40 up to
0.18 m), gun and mantlet x0.74, hull roof / deck x0.82 against the turret roof. Markings: Balkenkreuz on the hull
sides (y -0.30) and the rear plate, "634" on the turret side plates ahead of the hatches (as the Bovington "7"; round 2:
the right one sits on the side plate, it was on the cheek plate and clipped).

Game camera (default zoom, ~75-83 px): six big road wheels without bogies, the boxy turret with the bin and the long
thin L/60 separate it from the pz4g (eight small wheels in pairs, sloped turret front, L/48 with a brake); the turret
side hatches read as light squares. Far zoom (~31 px): both tanks become camo lozenges; the gun length is what is left.

## Designed parts

None: every part is real (Ausf. L, Ausf. N gun and mantlet). Game shortcut: the N gun is fitted to the L turret and
hull (historically the N was built on L / M hulls, so only the L spaced plates differ: the base hull keeps them).

## Variants (ADR 0025)

`pz3_variants.glb`: `Gun_kwk39_l60` (+ `Muzzle_kwk39_l60`, extras base) = the base gun incl. the L mantlet and the
spaced mantlet plate; `Gun_kwk37_l24` (+ `Muzzle_kwk37_l24`) with the Ausf. N mantlet (thicker curved mantlet, top
deflector, octagonal-looking sleeve block, stubby tube). Both on the same trunnion (y 0.78, z 1.88) in the base
turret frame (extras turret `base`). The base turret mesh carries no mantlet. No Turret_ / Hull_ variants.

**Schürzen kit** (round 2; data kit `pz3_schuerzen`, model parts `schuerzen_hull`, `schuerzen_turret`):

- `Kit_schuerzen_hull` (attach Hull, for base): per side a front plate bent in towards the nose (z 0.73-1.60 at the
  bend, 1.47 / 0.82 at the front, clearing the sprocket) and four ~1 m plates (y +1.89 to -2.02, z 0.54-1.60,
  2 cm gaps), outer face x 1.62 (bottom) to 1.66 (top), 20 mm drawn (5 mm real) with bevel and edge line, inner faces
  plain sand; one hanger strap per plate on a rail at z 1.575, four arms from the superstructure side and four braces
  from the fender edge per side; crosses on the third plate; camo 1.5x smaller. Reference: sheet 1 view B (Ausf. N
  with Schürzen, same drawing set as the primary sheet; plate joints and heights), wardrawings N profile with skirts.
  The top is at the roof line 1.60 so the gun clears it at -10 deg over the side (checked: `r2/var/*_cam_dep90.png`).
- `Kit_schuerzen_turret` (attach Turret, for base): 8 mm skirt (20 mm drawn), open at the front, plan (1.10, 0.98) ->
  (1.18, 0.72) -> (1.18, -0.72) -> (0.92, -1.30) -> (0.55, -1.53) -> (0, -1.555) and mirrored (hull coordinates, ring
  at y 0.10), z 1.74-2.17 (view B), ~0.25 off the turret sides, 0.15 behind the bin; door gaps and hinges opposite the
  side hatches, three supports per side; "634" moves onto it; inner face plain sand, camo 1.3x smaller, darker low
  edge. Both mantlets / guns sit inside x +-0.42 at y > 0.86 and never meet it; its bottom (1.74) passes over the hull
  skirts (1.60) at any traverse. The antenna moved back to (0.85, -1.70) on the deck so the turret skirt (radius up to
  1.66 from the ring) cannot cut it.
- Base markings: the hull crosses sit behind the hull skirts and the base turret numbers (lowered to z 1.85) behind the
  turret skirt; from high angles slivers of them show over the skirt tops (same as pz4g, B055: a kit cannot hide base
  markings).
Gun ids come from one mapping (`gun_ids` in `specs/pz3.json`); `specs/pz3_variants.json` lists the guns by
configuration.

## Reuse for the StuG III

`specs/pz3_chassis.json` (lower hull, fenders, brake hatches, tow gear, mufflers, idler adjusters, the whole
`running_gear` block) is included by `specs/pz3.json` (`"include": [...]`): included `hull` parts come first, the
including spec's keys win. A StuG spec includes the same file, adds its casemate as `hull` parts, leaves out `turret`
(the builder then parents the Gun to the Hull; coded, not yet exercised) and adds its guns to `guns` / `gun_ids`. The builder is
`pz3_common.py` (`build_wheels_torsion`, part types, determinism, data checks, variants); `build_pz3.py` only calls it.

## Known gaps

- Gun depression over the rear deck: at -10 deg and 180 deg traverse the L/60 (and the L/24's muzzle) dips into the
  engine deck near the hull rear (like B019 on the Pz IV, `r2/var/*_cam_dep180.png`); a rear depression limit belongs
  in data / sim.
- Front spare wheels at the L photo position (y 0.80), not the J drawing's (0.30).
- Nose links read like a grille at the game camera (as on the pz4g), now two rows.
- Ring position estimated (±5 cm); the turret roof is 4-9 cm wider than the front view's reading (25 deg sides).
- The L/24 is short and hard to see at the default zoom when the gun points at the camera (heading 140): a HUD or
  turret-roof mark would tell the configurations apart there, not geometry (critic V1).
- Base markings show in slivers over the skirt tops from high angles (see the kit).

## Rebuild

```bash
blender -b --factory-startup -P assets/source/tanks/build_pz3.py -- --spec assets/source/tanks/specs/pz3.json \
    --out assets/models/tanks/pz3.glb [--blend <scratch.blend>] [--strict]
blender -b --factory-startup -P assets/source/tanks/build_pz3.py -- --spec assets/source/tanks/specs/pz3.json \
    --variants assets/source/tanks/specs/pz3_variants.json --out assets/models/tanks/pz3_variants.glb
godot --headless --path . --import
godot --headless --path . --script res://assets/source/tanks/check_variants.gd -- pz3
```

Review tools (work dir, not in git): `/data/art/work/panzer_lanes/models_t1/pz3/tools/` (`gen_spec.py`, `build.sh`,
`render_ortho.py`, `overlay.py`, `game_sheet.py`, `sheets.py`); round files in `.../pz3/r1/`, `.../pz3/r2/`.

## Critique log

- **Round 1** (fresh critic, 2026-12-01, `/data/art/work/panzer_lanes/models_t1/pz3/critic_round1.md`): **ready for
  David**, L/60 and N. Identity yes (six big wheels, three rollers, boxy turret with bin and small cupola, spaced
  plates, nose links, spare wheels, long L/60), proportions good (overlay median 0.6-0.9 cm), style mostly (detail a
  little finer than pz4g, turret numerals small: taste), game camera good, variants clear except at heading 140 (V1).
  No fix-now. Backlog: right turret number clipped by the cheek plate and a stray glyph beside the L/24 mantlet; one row
  of nose links; L mantlet drum slightly small; far-zoom L/60 a 1 px line; rear-deck gun dip; 12.3k triangles.
  Taste for David: large high-contrast camo, thin numerals, pale edge lines.
- **Round 2** (modeller, 2026-12-01; brief: Schürzen kit + cheap fixes): built `Kit_schuerzen_hull` /
  `Kit_schuerzen_turret` (see Variants); check_variants 4 / 4 with the measured values; right turret number moved
  from the cheek to the side plate (the stray glyph was its clipped "6"); base numbers lowered to 1.85; second row of
  nose links with the retaining bar between; antenna moved back; wheels trimmed (base 12,308 -> 12,244). Left: L
  mantlet drum size, far-zoom gun line, rear-deck gun dip (data / sim), V1 (HUD / mark), the taste items.

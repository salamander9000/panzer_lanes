# gx_t4_axis_medium: Axis medium tier-4 garage pieces (late medium, late medium casemate)

- Date: 2026-12-16 (round 1, round 2 fixes, round 3 / 4 camo fixes)
- Made by: modeller group `gx_t4_axis_medium`, task garage-t4
- What: two garage-only cosmetic models for the [modular garage](../../specs/modular_garage.md), **all designed by the
  game** ([ADR 0017](../../decisions/0017-reference-driven-tank-models.md) designed parts, [ADR 0065](../../decisions/0065-modular-visual-progression.md),
  [ADR 0067](../../decisions/0067-garage-only-game-design-models.md)): an original, period-inspired design (theme: E 50-inspired late
  medium, silhouette only), built from our own builder parts; not a replica of any real vehicle or weapon. No sim, data, roster or
  match change; no existing model file changed.
- Source / licence: own work (CC BY 4.0 like the other tank models); no external reference, drawing or mesh used.
- Status: critic round 1: all four slots ready for David (S4 only); round 2 applied the fix-now items, the S4 backlog it named and a wider hull (art-complete test).

| Id | Garage slot (Axis) | Replaces | Files |
|---|---|---|---|
| `gx_ax_medium4` | hull medium T4, turret medium T4, gun medium T4 (its base `Gun`) | `panther` stand-in ("stand-in: later tier, art not built") | `assets/models/tanks/gx_ax_medium4.glb` |
| `gx_ax_medium4_cm` | casemate medium T4 | wedge proxy | `assets/models/tanks/gx_ax_medium4_cm.glb` |

Every id: spec `assets/source/tanks/specs/<id>.json` + `<id>_variants.json` (only the stand-in `data_proposal`, no variant parts, no
`_variants.glb`), bake config `assets/source/tanks/bake/<id>.json`, textures `assets/textures/tanks/<id>/` (albedo, camo albedo,
normal, ORM, `<id>_body.tres`, `<id>_body_camo.tres`), `.glb.import` mapping `<id>_body` and `tank_track` like `gx_ax_heavy2.glb.import`.
Builder: `assets/source/tanks/build_gx_t4_axis_medium.py` (new, garage-only: a thin module over `build_jagdpanther.py` /
`build_luchs.py`, all imported unchanged; it only adds this design's running gear: six side-by-side steel-rimmed double wheels on
three external bogie units per side, rear sprocket, front idler).

Suggested display names: hull / turret / gun "Late medium (game design)" / "Late medium turret (game design)" / "Late medium
gun (game design)"; casemate "Late medium casemate (game design)".

## Look at these first

Round renders and the critic pack: `/data/art/work/panzer_lanes/garage_t4/gx_t4_axis_medium/round1/` (`critic_pack.md`); round 2 before / after crops in `round2/` (`critic_pack.md`).
Committed model-only renders here: `t3_vs_t4_tank.png` (panther, T4 late medium, Jagdpanther, T4 casemate; round 4 camo), `casemate_row.png` (StuG,
Jagdpanzer IV, Jagdpanther, T4 wedge stand-in, T4 casemate), `rear_views.png` (tank, casemate).

## The tier step T3 -> T4 (what tells them apart)

| | T3 `panther` | T4 `gx_ax_medium4` late medium |
|---|---|---|
| hull | 6.87 m, glacis 55 deg, roof 1.93, 3.27 m wide | **7.28 m** (7.48 over the tracks), **flatter, longer glacis (62 deg, 1.7 m)** with spare links across its foot, roof 1.90, **wide stance: 3.80 m over the skirts** (2.88 m roof) |
| running gear | eight interleaved stations (four disc rows), front sprocket | **six large (0.94 m) steel-rimmed wheels side by side** (dark rim, near-black cushion ring), in pairs on three **external bogie units**, **rear sprocket**, front idler, 0.70 m track |
| sides | bare (skirts only as a kit) | **full-length side skirts** (six plates, h 0.80-1.245) over the top run; the lower 3/4 of the wheels stay in view; spare links and tools on the sloped sponson sides above them |
| deck / rear | two round fans, four louvres, vertical exhausts on the rear plate | **raised central intake housing with slats**, flush side grilles, **exhaust stacks with flame dampers at the deck corners** |
| turret | 2.4 m wide, wide front, big curved mantlet (1.56 m), 2.4 m long | **narrow front plate (1.24 m) between angled cheeks**, **small cast bell mantlet (0.78 m)**, **rangefinder ear bulges**, **long bustle** (3.15 m long, 2.08 m wide), bustle escape hatch, spare links on the bustle sides |
| gun | long tube, double-baffle brake | **stepped taper with a ring, bore evacuator swell at 60 %, compact cylindrical multi-port brake**, swell and brake in **dark heat-blackened steel** (value tell at heading 150); ring -> muzzle 5.95 m (T3 heavy gun: longer, double-baffle brake, no swell) |

Paint: Dunkelgelb + the palette's late patches (turret `ger_late_turret`; projection offset 0.243 m, scaled x1.43 and folded into the camo slot, camo faces cut at the fold planes; spec `camo_scale` / `camo_offset` / `turret_camo_shift`, rounds 3-4) like `panther` / `tiger1` / the T1-T3 gx Axis pieces, baked
with the A25 recipe; crosses on the fourth skirt plate and the upper rear plate, turret number `434`.

## Casemate (casemate contract of the common brief)

`Hull` = the `gx_ax_medium4` hull (same running gear, skirts, glacis; the engine-deck items and deck tools under the superstructure
removed, the exhausts moved to the rear plate, a travel lock, stowage box and cable on the open front deck); `Turret` = the fixed
superstructure, origin on the hull's ring point (0, 0.10, 1.90), flush on the roof, 0.08 m in from the roof edges; `Gun` = the late
medium gun's long casemate version (0.70 m longer tube) in the ball mount.

| | T3 Jagdpanther | T4 `gx_ax_medium4_cm` |
|---|---|---|
| placement | at the front, its front plate continues the glacis | **at the rear**: 4.2 m long over the rear two thirds of the hull, the glacis and a long front deck stay open |
| height | tall | **low: 0.68 m** above the roof (roof h 2.58) |
| plates | front = glacis plane, sloped sides | front 50 deg with **chamfered cheeks (blunt arrow from above)**, sides 25 deg, rear 15 deg |
| mount | cast pot mantlet | **cast ball mount** (r 0.30) in a bolted collar ring, centred |
| roof | hatches, periscopes | **stereo rangefinder bar with end hoods across the front** (the family cue of the T4 turret's ears), low cupola, two-piece hatch, **engine louvres at the rear** |

## Designed parts (ADR 0017; everything here is designed)

Every part list in the two specs is designed (`_doc` "DESIGNED" on the main pieces). What it borrows:

- **Part vocabulary** from our approved specs: low cast cupola, visor block, headlights, spare links, crew hatches, lifting eyes
  (`gxlib` helpers of the gx Axis heavy generator, after pz4g / tiger1); the sprocket and idler builders of `build_jagdpanther.py`; the
  track loop of `build_pz4g.py`.
- **Gun mounts** sized for the garage mix: the turret's bell mantlet nose is at trunnion + 0.22 m and blunt (half width >= 0.37 m
  0.1 m behind the nose, what GarageFit measures), so a big foreign mantlet is narrowed onto it and stays within the seam test's
  12 cm; the casemate's ball front is at trunnion + 0.27 m. A bare tube starts inside either.
- **Plausibility**: welded plates, cast mantlet / ball / collar (cast grain in the bake), German 1940s fittings; ring 2.24 m on a 2.88 m
  roof edge; the turret's own gun clear of the hull at 0 deg (the garage never elevates).
- No overlay check: nothing here has a drawing.

## Measured shape (stand-in `data_proposal`, read off the build)

| Item | `gx_ax_medium4` | `gx_ax_medium4_cm` |
|---|---|---|
| hull length / over the tracks / width over the skirts | 7.28 / 7.48 / 3.80 m | same |
| roof (ring height) | 1.90 m | 1.90 m (superstructure roof 2.58) |
| ring y | +0.10 | +0.10 (superstructure origin) |
| turret box (TURRETBOX) | 3.15 x 2.08 m, 0.80 m above the ring (1.04 with the cupola), centre -0.375 | 4.29 x 2.58 m, 0.68 m, centre -1.61 |
| gun axis h / trunnion y / muzzle y | 2.30 / 1.08 / 6.05 | 2.24 / 0.16 / 5.83 |
| ADR 0030 insets (MEASURED) | front 0.0 at h 0.7, 1.20 at the roof; rear 0.03 at h 0.7, 0.18 at the roof | rear 0.17 at h 0.7 (the rear-plate exhausts) |

## Checks (round 1)

| Check | Result |
|---|---|
| Builder CHECK lines (ring, gun axis, muzzle, roof, turret height vs the stand-in `data_proposal`) | all `ok`, no WARN |
| Determinism (two builds, sha256) | byte-identical, both |
| Triangles (builder, before the bake drops decal faces; round 2; round 4 +0.34k camo cuts: 15,524 / 15,364) | `gx_ax_medium4` 15,188 (Hull 3368, Turret 1884, Gun 616, Tracks 2x1656, Wheels 2x3004); `gx_ax_medium4_cm` 14,986 (2714 / 2336 / 616 / 2x1656 / 2x3004); round 1 15,900 / 15,706. Budget: "tank with kits" up to ~17k (the skirts are built in) |
| Bake (`texture_bake.py`, 2048, CUDA; round 2) | 2438 / 2401 islands, 125 px/m; atlas means checked (no black maps) |
| `check_textures.gd -- gx_ax_medium4 gx_ax_medium4_cm` | 0 failures; 16.0 / 21.3 MB with camo |
| `check_weathering.gd` | Hull mean alpha 0.76 / 0.72, Turret 0.96 / 0.95, Gun 0.95, tracks 0.36, wheels 0.58 |
| `tools/test.sh -gselect=test_garage_seams` (round 2, with the 26 T4 entries wired) | 32/32 passed, 8714 asserts |
| `tools/test.sh -gselect=test_garage_art_complete` (round 2) | 11/11 passed, 1497 asserts. Not-a-copy measure vs T3 (size-normalised AABB proportions / triangles): hull vs panther 7.8 % / 0.7 % (round 1: 2.7 % / 3.4 %, failed), turret 22.8 % / 47.6 %, gun 22.6 % / 6.5 %, casemate hull vs Jagdpanther 50 %, superstructure 89 %, casemate gun vs the Jagdpanther gun 65.7 % |
| Garage assembly (round 2 rerun; `GarageBuilder.build_parts` incl. GarageFit, scratch `tools/garage_check.gd`, 67 combinations, measured like `tests/unit/test_garage_seams.gd`) | 0 failures: seat gaps 0-0.5 cm, whole-gun distance <= 2.0 cm, muzzle >= 0.69 m in front, nothing capped, no drop / slide needed except the tiger1 turret on the panther hull (drop 3 cm), the pz4g guns on our turret (slide 4 cm, round 2) and the light T4 gun on the casemate (slide 3 cm); mantlet narrowing: pz3 gun k 0.91, tiger1 gun k 0.50 (floored, 8.6 cm over, limit 12); burial <= 0.45 m |

Combinations checked: own pieces; our hull with the pz2 / pz3 / pz4g / panther / luchs / tiger1 / gx_ax_heavy2 / gx_ax_light4 /
gx_ax_heavy4 turrets; our turret on the pz2 / luchs / pz3 / pz4g / panther / tiger1 / gx_ax_heavy2 / gx_ax_light4 / gx_ax_heavy4 hulls;
every Axis light / medium / heavy gun of T0-T3 (+ the T4 light gun and heavy gun of the other groups, work in progress) on our
turret; our gun on the pz2, pz2.T02, luchs, luchs.T02, pz3, pz4g, panther, gx_ax_heavy1, gx_ax_heavy2, tiger1, gx_ax_light4,
gx_ax_heavy4 turrets and the StuG, gx_ax_heavy1_cm, gx_ax_heavy2_cm, gx_tiger1_cm, gx_ax_heavy4_cm casemates; our casemate with
light, medium, heavy and the three howitzer guns (+ the T4 heavy howitzer).

## Rebuild

```bash
# specs are committed JSON; their first version was written by the scratch generator
# /data/art/work/panzer_lanes/garage_t4/gx_t4_axis_medium/tools/make_specs.py
for id in gx_ax_medium4 gx_ax_medium4_cm; do
  blender -b --factory-startup -P assets/source/tanks/build_gx_t4_axis_medium.py -- --spec assets/source/tanks/specs/$id.json \
      --out assets/models/tanks/$id.glb
  blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank $id --device CUDA
done
tools/tank_texture_imports.sh gx_ax_medium4 gx_ax_medium4_cm
godot --headless --path . --import
godot --headless --path . --script res://assets/source/tanks/check_textures.gd -- gx_ax_medium4 gx_ax_medium4_cm
```

## Known limits (round 1)

- At far zoom from above the T4 turret reads apart from the Panther's mainly by its length (long bustle) and the narrow front; both
  wear the same paint.
- The casemate's mount sits in the middle of the hull: short guns (pz2, the 15 cm howitzer) end over the front deck, 0.7-0.8 m in
  front of the ball, behind the hull nose (seam test passes; it looks like a short gun on a long chassis).
- Gun tube plain Dunkelgelb shaded x0.48 like the Panther's; at heading 150 the T4 gun's tell is the dark brake and swell (small
  at far zoom).
- Zimmerit not modelled (art_style "As built").

## Critique log

- Round 1: built, baked, checked. Critic (`/data/art/work/panzer_lanes/garage_t4/critic_r1_gx_t4_axis_medium.md`): all four slots
  ready for David, no S3; fix now (S4): black strip at the rear deck edge, two black texels on the casemate travel lock; backlog: gun vs
  panther gun at heading 150, turret vs panther turret at far y35 (length only), sparse upper hull sides, short guns on the casemate,
  tris over the 14.3k base bar; taste: casemate rangefinder bar reads like a stowed pipe, plain-Dunkelgelb turret, plain glacis.
- Round 2: (1) the black strip was not the stowage box: the mirrored sponson convex spans the full width and its top was coplanar with
  the deck (z-fight); its top now sits 4 mm under the roof (as panther), and the rear box is flat and low inside the deck footprint;
  (2) travel-lock arms stand 1.5 cm above the beam (coplanar overlapping tops baked black); (3) evacuator swell and muzzle brake of
  both guns in dark heat-blackened steel; (4) spare links on both sponson sides above the skirts; trims: hidden inner wheel discs
  dropped, bogie cylinders 8 segments, skirt plates unbevelled (-0.7k tris each); (5) for the strengthened art-complete test (hull vs
  panther only 2.7 % apart in proportion): a wider stance, track, wheels, sponsons and skirts 0.10 m further out per side (3.80 m
  over the skirts, roof 2.88 m), casemate base 1.36 m half width. Rebuilt, rebaked, all checks and both garage tests rerun (table).
  Left: turret at far y35, short guns on the casemate, the rangefinder bar (taste), still ~6 % over the base tris bar.
- Round 3 (orchestrator, from the final evidence): the camo read bolder / larger than panther / tiger1 at game zoom (clamped
  projection streaks outside the 6.4 x 4.8 m slot on the long hull, turret front and gun; long unbroken bands on the big plates).
  Recipe `/data/art/work/panzer_lanes/garage_t4/axis_camo_fix.md` applied in `build_gx_t4_axis_medium.py` (fold instead of clamp,
  this process only) and spec key `camo_scale` 1.3; geometry and triangles unchanged (two builds byte-identical). Rebaked (atlas
  median albedo 112,97,60, normal 128,128,255, 0 % black), `check_textures` 0 failures, `test_garage_seams` 32/32,
  `test_garage_art_complete` 11/11. Compare: `/data/art/work/panzer_lanes/garage_t4/gx_t4_axis_medium/camofix/camo_compare.png`.
- Round 4 (final gate F1, S3): the fold ran per vertex, so long two-triangle plates interpolated their palette UVs straight across
  the fold line: camo stretched ~2x along the hull (palette UV per metre along / across 0.058 / 0.102, ratio 0.52 hull, 0.84 turret).
  `build_gx_t4_axis_medium.py` now cuts every camo (`base`) face at the fold planes before projecting (bmesh bisect on those faces);
  spec `camo_offset` 0.243 m with `camo_scale` 1.43 puts the hull's two fold lines on breaks (y 1.96 glacis top / first skirt gap,
  y -2.44 fifth skirt gap), `turret_camo_shift` 0.077 (turret) / 1.26 (superstructure) keeps them off the turret and the casemate.
  Ratio now 1.00 (area-weighted median) on hull and turret / superstructure of both ids, along = across 0.112 (p5-p95 0.86-1.16;
  panther 0.98 / 1.00, p5-p95 0.74-1.10; tiger1 1.00; gx_ax_light4 1.00), scratch `tools/camo_ratio.py`. Shovel blade tool steel
  (`steel_dark`). Triangles 15,524 / 15,364 (+0.34k from the cuts). Rebaked (median albedo 112,97,60, normal 128,128,255, 0 %
  black), `check_textures` 0 failures, `test_garage_seams` 32/32, `test_garage_art_complete` 11/11, builds byte-identical. Known:
  the mirror at y 1.96 shows as a symmetric shape on the sponson side behind the first skirt gap (front quarter, partly under the
  shovel / jack). Compare: `/data/art/work/panzer_lanes/garage_t4/gx_t4_axis_medium/camofix2/camo_compare2.png`.

## Scratch tools (not in git)

`/data/art/work/panzer_lanes/garage_t4/gx_t4_axis_medium/tools/`: `make_specs.py` + `gxlib.py` (spec generator), `assemble.py`
(Blender twin of `GarageBuilder.build_parts` incl. the wedge proxy), `lookrow.py` (Cycles rows with the baked maps at the fitted game
camera), `garage_check.gd` (headless `build_parts` + GarageFit over 67 combinations), `mantlet_probe.gd` (GarageFit's mantlet
measure), `preview.py` / `montage.py` (Workbench previews), `bake_all.sh`, `sheets.sh` (the round's renders).

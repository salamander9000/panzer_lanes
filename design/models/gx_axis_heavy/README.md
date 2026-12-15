# gx_axis_heavy: Axis heavy garage pieces (early heavy, heavy prototype, three casemates)

- Date: 2026-12-15 (round 1, round 2 polish)
- Made by: modeller group `gx_axis_heavy`, task garage-art-complete (B382)
- What: five garage-only cosmetic models for the [modular garage](../../specs/modular_garage.md), **all designed by the
  game** ([ADR 0017](../../decisions/0017-reference-driven-tank-models.md) designed parts, [ADR 0065](../../decisions/0065-modular-visual-progression.md)):
  stylised, period-inspired, built from our own builder parts; not replicas of any real vehicle or weapon. No sim, data,
  roster or match change; no existing model file changed. David authorised the previously deferred early heavies.
- Source / licence: own work (CC BY 4.0 like the other tank models); no external reference, drawing or mesh used. The
  Tiger hull of `gx_tiger1_cm` is our own `tiger1` spec (its references: [tiger1 README](../tiger1/README.md)).
- Status: critic round 1: all five ready for David (S4 backlog only); round 2 applied four S4 polish items (below).

| Id | Garage slot (Axis) | Replaces | Files |
|---|---|---|---|
| `gx_ax_heavy1` | hull heavy T1 + turret heavy T1 "early heavy" | `tiger1` proxy ("proxy: early heavy not built") | `assets/models/tanks/gx_ax_heavy1.glb` |
| `gx_ax_heavy2` | hull heavy T2 + turret heavy T2 "heavy prototype" | `tiger1` proxy ("proxy: heavy prototype not built") | `assets/models/tanks/gx_ax_heavy2.glb` |
| `gx_ax_heavy1_cm` | casemate heavy T1 | flat wedge proxy | `assets/models/tanks/gx_ax_heavy1_cm.glb` |
| `gx_ax_heavy2_cm` | casemate heavy T2 | flat wedge proxy | `assets/models/tanks/gx_ax_heavy2_cm.glb` |
| `gx_tiger1_cm` | casemate heavy T3 | flat wedge proxy | `assets/models/tanks/gx_tiger1_cm.glb` |

Every id: spec `assets/source/tanks/specs/<id>.json` + `<id>_variants.json` (only the stand-in `data_proposal`, no variant
parts, no `_variants.glb`), bake config `assets/source/tanks/bake/<id>.json`, textures `assets/textures/tanks/<id>/`
(albedo, camo albedo, normal, ORM, `<id>_body.tres`, `<id>_body_camo.tres`), `.glb.import` mapping `<id>_body` and
`tank_track` like `tiger1.glb.import`. Builder: `assets/source/tanks/build_gx_heavy.py` (new, garage-only: a thin module
over `build_luchs.py` that picks the running gear per spec, `torsion` = `pz3_common.build_wheels_torsion`, `tiger` =
`build_tiger1.build_wheels_tiger`; every existing builder imported unchanged).

## Look at these first

Round renders and critic packs: `/data/art/work/panzer_lanes/garage_art_complete/gx_axis_heavy/round1/` (full pack) and
`round2/` (before / after of the polished spots, rows 01 and 04 again); `critic_pack.md` in each. Committed model-only renders: none yet (the orchestrator decides after the critic).

## The tier step T1 -> T2 -> T3 (what tells them apart)

| | T1 `gx_ax_heavy1` early heavy | T2 `gx_ax_heavy2` heavy prototype | T3 `tiger1` Tiger I |
|---|---|---|---|
| hull length (lower hull) / width over guards | 5.76 m / 3.04 m | 6.02 m / 3.33 m | 6.29 m / 3.70 m |
| hull roof | 1.90 m (tallest, boxy) | 1.86 m | 1.78 m |
| front | stepped: lower nose, near-vertical upper nose with spare links, short flat glacis, **vertical driver's plate** | rounded nose (three facets), **one sloped glacis** (~60 deg) up to the roof | vertical driver's plate over a flat front deck |
| running gear | **seven small (0.60 m) tyred wheels** on torsion arms, **three return rollers**, 0.42 m track | **seven large (0.82 m) wheels interleaved in two visible rows**, no rollers, 0.58 m track | eight stations, three overlapping rows, 0.72 m track |
| turret | compact, **centred** (ring +0.05), flat front, **flat box mantlet**, drum cupola at the rear centre, two-door side hatches, no bin | larger, **set forward** (ring +0.45), **curved front** (plan ellipse, rounded shoulders), **half-round rotor mantlet**, low cupola left, **rear stowage bin**, smoke dischargers | horseshoe, flat front plate, big cast mantlet, bin |
| own gun | medium-long, single-chamber brake, tip 4.61 m | long, double-baffle brake, tip 5.40 m | 88 L/56, large brake |
| deck / rear | two rows of dark radiator slats, one big transverse muffler | two round fan covers, rear intake, two horizontal mufflers, spare links on the hull sides | square grilles, vertical mufflers |

Paint: all three in the Axis neighbour scheme (Dunkelgelb + the palette's late patches, turret `ger_late_turret`;
pz3 / pz4g / tiger1 / panther use the same), baked with the A25 recipe; casemate superstructures take the hull camo.

## Casemates (casemate contract of the common brief)

`Hull` = the hull of the chosen tier (same running gear, lower hull, sponsons, fenders; only the roof items under the
superstructure are removed or moved onto it); `Turret` = the fixed superstructure, origin on the hull's ring point and
flush on the roof (its bottom face lies on the roof, set 0.085-0.10 m in from the hull sides, so a ledge shows and
nothing hangs over); `Gun` = the casemate's own gun at the mount. The garage's casemate entry names the same model for
hull and turret, so the superstructure always sits on its own hull.

| | T1 `gx_ax_heavy1_cm` | T2 `gx_ax_heavy2_cm` | T3 `gx_tiger1_cm` |
|---|---|---|---|
| hull | `gx_ax_heavy1` | `gx_ax_heavy2` | `tiger1` (spec parts copied) |
| language | **boxy**: flat front (3 deg) on the driver's plate line, 8 deg sides, rear door, side boxes on the roof ledge | **sloped plates**: 40 deg front breaking above the 60 deg glacis, 25 deg sides, 12 deg rear, rear bin | **long and low, sloped all round**: 55 deg front continuing the driver's plate, 22 deg sides, 35 deg rear, 3.2 m long, 0.72 m high |
| gun mount | simple flat box mantlet offset 0.18 m right, sleeve | cast gun housing (rounded section) standing out of the front plate, vertical face, sleeve | cast conical collar standing out of the front plate, collar ring |
| own gun | long tube, compact double brake, tip 5.58 m | long tube with a cast bell mantlet, double brake, tip 5.95 m | heavy sleeve, long tube, large double brake with centre ring, tip 6.30 m |
| height | 2.64 m roof | 2.64 m roof | 2.50 m roof |

## Designed parts (ADR 0017; everything in this folder is designed)

Every part list in the five specs is a designed part (`_doc` on the main pieces). What each borrows:

- **Part vocabulary and details** from our approved specs: two-door side hatches, drum cupola, visor blocks, MG ball,
  spare links, tools, headlights (pz3 / pz4g); low cast cupola, periscopes, round crew hatches, mufflers with guards,
  smoke-discharger look (tiger1); torsion running gear (pz3_common), interleaved running gear (build_tiger1).
- **Gun mounts** sized for the garage mix: the mantlet / housing face is at trunnion + 0.20-0.28 m, so a gun's own mantlet
  (tiger1, pz3, stug3, the Jagdpanther's gun) sits on it, and a bare tube (pz2, pz4g, panther) starts inside the sleeve.
- **Plausibility**: welded plate (T1, casemates) or cast-look front (T2 turret, the casemate housings / collar), German
  1940s fittings; rings fit the hulls (T1 2.04 m turret on a 2.64 m roof width, T2 2.04 m on 3.0 m); guns clear of the
  hull at 0 deg (the garage never elevates).
- No overlay check (no drawing: nothing here is a real vehicle).

## Checks (round 1)

| Check | Result |
|---|---|
| Builder CHECK lines (ring, gun axis, muzzle, roof, turret height vs the stand-in `data_proposal`) | all `ok`, no WARN |
| Determinism (two builds, sha256) | byte-identical, all five |
| Triangles (builder, before the bake drops decal faces; round 2: T1 14,168 / C1 13,838 with the new spare wheels) | `gx_ax_heavy1` 14,068 (Hull 3226, Turret 1538, Gun 300, Tracks 2x1612, Wheels 2x2890); `gx_ax_heavy2` 12,600 (3162 / 1844 / 436 / 2x1080 / 2524+2474); `gx_ax_heavy1_cm` 13,738 (3002 / 1296 / 436 / 2x1612 / 2x2890); `gx_ax_heavy2_cm` 11,610 (2394 / 1510 / 548 / 2x1080 / 2524+2474); `gx_tiger1_cm` 13,166 (2600 / 1514 / 620 / 2x1136 / 2x3080). Budget: 10-14.3k like the approved tanks |
| Bake (`texture_bake.py`, 2048) | islands / density: 2028 / 148 px/m, 1476 / 149, 1948 / 148, 1384 / 147, 1590 / 137 |
| `check_textures` (scratch copy `tools/check_textures_gx.gd`: the committed one needs a `_variants.glb` and a data file) | 0 failures: external `<id>_body.tres`, UVs in 0..1, tangents, tracks on `tank_track.tres`, VRAM-compressed maps, 16.0 / 21.3 MB with camo |
| `check_weathering` | Hull mean alpha 0.71-0.79, Turret 0.94-0.95, Gun ~0.95, tracks 0.34-0.37, wheels 0.58-0.61 (wheels factor 0.6 as tiger1) |
| Garage fit (round 2, with the rebased `GarageFit`, `FIT` lines of `garage_check.gd`) | 45 combinations, 0 failures; no turret drop and no gun slide needed anywhere, nothing capped or buried; GarageFit narrows the tiger1 gun's mantlet wings on the T1 / T2 turrets and C1 / C2 (k 0.50-0.57); `mantlet_no_slice` only for the stug3 gun on C1 (shared gun) |
| Garage assembly (`GarageBuilder.build_parts`, scratch `tools/garage_check.gd`, 45 combinations: own pieces, our turrets on pz4g / panther / tiger1 hulls, tiger1 / pz4g / panther / pz2 turrets on our hulls, pz2 / pz3 / pz4g / tiger1 / panther / stug3 / Jagdpanther guns on our turrets and casemates) | 45 built, 0 null / missing nodes; every turret bottom on its ring (0.000; `gx_tiger1_cm` -0.020 = the gun collar's lowest edge inside the superstructure, hidden); every gun's rear end behind the mount face (inside the mantlet / housing) |

Known in the garage mix (not a fault of these pieces): the StuG gun (`stug3`, heavy gun T1) brings its own tall mount
box, which stands 7 cm above the T1 turret's front roof edge, as it does on the Tiger turret today. Big flat mantlets
(tiger1) sit on the mount faces; on the sloped casemate fronts (T2, T3) their upper edge stands off the plate (a
mantlet held by the housing / collar); the casemates' own guns and the Jagdpanther gun fit the slopes.

## Rebuild

```bash
# specs are committed JSON; their first version was written by the scratch generator
# /data/art/work/panzer_lanes/garage_art_complete/gx_axis_heavy/tools/make_specs.py
for id in gx_ax_heavy1 gx_ax_heavy2 gx_ax_heavy1_cm gx_ax_heavy2_cm gx_tiger1_cm; do
  blender -b --factory-startup -P assets/source/tanks/build_gx_heavy.py -- --spec assets/source/tanks/specs/$id.json \
      --out assets/models/tanks/$id.glb
  flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank $id --device CUDA
  tools/tank_texture_imports.sh $id
done
godot --headless --path . --import
```

## Critique log

- Round 1: built, baked, checked. Critic (`/data/art/work/panzer_lanes/garage_art_complete/critic_round1_gx_axis_heavy.md`):
  all five **ready for David**, no fix-now; S4 backlog: T1 / C1 spare wheels plain camo discs; T1 turret rear number half
  under the smoke-candle rack; garage mix: the stug3 gun's mount box stands above the T1 turret / C1 front, the tiger1 /
  stug3 flat mantlets stand in front of the T2 rotor mantlet and off the sloped casemate fronts (shared-gun fit, not these
  pieces); taste: a paint cue would strengthen the T1 / T2 read at far zoom.
- Round 2 (S4 polish named by the orchestrator): (1) T1 / C1 spare wheels get the road-wheel look (plain wheel paint, dark
  tyre ring and hub, like pz4g); (2) T1 turret smoke rack raised to the roof edge, number `114` 4 cm lower, now whole;
  (3) `gx_tiger1_cm` number `332` behind the cleaning rods and under the tow cable (>= 10 cm clear), 0.15 m, pistol port
  moved forward; (4) T1 / C1 muffler body dark burnt steel, rust only on the outlet. Rebuilt and rebaked `gx_ax_heavy1`,
  `gx_ax_heavy1_cm`, `gx_tiger1_cm`; checks rerun (table above). Left as backlog (not these pieces): the shared-gun
  mantlet fits.

## Scratch tools (not in git)

`/data/art/work/panzer_lanes/garage_art_complete/gx_axis_heavy/tools/`: `make_specs.py` + `gxlib.py` (spec generator),
`assemble.py` (Blender twin of `GarageBuilder.build_parts` incl. the wedge proxy), `lookrow.py` (Cycles rows with the baked
maps at the fitted game camera), `garage_check.gd` (headless `build_parts` over 45 combinations), `check_textures_gx.gd`
(the committed `check_textures.gd` minus the `_variants.glb` / data-file parts), `preview.py` / `montage.py` (Workbench
previews, sheets), `bake_all.sh`, `sheets.sh` (the round's renders).

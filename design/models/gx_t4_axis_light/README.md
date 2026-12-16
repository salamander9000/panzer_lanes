# gx_t4_axis_light: Axis light T4 garage pieces ("Luchs II" hull + turret, light gun T4, autocannon T4)

- Date: 2026-12-16 (round 1 + polish round 2 + camo fix)
- Made by: modeller group `gx_t4_axis_light`, task garage-t4
- What: one garage-only model id with a variants glb for the [modular garage](../../specs/modular_garage.md), **all designed by
  the game** ([ADR 0017](../../decisions/0017-reference-driven-tank-models.md) designed parts, [ADR 0065](../../decisions/0065-modular-visual-progression.md),
  [ADR 0067](../../decisions/0067-garage-only-game-design-models.md)): stylised, period-inspired (late war / early post-war, ~1945-55),
  built from our own builder parts; not a replica of any real vehicle or weapon, no real calibres or designations. No sim, data,
  roster or match change; no existing model file changed.
- Source / licence: own work (CC BY 4.0 like the other tank models); no external reference, drawing or mesh used.
- Status: critic round 1: all four slots ready for David (no fix-now); round 2 = a short polish (sponson-side detail, track-link racks, turret camo / weathering).

| Id / part | Garage slot (Axis) | Replaces (stand-in) | File |
|---|---|---|---|
| `gx_ax_light4` `Hull` (+ `TrackL/R`, `WheelsL/R`) | hull light T4 | `luchs` hull repeat | `assets/models/tanks/gx_ax_light4.glb` |
| `gx_ax_light4` `Turret` | turret light T4 | `luchs` turret repeat | `assets/models/tanks/gx_ax_light4.glb` |
| `gx_ax_light4` `Gun` + `Muzzle` (= `Gun_gx_lg_ax4` in the variants glb) | gun light T4 | `luchs` gun repeat | `assets/models/tanks/gx_ax_light4.glb` |
| `Gun_gx_ac_ax4` + `Muzzle_gx_ac_ax4` | gun autocannon T4 | `luchs` gun repeat | `assets/models/tanks/gx_ax_light4_variants.glb` |

Garage specs (for `data/view/garage_playground.json`, the coder's): hull / turret / light gun `{"model": "gx_ax_light4"}`,
autocannon `{"model": "gx_ax_light4", "part": "Gun_gx_ac_ax4"}`. Suggested display names: hull and turret "Luchs II (game
design)", light gun "Late light gun (game design)", autocannon "Heavy autocannon (game design)".

## Look at these first

Committed model-only renders (Godot, game light, the real garage assembly): `light4_views.png` (3/4 front and rear, side,
top), `hull_turret_slots.png` (luchs | T3 fast scout | T4 and the turret row at the game camera), `light_gun_row.png`,
`autocannon_row.png`. Critic pack: `/data/art/work/panzer_lanes/garage_t4/gx_t4_axis_light/round1/` (`critic_pack.md`); round 2 renders (compact): `round2/` (`00_round1_vs_round2.png` first).

## What tells the T4 pieces apart (all DESIGNED)

| | T3 | T4 (this group) |
|---|---|---|
| hull | `gx_ax_scout` fast scout: 6.06 x 3.14 m (skirts), roof 1.78, one-piece flat glacis, six interleaved 0.80 m wheels, no rollers, skirts over the top run | **5.32 x 2.96 m, roof 1.90**: **pike glacis** (two plates meeting at a welded ridge, 56 deg along the ridge, swept back 22 deg), tall sponsons leaning in 25 deg, **five stations of dual 0.72 m wheels** (not interleaved), **three return rollers**, visible top run, 0.50 m track, front fender lockers and headlights, cross-mounted mufflers on the rear plate, armoured engine grille box; sponson sides (round 2): spare road wheel (left rear), bolted inspection panels, weld seams along the edges and a plate joint, grab handles, a stowage box (right), tool box / shovel (left), jack / tow cable / spare links (right) |
| turret | `luchs` `Turret_l_50` "Luchs Scout": hexagonal, 2.0 x 1.84 m, 0.58 high | **low and long**: 2.76 m (3.08 with the bustle bin) x 2.04 m, 0.54 high; narrow front plate leaning 35 deg where the gun sits, cheeks swept 48 deg in plan, sides leaning 22 deg, **undercut bustle** with a stowage bin, low cupola right rear, loader hatch, sight hood, smoke dischargers, spare links, grab rails, number 401 |
| light gun | `luchs` long gun: 2.90 m from the trunnion, tube r 0.058, cast Saukopf, double-baffle brake | **3.43 m**, dark tube r 0.07 -> 0.064, **fume-extractor bulge** r 0.104 in vehicle paint (a light band at the game camera), **slotted cylinder brake** r 0.095, **welded box mantlet** with recoil cylinders and a coax port |
| autocannon | `Gun_gx_ac_ax3` twin barrels in an armoured housing (2.35 m) | **one long barrel** (3.03 m), recoil-spring sleeve, multi-port brake, receiver box, **big dark pan drum** (0.58 m across) on top, small cradle shield: from above one line with a dark disc |

The pike nose, the taller hull and the dual wheels with rollers are the hull's read at the game camera; the long turret with
the bustle bin is the turret's. The autocannon's drum is dark steel on purpose (base paint merged into the turret camo at
the game camera in the first try).

## Files

| File | What |
|---|---|
| `assets/source/tanks/build_gx_t4_axis_light.py` | new garage-only thin module over `build_luchs.py` (all builders imported unchanged): swaps in `build_wheels_t4` (dual road wheels, return rollers on brackets, shock absorbers, `_spoked_ring` sprocket / idler) and folds the camo projection (below) |
| `assets/source/tanks/specs/gx_ax_light4.json`, `gx_ax_light4_variants.json` | spec (every part `_doc`ed DESIGNED); variants: `Turret_lx2` / `Gun_gx_lg_ax4` = the base parts, `Gun_gx_ac_ax4`, the stand-in `data_proposal` (shape + two configurations for the barrel lengths) |
| `assets/source/tanks/bake/gx_ax_light4.json` | bake config (the gx_ax_scout / panther recipe, spray3 camo option, `builder` key) |
| `assets/models/tanks/gx_ax_light4.glb`, `gx_ax_light4_variants.glb` (+ `.glb.import`: `gx_ax_light4_body` -> `assets/textures/tanks/gx_ax_light4/gx_ax_light4_body.tres`, `tank_track` shared) | baked models |
| `assets/textures/tanks/gx_ax_light4/` | `gx_ax_light4_albedo(_camo)/normal/orm.png` (+ `.import`), `gx_ax_light4_body(_camo).tres` |

The spec is written by a scratch generator (`/data/art/work/panzer_lanes/garage_t4/gx_t4_axis_light/tools/make_spec.py`);
the committed JSON is the source of truth and editable by hand.

## Camo scale (garage-t4 Axis camo fix)

The final evidence showed the Axis T4 camo bolder and larger than tiger1 / panther at the game camera. Cause (measured by the
Axis heavy group, `/data/art/work/panzer_lanes/garage_t4/axis_camo_fix.md`): `build_tank.Palette.camo_uv` clamps projection
coordinates outside the 6.4 x 4.8 m camo slot (straight streaks), and the same-size patches run unbroken over the big T4 plates.
Fix, in this group's files only: `build_gx_t4_axis_light.py` wraps `camo_uv` so a coordinate outside the slot is mirrored back
into it (fold, identity inside +-3.15 / +-2.35 m), and multiplies the coordinates by the spec key `camo_scale` first
(`specs/gx_ax_light4.json`: **1.3**, `_doc_camo`; the Axis heavy value, checked against luchs / gx_ax_scout / tiger1 / panther:
the patch size now matches them at default and far zoom). Final-gate correction (the per-vertex fold interpolated across fold lines on long faces: one turret roof face measured
along / across 0.52): the module now also cuts every `base` face at the fold planes before the projection (the corrected
heavy-group module, copied), `camo_offset_m` -0.12 puts the two hull folds at y +2.54 (low on the pike nose) and -2.30 (rear
edge of the engine deck), and `turret_camo_shift` 0.98 (was 1.9) keeps the whole turret in one slot (no fold on it). Palette UV
per metre on the large camo faces (`gx_t4_axis_heavy/tools/camo_uv_ratio.py`, baked glbs): along 0.100-0.102, across
0.092-0.102, ratio 0.98-1.11 (base glb, 49 faces; 1.11 = the 25 deg leaning sponson sides, 1 / cos 25) and 0.98-1.08 (variants
turret). Outline unchanged; the cut adds 150 hull triangles (built 15,050, baked 14,836). Re-baked: median albedo 109, 94, 60,
normal 128, 128, 255, 0 % black. Compares: `/data/art/work/panzer_lanes/garage_t4/gx_t4_axis_light/camofix/camo_compare.png`
(first fix), `camofix2/camo_compare.png` (face cut).

## Rebuild

```bash
B="blender -b --factory-startup -P assets/source/tanks/build_gx_t4_axis_light.py --"
$B --spec assets/source/tanks/specs/gx_ax_light4.json --out assets/models/tanks/gx_ax_light4.glb
$B --spec assets/source/tanks/specs/gx_ax_light4.json --variants assets/source/tanks/specs/gx_ax_light4_variants.json \
    --out assets/models/tanks/gx_ax_light4_variants.glb
blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank gx_ax_light4 --device CUDA
tools/tank_texture_imports.sh gx_ax_light4
godot --headless --path . --import
```

## Measured (stand-in data, `data_proposal`)

| Item | Value |
|---|---|
| hull length / width over the tracks / roof | 5.32 m (body; 5.58 with mudguards and tow gear) / 2.96 m (3.00 over the mudguards) / 1.90 m |
| ring centre (pivot) / ring height (collar, r 0.99) | y -0.35 / h 1.95 |
| turret box | 3.08 x 2.12 m incl. bin and fittings, 0.54 high over the ring, centre 0.51 m behind the pivot |
| gun axis / trunnion | h 2.22 (0.27 over the ring) / 0.60 m ahead of the ring |
| ring -> muzzle | light gun 4.03 m, autocannon 3.63 m |
| running gear | 5 x dual 0.72 m wheels at y 1.44 .. -1.68 (pitch 0.78), sprocket y 2.22 (front), idler y -2.36, rollers y 1.02 / -0.12 / -1.27, track 0.50 m, pitch 0.14 |

## Checks (round 1)

| Check | Result |
|---|---|
| Builds (headless, twice) | byte-identical; CHECK ring / gun axis / muzzle / roof / turret height all `ok`; no WARN |
| Triangles (baked, decals removed) | after the camo cut: 14,836 (Hull 4,150, the rest as round 2); round 2: 14,686: Hull 4,000, Turret 1,550, Gun 720, TrackL/R 1,470, WheelsL/R 2,738; `Gun_gx_ac_ax4` 888 (round 1 14,140; scout 13,942; budget 10-14.3k, with built-in kit up to ~17k: the side kit costs ~1.1k, trimmed by ~0.5k elsewhere: no splash ring, 4-sided panel bolts, simpler wheel hub, 10-segment inner discs, 14-segment idler) |
| Bake (2048; camo fix on CUDA) | 2,386 islands, 143 px/m, 5 markings (sponson crosses, rear cross, turret 401 both sides) |
| `check_textures.gd` | 0 failures (16.0 MB VRAM, 21.3 MB with camo; no data file: assembled check skipped) |
| `check_weathering.gd` | round 2: Hull 0.77 / Turret 0.84 (round 1 0.95) / Gun 0.95 / autocannon 0.95 / tracks 0.36 / wheels 0.56 |
| Garage assembly (`GarageBuilder.build_parts` + GarageFit, scratch `garage_check.gd`, the seam test's criteria) | **58 combinations, 0 failures** (round 1 and round 2): T4 hull with 12 turrets (pz2, pz2 T02, luchs, luchs T02, pz3, pz4g, panther, gx_ax_heavy1/2, tiger1, gx_ax_medium4, gx_ax_heavy4) and its own; T4 turret on 8 hulls and with 13 guns (light / medium / autocannon T0-T4 incl. the gx_ax_medium4 gun); T4 light gun on 12 turrets and 8 casemates (stug3, Jagdpanzer IV, Jagdpanther, gx_ax_heavy1/2_cm, gx_tiger1_cm, gx_ax_medium4_cm, gx_ax_heavy4_cm); autocannon on the 4 other light turrets. Drop 0-0.03 m, slide 0-0.20 m, mantlet k 1.0 everywhere, burial <= 0.48 m, muzzle margin >= 0.14 m |
| Clearance (gun vs hull, Blender BVH) | -10 deg clear over the front and sides; over the engine deck (traverse 150-195 deg) -6 deg (autocannon -4) before the barrel meets the grille box; at ~210 deg the barrel crosses the hull whip antenna (garage only, no poses are shown) |
| Game camera | hull 52.5 px at default zoom (fitted camera, 2560x1440), ~13 px/m |

## Critique log

| Round | Critic said | Changed | Left |
|---|---|---|---|
| 1 (critic, `garage_t4/critic_r1_gx_t4_axis_light.md`) | all four slots ready for David, no fix-now. Backlog S4: spare-link racks read as dark windows / grilles; sponson sides plainer than the scout; heading-150 far gun read (camera geometry, as B389); deck clearance -6 deg / antenna; drum outside the armour. Taste: SPG-like rear 3/4, pike nose, tier step by height not length, turret paler / less weathered than the hull | (round 2, polish asked by the orchestrator) sponson sides: spare road wheel, bolted panels, weld seams, grab handles, right stowage box (pick handle dropped for the wheel); every spare-link rack (glacis, right sponson, turret sides) in worn metal with two grouser bars and a horn per link; turret on the hull's camo pattern (`ger_late_patches`, was `ger_late_turret`) and weathered like the hull (factor 1.0 + dust floor 0.15: mean alpha 0.84, was 0.95). Silhouette, guns and joins unchanged | clearance / drum placement, heading-150 far read and the taste items (below) |
| 2 | (no critic round: polish only) | | |
| camo fix | orchestrator (final evidence): Axis T4 camo bolder / larger than tiger1 / panther at the game camera | fold instead of clamp + `camo_scale` 1.3 (recipe above), re-bake; `check_textures` 0 failures, `test_garage_seams` 32/32 | |
| camo cut | final gate: per-vertex fold stretched the camo on long faces (turret roof ratio 0.52) | faces cut at the fold planes, `camo_offset_m` -0.12, turret shift 0.98; ratio 0.98-1.11; `check_textures` 0 failures, `test_garage_seams` 32/32 | |

Proposed `design/BUGS.md` rows (backlog, critic R1): art S4 `gx_ax_light4` gun depression over the engine deck only -6 deg
(autocannon -4) at traverse 150-195 deg, the hull whip antenna crosses the barrel at ~210 deg (garage shows no traverse);
art S4 `Gun_gx_ac_ax4` pan drum outside the armour ahead of the turret front (game-art plausibility), drum elevation
clearance not rendered; art S4 T4 light gun / autocannon vs T3 not told apart at heading 150 far zoom (camera geometry, as B389).

## Taste for David

- The tall slab hull with the low, wide turret reads a little like a self-propelled gun from the rear 3/4; a tank at the game camera.
- Pike glacis: a post-war idea on a German-flavoured light tank (fictional "Luchs II").
- Tier step: the T4 hull is shorter and narrower than the T3 scout (compact theme); its bulk comes from height, turret and gun.
- Turret camo: round 2 gives it the hull's pattern and weathering (critic taste item); the dark ring band still separates it.

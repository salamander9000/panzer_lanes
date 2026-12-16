# gx_t4_axis_heavy: Axis heavy garage pieces, tier 4 (late heavy, heavy long gun, heavy howitzer, late heavy casemate)

- Date: 2026-12-16 (round 1, round 2 fixes)
- Made by: modeller group `gx_t4_axis_heavy`, task garage-t4
- What: garage-only cosmetic models for the [modular garage](../../specs/modular_garage.md) tier 4, **all DESIGNED by the
  game** ([ADR 0017](../../decisions/0017-reference-driven-tank-models.md) designed parts, [ADR 0065](../../decisions/0065-modular-visual-progression.md),
  [ADR 0067](../../decisions/0067-garage-only-game-design-models.md)): original, stylised, period-inspired, built from our own
  builder parts; not replicas of any real vehicle or weapon (no real specifications, calibres or designations). Themes approved by
  David: heavy = Tiger II-inspired silhouette, heavy casemate = Jagdtiger-inspired silhouette. No sim, data, roster or match change;
  no existing model file changed.
- Source / licence: own work (CC BY 4.0 like the other tank models, covered by the `gx_*` row in `CREDITS.md`); no external
  reference, drawing or mesh used.
- Status: critic round 1: all five slots ready for David (S4 fixes only); round 2 applied them plus the seam-test mantlet fix.

| Id / part | Garage slot (Axis) | Replaces (stand-in) | Files |
|---|---|---|---|
| `gx_ax_heavy4` (`Hull`, `Turret`) | hull heavy T4 + turret heavy T4 "late heavy" | `tiger1` labelled stand-in | `assets/models/tanks/gx_ax_heavy4.glb` |
| `gx_ax_heavy4` (`Gun`) | gun heavy T4 "heavy long gun" | `tiger1` base gun stand-in | same glb (the base `Gun`) |
| `gx_ax_heavy4_variants.glb` `Gun_gx_how_ax4` (+ `Muzzle_gx_how_ax4`) | gun howitzer T4 "heavy howitzer" | `wespe` stand-in | `assets/models/tanks/gx_ax_heavy4_variants.glb` |
| `gx_ax_heavy4_cm` | casemate heavy T4 "late heavy casemate" | flat wedge proxy | `assets/models/tanks/gx_ax_heavy4_cm.glb` |

Specs `assets/source/tanks/specs/gx_ax_heavy4.json` + `gx_ax_heavy4_variants.json` (the howitzer and the stand-in
`data_proposal`; its `tank.configurations` only carries the howitzer's ring -> muzzle for the builder's `barrel_for`),
`gx_ax_heavy4_cm.json` + `gx_ax_heavy4_cm_variants.json` (only the `data_proposal`, no `_variants.glb`); bake configs
`assets/source/tanks/bake/gx_ax_heavy4.json` / `gx_ax_heavy4_cm.json`; textures `assets/textures/tanks/<id>/` (albedo, camo
albedo, normal, ORM, `<id>_body.tres`, `<id>_body_camo.tres`); `.glb.import` of all three glbs map `<id>_body` and
`tank_track` like `gx_ax_heavy2.glb.import`. Builder: `assets/source/tanks/build_gx_t4_axis_heavy.py` (new, garage-only; camo fix
below): a thin module over the existing `build_gx_heavy.py` (Tiger running gear, interleaved rows), everything imported unchanged.

## Look at these first

Committed model-only renders: `heavy4_views.png` (late heavy, 3/4 front), `heavy4_cm_views.png` (late heavy casemate),
`gun_rows.png` (the T4 turret with the tiger1 gun (mantlet narrowed k 0.51), the pz3 gun (k 0.78), its own heavy gun, the T4
howitzer, and the T4 heavy gun on the T4 medium turret). Round renders and critic packs:
`/data/art/work/panzer_lanes/garage_t4/gx_t4_axis_heavy/round1/` (full) and `round2/` (the fixed spots); `critic_pack.md` in each.

## The tier step T3 -> T4 (what tells them apart)

| | T2 `gx_ax_heavy2` | T3 `tiger1` | **T4 `gx_ax_heavy4`** |
|---|---|---|---|
| hull length / width over skirts / roof | 6.2 / 3.33 / 1.86 m | 6.29 / 3.70 / 1.78 m | **7.0 / 3.80 / 2.02 m** |
| front | rounded nose, 60 deg glacis | vertical driver's plate over a flat deck | **sharp nose, one long 51 deg glacis** to the roof |
| sides | vertical | vertical, wide guards | **upper side plates leaning in 25 deg**, thin skirts over the top run |
| running gear | 7 stations, 0.82 m, two rows, 0.58 m track | 8 stations, three rows, 0.72 m track | **9 stations, 0.80 m wheels overlapping in two rows, 0.80 m track** |
| turret | curved front, rotor mantlet, bin | short horseshoe, flat front, big flat mantlet | **long (3.6 m) with a narrow flat front, blunt cast mantlet (1.06 -> 0.88 m wide), big bustle overhanging the deck, spare links on the sides** |
| deck / rear | round fans, horizontal mufflers | square grilles, vertical mufflers | louvred intakes + two round fans + central hatch; **two tall exhausts standing above the deck**, corner boxes |
| own gun | long, double baffle, tip 5.40 | brake r 0.16, tip 5.28 | **heavy collar, tube r 0.145 -> 0.108, three-part brake r 0.19-0.205, tip 6.62** |

Heavy gun T4 vs T3 heavy gun (`panther` `Gun_pak43_3_l71_jagdpanther`: tube r 0.111 -> 0.069, brake r 0.113) and the Tiger gun:
thicker over the whole length, longer (trunnion -> tip 4.90 m), a heavy mantlet collar r 0.268 and a recoil sleeve with a ring band
at the root, a large three-part brake at the end.

Howitzer T4 vs T3 (`pz4g` `Gun_stuh43_150`: a plain stub r 0.17-0.185, 1.06 m, no brake), T2 (`stug3` `Gun_stuh42_105`) and T1
(`pz3` `Gun_kwk37_l24`): a cast ball mount r 0.30, a heavy recoil housing r 0.245 with a front ring, a recoil cylinder on top (a
spine from above) and a buffer below, cradle side plates, a short thick tube r 0.185 and a big two-chamber brake r 0.27;
trunnion -> tip 2.72 m.

Casemate T4 vs T3 `gx_tiger1_cm` (long and low, 0.72 m, sloped all round, roof 2.50) and the T4 medium casemate (other group, lower
and smaller): a **tall long box** 4.47 m at the base, 0.95 m high (roof 2.97 m), 15 deg front plate with a cast collar ("pig's
head") standing out, sides leaning 25 deg like the hull sides, vertical rear with a two-wing door, commander's periscope housing,
a big rear roof hatch, spare links on the rear sides, a folded travel lock on the glacis.

Paint: Dunkelgelb + the palette's late patches (turret `ger_late_turret`), the A25 bake recipe, as `tiger1` / `panther` /
`gx_tiger1_cm`; numbers `412` (turret) / `432` (casemate), crosses on the 25 deg side plates and the rear plate.

**Camo fix (evidence follow-up, recipe `/data/art/work/panzer_lanes/garage_t4/axis_camo_fix.md`).** The camo is a world-metre box
projection into the palette's 6.4 x 4.8 m camo slot, so patch size was already identical to tiger1 / panther (same band shapes in
same-scale renders, same atlas colours). Two things made the T4 read bolder: `Palette.camo_uv` *clamps* outside +-3.2 m (streaks
on 5 % of the hull, 7 % of the turret and 61-70 % of the gun area, tiger1 0 / 1 / 21 %), and the bigger unbroken T4 plates show
longer stretches of the same bands. Fix in our own files: `build_gx_t4_axis_heavy.py` folds the projection back into the slot
instead of clamping, and the spec key `camo_scale` 1.3 shrinks the patches to 1/1.3 so the fragment size reads like tiger1 at
garage and game zoom. Final gate F1 correction: the fold ran per vertex, so long faces interpolated across the fold lines (stretched
lozenges); the module now cuts every `base` face at the fold planes first (`bisect_plane`, no outline change, +352 / +408 tris),
`camo_offset_m` -0.057 puts the two unavoidable fold lines at y +2.48 (glacis top edge) and -2.37 (about 1 m from the flank ends),
`turret_camo_shift` 0.1 keeps the turret inside one slot. Palette UV per metre along / across on the large flank and deck faces:
0.099-0.102 / 0.092-0.102, ratio 0.98-1.10 (1.10 = the 25 deg flanks, as panther; tiger1 0.87-1.07); check script
`/data/art/work/panzer_lanes/garage_t4/gx_t4_axis_heavy/tools/camo_uv_ratio.py`, compare sheet `camofix2/camo_compare2.png`.

## Designed parts (ADR 0017; everything here is designed)

- Every part list in the specs is designed (`_doc` "DESIGNED" on the main pieces). Part vocabulary borrowed from our approved
  specs: low cast cupola, periscopes, round hatches, MG ball, headlight, tools, tow cables, track links (pz4g / tiger1 /
  gx_ax_heavy2 via the scratch helpers), interleaved running gear (`build_tiger1.build_wheels_tiger`), mounts sized like the T1-T3
  gx precedent.
- **Gun mounts** for the garage mix: turret mantlet sleeve face and casemate collar face at trunnion + 0.25 m (a gun's own mantlet
  sits on it, a bare tube starts inside it); trunnion turret-local y 1.37 / h 0.40 (turret), superstructure-local y 2.01 / h 0.48
  (casemate). Turret ring at hull (0, 0.35, 2.02); the bustle underside rises 0.24 m behind the ring so it clears the deck kit.
- Plausibility: rolled, welded plates with interlocked joints (nose, glacis corners), cast blunt mantlet / collar (lathes, no
  bevel), German late-war fittings; gun clear of the hull at 0 deg (the garage never elevates).
- No overlay check (no drawing: nothing here is a real vehicle).

## Checks (round 1)

| Check | Result |
|---|---|
| Builder CHECK lines (ring, gun axis, muzzle, roof, turret height vs the stand-in `data_proposal`; howitzer axis) | all `ok`, no WARN (roof 2.012 vs 2.02: the hidden body prism sits 8 mm under the upper hull roof) |
| Determinism (two builds, sha256) | byte-identical: base, variants, casemate |
| Triangles (builder, round 2; camo cut edges since F1: heavy4 14,742 = Hull 3810 / Turret 2080 / Gun 912, casemate 14,500, howitzer 1,496) | `gx_ax_heavy4` 14,390 (Hull 3494, Turret 2072, Gun 884, Tracks 2x1144, Wheels 2840 + 2812); `Gun_gx_how_ax4` 1,332; `gx_ax_heavy4_cm` 14,092 (Hull 3056, Turret 2212, Gun 884, Tracks 2x1144, Wheels 2840 + 2812). Budget 10-14.3k base (with kits to 17k): within about 1 % of the base bar after the round 2 trim (gun 14 segments, outer wheel row 18) |
| Bake (`texture_bake.py`, 2048, CUDA; round 2) | islands / density: 1812 / 125 px/m (heavy4 + howitzer), 1685 / 126 px/m (casemate); lower than the T3 pieces (137-149) because the hulls are bigger; atlases checked not black (medians albedo 114,97,60, normal 128,128,255) |
| `check_textures.gd` (committed, garage-only mode) | 0 failures: external `<id>_body.tres` on every body surface incl. `Gun_gx_how_ax4`, tracks on `tank_track.tres`, VRAM-compressed maps, 16.0 / 21.3 MB with camo |
| `check_weathering.gd` | Hull mean alpha 0.787 / 0.776, Turret 0.962, Gun ~0.96, howitzer 0.964, tracks 0.34-0.35, wheels 0.58 (factor 0.6 as tiger1) |
| Garage assembly + fit (scratch `garage_check.gd`: `GarageBuilder.build_parts` incl. GarageFit, plus the seam test's own criteria; round 2) | **84 combinations, 0 failures**: no null / missing node; turret gap <= 0.005 m everywhere, never raised (tiger1 turret on our hull dropped 0.028 m); no gun slide, nothing capped, burial <= 0.73 m (Jagdpanzer IV mount); whole-gun distance <= 0.02 m; muzzle margin >= 0.67 m. Mantlet narrowing on our turret: tiger1 gun k 0.51, pz3 gun k 0.78 (round 1: both floored at 0.50); tiger1 gun in our casemate k 0.50 |
| `tools/test.sh -gselect=test_garage_seams` (round 2, with the coder's T4 wiring of `garage_playground.json`) | 32 / 32 tests passing, 8714 asserts (round 1 turret failed `a floored mantlet is at most 12 cm too wide` for the tiger1 gun, 20.9 cm) |

Combinations: own pieces; our hull with the tiger1 / gx T1 / gx T2 / panther / pz4g / pz3 / pz2 / luchs / gx_ax_medium4 /
gx_ax_light4 turrets; our turret on those hulls; all 19 Axis T0-T4 guns (incl. ours, the gx_ax_light4 base gun and
`Gun_gx_lg_ax4`, the gx_ax_medium4 gun) on our turret and in our casemate; our heavy gun on the pz3 / pz4g / panther /
gx_ax_medium4 / gx T1 / gx T2 / tiger1 turrets; our howitzer on the gx T1 / gx T2 / tiger1 turrets; our heavy gun and howitzer in
all eight Axis casemates (stug3, Jagdpanzer IV, Jagdpanther, the three gx cm, gx_ax_medium4_cm, ours).

## Rebuild

```bash
# specs are committed JSON; their first version was written by the scratch generator
# /data/art/work/panzer_lanes/garage_t4/gx_t4_axis_heavy/tools/make_specs_t4.py
B="blender -b --factory-startup -P assets/source/tanks/build_gx_t4_axis_heavy.py --"
$B --spec assets/source/tanks/specs/gx_ax_heavy4.json --out assets/models/tanks/gx_ax_heavy4.glb
$B --spec assets/source/tanks/specs/gx_ax_heavy4.json --variants assets/source/tanks/specs/gx_ax_heavy4_variants.json \
   --out assets/models/tanks/gx_ax_heavy4_variants.glb
$B --spec assets/source/tanks/specs/gx_ax_heavy4_cm.json --out assets/models/tanks/gx_ax_heavy4_cm.glb
for id in gx_ax_heavy4 gx_ax_heavy4_cm; do
  flock /tmp/opencode/pl-gt4-bake.lock blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank $id --device CUDA
done
tools/tank_texture_imports.sh gx_ax_heavy4 gx_ax_heavy4_cm
godot --headless --path . --import
godot --headless --path . --script res://assets/source/tanks/check_textures.gd -- gx_ax_heavy4 gx_ax_heavy4_cm
```

## Known gaps

- Zimmerit not modelled (art_style "As built").
- The tiger1 gun's flat mantlet is narrowed to the floor (k 0.50) in the casemate collar (the turret takes it at k 0.51): a
  shared-gun fit, as on the T1-T3 pieces; casemates are outside the seam test's mantlet check.
- Track guide horns float outside the track wrap at sprocket and idler (shared tiger running gear; tiger1 shows it too).

## Critique log

- Round 1: built, baked, checked. Critic (`/data/art/work/panzer_lanes/garage_t4/critic_r1_gx_t4_axis_heavy.md`): all five slots
  **ready for David**, three S4 fix-now: two antennas on the casemate; a thin pale fender flap sticking out ahead of the nose; a thin
  rod behind the rear plate. Backlog: heavy gun only ~1 px thicker than the T3 gun at far zoom; tris ~3 % over; floating guide horns
  (shared); atlas density. Taste for David: plain glacis, bold diagonal camo stripes, high casemate collar.
- Round 2: (1) casemate keeps only its roof antenna (hull deck antenna dropped); (2) / (3) front and rear mudguards now short and
  4 cm thick, ending on the nose / rear-plate lines (they were the sliver and the rod); (4) heavy gun collar root x0.62 and brake
  x0.58 darker (spec `vertex_shade`, Gun axis y), gun 14 segments, outer wheel row 18 (tris 14,390 / 14,092); (5) gx_ax_light4 /
  gx_ax_medium4 guns, turret and casemate added to the garage check (84 combos, 0 failures). Coder-reported seam-test failure
  (tiger1 mantlet 20.9 cm over after flooring): the round bell mantlet became a blunt rounded-rectangle cast mantlet 1.06 -> 0.88 m
  wide (mount face unchanged at trunnion + 0.25 m), tiger1 now k 0.51, `test_garage_seams` 32 / 32 passing. Rebuilt and rebaked
  both models; renders `round2/`. Left: the backlog above (guide horns, atlas density) and the taste items.
- Camo follow-up (evidence artist: T4 camo read as much larger / a different scheme than tiger1 / panther): cause and fix above
  (fold instead of clamp + `camo_scale` 1.3, new module `build_gx_t4_axis_heavy.py`, bake configs point at it); geometry
  unchanged; rebaked both, `check_textures` 0 failures, `test_garage_seams` 32 / 32. Renders
  `/data/art/work/panzer_lanes/garage_t4/gx_t4_axis_heavy/camofix/`.
- Final gate F1 (S3, camo stretched along the hull by the per-vertex fold): faces cut at the fold planes, fold lines placed near the
  flank ends, turret inside one slot (above); rebaked both, ratio check 0.98-1.10, `check_textures` 0 failures,
  `test_garage_seams` 32 / 32. Renders `camofix2/`. Known: in pure side view the rear mirror line shows one symmetric shape about
  1 m from the tail.

## Scratch tools (not in git)

`/data/art/work/panzer_lanes/garage_t4/gx_t4_axis_heavy/tools/`: `make_specs_t4.py` + `gxlib.py` (spec generator),
`assemble.py` (Blender twin of `GarageBuilder.build_parts` incl. the wedge proxy), `lookrow.py` (Cycles rows with the baked maps at
the fitted game camera), `garage_check.gd` (headless `build_parts` + GarageFit + seam criteria over 71 combinations),
`preview.py` / `montage.py` (Workbench previews, sheets), `sheets.sh` (the round's renders).

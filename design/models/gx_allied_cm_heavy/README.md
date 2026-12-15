# gx_allied_cm_heavy: Allied heavy casemates T1-T3 (garage only)

- Date: 2026-12-15
- Made by: modeller group `gx_allied_cm_heavy`, task garage-art-complete (B382), rounds 1-2
- What: three **garage-only** casemate looks for the modular garage (Allies, heavy family, ADR 0065): the casemate follows
  the hull tier, so each one keeps its hull (Matilda II, Churchill VII, M26 Pershing) and replaces the turret by a fixed
  superstructure. No match, sim, roster or `data/tanks` use.
- Source / licence: own work (built from our own builder parts and specs; no external reference images, no external assets)
- Status: critic round 1: T2 / T3 ready for David; T1 reworked in round 2 (the last modeller round), critic pending. Not shown to David yet.

| Id | Slot (`allies.casemate.heavy[t]`) | Hull | Look |
|---|---|---|---|
| `gx_matilda2_cm` | T1 | matilda2 | long slab-sided casemate from the glacis break to the engine deck, cast front with angled cheeks and a wide gun boss (round 2) |
| `gx_churchill_cm` | T2 | churchill | tall bolted box filling the hull top, overhanging the track runs, cast gun shield on a bolted front plate |
| `gx_pershing_cm` | T3 | pershing | long, low, sloped cast superstructure (rounded shoulders), vertical-faced cast gun housing |

Renders here (model only): `t1_round1_vs_round2.png` (T1 before / after, top and side), `compare_t1.png` / `compare_t2.png` / `compare_t3.png` (wedge proxy today | new casemate |
host with its own turret, same tier gun), `row_t1_t3.png` (front 3/4, rear 3/4, top), `game_view_row.png` (game
camera, native pixels x3, default and far), `lineup_front34.png` (beside m4_75 and pz4g). Full critic pack (scratch):
`/data/art/work/panzer_lanes/garage_art_complete/gx_allied_cm_heavy/round1/critic_pack.md`.

## Designed by the game (ADR 0017 designed parts)

All three superstructures are **designed by the game**: stylised, fictional, period-inspired, not replicas of any
real vehicle. They are built only from our own part types on the real host hulls; every designed part has a `_doc`
starting "designed by the game" in its spec.

| Part | gx_matilda2_cm | gx_churchill_cm | gx_pershing_cm |
|---|---|---|---|
| Shell (`shell`, convex) | round 2: 2.30 m long at the base (y 1.70 at the glacis break .. -0.60 at the engine deck; 1.4x the host turret), side walls 10 deg standing on the pannier slopes (x +-1.16), angled cheeks parallel to the hull's front corners with cast radii, front plate 23 deg, rear 10 deg, rounded brow, roof 2.13 m (0.61 above the hull roof) | sides 4 deg, front 12 deg, rear 6 deg, small corner radii, roof 2.62 m (0.96 above the roof); underside 5 cm above the track top runs, a dark plinth between the panniers | front 56 deg rising from the roof's front edge, sides 22 deg, rear 28 deg, 0.24-0.30 m rounded cast shoulders and roof edge, roof 2.31 m (0.69 above the roof) |
| Gun mount | round 2: rounded cast gun boss 1.06 x 0.62 m, 0.13 m proud, dark aperture r 0.16 | rounded cast shield 1.0 x 0.72 m on a bolted 4 cm front plate (bolt ring + corner bolts) | cast housing standing out of the slope with a vertical 0.86 x 0.47 m face |
| Kit / details | round 2: weld seam across the front casting under the boss and at both cheek / side corners, driver's and gunner's vision blocks with hoods on the cheeks, bolted side applique plates (14 bolts each), Matilda cupola (copied from `matilda2`) moved to the right rear, loader's hatch + hinge (left rear), driver's roof hatch, 4 periscopes with guards, fume dome, 4 lifting eyes, smoke dischargers on the roof sides, aerial, rear bin + lid, tarpaulin roll + straps, pistol port | two bolted side plates per side (24 bolts each), long low side bins + lids, spare track links, pistol ports, Churchill cupola + vision blocks (copied from `churchill`), split loader's hatch, 3 periscopes, 2 vents, 4 lifting eyes, 2 aerials, front vision ports, full-width rear bin + roll | drivers' round hatches and periscopes moved onto the sloped front (the hull's roof hatches are under it), Pershing cupola + vision blocks, loader's hatch, ventilator and pintle .50 (copied from `pershing`), 2 periscopes, 4 lifting eyes, antenna, spare-track trays + links, side stowage boxes + lids, grab rails, rear stowage box + roll |
| Hull parts dropped | `ring_band`, `driver_visor`, `driver_visor_slit`, `driver_periscope` (under the front casting since round 2) | `ring_band` | `driver_hatch`, `driver_periscope`, `periscope_guard` (under the front plate), `travel_lock_base` / `_arm` (a fixed mount has no travel lock) |

Real pieces reused unchanged: the whole lower hull, running gear, tracks, hull details and hull stars of each host
spec; the host's cupola parts (moved); the host's own gun block moved to the new mount for the base glb's `Gun`
(Matilda 2-pdr, Churchill 75, Pershing 90). In the garage the player's gun replaces it.

Shared Allied casemate language (with the medium group's `gx_crusader_cm` / `gx_m4_75_cm` / `gx_comet_cm`): sloped
olive superstructure, rounded cast gun shield / housing, bolted plates, roof hatches and periscopes, stowage on the
sides and rear. Heavy = taller / longer, thicker front, more armour detail (bolted applique). Distinct from the Axis
StuG / Jagdpanzer look: no Saukopf, no flat interlocked slab glacis on T1 / T2, cast rounded fronts, cupolas.

## Casemate contract (garage)

- `Hull` = the host hull (+ `TrackL/R`, `WheelsL/R`); `Turret` = the superstructure, origin on the host's ring point
  (matilda2 (0, 0.17, 1.52), churchill (0, 0.11, 1.66), pershing (0, 0.38, 1.62); Blender axes); `Gun` = the mount,
  `Muzzle` at the base gun's tip. The superstructure sits on / in the hull roof (no gap, no visible interpenetration;
  side-angle join renders in the pack).
- Gun mount (hull frame, Blender): T1 trunnion y 1.552 z 1.82 (boss face 1.652; round 1: y 1.092 z 1.86); T2 y 1.585 z 2.12 (shield face 1.685);
  T3 y 1.52 z 2.08 (housing face 1.62). The face of every mount is 10 cm ahead of the trunnion, so a gun's own mantlet
  sits on it and a bare tube leaves through the aperture.
- Checked in the real garage code (`GarageBuilder.build_parts`, `GarageArt.build` with the entries below): 3 casemates x
  13 guns (stuart, matilda2, churchill, pershing, m4_75, comet base guns; `Gun_m3_90_m36`, `Gun_m7_3in`,
  `Gun_m1a1_76`, `Gun_m4_105`, `Gun_qf95_how`, `Gun_m2hb_twin`, `Gun_qf3in_how`): all nodes present, every muzzle
  0.63-4.0 m ahead of the superstructure front, 0 failures; `GarageArt` heavy T1-T3 x 5 gun families builds and captions.
  Renders with the largest mantlets (M36 90, M10 3-inch, Pershing 90, Comet 77): no part pokes through a roof or wall.
- Scratch check script: `/data/art/work/panzer_lanes/garage_art_complete/gx_allied_cm_heavy/tools/garage_check.gd`.

## Paint

Baked directly in the **unified garage olive**: the UK specs' scheme names (`uk:base` / `uk:dark` / `uk:worn` /
`uk:light`) are replaced by `olive_drab` / `olive_drab_dark` / `olive_drab_worn` / `olive_drab`, so the bake uses the
US tones of `bake/defaults.json` (as m4_75 / pershing). No `_albedo_olive.png` is needed and none of the three ids
goes into `allied_paint.ids`. Painted-texel median of the albedo atlases (sRGB, saturation > 0.2): m4_75 (78, 71, 40)
hue 49; pershing (76, 69, 39); gx_matilda2_cm (77, 69, 42) hue 46 (round 2); gx_churchill_cm (72, 67, 36) hue 52;
gx_pershing_cm (75, 69, 38) hue 50. Markings: white Allied stars only (hull stars of the host spec + one star per
superstructure side), no unit codes. Camo option (`_albedo_camo.png`): US black-over-OD patches as pershing (off).
Cast grain: T1 front casting + hull nose, T2 gun shield, T3 whole superstructure + cast upper hull front.

## Budgets

| Id | Triangles (baked) | per node | Texture |
|---|---|---|---|
| gx_matilda2_cm | 12,032 (round 2) | Hull 4,812, Turret 2,432, Gun 404, tracks 2 x 1,128, wheels 2 x 1,064 | 2048 atlas, 1,398 islands, 152 px/m |
| gx_churchill_cm | 13,576 | Hull 2,736, Turret 3,204, Gun 420, tracks 2 x 1,560, wheels 2 x 2,048 | 2048 atlas, 1,789 islands, 136 px/m |
| gx_pershing_cm | 14,164 | Hull 2,610, Turret 2,106, Gun 968, tracks 2 x 1,272, wheels 2 x 2,968 | 2048 atlas, 1,792 islands, 134 px/m |

VRAM 16.0 MB each (21.3 MB with the camo albedo); 7 mesh surfaces (body + track material). In the garage the
`Gun` is the chosen gun's, so the triangle totals move with it.

## Files

- Specs: `assets/source/tanks/specs/gx_matilda2_cm.json`, `gx_churchill_cm.json`, `gx_pershing_cm.json`
- Bake configs: `assets/source/tanks/bake/gx_matilda2_cm.json`, `gx_churchill_cm.json`, `gx_pershing_cm.json` (`builder` key)
- Models: `assets/models/tanks/gx_*_cm.glb` (+ `.glb.import` mapping `<id>_body` and `tank_track` like pershing)
- Textures: `assets/textures/tanks/gx_*_cm/` (`_albedo`, `_albedo_camo`, `_normal`, `_orm` + `.import`, `_body.tres`, `_body_camo.tres`)
- No `_variants.glb` (a casemate needs no gun parts of its own).

## Rebuild

```bash
# specs are committed (source of truth); they were generated by the scratch script
#   python3 /data/art/work/panzer_lanes/garage_art_complete/gx_allied_cm_heavy/tools/make_specs.py
blender -b --factory-startup -P assets/source/tanks/build_matilda2.py -- --spec assets/source/tanks/specs/gx_matilda2_cm.json --out assets/models/tanks/gx_matilda2_cm.glb
blender -b --factory-startup -P assets/source/tanks/build_churchill.py -- --spec assets/source/tanks/specs/gx_churchill_cm.json --out assets/models/tanks/gx_churchill_cm.glb
blender -b --factory-startup -P assets/source/tanks/build_pershing.py -- --spec assets/source/tanks/specs/gx_pershing_cm.json --out assets/models/tanks/gx_pershing_cm.glb
for t in gx_matilda2_cm gx_churchill_cm gx_pershing_cm; do
  flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank $t --device CUDA
done
tools/tank_texture_imports.sh gx_matilda2_cm gx_churchill_cm gx_pershing_cm
godot --headless --path . --import
```

Builds are byte-identical between runs (sha256 checked). The existing builders run unchanged; no new builder module.
`check_textures.gd` needs a `_variants.glb` and data loadouts; a scratch copy without them
(`tools/check_textures_cm.gd`) gives 0 failures.

## Checks run (rounds 1 and 2)

- Build: no WARN (UK path: `CHECK skipped`, no data file for a garage-only id; Pershing path: `data_fallback` = the
  model's own values, all CHECK lines ok).
- Determinism: two builds per id, identical sha256.
- Bake: 3 / 3 done; check_textures (scratch copy) 0 failures.
- Garage assembly (real `GarageBuilder` / `GarageArt`): 39 casemate x gun assemblies + 15 art builds, 0 failures.
- Round 2 (T1 only rebuilt / rebaked; T2 / T3 files untouched): build byte-identical twice, bake done (1,398 islands,
  152 px/m), texture check 0 failures, garage assembly 39 + 15 builds 0 failures (T1 muzzles 1.0-4.0 m ahead of the
  front), renders with the M36 90 (largest mantlet / breech) and the Stuart 37 (smallest): no poke-through, clean joins.
- Renders: per id front / rear 3/4, side, wire (`render_views.py`), close-ups and side-angle joins, game camera default
  and far (3 headings each), comparison per slot (wedge proxy / new casemate / host with its turret), T1-T3 row,
  lineup with m4_75 and pz4g, the M36 90 mm on T1 / T2.

## Known gaps / limits

- Turret-node vertex shading keeps a mild dark band at the superstructure base (as the turret ring band) so the
  superstructure separates from the hull deck from above.
- The garage puts any gun's own mantlet on the mount face; the M10 3-inch mantlet (angular) still covers most of the
  T1 boss. That is the garage's mixing, not a model fault.
- Backlog (critic round 1, proposed BUGS rows): `art | S4 | gx_churchill_cm front 12 deg / sides 4 deg read as
  vertical walls, the one heavy casemate without the shared sloped Allied language; ~25-30 deg front would tie it in
  (round1/cmp_t2.png)` and `art | S4 | gx_pershing_cm at far zoom (yaw -35) the 56 deg front and the superstructure
  blend into the glacis / deck (same tone, low relief); darker base band or a stronger roof-edge highlight
  (round1/game_t3.png)`. Both left as they are (the brief for round 2 was T1 only).
- No team plate proposal (garage only, no `models.json` entry).

## Critique log

- Round 1 (critic, `/data/art/work/panzer_lanes/garage_art_complete/gx_allied_cm_heavy/critic_round1.md`): T2 and T3
  ready for David (two S4 backlog rows above). T1 fix-now: [S3] at the game camera it read as the host's turret
  (footprint, position, height and cupola spot about the turret's); [S4] small 0.84 x 0.50 m boss on a blank front.
  Taste for David: keep T2's tall vertical box as a British "gun carrier" flavour or slope it; whether heavy T1 must
  look heavier than medium T1 (the hull tier sets its size).
- Round 2 (T1 only): the casting now runs from the glacis break (y 1.70) to the engine deck (y -0.60): 2.30 m at the
  base, 1.4x the host turret, a long rectangle reaching the front from above; walls pushed out onto the pannier slopes
  (x +-1.16, was +-1.00); mount 0.46 m further forward (trunnion y 1.552, axis z 1.82); cupola moved to the right rear,
  driver's hatch and periscopes on the front roof; roof 2.13 m (was 2.15); boss 1.06 x 0.62 m (was 0.84 x 0.50); weld
  seam across the casting under the boss and at the cheek / side corners; driver's and gunner's vision blocks on the
  cheeks; the host's driver's visor / periscope dropped (under the casting); base band of the superstructure darkened
  (vertex shade x0.62 below ring height) for separation from the deck. Pack:
  `/data/art/work/panzer_lanes/garage_art_complete/gx_allied_cm_heavy/round2/critic_pack.md`. Left: the two S4
  backlog rows, the taste questions.

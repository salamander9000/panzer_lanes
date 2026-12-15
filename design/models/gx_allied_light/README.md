# gx_allied_light: Allied light garage pieces (Stuart Patrol, autocannons T2 / T3, fast scout hull)

- Date: 2026-12-15
- Made by: modeller group `gx_allied_light` (task garage-art-complete, B382)
- What: three garage-only "designed by the game" pieces for the modular garage
  ([spec](../../specs/modular_garage.md#single-starter-and-live-component-art-2026-12-14), [ADR 0065](../../decisions/0065-modular-visual-progression.md)):
  - `gx_stuart_patrol` (`assets/models/tanks/gx_stuart_patrol.glb`): Allied light **hull T1** and **turret T1** "Stuart Patrol";
  - `gx_stuart_patrol_variants.glb`: Allied **autocannon T2** `Gun_gx_ac_al2` and **T3** `Gun_gx_ac_al3`;
  - `gx_al_scout` (`assets/models/tanks/gx_al_scout.glb`): Allied light **hull T3** "fast scout".
- Source / licence: own work (builder primitives from our specs); no external asset, no drawing or photo shipped.
- Status: round 2 (fix round) done; critic round 1: autocannons and scout ready for David, patrol fix round. Garage only: no data, sim, roster, match or existing model change.

All three are **designed by the game** in [ADR 0017](../../decisions/0017-reference-driven-tank-models.md) terms: stylised,
period-inspired, not replicas, no real weapon names or calibres. Each designed part carries `DESIGNED` in its spec `_doc`.

## Look at these first

Round renders and the critic pack: `/data/art/work/panzer_lanes/garage_art_complete/gx_allied_light/round2/` (round 1: `round1/`)
(`critic_pack.md` lists every sheet). Committed model-only renders in this folder: see [Renders](#renders).

## The pieces

### `gx_stuart_patrol` (hull T1 + turret T1)

Developed from the starter `stuart` (`specs/stuart.json`, M5A1 drawing-based): the same hull and turret shells, running gear,
ring (h 1.72, y +0.03), trunnion (y 0.80, axis 1.966) and gun, so every light / autocannon gun sits in the mantlet exactly as on
the starter. What changes the outline:

| Where | Part | Real or designed |
|---|---|---|
| Hull sides | **sandshields** (plate x +-1.13, z 1.005-1.24, rear section down over the idler) | drawn on the starter's own sheet (87840 side / top view); absent from the museum survivors, so the starter has none |
| Hull front | **curved front mudguards** over the sprockets with three ribs (replace the flat guards) | drawn on 87840 |
| Hull rear | **rear stowage box** (front face along the 49 deg upper rear plate) | drawn on 87840 |
| Rear box | **air-recognition panel**: canvas panel over the lid with the US **star in a white circle** | designed (US 1944 deck marking style) |
| Rear box | two canvas **bedrolls** strapped to the back, **jerrycans** on shelves either side | designed field kit |
| Glacis | **seven-link spare track section** across the glacis: links with guide horns, end connectors and pins, end brackets (clear of the bow MG) | designed |
| Nose ledge | **sandbag course** (five + three bags; the bow MG fires over the right) | designed |
| Upper hull sides | **stowage boxes** (widen the hull outline from above) | designed |
| Upper rear plate | second **aerial base** with a rod, beside the rear box (clear of the bustle box's sweep) | designed |
| Fender tools | shovel and pick moved onto the sandshields (the curved guards leave no shelf) | designed |
| Turret | **raised commander's cupola** with vision blocks and a **ring mount** carrying a heavy MG (replaces the side AA pintle and its shield) | designed |
| Turret | **full-width bustle stowage box** (x +-0.70, 0.76 m long: the turret is 0.37 m longer than the starter's from above; 12 cm over the raised deck, sweeps r 1.66 < the hull rear box at r 1.81) under a **light canvas tarp** lashed over the rear roof and the box, with a bedroll on top: a long two-tone turret from above | designed |
| Turret | 0.24 m deep **side bin** on the right wall (x to 0.95), **spare grousers** on stand-off rails on the left wall (x to -0.85): wider cheeks from above | bin designed; grousers drawn on 87840 |
| Turret face | **cheek appliqué plates** (4.5 cm, bolted) and a sight hood: the reworked turret face | designed |

Markings: the deck star moved into the circle on the rear-box panel; hull side stars at y -1.20 (clear of the side boxes);
turret stars on the bin face and the bustle box rear (the starter's left-wall star would sit under the grousers). The
starter's commander periscope and turret aerial base are left off (under the tarp).

### Autocannons `Gun_gx_ac_al2` (T2) and `Gun_gx_ac_al3` (T3)

Gun frame as `stuart_variants.glb` `Gun_m2hb_twin` (T1): origin on the trunnion, barrel forward, `Muzzle_<id>` child, extras
`slot: gun`, `variant`, `attach: Turret`, `turret: gx_patrol`. Fictional game weapons (no real designation or calibre).

| | T1 `Gun_m2hb_twin` (existing) | T2 `Gun_gx_ac_al2` | T3 `Gun_gx_ac_al3` |
|---|---|---|---|
| Barrels | two thin MG barrels r 0.031, cone flash hiders | **one** thick barrel, ribbed cooling jacket r 0.068 (ribs 0.082), light flash hider r 0.072-0.082 | **two** ribbed jacketed barrels (r 0.055 / ribs 0.068) 0.36 m apart, **double-baffle brakes** r 0.07, a barrel brace |
| Mount | cast shield 0.62 wide, side chests | **rotor shield block** (x -0.45 .. +0.29, 0.21 m deep, offset left to cover the crusader's gun opening) + **horizontal drum** + recoil housing and spring, **box magazine on top**, sight box | wide cast twin mount +-0.34, **ammunition boxes on both flanks** with feed chutes, sight box |
| Muzzle from the ring (stuart ring) | 1.97 | 2.53 | 2.63 |
| Width | +-0.42 | -0.45 .. +0.29 | +-0.545 |

Fit: T2's shield block reaches 15 cm ahead of the trunnion (the crusader's face is 12 cm ahead of its trunnion, its gun opening
x -0.43 .. +0.25); on the stuart / patrol it sits on the front plate like the M44 shield. T3's mount body (+-0.34) sits inside
the cheek appliqué; its ammunition boxes are mantlet "wings" for [GarageFit](../../../game/garage/garage_fit.gd), which slides
T3 back ~0.11 m onto the stuart / patrol cheeks and narrows the boxes (k 0.68) on the starter turret; it looks seated in game. Checked on the `stuart`, `gx_stuart_patrol`, `m24` and
`crusader` turrets and on the open `Turret_m10` (see [Checks](#checks)).

### `gx_al_scout` (hull T3, "fast scout")

A stylised fictional fast light hull inspired by period US fast designs, built with `build_m24.py` (unchanged) from
`specs/gx_al_scout.json`. Replaces the labelled `m24` stand-in.

- Hull 5.56 m (m24 5.08), 3.00 m wide over the sponsons, roof / deck 1.62 m; **63 deg glacis** from y 1.62 to 2.42, 45 deg
  lower nose, 33 deg rear plate; **sponson sides leaning in 26.6 deg** (x 1.50 at 1.22 to 1.30 at the roof), chamfered front
  corners in plan.
- Running gear from the m24 builder: **five large dual road wheels** (0.70 m, m24 0.648) on torsion arms at 0.82 m pitch,
  shock absorbers on 1, 2, 4, 5, **four** dual return rollers, front 13-tooth sprocket, rear compensating idler, 0.40 m chevron
  track.
- Deck layout: transmission access plate on the glacis with spare track links up both sides, two driver hatches with
  periscopes and a ventilator, a **raised splash ring** round a wide 2.0 m turret race (the open `Turret_m10` sits on it), long
  engine deck with **twin louvred grilles** either side of the access doors (deck star on the doors), a **raised open rear stowage rack** (0.42 m high, two light canvas tarp rolls and two crates: a light block at the rear from above)
  with a canvas tarp roll and a crate, **twin mufflers across the lower rear**, sponson stowage boxes, tools on the left
  sponson, tow cable on the right, headlights with guards on the front fenders.
- Own `Turret` / `Gun` = the m24's turret and 75 mm (an m24 copy is fine per the brief), lifted 0.10 m onto the 1.62 ring at
  the m24's ring position (y +0.20).

## Parts reused

`build_stuart.py` (patrol, both glbs) and `build_m24.py` (scout), both unchanged; no new builder module was needed. The
patrol spec is the stuart spec with parts dropped / added; the scout spec takes the m24 running gear (profiles scaled x1.08,
moved 6 cm outward), turret and gun, and has a new hull. Generators (scratch, the JSON is the source of truth):
`/data/art/work/panzer_lanes/garage_art_complete/gx_allied_light/tools/make_patrol.py`, `make_scout.py`.

## Paint

Baked directly in the US olive (no `_albedo_olive.png` needed, like `stuart` / `m24`): `bake/gx_stuart_patrol.json` = the
stuart look, `bake/gx_al_scout.json` = the m24 look (cast grain on the m24 turret front and gun shield). Spare palette cells
toned in the bake: canvas `british_green` -> (112, 108, 74) as m7_priest's tarp; the white circle of the deck star
`soviet_green` -> (214, 211, 200) (a white ring would be deleted with the star's decal faces); sandbags `wood` -> (146, 126, 90).

## Budgets

Builder output (the bake drops the marking decal faces: the baked glbs are ~50-110 triangles lower).

| Node | gx_stuart_patrol | gx_al_scout |
|---|---|---|
| Hull | 4,786 (stuart 2,408: sandshields, mudguards, rear box, kit) | 4,466 |
| Turret | 1,900 (stuart 802) | 1,400 (m24 copy) |
| Gun | 512 (stuart 37 mm) | 626 (m24 75 mm) |
| TrackL / R | 960 each | 1,248 each |
| WheelsL / R | 2,064 each | 2,710 each |
| **Total** | **13,246** | **14,408** (m4_75 14,332) |
| Variants glb | `Gun_gx_ac_al2` 1,092, `Gun_gx_ac_al3` 1,664 (+ base copies) | base copies only |

Garage assemblies (GarageBuilder, baked): ~10,300-15,100 triangles (largest: scout hull + `Turret_m10` + T3 autocannon).
Textures: one 2048 atlas per id (albedo, normal, ORM + camo albedo): 16.0 MB VRAM, 21.3 MB with the camo; texel density
149 px/m (patrol family) / 159 px/m (scout). Draw calls as every baked tank (one body material + tracks).

## Checks

All run on the final (baked) glbs in the worktree, 2026-12-15 (round 2 reruns; same results unless noted):

- Builder CHECK lines: ring_y / ring_z / gun_axis_z / muzzle_y / hull_roof_z / turret_height all `ok` against `data_fallback`
  (no data file; the build prints the expected `WARN data file ... missing`). Variants: `GUN gx_ac_al2 barrel_length_m 2.530 ...
  tip 2.560`, `GUN gx_ac_al3 2.630 ... tip 2.660`.
- Determinism: two builds of `gx_stuart_patrol.glb`, `gx_stuart_patrol_variants.glb`, `gx_al_scout.glb` byte-identical (sha256).
- `check_textures.gd -- gx_stuart_patrol` and `-- gx_al_scout`: 0 failures each (assembled check skipped: no data file).
- `check_weathering.gd`: hull mean alpha 0.76 / 0.77, turret 0.94 / 0.93, gun 0.95, tracks 0.33-0.35, wheels 0.53-0.58.
- Garage assembly with the current `GarageBuilder` + `GarageFit` (round 2; scratch `tools/garage_check.gd`, `GarageBuilder.build_parts`, 19 combos: own builds; patrol hull with the
  stuart turret; patrol turret on stuart / m24 / scout hulls; twin MG on the patrol turret; T2 / T3 on patrol / stuart / m24 /
  crusader turrets and on `Turret_m10`; scout with own, `m24`, `Turret_m10`, stuart turrets): **0 failures**, GarageFit: no drops,
  no caps or fallbacks; T3 slid 0.11-0.12 m on patrol / stuart (k 0.68 on stuart), T3 on `Turret_m10` slid 0.26 m; every node
  (`Hull`, `Turret`, `Gun`, `Muzzle`, tracks, wheels) present, mounts as expected (e.g. T3 on m24: muzzle 2.81 m ahead of
  the hull centre at h 1.854; scout + `Turret_m10`: ring (0, 1.62, y +0.20)).
- Patrol drawing overlay (stuart sheet 87840, scratch, review-only): side p50 0.9 / p90 15.2 cm, top 3.3 / 7.4, front 1.8 /
  9.5, rear 1.2 / 9.5; the p95 / max (23.8 = the tool's clip) are the designed parts the sheet does not have (cupola ring
  mount and MG, bedrolls, sandbags, spare track, side and bustle boxes, jerrycans) and the drawn M20 AA mount / antenna the
  model leaves off. The drawn fits (sandshields, curved front mudguards, rear box) sit on the drawing lines.
  The scout has no drawing (designed); the autocannons have none (designed).

## Rebuild

```bash
python3 /data/art/work/panzer_lanes/garage_art_complete/gx_allied_light/tools/make_patrol.py    # optional: regenerate the specs
python3 /data/art/work/panzer_lanes/garage_art_complete/gx_allied_light/tools/make_scout.py
blender -b --factory-startup -P assets/source/tanks/build_stuart.py -- --spec assets/source/tanks/specs/gx_stuart_patrol.json \
    --out assets/models/tanks/gx_stuart_patrol.glb
blender -b --factory-startup -P assets/source/tanks/build_stuart.py -- --spec assets/source/tanks/specs/gx_stuart_patrol.json \
    --variants assets/source/tanks/specs/gx_stuart_patrol_variants.json --out assets/models/tanks/gx_stuart_patrol_variants.glb
blender -b --factory-startup -P assets/source/tanks/build_m24.py -- --spec assets/source/tanks/specs/gx_al_scout.json \
    --out assets/models/tanks/gx_al_scout.glb
flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank gx_stuart_patrol
flock /tmp/opencode/pl-bake.lock blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank gx_al_scout
tools/tank_texture_imports.sh gx_stuart_patrol gx_al_scout && godot --headless --path . --import
```

A fresh-checkout re-bake rebuilds the input itself (`builder` key in both bake configs). Two builds of each glb are
byte-identical (sha256, checked).

## Renders

Model-only renders here (Blender, approval light, 512 px preview albedo of the baked glb): `patrol_front34.png`,
`patrol_rear34.png`, `scout_front34.png`, `scout_open_turret.png` (scout + `Turret_m10`), `autocannon_t2.png`,
`autocannon_t3.png`, `hull_row.png` (stuart -> patrol -> m24 -> scout, same stuart turret). Round sheets (in-game crops,
before / after, rows, poses): `/data/art/work/panzer_lanes/garage_art_complete/gx_allied_light/round2/sheets/` (round 1: `round1/sheets/`).

## Critique log

- **Round 1** (modeller, 2026-12-15): built, baked, checked. Self-checks before handing over: the deck recognition panel moved
  from the engine deck onto the rear box (the turret bustle box hid it from above); T2 thickened (jacket r 0.058 -> 0.068,
  +0.12 m) after the first game-camera look (it read too close to the twin MGs); a canvas bedroll on the bustle box and a
  lighter canvas tone (the turret read too close to the starter from above); the front mudguard curve extended to the
  drawing (overlay: it was 15 cm short); hull side stars moved to y -1.20 (half hidden by the new side boxes); the scout's
  final-drive bars dropped (read as loose teeth under the nose), wheel segments 14 -> 12 (budget).
  Critic pack: `/data/art/work/panzer_lanes/garage_art_complete/gx_allied_light/round1/critic_pack.md`.

- **Critic round 1** (`/data/art/work/panzer_lanes/garage_art_complete/gx_allied_light/critic_round1.md`): autocannons and
  scout ready for David; patrol fix round. Fix-now: [S3] patrol turret not told from the starter at far zoom / default 150;
  [S4] glacis spare track reads as a louvre; [S4] T2 on the crusader leaves the crusader's gun opening showing.
- **Round 2** (modeller, 2026-12-15): turret: full-width bustle box 0.76 m long (+0.37 m turret length from above) under a light
  canvas tarp (cell `dunkelgelb` toned (152, 144, 106)) with a bedroll, side bin 0.24 deep, grousers on stand-off rails (cheeks
  +8-14 cm per side); the hull aerial moved beside the rear box (clear of the new box's sweep); cupola periscope and turret
  aerial base off (under the tarp). Glacis track: guide horns, end connectors and pins, end brackets (the louvre-like grouser
  bars gone). T2: the rotor plate became a 0.21 m deep shield block, x -0.45 .. +0.29, so it covers the crusader's offset
  opening (checked in game, GarageFit on); drum, magazine and sight moved onto it. Optional scout item done: raised rear rack
  with a bigger light canvas load. Sandbag bevel segments 2 -> 1 (budget). Critic pack:
  `/data/art/work/panzer_lanes/garage_art_complete/gx_allied_light/round2/critic_pack.md`.
- Taste for David (critic): the bright circle-star panel pulls the eye like a team marker; ribbed jackets on both cannon tiers;
  the "fast" scout reads bigger and boxier rather than sleeker.

## Known gaps / leftovers

- Autocannon T1 vs T2 at far zoom: two thin lines vs one thicker line; on the patrol turret the ring-mount MG adds a thin line.
- Gun traversed to the rear at -10 deg dips into the raised deck / rear box (the starter's known gap; the garage shows guns at
  0 deg). The T3 autocannon's ammunition boxes meet the cast `m24` turret front within a few cm (inside the mantlet area).
- The scout's own turret is the m24's (brief: fine); a turret of its own is a later step.
- No in-garage playground shots: the `data/view/garage_playground.json` entries are the orchestrator's; the in-game shots use the
  same `GarageBuilder` in a scratch scene with the game light.
- Proposed `design/BUGS.md` rows (critic backlog): art S4 gx_stuart_patrol gun to the rear at -10 deg dips into the deck / rear
  box; art S4 gx_stuart_patrol 13.2k and gx_al_scout 14.4k tris (assemblies to ~15k) over the ~12k bar (garage only); art S4
  Gun_gx_ac_al3 boxes within a few cm of the m24 cast front (recheck if the m24 turret changes); art S4 gx_al_scout vs m24 at
  far 150 mainly size / texture (the raised rack helps, round 2).

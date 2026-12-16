# gx_t4_allied_medium: Allied medium T4 garage pieces (late medium hull, turret, gun; medium casemate)

- Date: 2026-12-16 (round 1, round 2 polish)
- Made by: modeller group `gx_t4_allied_medium`, task garage-t4
- What: two garage-only models for the [modular garage](../../specs/modular_garage.md) tier 4, **all designed by the game**
  ([ADR 0017](../../decisions/0017-reference-driven-tank-models.md) designed parts, [ADR 0065](../../decisions/0065-modular-visual-progression.md),
  [ADR 0067](../../decisions/0067-garage-only-game-design-models.md)): stylised, period-inspired (early post-war feel), built from our
  own builder parts; not replicas of any real vehicle or weapon, no real designation or calibre. No sim, data, roster or match change;
  no existing model, texture, spec or builder file changed.
- Source / licence: own work (CC BY 4.0 like the other tank models); no external reference, drawing, photo or mesh used.
- Status: critic round 1: all four slots ready for David (no fix-now); round 2 applied the four polish items (Critique log).

| Id | Garage slot (Allies, T4) | Replaces | Files |
|---|---|---|---|
| `gx_al_medium4` | **hull medium T4** + **turret medium T4** + **gun medium T4** (its `Gun`) | `comet` stand-ins ("stand-in: later tier, art not built") | `assets/models/tanks/gx_al_medium4.glb` |
| `gx_al_medium4_cm` | **casemate medium T4** | the wedge proxy | `assets/models/tanks/gx_al_medium4_cm.glb` |

Every id: spec `assets/source/tanks/specs/<id>.json` (no variants spec, no `_variants.glb`: the T4 medium gun is the base `Gun`),
bake config `assets/source/tanks/bake/<id>.json`, textures `assets/textures/tanks/<id>/` (albedo, camo albedo, normal, ORM,
`<id>_body.tres`, `<id>_body_camo.tres`), `.glb.import` mapping `<id>_body` and `tank_track` like `gx_comet_cm.glb.import`.
Builder: `assets/source/tanks/build_gx_t4_allied_medium.py` (new, garage-only, ~65 lines): the British build path
(`build_matilda2.py` + `uk_common.py`, unchanged) plus `running_gear.bogie_parts` (bogie units built into `WheelsL/R`, given for the
right side and mirrored), `running_gear.cull_hidden` (round 2: deletes running-gear faces wholly hidden behind the skirts and guards)
and the casemate key `gun_x` (as `build_gx_uk_casemate.py`). Spec generator (scratch; the JSON is the source
of truth): `/data/art/work/panzer_lanes/garage_t4/gx_t4_allied_medium/tools/make_specs.py`.

## Look at these first

Round renders and the critic pack: `/data/art/work/panzer_lanes/garage_t4/gx_t4_allied_medium/round1/` (`critic_pack.md` lists every
sheet). Committed model-only renders in this folder: see [Renders](#renders).

## The pieces (Centurion-inspired, not a replica)

### Hull medium T4 (`gx_al_medium4` `Hull`, tracks, wheels)

| | T3 `comet` hull | T4 `gx_al_medium4` hull |
|---|---|---|
| length / width / deck | 6.28 m / 3.16 m over the guards / 1.61 m | **7.24 m** / **3.49 m over the skirts** / 1.72 m |
| front | vertical driver's plate over a flat glacis shelf | **one sharply angled upper glacis (~60 deg from vertical)** over a 45 deg lower nose, cast nose bar |
| running gear | Christie: five big single wheels (0.80 m), return rollers, no skirts | **three bogie units a side, two pairs of dual wheels each (0.72 m)**, wheels 0.78 m apart in a unit and 1.22 m between units, so they read in pairs; small return rollers; front idler, rear sprocket, 0.58 m track |
| sides | open guards with bins over the tracks | **full-length side skirts** (four bolted panels a side, z 0.67..1.33, bottom rib, hanger): the lower half of every wheel pair, idler and sprocket stay visible |
| deck / rear | Type A cowls, lids, travel lock | driver's hatch with three periscopes (front right), ammunition hatch, ring band, two louvred grilles beside a centre access plate, rear louvre bank, two transverse silencers with guards, telephone box, tow pintle |
| kit | bins | low chamfered front bins, long rear bins, pioneer tools (left), a strapped canvas roll and jerrycans (right), headlamps with guards, splash strip, tow cable on the glacis |

The ring is at y +0.40, h 1.72 on a flat deck (a 1.04 m dark ring band): every T0-T4 turret sits on it (checks below).

### Turret medium T4 (`gx_al_medium4` `Turret`)

A large turret with a **broad cast nose bulging at the gun height** and chamfered cheeks, welded sides leaning in above and below
the bulge, roof 0.78 m above the ring; **wide stowage bins along both sides and across the rear** (a U of bins from above: 2.96 m
wide over the bins, 3.29 m long; the T3 comet turret is a 2.28 m box with a rear bin), smoke dischargers on the bin fronts, a
commander's cupola with eight periscopes and an MG (right rear), loader's hatch, sight hood, vent, two aerial bases, roof rails, lifting
eyes, jerrycans and a tarp roll on the rear bin. Gun mount: trunnion y 1.38, axis h 2.14; the cast front is 0.16 m ahead of the
trunnion at the gun height, so mantlets of every size sit in or on it.

### Gun medium T4 (`gx_al_medium4` `Gun`, also seated on light / heavy turrets and casemates)

Fictional long gun: **trunnion -> muzzle 4.42 m** (T3 medium gun `Gun_m1a1_76` 3.40, T3 heavy gun `Gun_m3_90_m36` 4.12), tube
r 0.078 -> 0.067, a **fume-extractor bulge at mid-barrel** (r 0.152, 0.6 m, dark end bands), recoil sleeve, **only a plain dark
muzzle collar** (no brake; the T3 heavy gun has a large brake, the T3 medium gun a bare thin tube), worn-olive tube so it reads over the
hull. Mantlet: a **tall, narrow cast slab** 0.88 x 0.58 m with well-rounded front edges, a conical collar round the tube, coax and
sight ports, four bolts; it stands 0.22 m proud of the turret face (the T3 guns: the wide curved M4-style mantlet and the big rounded
heavy mantlet).

### Casemate medium T4 (`gx_al_medium4_cm`)

`Hull` = the T4 hull (same generator) minus what lies under the superstructure (ring band, driver's hatch and periscopes, roof hatch
plate, front bins, guard tools, jerrycans, cable coil). `Turret` = a **big boxy welded superstructure over the full width of the
guards** (side plates on the guards at x +-1.60 leaning in 10 deg, a **steep 30 deg front plate** breaking sharply above the 60 deg
glacis, chamfered front corners, near-vertical rear, roof 2.48 m = 0.76 above the deck, y 2.58..-1.00), origin on the hull's ring
point (0, 0.40, 1.72). `Gun` = the mount: **a stepped round cast gun boss offset 0.32 m right**, standing straight out of the front
plate (r 0.36 / 0.32, flat face 0.08 m ahead of the trunnion y 2.24, axis 2.14). Kit: driver's raised vision hood (front left), three
spare track links right of the boss, smoke dischargers at the front roof corners, a raised commander's cupola with MG (left rear),
loader's hatch, sight hood, periscope, vent, aerials, **bolted roof edges**, stowage boxes on both side plates with **a rack of six
spare track links above each** (round 2), a spare road wheel on the left plate, **a tool rail (crowbar, shovel) on the right plate**
(round 2), grab rails, an open rear rack over the engine deck (tarp roll, jerrycans, ammunition box), rear door.

How it differs: from T3 `gx_comet_cm` (long, low, well-sloped 55 / 30 deg plates on the bins, a centred crowned rounded-rectangle
housing, rear bin) by the tall box with the steep front over the full guard width, the offset round boss and the skirts / bogie
running gear; from its turreted host by the fixed box and the offset mount; from the T4 heavy casemate (`gx_al_heavy4_cm`, T29-style,
another group) by its hull (skirts, bogie pairs) and the offset round boss.

## Designed parts (ADR 0017: everything here is designed)

Each designed part carries `DESIGNED` in its spec `_doc`. Borrowed vocabulary: our approved specs' welded / cast part types, cupola,
periscopes, hatches, lifting eyes, bolts and track-link kit (comet, gx_comet_cm), the British build path and its wheel / sprocket /
track helpers (matilda2, comet), the plain Allied white star. No overlay check: nothing here has a drawing.

## Contract and data

- Base glb contract: `Hull` > `Turret` > `Gun` > `Muzzle`; `TrackL/R`, `WheelsL/R`. Casemate: `Turret` = the fixed superstructure,
  `Gun` = the mount (offset `gun_x` 0.32).
- The specs' `data` key points at the spec itself; its `shape` block is the model's own shape for the builder's CHECK lines (garage-only,
  never a sim value).
- Proposed `data/view/garage_playground.json` entries (orchestrator): Allies `hull.medium[4]`, `turret.medium[4]`, `gun.medium[4]` =
  `{"model": "gx_al_medium4", "art_id": "gx_al_medium4", "name": ...}`; `casemate.medium[4]` = `{"art_id": "gx_al_medium4_cm", "name": ...,
  "hull": {"model": "gx_al_medium4_cm", "art_id": "gx_al_medium4_cm"}, "turret": {"model": "gx_al_medium4_cm", "art_id": "gx_al_medium4_cm"}}`.
  No `allied_paint.ids` entry: both are baked directly in US olive drab.

## Checks (round 1; round 2 reran all of them on the rebuilt, re-baked glbs)

| Check | Result |
|---|---|
| Builder CHECK lines (ring, gun axis, barrel, hull length / width / roof, turret height vs the spec's own `shape`) | all `ok`, no WARN |
| Determinism (two builds, sha256) | byte-identical, both ids; `palette.png` / `track.png` unchanged |
| Triangles (builder; the bake drops the star decal faces) | round 2: `gx_al_medium4` **13,406** (Hull 3,874, Turret 1,948, Gun 744, Tracks 2 x 996, Wheels 2 x 2,424); `gx_al_medium4_cm` **13,716** (2,854 / 3,278 / 744 / 2 x 996 / 2 x 2,424); within the 14.3k guide (round 1: 15,142 / 14,908) |
| Bake (`texture_bake.py`, 2048) | round 2: islands / density 2,028 / 112 px/m and 2,251 / 111 px/m (the T3 gx models 137-167: the hull is 15 % longer on the same atlas). `gx_al_medium4` re-baked on the CPU: its CUDA bake hit "out of GPU memory" (shared GPU), still printed DONE and wrote all-black maps |
| Atlas median RGB (whole atlas) | round 2: 70, 64, 36 and 68, 62, 36 (round 1: 70, 63, 36 and 69, 63, 36) vs `m4_75` 77, 71, 40; `gx_comet_cm` (approved) also 70, 63, 36: same olive swatches, more rubber / grille / mud in the atlas |
| `check_textures` (scratch copy without the `_variants.glb` / data-file parts, as the T1-T3 gx groups) | 0 failures each (external `<id>_body.tres`, baked shader, UVs, tangents, tracks on `tank_track.tres`) |
| `check_weathering` | Hull mean alpha 0.78 / 0.76, Turret 0.95 / 0.94, Gun 0.95, tracks 0.28-0.29 (round 2: the clean top run is gone), wheels 0.68-0.69 |
| Garage assembly (`GarageBuilder.build_parts` + `GarageFit`, scratch `tools/garage_check.gd`, seam-test measures: turret gap, gun seat gap, whole-gun distance, muzzle margin, capped, burial) | **57 combinations, 0 failures**, no null / missing nodes: own build; the T4 hull with the crusader, m4_75, comet, stuart, pershing, m24, matilda2 turrets; the T4 turret on the comet, m4_75, crusader, pershing, stuart hulls; 14 guns on the T4 turret (stuart, matilda2, crusader, m24, m4_75, comet, `Gun_m1a1_76`, own, `Gun_m7_3in`, pershing, `Gun_m3_90_m36`, `gx_al_light4`, `gx_al_heavy4`); the T4 gun on stuart, gx_stuart_patrol, m24, `Turret_m10`, crusader, m4_75, comet, matilda2, churchill, pershing and on gx_crusader_cm / gx_comet_cm / gx_pershing_cm / gx_churchill_cm; the T4 casemate with 18 guns incl. the howitzers (`Gun_qf3in_how`, `Gun_qf95_how`, `Gun_m4_105`, m7_priest). Every turret drop 0.000; gun slides 0-0.056 m; mantlet k 1.00 everywhere (no narrowing); muzzle margins 1.08-5.67 m; only `Gun_m3_90_m36` on the T4 turret is recorded `gun_buried` (1.03 m, its rear reaches far behind its pivot, as on other big turrets) |

## Budgets

Texture: one 2048 atlas per id (albedo, camo albedo, normal, ORM): 16.0 MB VRAM, 21.3 MB with the camo, one body material + tracks.

## Renders

In this folder: `closeup_front34_gx_al_medium4.png`, `closeup_front34_gx_al_medium4_cm.png` (render_views, baked) and
`game_view_default_T3_T4.png` (game camera default zoom, 2x nearest: top row comet / T4 hull + comet turret / gx_al_medium4, bottom
row gx_comet_cm / gx_al_medium4_cm / wedge proxy / gx_al_medium4).

## Known gaps / limits

- The skirts cover the upper half of the paired wheels (brief); the bogie brackets / springs are mostly hidden behind the wheels.
- At far zoom the T4 turret on another hull reads mainly by size and the U of bins (critic: geometry limit, accepted).
- Running-gear faces hidden behind the skirts are deleted (`cull_hidden`): the track's top run between the skirt ends is gone; from a
  very low front angle one looks under the guards at the dark skirt inner faces and hull side (round 2 low front / side renders).
- The T4 gun is very long on the light T0 / T1 turrets (a T4 gun on a starter mount; the fit passes).
- No elevation / traverse in the garage: clearance at depression not checked (the gun axis is 0.42 m over the deck, the glacis top 0.24 m below it).

## Critique log

- Round 1: built, baked, checked (above). Critic pack: `/data/art/work/panzer_lanes/garage_t4/gx_t4_allied_medium/round1/critic_pack.md`.
  Critic (`/data/art/work/panzer_lanes/garage_t4/critic_r1_gx_t4_allied_medium.md`): all four slots **ready for David**, no fix-now; S4
  backlog: triangles over the guide; T4 medium vs T3 heavy gun at heading 150 (1-2 px bulge vs dark brake); casemate upper side plate
  sparse; the cable coil on the right guard reads as a loose rubber ring; T4 turret at far zoom reads by size (accept). Taste for David:
  mossy streaking on the skirts / casemate sides a bit stronger than on the m4_75; whether the T4 medium gun should be as long as the
  T3 heavy gun.
- Round 2 (polish, the orchestrator's four items): (1) `cull_hidden` deletes the running-gear faces hidden behind the skirts and guards
  (upper wheel rims, return rollers, the track's top run between the skirt ends): 15,142 -> 13,406 and 14,908 -> 13,716 triangles;
  (2) fume-extractor bulge r 0.128 -> 0.152 and a dark steel muzzle collar r 0.086; (3) casemate: a rack of six spare track links
  (dark bodies, grouser, guide horn, end posts and bar) above each side box, a tool rail with crowbar and shovel on the right plate;
  (4) the cable coil on the right guard replaced by a strapped canvas roll. Rebuilt (byte-identical twice), re-baked, all checks rerun
  (table above). Compact renders: `/data/art/work/panzer_lanes/garage_t4/gx_t4_allied_medium/round2/`. Left: the taste items above,
  the far-zoom turret read (accepted).

## Scratch tools (not in git)

`/data/art/work/panzer_lanes/garage_t4/gx_t4_allied_medium/tools/`: `make_specs.py` + `gxlib.py` (spec generator), `garage_check.gd`
(headless `build_parts` + seam measures), `check_textures_novariants.gd`, `assemble_render.py` (garage-like Cycles assemblies with the
baked atlases), `make_cfgs.py` / `cfg_*.json`, `compose_r1.py` (sheets), `round_renders.sh`.

## Rebuild

```bash
python3 /data/art/work/panzer_lanes/garage_t4/gx_t4_allied_medium/tools/make_specs.py   # optional: regenerate both specs
for id in gx_al_medium4 gx_al_medium4_cm; do
  blender -b --factory-startup -P assets/source/tanks/build_gx_t4_allied_medium.py -- --spec assets/source/tanks/specs/$id.json \
      --out assets/models/tanks/$id.glb
  flock /tmp/opencode/pl-gt4-bake.lock blender -b --factory-startup -P assets/source/tanks/texture_bake.py -- --tank $id --device CUDA --rebuild-input
  tools/tank_texture_imports.sh $id
done
godot --headless --path . --import
```

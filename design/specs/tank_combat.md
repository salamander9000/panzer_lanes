# Tank combat

- Status: ready (Phase 1)
- Decisions: [ADR 0005](../decisions/0005-tank-controls-mouse-turret.md), [0006](../decisions/0006-armour-faces-damage-curve.md), [0003](../decisions/0003-numbers-in-data-history-then-fun.md)
- Every number below is a **first guess** for data (`"source": "estimated"`), not code.

## Goal

Driving, aiming and shooting are fun with boxes; angling visibly matters; flanking a heavy works; a bounce feels
like a bounce. Easy to learn: no weak-spot memorising, no random instant kills.

## Scale (arcade)

Real ranges and shell speeds are too big and fast for this camera. Game scale: tanks at real size (~5-7 m long),
typical fight 40-70 m, max gun range ~100-110 m, no longer than the sight range (~100 m,
[ADR 0016](../decisions/0016-fair-view-vision-range.md)), shell speed 150-300 m/s (visible tracer, slight lead needed
at range). Penetration tables are keyed by **game** distance (see data mapping below).

## Movement (sim/tank/movement.gd)

Per tank data (`data/tanks/*.json`, `mobility`): `max_fwd_mps`, `max_rev_mps`, `accel_mps2`, `brake_mps2`,
`turn_dps` (standing), `turn_dps_moving`, `mass_class` (light/medium/heavy for collisions).

- Throttle sets a target speed; speed approaches it by accel/brake per tick. No throttle = coast down by `brake`.
- Steer turns the hull: standing uses `turn_dps`, moving uses `turn_dps_moving`; reversing with steer turns the way
  a car reverses (configurable in data: `reverse_steer_inverted`, default true; Phase 1 tests both).
- Position integrates along the hull heading. Collisions push out and cut speed.
- Starting guesses (game values): light 14 m/s fwd, 90 dps; medium 11 m/s, 60 dps; heavy 8 m/s, 40 dps; reverse
  ~40 % of forward.

## Turret and gun (sim/tank/turret.gd, gun.gd)

- Turret yaw turns toward `aim_point` at `traverse_dps` (data); hull rotation carries the turret with it.
- Casemate tanks: `gun_arc_deg` (e.g. +-12 deg) relative to the hull; outside it the gun stops at the limit.
- Gun data (`data/guns/*.json`): `reload_s`, `shell_speed_mps`, `damage`, `pen_mm` table by game distance, `ammo`
  types (`ap` default; `apcr`: more pen near, falls off faster; `he`: low pen, splash), `dispersion_deg` (small,
  deterministic from the match rng; grows while moving and for a short time after turning the turret fast).
- Fire when loaded and `fire` is set: spawn a shell at the muzzle (turret pivot + barrel length along turret yaw),
  heading = turret yaw + dispersion; its hit height comes from the hull-target rule ("Shells" below, [ADR 0015](../decisions/0015-hull-is-the-main-target.md)). A negative hit height counts as hull (the ground is not modelled).

## Shells (sim/combat/shells.gd)

- A shell moves `shell_speed * dt` per tick; each tick sweep the segment against obstacles and tank shapes, nearest
  hit wins. Max range from data; then it disappears (HE bursts).
- Height rule: shells fly flat in 2D; their hit height (below) only decides the part. `low` obstacles block hull shots but not turret shots; `high` block
  all. A low obstacle only shields hulls within `shells.low_cover_m` behind it ([ADR 0014](../decisions/0014-low-cover-and-shell-resolution.md)).
- **Hull or turret** ([ADR 0015](../decisions/0015-hull-is-the-main-target.md), replaces the old "flight line
  crosses the turret" rule):
  - Each shell carries a hit height: the intended target's hull centre of mass, or its turret centre when the target
    is hull-down from the shooter, plus vertical spread from the dispersion cone.
  - At or below hull height it hits the hull. Above it, it hits the turret if the line crosses the turret box up to
    the turret top; otherwise it flies over the tank.
  - Decided along the flight line, never per tick segment.
  - The hull is the main target, so angling the hull is what matters, and a tank close behind a low wall can only be
    hit in the turret.
- Own shells never hit the firing tank.

## Ballistics and HEAT

Phase 2, [ADR 0020](../decisions/0020-ballistic-shells-heat.md).

Replaces the flat shell with a per-shell hit height. The aim-height and hull-down rules above stay as the **aimed
point**.

- **Arc**:
  - Gravity from `rules/sim.json` (`ballistics.gravity_mps2`).
  - The gun's elevation is the low-arc solution through the aimed point at the aimed height, limited by
    `max_elevation_deg` / `min_elevation_deg` per gun.
  - Dispersion: a yaw error (horizontal) and an elevation error (vertical: `vertical_dispersion_mult`, x ADR 0018 when
    the target is hull-down).
  - Per tick the shell's 3D segment (x, z, height) is tested in fixed order.
- **Obstacles and ground**:
  - Obstacles get `height_m` in map data. Defaults: `low` 1.0 m, `high` 6 m, wrecks the tank's height.
  - The shell hits an obstacle when its height inside the footprint is below the obstacle's height.
  - Ground at height 0 ends the shell (HE bursts later).
- **Tanks**:
  - **Entry**: the hull box spans 0 to the hull height, the turret box from there to the turret top. The first box
    the 3D segment enters decides the part.
  - **Faces**: front, side or rear by the entered side, as now. **Roof** when it enters through the top. Roof
    armour is `roof_mm`; the impact angle is measured from the roof normal (vertical), so a shallow flat shot
    ricochets off a roof and a steep one doesn't.
  - Casemates are all hull, as before.
- **HEAT** (`ammo.heat`): flat `pen_mm` (no distance key needed), damage per gun data. It ricochets above
  `heat_ricochet_deg` (data; may equal the AP value). Overmatch as for AP.
- **Prediction helper** (pure, in sim): `Ballistics.predict(gun, muzzle, aim_point, aim_height) -> path + landing
  point + time of flight`. The reticle (landing marker, arc preview for guns flagged `arcing`) and the bots use it.
- **Fast guns**: with shell speeds of 200-300 m/s over 40-110 m the drop is small. Their feel must not change
  versus ADR 0015; a test compares hit parts against the old rule for flat guns.

## Face and angle (sim/combat/armour.gd)

Armour values: one set per tank for hull and turret alike ([ADR 0023](../decisions/0023-one-armour-set-per-tank.md),
migration in Phase 2 item 2.2); the hit boxes still decide the face (a turret hit uses the turret's facing).


- Face = the OBB side the segment enters: `front`, `side` (left/right same values), `rear`. Turret has its own faces
  relative to turret yaw. `roof` only for call-ins and HE splash from above (Phase 3).
- Horizontal impact angle `h` = angle between the reversed shell direction and the face normal (0 = square on).
- Plate slope `s` from data per face (`slope_deg`, from vertical).
- **Effective armour** `eff = mm / (cos(h) * cos(s))`, capped at `eff_cap_mult * mm` (e.g. 4x) to avoid infinities.
- **Impact angle for ricochet**: `theta = acos(cos(h) * cos(s))`.

## Damage

`r = pen_at_distance / eff` (with ammo modifiers).

| Result | Rule (data `rules/armour.json`) | Damage |
|---|---|---|
| ricochet | `theta > ricochet_deg` (70) and `pen < overmatch_ratio * mm` (3x) | `ricochet_damage_mult` (0) |
| pen | `r >= 1` | `damage * 1.0` |
| partial | `partial_r_min <= r < 1` (0.6) | `damage * lerp(partial_min_mult, 1, (r - 0.6) / 0.4)` (0.25..1) |
| chip | `r < partial_r_min` | `damage * chip_mult` (0.05) |

- **Face multiplier** ([ADR 0006](../decisions/0006-armour-faces-damage-curve.md) amendment): the damage of every result is
  scaled by `face_damage_mult[face]` (front 0.8, side 1.15, rear 1.15, roof 1.15).
- HE: pen small; on non-pen still deals `he_splash_damage` with a low armour factor (good vs light tanks and waves).
- One HP pool per tank; 0 HP = destroyed (wreck stays as a `high` obstacle for a while, data).
- No crits, ammo racks or module damage in Phase 1. A short **track hit** (slow for 2 s) is a candidate for Phase 3.

## Feedback (game/)

- Hit marker on the target at the impact point: pen (orange flash + "PEN"), partial (yellow), chip (grey),
  ricochet (white spark + visible bounced tracer + distinct "ting").
- Damage numbers optional (setting), small.
- **Armour outline**: around the player's hull and turret, each face coloured by how it fares against the strongest
  visible enemy gun at its current distance (green = bounce/chip, yellow = partial, red = pen). This is the in-game
  angling tutor.
- Screen shake on own shots and hits taken, scaled by gun size.

## Data mapping from history

hotf has sourced tables (`/data/hotf/data/weapons/guns.json` `pen_mm` by real metres vs 30 deg plates;
`/data/hotf/data/units/*/` `armor_mm` with `slope_deg`). Copy the historical values into `historical` fields, then
set game values: game penetration at game distance d = historical penetration at `d * range_scale` (data,
e.g. 10), converted to a vertical-plate value as hotf does. Both kept in the JSON (see [data/README](../../data/README.md)).

## Phase 1 content

Two tanks, both sides: **Pz IV H** (7.5 cm KwK 40 L/48) and **M4 Sherman (75)** (75 mm M3), plus greybox arena
(~250 x 250 m) with high obstacles (houses), low walls and open ground. Optional third for testing armour extremes:
Tiger I.

## Tests

- Movement: accel to max speed in expected ticks; turning standing vs moving; reverse; collision push-out.
- Turret: traverse limit per tick; casemate arc clamp.
- Shells: travel, max range, obstacle block (low vs high), hull vs turret selection, no self hit.
- Faces: square-on front/side/rear give `h = 0` and the right face; 45 deg gives `eff = mm * 1.414` for a vertical plate.
- Damage curve: each boundary (`r = 1`, `r = 0.6`, ricochet angle, overmatch) on both sides.
- Determinism (see [architecture](architecture.md#tests-that-must-exist-from-phase-1)).

## As built

### Data (1.4, tank-data)

Files: `data/tanks/germany/pz4h.json`, `data/tanks/germany/tiger1.json`, `data/tanks/allies/m4_75.json` (M4A1 mid
production, 56 deg glacis), `data/guns/kwk40_l48.json`, `data/guns/kwk36_l56.json`, `data/guns/m3_75.json`.
Researched by the historian, sources in each file's `refs`, guesses listed in `estimated`.

- Armour: game = historical mm and slope per face. Choice of plate per face (driver plate vs nose, mantlet vs
  front plate) is in each tank's `note`.
- Shapes: real size; turret boxes, pivot offsets and barrel lengths are estimated.
- Mobility and traverse: arcade values (all estimated), real figures in `historical`.
- Pen tables: `range_scale` 10 (game 0/50/100/150/200 m = real 0-100/500/1000/1500/2000 m), converted from
  30 deg plates to line of sight with `game = round(pen_30 / cos 30)` (the game's effective armour is pure line of
  sight, so a gun that defeats t mm at 30 deg defeats t / cos 30). Only `ammo.ap` in Phase 1.
- Shell speeds follow the real muzzle velocity order: M3 200 < KwK 36 240 < KwK 40 250 m/s.

| Tank | hp | hull front / side / rear eff (square-on) | turret front / side / rear eff | fwd / rev m/s | hull turn dps | turret dps |
|---|---|---|---|---|---|---|
| pz4h | 600 | 81 / 30 / 20 | 51 / 33 / 31 | 10.5 / 4.2 | 55 | 40 |
| m4_75 | 600 | 91 / 38 / 39 | 88 / 51 / 51 | 11.5 / 4.6 | 60 | 50 |
| tiger1 | 1000 | 101 / 80 / 81 | 101 / 80 / 80 | 8.0 / 3.2 | 38 | 22 |

| Gun | pen at 0 / 100 / 200 m (game) | damage | reload s | shell m/s |
|---|---|---|---|---|
| kwk40_l48 | 122 / 98 / 74 | 100 | 3.8 | 250 |
| m3_75 | 92 / 76 / 62 (was 82 / 68 / 55, +12 %, ADR 0016 rebalance) | 100 | 3.5 | 200 |
| kwk36_l56 | 139 / 115 / 97 | 160 | 6.0 | 240 |

Hull, square-on, damage share per hit at 0 / 100 / 200 m (spec defaults: partial 0.6..1 -> 0.25..1):

| Shooter -> target | front | side |
|---|---|---|
| Pz IV -> M4 | 1 / 1 / 0.64 | 1 / 1 / 1 |
| M4 -> Pz IV | 1 / 0.70 / 0.40 | 1 / 1 / 1 |
| M4 -> Tiger | 0.64 / 0.38 / chip | 1 / 0.72 / 0.42 (lower side 60 mm behind the wheels: pen to 100 m, not modelled) |
| Pz IV -> Tiger | 1 / 0.94 / 0.49 | 1 / 1 / 0.87 |
| Tiger -> M4, Pz IV | 1 / 1 / 1 | 1 / 1 / 1 |

Head-on medium duel at 100 m, every shot hitting: Pz IV kills an M4 in 6 hits (~19 s), M4 kills a Pz IV in 9
(~28 s): inside the 15-40 s target; the Pz IV has the better gun, the M4 the better mobility and turret. At 200 m the
M4 needs ~15 hits (~49 s). The Tiger kills either medium in 4 hits (~18 s); an M4 must flank it (front at 100 m
~27 hits).

Architect decisions (2026-11-28):

- The M4 must flank the Tiger: intended.
- The M4's weak result at 200 m is accepted (max range).
- The Pz IV vs M4 head-on asymmetry (6 vs 9 hits) and the M4-flanking-Tiger outcome are left to the first bot
  batches ([roadmap 1.7](../ROADMAP.md)); no change now.

### Sim (roadmap 1.1-1.3)

API, events and tick order: [architecture as built](architecture.md#sim-core-roadmap-11-13). Tests: `tests/sim/`.

- **Movement**: throttle -> target speed (`max_fwd` / `max_rev`), approached by `accel` when gaining speed in the same
  direction, by `brake` when slowing or reversing; no throttle coasts down by `brake`. Below
  `rules/sim.json movement.standing_speed_mps` the hull turns at `turn_dps`, else `turn_dps_moving`. Reversing with
  `reverse_steer_inverted` (per tank, default `reverse_steer_inverted_default`, currently `false`) flips the steer sign.
- **Collision**: hull OBB vs obstacles (low and high), wrecks, other hulls and map bounds; SAT push-out, 4 passes.
  Obstacles/bounds: the tank takes all of the push, speed x `speed_keep_mult`; tank vs tank: `mass_push_share`
  normalised per pair, both speeds x `tank_speed_keep_mult`. Speed loss applies every tick a contact persists (sliding
  along a wall loses speed; untuned). After 4 passes a tank may still overlap slightly.
- **Turret**: hull rotation carries the turret, then it traverses at most `traverse_dps * dt` the shortest way.
  Turret box centred on the pivot, oriented by `turret_yaw`. Casemates: gun clamped to `+-gun_arc_deg`, pivot = hull
  centre, **no turret box**: all hits are hull hits and `armour.turret` is unused in Phase 1.
- **Gun**: two rng draws per shot (tank-id order), always in this order: deviation = `randf_range(-1, 1) * (base + bloom)`,
  then the vertical error angle `randf_range(-1, 1) * (base + bloom) * shells.vertical_dispersion_mult` (drawn also with
  zero dispersion), times `shells.hull_down_vertical_mult` (3.0, estimated, tuned by batch 2026-11-30; first guess 2.0) when the intended target is hull-down
  ([ADR 0018](../decisions/0018-hull-down-smaller-target.md): the draw and its order are the same, only the factor
  changes once the aim is known, so a seed gives the same random numbers). Bloom target =
  `moving_add * |speed| / max_fwd + turret_turn_add * (own traverse this tick / max traverse per tick)`; bloom decays
  linearly at `(moving_add + turret_turn_add) / recovery_s` per second. **AP only**: `apcr` / `he` data exists but has
  no behaviour.
- **Hull target** ([ADR 0015](../decisions/0015-hull-is-the-main-target.md), `sim/combat/shell_aim.gd`): at fire time
  the *intended target* is the living enemy (other team) whose hull centre is nearest the commanded aim point and at
  most `shells.aim_snap_m` from it (ties: lower id). *Aimed height* = `shells.aim_hull_frac` x its hull height, or its
  turret centre (`ring + height / 2`) when it is hull-down: the line from the muzzle to its hull centre enters the hull
  box and a low obstacle on it was left at most `shells.low_cover_m` before the entry (the ADR 0014 test; casemates are
  never hull-down). No tank within the snap radius: `shells.default_aim_height_m`. The shell's `hit_height` = aimed
  height + d x tan(v), d = muzzle to the intended target's hull centre (muzzle to the aim point without a target), v the
  vertical error above. No commanded aim yet: the aim point is the pivot. The height is stored on the shell
  (`hit_height`, plus `aim_target`, `aim_height`, `aim_hull_down` for events and tests) and is in the state hash.
- **Hull-down is a smaller target** ([ADR 0018](../decisions/0018-hull-down-smaller-target.md), `ShellAim.vertical_mult`):
  the wider vertical error sends more shells below the turret (a hull hit, stopped by the low wall: `shell_expired`
  `low_cover`) or above its top (they fly over). The borders did not change: a hit height of exactly the hull height is a
  hull hit (walled), just above is a turret hit, exactly the turret top still a turret hit, just above flies over
  (`tests/sim/test_hull_down_spread.gd`). The flag is on the events: `shot_fired.hull_down` (since ADR 0015),
  `shell_hit.hull_down` and `shell_expired.hull_down`, carried from fire time on the shell (`ShellState.aim_hull_down`).
- **One expected-hit model** (`ShellAim.hit_chance(target_def, distance_m, disp_rad, is_hull_down, rules) -> float`, with
  `ShellAim.turret_share` and `vertical_mult`): the share (0..1) of shots from `distance_m` with dispersion cone `disp_rad`
  that land on a part that can hit at all, for a vertical error uniform in `+- disp_rad x vertical_mult`. Not hull-down:
  every hit height up to the top of the tank (the hull band plus the turret band; casemates: the hull height). Hull-down:
  only the turret band (the hull band is walled), i.e. `turret_share` with the wider spread. Casemates are never
  hull-down. Horizontal spread and whether the line crosses the turret box are ignored. `Armour.expected_vs_tank`
  returns it as `hit_chance` (1 without `sim_rules`; pass `TankState.muzzle()` as the shooter position so the distance is the
  shell's: the muzzle is pivot + barrel along the turret yaw, one formula for `Gun.update`, the bots and the HUD); the duel bot multiplies the expected damage with it
  (`DuelBot._evaluate`), the view can use the same helper.
- **Shells**: swept per tick; a shell fired this tick sweeps from the muzzle this tick (the barrel between hull and
  muzzle is not swept, so a muzzle can poke through a wall at point blank). Nearest hit wins; obstacles win exact
  ties with tanks. Which part a tank is hit in comes from the hit height (`Shells.part_at`, ADR 0015): at or below the
  hull height the hull (casemates: everything up to the hull / superstructure height); above it, up to the turret top
  (`ring_height_m + turret height_m`), the turret when the flight line crosses the turret box; otherwise the shell passes
  *over* the tank (stored in `ShellState.over_ids`, the tank is not tested again) and flies on to whatever is behind. The turret box
  is looked for on the line from the segment start for one segment plus one hull diagonal (or two bound radii when
  the turret sticks out further, `shape.turret.box_offset_m`; clamped to the gun's max range) as soon as a segment touches the hull box (or the turret box itself), so the result never depends on the tick
  phase; hit order uses the hull entry, the hit distance the entry point of the part hit. A shell expires at exactly
  `max_range_m`, when leaving the bounds, on a high obstacle or wreck, and on every tank hit (ricochets too; the view
  draws the bounce from the event). Shells ignore their owner's tank and the owner's wreck.
- **Low cover** ([ADR 0014](../decisions/0014-low-cover-and-shell-resolution.md)): a hull hit (hit height at or below
  the hull height) is blocked if the shell
  left a low obstacle at most `shells.low_cover_m` (12 m, inclusive) of flight before the hull entry; event
  `shell_expired` reason `low_cover` at the wall exit point (the hull entry if that lies inside the wall).
- **Same tick**: all shells resolve against the start-of-phase state, apply in id order; every hit counts (HP clamps
  at 0, hits on a tank already at 0 are still reported), kill credit = owner of the lowest shell id that took HP to 0;
  wrecks appear after the shell phase (`high`, `wreck_<tank>` ids, reserved in map data), expire after
  `wreck_lifetime_s`.
- **Faces**: entered side by the slab method (largest entry t); exact corner ties (within 1e-4 m) go to the face whose
  normal is most opposite to the shell (smaller h), then front > side > rear; a segment starting inside the box uses
  the same rule. Geometry for hits in 64-bit floats. `h` 0..90 deg; `eff = mm / (cos h cos s)` capped at
  `eff_cap_mult * mm`; `theta = acos(cos h cos s)`.
- **Damage**: ricochet when `theta > ricochet_deg` (strict) and `pen < overmatch_ratio * mm` (nominal mm); else
  `r = pen / eff` per the table. HP is an int; damage = `roundi(gun damage * ammo damage_mult * result mult)`
  (chip of 100 = 5).
- **Map `data/maps/duel_arena.json`** (greybox, estimated): 250 x 250 m, point-symmetric about the origin (ADR 0016:
  every obstacle has a twin at `(-x, -z)`; 10 high houses / barns, 5 low hedges and 6 low walls incl. mirrors, open
  middle). `headon`: 120 m apart (beyond sight: the bots search each other out), mirror starts; `flank`: ~89 m, team 1
  side-on to team 0's path (deliberately not symmetric); the line between the headon starts is clear (tests
  `test_duel_arena.gd`, `test_match.gd`). David judges the layout when he plays.
- Sanity run (both tanks standing, aiming, firing): headon Pz IV dies at tick 542 (11 pens), flank M4 at tick 693.

### Fair view (ADR 0016, sim half)

- **Sight rule** (`sim/world/vision.gd`, `Vision`): a living tank sees a target tank when the hull centres are at most the
  viewer's `vision_m` apart (`<=`: exactly at the range is seen; tank data `vision_m`, else `rules/sim.json
  vision.default_m` = 100) and a line from the viewer's turret pivot to the target's pivot, hull centre or any hull corner
  crosses no `high` obstacle and no wreck (the target's own wreck and the viewer's do not count; `low` obstacles never
  block). Dead viewers see nothing. `team_visible_enemies` is the sorted union over a team, `team_sees_point` the same
  rule for a point (a shell). Tests: `tests/sim/test_vision.gd`. Bots and the view use only this.
- **Sight is symmetric**: the line test is the same whoever looks (pivot-pivot, centre-centre, the lower id's pivot to the
  higher id's corners and the higher id's pivot to the lower id's corners, always drawn from the lower id's end), so with
  equal `vision_m` A sees B exactly when B sees A (fuzz test on `duel_arena` with a wreck). Different `vision_m` (scouts
  later) are asymmetric **by design**: only the range part differs.
- **Ranges**: `max_range_m` 200 -> 110 for `kwk40_l48`, `kwk36_l56`, `m3_75` (`estimated`; pen tables unchanged except the
  M3's +12 % above, the 200 m row is unused). A shell therefore never outlives the sight range by more than 10 m.
- **Turret box offset (B018)**: optional `shape.turret.box_offset_m` (default 0): the turret box centre sits that far ahead
  (+) / behind (-) the pivot along the turret axis (`TankState.turret_obb`, used by the shell hit test, the armour queries
  and `TankDef.bound_radius_m`). No tank sets it yet (pz4h / pz4g belong to another task). Tests in `test_hull_target.gd`.

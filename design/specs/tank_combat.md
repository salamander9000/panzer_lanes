# Tank combat

- Status: ready (Phase 1)
- Decisions: [ADR 0005](../decisions/0005-tank-controls-mouse-turret.md), [0006](../decisions/0006-armour-faces-damage-curve.md), [0003](../decisions/0003-numbers-in-data-history-then-fun.md)
- Every number below is a **first guess** for data (`"source": "estimated"`), not code.

## Goal

Driving, aiming and shooting are fun with boxes; angling visibly matters; flanking a heavy works; a bounce feels
like a bounce. Easy to learn: no weak-spot memorising, no random instant kills.

## Scale (arcade)

Real ranges and shell speeds are too big and fast for this camera. Game scale: tanks at real size (~5-7 m long),
typical fight 20-45 m, max gun range 35-50 m by class, no longer than the sight range (50 m,
[ADR 0016](../decisions/0016-fair-view-vision-range.md), [ADR 0045](../decisions/0045-short-range-is-the-game-scale-flat-penetration.md): the short scale is the
game's scale), shell speed 150-300 m/s (visible tracer, slight lead needed at range). Penetration is flat (no distance table in play; "Game scale, gun range classes and flat penetration" below).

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
- Gun data (`data/guns/*.json`): `reload_s`, `shell_speed_mps`, `damage`, `pen_mm` (one flat number per ammo since ADR 0045; the old by-distance table is `pen_mm_table_ref`), `ammo`
  types (`ap` default; `apcr`: more pen near, falls off faster; `he`: low pen, splash), `dispersion_deg` (small,
  deterministic from the match rng; grows while moving and for a short time after turning the turret fast).
- Fire when loaded and `fire` is set: spawn a shell at the muzzle (turret pivot + barrel length along turret yaw),
  heading = turret yaw + dispersion; its elevation goes through the aimed point of the hull-target rule ([ADR 0015](../decisions/0015-hull-is-the-main-target.md), [ADR 0020](../decisions/0020-ballistic-shells-heat.md): "Ballistics and HEAT" below, built: [As built 2.2](#ballistics-heat-one-armour-set-and-the-face-multiplier-22-ballistics)).

## Shells (sim/combat/shells.gd)

*Hull-down and low cover were removed by [ADR 0032](../decisions/0032-readable-damage-curve-no-hull-down.md): see [ADR 0032 as built](#adr-0032-damage-curve-he-floor-no-hull-down-2026-11-30).*

*Phase 1 design; the flat-shell and hit-height rules of this section were replaced by "Ballistics and HEAT" below
([ADR 0020](../decisions/0020-ballistic-shells-heat.md)), see [As built 2.2](#ballistics-heat-one-armour-set-and-the-face-multiplier-22-ballistics).*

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
  - Obstacles get `height_m` in map data. Defaults: `low` 1.0 m, `high` 6 m, (no wreck height: tank wrecks stop no shell, ADR 0043).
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
built in 2.2); the hit boxes still decide the face (a turret hit uses the turret's facing).


- Face = the box side the segment enters: `front`, `side` (left/right same values), `rear`. The turret box has its own
  faces relative to turret yaw. `roof` when the shell comes down through the top of a box (arcs, [ADR 0020](../decisions/0020-ballistic-shells-heat.md)),
  also call-ins and HE splash from above (Phase 3).
- Horizontal impact angle `h` = angle between the reversed shell direction and the face normal (0 = square on).
- Plate slope `s` from data per face (`slope_deg`, from vertical).
- **Effective armour** `eff = mm / (cos(h) * cos(s))`, capped at `eff_cap_mult * mm` (e.g. 4x) to avoid infinities.
- **Impact angle for ricochet**: `theta = acos(cos(h) * cos(s))`.

## Damage

**Current rule: [ADR 0032](../decisions/0032-readable-damage-curve-no-hull-down.md)** (piecewise-linear curve, chip 10 %, HE floor 30 %, no hull-down;
low walls block movement only). The table below is the original Phase 1 rule.

`r = pen / eff` (with ammo modifiers; `pen` is flat since ADR 0045, it was `pen_at_distance`).

| Result | Rule (data `rules/armour.json`) | Damage |
|---|---|---|
| ricochet | `theta > ricochet_deg` (70; HEAT: `heat_ricochet_deg`) and `pen < overmatch_ratio * mm` (3x) | `ricochet_damage_mult` (0) |
| pen | `r >= 1` | `damage * 1.0` |
| partial | `0.7 <= r < 1` (last point of `damage_curve`) | `damage * curve(r)`, piecewise linear through `damage_curve` `[[1.0, 1.0], [0.9, 0.9], [0.8, 0.7], [0.7, 0.4]]` |
| chip | `r < 0.7` | `damage * chip_mult` (0.10) |

- **Face multiplier** ([ADR 0006](../decisions/0006-armour-faces-damage-curve.md) amendment): the damage of every result is
  scaled by `face_damage_mult[face]` (front 1.0, side 1.2, rear 1.5, roof 1.15; [ADR 0052](../decisions/0052-face-damage-reduction-item-depots-super-wave-paint.md), David 2026-12-03; before: 0.8 / 1.15 / 1.15 / 1.15) **by impact angle**: `side` / `rear` give
  their bonus only when the horizontal impact angle is below `face_bonus_max_angle_deg` (45); a glancing hit counts like
  `front`; the roof keeps its bonus always. Values: see [Sandbox feedback](#sandbox-feedback-2026-11-30-face-bonus-by-angle-drop-off-he-sloped-hull-front).
- **HE** (the 105 mm howitzers, [ADR 0032](../decisions/0032-readable-damage-curve-no-hull-down.md)): never ricochets, never chips;
  `r >= 1` is a pen, else a partial of `damage * max(curve(r), he_min_mult)` (0.30), then the face multiplier.
- One HP pool per tank; 0 HP = destroyed (the wreck stays for a while, data: it blocks **movement only**, not sight and not shells; David 2026-12-01, [ADR 0043](../decisions/0043-small-fights-first-fight-fits-the-screen.md) amends [ADR 0032](../decisions/0032-readable-damage-curve-no-hull-down.md)).
- No crits, ammo racks or module damage in Phase 1. A short **track hit** (slow for 2 s) is a candidate for Phase 3.

## Feedback (game/)

- Hit marker on the target at the impact point: pen (orange flash + "PEN"), partial (yellow), chip (grey),
  ricochet (white spark + visible bounced tracer + distinct "ting").
- Damage numbers optional (setting), small.
- **Armour outline**: around the player's hull (one ring: one armour set per tank, ADR 0023), each face coloured by how it fares
  against the strongest visible enemy gun at its current distance (green = bounce/chip, yellow = partial, red = pen). This is
  the in-game angling tutor.
- **Aim line and spread circle**: the predicted shell path from the muzzle (red and an X when a wall / house stops
  it short, a ring where it lands) and the gun's current dispersion at the aim point; only what the team sees counts. See
  [As built 2.2 part 2](#reticle-aim-line-spread-circle-and-bot-arc-aiming-22-ballistics-part-2).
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
- Damage curve: each boundary (`r = 1`, `r = 0.5` since 2026-11-30 (was 0.6), ricochet angle, overmatch) on both sides.
- Determinism (see [architecture](architecture.md#tests-that-must-exist-from-phase-1)).

## As built

### Data (1.4, tank-data)

Files: `data/tanks/germany/pz4h.json`, `data/tanks/germany/tiger1.json`, `data/tanks/allies/m4_75.json` (M4A1 mid
production, 56 deg glacis), `data/guns/kwk40_l48.json`, `data/guns/kwk36_l56.json`, `data/guns/m3_75.json`.
Researched by the historian, sources in each file's `refs`, guesses listed in `estimated`.

- Armour: game = historical mm and slope per face. Choice of plate per face (driver plate vs nose, mantlet vs
  front plate) is in each tank's `note`. *(Replaced in 2.2 by one blended set per tank, ADR 0023; the tables below show the
  Phase 1 hull / turret values, the real ones are now under `historical.armour`.)*
- Shapes: real size; turret boxes, pivot offsets and barrel lengths are estimated.
- Mobility and traverse: arcade values (all estimated), real figures in `historical`.
- Pen tables (**historical**, Phase 1; since ADR 0045 the sim reads one flat `pen_mm`, the table is `pen_mm_table_ref`): `range_scale` 10 (game 0/50/100/150/200 m = real 0-100/500/1000/1500/2000 m), converted from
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

Hull, square-on, damage share per hit at 0 / 100 / 200 m (the original Phase 1 curve, partial 0.6..1 -> 0.25..1 linear; **predates the 2026-11-30 curve** (partial 0.5..1 -> 0.1..1 with exponent 2, chip 0.03) and the face multipliers, so the numbers below and the hit counts after them are historical; see [Sandbox feedback](#sandbox-feedback-2026-11-30-face-bonus-by-angle-drop-off-he-sloped-hull-front)):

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

*Hull-down and low cover were removed by [ADR 0032](../decisions/0032-readable-damage-curve-no-hull-down.md): see [ADR 0032 as built](#adr-0032-damage-curve-he-floor-no-hull-down-2026-11-30).*

*Since 2.2 ([ADR 0020](../decisions/0020-ballistic-shells-heat.md), [0023](../decisions/0023-one-armour-set-per-tank.md)) the **Gun** (draws
meaning), **Hull target** (hit height), **Shells**, **Low cover**, **Faces** (roof) and `armour.turret` bullets below changed:
read [Ballistics, HEAT, one armour set and the face multiplier (2.2)](#ballistics-heat-one-armour-set-and-the-face-multiplier-22-ballistics)
first. The aimed height, the intended target and hull-down detection are unchanged.*

API, events and tick order: [architecture as built](architecture.md#sim-core-roadmap-11-13). Tests: `tests/sim/`.

- **Movement**: throttle -> target speed (`max_fwd` / `max_rev`), approached by `accel` when gaining speed in the same
  direction, by `brake` when slowing or reversing; no throttle coasts down by `brake`. Below
  `rules/sim.json movement.standing_speed_mps` the hull turns at `turn_dps`, else `turn_dps_moving`. Reversing with
  `reverse_steer_inverted` (per tank, default `reverse_steer_inverted_default`, currently `false`) flips the steer sign.
- **Collision**: hull OBB vs obstacles (low and high), wrecks (they block movement only, ADR 0043), other hulls and map bounds; SAT push-out, 4 passes.
  Obstacles/bounds: the tank takes all of the push, speed x `speed_keep_mult`; tank vs tank: `mass_push_share`
  normalised per pair, both speeds x `tank_speed_keep_mult`. Speed loss applies every tick a contact persists (sliding
  along a wall loses speed; untuned). After 4 passes a tank may still overlap slightly. **Wave vehicles never move a tank** (ADR 0043): they
  are no part of the tank's solve; the unit is pushed out of the hull instead ([progression](progression.md)).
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
  `max_range_m`, when leaving the bounds, on a high obstacle, and on every tank hit (ricochets too; the view
  draws the bounce from the event). Shells ignore their owner's tank; **no wreck stops a shell** (ADR 0043).
- **Low cover** ([ADR 0014](../decisions/0014-low-cover-and-shell-resolution.md)): a hull hit (hit height at or below
  the hull height) is blocked if the shell
  left a low obstacle at most `shells.low_cover_m` (12 m, inclusive) of flight before the hull entry; event
  `shell_expired` reason `low_cover` at the wall exit point (the hull entry if that lies inside the wall).
- **Same tick**: all shells resolve against the start-of-phase state, apply in id order; every hit counts (HP clamps
  at 0, hits on a tank already at 0 are still reported), kill credit = owner of the lowest shell id that took HP to 0;
  wrecks appear after the shell phase (they block movement only; `wreck_<tank>` ids, reserved in map data), expire after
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
  crosses no `high` obstacle (`low` obstacles never block). **Wrecks never block sight** and cast no fog shadow (as built
  David 2026-12-01: "when a tank is destroyed, it should not obscure vision"); they block movement only (ADR 0043: since
  2026-12-01 shells fly through them too: no cover, and no red X at a wreck). The view's
  burning-wreck smoke is a short faint wisp that stops after `effects.json wreck_smoke.smoke_s` (structures: smoke and fire). Dead viewers see nothing. `team_visible_enemies` is the sorted union over a team, `team_sees_point` the same
  rule for a point (a shell). Tests: `tests/sim/test_vision.gd`. Bots and the view use only this.
- **Sight is symmetric**: the line test is the same whoever looks (pivot-pivot, centre-centre, the lower id's pivot to the
  higher id's corners and the higher id's pivot to the lower id's corners, always drawn from the lower id's end), so with
  equal `vision_m` A sees B exactly when B sees A (fuzz test on `duel_arena`). Different `vision_m` (scouts
  later) are asymmetric **by design**: only the range part differs.
- **Ranges** (*historical*, ADR 0016; the ranges are 35-50 m by class since ADR 0045): `max_range_m` 200 -> 110 for `kwk40_l48`, `kwk36_l56`, `m3_75` (`estimated`; pen tables unchanged except the
  M3's +12 % above, the 200 m row is unused). A shell therefore never outlives the sight range by more than 10 m.
- **Turret box offset (B018)**: optional `shape.turret.box_offset_m` (default 0): the turret box centre sits that far ahead
  (+) / behind (-) the pivot along the turret axis (`TankState.turret_obb`, used by the shell hit test, the armour queries
  and `TankDef.bound_radius_m`). No tank sets it yet (pz4h / pz4g belong to another task). Tests in `test_hull_target.gd`.

### Ballistics, HEAT, one armour set and the face multiplier (2.2, ballistics)

*Hull-down and low cover were removed by [ADR 0032](../decisions/0032-readable-damage-curve-no-hull-down.md): see [ADR 0032 as built](#adr-0032-damage-curve-he-floor-no-hull-down-2026-11-30).*

Code: `sim/combat/ballistics.gd` (`Ballistics`), `shells.gd`, `armour.gd`, `shell_state.gd`, `sim/tank/gun.gd`, `tank_def.gd`.
Tests: `tests/sim/test_ballistics.gd`, `test_shells.gd`, `test_hull_target.gd`, `test_hull_down_spread.gd`,
`test_armour.gd`, `test_flat_parity.gd`, `test_loadouts.gd`. Numbers (all estimated): `rules/sim.json ballistics`, gun
`gravity_mult`, [data/README](../../data/README.md).

- **Flight.** A shell leaves the muzzle (x, z, `muzzle.height_m`) along `turret_yaw + yaw error` with horizontal speed
  `v cos(el)` and vertical speed `v sin(el)`, gravity `g = rules gravity_mps2 x gun gravity_mult`. Position at tick `n` is the
  closed form `origin + dir * hspeed * t`, `height = h0 + vz t - g t^2 / 2` with `t = n / 30` (no drift); a tick tests the
  straight 3D segment between two such points. `max_range_m` caps the **horizontal** distance flown (the last tick is cut
  there, `shell_expired` reason `range`).
- **Elevation** (`Ballistics.launch`, `solve_elevation`): the **low arc** through the aimed point: horizontal distance `d`
  = muzzle to the intended target's hull centre (to the aim point with no target), height = the ADR 0015 aimed height
  (hull centre of mass, turret centre when hull-down, `default_aim_height_m` with no tank). `tan el = (v^2 - sqrt(v^4 - g
  (g d^2 + 2 dh v^2))) / (g d)`. Limited to the gun's `min` / `max_elevation_deg`. A point no trajectory reaches (too far / too
  high) gets the **farthest throw** towards its height (45 degrees at equal height; `tan el = v / sqrt(v^2 + 2 g dh)`), limited
  by the gun: `reachable` false (a shell falls short, the shot is still fired), `clamped` says whether a limit applied.
  `shot_fired` carries `elevation_deg`, `reachable`, `clamped`.
- **Dispersion.** Two draws per shot, same order as before: the yaw error `draw1 x cone`, then the **elevation error**
  `draw2 x cone x vertical_dispersion_mult` (x `hull_down_vertical_mult` for a hull-down target, ADR 0018), added to the solved
  elevation. At the target distance that is `d x tan(error)` off the aimed height, as the old vertical spread was (flat guns:
  within 0.6 % over 200 fuzzed shots, `test_flat_parity`); nothing was rescaled. `shot_fired.hit_height` / `ShellState.hit_height`
  = the height of the path at the aimed distance.
- **Elevation error and the per-tick chord**: the elevation error of a shot is added **after** the gun's elevation limit clamp, so dispersion may take the
  barrel slightly past `min` / `max_elevation_deg` (intended: the limits bound the aim, not the spread). Impact points lie on the straight per-tick
  chords of the flight (a tick tests the segment between two closed-form positions; `Ballistics.predict` takes the same chords), up to about 0.1 m
  off the smooth parabola at steep angles.
- **What a segment hits** (`Shells.sweep`, also used by `Ballistics.predict`): the nearest entry along the segment; ties go to
  this fixed order: obstacles (map order), alive tanks (by id, not the shooter), the ground, the bounds (tank wrecks are not in the list, ADR 0043).
  - **Obstacles** (`high` ones; `low` ones are skipped since the no-hull-down change): hit when the shell is **below `height_m` strictly** (exactly at
    the height clears it; heights compare to within 10 micrometres) at a point inside the footprint, entering from the side or
    coming down through the top. `shell_expired` reason `obstacle` (a high obstacle) or `low_cover` (a low obstacle)
    at the entry point.  - **Tanks**: hull box 0 .. `hull height_m`; turret box `ring_height_m` .. + turret `height_m` (none for casemates, which are
    all hull); closed boxes. The first box the segment enters decides the part (a tie: hull). Face by the side entered, from the
    turret's yaw for the turret box: `front` / `side` / `rear` with the **horizontal** angle and the plate slope as before, or
    **`roof`** when it comes down through the top: roof armour `roof_mm`, slope 0, impact angle measured from the vertical (a
    flat shot is near 90 degrees and ricochets, a steep one does not). Corner / edge ties take the face whose normal is most
    opposite to the shell, then front, side, rear, roof (`Armour.box_hit`). A segment that crosses a tank's footprint without
    entering a box has passed over it (`over_ids`, event field `over`). Pitch does not enter the impact angle of a side face (open
    question: arcs hit side plates ~20 degrees more obliquely in reality).
  - **Ground**: height <= 0 ends the shell, `shell_expired` reason `ground` at the landing point. **Bounds** as before.
- **Low cover and hull-down.** `low_cover_m` (ADR 0014) now only decides hull-down detection (aim at the turret, the bots' cover
  rules); a hull is protected by a low obstacle exactly when the physical path is below the obstacle's height.
- **HEAT** (`ammo.heat`, fired when it is the gun's `default_ammo`; only the short 75 `kwk37_l24` since 2026-11-30, the howitzers fire
  HE): flat penetration `pen_mm` (one number, ADR 0045), ricochet above `heat_ricochet_deg` (70), overmatch as AP (`pen < 3 x mm`).
  `shell_hit.ammo` names the ammo.
- **One armour set** (ADR 0023): `armour {front, side, rear, roof_mm}` is used for hull and turret hits alike (face from the box
  entered). Kit `armour_add {front|side|rear|roof: mm}` adds to the whole tank. Game values (blend, estimated): pz4g front 80/9,
  side 30/5, rear 20/10, roof 11; pz4h the same with roof 12; m4_75 51/56, 40/0, 40/5, roof 20; tiger1 100/9, 80/0, 80/5, roof 25.
  The real hull and turret plates are under `historical.armour`.
- **Face multiplier** (ADR 0006 amendment): `damage = roundi(base x result mult x face_damage_mult[face])`, front 1.0, side 1.2,
  rear 1.5, roof 1.15 (`rules/armour.json`: front / side / rear David's numbers, ADR 0052; roof estimated), after the curve (ricochet stays 0) and after the damage spread draw; hull
  and turret alike. `Armour.resolve(pen, mm, slope, h, base_damage, rules, face, ammo_kind)` and `Armour.expected*` (bots, HUD)
  include it: one armour model. (Since 2026-11-30 the side / rear bonus depends on the impact angle, and the numbers of the
  curve changed: see the Sandbox feedback subsection below.)
- **Spread knobs** (B027): `pen_spread_frac` / `damage_spread_frac` in `rules/armour.json` (optional, key default 0; the shipped
  data has pen 0.10 since 2026-11-30, damage 0): each hit draws
  `uniform(-1, 1)` from the match rng, pen first, then damage base (only for a knob > 0); hits are applied in shell-id order, so the draws are deterministic for one seed and command stream (accepted: the draw order follows the shell ids, not the tick of arrival); a match with both 0 hashes like one
  without the keys (test). `tools/batch.sh duel --pen-spread F --damage-spread F` override per batch.
- **Events**: `shell_hit {..., part, face (front/side/rear/roof), impact_deg, hit_height (= height at the hit), over,
  over_obstacle, ammo}`; `shell_expired {..., reason: range|obstacle|low_cover|ground|bounds, hit_height (at the end), over,
  over_obstacle}`; `over_obstacle` = the shell flew over an obstacle footprint before it ended (batches count it).
- **Prediction** (`Ballistics.predict(gun, rules, muzzle, muzzle_h, yaw, aim_point, aim_height, state := null, owner_id := -1)`):
  the elevation as above, then the same per-tick samples and `Shells.sweep` as the live shell (equal bit for bit, tested)
  -> `{path (a point per tick), landing_point, time_of_flight_s, end_kind, end_id, blocked, peak_height_m, over_obstacle,
  elevation_deg, clamped, reachable}`. The reticle (second job) and bots use it.
- **Arc numbers** (real data, muzzle height 2.06 m, aim 0.9 m): `kwk37_l24` (v 110, g 70): elevation 9.0 / 14.9 deg and flight
  0.55 / 0.85 s at 60 / 90 m, peak 7.8 m at 90 m, 116.5 m ground range at 20 deg; `m4_105` (v 90, g 60): 12.0 / 20.0 deg,
  0.68 / 1.06 s, peak 10.0 m at 90 m, 129.7 m at 35 deg. Flat guns at 100 m peak at most 0.18 m over the muzzle line (`m3_75`),
  0.05 m for `kwk36_l56`.
- **Parity with ADR 0015** (`test_flat_parity.gd`, zero dispersion, real tanks and flat guns, hull-down walls): over 6000
  fuzzed shots (500 in the suite) the part hit (hull / turret / stopped) equals the old rule in 100 %.

### Sandbox feedback (2026-11-30): face bonus by angle, drop-off, HE, sloped hull front

*The drop-off curve and the HE rule below were replaced by [ADR 0032 as built](#adr-0032-damage-curve-he-floor-no-hull-down-2026-11-30).*

David's feedback after playing the sandbox ([ADR 0006](../decisions/0006-armour-faces-damage-curve.md) amendment, [ADR 0020](../decisions/0020-ballistic-shells-heat.md)
amendment). Code: `sim/combat/armour.gd` (`resolve`, `box_hit`), `armour_rules.gd` (`face_mult`), `sim/tank/tank_def.gd`
(`hull_*_inset_*`, `hull_profile`), `sim/combat/shells.gd` (`tank_hit`), `sim/data/data_db.gd` (validator), `tools/duel_batch.gd`.
Tests: `test_armour.gd` (curve, face angle, HE), `test_shells.gd` (HE shells), `test_sloped_hull.gd`, `test_loadouts.gd`,
`test_data_db.gd`, `test_batch.gd`. All numbers estimated, in data.

- **Face bonus by impact angle.** `ArmourRules.face_mult(face, h_rad)` is the one place: `side` / `rear` give their
  `face_damage_mult` only when the horizontal impact angle `h < face_bonus_max_angle_deg` (45); at 45 deg or more they use the
  `front` multiplier (a glancing hit on an angled side counts like a front hit). `front` is always its own value. **`roof` keeps its
  bonus always**: its `h` is measured from the vertical and a shell that reaches the roof arcs in (always steeper than 45), so
  getting above the tank is the reward. `Armour.resolve` applies it (so `expected`, `expected_vs_tank`, `expected_per_face`: bots and
  HUD) and returns it as `face_mult` (additive field). Non-visible faces of `expected_per_face` have h = 90 deg: front multiplier.
- **Steeper drop-off.** `r >= 1` pen (x1); `partial_r_min <= r < 1` partial with mult `partial_min_mult + (1 - partial_min_mult) *
  x^partial_curve_exp`, `x = (r - partial_r_min) / (1 - partial_r_min)`; below `partial_r_min` chip = `chip_mult`. Values
  `partial_r_min` 0.5 (was 0.6), `partial_min_mult` 0.1 (0.25), `partial_curve_exp` 2.0 (new; the old line is exponent 1),
  `chip_mult` 0.03 (0.05). At r = 0.8 a partial now does 0.424 of the damage (the old line 0.625), at r = 0.75 0.325.
- **Pen spread on.** `pen_spread_frac` 0.10 in the data (`damage_spread_frac` stays 0). The sim tests use the fixture rules (no
  spread). `tools/batch.sh ... --pen-spread 0` turns it off for a batch (`duel_batch` overrides the rules value when the
  option is given). The sandbox's own pen-spread switch (game/) still adds its value on top of the data value: it is now a
  no-op switch, to be reworked in game/.
- **HE** (`ammo.he` with a flat `pen_mm`; `m4_105`, `kwk_105_pz4`: `pen_mm` 50, `damage_mult` 1.0, `default_ammo` "he", damage
  200; the HEAT is gone from them, the real M67 figures stay under `historical`). `Armour.resolve(..., ammo_kind "he")`: **no
  ricochet**; `r >= 1` pen (full damage, face mult); else `partial` (or `chip` when the HE mult is not above `chip_mult`) with
  `damage = base * he_splash_damage_mult * clamp(1 - he_armour_factor * effective_mm / he_reference_mm, he_min_mult, 1)`, then the
  face multiplier. Values: `he_splash_damage_mult` 0.5 (was 0.3), `he_armour_factor` 0.5 (now required), `he_reference_mm` 100,
  `he_min_mult` 0.2: 50 mm effective -> 0.375 of the damage, 100 mm -> 0.25, 160 mm and up -> 0.1. No splash on other tanks.
  The validator allows `he` as a gun's default and sole ammo kind when it has `pen_mm`. The short 75 keeps HEAT.
- **Pz IV long 75 = L/48 only.** `pz4g` configuration `long_75` ("Long 75 mm (L/48)"): its only gun is `kwk40_l48` (stock, price
  0); the configuration keeps its price 400 (so the L/48 now costs 400 instead of 400 + 600; no balancing). `data/guns/kwk40_l43.json`
  stays as an unused data file (the art spec `pz4g_variants.json` still names it).
- **Sloped hull front.** The hull hit box was a full-height rectangle, so the top-front of the box was air in front of a glacis
  and a shell lobbed there entered through the "roof" at a grazing angle and bounced. New optional keys in `shape.hull` (also
  allowed in a kit / gun `shape_override` and a configuration's `shape.hull`): `front_inset_from_m` (height where the front starts
  leaning back, default 0), `front_top_inset_m` (how far the front at the hull top sits behind the vertical front end, default 0 = vertical, the old
  box), and the same pair `rear_inset_from_m` / `rear_top_inset_m`. The hull hit volume is the convex prism `|v| <= half width`,
  `0 <= y <= hull height`, `u <= half_len - max(0, y - from) * top / (hull_h - from)`, mirrored for the rear.
  `Armour.box_hit(obb, y_lo, y_hi, a, b, front_from, front_top, rear_from, rear_top)` adds the two half-spaces (all four at 0: bit-identical
  to the old box; tested); an entry through a slanted plane is face `front` (rear: `rear`) with `h` against the face's horizontal
  normal (the plate slope for effective armour still comes from the armour data; a descending shell flying toward the end onto the slant is a front hit, not a
  roof hit). The slant counts as front / rear only when the shell's horizontal direction opposes that end's normal; a shell flying away from or across the end that comes down onto the slant enters it like a plain box top: `roof`, `h` from the vertical. Ties and inside-start rules as before. The 2D footprint paths (`Armour.face_hit`, `expected_vs_tank`, collision, the
  "passed over a tank" bookkeeping) stay the full rectangle. Validator: the four keys >= 0, `from` below `height_m`, the two top
  insets together below `length_m` (tank files; overrides per key only). `TankDef.hull_front_inset_from_m` / `_front_top_inset_m` /
  `_rear_inset_from_m` / `_rear_top_inset_m` and `TankDef.hull_profile()` (the side-profile polygon for the F4 overlay).
  **Measured per tank off the builder specs** (not from the plate slope, a game blend per ADR 0023; estimated, in each tank's note):
  `m4_75` from 0.84 m, top inset 1.54 m (the 54 deg glacis line from the roof at y 1.38 m down to the fender tip, the nose casting and
  all hull points of the spec inside it, max overshoot 1 cm); `pz4g` 0.88 / 1.26 (the line through the nose-plate and driver-plate top
  corner; 3 mm overshoot); `pz4h` 0.95 / 0.56 (derived from the builder's `hull_profile` rules, which hold no point list). `tiger1` stays
  a plain box (no builder spec yet). The rear stays vertical on all three: the engine deck only falls 0.1-0.26 m, a deck not a plate, and
  a rear inset would count deck hits as rear.
- **Batch metric.** `tools/duel_batch.gd`: per tank `damage_by_result` (damage dealt per result); the summary prints "mean damage per
  hit by result" (`pen 112.3, partial 41.0, chip 3.1, ricochet -`).

### Reticle, aim line, spread circle and bot arc aiming (2.2, ballistics part 2)

*Hull-down and low cover were removed by [ADR 0032](../decisions/0032-readable-damage-curve-no-hull-down.md): see [ADR 0032 as built](#adr-0032-damage-curve-he-floor-no-hull-down-2026-11-30).*

Code: `sim/combat/shot_preview.gd` (`ShotPreview`), `Gun.cone_rad` & co. in `sim/tank/gun.gd`, `game/ui/hud.gd` (`aim_preview`,
`_draw_aim_line`, `_draw_spread`), `game/ui/armour_outline.gd`, `game/duel/duel.gd` (args). Tests: `tests/sim/test_shot_preview.gd`,
`test_ballistics.gd` (off-axis turret, tank ending), `tests/unit/test_fair_view.gd` (aim line fairness), `test_duel_game.gd`.
Numbers: `rules/sim.json ballistics.path_margin_m` (1.5 m, estimated), `data/view/hud.json` `aim_line` / `spread_circle`.

- **`ShotPreview.view_state(state, team, seen_enemy_ids)`** builds the state a team knows: its own tanks, the enemies it sees (ids
  from `Vision.team_visible_enemies` / `SightView.seen`), the map. **`ShotPreview.preview(view, shooter, aim_point,
  rules)`** does what `Gun.update` does without dispersion: `ShellAim.aim_at` on that state (intended target, aimed height,
  distance), `Ballistics.launch`, then `Ballistics.fly` along the present turret yaw from the muzzle. Extra keys beyond `fly`:
  `elevation_deg`, `clamped`, `reachable`, `aim_distance_m`, `aim_height_m`, `hull_down`, `target`, `reach_m` (muzzle to path end),
  `aim_index` (first path point at or beyond the aim distance, -1 when the path ended before it), `path_blocked`, `blocker`
  (`obstacle` / `low_cover`), `lands_short`. **Blocked** = a `low` / `high` obstacle ends the
  path more than `path_margin_m` before the aim distance; **lands short** = it comes down (ground / range / bounds) more than the
  margin before it. A visible enemy on the path is no block (it is what the shell hits).
- **Fair view**: an enemy the team does not see is absent from the view state: it does not stop the path, is not the intended
  target (no snap: default aimed height) and never changes the line (test: the path is identical with the unseen tank on the line
  and far away). Obstacles, allies and seen enemies count; wrecks do not (ADR 0043).
- **Aim line** (HUD, `aim_line`): the preview path projected from the sim muzzle (`own.muzzle()`, composed barrel length; the model's
  barrel is still the L/48 one), shifted by the tank's interpolation offset so it does not step at 30 Hz. Up to the aim point in
  `color`, past it with `beyond_alpha` (a flat gun's line runs on to its range or the first wall); `blocked_color` and a red X
  (`blocked_mark_px`) at the end when blocked; otherwise a landing ring (`landing_radius_px`) where the shell comes down or hits.
  Drawn for every gun (a flat gun's is near straight, the L/24's a visible arc). Not drawn with the menu open or the tank dead.
- **Spread circle** (HUD, `spread_circle`): an ellipse on the ground at the aim point (range-clamped like the reticle): half-width
  `d x tan(Gun.cone_rad)` across the line of fire, half-length `d x tan(Gun.vertical_cone_rad(hull_down))` along it (the height
  error at the target drawn as depth; for a lob the real landing error along the ground is larger), `d` = aim distance,
  `min_semi_axis_m` floor. The cones are the numbers `Gun.update` draws with: `cone_rad = base + bloom`, `vertical_cone_rad =
  cone_rad x vertical_dispersion_mult x hull_down_vertical_mult (if hull-down)`; `dispersion_deg` / `vertical_dispersion_deg` are the
  same in degrees. Grows with `bloom_rad` (moving, turret turning), decays over `recovery_s`.
- **Armour outline**: **one ring on the hull** (front / left / right / rear), `Armour.expected_per_face(...)["hull"]`; no turret ring
  any more (ADR 0023: one armour set, and the colours would repeat). `hud.json outline.turret_*` removed.
- **Fixes in `Ballistics`**: `predict` takes the aim distance as the straight muzzle-to-point distance (as `Gun.update` does), not
  its projection on the turret yaw; `fly` ends a hit at the point the live shell reports (a tank hit: the box entry point) and
  gives a tank's id in `end_id`; a flight with no hit uses the exact segment end (no `lerp(1.0)` rounding). Tested bit-for-bit
  against the live shell with an off-axis turret and a tank ending.
- **Playtest** (user args after `--`): `--loadout-player=gun=kwk37_l24[,kit=..,engine=..]`, `--loadout-target=...` (replace keys of
  `view/duel.json default_loadouts`), `--player-at=x,z[,heading_deg]`, `--target-at=...` (placement). Example, pz4g with the
  L/24 against a still m4 hull-down behind the 1 m hedge at x = 30:
  `tools/play.sh -- --autostart --player=pz4g --target=m4_75 --loadout-player=gun=kwk37_l24 --opponent=still --player-at=60,15,270 --target-at=22,15,90`
  (headed screenshot: `tools/shot.sh res://game/duel/duel.tscn 30 /tmp/opencode/x.png -- <the same args> --demo`).

### ADR 0032: damage curve, HE floor, no hull-down (2026-11-30)

David after playing the sandbox ([ADR 0032](../decisions/0032-readable-damage-curve-no-hull-down.md)). Function only, not balanced.
Code: `sim/combat/armour_rules.gd` (`curve_mult`, `curve_r_min`), `armour.gd` (`resolve`), `shells.gd` (`sweep`), `shell_aim.gd`,
`sim/tank/gun.gd`, `shot_preview.gd`, `sim/data/data_db.gd` (validator). Tests: `test_armour.gd` (curve values and break points, HE),
`tests/sim/test_no_hull_down.gd`, `tests/unit/test_shot_predict.gd` (`predict_hit` = `Armour.resolve` for every ammo and result
class), `test_data_db.gd`.

- **Damage curve.** `rules/armour.json damage_curve` = `[[r, mult], ...]`, first r 1.0, r strictly descending, mult in (0, 1]
  (validator); now `[[1.0, 1.0], [0.9, 0.9], [0.8, 0.7], [0.7, 0.4]]`. `r >= 1` pen x1; between points linear
  (`ArmourRules.curve_mult`); below the last point chip `chip_mult` 0.10. r 0.95 -> 0.95, 0.85 -> 0.8, 0.75 -> 0.55, 0.69 -> chip.
  Then the face multiplier. In a real hit `r` includes the +-10 % pen spread; the preview uses base pen. AP / HEAT ricochet unchanged.
  Removed: `partial_r_min`, `partial_min_mult`, `partial_curve_exp`.
- **HE**: no ricochet, no chip; mult = `max(curve(r), he_min_mult)` (0.30); class pen at `r >= 1`, else partial. Removed:
  `he_splash_damage_mult`, `he_armour_factor`, `he_reference_mm`.
- **No hull-down, no low cover.** `Shells.sweep` skips `low` obstacles, so shells (flat and arcing, live flight and the
  `Ballistics` / `ShotPreview` paths) fly over low walls and hedges; they block movement only. `high` obstacles and cliffs
  block shells and sight as before (wrecks block neither since ADR 0043). The aimed point is always the intended target's hull centre (no turret switch), the vertical
  spread is `vertical_dispersion_mult` only. Removed: `shells.low_cover_m`, `shells.hull_down_vertical_mult`, `ShellAim.hull_down`,
  the `hull_down` parameters of `ShellAim.hit_chance`, `Gun.vertical_cone_rad`, `Armour.expected_vs_tank` and `ShotPreview`,
  `ShellState.aim_hull_down`, the `hull_down` fields of `shot_fired` / `shell_hit` / `shell_expired`, the `shell_expired` reason
  `low_cover`.

### Magazine guns and configuration `armour` / `hp` (content-data-t0-2, [ADR 0033](../decisions/0033-magazine-guns.md))

- **Magazine guns** (`sim/tank/gun.gd`, `GunDef.mag_rounds` / `mag_interval_s`, `TankState.mag_left`): with `fire` held a round
  goes every `interval_s` (`reload_left_s` is the pause); the last round sets `reload_left_s = reload_s` (the magazine reload,
  `mag_left` 0, `TankState.mag_reloading()`), and the clip refills when that runs out (a shot in the same tick is allowed). A
  part-used clip is kept. Each round is a normal shot (two rng draws, bloom, `Abilities.on_shot`), so a prepared shot goes with
  the first round only. Crew `reload_mult` scales `reload_s` only. `mag_left` is in the state hash of a magazine gun only, so one-shot
  guns keep their hashes. HUD: the reload ring is full while rounds are left and shows the magazine reload; "n/N" beside it. Audio:
  the reload click plays when the clip is full again.
- **Bots**: a bot with a magazine gun keeps `fire` true mid-burst while its gates hold (aim, range, line, result gate), so the burst goes
  out at the gun's rate; `shots_commanded` counts a round when it is due. A casemate bot's hull angle is limited to half the gun arc.
- Tests: `tests/sim/test_magazine_guns.gd`, `tests/sim/test_bot_content.gd`.

### Tier 0-1 data fit to the models (tank-data-fit, 2026-12-01, B105 / B108 / B129 / B134 / B136)

The `shape` of pz2, stuart, pz3, stug3, matilda2 and crusader now follows the drawing-built models (values in
`design/models/<id>/README.md`): hull box, turret box (size, `box_offset_m`), ring (`pivot_offset_m`,
`ring_height_m`), muzzle height and ring-to-muzzle per configuration; stug3 also its measured front / rear sloped ends
(ADR 0030; the other five keep their estimated insets, B146); `pz3_schuerzen`'s turret box 2.43 x 2.55 @ -0.39. Pz II
`gun_37` shows its designed mantlet (`model.turret` `f_37`). `check_variants.gd` passes all six against the data with
no overrides. No balance values changed; smaller boxes (Pz II / Stuart turrets, the Matilda hull 0.33 m lower) make
those tanks a little harder to hit.

**Barrel length precedence (B105)**: the configuration's `shape.muzzle.barrel_length_m` > the gun file's
`barrel_length_m` > the tank's `shape.muzzle.barrel_length_m` (`TankDef.compose`). A gun file keeps a barrel only when
it is right for the mounts that use it (kwk40_l48 4.12 = Pz IV; StuG `long_75` 3.99 and Jagdpanzer IV 5.0 in their
configurations); single-mount guns (kwk36_l45_37, m6_37, m2hb_twin, qf2_40, qf6_57, stuh42_105) no longer carry one, the
tank file does. Test: `test_loadouts.gd` `test_configuration_barrel_beats_the_gun_file_barrel`. Gun elevation is still
per gun file (B145).

### Game scale, gun range classes and flat penetration (ADR 0045, supersedes the pen-by-distance tables in play)

- **Flat penetration**: `ammo.<kind>.pen_mm` is ONE number per gun and ammo (`ap`, `apcr`, `heat`, `he`), the same at every distance (`GunDef.pen_of(kind)`; `pen_at(distance, kind)`
  stays as a compatible wrapper that ignores the distance). The value is the old table at **25 m** (linear between its 0 and 50 keys, rounded to an integer; `estimated`), so the matchups
  barely moved (kwk40_l43 110, kwk40_l48 117, kwk36_l56 133, kwk39_l60 74, m1a1_76 108 / APCR 190, m7_3in 108, qf6_57 100, m3_75 / qf75 88, m6_37 64, kwk36_l45_37 36, qf2_40 58,
  kwk38 35, m2hb_twin 22; HEAT / HE as before: kwk37_l24 100, howitzers 40-60). The old distance table stays in the file as `ammo.<kind>.pen_mm_table_ref` (reference only, the sim never
  reads it; the validator still checks its shape). The old `pen_mm_flat` key is gone (`pen_mm` is a number for every ammo). Wave units' and bunkers' guns (`units/*.json`
  `weapon.gun.ammo.ap`) follow the same rule (`UnitDef` builds a `GunDef`). The +-10 % pen spread (`armour.json` `pen_spread_frac`) and the damage curve (ADR 0032) are unchanged. Nothing in
  `sim/ai` reasoned about pen by range (the bots evaluate the shot through `Armour.expected_vs_tank`, which now has no distance term): nothing to remove.
- **Gun range by class** (`max_range_m`, all `estimated`, first guesses): long guns **50 m** (kwk40_l43 / l48, m1a1_76, m7_3in, qf6_57, kwk39_l60, kwk36_l56 = the 88, TD guns), standard
  guns **45 m** (m3_75, qf75, m6_37, kwk36_l45_37, qf2_40), short guns / howitzers **40 m** (kwk37_l24, kwk_105_pz4, m4_105, stuh42_105, stuh43_150, qf95_how, qf3in_how), autocannons and
  MGs **35 m** (kwk38_l55_20, m2hb_twin). Tank sight is **50 m** (`rules/sim.json vision.default_m`); gun range <= sight (ADR 0016) is a validator rule (`_check_gun_ranges_vs_sight`)
  and a test. Wave units / structures: sight 45 (trucks 40, bunkers and the HQ 50), weapons 35-50 m (at_bunker 50, pillbox 45, AT half-tracks and the 37 mm car 40, MG half-tracks and the
  20 mm car 35), never beyond their own sight or a tank's.

### Engagement-range presets (ADR 0043, 0045, `rules/ranges.json`, `sim/core/range_presets.gd`)

- **The data is the game scale.** `short` = both multipliers 1.0: nothing is scaled, it is the default of every mode (duel, skirmish, lane match). `medium` (range x1.4, sight x1.4) and
  `long` (x2.0 / x2.0) stay selectable for comparison only (start panel Range, `--range=`); `range_mult <= sight_mult` in every preset (validator), so gun range <= sight holds under every
  preset. Presets carry `{label, range_mult, sight_mult, camera_fit}` (the old `reach_m` / `sight_m` / `reference_*` keys are gone).
- `MatchSetup.range_preset` (default `short`; `Match.check_setup` refuses an unknown id; the lane match accepts every preset) gives `SimRules.range_scale` (= `range_mult`) and
  `SimRules.sight_scale` (= `sight_mult`). `sight_scale` scales: **sight** (`vision_default_m`, a tank's own `vision_m` (`TankDef.from_dicts`), a wave unit's / structure's `sight_m`
  (`UnitDef.from_dict`)), the crew skill **Eagle Eye** (`sight_add_m` x `sight_scale`, `TankDef.apply_crew`; data now 2 / 4 / 6 m per rank), the **binoculars** bonus (15 m,
  `ItemDef.from_dict`), and the sight-type ability numbers (`ranges.json` `sight_scaled`: Observe's `sight_add_m` 12, `blinded.blind_sight_m` 10, `ambushed.sight_cap_m` 30).
  `range_scale` scales **every gun's `max_range_m`** (`GunDef.from_dict`, tanks and units), the Smoke Shell's `range_m` (32, `ability_scaled`, also capped by the gun), the arc gravity and the
  bots' bands (`ai_scaled`). Smoke radii and the Repair Aura radius stay. Penetration is not scaled. The sim reads no preset elsewhere.
- **Arcing guns** (data `arcing`: the L/24 75 and the 105 / 95 / 3-inch / 150 howitzers) have the old short-preset gravity **baked into the data** (`gravity_mult` = old x 110/45: L/24 8.6, kwk_105 /
  m4_105 / qf95 / qf3in 7.3, stuh42 6.1, stuh43 5.9), so factor 1 is the lob that cleared a 2.5 m wall from ~25-30 m. Medium / long multiply the gravity by `range_mult ^ -arc_gravity_exp` = 1 / range_mult
  (`SimRules.arc_gravity_mult`, `GunDef.from_dict`; x0.71 at medium, x0.5 at long). With the 40 m range of the short guns the lob is a little flatter than before (L/24 ~17 deg at its 40 m).
- Tests: `tests/sim/test_range_presets.gd` (factors, sight, `gun max_range <= sight` for every gun and tank on every preset also with Eagle Eye rank 3, a short match then a long one from the same DataDB leaves no trace,
  Eagle Eye / binoculars / ability scaling, a lane match accepts the presets, arcs over the wall), `tests/sim/test_flat_pen.gd` (flat pen, class ranges, unit ranges).

### No friendly fire (ADR 0034 amendment, David 2026-12-01, closes B112)

- **Rule** (`Shells.sweep`, every mode): a shell passes through every **friendly tank, wave vehicle and living structure** of the shooter's team
  (a structure's obstacle too: own bunkers, pillboxes and the own HQ box do not stop own shells); it still hits enemy tanks, wave vehicles and
  structures, houses and the ground (no wreck stops a shell, ADR 0043). The shooter's team is `ShellState`'s owner tank's team (found by
  id, so a preview view whose tank list is not indexed by id works too) or `unit_team` for a unit's shell (which spares its own tanks, vehicles
  and structures as before). A captured depot bunker follows its new owner (`UnitState.team`). The **rubble** of a destroyed structure keeps
  today's behaviour: its obstacle stays on the map and stops every shell, own ones included (it is no longer a structure that is alive, so it is
  not "friendly").
- **Where**: `Shells.sweep` (the one segment test of the live shell and of `Ballistics.fly`), so `ShotPreview` / the HUD aim line / the bots'
  blocked-path rule follow it without a second implementation; `ShotPreview.view_state` and `BotViewCache.view_state` carry the structure index
  (`MatchState.copy_structure_index`) so that a preview view knows which obstacles are structures. `ShotPreview` has no `ally` blocker any more.
  `Shells._apply_hit` and `Economy.on_hit` still handle a team hit safely (nothing reaches them now).
- **Duel / sandbox** have no allies: the duel batch is byte-identical (`tools/batch.sh duel --runs 3 --seed 7`, also with `--abilities on
  --crew-level 5 --map lanes_01 --start mid_duel`). The bots no longer hold fire for an ally in the line.
- Tests: `tests/sim/test_no_friendly_fire.gd` (own tank / vehicle / structure / HQ box / captured bunker passed, enemies still hit, rubble, house,
  ground, unit shells, the preview view), `test_shot_preview.gd`, `test_shot_predict.gd`, `test_match_core.gd`, `test_match_bot.gd` updated.

### Splash and the high arc (arty-core, [ADR 0051](../decisions/0051-artillery-mode-on-howitzer-tanks.md))

Only shells whose gun has `splash_radius_m` (today: the Brummbär's deployed gun) splash: every enemy within the
radius of the impact takes an HE roof hit scaled linearly to 0 at the edge, through the one tank-hit path
(`Shells._hit_tank`) that direct hits use; `splash_hit` events. Guns with `high_arc` use the steep ballistic root and
a minimum range. Every tank shell carries the gun it was fired with (`shell.gun`). Details:
[artillery As built](artillery.md#as-built).

### Ricochet chance on front hits (ricochet-chance, ADR 0050, 2026-12-03)

Besides the geometric ricochet (impact angle above `ricochet_deg`, decided first, unchanged) an AP / HEAT shell that hits a tank's front (the front face, or a side / rear at
`face_bonus_max_angle_deg` or more: `ArmourRules.counts_as_front`, the same cases as the front damage multiplier) bounces with
`clamp(max(own x min(1, eff / pen) - optics, own x 0.5), 0, 0.45)`, `own` = class chance (`armour.json ricochet_chance_by_class`) + items + Brace; one conditional rng draw in
`Shells._hit_tank` after the spread draws, only when the chance is above 0. HE, splash, wave units and structures never. `shell_hit` carries `ricochet_chance` and `cause`.
As built, keys, predictions, HUD and bots: [progression_overhaul Step 2](progression_overhaul.md#step-2-ricochet-chance-2026-12-03).

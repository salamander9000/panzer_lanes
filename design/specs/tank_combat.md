# Tank combat

- Status: ready (Phase 1)
- Decisions: [ADR 0005](../decisions/0005-tank-controls-mouse-turret.md), [0006](../decisions/0006-armour-faces-damage-curve.md), [0003](../decisions/0003-numbers-in-data-history-then-fun.md)
- Every number below is a **first guess** for data (`"source": "estimated"`), not code.

## Goal

Driving, aiming and shooting are fun with boxes; angling visibly matters; flanking a heavy works; a bounce feels
like a bounce. Easy to learn: no weak-spot memorising, no random instant kills.

## Scale (arcade)

Real ranges and shell speeds are too big and fast for this camera. Game scale: tanks at real size (~5-7 m long),
typical fight 30-120 m, max gun range ~150-200 m, shell speed 150-300 m/s (visible tracer, slight lead needed at
range). Penetration tables are keyed by **game** distance (see data mapping below).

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
  heading = turret yaw + dispersion, height = muzzle height.

## Shells (sim/combat/shells.gd)

- A shell moves `shell_speed * dt` per tick; each tick sweep the segment against obstacles and tank shapes, nearest
  hit wins. Max range from data; then it disappears (HE bursts).
- Height rule: shells fly flat at muzzle height. `low` obstacles block hull shots but not turret shots; `high` block
  all.
- **Hull or turret**: if the 2D segment crosses the target's turret OBB, the turret is hit (turret armour, turret
  facing); otherwise the hull. A low wall in front of a tank therefore makes it hull-down: only the turret can be hit.
- Own shells never hit the firing tank.

## Face and angle (sim/combat/armour.gd)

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
| m3_75 | 82 / 68 / 55 | 100 | 3.5 | 200 |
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

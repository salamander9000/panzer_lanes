# Architecture

- Status: ready (Phase 0-1)
- Decisions: [ADR 0002](../decisions/0002-deterministic-command-sim.md), [0003](../decisions/0003-numbers-in-data-history-then-fun.md), [0011](../decisions/0011-vs-ai-first-lan-later.md)

## Layers

```
input (mouse/keys) ─┐
bots (sim/ai)      ─┼─> commands per tick ─> sim (pure, deterministic) ─> state + events ─> game/ (render, HUD, audio)
LAN clients (later) ┘
```

- **`sim/`** owns every rule. `RefCounted` classes with `class_name`, static typing, no nodes, no `Engine`/`Time`/
  `OS` reads, no global RNG (one seeded `RandomNumberGenerator` owned by the match, passed down), no Godot physics.
- **`game/`** reads state and events, interpolates between ticks, renders, plays audio and turns input into commands.
  It never changes state directly and never computes a rule (no damage, no hit tests, no prices).
- **`data/`** JSON, loaded once by `sim/data/data_db.gd` (`DataDB`), validated by `tools/validate_data.sh`.

## Time

- Fixed tick `TICK_HZ = 30` (in `data/rules/sim.json`), `dt = 1/30`. All speeds in m/s, angles in radians inside the
  sim (degrees in data, converted on load).
- The view runs at any frame rate and interpolates position/rotation between the last two ticks.
- Headless batches step the sim as fast as possible (no rendering).

## World and coordinates

- 2D plane: `Vector2(x, z)` in metres; +x east, +z south (matches Godot 3D with y up; the view maps `(x, z)` to
  `Vector3(x, height, z)`). Headings: 0 = north (-z), clockwise positive.
- Heights only where needed: hull height, turret ring height, turret top, muzzle height, low-wall height, shell height.
- Shapes: tanks = oriented boxes (hull OBB + turret OBB at a pivot offset); obstacles = convex polygons or OBBs with
  a height (`low` blocks hull hits and movement but not turret shots; `high` blocks everything).
- Collision: tank vs obstacle and tank vs tank resolved by pushing out along the smallest overlap axis (SAT), with a
  speed loss from data. Deterministic iteration order (tanks by id).

## State

`MatchState` (one per match): tick, rng, tanks (by id, ordered), shells, effects with sim meaning (e.g. smoke
areas, later call-ins), map, teams, economy (Phase 2). Every class that holds state implements `hash_into(ctx)` for a
state hash used in determinism tests and (later) LAN desync checks.

## Commands

One `TankCommand` per controlled tank per tick (missing = previous throttle/steer, no fire):

| Field | Type | Meaning |
|---|---|---|
| `throttle` | float -1..1 | W/S (or bot) |
| `steer` | float -1..1 | A/D |
| `aim_point` | Vector2 | world point the turret should turn to |
| `fire` | bool | fire if loaded |
| `use_item` | int (-1 none) | inventory slot (Phase 2+) |
| `item_target` | Vector2 | target for call-ins / mines (Phase 3) |

Shop actions (`buy`, `tier_up`, `sell`) are separate discrete commands (Phase 2). All commands are logged; a match
can be replayed from `data version + seed + command log`.

## Events

The sim emits typed events for the view and the logs: `shot_fired`, `shell_hit {target, part, face, impact_deg,
effective_mm, pen, result: pen|partial|chip|ricochet, damage}`, `tank_destroyed`, `collision`, later `gold`,
`capture`, `wave_spawned`, `call_in_warned`, ... The view uses only events + state for effects and sounds.

## Folders

```
sim/core/        match_state.gd, tick loop (match.gd), commands, events, rng helpers, hashing
sim/data/        data_db.gd
sim/world/       shapes, collision, map (obstacles), raycast/sweep
sim/tank/        tank_state.gd, movement.gd, turret.gd, gun.gd
sim/combat/      shells.gd, armour.gd (faces, effective armour, damage curve)
sim/ai/          bot brain (see ai_and_balance.md)
game/duel/       duel arena scene (Phase 1)
game/view/       tank view (greybox now, glb later), shell tracers, hit markers, effects
game/ui/         HUD, armour outline, later shop
tools/           batch.gd + batch.sh, validate_data, test.sh, shot.sh, worktree.sh, godot.sh, play.sh
```

## LAN later (Phase 5, for awareness now)

Host runs the authoritative sim; clients send `TankCommand`s tagged with tick; host broadcasts snapshots (or state
deltas) at 15-30 Hz; clients predict their own movement and turret, reconcile on snapshots, interpolate others.
Godot ENet high-level multiplayer. Because the sim is pure and command-driven, nothing in Phases 1-4 must change for
this; just don't let `game/` mutate state.

## Tests that must exist from Phase 1

- Determinism: same seed + scripted command stream for 2 tanks for 60 s => identical event log and state hash, twice.
- Movement, collision, turret traverse limits, reload, shell flight and hit, every armour face and the damage curve
  boundaries (see [tank_combat](tank_combat.md#tests)).

## As built

(filled in by the implementing orchestrator)

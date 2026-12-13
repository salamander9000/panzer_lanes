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

## Sim API

The shape the view, the bots and the batch tool code against. The sim-core task may refine names; it records the
final API under "As built" and updates its users.

```gdscript
var db := DataDB.new()
var errors: PackedStringArray = db.load_dir("res://data")   # raw dicts, validated against data/README "Schemas"
db.tank("pz4h") / db.gun("kwk40_l48") / db.map("duel_arena") / db.rules("armour")   # -> Dictionary (read-only)

var setup := MatchSetup.new()          # what to play: map, start scenario, seats
setup.map_id = "duel_arena"
setup.start = "headon"
setup.add_seat(0, "pz4h")              # team, tank id; seat index = order added = tank id in the match
setup.add_seat(1, "m4_75")
var match := Match.new(db, setup, seed)   # builds typed defs (TankDef, GunDef: degrees -> radians) once

var events: Array[SimEvent] = match.step({0: cmd0, 1: cmd1})   # one tick; missing id = previous throttle/steer, no fire
match.state        # MatchState, read-only for callers: tick, tanks (Array[TankState] by id), shells, map
match.state_hash() # int, over every state field (determinism tests, later LAN desync checks)
match.event_log    # Array[SimEvent] since tick 0; SimEvent.to_dict() for JSON lines
```

- Bots: `DuelBot.new(db, match, seat_id, level)`, `bot.command_for_tick(match) -> TankCommand` once per tick before
  `match.step` ([ai_and_balance as built](ai_and_balance.md#as-built)).
- `TankState` the view reads: `id`, `team`, `tank_id`, `pos: Vector2`, `heading`, `speed`, `turret_yaw` (world),
  `hp`, `max_hp`, `reload_left_s`, `alive`. `ShellState`: `id`, `owner`, `pos`, `prev_pos`, `dir`.
- Heading `h` -> direction `Vector2(sin h, -cos h)` (0 = north = -z, clockwise positive).
- `SimEvent`: `tick`, `type: StringName` (see [Events](#events)), `data: Dictionary` with only ints, floats,
  strings, bools and arrays of them, so `to_dict()` is stable JSON.
- Bots (`sim/ai/`) get a read-only view built from `match.state` (only what their tank can see) and return a
  `TankCommand`; they keep their own state and use the match rng only through the bot's own seeded stream.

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

### Project and tools (setup, 2026-11-28)

- `project.godot`: "Panzer Lanes", Forward+, main scene `res://game/boot/boot.tscn` (placeholder: camera, sun,
  ground plane, "Panzer Lanes" label; replaced by the duel scene later). GUT 9.7.1 vendored in `addons/gut/`,
  `.gutconfig.json` scans `res://tests/unit` and `res://tests/sim`.
- Tools as listed in [AGENTS.md](../../AGENTS.md#commands). `validate_data.sh [data_dir]` (default `res://data`)
  runs `tools/validate_data.gd`, which only calls `DataDB` and exits 1 on any error. `worktree.sh` uses
  `PL_WORKTREES` (default `/data/worktrees`), copies the main checkout's `.godot`; `done` refuses dirty or unmerged
  task branches unless `--discard`. `shot.sh` renders on Xvfb `:99` via `godot.sh` with the movie writer (output is
  the project window size, 1920x1080, `--resolution` is ignored). `play.sh` re-imports first unless
  `PL_SKIP_IMPORT=1`. `batch.sh` parses the options of [ai_and_balance](ai_and_balance.md#batch-tool), then exits 2
  ("not implemented yet", roadmap 1.7).

### DataDB (`sim/data/data_db.gd`)

- `load_dir(path) -> PackedStringArray`: replaces any earlier load; empty = valid. `errors()`, `file_count()`.
- Accessors `tank(id)`, `gun(id)`, `map(id)`, `rules(name)`, `ai(name)`; `has_tank/has_gun/has_map/has_rules`;
  unknown id -> empty `Dictionary`. Listings `tank_ids(side := "")`, `gun_ids()`, `map_ids()`, `rule_names()`,
  `ai_names()`, all sorted. Directory entries are read in sorted order.
- Returned dictionaries are the stored ones, **recursively read-only** (`duplicate(true)` to change one). Degrees
  stay degrees; the sim converts when it builds typed defs.
- Files with problems are still stored so all errors show at once; contents are only trustworthy when the error
  list is empty. Error format: `<path relative to the data dir>: <key path>: <problem>`, e.g.
  `tanks/germany/pz4h.json: mobility.turn_dps: missing required key`.
- Missing or empty `tanks/`, `guns/`, `maps/`, `ai/` are valid; `rules/sim.json` and `rules/armour.json` are
  required. Other `rules/*.json` and `ai/*.json` are stored by name, checked only for `id` and `source`.
- "int" = a JSON number with no fractional part. Extra checks beyond the schema table are listed in
  [data/README](../../data/README.md#validator-checks).
- Tests: `tests/unit/test_data_db.gd` copies `tests/fixtures/data_valid/` (kept out of the import scan by a
  `.gdignore`) to `user://` and breaks one file per test.

### Sim core (roadmap 1.1-1.3)

*Hull-down, low cover and their parameters / event fields below were removed by [ADR 0032](../decisions/0032-readable-damage-curve-no-hull-down.md); see [tank_combat as built](tank_combat.md#adr-0032-damage-curve-he-floor-no-hull-down-2026-11-30).*

Files: `sim/core/` (`match.gd`, `match_state.gd`, `match_setup.gd`, `tank_command.gd`, `sim_event.gd`,
`hash_ctx.gd`, `sim_rules.gd`, `sim_math.gd`), `sim/world/` (`obb.gd`, `convex_poly.gd`, `sweep.gd`, `collision.gd`,
`obstacle_def.gd`, `map_def.gd`), `sim/tank/` (`tank_def.gd`, `gun_def.gd`, `tank_state.gd`, `wreck_state.gd`,
`movement.gd`, `turret.gd`, `gun.gd`), `sim/combat/` (`armour.gd`, `armour_rules.gd`, `shell_state.gd`, `shells.gd`).
Rule details and corner cases: [tank_combat as built](tank_combat.md#sim-roadmap-11-13).

```gdscript
var setup := MatchSetup.new()        # map_id, start ("headon" | "flank" | ... | "random"; default "random"), add_seat(team, tank_id, loadout := {})
var m := Match.new(db, setup, seed, keep_log := true)   # m.errors (empty = ok), m.rules (SimRules), m.defs[id] (TankDef), m.state, m.event_log
Match.check_setup(db, setup) -> PackedStringArray       # static; unknown map/tank/start, team not int 0/1, too few starts
var events: Array[SimEvent] = m.step({id: TankCommand.make(throttle, steer, aim_point, fire)})
m.state_hash() -> int
```

- `start = "random"` draws one `randi_range` from the match rng (before anything else) over the sorted scenario
  names. Seat i takes the k-th start entry of its team. Setup errors go to `m.errors` (no `push_error`); the rng is
  seeded first, so even a failed match hashes the same.
- `MatchSetup.reverse_steer_inverted_override` (int, default -1 = use the data; 0 / 1 = force reverse steering off / on
  for every seat) is applied to the typed `TankDef`s when the match is built (duel pause menu; tested in
  `tests/sim/test_reverse_override.gd`). An out-of-range value is a setup error.
- `keep_log = false` leaves `event_log` empty (long batches); `step` still returns the events.
- Commands: missing id = previous throttle/steer/aim, no fire. Throttle/steer clamped, non-finite -> 0; a non-finite
  aim keeps the previous aim. A tank never given an aim point carries its turret with the hull; any command sets the
  aim, so `aim_point = Vector2.ZERO` turns the turret to the origin.
- `MatchState`: `tick`, `rng`, `tanks: Array[TankState]` (index = id), `shells`, `wrecks`, `map` (`MapDef`),
  `contacts` (sorted string keys), `next_shell_id`, `start_name`.
- `TankState` (beyond the contract): `prev_pos`, `prev_heading`, `prev_turret_yaw` (view interpolation),
  `bloom_rad`, `killed_by`, `throttle`, `steer`, `aim_point`, `has_aim`, `def`; `pivot()`, `hull_obb()`,
  `turret_obb()`. `ShellState`: `id`, `owner`, `pos`, `prev_pos`, `dir`, `travelled`, `speed`, `ammo`, low-cover memory,
  `hit_height` (ADR 0015: decides hull / turret / over), `aim_target`, `aim_height`, `aim_hull_down`, `over_ids`.
  `TankDef` also has `turret_ring_height_m`, `turret_top_m()`, `turret_centre_m()`.
- **Tick order** (`Match.step`): 1 store `prev_*`, apply commands; 2 movement; 3 collision (4 relaxation passes);
  4 turret (hull carry, then traverse); 5 reload, bloom, fire (two rng draws per shot, then `ShellAim` gives the shell its hit height); 6 shells in id order incl. the new ones, all swept
  against the start-of-phase state, then applied in id order; wrecks of tanks killed this tick added; 7 wreck expiry;
  8 `tick += 1`.
- **Events** (`SimEvent`: `tick`, `type: StringName`, `data`; vectors as `[x, z]`; `to_dict()` sorted keys):
  `shot_fired {tank, shell, pos, dir, ammo, hit_height, aim_target (-1 = none), aim_height}` (`hull_down` removed, ADR 0032); `shell_hit {shell, owner, target, part, face, impact_deg, theta_deg,
  effective_mm, pen, r, result, damage, hp, point, distance, hit_height, over}` (`distance` = shell flight distance to the hit;
  `over` = number of tanks the shell had passed over); `shell_expired {shell, owner, reason: range|obstacle|bounds|ground (`low_cover` removed, ADR 0032),
  obstacle, point, hit_height, over}`; `tank_destroyed {tank, by, point}`; `collision {a, b, obstacle, kind: tank|obstacle|bounds, point}`
  (only when a contact begins); `wreck_expired {tank, obstacle}`; `scenery_broken {id, kind, cause, by, by_unit, pos, dir_deg, point, remnants}`
  (a breakable obstacle broke, [destructible_scenery](destructible_scenery.md#as-built)). Faces, parts, results are `String`.
- **Query helpers** (the only armour model; bots and the HUD outline use these):
  `GunDef.pen_at(distance_m, ammo := "ap")`, `GunDef.base_damage()`; `TankDef.plate(part, face) -> Vector2(mm, slope_rad)`;
  `Armour.resolve(pen, mm, slope_rad, h_rad, base_damage, rules) -> {result, effective_mm, theta, r, damage}` (the
  shell hit path uses it too); `Armour.expected(gun, distance, tank_def, part, face, h_rad, rules)`;
  `Armour.face_hit(obb, a, b) -> {hit, t, face, point, h, normal, inside}`;
  `Armour.expected_vs_tank(gun, shooter_pos, target, rules, ammo := "ap", aim_at := Vector2.INF, hull_down := false,
  sim_rules := null) -> {hit, part, face, h, distance, point, turret_share, result, effective_mm, theta, r, damage}`
  (ADR 0015 "weight hull vs turret by this rule" is implemented as a plain choice, not a blend: the result is for the
  **hull** against a normal target and for the **turret** when the caller passes `hull_down` (decide it with
  `ShellAim.hull_down(map, from, target, rules)`); the line goes to the hull centre (turret pivot when hull-down) by
  default. `turret_share` = `ShellAim.turret_share` for a standing shooter, 0 without `sim_rules`: informational
  only, folded into nothing and **not used by the bot**);
  `Armour.expected_per_face(gun, shooter_pos, target, rules, ammo := "ap") -> {hull|turret: {front|side|rear: {visible,
  h, ...resolve}}}` (`side` = the side facing the shooter; casemates have no `turret` key; lists both parts, the hull is
  the main target). `ShellAim.intended_target / hull_down / aimed_height / aim_at / hit_height / turret_share` and
  `Shells.part_at(def, height, crosses_turret) -> hull|turret|over`. `Sweep.*`, `Collision.sat()`.
- **Hashing**: every stateful class has `hash_into(ctx: HashCtx)`; the ctx writes tick, rng seed and state, every tank
  and shell field, wrecks and contacts in a fixed order into a byte buffer (floats as 64-bit) and `state_hash()`
  reduces it to an int. No Dictionary iteration order is relied on.
- **Determinism**: tested (same seed + scripted 60 s duel of real tanks twice => identical log and hash; another
  seed differs); the tester also confirmed it across separate Godot processes.
- **Performance**: a 60 s (1800-tick) two-tank duel steps headless in ~0.22 s, ~8000 ticks/s.
- `SimRules` / `ArmourRules` are typed copies of `rules/sim.json` / `rules/armour.json` with no numeric defaults.
  Solver constants (`Collision.ITERATIONS = 4`, push skin 0.1 mm, tie epsilons) are named consts, not data.

### Sight (ADR 0016)

- `Vision` (`sim/world/vision.gd`, pure static queries on a `MatchState`, no state of its own) is the one sight rule:
  `can_see(state, viewer_id, target_id)`, `visible_enemies(state, viewer_id)`, `team_visible_enemies(state, team)` (sorted
  ids, the team's shared view that the duel view draws), `team_sees_point(state, team, point)` (a shell), `high_polys`,
  `segment_blocked`. Rule and tests: [tank_combat as built](tank_combat.md#fair-view-adr-0016-sim-half). Range =
  `TankDef.vision_m` (tank data, else `SimRules.vision_default_m`).
- **Bots and the view use only this**: `DuelBot` perceives an enemy only through `Vision.can_see` (the old private LOS
  helper is gone; `BotLos.segment_blocked` delegates to `Vision.segment_blocked`), the batch tool counts a shot as "unseen"
  by it. The view must not keep its own copy of the rule.
- The bot API is unchanged. A bot does not receive hit events (only the state), so the "hit from an unseen shooter shows
  its direction" fairness hint of the ADR is a view feature (HUD indicator from the `shell_hit` event), not bot input.
- `VisionShape` (`sim/world/vision_shape.gd`, pure static, read-only) turns the same rule into polygons (sight circles cut
  by shadows behind `high` obstacles; wrecks cast none, David 2026-12-01) for the fog of war; tested against `Vision.team_sees_point`. No rule
  reads it; only the view draws it ([controls_camera screen feedback](controls_camera.md#screen-feedback-2026-11-30-davids-sandbox-feedback-approvals-a10---a11)).

### Map terrain and objectives (3.1 greybox, ADR 0031)

- `MapDef.obstacles` also holds cliffs (`terrain == &"cliff"`, `high`), so sight, shells, hull-down and bot cover treat
  them like houses. `MapDef.water` is a separate list that only `Collision` (after obstacles, before wrecks) and `BotNav`
  read. `ground`, `lanes`, `objectives` and `ObstacleDef.look` are data for the view and the later match loop.
- `Abilities._heal` takes a third source, a `repair` objective's `heal_frac_s` (source `repair_yard`; strongest wins).
- Details and the maps: [progression as built](progression.md#maps-31--31b-greybox-2026-11-30).

### Ballistics, loadouts, one armour set (2.2)

Details and numbers: [tank_combat as built 2.2](tank_combat.md#ballistics-heat-one-armour-set-and-the-face-multiplier-22-ballistics),
[progression as built](progression.md#loadouts-and-tank-composition-22-ballistics).

- **`Ballistics`** (`sim/combat/ballistics.gd`, static, the one ballistic model of the sim, the bots and the view):
  `gravity_of(gun, rules)`, `point_at(origin, h0, dir, hspeed, vz, g, t) -> Vector3(x, height, z)`,
  `solve_elevation(speed, g, muzzle3, target3, min_deg, max_deg) -> {elevation_deg, elevation_rad, clamped, reachable}`,
  `launch(gun, rules, muzzle_h, aim_dist, aim_height, error_rad := 0) -> {elevation_*, hspeed, vz, g, clamped, reachable}`,
  `predict(gun, rules, muzzle: Vector2, muzzle_h, yaw, aim_point: Vector2, aim_height, state := null, owner_id := -1) ->
  {path: Array[Vector3], landing_point, time_of_flight_s, end_kind, end_id, blocked, peak_height_m, over_obstacle,
  elevation_deg, clamped, reachable}`. With a `MatchState` the prediction is cut by obstacles and tanks (not wrecks, ADR 0043) exactly as a live
  shell (`Shells.sweep` is shared). World points are `Vector3(x, height, z)`.
- **`ShotPreview`** (`sim/combat/shot_preview.gd`, static; the HUD aim line and the bots): `view_state(state, team, seen_enemy_ids)
  -> MatchState` (own tanks + seen enemies + map: the world a team knows) and `preview(view, shooter, aim_point, rules) ->`
  the `Ballistics.fly` dictionary plus `aim_distance_m`, `aim_height_m`, `target`, `reach_m`, `aim_index`, `path_blocked`,
  `blocker`, `lands_short`; `SimRules.path_margin_m`. **`Gun.cone_rad(t)` / `vertical_cone_rad(t, hull_down, rules)` /
  `dispersion_deg` / `vertical_dispersion_deg`**: the dispersion cone of the next shot (the number `Gun.update` draws with).
  [Built](tank_combat.md#reticle-aim-line-spread-circle-and-bot-arc-aiming-22-ballistics-part-2).
- **`ShellState`**: `pos` / `prev_pos` (2D, as before) plus `height` / `prev_height`, `origin`, `origin_h`, `speed` (now the
  **horizontal** speed), `vz`, `gravity`, `ticks`, `ammo`, `over_obstacle`, `launch_elevation_deg`, `reachable`, `clamped`;
  `ShellState.make(...)` builds one by hand. The view draws a tracer from `prev_pos` / `prev_height` to `pos` / `height`.
- **`SimRules`** gets `gravity_mps2`, `obstacle_height_low_m` / `_high_m`, `default_min/max_elevation_rad`; `ArmourRules`
  `heat_ricochet_rad`, `face_damage_mult`, `pen_spread_frac`, `damage_spread_frac`. `MapDef.from_dict(id, dict, rules)` now needs the
  rules (default obstacle heights); `ObstacleDef.height_m`.
- **`MatchSetup.add_seat(team, tank_id, loadout := {})`**, `set_seat_pen_mult(i, f)`; `Match.defs[i]` is the composed `TankDef` of
  seat i (`TankDef.compose`); `TankDef.plate(face)` (one set, roof included), `roof_mm: float`, `loadout` (`configuration`, `gun`, and the upgrade tree's `hull` and `ammo`, "" = default; `kit` / `engine` were retired by `cleanup-old-paths`;
  [progression overhaul "As built"](progression_overhaul.md#part-b-composition-and-tree-shop)).
- **Armour API**: `Armour.resolve(pen, mm, slope, h, base_damage, rules, face, ammo_kind := "ap")`,
  `Armour.expected(gun, distance, tank, face, h, rules, ammo := "")` (no `part` argument any more; "" = the gun's `default_ammo`),
  `Armour.box_hit(obb, y_lo, y_hi, a: Vector3, b: Vector3)`; `expected_vs_tank` / `expected_per_face` keep their shapes (`part` =
  the box the line enters). `Shells.part_at` is gone (the part comes from the first box entered); `Shells.sweep`, `tank_hit`,
  `segment_times`, `entry_below` are the new building blocks.
- **Events** gain: `shot_fired.elevation_deg / reachable / clamped`; `shell_hit.face` may be `roof`, `.ammo`, `.over_obstacle`;
  `shell_expired.reason` gains `ground`, `.over_obstacle`; `hit_height` is the shell's height at the hit / end / aimed distance.

### Abilities, statuses, crew state (2.4 part 1)

Rules and numbers: [crew_abilities as built](crew_abilities.md#as-built).

- **`TankCommand`** gets `ability: String` (`""`, `"Q"`, `"E"`; handled once per command), `ability_target: Vector2`
  (unused by the first set) and `crew_pick: String` (a skill of the open offer). **`MatchSetup`**: `abilities_enabled` (default true; false ->
  every use refused `disabled`), `crew_xp` (default false), `set_seat_crew(index, level, ranks)`; `Match.check_setup` validates
  the seat crew.
- **State** (all hashed, dictionaries with sorted keys): `TankState.statuses: Array[StatusState]` (sorted by id),
  `cooldowns`, `immune_until`, `heal_accum`, `heal_report_*`, `last_combat_tick`, `crew: CrewState`; `TankState.mods` (derived
  `AbilityMods`, not hashed); `MatchState.smokes: Array[SmokeArea]`, `next_smoke_id`, `abilities_enabled`, `crew_xp`;
  `MatchState.ability_rules` (typed `abilities.json`, not hashed); `ShellState.prep`. `TankDef`: `role`, `ability_q`,
  `ability_e`, and the crew results `crew_moving_disp_mult`, `crew_recovery_mult`, `regen_frac_s`, `prep_add_s`; `CrewState.damagers`
  (assist record: every enemy hit with damage > 0 in the shell phase, so assists do not depend on shell order; kill and assist XP are paid after the whole shell phase); `MatchState.crew_rules` (typed `crew.json`, not hashed).
- **Events** (new): `ability_used {tank, slot, ability, target}`, `ability_refused {tank, slot, ability, reason}`,
  `status_applied {tank, status, source, end_tick}`, `status_ended {tank, status, reason}`, `status_phase {tank, status, phase,
  end_tick}`, `status_resisted {tank, status, reason}`, `smoke_spawned {id, owner, pos, radius_m, form_tick, end_tick}`,
  `smoke_ended {id}`, `tank_healed {tank, amount, hp, source}`; `shot_fired` gains `prep`. Crew (part 2): `crew_xp {tank, amount,
  reason, xp, level}`, `crew_level_up {tank, level, offers}`, `crew_skill_picked {tank, skill, rank, timeout}`, `crew_pick_refused
  {tank, skill, reason}`.
- **Artillery mode** (step 1, [artillery spec](artillery.md)): status `deploy` (`StatusState` phases `deploying` / `deployed` / `packing`, hashed while present);
  `ShellState.gun` (the gun the shell was fired with, hashed only for a deployed one: id + `"deployed"`) and `TankState.revealed_until_tick` (a deployed shot
  reveals the shooter to the enemy; hashed while non-zero, cleared on expiry and death). Events (new): `splash_hit` (as `shell_hit`: a blast on a tank,
  wave vehicle or structure), `revealed {tank, until_tick, reveal_s}`; `shop_refused` gains reason `deployed`; `status_phase` phases `deployed` / `packing`,
  `status_ended` reason `packed`.
- **`Vision`** gains `visible_enemies_for(state, viewer_id)` (the team union; a blinded viewer only sees enemies within the blind
  range; a dead viewer gets the union), `own_range`, `sight_range`, `smoke_blocked`, `line_clear`; `can_see`, `team_visible_enemies`
  and `team_sees_point` honour observe, blinded, ambush and smoke. The view and the bots read `visible_enemies_for`.
- **`Match.step` order** now: 1 commands, **1b ability requests, crew picks + mods**, 2 movement, 3 collision, 4 turret, 5 reload / fire,
  6 shells (damage / kill XP), **6b statuses (breaks, healing, expiry, smoke) + crew step (levels, offers, pick timeouts)**, 7 wrecks, 8 tick (see the doc comment of `Match.step`).

### Match core (sim, 3.1-3.3)

Rules, data and events: [progression as built](progression.md#match-core-31-33-sim). What changed in the architecture:
- **`MatchSetup.match_rules`** (default false) switches match mode; `MatchState` gains `units`, `depots`, `winner`, `team_sides`, `next_wave`, `next_unit_id` (own id space for wave vehicles and structures); all of it is hashed only in match mode, and
  `TankState.respawn_tick` / `killed_by_unit`, `ShellState.owner_unit` / `owner_team` / `ignore_obstacle` only when set, so duel / sandbox hashes are unchanged.
- **`Match.step` order** with match mode: 0 respawn; 1 commands; 1b abilities / crew; **1c waves ([`Waves`](../../sim/units/waves.gd))**; 2 tank movement; **2b wave brain ([`WaveBrain`](../../sim/ai/wave_brain.gd))**; 3 collision (also against wave vehicles);
  4 turret; 5 tank fire; **5b unit weapons ([`UnitFire`](../../sim/units/unit_fire.gd))**; 6 shells (units and structures are hit targets, [`Units.destroy`](../../sim/units/units.gd)); 6b statuses and healing (depot source); **6c depots ([`Depots`](../../sim/units/depots.gd)), respawn clock**; 7 wrecks, removal of dead wave vehicles; 8 tick.
  After `winner` is set `step` returns `[]` and changes nothing.
- **Shells** know their shooter kind: `ShellState.owner` is the tank id or -1, `owner_unit` the unit id; `Shells.sweep(state, owner, a, b, over_skip, unit_team := -1, ignore_obstacle := "")` also returns `{kind: "unit", unit, face, h}`.
- **`Vision`** gains units / structures as viewers and targets (see progression); `VisionShape.team_shapes` includes them; with no units every function returns what it did before.
- **`DataDB`** gains `unit(id)`, `has_unit`, `unit_ids()` and validates `units/*.json` and `rules/match.json` (+ references to the maps).

### Match economy (sim, 3.3 / 3.4)

Rules and events: [progression as built](progression.md#economy-and-shop-33--34-sim). Code `sim/economy/`; `TankState.econ` (`TankEconomy`) and
`MatchState.economy` (`EconomyRules`) exist and are hashed only in match mode with `data/economy.json` present. `TankCommand` gains `shop_action`,
`shop_kind`, `shop_id`, `shop_slot` (`use_item` is now used). Step additions: **1b** shop action then item use per tank (by id, after abilities / crew
picks; a changed tank or loadout recomposes the def through `Match._equip`); **6** after `Shells.step_all`: `Economy.after_shell_phase` (wave gold,
bounty, assists, from that phase's events); **6b** `Items.step` (repair heal, binoculars); **6c** `Economy.step_income` (passive, depot ticks on the
global clock). `Vision` adds `Items.sight_bonus` to a tank's own sight range.

### Performance (2b.1, perf-60fps, 2026-12-01)

- **Measure:** `tools/perf_match.sh` (header has every option): headless fixed-seed 5v5 on lanes_01, ticks/s overall and per sim minute,
  mean / p99 / max ms per tick, `--profile` ms per `Match.step` phase and per bot part, CSV in `out/perf/`; `--desktop` runs the real game
  (`PL_DISPLAY=desktop`, `--perf-autoplay` gives seat 0 a match bot) and prints fps, 1 % low, sim ticks and ms per frame, render, fog and node
  time per sim minute (`--no-vsync`, `--res`, `--ff N`, `--draw-prof`). Use instruction counts (`perf stat -e instructions:u`) or back-to-back
  A/B when the machine is shared.
- **Profiler hooks:** `Match.profiler`, `MatchBot.profiler`, `DuelBot.profiler` (Object, null = off): `mark(&"phase")` between parts; the
  clock lives in `tools/perf_profiler.gd`, never in `sim/`. Null leaves hashes byte-identical.
- **Pure sim optimisations (hashes unchanged):** collision box rejects before SAT and per-tank near-obstacle lists; `MapDef` caches
  `high_polys()` / `high_obstacles()` / `*_bounds()` (keyed on list size: code that changes `MapDef.obstacles` after first use must change
  its size or build a new map); vision pair prefilters; shell sweep box rejects; dictionary-free lead loop (`Ballistics.hspeed_of`) and wave
  brain targets; bots skip sight checks on known wrecks, reuse a scratch state for the clear-spot search. 5v5 15 min: 1.7x fewer instructions.
- **Game loop:** `StepBudget` (`game/duel/step_budget.gd`): a frame runs the due tick, then more only while they fit
  `duel.json` `max_sim_ms_per_frame`; leftover time is dropped (slow motion under overload, never a spiral). The fog (`FogShapeCache`)
  re-casts the own tank plus `fog.json` `shape_budget` viewers per update and shifts the others; casts use `fog.json` rays / `refine_tol_m`.
  F5 (`controls.json` `fps_key`, `--fps-overlay`) shows fps, 1 % low and sim ms per frame (`data/view/perf.json`).
- **Bot think stagger** ([ADR 0046](../decisions/0046-bot-think-phase-stagger-and-frame-budget.md)): `brain.think_stagger` spreads the
  duel brain's first think over one interval by seat; built and tested, but **off** in the data (it shifted outcomes). All 2b.1 hashes
  equal the pre-perf code.
- **perf tool modes:** `--mode match|skirmish`, `--bots NvN`, `--range`, `--tier`, `--endless` (skirmish to the full minutes); the
  desktop probe falls back to whole-frame numbers on builds without the perf hooks. Results of 2b.1:
  [perf_60fps_2026-12-02](../reviews/perf_60fps_2026-12-02/README.md).
- **SightView** builds the team shot-preview view once per refresh (the HUD reads it) and answers "seen" from sets.

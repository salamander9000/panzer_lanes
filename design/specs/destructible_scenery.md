# Destructible scenery and villages (lanes_03 prototype)

- Task: `island-villages` (2026-12-13), prototype for David's review; branch `task/island-villages`, not merged.
- David (2026-12-13 play feedback): the centre's cliffs and rocks are hard to drive through; above and below the lanes
  there is a lot of empty space; add some kind of village; destructible environment (hide behind buildings, but walls
  can be breached and houses destroyed, so cover changes); lone trees still have a huge box that cannot be destroyed.
- Decision record: [ADR 0064](../decisions/0064-destructible-scenery-villages-lanes03.md).

## Contract (shared by sim, generator and view)

### Map data (only `lanes_03` uses it)

A destructible obstacle carries an optional `breakable` object. Obstacles without it behave exactly as before, so every
other map, every fixture and every pinned hash is unchanged.

| Kind | Allowed on | JSON | Broken state |
|---|---|---|---|
| `tree` | `kind: box`, `look: tree` | `"breakable": {"kind": "tree"}` | removed from collision, sight and shells; view: stump + fallen trunk (non-blocking) |
| `wall` | `kind: box`, `look: wall` (one span) | `"breakable": {"kind": "wall"}` | removed: the whole span is the opening (the generator keeps spans >= 6.2 m long = widest hull 3.7 m + 2.5 m); view: low rubble (non-blocking) |
| `house` | `kind: box`, `look: house` or `barn` | `"breakable": {"kind": "house", "remnant": [{"center": [x, z], "size": [w, d], "heading_deg": h, "height_m": m}, ...]}` | the box is replaced by the remnant boxes (high, `look: ruin`, `height_m` <= the house's), which stay solid cover forever; the rest of the footprint is free; view: ruin mesh on each remnant + rubble on the freed ground |

- The generator guarantees for every house: the remnant boxes lie inside the house footprint and leave a straight
  drive-through strip >= 6.2 m wide across the footprint that opens onto free ground on both ends.
- Ruins (`look: ruin`), rocks, cliffs, forests, hedges, structures and objective obstacles are never breakable.

### Durability (`data/rules/scenery.json`, all `estimated`)

Per kind: `hp`, `he_mult` (multiplier on the damage of an HE shell), and for trees `tank_contact: true` (any tank hull
contact breaks the tree; the tank is not stopped by it). Damage = the damage value of a shell that **stops on the
obstacle** (direct hit, any shooter: tanks, wave units, structures). Splash never damages scenery. One authored
state change per obstacle (intact -> broken), no further stages.

### Sim

- State lives per match (`MatchState`, fresh `MapDef` per match); the frozen `DataDB` map dict is never mutated.
- Breaking an obstacle updates `map.obstacles` and bumps a map version counter that invalidates every obstacle
  cache (bounds, high polys, high obstacles, collision near lists) and the bots' nav snapshots.
- Event `scenery_broken` `{id, kind, cause: "shell"|"contact", by (tank / unit id or -1), pos: [x, z],
  dir_deg (direction the hit or the hull travelled, for the view's fallen tree)}`.
- Hash: hp and broken flag per breakable obstacle, sorted by id, hashed only when the map has a breakable obstacle.
- Bots: lone breakable trees are not movement obstacles for bot steering (bots drive through them like a player);
  walls and houses are, until broken.

### View

- Hides the broken obstacle's drawn instance (kit MultiMesh instance or prism), places the broken-state dressing
  from existing assets, updates the minimap static layer, the fog shapes and the preview cull. A broken obstacle
  leaves no collider, no shell stopper and no sight blocker that the player cannot see.

## As built

### Sim (2026-12-13, coder)

Files: `sim/world/scenery.gd` (rules), `scenery_rules.gd` (typed `rules/scenery.json`), `map_def.gd` (`breakable` parsing, `break_obstacle`, `version`,
`break_log`, `obstacle_by_id`), `obstacle_def.gd` (`breakable_kind`, `remnants`, `contact_break`), `collision.gd`, `shells.gd`, `match_state.gd`, `match.gd`
(`Scenery.setup`), `sim/ai/bot_nav.gd` + `duel_bot.gd`, `data_db.gd` (`_check_breakable`, `_SCENERY_RULES_SCHEMA`); data `data/rules/scenery.json`
(schema in [data/README](../../data/README.md#rulessceneryjson-and-obstacle-breakable-destructible-scenery)); tests `tests/sim/test_destructible_scenery.gd`,
`tests/unit/test_data_scenery.gd`.

- **State:** `MatchState.scenery_hp` (obstacle id -> hp left, every breakable obstacle, kept after the break), `scenery_broken` (id -> true), `scenery_rules`;
  all empty on a map without `breakable` (then nothing is hashed or looked up). Hash: count, then per id sorted: id, hp (double), broken flag, put before the
  match-mode block. `Scenery.setup` runs in `Match._init` right after the fresh `MapDef`; the frozen map dict is never touched.
- **What the view reads:** the current obstacle set is `state.map.obstacles` (+ `high_obstacles()` / `high_polys()`); `state.map.version` counts the breaks
  (0 = none); `state.map.break_log[k]` = `{removed: ObstacleDef, added: Array[ObstacleDef]}` for break k (replay it to follow incrementally); remnants are
  ordinary `ObstacleDef`s (`high`, look `ruin`, id `<house>_remnant_<i>`); `ObstacleDef.breakable_kind` tells what an obstacle is. `Scenery.is_standing(state, id)`.
- **Event** `scenery_broken` `{id, kind, cause "shell" | "contact" | "debug", by (tank id; -1 for a unit shooter or a unit hull), by_unit (only for a unit shot or a unit hull), pos [x, z] (the
  obstacle's centre = its stump / rubble place), dir_deg (heading degrees, 0 = north, clockwise: the way the shell flew / the hull moved; a reversing hull gives
  the reverse way), point [x, z] (shell: where it stopped; contact: the hull's position), remnants [ids that now stand there]}`. Sent after the `shell_expired`
  of the shell that broke it (tick of the shell phase) or in the collision phase (contact). `debug` is [method Scenery.debug_break] (below).
- **Damage:** the shell that stops on a breakable obstacle (any shooter, `shell_expired` reason `obstacle`) takes `gun.base_damage(round) x shell.damage_mult`
  (x `he_mult` for a round of kind `he`) off the hp; no armour, no random draw (the match rng is untouched), no spread; applied in shell id order after the
  whole shell phase was swept (all shells of a tick hit the state of its start; hp clamps at 0, one break; when several shells of one tick break the same obstacle, the **lowest shell id** takes the hit points to 0 and gets the event;
  hit points within 1e-6 of 0 count as 0, so fractional damage sums are safe). A splash shell that stops on the obstacle itself
  is a direct hit (once); `_splash` never looks at scenery. Smoke shells do nothing.
- **Contact:** `Collision._tank_vs_list` tests the hull against a tree (`contact_break`) without pushing, slowing or sending `collision`; the tree is noted
  once (tank id order, obstacle map order) and broken at the end of the collision phase, before wave vehicles are pushed out. **Wave vehicles break trees
  too**: `Collision.unit_hull_clear` lets a hull into a standing lone tree, and after the tanks `Collision._units_touch_trees` notes every tree an active vehicle's
  hull overlaps (units by id; cause `contact`, `by` -1, `by_unit` = the unit id), so a lane that runs past a tree never stalls the waves. A tree broken by a shell
  is gone before the collision phase of the next tick, so one tree gives one event whatever touches it (a tank and a unit on the same tick: the tank gets it).
- **Caches:** `MapDef` caches (`obstacle_bounds`, `high_polys`, `high_obstacles` / `high_bounds`) are valid for (list size, `version`); the collision near
  lists are made per tick; `unit_hull_clear`, vision, shells, `ShotPreview` / bot view states read the map live. `break_obstacle` removes the obstacle and
  inserts a house's remnants at its place in the list.
- **Bots:** `BotNav.refresh()` (called by `DuelBot.command_for_tick`, so every bot of a match) replays the break log: the entry of a broken obstacle goes, remnants
  are added **at the broken obstacle's place in the list** (no full rebuild: one break costs a few `BotLos.inflate`; the replayed nav equals one built from the broken
  map, order included); lone trees (`contact_break`) are never entries of the nav (no steering blocker, no
  detour corner) and are left out of `DuelBot._high` (no cover behind a tree, not a wall of a drive line), but a separate `_sight` list keeps them for the flat-line
  checks (what a player sees stop a shot); a refresh also drops the cached cover / clear-spot answers.
- **Debug break:** `Scenery.debug_break(state, ob, dir_deg)` (the duel scene's `--break-scenery=` look-shot flag) writes hp 0 and breaks the obstacle with cause `debug`
  through the same code, returning the event for the view. It is not a command and in no event log: **a run that used it is not replayable** from its commands, so the
  duel scene refuses the flag in `--demo` and headless runs, and no sim code, bot or batch tool may call it.
- **Setup:** a map with breakable obstacles but no `rules/scenery.json` fails loudly in `Scenery.setup` (`push_error` + assert) on top of the validator's error.
- **Validator** (beyond the contract): a breakable obstacle must be a `box` without `terrain`, `height: "high"` (a low one never stops a shell), the file needs
  `rules/scenery.json`, a house needs >= 1 remnant, a remnant is inside the footprint to 1 cm and not above the house (`height_m`, default high height when the
  house has none), remnant ids `<house>_remnant_<i>` must not collide with obstacle ids; `tank_contact` only on a tree.

### View (2026-12-13, coder)

Files: `game/view/scenery_view.gd` (new, `SceneryView`), `world_kit_view.gd` (instance index, `hide_obstacle`, `spawn_prop`), `map_view.gd` (greybox / prism
index, `on_scenery_broken`), `fx_view.gd` (dust), `game/duel/duel.gd` (event glue, `--break-scenery`), `game/ui/minimap.gd`, `preview_cull.gd`, `hud.gd`,
`game/view/fog_view.gd`; data `data/view/world.json` `map.scenery`, `effects.json` `scenery_break`; tools `tools/scenery_look.gd`; tests
`tests/unit/test_scenery_view.gd`.

- **Index, hiding.** Only obstacles with `breakable_kind` are indexed (a map without one builds no `SceneryView`, no index, no extra node). `WorldKitView.build` keeps,
  for each of them, the kit items drawn for it (`breakable_items`) and the `[MultiMesh, instance]` slots of those items in the shared per-prop / part / 120 m cell
  MultiMeshes. A break sets those instances to a **zero scale** (`hide_obstacle`: a few `set_instance_transform` calls, no node added or freed, no rebuild; draw calls
  do not change). Kit off: a destructible lone tree is a slot of the greybox trunk / canopy MultiMeshes (zeroed the same way) and a destructible house / wall prism gets
  its own `MeshInstance3D` (hidden) instead of the merged `Solid` mesh. `MapView.hidden_instances` counts them (test hook: a headless run cannot read a MultiMesh back).
- **Event glue.** `Duel._step_once` hands `scenery_broken` (any mode) to `_on_scenery_broken`: `MapView.on_scenery_broken` (hide + dress), `Minimap.refresh_static`
  (the static layer reads the live `map.obstacles`: the tree / wall / house vanish, a remnant shows as a building), `FogView.scenery_changed` (every cached
  shape is due again), `Hud.scenery_changed` (`PreviewCull.refresh`: its bounding circles are indexed by position in the old list; the spread sample is dropped).
  `FxView` adds a dust burst (`effects.json scenery_break.<kind>`) where the team sees the spot. The view never mutates the sim.
- **Dressing** (`SceneryView`, existing assets only, no runtime rng: variation = a mixed hash of the obstacle id, the fall direction = `dir_deg`):
  tree = a stump (cylinder 0.6 m, pale cut top) + the **same tree glb** lying with its crown along `dir_deg` (+- 14 deg by hash, 0.85-0.98 of the tree's scale, lifted
  until its box rests on the ground); wall = a band of flat rubble along the span, `rock_outcrop_s` boulders and `wall_stone_low` slabs squashed to ~0.4 m,
  jittered along / across, 9 deg lean; house / barn = `house_ruin` fitted by `KitPlan.place_obstacle` to **each remnant box of the sim** + the same rubble pieces (~1 per
  8 m^2, 0.5 m high) scattered inside the freed footprint, clear of the remnants. Kit off: grey boxes and prisms stand in. All of it is decoration; colliders are the sim's.
- **Debug:** `--break-scenery=all|trees|walls|houses|<id>,<id>` (duel args) breaks those obstacles at the start through `Scenery._break` (the sim's own, so the map
  list, minimap and fog follow) and the same view handler; not an event of the match. `tools/scenery_look.gd` builds a tiny test map and writes before / after pictures
  (`tools/godot.sh --path . --resolution 1280x720 --fixed-fps 30 --script res://tools/scenery_look.gd -- --out=/tmp/opencode/scenery`).

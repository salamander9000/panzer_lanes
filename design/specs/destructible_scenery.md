# Destructible scenery and villages (lanes_03 prototype)

- Status: rounds 1-2 built by task `island-villages` (2026-12-13 / 14) and **merged to main 2026-12-15** for David's
  performance test (A66, taste sign-off open). **Round 3** (task `island-town-crushing`, 2026-12-15, merged to main 2026-12-16 at David's
  request): crushing by hull weight and speed, forests as individual destructible trees, animated
  destruction, a central town; contract in [Round 3](#round-3-2026-12-15-crushing-forests-as-trees-animated-destruction-town).
- Task history: `island-villages` (2026-12-13), first prototype for David's review.
- David (2026-12-13 play feedback): the centre's cliffs and rocks are hard to drive through; above and below the lanes
  there is a lot of empty space; add some kind of village; destructible environment (hide behind buildings, but walls
  can be breached and houses destroyed, so cover changes); lone trees still have a huge box that cannot be destroyed.
- Decision record: [ADR 0068](../decisions/0068-destructible-scenery-villages-lanes03.md).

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
  jittered along / across, 9 deg lean; house / barn (after critic round 1) = a **roofless ruin** on each remnant box of the sim: `wall_stone_high` runs along
  ~75 % of the box edges with jittered heights (<= 0.8 of the remnant height), gaps and a leaning end piece, boulders heaped inside, and 3-8 rubble pieces within
  1.5 m of the remnant, so the drive strip stays bare ground (`house_ruin` keeps a baked roof and is the look of the indestructible ruins, so it is not used). A fallen
  oak's crown is squashed (0.35) and every fallen tree sits 0.7-0.8 of its scale on the ground. Kit off: grey boxes and prisms stand in. All of it is decoration; colliders are the sim's.
- **Debug:** `--break-scenery=all|trees|walls|houses|<id>,<id>` (duel args) breaks those obstacles at the start through `Scenery.debug_break` (the sim's own, so the map
  list, minimap and fog follow) and the same view handler; not an event of the match. `tools/scenery_look.gd` builds a tiny test map and writes before / after pictures
  (`tools/godot.sh --path . --resolution 1280x720 --fixed-fps 30 --script res://tools/scenery_look.gd -- --out=/tmp/opencode/scenery`).

### lanes_03 layout (2026-12-13, coder; generator details in [tools/maps README](../../tools/maps/README.md))

- **Centre opened:** 42 % of the interior web sites dropped, web islands and forest blocks shrunk 4 m with 8 m rounded corners, the 38 `rock_street_*`
  fingers and both authored outcrops removed, web cliff islands capped at 1.4 x their width (ovals). Skeleton (lanes, front band islands, gates, front
  pillboxes, depots, HQs) unchanged. Seed variant `w=e, e=b`.
- **Villages** (`vil_n_*` "street village" north of the north lane, `vil_s_*` "square village" south of the south lane, both around x ~ 0 between the lane and
  the flank track; the south one is authored separately and point-mirrored, so a different layout with the same drive numbers): 6 / 5 houses and barns with
  remnants, 7 / 4 wall spans (6.5-8 m), ruins in the pocket corners, garden trees; a main street (>= 10 m) and two straight lane -> flank through lines per
  village, entrances from the lane side and the flank-track exit plazas.
- **Breakable data:** 130 lone trees, all wall spans >= 6.2 m (village, flank pockets, cover walls), 17 houses / barns (villages + the farm clearings; the depot
  approach houses stay solid as skeleton). Forest blocks stay solid.
- **New generator checks:** remnant inside its footprint and lower than the house; drive strip >= 6.2 m that opens onto free ground; wall span >= 6.2 m; drive
  grid checks (objective reach, gate coverage, 10 % fairness) intact **and** all broken; village gap rule (closed < 1 m or >= 7 m); a Tiger rectangle swept
  along the main streets, through lines and entrance legs keeps >= 1.5 m (turning disc at the centre).
- **Relaxed (named for David):** island-street sight line 70 -> 160 m (146.8 m built; the < 70 m of ADR 0062 only held with the finger clutter; flank tracks
  keep 70 m); largest open circle fail 30 -> 34 m (30.5 m built); lone trees keep only 0.8 m from other obstacles (they break on contact).
- **Numbers** (largest hull Tiger 3.7 x 6.32 m, 1 m grid; `tools/maps/lanes_03_metrics.py`): inner area where the hull fits 64 % -> 77 %; passages 3-10 m
  44 -> 16; slits 38 -> 2; widest route centre N lane -> S lane 20.5 -> 25.9 m, gate N -> east gate N 5 -> 21.6 m; obstacles 540 -> 583.

### Verification (2026-12-13, Full)

- Full suite 2908/2908; determinism: seeded 3v3 bot matches and a scripted break scenario on the real map (46 breaks) hash identically on repeat and replay;
  a second match from the same DataDB starts intact; all 180 breakables broken + 3 min 3v3 bot match: no errors, no stuck events.
- Perf: the first build's per-tick tree contact scan for wave vehicles cost 18 % headless (collision 1.84 ms/tick); fixed with an 8 m contact-tree grid
  (~1.1 vs 1.0 ms/tick without breakables).
- Playtest (sim-stepped on Xvfb): tree contact breaks at 14 m/s with no speed loss and no collider left; a wall span breaks after 5 Stuart hits and is
  drivable; a house after 12 hits, the remnant blocks tank and shell, the freed footprint is drivable. The village street snag and the closed north row
  it found are fixed (round 2). Bots never break scenery on purpose (B392).

## Round 2 (2026-12-14 / 15, after David rejected round 1)

David: "village looks terrible, lacks real roads and village character, middle still cramped and unusable, no passing through it." The round-1
layout and village sections above are **superseded**; the sim / view mechanics stay. Generator: `tools/maps/lanes_03_r2.py` (layout, roads, checks),
`tools/maps/lanes_03_villages.py` (villages, reads the kit manifest), details and final numbers in [tools/maps README](../../tools/maps/README.md).

- **Layout:** the interior island web, rock outcrops, clearings, farms, scatter and fill are gone. Irregular rounded cover masses, hedged `field` plots,
  orchards and tree belts stand **between** the road corridors. A broad bowed **cross-map road** (`road_main`, 16 m painted, 32 m clear) passes between the
  inner front pillboxes (gate discs 48 m); forked legs (28 m clear, radius >= 40 m) join the lanes; **three N-S crossings** (28 m clear, the outer ones bowed,
  junctions staggered) join the lanes. Every crossing and leg flares into the lane with 20 m curb returns; junctions have curb returns (no square pads).
  Flank tracks keep loops and pockets, without the old "teeth" (>= 14 m clear, `flank_checks`), and are painted as continuous `road`s. Fairness: west / east
  mirror-equal (best crossing 15.3 / 15.3 s).
- **Road hierarchy** (view, `TerrainSplat` BAKE_VERSION 4, every splat rebaked): `road_main` = pale compacted gravel with clean verges > `road` (lanes and
  secondary links: brown worn dirt with ruts and a verge line) > `street` (village cobble with a kerb line) > `path`; `yard`, `garden` surfaces. Kind bytes
  (`splat.track.kinds`) drive the shader thresholds.
- **Villages, with the real village kit** (cherry-picked kit commit `8059c07`, manifest `data/view/village_kit.json`, [kit README](../../assets/source/world/village/README.md);
  the view prints `kit: village props drawn N, fallback M, skipped K` at map build, fallback 0 on lanes_03): footprints, heights, remnant boxes and tile
  lengths come from the manifest; facades face their street (+Z, generator facade check); broken houses swap to the kit's `_broken_xn` / `_xp` glb on the
  sim remnant's side (test: remnant within 0.2 m in centre, size and height); walls and fences tile whole `segment_m` pieces, fences <= 0.45 m deep.
  North **street village**: E-W main street with continuous terraces (facades 8.5 m from the centre line), a square headed by the taller inn with the well at
  its edge, back plots closed by walls, fences, gardens and gateposts, 4 breakable stone wall spans. South **bocage hamlet**: one bending lane with two forks
  (no crossroads), farm courts closed by hedges / walls with gates, a green with the well at the fork, an orchard plot, 5 breakable wall spans. Every
  lane-to-flank road is a two-way through street (>= 13 m clear, bends >= 14.5 m, routes filleted); street stubs join the lane road and the flank track.
- **Fences:** obstacle look `fence` (low box), breakable kind `fence`: yields on tank / vehicle hull contact (no push), shells fly over it, bots steer through.
  **`dressing`:** view-only map key for decor (well, trough, cart, woodpile, laundry, gateposts).
- **Validation tool:** `tools/route_drive.sh` drives every `drive_routes` entry of the plan sidecar in real headless matches (Tiger I widest, Churchill
  longest): forward, reverse, reverse gear, longest hull, both lateral offsets, an **opposing pass of two Tigers** at the declared width, plus `pass_kr` (keep
  right as far as clear, reported outside the baseline); `--baseline` keeps the original 192-case set, `--aliases` maps a renamed route only when its
  endpoints and direction match (otherwise the case is listed as removed, never as a pass); `--endpoints-only` plans its own path on a hull-clearance grid
  (old-map comparison); `--break-all` (separate, non-replayable) drives with every breakable broken.
- **Result:** see the review README and `tools/maps/README.md` (final harness summary).

## Round 3 (2026-12-15): crushing, forests as trees, animated destruction, town

David ("ok go", 2026-12-15) on the next playable iteration: every visible tree on lanes_03 destructible (forests
included) with trunk-sized colliders and no invisible leftovers; hulls crush scenery by weight and impact speed;
destruction animated in view; a small French town with a market square in the centre. Decision record:
[ADR 0070](../decisions/0070-crushing-forest-trees-town-lanes03.md). Everything below is opt-in per map
(only lanes_03); every other map, fixture and pinned hash stays unchanged.

### Contract: map data (generator -> sim -> view)

**Trees** (lone, garden, orchard, belt **and forest**; the `forest` poly look disappears from lanes_03 inside the bounds):

```json
{"id": "tree_<group>_<n>", "kind": "box", "height": "high", "height_m": 9.0, "look": "tree",
 "center": [x, z], "size": [0.9, 0.9], "heading_deg": 0,
 "breakable": {"kind": "tree", "crush": "tree_large", "canopy_m": 5.5,
               "prop": "tree_oak", "scale": 0.92, "yaw_deg": 137.0, "group": "forest_w_12"}}
```

- `size` = the **trunk** box (collision with hulls): `tree_small` 0.5 m, `tree_large` 0.9 m (estimated, data).
- `breakable.canopy_m` = side of the axis-aligned **canopy square** centred on the trunk, up to `height_m`: it is
  what blocks **sight and shells** (a forest stays a sight and shell wall while its trees stand). Hull collision
  uses only the trunk.
- `crush` = a class of `rules/scenery.json` `crush.classes`; trees: `tree_small` | `tree_large`.
- `prop`, `scale`, `yaw_deg`: what the view draws (view-only, written by the generator so sim, minimap and view agree
  tree for tree; small trees use small props / scales, large trees big ones; a drawn tree is always a sim tree and
  vice versa).
- `group` (optional): the forest block / belt the tree belongs to; the map also gets a top-level
  `tree_groups: [{id, points}]` (outline of each forest block, AI hint only: never a collider, sight or shell
  blocker; the bots' steering may avoid a group outline, nothing else may read it as an obstacle).
- **Map edge:** the bounds stay the hard limit; forest beyond the bounds is a view-only backdrop (top-level
  `backdrop_forests: [{id, points}]`, polygons outside or on the bounds, drawn with the old forest fill, never read
  by the sim), so a crushed edge forest never shows void.

**Walls and fences:** `breakable.crush` on every breakable span: `fence` (fences), `wall_low` (`vk_wall_stone_low`),
`wall_brick` (`vk_wall_brick_high`, garden walls), `wall_reinforced` (`vk_wall_stone_high` and town walls).
**Houses, barns, ruins, town buildings:** no `crush` (solid to ramming; shells only, as before). Optional
`breakable.hp_mult` (landmarks: church, town hall) scales the kind's `hp`.

### Contract: rules (`data/rules/scenery.json`, all `estimated`) and tanks

```json
"crush": {
  "min_impact_mps": 2.0,
  "classes": {
    "fence":           {"min_weight_t": 0,  "break_momentum": 0,   "keep": 0.97},
    "tree_small":      {"min_weight_t": 0,  "break_momentum": 0,   "keep": 0.92},
    "tree_large":      {"min_weight_t": 20, "break_momentum": 180, "chip_momentum": 60,  "chip_max_frac": 0.5, "keep_min": 0.35, "keep_max": 0.85},
    "wall_low":        {"min_weight_t": 20, "break_momentum": 220, "chip_momentum": 80,  "chip_max_frac": 0.6, "keep_min": 0.30, "keep_max": 0.70},
    "wall_brick":      {"min_weight_t": 20, "break_momentum": 380, "chip_momentum": 120, "chip_max_frac": 0.6, "keep_min": 0.25, "keep_max": 0.65},
    "wall_reinforced": {"min_weight_t": 38, "break_momentum": 400, "chip_momentum": 180, "chip_max_frac": 0.6, "keep_min": 0.20, "keep_max": 0.55}
  }
}
```

- **Weight:** `mobility.weight_t` on every tank (game value, first guess = the researched `historical.weight_t`,
  `estimated`); a hull step may set `mobility.weight_t` (absolute) and the composed `TankDef.weight_t` follows the
  current hull, items included.
- **Impact:** momentum `M = weight_t x v_n x (1 + crush)` where `v_n` = the hull's speed component into the
  obstacle at the **first tick of a contact** (not in contact the tick before) and `crush` = the tank's crush stat.
  `v_n < min_impact_mps` or `weight_t < min_weight_t`: solid, no damage (pushed and slowed as any obstacle).
  `M >= break_momentum`: breaks, the hull drives on with `speed x keep` (`keep` lerps `keep_min` -> `keep_max` as
  `M` goes from `break_momentum` to 2 x it; the crush stat reduces the loss: `1 - (1 - keep) x (1 - crush_keep)`).
  `chip_momentum <= M < break_momentum`: the obstacle loses `hp x chip_max_frac x (M - chip) / (break - chip)` of its **shared** hit points
  (shells and rams add up; follow-up: a near-break ram takes `chip_max_frac`, about half, a slow bump barely scratches) and the hull is stopped as by any obstacle; `M < chip`: nothing. Resting or grinding
  contact never deals damage (fresh contacts only). `break_momentum` 0 = yields to any hull (fences, small trees),
  `keep` fixed. **Tanks never lose hit points from ramming scenery.**
- **Dozer blade:** item `dozer_blade` in `data/items.json` (`kind: stat`, stats `crush` (pct on momentum) and
  `crush_keep` (pct of the speed loss removed), a small `speed` penalty); shop, inventory, def key and hash as every
  stat item.
- **Wave vehicles:** break `tree_small`, `tree_large` and `fence` on contact as before (no momentum rule), never
  walls; the generator keeps trees off the wave paths.
- **Bots:** a bot's steering treats the obstacles its own tank breaks at cruising speed as passable, the rest as
  solid; forest groups are avoided by their outline (`tree_groups`) as before.

### Contract: events (sim -> view)

- Audio cue names (`data/view/audio.json`, files `assets/audio/scenery/<cue>_<n>.wav`): `scenery_tree_crack`
  (ram / contact), `scenery_tree_fall`, `scenery_tree_shell`, `scenery_shrub`, `scenery_fence`, `scenery_wall_stone`,
  `scenery_wall_brick`, `scenery_house_collapse`, `scenery_barn_collapse`, `scenery_ram_thud` (solid bump / chip),
  `scenery_debris`.
- `scenery_broken` (existing) gains `crush` (class or ""), `impact_mps` (rams / contacts, else 0) and
  `speed_keep` (rams, else 1); `cause` `"ram"` for a momentum break, `"contact"` for a yield (fence, small tree,
  wave vehicle), `"shell"`, `"debug"`.
- `scenery_damaged` (new) `{id, kind, crush, cause: "shell" | "ram", by, by_unit?, hp_frac (left, 0-1), point: [x, z],
  dir_deg, impact_mps}`: damage that did not break the obstacle.
- `collision` (existing, tank vs obstacle) gains `impact_mps` (the view's bump feedback).

### Contract: performance

- No per-tick work over all trees / all obstacles: collision, shells, vision, `unit_hull_clear`, bot probes and the
  view's fog / minimap / preview cull use a spatial index; a tree break costs O(local), never a rebuild of every
  obstacle cache (the house break may keep the version bump).
- View: pooled, bounded animations (`world.json map.scenery.anim`), offscreen breaks skip to the end state, debris
  is transient and never blocks.

### Contract: town (generator <-> modeller, footprints in metres, ADR 0069 conventions)

Prefix `vt_`, glbs in `assets/models/world/town/`, builders in `assets/source/world/town/`, merged into
`data/view/village_kit.json` by `build_manifest.py`. Breakable buildings ship `_broken_xn` / `_broken_xp` with a
`remnant_box` per side (gable-end ruin strip, `rd` 3-4 m; the church keeps its **tower end** standing).

| id | W x D x H (ridge / top) | notes |
|---|---|---|
| `vt_church` | 30 x 13 x 13 (tower 7 x 7 x 28 at -X) | landmark; `_broken_xn` = tower + gable remnant (rd 8, rh 20) |
| `vt_town_hall` | 18 x 11 x 12 | mairie, clock / flag on the facade |
| `vt_shop_a`, `vt_shop_b` | 9 x 8 x 9.5 | terraced, shopfront + awning on +Z, upper floor |
| `vt_workshop` | 12 x 9 x 6.5 | forge / garage, big doors |
| `vt_market_stall`, `vt_fountain`, `vt_bench`, `vt_lamp` | decor (`blocks: none`) | edges of the square only |

The market square (about 40 x 40 m, cobbled, reserved for a future neutral objective, **no objective rules now**)
stays open in its middle.

### As built round 3: view (2026-12-15, coder B)

Files: `game/view/scenery_view.gd` (animations), `scenery_anim.gd` (timeline + curves), `scenery_debris.gd` (bounded transient pool), `settled_pool.gd` (permanent stumps and lying trees), `world_kit_view.gd` (keep / restore hide), `kit_plan.gd`
(tree draw data, backdrop forests), `map_view.gd`, `fx_view.gd` (bounded dust, ram shake), `fog_view.gd` + `fog_shape_cache.gd`, `game/ui/minimap.gd`, `game/ui/preview_cull.gd`,
`tank_view.gd` + `tank_motion.gd` (kick, rumble, dozer blade), `game/audio/scenery_audio.gd` + `duel_audio.gd`, `game/duel/duel.gd` (glue); data `world.json map.scenery.anim`,
`effects.json` (`scenery_break.*`, `scenery_budget`, `shake.scenery_*`), `audio.json` (`scenery_*` cues, `scenery`), `models.json` (`motion.kick_* / rumble_*`, `dozer_blade`); tools
`tools/scenery_anim_look.gd`; tests `tests/unit/test_scenery_anim.gd` (62).

- **Play or settle.** `SceneryView.break_obstacle(d, animate)` plays the break when `anim_enabled` (the duel sets it from `anim.enabled`), the pool has room (`anim.max_active` 24, a wall or house may use `reserve_big` 6 more) and
  `anim_gate(pos)` says the spot is on screen **and** seen (the duel: camera frustum + 6 m margin, `SightView.point_seen`). Otherwise (offscreen, fog, over budget, `--break-scenery`, a
  plain view / test) the **settled state** is stood at once. An animation ends in exactly the pose of the instant path (test). `stats` counts played / unseen / budget.
  Nothing feeds back to the sim; no runtime rng (variation = hash of the obstacle id and `dir_deg`).
- **Trees.** The standing tree's own glb parts are moved by `tree_xf` (rotation about the foot along `dir_deg`, hinge `fall x UP`): `fall_frac` = `(p / land)^ease_pow` ease-in to the landing
  at `land_frac` (0.78), then two damped bounces (0.07); duration 0.9-1.6 s by scale; ram x0.7 (falls along the hull direction, faster), shell x0.85 with a kick off the stump, a 1.4 m
  snapped stump and splinters; the crown flattens (`squash`) and each part is lowered onto the ground over the last part of the fall; leaves burst from the crown at the landing, a few
  shake loose from a ram at once. A **small tree** (`crush == tree_small` or scale < `shrub.scale_below`) bends flat in 0.45 s. Partial damage (`scenery_damaged`): the drawn tree is
  hidden (`WorldKitView.hide_obstacle(id, keep)`), a stand-in shakes and leans a few degrees (damped sine, 0.7 s), then `restore_obstacle` shows the tree again; a break during a shake
  cancels it.
- **Settled trees and stumps = `SettledPool`** (`settled_pool.gd`). A falling tree is stand-in nodes (`Puppets/Fall_<id>`) only while it falls; at the landing (or at once for a break that is
  not played) every part is **one slot** of a MultiMesh chunk keyed by (prop|part, 120 m cell) and the nodes are freed; the stump is two slots (`stump`, `stump_cut`) from the first frame.
  A chunk holds 32, 64, 128, then 256 slots (a new one when the last is full), `visible_instance_count` hides the unused ones, `custom_aabb` is the cell's box; adding is O(1) (one
  `set_instance_transform`), a CPU copy of each transform is kept (a headless run cannot read a MultiMesh back; tests use `entries()` / `transforms_of`). **No cap**: settled trees are
  bounded by the map's tree count (a few thousand; memory about 200 bytes each), so no old fallen tree ever vanishes. The kit-off greybox tree still lies in its own nodes (stump in the pool).
- **Fences** tip their tiles (staggered, `tip_deg`, squash) while planks fly; **walls** collapse tile by tile (tilt toward the hit, slide, sink into the `*_broken` rubble tile that is there
  from the first frame), chunks fly, dust at both ends of a long span; **houses / barns**: the intact body is a stand-in, the settled gable ruin is hidden until `swap_frac` (0.5) while
  three dust plumes rise; parts named `roof*` cave in (drop + tilt about the ridge axis), parts named `beam*` fold down about their foot toward the middle, every other part sinks and
  squashes into the ruin (with authored roof / beam nodes the body only settles to `body_squash_named` 0.8; `swap_frac` 0.4: the settled ruin then **rises** from `ruin_rise_from` 0.5 to full height over `ruin_rise_s` while the squashed body is hidden 0.15 s later, under the plumes, so there is no pop); **a glb without named parts** (every `vk_` house today) takes the generic path plus `slabs` roof pieces falling in. Greybox (kit off) settles at once.
- **Authored roof / beam nodes (town kit, village houses).** The manifest's `anim_nodes` (`{node: {anim roof|beam, hinge_axis x|z|none, inward, pivot}}`, kept by `VillageKit.normalise` and
  exposed as `kit.village_kit.anim_nodes[prop]`) drive the cave-in: a roof slope folds `roof_fold_deg` (55) about its hinge (the node's own origin) with the sign that sends its far edge
  down toward `inward`; a `none` hinge (spire, lantern, chimney) drops `roof_drop_none_frac` and tilts `chimney_tilt_deg` the way the hit went; a beam folds `beam_deg` about its foot toward
  the middle. A node without manifest data falls back to the generic roof / beam motion. The town glbs load from their per-asset manifest `glb` paths (`world/town/`; the manifest `dir`
  is ignored for them).
- **Draw calls of animated buildings.** `KitProp.static_parts()`: a building with `roof*` / `beam*` parts next to `Body` (one material) is drawn **intact as one merged mesh**
  (`SurfaceTool.append_from`), so its MultiMesh batch is one group per cell as before and `hide_obstacle` hides one instance; the separate parts (`parts`, what `spawn_prop` uses) exist
  only as the stand-ins of a playing break. Props with several materials (trees) keep their parts.
- **Trees vs the sim box.** `height_m` = 10 x scale and the kit trees are 10 m, so the drawn height equals the sim box for every tree (`test_world_kit`: prop and scale are the data's,
  `prop.height x scale` within 5 cm of `height_m`).
- **Critic round 1 (view).** (1) *Cleared forest paths read as open ground:* a tree rammed by a hull (`cause` ram / contact with the event's `point` = the hull's position) falls
  `tree.deflect_min_deg` .. `deflect_max_deg` (30-60, hash of the id) toward the side of the line of travel the trunk stands on (a head-on strike picks a side by hash), never along the
  hull line; a shell keeps its direction. Every lying crown is flattened to at most `tree.lying_max_h_m` (1.5 m; the cap is applied per part to the world-y squash), and a lying tree is
  `lying_lighten` 1.18 x lighter and `lying_desaturate` 0.25 less saturated (new `lighten` / `desaturate` uniforms of `prop_textured.gdshader`; the settled pool uses
  `WorldKitView.lying_material`, the falling stand-in an own copy whose parameters follow the fall, so there is no colour pop). (2) *Fences:* the settled boards (the fence's own prop,
  not the old tan `fence_wood_low`) stay hidden until every picket has tipped; the pickets then sink `fence.sink_m` over `sink_s` instead of being squashed away; splinters are the
  fence's sampled wood colour and fly within `splinter_spread_rad` (0.35) of the ram direction. (3) *Debris colours* come from the material they broke from:
  `KitProp.sample_colour(top_only)` averages the albedo atlas under the prop's faces (up-facing upper faces = the roof for slabs), varied by `debris.colour_var`; a brick wall's rubble
  tile has its own tint (`village_kit_defaults.broken_tile_tint_by_prop`). (4) *Houses:* roofs and beams reach their fold before the swap (`house.roof_lead_frac`), a roof that is part of
  the body (no authored nodes) starts to cave in at once (ease-out) and its slabs take the sampled roof colour. (5) Numbers moved to data: `anim.fog_reach_default_m`, `gate_margin_m`,
  `gate_height_m`, `scenery_budget.size_min` / `size_max`; `TankView` reads `models.json motion` without defaults (a greybox tank has none and does not rock).
- **Pools.** `SceneryDebris`: one MultiMesh per piece kind (planks, chunks, leaves, slabs), fixed capacity (`max_debris` 96, a quarter of it slabs, `max_leaves` 160), three draw calls in all,
  an emit on a full pool is refused, life capped by `debris.max_life_s` (2.8 s), pieces bounce, rest, then sink; never a collider. FxView dust is budgeted too (`scenery_budget`:
  10 bursts / s, 14 alive). 30 trees in one tick: 24 animate, the rest settle at once (test).
- **Signals.** `SceneryView.dust(kind, at, size)` (timed to the animation: landing, collapse) -> `FxView.scenery_dust`; `SceneryView.cue(cue, at, delay_s, gain_db, pitch)` ->
  `DuelAudio.scenery_cue`. The ram shake of the player's camera is `FxView` from `scenery_broken` / `scenery_damaged` with `cause ram` and `by` = the player (`shake.scenery_ram_*`).
- **Sound.** Cues `scenery_<name>` (`audio.json`, files `assets/audio/scenery/<cue>_<1..3>.wav`; a missing file is skipped silently): crack now (ram pitch 0.92-1.02, contact 1.02-1.12,
  shell -> `tree_shell`, small tree -> `shrub`), `tree_fall` delayed to the landing, `fence`, `wall_stone` / `wall_brick` (`crush == wall_brick` or a brick prop), `house_collapse` /
  `barn_collapse` at 0.2 of the collapse, `debris` later, `ram_thud` from a `collision` event with `impact_mps >= scenery.thud_min_mps` (louder per m/s). `SceneryAudio` is the voice
  budget: per 0.2 s window at most 2 voices of one cue and 5 in all, the nearest to the listener first, 12 alive, repeats within 4 m / 0.25 s dropped, queue 48.
- **Hull feel.** `TankView.kick(pitch_deg, roll_deg)` sets a spring (`TankMotion.kick_step`, stiffness 220, damping 9; `kick_velocity` gives the start speed for the wanted peak): a ram
  (`scenery_broken` / `_damaged` with cause ram, by the tank) rocks it nose-up by `impact_mps x 0.35` deg (max 3), a hard `collision` dips it. `SceneryView.rumble_at(pos)` (fresh
  wall / fence / house rubble, 8 s, 48 entries) drives `TankView.rumble` for a hull moving >= 1 m/s over it.
- **Trees from data.** `KitPlan.overrides(raw)` reads `breakable.prop / scale / yaw_deg / canopy_m / crush` of the tree obstacles (`Overrides.trees`); `plan` draws that prop at that
  scale and yaw (`yaw_deg` about +Y), the greybox cones take the scale; a tree without the keys keeps the old hashes. `backdrop_forests` -> `Overrides.backdrop` (ConvexPoly
  `forest` obstacles that are never in the sim) -> `ForestPlan` items. MultiMesh batching per prop / part / 120 m cell is unchanged; a break is O(1) per instance.
- **O(local) per break (round-3 sim integration).** A crush tree stays in `map.obstacles` with `ob.broken` set (`map.tree_break_log`, no `version` / `break_log` change; walls, fences, houses
  and trees without a class still leave the list). The view never needs the list for a tree: events carry the id and `SceneryView` keeps its own `_defs` (`obstacle_by_id` is null for a
  broken tree); everything that walks the list skips `ob.broken` (minimap static layer and woods layer, preview cull, debug break). Minimap: trees are one texture layer (per-pixel counts;
  a break takes one dot off, one upload per frame; wall / house redraw the static layer, fence nothing). Fog: `FogView.scenery_changed(at, reach)` marks only the shapes whose sight circle
  reaches the obstacle (`FogShapeCache.invalidate_near`), and the lit-blocker test reads the sight polygons near each viewer (`Vision.sight_polys_in`, the sim's index) instead of all
  `high_polys()`. PreviewCull keeps its own 24 m grid over **collision box + canopy square** (`ObstacleDef.sight()`; a canopy stops shells), skips flagged trees at query time (no
  maintenance per tree break) and replays `MapDef.break_log` for walls / houses (no rebuild; a rebuild only when the list and the log disagree).
- **Fog on thousands of canopies (perf blocker fix).** The first round-3 build spent 52-74 ms a frame in `ring_fog` on the real GPU (main 7 ms): every mask update tested every sight polygon near
  *any* viewer against *every* viewer's shape (33 ms per update on the real map, ~1500 canopies x 25 viewers), and each lit blocker was a `Polygon2D` node. Now (`tools/fog_profile.gd`
  measures it on a real bot match, 16.5 -> 3.2 ms a frame headless): (1) **per-viewer lit sets**, `FogShapeCache.lit_of`, made when a viewer's shape is cast and kept until it is cast again
  (a tree break marks only the shapes whose circle reaches it via `invalidate_near`, so only those make their set again; test); the union (`lit_union`) is rebuilt only when `lit_version`
  moved. (2) **One mesh** for all lit blockers (`FogView._rebuild_lit_mesh`: fan triangles of the grown polygons, grown polygons memoised per obstacle; one `MeshInstance2D`, no node per
  canopy). (3) **Off-screen viewers are not cast again**: `FogView.view_rect_provider` (the duel passes the ground box of the screen corners) and `fog.json cull_margin_m`; a viewer with a
  shape whose sight circle misses the box keeps its last shape (drawn moved along with it) and is cast first when the camera comes near; the own tank and viewers without a shape are always
  cast.
  (4) **`FogCaster`** (`game/view/fog_caster.gd`): the sim's cast adds 8 rays per blocker in the circle and nearly all canopies of a forest are hidden behind nearer ones, so a shape cost 4-14 ms.
  Before the cast, blockers hidden behind nearer ones in every direction they span are dropped (occluder coverage from inscribed circles in 2 degree bins, a hidden polygon tested by its
  bounding circle: never drops one that could be hit first; nothing is cast through it when the viewer stands in or beside a blocker); the sim's `VisionShape` runs unchanged on a private
  `MatchState` whose map answers with the thinned list (`FogMap`), the real state is never touched. `tests/unit/test_fog_caster.gd` (7): hidden / partly hidden / overlapping cases, order,
  and the thinned shape against the sim's on the real map (outline identical on sample points). (5) `fog.json`: `update_hz` 20 -> 12, `shape_budget` 3 -> 2 (the one visible trade; the
  mask refreshes 12 x a second). Result on the real GPU A/B (perf.md "After the fog fix"): ring_fog 3.0 ms/frame = main (3.1), fps 73.5 = 72.5, 1 % low equal. `FogView.phase_us` times the phases of an update (`viewers`, `shapes`, `shift`, `lit_query`, `lit_nodes`). Real-GPU A/B: `review/island_town_crushing_2026-12-15/checks/perf.md`.
- **Real-sim check.** `tools/scenery_real_check.gd` (headless, `-- --map=<converted lanes_03>`; `--render` adds the strip `13_ram_line_real.png`) swaps the converted map into a temporary
  data dir, steps a real match (a Tiger rams a tree line, a Stuart meets a large tree), feeds the sim's events through the same handlers as the duel (SceneryView, minimap, cull, dust,
  hull kick) and compares view and sim tree for tree (standing drawn = standing in the sim, 4 pool slots per broken tree, no static minimap redraw, no cull rebuild, `map.version` 0).
- **Dozer blade.** `TankView.set_dozer_blade(on)` hangs `vt_dozer_blade.glb` on the model, scaled to the hull width, at the nose; skipped silently until the glb exists; the duel sets it
  from `econ.slot_item` in match mode.
- **Review tool.** `tools/scenery_anim_look.gd` (frame strips, `--movie=<case>` frames for ffmpeg): `tree_ram, tree_shell, tree_small, fence, wall_stone, wall_brick, house, barn, mass,
  line`; output in `review/island_town_crushing_2026-12-15/anim/`.

### As built round 3: sim (2026-12-15, coder A)

Files: `sim/world/obstacle_index.gd` (new, `ObstacleIndex`), `crush_class.gd` (new, `CrushClass`), `scenery.gd` (crush rule, events), `scenery_rules.gd`, `collision.gd`, `map_def.gd`,
`obstacle_def.gd`, `vision.gd`, `vision_shape.gd`, `sim/combat/shells.gd`, `sim/ai/bot_nav.gd`, `duel_bot.gd`, `sim/tank/stat_mods.gd`, `tank_def.gd`, `sim/core/match_state.gd`,
`sim/data/data_db.gd`; data `rules/scenery.json` (`crush`), `items.json` (`dozer_blade`, caps), `tanks/*/*.json` (`mobility.weight_t`); tests `tests/sim/test_crush.gd`,
`test_crush_perf.gd`, `test_crush_pins.gd`, `tests/unit/test_crush_data.gd`, round-3 section of `test_data_scenery.gd`. Schemas: [data/README](../../data/README.md#rulessceneryjson-and-obstacle-breakable-destructible-scenery).

- **Spatial index** (`MapDef.obstacle_index()`, built on the first query from the standing obstacles, kept in step with every break; 8 m cells, cells hold order keys in map order). Two
  layers: the **collision layer** by `ObstacleDef.poly` (the 0.5 / 0.9 m trunk of a tree) and the **sight layer** by `ObstacleDef.sight()` (the canopy square of a tree, else `poly`) for
  the `high` ones. Queries return each obstacle once **in map order** (so the collision pushes and the first-hit tie of a shell are those of a scan of the list):
  `MapDef.obstacles_near(lo, hi)`, `sight_blockers_near(lo, hi)`, `sight_polys_near(lo, hi)`, `sight_polys_along(a, b)`. Used by: tank collision (`Collision._near_obstacles`), wave
  vehicles (`unit_hull_clear`, `_units_touch_trees`), shells (`Shells.sweep`), vision (`Vision._lines_clear`, `_blocked_line`, `_blocked_skip`, `sight_polys_in`),
  `VisionShape._shape_at` / `lit_blockers`, the bots' flat-shot test. The order keys are the index's own (`ObstacleIndex.order_of`), so a second `MapDef` that holds some of the same
  `ObstacleDef`s (the HUD's cut-down preview map) never disturbs the first. The old `contact_trees()` / `contact_tree_grid()` are gone.
- **Tree breaks.** A tree with a crush class is **flagged, not removed**: `MapDef.break_tree(tree)` sets `ObstacleDef.broken`, drops it from both index layers and appends it to
  `MapDef.tree_break_log` (the counter is its size); `map.obstacles`, its indices and `map.version` do not change and **no cache of all the obstacles is rebuilt**: the spatial index and the
  id map drop the tree, and the cached `high_obstacles()` / `high_bounds()` / `high_polys()` lists follow in place (a native `find` + `remove_at`, no walk over the obstacles).
  `MapDef.cache_builds` counts every build of such a cache (bounds, high lists, index, id map): a tree break never raises it (`test_crush_perf.gd`: a 57 t tank crushing 60-120 trees in a 3v3
  bot match, `Vision.high_polys()` asked every tick, 0 builds, also on coder C's converted lanes_03 when a copy is at hand). `obstacle_bounds()` stays the start-up list (broken trunks included;
  only the start jitter reads it). Audit of the per-tick sim callers: collision, `unit_hull_clear`, shells, vision, `VisionShape`, the preview and the wave brain use the index; `BotNav.refresh`
  follows `tree_break_log` by count (O(new breaks)); `DuelBot._collect_high` and `obstacle_by_id` rebuild only on a `version` change (a house or wall). A viewer follows with `for k in range(seen, map.tree_break_log.size())`. Everything that iterates `map.obstacles` must skip `ob.broken`. Walls, fences, houses and a
  tree **without** a class break as in round 2 (removed from the list, `version` + `break_log`; the index follows in place; a house's remnants take its keys).
- **Crush rule** (`Scenery.resolve_ram`, called by `Collision._tank_vs_obstacles` for an obstacle with a momentum class, only when the contact key is neither in `previous` nor in `now`:
  the first tick of a contact). `v_n` = `Scenery.approach_speed` = the signed speed along the heading projected on the push normal (reversing counts). `M = weight_t x v_n x (1 + crush)`.
  Solid (pushed, a `collision` event as any obstacle, slowed by `speed_keep_mult` **scaled by how head-on the contact is**: `speed x (1 - (1 - speed_keep_mult) x v_n / |speed|)`, so a hull whose
  flank grazes a trunk is pushed aside at full speed and only a ram into it is stopped) when `v_n < min_impact_mps` or `weight_t < min_weight_t` or `M < chip_momentum`; `chip <= M < break`: hit points
  `-= hp x hp_mult x chip_max_frac x (M - chip) / (break - chip)` (`scenery_damaged`; exactly at `chip` it is zero and sends nothing; then solid; when that reaches 0 the obstacle breaks like a ram at the end of the phase); `M >= break`: the hull is not pushed,
  `speed x keep` (`keep` lerps `keep_min -> keep_max` over `break .. 2 x break`, then `1 - (1 - keep) x (1 - crush_keep)`), the obstacle is noted and broken at the end of the collision phase
  (cause `ram`). Classes with `break_momentum` 0 (`tree_small`, `fence`) are `contact_break`: any overlap breaks them (cause `contact`), `speed x keep` once; no minimum speed or weight.
  A tree without a class: round 2 (no speed loss, `speed_keep` 1). Tanks never lose hit points. A tank without `weight_t` (0) is solid to every momentum class.
- **Events.** `scenery_broken` gains `crush` ("" without a class), `impact_mps` (rams and contacts of a tank, else 0), `speed_keep` (the factor applied, else 1); `scenery_damaged
  {id, kind, crush, cause "shell" | "ram", by, by_unit?, hp_frac, point, dir_deg, impact_mps}` is sent for every damage that did not break (a shell on a wall or house too); `collision`
  (tank vs obstacle) gains `impact_mps` (the approach speed before the slowdown). `hp_mult` scales the kind's `hp` for rams and shells alike.
- **Wave vehicles:** `ObstacleDef.unit_break` (every tree and fence whatever its class; a wall never) is let into by `unit_hull_clear` and broken on contact (cause `contact`, `by` -1).
- **Hash:** `MatchState.scenery_touched` (ids whose hit points or broken flag ever changed) is all the state hash looks at, sorted by id; an intact map hashes like one without scenery (the
  round-2 hash of lanes_03 changed with it, no other map). `Scenery.setup` still fills `scenery_hp` for every breakable (6000 entries, once per match).
- **Bots** (`BotNav.new(map, profile, def, cruise_frac, open_frac)`; `DuelBot` passes its tank and `rules/scenery.json crush.bot_cruise_frac` 0.6 and `bot_forest_open_frac` 0.25, both
  estimated). **Lone / garden / belt trees, walls** (and trees whose `group` has no `tree_groups` outline): **passable** (no entry, no cover, no detour corner) when the obstacle yields to any
  hull, or when `weight_t >= min_weight_t` and `weight_t x (cruise_frac x max_fwd) x (1 + crush) >= break_momentum`; else a solid entry (a large lone tree for a light bot, so it steers
  round). **Forest groups** (trees with a `group` that `map.tree_groups` outlines) are never entries themselves and **never planned through, whatever the tank could crush**: the outline
  (convex pieces, concave ones split by `Geometry2D.decompose_polygon_in_convex`) is a steering obstacle for every bot while at least `bot_forest_open_frac` (25 %) of the group's trees
  stand; `refresh()` counts the group down from `tree_break_log` and drops the pieces when fewer stand (a trampled clearing is open ground), returning true only on a `version` change.
  **A bot inside a forest** (`BotNav.forest_at(p)`, e.g. pushed or chasing): its own forest's outline is no wall for `first_block`, `probe` and `probe3`, and `detour` returns the nearest
  point of the outline, pushed out by the corner margin, so it drives out (crushing what its tank can; a light tank in a dense lattice can still be wedged: the stuck detector's job).
  `DuelBot._high` (cover, drive lines) leaves out every breakable tree. Bots never ram on purpose; wave movement is unchanged.
- **Feel (follow-up, scripted in `test_crush_feel.gd` on the live data; 100 m of large trees, full throttle from 30 m):** `tree_large` `keep_max` 0.75 -> **0.85** (`keep` still lerps `keep_min` 0.35
  -> `keep_max` over `break .. 2 x break`; walls unchanged) and the graze rule above (a flank graze at v_n ~ 0 used to cost `x 0.3` and stalled a Tiger after four trees). Resulting average speeds
  in the forest: 5 m staggered lattice (jitter 1 m): Tiger 7.8 of 8.0 m/s, Panther 11.2 of 11.5, Pz IV 8.8 of 10.5, Stuart bounces at the first trunk (0 breaks); dense 3.5 m lattice (jitter 0.8 m):
  Tiger 6.9, Panther 9.3, Pz IV stops after ~3 m (needs a run-up for every tree), Stuart bounces. 0.8 would make the Tiger 5.3 m/s in the dense lattice if David wants heavies slower.
- **Numbers** (all in data, estimated): see `rules/scenery.json crush`; `dozer_blade` 350 gold, `crush` +0.5, `crush_keep` +0.5, `speed` -4 %, caps `crush` 1.0 / `crush_keep` 0.8 (absolute);
  `mobility.weight_t` = the historical weight on all 21 tanks (a hull step may set its own).
- **Perf** (headless, 3v3 `normal` bots, loaded 4-core machine, so only ratios mean something): `lanes_03` with 6039 tree obstacles (coder C's converted map) costs the same per tick as the
  round-2 map with forest polygons (4.6 vs 4.6 ms/tick quiet, 11.6 vs 12.4 under load 8); the synthetic 5250-tree `lanes_01` (`test_crush_perf.gd`) costs +10 % (2.21 -> 2.44 ms/tick); a Tiger
  through a 2400-tree lattice (3 m spacing) breaks 26 trees and drives 82 m in 20 s at 0.18 ms/tick.
- **Not done / open:** bots at cruise cannot tell a forest they could crush from one that stalls them (a Tiger in a dense lattice averages ~7 m/s after the 0.85 keep, a Pz IV stops); the
  numbers are first guesses. `BotNav` entries for lone large trees are linear lists (hundreds are fine; the converted lanes_03 groups its forests, so only lone trees count).

### As built round 3: map (2026-12-15, coder C)

Files: `tools/maps/lanes_03_trees.py` (new, forests / lone trees -> trunk obstacles, `tree_groups`, `backdrop_forests`), `lanes_03_town.py` (new, the town), `lanes_03_r2.py`
(town hook, round-3 checks, town routes, all-trees-broken stress state), `lanes_03.py` (`live_map`), `gen_maps.py` (`scale` keeps 0.01, writes the two new top-level keys),
`render_r3.py`, `tools/route_drive_lib.gd`, `assets/source/world/village/build_manifest.py` (merges `assets/source/world/town/manifest_part.json` when it exists), data
`data/maps/lanes_03.json`, `data/view/village_kit_ids.json` (+ the nine `vt_*` ids), plan sidecar + numbers, `assets/maps/splat/lanes_03.res`; details in the
[tools/maps README](../../tools/maps/README.md#lanes_03-round-3-as-built-forests-as-trees-crushing-data-the-market-town).

- **Trees:** no `forest` polygon is left; 5 838 tree obstacles = 4 877 large (trunk 0.9 m) + 961 small (0.5 m): 5 616 in forest blocks (group = block id, 23 outlines in
  `tree_groups`), 222 lone (belts, orchards, hedgerows, copses, garden trees). Positions are the old view layout (wall row + 5 m lattice), so a block reads as before; the
  canopy squares (`canopy_m` = the drawn crown) close it for sight and shells (random 15-30 m rays that start inside a block never leave it through the squares). Large trees
  scale 0.85-1.0, small 0.50-0.62, `height_m` = 10 m x scale. `backdrop_forests`: four 24 m strips beyond the bounds. Walls: 11 `wall_reinforced`, 2 `wall_brick`;
  fences 6 `fence`. 2.15 MB map file.
- **Town (layout round 2, `town_layout_r2`):** 24 breakable buildings (church hp x2, town hall x1.5, shops, a workshop, Normandy houses). The 60 x 40 m market square (centre (0, 16), own `square` paving) is framed on three sides by continuous building fronts (west: town hall + 2 shops; east: church + shop; south: workshop and shop either side of the middle street's mouth) with M along its north edge; Sc runs through it, nothing stands inside. **Conflict with the brief, resolved the smallest way:** a 40 x 40 m square with built fronts and street mouths of 8 m cannot sit beside the 28 m crossings (the cells between M, Sc and the outer crossings are 31-35 m wide), and rerouting Sc / the outer crossings would move route endpoints or merge crossings; so no corridor moved and the square straddles Sc (60 m wide so the south front stands either side of the 28 m mouth). Terraces wall to wall; low garden walls (`wall_low`) on plot lines between neighbours whose remnants face it, and `wall_low` spans in the villages' yards; streets cobbled over the whole clear corridor (no lawn in front of facades); the square paving is its own surface kind (details in the README). Forest trees keep 2.5 m of crown clearance from every objective ring.
**Kit:** the `vt_*` glbs and manifest entries exist (town kit round 1); `build_manifest.py` merges `assets/source/world/town/manifest_part.json` (assets keep their own `glb` / `broken` paths in `world/town/`; the manifest's `dir` stays the village one) and leaves `vt_dozer_blade` (`fit: attach`, a tank attachment) out because DataDB's `fit` schema has only stretch / scatter / tile. The remnant boxes come from the manifest (church tower end rd 8 / rh 20, shops rd 2.2 for a 6.5 m strip); the church box is 28 m high (the tower) because a remnant may not be higher than its house (the nave is 13 m).
- **Verification:** generator checks green (intact, broken, and broken with every forest tree gone: gate coverage, objectives, fairness 10 %); route harness: see the
  route summary in the task report / `tools/maps/README.md`.

#### Fix round (reviewer, 2026-12-16)

- **Chips are smaller at low momentum** (playtester: one 3.3 m/s Sherman bump took 65 % of a large tree): `chip_frac(M) = chip_max_frac x (M - chip) / (break - chip)` of the full hit points, `chip_max_frac` per
  class in `rules/scenery.json` (required for a momentum class, (0, 1], estimated: trees 0.5, walls 0.6). A ram at `chip` scratches nothing, one just under `break` takes `chip_max_frac` (two good rams break
  it), the Sherman's bump takes 17 % (`test_a_slow_bump_barely_scratches_and_a_near_break_ram_takes_about_half`).
- **Several hulls on one obstacle in one tick are order-free** (`Scenery._note` collects every hull's part; `Collision._tank_vs_obstacles` no longer skips a pending obstacle): each hull is tested with its **own**
  momentum; a hull that cannot break the obstacle alone is solid against it this tick even when another hull breaks it (and the other way round: in either id order), each breaker takes its own `keep` (once,
  also across the relaxation passes: `Scenery.passes_through`), chips add up on the shared hit points, the obstacle breaks if any hull breaks it or the hit points run out. The `scenery_broken` event names
  the hull with the highest momentum (ties: the lowest tank id; a tank before a unit) and lists the other hulls that took part (breakers and chippers) in `also: [{by, by_unit?, impact_mps, speed_keep, cause}]`.
  A yielding class or an unclassed tree gives every touching hull its keep (round 2: none) and the same `also`. `scenery_damaged` of a chip is sent when the hit points are not yet gone.
- **`BotNav.set_def(def)`** (called by `DuelBot._bind_def` when `me.def != _bound_def`: a crew pick, tier-up, hull step or item): updates weight, top speed and crush stat and rebuilds the entry lists from the
  standing obstacles when one of them changed (O(obstacles), once per def change); the cover and clear-spot caches are dropped.
- **`Scenery.flag_obstacle` / `flag_map`** hold the flag logic of `setup` (`crush_rule`, `contact_break`, `unit_break`); `tools/route_drive_lib.gd` calls `flag_map` on the maps it builds for clearance, so
  fences and small trees are no obstacles there again. Route drive on lanes_03 (this map, `design/proposals/maps/lanes_03.plan.json`): intact 328/328 pass, `--break-all` 328/328 pass.
- Nits: `break_obstacle` updates the id map in place (a wall or house break builds no cache); `Vision.unit_sees_point` lost its dead `high` parameter; `test_crush_perf.gd` asserts the `cache_builds`
  counter instead of wall-clock times (the times are printed only).

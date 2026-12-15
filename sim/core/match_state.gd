class_name MatchState
extends RefCounted
## All mutable state of one match. Callers (view, bots, tests) read it; only [Match] changes it.

var tick: int = 0
## The match's single random stream (seeded from the match seed; two draws per shot, plus one for a random start).
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Tanks by id (= seat index). Dead tanks stay in the array with `alive == false`.
var tanks: Array[TankState] = []
var shells: Array[ShellState] = []
var wrecks: Array[WreckState] = []
var map: MapDef = null
var next_shell_id: int = 0
## Collision pairs in contact at the end of the last tick (sorted keys), so `collision` events fire on contact begin.
var contacts: Array[String] = []
## Name of the start scenario in use (resolved when the start was `random`).
var start_name: String = ""
## Smoke clouds in the order they were made (ids ascending) and the next id.
var smokes: Array[SmokeArea] = []
var next_smoke_id: int = 0
## Setup switches (hashed): abilities usable at all; crew XP earned (the duel sandbox sets crew levels directly).
var abilities_enabled: bool = true
var crew_xp: bool = false
## Typed `data/abilities.json` (not state, not hashed): [Vision], [Gun] and [Shells] read the status numbers from it. Null
## in a hand-built state: no ability effects.
var ability_rules: AbilityRules = null
## Typed `data/crew.json` (not state, not hashed). Null in a hand-built state: no crew XP, offers or picks.
var crew_rules: CrewRules = null

# --- destructible scenery (design/specs/destructible_scenery.md, [Scenery]): all empty on a map without a `breakable` obstacle, then not hashed ---
## Typed `data/rules/scenery.json` (not state, not hashed); null when the map has nothing breakable.
var scenery_rules: SceneryRules = null
## Hit points left of every destructible obstacle by obstacle id (a broken one keeps its entry), and the ids that are broken. Hashed (sorted by id).
var scenery_hp: Dictionary = {}
var scenery_broken: Dictionary = {}
## The ids whose hit points or broken flag ever changed (shells, rams, breaks): the **only** obstacles the state hash looks at (the others are at their full hit points by
## construction), so hashing never walks thousands of untouched trees. Hashed through [member scenery_hp] / [member scenery_broken], sorted by id.
var scenery_touched: Dictionary = {}
## Scratch of the collision phase (always empty between ticks, not hashed): the trees a hull touched this tick, `{ob, by, dir_deg, point}` each.
var scenery_contacts: Array[Dictionary] = []

# --- match mode (Phase 3 match core, `MatchSetup.match_rules`): all of this is empty / unset otherwise and then not hashed ---
## True in match mode: waves, structures, depots, respawn, win condition.
var match_mode: bool = false
## Wave vehicles and structures (bunkers, pillboxes, HQs) in ascending id order; structures first (ids 0..), then the
## waves as they are spawned. Destroyed wave units leave the array after `wave_wreck_s`; structures stay.
var units: Array[UnitState] = []
var next_unit_id: int = 0
## The map's depots in objective order.
var depots: Array[DepotState] = []
## -1 while the match runs, else the winning team (0 / 1) once an HQ is destroyed, or [constant DRAW] when both HQs were destroyed
## in the same tick. [method Match.step] does nothing once it is >= 0 (check it when looping to a tick).
var winner: int = -1
## `winner` value of a draw (both HQs destroyed in the same tick).
const DRAW: int = 2
## Skirmish (ADR 0043, `match_rules.skirmish`): tank kills per team so far, and the kills the first team needs ([method MatchRules.kills_to_win]).
## Only hashed in a skirmish.
var kills: Array[int] = [0, 0]
var kill_target: int = 0
## Side per team (`germany` / `allies`): the side of the team's first seat, else the data default.
var team_sides: Array[String] = ["", ""]
## Per team: the number of the next wave to spawn (= waves spawned so far).
var next_wave: Array[int] = [0, 0]
## Typed `data/rules/match.json` and the unit defs by id (not state, not hashed; null / empty outside match mode).
var match_rules: MatchRules = null
var unit_defs: Dictionary = {}
## Typed `data/economy.json` + `items.json` (not state, not hashed): gold, shop, caps, items. Null outside match mode and when
## the data dir has no economy files; then no tank has an `econ`.
var economy: EconomyRules = null
## Walkable lane paths `[team][lane]` ([LanePath]; not state).
var lane_paths: Array = []
## Structure obstacle id -> unit id (not state).
var _structure_ids: Dictionary = {}
## Per team: the HQ unit (first registered; null = none) and the point of the team's `hq` objective (`Vector2.INF` = none). Caches of the
## setup, not state, not hashed: [Depots] reads the fountain centre every tick.
var _hq_units: Array[UnitState] = [null, null]
var hq_points: Array[Vector2] = [Vector2.INF, Vector2.INF]
## Per team: the fountain centre = the point of the team's own `repair` objective (its heal point, ADR 0055) when the map has one, else
## the HQ point (`Vector2.INF` = none); `heal_point_radii` = that objective's `radius_m`, 0.0 when the team has no heal point (its
## fountain is at the HQ with `fountain.radius_m`). Same kind of cache as `hq_points`: setup, not state, not hashed.
var fountain_points: Array[Vector2] = [Vector2.INF, Vector2.INF]
var heal_point_radii: Array[float] = [0.0, 0.0]
## Scratch of the bots (not state, not hashed, read by no rule, one per match): the per-tick team-view cache of the match bots ([BotViewCache]) and
## the bots' shared artillery decisions ([ArtyHunts]: which seats are bots, who hunts which gun). The latter is decision state the bots read from each
## other, still deterministic (written in the fixed bot call order); a rule never reads it.
var bot_scratch: Dictionary = {}


func hash_into(ctx: HashCtx) -> void:
	ctx.put_int(tick)
	ctx.put_int(rng.seed)
	ctx.put_int(rng.state)
	ctx.put_int(next_shell_id)
	ctx.put_string(start_name)
	ctx.put_int(next_smoke_id)
	ctx.put_bool(abilities_enabled)
	ctx.put_bool(crew_xp)
	ctx.put_int(smokes.size())
	for sm in smokes:
		sm.hash_into(ctx)
	ctx.put_int(tanks.size())
	for t in tanks:
		t.hash_into(ctx)
	ctx.put_int(shells.size())
	for s in shells:
		s.hash_into(ctx)
	ctx.put_int(wrecks.size())
	for w in wrecks:
		w.hash_into(ctx)
	ctx.put_int(contacts.size())
	for c in contacts:
		ctx.put_string(c)
	if not scenery_touched.is_empty():
		var ids: Array = scenery_touched.keys()
		ids.sort()
		ctx.put_int(ids.size())
		for id: String in ids:
			ctx.put_string(id)
			ctx.put_float(float(scenery_hp[id]))
			ctx.put_bool(scenery_broken.has(id))
	if match_mode:
		ctx.put_int(winner)
		ctx.put_int(next_unit_id)
		ctx.put_string(team_sides[0])
		ctx.put_string(team_sides[1])
		ctx.put_int(next_wave[0])
		ctx.put_int(next_wave[1])
		ctx.put_int(units.size())
		for u in units:
			u.hash_into(ctx)
		ctx.put_int(depots.size())
		for d in depots:
			d.hash_into(ctx)
		if match_rules != null and match_rules.skirmish:
			ctx.put_int(kills[0])
			ctx.put_int(kills[1])


## The unit with [param unit_id] (binary search over the sorted array), null when there is none (removed or never made).
func unit(unit_id: int) -> UnitState:
	var lo := 0
	var hi := units.size() - 1
	while lo <= hi:
		var mid := (lo + hi) >> 1
		var u := units[mid]
		if u.id == unit_id:
			return u
		if u.id < unit_id:
			lo = mid + 1
		else:
			hi = mid - 1
	return null


## Takes over the structure index of [param other] (a preview view of a state has its units but not the index, which the shell sweep
## reads to let a friendly structure's obstacle through).
func copy_structure_index(other: MatchState) -> void:
	_structure_ids = other._structure_ids


## The structure whose objective / obstacle id is [param obstacle_id] (null when the obstacle is no structure).
func structure_of_obstacle(obstacle_id: String) -> UnitState:
	if not _structure_ids.has(obstacle_id):
		return null
	return unit(int(_structure_ids[obstacle_id]))


## Registers [param u] (a structure) under its obstacle id; the setup calls it.
func register_structure(u: UnitState) -> void:
	_structure_ids[u.objective_id] = u.id
	if u.def.kind == UnitDef.KIND_HQ and u.team >= 0 and u.team < 2 and _hq_units[u.team] == null:
		_hq_units[u.team] = u


## The HQ unit of [param team], null when the map has none.
func hq_of(team: int) -> UnitState:
	if team >= 0 and team < 2 and _hq_units[team] != null:
		return _hq_units[team]
	for u in units:
		if u.team == team and u.def.kind == UnitDef.KIND_HQ:
			return u
	return null


## The depot with objective id [param depot_id], null when there is none.
func depot(depot_id: String) -> DepotState:
	for d in depots:
		if d.id == depot_id:
			return d
	return null

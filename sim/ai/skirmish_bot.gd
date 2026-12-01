class_name SkirmishBot
extends RefCounted
## Skirmish brain (ADR 0043; design/specs/ai_and_balance.md "Skirmish bots"): plays one seat of a skirmish (2v2, 3v3, ... on a small map, no
## lanes, no waves, no shop). It is the [DuelBot] with the minimum team behaviour on top, nothing else: the duel brain runs the whole fight
## (targeting, gunnery, angling, going behind cover to reload, retreat, abilities, crew picks) and this class sets five hooks of it:
## - **target**: the enemy tank the team sees ([BotViewCache]; what a player sees, ADR 0016) with the **lowest hp** in fire range, ties the
##   nearest, then the lowest id (`DuelBot.focus_lowest_hp`); no enemy in sight in range: the nearest one it has seen;
## - **spread**: the stand-off point at the target is moved sideways by an offset per team place ([method LanePath.slot_offset] times
##   `spread_m`), so the allies of a team do not all pick the very same spot; allied tanks and wrecks near it are moving obstacles the steering
##   rays go round (`DuelBot.set_soft_obstacles`);
## - **search**: with no enemy seen it walks the duel brain's search points (the enemy spawn places, then the map centre and its quarter
##   points), each bot starting at its own point (`DuelBot.set_search_index`), so the team fans out instead of idling or marching in file;
## - **keepout**: it neither searches toward nor parks within `spawn_keepout_m` of the places the enemy team spawns on (a bot that sat 8-16 m
##   from them killed the respawning player in seconds): the search points move to the edge of that zone on the map-centre side, a bot in the
##   zone with no target drives out ([method DuelBot.set_keepout]); a visible enemy is still shot at wherever the bot stands;
## - **respawn**: a tank that stood up again thinks at once.
## Friendly fire does not exist (ADR 0034): a shell passes allied tanks, so an ally on the line never blocks the shot and needs no check.
##
## Everything it reads is what the player sees (its own tank, the team's picture) and the public score; every output is the [TankCommand] a
## player would send. Numbers: `data/ai/skirmish.json`. Deterministic (the duel brain's stream, seeded from the match seed and the seat).
##
## [codeblock]
## var bots: Array[SkirmishBot] = []
## for seat in m.state.tanks.size():
##     bots.append(SkirmishBot.new(db, m, seat, "normal"))
## while m.state.winner < 0:
##     var cmds := {}
##     for b in bots:
##         cmds[b.seat_id] = b.command_for_tick(m)   # once per tick, BEFORE m.step
##     m.step(cmds)
## [/codeblock]

## Data problems (bad level / seat, not a skirmish); non-empty = neutral commands only.
var errors: PackedStringArray = PackedStringArray()
var seat_id: int = 0
## The role of its tank (`light`, `medium`, `heavy`, `td`, ...), for the name tag.
var role: String = ""
## Behaviour label for the debug overlay: `fight` (an enemy tank in sight within fire range), `advance` (searching), `dead`.
var mode: StringName = &"advance"
## The duel brain that runs the tank fight.
var duel: DuelBot = null
## Place in its team (tanks of the team with a lower id).
var slot: int = 0

var _cache: BotViewCache = null
var _team: int = 0
var _soft_range_m: float = 0.0
var _soft_margin_m: float = 0.0
var _soft_ticks: int = 1
var _next_soft: int = 0
var _was_dead: bool = true


func _init(db: DataDB, m: Match, p_seat_id: int, p_level: String, p_use_abilities: bool = true) -> void:
	seat_id = p_seat_id
	duel = DuelBot.new(db, m, p_seat_id, p_level)
	duel.use_abilities = p_use_abilities
	errors = duel.errors
	if not errors.is_empty():
		return
	var state := m.state
	if state.match_rules == null or not state.match_rules.skirmish:
		errors.append("skirmish bots need a skirmish match")
		return
	if not db.ai("skirmish").has("brain"):
		errors.append("data/ai/skirmish.json is missing")
		return
	var b: Dictionary = db.ai("skirmish")["brain"]
	var me := state.tanks[p_seat_id]
	_team = me.team
	role = str(me.def.role)
	for t in state.tanks:
		if t.team == _team and t.id < p_seat_id:
			slot += 1
	_cache = BotViewCache.of(state)
	_cache.configure(maxi(roundi(float(b["view_s"]) * float(m.rules.tick_hz)), 1), 1, float(b["view_jump_m"]))
	_soft_range_m = float(b["soft_range_m"])
	_soft_margin_m = float(b["soft_margin_m"])
	_soft_ticks = maxi(roundi(float(b["soft_s"]) * float(m.rules.tick_hz)), 1)
	duel.focus_lowest_hp = bool(b["focus_lowest"])
	duel.goal_side_m = LanePath.slot_offset(slot, float(b["spread_m"]))
	duel.view_cache = _cache
	duel.set_search_index(slot)
	var zones: Array[Vector2] = []   # the places the enemy team spawns and respawns on
	var starts: Variant = state.map.starts.get(state.start_name)
	if starts is Array:
		for e: Dictionary in starts:
			if int(e["team"]) != _team:
				zones.append(e["pos"])
	duel.set_keepout(zones, float(b["spawn_keepout_m"]))


## The command for the coming tick; call once per tick before `Match.step`.
func command_for_tick(m: Match) -> TankCommand:
	if not errors.is_empty():
		return TankCommand.new()
	var state := m.state
	var me := state.tanks[seat_id]
	if not me.alive:
		_was_dead = true
		mode = &"dead"
		return duel.command_for_tick(m)
	if _was_dead:   # a new life: think at once, steer round nothing stale
		_was_dead = false
		_next_soft = state.tick
		duel.wake(state.tick)
	_cache.sync(state)
	if state.tick >= _next_soft:
		_next_soft = state.tick + _soft_ticks
		_update_soft_obstacles(state, me)
	var cmd := duel.command_for_tick(m)
	mode = &"fight" if duel.has_tank_in_range() else &"advance"
	return cmd


## Times the hull got stuck and backed off.
func stuck_events() -> int:
	return duel.stuck_events() if duel != null else 0


## Allied tanks and wrecks within `soft_range_m` as circles (their bounding radius plus `soft_margin_m`) the steering goes round.
func _update_soft_obstacles(state: MatchState, me: TankState) -> void:
	var pos := PackedVector2Array()
	var rad := PackedFloat32Array()
	for t in state.tanks:
		if t.alive and t.team == _team and t.id != seat_id and t.pos.distance_to(me.pos) <= _soft_range_m:
			pos.append(t.pos)
			rad.append(t.def.bound_radius_m + _soft_margin_m)
	for w in state.wrecks:   # a wreck blocks the hulls too and is not in the duel brain's map knowledge
		if w.center.distance_to(me.pos) <= _soft_range_m:
			pos.append(w.center)
			rad.append(0.5 * Vector2(w.length_m, w.width_m).length() + _soft_margin_m)
	duel.set_soft_obstacles(pos, rad)

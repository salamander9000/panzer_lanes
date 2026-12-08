class_name MatchBot
extends RefCounted
## Match brain (roadmap 3.7; design/specs/ai_and_balance.md "Match brain"): plays one seat of a 5v5 match on a lanes map. It wraps a
## [DuelBot], which still runs the tank fight (targeting, gunnery, angling, retreat, abilities, crew picks), and adds what a player
## decides around it: which lane, where to stand behind the waves, when to go and heal, what to shoot besides tanks, which objective to
## take, what to buy. Every output is the [TankCommand] a player would send; every input is what a player sees (ADR 0016): its own tank,
## what its team sees ([BotViewCache]), the public match state (clock, depot owners and progress, structure HP, its own units) and its
## own gold and the shop's public queries.
##
## [codeblock]
## var bots: Array[MatchBot] = []
## for seat in m.state.tanks.size():
##     bots.append(MatchBot.new(db, m, seat, "normal"))
## while m.state.winner < 0:
##     var cmds := {}
##     for b in bots:
##         cmds[b.seat_id] = b.command_for_tick(m)   # once per tick, BEFORE m.step
##     m.step(cmds)
## [/codeblock]
##
## **Modes** (what it does now; `mode`, the ticks per mode in `mode_ticks`): `advance` (follow its lane behind its own wave front),
## `units` (the same, with a wave vehicle or structure in fire range), `fight` (an enemy tank in sight within `fight_m`: the duel brain
## drives), `capture` (take the enemy depot), `assault` (kill the enemy bunkers and the HQ once it can be damaged; also the siege order: a front pillbox that locks an enemy depot, lanes_03 v2), `gather` (a group siege on a front pillbox is forming: driving to / waiting at its staging point, [GateSiege]), `defend` (an own depot
## is being taken, or the own HQ lost hp), `recall` (going back to heal: to the fountain, at the HQ or the heal point behind it (ADR 0055); to an own depot only while depots heal, ADR 0052), `heal` (holding at the heal
## spot), `shop` (at the HQ buying), `trip` (on the way to the HQ for a planned purchase), `hunt` (driving to a revealed deployed enemy gun: the nearest light /
## medium bot, [ArtyHunts]), `evade` (leaving the spot an enemy artillery shell just hit, [BotArty]; the defend / objective / lane goals then keep out of
## the circle round it for a while), `dead`. Numbers: `data/ai/match.json`; the shop plan:
## `data/ai/builds.json` "shop" ([BotShopper]).
##
## Deterministic: no random draw of its own beyond the unit gunnery's aim error ([BotUnitGun], a stream seeded from the match seed and
## the seat); everything else is the state of the match and the data.

const ADVANCE := &"advance"
const FIGHT := &"fight"
const UNITS := &"units"
const CAPTURE := &"capture"
const ASSAULT := &"assault"
## Gathering at the staging point of a group siege on a front pillbox ([GateSiege], lanes_03 v2).
const GATHER := &"gather"
const DEFEND := &"defend"
const RECALL := &"recall"
const HEAL := &"heal"
const SHOP := &"shop"
## On the way to the HQ for a planned purchase (a deliberate shop trip, or a spawn visit before it arrived); `shop` is only at the HQ.
const TRIP := &"trip"
## Driving to a revealed deployed enemy gun (artillery, design/specs/artillery.md "Bots").
const HUNT := &"hunt"
## Leaving the spot an enemy artillery shell ended near the bot.
const EVADE := &"evade"
const DEAD := &"dead"
## `DuelBot.RETREAT`: the behaviour label a recall reports to the abilities.
const RETREAT := &"retreat"

## Seed offsets (distinct primes) of the unit gunnery's stream: structural (any odd mix does), the numbers carry no meaning.
const SEED_MUL: int = 1000003
const SEED_SEAT: int = 7919
const SEED_ADD: int = 8191

## Data problems (unknown level, bad seat, no match mode); non-empty = neutral commands only.
var errors: PackedStringArray = PackedStringArray()
var seat_id: int = 0
## The role the bot plays in its team (`data/ai/match.json`), e.g. `heavy`; follows a cap fallback of the shop plan.
var role: String = ""
## The lane index it plays on (`MatchState.lane_paths[team][lane]`); fixed at the start by its target role.
var lane: int = 0
## What the match brain does now: `advance` | `fight` | `units` | `capture` | `assault` | `gather` | `defend` | `recall` | `heal` | `shop` | `trip` | `hunt` | `evade` | `dead`.
var mode: StringName = ADVANCE
## Ticks spent per mode (metrics).
var mode_ticks: Dictionary = {}
## Shop commands sent (metrics).
var shop_sent: int = 0
## The duel brain that runs the tank fight.
var duel: DuelBot = null
## Set in a skirmish (`state.match_rules.skirmish`): the skirmish brain plays the seat and everything below stays unused.
var skirmish: SkirmishBot = null
## The unit gunnery (wave vehicles and structures).
var unit_gun: BotUnitGun = null
## The buying plan.
var shopper: BotShopper = null
## The role of its slot (what it grows into); `role` may differ after a cap fallback.
var target_role: String = ""
## Place in its team (tanks of the team with a lower id).
var slot: int = 0
## Recalls started, deliberate shop trips made, shop visits that ended (metrics).
var recalls: int = 0
var trips: int = 0
var visits: int = 0
## The goal the last think set (for tests and the debug overlay).
var goal: Vector2 = Vector2.ZERO
## Item uses commanded (repair kits).
var items_used: int = 0
## Times the stall rule sent it round via the lane path.
var stalls: int = 0
## Artillery reactions started: leaves (mode `evade`) and hunts (metrics).
var arty_leaves: int = 0
var arty_hunts: int = 0
## Optional timing hook for the perf tools (see [member Match.profiler]): `profiler.mark(&"b.<part>")` after each part of the think / post
## step. Null = off, no effect on the behaviour.
var profiler: Object = null:
	set(value):
		profiler = value
		if duel != null:
			duel.profiler = value

var _p: MatchProfile = null
var _cache: BotViewCache = null
var _rules: SimRules = null
var _team: int = 0
var _enemy: int = 1
var _path: LanePath = null
## Lateral offset (m) on its lane: so that the bots of one lane do not drive in one file.
var _lateral: float = 0.0
## Metres farther back along its lane than the first bot of the lane (so parked tanks do not touch).
var _stagger: float = 0.0
var _next_think: int = 0
var _was_dead: bool = true
var _last_fight_tick: int = -1000000
var _front: Array[float] = []
var _last_front: float = 0.0
var _hq_hp: int = -1
var _hq_alarm_until: int = -1
var _recall_on: bool = false
var _recall_block_until: int = -1
var _recall_arrive_tick: int = -1
var _visit_on: bool = false
var _visit_idle: int = 0
var _heal_blocked_since: int = -1   # tick since when the bot held in the heal ring without healing because of combat (B273); -1 = not
var _trip_on: bool = false
var _team_n: int = 1
var _stall_pos: Vector2 = Vector2.INF
var _stall_tick: int = 0
var _via_until: int = -1
var _via_goal: Vector2 = Vector2.ZERO
var _now: int = 0
var _strong: bool = false
var _push_open: bool = false
var _push_until: int = -1
var _own_alive: int = 0
var _enemy_alive: int = 0
## Think ticks (as match ticks) with no enemy tank seen within `siege_scan_m`; and whether the siege is on (see [method _update_siege]).
var _clear_ticks: int = 0
var _siege_on: bool = false
var _depot_info: Dictionary = {}
## Front pillboxes (map objectives with `gates`, lanes_03 v2): unit id -> {lane, s, dist} (the lane path of this bot's team nearest it, the path
## distance of that point, how far the pillbox stands from it); `_own_gates` = the ids of this team's, `_gate_hp` / `_gate_alarm_until` the last hp
## seen of each and the tick until which it counts as under attack.
var _gate_info: Dictionary = {}
var _own_gates: Array[int] = []
var _gate_hp: Dictionary = {}
var _gate_alarm_until: Dictionary = {}
var _hq_pos: Vector2 = Vector2.ZERO
var _enemy_hq_pos: Vector2 = Vector2.ZERO
var _spawn_pos: Vector2 = Vector2.ZERO
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Artillery (null when `arty_near_m` is off): the shell tracker / keep-out, the shared hunt choice, the leave and the hunt in progress.
var _arty: BotArty = null
## The team's group siege of the front pillboxes (shared by the bots of the match).
var _siege: GateSiege = null
var _hunts: ArtyHunts = null
var _leave_on: bool = false
var _leave_until: int = -1
var _leave_from: Vector2 = Vector2.ZERO
var _leave_goal: Vector2 = Vector2.ZERO
var _hunt_gun: int = -1
var _hunt_start: int = 0
var _hunt_pos: Vector2 = Vector2.ZERO


func _init(db: DataDB, m: Match, p_seat_id: int, p_level: String, p_use_abilities: bool = true) -> void:
	seat_id = p_seat_id
	if m.state.match_rules != null and m.state.match_rules.skirmish:   # ADR 0043: no lanes, waves or shop: the skirmish brain plays the seat
		skirmish = SkirmishBot.new(db, m, p_seat_id, p_level, p_use_abilities)
		duel = skirmish.duel
		errors = skirmish.errors
		role = skirmish.role
		lane = -1
		return
	duel = DuelBot.new(db, m, p_seat_id, p_level)
	duel.use_abilities = p_use_abilities
	errors = duel.errors
	if not errors.is_empty():
		return
	var state := m.state
	if not state.match_mode or state.economy == null or state.lane_paths.is_empty() or (state.lane_paths[state.tanks[p_seat_id].team] as Array).is_empty():
		errors.append("match bots need a match-mode match with an economy and lanes")
		return
	_rules = m.rules
	_p = MatchProfile.from_dict(db.ai("match"), p_level, m.rules.tick_hz)
	if not _p.valid:
		errors.append_array(_p.errors)
		return
	var me := state.tanks[p_seat_id]
	_team = me.team
	_enemy = 1 - _team
	_cache = BotViewCache.of(state)
	_cache.configure(_p.view_enemy_ticks, _p.view_unit_ticks, _p.view_jump_m)
	_assign_role_and_lane(state, me)
	shopper = BotShopper.new(db, _p, state.team_sides[_team], role)
	errors.append_array(shopper.errors)
	if not errors.is_empty():
		return
	_rng.seed = m.seed_value * SEED_MUL + p_seat_id * SEED_SEAT + SEED_ADD
	unit_gun = BotUnitGun.new(duel.profile, _p, _rng)
	duel.focus_lowest_hp = _p.focus_lowest
	duel.goal_side_m = _lateral * _p.engage_side_frac
	duel.view_cache = _cache
	_path = state.lane_paths[_team][lane]
	_last_front = _p.rally_s_m + _p.hold_back_m
	for k: StringName in [ADVANCE, FIGHT, UNITS, CAPTURE, ASSAULT, GATHER, DEFEND, RECALL, HEAL, SHOP, TRIP, HUNT, EVADE, DEAD]:
		mode_ticks[k] = 0
	_hunts = ArtyHunts.of(state)
	_hunts.register(p_seat_id)
	_siege = GateSiege.of(state)
	_siege.register(p_seat_id)
	if _p.arty_near_m > 0.0:
		_arty = BotArty.new(_p, _team)
	_find_places(state, me)
	goal = me.pos
	_next_think = state.tick + (p_seat_id % _p.think_ticks)


## The command for the coming tick; call once per tick before `Match.step`.
func command_for_tick(m: Match) -> TankCommand:
	if not errors.is_empty():
		return TankCommand.new()
	if skirmish != null:
		var skirmish_cmd := skirmish.command_for_tick(m)
		mode = skirmish.mode
		return skirmish_cmd
	var state := m.state
	var me := state.tanks[seat_id]
	var tick := state.tick
	if not me.alive:
		_on_dead()
		mode = DEAD
		mode_ticks[DEAD] = int(mode_ticks[DEAD]) + 1
		return duel.command_for_tick(m)
	if _was_dead:
		_on_spawn(state, me)
	role = shopper.role
	if profiler != null:
		profiler.mark(&"b.gap")
	_cache.sync(state)
	if profiler != null:
		profiler.mark(&"b.view_sync")
	if _arty != null and _arty.scan(state, me.pos, tick) > 0:
		_arm_leave(state, me, tick)
	if tick >= _next_think:
		_next_think = tick + _p.think_ticks
		_think(m, me, tick)
		if profiler != null:
			profiler.mark(&"b.think_decide")
	var cmd := duel.command_for_tick(m)
	_post(m, me, cmd, tick)
	mode_ticks[mode] = int(mode_ticks[mode]) + 1
	return cmd


## Times the hull got stuck and backed off.
func stuck_events() -> int:
	return duel.stuck_events() if duel != null else 0


## The lane path this bot follows (null when it has errors).
func lane_path() -> LanePath:
	return _path


## True while a shop visit is under way (at the HQ, or on its way there for a planned purchase).
func visiting() -> bool:
	return _visit_on


## True while the bot is on a recall (going to heal or healing).
func recalling() -> bool:
	return _recall_on


# --- setup ---------------------------------------------------------------------------------------------------------

## Slot, target role, lane and lateral place: the role of the bot's place in the team; its lane is the n-th entry of its role's lane
## list, n = how many bots before it in the team have the same role. On a lane the bots take the lateral offsets +w, -w, +2w, -2w, ... (not 0:
## the wave columns walk the centre line)
## (`lane_lateral_m`) in the order of the sides of their spawn places (so the paths from the HQ do not cross), and stand `lane_stagger_m`
## farther back each in the order of their seats.
func _assign_role_and_lane(state: MatchState, me: TankState) -> void:
	var team_ids: Array[int] = []
	for t in state.tanks:
		if t.team == me.team:
			team_ids.append(t.id)
	_team_n = team_ids.size()
	slot = team_ids.find(me.id)
	var seen_roles: Dictionary = {}
	var lane_count: int = (state.lane_paths[me.team] as Array).size()
	var members: Dictionary = {}   # lane -> Array of [slot, spawn side]
	for i in team_ids.size():
		var r := _p.role_of_slot(i)
		var n := int(seen_roles.get(r, 0))
		seen_roles[r] = n + 1
		var l := _p.lane_for(r, n, lane_count)
		if i == slot:
			target_role = r
			role = r
			lane = l
		if not members.has(l):
			members[l] = []
		var path: LanePath = state.lane_paths[me.team][l]
		var spawn := Respawn.spawn_point(state, state.tanks[team_ids[i]], state.match_rules.respawn_ring_m)
		var right := Vector2(-path.dir_at(0.0).y, path.dir_at(0.0).x)
		(members[l] as Array).append([i, (spawn - path.pos_at(0.0)).dot(right)])
	var list: Array = members[lane]
	var offsets: Array[float] = []
	for k in list.size():
		offsets.append(LanePath.slot_offset(k + 1, _p.lane_lateral_m))   # never the centre line: that is where the wave columns walk
	offsets.sort()
	list.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) < float(b[1]) or (float(a[1]) == float(b[1]) and int(a[0]) < int(b[0])))
	for k in list.size():
		if int((list[k] as Array)[0]) == slot:
			_lateral = offsets[k]
	var order := 0
	for e: Array in list:
		if int(e[0]) < slot:
			order += 1
	_stagger = float(order) * _p.lane_stagger_m


## Static places: both HQs, this bot's spawn spot, the depots (the lane nearest each and the path distance of the point nearest it).
func _find_places(state: MatchState, me: TankState) -> void:
	for o in state.map.objectives_of_kind(&"hq"):
		if o.team == _team:
			_hq_pos = o.pos
		elif o.team == _enemy:
			_enemy_hq_pos = o.pos
	_spawn_pos = Respawn.spawn_point(state, me, state.match_rules.respawn_ring_m)
	for d in state.depots:
		var best_lane := 0
		var best_s := 0.0
		var best_d := INF
		for l in state.lane_paths[_team].size():
			var path: LanePath = state.lane_paths[_team][l]
			var s := 0.0
			while s <= path.length:
				var dd := path.pos_at(s).distance_to(d.pos)
				if dd < best_d:
					best_d = dd
					best_lane = l
					best_s = s
				s += _p.stall_sample_m
		_depot_info[d.id] = {"lane": best_lane, "s": best_s, "dist": best_d}
		for gate_id in d.gate_units:
			var g := state.unit(gate_id)
			if g == null:
				continue
			_gate_info[gate_id] = GateSiege.locate(state, _team, g.pos, _p.stall_sample_m)
			if g.team == _team:
				_own_gates.append(gate_id)
				_gate_hp[gate_id] = g.hp
	_front.resize(state.lane_paths[_team].size())
	_front.fill(-1.0)


func _on_dead() -> void:
	if not _was_dead:
		_was_dead = true
		_arty_reset()
		_recall_on = false
		_trip_on = false
		_visit_on = false
		duel.clear_override()


func _on_spawn(state: MatchState, me: TankState) -> void:
	_was_dead = false
	_arty_reset()
	_recall_on = false
	_trip_on = false
	_visit_on = true   # a spawn is an HQ visit: look at the shop first
	_visit_idle = 0
	_recall_block_until = -1
	_last_fight_tick = -1000000
	_next_think = state.tick
	goal = me.pos


# --- the think -------------------------------------------------------------------------------------------------------

func _think(m: Match, me: TankState, tick: int) -> void:
	var state := m.state
	var hpf := float(me.hp) / float(maxi(me.max_hp, 1))
	_update_fronts(state)
	_update_hq_alarm(state, tick)
	if profiler != null:
		profiler.mark(&"b.think_fronts")
	var visible := _cache.enemies_for(state, seat_id)
	var near_d := INF
	var near_pos := Vector2.ZERO
	var near_id := -1
	for id in visible:
		var d := me.pos.distance_to(state.tanks[id].pos)
		if d < near_d:
			near_d = d
			near_pos = state.tanks[id].pos
			near_id = id
	if profiler != null:
		profiler.mark(&"b.think_vision")
	_update_push(state, tick)
	_update_siege(state, me, near_d)
	if profiler != null:
		profiler.mark(&"b.think_push_siege")
	_update_soft_obstacles(state, me)
	if profiler != null:
		profiler.mark(&"b.think_soft_obstacles")
	var fight_m := minf(_p.push_fight_m, _p.fight_m) if _push_open else _p.fight_m
	if near_d <= fight_m:
		_last_fight_tick = tick
	var fighting := tick - _last_fight_tick <= _p.fight_linger_ticks
	var in_shop := Shop.in_range(state, me)
	_now = tick
	if not _p.arty_hunt_roles.is_empty():   # a recall, a shop visit / trip or a fight with another tank than the hunted gun keeps it from being the hunter
		_hunts.set_busy(seat_id, _recall_on or _visit_on or (fighting and near_id != _hunts.chosen_gun(state, seat_id)))
	_check_stall(state, me, tick)
	if profiler != null:
		profiler.mark(&"b.think_stall")
	_siege.set_busy(seat_id, _recall_on or _visit_on)
	_siege.update(state, _team, _p, m.rules)
	var siege_target: UnitState = _siege.target(state, _team) if _siege.phase(_team) == GateSiege.ATTACK and _siege.is_member(_team, seat_id) else null
	unit_gun.pick(state, me, _cache, duel.fire_range(), m.rules, siege_target)
	if profiler != null:
		profiler.mark(&"b.think_unit_pick")
	# 1. recall: hurt, go back to heal (it ends by itself; the duel's own retreat is below this fraction)
	if not _recall_on and hpf < _p.recall_hp_frac and tick >= _recall_block_until:
		_recall_on = true
		_recall_arrive_tick = -1
		_heal_blocked_since = -1
		recalls += 1
	if _recall_on and _think_recall(state, me, hpf, tick, in_shop, near_d <= fight_m, near_pos):
		return
	# 2. a shop visit at the HQ (spawn, recall, planned trip)
	if _visit_on and in_shop and near_d > fight_m:
		mode = SHOP
		duel.set_override(me, me.pos, me.heading, false, _p.shop_arrive_m)
		goal = me.pos
		return
	# 3a. a planned purchase worth a trip (own time window, no enemy tank close): start it, also in the middle of a fight
	if not _visit_on and not _recall_on and near_d > _p.shop_trip_clear_m and _trip_allowed(tick) and shopper.trip_wanted(state, me):
		_visit_on = true
		_trip_on = true
		_visit_idle = 0
		shopper.trip_started(tick)
		trips += 1
	# 3. a tank fight: the duel brain drives (not on a shop trip: that goes on, the guns keep firing)
	if fighting and not _trip_on:
		mode = FIGHT
		duel.clear_override()
		return
	# 3b. a revealed deployed enemy gun this bot is chosen to hunt (not on a shop trip, like the fight)
	if not _trip_on:
		var hunt := _hunt_goal(state, me, tick, hpf)
		if not hunt.is_empty():
			mode = HUNT
			_drive_to(me, hunt["pos"], _p.arty_hunt_arrive_m, float(hunt["face"]), false)
			return
	# 4. a planned purchase: go to the HQ (a trip is dropped when the purchase is no longer possible)
	if _visit_on and _trip_on and not in_shop and not shopper.trip_ready(state, me):
		_visit_on = false
		_trip_on = false
	if _visit_on:
		mode = TRIP
		var enemy_close := near_d <= fight_m
		_drive_to(me, _spawn_pos, _p.shop_arrive_m, SimMath.heading_of(near_pos - me.pos) if enemy_close else SimMath.heading_of(_path.dir_at(0.0)),
				enemy_close)
		return
	# 4b. an enemy artillery shell ended near: leave the spot (after the trip drive: that one moves away from the front anyway)
	if _leave_on:
		if tick >= _leave_until or me.pos.distance_to(_leave_from) > _p.arty_avoid_radius_m:
			_leave_on = false
		else:
			if mode != EVADE:
				arty_leaves += 1
			mode = EVADE
			_drive_to(me, _leave_goal, _p.goal_arrive_m, SimMath.heading_of(_leave_goal - me.pos), false)
			return
	# 5. defend the own depot / HQ (the goals of 5-7 keep out of the circle round a recent artillery impact)
	var defend := _defend_goal(state, me, tick)
	if not defend.is_empty():
		mode = DEFEND
		_drive_to(me, _avoid(me, defend["pos"]), _p.goal_arrive_m, float(defend["face"]), false)
		return
	# 6. objectives: the enemy depot, then its bunkers and HQ
	var obj := _objective_goal(state, me)
	if not obj.is_empty():
		mode = obj["mode"]
		_drive_to(me, _avoid(me, obj["pos"]), _p.goal_arrive_m, float(obj["face"]), false)
		return
	# 7. follow the waves on the lane
	var lane_goal := _lane_goal(state, me, tick)
	mode = ADVANCE
	var face := SimMath.heading_of(_path.dir_at(lane_goal["s"]))
	var pos: Vector2 = lane_goal["pos"]
	var keep_front := false
	var ut := unit_gun.target
	if ut != null:
		mode = UNITS
		if me.pos.distance_to(ut.pos) < _p.unit_min_m:
			pos = me.pos + (me.pos - ut.pos).normalized() * _p.unit_backoff_m
			keep_front = true
		face = SimMath.heading_of(ut.pos - me.pos)
	_drive_to(me, _avoid(me, pos), _p.goal_arrive_m, face, keep_front)


# --- artillery -------------------------------------------------------------------------------------------------------

## A shell of the enemy artillery ended within `arty_near_m`: leave the spot (the think starts it unless the bot is fighting / recalling / shopping; a
## leave not started within `arty_leave_max_s` lapses).
func _arm_leave(state: MatchState, me: TankState, tick: int) -> void:
	_leave_from = _arty.last_impact
	var g := _arty.leave_goal(me.pos, _leave_from, _path, _lateral, _p.stall_sample_m)
	_leave_goal = g.clamp(state.map.bounds_min + Vector2.ONE * _p.goal_arrive_m, state.map.bounds_max - Vector2.ONE * _p.goal_arrive_m)
	_leave_on = true
	_leave_until = tick + _p.arty_leave_max_ticks


## [param pos] with the keep-out of the recent artillery impacts applied (the goal of defend, objectives and the lane; never of recall, heal or shop).
func _avoid(me: TankState, pos: Vector2) -> Vector2:
	return _arty.avoid(me.pos, _now, pos, _p.goal_arrive_m) if _arty != null else pos


func _arty_reset() -> void:
	if _hunts != null:
		_hunts.set_busy(seat_id, false)
	if _arty != null:
		_arty.clear()
	_leave_on = false
	_hunt_gun = -1


## `{pos, face}` while this bot hunts a revealed deployed enemy gun, `{}` otherwise. The choice is [ArtyHunts]'s; the hunt starts when the gun is
## in the team's view (revealed) and ends on the gun's death or a seen un-deploy, `arty_hunt_max_s`, arriving within `arty_hunt_arrive_m` of the last
## position without seeing the gun, a hp fraction under the recall fraction, or another bot being chosen after a new reveal.
func _hunt_goal(state: MatchState, me: TankState, tick: int, hpf: float) -> Dictionary:
	if _p.arty_hunt_roles.is_empty():
		return {}
	var view := _cache.team_enemies(state, _team)
	var revealed := false
	for id in view:
		var g := state.tanks[id]
		if Vision.is_revealed(state, g) and Abilities.is_deployed(g):
			revealed = true
			break
	if not revealed and _hunt_gun < 0:
		return {}
	if revealed:
		_hunts.refresh(state, _cache, _team, _p.arty_hunt_roles, _p.recall_hp_frac)
	var chosen := _hunts.chosen_gun(state, seat_id)
	if _hunt_gun >= 0 and chosen != _hunt_gun:
		_hunt_gun = -1   # another bot was chosen (a new reveal), or this one was released
	if _hunt_gun < 0:
		if chosen < 0 or not view.has(chosen) or not Vision.is_revealed(state, state.tanks[chosen]) or not Abilities.is_deployed(state.tanks[chosen]):
			return {}
		_hunt_gun = chosen
		_hunt_start = tick
		_hunt_pos = state.tanks[chosen].pos
		arty_hunts += 1
	var gun := state.tanks[_hunt_gun]
	var seen := view.has(_hunt_gun)
	if seen:
		_hunt_pos = gun.pos
	var over := not gun.alive or (seen and not Abilities.is_deployed(gun)) or hpf < _p.recall_hp_frac
	var gave_up := tick - _hunt_start >= _p.arty_hunt_max_ticks or (not seen and me.pos.distance_to(_hunt_pos) <= _p.arty_hunt_arrive_m)
	if over or gave_up:
		if gave_up and not over:
			_hunts.give_up(gun, seat_id)
		_hunt_gun = -1
		return {}
	return {"pos": _hunt_pos, "face": SimMath.heading_of(_hunt_pos - me.pos)}


## The recall step of a think: returns true when it set the mode and the movement this think.
func _think_recall(state: MatchState, me: TankState, hpf: float, tick: int, in_shop: bool, enemy_close: bool,
		enemy_pos: Vector2) -> bool:
	var spot := _heal_spot(state, me)
	var keep_front := enemy_close
	var face := SimMath.heading_of(enemy_pos - me.pos) if enemy_close else SimMath.heading_of(spot["pos"] - me.pos)
	if spot["kind"] == "depot":
		if hpf >= _p.heal_until_frac:
			_recall_on = false
			return false
		var arrived := me.pos.distance_to(spot["centre"]) <= float(spot["radius"]) * _p.depot_hold_frac
		mode = HEAL if arrived else RECALL
		var depot_way: Vector2 = spot["pos"] if arrived else _way_to(me, spot["pos"])
		duel.set_override(me, depot_way, face if arrived else SimMath.heading_of(depot_way - me.pos), keep_front,
				_p.goal_arrive_m, RETREAT if not arrived else &"")
		goal = spot["pos"]
		return true
	# the fountain on (ADR 0042) at the HQ with the heal spot inside its ring, or at the heal point behind the HQ (ADR 0055): a heal
	# source like a depot: hold inside the ring until the heal fraction (no cooldown: healing here works), then go out. At the HQ ring
	# it shops on the way; at a heal point it heals first (the shop is at the HQ): a pending visit (`_visit_on`, e.g. from the spawn or
	# a planned purchase) is not touched here, so once the recall ends (`heal_until_frac`, or the B273 give-up) steps 2 / 4 of
	# `_think` send the bot to the HQ as a trip. When the heal point lies within the shop radius the shop requests of `_post` still
	# go out while it holds
	var fountain := Depots.fountain_centre(state, _team)
	var f_radius := Depots.fountain_radius(state, _team)
	var heal_point := Depots.fountain_is_heal_point(state, _team)
	var spot_pos: Vector2 = spot["pos"]
	if fountain.is_finite() and (heal_point or spot_pos.distance_to(fountain) <= f_radius):
		if not heal_point and in_shop and _recall_arrive_tick < 0:
			_recall_arrive_tick = tick
			if not _visit_on:
				_visit_on = true
				_visit_idle = 0
		if (heal_point or not _visit_on) and hpf >= _p.heal_until_frac:
			_recall_on = false
			_heal_blocked_since = -1
			return false
		var inside := me.pos.distance_to(fountain) <= f_radius   # really in the ring: it heals
		if not heal_point and _visit_on and in_shop:
			mode = SHOP
		elif inside:
			mode = HEAL
			# B273: held in the ring but hit again and again (the fountain waits `combat_delay_s` after each hit): after
			# `heal_combat_s` of that, give the recall up and fight (no new recall for `heal_combat_block_s`)
			if tick - me.last_combat_tick < state.match_rules.fountain_combat_delay_ticks:
				if _heal_blocked_since < 0:
					_heal_blocked_since = tick
				elif tick - _heal_blocked_since >= _p.heal_combat_ticks:
					_recall_on = false
					_recall_block_until = tick + _p.heal_combat_block_ticks
					_heal_blocked_since = -1
					return false
			else:
				_heal_blocked_since = -1
		else:
			# not in the ring yet: drive to the spot, or to the point of the ring `depot_hold_frac` of the radius from the centre when the
			# spot lies farther out (arriving within shop_arrive_m of it then still leaves the tank inside the ring)
			mode = RECALL
			_heal_blocked_since = -1
			var heal_pos := duel.free_spot(fountain + (spot_pos - fountain).limit_length(f_radius * _p.depot_hold_frac))
			var heal_way := _way_to(me, heal_pos)
			duel.set_override(me, heal_way, face if enemy_close else SimMath.heading_of(heal_way - me.pos), keep_front, _p.shop_arrive_m, RETREAT)
			goal = heal_pos
			return true
		duel.set_override(me, me.pos, me.heading, false, _p.shop_arrive_m)
		goal = me.pos
		return true
	# the HQ: no heal rule there: use a repair kit, shop, wait a moment, then go out again (and do not come back at once)
	if in_shop:
		if _recall_arrive_tick < 0:
			_recall_arrive_tick = tick
			if not _visit_on:
				_visit_on = true
				_visit_idle = 0
		if not _visit_on and (tick - _recall_arrive_tick >= _p.hq_wait_ticks or hpf >= _p.heal_until_frac):
			_recall_on = false
			_recall_block_until = tick + _p.recall_cooldown_ticks
			return false
		mode = SHOP if _visit_on else HEAL
		duel.set_override(me, me.pos, me.heading, false, _p.shop_arrive_m)
		goal = me.pos
		return true
	mode = RECALL
	duel.set_override(me, _way_to(me, spot["pos"]), face, keep_front, _p.shop_arrive_m, RETREAT)
	goal = spot["pos"]
	return true


## The point to drive to on the way to [param target] (a lane goal, the HQ spot, the heal point, a depot ring): a straight line from far
## away would cut across the cliffs between the lanes (lanes_03's island chain: the first batch's stuck clusters at the openings), so
## from farther than `home_via_m` the way is the lane path toward the target: onto it first when the bot is off the road, else `via_step_m`
## farther along it (a carrot that moves on with the bot, at the bot's lateral offset). With the target next to the bot along the path, or
## `home_via_m` 0, it is the target itself.
func _way_to(me: TankState, target: Vector2) -> Vector2:
	if _p.home_via_m <= 0.0 or me.pos.distance_to(target) <= _p.home_via_m:
		return target
	var best_s := 0.0
	var best_d := INF
	var goal_s := 0.0
	var goal_d := INF
	var s := 0.0
	while s <= _path.length:
		var p := _path.pos_at(s)
		var d := p.distance_to(me.pos)
		if d < best_d:
			best_d = d
			best_s = s
		d = p.distance_to(target)
		if d < goal_d:
			goal_d = d
			goal_s = s
		s += _p.stall_sample_m
	if absf(goal_s - best_s) <= _p.via_step_m:
		return target
	if best_d > _p.stall_on_road_m + absf(_lateral):
		return _path.pos_at(best_s)
	return _path.pos_offset(clampf(best_s + signf(goal_s - best_s) * _p.via_step_m, 0.0, _path.length), _lateral)


## Where to heal: the HQ spot of this seat (the fountain heals there when on); a depot only while depots heal
## (`depot_heal_per_s` > 0, off since ADR 0052): then the nearest depot the team holds (its ring heals).
func _heal_spot(state: MatchState, me: TankState) -> Dictionary:
	var best: DepotState = null
	var best_d := INF
	for d in state.depots:
		if d.owner != _team or state.match_rules.depot_heal_per_s <= 0.0:
			continue
		var dd := me.pos.distance_to(d.pos)
		if dd < best_d:
			best_d = dd
			best = d
	if best == null:
		return {"kind": "hq", "pos": _spawn_pos, "centre": _hq_pos, "radius": 0.0}
	var info: Dictionary = _depot_info[best.id]
	var dpath: LanePath = state.lane_paths[_team][int(info["lane"])]
	return {"kind": "depot", "pos": duel.free_spot(_ring_spot(best, dpath, float(info["s"]))), "centre": best.pos, "radius": best.radius_m}


## Sets the duel's override to drive to [param pos] (a free spot near it), facing [param face] on arrival.
func _drive_to(me: TankState, pos: Vector2, arrive_m: float, face: float, keep_front: bool) -> void:
	var target := _via_goal if _now < _via_until else pos
	goal = duel.free_spot(target)
	var way := target if _now < _via_until else _way_to(me, target)
	duel.set_override(me, goal if way == target else duel.free_spot(way), face, keep_front, arrive_m)


## A bot that has not moved 4 m in `stall_s` while its last goal was far drives to a point of the lane path first (`via_s` seconds): the
## road is clear (the waves walk it) where the duel's one-obstacle detour is caught behind a wall.
func _check_stall(state: MatchState, me: TankState, tick: int) -> void:
	if not _stall_pos.is_finite() or me.pos.distance_to(_stall_pos) > _p.stall_move_m:
		_stall_pos = me.pos
		_stall_tick = tick
		return
	if tick - _stall_tick < _p.stall_ticks or tick < _via_until or me.pos.distance_to(goal) <= _p.goal_arrive_m + _p.stall_goal_margin_m:
		return
	if mode == FIGHT or mode == DEAD or mode == HEAL or (mode == SHOP and Shop.in_range(state, me)):
		return
	if me.pos.distance_to(_spawn_pos) < _p.stall_spawn_m:   # the crowd at the HQ exit sorts itself out (the stuck detector backs off)
		return
	var best_s := 0.0
	var best_d := INF
	var s := 0.0
	while s <= _path.length:
		var d := _path.pos_at(s).distance_to(me.pos)
		if d < best_d:
			best_d = d
			best_s = s
		s += _p.stall_sample_m
	var goal_s := 0.0
	var goal_d := INF
	s = 0.0
	while s <= _path.length:
		var d := _path.pos_at(s).distance_to(goal)
		if d < goal_d:
			goal_d = d
			goal_s = s
		s += _p.stall_sample_m
	var step := signf(goal_s - best_s) * _p.via_step_m
	# off the road: onto it first; on it: along it toward the goal
	_via_goal = _path.pos_at(best_s if best_d > _p.stall_on_road_m else clampf(best_s + step, 0.0, _path.length))
	duel.kick(tick)
	_via_until = tick + _p.via_ticks
	_stall_tick = tick
	stalls += 1


# --- lane, waves, objectives ---------------------------------------------------------------------------------------

## Per lane the front of the team's wave: the `front_rank`-th most advanced armed vehicle (-1 = none).
func _update_fronts(state: MatchState) -> void:
	var lists: Array = []
	for i in _front.size():
		lists.append([] as Array[float])
	for u in state.units:
		if u.team != _team or u.lane < 0 or not u.is_active() or u.def.gun == null or u.lane >= lists.size():
			continue
		(lists[u.lane] as Array).append(u.path_s)
	for i in _front.size():
		var l: Array = lists[i]
		if l.is_empty():
			_front[i] = -1.0
			continue
		l.sort()
		_front[i] = float(l[maxi(l.size() - _p.front_rank, 0)])


## The lane goal: a point `front_offset_m` of the role ahead of the wave front (capped early in the match), or the last front held a
## little back while the lane has no armed vehicle. `{s, pos}`.
func _lane_goal(state: MatchState, me: TankState, tick: int) -> Dictionary:
	var dt := float(_p.think_ticks) / float(state.economy.tick_hz)
	var front := _front[lane]
	var s := 0.0
	if front >= 0.0:
		_last_front = front
		var cap := _p.lead_early_m if tick < _p.lead_after_ticks else _p.lead_late_m
		s = front + minf(float(_p.front_offset_m.get(role, 0.0)), cap)
	else:
		_last_front = maxf(_last_front - _p.front_decay_mps * dt, _p.rally_s_m + _p.hold_back_m)
		s = _last_front - _p.hold_back_m
	s = clampf(s - _stagger, _p.rally_s_m, maxf(_path.length - _p.struct_stand_m, _p.rally_s_m))
	return {"s": s, "pos": _path.pos_offset(s, _lateral)}


## Allied tanks, own wave vehicles and wrecks near the bot as obstacles for the steering rays (they are everywhere on the road and
## the hulls collide: the cause of most stuck events was a bot driving into one).
func _update_soft_obstacles(state: MatchState, me: TankState) -> void:
	var pos := PackedVector2Array()
	var rad := PackedFloat32Array()
	var reach := _p.soft_range_m
	for t in state.tanks:
		if t.alive and t.team == _team and t.id != seat_id and t.pos.distance_to(me.pos) <= reach:
			pos.append(t.pos)
			rad.append(t.def.bound_radius_m + _p.soft_margin_m)
	for u in state.units:
		if u.team == _team and u.is_active() and not u.is_structure() and u.pos.distance_to(me.pos) <= reach:
			pos.append(u.pos)
			rad.append(u.def.bound_radius_m + _p.soft_margin_m)
	for w in state.wrecks:   # a wreck blocks the hulls too and is not in the duel's map knowledge
		if w.center.distance_to(me.pos) <= reach:
			pos.append(w.center)
			rad.append(0.5 * Vector2(w.length_m, w.width_m).length() + _p.soft_margin_m)
	duel.set_soft_obstacles(pos, rad)


## The team's push state: `_strong` (at least `push_min_alive` of its tanks live) and `_push_open` (the team had `push_advantage` more tanks alive
## than the enemy, the kill feed makes the counts public, within the last `push_commit_s`).
func _update_push(state: MatchState, tick: int) -> void:
	var own_alive := 0
	var enemy_alive := 0
	for t in state.tanks:
		if t.alive:
			if t.team == _team:
				own_alive += 1
			else:
				enemy_alive += 1
	_strong = own_alive >= _p.push_min_alive
	_own_alive = own_alive
	_enemy_alive = enemy_alive
	var advantage := _p.push_advantage if tick < _p.late_push_after_ticks else _p.late_push_advantage   # late: a smaller lead is enough
	if _strong and own_alive >= enemy_alive + advantage:
		_push_until = tick + _p.push_commit_ticks
	_push_open = tick < _push_until
	if _push_open:   # a straggler far from its team mates does not join the push yet
		var sum := Vector2.ZERO
		var n := 0
		for t in state.tanks:
			if t.alive and t.team == _team and t.id != seat_id:
				sum += t.pos
				n += 1
		if n > 0 and state.tanks[seat_id].pos.distance_to(sum / float(n)) > _p.push_join_m:
			_push_open = false


## The siege: a bot whose team has seen no enemy tank within `siege_scan_m` of it for `siege_clear_s`, whose team is not behind in living tanks
## (the kill feed makes both counts public) and which has an ally within `siege_group_m` (so that they do not feed one by one) goes past
## the wave front to the objectives (the enemy depot, then the bunkers and the HQ), as in a push. It stays on until an enemy tank comes
## within the fight radius (the duel takes over, the clear time starts again), the group falls apart or the team falls behind.
func _update_siege(state: MatchState, me: TankState, near_d: float) -> void:
	if near_d > _p.siege_scan_m:
		_clear_ticks += _p.think_ticks
	else:
		_clear_ticks = 0
	var allies := 0
	for t in state.tanks:
		if t.alive and t.team == _team and t.id != seat_id and t.pos.distance_to(me.pos) <= _p.siege_group_m:
			allies += 1
	var fit := state.tick >= _p.siege_after_ticks and _strong and _own_alive >= _enemy_alive and allies >= _p.siege_group_min
	if not fit or near_d <= _p.fight_m:
		_siege_on = false
		return
	if _clear_ticks >= _p.siege_clear_ticks:
		_siege_on = true


## A deliberate shop trip may start only in the bot's own time window (so a team never goes shopping all at once, whoever is alive or
## pushing: a rule that looked at the team's push or at held depots starved the bots of a team with an idle human of their purchases).
@warning_ignore("integer_division")
func _trip_allowed(tick: int) -> bool:
	return (tick / _p.shop_trip_window_ticks) % maxi(_team_n, 1) == slot


func _update_hq_alarm(state: MatchState, tick: int) -> void:
	for id in _own_gates:   # an own front pillbox that lost hp (structure hp is public) is under attack for a while
		var g := state.unit(id)
		if g == null:
			continue
		if g.hp < int(_gate_hp.get(id, g.hp)):
			_gate_alarm_until[id] = tick + _p.gate_defend_window_ticks
		_gate_hp[id] = g.hp
	var hq := state.hq_of(_team)
	if hq == null:
		return
	if _hq_hp >= 0 and hq.hp < _hq_hp:
		_hq_alarm_until = tick + _p.defend_hq_window_ticks
	_hq_hp = hq.hp


## `{pos, face}` when an own depot near the bot is being captured or the own HQ lost hp lately; `{}` otherwise.
func _defend_goal(state: MatchState, me: TankState, tick: int) -> Dictionary:
	if tick < _hq_alarm_until:
		var s := minf(_p.hq_guard_m, _path.length)
		return {"pos": _path.pos_offset(s, _lateral), "face": SimMath.heading_of(_path.dir_at(s))}
	for d in state.depots:
		if d.owner != _team:
			continue
		var attacked := d.report_state == DepotState.STATE_CAPTURING or d.report_state == DepotState.STATE_CONTESTED \
				or d.progress >= _p.defend_depot_progress
		if attacked and me.pos.distance_to(d.pos) <= _p.defend_range_m:
			var info: Dictionary = _depot_info[d.id]
			var dpath: LanePath = state.lane_paths[_team][int(info["lane"])]
			return {"pos": _ring_spot(d, dpath, float(info["s"])), "face": SimMath.heading_of(_enemy_hq_pos - d.pos)}
	return _gate_defend_goal(state, me, tick)


## `{pos, face}` of a stand `gate_defend_back_m` behind an own front pillbox that lost hp within `gate_defend_window_s` while an enemy tank
## (in the team's view) is within `gate_defend_enemy_m` of it, when the bot is within `gate_defend_range_m` of it; `{}` otherwise (also with the
## keys absent: window 0). The nearest such pillbox to the bot.
func _gate_defend_goal(state: MatchState, me: TankState, tick: int) -> Dictionary:
	if _p.gate_defend_window_ticks <= 0:
		return {}
	var best: UnitState = null
	var best_d := INF
	var enemies: Array[int] = []
	for id in _own_gates:
		var g := state.unit(id)
		if g == null or not g.alive or tick >= int(_gate_alarm_until.get(id, -1)):
			continue
		var d := me.pos.distance_to(g.pos)
		if d > _p.gate_defend_range_m or d >= best_d:
			continue
		if enemies.is_empty():
			enemies = _cache.team_enemies(state, _team)
		var threatened := false
		for e in enemies:
			if state.tanks[e].pos.distance_to(g.pos) <= _p.gate_defend_enemy_m:
				threatened = true
				break
		if threatened:
			best = g
			best_d = d
	if best == null:
		return {}
	var back := (_hq_pos - best.pos).normalized()
	var stand := best.pos + back * _p.gate_defend_back_m + Vector2(-back.y, back.x) * _lateral
	return {"pos": stand, "face": SimMath.heading_of(-back)}


## A place inside the ring of [param d], spread across the lane by this bot's lateral offset.
func _ring_spot(d: DepotState, dpath: LanePath, s: float) -> Vector2:
	var cap := d.radius_m * _p.capture_ring_frac
	return dpath.pos_offset(s - _stagger * _p.ring_stagger_frac, clampf(_lateral, -cap, cap))


## `{mode, pos, face}` of the objective to work on: capture an enemy depot (the team's wave front is up at it, or its bunker is down; with no waves, at once, strong or not: a 1v1 or 2v2 must not stall),
## else attack the enemy bunkers and the HQ while it can be damaged; `{}` when neither is on.
func _objective_goal(state: MatchState, me: TankState) -> Dictionary:
	var strong := _strong
	var push := _push_open or _siege_on
	var no_waves := not state.match_rules.waves_on   # ADR 0045: no wave front to wait for: the team goes for the depot at once, whatever its size (strong or not)
	var best: DepotState = null
	var best_gate: UnitState = null
	var best_d := INF
	for d in state.depots:
		if d.owner == _team:
			continue
		var info: Dictionary = _depot_info[d.id]
		var inside := me.pos.distance_to(d.pos) <= d.radius_m
		if d.locked:   # a living front pillbox of the owner gates it: no capture; the siege order goes for the pillbox (and out of the ring)
			var gate_unit := _gate_target(state, me, d, push or no_waves or inside)
			if gate_unit != null and me.pos.distance_to(gate_unit.pos) < best_d:
				best_d = me.pos.distance_to(gate_unit.pos)
				best = d
				best_gate = gate_unit
			continue
		var front := _front[int(info["lane"])]
		var gate := push or no_waves or (strong and front >= float(info["s"]) - _p.capture_gate_m)
		if not gate:
			var b := state.unit(d.bunker_unit) if d.bunker_unit >= 0 else null
			gate = b != null and (not b.alive or b.team == _team)
		if not (gate or inside):
			continue
		var dd := me.pos.distance_to(d.pos)
		if dd < best_d:
			best_d = dd
			best = d
			best_gate = null
	if best != null and best_gate == null:
		var info: Dictionary = _depot_info[best.id]
		var dpath: LanePath = state.lane_paths[_team][int(info["lane"])]
		return {"mode": CAPTURE, "pos": _ring_spot(best, dpath, float(info["s"])), "face": SimMath.heading_of(_enemy_hq_pos - best.pos)}
	var plan_goal := _plan_goal(state)   # the group siege (a member gathers, then attacks), before a lone bot's own siege
	if not plan_goal.is_empty():
		return plan_goal
	if best_gate != null:
		return _stand_goal(state, best_gate, true)
	if _p.depot_keeper_slots.has(slot):   # a keeper stays in the ring of the enemy-side depot the team holds: the enemy cannot retake it
		for d in state.depots:
			if d.owner == _team and d.map_team != _team:
				var info: Dictionary = _depot_info[d.id]
				var dpath: LanePath = state.lane_paths[_team][int(info["lane"])]
				return {"mode": DEFEND, "pos": _ring_spot(d, dpath, float(info["s"])), "face": SimMath.heading_of(_enemy_hq_pos - d.pos)}
	if not (strong or no_waves) or not Depots.hq_damageable(state, _enemy):
		return {}
	var target := _assault_target(state, me)
	if target == null:
		return {}
	return _stand_goal(state, target)


## `{mode: assault, pos, face}`: stand `struct_stand_m` off the structure [param target] on the centre side (not on the bot's own side: a bot
## circling a structure would drift round it), spread across by the bot's lateral offset, facing it.
##
## With [param tight] (a front pillbox) the distance is also kept within the bot's own gun range: `struct_stand_m` is set for the longer guns, a tank whose
## range is 33 m would stand where its shots fall short (and the unit gunnery would shoot the wave vehicles it can reach instead).
func _stand_goal(state: MatchState, target: UnitState, tight: bool = false) -> Dictionary:
	var centre := (state.map.bounds_min + state.map.bounds_max) * 0.5
	var away := (centre - target.pos).normalized()
	var side := Vector2(-away.y, away.x) * _lateral
	var dist := _p.struct_stand_m
	if tight:
		dist = minf(dist, maxf(duel.fire_range() - 0.5 * minf(target.def.length_m, target.def.width_m) - _p.goal_arrive_m, 10.0))
	var stand := target.pos + away * dist + side
	return {"mode": ASSAULT, "pos": stand, "face": SimMath.heading_of(target.pos - stand)}


## The group siege goal ([GateSiege]) of a member: in the gather phase `{mode: gather, pos, face}` at the staging point (spread across the lane by the
## lateral offset, staggered back), in the attack phase the stand-off place of the pillbox (mode `assault`); `{}` for a bot that is no member.
func _plan_goal(state: MatchState) -> Dictionary:
	if not _siege.is_member(_team, seat_id):
		return {}
	var g := _siege.target(state, _team)
	if g == null:
		return {}
	if _siege.phase(_team) == GateSiege.ATTACK:
		return _stand_goal(state, g, true)
	var path: LanePath = state.lane_paths[_team][_siege.stage_lane(_team)]
	var s := maxf(_siege.stage_s(_team) - _stagger, 0.0)
	return {"mode": GATHER, "pos": path.pos_offset(s, _lateral), "face": SimMath.heading_of(g.pos - path.pos_at(s))}


## The siege order (lanes_03 v2): the front pillbox of the locked depot [param d] this bot attacks now, or null. Only a living pillbox of the
## depot's owner that the bot's gun hurts ([method BotUnitGun.hurts]; a gun that only chips it escorts the wave and fights tanks instead). The
## lane pillboxes (within `gate_lane_m` of a lane path) come first, the ones on the bot's own lane before the others, then the nearer; the inner
## ones only when no lane pillbox of the depot is left that the bot can hurt. With [param open] (a push, no waves, or the bot stands in the
## locked ring: it leaves for the pillbox) it goes at once, else once the team's wave front on the pillbox's lane is within `capture_gate_m` of
## it and the team is strong: the wave is the shield, the bots do not lead it into the pillboxes.
func _gate_target(state: MatchState, me: TankState, d: DepotState, open: bool) -> UnitState:
	var lane_pick: UnitState = null
	var lane_rank := INF
	var inner_pick: UnitState = null
	var inner_d := INF
	for id in d.gate_units:
		var g := state.unit(id)
		if g == null or not g.alive or g.team != d.owner or not unit_gun.hurts(me, g, _p.struct_stand_m, _rules):
			continue
		var info: Dictionary = _gate_info.get(id, {"lane": 0, "s": 0.0, "dist": INF})
		var dist := me.pos.distance_to(g.pos)
		if float(info["dist"]) <= _p.gate_lane_m:
			var rank := dist + (0.0 if int(info["lane"]) == lane else 1.0e6)
			if rank < lane_rank:
				lane_rank = rank
				lane_pick = g
		elif dist < inner_d:
			inner_d = dist
			inner_pick = g
	var pick := lane_pick if lane_pick != null else inner_pick
	if pick == null:
		return null
	if open:
		return pick
	var pinfo: Dictionary = _gate_info[pick.id]
	var front := _front[int(pinfo["lane"])]
	return pick if _strong and front >= float(pinfo["s"]) - _p.capture_gate_m else null


## The enemy structure to attack: a living bunker near the enemy HQ first (nearest to the bot) when the bot's gun can hurt it, else the HQ.
func _assault_target(state: MatchState, me: TankState) -> UnitState:
	var best: UnitState = null
	var best_d := INF
	for u in state.units:
		if u.team != _enemy or not u.is_structure() or not u.alive:
			continue
		if u.def.kind != UnitDef.KIND_BUNKER or u.pos.distance_to(_enemy_hq_pos) > _p.hq_guard_radius_m:
			continue
		var d := me.pos.distance_to(u.pos)
		if not unit_gun.hurts(me, u, _p.struct_stand_m, _rules):
			continue   # the gun only chips its plate: leave it, the HQ (thinner plate) is what ends the match
		if d < best_d:
			best_d = d
			best = u
	if best != null:
		return best
	var hq := state.hq_of(_enemy)
	return hq if hq != null and hq.alive else null


# --- after the duel: unit gunnery, shopping, items --------------------------------------------------------------------

func _post(m: Match, me: TankState, cmd: TankCommand, tick: int) -> void:
	var state := m.state
	var visible := _cache.enemies_for(state, seat_id)
	if not duel.has_tank_in_range():
		var took := unit_gun.command(m, me, cmd, _cache, visible, duel.fire_range())
		if not took and duel.override_active() and mode != FIGHT:
			cmd.aim_point = me.pivot() + SimMath.dir(me.heading) * duel.profile.idle_aim_m   # look where it drives
			cmd.fire = false
	if profiler != null:
		profiler.mark(&"b.post_unit_gun")
	# the shop: one request per own slot tick (the bots of a team never ask in the same tick, so no race for a cap)
	if _visit_on and Shop.in_range(state, me) and (tick + slot) % maxi(_team_n, 1) == 0:
		var act := shopper.next_action(state, me)
		if act.is_empty():
			_visit_idle += 1
			if _visit_idle >= _p.shop_idle_slots:
				_visit_on = false
				_trip_on = false
				visits += 1
		else:
			_visit_idle = 0
			cmd.shop_action = act["action"]
			cmd.shop_kind = act["kind"]
			cmd.shop_id = act["id"]
			shop_sent += 1
	if profiler != null:
		profiler.mark(&"b.post_shopper")
	_use_kit(state, me, cmd, visible)


## A carried repair kit is used when hurt and nobody is in sight (a hit would cancel it).
func _use_kit(state: MatchState, me: TankState, cmd: TankCommand, visible: Array[int]) -> void:
	if float(me.hp) / float(maxi(me.max_hp, 1)) >= _p.kit_use_hp_frac or not visible.is_empty():
		return
	for i in me.econ.slot_item.size():
		var id := me.econ.slot_item[i]
		if id == "":
			continue
		var it := state.economy.item(id)
		if it != null and it.kind == ItemDef.KIND_REPAIR_KIT and Items.check(state, me, i) == "":
			cmd.use_item = i
			items_used += 1
			return

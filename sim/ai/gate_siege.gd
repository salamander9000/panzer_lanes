class_name GateSiege
extends RefCounted
## The group siege of the front pillboxes (lanes_03 v2, ADR 0062; design/specs/ai_and_balance.md "Match bots on the front line"), shared by the
## [MatchBot]s of one match (kept in `MatchState.bot_scratch` like [BotViewCache] and [ArtyHunts]: not state, not hashed). A lone tank loses to a
## front pillbox (it out-ranges the tanks and out-damages one), so the team decides **together**, from public state only (the structure and tank
## lists the bots see, the map): one plan per team, three phases.
##
## - **none**: every `think` interval the plan looks for a target. Candidates are the living front pillboxes ([member DepotState.gate_units]) of the
##   **locked** enemy depots that at least `gate_group_min` living, not busy bots of the team can hurt ([method BotUnitGun.hurts_at]) and stand within
##   `gate_group_range_m` of the pillbox's staging point. Lane pillboxes (within `gate_lane_m` of a lane path) come before inner ones; among them the
##   one on the lane whose own wave front is furthest forward relative to the pillbox wins (a wave nearby is a bonus, not a gate: with no wave the
##   score is lowest, not forbidden), then the lower unit id.
## - **gather**: the members drive to the staging point (on the pillbox's lane, at least `gate_stage_m` short of it, out of its range) and wait for
##   at most `gate_gather_s`; it ends earlier when every member is within `gate_gather_arrive_m` of the point. At the limit the attack starts only when at
##   least `gate_group_min` members are at the point; otherwise it waits up to twice the limit and then gives the plan up.
## - **attack**: the members go to their stand-off places and shoot the pillbox ([MatchBot] mode `assault`, [method BotUnitGun.pick] with the siege
##   target). A target that dies while the group is still at least `gate_group_min` strong is followed at once by the next one without a new gather.
##
## The plan ends when the pillbox dies, its depot is unlocked or taken, or fewer than `gate_group_min` eligible bots are left (a bot below its recall
## hp, on a shop trip or dead is not eligible: the normal hp rules take it out, and it is back in when it is fit again).
## Deterministic: tanks and depots are walked in id order, the bots call it in a fixed order every tick.

const KEY: String = "gate_siege"
const NONE: StringName = &"none"
const GATHER: StringName = &"gather"
const ATTACK: StringName = &"attack"


## The plan of one team.
class Plan:
	extends RefCounted
	var phase: StringName = NONE
	var target_id: int = -1
	var depot_id: String = ""
	var since: int = 0
	var stage_lane: int = 0
	var stage_s: float = 0.0
	var stage: Vector2 = Vector2.ZERO
	var members: Array[int] = []
	var last_eval: int = -1000000
	var last_end: int = -1000000
	## Plans started / gathers that attacked at the limit / gathers given up / attacks started (metrics).
	var started: int = 0
	var gather_timeouts: int = 0
	var gather_aborts: int = 0
	var attacks: int = 0


var _plans: Array[Plan] = [Plan.new(), Plan.new()]
## seat -> true (the bot seats); seat -> true while the bot is on a recall / shop visit / trip.
var _bots: Dictionary = {}
var _busy: Dictionary = {}
## team -> {gate unit id -> {lane, s, dist}}
var _locs: Array[Dictionary] = [{}, {}]


## The siege of [param state] (made on the first call).
static func of(state: MatchState) -> GateSiege:
	var g: Variant = state.bot_scratch.get(KEY)
	if g == null:
		g = GateSiege.new()
		state.bot_scratch[KEY] = g
	return g as GateSiege


## The lane (index into `lane_paths[team]`), the path distance and the distance (m) of the point of a lane path of [param team] nearest [param pos]
## (sampled every [param sample_m]).
static func locate(state: MatchState, team: int, pos: Vector2, sample_m: float) -> Dictionary:
	var best_l := 0
	var best_s := 0.0
	var best_d := INF
	for l in (state.lane_paths[team] as Array).size():
		var path: LanePath = state.lane_paths[team][l]
		var s := 0.0
		while s <= path.length:
			var d := path.pos_at(s).distance_to(pos)
			if d < best_d:
				best_d = d
				best_l = l
				best_s = s
			s += sample_m
	return {"lane": best_l, "s": best_s, "dist": best_d}


## Marks [param seat] as a bot seat (a [MatchBot] does it when it is made); a human seat is never a member.
func register(seat: int) -> void:
	_bots[seat] = true


## Sets whether the bot [param seat] is busy (recall, shop visit / trip): such a bot is not a member.
func set_busy(seat: int, busy: bool) -> void:
	if busy:
		_busy[seat] = true
	else:
		_busy.erase(seat)


## `none` / `gather` / `attack`: the phase of [param team]'s plan.
func phase(team: int) -> StringName:
	return _plans[team].phase


## True when [param seat] is a member of [param team]'s plan (in the gather and attack phases).
func is_member(team: int, seat: int) -> bool:
	var plan := _plans[team]
	return plan.phase != NONE and plan.members.has(seat)


## The pillbox the plan is about (null when none).
func target(state: MatchState, team: int) -> UnitState:
	var plan := _plans[team]
	return state.unit(plan.target_id) if plan.phase != NONE else null


## The staging point, and its lane and path distance.
func stage(team: int) -> Vector2:
	return _plans[team].stage


func stage_lane(team: int) -> int:
	return _plans[team].stage_lane


func stage_s(team: int) -> float:
	return _plans[team].stage_s


## The members of [param team]'s plan (a copy).
func members(team: int) -> Array[int]:
	return _plans[team].members.duplicate()


## Plans started, gathers that attacked at the time limit with part of the group there, gathers given up (twice the limit, fewer than the minimum at the point), attacks started (metrics).
func counts(team: int) -> Dictionary:
	var plan := _plans[team]
	return {"started": plan.started, "gather_timeouts": plan.gather_timeouts, "gather_aborts": plan.gather_aborts, "attacks": plan.attacks}


## Advances [param team]'s plan (at most once per `think` interval: the first bot to call in a window does the work). [param p] is the match profile
## of the calling bot (the same for the bots of a team), [param rules] the sim rules (for the armour roll of [method BotUnitGun.hurts_at]).
func update(state: MatchState, team: int, p: MatchProfile, rules: SimRules) -> void:
	var plan := _plans[team]
	if p.gate_group_min <= 0:
		return
	if state.tick >= plan.last_eval and state.tick - plan.last_eval < p.think_ticks:
		return
	plan.last_eval = state.tick
	if plan.phase == NONE:
		_start(state, team, plan, p, rules)
	else:
		_continue(state, team, plan, p, rules)


# --- internals -------------------------------------------------------------------------------------------------------------

func _continue(state: MatchState, team: int, plan: Plan, p: MatchProfile, rules: SimRules) -> void:
	var g := state.unit(plan.target_id)
	var d := state.depot(plan.depot_id)
	if g == null or not g.alive:
		_end(plan, state.tick, plan.phase == ATTACK)
		return
	if d == null or not d.locked or d.owner == team:
		_end(plan, state.tick, false)
		return
	var now := _eligible(state, team, g, plan.stage, p, rules)
	if now.size() < p.gate_group_min:
		_end(plan, state.tick, false)
		return
	plan.members = now
	if plan.phase == GATHER:
		var near := 0
		for seat in now:
			if state.tanks[seat].pos.distance_to(plan.stage) <= p.gate_gather_arrive_m:
				near += 1
		var all_there := near == now.size()
		var waited := state.tick - plan.since
		if all_there or (waited >= p.gate_gather_ticks and near >= p.gate_group_min):
			if not all_there:
				plan.gather_timeouts += 1
			plan.phase = ATTACK
			plan.since = state.tick
			plan.attacks += 1
		elif waited >= 2 * p.gate_gather_ticks:   # too few at the point after twice the time: give it up, the next decision starts afresh
			plan.gather_aborts += 1
			_end(plan, state.tick, false)


func _end(plan: Plan, tick: int, target_died: bool) -> void:
	plan.phase = NONE
	plan.target_id = -1
	plan.depot_id = ""
	plan.members = []
	if target_died:
		plan.last_end = tick


func _start(state: MatchState, team: int, plan: Plan, p: MatchProfile, rules: SimRules) -> void:
	var fronts := _fronts(state, team, p)
	var best: Dictionary = {}
	for lane_pass in [true, false]:   # lane pillboxes first, inner ones when no lane pillbox qualifies
		for d in state.depots:
			if d.owner == team or not d.locked:
				continue
			for id in d.gate_units:
				var g := state.unit(id)
				if g == null or not g.alive or g.team != d.owner:
					continue
				var loc := _loc(state, team, g, p)
				if (float(loc["dist"]) <= p.gate_lane_m) != lane_pass:
					continue
				var st := _stage(state, team, loc, g, p)
				var in_range := _eligible(state, team, g, st["pos"], p, rules)
				if in_range.size() < p.gate_group_min:
					continue
				var front: float = fronts[int(loc["lane"])]
				var score := front - float(loc["s"]) if front >= 0.0 else -1.0e6
				if best.is_empty() or score > float(best["score"]) or (score == float(best["score"]) and g.id < int((best["gate"] as UnitState).id)):
					best = {"gate": g, "depot": d.id, "score": score, "loc": loc, "stage": st, "members": in_range}
		if not best.is_empty():
			break
	if best.is_empty():
		return
	var gate: UnitState = best["gate"]
	plan.target_id = gate.id
	plan.depot_id = str(best["depot"])
	plan.stage_lane = int((best["loc"] as Dictionary)["lane"])
	plan.stage_s = float((best["stage"] as Dictionary)["s"])
	plan.stage = (best["stage"] as Dictionary)["pos"]
	plan.members = best["members"]
	plan.started += 1
	if state.tick - plan.last_end <= p.gate_gather_ticks:   # the group has just felled a pillbox: on to the next one, no new gather
		plan.phase = ATTACK
		plan.attacks += 1
	else:
		plan.phase = GATHER
	plan.since = state.tick


## Bots that may join an attack on [param g] with staging point [param stage_pos]: alive, a bot seat, not busy, a gun that hurts it, near the point.
func _eligible(state: MatchState, team: int, g: UnitState, stage_pos: Vector2, p: MatchProfile, rules: SimRules) -> Array[int]:
	var out: Array[int] = []
	for t in state.tanks:
		if t.team != team or not t.alive or not _bots.has(t.id) or _busy.has(t.id):
			continue
		if t.pos.distance_to(stage_pos) > p.gate_group_range_m:
			continue
		if BotUnitGun.hurts_at(t, g, rules, p.struct_min_dmg_frac):
			out.append(t.id)
	return out


func _loc(state: MatchState, team: int, g: UnitState, p: MatchProfile) -> Dictionary:
	var cache: Dictionary = _locs[team]
	if not cache.has(g.id):
		cache[g.id] = locate(state, team, g.pos, p.stall_sample_m)
	return cache[g.id]


## The staging point: on the lane of [param loc], backwards from the pillbox's nearest path point until it lies `gate_stage_m` from the pillbox.
func _stage(state: MatchState, team: int, loc: Dictionary, g: UnitState, p: MatchProfile) -> Dictionary:
	var path: LanePath = state.lane_paths[team][int(loc["lane"])]
	var s := float(loc["s"])
	while s > p.rally_s_m and path.pos_at(s).distance_to(g.pos) < p.gate_stage_m:
		s -= p.stall_sample_m
	s = maxf(s, p.rally_s_m)
	return {"s": s, "pos": path.pos_at(s)}


## Per lane the path distance of the `front_rank`-th most advanced armed vehicle of the team's waves (-1 = none), as the bots' lane goal reads it.
func _fronts(state: MatchState, team: int, p: MatchProfile) -> Array[float]:
	var lists: Array = []
	for i in (state.lane_paths[team] as Array).size():
		lists.append([] as Array[float])
	for u in state.units:
		if u.team != team or u.lane < 0 or not u.is_active() or u.def.gun == null or u.lane >= lists.size():
			continue
		(lists[u.lane] as Array).append(u.path_s)
	var out: Array[float] = []
	for l: Array in lists:
		if l.is_empty():
			out.append(-1.0)
		else:
			l.sort()
			out.append(float(l[maxi(l.size() - p.front_rank, 0)]))
	return out

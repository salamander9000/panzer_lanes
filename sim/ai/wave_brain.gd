class_name WaveBrain
extends RefCounted
## The brain of wave vehicles and armed structures (design/specs/progression.md "Waves"). Pure and deterministic: it reads the
## whole state but only **targets what the unit's team sees** ([method Vision.team_visible_units], [method
## Vision.team_visible_enemies]), and it makes no random draw.
##
## Every `think_s` (a whole number of ticks, all units on the same ticks) an armed unit picks its target from what its team
## sees and can reach: in the weapon's range (`max_range_m`, measured to the target's near side) and inside its arc (hull heading
## +- half the arc). Priority: enemy wave vehicles, then bunkers, then the HQ (only while it can be damaged,
## [method Depots.hq_damageable]), then enemy tanks; within a class the nearest (centre to centre), then the lowest id. A target
## that died is dropped at once. **Movement** (vehicles only, kinematic along the lane path): a unit with a target stands still
## (and counts its `deploy_s` down, which restarts when it moves again); otherwise it walks the lane at its speed, keeping
## `follow_gap_m` (path distance) behind the active friendly vehicle of its lane column (fan-out slot) released just before it (the one ahead; nobody
## overtakes in a column, so id order is path order), and stops at the end of the
## path, where it fights what it sees (the enemy bunkers and HQ). The heading follows the path at the unit's turn rate. Trucks
## have no weapon: they never stop for a target (none are in the waves for now, ADR 0043). **A vehicle yields to tanks**: it waits
## rather than step into a tank's hull ([method Collision.unit_blocked_by_tank]), and [Collision] pushes it out when a tank drives onto it; a pushed unit is `displaced` and walks back to its path at its speed ([method _return_to_path]).
##
## Step 2b of [method Match.step] (after tank movement); firing is [UnitFire], step 5b.

## Shared answer of [method target_of] for a unit without a target (never changed by callers).
const _NO_TARGET: Dictionary = {}


## One tick: targets, then movement of every active vehicle (unit id order).
static func step(state: MatchState, rules: SimRules) -> void:
	var think := state.tick % state.match_rules.think_ticks == 0
	var views: Dictionary = {}   # team -> {units: the visible units, tanks: ids}, computed once per thinking tick and team
	for u in state.units:
		if not u.is_active() or u.def.gun == null:
			continue
		if u.target_id >= 0 and not _target_exists(state, u):
			u.target_kind = UnitState.NO_TARGET
			u.target_id = -1
		if think:
			_pick(state, u, views)
	_move_all(state, rules)


## True when [param u]'s target still exists (what `not target_of(...).is_empty()` says, without building the dictionary).
static func _target_exists(state: MatchState, u: UnitState) -> bool:
	if u.target_id < 0:
		return false
	if u.target_kind == "tank":
		return u.target_id < state.tanks.size() and state.tanks[u.target_id].alive
	var v := state.unit(u.target_id)
	return v != null and v.is_active()


## Where unit [param u]'s target is: `{}` when it has none (or it is gone), else `{pos, radius, height, kind, id}`: `radius` the
## half of its smaller footprint side (range is measured to the near side), `height` its hit-box height (aim height =
## `aim_hull_frac` x height).
static func target_of(state: MatchState, u: UnitState) -> Dictionary:
	if u.target_id < 0:
		return _NO_TARGET
	if u.target_kind == "tank":
		if u.target_id >= state.tanks.size():
			return _NO_TARGET
		var t := state.tanks[u.target_id]
		if not t.alive:
			return _NO_TARGET
		return {"kind": "tank", "id": t.id, "pos": t.pos, "radius": 0.5 * minf(t.def.hull_length_m, t.def.hull_width_m),
			"height": t.def.hull_height_m}
	var v := state.unit(u.target_id)
	if v == null or not v.is_active():
		return _NO_TARGET
	return {"kind": "unit", "id": v.id, "pos": v.pos, "radius": 0.5 * minf(v.def.length_m, v.def.width_m),
		"height": v.def.height_m}


## True when [param u]'s weapon can engage a target at [param tpos] (near side [param tradius] m closer): in range and inside the
## arc round the hull heading.
static func engageable(u: UnitState, tpos: Vector2, tradius: float) -> bool:
	var gun := u.def.gun
	if u.pos.distance_to(tpos) - tradius > gun.max_range_m:
		return false
	if u.def.arc_rad < TAU - 1.0e-6:
		var bearing := SimMath.heading_of(tpos - u.pos)
		if absf(SimMath.angle_diff(u.heading, bearing)) > u.def.arc_rad * 0.5:
			return false
	return true


static func _pick(state: MatchState, u: UnitState, views: Dictionary) -> void:
	if not views.has(u.team):
		var seen_units: Array[UnitState] = []   # the visible units that still exist (the state does not change while the brain thinks)
		for id in Vision.team_visible_units(state, u.team):
			var seen := state.unit(id)
			if seen != null and seen.is_active():
				seen_units.append(seen)
		views[u.team] = {"units": seen_units, "tanks": Vision.team_visible_enemies(state, u.team)}
	var view: Dictionary = views[u.team]
	var best_prio := 99
	var best_dist := INF
	var best_kind := UnitState.NO_TARGET
	var best_id := -1
	for v: UnitState in view["units"]:
		var prio := 0
		if v.def.kind == UnitDef.KIND_BUNKER:
			prio = 1
		elif v.def.kind == UnitDef.KIND_HQ:
			if not Depots.hq_damageable(state, v.team):
				continue
			prio = 2
		if prio > best_prio or not engageable(u, v.pos, 0.5 * minf(v.def.length_m, v.def.width_m)):
			continue
		var d := u.pos.distance_to(v.pos)
		if prio < best_prio or d < best_dist:
			best_prio = prio
			best_dist = d
			best_kind = "unit"
			best_id = v.id
	if best_prio > 2:
		for id: int in view["tanks"]:
			var t := state.tanks[id]
			if not engageable(u, t.pos, 0.5 * minf(t.def.hull_length_m, t.def.hull_width_m)):
				continue
			var d := u.pos.distance_to(t.pos)
			if d < best_dist or best_id < 0:
				best_prio = 3
				best_dist = d
				best_kind = "tank"
				best_id = t.id
	u.target_kind = best_kind
	u.target_id = best_id


## True when [param u]'s target is within `stop_range_frac` of its weapon range (near side): time to stand and fire.
static func _close_enough(state: MatchState, u: UnitState) -> bool:
	if u.target_id < 0:
		return false
	var tpos: Vector2
	var tradius: float
	if u.target_kind == "tank":
		if u.target_id >= state.tanks.size():
			return false
		var t := state.tanks[u.target_id]
		if not t.alive:
			return false
		tpos = t.pos
		tradius = 0.5 * minf(t.def.hull_length_m, t.def.hull_width_m)
	else:
		var v := state.unit(u.target_id)
		if v == null or not v.is_active():
			return false
		tpos = v.pos
		tradius = 0.5 * minf(v.def.length_m, v.def.width_m)
	return u.pos.distance_to(tpos) - tradius <= u.def.gun.max_range_m * state.match_rules.stop_range_frac


static func _move_all(state: MatchState, rules: SimRules) -> void:
	# the unit ahead of a vehicle is the active friendly vehicle of its lane released before it (the previous id): the follow gap
	# means nobody overtakes, so id order is path order
	var ahead: Dictionary = {}   # (lane * 2 + team) * fan_slots + slot -> the last vehicle of that lane seen in id order
	var gap := state.match_rules.follow_gap_m
	for u in state.units:
		if not u.is_active() or u.is_structure():
			continue
		var key := (u.lane * 2 + u.team) * state.match_rules.fan_slots + u.slot
		var front: UnitState = ahead.get(key)
		ahead[key] = u
		u.prev_pos = u.pos
		u.prev_heading = u.heading
		var def := u.def
		var path: LanePath = state.lane_paths[u.team][u.lane]
		var stop := def.gun != null and u.target_id >= 0 and _close_enough(state, u)
		if def.deploy_s > 0.0:
			u.deploy_left_s = maxf(u.deploy_left_s - rules.dt, 0.0) if stop else def.deploy_s
		var step_m := 0.0
		var new_pos := u.pos
		var new_heading := u.heading
		var was_displaced := u.displaced
		if was_displaced:   # a tank pushed it off its path: it walks back at its speed, path_s stays (a standing unit stays where it is)
			if not stop:
				step_m = _return_to_path(state, u, rules, path)
		elif not stop and u.path_s < path.length:
			step_m = def.speed_mps * rules.dt
			if front != null:
				step_m = minf(step_m, maxf(front.path_s - u.path_s - gap, 0.0))
			if step_m > 0.0:   # a standing unit keeps its place and heading (the path lookups are the cost of this loop)
				var next_s := minf(u.path_s + step_m, path.length)
				new_pos = path.pos_offset(next_s, LanePath.slot_offset(u.slot, state.match_rules.fan_spacing_m))
				var want := SimMath.heading_of(path.dir_at(next_s))
				var turn := def.turn_rad_s * rules.dt
				new_heading = SimMath.wrap_angle(u.heading + clampf(SimMath.angle_diff(u.heading, want), -turn, turn))
				if Collision.unit_blocked_by_tank(state, u, new_pos, new_heading):
					step_m = 0.0   # a unit yields to a tank: it waits instead of walking into the hull (ADR 0043)
				else:
					u.path_s = next_s
		u.speed = step_m / rules.dt
		if step_m > 0.0 and not was_displaced:
			u.pos = new_pos
			u.heading = new_heading


## One tick of a displaced vehicle ([member UnitState.displaced]) walking back to its path position: [param u] moves at most `speed_mps x dt`
## straight towards it (heading turning to the path's), or slides along one axis when that step would enter an obstacle, water or the map
## edge ([method Collision.unit_hull_clear]); it waits while the step would enter a tank's hull; when every step is blocked by the terrain it
## jumps back to the path position (the one rare jump, never into a tank). Returns the distance moved (m); clears `displaced` on arrival.
static func _return_to_path(state: MatchState, u: UnitState, rules: SimRules, path: LanePath) -> float:
	var base := path.pos_offset(u.path_s, LanePath.slot_offset(u.slot, state.match_rules.fan_spacing_m))
	var want := SimMath.heading_of(path.dir_at(u.path_s))
	var turn := u.def.turn_rad_s * rules.dt
	var heading := SimMath.wrap_angle(u.heading + clampf(SimMath.angle_diff(u.heading, want), -turn, turn))
	var to := base - u.pos
	var dist := to.length()
	var step := minf(u.def.speed_mps * rules.dt, dist)
	if step <= 0.0 and dist > 0.0:
		return 0.0   # a unit that cannot move (speed 0) stays where it was put
	var d := to if dist <= step else to / dist * step
	var candidates: Array[Vector2] = [u.pos + d]
	if dist > step:   # (a slide along an axis the step does not move on is no move)
		if absf(d.x) > 1.0e-9:
			candidates.append(u.pos + Vector2(d.x, 0.0))
		if absf(d.y) > 1.0e-9:
			candidates.append(u.pos + Vector2(0.0, d.y))
	for i in candidates.size():
		var cand := candidates[i]
		if Collision.unit_blocked_by_tank(state, u, cand, heading):
			if i == 0:
				return 0.0   # a tank is in the way: wait
			continue
		if Collision.unit_hull_clear(state, Obb.make(cand, heading, u.def.length_m, u.def.width_m).to_poly()):
			return _settle(u, cand, heading, base)
	# blocked by the terrain on every side: back to the path position, unless a tank stands there
	if dist > step and not Collision.unit_blocked_by_tank(state, u, base, heading):
		return _settle(u, base, heading, base)
	return 0.0


static func _settle(u: UnitState, pos: Vector2, heading: float, base: Vector2) -> float:
	var moved := u.pos.distance_to(pos)
	u.pos = pos
	u.heading = heading
	u.displaced = pos != base
	return moved

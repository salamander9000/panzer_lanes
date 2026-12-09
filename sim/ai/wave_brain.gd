class_name WaveBrain
extends RefCounted
## The brain of wave vehicles and armed structures (design/specs/progression.md "Waves"). Pure and deterministic: it reads the
## whole state but only **targets what the unit's team sees** ([method Vision.team_visible_units], [method
## Vision.team_visible_enemies]), and it makes no random draw.
##
## Every `think_s` (a whole number of ticks, all units on the same ticks) an armed unit picks its target from what its team
## sees and can reach: in the weapon's range (`max_range_m`, measured to the target's near side) and inside its arc (hull heading
## +- half the arc). Priority: the unit's `weapon.target_priority` (ADR 0063; classes `vehicle`, `structure`, `tank`, unlisted ones after the listed in the
## default order); without it enemy wave vehicles, then bunkers, then the HQ, then enemy tanks. A structure class means the bunkers first, then the HQ
## (only while it can be damaged, [method Depots.hq_damageable]); within a class the nearest (centre to centre), then the lowest id. A target
## that died is dropped at once. **Movement** (vehicles only, kinematic along the lane path): a unit with a target stands still
## (and counts its `deploy_s` down, which restarts when it moves again); otherwise it walks the lane at its speed, keeping
## `follow_gap_m` (path distance) behind the active friendly vehicle of its lane column (fan-out slot) released just before it (the one ahead; nobody
## overtakes in a column, so id order is path order), and stops at the end of the
## path, where it fights what it sees (the enemy bunkers and HQ). The heading follows the path at the unit's turn rate. Trucks
## have no weapon: they never stop for a target (none are in the waves for now, ADR 0043). **A vehicle yields to tanks**: it does not
## step into a tank's hull ([method Collision.unit_blocked_by_tank]; it steers round or passes through, below), and [Collision] pushes it out when a tank drives onto it; a pushed unit is `displaced` and walks back to its path at its speed ([method _return_to_path]).
## **A tank never blocks a lane** (ADR 0048): a walking vehicle looks `avoid_look_m` ahead and, when a tank (own or enemy) stands in its corridor, steers
## round it ([member UnitState.lateral_m], [method _steer], then eased back to its column); when a tank still blocked its step for `pass_through_after_s`
## in a row ([member UnitState.held_ticks]) it passes through that tank ([member UnitState.pass_tanks]) until their footprints are `pass_clear_m` apart.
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
	var def := u.def
	var best_prio := 99
	var best_dist := INF
	var best_kind := UnitState.NO_TARGET
	var best_id := -1
	for v: UnitState in view["units"]:
		if v.def.kind == UnitDef.KIND_HQ and not Depots.hq_damageable(state, v.team):
			continue
		var prio := def.target_rank(v.def.kind)
		if prio > best_prio or not engageable(u, v.pos, 0.5 * minf(v.def.length_m, v.def.width_m)):
			continue
		var d := u.pos.distance_to(v.pos)
		if prio < best_prio or d < best_dist:
			best_prio = prio
			best_dist = d
			best_kind = "unit"
			best_id = v.id
	var tank_prio := def.target_rank(&"tank")
	if best_prio >= tank_prio:   # (in the default order a tank is only looked at when no unit is in reach)
		for id: int in view["tanks"]:
			var t := state.tanks[id]
			if not engageable(u, t.pos, 0.5 * minf(t.def.hull_length_m, t.def.hull_width_m)):
				continue
			var d := u.pos.distance_to(t.pos)
			if best_id < 0 or tank_prio < best_prio or d < best_dist:
				best_prio = tank_prio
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
	var frac := u.def.stop_range_frac if u.def.stop_range_frac > 0.0 else state.match_rules.stop_range_frac   # a unit may stop at its own fraction (siege, ADR 0063)
	return u.pos.distance_to(tpos) - tradius <= u.def.gun.max_range_m * frac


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
		var mr := state.match_rules
		if not u.pass_tanks.is_empty():
			_prune_pass(u, state)
		var hit: Array = []   # [pos, heading] of the step a tank blocked this tick (empty = no tank held it up)
		if was_displaced:   # a tank pushed it off its path: it walks back at its speed, path_s stays (a standing unit stays where it is)
			if not stop:
				step_m = _return_to_path(state, u, rules, path, hit)
		elif not stop and u.path_s < path.length:
			step_m = def.speed_mps * rules.dt
			if front != null:
				step_m = minf(step_m, maxf(front.path_s - u.path_s - gap, 0.0))
			if step_m > 0.0:   # a standing unit keeps its place and heading (the path lookups are the cost of this loop)
				var next_s := minf(u.path_s + step_m, path.length)
				var slot_off := LanePath.slot_offset(u.slot, mr.fan_spacing_m)
				var lat := u.lateral_m
				var lat_new := _steer(state, u, path, next_s, slot_off, step_m)
				var tries: Array[float] = [lat_new]
				if lat_new != lat:
					tries.append(lat)   # (the sideways step first, the old offset when that one is blocked)
				var picked := false
				for cand_lat in tries:
					new_pos = path.pos_offset(next_s, slot_off + cand_lat)
					var want := SimMath.heading_of(path.dir_at(next_s) if cand_lat == lat else new_pos - u.pos)
					var turn := def.turn_rad_s * rules.dt
					new_heading = SimMath.wrap_angle(u.heading + clampf(SimMath.angle_diff(u.heading, want), -turn, turn))
					if cand_lat != lat and cand_lat != 0.0 \
							and not Collision.unit_hull_clear(state, Obb.make(new_pos, new_heading, def.length_m, def.width_m).to_poly()):
						continue   # (a sideways step into a wall is no step; staying on the old offset is tried next)
					if Collision.unit_blocked_by_tank(state, u, new_pos, new_heading):
						if hit.is_empty():
							hit = [new_pos, new_heading]   # (the first try: the one the unit wants)
						continue
					u.path_s = next_s
					u.lateral_m = cand_lat
					picked = true
					break
				if not picked:
					step_m = 0.0   # a unit yields to a tank: it waits instead of walking into the hull (ADR 0043)
				else:
					hit = []
		u.speed = step_m / rules.dt
		if step_m > 0.0 and not was_displaced:
			u.pos = new_pos
			u.heading = new_heading
		if hit.is_empty():
			u.held_ticks = 0
		else:
			u.held_ticks += 1
			if mr.pass_through_ticks > 0 and u.held_ticks >= mr.pass_through_ticks:   # held up long enough: pass through the blocking tank(s)
				for tid in Collision.blocking_tanks(state, u, hit[0], hit[1]):
					u.pass_tanks.append(tid)
				u.pass_tanks.sort()
				u.held_ticks = 0


## Ends the passing of the tanks of [param u] that are gone (dead) or whose footprint is `pass_clear_m` or more from the vehicle's.
static func _prune_pass(u: UnitState, state: MatchState) -> void:
	var grow := 2.0 * state.match_rules.pass_clear_m
	var poly := Obb.make(u.pos, u.heading, u.def.length_m + grow, u.def.width_m + grow).to_poly()
	var keep := PackedInt32Array()
	for tid in u.pass_tanks:
		var t := state.tanks[tid]
		if t.alive and Collision.sat(poly, t.hull_obb().to_poly())["hit"]:
			keep.append(tid)
	u.pass_tanks = keep


## The new sideways offset of walking vehicle [param u] for its step to path distance [param next_s] (design: ADR 0048): the offset it wants
## ([method _want_lateral]) approached by at most `avoid_slope` x the step walked. Unchanged (and cheap) with no tank near and the unit on its column.
static func _steer(state: MatchState, u: UnitState, path: LanePath, next_s: float, slot_off: float, step_m: float) -> float:
	var mr := state.match_rules
	var lat := u.lateral_m
	var near: Array[ConvexPoly] = []
	var reach := mr.avoid_look_m + 2.0 * mr.avoid_margin_m + u.def.bound_radius_m + 1.0
	for t in state.tanks:
		if t.alive and t.pos.distance_to(u.pos) <= reach + t.def.bound_radius_m and not u.pass_tanks.has(t.id):
			near.append(t.hull_obb().to_poly())
	if near.is_empty() and lat == 0.0:
		return 0.0
	var target := _want_lateral(state, u, path, next_s, slot_off, near)
	var most := mr.avoid_slope * step_m
	return lat + clampf(target - lat, -most, most)


## The sideways offset (from the lane column) vehicle [param u] heads for: 0 when its corridor along the path is free of the tank hulls
## [param near], else the smallest |offset| (steps of `avoid_step_m` up to `avoid_max_offset_m`, the side nearer its current offset first, right
## first on a tie) whose corridor is free of tanks and terrain and that it can reach sideways without crossing terrain (a side is given up at its
## first offset that meets terrain); 0 when there is none (it holds the path and is held up).
static func _want_lateral(state: MatchState, u: UnitState, path: LanePath, next_s: float, slot_off: float, near: Array[ConvexPoly]) -> float:
	var mr := state.match_rules
	if near.is_empty() or _corridor_clear(state, u, path, next_s, slot_off, 0.0, near):
		return 0.0
	var no_tanks: Array[ConvexPoly] = []
	var open_right := true
	var open_left := true
	var k_max := floori(mr.avoid_max_offset_m / mr.avoid_step_m + 1.0e-6)
	for k in range(1, k_max + 1):
		var a := float(k) * mr.avoid_step_m
		var first := a if absf(a - u.lateral_m) <= absf(-a - u.lateral_m) else -a
		var order: Array[float] = [first, -first]
		for o in order:
			if (o > 0.0 and not open_right) or (o < 0.0 and not open_left):
				continue
			if not _corridor_clear(state, u, path, next_s, slot_off, o, no_tanks, true):
				if o > 0.0:
					open_right = false
				else:
					open_left = false
			elif _corridor_clear(state, u, path, next_s, slot_off, o, near):
				return o
	return 0.0


## True when the vehicle's hull (grown by `avoid_margin_m` all round), walked along the path from [param next_s] for `avoid_look_m` at
## [param offset] m from the lane column, touches none of the tank hulls [param near]; with [param terrain] it checks obstacles, water and the map
## edge instead (the tanks of [param near] are not looked at then).
static func _corridor_clear(state: MatchState, u: UnitState, path: LanePath, next_s: float, slot_off: float, offset: float,
		near: Array[ConvexPoly], terrain: bool = false) -> bool:
	var mr := state.match_rules
	var grow := 2.0 * mr.avoid_margin_m
	var spacing := maxf(0.5 * u.def.length_m, 0.5)
	var n := ceili(mr.avoid_look_m / spacing)
	for k in n + 1:
		var s := next_s + float(k) * spacing
		var poly := Obb.make(path.pos_offset(s, slot_off + offset), SimMath.heading_of(path.dir_at(s)),
				u.def.length_m + grow, u.def.width_m + grow).to_poly()
		for h in near:
			if Collision.sat(poly, h)["hit"]:
				return false
		if terrain and not Collision.unit_hull_clear(state, poly):
			return false
	return true


## One tick of a displaced vehicle ([member UnitState.displaced]) walking back to its path position: [param u] moves at most `speed_mps x dt`
## straight towards it (heading turning to the path's), or slides along one axis when that step would enter an obstacle, water or the map
## edge ([method Collision.unit_hull_clear]); it waits while the step would enter a tank's hull; when every step is blocked by the terrain it
## jumps back to the path position (the one rare jump, never into a tank). Returns the distance moved (m); clears `displaced` on arrival. A step a tank
## blocked is put into [param hit] as `[pos, heading]`.
static func _return_to_path(state: MatchState, u: UnitState, rules: SimRules, path: LanePath, hit: Array) -> float:
	var base := path.pos_offset(u.path_s, LanePath.slot_offset(u.slot, state.match_rules.fan_spacing_m) + u.lateral_m)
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
				hit.append_array([cand, heading])
				return 0.0   # a tank is in the way: wait
			continue
		if Collision.unit_hull_clear(state, Obb.make(cand, heading, u.def.length_m, u.def.width_m).to_poly()):
			return _settle(u, cand, heading, base)
	# blocked by the terrain on every side: back to the path position, unless a tank stands there
	if dist > step:
		if not Collision.unit_blocked_by_tank(state, u, base, heading):
			return _settle(u, base, heading, base)
		hit.append_array([base, heading])
	return 0.0


static func _settle(u: UnitState, pos: Vector2, heading: float, base: Vector2) -> float:
	var moved := u.pos.distance_to(pos)
	u.pos = pos
	u.heading = heading
	u.displaced = pos != base
	return moved

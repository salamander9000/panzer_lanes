class_name Collision
extends RefCounted
## Tank collisions: SAT push-out of hull boxes against obstacles, water, wrecks (they block movement only, ADR 0043), other tanks
## and the map bounds (design/specs/architecture.md "World and coordinates"). Deterministic: tanks by id, pairs i < j, obstacles in
## map order, then water in map order, then wrecks in creation order.
##
## **Wave vehicles yield to tanks** (match mode, ADR 0043): a tank is never moved, slowed or turned by a unit. After the tank
## passes, every active vehicle that overlaps a tank hull is pushed out of it along the minimum-translation axis (the unit takes
## the whole separation; units by id, the pushes of the tanks it overlaps are added up and applied once, so the result does not depend
## on the tank order), and [method WaveBrain] does not let a vehicle walk into a tank ([method unit_blocked_by_tank]). A push never
## puts a vehicle into an obstacle, water or out of the map ([method unit_hull_clear]; it slides sideways, else the unit stays). The pushed
## unit is `displaced`: it stays where it was put and walks back to its path at its own speed ([method WaveBrain], no jump).
## The `collision` event (`obstacle` `unit_<id>`) is still emitted when a contact begins.

## Fixed number of relaxation passes per tick (pushes can push into a second obstacle).
const ITERATIONS: int = 4
## A pushed tank ends this far (metres) clear of what it hit, so it does not re-touch it by float noise.
const PUSH_SKIN: float = 1.0e-4
## Wave vehicles farther than the two bound radii plus this (m) from a tank are not tested against it in a tick. It must exceed
## the most a tank or vehicle can move within one tick (top speed x dt, about 0.4 m, plus the push-outs of the
## [constant ITERATIONS] passes, each well under a metre); 4 m leaves a wide margin.
const UNIT_NEAR_MARGIN_M: float = 4.0
## Passes of the unit push-out per tick (a push along one tank's axis can leave a small overlap with a second tank).
const UNIT_YIELD_PASSES: int = 2


## Separating-axis test of two convex polygons. Returns `{hit: false}` or `{hit: true, normal, depth, point}`:
## `normal` is the unit minimum-translation axis pointing from [param b] towards [param a], `depth` the overlap on
## it, `point` the vertex of [param a] that is deepest inside [param b].
static func sat(a: ConvexPoly, b: ConvexPoly) -> Dictionary:
	if a.max_pt.x < b.min_pt.x or b.max_pt.x < a.min_pt.x or a.max_pt.y < b.min_pt.y or b.max_pt.y < a.min_pt.y:
		return {"hit": false}
	var best_depth := INF
	var best_n := Vector2.ZERO
	var na := a.normals.size()
	for i in na + b.normals.size():
		var axis := a.normals[i] if i < na else b.normals[i - na]
		var a_min := INF
		var a_max := -INF
		for p in a.points:
			var v := axis.dot(p)
			a_min = minf(a_min, v)
			a_max = maxf(a_max, v)
		var b_min := INF
		var b_max := -INF
		for p in b.points:
			var v := axis.dot(p)
			b_min = minf(b_min, v)
			b_max = maxf(b_max, v)
		var depth := minf(a_max - b_min, b_max - a_min)
		if depth <= 0.0:
			return {"hit": false}
		if depth < best_depth:
			best_depth = depth
			best_n = axis
	if (a.centroid - b.centroid).dot(best_n) < 0.0:
		best_n = -best_n
	var point := a.points[0]
	var lowest := INF
	for p in a.points:
		var v := best_n.dot(p)
		if v < lowest:
			lowest = v
			point = p
	return {"hit": true, "normal": best_n, "depth": best_depth, "point": point}


## One tick of tank collision. Pushes tanks out (state positions change), multiplies speeds by the keep factors
## once per contact per tick and appends a `collision` event for every contact that was not present in the previous
## tick (`state.contacts`, which this updates). Each tank's hull polygon is built once per pass and rebuilt only
## when the tank is pushed; contact keys are built only after a SAT hit.
static func resolve_all(state: MatchState, rules: SimRules, events: Array[SimEvent]) -> void:
	var previous: Dictionary = {}
	for key in state.contacts:
		previous[key] = true
	var now: Dictionary = {}
	var tanks := state.tanks
	var map := state.map
	var hulls: Array[ConvexPoly] = []
	hulls.resize(tanks.size())
	for _iter in ITERATIONS:
		var moved := false
		for t in tanks:
			hulls[t.id] = t.hull_obb().to_poly() if t.alive else null
		for t in tanks:
			if not t.alive:
				continue
			for ob in map.obstacles:
				if _tank_vs_poly(t, hulls, ob.poly, ob.id, state, rules, previous, now, events):
					moved = true
			for wa in map.water:   # tanks cannot cross water (shells and sight do)
				if _tank_vs_poly(t, hulls, wa.poly, wa.id, state, rules, previous, now, events):
					moved = true
			for w in state.wrecks:
				if _tank_vs_poly(t, hulls, w.poly, w.id, state, rules, previous, now, events):
					moved = true
			if _tank_vs_bounds(t, hulls, state, rules, previous, now, events):
				moved = true
		for i in tanks.size():
			if not tanks[i].alive:
				continue
			for j in range(i + 1, tanks.size()):
				if tanks[j].alive and _tank_vs_tank(tanks[i], tanks[j], hulls, state, rules, previous, now, events):
					moved = true
		if not moved:
			break
	if not state.units.is_empty():
		_units_yield(state, previous, now, events)
	var keys: Array[String] = []
	for key: String in now:
		keys.append(key)
	keys.sort()
	state.contacts = keys


## Match mode: every active wave vehicle that overlaps a living tank's hull is pushed out of it (the unit takes all of the
## separation, the tank is never touched). Units by id; per unit the pushes of every overlapping tank (tanks by id) are added and applied once
## ([constant UNIT_YIELD_PASSES] passes), so two tanks on both sides of a unit do not make the result depend on their order. One `collision`
## event when a contact begins (key `u:<tank>:<unit>`).
static func _units_yield(state: MatchState, previous: Dictionary, now: Dictionary, events: Array[SimEvent]) -> void:
	var tank_polys: Array[ConvexPoly] = []
	tank_polys.resize(state.tanks.size())
	for u in state.units:
		if not u.is_active() or u.is_structure():
			continue
		for _pass in UNIT_YIELD_PASSES:
			var push := Vector2.ZERO
			var unit_poly: ConvexPoly = null
			for t in state.tanks:
				if not t.alive or t.pos.distance_to(u.pos) > t.def.bound_radius_m + u.def.bound_radius_m + UNIT_NEAR_MARGIN_M:
					continue
				if unit_poly == null:
					unit_poly = u.hull_obb().to_poly()
				if tank_polys[t.id] == null:
					tank_polys[t.id] = t.hull_obb().to_poly()
				var r := sat(unit_poly, tank_polys[t.id])
				if not r["hit"]:
					continue
				push += (r["normal"] as Vector2) * (float(r["depth"]) + PUSH_SKIN)
				var key := "u:%d:%d" % [t.id, u.id]
				if _touch(key, now) and not previous.has(key):
					events.append(SimEvent.new(state.tick, &"collision", {
						"a": t.id, "b": -1, "obstacle": "unit_%d" % u.id, "kind": "obstacle", "point": SimEvent.vec(r["point"]),
					}))
			if push == Vector2.ZERO:
				break
			_push_unit(state, u, push)


## Moves vehicle [param u] by [param push] when its hull is clear of obstacles, water and the map edge there ([method unit_hull_clear]); else
## sideways (either way, by the push and a hull length), else not at all (a unit squeezed between a tank and a wall stays; rare). Marks it displaced.
static func _push_unit(state: MatchState, u: UnitState, push: Vector2) -> void:
	var side := Vector2(-push.y, push.x).normalized() * (push.length() + u.def.length_m)
	for step: Vector2 in [push, side, -side]:
		if unit_hull_clear(state, Obb.make(u.pos + step, u.heading, u.def.length_m, u.def.width_m).to_poly()):
			u.pos += step
			u.displaced = true
			return


## True when a vehicle hull [param poly] lies inside the map and overlaps no obstacle and no water (what a tank cannot enter either):
## a pushed or returning wave vehicle must not end up in a house or outside the map.
static func unit_hull_clear(state: MatchState, poly: ConvexPoly) -> bool:
	var map := state.map
	if poly.min_pt.x < map.bounds_min.x or poly.min_pt.y < map.bounds_min.y or poly.max_pt.x > map.bounds_max.x or poly.max_pt.y > map.bounds_max.y:
		return false
	for ob in map.obstacles:
		if sat(poly, ob.poly)["hit"]:
			return false
	for wa in map.water:
		if sat(poly, wa.poly)["hit"]:
			return false
	return true


## True when vehicle [param u] standing at [param pos] with [param heading] would overlap a living tank's hull: [method WaveBrain]
## keeps it where it is then (a unit never walks into a tank, ADR 0043).
static func unit_blocked_by_tank(state: MatchState, u: UnitState, pos: Vector2, heading: float) -> bool:
	var poly: ConvexPoly = null
	for t in state.tanks:
		if not t.alive or t.pos.distance_to(pos) > t.def.bound_radius_m + u.def.bound_radius_m + UNIT_NEAR_MARGIN_M:
			continue
		if poly == null:
			poly = Obb.make(pos, heading, u.def.length_m, u.def.width_m).to_poly()
		if sat(poly, t.hull_obb().to_poly())["hit"]:
			return true
	return false


## True the first time this contact is seen in the tick.
static func _touch(key: String, now: Dictionary) -> bool:
	if now.has(key):
		return false
	now[key] = true
	return true


static func _tank_vs_poly(t: TankState, hulls: Array[ConvexPoly], poly: ConvexPoly, obstacle_id: String,
		state: MatchState, rules: SimRules, previous: Dictionary, now: Dictionary, events: Array[SimEvent]) -> bool:
	var r := sat(hulls[t.id], poly)
	if not r["hit"]:
		return false
	t.pos += (r["normal"] as Vector2) * (float(r["depth"]) + PUSH_SKIN)
	hulls[t.id] = t.hull_obb().to_poly()
	var key := "o:%d:%s" % [t.id, obstacle_id]
	if _touch(key, now):
		t.speed *= rules.speed_keep_mult
		if not previous.has(key):
			events.append(SimEvent.new(state.tick, &"collision", {
				"a": t.id, "b": -1, "obstacle": obstacle_id, "kind": "obstacle", "point": SimEvent.vec(r["point"]),
			}))
	return true


static func _tank_vs_bounds(t: TankState, hulls: Array[ConvexPoly], state: MatchState, rules: SimRules,
		previous: Dictionary, now: Dictionary, events: Array[SimEvent]) -> bool:
	var poly := hulls[t.id]
	var lo := state.map.bounds_min
	var hi := state.map.bounds_max
	var push := Vector2.ZERO
	var point := t.pos
	if poly.min_pt.x < lo.x:
		push.x = lo.x - poly.min_pt.x
		point.x = poly.min_pt.x
	elif poly.max_pt.x > hi.x:
		push.x = hi.x - poly.max_pt.x
		point.x = poly.max_pt.x
	if poly.min_pt.y < lo.y:
		push.y = lo.y - poly.min_pt.y
		point.y = poly.min_pt.y
	elif poly.max_pt.y > hi.y:
		push.y = hi.y - poly.max_pt.y
		point.y = poly.max_pt.y
	if push == Vector2.ZERO:
		return false
	t.pos += push + push.sign() * PUSH_SKIN
	hulls[t.id] = t.hull_obb().to_poly()
	var key := "b:%d" % t.id
	if _touch(key, now):
		t.speed *= rules.speed_keep_mult
		if not previous.has(key):
			events.append(SimEvent.new(state.tick, &"collision", {
				"a": t.id, "b": -1, "obstacle": "", "kind": "bounds", "point": SimEvent.vec(point),
			}))
	return true


static func _tank_vs_tank(a: TankState, b: TankState, hulls: Array[ConvexPoly], state: MatchState, rules: SimRules,
		previous: Dictionary, now: Dictionary, events: Array[SimEvent]) -> bool:
	var r := sat(hulls[a.id], hulls[b.id])
	if not r["hit"]:
		return false
	var share_a := rules.push_share(a.def.mass_class)
	var share_b := rules.push_share(b.def.mass_class)
	var total := share_a + share_b
	var frac_a := 0.5 if total <= 0.0 else share_a / total
	var push := (r["normal"] as Vector2) * (float(r["depth"]) + PUSH_SKIN)
	a.pos += push * frac_a
	b.pos -= push * (1.0 - frac_a)
	hulls[a.id] = a.hull_obb().to_poly()
	hulls[b.id] = b.hull_obb().to_poly()
	var key := "t:%d:%d" % [a.id, b.id]
	if _touch(key, now):
		a.speed *= rules.tank_speed_keep_mult
		b.speed *= rules.tank_speed_keep_mult
		if not previous.has(key):
			events.append(SimEvent.new(state.tick, &"collision", {
				"a": a.id, "b": b.id, "obstacle": "", "kind": "tank", "point": SimEvent.vec(r["point"]),
			}))
	return true

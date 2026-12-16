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
## The `collision` event (`obstacle` `unit_<id>`) is still emitted when a contact begins. ADR 0048: a unit that a tank held up for `pass_through_after_s`
## passes through that tank ([member UnitState.pass_tanks]): no push, no blocking until their footprints are apart ([WaveBrain] steers units round tanks first).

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
## The obstacles a tank can touch in a tick are looked up once per tank within this margin (m) of its hull box; a tank pushed farther than
## [constant NEAR_SLACK_M] from where the list was made gets the full scan for the rest of its turn. The hull is rigid, so its box moves
## by exactly the push: a box that did not meet the grown box then cannot meet the moved hull. Purely a speed-up, the pushes are the same.
const NEAR_MARGIN_M: float = 3.0
const NEAR_SLACK_M: float = 2.9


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
	var waters := map.water
	var water_bounds := map.water_bounds()
	var near_base: Array[Vector2] = []   # per tank: where its near lists were made
	near_base.resize(tanks.size())
	var near_obstacles: Array = []   # per tank: the obstacles near its hull, [Array][ObstacleDef] in map order (the spatial index of the map)
	near_obstacles.resize(tanks.size())
	var near_water: Array[PackedInt32Array] = []
	near_water.resize(tanks.size())
	for iter in ITERATIONS:
		var moved := false
		if iter == 0:   # a hull only changes when its tank is pushed, and every push rebuilds it: later passes reuse the polygons
			for t in tanks:
				hulls[t.id] = t.hull_obb().to_poly() if t.alive else null
		for t in tanks:
			if not t.alive:
				continue
			var hull := hulls[t.id]
			if iter == 0 or absf(t.pos.x - near_base[t.id].x) > NEAR_SLACK_M or absf(t.pos.y - near_base[t.id].y) > NEAR_SLACK_M:
				# the obstacles near the hull (grown by the margin), valid while the tank stays within NEAR_SLACK_M of where they were found
				near_base[t.id] = t.pos
				near_obstacles[t.id] = _near_obstacles(map, hull)
				near_water[t.id] = _near_boxes(water_bounds, hull)
			if _tank_vs_obstacles(t, hulls, near_obstacles, near_base[t.id], state, rules, previous, now, events):
				moved = true
			hull = hulls[t.id]
			if absf(t.pos.x - near_base[t.id].x) > NEAR_SLACK_M or absf(t.pos.y - near_base[t.id].y) > NEAR_SLACK_M:
				near_base[t.id] = t.pos   # the obstacles pushed it out of the range of the lists: make them again
				near_obstacles[t.id] = _near_obstacles(map, hull)
				near_water[t.id] = _near_boxes(water_bounds, hull)
			if _tank_vs_list(t, hulls, waters, water_bounds, near_water[t.id], near_base[t.id], state, rules, previous, now, events):   # no crossing water (shells and sight do)
				moved = true
			hull = hulls[t.id]
			for w in state.wrecks:
				var wp := w.poly
				if wp.max_pt.x < hull.min_pt.x or hull.max_pt.x < wp.min_pt.x \
						or wp.max_pt.y < hull.min_pt.y or hull.max_pt.y < wp.min_pt.y:
					continue
				if _tank_vs_poly(t, hulls, wp, w.id, state, rules, previous, now, events):
					moved = true
					hull = hulls[t.id]
			if _tank_vs_bounds(t, hulls, state, rules, previous, now, events):
				moved = true
		var n_tanks := tanks.size()
		for i in n_tanks:
			if not tanks[i].alive:
				continue
			for j in range(i + 1, n_tanks):
				if not tanks[j].alive:
					continue
				var ha := hulls[i]   # box reject inline (the hulls change when a pair is pushed, so read them fresh)
				var hb := hulls[j]
				if ha.max_pt.x < hb.min_pt.x or hb.max_pt.x < ha.min_pt.x or ha.max_pt.y < hb.min_pt.y or hb.max_pt.y < ha.min_pt.y:
					continue
				if _tank_vs_tank(tanks[i], tanks[j], hulls, state, rules, previous, now, events):
					moved = true
		if not moved:
			break
	if not state.scenery_hp.is_empty() and not state.units.is_empty():
		_units_touch_trees(state)   # wave vehicles plough through lone trees too
	if not state.scenery_contacts.is_empty():
		Scenery.apply_contacts(state, events)   # before the vehicles are pushed out: a freed tree does not hold them
	if not state.units.is_empty():
		_units_yield(state, previous, now, events)
	var keys: Array[String] = []
	for key: String in now:
		keys.append(key)
	keys.sort()
	state.contacts = keys


## Every active wave vehicle (by id) whose hull overlaps a standing tree or fence (`unit_break`: whatever its crush class; a wall never) notes it for [method Scenery.apply_contacts]
## (tanks noted theirs first). The candidates come from the map's spatial index (the cells under the unit's bounding circle), never from a scan of every tree.
static func _units_touch_trees(state: MatchState) -> void:
	var map := state.map
	for u in state.units:
		if not u.is_active() or u.is_structure():
			continue
		var r := u.def.bound_radius_m
		var poly: ConvexPoly = null
		for ob in map.obstacles_near(Vector2(u.pos.x - r, u.pos.y - r), Vector2(u.pos.x + r, u.pos.y + r)):
			if not ob.unit_break and not ob.contact_break:
				continue
			if poly == null:
				poly = u.hull_obb().to_poly()
			if sat(poly, ob.poly)["hit"]:
				Scenery.note_unit_contact(state, ob, u)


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
				if not u.pass_tanks.is_empty() and u.pass_tanks.has(t.id):
					continue   # the unit passes through this tank (ADR 0048)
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
	# only the obstacles whose box meets the hull's (the map's spatial index, in map order; the same answer as a test of every obstacle: `sat` starts with the same box test)
	for ob in map.obstacles_near(poly.min_pt, poly.max_pt):
		if ob.unit_break or ob.contact_break:
			continue   # a tree or fence yields to a vehicle too (it breaks on contact, [method _units_touch_trees])
		if sat(poly, ob.poly)["hit"]:
			return false
	var lo_x := poly.min_pt.x
	var lo_y := poly.min_pt.y
	var hi_x := poly.max_pt.x
	var hi_y := poly.max_pt.y
	var water := map.water_bounds()
	for i in water.size() >> 2:
		var o := i * 4
		if water[o + 2] < lo_x or water[o] > hi_x or water[o + 3] < lo_y or water[o + 1] > hi_y:
			continue
		if sat(poly, map.water[i].poly)["hit"]:
			return false
	return true


## True when vehicle [param u] standing at [param pos] with [param heading] would overlap a living tank's hull: [method WaveBrain]
## keeps it where it is then (a unit never walks into a tank, ADR 0043), except for the tanks it passes through
## ([member UnitState.pass_tanks], ADR 0048).
static func unit_blocked_by_tank(state: MatchState, u: UnitState, pos: Vector2, heading: float) -> bool:
	return not blocking_tanks(state, u, pos, heading, true).is_empty()


## The ids (ascending) of the living tanks whose hull vehicle [param u] would overlap standing at [param pos] with [param heading],
## not counting the tanks it passes through. [param first_only]: stop at the first one (a yes / no answer).
static func blocking_tanks(state: MatchState, u: UnitState, pos: Vector2, heading: float, first_only: bool = false) -> PackedInt32Array:
	var out := PackedInt32Array()
	var poly: ConvexPoly = null
	for t in state.tanks:
		if not t.alive or t.pos.distance_to(pos) > t.def.bound_radius_m + u.def.bound_radius_m + UNIT_NEAR_MARGIN_M:
			continue
		if not u.pass_tanks.is_empty() and u.pass_tanks.has(t.id):
			continue
		if poly == null:
			poly = Obb.make(pos, heading, u.def.length_m, u.def.width_m).to_poly()
		if sat(poly, t.hull_obb().to_poly())["hit"]:
			out.append(t.id)
			if first_only:
				break
	return out


## The indices (ascending) of the boxes in [param bounds] (4 numbers per box) that meet [param hull]'s box grown by [constant NEAR_MARGIN_M].
static func _near_boxes(bounds: PackedFloat64Array, hull: ConvexPoly) -> PackedInt32Array:
	var out := PackedInt32Array()
	var lo_x := hull.min_pt.x - NEAR_MARGIN_M
	var lo_y := hull.min_pt.y - NEAR_MARGIN_M
	var hi_x := hull.max_pt.x + NEAR_MARGIN_M
	var hi_y := hull.max_pt.y + NEAR_MARGIN_M
	for i in bounds.size() >> 2:
		var o := i * 4
		if bounds[o + 2] < lo_x or bounds[o] > hi_x or bounds[o + 3] < lo_y or bounds[o + 1] > hi_y:
			continue
		out.append(i)
	return out


## The standing obstacles near [param hull] (its box grown by [constant NEAR_MARGIN_M]), in map order: what the tank's collision tests this tick (valid while it stays within
## [constant NEAR_SLACK_M] of where the list was made). From the map's spatial index.
static func _near_obstacles(map: MapDef, hull: ConvexPoly) -> Array[ObstacleDef]:
	return map.obstacles_near(hull.min_pt - Vector2(NEAR_MARGIN_M, NEAR_MARGIN_M), hull.max_pt + Vector2(NEAR_MARGIN_M, NEAR_MARGIN_M))


## Tank [param t] against the obstacles of its near list (`near_store[t.id]`, made at [param base], in map order); true when it was pushed. A tree or fence that yields to any hull
## breaks at the end of the phase and does not push or slow the tank; an obstacle with a crush class is tested by [method Scenery.resolve_ram] at the first tick of the contact, **by each hull on its own
## momentum** whether or not another hull is already breaking it this tick (it breaks if any hull breaks it; a hull that cannot is stopped as by any obstacle); everything else pushes and slows. Pushed out of the range of the list: the list is made again and the walk goes on
## after the obstacle that did it (the same obstacles in the same order as a scan of all).
static func _tank_vs_obstacles(t: TankState, hulls: Array[ConvexPoly], near_store: Array, base: Vector2, state: MatchState, rules: SimRules,
		previous: Dictionary, now: Dictionary, events: Array[SimEvent]) -> bool:
	var moved := false
	var near: Array[ObstacleDef] = near_store[t.id]
	var k := 0
	while k < near.size():
		var ob := near[k]
		k += 1
		var hull := hulls[t.id]
		var p := ob.poly   # the box test of `sat` inline: most pairs are far apart
		if p.max_pt.x < hull.min_pt.x or hull.max_pt.x < p.min_pt.x or p.max_pt.y < hull.min_pt.y or hull.max_pt.y < p.min_pt.y:
			continue
		if ob.contact_break:   # yields to the hull: it breaks (at the end of the phase) and does not push or slow the tank (a class gives each hull its keep, once)
			var r := sat(hull, p)
			if r["hit"]:
				Scenery.note_contact(state, ob, t, r["normal"])
			continue
		if ob.crush_rule != null:
			if Scenery.passes_through(state, ob, t.id):
				continue   # this hull breaks it this tick: it drives on
			var key := "o:%d:%s" % [t.id, ob.id]
			if not previous.has(key) and not now.has(key):   # the first tick of a contact: this hull's own momentum decides, whatever another hull did to the obstacle this tick
				var r := sat(hull, p)
				if not r["hit"]:
					continue
				if Scenery.resolve_ram(state, ob, t, r["normal"], rules.speed_keep_mult, events):
					continue
		if _tank_vs_poly(t, hulls, p, ob.id, state, rules, previous, now, events, ob.crush_rule != null):
			moved = true
			if absf(t.pos.x - base.x) > NEAR_SLACK_M or absf(t.pos.y - base.y) > NEAR_SLACK_M:
				base = t.pos   # pushed out of the guaranteed range: the list is made again here, the walk goes on after this obstacle
				near = _near_obstacles(state.map, hulls[t.id])
				near_store[t.id] = near
				k = 0
				var index := state.map.obstacle_index()
				var here := index.order_of(ob)
				while k < near.size() and index.order_of(near[k]) <= here:
					k += 1
	return moved


## Tank [param t] against the boxes of [param list] (water) whose index is in [param near] (made at [param base], see [constant NEAR_MARGIN_M]); true when it was pushed.
## Leaving the slack mid-way finishes the list with every remaining index.
static func _tank_vs_list(t: TankState, hulls: Array[ConvexPoly], list: Array[ObstacleDef], bounds: PackedFloat64Array,
		near: PackedInt32Array, base: Vector2, state: MatchState, rules: SimRules, previous: Dictionary, now: Dictionary,
		events: Array[SimEvent]) -> bool:
	var moved := false
	var full := false
	var k := 0
	var n := near.size()
	var hull := hulls[t.id]
	while k < n:
		var i := k if full else near[k]
		k += 1
		var o := i * 4   # the box test of `sat` inline: most pairs are far apart
		if bounds[o + 2] < hull.min_pt.x or hull.max_pt.x < bounds[o] or bounds[o + 3] < hull.min_pt.y or hull.max_pt.y < bounds[o + 1]:
			continue
		var ob := list[i]
		if _tank_vs_poly(t, hulls, ob.poly, ob.id, state, rules, previous, now, events):
			moved = true
			hull = hulls[t.id]
			if not full and (absf(t.pos.x - base.x) > NEAR_SLACK_M or absf(t.pos.y - base.y) > NEAR_SLACK_M):
				full = true   # pushed out of the guaranteed range: every obstacle after this one gets the box test
				k = i + 1
				n = list.size()
	return moved


## True the first time this contact is seen in the tick.
static func _touch(key: String, now: Dictionary) -> bool:
	if now.has(key):
		return false
	now[key] = true
	return true


## [param graze_scaled] (scenery with a crush class): the slowdown follows how head-on the contact is, `speed x (1 - (1 - speed_keep_mult) x v_n / |speed|)`, so a hull
## sliding past a trunk with its flank is pushed aside and keeps its speed, and only a ram into it is stopped.
static func _tank_vs_poly(t: TankState, hulls: Array[ConvexPoly], poly: ConvexPoly, obstacle_id: String,
		state: MatchState, rules: SimRules, previous: Dictionary, now: Dictionary, events: Array[SimEvent], graze_scaled: bool = false) -> bool:
	var r := sat(hulls[t.id], poly)
	if not r["hit"]:
		return false
	t.pos += (r["normal"] as Vector2) * (float(r["depth"]) + PUSH_SKIN)
	hulls[t.id] = t.hull_obb().to_poly()
	var key := "o:%d:%s" % [t.id, obstacle_id]
	if _touch(key, now):
		var impact := Scenery.approach_speed(t, r["normal"])   # (before the slowdown: the bump the view shows)
		if graze_scaled and absf(t.speed) > 1.0e-9:
			t.speed *= 1.0 - (1.0 - rules.speed_keep_mult) * minf(impact / absf(t.speed), 1.0)
		else:
			t.speed *= rules.speed_keep_mult
		if not previous.has(key):
			events.append(SimEvent.new(state.tick, &"collision", {
				"a": t.id, "b": -1, "obstacle": obstacle_id, "kind": "obstacle", "point": SimEvent.vec(r["point"]), "impact_mps": impact,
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

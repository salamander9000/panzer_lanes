class_name Vision
extends RefCounted
## Sight rule (ADR 0016): the one place that decides what a tank can see. Pure, stateless, deterministic queries on a
## [MatchState]; bots perceive only through it and the view draws enemies only while the player's team sees them.
##
## A living viewer sees a target tank when the target's hull centre is within the viewer's `vision_m`
## ([member TankDef.vision_m], `<=`, so a target at exactly the range is seen) of the viewer's hull centre, and one of
## these lines crosses no `high` obstacle and no wreck (the target's own wreck does not hide it): pivot to pivot, hull
## centre to hull centre, the lower id's pivot to a hull corner of the higher id, the higher id's pivot to a hull corner
## of the lower id. The line test is the same whoever looks, so with equal `vision_m` sight is symmetric (A sees B
## exactly when B sees A); with different `vision_m` only the range part differs. `low` obstacles never block sight.
##
## **Statuses and smoke** (roadmap 2.4, [Abilities]): the range part is the viewer's `vision_m` plus its Observe bonus, at most
## `blinded.blind_sight_m` while the viewer is **blinded**, and at most `ambushed.sight_cap_m` for a target in **ambush**
## (active phase); still `<=`. The line part adds smoke: a line touching a formed [SmokeArea] (segment-circle distance below
## the radius) is blocked, unless both of its end points lie in that same cloud and are within `smoke.inside_sight_m` of each
## other (the allowance is per sight line, and the lines include the hull-corner ones, so two tanks facing each other in one
## cloud can see each other up to about 9 m centre to centre). Same lines as before, so sight stays symmetric for equal ranges. A blinded viewer's [method team_visible_enemies]
## contribution shrinks to its blind range; [method visible_enemies_for] is the one a player or bot should read (it also
## masks a blinded viewer's own picture of the team's union).
##
## [codeblock]
## if Vision.can_see(m.state, 1, 0): ...
## var ids := Vision.team_visible_enemies(m.state, 0)    # sorted tank ids the team sees
## [/codeblock]


## True when tank [param viewer_id] (alive) sees tank [param target_id] (alive or dead: a dead target is its wreck).
static func can_see(state: MatchState, viewer_id: int, target_id: int) -> bool:
	if viewer_id == target_id or viewer_id < 0 or target_id < 0:
		return false
	if viewer_id >= state.tanks.size() or target_id >= state.tanks.size():
		return false
	var me := state.tanks[viewer_id]
	var e := state.tanks[target_id]
	if not me.alive:
		return false
	if me.pos.distance_to(e.pos) > sight_range(state, me, e):
		return false
	var high := high_polys(state)
	var wrecks: Array[WreckState] = []
	for w in state.wrecks:
		if w.tank_id != e.id and w.tank_id != me.id:
			wrecks.append(w)
	# the line test does not depend on who looks: the same segments, always drawn from the lower id's point to the higher
	# id's, so that with equal ranges "A sees B" is exactly "B sees A"
	var lo := me if me.id < e.id else e
	var hi := e if me.id < e.id else me
	if not _blocked(state, lo.pivot(), hi.pivot(), high, wrecks):
		return true
	if not _blocked(state, lo.pos, hi.pos, high, wrecks):
		return true
	for c in hi.hull_obb().corners():
		if not _blocked(state, lo.pivot(), c, high, wrecks):
			return true
	for c in lo.hull_obb().corners():
		if not _blocked(state, c, hi.pivot(), high, wrecks):
			return true
	return false


## Ids of the living enemy tanks (other teams) that [param viewer_id] sees, ascending.
static func visible_enemies(state: MatchState, viewer_id: int) -> Array[int]:
	var out: Array[int] = []
	if viewer_id < 0 or viewer_id >= state.tanks.size():
		return out
	var team := state.tanks[viewer_id].team
	for t in state.tanks:
		if t.team != team and t.alive and can_see(state, viewer_id, t.id):
			out.append(t.id)
	return out


## Ids of the living enemy tanks of [param team] that any living tank of that team sees, ascending (the team's
## shared view; the duel view draws exactly these).
static func team_visible_enemies(state: MatchState, team: int) -> Array[int]:
	var out: Array[int] = []
	var viewers := unit_viewers(state, team)   # match mode: wave units and structures see too (empty otherwise)
	var high: Array[ConvexPoly] = []
	if not viewers.is_empty():
		high = high_polys(state)
	for t in state.tanks:
		if t.team == team or not t.alive:
			continue
		var seen := false
		for v in state.tanks:
			if v.team == team and v.alive and can_see(state, v.id, t.id):
				seen = true
				break
		if not seen and not viewers.is_empty():
			var wrecks := _wrecks_without(state, t.id)   # the list does not depend on the viewer
			for v in viewers:
				if _unit_sees_tank(state, v, t, high, wrecks):
					seen = true
					break
		if seen:
			out.append(t.id)
	return out


## The living enemy tanks the *player of tank [param viewer_id]* sees, ascending: the team's union
## ([method team_visible_enemies]); when the viewer is blinded only those within `blinded.blind_sight_m` of the viewer
## (a personal mask: its teammates keep their own picture). The enemies kept under that mask come from the team union:
## they are seen by normal team vision (some teammate or the viewer itself, with its usual line tests); there is no extra
## line check from the blinded viewer. A dead viewer gets the whole team union (spectating). The view and the bots read this one.
static func visible_enemies_for(state: MatchState, viewer_id: int) -> Array[int]:
	var out: Array[int] = []
	if viewer_id < 0 or viewer_id >= state.tanks.size():
		return out
	var me := state.tanks[viewer_id]
	var union := team_visible_enemies(state, me.team)
	if not me.alive or not Abilities.is_blinded(me) or state.ability_rules == null:
		return union
	var cap := state.ability_rules.blind_sight_m
	for id in union:
		if me.pos.distance_to(state.tanks[id].pos) <= cap:
			out.append(id)
	return out


## True when a living tank of [param team] has [param point] within its sight range (from its hull centre, `<=`; Observe
## adds, blinded caps) and a clear line from its turret pivot (no `high` obstacle, wreck or smoke), or an active wave unit /
## structure of the team has it within its `sight_m` with a clear line from its centre ([method unit_sees_point]). For things that
## are not tanks, e.g. a shell.
static func team_sees_point(state: MatchState, team: int, point: Vector2) -> bool:
	var high := high_polys(state)
	for v in state.tanks:
		if v.team != team or not v.alive:
			continue
		if v.pos.distance_to(point) > own_range(state, v):
			continue
		if not _blocked(state, v.pivot(), point, high, state.wrecks):
			return true
	for v in unit_viewers(state, team):
		if unit_sees_point(state, v, point, high):
			return true
	return false


## The viewer's own sight range (m): `vision_m` + binoculars ([method Items.sight_bonus]) + Observe, capped by the blind range while blinded.
static func own_range(state: MatchState, viewer: TankState) -> float:
	var r := viewer.def.vision_m + Items.sight_bonus(viewer)   # binoculars (match mode)
	var ar := state.ability_rules
	if ar == null:
		return r
	r += Abilities.sight_add(viewer, ar)
	if Abilities.is_blinded(viewer):
		r = minf(r, ar.blind_sight_m)
	return r


## The range at which [param viewer] can see [param target]: [method own_range], at most `ambushed.sight_cap_m` when
## the target is in active ambush.
static func sight_range(state: MatchState, viewer: TankState, target: TankState) -> float:
	var r := own_range(state, viewer)
	if state.ability_rules != null and Abilities.is_ambushed(target):
		r = minf(r, state.ability_rules.ambush_sight_cap_m)
	return r


## True when a formed smoke cloud blocks the line `a -> b` now (see the class comment for the same-cloud allowance).
static func smoke_blocked(state: MatchState, a: Vector2, b: Vector2) -> bool:
	if state.smokes.is_empty():
		return false
	var inside_m := state.ability_rules.smoke_inside_sight_m if state.ability_rules != null else 0.0
	for sm in state.smokes:
		if not sm.blocks_at(state.tick):
			continue
		if Sweep.point_segment_distance(sm.pos, a, b) >= sm.radius_m:
			continue
		if a.distance_to(sm.pos) < sm.radius_m and b.distance_to(sm.pos) < sm.radius_m and a.distance_to(b) <= inside_m:
			continue
		return true
	return false


## True when the line between the turret pivots of [param a] and [param b] is clear of `high` obstacles, wrecks and smoke
## (Repair Aura's line of sight).
static func line_clear(state: MatchState, a: TankState, b: TankState) -> bool:
	return not _blocked(state, a.pivot(), b.pivot(), high_polys(state), state.wrecks)


static func _blocked(state: MatchState, a: Vector2, b: Vector2, polys: Array[ConvexPoly], wrecks: Array[WreckState]) -> bool:
	return segment_blocked(a, b, polys, wrecks) or smoke_blocked(state, a, b)


## The `high` obstacle polygons of the state's map, in map order.
static func high_polys(state: MatchState) -> Array[ConvexPoly]:
	var out: Array[ConvexPoly] = []
	if state.map == null:
		return out
	for ob in state.map.obstacles:
		if ob.high:
			out.append(ob.poly)
	return out


## True when the segment `a -> b` crosses any of [param polys] or a wreck hull of [param wrecks].
static func segment_blocked(a: Vector2, b: Vector2, polys: Array[ConvexPoly], wrecks: Array[WreckState]) -> bool:
	var lo_x := minf(a.x, b.x)
	var lo_y := minf(a.y, b.y)
	var hi_x := maxf(a.x, b.x)
	var hi_y := maxf(a.y, b.y)
	for p in polys:   # the box test is inline: this runs for every pair of the wave brain's sight checks
		if p.max_pt.x < lo_x or p.min_pt.x > hi_x or p.max_pt.y < lo_y or p.min_pt.y > hi_y:
			continue
		if Sweep.segment_vs_poly(a, b, p)["hit"]:
			return true
	for w in wrecks:
		var p := w.poly
		if p.max_pt.x < lo_x or p.min_pt.x > hi_x or p.max_pt.y < lo_y or p.min_pt.y > hi_y:
			continue
		if Sweep.segment_vs_poly(a, b, p)["hit"]:
			return true
	return false


# --- wave units and structures (match mode): viewers and targets ----------------------------------------------------
# A unit / structure sees like a tank, with its own `sight_m` and the line from its centre: the target's centre within the
# range (`<=`), and a line to the target's centre (or, for a vehicle or tank target, to one of its hull corners) that crosses no
# `high` obstacle, wreck or smoke. A structure's own obstacle never blocks its sight, nor does the obstacle of a structure
# target. A tank in active ambush is only seen within `ambushed.sight_cap_m`. With no units nothing here is reached.


## The living, released units and structures of [param team] that can see (`sight_m` > 0), in id order. Also what the fog of war
## draws holes for: `u.pos` and `u.def.sight_m`.
static func unit_viewers(state: MatchState, team: int) -> Array[UnitState]:
	var out: Array[UnitState] = []
	for u in state.units:
		if u.team == team and u.is_active() and u.def.sight_m > 0.0:
			out.append(u)
	return out


## True when the unit / structure [param v] sees the ground point [param point] (range from its centre, clear line).
## [param high] = [method high_polys] when the caller has it.
static func unit_sees_point(state: MatchState, v: UnitState, point: Vector2, high: Array[ConvexPoly] = []) -> bool:
	if v.pos.distance_to(point) > v.def.sight_m:
		return false
	var polys := high if not high.is_empty() else high_polys(state)
	return not _blocked_skip(state, v.pos, point, polys, state.wrecks, v.own_poly, null)


## True when the unit / structure [param v] sees tank [param t] (alive): the ambush cap applies.
static func unit_sees_tank(state: MatchState, v: UnitState, t: TankState) -> bool:
	return _unit_sees_tank(state, v, t, high_polys(state), _wrecks_without(state, t.id))


## The wrecks except those of tank [param tank_id] (its own wreck does not hide it).
static func _wrecks_without(state: MatchState, tank_id: int) -> Array[WreckState]:
	var wrecks: Array[WreckState] = []
	for w in state.wrecks:
		if w.tank_id != tank_id:
			wrecks.append(w)
	return wrecks


static func _unit_sees_tank(state: MatchState, v: UnitState, t: TankState, high: Array[ConvexPoly],
		wrecks: Array[WreckState]) -> bool:
	var r := v.def.sight_m
	if state.ability_rules != null and Abilities.is_ambushed(t):
		r = minf(r, state.ability_rules.ambush_sight_cap_m)
	if v.pos.distance_to(t.pos) > r:
		return false
	return _line_seen(state, v.pos, v.own_poly, t.pos, t.hull_obb().corners(), null, high, wrecks)


## True when the unit / structure [param v] sees the unit / structure [param u] (a vehicle by centre or hull corner, a structure
## by its centre).
static func unit_sees_unit(state: MatchState, v: UnitState, u: UnitState) -> bool:
	if v.pos.distance_to(u.pos) > v.def.sight_m:
		return false
	return _line_seen(state, v.pos, v.own_poly, u.pos, _corners_of(u), u.own_poly, high_polys(state), state.wrecks)


## True when tank [param v] (alive) sees the unit / structure [param u] (its own sight range, line from its turret pivot).
static func tank_sees_unit(state: MatchState, v: TankState, u: UnitState) -> bool:
	if not v.alive or v.pos.distance_to(u.pos) > own_range(state, v):
		return false
	return _line_seen(state, v.pivot(), null, u.pos, _corners_of(u), u.own_poly, high_polys(state), state.wrecks)


## True when [param team] sees the active unit / structure [param u] of another team: one of its living tanks or one of its
## active units / structures does.
static func team_sees_unit(state: MatchState, team: int, u: UnitState) -> bool:
	if not u.is_active() or u.team == team:
		return false
	for v in state.tanks:
		if v.team == team and tank_sees_unit(state, v, u):
			return true
	for v in unit_viewers(state, team):
		if unit_sees_unit(state, v, u):
			return true
	return false


## Ids of the active enemy units and structures [param team] sees, ascending (the team's shared view; what the wave brain may
## target and the view may draw). Empty outside match mode.
static func team_visible_units(state: MatchState, team: int) -> Array[int]:
	var out: Array[int] = []
	if state.units.is_empty():
		return out
	var viewers := unit_viewers(state, team)
	var tanks: Array[TankState] = []
	for v in state.tanks:
		if v.team == team and v.alive:
			tanks.append(v)
	var high := high_polys(state)
	for u in state.units:
		if not u.is_active() or u.team == team:
			continue
		var corners := _corners_of(u)
		var seen := false
		for v in tanks:
			if v.pos.distance_to(u.pos) <= own_range(state, v) \
					and _line_seen(state, v.pivot(), null, u.pos, corners, u.own_poly, high, state.wrecks):
				seen = true
				break
		if not seen:
			for v in viewers:
				if v.pos.distance_to(u.pos) <= v.def.sight_m \
						and _line_seen(state, v.pos, v.own_poly, u.pos, corners, u.own_poly, high, state.wrecks):
					seen = true
					break
		if seen:
			out.append(u.id)
	return out


## Hull corners of a vehicle (none for a structure).
static func _corners_of(u: UnitState) -> PackedVector2Array:
	if u.own_poly != null:
		return PackedVector2Array()
	return u.hull_obb().corners()


## A clear line `from -> centre`, else `from -> a corner`: [param skip_a] / [param skip_b] are polygons that do not block
## (the viewer's and the target's own obstacle).
static func _line_seen(state: MatchState, from: Vector2, skip_a: ConvexPoly, centre: Vector2, corners: PackedVector2Array,
		skip_b: ConvexPoly, high: Array[ConvexPoly], wrecks: Array[WreckState]) -> bool:
	if not _blocked_skip(state, from, centre, high, wrecks, skip_a, skip_b):
		return true
	for c in corners:
		if not _blocked_skip(state, from, c, high, wrecks, skip_a, skip_b):
			return true
	return false


static func _blocked_skip(state: MatchState, a: Vector2, b: Vector2, polys: Array[ConvexPoly], wrecks: Array[WreckState],
		skip_a: ConvexPoly, skip_b: ConvexPoly) -> bool:
	if skip_a == null and skip_b == null:
		return _blocked(state, a, b, polys, wrecks)
	var lo_x := minf(a.x, b.x)
	var lo_y := minf(a.y, b.y)
	var hi_x := maxf(a.x, b.x)
	var hi_y := maxf(a.y, b.y)
	for p in polys:
		if p == skip_a or p == skip_b or p.max_pt.x < lo_x or p.min_pt.x > hi_x or p.max_pt.y < lo_y or p.min_pt.y > hi_y:
			continue
		if Sweep.segment_vs_poly(a, b, p)["hit"]:
			return true
	for w in wrecks:
		var p := w.poly
		if p.max_pt.x < lo_x or p.min_pt.x > hi_x or p.max_pt.y < lo_y or p.min_pt.y > hi_y:
			continue
		if Sweep.segment_vs_poly(a, b, p)["hit"]:
			return true
	return smoke_blocked(state, a, b)

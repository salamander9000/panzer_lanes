class_name ShellAim
extends RefCounted
## The aimed point at fire time (design/decisions/0015-hull-is-the-main-target.md, amended by 0020): which enemy tank
## the shot is meant for and how high the shooter aims at it. The gun is elevated through that point ([Ballistics]);
## the vertical spread is an elevation error. Stateless and pure.
##
## The `hit_chance` / `turret_share` helpers are the flat approximation of the old hit-height rule: the share of the
## vertical error that lands in a band of heights at the target's distance. They stay for the bots' expected damage.


## The enemy tank (other team, alive) whose hull centre is nearest [param aim_point] and within
## [member SimRules.aim_snap_m]; ties go to the lower id. Null when there is none.
static func intended_target(state: MatchState, shooter: TankState, aim_point: Vector2, rules: SimRules) -> TankState:
	var best: TankState = null
	var best_d := INF
	for t in state.tanks:
		if t.team == shooter.team or not t.alive:
			continue
		var d := t.pos.distance_to(aim_point)
		if d <= rules.aim_snap_m and d < best_d:
			best_d = d
			best = t
	return best


## True when a low obstacle hides [param target]'s hull from [param from] under the ADR 0014 rule: the line from
## [param from] to the hull centre enters the hull box, crosses a `low` obstacle and leaves it at most
## `shells.low_cover_m` of flight before the hull entry point (same test as the shell's own hull hit).
static func hull_down(map: MapDef, from: Vector2, target: TankState, rules: SimRules) -> bool:
	if not target.def.has_turret:
		return false   # a casemate has no turret to show: it is aimed at as a hull
	var fh := Armour.face_hit(target.hull_obb(), from, target.pos)
	if not fh["hit"]:
		return false
	var lows: Array[ConvexPoly] = []
	for ob in map.obstacles:
		if not ob.high:
			lows.append(ob.poly)
	return Shells.low_cover_blocks(from, fh["point"], lows, rules.low_cover_m)


## Aimed height (m) at [param target]: its hull's centre of mass (`aim_hull_frac` x hull height), or its turret centre
## when it is [param is_hull_down].
static func aimed_height(target: TankDef, is_hull_down: bool, rules: SimRules) -> float:
	if is_hull_down:
		return target.turret_centre_m()
	return rules.aim_hull_frac * target.hull_height_m


## What a shot aimed at [param aim_point] from [param muzzle] is meant for. Returns `{target, height, distance,
## hull_down}`: `target` the intended [TankState] or null, `height` the aimed height (m), `distance` the flat distance
## the vertical error acts over (muzzle to the target's hull centre, or to the aim point with no target).
static func aim_at(state: MatchState, shooter: TankState, muzzle: Vector2, aim_point: Vector2,
		rules: SimRules) -> Dictionary:
	var target := intended_target(state, shooter, aim_point, rules)
	if target == null:
		return {"target": null, "height": rules.default_aim_height_m, "distance": muzzle.distance_to(aim_point),
			"hull_down": false}
	var down := hull_down(state.map, muzzle, target, rules)
	return {"target": target, "height": aimed_height(target.def, down, rules),
		"distance": muzzle.distance_to(target.pos), "hull_down": down}


## Height at the target of a flat shot with vertical aim error [param elevation_rad]: aimed height + distance x
## tan(error). For flat guns this is what the 3D flight does at the aimed distance, to within centimetres.
static func hit_height(aimed_m: float, distance_m: float, elevation_rad: float) -> float:
	return aimed_m + distance_m * tan(elevation_rad)


## Factor on the gun's dispersion cone for the vertical aim error: `shells.vertical_dispersion_mult`, times
## `shells.hull_down_vertical_mult` when the target is hull-down (ADR 0018). The one place both [method Gun.update]
## and the share / chance helpers below take it from.
static func vertical_mult(is_hull_down: bool, rules: SimRules) -> float:
	return rules.vertical_dispersion_mult * (rules.hull_down_vertical_mult if is_hull_down else 1.0)


## Share (0..1) of the vertical error (uniform in `+- cone`, [param cone] rad) that puts the hit height in
## `(lo, hi]` for a shot aimed at [param aimed] m over [param distance_m]. `lo` may be `-INF`. Zero cone: all or nothing.
static func _band_share(lo: float, hi: float, aimed: float, distance_m: float, cone: float) -> float:
	if cone <= 0.0:
		return 1.0 if aimed > lo and aimed <= hi else 0.0
	var v_lo := -cone if lo == -INF else maxf(atan((lo - aimed) / distance_m), -cone)
	var v_hi := minf(atan((hi - aimed) / distance_m), cone)
	return clampf((v_hi - v_lo) / (2.0 * cone), 0.0, 1.0)


## Share (0..1) of shots that land on the turret band (above the hull, up to the turret top) of [param target] from
## [param distance_m] when the vertical error is uniform in `+- disp_rad x` [method vertical_mult] (so wider when
## [param is_hull_down], ADR 0018). For HUD and bots; ignores the horizontal spread and whether the line crosses the
## turret box. Casemates have no turret band: 0.
static func turret_share(target: TankDef, distance_m: float, disp_rad: float, is_hull_down: bool,
		rules: SimRules) -> float:
	if not target.has_turret or distance_m <= 0.0:
		return 0.0
	var aimed := aimed_height(target, is_hull_down, rules)
	return _band_share(target.hull_height_m, target.turret_top_m(), aimed, distance_m,
			disp_rad * vertical_mult(is_hull_down, rules))


## The expected-hit model (ADR 0018), one helper for the bots and [method Armour.expected_vs_tank]: the share (0..1)
## of shots from [param distance_m] with dispersion cone [param disp_rad] that land on a part of [param target] that
## can be hit. Not hull-down: every hit height up to the top of the tank (hull band, below ground included, plus turret
## band; a casemate's top is its hull height); the rest flies over. Hull-down: only the turret band counts, because a
## hull hit is stopped by the low wall (ADR 0014): that is [method turret_share], with the
## wider hull-down vertical error. The aimed height is the one [method aimed_height] gives. Ignores the horizontal
## spread and whether the line crosses the turret box. A casemate is never hull-down (asked, it counts as not).
static func hit_chance(target: TankDef, distance_m: float, disp_rad: float, is_hull_down: bool,
		rules: SimRules) -> float:
	if is_hull_down and target.has_turret:
		return turret_share(target, distance_m, disp_rad, true, rules)
	if distance_m <= 0.0:
		return 1.0
	return _band_share(-INF, target.turret_top_m(), aimed_height(target, false, rules), distance_m,
			disp_rad * vertical_mult(false, rules))

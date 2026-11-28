class_name ShellAim
extends RefCounted
## The hull-target rule at fire time (design/decisions/0015-hull-is-the-main-target.md): which enemy tank the shot is
## meant for, how high the shooter aims at it, and the shell's hit height with its vertical spread. Stateless and pure.
##
## Shells still fly flat in 2D. The height only decides the part a tank is hit in (see [method Shells.part_at]).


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
	var entry: Vector2 = fh["point"]
	var len_m := from.distance_to(entry)
	if len_m < 1.0e-6:
		return false
	var lo := Vector2(minf(from.x, entry.x), minf(from.y, entry.y))
	var hi := Vector2(maxf(from.x, entry.x), maxf(from.y, entry.y))
	for ob in map.obstacles:
		if ob.high:
			continue
		var p := ob.poly
		if p.max_pt.x < lo.x or p.min_pt.x > hi.x or p.max_pt.y < lo.y or p.min_pt.y > hi.y:
			continue
		var r := Sweep.segment_vs_poly(from, entry, p)
		if r["hit"] and len_m - float(r["t_out"]) * len_m <= rules.low_cover_m:
			return true
	return false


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


## Hit height of a shell with vertical aim error [param elevation_rad]: aimed height + distance x tan(error).
static func hit_height(aimed_m: float, distance_m: float, elevation_rad: float) -> float:
	return aimed_m + distance_m * tan(elevation_rad)


## Share (0..1) of shots that land on the turret band (above the hull, up to the turret top) of [param target] from
## [param distance_m] when the vertical error is uniform in `+- disp_rad x vertical_dispersion_mult`. For HUD and bots;
## ignores the horizontal spread and whether the line crosses the turret box. Casemates have no turret band: 0.
static func turret_share(target: TankDef, distance_m: float, disp_rad: float, is_hull_down: bool,
		rules: SimRules) -> float:
	if not target.has_turret or distance_m <= 0.0:
		return 0.0
	var aimed := aimed_height(target, is_hull_down, rules)
	var lo := target.hull_height_m
	var hi := target.turret_top_m()
	var cone := disp_rad * rules.vertical_dispersion_mult
	if cone <= 0.0:
		return 1.0 if aimed > lo and aimed <= hi else 0.0
	var v_lo := maxf(atan((lo - aimed) / distance_m), -cone)
	var v_hi := minf(atan((hi - aimed) / distance_m), cone)
	return clampf((v_hi - v_lo) / (2.0 * cone), 0.0, 1.0)

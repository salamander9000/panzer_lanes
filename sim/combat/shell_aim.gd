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


## Aimed height (m) at [param target]: its hull's centre of mass (`aim_hull_frac` x hull height), ADR 0015 / 0032.
static func aimed_height(target: TankDef, rules: SimRules) -> float:
	return rules.aim_hull_frac * target.hull_height_m


## What a shot aimed at [param aim_point] from [param muzzle] is meant for. Returns `{target, height, distance}`:
## `target` the intended [TankState] or null, `height` the aimed height (m), `distance` the flat distance the vertical
## error acts over (muzzle to the target's hull centre, or to the aim point with no target).
## A **ground-aimed gun** ([method GunDef.is_ground_aimed]: a deployed howitzer, ADR 0051) has no intended target (no snapping to a tank near the
## aim point, seen or not): the aimed height is the ground (0) and the distance is the one from the muzzle to the aim point, clamped to the gun's
## `[min_range_m, max_range_m]`.
static func aim_at(state: MatchState, shooter: TankState, muzzle: Vector2, aim_point: Vector2,
		rules: SimRules) -> Dictionary:
	var gun := shooter.def.gun
	if gun != null and gun.is_ground_aimed():
		return {"target": null, "height": 0.0, "distance": clampf(muzzle.distance_to(aim_point), gun.min_range_m, gun.max_range_m)}
	var target := intended_target(state, shooter, aim_point, rules)
	if target == null:
		return {"target": null, "height": rules.default_aim_height_m, "distance": muzzle.distance_to(aim_point)}
	return {"target": target, "height": aimed_height(target.def, rules),
		"distance": muzzle.distance_to(target.pos)}


## Height at the target of a flat shot with vertical aim error [param elevation_rad]: aimed height + distance x
## tan(error). For flat guns this is what the 3D flight does at the aimed distance, to within centimetres.
static func hit_height(aimed_m: float, distance_m: float, elevation_rad: float) -> float:
	return aimed_m + distance_m * tan(elevation_rad)


## Factor on the gun's dispersion cone for the vertical aim error: `shells.vertical_dispersion_mult`. The one place both
## [method Gun.update] and the share / chance helpers below take it from.
static func vertical_mult(rules: SimRules) -> float:
	return rules.vertical_dispersion_mult


## Share (0..1) of the vertical error (uniform in `+- cone`, [param cone] rad) that puts the hit height in
## `(lo, hi]` for a shot aimed at [param aimed] m over [param distance_m]. `lo` may be `-INF`. Zero cone: all or nothing.
static func _band_share(lo: float, hi: float, aimed: float, distance_m: float, cone: float) -> float:
	if cone <= 0.0:
		return 1.0 if aimed > lo and aimed <= hi else 0.0
	var v_lo := -cone if lo == -INF else maxf(atan((lo - aimed) / distance_m), -cone)
	var v_hi := minf(atan((hi - aimed) / distance_m), cone)
	return clampf((v_hi - v_lo) / (2.0 * cone), 0.0, 1.0)


## Share (0..1) of shots that land on the turret band (above the hull, up to the turret top) of [param target] from
## [param distance_m] when the vertical error is uniform in `+- disp_rad x` [method vertical_mult]. For HUD and bots;
## ignores the horizontal spread and whether the line crosses the turret box. Casemates have no turret band: 0.
static func turret_share(target: TankDef, distance_m: float, disp_rad: float, rules: SimRules) -> float:
	if not target.has_turret or distance_m <= 0.0:
		return 0.0
	return _band_share(target.hull_height_m, target.turret_top_m(), aimed_height(target, rules), distance_m,
			disp_rad * vertical_mult(rules))


## The expected-hit model, one helper for the bots and [method Armour.expected_vs_tank]: the share (0..1) of shots from
## [param distance_m] with dispersion cone [param disp_rad] that land on a part of [param target] that can be hit:
## every hit height up to the top of the tank (hull band, below ground included, plus turret band; a casemate's top is
## its hull height); the rest flies over. Ignores the horizontal spread and whether the line crosses the turret box.
static func hit_chance(target: TankDef, distance_m: float, disp_rad: float, rules: SimRules) -> float:
	if distance_m <= 0.0:
		return 1.0
	return _band_share(-INF, target.turret_top_m(), aimed_height(target, rules), distance_m,
			disp_rad * vertical_mult(rules))

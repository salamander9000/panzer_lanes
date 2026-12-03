class_name Ballistics
extends RefCounted
## The one ballistic model (ADR 0020), shared by the live shells ([Shells]), the bots and the view's reticle / arc
## preview. Pure and static.
##
## A shell leaves the muzzle with the horizontal direction `dir`, horizontal speed `hspeed = speed * cos(elevation)`
## and vertical speed `vz = speed * sin(elevation)`, and falls under gravity `g` (`rules/sim.json
## ballistics.gravity_mps2` x the gun's `gravity_mult`). Its position at flight time `t` is closed form, so there is no
## drift: `x, z = origin + dir * hspeed * t`, `height = h0 + vz * t - g * t^2 / 2`. A tick tests the straight segment
## between the positions at the tick's start and end times ([method Shells.sweep]); the prediction takes exactly the
## same samples, so prediction and live flight agree to the bit.
##
## World points are `Vector3(x, height, z)` (the view's mapping): `y` is the height above the ground.

## Below this horizontal distance (m) to the aim point the solution is the straight line to it.
const MIN_AIM_DIST: float = 1.0e-4
## Safety cap on the ticks one prediction simulates.
const MAX_PREDICT_TICKS: int = 4000


## Effective gravity (m/s^2) of [param gun]'s shells.
static func gravity_of(gun: GunDef, rules: SimRules) -> float:
	return rules.gravity_mps2 * gun.gravity_mult


## Position (x, height, z) of a shell at flight time [param t] seconds: [param origin] is the muzzle (x, z), [param h0]
## its height, [param dir] the unit horizontal direction, [param hspeed] / [param vz] the horizontal / vertical speed
## and [param g] the gravity.
static func point_at(origin: Vector2, h0: float, dir: Vector2, hspeed: float, vz: float, g: float, t: float) -> Vector3:
	var along := hspeed * t
	return Vector3(origin.x + dir.x * along, h0 + vz * t - 0.5 * g * t * t, origin.y + dir.y * along)


## Elevation (rad above the horizontal) of the **low arc** that goes through the aim point: [param muzzle] and
## [param target] are `Vector3(x, height, z)`; [param speed] is the muzzle speed, [param g] the effective gravity,
## [param min_deg] / [param max_deg] the gun limits (degrees).
## Returns `{elevation_deg, elevation_rad, clamped, reachable}`:
## - `reachable`: a trajectory through the point exists **and** its elevation is inside the gun limits, so a shot with
##   no dispersion passes through the point;
## - `clamped`: the elevation was set by a limit instead of the exact solution. A point that no trajectory reaches at
##   all (too far, too high for this speed) gets the elevation of the farthest throw towards it (the angle that
##   maximises the range to that height difference), limited to the gun's range, so `reachable` is false and `clamped`
##   tells whether that limit bit; a solution outside the limits is replaced by the nearest limit (`clamped`,
##   not `reachable`).
static func solve_elevation(speed: float, g: float, muzzle: Vector3, target: Vector3, min_deg: float,
		max_deg: float) -> Dictionary:
	var d := Vector2(target.x - muzzle.x, target.z - muzzle.z).length()
	var dh := target.y - muzzle.y
	return solve_elevation_flat(speed, g, d, dh, min_deg, max_deg)


## The unclamped elevation (radians) of [method solve_elevation_flat] and [method hspeed_of]: the one place this maths lives (floats only, no
## allocation: the bots call it in a loop). When no trajectory reaches the point ([method _reaches] is false) it is the angle of the farthest
## throw towards that height difference. [param high] picks the **high arc** (the steep root, a shell that comes down from above) instead of the
## low one; the same fallback when the point is out of reach.
static func _solve_theta(speed: float, g: float, d: float, dh: float, high: bool = false) -> float:
	if d < MIN_AIM_DIST:
		return atan2(dh, MIN_AIM_DIST)
	if g <= 0.0:
		return atan2(dh, d)   # no gravity: the straight line
	var v2 := speed * speed
	var disc := _disc(v2, g, d, dh)
	if disc >= 0.0:
		return atan((v2 + sqrt(disc)) / (g * d)) if high else atan((v2 - sqrt(disc)) / (g * d))
	return atan(speed / sqrt(maxf(v2 + 2.0 * g * dh, 1.0e-12)))


## Whether some trajectory reaches the point (before the gun's limits): the straight line / a point under [constant MIN_AIM_DIST] always, else
## the discriminant of [method _solve_theta] is not negative.
static func _reaches(speed: float, g: float, d: float, dh: float) -> bool:
	return d < MIN_AIM_DIST or g <= 0.0 or _disc(speed * speed, g, d, dh) >= 0.0


static func _disc(v2: float, g: float, d: float, dh: float) -> float:
	return v2 * v2 - g * (g * d * d + 2.0 * dh * v2)


## [method solve_elevation] with the horizontal distance [param d] and height difference [param dh] given directly. [param high] = the high arc
## (the steep solution of a deployed howitzer, ADR 0051) instead of the low one.
static func solve_elevation_flat(speed: float, g: float, d: float, dh: float, min_deg: float, max_deg: float,
		high: bool = false) -> Dictionary:
	var lo := deg_to_rad(min_deg)
	var hi := deg_to_rad(max_deg)
	var theta := _solve_theta(speed, g, d, dh, high)
	var exists := _reaches(speed, g, d, dh)
	var clamped_theta := clampf(theta, lo, hi)
	var is_clamped := clamped_theta != theta
	return {"elevation_deg": rad_to_deg(clamped_theta), "elevation_rad": clamped_theta, "clamped": is_clamped,
		"reachable": exists and not is_clamped}


## The launch of a shot: [param gun] fired at the muzzle height [param muzzle_h] so that, with the elevation error
## [param error_rad] added, the path goes through the point [param aim_dist] metres away horizontally at height
## [param aim_height]. Returns `{elevation_rad, elevation_deg, hspeed, vz, g, clamped, reachable}` (the solution
## flags are those of the error-free elevation).
static func launch(gun: GunDef, rules: SimRules, muzzle_h: float, aim_dist: float, aim_height: float,
		error_rad: float = 0.0) -> Dictionary:
	var g := gravity_of(gun, rules)
	var sol := solve_elevation_flat(gun.shell_speed_mps, g, aim_dist, aim_height - muzzle_h,
			rad_to_deg(gun.min_elevation_rad), rad_to_deg(gun.max_elevation_rad), gun.high_arc)
	var el: float = float(sol["elevation_rad"]) + error_rad
	return {"elevation_rad": el, "elevation_deg": rad_to_deg(el), "hspeed": gun.shell_speed_mps * cos(el),
		"vz": gun.shell_speed_mps * sin(el), "g": g, "clamped": sol["clamped"], "reachable": sol["reachable"]}


## The horizontal speed of [method launch] without building its dictionaries (the bots' lead loop only needs this): the very same
## float operations, so `hspeed_of(...) == launch(...)["hspeed"]` to the bit.
static func hspeed_of(gun: GunDef, rules: SimRules, muzzle_h: float, aim_dist: float, aim_height: float) -> float:
	var g := rules.gravity_mps2 * gun.gravity_mult
	var speed := gun.shell_speed_mps
	var theta := _solve_theta(speed, g, aim_dist, aim_height - muzzle_h, gun.high_arc)
	var el := clampf(theta, deg_to_rad(rad_to_deg(gun.min_elevation_rad)), deg_to_rad(rad_to_deg(gun.max_elevation_rad)))
	return speed * cos(el)


## The flight a shot of [param gun] would make (no dispersion): from [param muzzle] (x, z) at [param muzzle_h], along
## [param yaw] (radians, [SimMath] heading, as the turret points), with the gun elevated through the aim point at
## [param aim_height]; the aim distance is the straight distance from the muzzle to [param aim_point], as [method
## Gun.update] takes it (`ShellAim.aim_at().distance`: to the intended target's hull centre, or to the aim point; for a ground-aimed gun
## clamped to its `[min_range_m, max_range_m]`), also
## when the turret has not yet come round and [param yaw] is off the line to the point.
## With a [param state] (map, tanks, wrecks) the flight is cut where it hits something, exactly as [method
## Shells.sweep] does for a live shell ([param owner_id] is never hit); without it only the ground, the gun's range
## stop it. Returns the dictionary of [method fly] plus `elevation_deg`, `clamped`, `reachable`.
static func predict(gun: GunDef, rules: SimRules, muzzle: Vector2, muzzle_h: float, yaw: float, aim_point: Vector2,
		aim_height: float, state: MatchState = null, owner_id: int = -1) -> Dictionary:
	var dir := SimMath.dir(yaw)
	var aim_dist := muzzle.distance_to(aim_point)
	if gun.is_ground_aimed():   # as ShellAim.aim_at: a deployed howitzer's aim distance is kept inside [min_range_m, max_range_m]
		aim_dist = clampf(aim_dist, gun.min_range_m, gun.max_range_m)
	var l := launch(gun, rules, muzzle_h, aim_dist, aim_height)
	var res := fly(gun, rules, muzzle, muzzle_h, dir, l, state, owner_id)
	res["elevation_deg"] = l["elevation_deg"]
	res["clamped"] = l["clamped"]
	res["reachable"] = l["reachable"]
	return res


## Flies a launch (see [method launch]) tick by tick. Returns `{path: Array[Vector3] (one point per tick, the first is
## the muzzle, the last the end), landing_point: Vector3 (the end), time_of_flight_s, end_kind, end_id, blocked,
## peak_height_m, over_obstacle}`. `end_kind`: `ground`, `range`, `bounds`, `obstacle` (a high obstacle),
## `tank` (`end_id` = the tank id as a string), `unit` (a wave vehicle of match mode, `end_id` its id); `blocked` is true for the last three.
## `over_obstacle`: the flight crossed an obstacle's footprint above it before it ended. When the end is a tank: `hit_part`
## (`hull` / `turret`), `hit_face` (`front` / `side` / `rear` / `roof`), `hit_h` (the impact angle, rad) and `hit_distance_m` (the
## shell's flight distance to the entry point, as the live shell's `shell_hit.distance`); `""` / 0 otherwise. A wave vehicle
## end reports `hit_face`, `hit_h` and `hit_distance_m` the same way (`hit_part` stays `""`; the unit is one box).
static func fly(gun: GunDef, rules: SimRules, muzzle: Vector2, muzzle_h: float, dir: Vector2, l: Dictionary,
		state: MatchState = null, owner_id: int = -1) -> Dictionary:
	var hspeed: float = l["hspeed"]
	var vz: float = l["vz"]
	var g: float = l["g"]
	var dt := rules.dt
	var path: Array[Vector3] = [Vector3(muzzle.x, muzzle_h, muzzle.y)]
	var kind := "range"
	var end_id := ""
	var over_obstacle := false
	var peak := muzzle_h
	var t_end := 0.0
	var ticks := 0
	var hit_part := ""
	var hit_face := ""
	var hit_h := 0.0
	var hit_distance := 0.0
	var no_overs: Array[int] = []
	while ticks < MAX_PREDICT_TICKS:
		var seg := Shells.segment_times(hspeed, gun.max_range_m, ticks, dt)
		var t0 := float(ticks) * dt
		var a := point_at(muzzle, muzzle_h, dir, hspeed, vz, g, t0)
		var b := point_at(muzzle, muzzle_h, dir, hspeed, vz, g, t0 + float(seg["dt"]))
		var r := Shells.sweep(state, owner_id, a, b, no_overs)
		var t_hit := 1.0
		if r["kind"] != "":
			t_hit = r["t"]
		var end := b   # exactly the live shell's position when it flies on (a lerp with t = 1 can differ in the last bit)
		if r["kind"] != "":
			end = r["point"]   # the point the live shell reports (a tank hit: the entry point of the box)
		over_obstacle = over_obstacle or bool(r["over_obstacle"])
		peak = maxf(peak, end.y)
		path.append(end)
		t_end = t0 + float(seg["dt"]) * t_hit
		if r["kind"] != "":
			kind = r["kind"]
			end_id = str(r["tank"]) if kind == "tank" else (str(r["unit"]) if kind == "unit" else r["id"])
			if kind == "tank" or kind == "unit":   # a wave vehicle reports face / angle / distance the same way (ADR 0048 prediction)
				# what the live shell reports ([method Shells._advance]): the same expression, so the distance is bit-equal
				var travelled0 := hspeed * t0
				hit_part = r["part"]
				hit_face = r["face"]
				hit_h = r["h"]
				hit_distance = travelled0 + float(r["t"]) * hspeed * float(seg["dt"])
			break
		if seg["range_end"]:
			break
		ticks += 1
	return {"path": path, "landing_point": path[path.size() - 1], "time_of_flight_s": t_end, "end_kind": kind,
		"end_id": end_id, "blocked": kind in ["obstacle", "tank", "unit"], "peak_height_m": peak,
		"over_obstacle": over_obstacle, "hit_part": hit_part, "hit_face": hit_face, "hit_h": hit_h,
		"hit_distance_m": hit_distance}

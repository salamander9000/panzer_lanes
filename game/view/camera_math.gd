class_name CameraMath
extends RefCounted
## Pure camera maths (no nodes): ultrawide fov clamp, look-ahead, critically damped smoothing, ground ray.
## Tuning comes from `data/view/camera.json`.


## Horizontal fov (deg) of a camera with vertical fov [param v_fov_deg] and [param aspect] (width / height).
static func h_fov_deg(v_fov_deg: float, aspect: float) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(v_fov_deg) * 0.5) * aspect))


## Vertical fov (deg) of a camera with horizontal fov [param h_fov_deg] and [param aspect].
static func v_fov_deg(h_fov_deg_value: float, aspect: float) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(h_fov_deg_value) * 0.5) / aspect))


## Ultrawide clamp. Returns `{keep_height: bool, fov_deg: float, h_fov_deg: float, v_fov_deg: float}`:
## normally the vertical fov is [param v_fov_deg] (Godot `KEEP_HEIGHT`); when that would show more than
## [param max_h_fov_deg] horizontally at [param aspect], the horizontal fov is held at the maximum instead (Godot
## `KEEP_WIDTH`, `fov_deg` is then the horizontal one) and the vertical view shrinks. Exactly the maximum keeps the
## height. A non-positive aspect counts as 16:9.
static func fit(v_fov: float, aspect: float, max_h_fov_deg: float) -> Dictionary:
	var a := aspect if aspect > 0.0 else 16.0 / 9.0
	var h := h_fov_deg(v_fov, a)
	if h <= max_h_fov_deg:
		return {"keep_height": true, "fov_deg": v_fov, "h_fov_deg": h, "v_fov_deg": v_fov}
	return {"keep_height": false, "fov_deg": max_h_fov_deg, "h_fov_deg": max_h_fov_deg,
		"v_fov_deg": v_fov_deg(max_h_fov_deg, a)}


## Look-ahead offset (metres, sim plane) from the cursor's screen position: [param ndc] = cursor offset from the screen
## centre normalised to -1..1 per axis (x right, y down; screen right = east, screen down = south on the north-up
## camera), times [param x_m] / [param z_m] (the look-ahead at the screen edge). It depends on the cursor's *screen*
## position only, never on the ground point under it, so moving the camera cannot feed back into it.
static func lookahead_offset(ndc: Vector2, x_m: float, z_m: float) -> Vector2:
	var n := Vector2(clampf(ndc.x, -1.0, 1.0), clampf(ndc.y, -1.0, 1.0))
	return Vector2(n.x * x_m, n.y * z_m)


## Screen position (-1..1 per axis, y down) of the ground-plane point [param point] at height [param point_h] seen by the
## follow camera focused on [param focus] (height [param focus_h]) from [param distance] back along [param pitch_deg], with
## the same fov rules as [method fit]. Values beyond +-1 are off screen; a point behind the camera gives `Vector2.INF`.
static func ground_ndc(point: Vector2, point_h: float, focus: Vector2, focus_h: float, pitch_deg: float,
		distance: float, v_fov: float, max_h_fov_deg: float, aspect: float) -> Vector2:
	var f := fit(v_fov, aspect, max_h_fov_deg)
	var p := deg_to_rad(pitch_deg)
	var focus3 := Vector3(focus.x, focus_h, focus.y)
	var cam := focus3 + Vector3(0.0, sin(p) * distance, cos(p) * distance)
	var forward := Vector3(0.0, -sin(p), -cos(p))
	var up := Vector3(0.0, cos(p), -sin(p))
	var rel := Vector3(point.x, point_h, point.y) - cam
	var depth := rel.dot(forward)
	if depth <= 1.0e-6:
		return Vector2.INF
	var tan_h := tan(deg_to_rad(float(f["h_fov_deg"])) * 0.5)
	var tan_v := tan(deg_to_rad(float(f["v_fov_deg"])) * 0.5)
	return Vector2(rel.x / (depth * tan_h), -rel.dot(up) / (depth * tan_v))


## Scales [param offset] (focus = tank + offset) down until the tank at [param tank] (height [param focus_h]) is no
## nearer to the screen edge than [param margin] (fraction of the half screen; 0.12 = within +-0.88 on both axes).
## Returns the largest scaled offset that satisfies it (the full offset when it already does); the result never makes the
## tank leave the screen, whatever the cursor does.
static func limit_offset(tank: Vector2, offset: Vector2, focus_h: float, pitch_deg: float, distance: float,
		v_fov: float, max_h_fov_deg: float, aspect: float, margin: float) -> Vector2:
	var lim := 1.0 - margin
	if _tank_inside(tank, offset, focus_h, pitch_deg, distance, v_fov, max_h_fov_deg, aspect, lim):
		return offset
	var lo := 0.0
	var hi := 1.0
	for i in 28:
		var mid := (lo + hi) * 0.5
		if _tank_inside(tank, offset * mid, focus_h, pitch_deg, distance, v_fov, max_h_fov_deg, aspect, lim):
			lo = mid
		else:
			hi = mid
	return offset * lo


static func _tank_inside(tank: Vector2, offset: Vector2, focus_h: float, pitch_deg: float, distance: float,
		v_fov: float, max_h_fov_deg: float, aspect: float, lim: float) -> bool:
	var n := ground_ndc(tank, focus_h, tank + offset, focus_h, pitch_deg, distance, v_fov, max_h_fov_deg, aspect)
	return n != Vector2.INF and absf(n.x) <= lim and absf(n.y) <= lim


## One step of a critically damped spring (no overshoot) from [param current] toward [param target]; returns
## `[new_position, new_velocity]`. [param smooth_time] is roughly the time to arrive; 0 or less snaps.
static func smooth_damp(current: Vector2, target: Vector2, velocity: Vector2, smooth_time: float,
		dt: float) -> Array[Vector2]:
	if smooth_time <= 0.0 or dt <= 0.0:
		return [target, Vector2.ZERO]
	var omega := 2.0 / smooth_time
	var x := omega * dt
	var decay := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var change := current - target
	var temp := (velocity + omega * change) * dt
	var new_vel := (velocity - omega * temp) * decay
	var new_pos := target + (change + temp) * decay
	return [new_pos, new_vel]


## Scalar [method smooth_damp].
static func smooth_damp_f(current: float, target: float, velocity: float, smooth_time: float,
		dt: float) -> Vector2:
	var r := smooth_damp(Vector2(current, 0.0), Vector2(target, 0.0), Vector2(velocity, 0.0), smooth_time, dt)
	return Vector2(r[0].x, r[1].x)


## Zoom after wheel [param steps] (+ = in), clamped to the range.
static func step_zoom(zoom: float, steps: int, step: float, zoom_min: float, zoom_max: float) -> float:
	return clampf(zoom + float(steps) * step, zoom_min, zoom_max)


## Where the ray from [param origin] along [param dir] meets the ground plane y = 0, as `Vector2(x, z)`; `Vector2.INF`
## when the ray points up or along the ground.
static func ground_hit(origin: Vector3, dir: Vector3) -> Vector2:
	if dir.y >= -1.0e-6:
		return Vector2.INF
	var t := -origin.y / dir.y
	if t < 0.0:
		return Vector2.INF
	return Vector2(origin.x + dir.x * t, origin.z + dir.z * t)


## Camera position for the follow camera: [param focus] plus [param distance] back along the pitch (camera south of
## the focus, looking north).
static func follow_position(focus: Vector3, pitch_deg: float, distance: float) -> Vector3:
	var p := deg_to_rad(pitch_deg)
	return focus + Vector3(0.0, sin(p) * distance, cos(p) * distance)


## World aim point of the third-person camera: [param tank_pos] plus [param yaw] (heading, rad) direction times
## [param distance].
static func third_person_aim(tank_pos: Vector2, yaw: float, distance: float) -> Vector2:
	return tank_pos + SimMath.dir(yaw) * distance


## Third-person camera position behind and above [param pivot] for the heading [param yaw] (rad).
static func third_person_position(pivot: Vector2, yaw: float, back_m: float, up_m: float) -> Vector3:
	var d := SimMath.dir(yaw)
	return Vector3(pivot.x - d.x * back_m, up_m, pivot.y - d.y * back_m)

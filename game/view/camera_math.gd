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


## Look-ahead offset from the tank toward the cursor: `frac * (cursor - tank)`, at most [param max_m] long.
static func lookahead(tank: Vector2, cursor: Vector2, frac: float, max_m: float) -> Vector2:
	return (( cursor - tank) * frac).limit_length(max_m)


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

class_name CameraMath
extends RefCounted
## Pure camera maths (no nodes): fit one world rectangle on every screen, zoom keys, look-ahead, critically damped smoothing,
## ground ray.
## Tuning comes from `data/view/camera.json`.


## Horizontal fov (deg) of a camera with vertical fov [param v_fov_deg] and [param aspect] (width / height).
static func h_fov_deg(v_fov_deg: float, aspect: float) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(v_fov_deg) * 0.5) * _aspect(aspect)))


## A non-positive aspect counts as 16:9.
static func _aspect(aspect: float) -> float:
	return aspect if aspect > 0.0 else 16.0 / 9.0


## Camera distance (m, back along the pitch from the focus) at which the world rectangle [param rect] (`x` = east-west,
## `y` = north-south metres on the ground, centred under the focus, which looks at height [param focus_h]) just fits the
## screen of [param aspect] (width / height) with the vertical fov [param v_fov]: every corner is inside the screen and at
## least one is on its edge (fit, not fill: the smallest such distance). Exact (closed form of [method ground_ndc]): a
## wider screen is bound by the rectangle's depth, a narrower one by its width.
static func fit_distance(rect: Vector2, focus_h: float, pitch_deg: float, v_fov: float, aspect: float) -> float:
	var p := deg_to_rad(pitch_deg)
	var tan_v := tan(deg_to_rad(v_fov) * 0.5)
	var tan_h := tan_v * _aspect(aspect)
	var forward := Vector3(0.0, -sin(p), -cos(p))
	var up := Vector3(0.0, cos(p), -sin(p))
	var best := 0.0
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var rel := Vector3(sx * rect.x * 0.5, -focus_h, sz * rect.y * 0.5)   # corner minus the focus, d-independent
			var c := rel.dot(forward)   # depth = d + c, screen y numerator = rel . up (independent of d)
			best = maxf(best, maxf(absf(rel.x) / tan_h - c, absf(rel.dot(up)) / tan_v - c))
	return best


## World rectangle for the zoom position [param u] (0 = close, [param mid] = default, 1 = far; [param close],
## [param default_rect], [param far] in metres): geometric (log) interpolation of both sides between the neighbouring keys.
static func zoom_rect(u: float, mid: float, close: Vector2, default_rect: Vector2, far: Vector2) -> Vector2:
	var k := clampf(u, 0.0, 1.0)
	var a := close
	var b := default_rect
	var t := 0.0
	if k <= mid:
		t = k / mid if mid > 0.0 else 1.0
	else:
		a = default_rect
		b = far
		t = (k - mid) / (1.0 - mid) if mid < 1.0 else 0.0
	return Vector2(a.x * pow(b.x / a.x, t), a.y * pow(b.y / a.y, t))


## The three zoom rectangles when the default one follows the sight ([param sight_m], ADR 0043; `camera.json` `follow.default_from_sight` =
## [param rule]): the default rectangle has the ratio of [param default_rect] and is as tall as the sight circle times `fit_frac` plus
## `margin_m` on both sides (`fit_frac` 1 = the whole circle is on screen at the default zoom, on a 16:9 screen, which the rectangle fits
## tightly), the far one is `far_mult` times it, the close one stays [param close] unless that is more than `close_max_frac` of the default
## (then it is that share). Returns `{close, default, far}` (Vector2, east-west x north-south metres).
static func rects_from_sight(close: Vector2, default_rect: Vector2, sight_m: float, rule: Dictionary) -> Dictionary:
	var h := 2.0 * (sight_m * float(rule["fit_frac"]) + float(rule["margin_m"]))
	var def := Vector2(h * default_rect.x / default_rect.y, h)
	var cap := def * float(rule["close_max_frac"])
	var c := Vector2(minf(close.x, cap.x), minf(close.y, cap.y))
	return {"close": c, "default": def, "far": def * float(rule["far_mult"])}


## The reach (m) the follow camera's default zoom fits for a tank with sight [param sight_m] and a gun of [param gun_range_m] in the Deploy phase
## [param phase] (`""` mobile, `deploying`, `deployed`, `packing`; artillery mode, design/specs/artillery.md): the larger of sight and gun
## range while **deployed** (the deployed gun reaches past the sight), the same reach as [param held_m] while **packing** (the mobile gun is back
## but the camera returns only when the piece is packed up), else the sight (a mobile gun never reaches past it). [param held_m] is the
## reach of the last frame.
static func fit_reach_m(sight_m: float, gun_range_m: float, phase: String, held_m: float) -> float:
	match phase:
		"deployed":
			return maxf(sight_m, gun_range_m)
		"packing":
			return maxf(sight_m, held_m)
	return sight_m


## Linear interpolation between three keys at the zoom positions 0, [param mid] and 1 (e.g. the look-ahead scale).
static func zoom_keyed(u: float, mid: float, close: float, default_value: float, far: float) -> float:
	var k := clampf(u, 0.0, 1.0)
	if k <= mid:
		return lerpf(close, default_value, k / mid if mid > 0.0 else 1.0)
	return lerpf(default_value, far, (k - mid) / (1.0 - mid) if mid < 1.0 else 0.0)


## Look-ahead offset (metres, sim plane) from the cursor's screen position: [param ndc] = cursor offset from the screen
## centre normalised to -1..1 per axis (x right, y down; screen right = east, screen down = south on the north-up
## camera), times [param x_m] / [param z_m] (the look-ahead at the screen edge). It depends on the cursor's *screen*
## position only, never on the ground point under it, so moving the camera cannot feed back into it.
static func lookahead_offset(ndc: Vector2, x_m: float, z_m: float) -> Vector2:
	var n := Vector2(clampf(ndc.x, -1.0, 1.0), clampf(ndc.y, -1.0, 1.0))
	return Vector2(n.x * x_m, n.y * z_m)


## Screen position (-1..1 per axis, y down) of the ground-plane point [param point] at height [param point_h] seen by the
## follow camera focused on [param focus] (height [param focus_h]) from [param distance] back along [param pitch_deg], with
## the vertical fov [param v_fov] at [param aspect]. Values beyond +-1 are off screen; a point behind the camera gives
## `Vector2.INF`.
static func ground_ndc(point: Vector2, point_h: float, focus: Vector2, focus_h: float, pitch_deg: float,
		distance: float, v_fov: float, aspect: float) -> Vector2:
	var p := deg_to_rad(pitch_deg)
	var focus3 := Vector3(focus.x, focus_h, focus.y)
	var cam := focus3 + Vector3(0.0, sin(p) * distance, cos(p) * distance)
	var forward := Vector3(0.0, -sin(p), -cos(p))
	var up := Vector3(0.0, cos(p), -sin(p))
	var rel := Vector3(point.x, point_h, point.y) - cam
	var depth := rel.dot(forward)
	if depth <= 1.0e-6:
		return Vector2.INF
	var tan_v := tan(deg_to_rad(v_fov) * 0.5)
	var tan_h := tan_v * _aspect(aspect)
	return Vector2(rel.x / (depth * tan_h), -rel.dot(up) / (depth * tan_v))


## Scales [param offset] (focus = tank + offset) down until the tank at [param tank] (height [param focus_h]) is no
## nearer to the screen edge than [param margin] (fraction of the half screen; 0.12 = within +-0.88 on both axes).
## Returns the largest scaled offset that satisfies it (the full offset when it already does); the result never makes the
## tank leave the screen, whatever the cursor does.
static func limit_offset(tank: Vector2, offset: Vector2, focus_h: float, pitch_deg: float, distance: float,
		v_fov: float, aspect: float, margin: float) -> Vector2:
	var lim := 1.0 - margin
	if _tank_inside(tank, offset, focus_h, pitch_deg, distance, v_fov, aspect, lim):
		return offset
	var lo := 0.0
	var hi := 1.0
	for i in 28:
		var mid := (lo + hi) * 0.5
		if _tank_inside(tank, offset * mid, focus_h, pitch_deg, distance, v_fov, aspect, lim):
			lo = mid
		else:
			hi = mid
	return offset * lo


static func _tank_inside(tank: Vector2, offset: Vector2, focus_h: float, pitch_deg: float, distance: float,
		v_fov: float, aspect: float, lim: float) -> bool:
	var n := ground_ndc(tank, focus_h, tank + offset, focus_h, pitch_deg, distance, v_fov, aspect)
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


## Zoom position after wheel [param steps] (+ = in, towards 0 = close), clamped to 0..1.
static func step_zoom(zoom: float, steps: int, step: float) -> float:
	return clampf(zoom - float(steps) * step, 0.0, 1.0)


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

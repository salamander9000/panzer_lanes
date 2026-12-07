class_name CameraRig
extends Node3D
## The play camera. Follow mode: elevated, north-up, fits one world rectangle on every screen ([CameraMath.fit_distance],
## ADR 0016; the wheel zooms between three rectangles), look-ahead from the cursor's screen offset (RMB = further, smaller
## when zoomed out), critically damped. Third-person mode: behind the turret, mouse yaw. Screen shake on top. Numbers:
## `data/view/camera.json`. Never touches the sim.

enum Mode { FOLLOW, THIRD_PERSON }

var camera: Camera3D = Camera3D.new()
var mode: Mode = Mode.FOLLOW
## Wheel zoom position, 0 = close rectangle ... 1 = far rectangle (`camera.json` `zoom_default` at the start).
var zoom: float = 0.5
## Camera distance of the last follow update (m), for views that size things in screen pixels.
var distance: float = 0.0

## The follow camera's focus stays within [member bounds_min] .. [member bounds_max] grown by [member bounds_margin_m] (the map);
## a negative margin = no limit (the duel arena). See [method set_bounds].
var bounds_min: Vector2 = Vector2.ZERO
var bounds_max: Vector2 = Vector2.ZERO
var bounds_margin_m: float = -1.0

## View-only shot aids (the duel's `--cam-focus=x,z` / `--cam-dist=m`, look studies): a sim-plane point the follow camera looks at instead of
## the own tank (no look-ahead, same pitch / fov / zoom rectangles); `Vector2.INF` = off. [member distance_override_m] > 0 replaces the fitted
## camera distance of the follow camera (a wider overview than the far zoom rectangle).
var focus_override: Vector2 = Vector2.INF
var distance_override_m: float = 0.0

var _cfg: Dictionary
var _rects: Dictionary = {}   # {close, default, far} derived from the sight ([method set_sight]); empty = the data rectangles
var _sight_fit: bool = false   # the rectangles follow the sight ([method set_sight])
var _sight_now: float = 0.0    # the sight the rectangles are made from now, eased towards [member _sight_target] ([method retarget_sight])
var _sight_target: float = 0.0
var _sight_vel: float = 0.0
var _fx_shake: Dictionary
var _offset: Vector2 = Vector2.ZERO
var _offset_vel: Vector2 = Vector2.ZERO
var _zoom_now: float = 0.5
var _zoom_vel: float = 0.0
var _precise_t: float = 0.0
var _precise_vel: float = 0.0
var _trauma: float = 0.0
var _rng := RandomNumberGenerator.new()


func setup(cfg: Dictionary, shake_cfg: Dictionary) -> void:
	_cfg = cfg
	_fx_shake = shake_cfg
	_rng.seed = 7
	add_child(camera)
	camera.current = true
	camera.near = float((cfg["follow"] as Dictionary)["near_m"])
	camera.far = float((cfg["follow"] as Dictionary)["far_m"])
	camera.keep_aspect = Camera3D.KEEP_HEIGHT   # always the vertical fov: the world rectangle fits by distance, not by fov
	zoom = float((cfg["follow"] as Dictionary)["zoom_default"])
	reset()


## Limits the follow camera's focus to the map bounds + [param margin_m] metres (negative = no limit). Only the look-ahead can move
## the focus out of the map, the own tank is always inside it, so the clamp never pushes the own tank off the screen.
func set_bounds(map_min: Vector2, map_max: Vector2, margin_m: float) -> void:
	bounds_min = map_min
	bounds_max = map_max
	bounds_margin_m = margin_m


## The follow camera's default zoom follows the sight (ADR 0043, `camera.json` `follow.default_from_sight`): [param sight_m] is the own
## tank's sight range (or, for a deployed artillery piece, the larger reach of its gun, [method CameraMath.fit_reach_m]), [param fit] false
## (or a camera.json without the rule) = the fixed `zoom_rects_m` of the data. Call it at every match start, before [method reset]; the
## rectangles change at once (a later change goes through [method retarget_sight]).
func set_sight(sight_m: float, fit: bool) -> void:
	_rects = {}
	_sight_fit = fit and (_cfg["follow"] as Dictionary).has("default_from_sight")
	_sight_now = sight_m
	_sight_target = sight_m
	_sight_vel = 0.0
	if _sight_fit:
		_make_rects(sight_m)


## A new reach for the rectangles ([param sight_m], as [method set_sight]) during a match: a tank or gun change, deploying an artillery piece. The
## rectangles ease to it ([member CameraRig] `zoom_smooth_time_s`) instead of jumping. Without the sight rule (`long`) nothing changes.
func retarget_sight(sight_m: float) -> void:
	if _sight_fit:
		_sight_target = sight_m


## True while the rectangles are still on their way to the sight set by [method retarget_sight].
func sight_settling() -> bool:
	return _sight_fit and not is_equal_approx(_sight_now, _sight_target)


## The reach the rectangles are made from now (m); 0 when they are the data rectangles.
func sight_m() -> float:
	return _sight_now if _sight_fit else 0.0


func _make_rects(sight_m: float) -> void:
	var f: Dictionary = _cfg["follow"]
	var r: Dictionary = f["zoom_rects_m"]
	_rects = CameraMath.rects_from_sight(_vec(r["close"]), _vec(r["default"]), sight_m, f["default_from_sight"])


## Forgets smoothing state (new match).
func reset() -> void:
	_offset = Vector2.ZERO
	_offset_vel = Vector2.ZERO
	_precise_t = 0.0
	_precise_vel = 0.0
	_trauma = 0.0
	_zoom_now = zoom
	_zoom_vel = 0.0


func add_trauma(amount: float) -> void:
	_trauma = minf(_trauma + amount, 1.0)


## Wheel steps (+1 in, -1 out). The duel calls it in every camera mode; only the follow camera shows it.
func add_zoom_steps(steps: int) -> void:
	zoom = CameraMath.step_zoom(zoom, steps, float(_cfg["follow"]["zoom_step"]))


## The world rectangle (east-west x north-south metres) the follow camera fits at zoom position [param u] (default: the
## smoothed current zoom).
func rect_at(u: float = -1.0) -> Vector2:
	var f: Dictionary = _cfg["follow"]
	var k := _zoom_now if u < 0.0 else u
	if not _rects.is_empty():
		return CameraMath.zoom_rect(k, float(f["zoom_default"]), _rects["close"], _rects["default"], _rects["far"])
	var r: Dictionary = f["zoom_rects_m"]
	return CameraMath.zoom_rect(k, float(f["zoom_default"]), _vec(r["close"]), _vec(r["default"]), _vec(r["far"]))


## Look-ahead scale at zoom position [param u] (default: the smoothed current zoom).
func lookahead_scale_at(u: float = -1.0) -> float:
	var f: Dictionary = _cfg["follow"]
	var s: Dictionary = f["lookahead_scale"]
	var k := _zoom_now if u < 0.0 else u
	return CameraMath.zoom_keyed(k, float(f["zoom_default"]), float(s["close"]), float(s["default"]), float(s["far"]))


static func _vec(a: Array) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


## Moves the camera. [param own_pos] interpolated hull position; [param cursor_ndc] the cursor's offset from the screen
## centre, -1..1 per axis (`Vector2.INF` = none); [param precise] RMB held; [param tp_yaw] third-person look heading (rad).
## Follow look-ahead comes from [param cursor_ndc] (see [method CameraMath.lookahead_offset]) and is limited so the own
## tank stays `safe_margin` inside the screen ([method CameraMath.limit_offset]).
func update(delta: float, own_pos: Vector2, cursor_ndc: Vector2, precise: bool, tp_yaw: float,
		viewport_size: Vector2) -> void:
	var aspect := viewport_size.x / maxf(viewport_size.y, 1.0)
	if focus_override != Vector2.INF:
		own_pos = focus_override
		cursor_ndc = Vector2.INF
	var pos3: Vector3
	var look3: Vector3
	if mode == Mode.FOLLOW:
		var f: Dictionary = _cfg["follow"]
		if sight_settling():
			var sd := CameraMath.smooth_damp_f(_sight_now, _sight_target, _sight_vel, float(f["zoom_smooth_time_s"]), delta)
			_sight_now = _sight_target if absf(sd.x - _sight_target) < 0.01 else sd.x
			_sight_vel = 0.0 if _sight_now == _sight_target else sd.y
			_make_rects(_sight_now)
		var pt := CameraMath.smooth_damp_f(_precise_t, 1.0 if precise else 0.0, _precise_vel,
			float(f["precise_blend_time_s"]), delta)
		_precise_t = clampf(pt.x, 0.0, 1.0)
		_precise_vel = pt.y
		var z := CameraMath.smooth_damp_f(_zoom_now, zoom, _zoom_vel, float(f["zoom_smooth_time_s"]), delta)
		_zoom_now = z.x
		_zoom_vel = z.y
		var dist := CameraMath.fit_distance(rect_at(), float(f["focus_height_m"]), float(f["pitch_deg"]),
			float(f["fov_deg"]), aspect)
		if distance_override_m > 0.0:
			dist = distance_override_m
		distance = dist
		var la_scale := lookahead_scale_at()
		var x_m := lerpf(float(f["lookahead_x_m"]), float(f["precise_lookahead_x_m"]), _precise_t) * la_scale
		var z_m := lerpf(float(f["lookahead_z_m"]), float(f["precise_lookahead_z_m"]), _precise_t) * la_scale
		var target := Vector2.ZERO if cursor_ndc == Vector2.INF else CameraMath.lookahead_offset(cursor_ndc, x_m, z_m)
		var focus_h := float(f["focus_height_m"])
		var pitch := float(f["pitch_deg"])
		var v_fov := float(f["fov_deg"])
		var margin := float(f["safe_margin"])
		target = CameraMath.limit_offset(own_pos, target, focus_h, pitch, dist, v_fov, aspect, margin)
		var r := CameraMath.smooth_damp(_offset, target, _offset_vel, float(f["offset_smooth_time_s"]), delta)
		_offset = CameraMath.limit_offset(own_pos, r[0], focus_h, pitch, dist, v_fov, aspect, margin)
		_offset_vel = r[1]
		var focus := MapMath.clamp_focus(own_pos + _offset, bounds_min, bounds_max, bounds_margin_m)
		look3 = Vector3(focus.x, focus_h, focus.y)
		pos3 = CameraMath.follow_position(look3, pitch, dist)
		camera.fov = v_fov
	else:
		var tp: Dictionary = _cfg["third_person"]
		pos3 = CameraMath.third_person_position(own_pos, tp_yaw, float(tp["back_m"]), float(tp["up_m"]))
		var ahead := own_pos + SimMath.dir(tp_yaw) * float(tp["look_at_m"])
		look3 = Vector3(ahead.x, float(tp["look_at_height_m"]), ahead.y)
		camera.fov = float(tp["fov_deg"])
	# shake
	if _trauma > 0.0:
		var amp := float(_fx_shake["max_offset_m"]) * _trauma * _trauma
		var jitter := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * amp
		pos3 += jitter
		look3 += jitter
		_trauma = maxf(_trauma - float(_fx_shake["decay_per_s"]) * delta, 0.0)
	camera.look_at_from_position(pos3, look3, Vector3.UP)


## Ground point (sim plane) under a screen position, `Vector2.INF` if the ray misses the ground.
func ground_under(screen_pos: Vector2) -> Vector2:
	return CameraMath.ground_hit(camera.project_ray_origin(screen_pos), camera.project_ray_normal(screen_pos))


## Screen position of a world point; null-like `Vector2.INF` when behind the camera.
func screen_of(world: Vector3) -> Vector2:
	if camera.is_position_behind(world):
		return Vector2.INF
	return camera.unproject_position(world)


## Screen pixels (viewport units) per metre on the ground around [param at] (sim plane), 0 when it is behind the camera.
## For things that keep a minimum on-screen size (tracers, the sight ring).
func px_per_m(at: Vector2) -> float:
	var a := screen_of(ViewUtil.v3(at, 0.0))
	var b := screen_of(ViewUtil.v3(at + Vector2(1.0, 0.0), 0.0))
	if a == Vector2.INF or b == Vector2.INF:
		return 0.0
	return a.distance_to(b)


## Screen angle (rad: 0 = right, +PI/2 = down) of the ground direction from world point [param from] towards [param to]: the projection of
## a point 10 m along it, or, when that point cannot be projected (behind the third-person camera), the direction on the camera's own axes
## (forward = up the screen). For markers around the own tank (hit arcs, threat cue, edge arrows) that must also point at what is behind.
func screen_angle(from: Vector3, to: Vector3) -> float:
	var d := Vector3(to.x - from.x, 0.0, to.z - from.z)
	if d.length() < 1.0e-4:
		return -PI * 0.5
	d = d.normalized()
	var centre := screen_of(from)
	var toward := screen_of(from + d * 10.0)
	if centre != Vector2.INF and toward != Vector2.INF and toward.distance_to(centre) > 1.0e-3:
		return (toward - centre).angle()
	var b := camera.global_transform.basis
	var fwd := Vector3(-b.z.x, 0.0, -b.z.z).normalized()
	var right := Vector3(b.x.x, 0.0, b.x.z).normalized()
	return Vector2(d.dot(right), -d.dot(fwd)).angle()

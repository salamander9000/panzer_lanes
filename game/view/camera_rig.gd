class_name CameraRig
extends Node3D
## The play camera. Follow mode: elevated, north-up, look-ahead from the cursor's screen offset (RMB = further + slight zoom),
## critically damped, ultrawide clamp ([CameraMath.fit]). Third-person mode: behind the turret, mouse yaw. Screen shake on
## top. Numbers: `data/view/camera.json`. Never touches the sim.

enum Mode { FOLLOW, THIRD_PERSON }

var camera: Camera3D = Camera3D.new()
var mode: Mode = Mode.FOLLOW
## Wheel zoom (1 = base distance; higher = closer).
var zoom: float = 1.0

var _cfg: Dictionary
var _fx_shake: Dictionary
var _offset: Vector2 = Vector2.ZERO
var _offset_vel: Vector2 = Vector2.ZERO
var _zoom_now: float = 1.0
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
	reset()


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


## Wheel steps (+1 in, -1 out), follow mode only.
func add_zoom_steps(steps: int) -> void:
	var f: Dictionary = _cfg["follow"]
	zoom = CameraMath.step_zoom(zoom, steps, float(f["zoom_step"]), float(f["zoom_min"]), float(f["zoom_max"]))


## Moves the camera. [param own_pos] interpolated hull position; [param cursor_ndc] the cursor's offset from the screen
## centre, -1..1 per axis (`Vector2.INF` = none); [param precise] RMB held; [param tp_yaw] third-person look heading (rad).
## Follow look-ahead comes from [param cursor_ndc] (see [method CameraMath.lookahead_offset]) and is limited so the own
## tank stays `safe_margin` inside the screen ([method CameraMath.limit_offset]).
func update(delta: float, own_pos: Vector2, cursor_ndc: Vector2, precise: bool, tp_yaw: float,
		viewport_size: Vector2) -> void:
	var aspect := viewport_size.x / maxf(viewport_size.y, 1.0)
	var pos3: Vector3
	var look3: Vector3
	if mode == Mode.FOLLOW:
		var f: Dictionary = _cfg["follow"]
		var pt := CameraMath.smooth_damp_f(_precise_t, 1.0 if precise else 0.0, _precise_vel,
			float(f["precise_blend_time_s"]), delta)
		_precise_t = clampf(pt.x, 0.0, 1.0)
		_precise_vel = pt.y
		var z := CameraMath.smooth_damp_f(_zoom_now, zoom, _zoom_vel, float(f["zoom_smooth_time_s"]), delta)
		_zoom_now = z.x
		_zoom_vel = z.y
		var eff_zoom := _zoom_now * lerpf(1.0, float(f["precise_zoom"]), _precise_t)
		var dist := float(f["distance_m"]) / eff_zoom
		var x_m := lerpf(float(f["lookahead_x_m"]), float(f["precise_lookahead_x_m"]), _precise_t)
		var z_m := lerpf(float(f["lookahead_z_m"]), float(f["precise_lookahead_z_m"]), _precise_t)
		var target := Vector2.ZERO if cursor_ndc == Vector2.INF else CameraMath.lookahead_offset(cursor_ndc, x_m, z_m)
		var focus_h := float(f["focus_height_m"])
		var pitch := float(f["pitch_deg"])
		var v_fov := float(f["fov_deg"])
		var max_h := float(f["max_h_fov_deg"])
		var margin := float(f["safe_margin"])
		target = CameraMath.limit_offset(own_pos, target, focus_h, pitch, dist, v_fov, max_h, aspect, margin)
		var r := CameraMath.smooth_damp(_offset, target, _offset_vel, float(f["offset_smooth_time_s"]), delta)
		_offset = CameraMath.limit_offset(own_pos, r[0], focus_h, pitch, dist, v_fov, max_h, aspect, margin)
		_offset_vel = r[1]
		var focus := own_pos + _offset
		look3 = Vector3(focus.x, focus_h, focus.y)
		pos3 = CameraMath.follow_position(look3, pitch, dist)
		_apply_fov(v_fov, max_h, aspect)
	else:
		var tp: Dictionary = _cfg["third_person"]
		pos3 = CameraMath.third_person_position(own_pos, tp_yaw, float(tp["back_m"]), float(tp["up_m"]))
		var ahead := own_pos + SimMath.dir(tp_yaw) * float(tp["look_at_m"])
		look3 = Vector3(ahead.x, float(tp["look_at_height_m"]), ahead.y)
		_apply_fov(float(tp["fov_deg"]), float(tp["max_h_fov_deg"]), aspect)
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


func _apply_fov(v_fov: float, max_h: float, aspect: float) -> void:
	var fit := CameraMath.fit(v_fov, aspect, max_h)
	camera.keep_aspect = Camera3D.KEEP_HEIGHT if fit["keep_height"] else Camera3D.KEEP_WIDTH
	camera.fov = fit["fov_deg"]

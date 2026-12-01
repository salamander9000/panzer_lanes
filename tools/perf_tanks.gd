extends Node3D
## Frame-rate test of the tank look: ~10 model tanks (every listed tank id, configurations / guns / kits mixed, drawn by the
## real [TankView] with its variant assembly) driving small circles, plus a few wave vehicles ([UnitView]), under the game's
## light and Environment (`world.json` light, the sky of game/duel/duel.tscn) at the game camera ([CameraRig], default and far
## zoom). V-Sync and the fps cap are off. Prints, per zoom, average fps, 1 % low fps (the 99th percentile frame time), frame
## times, CPU / GPU render time and the renderer's draw calls, then quits. Run it on the real GPU:
##   tools/perf_tanks.sh [--tanks=10] [--units=4] [--seconds=10] [--zooms=default,far] [--ids=pz4g,m4_75] [--camo]
##   (user args after `--`; PL_DISPLAY=desktop is the wrapper's default, PERF_RES=2560x1440 the window size)
## `--zooms` takes `close`, `default`, `far` or a position 0..1; `--warmup=1` seconds are not counted; `--camo` draws the
## camouflage materials; `--spread=14` metres between tanks; `--units-ids=sdkfz222,m8_greyhound,...` the wave vehicles.
## View only: no sim ticks, no rules; the tanks are posed [TankState]s moved by this script.

var _cfg: Dictionary = {}
var _db := DataDB.new()
var _rig := CameraRig.new()
var _sun := DirectionalLight3D.new()
var _tanks: Array[Dictionary] = []   # {view: TankView, state: TankState, center: Vector2, phase: float}
var _units: Array[Dictionary] = []   # {view: UnitView, state: UnitState, center: Vector2, phase: float}
var _zooms: Array[String] = ["default", "far"]
var _zoom_index: int = 0
var _seconds: float = 10.0
var _warmup: float = 1.0
var _speed_mps: float = 4.0
var _radius_m: float = 5.0
var _t_phase: float = 0.0
var _t_total: float = 0.0
var _frame_ms: PackedFloat64Array = PackedFloat64Array()
var _cpu_ms: float = 0.0
var _gpu_ms: float = 0.0
var _samples: int = 0
var _results: Array[String] = []
var _centre: Vector2 = Vector2.ZERO


func _ready() -> void:
	var args := _args()
	var errors := _db.load_dir("res://data")
	if not errors.is_empty():
		push_error("data problems: %s" % [errors])
		get_tree().quit(2)
		return
	for n in ["camera", "world", "models", "effects"]:
		_cfg[n] = _db.view(n)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_seconds = float(args.get("seconds", 10.0))
	_warmup = float(args.get("warmup", 1.0))
	if args.has("zooms"):
		_zooms.clear()
		for z in String(args["zooms"]).split(",", false):
			_zooms.append(z)
	var spread := float(args.get("spread", 14.0))
	_build_environment()
	_build_ground()
	add_child(_rig)
	_rig.setup(_cfg["camera"], _cfg["effects"]["shake"])
	_spawn_tanks(int(args.get("tanks", 10)), String(args.get("ids", "pz4g,jagdpanzer_iv,brummbaer,m4_75,m10")).split(",", false), spread, args.has("camo"))
	_spawn_units(int(args.get("units", 4)), String(args.get("units-ids", "sdkfz222,m8_greyhound,m3_halftrack,opel_blitz")).split(",", false), spread)
	_apply_zoom()
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	print("PERF setup: %d tanks, %d units, %.0f s per zoom (+%.0f s warm-up), window %s, GPU '%s', %s" % [_tanks.size(), _units.size(),
		_seconds, _warmup, get_window().size, RenderingServer.get_video_adapter_name(), _driver()])


func _process(delta: float) -> void:
	_t_total += delta
	_move(delta)
	var vsize := get_viewport().get_visible_rect().size
	_rig.update(delta, _centre, Vector2.INF, false, 0.0, vsize)
	_sun.directional_shadow_max_distance = WorldLight.shadow_range(_cfg["world"]["light"], _rig.distance, true)
	_t_phase += delta
	if _t_phase < _warmup:
		return
	var vp := get_viewport().get_viewport_rid()
	_frame_ms.append(delta * 1000.0)
	_cpu_ms += RenderingServer.viewport_get_measured_render_time_cpu(vp)
	_gpu_ms += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	_samples += 1
	if _t_phase >= _warmup + _seconds:
		_finish_phase()


func _args() -> Dictionary:
	var out: Dictionary = {}
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			continue
		var kv := a.substr(2).split("=", true, 1)
		out[kv[0]] = kv[1] if kv.size() > 1 else "1"
	return out


func _driver() -> String:
	return "%s / %s" % [RenderingServer.get_current_rendering_method(), RenderingServer.get_current_rendering_driver_name()]


## The Environment and sun of the duel scene (the sky colours live in its .tscn), lit by `world.json` `light` like the game.
func _build_environment() -> void:
	var duel := (load("res://game/duel/duel.tscn") as PackedScene).instantiate()
	var we := duel.get_node("WorldEnvironment")
	duel.remove_child(we)
	add_child(we)
	duel.free()
	_sun.name = "Sun"
	add_child(_sun)
	WorldLight.apply(_sun, (we as WorldEnvironment).environment, _cfg["world"]["light"])


func _build_ground() -> void:
	var g: Dictionary = _cfg["world"]["ground"]
	var m := StandardMaterial3D.new()
	m.albedo_color = ViewUtil.color(g["color"])
	m.roughness = 1.0
	var plane := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1000.0, 1000.0)
	plane.mesh = pm
	plane.material_override = m
	add_child(plane)


func _spawn_tanks(count: int, ids: PackedStringArray, spread: float, camo: bool) -> void:
	var rules := SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))
	var models: Dictionary = (_cfg["models"] as Dictionary).duplicate(true)
	if camo:
		for id: String in models["models"]:
			(models["models"] as Dictionary)[id]["camo"] = true
	var combos: Array[Array] = []   # [tank id, loadout]
	for id in ids:
		var t := _db.tank(id)
		var kits: Array = [""]
		kits.append_array(Array(TankConfigs.family_ids(t, "kit")))
		for k: String in kits:
			for cfg: Dictionary in TankConfigs.list(t):
				if TankConfigs.is_planned(cfg) or not TankView.model_listed(models, id):
					continue
				var loadout := {"configuration": str(cfg["id"]), "gun": TankConfigs.gun_ids(cfg)[0]}
				if k != "":
					loadout["kit"] = k
				if TankConfigs.loadout_problems(t, loadout).is_empty() and not TankView.config_needs_greybox(cfg):
					combos.append([id, loadout])
	# interleave the tank ids (pz4g, m4_75, pz4g, ...) so the mix is the same whatever the count
	var by_id: Dictionary = {}
	for c in combos:
		if not by_id.has(c[0]):
			by_id[c[0]] = []
		(by_id[c[0]] as Array).append(c)
	var cols := 5
	for i in count:
		var id := ids[i % ids.size()]
		var list: Array = by_id.get(id, [])
		if list.is_empty():
			push_error("no model loadout for %s" % id)
			continue
		var combo: Array = list[(i / ids.size()) % list.size()]
		var def := TankDef.compose(_db, id, combo[1], rules)
		var center := Vector2(float(i % cols) - (cols - 1) * 0.5, float(i / cols) - 0.5) * spread
		var st := TankState.spawn(i, i % 2, def, center + Vector2(_radius_m, 0.0), 0.0)
		var tv := TankView.new()
		add_child(tv)
		tv.setup(def, _cfg["world"]["tank"], def.side, i == 0, float(_db.gun(def.gun.id)["caliber_mm"]), models,
			TankConfigs.get_config(_db.tank(id), str(combo[1]["configuration"])))
		_tanks.append({"view": tv, "state": st, "center": center, "phase": float(i) * 0.9})


func _spawn_units(count: int, ids: PackedStringArray, spread: float) -> void:
	var rules := SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))
	for i in count:
		var id := ids[i % ids.size()]
		if not _db.has_unit(id):
			continue
		var def := UnitDef.from_dict(id, _db.unit(id), rules)
		var center := Vector2(float(i) - (count - 1) * 0.5, 1.8) * spread
		var us := UnitState.make_vehicle(100 + i, i % 2, def, center + Vector2(_radius_m, 0.0), 0.0, 0, 0, 0)
		us.released = true
		var uv := UnitView.new()
		add_child(uv)
		uv.setup(us, _cfg["models"], _cfg["world"]["tank"], i % 2 == 0)
		_units.append({"view": uv, "state": us, "center": center, "phase": float(i) * 1.3})


func _move(delta: float) -> void:
	var omega := _speed_mps / _radius_m
	for e in _tanks:
		var st: TankState = e["state"]
		e["phase"] = float(e["phase"]) + omega * delta
		var a := float(e["phase"])
		st.prev_pos = st.pos
		st.prev_heading = st.heading
		st.prev_turret_yaw = st.turret_yaw
		st.pos = (e["center"] as Vector2) + Vector2(cos(a), sin(a)) * _radius_m
		st.heading = SimMath.heading_of(Vector2(-sin(a), cos(a)))   # along the circle
		st.turret_yaw = st.heading + 0.6 * sin(a * 0.5)
		(e["view"] as TankView).update(st, 1.0, delta)
	for e in _units:
		var us: UnitState = e["state"]
		e["phase"] = float(e["phase"]) + omega * delta
		var a := float(e["phase"])
		us.prev_pos = us.pos
		us.prev_heading = us.heading
		us.pos = (e["center"] as Vector2) + Vector2(cos(a), sin(a)) * _radius_m
		us.heading = SimMath.heading_of(Vector2(-sin(a), cos(a)))
		us.gun_yaw = us.heading
		(e["view"] as UnitView).update(us, 1.0, delta)


func _apply_zoom() -> void:
	var z := _zooms[_zoom_index]
	_rig.zoom = {"close": 0.0, "default": float((_cfg["camera"]["follow"] as Dictionary)["zoom_default"]), "far": 1.0}.get(z, float(z))
	_rig.reset()
	_t_phase = 0.0
	_frame_ms.clear()
	_cpu_ms = 0.0
	_gpu_ms = 0.0
	_samples = 0


func _finish_phase() -> void:
	var sorted := _frame_ms.duplicate()
	sorted.sort()
	var n := sorted.size()
	var sum := 0.0
	for v in sorted:
		sum += v
	var avg := sum / maxf(n, 1)
	var p99 := sorted[mini(int(ceil(n * 0.99)) - 1, n - 1)] if n > 0 else 0.0
	var info := func(i: RenderingServer.RenderingInfo) -> float: return float(RenderingServer.get_rendering_info(i))
	var line := ("PERF zoom=%s frames=%d avg_fps=%.1f low1pct_fps=%.1f avg_ms=%.2f p99_ms=%.2f max_ms=%.2f cpu_ms=%.2f gpu_ms=%.2f "
		+ "draw_calls=%.0f objects=%.0f primitives=%.0f tex_mem_mb=%.0f") % [_zooms[_zoom_index], n, 1000.0 / maxf(avg, 0.001),
		1000.0 / maxf(p99, 0.001), avg, p99, sorted[n - 1] if n > 0 else 0.0, _cpu_ms / maxf(_samples, 1), _gpu_ms / maxf(_samples, 1),
		info.call(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), info.call(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		info.call(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), info.call(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0]
	print(line)
	_results.append(line)
	_zoom_index += 1
	if _zoom_index >= _zooms.size():
		get_tree().quit(0)
		return
	_apply_zoom()

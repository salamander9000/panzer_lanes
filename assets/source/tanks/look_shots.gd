extends Node3D
## Look screenshots of model tanks in the real game look: the game's light and Environment (`world.json` light, the sky of
## game/duel/duel.tscn), the ground colour, the real [TankView] with its variant assembly and materials. View only.
## Run on the real GPU (Xvfb renders in software and differs):
##   PL_DISPLAY=desktop tools/godot.sh --path . --resolution 1920x1080 --windowed res://assets/source/tanks/look_shots.tscn -- \
##       --tanks=pz4g:0,m4_75:0 --view=close|game|far|orbit --out=/abs/path.png [--yaw=-35] [--turret=15] [--clean]
##       [--eye=x,y,z --target=x,y,z --fov=30] [--spread=9] [--frames=20] [--list] [--light=sun_energy=2.0;ambient_energy=0.45]
## --tanks: tank id : combo index (the loadouts in the order perf_tanks.gd enumerates them; `--list` prints them), laid out
## in a row along x, `--spread` m apart. --view: close = 3/4 front close-up of the first tank (or --eye / --target);
## game / far = the game camera ([CameraRig], zoom_default / far) on the row's centre. --clean hides the team plates.
## --zoom=0..1 overrides the game camera zoom (0 = close). --range=short|medium|long (default: the duel's default preset,
## RangePresets.default_for): the engagement-range preset the game camera frames like the duel and match (B329): the sight
## of the first tank under that preset fits the default zoom ([method CameraRig.set_sight]); `long` keeps the fixed
## `zoom_rects_m` of camera.json (no camera_fit). --wreck=0,2: those row indices are drawn as wrecks (wreck tint and pose).
## A third field picks the hull step and `@<glb name>` draws another model of the same tank (before / after of a model swap, use with
## --clean): --tanks=panther:0:hull_3,panther:0:hull_3@jagdpanther. Hull steps are not in the `--list` combos.
## Camo: env PL_TANK_CAMO=1. Writes the frame after `--frames` frames and quits.

var _db := DataDB.new()
var _cfg: Dictionary = {}
var _args: Dictionary = {}
var _rig := CameraRig.new()
var _cam := Camera3D.new()
var _sun := DirectionalLight3D.new()
var _views: Array[TankView] = []
var _frame := 0
var _centre := Vector2.ZERO
var _range: String = ""   # engagement-range preset (--range=), set in _ready
var _sight_m: float = 0.0   # the first tank's sight under _range (TankDef.vision_m), what the duel's camera fits


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var errors := _db.load_dir("res://data")
	if not errors.is_empty():
		push_error("data problems: %s" % [errors])
		get_tree().quit(2)
		return
	for n in ["camera", "world", "models", "effects"]:
		_cfg[n] = _db.view(n)
	_cfg["world"] = LookPresets.apply(_cfg["world"])   # --look= / PL_LOOK (view only)
	_build_environment()
	_build_ground()
	if _args.has("list"):
		var ids: Array = ["pz4g", "jagdpanzer_iv", "brummbaer", "m4_75", "m10"]
		if _args.has("tanks"):  # --list --tanks=pz3,stug3: the loadouts of those ids
			ids = Array(String(_args["tanks"]).split(",", false)).map(func(s: String) -> String: return s.split(":")[0])
		for id: String in ids:
			var combos := _combos(id)
			for i in combos.size():
				print("COMBO %s:%d %s" % [id, i, combos[i]])
		get_tree().quit(0)
		return
	_range = String(_args.get("range", RangePresets.default_for(_db, "duel")))
	if not RangePresets.has(_db, _range):
		push_error("unknown --range=%s (%s)" % [_range, ", ".join(RangePresets.ids(_db))])
		get_tree().quit(2)
		return
	_spawn()
	var view := String(_args.get("view", "close"))
	if view == "game" or view == "far":
		add_child(_rig)
		_rig.setup(_cfg["camera"], _cfg["effects"]["shake"])
		_rig.set_sight(_sight_m, RangePresets.camera_fit(_db, _range))   # the default zoom follows the sight, as game/duel/duel.gd (B329)
		print("CAMERA range %s sight %.1f m" % [_range, _sight_m])
		_rig.zoom = 1.0 if view == "far" else float((_cfg["camera"]["follow"] as Dictionary)["zoom_default"])
		if _args.has("zoom"):  # 0 = the game's close zoom, zoom_default, 1 = far
			_rig.zoom = float(_args["zoom"])
		_rig.reset()
	else:
		add_child(_cam)
		_cam.current = true
		_cam.fov = float(_args.get("fov", 30.0))
		var eye := _vec(String(_args.get("eye", "-6.5,4.2,-8.5")))
		var target := _vec(String(_args.get("target", "0,1.1,-0.3")))
		var base := ViewUtil.v3(_centre) if not _views.is_empty() else Vector3.ZERO
		if not _args.has("eye"):
			base = _views[0].global_position
		_cam.look_at_from_position(base + eye, base + target, Vector3.UP)


func _process(delta: float) -> void:
	_frame += 1
	if _rig.is_inside_tree():
		_rig.update(delta, _centre, Vector2.INF, false, 0.0, get_viewport().get_visible_rect().size)
		_sun.directional_shadow_max_distance = WorldLight.shadow_range(_cfg["world"]["light"], _rig.distance, true)
	else:
		_sun.directional_shadow_max_distance = WorldLight.shadow_range(_cfg["world"]["light"], 15.0, true)
	if _frame == int(_args.get("frames", 20)):
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var out := String(_args.get("out", "/tmp/opencode/look_shot.png"))
		img.save_png(out)
		print("SHOT ", out, " ", img.get_size())
		get_tree().quit(0)


func _vec(s: String) -> Vector3:
	var p := s.split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2]))


func _build_environment() -> void:
	var duel := (load("res://game/duel/duel.tscn") as PackedScene).instantiate()
	var we := duel.get_node("WorldEnvironment")
	duel.remove_child(we)
	add_child(we)
	duel.free()
	_sun.name = "Sun"
	add_child(_sun)
	if _args.has("light"):  # test option, e.g. --light=sun_energy=2.0;ambient_energy=0.45 (world.json stays as it is)
		var light: Dictionary = (_cfg["world"]["light"] as Dictionary).duplicate(true)
		for kv in String(_args["light"]).split(";", false):
			var p := kv.split("=")
			light[p[0]] = float(p[1]) if p[1].is_valid_float() else p[1]
		var world: Dictionary = (_cfg["world"] as Dictionary).duplicate(true)
		world["light"] = light
		_cfg["world"] = world
		print("LIGHT override ", _args["light"])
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


## Loadouts of a tank in the order tools/perf_tanks.gd builds them (no kit first, then each kit; every listed configuration).
func _combos(id: String) -> Array:
	var t := _db.tank(id)
	var out: Array = []
	var kits: Array = [""]
	kits.append_array(Array(TankConfigs.family_ids(t, "kit")))
	for k: String in kits:
		for cfg: Dictionary in TankConfigs.list(t):
			if TankConfigs.is_planned(cfg) or not TankView.model_listed(_cfg["models"], id):
				continue
			var loadout := {"configuration": str(cfg["id"]), "gun": TankConfigs.gun_ids(cfg)[0]}
			if k != "":
				loadout["kit"] = k
			if TankConfigs.loadout_problems(t, loadout).is_empty() and not TankView.config_needs_greybox(cfg):
				out.append(loadout)
	return out


func _spawn() -> void:
	var rules := SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"), RangePresets.scale_of(_db, _range),
		RangePresets.arc_gravity_mult_of(_db, _range), RangePresets.sight_scale_of(_db, _range))   # as sim/core/match.gd
	var specs := String(_args.get("tanks", "pz4g:0")).split(",", false)
	var spread := float(_args.get("spread", 9.0))
	var yaw := deg_to_rad(float(_args.get("yaw", -35.0)))
	var tyaw := deg_to_rad(float(_args.get("turret", 15.0)))
	for i in specs.size():
		var swap := specs[i].split("@")   # "@<glb name>": the same tank drawn from another glb
		var parts := swap[0].split(":")
		var id := parts[0]
		var combos := _combos(id)
		var loadout: Dictionary = (combos[int(parts[1]) if parts.size() > 1 else 0] as Dictionary).duplicate()
		if parts.size() > 2:
			loadout["hull"] = parts[2]
		var models: Dictionary = _cfg["models"]
		if swap.size() > 1:
			models = models.duplicate(true)
			models["models"][id]["scene"] = "res://assets/models/tanks/%s.glb" % swap[1]
		var def := TankDef.compose(_db, id, loadout, rules)
		var pos := Vector2((float(i) - (specs.size() - 1) * 0.5) * spread, 0.0)
		var st := TankState.spawn(i, 0, def, pos, yaw)
		st.turret_yaw = yaw + tyaw
		st.prev_pos = st.pos
		st.prev_heading = st.heading
		st.prev_turret_yaw = st.turret_yaw
		var tv := TankView.new()
		add_child(tv)
		tv.setup(def, _cfg["world"]["tank"], def.side, i == 0, float(_db.gun(def.gun.id)["caliber_mm"]), models,
			TankConfigs.get_config(_db.tank(id), str(loadout["configuration"])))
		tv.update(st, 1.0, 0.0)
		if str(i) in String(_args.get("wreck", "")).split(",", false):  # --wreck=1,3: these row indices drawn as wrecks
			tv._set_dead()
		if _args.has("clean"):
			if tv._marker != null:
				tv._marker.visible = false
			if tv._top_plate != null:
				tv._top_plate.visible = false
		print("TANK %s %s at %s" % [specs[i], loadout, pos])
		_views.append(tv)
		if i == 0:
			_sight_m = def.vision_m
	_centre = Vector2.ZERO

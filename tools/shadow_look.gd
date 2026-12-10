extends "res://assets/source/tanks/look_shots.gd"
## Shadow-filter look study (B121 / B352 / B365): one tank at a time on the plain ground under the game's real sun, Environment, shadow range and
## follow camera (pitch / fov / zoom distances from camera.json through [CameraRig], the sight-fitted default zoom of the short range preset), at
## several hull headings, default and far zoom. Subjects: the raw glbs `wespe` and `priest` (no data entry yet) and the game's TankView of `m4`
## (m4_75, closed turret: ground shadow) and `m10` (open turret well), plus `block` (a 1 x 4 x 20 m wall: straight shadow edge to measure the penumbra). Run with tools/shadow_look.sh (see there); it saves
## `<out>/<subject>_h<heading>_<zoom>.png` for every combination and quits. The look comes from the data: `--look=<preset>[+<preset>]` merges
## data/view/look_presets/<name>.json over world.json (shadow_* presets change `light`), `--pcss_quality=0..5` overrides project.godot
## `soft_shadow_filter_quality` at runtime, `--light=key=value;...` overrides single `light` keys.
## Args (after `--`): --subjects=wespe,priest,m10,m4 --headings=0,35,180,320 --zooms=default,far,close --out=/abs/dir --settle=12 --zoom_default=0.5

const GLBS := {"wespe": "res://assets/models/tanks/wespe.glb", "priest": "res://assets/models/tanks/m7_priest.glb"}
const SPACING_M := 80.0

var _subjects: Dictionary = {}   # name -> {node: Node3D, hull: Node3D, x: float}
var _jobs: Array = []   # [subject, heading deg, zoom name]
var _job := -1
var _wait := 0
var _busy := false


func _spawn() -> void:
	if _args.has("pcss_quality"):
		RenderingServer.directional_soft_shadow_filter_set_quality(int(_args["pcss_quality"]) as RenderingServer.ShadowQuality)
		print("PCSS quality override ", _args["pcss_quality"])
	_args["tanks"] = "m4_75:0,m10:0"
	_args["spread"] = str(SPACING_M)
	_args["clean"] = "1"
	_args["view"] = "game"
	_args["turret"] = "0"
	super._spawn()
	_subjects["m4"] = {"node": _views[0], "hull": _views[0].hull_root, "x": 0.0}
	_subjects["m10"] = {"node": _views[1], "hull": _views[1].hull_root, "x": 0.0}
	for name: String in GLBS:
		var n := (load(GLBS[name]) as PackedScene).instantiate() as Node3D
		add_child(n)
		_subjects[name] = {"node": n, "hull": n, "x": 0.0}
	var block := MeshInstance3D.new()   # `block`: a 1 x 4 x 20 m wall along z, its shadow edge (a straight line on screen) measures the penumbra width
	var bm := BoxMesh.new()
	bm.size = Vector3(1.0, 4.0, 20.0)
	block.mesh = bm
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.6, 0.6, 0.6)
	block.material_override = bmat
	block.position = Vector3(0.0, 2.0, 0.0)
	add_child(block)
	_subjects["block"] = {"node": block, "hull": block, "x": 0.0, "y": 2.0}
	var want := String(_args.get("subjects", "wespe,priest,m10,m4")).split(",", false)
	var headings := String(_args.get("headings", "0,35,180,320")).split(",", false)
	var zooms := String(_args.get("zooms", "default,far")).split(",", false)
	for s in want:
		for h in headings:
			for z in zooms:
				_jobs.append([s, float(h), z])
	print("SHADOW_LOOK jobs ", _jobs.size(), " look=", LookPresets.requested(), " ", _cfg["world"]["light"]["sun_angular_distance_deg"], " blur ",
		_cfg["world"]["light"]["shadow_blur"])


func _process(delta: float) -> void:
	_frame += 1
	_rig.update(delta, _centre, Vector2.INF, false, 0.0, get_viewport().get_visible_rect().size)
	_sun.directional_shadow_max_distance = WorldLight.shadow_range(_cfg["world"]["light"], _rig.distance, true)
	if _busy or _frame < 3:
		return
	if _wait > 0:
		_wait -= 1
		return
	if _job >= 0:
		_busy = true
		await _capture_job()
		_busy = false
	_job += 1
	if _job >= _jobs.size():
		_busy = true
		get_tree().quit(0)
		return
	_setup_job(_jobs[_job])


func _setup_job(job: Array) -> void:
	var subject: String = job[0]
	for k: String in _subjects:
		(_subjects[k]["node"] as Node3D).visible = (k == subject)
	var hull := _subjects[subject]["hull"] as Node3D
	hull.position = Vector3(0.0, float(_subjects[subject].get("y", 0.0)), 0.0)
	hull.rotation.y = ViewUtil.yaw_of(deg_to_rad(float(job[1])))
	_centre = Vector2.ZERO
	_rig.zoom = 1.0 if job[2] == "far" else 0.0 if job[2] == "close" else float(_args.get("zoom_default", (_cfg["camera"]["follow"] as Dictionary)["zoom_default"]))
	_rig.reset()
	_wait = int(_args.get("settle", 12))


func _capture_job() -> void:
	await RenderingServer.frame_post_draw
	var job: Array = _jobs[_job]
	var img := get_viewport().get_texture().get_image()
	var dir := String(_args.get("out", "/tmp/opencode/shadow_look"))
	DirAccess.make_dir_recursive_absolute(dir)
	var path := "%s/%s_h%d_%s.png" % [dir, job[0], int(job[1]), job[2]]
	img.save_png(path)
	print("SHOT ", path, " ", img.get_size(), " cam ", snappedf(_rig.distance, 0.1), " m")

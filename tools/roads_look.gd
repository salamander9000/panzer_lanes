extends SceneTree
## Look study of the road hierarchy and the village ground (island-villages round 2): a small test map with a broad `road_main` (with a bend and a junction pad),
## a N-S crossing, a secondary `road`, and a village (street, paths, yards, a garden, houses, a fence), drawn through the real [WorldView] (splat rasterised at
## load; no bake for the test id), at the game camera. Run (real GPU for speed, or Xvfb for a slow soft render):
## PL_DISPLAY=desktop tools/godot.sh --path . --resolution 1600x900 --fixed-fps 30 --script res://tools/roads_look.gd -- --out=/tmp/opencode/roads [--size=1600x900] [--frames=20]
## Writes <out>/junction.png and <out>/village.png (camera: pitch 55 deg, fov 40, distance `dist` of the spot).

const SPOTS := {
	"junction": {"at": Vector3(-20.0, 0.0, 0.0), "dist": 62.0},
	"village": {"at": Vector3(60.0, 0.0, 20.0), "dist": 62.0},
	"overview": {"at": Vector3(0.0, 0.0, 10.0), "dist": 170.0},
}

var _out: String = "/tmp/opencode/roads"
var _size := Vector2i(1600, 900)
var _frames: int = 20


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--frames="):
			_frames = maxi(int(a.substr(9)), 2)
		elif a.begins_with("--size="):
			var wh := a.substr(7).split("x")
			if wh.size() == 2:
				_size = Vector2i(int(wh[0]), int(wh[1]))
	_run()


func _g(id: String, look: String, cx: float, cz: float, w: float, d: float, heading: float = 0.0) -> Dictionary:
	return {"id": id, "look": look, "kind": "box", "center": [cx, cz], "size": [w, d], "heading_deg": heading}


func _house(id: String, look: String, cx: float, cz: float, w: float, d: float, heading: float, brk: bool = false) -> Dictionary:
	var o := {"id": id, "look": look, "kind": "box", "center": [cx, cz], "size": [w, d], "heading_deg": heading, "height": "high", "height_m": 5.5}
	return o


func _map_dict() -> Dictionary:
	var ground: Array = []
	# the cross-map road: broad, a bend to the east, a junction pad where the N-S crossing meets it
	for i in 9:
		var x := -90.0 + 20.0 * i
		var z := 0.0 if i < 5 else 6.0 * float(i - 4)
		ground.append(_g("rm_%d" % i, "road_main", x, z, 22.0, 9.0, 0.0 if i < 5 else -16.0))
	ground.append(_g("rmpad_1", "road_main", -20, 0, 13, 13))
	for i in 6:   # the N-S crossing
		ground.append(_g("rmx_%d" % i, "road_main", -20, -50.0 + 20.0 * i, 8.0, 22.0))
	# a secondary road leaving the main road to the north-west and a track to the south
	for i in 4:
		ground.append(_g("road_a_%d" % i, "road", -70.0 + 4.0 * i, -12.0 - 12.0 * i, 5.0, 14.0, -12.0))
	for i in 3:
		ground.append(_g("road_b_%d" % i, "road", 20.0, 12.0 + 12.0 * i, 5.0, 14.0))
	# the village: a street from the main road, paths to the doors, yards, a garden
	for i in 5:
		ground.append(_g("st_%d" % i, "street", 40.0 + 12.0 * i, 20, 14.0, 5.0))
	ground.append(_g("stpad_1", "street", 40, 20, 8, 8))
	ground.append(_g("path_1", "path", 52, 8, 2.4, 12.0))
	ground.append(_g("path_2", "path", 72, 32, 2.4, 12.0))
	ground.append(_g("yard_1", "yard", 54, 2, 20, 14))
	ground.append(_g("yard_2", "yard", 74, 38, 18, 12))
	ground.append(_g("garden_1", "garden", 90, 6, 14, 12))
	ground.append(_g("field_1", "field", 84, 50, 30, 16))
	var obstacles: Array = [
		_house("h_a", "house", 54, -3, 12, 8, 0.0),
		_house("h_b", "house", 74, 45, 11, 8, 180.0),
		_house("h_c", "barn", 90, 22, 13, 8.5, 270.0),
		{"id": "fen_1", "look": "fence", "kind": "box", "center": [66, 10], "size": [8, 0.2], "heading_deg": 90, "height": "low", "height_m": 1.1,
			"breakable": {"kind": "fence"}},
		{"id": "fen_2", "look": "fence", "kind": "box", "center": [90, 14], "size": [14, 0.2], "heading_deg": 90, "height": "low", "height_m": 1.1},
	]
	return {"bounds": {"min": [-110, -70], "max": [110, 70]}, "obstacles": obstacles, "ground": ground, "starts": {}}


func _run() -> void:
	var db := DataDB.new()
	db.load_dir("res://data")
	var cfg: Dictionary = db.view("world")
	var map := MapDef.from_dict("roads_look", _map_dict(), SimRules.from_dicts(db.rules("sim"), db.rules("armour")))
	var vp := SubViewport.new()
	vp.size = _size
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = root.msaa_3d
	root.add_child(vp)
	var world := Node3D.new()
	vp.add_child(world)
	var sun := DirectionalLight3D.new()
	world.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	WorldLight.apply(sun, env, cfg["light"])
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var wv := WorldView.new()
	world.add_child(wv)
	wv.build(map, cfg, KitPlan.overrides(_map_dict()))
	var cam := Camera3D.new()
	cam.fov = 40.0
	world.add_child(cam)
	cam.current = true
	for spot: String in SPOTS:
		var s: Dictionary = SPOTS[spot]
		var at: Vector3 = s["at"]
		var d := float(s["dist"])
		cam.look_at_from_position(at + Vector3(0.0, d * sin(deg_to_rad(55.0)), d * cos(deg_to_rad(55.0))), at)
		for i in _frames:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		var path := "%s/%s.png" % [_out, spot]
		DirAccess.make_dir_recursive_absolute(_out)
		print("roads_look: %s %s" % [path, img.save_png(path)])
	quit()

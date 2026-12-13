extends SceneTree
## Look study of the destructible scenery (debug tool, task island-villages): builds a tiny test map with a lone tree, a wall span and a house with two remnant
## boxes, draws it through the real [WorldView] / [MapView] with the world kit, takes a picture of each, breaks them through [method MapView.on_scenery_broken]
## (the view side only, as the `scenery_broken` event does it) and takes the pictures again. Run:
## tools/godot.sh --path . --resolution 1280x720 --fixed-fps 30 --script res://tools/scenery_look.gd -- --out=/tmp/opencode/scenery [--size=1280x720] [--frames=12] [--only=before|after]
## Writes <out>/<spot>_before.png and <out>/<spot>_after.png for the spots tree, wall, house.

const SPOTS := {
	"tree": {"at": Vector3(-34.0, 0.0, 0.0), "dist": 26.0},
	"wall": {"at": Vector3(0.0, 0.0, 0.0), "dist": 24.0},
	"house": {"at": Vector3(34.0, 0.0, 0.0), "dist": 36.0},
}

var _out: String = "/tmp/opencode/scenery"
var _size := Vector2i(1280, 720)
var _frames: int = 12
var _only: String = ""   # "before" / "after": just that set of pictures


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--frames="):
			_frames = maxi(int(a.substr(9)), 2)
		elif a.begins_with("--only="):
			_only = a.substr(7)
		elif a.begins_with("--size="):
			var wh := a.substr(7).split("x")
			if wh.size() == 2:
				_size = Vector2i(int(wh[0]), int(wh[1]))
	_run()


func _map_dict() -> Dictionary:
	return {
		"bounds": {"min": [-70, -40], "max": [70, 40]},
		"obstacles": [
			{"id": "t1", "look": "tree", "kind": "box", "center": [-34, 0], "size": [2, 2], "heading_deg": 0, "height": "high", "height_m": 9,
				"breakable": {"kind": "tree"}},
			{"id": "t2", "look": "tree", "kind": "box", "center": [-30, 5], "size": [2, 2], "heading_deg": 0, "height": "high", "height_m": 9},
			{"id": "w1", "look": "wall", "kind": "box", "center": [0, 0], "size": [10, 1.2], "heading_deg": 90, "height": "low", "height_m": 1.0,
				"breakable": {"kind": "wall"}},
			{"id": "w2", "look": "wall", "kind": "box", "center": [0, -8], "size": [10, 1.2], "heading_deg": 90, "height": "low", "height_m": 1.0},
			{"id": "h1", "look": "house", "kind": "box", "center": [34, 0], "size": [12, 10], "heading_deg": 0, "height": "high", "height_m": 5.5,
				"breakable": {"kind": "house", "remnant": [
					{"center": [30, -2], "size": [5, 4], "heading_deg": 0, "height_m": 3.0},
					{"center": [38, 2], "size": [4, 5], "heading_deg": 0, "height_m": 2.2}]}},
			{"id": "h2", "look": "house", "kind": "box", "center": [34, 14], "size": [12, 10], "heading_deg": 0, "height": "high", "height_m": 5.5},
		],
		"starts": {},
	}


func _run() -> void:
	var db := DataDB.new()
	db.load_dir("res://data")
	var cfg: Dictionary = db.view("world")
	var map := MapDef.from_dict("scenery_look", _map_dict(), SimRules.from_dicts(db.rules("sim"), db.rules("armour")))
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
	wv.build(map, cfg)
	var cam := Camera3D.new()
	cam.fov = 40.0
	world.add_child(cam)
	cam.current = true
	var mv := wv.map_view
	for phase: String in ["before", "after"]:
		if phase == "after":
			for id: String in ["t1", "w1", "h1"]:
				print("break %s: %s" % [id, mv.on_scenery_broken({"id": id, "dir_deg": 70.0})])
		if _only != "" and _only != phase:
			continue
		for spot: String in SPOTS:
			var s: Dictionary = SPOTS[spot]
			var at: Vector3 = s["at"]
			var d := float(s["dist"])
			cam.look_at_from_position(at + Vector3(0.0, d * sin(deg_to_rad(55.0)), d * cos(deg_to_rad(55.0))), at)
			for i in _frames:
				await process_frame
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			var path := "%s/%s_%s.png" % [_out, spot, phase]
			DirAccess.make_dir_recursive_absolute(_out)
			print("scenery_look: %s %s" % [path, img.save_png(path)])
	quit()

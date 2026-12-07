extends SceneTree
## One still of a scene at an exact size (`--size=WxH`), for tools/look_shots.sh. `tools/shot.sh` uses Godot's movie writer, which always writes the
## project's 1920x1080 whatever `--resolution` says, and a desktop window is clamped by the shell (2560x1371 for 2560x1440); this renders the scene
## into a SubViewport of exactly the asked size (the root viewport's anti-aliasing copied) and saves that.
## Run: tools/godot.sh --path . --resolution 1280x720 --fixed-fps 30 --script res://tools/look_shot.gd -- --size=2560x1440 --scene=res://x.tscn --frames=60 --out=/tmp/x.png [scene args]
## The scene gets the other user args (`OS.get_cmdline_user_args()` stays whole, so it sees `--scene` too: harmless).

var _frames: int = 60
var _out: String = "/tmp/opencode/look_shot.png"
var _n: int = 0
var _done: bool = false
var _view: SubViewport = null


func _initialize() -> void:
	var scene_path := "res://game/duel/duel.tscn"
	var size := Vector2i(2560, 1440)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--scene="):
			scene_path = a.substr(8)
		elif a.begins_with("--frames="):
			_frames = maxi(int(a.substr(9)), 1)
		elif a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--size="):
			var wh := a.substr(7).split("x")
			if wh.size() == 2:
				size = Vector2i(int(wh[0]), int(wh[1]))
	var packed := load(scene_path) as PackedScene
	if packed == null:
		push_error("look_shot: cannot load %s" % scene_path)
		quit(2)
		_done = true
		return
	_view = SubViewport.new()
	_view.size = size
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_view.msaa_3d = root.msaa_3d
	_view.screen_space_aa = root.screen_space_aa
	_view.use_taa = root.use_taa
	_view.scaling_3d_mode = root.scaling_3d_mode
	_view.scaling_3d_scale = root.scaling_3d_scale
	_view.anisotropic_filtering_level = root.anisotropic_filtering_level
	root.add_child(_view)
	_view.add_child(packed.instantiate())


func _process(_delta: float) -> bool:
	if _done:
		return true
	_n += 1
	if _n >= _frames:
		_done = true
		_capture()
	return false


func _capture() -> void:
	await RenderingServer.frame_post_draw
	var img := _view.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(_out.get_base_dir())
	var err := img.save_png(_out)
	print("look_shot: %s %dx%d (error %d)" % [_out, img.get_width(), img.get_height(), err])
	quit(0 if err == OK else 1)

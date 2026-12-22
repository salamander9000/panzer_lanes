extends SceneTree
## Side-view evidence of the gun / turret joints of tests/unit/test_garage_gun_mounts.gd: each assembly from the exact left and right side and
## from the side slightly above, close on the mount, on a plain neutral background (every pixel of that grey is see-through), plus a whole-tank view as in
## the garage, and one sheet with the measured numbers (tests/unit/garage_mount_measure.gd). `tools/garage_side_views.gd`'s output is untouched.
## Run: tools/godot.sh --path . --script res://tools/garage_gun_mounts.gd -- --out=<dir>
## Options: `--extra=<faction>:<turret>[/<part>]:<gun>[/<part>],...` more assemblies on their own sheet (10_extra_sheet.png).

const M = preload("res://tests/unit/garage_mount_measure.gd")

const SIZE := Vector2i(720, 540)
const CLOSE_M: float = 1.15
const BACKGROUND := Color(0.62, 0.65, 0.68)

var _out: String = ""
var _view: SubViewport
var _cam: Camera3D
var _failed: int = 0


func _initialize() -> void:
	var extra: Array[Array] = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
		elif a.begins_with("--extra="):
			for spec in a.trim_prefix("--extra=").split(","):
				var f := spec.split(":")
				var t := f[1].split("/")
				var g := f[2].split("/")
				extra.append([f[0], t[0], t[1] if t.size() > 1 else "", g[0], g[1] if g.size() > 1 else "", "-"])
	if _out == "":
		push_error("garage_gun_mounts: --out=<dir> is required")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	_run(extra)


func _run(extra: Array[Array]) -> void:
	await process_frame
	_setup()
	await _sheet(M.CASES, "00_gun_mounts_sheet.png")
	if not extra.is_empty():
		await _sheet(extra, "10_extra_sheet.png")
	if _failed > 0:
		push_error("garage_gun_mounts: %d assemblies failed to build" % _failed)
	quit(1 if _failed > 0 else 0)


func _setup() -> void:
	_view = SubViewport.new()
	_view.size = SIZE
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = BACKGROUND
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.87, 0.9)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	_view.add_child(we)
	for dir: Vector3 in [Vector3(14, 22, -6), Vector3(-14, 16, -10)]:
		var sun := DirectionalLight3D.new()
		sun.light_energy = 0.8
		_view.add_child(sun)
		sun.look_at_from_position(dir, Vector3.ZERO)
	_cam = Camera3D.new()
	_cam.near = 0.1
	_cam.far = 200.0
	_view.add_child(_cam)
	_cam.current = true


func _shot(target: Vector3, offset: Vector3, ortho_m: float) -> Image:
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL if ortho_m > 0.0 else Camera3D.PROJECTION_PERSPECTIVE
	if ortho_m > 0.0:
		_cam.size = ortho_m
	else:
		_cam.fov = 40.0
	_cam.look_at_from_position(target + offset, target, Vector3.UP)
	for i in 2:
		await process_frame
	await RenderingServer.frame_post_draw
	return _view.get_texture().get_image()


func _sheet(cases: Array, file: String) -> void:
	var art := GarageArt.new()
	var rows: Array[Dictionary] = []
	var n := 0
	for c: Array in cases:
		n += 1
		var tank := M.build_case(art, c)
		if tank == null:
			push_error("garage_gun_mounts: cannot build " + M.case_name(c))
			_failed += 1
			continue
		var r := M.measure(tank)
		_view.add_child(tank)
		var gun := tank.find_child("Gun", true, false) as Node3D
		var pivot := GarageFit.relative_transform(gun, tank).origin
		# the turret face at the joint: the gun's rear end less how far it goes in (the turret's own box reaches further forward on some)
		var rear := -INF
		for p in GarageFit.faces_in(gun as MeshInstance3D, tank):
			rear = maxf(rear, p.z)
		var focus := Vector3(pivot.x, pivot.y, rear - float(r["depth"]) - 0.05)
		var imgs: Array[Image] = []
		imgs.append(await _shot(focus, Vector3(-20.0, 0.0, 0.0), CLOSE_M))   # left side (front of the tank on the left)
		imgs.append(await _shot(focus, Vector3(20.0, 0.0, 0.0), CLOSE_M))
		imgs.append(await _shot(focus, Vector3(-20.0, 7.3, 0.0), CLOSE_M))
		imgs.append(await _shot(Vector3(0.0, 1.3, -0.8), Vector3(-8.5, 4.2, -9.0), 0.0))
		var names := ["left", "right", "above", "garage"]
		for i in imgs.size():
			imgs[i].save_png(_out.path_join("%s%02d_%s.png" % ["x" if file.begins_with("10") else "", n, names[i]]))
		rows.append({"title": "%02d  %s" % [n, M.case_name(c)], "imgs": imgs,
			"detail": "enters %.1f cm   see-through in the joint: %s   above: %s   below: %s" % [float(r["depth"]) * 100.0, M.zone_text(r["mount"]),
				M.zone_text(r["above"]), M.zone_text(r["below"])]})
		_view.remove_child(tank)
		tank.free()
	await _compose(rows, file)


func _compose(rows: Array[Dictionary], file: String) -> void:
	var cell := Vector2i(480, 360)
	var row_h := cell.y + 64
	var sheet := SubViewport.new()
	sheet.size = Vector2i(cell.x * 4 + 50, row_h * rows.size() + 10)
	sheet.disable_3d = true
	sheet.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sheet)
	var bg := ColorRect.new()
	bg.color = Color(0.13, 0.14, 0.16)
	bg.size = Vector2(sheet.size)
	sheet.add_child(bg)
	var y := 6
	for r in rows:
		for line: Array in [[r["title"], 0, 22, Color(1, 0.85, 0.35)], [r["detail"], 28, 16, Color.WHITE]]:
			var label := Label.new()
			label.text = str(line[0])
			label.position = Vector2(10, y + int(line[1]))
			label.add_theme_font_size_override("font_size", int(line[2]))
			label.add_theme_color_override("font_color", line[3] as Color)
			sheet.add_child(label)
		var x := 10
		for src: Image in r["imgs"]:
			var img: Image = src.duplicate()
			img.resize(cell.x, cell.y, Image.INTERPOLATE_LANCZOS)
			var rect := TextureRect.new()
			rect.texture = ImageTexture.create_from_image(img)
			rect.position = Vector2(x, y + 56)
			sheet.add_child(rect)
			x += cell.x + 10
		y += row_h
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	sheet.get_texture().get_image().save_png(_out.path_join(file))
	print("garage_gun_mounts: wrote ", _out.path_join(file))
	sheet.queue_free()

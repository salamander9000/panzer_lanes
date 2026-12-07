extends Node3D
## Look shots of the wave units and structures next to the baked tanks, in the game light (world.json light, the sky of
## game/duel/duel.tscn, the ground colour), view only. Real GPU (inside the bake lock):
##   flock /tmp/opencode/pl-bake.lock env PL_DISPLAY=desktop tools/godot.sh --path . --resolution 2560x1440 --windowed \
##       res://assets/source/units/look_units.tscn -- --items=tank:pz4g,unit:sdkfz222:t1,struct:pillbox:w --view=game \
##       --out=/abs/out.png [--yaw=-35] [--spread=9] [--zoom=0.5] [--each=/abs/prefix] [--frames=20]
## --items: kind:id[:flags] in a row along x. kinds: tank (TankView, loadout 0), unit / struct (the imported glb, res://),
## unit_before / struct_before (a glb loaded at runtime from --before=<dir>/<id>.glb: the pre-bake model, its tank_palette /
## tank_track materials replaced by the game's .tres like the import does). flags: w = wreck (Wreck shown alone),
## s / s<k> = super wave paint (see _super_paint), t0 / t1 = team colour (world.json tank player / enemy marker colour for units, map.objective.team_colors 0 / 1 for structures).
## --view=game: the game camera (CameraRig, zoom_default or --zoom) on the row centre; close: 3/4 front close-up of item 0.
## --size=WxH: the render size (a SubViewport, default 2560x1440; the window size does not matter).
## --each=<prefix>: instead of the row, every item alone in a 3/4 close-up, written to <prefix>_<i>.png.

var _db := DataDB.new()
var _cfg: Dictionary = {}
var _args: Dictionary = {}
var _rig := CameraRig.new()
var _cam := Camera3D.new()
var _sun := DirectionalLight3D.new()
var _items: Array[Node3D] = []
var _sizes: Array[float] = []
var _pos: Array[Vector3] = []
var _frame := 0
var _each := -1
var _sv := SubViewport.new()   # fixed render size (--size=WxH), independent of the window the desktop allows


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_db.load_dir("res://data")
	for n in ["camera", "world", "models", "effects"]:
		_cfg[n] = _db.view(n)
	_cfg["world"] = LookPresets.apply(_cfg["world"])   # --look= / PL_LOOK (view only)
	var duel := (load("res://game/duel/duel.tscn") as PackedScene).instantiate()
	var we := duel.get_node("WorldEnvironment")
	duel.remove_child(we)
	add_child(we)
	duel.free()
	add_child(_sun)
	WorldLight.apply(_sun, (we as WorldEnvironment).environment, _cfg["world"]["light"])
	var gm := StandardMaterial3D.new()
	gm.albedo_color = ViewUtil.color(_cfg["world"]["ground"]["color"])
	gm.roughness = 1.0
	var plane := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1000.0, 1000.0)
	plane.mesh = pm
	plane.material_override = gm
	add_child(plane)
	_spawn()
	var sz := String(_args.get("size", "2560x1440")).split("x")
	_sv.size = Vector2i(int(sz[0]), int(sz[1]))
	_sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_sv.msaa_3d = get_viewport().msaa_3d
	_sv.screen_space_aa = get_viewport().screen_space_aa
	_sv.use_taa = get_viewport().use_taa
	_sv.positional_shadow_atlas_size = get_viewport().positional_shadow_atlas_size
	add_child(_sv)
	if _args.has("each"):
		_each = 0
		_sv.add_child(_cam)
		_cam.current = true
		_place_each()
	elif String(_args.get("view", "game")) == "game":
		_sv.add_child(_rig)
		_rig.setup(_cfg["camera"], _cfg["effects"]["shake"])
		_rig.zoom = float(_args.get("zoom", (_cfg["camera"]["follow"] as Dictionary)["zoom_default"]))
		_rig.reset()
	else:
		_sv.add_child(_cam)
		_cam.current = true
		_cam.fov = 30.0
		var b := _pos[0]
		_cam.look_at_from_position(b + Vector3(-6.5, 4.2, -8.5), b + Vector3(0, 1.0, 0), Vector3.UP)


func _place_each() -> void:
	for i in _items.size():
		_items[i].visible = i == _each
	var b := _pos[_each]
	var s := _sizes[_each]
	_cam.fov = 30.0
	var d := s * 1.75 + 2.5
	_cam.look_at_from_position(b + Vector3(-0.62, 0.45, -0.64).normalized() * d, b + Vector3(0, s * 0.16, 0), Vector3.UP)


func _process(delta: float) -> void:
	_frame += 1
	if _rig.is_inside_tree():
		_rig.update(delta, Vector2.ZERO, Vector2.INF, false, 0.0, Vector2(_sv.size))
		_sun.directional_shadow_max_distance = WorldLight.shadow_range(_cfg["world"]["light"], _rig.distance, true)
	else:
		_sun.directional_shadow_max_distance = WorldLight.shadow_range(_cfg["world"]["light"], 40.0, true)
	if _frame < int(_args.get("frames", 20)):
		return
	_frame = 0
	await RenderingServer.frame_post_draw
	var img := _sv.get_texture().get_image()
	var out := String(_args.get("out", "/tmp/opencode/look_units.png"))
	if _each >= 0:
		out = "%s_%02d.png" % [String(_args["each"]), _each]
	img.save_png(out)
	print("SHOT ", out, " ", img.get_size())
	if _each >= 0 and _each + 1 < _items.size():
		_each += 1
		_place_each()
		return
	get_tree().quit(0)


func _spawn() -> void:
	var rows := String(_args.get("items", "tank:pz4g")).split("/", false)
	var spread := float(_args.get("spread", 9.0))
	var row_m := float(_args.get("row_m", 12.0))
	var yaw := deg_to_rad(float(_args.get("yaw", -35.0)))
	var rules := SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))
	var specs: Array[String] = []
	var places: Array[Vector3] = []
	for r in rows.size():
		var row := rows[r].split(",", false)
		for j in row.size():
			specs.append(row[j])
			places.append(Vector3((float(j) - (row.size() - 1) * 0.5) * spread, 0.0, (float(r) - (rows.size() - 1) * 0.5) * row_m))
	for i in specs.size():
		var p := specs[i].split(":")
		var kind := p[0]
		var id := p[1]
		var flags := p.slice(2)
		var pos := places[i]
		var node: Node3D = null
		var size := 6.0
		if kind == "tank":
			var loadout := _combo0(id)
			var def := TankDef.compose(_db, id, loadout, rules)
			var st := TankState.spawn(i, 0, def, Vector2(pos.x, pos.z), yaw)
			st.prev_pos = st.pos
			st.prev_heading = st.heading
			st.turret_yaw = yaw + deg_to_rad(15.0)
			st.prev_turret_yaw = st.turret_yaw
			var tv := TankView.new()
			add_child(tv)
			tv.setup(def, _cfg["world"]["tank"], def.side, "t0" in flags, float(_db.gun(def.gun.id)["caliber_mm"]), _cfg["models"],
				TankConfigs.get_config(_db.tank(id), str(loadout["configuration"])))
			tv.update(st, 1.0, 0.0)
			if "w" in flags:
				tv._set_dead()
			node = tv
		else:
			var cat := "units" if kind.begins_with("unit") else "structures"
			var root: Node3D
			if kind.ends_with("_before"):
				root = _load_before(cat, id)
			else:
				root = (load("res://assets/models/%s/%s.glb" % [cat, id]) as PackedScene).instantiate() as Node3D
			add_child(root)
			root.position = pos
			root.rotation.y = yaw
			var wreck := root.find_child("Wreck", true, false) as Node3D
			if wreck != null:
				wreck.visible = "w" in flags
			if "w" in flags:
				for n in ["Body", "Gun", "TeamMarker"]:
					var c := root.find_child(n, true, false) as Node3D
					if c != null:
						c.visible = false
			var team := 1 if "t1" in flags else 0
			_tint_marker(root, cat, team)
			for f in flags:
				if f.begins_with("s"):
					_super_paint(root, f.substr(1))
			var aabb := _aabb(root)
			size = maxf(aabb.size.x, maxf(aabb.size.z, aabb.size.y))
			node = root
		_items.append(node)
		_sizes.append(size)
		_pos.append(pos)
		print("ITEM %s %s %s" % [kind, id, flags])


## The first plain loadout of a tank (look_shots.gd _combos order, no kit).
func _combo0(id: String) -> Dictionary:
	var t := _db.tank(id)
	for cfg: Dictionary in TankConfigs.list(t):
		if TankConfigs.is_planned(cfg) or TankView.config_needs_greybox(cfg):
			continue
		var loadout := {"configuration": str(cfg["id"]), "gun": TankConfigs.gun_ids(cfg)[0]}
		if TankConfigs.loadout_problems(t, loadout).is_empty():
			return loadout
	return {}


func _tint_marker(root: Node3D, cat: String, team: int) -> void:
	var m := root.find_child("TeamMarker", true, false) as MeshInstance3D
	if m == null or m.mesh == null:
		return
	var col: Color
	if cat == "units":
		col = ViewUtil.color(_cfg["world"]["tank"]["player_marker_color" if team == 0 else "enemy_marker_color"])
	else:
		col = ViewUtil.color(_cfg["world"]["map"]["objective"]["team_colors"][str(team)])
	for s in m.mesh.get_surface_count():
		var src := m.get_active_material(s)
		if src == null:
			continue
		var copy := src.duplicate() as Material
		if cat == "units":
			ViewUtil.set_tint(copy, col)
		elif copy is StandardMaterial3D:
			(copy as StandardMaterial3D).albedo_color = col   # map_view.gd set_structure_team
		m.set_surface_override_material(s, copy)


## Flag s (super wave paint, ADR 0052): every surface on <group>_body gets <group>_super_body.tres. Flag s<k> (a
## candidate from the work folder): a copy of the base material with the albedo --super_albedo_<group>_<k>=/abs.png.
func _super_paint(n: Node, k: String) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mi := n as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s)
			if mat == null or not mat.resource_name.ends_with("_body"):
				continue
			var group := mat.resource_name.trim_suffix("_body")
			var key := "super_albedo_%s_%s" % [group, k]
			var sup: Material
			if k != "":
				var sm := mat.duplicate() as ShaderMaterial
				var img := Image.load_from_file(String(_args[key]))
				img.generate_mipmaps()
				sm.set_shader_parameter("albedo_map", ImageTexture.create_from_image(img))
				sup = sm
			else:
				sup = load("res://assets/textures/units/%s/%s_super_body.tres" % [group, group])
			mi.set_surface_override_material(s, sup)
	for c in n.get_children():
		_super_paint(c, k)


func _load_before(cat: String, id: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var path := "%s/%s.glb" % [String(_args.get("before", "")), id]
	if doc.append_from_file(path, state) != OK:
		push_error("cannot read " + path)
		return Node3D.new()
	var root := doc.generate_scene(state) as Node3D
	var subs := {"tank_palette": load("res://assets/textures/tanks/tank_palette.tres"), "tank_track": load("res://assets/textures/tanks/tank_track.tres")}
	_remat(root, subs if cat == "units" else {})
	return root


func _remat(n: Node, subs: Dictionary) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mi := n as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s)
			if mat != null and subs.has(mat.resource_name.get_slice(".", 0)):
				mi.set_surface_override_material(s, subs[mat.resource_name.get_slice(".", 0)])
	for c in n.get_children():
		_remat(c, subs)


func _aabb(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if not mi.is_visible_in_tree() or mi.mesh == null:
			continue
		var b := mi.global_transform * mi.mesh.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out

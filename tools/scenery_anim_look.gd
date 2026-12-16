extends SceneTree
## Review capture of the animated scenery destruction (task island-town-crushing): draws the real lanes_03 through [WorldView] (the village kit, the real tree fields), breaks chosen
## obstacles through the view handler ([method MapView.on_scenery_broken], the view side of the `scenery_broken` event; the sim is not involved) and writes **frame strips**
## from the gameplay camera angle (pitch 55 deg, fov 40): intact -> mid-collapse -> settled, one PNG per case, numbered. Dust comes from a real [FxView]; the debris pool, the
## animation and the dust run at the fixed 30 Hz frame time.
##
##   tools/godot.sh --path . --resolution 1280x720 --fixed-fps 30 --script res://tools/scenery_anim_look.gd -- --out=/tmp/opencode/anim [--only=house,barn] [--cell=480x270] [--cols=4]
##
## Cases (in order): tree_ram, tree_shell, tree_small, fence, wall_stone, wall_brick, house, barn, mass (30 trees + a wall + a house at once), and `line` (a Pz IV driving through a
## row of trees at 8 m/s, with the suspension kick). `--movie=<case>` renders one case as frames for `ffmpeg` instead (to --out/<case>_%04d.png at --cell size).

const CASES: Array[String] = ["tree_ram", "tree_shell", "tree_small", "fence", "wall_stone", "wall_brick", "house", "barn", "mass", "line", "town_church", "town_shops"]
## Output names of the cases that are not numbered by their position (the town buildings, with their authored roof / beam nodes).
const FILES := {"town_church": "14_town_church_collapse", "town_shops": "15_town_shop_row"}
const TIMES_S: Array[float] = [0.0, 0.2, 0.4, 0.6, 0.9, 1.3, 2.0, 3.2]

var _out: String = "/tmp/opencode/anim"
var _cell := Vector2i(480, 270)
var _cols: int = 4
var _only: PackedStringArray = PackedStringArray()
var _movie: String = ""
var _db: DataDB
var _map: MapDef
var _mv: MapView
var _fx: FxView
var _vp: SubViewport
var _cam: Camera3D
var _match: Match


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--only="):
			_only = a.substr(7).split(",")
		elif a.begins_with("--movie="):
			_movie = a.substr(8)
		elif a.begins_with("--cols="):
			_cols = maxi(int(a.substr(7)), 1)
		elif a.begins_with("--cell="):
			var wh := a.substr(7).split("x")
			if wh.size() == 2:
				_cell = Vector2i(int(wh[0]), int(wh[1]))
	_run()


func _run() -> void:
	_db = DataDB.new()
	_db.load_dir("res://data")
	var cfg: Dictionary = _db.view("world")
	var rules := SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))
	var raw := _raw()
	_map = MapDef.from_dict("anim_look", raw, rules)
	_vp = SubViewport.new()
	_vp.size = _cell
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_vp.msaa_3d = root.msaa_3d
	root.add_child(_vp)
	var world := Node3D.new()
	_vp.add_child(world)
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
	wv.build(_map, cfg, KitPlan.overrides(raw))
	_mv = wv.map_view
	_mv.scenery.anim_enabled = true
	# a real match only to give FxView its dust (no sight: everything is drawn)
	var setup := MatchSetup.new()
	setup.map_id = "duel_arena"
	setup.start = "headon"
	setup.add_seat(0, "pz4g")
	setup.add_seat(1, "m4_75")
	_match = Match.new(_db, setup, 1)
	_fx = FxView.new()
	world.add_child(_fx)
	_fx.setup(_match, _db, _db.view("effects"), cfg["tank"], 0, 1, null)
	_mv.scenery.dust.connect(func(kind: StringName, at: Vector2, size: float) -> void: _fx.scenery_dust(kind, at, size))
	_cam = Camera3D.new()
	_cam.fov = 40.0
	_cam.far = 900.0
	world.add_child(_cam)
	_cam.current = true
	await process_frame
	await process_frame
	DirAccess.make_dir_recursive_absolute(_out)
	var n := 0
	for c in CASES:
		n += 1
		if (not _only.is_empty() and not _only.has(c)) or (_movie != "" and _movie != c):
			continue
		print("scenery_anim_look: case %s" % c)
		await _case(c, n)
	quit()


# --- the test map: one spot per case on open ground, the village kit's own props (as lanes_03 places them) ----------------------

const _SPOT := {
	"tree_ram": Vector2(-200, 0), "tree_shell": Vector2(-140, 0), "tree_small": Vector2(-80, 0), "fence": Vector2(-20, 0), "wall_stone": Vector2(40, 0),
	"wall_brick": Vector2(100, 0), "house": Vector2(170, 0), "barn": Vector2(-200, 70), "mass": Vector2(0, 110), "line": Vector2(-150, -70),
	"town_church": Vector2(-120, 70), "town_shops": Vector2(120, 70),
}


func _box(id: String, look: String, at: Vector2, size: Array, heading: float, high: bool, height: float, br: Dictionary, prop: String = "") -> Dictionary:
	var o := {"id": id, "kind": "box", "height": "high" if high else "low", "height_m": height, "look": look, "center": [at.x, at.y], "size": size, "heading_deg": heading,
		"breakable": br}
	if prop != "":
		o["prop"] = prop
	return o


func _tree_ob(id: String, at: Vector2, prop: String, scale: float, yaw: float, crush: String) -> Dictionary:
	return _box(id, "tree", at, [0.9, 0.9] if crush == "tree_large" else [0.5, 0.5], 0.0, true, 9.0,
		{"kind": "tree", "crush": crush, "canopy_m": 5.5, "prop": prop, "scale": scale, "yaw_deg": yaw, "group": "look"})


func _raw() -> Dictionary:
	var obs: Array = []
	var s: Dictionary = _SPOT
	obs.append(_tree_ob("c_tree_ram", s["tree_ram"], "tree_oak", 1.0, 30.0, "tree_large"))
	obs.append(_tree_ob("c_tree_shell", s["tree_shell"], "tree_pine", 1.0, 200.0, "tree_large"))
	obs.append(_tree_ob("c_tree_small", s["tree_small"], "tree_poplar", 0.55, 80.0, "tree_small"))
	for k in ["tree_ram", "tree_shell", "tree_small"]:   # neighbours that stay standing (size reference)
		obs.append(_box("n_" + k, "tree", (s[k] as Vector2) + Vector2(-9.0, 2.0), [0.9, 0.9], 0.0, true, 9.0, {}, ""))
		(obs[obs.size() - 1] as Dictionary).erase("breakable")
	obs.append(_box("c_fence", "fence", s["fence"], [8, 0.2], 90.0, false, 1.2, {"kind": "fence"}, "vk_fence_paling"))
	obs.append(_box("c_wall_stone", "wall", s["wall_stone"], [7.4, 1], -90.0, true, 2.5, {"kind": "wall"}, "vk_wall_stone_high"))
	obs.append(_box("c_wall_brick", "wall", s["wall_brick"], [7.4, 1], -90.0, true, 2.5, {"kind": "wall"}, "vk_wall_brick_high"))
	var hc: Vector2 = s["house"]
	obs.append(_box("c_house", "house", hc, [11.9, 8], 0.0, true, 8.3, {"kind": "house", "remnant": [
		{"center": [hc.x + 4.2, hc.y], "size": [3.2, 7.7], "heading_deg": 0, "height_m": 3.6}]}, "vk_house_halftimber"))
	var bc: Vector2 = s["barn"]
	obs.append(_box("c_barn", "barn", bc, [14, 8.6], 0.0, true, 7.3, {"kind": "house", "remnant": [
		{"center": [bc.x + 5.3, bc.y], "size": [3, 8.3], "heading_deg": 0, "height_m": 2.9}]}, "vk_barn_timber"))
	var mc: Vector2 = s["mass"]
	for i in 30:
		var p := mc + Vector2(float(i % 6) * 5.0 - 12.0, float(i / 6) * 5.0 - 22.0)
		obs.append(_tree_ob("m_tree_%d" % i, p, ["tree_oak", "tree_poplar", "tree_pine"][i % 3], 0.85 + 0.1 * float(i % 3), float(i) * 47.0, "tree_large"))
	obs.append(_box("m_wall", "wall", mc + Vector2(-26.0, 0.0), [7.4, 1], -90.0, true, 2.5, {"kind": "wall"}, "vk_wall_stone_high"))
	obs.append(_box("m_house", "house", mc + Vector2(26.0, -4.0), [11.9, 8], 0.0, true, 8.3, {"kind": "house", "remnant": [
		{"center": [mc.x + 30.2, mc.y - 4.0], "size": [3.2, 7.7], "heading_deg": 0, "height_m": 3.6}]}, "vk_house_halftimber"))
	var lc: Vector2 = s["line"]
	for i in 7:
		obs.append(_tree_ob("l_tree_%d" % i, lc + Vector2(float(i) * 10.0, 0.0), ["tree_oak", "tree_pine", "tree_poplar"][i % 3], 0.9, float(i) * 61.0, "tree_large"))
	# the town buildings as the real lanes_03 places them (church heading 90, a shop row heading -90), moved to their spots
	var ch: Vector2 = s["town_church"]
	obs.append(_box("t_church", "house", ch, [30, 13], 90.0, true, 28.0, {"kind": "house", "remnant": [
		{"center": [ch.x, ch.y - 10.8], "size": [8, 12.7], "heading_deg": 90, "height_m": 20}]}, "vt_church"))
	var sc: Vector2 = s["town_shops"]
	var shops := ["vt_shop_b", "vt_shop_a", "vt_shop_b"]
	for i in 3:
		var c := sc + Vector2(0.0, float(i) * 9.6 - 9.6)
		obs.append(_box("t_shop_%d" % i, "house", c, [9, 8], -90.0, true, 9.5, {"kind": "house", "remnant": [
			{"center": [c.x, c.y + 3.2], "size": [2.2, 7.7], "heading_deg": -90, "height_m": 4.5}]}, shops[i]))
	return {"bounds": {"min": [-260, -120], "max": [260, 160]}, "obstacles": obs, "starts": {}}


func _event(ob: ObstacleDef, cause: String, dir_deg: float, crush: String = "") -> Dictionary:
	var c := ob.poly.centroid
	var dirv := SimMath.dir(deg_to_rad(dir_deg))
	var hull := c - dirv * 5.0 + SimMath.right(deg_to_rad(dir_deg)) * -0.9   # a hull passing just left of the trunk (the trunk is on its right): the tree falls to the right
	return {"id": ob.id, "kind": String(ob.breakable_kind), "cause": cause, "dir_deg": dir_deg, "crush": crush, "pos": [c.x, c.y],
		"point": [hull.x, hull.y] if cause == "ram" or cause == "contact" else [c.x, c.y], "impact_mps": 7.0 if cause == "ram" else 0.0, "by": 0}


func _look_at(at: Vector2, dist: float, height: float = 1.5) -> void:
	var c := Vector3(at.x, height, at.y)
	_cam.look_at_from_position(c + Vector3(0.0, dist * sin(deg_to_rad(55.0)), dist * cos(deg_to_rad(55.0))), c)


# --- the cases --------------------------------------------------------------------------------------------------------

func _case(name: String, index: int) -> void:
	var sv := _mv.scenery
	var focus := Vector2.ZERO
	var dist := 30.0
	var events: Array[Dictionary] = []
	match name:
		"tree_ram":
			focus = _SPOT[name]
			events.append(_event(_map.obstacle_by_id("c_tree_ram"), "ram", 90.0, "tree_large"))
		"tree_shell":
			focus = _SPOT[name]
			events.append(_event(_map.obstacle_by_id("c_tree_shell"), "shell", 90.0))
		"tree_small":
			focus = _SPOT[name]
			dist = 22.0
			events.append(_event(_map.obstacle_by_id("c_tree_small"), "contact", 90.0, "tree_small"))
		"fence":
			focus = _SPOT[name]
			dist = 22.0
			events.append(_event(_map.obstacle_by_id("c_fence"), "contact", 0.0))
		"wall_stone":
			focus = _SPOT[name]
			dist = 24.0
			events.append(_event(_map.obstacle_by_id("c_wall_stone"), "ram", 0.0, "wall_reinforced"))
		"wall_brick":
			focus = _SPOT[name]
			dist = 24.0
			events.append(_event(_map.obstacle_by_id("c_wall_brick"), "ram", 0.0, "wall_brick"))
		"house":
			focus = _SPOT[name]
			dist = 40.0
			events.append(_event(_map.obstacle_by_id("c_house"), "shell", 90.0))
		"barn":
			focus = _SPOT[name]
			dist = 44.0
			events.append(_event(_map.obstacle_by_id("c_barn"), "shell", 90.0))
		"mass":
			focus = _SPOT[name]
			dist = 75.0
			for i in 30:
				events.append(_event(_map.obstacle_by_id("m_tree_%d" % i), "ram", 60.0 + float(i) * 12.0, "tree_large"))
			events.append(_event(_map.obstacle_by_id("m_wall"), "ram", 0.0, "wall_reinforced"))
			events.append(_event(_map.obstacle_by_id("m_house"), "shell", 90.0))
		"line":
			await _line_case(index)
			return
		"town_church":
			focus = (_SPOT[name] as Vector2) + Vector2(0.0, -6.0)   # the tower end is on the north
			dist = 70.0
			events.append(_event(_map.obstacle_by_id("t_church"), "shell", 90.0))
		"town_shops":
			focus = _SPOT[name]
			dist = 46.0
			for i in 3:
				var e := _event(_map.obstacle_by_id("t_shop_%d" % i), "shell", 90.0)
				e["_at"] = float(i) * 0.45   # one after the other, as a barrage walks along the row
				events.append(e)
	_look_at(focus, dist)
	var intact := await _grab(0)
	var later: Array[Dictionary] = []
	for e in events:
		if float(e.get("_at", 0.0)) > 0.0:
			later.append(e)
		else:
			_mv.on_scenery_broken(e)
	var frames: Array[Image] = [intact]
	var f := 0
	var last := int(round(TIMES_S[TIMES_S.size() - 1] * 30.0))
	var times: Array[int] = []
	for t in TIMES_S:
		times.append(int(round(t * 30.0)))
	if _movie != "":
		for fr in range(0, last + 1):
			_release(later, float(fr) / 30.0)
			await _tick(true)
			_save(_vp.get_texture().get_image(), "%s/%s_%04d.png" % [_out, name, fr])
		return
	while f < last:
		f += 1
		_release(later, float(f) / 30.0)
		var want := f in times
		await _tick(want)
		if want:
			frames.append(_vp.get_texture().get_image())
	_strip(frames, "%s/%s.png" % [_out, FILES.get(name, "%02d_%s" % [index, name])])
	sv.finish_all(true)
	print("  anim stats %s, debris %d" % [sv.stats, sv.debris().active_count])


## Breaks the delayed events whose time ([param t_s]) has come.
func _release(later: Array[Dictionary], t_s: float) -> void:
	while not later.is_empty() and float(later[0]["_at"]) <= t_s:
		_mv.on_scenery_broken(later.pop_front())


## One 1/30 s frame; renders (UPDATE_ONCE) only when [param render].
func _tick(render: bool) -> void:
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE if render else SubViewport.UPDATE_DISABLED
	await process_frame
	if render:
		await RenderingServer.frame_post_draw


func _grab(frames: int) -> Image:
	for i in maxi(frames, 1):
		await _tick(true)
	return _vp.get_texture().get_image()


func _line_case(index: int) -> void:
	var sv := _mv.scenery
	var tanks := _match.state.tanks
	var t := tanks[0]
	var view := TankView.new()
	_vp.get_child(0).add_child(view)
	view.setup(t.def, _db.view("world")["tank"], t.def.side, true, 75.0, _db.view("models"))
	var trees: Array[ObstacleDef] = []
	for i in 7:
		trees.append(_map.obstacle_by_id("l_tree_%d" % i))
	t.heading = deg_to_rad(90.0)
	t.prev_heading = t.heading
	t.turret_yaw = t.heading
	t.prev_turret_yaw = t.heading
	t.pos = Vector2(trees[0].poly.centroid.x - 14.0, trees[0].poly.centroid.y)
	t.prev_pos = t.pos
	var frames: Array[Image] = []
	var fps := 30.0
	var speed := 8.0
	var next := 0
	var total := int(round(5.5 * fps))
	var shots: Array[int] = [0, 20, 40, 60, 80, 100, 130, 160]
	_look_at(Vector2(trees[3].poly.centroid.x, trees[0].poly.centroid.y), 52.0)
	for fr in total + 1:
		t.prev_pos = t.pos
		t.pos += Vector2(speed / fps, 0.0)
		while next < trees.size() and t.pos.x + t.def.hull_length_m * 0.5 >= trees[next].poly.centroid.x:
			var e := _event(trees[next], "ram", 90.0, "tree_large")
			e["point"] = [t.pos.x, t.pos.y]   # the hull's real position: the tree is knocked to the side it stood on
			_mv.on_scenery_broken(e)
			view.kick(1.4, 0.6 * (1.0 if next % 2 == 0 else -1.0))
			next += 1
		view.update(t, 1.0, 1.0 / fps)
		var want := fr in shots
		await _tick(want)
		if want:
			frames.append(_vp.get_texture().get_image())
	view.queue_free()
	_strip(frames, "%s/%02d_line.png" % [_out, index])
	sv.finish_all(true)


func _strip(frames: Array[Image], path: String) -> void:
	var rows := int(ceil(float(frames.size()) / float(_cols)))
	var img := Image.create(_cell.x * _cols, _cell.y * rows, false, Image.FORMAT_RGBA8)
	for i in frames.size():
		var fimg := frames[i]
		fimg.convert(Image.FORMAT_RGBA8)
		img.blit_rect(fimg, Rect2i(Vector2i.ZERO, fimg.get_size()), Vector2i((i % _cols) * _cell.x, (i / _cols) * _cell.y))
	_save(img, path)


func _save(img: Image, path: String) -> void:
	print("scenery_anim_look: %s %s" % [path, img.save_png(path)])

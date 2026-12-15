extends SceneTree
## Real-sim check of the round-3 view (task island-town-crushing): a heavy tank rams through a tree line and a light tank bounces off a large tree on a **converted lanes_03**
## (forests as individual tree obstacles), the sim's own events drive the view the way the duel scene does (SceneryView, Minimap, PreviewCull, FxView dust, hull kick), and at the end the
## view's state is compared with the sim's: no standing tree drawn where the sim tree is broken, no broken tree where the sim tree stands. Exit code 1 on a mismatch.
##
##   godot --headless --path . --script res://tools/scenery_real_check.gd -- --map=/path/lanes_03_converted.json
##   tools/godot.sh --path . --resolution 1280x720 --fixed-fps 30 --script res://tools/scenery_real_check.gd -- --map=... --render --out=/tmp/opencode/real [--cell=480x270]
##
## It builds a temporary data dir (`/tmp/opencode/itc_real_data`: the repo's data with that one map file swapped in, symlinks), runs 130 ticks and prints PASS / FAIL lines.
## `--render` also writes a frame strip of the heavy tank's run (`13_ram_line_real.png`) from the gameplay camera angle.

var _map_file: String = "/data/worktrees/pl-itc-map/out/lanes_03_trees_only.json"
var _render: bool = false
var _out: String = "/tmp/opencode/real"
var _cell := Vector2i(480, 270)
var _fails: int = 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			_map_file = a.substr(6)
		elif a == "--render":
			_render = true
		elif a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--cell="):
			var wh := a.substr(7).split("x")
			_cell = Vector2i(int(wh[0]), int(wh[1]))
	_run()


func _check(ok: bool, what: String) -> void:
	print("%s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_fails += 1


## The repo's data with `maps/lanes_03.json` replaced by [member _map_file] (everything else symlinked).
func _data_dir() -> String:
	var dir := "/tmp/opencode/itc_real_data"
	OS.execute("rm", ["-rf", dir])
	DirAccess.make_dir_recursive_absolute(dir + "/maps")
	var root_dir := ProjectSettings.globalize_path("res://data")
	for f in DirAccess.get_files_at(root_dir) + DirAccess.get_directories_at(root_dir):
		if f != "maps":
			OS.execute("ln", ["-s", root_dir + "/" + f, dir + "/" + f])
	for f in DirAccess.get_files_at(root_dir + "/maps"):
		if f != "lanes_03.json":
			OS.execute("ln", ["-s", root_dir + "/maps/" + f, dir + "/maps/" + f])
	OS.execute("cp", [_map_file, dir + "/maps/lanes_03.json"])
	return dir


func _run() -> void:
	var db := DataDB.new()
	var problems := db.load_dir(_data_dir())
	_check(problems.is_empty(), "the converted map and the data validate %s" % (str(problems.slice(0, 3)) if not problems.is_empty() else ""))
	var raw: Dictionary = db.map("lanes_03")
	var setup := MatchSetup.new()
	setup.map_id = "lanes_03"
	setup.start = "mid_duel"
	setup.add_seat(0, "tiger1")
	setup.add_seat(1, "stuart")
	var m := Match.new(db, setup, 7)
	var map := m.state.map
	var heavy := m.state.tanks[0]
	var light := m.state.tanks[1]
	print("map: %d obstacles, heavy %s %.0f t, light %s %.0f t" % [map.obstacles.size(), heavy.tank_id, heavy.def.weight_t, light.tank_id, light.def.weight_t])
	# --- the paths: the tree row with the most trunks on a straight eastward line, and a lone large tree
	var trees: Array[ObstacleDef] = []
	for ob in map.obstacles:
		if ob.breakable_kind == &"tree" and ob.crush_class == &"tree_large":
			trees.append(ob)
	var best_start := Vector2.ZERO
	var best_n := -1
	for t0 in trees:
		var p := t0.poly.centroid
		var n := 0
		for t1 in trees:
			var q := t1.poly.centroid
			if absf(q.y - p.y) < 1.4 and q.x > p.x - 1.0 and q.x < p.x + 45.0:
				n += 1
		if n > best_n and absf(p.x) < 300.0 and absf(p.y) < 150.0:
			best_n = n
			best_start = p
	var heavy_from := best_start + Vector2(-45.0, 0.0)
	print("tree line: %d trunks on the heavy tank's path from %s" % [best_n, heavy_from])
	var lone: ObstacleDef = null
	var lone_d := -1.0
	for t0 in trees:
		var p := t0.poly.centroid
		if absf(p.x) > 250.0 or p.distance_to(heavy_from) < 120.0:
			continue
		var near := 1.0e9
		for t1 in trees:
			if t1 != t0:
				near = minf(near, t1.poly.centroid.distance_to(p))
		if near > lone_d:
			lone_d = near
			lone = t0
	var light_from := lone.poly.centroid + Vector2(-14.0, 0.0)
	print("lone large tree %s, nearest neighbour %.1f m" % [lone.id, lone_d])
	for tk: Array in [[heavy, heavy_from], [light, light_from]]:
		var t: TankState = tk[0]
		t.pos = tk[1]
		t.prev_pos = t.pos
		t.heading = deg_to_rad(90.0)
		t.prev_heading = t.heading
		t.turret_yaw = t.heading
		t.prev_turret_yaw = t.heading
	# --- the view, as the duel builds it
	var vp: SubViewport = null
	var world := Node3D.new()
	if _render:
		vp = SubViewport.new()
		vp.size = _cell
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		vp.msaa_3d = root.msaa_3d
		root.add_child(vp)
		vp.add_child(world)
		var sun := DirectionalLight3D.new()
		world.add_child(sun)
		var env := Environment.new()
		env.background_mode = Environment.BG_SKY
		var sky := Sky.new()
		sky.sky_material = ProceduralSkyMaterial.new()
		env.sky = sky
		WorldLight.apply(sun, env, db.view("world")["light"])
		var we := WorldEnvironment.new()
		we.environment = env
		world.add_child(we)
	else:
		root.add_child(world)
	var wv := WorldView.new()
	world.add_child(wv)
	wv.build(map, db.view("world"), KitPlan.overrides(raw))
	var mv := wv.map_view
	var sv := mv.scenery
	sv.anim_enabled = true
	sv.set_process(false)   # the loop below advances it by exactly one tick per sim tick
	var views: Array[TankView] = []
	for t in m.state.tanks:
		var v := TankView.new()
		world.add_child(v)
		v.setup(t.def, db.view("world")["tank"], t.def.side, t.id == 0, 75.0, db.view("models"))
		views.append(v)
	var fx := FxView.new()
	world.add_child(fx)
	fx.setup(m, db, db.view("effects"), db.view("world")["tank"], 0, 1, null)
	sv.dust.connect(func(kind: StringName, at: Vector2, size: float) -> void: fx.scenery_dust(kind, at, size))
	var minimap := Minimap.new()
	root.add_child(minimap)
	minimap.setup(db.view("minimap"), map)
	var cull := PreviewCull.new(map)
	var cam: Camera3D = null
	if _render:
		cam = Camera3D.new()
		cam.fov = 40.0
		cam.far = 900.0
		world.add_child(cam)
		cam.current = true
	await process_frame
	var standing0 := 0
	for ob in map.obstacles:
		if ob.breakable_kind == &"tree" and not ob.broken:
			standing0 += 1
	_check(sv.settled().count == 0, "nothing settled before the run")
	# --- the run: the sim steps, its events drive the view
	var counts := {"broken": 0, "ram": 0, "contact": 0, "shell": 0, "damaged": 0, "bumps": 0, "heavy_breaks": 0, "light_breaks": 0, "light_bump_mps": 0.0}
	var light_collided := false
	var shots: Array[int] = [30, 48, 60, 72, 84, 100, 120, 150]
	var frames: Array[Image] = []
	var ticks := 200
	for tick in ticks:
		var cmds := {0: TankCommand.make(1.0, 0.0, heavy.pos + SimMath.dir(heavy.heading) * 50.0), 1: TankCommand.make(1.0, 0.0, light.pos + SimMath.dir(light.heading) * 50.0)}
		var events := m.step(cmds)
		for e in events:
			var d := e.data
			match e.type:
				&"scenery_broken":
					counts["broken"] += 1
					counts[String(d["cause"])] = int(counts.get(String(d["cause"]), 0)) + 1
					if int(d["by"]) == 0:
						counts["heavy_breaks"] += 1
					elif int(d["by"]) == 1:
						counts["light_breaks"] += 1
					mv.on_scenery_broken(d)
					minimap.scenery_broken(StringName(d["kind"]), Vector2(float(d["pos"][0]), float(d["pos"][1])))
					cull.refresh()
					if String(d["cause"]) == "ram" and int(d["by"]) >= 0:
						views[int(d["by"])].kick(minf(float(d["impact_mps"]) * 0.35, 3.0), 1.0)
				&"scenery_damaged":
					counts["damaged"] += 1
					sv.damage_obstacle(d)
				&"collision":
					if String(d.get("kind", "")) == "obstacle" and float(d.get("impact_mps", 0.0)) > 0.0:
						counts["bumps"] += 1
						if int(d["a"]) == 1:
							light_collided = true
							counts["light_bump_mps"] = maxf(float(counts["light_bump_mps"]), float(d["impact_mps"]))
		sv.advance(1.0 / 30.0)
		for t in m.state.tanks:
			views[t.id].update(t, 1.0, 1.0 / 30.0)
		if _render and tick in shots:
			FairView.set_units(PackedVector3Array([ViewUtil.v3(heavy.pos, 1.0)]), ViewUtil.v3(heavy.pos))   # the canopies in front of the tank fade, as in the game
			var c := heavy.pos + Vector2(8.0, 0.0)
			var tgt := Vector3(c.x, 1.0, c.y)
			cam.look_at_from_position(tgt + Vector3(0.0, 40.0 * sin(deg_to_rad(55.0)), 40.0 * cos(deg_to_rad(55.0))), tgt)
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			await process_frame
			await RenderingServer.frame_post_draw
			frames.append(vp.get_texture().get_image())
		elif _render:
			await process_frame
	for i in 150:   # let every animation land
		sv.advance(1.0 / 30.0)
	print("events: %s" % str(counts))
	# --- what the sim did
	_check(int(counts["heavy_breaks"]) >= 3, "the heavy tank flattened trees on its way (%d)" % int(counts["heavy_breaks"]))
	_check(int(counts["ram"]) >= 1, "with cause ram")
	_check(int(counts["light_breaks"]) == 0, "the light tank broke nothing")
	_check(light_collided, "the light tank bumped the large tree (impact %.1f m/s)" % float(counts["light_bump_mps"]))
	var light_tree_standing := map.obstacle_by_id(lone.id) != null and not lone.broken
	_check(light_tree_standing, "and the large tree stands")
	_check(heavy.pos.x > heavy_from.x + 20.0, "the heavy tank drove through (x %.1f from %.1f)" % [heavy.pos.x, heavy_from.x])
	# --- the view against the sim, tree for tree
	var mismatch := 0
	var broken_n := 0
	for ob in map.obstacles:
		if ob.breakable_kind != &"tree":
			continue
		var drawn_standing := sv.is_standing(ob.id) and mv.kit.has_slots(ob.id)
		if ob.broken:
			broken_n += 1
			if drawn_standing or sv.is_standing(ob.id) or mv.kit.has_slots(ob.id):
				mismatch += 1
		elif not drawn_standing:
			mismatch += 1
	_check(mismatch == 0, "view and sim agree for all %d trees (%d broken, %d mismatches)" % [standing0, broken_n, mismatch])
	_check(broken_n == map.tree_break_log.size(), "the sim's tree_break_log has them all (%d)" % map.tree_break_log.size())
	_check(sv.settled().count == broken_n * 4, "every broken tree is 4 slots of the settled pool (%d for %d)" % [sv.settled().count, broken_n])
	_check(sv.active_animations() == 0 and sv.debris().active_count == 0, "no animation or debris left")
	_check(minimap.trees_removed == broken_n and minimap.static_refreshes == 0, "the minimap took %d dots off without a static redraw" % minimap.trees_removed)
	var near := cull.near_obstacles(Vector2.ZERO, 0.0, 2.0, 100.0, Vector2.ZERO, 1.0)
	var bad := 0
	for ob in near:
		if ob.broken:
			bad += 1
	_check(bad == 0 and near.size() == map.obstacles.size() - broken_n, "the shot preview's cull skips the broken trees (%d kept)" % near.size())
	_check(cull.rebuilds == 1, "and never rebuilt")
	_check(map.version == 0, "the map's version did not move for crush trees")
	if _render and not frames.is_empty():
		DirAccess.make_dir_recursive_absolute(_out)
		var cols := 4
		var rows := int(ceil(float(frames.size()) / float(cols)))
		var img := Image.create(_cell.x * cols, _cell.y * rows, false, Image.FORMAT_RGBA8)
		for i in frames.size():
			frames[i].convert(Image.FORMAT_RGBA8)
			img.blit_rect(frames[i], Rect2i(Vector2i.ZERO, frames[i].get_size()), Vector2i((i % cols) * _cell.x, (i / cols) * _cell.y))
		print("strip: %s %s" % [_out + "/13_ram_line_real.png", img.save_png(_out + "/13_ram_line_real.png")])
	print("scenery_real_check: %s" % ("FAILED (%d)" % _fails if _fails > 0 else "all passed"))
	quit(1 if _fails > 0 else 0)

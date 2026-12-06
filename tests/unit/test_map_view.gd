extends GutTest
## The map views: pure helpers ([MapMath], [MeshBatch]), the map drawn from the real data ([MapView] on front_01 / lanes_01), the
## minimap transform, the follow camera's map bounds and the one-seat match of the `none` opponent. Rules are tested in tests/sim.

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())


func _map(id: String) -> MapDef:
	return MapDef.from_dict(id, _db.map(id), SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))


func _pts(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Array in a:
		out.append(Vector2(float(p[0]), float(p[1])))
	return out


# --- lane strip ----------------------------------------------------------------------------------------------

func test_strip_outline_straight_line_is_offset_by_the_half_width() -> void:
	var e := MapMath.strip_outline(_pts([[0, 0], [10, 0]]), 3.0)
	assert_eq(e[0].size(), 2)
	assert_eq(e[1].size(), 2)
	for i in 2:
		assert_almost_eq(absf(e[0][i].y), 3.0, 1e-5, "left %d" % i)
		assert_almost_eq(e[0][i].y, -e[1][i].y, 1e-5, "right is the mirror")
		assert_almost_eq(e[0][i].x, float(i) * 10.0, 1e-5)


func test_strip_outline_right_angle_mitres_to_sqrt2_and_caps_sharp_corners() -> void:
	var e := MapMath.strip_outline(_pts([[0, 0], [10, 0], [10, 10]]), 2.0)
	assert_almost_eq((e[0][1] - Vector2(10, 0)).length(), 2.0 * sqrt(2.0), 1e-4, "a 90 degree corner: half width / cos 45")
	assert_almost_eq((e[1][1] - Vector2(10, 0)).length(), 2.0 * sqrt(2.0), 1e-4)
	assert_almost_eq(e[0][1].distance_to(e[1][1]), 4.0 * sqrt(2.0), 1e-4, "the two sides sit on opposite sides of the corner")
	var sharp := MapMath.strip_outline(_pts([[0, 0], [10, 0], [0, 1]]), 2.0, 2.0)   # a hairpin: the mitre would be huge
	assert_lte((sharp[0][1] - Vector2(10, 0)).length(), 2.0 * 2.0 + 1e-4, "capped at miter_limit x half width")
	assert_eq(MapMath.strip_outline(_pts([[0, 0]]), 2.0)[0].size(), 0, "fewer than two points: nothing")


func test_along_and_length() -> void:
	var line := _pts([[0, 0], [10, 0], [10, 20]])
	assert_almost_eq(MapMath.polyline_length(line), 30.0, 1e-6)
	var a := MapMath.along(line, 4.0)
	assert_eq(a["pos"], Vector2(4, 0))
	assert_eq(a["dir"], Vector2(1, 0))
	var b := MapMath.along(line, 15.0)
	assert_almost_eq((b["pos"] as Vector2).y, 5.0, 1e-5)
	assert_eq(b["dir"], Vector2(0, 1), "the second segment")
	assert_eq(MapMath.along(line, 999.0)["pos"], Vector2(10, 20), "clamped to the end")
	assert_eq(MapMath.along(line, -5.0)["pos"], Vector2(0, 0), "clamped to the start")


func test_flat_text_never_reads_upside_down() -> void:
	assert_almost_eq(MapMath.flat_text_yaw(Vector2(1, 0)), 0.0, 1e-6, "east")
	assert_almost_eq(MapMath.flat_text_yaw(Vector2(-1, 0)), 0.0, 1e-6, "west reads the same way, not mirrored")
	for deg in [0, 30, 90, 150, 180, 250, 330]:
		var d := Vector2.from_angle(deg_to_rad(float(deg)))
		assert_lte(absf(MapMath.flat_text_yaw(d)), PI * 0.5 + 1e-6, "%d deg" % deg)


# --- structure fit -------------------------------------------------------------------------------------------

func _box_corners(centre: Vector2, w: float, d: float, heading_deg: float) -> PackedVector2Array:
	return Obb.make(centre, deg_to_rad(heading_deg), d, w).to_poly().points


func test_structure_fit_square_footprint_faces_the_target() -> void:
	var c := Vector2(-358, -16)
	var fit := MapMath.structure_fit(_box_corners(c, 6.0, 6.0, 0.0), Vector2(6.4, 6.8), Vector2.ZERO, 0.25)
	var f := SimMath.dir(float(fit["heading"]))
	assert_gt(f.dot((Vector2.ZERO - c).normalized()), 0.9, "a bunker on the west side turns east, toward the map centre")
	assert_almost_eq(float(fit["scale"]), sqrt(6.0 / 6.4 * 6.0 / 6.8), 1e-4)


func test_structure_fit_long_footprint_keeps_the_long_side_along() -> void:
	# a 6 x 1.2 wall (long side across the heading-0 box) for a model 4.24 wide and 0.84 deep
	for h in [0.0, 37.0, 90.0, 200.0]:
		var corners := _box_corners(Vector2(-200, 30), 6.0, 1.2, h)
		var fit := MapMath.structure_fit(corners, Vector2(4.24, 0.84), Vector2.ZERO, 0.25)
		var fwd := SimMath.dir(float(fit["heading"]))
		var model_x := SimMath.right(float(fit["heading"]))   # the model's width axis, in the plane
		var long_axis := (corners[1] - corners[0]) if (corners[1] - corners[0]).length() > (corners[2] - corners[1]).length() else (corners[2] - corners[1])
		assert_almost_eq(absf(model_x.dot(long_axis.normalized())), 1.0, 1e-4, "heading %d: the model's width runs along the long side" % int(h))
		assert_gt(fwd.dot((Vector2.ZERO - Vector2(-200, 30)).normalized()), 0.0, "and the front faces the centre side")
		assert_almost_eq(float(fit["scale"]), sqrt(6.0 / 4.24 * 1.2 / 0.84), 1e-4)


# --- camera and minimap --------------------------------------------------------------------------------------

func test_clamp_focus_limits_to_bounds_plus_margin() -> void:
	var lo := Vector2(-450, -300)
	var hi := Vector2(450, 300)
	assert_eq(MapMath.clamp_focus(Vector2(500, 0), lo, hi, 40.0), Vector2(490, 0))
	assert_eq(MapMath.clamp_focus(Vector2(-460, -400), lo, hi, 40.0), Vector2(-460, -340))
	assert_eq(MapMath.clamp_focus(Vector2(450, 300), lo, hi, 0.0), Vector2(450, 300), "exactly at the edge stays")
	assert_eq(MapMath.clamp_focus(Vector2(9999, -9999), lo, hi, -1.0), Vector2(9999, -9999), "a negative margin = no limit")


func test_camera_rig_follows_inside_the_map_bounds() -> void:
	var rig: CameraRig = autofree(CameraRig.new())
	add_child(rig)
	rig.setup(_db.view("camera"), _db.view("effects")["shake"])
	rig.set_bounds(Vector2(-450, -300), Vector2(450, 300), 10.0)
	var own := Vector2(-440, 0)
	for i in 120:
		rig.update(1.0 / 60.0, own, Vector2(-1.0, 0.0), true, 0.0, Vector2(1920, 1080))   # cursor at the west edge, RMB: far look-ahead
	assert_gte(rig.ground_under(Vector2(960, 540)).x, -450.0 - 10.0 - 0.5, "the focus never leaves bounds + margin")
	rig.set_bounds(Vector2.ZERO, Vector2.ZERO, -1.0)
	for i in 120:
		rig.update(1.0 / 60.0, own, Vector2(-1.0, 0.0), true, 0.0, Vector2(1920, 1080))
	assert_lt(rig.ground_under(Vector2(960, 540)).x, -450.0 - 10.0 - 1.0, "without bounds the look-ahead goes past the edge")


func test_minimap_transform_is_north_up_and_fits() -> void:
	var lo := Vector2(-450, -300)
	var hi := Vector2(450, 300)
	var size := MapMath.minimap_size(hi - lo, 300.0)
	assert_eq(size, Vector2(300, 200))
	assert_eq(MapMath.world_to_minimap(lo, lo, hi, size), Vector2.ZERO, "north-west is the top-left")
	assert_eq(MapMath.world_to_minimap(hi, lo, hi, size), size)
	assert_eq(MapMath.world_to_minimap(Vector2.ZERO, lo, hi, size), size * 0.5)
	assert_eq(MapMath.minimap_size(Vector2(100, 400), 200.0), Vector2(50, 200), "the longer side gets max_px")


func test_minimap_draws_the_match_and_hides_unseen_enemies() -> void:
	var s := MatchSetup.new()
	s.map_id = "front_01"
	s.start = "bridge_duel"
	s.add_seat(0, "pz4h")
	s.add_seat(1, "m4_75")
	var m := Match.new(_db, s, 1)
	var mm: Minimap = autofree(Minimap.new())
	add_child(mm)
	mm.setup(_db.view("minimap"), m.state.map)
	var sight := SightView.new(0, 0)
	sight.refresh(m.state)
	mm.bind(m, 0, sight)
	assert_eq(mm.custom_minimum_size, (MapMath.minimap_size(Vector2(900, 600), float(_db.view("minimap")["max_px"])) + Vector2(1, 1) * maxf(float(_db.view("minimap")["pad_px"]), HudSkin.shared().panel("map_frame").content_margin_left) * 2.0).ceil(), "a whole number of pixels each way")
	var own_px := mm.to_px(m.state.tanks[0].pos)
	assert_gt(own_px.x, 0.0)
	assert_lt(own_px.x, mm.size.x)
	await get_tree().process_frame   # the static and dynamic layers draw without errors
	mm.toggle()
	assert_false(mm.visible)
	mm.toggle()
	assert_true(mm.visible)


# --- map choices ---------------------------------------------------------------------------------------------

func test_map_choices_parse_defaults_and_margin() -> void:
	var cfg := {"maps": [{"id": "a", "label": "A", "default_start": "x", "camera_margin_m": 40}, {"id": "b"}, {"label": "no id"}]}
	var c := MapMath.map_choices(cfg, "dflt", "s")
	assert_eq(c.size(), 2, "an entry without an id is dropped")
	assert_eq(c[0]["camera_margin_m"], 40.0)
	assert_eq(c[1]["label"], "b", "label defaults to the id")
	assert_eq(c[1]["default_start"], "s")
	assert_eq(c[1]["camera_margin_m"], -1.0, "no margin key = no camera limit")
	var fallback := MapMath.map_choices({}, "duel_arena", "headon")
	assert_eq(fallback.size(), 1)
	assert_eq(fallback[0]["id"], "duel_arena")
	assert_eq(MapMath.choice_of(c, "b")["id"], "b")
	assert_true(MapMath.choice_of(c, "zzz").is_empty())


func test_real_map_choices_are_known_maps_with_their_default_start() -> void:
	var choices := MapMath.map_choices(_db.view("duel"), "duel_arena", "headon")
	assert_gte(choices.size(), 3)
	for c in choices:
		assert_true(_db.has_map(c["id"]), c["id"])
		assert_true((_db.map(c["id"])["starts"] as Dictionary).has(c["default_start"]), "%s start %s" % [c["id"], c["default_start"]])
	assert_eq(MapMath.choice_of(choices, "duel_arena")["camera_margin_m"], -1.0, "the duel arena keeps its old camera")


# --- mesh batch ----------------------------------------------------------------------------------------------

func test_mesh_batch_prism_ring_and_flat_orientation() -> void:
	var b := MeshBatch.new()
	b.add_prism(Obb.make(Vector2.ZERO, 0.0, 4.0, 2.0).to_poly(), 0.0, 3.0, Color.RED, Color.BLUE)
	assert_eq(b.triangle_count(), 2 + 4 * 2, "a box: roof 2 + four walls of 2")
	var mesh := b.build()
	assert_almost_eq(mesh.get_aabb().size.y, 3.0, 1e-5)
	var flat := MeshBatch.new()
	flat.add_flat_triangle(Vector2(0, 0), Vector2(0, 1), Vector2(1, 0), 0.5, Color.WHITE)   # given counter-clockwise from above
	flat.add_flat_triangle(Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), 0.5, Color.WHITE)   # clockwise
	var arrays := flat.build().surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for t in 2:
		var a := v[t * 3]
		var bb := v[t * 3 + 1]
		var c := v[t * 3 + 2]
		var n := (c - a).cross(bb - a)   # Godot front faces are clockwise: this cross product points up for them
		assert_gt(n.y, 0.0, "triangle %d faces up" % t)
	var ring := MeshBatch.new()
	ring.add_flat_ring(Vector2(5, 5), 8.0, 10.0, 0.1, Color.WHITE, 16)
	assert_eq(ring.triangle_count(), 32)
	assert_almost_eq(ring.build().get_aabb().size.x, 20.0, 0.2)
	assert_null(MeshBatch.new().build(), "empty batch: no mesh")


# --- the maps drawn ------------------------------------------------------------------------------------------

func _count_meshes(n: Node) -> int:
	var k := 1 if n is MeshInstance3D else 0
	for ch in n.get_children():
		k += _count_meshes(ch)
	return k


func test_map_view_draws_front_01_in_few_meshes() -> void:
	var map := _map("front_01")
	var wv: WorldView = autofree(WorldView.new())
	add_child(wv)
	wv.build(map, _db.view("world"))
	var mv := wv.get_node("MapView")
	var trees := 0
	var plain := 0
	for ob in map.obstacles:
		if ob.look == "tree":
			trees += 1
		elif not MapView.handles(ob.look, _db.view("world")["map"]):
			plain += 1
	assert_gt(trees, 40, "front_01 has woods")
	var kit_trees := 0
	for it in mv.kit.items:
		if it.prop.begins_with("tree_"):
			kit_trees += 1
	assert_eq(kit_trees, trees, "every tree obstacle is a kit tree")
	assert_null(mv.get_node_or_null("Ground"), "the splat of the terrain replaces the flat decals, strips and water")
	assert_not_null(wv.get_node("TerrainView/Terrain"))
	assert_not_null(mv.get_node("Cliffs"))
	assert_not_null(mv.get_node("Kit"))
	assert_null(mv.get_node_or_null("Solid"), "no prisms left: the world kit draws every house, wall and hedge")
	assert_eq(plain, 0, "every obstacle of front_01 has a drawn look")
	assert_not_null(mv.get_node("Objectives/Rings"))
	for o in map.objectives:
		assert_not_null(mv.get_node("Objectives/Label_" + o.id), o.id)
	var labels := 0
	for ch in mv.get_children():
		if ch is Label3D:
			labels += 1
	assert_eq(labels, map.lanes.size() * 2, "each lane's name twice, lying on the road")
	for o in map.objectives:   # labels sit on the north edge of the ring, clear of a tank standing in it
		var lab := mv.get_node("Objectives/Label_" + o.id) as Label3D
		assert_almost_eq(lab.position.z, o.pos.y - o.radius_m * float(_db.view("world")["map"]["objective"]["label_north_frac"]), 1e-4, o.id)
		assert_almost_eq(lab.position.x, o.pos.x, 1e-4)
	var structures := 0
	for ob in map.obstacles:
		if (_db.view("world")["map"]["structures"] as Dictionary).has(ob.look):
			structures += 1
			assert_not_null(mv.get_node_or_null(NodePath(ob.id)), "structure %s placed" % ob.id)
	assert_gt(structures, 0)
	var own_meshes := 0   # match structures (the HQ prism) and depot rings are their own meshes, so a match can change them
	for o in map.objectives:
		if o.kind == &"hq" or o.kind == &"depot" or o.kind == &"bunker":
			own_meshes += 1
	assert_lt(_count_meshes(wv), 12 + structures * 3 + 8 + own_meshes + 400, "instanced: a few hundred multimeshes at most, not one per obstacle (%d)" % _count_meshes(wv))
	assert_lt(mv.kit.multimesh_count, 300, "the kit's instanced groups")
	assert_gt(mv.kit.instance_count, 300)


func test_map_view_draws_every_shipped_map_and_leaves_the_arena_alone() -> void:
	for id in ["duel_arena", "lanes_01", "front_01"]:
		var wv: WorldView = autofree(WorldView.new())
		add_child(wv)
		wv.build(_map(id), _db.view("world"))
		assert_not_null(wv.get_node("MapView"), id)
	var arena := _map("duel_arena")
	var wv2: WorldView = autofree(WorldView.new())
	add_child(wv2)
	wv2.build(arena, _db.view("world"))
	for ob in arena.obstacles:
		assert_not_null(wv2.get_node_or_null(NodePath(ob.id)), "%s keeps its own prism" % ob.id)
	assert_null(wv2.get_node("MapView").get_node_or_null("Ground"), "no ground decals on the arena")
	assert_not_null(wv2.get_node("TerrainView/Terrain"), "the arena gets the terrain too (grass and some dirt)")
	assert_null(wv2.get_node("MapView").get_node_or_null("Cliffs"), "no cliffs on the arena")


# --- the none opponent ---------------------------------------------------------------------------------------

func test_opponent_none_is_listed_and_means_no_seat() -> void:
	assert_eq(Opponent.IDS.size(), Opponent.LABELS.size())
	assert_true(Opponent.IDS.has("none"))
	assert_true(Opponent.is_none("none"))
	assert_false(Opponent.is_none("still"))
	assert_eq(Opponent.index_of("none"), 0)


func test_duel_map_choice_and_one_seat_match() -> void:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	await get_tree().process_frame
	var panel: StartPanel = duel._start_panel
	assert_eq(panel.selected_map(), "duel_arena", "the default map")
	panel._map.select(1)
	panel._map.item_selected.emit(1)
	assert_eq(panel.selected_map(), "front_01")
	assert_eq(panel._start.get_item_text(panel._start.selected), "hq", "choosing a map pre-selects its default start")
	var starts: Array[String] = []
	for i in panel._start.item_count:
		starts.append(panel._start.get_item_text(i))
	assert_eq(starts, ["bridge_duel", "free_roam", "hq"], "the Start list is the new map's scenarios")
	duel._on_start_requested("pz4h", "m4_75", "hq", "none")
	assert_true(duel._match.errors.is_empty(), str(duel._match.errors))
	assert_eq(duel._match.state.map.id, "front_01")
	assert_eq(duel._match.state.tanks.size(), 1, "opponent none: a one-seat match")
	assert_eq(duel.controllers.size(), 1)
	for i in 90:
		duel._process(1.0 / 30.0)
	assert_eq(duel._match.state.tick, 90, "the one-seat match runs")
	assert_eq(duel._cam.bounds_margin_m, 40.0, "the camera is limited on a big map")
	duel._on_start_requested("pz4h", "m4_75", "hq", "still")
	assert_eq(duel._match.state.tanks.size(), 2)
	duel._back_to_start()


func test_start_panel_greys_out_the_opponent_column_for_none() -> void:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	await get_tree().process_frame
	var panel: StartPanel = duel._start_panel
	var bot: LoadoutPanel = panel._sandbox._bot
	assert_eq(bot.process_mode, Node.PROCESS_MODE_INHERIT, "a bot opponent: the column is live")
	panel._opponent.select(Opponent.index_of("none"))
	panel._opponent.item_selected.emit(Opponent.index_of("none"))
	assert_eq(bot.process_mode, Node.PROCESS_MODE_DISABLED)
	assert_lt(bot.modulate.a, 1.0)
	assert_true(panel._sandbox._bot_abilities.disabled)
	panel._opponent.select(Opponent.index_of("easy"))
	panel._opponent.item_selected.emit(Opponent.index_of("easy"))
	assert_eq(bot.process_mode, Node.PROCESS_MODE_INHERIT)
	assert_eq(bot.modulate.a, 1.0)
	assert_false(panel._sandbox._bot_abilities.disabled)


func test_minimap_is_below_the_pause_menu() -> void:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	await get_tree().process_frame
	assert_lt(duel._minimap.get_index(), duel._pause_menu.get_index(), "the pause menu draws over the minimap")
	assert_lt(duel._minimap.get_index(), duel._start_panel.get_index())

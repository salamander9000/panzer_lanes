extends GutTest
## The red contour of the aimed target ([AimOutline]), the own tank's missing ground marker, and the "you got hit" cue choice
## ([HitKick] camera kick, [method AudioMath.own_hit_cue] sound). View only.

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())


func _match(match_mode: bool = false) -> Match:
	var s := MatchSetup.new()
	s.map_id = "lanes_01" if match_mode else "duel_arena"
	s.start = "hq" if match_mode else "headon"
	s.match_rules = match_mode
	s.add_seat(0, "pz4g", (_db.view("duel")["default_loadouts"] as Dictionary).get("pz4g", {}))
	s.add_seat(1, "pz4h")   # no model: the greybox
	var m := Match.new(_db, s, 1)
	assert_eq(m.errors, PackedStringArray())
	return m


## Tank views of [param m]: tank 0 (the player, pz4g with a model) and tank 1 (pz4h, the greybox).
func _views(m: Match) -> Array[TankView]:
	var out: Array[TankView] = []
	for t in m.state.tanks:
		var v: TankView = autofree(TankView.new())
		add_child(v)
		v.setup(t.def, _db.view("world")["tank"], t.def.side, t.id == 0, 75.0, _db.view("models"), {}, false)
		out.append(v)
	return out


func _outline(m: Match, views: Array[TankView], units: UnitViews = null, map_view: MapView = null) -> AimOutline:
	var o := AimOutline.new()
	o.setup(_db.view("models")["aim_outline"], m, views, units, map_view)
	return o


func _shell_count(root: Node) -> int:
	var n := 0
	for c in root.find_children(AimOutline.SHELL_NAME, "MeshInstance3D", true, false):
		n += 1
	return n


# --- smoothed normals ------------------------------------------------------------------------------------------------

## A unit cube as 24 vertices (4 per face, the face normal each): the hard-edged mesh whose grown copy would crack.
func _split_cube() -> ArrayMesh:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var arrays := box.surface_get_arrays(0)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func test_smoothed_normals_share_one_direction_per_position() -> void:
	var arrays := _split_cube().surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var own: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var sm := AimOutline.smoothed_normals(verts, arrays[Mesh.ARRAY_INDEX], own)
	assert_eq(sm.size(), verts.size())
	var seen: Dictionary = {}
	for i in verts.size():
		assert_almost_eq(sm[i].length(), 1.0, 1e-5, "unit length")
		assert_gt(sm[i].dot(own[i]), 0.5, "still points out of the face it is on")
		var corner := Vector3(signf(verts[i].x), signf(verts[i].y), signf(verts[i].z)) / sqrt(3.0)
		assert_almost_eq(sm[i].dot(corner), 1.0, 1e-4, "a cube corner: the diagonal")
		var k := str(verts[i])
		if seen.has(k):
			assert_eq(sm[i], seen[k], "the three split vertices of a corner agree")
		seen[k] = sm[i]
	assert_eq(seen.size(), 8, "8 corners")


func test_smoothed_normals_flat_quad_and_degenerate_cases() -> void:
	var quad := PackedVector3Array([Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 1), Vector3(0, 0, 1)])
	var idx := PackedInt32Array([0, 2, 1, 0, 3, 2])   # clockwise seen from above (+y)
	for n: Vector3 in AimOutline.smoothed_normals(quad, idx):
		assert_almost_eq(absf(n.y), 1.0, 1e-5, "flat: its own normal")
	# two opposite faces on the same positions (a double-sided sheet) cancel: the model's normal is the fallback
	var sheet := PackedVector3Array([Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)])
	var own := PackedVector3Array()
	own.resize(6)
	own.fill(Vector3(1, 0, 0))
	assert_eq(AimOutline.smoothed_normals(sheet, PackedInt32Array(), own)[0], Vector3(1, 0, 0), "cancelled: the fallback")
	assert_eq(AimOutline.smoothed_normals(sheet)[0], Vector3.UP, "no fallback: up")
	assert_eq(AimOutline.smoothed_normals(PackedVector3Array()).size(), 0, "empty")


func test_shell_mesh_is_cached_and_keeps_the_geometry() -> void:
	var src := _split_cube()
	var shell := AimOutline.shell_mesh(src)
	assert_eq(shell.get_surface_count(), 1)
	assert_eq(AimOutline.shell_mesh(src), shell, "one shell per source mesh")
	var a := src.surface_get_arrays(0)
	var b := shell.surface_get_arrays(0)
	assert_eq((b[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	assert_eq((b[Mesh.ARRAY_INDEX] as PackedInt32Array).size(), (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size())


# --- switching --------------------------------------------------------------------------------------------------------

func test_one_target_at_a_time_the_old_one_cleared() -> void:
	var m := _match()
	var views := _views(m)
	var o := _outline(m, views)
	assert_eq(o.shells().size(), 0, "nothing aimed at")
	o.set_target("tank", 1)   # the greybox
	assert_eq(o.target_kind(), "tank")
	assert_eq(o.target_id(), 1)
	assert_gt(_shell_count(views[1]), 0, "the aimed tank has its contour")
	assert_eq(_shell_count(views[0]), 0, "the other one has none")
	var greybox_shells := o.shells().size()
	assert_eq(greybox_shells, views[1].outline_meshes().size(), "one shell per mesh of the tank (no ground plate)")
	o.set_target("tank", 0)   # the model
	assert_eq(_shell_count(views[1]), 0, "the old target is cleared")
	assert_gt(_shell_count(views[0]), 0)
	assert_eq(o.shells().size(), views[0].outline_meshes().size())
	var first := o.shells()
	o.set_target("tank", 0)
	assert_eq(o.shells(), first, "the same target again changes nothing")
	o.set_target("", -1)
	assert_eq(_shell_count(views[0]), 0, "kind '' = none")
	assert_eq(_shell_count(views[1]), 0)
	assert_eq(o.target_kind(), "")
	o.set_target("tank", 99)   # an id without a view: nothing, no error
	assert_eq(o.shells().size(), 0)
	o.set_target("unit", 3)   # no unit views outside a match
	assert_eq(o.shells().size(), 0)


func test_the_shell_uses_the_data_and_does_not_touch_the_model() -> void:
	var m := _match()
	var views := _views(m)
	var o := _outline(m, views)
	var before: Array = []
	for mi in views[0].outline_meshes():
		before.append(mi.get_surface_override_material(0))
	o.set_target("tank", 0)
	var cfg: Dictionary = _db.view("models")["aim_outline"]
	for s in o.shells():
		var mask := s.material_override as ShaderMaterial   # pass 1: the stencil mask, the ring is its next pass
		assert_not_null(mask)
		var mat := mask.next_pass as ShaderMaterial
		assert_not_null(mat)
		assert_lt(mask.render_priority, mat.render_priority, "every mask is down before any ring is drawn")
		assert_eq(mat.get_shader_parameter("outline_color"), ViewUtil.color(cfg["color"]))
		assert_eq(float(mat.get_shader_parameter("width_px")), float(cfg["width_px"]))
		assert_eq(float(mat.get_shader_parameter("ref_height_px")), float(cfg["ref_height_px"]))
		assert_eq(s.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var i := 0
	for mi in views[0].outline_meshes():
		assert_eq(mi.get_surface_override_material(0), before[i], "the model's own materials are untouched")
		i += 1
	assert_gt(float(cfg["color"][0]), float(cfg["color"][1]) * 3.0, "it is red")
	assert_gt(float(cfg["color"][0]), float(_db.view("world")["tank"]["enemy_marker_color"][0]), "redder than the enemy's ground plate")
	assert_lt(float(cfg["color"][1]), float(_db.view("world")["tank"]["enemy_marker_color"][1]), "...and less orange")
	assert_eq(float(cfg["color"][3]), 1.0, "full opacity")


func test_refresh_after_the_tank_view_was_built_again() -> void:
	var m := _match()
	var views := _views(m)
	var o := _outline(m, views)
	o.set_target("tank", 1)
	var t := m.state.tanks[1]
	var old_root := views[1].hull_root
	views[1].setup(t.def, _db.view("world")["tank"], t.def.side, false, 75.0, _db.view("models"), {}, false)   # a respawn / shop
	assert_ne(views[1].hull_root, old_root)
	o.set_target("tank", 1)   # the same target: the stale shells are noticed and rebuilt
	assert_eq(_shell_count(views[1]), views[1].outline_meshes().size(), "shells on the new hull frame")
	o.refresh()
	assert_eq(o.shells().size(), views[1].outline_meshes().size())
	assert_eq(_shell_count(views[1]), views[1].outline_meshes().size(), "no doubled shells")


func test_a_greybox_tanks_shimmer_does_not_catch_the_shells() -> void:
	var m := _match()
	var views := _views(m)
	var o := _outline(m, views)
	o.set_target("tank", 1)
	var n := views[1].outline_meshes().size()
	o.set_target("tank", 1)
	assert_eq(views[1].outline_meshes().size(), n, "the shells are not part of the tank's own mesh list")


func test_units_and_structures_in_a_match() -> void:
	var m := _match(true)
	var views := _views(m)
	var sight := SightView.new(0, 0)
	var units: UnitViews = autofree(UnitViews.new())
	add_child(units)
	units.setup(m, _db.view("models"), _db.view("world")["tank"], 0, sight)
	for i in m.state.match_rules.first_wave_ticks + 5 * 30:
		m.step({})
	sight.refresh(m.state)
	units.update(0.5, 0.0)
	var wv: WorldView = autofree(WorldView.new())
	add_child(wv)
	wv.build(m.state.map, _db.view("world"))
	var o := _outline(m, views, units, wv.map_view)
	var vehicle: UnitState = null
	var structure: UnitState = null
	for u in m.state.units:
		if u.is_structure() and structure == null and wv.map_view.structure_node(u.objective_id) != null:
			structure = u
		elif not u.is_structure() and u.released and vehicle == null:
			vehicle = u
	assert_not_null(vehicle)
	assert_not_null(structure)
	o.set_target("unit", vehicle.id)
	var uv := units.view_of(vehicle.id)
	assert_gt(_shell_count(uv), 0, "a wave vehicle gets its contour")
	assert_eq(o.shells().size(), uv.outline_meshes().size())
	o.set_target("structure", structure.id)
	assert_eq(_shell_count(uv), 0, "the vehicle's contour is gone")
	var node := wv.map_view.structure_node(structure.objective_id)
	assert_gt(_shell_count(node), 0, "a structure gets its contour (%s)" % structure.objective_id)
	o.set_target("tank", 0)
	assert_eq(_shell_count(node), 0)
	assert_gt(_shell_count(views[0]), 0)
	o.set_target("", -1)
	assert_eq(_shell_count(views[0]), 0)


# --- the own tank has no ground marker -------------------------------------------------------------------------------

func test_the_own_tank_has_no_ground_marker_the_others_keep_theirs() -> void:
	var m := _match()
	var views := _views(m)
	assert_false(views[0].has_ground_marker(), "the player's own tank: no plate under it")
	assert_true(views[1].has_ground_marker(), "another tank keeps its team plate")
	var ally: TankView = autofree(TankView.new())
	add_child(ally)
	var t := m.state.tanks[1]
	ally.setup(t.def, _db.view("world")["tank"], t.def.side, false, 75.0, _db.view("models"), {}, true)
	assert_true(ally.has_ground_marker(), "an ally keeps it")
	assert_false(views[0].outline_meshes().is_empty(), "the model itself is still there")


# --- the hit cue -----------------------------------------------------------------------------------------------------------

func test_hit_kick_pen_over_partial_over_bounce_and_floors_a_small_gun() -> void:
	var shake: Dictionary = _db.view("effects")["shake"]
	for cal: float in [37.0, 75.0, 88.0, 122.0]:
		var pen := HitKick.trauma(shake, cal, "pen")
		var partial := HitKick.trauma(shake, cal, "partial")
		var ricochet := HitKick.trauma(shake, cal, "ricochet")
		var chip := HitKick.trauma(shake, cal, "chip")
		assert_gt(pen, partial, "pen > partial at %d mm" % int(cal))
		assert_gt(partial, ricochet, "partial > bounce at %d mm" % int(cal))
		assert_gt(partial, chip)
		assert_gt(chip, 0.0, "every hit is felt")
		assert_lte(pen, 1.0)
	assert_eq(HitKick.trauma(shake, 0.0, "pen"), float(shake["own_hit_min"]["pen"]), "a tiny gun: the floor")
	assert_eq(HitKick.trauma(shake, 100000.0, "pen"), 1.0, "capped at full trauma")
	var plain := float(shake["hit_taken_per_100mm"]) * 1.22 * float(shake["result_mult"]["pen"])
	assert_almost_eq(HitKick.trauma(shake, 122.0, "pen"), minf(plain, 1.0), 1e-6, "a big gun: the caliber scaled shake wins")


func test_own_hit_cue_choice() -> void:
	var oh: Dictionary = _db.view("audio")["own_hit"]
	var cues: Dictionary = _db.view("audio")["cues"]
	# own tank = 0 (team 0); a shell of tank 1 (team 1) hits it
	assert_eq(AudioMath.own_hit_cue(oh, 0, 0, 1, 0, 0, "pen"), "hit_taken_pen")
	assert_eq(AudioMath.own_hit_cue(oh, 0, 0, 1, 0, 0, "partial"), "hit_taken_pen")
	assert_eq(AudioMath.own_hit_cue(oh, 0, 0, 1, 0, 0, "ricochet"), "hit_taken_bounce")
	assert_eq(AudioMath.own_hit_cue(oh, 0, 0, 1, 0, 0, "chip"), "hit_taken_bounce")
	assert_ne(AudioMath.own_hit_cue(oh, 0, 0, 1, 0, 0, "pen"), AudioMath.own_hit_cue(oh, 0, 0, 1, 0, 0, "ricochet"), "pen and bounce sound different")
	assert_eq(AudioMath.own_hit_cue(oh, 0, 0, -1, 0, 0, "pen"), "hit_taken_pen", "a wave unit's shell (owner -1) too")
	# the own shell hits an enemy tank, a wave unit (target -1)
	assert_eq(AudioMath.own_hit_cue(oh, 0, 0, 0, 1, 1, "pen"), "hit_confirm_pen")
	assert_eq(AudioMath.own_hit_cue(oh, 0, 0, 0, -1, 1, "ricochet"), "hit_confirm")
	assert_ne(AudioMath.own_hit_cue(oh, 0, 0, 0, 1, 1, "pen"), AudioMath.own_hit_cue(oh, 0, 0, 0, 1, 1, "chip"), "pen confirm differs from non-pen")
	# nothing for hits that do not concern the own tank, or on the own team
	assert_eq(AudioMath.own_hit_cue(oh, 0, 0, 1, 2, 0, "pen"), "", "somebody else's hit")
	assert_eq(AudioMath.own_hit_cue(oh, 0, 0, 0, 2, 0, "pen"), "", "no confirm on a friend")
	assert_eq(AudioMath.own_hit_cue(oh, 0, 0, 1, 0, 0, "unknown"), "", "an unknown result: no cue")
	# every named cue exists in the cue list with files that exist
	for group: String in ["taken", "confirm"]:
		for result: String in oh[group]:
			var cue: String = oh[group][result]
			assert_true(cues.has(cue), cue)
			for f: String in cues[cue]["files"]:
				assert_true(ResourceLoader.exists(f), f)


# --- wired into the duel ------------------------------------------------------------------------------------------------

func test_the_duel_drives_the_contour_from_the_hud_and_clears_it_when_the_target_dies() -> void:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	await get_tree().process_frame
	var panel: StartPanel = duel._start_panel
	var maps: Array[Dictionary] = duel._maps
	for i in maps.size():
		if maps[i]["id"] == "lanes_01":
			panel._map.select(i)
			panel._map.item_selected.emit(i)
	panel._mode.select(1)
	panel._mode.item_selected.emit(panel._mode.selected)
	duel._on_start_requested("pz4g", "m4_75", "hq", "still")
	var o: AimOutline = duel._aim_outline
	assert_not_null(o, "made with the world")
	var enemy_id := -1
	for t in duel._match.state.tanks:
		if t.team != duel._match.state.tanks[0].team:
			enemy_id = t.id
			break
	assert_gt(enemy_id, -1)
	duel._hud.aimed_target_changed.emit("tank", enemy_id)
	assert_eq(o.target_kind(), "tank")
	assert_eq(o.target_id(), enemy_id)
	assert_gt(_shell_count(duel._views[enemy_id]), 0, "the enemy the HUD aims at has its contour")
	var ev := SimEvent.new(0, &"tank_destroyed", {"tank": enemy_id})
	duel._aim_target_died(ev)
	assert_eq(_shell_count(duel._views[enemy_id]), 0, "a destroyed target loses it")
	duel._hud.aimed_target_changed.emit("tank", enemy_id)
	duel._rebuild_tank_view(enemy_id)   # a respawn rebuilds the view: the contour is rebuilt on the new frame
	o.refresh()
	assert_eq(_shell_count(duel._views[enemy_id]), duel._views[enemy_id].outline_meshes().size())
	duel._hud.aimed_target_changed.emit("", -1)
	assert_eq(_shell_count(duel._views[enemy_id]), 0)
	var old_outline := o
	duel._on_start_requested("pz4g", "m4_75", "hq", "still")   # a new match: a new world and a new outline object
	assert_not_same(duel._aim_outline, old_outline)


func test_the_aimed_tanks_ground_plate_is_hidden_and_comes_back() -> void:
	var m := _match()
	var views := _views(m)   # tank 1 (pz4h) has its ground plate, tank 0 (own) none
	var o := _outline(m, views)
	assert_true(views[1].marker_shown())
	o.set_target("tank", 1)
	assert_false(views[1].marker_shown(), "no red plate under the aimed enemy: the contour stands alone")
	assert_true(views[1].has_ground_marker(), "hidden, not removed")
	o.set_target("tank", 0)   # the aim moved to another tank (the own has no plate: nothing to hide)
	assert_true(views[1].marker_shown(), "the old target's plate is back")
	assert_eq(_shell_count(views[1]), 0, "...and no shell is left on it")
	o.set_target("tank", 1)
	o.set_target("", -1)
	assert_true(views[1].marker_shown(), "none aimed: every plate shown")
	o.set_target("tank", 1)
	var t := m.state.tanks[1]
	views[1].setup(t.def, _db.view("world")["tank"], t.def.side, false, 75.0, _db.view("models"), {}, false)   # respawn: a fresh view
	assert_true(views[1].marker_shown())
	o.refresh()
	assert_false(views[1].marker_shown(), "the rebuilt view's plate is hidden again while still aimed")
	o.clear()
	assert_true(views[1].marker_shown())


func test_a_wave_units_plate_is_hidden_while_aimed() -> void:
	var m := _match(true)
	var views := _views(m)
	var sight := SightView.new(0, 0)
	var units: UnitViews = autofree(UnitViews.new())
	add_child(units)
	units.setup(m, _db.view("models"), _db.view("world")["tank"], 0, sight)
	for i in m.state.match_rules.first_wave_ticks + 5 * 30:
		m.step({})
	sight.refresh(m.state)
	units.update(0.5, 0.0)
	var o := _outline(m, views, units, null)
	for u in m.state.units:
		if not u.is_structure() and u.released:
			var uv := units.view_of(u.id)
			assert_true(uv.marker_shown(), "plate shown")
			o.set_target("unit", u.id)
			assert_false(uv.marker_shown(), "hidden while aimed")
			o.set_target("", -1)
			assert_true(uv.marker_shown(), "and back")
			return
	fail_test("no wave vehicle")

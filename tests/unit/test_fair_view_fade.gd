extends GutTest
## The fair-view occlusion fade of tall props ([FairView], `world.json` `map.fair_view`): the list of visible units the shaders read, and
## which props use the fade material. (The sight rule itself is the sim's; see test_fair_view.gd for what is drawn per sight.)

var _db: DataDB
var _cfg: Dictionary


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	_cfg = _db.view("world")


func before_each() -> void:
	FairView.setup(_cfg["map"]["fair_view"])


func after_all() -> void:
	FairView.set_units(PackedVector3Array())


func test_units_are_published_in_order() -> void:
	var pts := PackedVector3Array([Vector3(1, 0, 2), Vector3(-30.5, 0.25, 44)])
	FairView.set_units(pts)
	assert_eq(FairView.count(), 2)
	assert_eq(FairView.units(), pts, "the shader's texture holds exactly these positions")
	FairView.set_units(PackedVector3Array())
	assert_eq(FairView.count(), 0, "nobody visible: the fade is a no-op")


func test_more_units_than_the_list_holds_keeps_the_nearest() -> void:
	var cap: int = _cfg["map"]["fair_view"]["max_units"]
	var pts := PackedVector3Array()
	for i in cap + 5:
		pts.append(Vector3(float(i) * 10.0, 0.0, 0.0))
	FairView.set_units(pts, Vector3.ZERO)
	assert_eq(FairView.count(), cap, "at most max_units")
	var kept := FairView.units()
	var far := 0.0
	for p in kept:
		far = maxf(far, p.x)
	assert_almost_eq(far, float(cap - 1) * 10.0, 0.001, "the farthest units were dropped, the nearest to the player stay")


func test_disabled_fade_publishes_nothing() -> void:
	var off: Dictionary = (_cfg["map"]["fair_view"] as Dictionary).duplicate()
	off["enabled"] = false
	FairView.setup(off)
	FairView.set_units(PackedVector3Array([Vector3(1, 0, 1)]))
	assert_eq(FairView.count(), 0)
	assert_false(FairView.is_enabled())


func test_props_use_the_fade_material() -> void:
	var map := MapDef.from_dict("lanes_02", _db.map("lanes_02"), SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	var wv: WorldView = autofree(WorldView.new())
	add_child(wv)
	wv.build(map, _cfg)
	var mv := wv.map_view
	var fair_cfg: Dictionary = _cfg["map"]["kit"]["props"]
	var checked := 0
	for mmi in mv.get_node("Kit").get_children():
		var m := mmi as MultiMeshInstance3D
		if m == null:
			continue   # a structure node
		# the prop id is everything before the part name; find it by matching the table
		var prop := ""
		for pid: String in fair_cfg:
			if m.name.begins_with("Kit_" + pid + "_") and pid.length() > prop.length():
				prop = pid
		assert_ne(prop, "", m.name)
		var fair: bool = fair_cfg[prop]["fair"]
		assert_eq(m.material_override is ShaderMaterial, fair, "%s: the fade material exactly for tall props" % m.name)
		if fair:
			assert_true((m.material_override as ShaderMaterial).shader.code.contains("fair_view.gdshaderinc"), m.name)
			checked += 1
	assert_gt(checked, 3, "trees, buildings and rocks use the fade")
	assert_true((mv.get_node("Cliffs") as MeshInstance3D).material_override is ShaderMaterial)
	assert_true(FileAccess.get_file_as_string("res://game/view/shaders/cliff.gdshader").contains("fair_view_hidden"))
	assert_true(FileAccess.get_file_as_string("res://game/view/shaders/prop_vertex.gdshader").contains("fair_view_hidden"))
	assert_true(FileAccess.get_file_as_string("res://game/view/shaders/prop_textured.gdshader").contains("fair_view_hidden"))
	var terrain_src := FileAccess.get_file_as_string("res://game/view/shaders/terrain.gdshader")
	assert_false(terrain_src.contains("fair_view"), "the ground never fades")
	var hq := mv.structure_node("hq_w")
	assert_true(((hq.find_child("Body", true, false) as MeshInstance3D).get_surface_override_material(0)) is ShaderMaterial, "the HQ fades too")


func test_team_marker_tints_its_own_material_only() -> void:
	var map := MapDef.from_dict("lanes_01", _db.map("lanes_01"), SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	var wv: WorldView = autofree(WorldView.new())
	add_child(wv)
	wv.build(map, _cfg)
	var mv := wv.map_view
	assert_true(mv.set_structure_team("hq_w", Color(1, 0, 0)))
	var m_w := (mv.structure_node("hq_w").find_child("TeamMarker", true, false) as MeshInstance3D).get_surface_override_material(0) as ShaderMaterial
	var m_e := (mv.structure_node("hq_e").find_child("TeamMarker", true, false) as MeshInstance3D).get_active_material(0)
	assert_eq(m_w.get_shader_parameter("albedo_tint"), Color(1, 0, 0))
	assert_ne(m_w, m_e, "each structure tints its own copy of the marker material")
	if m_e is ShaderMaterial:
		var other: Variant = (m_e as ShaderMaterial).get_shader_parameter("albedo_tint")
		assert_true(other == null or (other as Color).g > 0.9, "the other HQ is untouched")

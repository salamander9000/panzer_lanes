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
	for node_name in ["Solid", "Cliffs", "Canopies", "Trunks"]:
		var n := mv.get_node(node_name) as GeometryInstance3D
		assert_true(n.material_override is ShaderMaterial, "%s is a ShaderMaterial" % node_name)
		var src := (n.material_override as ShaderMaterial).shader.code
		assert_true(src.contains("fair_view.gdshaderinc") or n.material_override.shader.resource_path.ends_with("prop_vertex.gdshader"),
				"%s includes the fair-view fade" % node_name)
	assert_true(FileAccess.get_file_as_string("res://game/view/shaders/cliff.gdshader").contains("fair_view_hidden"))
	assert_true(FileAccess.get_file_as_string("res://game/view/shaders/prop_vertex.gdshader").contains("fair_view_hidden"))
	var terrain_src := FileAccess.get_file_as_string("res://game/view/shaders/terrain.gdshader")
	assert_false(terrain_src.contains("fair_view"), "the ground never fades")
	var hq := mv.structure_node("hq_w") as MeshInstance3D
	assert_true(hq.material_override is ShaderMaterial)
	assert_ne(hq.material_override, mv.get_node("Solid").material_override, "the HQ has its own copy (its destroyed tint is its own)")


func test_destroyed_hq_tints_its_own_material_only() -> void:
	var map := MapDef.from_dict("lanes_01", _db.map("lanes_01"), SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	var wv: WorldView = autofree(WorldView.new())
	add_child(wv)
	wv.build(map, _cfg)
	var hq_w := wv.map_view.structure_node("hq_w") as MeshInstance3D
	var hq_e := wv.map_view.structure_node("hq_e") as MeshInstance3D
	assert_true(wv.map_view.mark_destroyed("hq_w"))
	var tint: Color = (hq_w.material_override as ShaderMaterial).get_shader_parameter("albedo_tint")
	assert_lt(tint.r, 0.5, "darkened")
	var other: Variant = (hq_e.material_override as ShaderMaterial).get_shader_parameter("albedo_tint")
	assert_true(other == null or (other as Color).r > 0.9, "the other HQ is untouched")

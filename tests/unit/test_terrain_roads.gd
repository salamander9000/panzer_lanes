extends GutTest
## The road hierarchy of the splat (island-villages round 2): the ground looks `road_main`, `road`, `street`, `path`, `yard`, `garden` and the decal options
## `merge` (one coverage for a group: no blob where the boxes of a road overlap), `verge` (a shoulder of another layer), `layer2` and `track.kinds`.

var _db: DataDB
var _terrain: Dictionary


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	_terrain = _db.view("world")["map"]["terrain"]


func _map(ground: Array) -> MapDef:
	var d := {
		"bounds": {"min": [-60, -40], "max": [60, 40]},
		"obstacles": [],
		"ground": ground,
		"starts": {},
	}
	return MapDef.from_dict("roads_test", d, SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))


func _box(id: String, look: String, cx: float, cz: float, w: float, d: float) -> Dictionary:
	return {"id": id, "look": look, "kind": "box", "center": [cx, cz], "size": [w, d], "heading_deg": 0}


func _splat(ground: Array) -> TerrainSplat:
	return TerrainSplat.rasterise(_map(ground), _terrain)


func test_every_new_look_has_a_decal_rule_a_flat_colour_and_a_known_layer() -> void:
	var decals: Dictionary = _terrain["splat"]["decals"]
	for look in ["road_main", "road", "street", "path", "yard", "garden"]:
		assert_true(decals.has(look), look)
		assert_true(TerrainSplat.LAYERS.has(String((decals[look] as Dictionary)["layer"])), look)
		assert_true(_db.view("world")["map"]["ground_looks"].has(look), "%s has its flat colour (terrain off)" % look)
		var d: Dictionary = decals[look]
		if d.has("layer2"):
			assert_true(TerrainSplat.LAYERS.has(String(d["layer2"])), look)
		if d.has("verge"):
			assert_true(TerrainSplat.LAYERS.has(String(d["verge"]["layer"])), look)


func test_road_main_is_road_with_a_thin_verge_line_and_the_main_road_track() -> void:
	var s := _splat([_box("rm_1", "road_main", 0, 0, 80, 8)])
	assert_almost_eq(s.weight_at("road", Vector2(0, 0)), 1.0, 0.01, "the road itself")
	assert_gt(s.weight_at("dirt", Vector2(0, 4.4)), 0.1, "a thin darker verge just outside the edge (4 m + 0.4)")
	assert_lt(s.weight_at("dirt", Vector2(0, 5.3)), 0.05, "0.9 m wide: no broad dirt shoulder any more")
	assert_lt(s.weight_at("dirt", Vector2(0, 0)), 0.01, "nothing under the road")
	var i4 := (int(floor((0.0 - s.origin.y) * s.size.y / s.extent.y)) * s.size.x + int(floor((0.0 - s.origin.x) * s.size.x / s.extent.x))) * 4
	assert_eq(s.c[i4 + 3], 180, "kind 180: the main road look (pale gravel, subtle tracks, clean edges); the lanes stay 255")


func test_road_is_a_single_rut_pair_and_softer_than_road_main() -> void:
	var s := _splat([_box("r_1", "road", 0, 0, 80, 6)])
	assert_lt(s.weight_at("road", Vector2(0, 0)), 0.95, "a secondary road: not full strength")
	var i4 := (int(floor((0.0 - s.origin.y) * s.size.y / s.extent.y)) * s.size.x + int(floor((0.0 - s.origin.x) * s.size.x / s.extent.x))) * 4
	assert_eq(s.c[i4 + 3], 0, "kind 0: one rut pair")
	assert_gt(s.c[i4], 200, "the centre line is there")


func test_overlapping_boxes_of_a_road_merge_to_the_larger_coverage_not_the_sum() -> void:
	# two boxes that overlap in the rims of both: a bend
	var a := _box("rd_1", "road", -8, 0, 20, 6)
	var b := _box("rd_2", "road", 8, 0, 20, 6)
	var both := _splat([a, b])
	var only_a := _splat([a])
	var only_b := _splat([b])
	for x in [-1.0, 0.0, 1.0, 2.5]:
		for z in [-3.0, -2.0, 2.0, 3.0]:   # across the soft rim
			var p := Vector2(x, z)
			var want := maxf(only_a.weight_at("road", p), only_b.weight_at("road", p))
			assert_almost_eq(both.weight_at("road", p), want, 0.02, "merged at %s" % p)


func test_boxes_of_an_unmerged_look_still_add_up() -> void:
	# `bridge` has no merge group: the old "over" painting (the output of the other maps does not change)
	var a := _box("br_1", "bridge", -8, 0, 20, 6)
	var b := _box("br_2", "bridge", 8, 0, 20, 6)
	var p := Vector2(0, 3.0)
	var both := _splat([a, b]).weight_at("road", p)
	var one := maxf(_splat([a]).weight_at("road", p), _splat([b]).weight_at("road", p))
	assert_gt(both, one + 0.02, "two soft rims over each other are darker than one")


func test_a_junction_of_two_roads_has_no_seam_or_blob() -> void:
	# a cross: every pixel's road weight is at most the larger of the two boxes' own coverage
	var h := _box("jx_1", "road", 0, 0, 60, 6)
	var v := _box("jx_2", "road", 0, 0, 6, 60)
	var cross := _splat([h, v])
	var sh := _splat([h])
	var sv := _splat([v])
	for ix in range(-6, 7):
		for iz in range(-6, 7):
			var p := Vector2(float(ix) * 0.7, float(iz) * 0.7)
			assert_lte(cross.weight_at("road", p), maxf(sh.weight_at("road", p), sv.weight_at("road", p)) + 0.02, str(p))


func test_street_is_packed_ground_with_a_narrow_kerb_and_no_ruts() -> void:
	var s := _splat([_box("st_1", "street", 0, 0, 60, 5)])
	assert_gt(s.weight_at("rock", Vector2(0, 0)), 0.1, "grey stone (the rock layer) with a packed-gravel mix")
	assert_gt(s.weight_at("village", Vector2(0, 0)), 0.5)
	assert_lt(s.weight_at("road", Vector2(0, 0)), 0.05, "not the brown dirt of a road")
	assert_gt(s.weight_at("dirt", Vector2(0, 2.9)), 0.08, "the kerb tint just outside")
	assert_lt(s.weight_at("dirt", Vector2(0, 4.2)), 0.05, "0.8 m wide")
	var i4 := (int(floor((0.0 - s.origin.y) * s.size.y / s.extent.y)) * s.size.x + int(floor((0.0 - s.origin.x) * s.size.x / s.extent.x))) * 4
	assert_gt(s.c[i4], 200, "the centre line is in picture C ...")
	assert_eq(s.c[i4 + 3], 100, "... with the street kind: the shader draws a crisp edge and a kerb and cuts no ruts")


func test_yard_is_gravel_with_some_mud_and_garden_darker_soil() -> void:
	var s := _splat([_box("yd_1", "yard", -20, 0, 20, 20), _box("gd_1", "garden", 20, 0, 20, 20)])
	assert_gt(s.weight_at("village", Vector2(-20, 0)), 0.6)
	assert_gt(s.weight_at("mud", Vector2(-20, 0)), 0.15, "the mud mix of a farm court")
	assert_gt(s.weight_at("field", Vector2(20, 0)), 0.6)
	assert_gt(s.weight_at("mud", Vector2(20, 0)), 0.1, "tilled soil is darker")


func test_roads_and_yards_paint_in_the_table_order_the_road_on_top() -> void:
	var s := _splat([_box("yd_1", "yard", 0, 0, 30, 30), _box("rm_1", "road_main", 0, 0, 80, 6)])
	assert_gt(s.weight_at("road", Vector2(0, 0)), 0.95, "the road crosses the yard")
	assert_gt(s.weight_at("village", Vector2(0, 10)), 0.5, "and the yard is there beside it")


func test_same_input_gives_identical_bytes_with_merge_groups() -> void:
	var g := [_box("rm_1", "road_main", 0, 0, 80, 8), _box("rm_2", "road_main", 30, 10, 8, 40), _box("st_1", "street", -20, 15, 30, 5)]
	var a := _splat(g)
	var b := _splat(g)
	assert_eq(a.a, b.a)
	assert_eq(a.b, b.b)
	assert_eq(a.c, b.c)
	for p in [Vector2(0, 0), Vector2(30, 5), Vector2(-20, 15)]:
		var sum := 0.0
		for layer in TerrainSplat.LAYERS:
			sum += a.weight_at(layer, p)
		assert_lte(sum, 1.001, "weights sum to <= 1 at %s" % p)

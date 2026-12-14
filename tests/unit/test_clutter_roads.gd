extends GutTest
## Clutter (crates, hay, carts, telegraph poles: [method KitPlan.clutter]) keeps off the road decals and their verge (B378 / B379), and yard life stands only
## inside a `yard` decal along its edge.

var _db: DataDB
var _cfg: Dictionary
var _props: Dictionary = {}


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	_cfg = _db.view("world")["map"]
	for id: String in _cfg["kit"]["props"]:
		_props[id] = KitProp.load_prop(_cfg["kit"]["dir"], id)


func _map(ground: Array, obstacles: Array = [], lanes: Array = []) -> MapDef:
	var d := {"bounds": {"min": [-150, -100], "max": [150, 100]}, "obstacles": obstacles, "ground": ground, "lanes": lanes, "starts": {}}
	return MapDef.from_dict("clutter_roads", d, SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))


func _box(id: String, look: String, cx: float, cz: float, w: float, d: float) -> Dictionary:
	return {"id": id, "look": look, "kind": "box", "center": [cx, cz], "size": [w, d], "heading_deg": 0}


func _out(poly: ConvexPoly, p: Vector2) -> float:
	var d := -INF
	for e in poly.points.size():
		d = maxf(d, (p - poly.points[e]).dot(poly.normals[e]))
	return d


func test_no_clutter_on_a_road_street_or_path_or_within_two_metres_of_it() -> void:
	var ground: Array = []
	var i := 0
	for look in ["road_main", "road", "street", "path"]:
		ground.append(_box("%s_%d" % [look, i], look, -90 + 60 * i, 0, 50, 8))
		i += 1
	# a yard next to every road, and houses, so there is plenty of clutter to place
	for k in 4:
		ground.append(_box("yard_%d" % k, "yard", -90 + 60 * k, 12, 30, 14))
	var obstacles: Array = []
	for k in 6:
		obstacles.append({"id": "house_%d" % k, "look": "house", "kind": "box", "center": [-120 + 45 * k, 40], "size": [12, 10], "heading_deg": 0,
			"height": "high", "height_m": 5.5})
	var map := _map(ground, obstacles)
	var items := KitPlan.clutter(map, _cfg["kit"], _props)
	assert_gt(items.size(), 0, "some clutter was placed")
	var roads: Array[ObstacleDef] = []
	for g in map.ground:
		if g.look != "yard":
			roads.append(g)
	for it in items:
		var p := Vector2(it.xf.origin.x, it.xf.origin.z)
		for g in roads:
			assert_gt(_out(g.poly, p), 2.0, "%s at %s keeps off %s and its verge" % [it.prop, p, g.id])


func test_telegraph_poles_keep_off_roads_too() -> void:
	# a lane with a road decal crossing it: poles along the lane stay clear of the decal
	var lanes := [{"id": "l", "name": "L", "points": [[-140, 0], [140, 0]], "width_m": 10}]
	var ground := [_box("road_1", "road_main", 0, 0, 10, 60)]   # a crossing road
	var map := _map(ground, [], lanes)
	for it in KitPlan.clutter(map, _cfg["kit"], _props):
		var p := Vector2(it.xf.origin.x, it.xf.origin.z)
		assert_gt(_out(map.ground[0].poly, p), 2.0, "%s at %s" % [it.prop, p])


func test_yard_life_stands_inside_the_yard_along_its_edge() -> void:
	var map := _map([_box("yard_1", "yard", 0, 0, 40, 30), _box("yard_2", "yard", 80, 0, 40, 30)])
	var items := KitPlan.clutter(map, _cfg["kit"], _props)
	var band: Array = _cfg["kit"]["clutter"]["yard_band_m"]
	var in_yard := 0
	for it in items:
		var p := Vector2(it.xf.origin.x, it.xf.origin.z)
		var inside := false
		for g in map.ground:
			var depth := -_out(g.poly, p)
			if depth >= 0.0:
				inside = true
				assert_gte(depth, float(band[0]), "inside the court, not on its rim (%s)" % p)
				assert_lte(depth, float(band[1]) + it.radius, "along the edge, not in the middle (%s)" % p)
		assert_true(inside, "yard life only inside a yard (%s at %s)" % [it.prop, p])
		in_yard += 1
	assert_gt(in_yard, 0)


func test_clutter_is_deterministic_and_unchanged_without_road_decals() -> void:
	var map := _map([_box("yard_1", "yard", 0, 0, 40, 30)])
	var a := KitPlan.clutter(map, _cfg["kit"], _props)
	var b := KitPlan.clutter(map, _cfg["kit"], _props)
	assert_eq(a.size(), b.size())
	for k in a.size():
		assert_eq(a[k].xf, b[k].xf)

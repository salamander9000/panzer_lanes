extends GutTest
## Picture C of the splat ([TerrainSplat] `splat.track`): the distance and direction from the road's centre line, for lanes and road decals
## (the look study "sharp roads"; the terrain shader cuts ruts and ragged edges from it). Pure functions on small test maps.

var _db: DataDB
var _terrain: Dictionary


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	# tracks are off in the look before 2026-12-08 (preset `today`; the default look has them on): the tests switch them on per case
	_terrain = (LookPresets.apply(_db.view("world"), PackedStringArray(["today"]))["map"]["terrain"] as Dictionary).duplicate(true)


func _cfg(track_on: bool) -> Dictionary:
	var t := _terrain.duplicate(true)
	t["splat"]["track"]["enabled"] = track_on
	return t


func _rules() -> SimRules:
	return SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))


## 200 x 100 m: a street (road decal) 6 m wide x 40 m long along x at z = -20 (centre x = -40), a second street across it along z at x = -40
## (so a crossing), and a 12 m lane along z = 30.
func _map(with_lane: bool = true) -> MapDef:
	var d := {
		"bounds": {"min": [-100, -50], "max": [100, 50]},
		"obstacles": [],
		"ground": [
			{"id": "st_a", "look": "road", "kind": "box", "center": [-40, -20], "size": [6, 40], "heading_deg": 90},
			{"id": "st_b", "look": "road", "kind": "box", "center": [-40, -20], "size": [6, 30], "heading_deg": 0},
			{"id": "field", "look": "field", "kind": "box", "center": [50, 0], "size": [20, 20], "heading_deg": 0},
		],
		"lanes": [{"id": "l", "name": "Lane", "points": [[-90, 30], [90, 30]], "width_m": 12}] if with_lane else [],
		"starts": {},
	}
	return MapDef.from_dict("test", d, _rules())


func test_off_in_the_old_look_has_no_picture_and_no_cost() -> void:
	var s := TerrainSplat.rasterise(_map(), _terrain)
	assert_null(s.image_c(), "no picture C unless splat.track.enabled")
	assert_eq(s.c.size(), 0, "no bytes either")
	assert_eq(s.lateral_at(Vector2(0, 30)), INF, "no lateral distance")
	assert_eq(s.away_at(Vector2(0, 30)), Vector2.ZERO, "no direction")


func test_lane_distance_and_direction_from_the_centre_line() -> void:
	var s := TerrainSplat.rasterise(_map(), _cfg(true))
	var tol := float(_terrain["splat"]["track"]["max_lat_m"]) / 254.0 + 0.3   # byte step + the pixel the point falls in
	assert_almost_eq(s.lateral_at(Vector2(0, 30)), 0.0, tol, "on the centre line")
	assert_almost_eq(s.lateral_at(Vector2(0, 32.5)), 2.5, tol, "2.5 m south of it")
	assert_almost_eq(s.lateral_at(Vector2(0, 27.5)), 2.5, tol, "2.5 m north of it: the distance is unsigned")
	assert_almost_eq(s.away_at(Vector2(10, 33)).y, 1.0, 0.05, "the direction points away from the line (south)")
	assert_almost_eq(s.away_at(Vector2(10, 27)).y, -1.0, 0.05, "and north on the other side")
	var img := s.image_c()
	var ix := int((10.0 - s.origin.x) / s.extent.x * float(s.size.x))
	var iz := int((30.0 - s.origin.y) / s.extent.y * float(s.size.y))
	assert_eq(img.get_pixel(ix, iz).a8, 255, "A = 255 on a lane")


func test_road_decal_centre_line_follows_the_short_axis_of_the_box() -> void:
	var s := TerrainSplat.rasterise(_map(false), _cfg(true))
	var tol := 0.3
	# a_ runs along x (6 m wide in z): at z = -20 + 2 the distance is 2, wherever along it (away from the crossing)
	assert_almost_eq(s.lateral_at(Vector2(-55, -18)), 2.0, tol, "2 m beside the street")
	assert_almost_eq(s.lateral_at(Vector2(-55, -22)), 2.0, tol, "the other side")
	assert_almost_eq(s.away_at(Vector2(-55, -18)).y, 1.0, 0.05, "away = +z there")
	assert_almost_eq(s.away_at(Vector2(-55, -22)).y, -1.0, 0.05, "-z on the other side")
	var img := s.image_c()
	var ix := int((-55.0 - s.origin.x) / s.extent.x * float(s.size.x))
	var iz := int((-20.0 - s.origin.y) / s.extent.y * float(s.size.y))
	assert_eq(img.get_pixel(ix, iz).a8, 0, "A = 0 on a decal street")
	assert_eq(s.lateral_at(Vector2(60, 40)), INF, "no road, no value")
	assert_eq(s.lateral_at(Vector2(50, 0)), INF, "a field decal is not a road")


func test_crossing_streets_take_the_nearer_centre_line() -> void:
	var s := TerrainSplat.rasterise(_map(false), _cfg(true))
	# 1 m east of the second street's centre line (x = -40), 2.5 m south of the first (z = -20): the nearer line (1 m) wins
	assert_almost_eq(s.lateral_at(Vector2(-39, -17.5)), 1.0, 0.3, "the nearer of the two centre lines")
	assert_almost_eq(absf(s.away_at(Vector2(-39, -17.5)).x), 1.0, 0.05, "and its direction (along x)")


func test_distance_saturates_at_max_lat_and_ends_beyond_the_reach() -> void:
	var s := TerrainSplat.rasterise(_map(), _cfg(true))
	var max_lat := float(_terrain["splat"]["track"]["max_lat_m"])
	var lane_reach := float(_terrain["splat"]["track"]["reach_m"])
	var d := 6.0 * float(_terrain["splat"]["lane"]["road_frac"]) + lane_reach - 0.3   # just inside the lane's painted reach
	assert_lt(d, max_lat, "the test point is within the range of the byte")
	assert_lt(s.lateral_at(Vector2(0, 30 + d)), max_lat + 0.1, "still a value at the edge of the reach")
	assert_eq(s.lateral_at(Vector2(0, 30 + d + 3.0)), INF, "none beyond it (the byte is 0)")


func test_track_picture_is_deterministic_and_does_not_change_a_and_b() -> void:
	var on1 := TerrainSplat.rasterise(_map(), _cfg(true))
	var on2 := TerrainSplat.rasterise(_map(), _cfg(true))
	var off := TerrainSplat.rasterise(_map(), _cfg(false))
	assert_eq(on1.c, on2.c, "same input, same bytes")
	assert_eq(on1.a, off.a, "pictures A and B are the same with tracks on")
	assert_eq(on1.b, off.b, "")


func test_resolution_for_the_sharp_road_presets() -> void:
	var cfg := {"px_per_m": 2.5, "max_px": 2048}
	assert_eq(TerrainSplat.resolution(Vector2(770, 380), cfg), Vector2i(1925, 950), "lanes_03 at 0.4 m / px")
	var capped := TerrainSplat.resolution(Vector2(1000, 500), cfg)
	assert_eq(capped.x, 2048, "a bigger map is capped at max_px")


# --- fix round: fillet, chains, rounded decal corners ----------------------------------------------------------------

func test_fillet_rounds_a_corner_and_leaves_straight_runs_and_radius_zero_alone() -> void:
	var corner := PackedVector2Array([Vector2(0, 0), Vector2(40, 0), Vector2(40, 40)])
	assert_eq(TerrainSplat.fillet(corner, 0.0), corner, "radius 0: unchanged")
	var r := TerrainSplat.fillet(corner, 6.0)
	assert_gt(r.size(), 4, "the corner became an arc")
	assert_eq(r[0], corner[0], "ends stay")
	assert_eq(r[r.size() - 1], corner[2], "")
	var nearest := INF
	for p in r:
		nearest = minf(nearest, p.distance_to(Vector2(40, 0)))
	assert_almost_eq(nearest, 6.0 * (sqrt(2.0) - 1.0), 0.15, "a 90 degree corner is cut by r (sqrt 2 - 1)")
	var straight := PackedVector2Array([Vector2(0, 0), Vector2(20, 0), Vector2(40, 0)])
	assert_eq(TerrainSplat.fillet(straight, 6.0).size(), 3, "a straight run keeps its vertex")
	var tight := TerrainSplat.fillet(PackedVector2Array([Vector2(0, 0), Vector2(4, 0), Vector2(4, 4)]), 6.0)
	for p in tight:
		assert_lt(p.distance_to(Vector2(4, 0)), 4.5, "a short segment limits the radius (tangent <= 45 % of it)")


func _chain_map() -> MapDef:
	var d := {
		"bounds": {"min": [-100, -50], "max": [100, 50]},
		"obstacles": [],
		"ground": [
			{"id": "road_x_01", "look": "road", "kind": "box", "center": [-30, 0], "size": [6, 20], "heading_deg": 90},
			{"id": "road_x_02", "look": "road", "kind": "box", "center": [-12, 0], "size": [6, 20], "heading_deg": 90},
			{"id": "road_x_03", "look": "road", "kind": "box", "center": [-12, 18], "size": [6, 20], "heading_deg": 0},
		],
		"lanes": [],
		"starts": {},
	}
	return MapDef.from_dict("chain", d, _rules())


func test_chained_road_decals_become_one_centre_line_with_a_rounded_corner() -> void:
	var cfg := _cfg(true)
	cfg["splat"]["track"]["chain_decals"] = true
	cfg["splat"]["track"]["fillet_m"] = 0.0
	var sharp := TerrainSplat.rasterise(_chain_map(), cfg)
	cfg["splat"]["track"]["fillet_m"] = 6.0
	var round_ := TerrainSplat.rasterise(_chain_map(), cfg)
	var corner := Vector2(0, 0)   # the polyline (-30,0) -> (-12,0) -> (-12,18): the bend is at (-12, 0)
	var at_bend := Vector2(-12, 0)
	assert_lt(sharp.lateral_at(at_bend), 0.5, "on the centre line at the vertex without a fillet")
	assert_gt(round_.lateral_at(at_bend), 0.5, "the fillet moves the centre line off the vertex")
	assert_lt(round_.lateral_at(Vector2(-22, 0)), 0.5, "straight parts are still on it")
	assert_ne(corner, at_bend, "")
	var again := TerrainSplat.rasterise(_chain_map(), cfg)
	assert_eq(round_.c, again.c, "deterministic")


func test_rounded_decal_corners_and_per_decal_softness() -> void:
	var sharp_cfg := _terrain.duplicate(true)
	var round_cfg := _terrain.duplicate(true)
	round_cfg["splat"]["euclid"] = true
	round_cfg["splat"]["decals"]["field"]["round_m"] = 4.0
	round_cfg["splat"]["decals"]["field"]["soft_m"] = 1.0
	var a := TerrainSplat.rasterise(_map(), sharp_cfg)
	var b := TerrainSplat.rasterise(_map(), round_cfg)
	var edge_mid := Vector2(50 + 10, 0)   # the east border of the 20 x 20 field at (50, 0), half way along
	var corner := Vector2(50 + 10 - 0.6, 10 - 0.6)   # just inside the north-east corner
	assert_between(b.weight_at("field", edge_mid), 0.25, 0.75, "half at the border of a straight side, rounded or not")
	assert_lt(b.weight_at("field", corner), a.weight_at("field", corner), "the corner is cut away with a rounded corner")
	assert_lt(b.weight_at("field", corner), 0.35, "a corner pixel is mostly outside")
	assert_almost_eq(b.weight_at("field", Vector2(50, 0)), 1.0, 0.01, "the middle stays full")
	var again := TerrainSplat.rasterise(_map(), round_cfg)
	assert_eq(b.a, again.a, "deterministic")

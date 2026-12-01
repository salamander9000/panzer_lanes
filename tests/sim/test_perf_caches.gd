extends GutTest
## The caches and rejects added for speed (task perf-60fps) give exactly what the plain computation gives: map lists, the bot's probe rays and
## free-point test, the lane position lookup.

var _db: DataDB
var _rules: SimRules


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray(), "the real data is valid")
	_rules = SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))


func _map() -> MapDef:
	return MapDef.from_dict("lanes_01", _db.map("lanes_01"), _rules)


func test_map_lists_follow_the_obstacles() -> void:
	var map := _map()
	var n_high := 0
	for ob in map.obstacles:
		if ob.high:
			n_high += 1
	assert_gt(n_high, 0)
	assert_eq(map.high_polys().size(), n_high)
	assert_eq(map.high_obstacles().size(), n_high)
	assert_eq(map.obstacle_bounds().size(), map.obstacles.size() * 4)
	assert_eq(map.high_bounds().size(), n_high * 4)
	var first := map.obstacles[0]
	assert_eq(map.obstacle_bounds()[0], float(first.poly.min_pt.x))
	assert_eq(map.obstacle_bounds()[3], float(first.poly.max_pt.y))
	# one obstacle added later (a test building a map by hand): the lists are made again
	var extra := ObstacleDef.new()
	extra.id = "extra"
	extra.high = true
	extra.poly = Obb.make(Vector2(5, 5), 0.0, 4.0, 4.0).to_poly()
	map.obstacles.append(extra)
	assert_eq(map.high_polys().size(), n_high + 1)
	assert_eq(map.high_obstacles()[n_high], extra)
	assert_eq(map.obstacle_bounds().size(), map.obstacles.size() * 4)
	map.obstacles = [] as Array[ObstacleDef]
	assert_eq(map.high_polys().size(), 0)
	assert_eq(map.obstacle_bounds().size(), 0)


func test_probe3_and_point_free_equal_the_plain_tests() -> void:
	var map := _map()
	var profile := BotProfile.from_dict(_db.ai("difficulty"), "normal", _rules.tick_hz)
	var nav := BotNav.new(map, profile)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var span := map.bounds_max - map.bounds_min
	var blocked := 0
	for i in 400:
		var from := map.bounds_min + Vector2(rng.randf(), rng.randf()) * span
		var heading := rng.randf_range(0.0, TAU)
		var reach := rng.randf_range(2.0, 40.0)
		var spread := rng.randf_range(0.1, 0.8)
		var three := nav.probe3(from, SimMath.dir(heading), SimMath.dir(heading - spread), SimMath.dir(heading + spread), reach)
		assert_eq(three[0], nav.probe(from, SimMath.dir(heading), reach))
		assert_eq(three[1], nav.probe(from, SimMath.dir(heading - spread), reach))
		assert_eq(three[2], nav.probe(from, SimMath.dir(heading + spread), reach))
		if three[0] < 1.0:
			blocked += 1
		var free := true
		if from.x < nav.bounds_min.x or from.x > nav.bounds_max.x or from.y < nav.bounds_min.y or from.y > nav.bounds_max.y:
			free = false
		else:
			for poly in nav._check:
				if BotLos.contains(poly, from):
					free = false
					break
		assert_eq(nav.point_free(from), free, "point %s" % from)
	assert_gt(blocked, 0, "some rays meet an obstacle")


func test_lane_pos_offset_is_pos_at_plus_the_side_offset() -> void:
	var map := _map()
	for lane in map.lanes:
		for reversed in [false, true]:
			var path := LanePath.from_lane(lane, reversed)
			var s := -3.0
			while s < path.length + 5.0:
				for off in [0.0, 2.5, -4.0]:
					var d := path.dir_at(s)
					assert_eq(path.pos_offset(s, off), path.pos_at(s) + Vector2(-d.y, d.x) * off, "s %s off %s" % [s, off])
				s += 7.3

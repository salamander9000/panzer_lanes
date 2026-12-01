extends GutTest
## The shipped `duel_arena` map (data/maps/duel_arena.json, ADR 0016 fight band): the headon seats see the same map
## (point symmetry), the headon corridor is clear, nobody starts inside an obstacle, and the two headon tanks see each
## other along the corridor once they are within sight range.

var _db: DataDB
var _map: MapDef


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray(), "res://data must validate")
	_map = MapDef.from_dict("duel_arena", _db.map("duel_arena"), SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))


## Sorted corner list of a polygon, negated when [param flip], as strings with 2 decimals (for set comparison).
func _corners(poly: ConvexPoly, flip: bool) -> Array[String]:
	var out: Array[String] = []
	for p in poly.points:
		var q := -p if flip else p
		out.append("%.2f,%.2f" % [q.x + 0.0, q.y + 0.0])
	out.sort()
	return out


func test_every_obstacle_has_a_point_mirrored_twin() -> void:
	for ob in _map.obstacles:
		var want := _corners(ob.poly, true)
		var found := false
		for other in _map.obstacles:
			if other.high == ob.high and _corners(other.poly, false) == want:
				found = true
				break
		assert_true(found, "%s has no twin at (-x, -z) with the same shape and height" % ob.id)


func test_headon_starts_are_point_mirrored() -> void:
	var starts: Array = _map.starts["headon"]
	assert_eq(starts.size(), 2)
	var a: Dictionary = starts[0]
	var b: Dictionary = starts[1]
	assert_almost_eq(a["pos"], -b["pos"] as Vector2, Vector2(1e-4, 1e-4), "starts mirror each other through the origin")
	assert_almost_eq(absf(SimMath.angle_diff(a["heading"], b["heading"])), PI, 1e-4, "and face each other")


func test_nobody_starts_inside_an_obstacle() -> void:
	for scenario: String in _map.starts:
		var s := MatchSetup.new()
		s.map_id = "duel_arena"
		s.start = scenario
		s.add_seat(0, "tiger1")   # the biggest hull
		s.add_seat(1, "tiger1")
		var m := Match.new(_db, s, 1)
		for t in m.state.tanks:
			var hull := t.hull_obb().to_poly()
			for ob in _map.obstacles:
				assert_false(Collision.sat(hull, ob.poly)["hit"], "%s start of tank %d overlaps %s" % [scenario, t.id, ob.id])


func test_headon_corridor_is_clear_and_the_seats_can_see_each_other_in_range() -> void:
	var starts: Array = _map.starts["headon"]
	var a: Vector2 = starts[0]["pos"]
	var b: Vector2 = starts[1]["pos"]
	var all: Array[ConvexPoly] = []
	for ob in _map.obstacles:
		all.append(ob.poly)
	var no_wrecks: Array[WreckState] = []
	assert_false(Vision.segment_blocked(a, b, all, no_wrecks), "no obstacle, low or high, on the line between the headon starts")
	var s := MatchSetup.new()
	s.map_id = "duel_arena"
	s.start = "headon"
	s.add_seat(0, "pz4h")
	s.add_seat(1, "m4_75")
	var m := Match.new(_db, s, 1)
	assert_false(Vision.can_see(m.state, 0, 1), "120 m apart at the start: out of sight (ADR 0016)")
	m.state.tanks[0].pos = Vector2(0, 20)
	m.state.tanks[1].pos = Vector2(0, -20)
	assert_true(Vision.can_see(m.state, 0, 1), "40 m apart on the corridor: seen (the sight is 50 m, ADR 0045)")
	assert_true(Vision.can_see(m.state, 1, 0))

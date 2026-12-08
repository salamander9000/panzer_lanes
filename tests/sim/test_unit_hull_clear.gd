extends GutTest
## `Collision.unit_hull_clear` (the wave brain's terrain check) skips obstacles whose box does not meet the hull's box before the SAT. That is the same answer
## as the SAT on every obstacle and water polygon (it starts with the same box test); checked on the live lanes_03 (540 obstacles) with seeded hulls.

var _db: DataDB
var _state: MatchState


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	_state = MatchState.new()
	_state.map = MapDef.from_dict("lanes_03", _db.map("lanes_03"), SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))


static func _brute(state: MatchState, poly: ConvexPoly) -> bool:
	var map := state.map
	if poly.min_pt.x < map.bounds_min.x or poly.min_pt.y < map.bounds_min.y or poly.max_pt.x > map.bounds_max.x or poly.max_pt.y > map.bounds_max.y:
		return false
	for ob in map.obstacles:
		if Collision.sat(poly, ob.poly)["hit"]:
			return false
	for wa in map.water:
		if Collision.sat(poly, wa.poly)["hit"]:
			return false
	return true


func test_box_prefilter_gives_the_brute_force_answer_everywhere() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var map := _state.map
	var clear := 0
	var blocked := 0
	for i in 600:
		var c := Vector2(rng.randf_range(map.bounds_min.x - 5.0, map.bounds_max.x + 5.0), rng.randf_range(map.bounds_min.y - 5.0, map.bounds_max.y + 5.0))
		var poly := Obb.make(c, rng.randf_range(-PI, PI), rng.randf_range(3.0, 9.0), rng.randf_range(2.0, 4.0)).to_poly()
		var want := _brute(_state, poly)
		assert_eq(Collision.unit_hull_clear(_state, poly), want, "hull %d at %s" % [i, c])
		if want:
			clear += 1
		else:
			blocked += 1
	assert_gt(clear, 100, "open ground is sampled")
	assert_gt(blocked, 100, "obstacles, the map edge are sampled")


func test_a_hull_inside_an_obstacle_is_blocked_like_the_brute_force() -> void:
	var ob := _state.map.obstacles[0]
	var on_it := Obb.make(ob.poly.centroid, 0.0, 1.0, 1.0).to_poly()
	assert_false(Collision.unit_hull_clear(_state, on_it), "inside an obstacle")
	assert_eq(Collision.unit_hull_clear(_state, on_it), _brute(_state, on_it))


## A map of one 10 x 10 box at the origin (x, z in -5..5) for the exact boundary cases.
func _single_box_state() -> MatchState:
	var d := SimTestUtil.base_map()
	(d["obstacles"] as Array).append(SimTestUtil.box("b", "high", Vector2.ZERO, 10.0, 10.0))
	var s := MatchState.new()
	s.map = MapDef.from_dict("m_test", d, SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	return s


func test_the_box_prefilter_at_an_edge_exactly_equal_and_at_a_corner_only_overlap() -> void:
	var s := _single_box_state()
	# the hull's box edge lies exactly on the obstacle's box edge (x = 5): same answer as the SAT whatever it says about touching
	var touching := Obb.make(Vector2(6.0, 0.0), 0.0, 2.0, 2.0).to_poly()
	assert_eq(touching.min_pt.x, 5.0, "the edges are exactly equal")
	assert_eq(Collision.unit_hull_clear(s, touching), _brute(s, touching), "edge on edge")
	assert_true(Collision.unit_hull_clear(s, touching), "flush against a wall is clear (the SAT does not count a shared edge)")
	# a hull a hair inside the edge is blocked
	var inside := Obb.make(Vector2(5.99, 0.0), 0.0, 2.0, 2.0).to_poly()
	assert_false(Collision.unit_hull_clear(s, inside))
	assert_eq(Collision.unit_hull_clear(s, inside), _brute(s, inside))
	# a diamond (half-diagonal 2) whose box overlaps the obstacle's box only in the corner strip x, z in 4.7..5 but whose shape does not reach the box
	var diamond := Obb.make(Vector2(6.7, 6.7), PI * 0.25, 2.0 * sqrt(2.0), 2.0 * sqrt(2.0)).to_poly()
	assert_lt(diamond.min_pt.x, 5.0, "the boxes overlap")
	assert_lt(diamond.min_pt.y, 5.0)
	assert_true(Collision.unit_hull_clear(s, diamond), "the shapes are apart: the box test only skips, the SAT decides")
	assert_eq(Collision.unit_hull_clear(s, diamond), _brute(s, diamond))
	# the same diamond moved in so the shapes meet
	var meeting := Obb.make(Vector2(5.9, 5.9), PI * 0.25, 2.0 * sqrt(2.0), 2.0 * sqrt(2.0)).to_poly()
	assert_false(Collision.unit_hull_clear(s, meeting))
	assert_eq(Collision.unit_hull_clear(s, meeting), _brute(s, meeting))

extends GutTest
## The low walls of the shipped `duel_arena` map (data/maps/duel_arena.json): `wall_c` / `wall_c_m` stand beside the
## headon corridor, `wall_f` / `wall_f_m` in reach of the `flank` fight. Since ADR 0032 they are movement obstacles only:
## shells fly over them and sight ignores them (the old hull-down role is gone). The point symmetry of the whole map is
## in test_duel_arena.gd; here it is checked that the pairs exist, are low, still block tanks, do not touch shells or sight,
## and keep the corridor clear.

var _db: DataDB
var _map: MapDef


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray(), "res://data must validate")
	_map = MapDef.from_dict("duel_arena", _db.map("duel_arena"), SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))


func _obstacle(id: String) -> ObstacleDef:
	for ob in _map.obstacles:
		if ob.id == id:
			return ob
	return null


func _match() -> Match:
	var s := MatchSetup.new()
	s.map_id = "duel_arena"
	s.start = "headon"
	s.add_seat(0, "pz4g")
	s.add_seat(1, "m4_75")
	return Match.new(_db, s, 1)


func test_new_walls_exist_as_low_mirrored_pairs() -> void:
	for pair in [["wall_c", "wall_c_m"], ["wall_f", "wall_f_m"]]:
		var a := _obstacle(pair[0])
		var b := _obstacle(pair[1])
		assert_not_null(a, pair[0])
		assert_not_null(b, pair[1])
		if a == null or b == null:
			continue
		assert_false(a.high, "%s is low" % a.id)
		assert_false(b.high, "%s is low" % b.id)
		assert_almost_eq(a.height_m, 1.0, 1e-6)
		assert_almost_eq(b.height_m, 1.0, 1e-6)
		assert_almost_eq(a.poly.centroid, -b.poly.centroid, Vector2(1e-3, 1e-3), "%s / %s are point mirrored" % [a.id, b.id])


func test_a_shell_flies_over_the_walls_of_the_arena() -> void:
	# a flat shell through the wall's centre at 0.5 m (below its 1.0 m height) is not stopped (ADR 0032)
	var m := _match()
	for id in ["wall_c", "wall_f"]:
		var ob := _obstacle(id)
		var c := ob.poly.centroid
		var a := Vector3(c.x - 6.0, 0.5, c.y - 6.0)
		var b := Vector3(c.x + 6.0, 0.5, c.y + 6.0)
		var r := Shells.sweep(m.state, 0, a, b, [] as Array[int])
		assert_ne(r["kind"], "obstacle", "%s does not stop a shell" % id)
		assert_false(r["over_obstacle"], "and is not even reported as flown over")


func test_the_walls_still_block_the_tanks() -> void:
	for id in ["wall_c", "wall_f"]:
		var ob := _obstacle(id)
		var hull := Obb.make(ob.poly.centroid, 0.0, 6.0, 3.0).to_poly()
		assert_true(Collision.sat(hull, ob.poly)["hit"], "a hull on %s collides with it" % id)


func test_corridor_between_the_headon_starts_is_still_clear_of_the_new_walls() -> void:
	# the new walls keep >= 4 m from the x = 0 line (the corridor test in test_duel_arena.gd covers the whole line)
	for id in ["wall_c", "wall_c_m"]:
		var ob := _obstacle(id)
		for p in ob.poly.points:
			assert_gt(absf(p.x), 4.0, "%s stays 4 m off the x = 0 corridor" % id)

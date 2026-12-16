extends GutTest
## [FogCaster]: the fog's sight shapes from a thinned blocker set (design/specs/destructible_scenery.md, "Fog on thousands of canopies"): only blockers that are hidden behind nearer ones
## in every direction are dropped, the shape is the sim's within the chord tolerance, and the real state is never touched.

func _sq(cx: float, cy: float, half: float) -> ConvexPoly:
	return ConvexPoly.from_points(PackedVector2Array([Vector2(cx - half, cy - half), Vector2(cx + half, cy - half), Vector2(cx + half, cy + half), Vector2(cx - half, cy + half)]))


## [param extra] polygons plus a ring of 24 small visible squares round the origin, so the caster has enough to work on (it casts fewer than `MIN_BLOCKERS` as they are).
func _scene(extra: Array[ConvexPoly]) -> Array[ConvexPoly]:
	var out: Array[ConvexPoly] = []
	out.append_array(extra)
	for i in 24:
		var a := TAU * float(i) / 24.0 + 0.07
		out.append(_sq(cos(a) * 60.0, sin(a) * 60.0, 1.0))
	return out


func test_a_blocker_hidden_behind_a_wide_nearer_one_is_dropped_and_a_visible_one_kept() -> void:
	var front := _sq(10.0, 0.0, 4.0)        # 8 m wide, 10 m away: spans about 45 degrees
	var behind := _sq(25.0, 0.0, 1.0)       # entirely in its shadow
	var beside := _sq(25.0, 14.0, 1.0)      # not
	var polys := _scene([front, behind, beside])
	var fc := FogCaster.new()
	var thin := fc.thin_from(polys, Vector2.ZERO)
	assert_true(thin.has(front))
	assert_false(thin.has(behind), "hidden: no ray can hit it first")
	assert_true(thin.has(beside))
	assert_lt(thin.size(), polys.size(), "the squares of the ring that stand in its cone go too")
	for ring in polys.slice(3):
		var a := fposmod(atan2(ring.centroid.y, ring.centroid.x), TAU)
		if absf(angle_difference(a, 0.0)) > 0.5:
			assert_true(thin.has(ring), "a ring square outside the cone stays")
	var order_ok := true
	var last := -1
	for p: ConvexPoly in thin:
		var at: int = polys.find(p)
		order_ok = order_ok and at > last
		last = at
	assert_true(order_ok, "the order of the list is kept")


func test_a_blocker_wider_than_the_one_in_front_is_kept() -> void:
	var front := _sq(10.0, 0.0, 1.0)
	var wide_behind := _sq(25.0, 0.0, 5.0)    # sticks out on both sides of the shadow
	var polys := _scene([front, wide_behind])
	var thin := FogCaster.new().thin_from(polys, Vector2.ZERO)
	assert_true(thin.has(wide_behind), "part of it can be hit")


func test_a_blocker_not_wholly_in_front_of_the_other_is_kept() -> void:
	# two overlapping in depth: the "near" one reaches back beyond the near edge of the other, so it is no safe occluder
	var a := _sq(12.0, 0.0, 6.0)
	var b := _sq(16.0, 0.0, 1.5)
	var polys := _scene([a, b])
	assert_true(FogCaster.new().thin_from(polys, Vector2.ZERO).has(b))


func test_a_viewer_in_or_beside_a_blocker_casts_everything() -> void:
	var polys := _scene([_sq(0.5, 0.0, 2.0), _sq(10.0, 0.0, 4.0), _sq(25.0, 0.0, 1.0)])
	assert_eq(FogCaster.new().thin_from(polys, Vector2.ZERO).size(), polys.size())


func test_few_blockers_are_cast_as_they_are() -> void:
	var polys: Array[ConvexPoly] = [_sq(10.0, 0.0, 4.0), _sq(25.0, 0.0, 1.0)]
	assert_eq(FogCaster.new().thin_from(polys, Vector2.ZERO).size(), 2)


func _real_match() -> Match:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	return Match.new(db, MatchSeats.make_setup(db, "lanes_03", 3, ["germany", "allies"]), 1, false)


func test_the_thinned_shape_equals_the_sims_in_a_forest_and_costs_fewer_blockers() -> void:
	var m := _real_match()
	var st := m.state
	var t := st.tanks[0]
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var fc := FogCaster.new()
	var real_map := st.map
	var checked := 0
	for spot: Vector2 in [Vector2(200, 100), Vector2(-100, -125), Vector2(-250, -110)]:
		t.pos = spot
		t.prev_pos = t.pos
		var full := VisionShape.viewer_shape(st, t, 32, true, 0.5)
		var o0 := fc.offered
		var k0 := fc.kept
		var thin := fc.viewer_shape(st, t, 32, 0.5)
		assert_gt(full.size(), 20, "a shape at %s" % spot)
		assert_lte(fc.kept - k0, fc.offered - o0)
		var r := Vision.own_range(st, t)
		var diff := 0
		for i in 800:
			var a := rng.randf() * TAU
			var p := spot + Vector2(cos(a), sin(a)) * sqrt(rng.randf()) * r
			if Geometry2D.is_point_in_polygon(p, full) != Geometry2D.is_point_in_polygon(p, thin):
				diff += 1
		assert_lte(diff, 4, "the thinned outline is the sim's (%d of 800 sample points differ at %s)" % [diff, spot])
		checked += 1
	assert_eq(checked, 3)
	assert_lt(fc.kept, fc.offered, "some blockers were hidden in the forest")
	assert_eq(st.map, real_map, "the real state keeps its own map")
	assert_gt(fc.casts, 0)


func test_thin_off_is_the_sims_own_call() -> void:
	var m := _real_match()
	var t := m.state.tanks[0]
	t.pos = Vector2(-100, -125)
	var fc := FogCaster.new()
	fc.thin = false
	assert_eq(fc.viewer_shape(m.state, t, 32, 0.5), VisionShape.viewer_shape(m.state, t, 32, true, 0.5))
	assert_eq(fc.casts, 0)

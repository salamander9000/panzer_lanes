extends GutTest
## FogShapeCache: which viewer shapes the fog recomputes per mask update (task perf-60fps), and the shifted copies.

const V := FogShapeCache.Viewer


func _v(key: int, x: float, y: float, r: float = 100.0, own: bool = false) -> FogShapeCache.Viewer:
	return V.make(key, Vector2(x, y), Vector2(x, y), r, own)


func _square(c: Vector2) -> PackedVector2Array:
	return PackedVector2Array([c + Vector2(-1, -1), c + Vector2(1, -1), c + Vector2(1, 1), c + Vector2(-1, 1)])


func _stored(cache: FogShapeCache, vs: Array[FogShapeCache.Viewer]) -> void:
	for v in vs:
		cache.store(_square(v.pos), v)


func test_first_update_computes_everyone_within_the_budget_new_first() -> void:
	var c := FogShapeCache.new()
	var vs: Array[FogShapeCache.Viewer] = [_v(0, 0, 0, 100.0, true), _v(1, 5, 0), _v(2, 9, 0), _v(3, 12, 0), _v(4, 20, 0)]
	var due := c.select(vs, 2, 0.5)
	assert_eq(due, [0, 1, 2] as Array[int], "own first (free of budget), then new viewers up to the budget")


func test_standing_still_costs_nothing() -> void:
	var c := FogShapeCache.new()
	var vs: Array[FogShapeCache.Viewer] = [_v(0, 0, 0, 100.0, true), _v(1, 5, 0)]
	_stored(c, vs)
	assert_eq(c.select(vs, 3, 0.5), [] as Array[int])


func test_own_tank_recomputes_when_it_moved_at_all_others_wait_for_min_move() -> void:
	var c := FogShapeCache.new()
	var vs: Array[FogShapeCache.Viewer] = [_v(0, 0, 0, 100.0, true), _v(1, 5, 0)]
	_stored(c, vs)
	var moved: Array[FogShapeCache.Viewer] = [_v(0, 0.2, 0, 100.0, true), _v(1, 5.3, 0)]
	assert_eq(c.select(moved, 3, 0.5), [0] as Array[int], "0.2 m: the own tank only; 0.3 m < min_move for the other")
	var moved2: Array[FogShapeCache.Viewer] = [_v(0, 0.02, 0, 100.0, true), _v(1, 5.5, 0)]
	assert_eq(c.select(moved2, 3, 0.5), [1] as Array[int], "exactly min_move counts; the own tank under 5 cm does not")


func test_budget_takes_the_farthest_drifted_first() -> void:
	var c := FogShapeCache.new()
	var vs: Array[FogShapeCache.Viewer] = [_v(1, 0, 0), _v(2, 10, 0), _v(3, 20, 0), _v(4, 30, 0)]
	_stored(c, vs)
	var moved: Array[FogShapeCache.Viewer] = [_v(1, 1, 0), _v(2, 13, 0), _v(3, 22, 0), _v(4, 30.6, 0)]
	assert_eq(c.select(moved, 2, 0.5), [2, 3] as Array[int], "3 m and 2 m beat 1 m and 0.6 m")


func test_changed_range_and_pivot_turn_count() -> void:
	var c := FogShapeCache.new()
	var vs: Array[FogShapeCache.Viewer] = [_v(1, 0, 0, 100.0), _v(2, 10, 0, 100.0)]
	_stored(c, vs)
	var changed: Array[FogShapeCache.Viewer] = [_v(1, 0, 0, 80.0), V.make(2, Vector2(10, 0), Vector2(10.8, 0), 100.0)]
	assert_eq(c.select(changed, 3, 0.5), [1, 2] as Array[int], "a new range is due first; a pivot that moved 0.8 m drifted")


func test_shift_and_world_shape_follow_the_viewer() -> void:
	var c := FogShapeCache.new()
	var v := _v(1, 10, 10)
	c.store(_square(v.pos), v)
	assert_eq(c.shift_of(1, Vector2(12, 9)), Vector2(2, -1))
	var w := c.world_shape(1, Vector2(12, 9))
	assert_eq(w[0], Vector2(11, 8))
	assert_eq(c.world_shape(1, v.pos), c.shape_of(1), "no shift: the stored array itself")
	assert_eq(c.shift_of(99, Vector2(1, 1)), Vector2.ZERO, "unknown viewer")
	assert_true(c.world_shape(99, Vector2.ZERO).is_empty())


func test_prune_forgets_dead_viewers() -> void:
	var c := FogShapeCache.new()
	var vs: Array[FogShapeCache.Viewer] = [_v(1, 0, 0), _v(2, 5, 0)]
	_stored(c, vs)
	assert_eq(c.prune([2] as Array[int]), [1] as Array[int])
	assert_true(c.shape_of(1).is_empty())
	assert_eq(c.select([_v(1, 0, 0), _v(2, 5, 0)] as Array[FogShapeCache.Viewer], 3, 0.5), [1] as Array[int], "a viewer that came back is new")


func test_invalidate_makes_everything_due_within_the_budget() -> void:
	var c := FogShapeCache.new()
	var vs: Array[FogShapeCache.Viewer] = [_v(0, 0, 0, 100.0, true), _v(1, 5, 0), _v(2, 9, 0), _v(3, 12, 0)]
	_stored(c, vs)
	c.invalidate()
	var due := c.select(vs, 2, 0.5)
	assert_eq(due.size(), 3, "own (free) + 2 of the others")
	assert_true(due.has(0))
	for k in due:
		c.store(_square(Vector2.ZERO), vs[k])
	assert_eq(c.select(vs, 2, 0.5), [(3 if not due.has(3) else (2 if not due.has(2) else 1))] as Array[int], "the one left over comes next update")


func test_pending_while_the_budget_left_shapes_over() -> void:
	var c := FogShapeCache.new()
	var vs: Array[FogShapeCache.Viewer] = [_v(0, 0, 0, 100.0, true), _v(1, 5, 0), _v(2, 9, 0), _v(3, 12, 0)]
	assert_true(c.pending(vs, 0.5), "nothing cast yet: every viewer is missing a shape")
	for k in c.select(vs, 2, 0.5):
		c.store(_square(vs[k].pos), vs[k])
	assert_true(c.pending(vs, 0.5), "the budget left a viewer without a shape (the picture itself did not change)")
	for k in c.select(vs, 2, 0.5):
		c.store(_square(vs[k].pos), vs[k])
	assert_false(c.pending(vs, 0.5), "all cast, nothing moved: nothing pending")
	c.invalidate()
	assert_true(c.pending(vs, 0.5), "a smoke change made every shape due")
	for i in 3:
		for k in c.select(vs, 1, 0.5):
			c.store(_square(vs[k].pos), vs[k])
	assert_false(c.pending(vs, 0.5), "drained after a few updates")
	var moved: Array[FogShapeCache.Viewer] = [_v(0, 0, 0, 100.0, true), _v(1, 5.4, 0), _v(2, 9, 0), _v(3, 12, 0)]
	assert_false(c.pending(moved, 0.5), "0.4 m < min_move_m")
	moved[1] = _v(1, 5.5, 0)
	assert_true(c.pending(moved, 0.5), "exactly min_move_m is due")


func test_lit_blockers_equal_the_sims_on_a_real_match() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	var m := Match.new(db, MatchSeats.make_setup(db, "lanes_01", 5, ["germany", "allies"]), 1, false)
	var brains: Array[MatchBot] = []
	for seat in m.state.tanks.size():
		brains.append(MatchBot.new(db, m, seat, "normal"))
	for n in 900:
		var commands: Dictionary = {}
		for b in brains:
			commands[b.seat_id] = b.command_for_tick(m)
		m.step(commands)
	var s := m.state
	var cache := FogShapeCache.new()
	var viewers: Array[FogShapeCache.Viewer] = []
	var shapes: Array[PackedVector2Array] = []
	for t in s.tanks:
		if t.team == 0 and t.alive:
			var v := V.make(t.id, t.pos, t.pivot(), Vision.own_range(s, t))
			var sh := VisionShape.viewer_shape(s, t)
			cache.store(sh, v)
			viewers.append(v)
			if sh.size() >= 3:
				shapes.append(sh)
	for u in Vision.unit_viewers(s, 0):
		var v := V.make(FogShapeCache.UNIT_KEY + u.id, u.pos, u.pos, u.def.sight_m)
		var sh := VisionShape.unit_shape(s, u)
		cache.store(sh, v)
		viewers.append(v)
		if sh.size() >= 3:
			shapes.append(sh)
	var want := VisionShape.lit_blockers(s, shapes)
	var got := cache.lit_blockers(Vision.high_polys(s), viewers)
	assert_gt(want.size(), 0, "the team lights some blockers")
	assert_eq(got, want, "the same blockers in the same order")

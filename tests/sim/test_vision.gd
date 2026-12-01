extends GutTest
## The sight rule (sim/world/vision.gd, ADR 0016): range (`vision_m`, `<=`), high obstacles block the line (wrecks do not, David 2026-12-01),
## low obstacles do not, dead viewers see nothing, the team view is a sorted union. Fixture tanks `t_med` (hull 6 x 3, pivot
## +0.5 ahead) on `m_test` with `vision.default_m` 100; heading 0 points to -z.


func after_each() -> void:
	SimTestUtil.cleanup()


## Map mutation adding obstacles (`[id, height, centre, w, d]`) and, optionally, a four-place start `a`.
func _opts(obstacles: Array = [], four_seats: bool = false, tank_mut: Callable = Callable()) -> Dictionary:
	var o: Dictionary = {"map_mut": func(m: Dictionary) -> void:
		for ob: Array in obstacles:
			(m["obstacles"] as Array).append(SimTestUtil.box(ob[0], ob[1], ob[2], ob[3], ob[4]))
		if four_seats:
			m["starts"]["a"] = [
				{"team": 0, "pos": [0, 50], "heading_deg": 0}, {"team": 0, "pos": [20, 50], "heading_deg": 0},
				{"team": 1, "pos": [0, -50], "heading_deg": 180}, {"team": 1, "pos": [20, -50], "heading_deg": 180},
			]}
	if tank_mut.is_valid():
		o["tank_mut"] = tank_mut
	return o


## Tank 0 (team 0) at the origin facing -z, tank 1 (team 1) `gap` m ahead of it facing back.
func _pair(gap: float, opts: Dictionary = {}, seats: Array = [[0, "t_med"], [1, "t_med"]]) -> Match:
	var m := SimTestUtil.new_match(opts, seats)
	SimTestUtil.place(m, 0, Vector2.ZERO, 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -gap), 180.0)
	return m


func _kill_with_wreck(m: Match, id: int) -> void:
	var t := m.state.tanks[id]
	t.alive = false
	t.hp = 0
	m.state.wrecks.append(WreckState.from_tank(t, -1))


# --- range -----------------------------------------------------------------------------------------------------

func test_sight_range_is_inclusive_at_vision_m() -> void:
	assert_eq(_pair(50.0).rules.vision_default_m, 100.0, "fixture rule: 100 m")
	assert_true(Vision.can_see(_pair(99.0).state, 0, 1), "inside")
	assert_true(Vision.can_see(_pair(100.0).state, 0, 1), "exactly at vision_m: seen")
	assert_false(Vision.can_see(_pair(100.01).state, 0, 1), "just beyond: not seen")
	assert_true(Vision.can_see(_pair(100.0).state, 1, 0), "symmetric for equal tanks")


func test_range_is_hull_centre_to_hull_centre_not_pivot() -> void:
	# the pivot sits 0.5 m ahead of the hull centre: the rule measures the hull centres
	var m := _pair(100.0)
	SimTestUtil.place(m, 1, Vector2(0, -100), 0.0)   # target turned round: its pivot is 0.5 m farther, hull centre unchanged
	assert_true(Vision.can_see(m.state, 0, 1))
	SimTestUtil.place(m, 0, Vector2(0, 0.5), 0.0)   # viewer's hull centre 100.5 m from the target
	assert_false(Vision.can_see(m.state, 0, 1))


func test_vision_m_of_a_tank_overrides_the_default() -> void:
	var opts := _opts([], false, func(id: String, t: Dictionary) -> void:
		if id == "t_heavy":
			t["vision_m"] = 150)
	var m := _pair(120.0, opts, [[0, "t_med"], [1, "t_heavy"]])
	assert_eq(m.state.tanks[1].def.vision_m, 150.0)
	assert_eq(m.state.tanks[0].def.vision_m, 100.0, "no key: the rules default")
	assert_true(Vision.can_see(m.state, 1, 0), "the long-sighted tank sees 120 m")
	assert_false(Vision.can_see(m.state, 0, 1), "the other does not see it back")
	var short := _opts([], false, func(id: String, t: Dictionary) -> void:
		if id == "t_heavy":
			t["vision_m"] = 40)
	var m2 := _pair(60.0, short, [[0, "t_med"], [1, "t_heavy"]])
	assert_false(Vision.can_see(m2.state, 1, 0), "a 40 m tank does not see 60 m")
	assert_true(Vision.can_see(m2.state, 0, 1), "but is seen from there")


func test_a_tank_does_not_see_itself_and_bad_ids_are_ignored() -> void:
	var m := _pair(50.0)
	assert_false(Vision.can_see(m.state, 0, 0))
	assert_false(Vision.can_see(m.state, 0, 7))
	assert_false(Vision.can_see(m.state, -1, 1))
	assert_eq(Vision.visible_enemies(m.state, 9), [] as Array[int])


# --- line of sight ---------------------------------------------------------------------------------------------

func test_high_obstacle_blocks_sight_and_a_low_wall_does_not() -> void:
	var high := _pair(80.0, _opts([["wall", "high", Vector2(0, -40), 30.0, 4.0]]))
	assert_false(Vision.can_see(high.state, 0, 1), "a house between them")
	var low := _pair(80.0, _opts([["wall", "low", Vector2(0, -40), 30.0, 4.0]]))
	assert_true(Vision.can_see(low.state, 0, 1), "a low wall never blocks sight")
	var aside := _pair(80.0, _opts([["wall", "high", Vector2(20, -40), 10.0, 4.0]]))
	assert_true(Vision.can_see(aside.state, 0, 1), "a house beside the line does not")


func test_one_visible_hull_corner_is_enough() -> void:
	# the target is 3 m wide (corners at x = +-1.5); the wall hides everything left of x = 0.5, so the pivot line and the
	# hull-centre line (x = 0) are blocked and only the +1.5 corners are free
	var free_corner := _pair(80.0, _opts([["wall", "high", Vector2(-4.75, -40), 10.5, 2.0]]))
	assert_true(Vision.can_see(free_corner.state, 0, 1), "a corner past the wall's edge is in sight")
	var covered := _pair(80.0, _opts([["wall", "high", Vector2(-4.25, -40), 11.5, 2.0]]))
	assert_false(Vision.can_see(covered.state, 0, 1), "wall edge past every corner: hidden")


func test_a_wreck_does_not_block_sight_but_still_blocks_a_shot_line() -> void:
	var seats := [[0, "t_med"], [1, "t_med"], [1, "t_med"]]
	var m := SimTestUtil.new_match(_opts([], true), seats)
	SimTestUtil.place(m, 0, Vector2.ZERO, 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -80), 180.0)
	SimTestUtil.place(m, 2, Vector2(0, -40), 180.0)
	assert_true(Vision.can_see(m.state, 0, 1), "nothing in between yet")
	_kill_with_wreck(m, 2)
	assert_true(Vision.can_see(m.state, 0, 1), "the wreck of tank 2 is in the way but hides nothing")
	assert_true(Vision.can_see(m.state, 1, 0), "either way")
	assert_eq(Vision.team_visible_enemies(m.state, 0), [1] as Array[int], "team sight ignores the wreck too")
	assert_true(Vision.line_clear(m.state, m.state.tanks[0], m.state.tanks[1]), "line_clear (Repair Aura) too")
	# the wreck is still an obstacle for driving (test_shells: tanks collide; shells fly through it, ADR 0043)
	assert_true(Vision.segment_blocked(Vector2.ZERO, Vector2(0, -80), [] as Array[ConvexPoly], m.state.wrecks),
			"the drive line still crosses the wreck")
	# a dead target is its wreck: seen (it knows nothing hides it), not hidden by itself
	m.state.wrecks.clear()
	_kill_with_wreck(m, 1)
	assert_true(Vision.can_see(m.state, 0, 1), "the dead tank's own wreck does not hide it")
	assert_eq(Vision.visible_enemies(m.state, 0), [] as Array[int], "visible_enemies lists living tanks only")


func test_a_dead_viewer_sees_nothing() -> void:
	var m := _pair(50.0)
	assert_true(Vision.can_see(m.state, 0, 1))
	m.state.tanks[0].alive = false
	assert_false(Vision.can_see(m.state, 0, 1))
	assert_eq(Vision.visible_enemies(m.state, 0), [] as Array[int])
	assert_false(Vision.team_sees_point(m.state, 0, Vector2(0, -10)), "a team with only dead tanks sees nothing")
	assert_eq(Vision.team_visible_enemies(m.state, 0), [] as Array[int])


func test_visible_enemies_skips_allies_and_dead_enemies() -> void:
	var m := SimTestUtil.new_match(_opts([], true), [[0, "t_med"], [0, "t_med"], [1, "t_med"], [1, "t_med"]])
	SimTestUtil.place(m, 0, Vector2(0, 0), 0.0)
	SimTestUtil.place(m, 1, Vector2(10, 0), 0.0)
	SimTestUtil.place(m, 2, Vector2(0, -50), 180.0)
	SimTestUtil.place(m, 3, Vector2(10, -50), 180.0)
	assert_eq(Vision.visible_enemies(m.state, 0), [2, 3] as Array[int], "the ally (1) is not an enemy; ids ascending")
	m.state.tanks[2].alive = false
	assert_eq(Vision.visible_enemies(m.state, 0), [3] as Array[int])


# --- team view -------------------------------------------------------------------------------------------------

func _team_match() -> Match:
	# team 0: tank 0 at (0, 0), tank 1 at (50, 0). Team 1: tank 2 at (50, -90) (only tank 1 reaches it: 90 vs 103 m),
	# tank 3 at (0, -90) (only tank 0 reaches it)
	var m := SimTestUtil.new_match(_opts([], true), [[0, "t_med"], [0, "t_med"], [1, "t_med"], [1, "t_med"]])
	SimTestUtil.place(m, 0, Vector2(0, 0), 0.0)
	SimTestUtil.place(m, 1, Vector2(50, 0), 0.0)
	SimTestUtil.place(m, 2, Vector2(50, -90), 180.0)
	SimTestUtil.place(m, 3, Vector2(0, -90), 180.0)
	return m


func test_team_view_is_the_sorted_union_of_its_tanks() -> void:
	var m := _team_match()
	assert_eq(Vision.visible_enemies(m.state, 0), [3] as Array[int], "tank 0 alone sees tank 3")
	assert_eq(Vision.visible_enemies(m.state, 1), [2] as Array[int], "tank 1 alone sees tank 2")
	assert_eq(Vision.team_visible_enemies(m.state, 0), [2, 3] as Array[int], "the team sees both, ascending")
	assert_eq(Vision.team_visible_enemies(m.state, 1), [0, 1] as Array[int], "team 1: tank 3 sees tank 0, tank 2 sees tank 1")


func test_team_view_is_deterministic_and_does_not_change_the_state() -> void:
	var m := _team_match()
	var h0 := m.state_hash()
	var first := Vision.team_visible_enemies(m.state, 0)
	for i in 5:
		assert_eq(Vision.team_visible_enemies(m.state, 0), first, "same answer on every call")
	assert_eq(m.state_hash(), h0, "a query changes nothing")
	# another seat order for the same positions gives the same set (ids ascending whatever the loop order)
	m.state.tanks[3].alive = false
	assert_eq(Vision.team_visible_enemies(m.state, 0), [2] as Array[int], "dead enemies drop out")


func test_team_sees_point_by_range_and_line() -> void:
	var m := _team_match()
	assert_true(Vision.team_sees_point(m.state, 0, Vector2(0, -100)), "exactly 100 m from tank 0")
	assert_false(Vision.team_sees_point(m.state, 0, Vector2(0, -100.5)), "beyond everybody's range")
	assert_true(Vision.team_sees_point(m.state, 0, Vector2(50, -95)), "tank 1 reaches it")
	assert_false(Vision.team_sees_point(m.state, 0, Vector2(-80, -80)), "113 m from tank 0")
	# a house in front of tank 0 hides a point from it but not from tank 1
	var house := SimTestUtil.new_match(_opts([["house", "high", Vector2(0, -20), 20.0, 4.0]], true),
		[[0, "t_med"], [0, "t_med"], [1, "t_med"], [1, "t_med"]])
	SimTestUtil.place(house, 0, Vector2(0, 0), 0.0)
	SimTestUtil.place(house, 1, Vector2(50, 0), 0.0)
	assert_true(Vision.team_sees_point(house.state, 0, Vector2(0, -60)), "tank 1 (50 m east) has a free line to (0, -60)")
	house.state.tanks[1].alive = false
	assert_false(Vision.team_sees_point(house.state, 0, Vector2(0, -60)), "with tank 1 dead only the blocked tank 0 is left")
	# a wreck hides no point
	var w := _pair(10.0)
	_kill_with_wreck(w, 1)
	assert_true(Vision.team_sees_point(w.state, 0, Vector2(0, -50)), "the wreck 10 m ahead hides nothing behind it")
	assert_true(Vision.team_sees_point(w.state, 0, Vector2(0, -5)), "a point in front of the wreck is seen")


# --- symmetry --------------------------------------------------------------------------------------------------

func test_sight_is_symmetric_around_obstacle_corners_and_a_wreck() -> void:
	# fuzz on the real duel_arena: tanks of equal vision_m dropped near random obstacle corners with random headings (and
	# turret yaws, so the pivots move); with a wreck standing about. A sees B exactly when B sees A.
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	var s := MatchSetup.new()
	s.map_id = "duel_arena"
	s.start = "headon"
	s.add_seat(0, "pz4h")
	s.add_seat(1, "m4_75")
	var m := Match.new(db, s, 1)
	var ghost := TankState.spawn(7, 1, m.state.tanks[1].def, Vector2(-40, 10), 0.7)
	ghost.alive = false
	m.state.wrecks.append(WreckState.from_tank(ghost, -1))
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261129
	var obstacles := m.state.map.obstacles
	var seen := 0
	var hidden := 0
	for i in 600:
		var pts: Array[Vector2] = []
		for k in 2:
			var ob := obstacles[rng.randi_range(0, obstacles.size() - 1)]
			var corner := ob.poly.points[rng.randi_range(0, ob.poly.points.size() - 1)]
			pts.append(corner + Vector2(rng.randf_range(-12.0, 12.0), rng.randf_range(-12.0, 12.0)))
		if i % 3 == 0:   # also pairs close to each other, past one corner
			pts[1] = pts[0] + Vector2(rng.randf_range(-60.0, 60.0), rng.randf_range(-60.0, 60.0))
		for k in 2:
			var t := m.state.tanks[k]
			t.pos = pts[k]
			t.heading = rng.randf_range(-PI, PI)
			t.turret_yaw = rng.randf_range(-PI, PI)
		var ab := Vision.can_see(m.state, 0, 1)
		var ba := Vision.can_see(m.state, 1, 0)
		assert_eq(ab, ba, "sight differs for %s / %s (headings %.2f %.2f)" % [pts[0], pts[1], m.state.tanks[0].heading, m.state.tanks[1].heading])
		if ab:
			seen += 1
		elif m.state.tanks[0].pos.distance_to(m.state.tanks[1].pos) <= 100.0:
			hidden += 1
	assert_gt(seen, 50, "the fuzz sees plenty of lines of sight (%d)" % seen)
	assert_gt(hidden, 50, "and plenty of blocked ones inside the range (%d)" % hidden)


func test_different_vision_ranges_stay_asymmetric() -> void:
	var opts := _opts([], false, func(id: String, t: Dictionary) -> void:
		if id == "t_heavy":
			t["vision_m"] = 150)
	var m := _pair(120.0, opts, [[0, "t_med"], [1, "t_heavy"]])
	assert_true(Vision.can_see(m.state, 1, 0))
	assert_false(Vision.can_see(m.state, 0, 1), "by design: the shorter-sighted tank does not see it")


# --- the box prefilter of the line tests gives what the plain ten-line test gives --------------------------------------

## The sight rule written out without any prefilter: range, then the ten lines in order against every high polygon of the map.
func _plain_can_see(state: MatchState, viewer_id: int, target_id: int) -> bool:
	var me := state.tanks[viewer_id]
	var e := state.tanks[target_id]
	if not me.alive or me.pos.distance_to(e.pos) > Vision.sight_range(state, me, e):
		return false
	var high: Array[ConvexPoly] = []
	for ob in state.map.obstacles:
		if ob.high:
			high.append(ob.poly)
	var lo := me if me.id < e.id else e
	var hi := e if me.id < e.id else me
	var none: Array[WreckState] = []
	if not Vision.segment_blocked(lo.pivot(), hi.pivot(), high, none):
		return true
	if not Vision.segment_blocked(lo.pos, hi.pos, high, none):
		return true
	for c in hi.hull_obb().corners():
		if not Vision.segment_blocked(lo.pivot(), c, high, none):
			return true
	for c in lo.hull_obb().corners():
		if not Vision.segment_blocked(c, hi.pivot(), high, none):
			return true
	return false


func test_can_see_and_the_team_view_equal_the_plain_test_among_many_obstacles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var obstacles: Array = []
	for i in 30:
		obstacles.append(["ob%d" % i, "high" if i % 4 != 0 else "low", Vector2(rng.randf_range(-45, 45), rng.randf_range(-45, 45)),
				rng.randf_range(1, 10), rng.randf_range(1, 10)])
	var m := SimTestUtil.new_match(_opts(obstacles, true), [[0, "t_med"], [0, "t_med"], [1, "t_med"], [1, "t_med"]])
	var seen_some := false
	var hidden_some := false
	for trial in 60:
		for id in 4:
			SimTestUtil.place(m, id, Vector2(rng.randf_range(-48, 48), rng.randf_range(-48, 48)), rng.randf_range(0, 360))
		var expected_team: Array[Array] = [[], []]
		for a in 4:
			for b in 4:
				if m.state.tanks[a].team == m.state.tanks[b].team:
					continue
				var plain := _plain_can_see(m.state, a, b)
				assert_eq(Vision.can_see(m.state, a, b), plain, "trial %d: %d sees %d" % [trial, a, b])
				seen_some = seen_some or plain
				hidden_some = hidden_some or (not plain and m.state.tanks[a].pos.distance_to(m.state.tanks[b].pos) < 100.0)
				if plain and not (expected_team[m.state.tanks[a].team] as Array).has(b):
					(expected_team[m.state.tanks[a].team] as Array).append(b)
		for team in 2:
			var ids: Array = expected_team[team]
			ids.sort()
			var got := Vision.team_visible_enemies(m.state, team)
			assert_eq(Array(got), ids, "trial %d team %d" % [trial, team])
	assert_true(seen_some and hidden_some, "the trials contain both seen and blocked pairs")

extends GutTest
## The area a team sees as polygons (sim/world/vision_shape.gd): it must agree with the sight rule ([method Vision.team_sees_point])
## everywhere except within TOL (= [constant VisionShape.TOLERANCE_M], 0.5 m) of a shape's edge. Fixture tanks `t_med` (hull 6 x 3,
## pivot +0.5 ahead) on `m_test` (+-100 m), `vision.default_m` 100, blind range 20 m; heading 0 points to -z.

const TOL: float = VisionShape.TOLERANCE_M


func after_each() -> void:
	SimTestUtil.cleanup()


func _opts(obstacles: Array = []) -> Dictionary:
	return {"map_mut": func(m: Dictionary) -> void:
		for ob: Array in obstacles:
			(m["obstacles"] as Array).append(SimTestUtil.box(ob[0], ob[1], ob[2], ob[3], ob[4], ob[5] if ob.size() > 5 else 0.0))}


## Tank 0 (team 0) at [param at] facing -z, tank 1 (team 1) far away at the back of the map.
func _match(obstacles: Array = [], at: Vector2 = Vector2.ZERO) -> Match:
	var m := SimTestUtil.new_match(_opts(obstacles))
	SimTestUtil.place(m, 0, at, 0.0)
	SimTestUtil.place(m, 1, Vector2(90, -90), 180.0)
	return m


static func _inside(shapes: Array[PackedVector2Array], p: Vector2) -> bool:
	for s in shapes:
		if Geometry2D.is_point_in_polygon(p, s):
			return true
	return false


static func _edge_distance(shapes: Array[PackedVector2Array], p: Vector2) -> float:
	var best := INF
	for s in shapes:
		for i in s.size():
			var q := Geometry2D.get_closest_point_to_segment(p, s[i], s[(i + 1) % s.size()])
			best = minf(best, p.distance_to(q))
	return best


## Counts the grid points (step [param step] m over +-[param half] m) where the shape and the rule disagree farther than TOL
## from every shape edge; returns {bad, checked, inside}.
func _agreement(m: Match, team: int, half: float = 110.0, step: float = 2.5, segs: int = VisionShape.DEFAULT_CIRCLE_SAMPLES,
		refine_tol: float = VisionShape.REFINE_TOL_M) -> Dictionary:
	var shapes := VisionShape.team_shapes(m.state, team, segs, refine_tol)
	var bad := 0
	var checked := 0
	var inside := 0
	var x := -half
	while x <= half:
		var z := -half
		while z <= half:
			var p := Vector2(x + 0.137, z + 0.291)   # off the grid lines of the fixture obstacles
			var shape_says := _inside(shapes, p)
			var rule_says := Vision.team_sees_point(m.state, team, p)
			inside += 1 if shape_says else 0
			if shape_says != rule_says and _edge_distance(shapes, p) > TOL:
				bad += 1
			checked += 1
			z += step
		x += step
	return {"bad": bad, "checked": checked, "inside": inside}


## Tanks 0 (-50, 0) and 1 (50, 0) of team 0, tank 2 of team 1 at (0, -80); a three-seat start.
func _three() -> Match:
	var m := SimTestUtil.new_match({"map_mut": func(d: Dictionary) -> void:
		d["starts"]["a"] = [{"team": 0, "pos": [-50, 0], "heading_deg": 0}, {"team": 0, "pos": [50, 0], "heading_deg": 0},
			{"team": 1, "pos": [0, -80], "heading_deg": 180}]}, [[0, "t_med"], [0, "t_med"], [1, "t_med"]])
	SimTestUtil.place(m, 0, Vector2(-50, 0), 0.0)
	SimTestUtil.place(m, 1, Vector2(50, 0), 0.0)
	SimTestUtil.place(m, 2, Vector2(0, -80), 180.0)
	return m


func _kill_with_wreck(m: Match, id: int) -> void:
	var t := m.state.tanks[id]
	t.alive = false
	t.hp = 0
	m.state.wrecks.append(WreckState.from_tank(t, -1))


# --- agreement with the sight rule -----------------------------------------------------------------------------

func test_open_ground_is_the_circle() -> void:
	var m := _match()
	var shapes := VisionShape.team_shapes(m.state, 0)
	assert_eq(shapes.size(), 1, "one living allied tank")
	assert_true(_inside(shapes, Vector2(0, -99)), "just inside the 100 m range")
	assert_false(_inside(shapes, Vector2(0, -101)), "just outside")
	assert_true(_inside(shapes, Vector2(70, 70)), "inside along the diagonal (99 m)")
	assert_false(_inside(shapes, Vector2(72, 72)), "outside along the diagonal (101.8 m)")
	for p in shapes[0]:
		assert_lt(absf(p.distance_to(m.state.tanks[0].pos) - 100.0), 1.0, "every point on the range circle (the pivot is 0.5 m off the centre)")
		assert_true(p.distance_to(m.state.tanks[0].pos) <= 100.0 + 1.0e-3, "never outside the range")
	var r := _agreement(m, 0)
	assert_eq(r["bad"], 0, "grid vs rule on open ground: %s" % str(r))


func test_house_casts_a_shadow_that_matches_the_rule() -> void:
	var m := _match([["house", "high", Vector2(10, -30), 10.0, 6.0, 15.0]])
	var shapes := VisionShape.team_shapes(m.state, 0)
	assert_true(_inside(shapes, Vector2(10, -20)), "in front of the house")
	assert_false(_inside(shapes, Vector2(10, -45)), "in the shadow behind the house")
	assert_false(Vision.team_sees_point(m.state, 0, Vector2(10, -45)), "and the rule agrees")
	assert_true(_inside(shapes, Vector2(-30, -45)), "beside the shadow")
	assert_false(_inside(shapes, Vector2(10, -30)), "inside the house itself is not seen")
	var r := _agreement(m, 0)
	assert_eq(r["bad"], 0, "grid vs rule with a house: %s" % str(r))
	assert_gt(r["inside"], 2000, "the shape is not empty")


## The coarse setting the fog view uses (`fog.json`: 32 rays round the circle, 0.5 m refinement): fewer points (the cast is a third cheaper),
## the rule still agrees except within TOL of an edge.
func test_coarse_rays_still_match_the_rule_within_the_tolerance() -> void:
	var m := _match([["house", "high", Vector2(10, -30), 10.0, 6.0, 15.0], ["h2", "high", Vector2(-35, 20), 8.0, 8.0, -20.0]])
	var fine := VisionShape.team_shapes(m.state, 0)
	var coarse := VisionShape.team_shapes(m.state, 0, 32, 0.5)
	assert_eq(coarse.size(), fine.size())
	var pts_fine := 0
	var pts_coarse := 0
	for i in fine.size():
		pts_fine += fine[i].size()
		pts_coarse += coarse[i].size()
	assert_lt(pts_coarse, pts_fine, "fewer points")
	var r := _agreement(m, 0, 110.0, 2.5, 32, 0.5)
	assert_eq(r["bad"], 0, "grid vs rule, coarse rays: %s" % str(r))
	assert_gt(r["inside"], 2000)
	assert_eq(VisionShape.viewer_shape(m.state, m.state.tanks[0], 32, true, 0.5), VisionShape.viewer_shape(m.state, m.state.tanks[0], 32, false, 0.5),
		"pruning is still exact with a loose tolerance")


func test_low_obstacle_casts_no_shadow() -> void:
	var m := _match([["wall", "low", Vector2(0, -30), 12.0, 1.0]])
	assert_true(_inside(VisionShape.team_shapes(m.state, 0), Vector2(0, -50)), "a low wall does not block")
	assert_eq(_agreement(m, 0)["bad"], 0)


func test_several_houses_and_an_offset_viewer_match_the_rule() -> void:
	var m := _match([["a", "high", Vector2(-20, -25), 8.0, 5.0, 30.0], ["b", "high", Vector2(25, 10), 6.0, 10.0, -10.0],
			["c", "high", Vector2(30, -50), 12.0, 4.0, 0.0], ["d", "high", Vector2(-40, 40), 9.0, 9.0, 45.0]], Vector2(3, 5))
	var r := _agreement(m, 0, 110.0, 2.0)
	assert_eq(r["bad"], 0, "grid vs rule, four houses: %s" % str(r))


func test_a_wreck_casts_no_shadow() -> void:
	var m := _match()
	SimTestUtil.place(m, 1, Vector2(0, -30), 0.0)
	_kill_with_wreck(m, 1)
	var shapes := VisionShape.team_shapes(m.state, 0)
	assert_true(_inside(shapes, Vector2(0, -20)), "in front of the wreck")
	assert_true(_inside(shapes, Vector2(0, -40)), "behind it too: wrecks cast no shadow (David 2026-12-01)")
	assert_true(Vision.team_sees_point(m.state, 0, Vector2(0, -40)), "the rule agrees")
	assert_eq(VisionShape.lit_blockers(m.state, shapes).size(), 0, "a wreck is no blocker")
	assert_eq(_agreement(m, 0)["bad"], 0)


func test_formed_smoke_cuts_the_shape() -> void:
	var m := _match()
	m.state.smokes.append(SmokeArea.make(1, 1, 1, Vector2(0, -30), 6.0, 0, 1000))
	var shapes := VisionShape.team_shapes(m.state, 0)
	assert_true(_inside(shapes, Vector2(0, -20)), "in front of the cloud")
	assert_false(_inside(shapes, Vector2(0, -50)), "behind the cloud")
	assert_false(_inside(shapes, Vector2(0, -30)), "inside it")
	assert_true(_inside(shapes, Vector2(30, -30)), "beside it")
	assert_eq(_agreement(m, 0)["bad"], 0, "smoke from outside agrees with the rule")
	var unformed := _match()
	unformed.state.smokes.append(SmokeArea.make(1, 1, 1, Vector2(0, -30), 6.0, 500, 1000))
	assert_true(_inside(VisionShape.team_shapes(unformed.state, 0), Vector2(0, -50)), "a cloud that is not formed yet blocks nothing")


# --- team, dead and blinded viewers ----------------------------------------------------------------------------

func test_team_shapes_one_per_living_tank_and_a_dead_team_has_none() -> void:
	var m := _three()
	assert_eq(VisionShape.team_shapes(m.state, 0).size(), 2)
	assert_eq(VisionShape.team_shapes(m.state, 1).size(), 1)
	assert_true(_inside(VisionShape.team_shapes(m.state, 0), Vector2(120, 0)), "the second tank's circle reaches 150 m")
	m.state.tanks[0].alive = false
	assert_eq(VisionShape.team_shapes(m.state, 0).size(), 1, "a dead tank sees nothing")
	m.state.tanks[1].alive = false
	assert_eq(VisionShape.team_shapes(m.state, 0).size(), 0)
	assert_eq(VisionShape.personal_shapes(m.state, 0).size(), 0, "a dead player with a dead team: nothing")


func test_a_dead_player_spectates_the_team_union() -> void:
	var m := _three()
	m.state.tanks[0].alive = false
	var shapes := VisionShape.personal_shapes(m.state, 0)
	assert_eq(shapes.size(), 1, "the teammate's picture")
	assert_eq(VisionShape.personal_mask(m.state, 0).z, -1.0, "no mask for a dead viewer")


func test_blinded_viewer_sees_only_its_blind_range() -> void:
	var m := _match([["house", "high", Vector2(10, -12), 6.0, 4.0]])
	var me := m.state.tanks[0]
	var open_shape := VisionShape.personal_shapes(m.state, 0)
	assert_eq(VisionShape.personal_mask(m.state, 0).z, -1.0, "not blinded: no mask")
	me.statuses.append(StatusState.make("blinded", m.state.tick, m.state.tick + 90, 2, "vision_port_shot"))
	var cap := m.state.ability_rules.blind_sight_m
	assert_eq(cap, 20.0, "fixture blind range")
	var mask := VisionShape.personal_mask(m.state, 0)
	assert_eq(mask, Vector3(me.pos.x, me.pos.y, cap))
	var shapes := VisionShape.personal_shapes(m.state, 0)
	assert_eq(shapes.size(), 1)
	for p in shapes[0]:
		assert_true(p.distance_to(me.pos) <= cap + 1.0e-3, "the own picture stays inside the blind range")
	assert_lt(Geometry2D.is_point_in_polygon(Vector2(0, -60), shapes[0]) as int, 1, "far away: not seen")
	assert_true(VisionShape.personal_contains(shapes, mask, Vector2(0, -10)))
	assert_false(VisionShape.personal_contains(shapes, mask, Vector2(0, -30)))
	assert_true(VisionShape.personal_contains(open_shape, Vector3(0, 0, -1), Vector2(0, -30)), "without the status it was seen")
	# a blinded player under a teammate's picture: the team shape stays, the circle mask cuts it
	var team := _three()
	team.state.tanks[0].statuses.append(StatusState.make("blinded", team.state.tick, team.state.tick + 90, 2, "vision_port_shot"))
	var ts := VisionShape.personal_shapes(team.state, 0)
	assert_eq(ts.size(), 2, "the team's shapes")
	var tm := VisionShape.personal_mask(team.state, 0)
	assert_false(VisionShape.personal_contains(ts, tm, Vector2(50, -30)), "the teammate's view is cut by the player's mask")
	assert_true(VisionShape.personal_contains(ts, tm, Vector2(-50, -15)))


# --- lit blockers, determinism ---------------------------------------------------------------------------------

func test_lit_blockers_are_the_houses_in_sight() -> void:
	var m := _match([["near", "high", Vector2(10, -30), 10.0, 6.0], ["far", "high", Vector2(12, -45), 6.0, 6.0],
			["away", "high", Vector2(-90, 90), 6.0, 6.0]])
	var shapes := VisionShape.team_shapes(m.state, 0)
	var lit := VisionShape.lit_blockers(m.state, shapes)
	assert_eq(lit.size(), 1, "only the near house shows a lit face: the far one is wholly in its shadow, the third is out of range")
	assert_true(lit[0].centroid.distance_to(Vector2(10, -30)) < 1.0)
	assert_eq(VisionShape.lit_blockers(m.state, [] as Array[PackedVector2Array]).size(), 0)
	assert_eq(VisionShape.grow(lit[0], 0.5).size(), lit[0].points.size())


func test_same_state_gives_identical_shapes() -> void:
	var obstacles := [["a", "high", Vector2(-20, -25), 8.0, 5.0, 30.0], ["b", "high", Vector2(25, 10), 6.0, 10.0, -10.0]]
	var a := VisionShape.team_shapes(_match(obstacles, Vector2(3, 5)).state, 0)
	var b := VisionShape.team_shapes(_match(obstacles, Vector2(3, 5)).state, 0)
	assert_eq(a.size(), b.size())
	for i in a.size():
		assert_eq(a[i], b[i], "bit-identical points")
	assert_gt(a[0].size(), 96, "obstacle corners add rays to the circle samples")


func test_pivot_inside_a_blocker_sees_nothing() -> void:
	var m := _match([["bunker", "high", Vector2.ZERO, 30.0, 30.0]])
	assert_eq(VisionShape.team_shapes(m.state, 0).size(), 0, "the rule blocks every line from inside")


func test_pruned_rays_give_the_identical_shape() -> void:
	# houses on the +-pi seam (due -x of the pivot), one right next to the pivot, one far, and a wreck
	var obstacles := [["seam", "high", Vector2(-40, 5), 6.0, 12.0, 20.0], ["seam2", "high", Vector2(-60, -3), 8.0, 4.0, 0.0],
			["near", "high", Vector2(7, 4), 4.0, 4.0, 35.0], ["far", "high", Vector2(80, -60), 10.0, 10.0, 10.0],
			["a", "high", Vector2(-20, -25), 8.0, 5.0, 30.0], ["b", "high", Vector2(25, 10), 6.0, 10.0, -10.0]]
	var m := _match(obstacles, Vector2(3, 5))
	SimTestUtil.place(m, 1, Vector2(30, -40), 0.0)
	_kill_with_wreck(m, 1)
	for t in m.state.tanks:
		if t.team == 0:
			var fast := VisionShape.viewer_shape(m.state, t, 96, true)
			var slow := VisionShape.viewer_shape(m.state, t, 96, false)
			assert_gt(fast.size(), 96, "obstacle corners add rays")
			assert_eq(fast, slow, "pruning rays by angular span changes nothing")
	var m2 := _match(obstacles, Vector2(-30, 0))   # pivot just beside the seam house
	var t2 := m2.state.tanks[0]
	assert_eq(VisionShape.viewer_shape(m2.state, t2, 96, true), VisionShape.viewer_shape(m2.state, t2, 96, false), "also close to a house")


func test_segment_entry_matches_sweep_segment_vs_poly() -> void:
	var poly := ConvexPoly.from_points(PackedVector2Array([Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]))
	var segs := [[Vector2(-5, 0), Vector2(5, 0)], [Vector2(-5, 3), Vector2(5, 3)], [Vector2(-5, 0), Vector2(-2, 0)],
			[Vector2(0, 0), Vector2(5, 0)], [Vector2(-5, 1.5), Vector2(5, 1.5)], [Vector2(-5, 1), Vector2(5, 1)],
			[Vector2(-3, -3), Vector2(3, 3)], [Vector2(-5, 0), Vector2(-1, 0)]]
	for sg: Array in segs:
		var r := Sweep.segment_vs_poly(sg[0], sg[1], poly)
		var t := VisionShape._segment_entry(sg[0], sg[1], poly)
		if r["hit"]:
			assert_eq(t, float(r["t_in"]), "same entry for %s" % str(sg))
		else:
			assert_eq(t, -1.0, "miss for %s" % str(sg))

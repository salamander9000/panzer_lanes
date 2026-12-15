extends GutTest
## The generated maps (data/maps/front_01.json, lanes_01.json, lanes_02.json, lanes_03.json, skirmish_01.json; tools/maps/gen_maps.py) on the real data: every map and
## start scenario loads, and one tank can drive every lane (both directions on some), the west / east canyon and the
## river crossings with a simple pure-pursuit follower, arriving in time and never getting stuck. The follower lives
## here (it is a test tool, not a bot).

const TANK := "m4_75"
## Look-ahead of the follower along the route (m).
const LOOK_M := 12.0
## Stuck window: the tank must move this far in this many ticks (5 m in 5 s) until it has arrived.
const STUCK_TICKS := 150
const STUCK_M := 5.0

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	var errors := _db.load_dir("res://data")
	assert_eq(errors, PackedStringArray(), "res://data must validate")


# --- every map loads -------------------------------------------------------------------------------------------

func test_every_map_and_start_loads() -> void:
	var ids := _db.map_ids()
	assert_true(ids.size() >= 3, "duel_arena, front_01 and lanes_01 exist")
	for id in ids:
		var names := _start_names(id)
		assert_false(names.is_empty(), "%s has starts" % id)
		for start in names:
			var s := MatchSetup.new()
			s.map_id = id
			s.start = start
			s.add_seat(0, "pz4g")
			s.add_seat(1, "m4_75")
			var m := Match.new(_db, s, 1)
			assert_eq(m.errors, PackedStringArray(), "%s / %s loads" % [id, start])
			if m.errors.is_empty():
				for t in m.state.tanks:
					var lo := m.state.map.bounds_min
					var hi := m.state.map.bounds_max
					assert_true(t.pos.x > lo.x and t.pos.x < hi.x and t.pos.y > lo.y and t.pos.y < hi.y,
						"%s / %s: tank %d starts inside the bounds" % [id, start, t.id])


func _start_names(id: String) -> PackedStringArray:
	var out := PackedStringArray()
	for k in (_db.map(id)["starts"] as Dictionary).keys():
		out.append(str(k))
	out.sort()
	return out


# --- front_01 lanes --------------------------------------------------------------------------------------------

func test_front_01_has_three_lanes_and_objectives() -> void:
	var m := _match("front_01", "hq", 0)
	var map := m.state.map
	assert_eq(map.lanes.size(), 3)
	assert_eq(map.water.size(), 4)
	assert_eq(map.objectives_of_kind(&"depot").size(), 6)
	assert_eq(map.objectives_of_kind(&"hq").size(), 2)
	assert_eq(map.objectives_of_kind(&"spawn").size(), 2)
	assert_eq(map.objectives_of_kind(&"repair").size(), 2)


func test_front_01_drive_lane_north() -> void:
	_drive_lane("front_01", "lane_north", false)


func test_front_01_drive_lane_centre() -> void:
	_drive_lane("front_01", "lane_centre", false)


func test_front_01_drive_lane_south() -> void:
	_drive_lane("front_01", "lane_south", false)


func test_front_01_drive_lane_north_reverse() -> void:
	_drive_lane("front_01", "lane_north", true)


func test_front_01_drive_lane_centre_reverse() -> void:
	_drive_lane("front_01", "lane_centre", true)


# --- lanes_01 --------------------------------------------------------------------------------------------------

func test_lanes_01_drive_lane_main() -> void:
	_drive_lane("lanes_01", "lane_main", false)


func test_lanes_01_drive_lane_field() -> void:
	_drive_lane("lanes_01", "lane_field", false)


func test_lanes_01_drive_lane_field_reverse() -> void:
	_drive_lane("lanes_01", "lane_field", true)


# --- lanes_02 (parallel lanes, ADR 0029 amendment 2026-12-01) ----------------------------------------------------

func test_lanes_02_passes_match_validation_and_seats_five() -> void:
	assert_eq(MatchWorld.check(_db, "lanes_02", [0, 1] as Array[int]), PackedStringArray(), "lanes_02 hosts a match")
	var s := MatchSetup.new()
	s.map_id = "lanes_02"
	s.start = "hq"
	for i in 5:
		s.add_seat(0, "pz4g")
		s.add_seat(1, "m4_75")
	assert_eq(Match.new(_db, s, 1).errors, PackedStringArray(), "lanes_02 / hq seats 5v5")


func test_lanes_02_is_point_symmetric() -> void:
	var m: Dictionary = _db.map("lanes_02")
	var by_centre: Dictionary = {}
	for o: Dictionary in m["obstacles"]:
		var c := _centre(o)
		by_centre["%d,%d" % [roundi(c.x * 10.0), roundi(c.y * 10.0)]] = o
	for o: Dictionary in m["obstacles"]:
		var c := _centre(o)
		var twin: Variant = by_centre.get("%d,%d" % [roundi(-c.x * 10.0), roundi(-c.y * 10.0)], null)
		assert_not_null(twin, "%s has a twin at (-x, -z)" % o["id"])
		if twin != null:
			assert_eq(str((twin as Dictionary)["look"]), str(o["look"]), "%s: same look" % o["id"])
	var objs: Dictionary = {}
	for o: Dictionary in m["objectives"]:
		objs["%d,%d" % [roundi(float(o["pos"][0]) * 10.0), roundi(float(o["pos"][1]) * 10.0)]] = o
	for o: Dictionary in m["objectives"]:
		var twin: Variant = objs.get("%d,%d" % [roundi(-float(o["pos"][0]) * 10.0), roundi(-float(o["pos"][1]) * 10.0)], null)
		assert_not_null(twin, "objective %s has a twin" % o["id"])
		if twin != null:
			assert_eq(str((twin as Dictionary)["kind"]), str(o["kind"]), "%s: same kind" % o["id"])


func test_lanes_02_has_two_parallel_lanes_apart_between_the_forks() -> void:
	var m := _match("lanes_02", "hq", 0)
	var lanes := m.state.map.lanes
	assert_eq(lanes.size(), 2, "two lanes")
	if lanes.size() != 2:
		return
	var a := PackedVector2Array(lanes[0].points)
	var b := PackedVector2Array(lanes[1].points)
	# both start at team 0's spawn and end at team 1's
	assert_eq(a[0], b[0], "both lanes fork out of the same spawn")
	assert_eq(a[a.size() - 1], b[b.size() - 1], "both lanes end at the same enemy spawn")
	# between the forks (|x| <= 200) every point of one lane is >= 100 m from the other lane
	for x in range(-200, 201, 10):
		var pa := _lane_at_x(a, float(x))
		var pb := _lane_at_x(b, float(x))
		assert_gte(absf(pa.y - pb.y), 100.0, "the lanes are >= 100 m apart at x = %d" % x)


func test_lanes_02_has_one_depot_per_lane_per_half() -> void:
	var m := _match("lanes_02", "hq", 0)
	var depots := m.state.map.objectives_of_kind(&"depot")
	assert_eq(depots.size(), 4, "four depots")
	var cells: Dictionary = {}
	for d in depots:
		cells["%s%s" % ["w" if d.pos.x < 0.0 else "e", "n" if d.pos.y < 0.0 else "s"]] = d.team
		assert_eq(d.team, 0 if d.pos.x < 0.0 else 1, "depot %s belongs to the half it stands on" % d.id)
	assert_eq(cells.size(), 4, "one depot in each lane half (west / east x north / south)")
	assert_eq(m.state.map.objectives_of_kind(&"hq").size(), 2, "two HQs")


## The centre z of the lanes_02 inner route at [param x] (+8 west of x -70, -8 east of x 70, linear in between).
func _inner_z(x: float) -> float:
	return clampf(-8.0 * x / 70.0, -8.0, 8.0)


func test_lanes_02_walls_hide_the_inner_route_from_both_lanes_except_at_the_openings() -> void:
	var m := _match("lanes_02", "hq", 0)
	var polys := Vision.high_polys(m.state)
	var none: Array[WreckState] = []
	for x in range(-170, 171, 10):
		var opening := absf(absf(float(x)) - 80.0) <= 5.0
		var route := Vector2(x, _inner_z(float(x)))
		for lane_z in [-60.0, 60.0]:
			var blocked := Vision.segment_blocked(Vector2(x, lane_z), route, polys, none)
			if opening:
				assert_false(blocked, "the opening at x = %d is open for sight from z %d" % [x, lane_z])
			else:
				assert_true(blocked, "the wall hides the inner route from the lane at x = %d, z %d" % [x, lane_z])
	# and a tank in the route at (-140, 8) is hidden from a tank on the north lane straight across
	assert_true(Vision.segment_blocked(Vector2(-140, -75), Vector2(-140, 8), polys, none), "hidden in the route")


func test_lanes_02_ridge_stops_a_tank_outside_the_gaps() -> void:
	var m := _match("lanes_02", "hq", 0)
	SimTestUtil.place(m, 0, Vector2(-150, -60), 180.0)
	for i in 450:
		m.step({0: TankCommand.make(1.0, 0.0, Vector2(-150, 60))})
	assert_lt(m.state.tanks[0].pos.y, -25.0, "the cliff stops a tank driving south at x = -150")


func test_lanes_02_drive_through_the_west_gap() -> void:
	_drive_route("lanes_02", [Vector2(-80, -75), Vector2(-80, 0), Vector2(-80, 75)] as Array[Vector2], "gap_w", 8.0)


func test_lanes_02_drive_through_the_east_gap() -> void:
	_drive_route("lanes_02", [Vector2(80, 75), Vector2(80, 0), Vector2(80, -75)] as Array[Vector2], "gap_e", 8.0)


func test_lanes_02_drive_the_inner_route_hq_end_to_hq_end() -> void:
	_drive_route("lanes_02", [Vector2(-232, 8), Vector2(-175, 8), Vector2(-70, 8), Vector2(0, 0), Vector2(70, -8),
		Vector2(175, -8), Vector2(232, -8)] as Array[Vector2], "inner_route", 8.0)


func test_lanes_02_drive_lane_to_route_to_other_lane() -> void:
	_drive_route("lanes_02", [Vector2(-80, -75), Vector2(-80, 8), Vector2(0, 0), Vector2(80, -8), Vector2(80, 75)] as Array[Vector2],
		"north_lane_route_south_lane", 8.0)


func test_lanes_02_waves_stay_out_of_the_inner_route() -> void:
	var s := MatchSetup.new()
	s.map_id = "lanes_02"
	s.start = "hq"
	s.match_rules = true
	s.add_seat(0, "pz4h")
	s.add_seat(1, "m4_75")
	var m := Match.new(_db, s, 1)
	assert_eq(m.errors, PackedStringArray(), "match setup")
	SimTestUtil.place(m, 0, Vector2(-290, -140), 90.0)
	SimTestUtil.place(m, 1, Vector2(290, 140), 270.0)
	var seen := 0
	var inside := 0
	for tick in 4500:   # 150 s: two waves meet and fight in both lanes
		m.step({})
		if tick % 30 != 0:
			continue
		for u in m.state.units:
			if not u.alive or u.def.kind == UnitDef.KIND_BUNKER or u.def.kind == UnitDef.KIND_HQ:
				continue
			seen += 1
			if absf(u.pos.x) < 165.0 and absf(u.pos.y - _inner_z(u.pos.x)) < 20.0:
				inside += 1
	assert_gt(seen, 0, "waves walked")
	assert_eq(inside, 0, "no wave unit entered the inner route")


func test_lanes_02_drive_lane_north() -> void:
	_drive_lane("lanes_02", "lane_north", false)


func test_lanes_02_drive_lane_south() -> void:
	_drive_lane("lanes_02", "lane_south", false)


func test_lanes_02_drive_lane_north_reverse() -> void:
	_drive_lane("lanes_02", "lane_north", true)


## The z of the polyline [param pts] at [param x] (the lanes of lanes_02 run west -> east, x increasing).
func _lane_at_x(pts: PackedVector2Array, x: float) -> Vector2:
	for i in pts.size() - 1:
		var p := pts[i]
		var q := pts[i + 1]
		if (p.x <= x and x <= q.x) and q.x > p.x:
			return p.lerp(q, (x - p.x) / (q.x - p.x))
	return pts[pts.size() - 1]


# --- lanes_03 (island chain, ADR 0055 amendment 2026-12-03) ------------------------------------------------------

## Drive routes of the round-2 road network (plan sidecar `drive_routes`, centre lines; tools/maps/lanes_03_r2.py): the cross-map road (the bowed M, z about -22 in the middle: round 3 stands a town beside it, so the old straight z = 0 line is a house) with the lane legs
## (lane -> lane), the three north-south crossings. The clear corridor is 28-32 m wide; a Tiger passes them with every margin.
const ROAD_WN_ES: Array[Vector2] = [Vector2(-271.2, -53), Vector2(-270.2, -50), Vector2(-269.1, -47), Vector2(-268.1, -44), Vector2(-267.1, -41), Vector2(-266.1, -37.9), Vector2(-265, -34.9), Vector2(-263.9, -32), Vector2(-262.6, -29.2), Vector2(-261.2, -26.5), Vector2(-259.5, -23.9), Vector2(-257.6, -21.4), Vector2(-255.6, -19), Vector2(-253.3, -16.5), Vector2(-251, -14), Vector2(-248.8, -11.8), Vector2(-246.5, -9.8), Vector2(-244, -7.9), Vector2(-241.4, -6.2), Vector2(-238.6, -4.8), Vector2(-235.8, -3.5), Vector2(-232.9, -2.5), Vector2(-229.9, -1.7), Vector2(-226.9, -1.1), Vector2(-223.8, -0.7), Vector2(-219.4, -0.4), Vector2(-215, 0), Vector2(-210, 0), Vector2(-205, -0.2), Vector2(-200, -0.4), Vector2(-195, -0.7), Vector2(-190, -1.1), Vector2(-185, -1.5), Vector2(-180, -2), Vector2(-175, -2.5), Vector2(-170, -3.1), Vector2(-165, -3.7), Vector2(-160, -4.4), Vector2(-155, -5.1), Vector2(-150, -5.8), Vector2(-145, -6.5), Vector2(-140, -7.3), Vector2(-135, -8.1), Vector2(-130, -8.9), Vector2(-125, -9.6), Vector2(-120, -10.4), Vector2(-115, -11.2), Vector2(-110, -12), Vector2(-105, -12.8), Vector2(-100, -13.5), Vector2(-95, -14.2), Vector2(-90, -15), Vector2(-85, -15.7), Vector2(-80, -16.3), Vector2(-75, -17), Vector2(-70, -17.6), Vector2(-65, -18.2), Vector2(-60, -18.7), Vector2(-55, -19.2), Vector2(-50, -19.7), Vector2(-45, -20.1), Vector2(-40, -20.5), Vector2(-35, -20.8), Vector2(-30, -21.2), Vector2(-25, -21.4), Vector2(-20, -21.6), Vector2(-15, -21.8), Vector2(-10, -21.9), Vector2(-5, -22), Vector2(0, -22), Vector2(5, -22), Vector2(10, -21.9), Vector2(15, -21.8), Vector2(20, -21.6), Vector2(25, -21.4), Vector2(30, -21.2), Vector2(35, -20.8), Vector2(40, -20.5), Vector2(45, -20.1), Vector2(50, -19.7), Vector2(55, -19.2), Vector2(60, -18.7), Vector2(65, -18.2), Vector2(70, -17.6), Vector2(75, -17), Vector2(80, -16.3), Vector2(85, -15.7), Vector2(90, -15), Vector2(95, -14.2), Vector2(100, -13.5), Vector2(105, -12.8), Vector2(110, -12), Vector2(115, -11.2), Vector2(120, -10.4), Vector2(125, -9.6), Vector2(130, -8.9), Vector2(135, -8.1), Vector2(140, -7.3), Vector2(145, -6.5), Vector2(150, -5.8), Vector2(155, -5.1), Vector2(160, -4.4), Vector2(165, -3.7), Vector2(170, -3.1), Vector2(175, -2.5), Vector2(180, -2), Vector2(185, -1.5), Vector2(190, -1.1), Vector2(195, -0.7), Vector2(200, -0.4), Vector2(205, -0.2), Vector2(210, 0), Vector2(215, 0), Vector2(219.4, 0.4), Vector2(223.8, 0.7), Vector2(226.9, 1.1), Vector2(229.9, 1.7), Vector2(232.9, 2.5), Vector2(235.8, 3.5), Vector2(238.6, 4.8), Vector2(241.4, 6.2), Vector2(244, 7.9), Vector2(246.5, 9.8), Vector2(248.8, 11.8), Vector2(251, 14), Vector2(253.3, 16.5), Vector2(255.6, 19), Vector2(257.6, 21.4), Vector2(259.5, 23.9), Vector2(261.2, 26.5), Vector2(262.6, 29.2), Vector2(263.9, 32), Vector2(265, 34.9), Vector2(266.1, 37.9), Vector2(267.1, 41), Vector2(268.1, 44), Vector2(269.1, 47), Vector2(270.2, 50), Vector2(271.2, 53)]
const ROAD_WS_EN: Array[Vector2] = [Vector2(-271.2, 53), Vector2(-270.2, 50), Vector2(-269.1, 47), Vector2(-268.1, 44), Vector2(-267.1, 41), Vector2(-266.1, 37.9), Vector2(-265, 34.9), Vector2(-263.9, 32), Vector2(-262.6, 29.2), Vector2(-261.2, 26.5), Vector2(-259.5, 23.9), Vector2(-257.6, 21.4), Vector2(-255.6, 19), Vector2(-253.3, 16.5), Vector2(-251, 14), Vector2(-248.8, 11.8), Vector2(-246.5, 9.8), Vector2(-244, 7.9), Vector2(-241.4, 6.2), Vector2(-238.6, 4.8), Vector2(-235.8, 3.5), Vector2(-232.9, 2.5), Vector2(-229.9, 1.7), Vector2(-226.9, 1.1), Vector2(-223.8, 0.7), Vector2(-219.4, 0.4), Vector2(-215, 0), Vector2(-210, 0), Vector2(-205, -0.2), Vector2(-200, -0.4), Vector2(-195, -0.7), Vector2(-190, -1.1), Vector2(-185, -1.5), Vector2(-180, -2), Vector2(-175, -2.5), Vector2(-170, -3.1), Vector2(-165, -3.7), Vector2(-160, -4.4), Vector2(-155, -5.1), Vector2(-150, -5.8), Vector2(-145, -6.5), Vector2(-140, -7.3), Vector2(-135, -8.1), Vector2(-130, -8.9), Vector2(-125, -9.6), Vector2(-120, -10.4), Vector2(-115, -11.2), Vector2(-110, -12), Vector2(-105, -12.8), Vector2(-100, -13.5), Vector2(-95, -14.2), Vector2(-90, -15), Vector2(-85, -15.7), Vector2(-80, -16.3), Vector2(-75, -17), Vector2(-70, -17.6), Vector2(-65, -18.2), Vector2(-60, -18.7), Vector2(-55, -19.2), Vector2(-50, -19.7), Vector2(-45, -20.1), Vector2(-40, -20.5), Vector2(-35, -20.8), Vector2(-30, -21.2), Vector2(-25, -21.4), Vector2(-20, -21.6), Vector2(-15, -21.8), Vector2(-10, -21.9), Vector2(-5, -22), Vector2(0, -22), Vector2(5, -22), Vector2(10, -21.9), Vector2(15, -21.8), Vector2(20, -21.6), Vector2(25, -21.4), Vector2(30, -21.2), Vector2(35, -20.8), Vector2(40, -20.5), Vector2(45, -20.1), Vector2(50, -19.7), Vector2(55, -19.2), Vector2(60, -18.7), Vector2(65, -18.2), Vector2(70, -17.6), Vector2(75, -17), Vector2(80, -16.3), Vector2(85, -15.7), Vector2(90, -15), Vector2(95, -14.2), Vector2(100, -13.5), Vector2(105, -12.8), Vector2(110, -12), Vector2(115, -11.2), Vector2(120, -10.4), Vector2(125, -9.6), Vector2(130, -8.9), Vector2(135, -8.1), Vector2(140, -7.3), Vector2(145, -6.5), Vector2(150, -5.8), Vector2(155, -5.1), Vector2(160, -4.4), Vector2(165, -3.7), Vector2(170, -3.1), Vector2(175, -2.5), Vector2(180, -2), Vector2(185, -1.5), Vector2(190, -1.1), Vector2(195, -0.7), Vector2(200, -0.4), Vector2(205, -0.2), Vector2(210, 0), Vector2(215, 0), Vector2(219.4, -0.4), Vector2(223.8, -0.7), Vector2(226.9, -1.1), Vector2(229.9, -1.7), Vector2(232.9, -2.5), Vector2(235.8, -3.5), Vector2(238.6, -4.8), Vector2(241.4, -6.2), Vector2(244, -7.9), Vector2(246.5, -9.8), Vector2(248.8, -11.8), Vector2(251, -14), Vector2(253.3, -16.5), Vector2(255.6, -19), Vector2(257.6, -21.4), Vector2(259.5, -23.9), Vector2(261.2, -26.5), Vector2(262.6, -29.2), Vector2(263.9, -32), Vector2(265, -34.9), Vector2(266.1, -37.9), Vector2(267.1, -41), Vector2(268.1, -44), Vector2(269.1, -47), Vector2(270.2, -50), Vector2(271.2, -53)]
const ROAD_X_W: Array[Vector2] = [Vector2(-72, -98.6), Vector2(-72, 98.6)]
const ROAD_X_C: Array[Vector2] = [Vector2(0, -73), Vector2(0, 73)]
const ROAD_X_E: Array[Vector2] = [Vector2(72, -98.6), Vector2(72, 98.6)]
## Islands are 10-12 m cliffs, never closer to each other than this (the generator's rule: streets >= 14 m; m).
const L3_MIN_GAP_M := 14.0


func _l3_objs(map: MapDef, kind: StringName, team: int) -> Array[ObjectiveDef]:
	var out: Array[ObjectiveDef] = []
	for o in map.objectives_of_kind(kind):
		if o.team == team:
			out.append(o)
	return out


func _l3_islands() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for o: Dictionary in _db.map("lanes_03")["obstacles"]:
		if str(o["id"]).begins_with("isl_"):
			var pts := PackedVector2Array()
			for p: Array in o["points"]:
				pts.append(Vector2(float(p[0]), float(p[1])))
			out.append(pts)
	return out


func test_lanes_03_passes_match_validation_and_seats_three_and_five() -> void:
	assert_eq(MatchWorld.check(_db, "lanes_03", [0, 1] as Array[int]), PackedStringArray(), "lanes_03 hosts a match")
	for size in [3, 5]:
		var s := MatchSetup.new()
		s.map_id = "lanes_03"
		s.start = "hq"
		for i in size:
			s.add_seat(0, "pz4g")
			s.add_seat(1, "m4_75")
		assert_eq(Match.new(_db, s, 1).errors, PackedStringArray(), "lanes_03 / hq seats %dv%d" % [size, size])


func test_lanes_03_has_two_lanes_apart_between_the_forks() -> void:
	var lanes := _match("lanes_03", "hq", 0).state.map.lanes
	assert_eq(lanes.size(), 2, "two wave lanes, no side route is a lane")
	if lanes.size() != 2:
		return
	var a := PackedVector2Array(lanes[0].points)
	var b := PackedVector2Array(lanes[1].points)
	assert_eq(a[0], b[0], "both lanes fork out of the same spawn")
	assert_eq(a[a.size() - 1], b[b.size() - 1], "both lanes end at the same enemy spawn")
	for x in range(-210, 211, 10):
		assert_gte(absf(_lane_at_x(a, float(x)).y - _lane_at_x(b, float(x)).y), 130.0, "the lanes are >= 130 m apart at x = %d" % x)


func test_lanes_03_has_one_depot_per_lane_per_half_and_only_wreck_placeholders_are_low() -> void:
	var m := _match("lanes_03", "hq", 0)
	var depots := m.state.map.objectives_of_kind(&"depot")
	assert_eq(depots.size(), 4, "four depots")
	var cells: Dictionary = {}
	for d in depots:
		cells["%s%s" % ["w" if d.pos.x < 0.0 else "e", "n" if d.pos.y < 0.0 else "s"]] = d.team
		assert_eq(d.team, 0 if d.pos.x < 0.0 else 1, "depot %s belongs to the half it stands on" % d.id)
	assert_eq(cells.size(), 4, "one depot in each lane half")
	assert_eq(m.state.map.objectives_of_kind(&"hq").size(), 2, "two HQs")
	var low := 0
	for o: Dictionary in _db.map("lanes_03")["obstacles"]:
		if str(o.get("terrain", "obstacle")) != "water" and str(o["height"]) != "high":
			if str(o["id"]).begins_with("vil_"):  # the villages' fences and hedges are low (round 2)
				assert_true(str(o["look"]) in ["fence", "hedge"], "%s: a low village piece is a fence or hedge" % o["id"])
				continue
			low += 1
			assert_eq(str(o["look"]), "tank_traps", "%s: the only other low obstacles are the wreck placeholders of the flank-track pockets (deliberate low cover, shells fly over them)" % o["id"])
			assert_true(str(o["id"]).begins_with("hulk_"), "%s: a wreck placeholder is a hulk_ piece" % o["id"])
	assert_gt(low, 0, "the flank-track pockets hold wreck placeholders")


func test_lanes_03_heal_points_are_team_owned_repair_objectives_50_m_behind_the_hq() -> void:
	var m := _match("lanes_03", "hq", 0)
	var raw: Dictionary = {}
	for o: Dictionary in _db.map("lanes_03")["objectives"]:
		raw[str(o["id"])] = o
	for team in [0, 1]:
		var tag := "w" if team == 0 else "e"
		var heals := _l3_objs(m.state.map, &"repair", team)
		assert_eq(heals.size(), 1, "team %d has one repair objective" % team)
		if heals.is_empty():
			continue
		var heal := heals[0]
		assert_eq(heal.id, "heal_" + tag, "id heal_%s" % tag)
		assert_eq(heal.label, "Heal point", "label")
		assert_eq(heal.radius_m, 20.0, "ring 20 m")
		assert_false((raw[heal.id] as Dictionary).has("heal_frac_s"), "no heal_frac_s: the heal rule comes from the team-owned repair kind")
		var hq: ObjectiveDef = _l3_objs(m.state.map, &"hq", team)[0]
		var behind := (hq.pos.x - heal.pos.x) * (1.0 if team == 0 else -1.0)
		assert_almost_eq(behind, 50.0, 5.0, "team %d: heal point 50 m (+-5) behind its HQ point" % team)
		assert_almost_eq(absf(heal.pos.y - hq.pos.y), 27.0, 5.0, "team %d: offset ~27 m to one side" % team)


func test_lanes_03_no_lane_point_outside_the_base_is_within_100_m_of_a_heal_point() -> void:
	var m := _match("lanes_03", "hq", 0)
	for team in [0, 1]:
		var heal: ObjectiveDef = _l3_objs(m.state.map, &"repair", team)[0]
		var hq: ObjectiveDef = _l3_objs(m.state.map, &"hq", team)[0]
		var nearest := INF
		for lane in m.state.map.lanes:
			for i in lane.points.size() - 1:
				var a: Vector2 = lane.points[i]
				var b: Vector2 = lane.points[i + 1]
				var steps := int(a.distance_to(b) / 2.0) + 1
				for k in steps + 1:
					var p := a.lerp(b, float(k) / float(steps))
					if p.distance_to(hq.pos) > 60.0:   # the owner's base: its bunkers cover it
						nearest = minf(nearest, p.distance_to(heal.pos))
		assert_gte(nearest, 100.0, "team %d: an enemy on a lane is >= 100 m from its heal point (howitzer reach), nearest %.1f" % [team, nearest])


## Length along [param pts] from its first point to the point nearest to [param p].
func _l3_arc_to(pts: PackedVector2Array, p: Vector2) -> float:
	var best_d := INF
	var best_s := 0.0
	var run := 0.0
	for i in pts.size() - 1:
		var a := pts[i]
		var ab := pts[i + 1] - a
		var u := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var d := (a + ab * u).distance_to(p)
		if d < best_d:
			best_d = d
			best_s = run + u * ab.length()
		run += ab.length()
	return best_s


func test_lanes_03_both_teams_have_the_same_lane_distances_within_10_percent() -> void:
	var m := _match("lanes_03", "hq", 0)
	var by_team: Dictionary = {}
	for team in [0, 1]:
		var spawn: ObjectiveDef = _l3_objs(m.state.map, &"spawn", team)[0]
		var heal: ObjectiveDef = _l3_objs(m.state.map, &"repair", team)[0]
		var depot_d: Array[float] = []
		var centre_d: Array[float] = []
		for lane in m.state.map.lanes:
			var pts := PackedVector2Array(lane.points)
			var total := 0.0
			for i in pts.size() - 1:
				total += pts[i].distance_to(pts[i + 1])
			var centre := _l3_arc_to(pts, _lane_at_x(pts, 0.0))
			centre_d.append(centre if team == 0 else total - centre)
			for d in _l3_objs(m.state.map, &"depot", team):
				if d.pos.distance_to(_lane_at_x(pts, d.pos.x)) < 1.0:
					var s := _l3_arc_to(pts, d.pos)
					depot_d.append(s if team == 0 else total - s)
		depot_d.sort()
		centre_d.sort()
		by_team[team] = {"depot": depot_d, "centre": centre_d, "heal": spawn.pos.distance_to(heal.pos)}
	for key in ["depot", "centre"]:
		var a: Array = by_team[0][key]
		var b: Array = by_team[1][key]
		assert_eq(a.size(), b.size(), "%s: same number of lane values" % key)
		for i in mini(a.size(), b.size()):
			assert_almost_eq(float(a[i]), float(b[i]), 0.1 * maxf(float(a[i]), float(b[i])), "spawn -> %s %d within 10 %%" % [key, i])
	assert_almost_eq(float(by_team[0]["heal"]), float(by_team[1]["heal"]), 0.1 * float(by_team[0]["heal"]), "spawn -> heal point within 10 %")
	assert_eq((by_team[0]["depot"] as Array).size(), 2, "two own depots per team on the lanes")


func test_lanes_03_skeleton_is_point_symmetric_and_the_inner_area_is_not() -> void:
	var m: Dictionary = _db.map("lanes_03")
	var objs: Dictionary = {}
	for o: Dictionary in m["objectives"]:
		objs["%d,%d" % [roundi(float(o["pos"][0]) * 10.0), roundi(float(o["pos"][1]) * 10.0)]] = o
	for o: Dictionary in m["objectives"]:
		var twin: Variant = objs.get("%d,%d" % [roundi(-float(o["pos"][0]) * 10.0), roundi(-float(o["pos"][1]) * 10.0)], null)
		assert_not_null(twin, "objective %s has a twin (HQ, spawn, bunkers, depots, pillboxes, heal points)" % o["id"])
		if twin != null:
			assert_eq(str((twin as Dictionary)["kind"]), str(o["kind"]), "%s: same kind" % o["id"])
			assert_eq(int((twin as Dictionary)["team"]), 1 - int(o["team"]), "%s: team swapped" % o["id"])
	var lanes: Array = m["lanes"]
	assert_eq(lanes.size(), 2)
	var south: Array = lanes[1]["points"]
	var north: Array = lanes[0]["points"]
	assert_eq(south.size(), north.size(), "a lane is the other's point mirror")
	for i in north.size():
		var q: Array = south[north.size() - 1 - i]
		assert_almost_eq(-float(north[i][0]), float(q[0]), 0.15, "lane point %d mirrored (x)" % i)
		assert_almost_eq(-float(north[i][1]), float(q[1]), 0.15, "lane point %d mirrored (z)" % i)
	# the islands (the inner area) are authored per half: not every one has a point-mirror twin
	var centres: Dictionary = {}
	for o: Dictionary in m["obstacles"]:
		if str(o["id"]).begins_with("isl_"):
			var c := _centre(o)
			centres["%d,%d" % [roundi(c.x * 10.0), roundi(c.y * 10.0)]] = true
	var untwinned := 0
	for key: String in centres.keys():
		var xz := key.split(",")
		if not centres.has("%d,%d" % [-int(xz[0]), -int(xz[1])]):
			untwinned += 1
	assert_gt(untwinned, 0, "the islands are deliberately not a point mirror")


func test_lanes_03_islands_are_a_web_with_gaps_of_at_least_14_m() -> void:
	var isl := _l3_islands()
	assert_gte(isl.size(), 8, "a few big cliff masses: the front band cliffs and the rounded cover cliffs between the road corridors (round 2: the web is gone)")
	var area := 0.0
	for poly in isl:
		area += _poly_area(poly)
	assert_gte(area, 6000.0, "the cliff masses are big, got %.0f m2" % area)
	var smallest := INF
	for i in isl.size():
		for j in range(i + 1, isl.size()):
			smallest = minf(smallest, _poly_gap(isl[i], isl[j]))
	assert_gte(smallest, L3_MIN_GAP_M - 0.2, "no gap between two islands is narrower than 14 m (smallest %.1f)" % smallest)


func _poly_area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in poly.size():
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		a += p.x * q.y - q.x * p.y
	return absf(a) / 2.0


## Gap (m) between two convex polygons that do not overlap: the smallest vertex-to-edge distance.
func _poly_gap(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var best := INF
	for pair in [[a, b], [b, a]]:
		for v: Vector2 in pair[0]:
			var other: PackedVector2Array = pair[1]
			for i in other.size():
				var e0 := other[i]
				var e1 := other[(i + 1) % other.size()]
				var ab := e1 - e0
				var u := clampf((v - e0).dot(ab) / ab.length_squared(), 0.0, 1.0)
				best = minf(best, (e0 + ab * u).distance_to(v))
	return best


func test_lanes_03_drive_lane_north() -> void:
	_drive_lane("lanes_03", "lane_north", false)


func test_lanes_03_drive_lane_south_reverse() -> void:
	_drive_lane("lanes_03", "lane_south", true)


func test_lanes_03_drive_the_cross_map_road_lane_to_lane() -> void:
	_drive_route("lanes_03", ROAD_WN_ES, "road_wn_es", 8.0)
	_drive_route("lanes_03", ROAD_WS_EN, "road_ws_en", 8.0)


func test_lanes_03_drive_the_three_north_south_crossings() -> void:
	_drive_route("lanes_03", ROAD_X_W, "road_x_w", 8.0)
	_drive_route("lanes_03", ROAD_X_C, "road_x_c", 8.0)
	_drive_route("lanes_03", ROAD_X_E, "road_x_e", 8.0)


func test_lanes_03_cliffs_stop_a_tank_that_drives_into_an_island() -> void:
	# the cliff isl_nw_c_w (x -149 .. -136, z -81.5 .. -53): driving straight into it from the south (x -144, through the field's hedge, whose trees break) stops at its edge (z -53)
	var m := _match("lanes_03", "hq", 0)
	SimTestUtil.place(m, 0, Vector2(-144.0, -25.0), 0.0)
	for i in 450:
		m.step({0: TankCommand.make(1.0, 0.0, Vector2(-144.0, -95.0))})
	assert_gt(m.state.tanks[0].pos.y, -52.8, "an island is a wall: the tank stops south of it, got z %.1f" % m.state.tanks[0].pos.y)


# --- hidden flanks ---------------------------------------------------------------------------------------------

## Waypoints through the west canyon (corridor 22 m wide, NW -> SE) from the north road's diagonal to the supply dump.
const CANYON_W: Array[Vector2] = [Vector2(-318, -158), Vector2(-292, -152), Vector2(-275, -150), Vector2(-175, -60),
	Vector2(-150, -62), Vector2(-140, -80), Vector2(-140, -95)]


func test_front_01_drive_west_canyon() -> void:
	_drive_route("front_01", CANYON_W, "canyon_w", 8.0)


func test_front_01_drive_east_canyon() -> void:
	var mirrored: Array[Vector2] = []
	for p in CANYON_W:
		mirrored.append(-p)
	_drive_route("front_01", mirrored, "canyon_e", 8.0)


func test_front_01_river_blocks_off_the_crossings() -> void:
	# driving straight east at x = 0 between the bridge and the north ford hits the water: no crossing
	var m := _match("front_01", "hq", 0)
	SimTestUtil.place(m, 0, Vector2(-60, -100), 90.0)
	for i in 600:
		m.step({0: TankCommand.make(1.0, 0.0, Vector2(100, -100))})
	assert_lt(m.state.tanks[0].pos.x, 0.0, "the river stops a tank off the fords and the bridge")


# --- skirmish_01 -----------------------------------------------------------------------------------------------

func test_skirmish_01_is_point_symmetric() -> void:
	var m: Dictionary = _db.map("skirmish_01")
	var by_centre: Dictionary = {}
	for o: Dictionary in m["obstacles"]:
		var c := _centre(o)
		by_centre["%d,%d" % [roundi(c.x * 10.0), roundi(c.y * 10.0)]] = o
	assert_gte((m["obstacles"] as Array).size(), 20, "cover enough for several flanking routes")
	for o: Dictionary in m["obstacles"]:
		var c := _centre(o)
		var twin: Variant = by_centre.get("%d,%d" % [roundi(-c.x * 10.0), roundi(-c.y * 10.0)], null)
		assert_not_null(twin, "%s has a twin at (-x, -z)" % o["id"])
		if twin != null:
			assert_eq(str((twin as Dictionary)["height"]), str(o["height"]), "%s: same height class" % o["id"])
			assert_eq(float((twin as Dictionary).get("height_m", 0.0)), float(o.get("height_m", 0.0)), "%s: same height" % o["id"])


func test_skirmish_01_places_for_five_a_side() -> void:
	var m: Dictionary = _db.map("skirmish_01")
	var b: Dictionary = m["bounds"]
	assert_eq(Vector2(b["max"][0] - b["min"][0], b["max"][1] - b["min"][1]), Vector2(180, 120), "180 x 120 m")
	for scenario in ["hq", "headon"]:
		assert_true((m["starts"] as Dictionary).has(scenario), "start %s" % scenario)
	var places: Array = [[], []]
	for e: Dictionary in m["starts"]["hq"]:
		places[int(e["team"])].append(Vector2(e["pos"][0], e["pos"][1]))
	assert_eq(places[0].size(), 5, "five places for team 0")
	assert_eq(places[1].size(), 5, "five places for team 1")
	for team in [0, 1]:
		for i in 5:
			assert_true((places[team][i].x < 0.0) == (team == 0), "team %d starts on its own side" % team)
			assert_eq(places[1 - team][i], -places[team][i], "place %d mirrors the enemy's" % i)
			for j in range(i + 1, 5):
				assert_gte(places[team][i].distance_to(places[team][j]), 8.0, "places %d / %d at least 8 m apart" % [i, j])
	var gap: float = places[1][0].distance_to(places[0][0])
	assert_between(gap, 140.0, 150.0, "the first places are 140-150 m apart")


func test_skirmish_01_has_a_high_wall_an_arcing_shell_clears() -> void:
	var low_high := 0
	for o: Dictionary in (_db.map("skirmish_01")["obstacles"] as Array):
		if str(o["height"]) == "high" and float(o["height_m"]) <= 3.0 and _centre(o).length() < 10.0:
			low_high += 1
	assert_gte(low_high, 1, "a 2-3 m high wall stands in the middle")


func test_skirmish_01_seats_five_a_side_and_a_duel() -> void:
	for start in ["hq", "headon"]:
		var s := MatchSetup.new()
		s.map_id = "skirmish_01"
		s.start = start
		for i in (5 if start == "hq" else 1):
			s.add_seat(0, "pz4g")
			s.add_seat(1, "m4_75")
		var m := Match.new(_db, s, 1)
		assert_eq(m.errors, PackedStringArray(), "skirmish_01 / %s seats the teams" % start)
		if m.errors.is_empty():
			assert_gt(m.state.tanks[0].pos.distance_to(m.state.tanks[1].pos), 120.0, "%s: the teams start apart" % start)
	# one more than the places: refused
	var over := MatchSetup.new()
	over.map_id = "skirmish_01"
	over.start = "hq"
	for i in 6:
		over.add_seat(0, "pz4g")
	over.add_seat(1, "m4_75")
	assert_false(Match.new(_db, over, 1).errors.is_empty(), "six seats do not fit five places")


func test_skirmish_01_every_place_drives_25_m_straight_ahead_without_a_jam() -> void:
	# skirmish_01 spawn clearance (playtest 2026-12-01: a house stood right in front of the spawn): holding W from any place of
	# either start scenario reaches 25 m along the heading, hull against nothing.
	var tank := "m4_75"
	for start in ["hq", "headon"]:
		var places: Array = _db.map("skirmish_01")["starts"][start]
		for e: Dictionary in places:
			var s := MatchSetup.new()
			s.map_id = "skirmish_01"
			s.start = start
			s.add_seat(0, tank)
			s.add_seat(1, tank)
			var m := Match.new(_db, s, 1)
			assert_eq(m.errors, PackedStringArray(), "skirmish_01 / %s loads" % start)
			var t := m.state.tanks[0]
			var pos := Vector2(e["pos"][0], e["pos"][1])
			var heading := float(e["heading_deg"])
			SimTestUtil.place(m, 0, pos, heading)
			SimTestUtil.place(m, 1, Vector2(0, 55), 0.0)   # the other tank far off the drive
			var fwd := Vector2(sin(deg_to_rad(heading)), -cos(deg_to_rad(heading)))
			var driven := 0.0
			for i in 30 * 12:
				m.step({0: TankCommand.make(1.0, 0.0, pos + fwd * 100.0)})
				driven = (t.pos - pos).dot(fwd)
				if driven >= 25.0:
					break
			assert_gte(driven, 25.0, "%s place %s: 25 m straight ahead (drove %.1f m)" % [start, str(pos), driven])


func _centre(o: Dictionary) -> Vector2:
	if o["kind"] == "box":
		return Vector2(o["center"][0], o["center"][1])
	var sum := Vector2.ZERO
	for p: Array in o["points"]:
		sum += Vector2(p[0], p[1])
	return sum / float((o["points"] as Array).size())


# --- helpers ---------------------------------------------------------------------------------------------------

func _match(map_id: String, start: String, team: int) -> Match:
	var s := MatchSetup.new()
	s.map_id = map_id
	s.start = start
	s.add_seat(team, TANK)
	var m := Match.new(_db, s, 1)
	assert_eq(m.errors, PackedStringArray(), "%s / %s loads with one %s seat" % [map_id, start, TANK])
	return m


func _drive_lane(map_id: String, lane_id: String, reverse: bool) -> void:
	var team := 1 if reverse else 0
	var m := _match(map_id, "hq", team)
	var lane: LaneDef = null
	for l in m.state.map.lanes:
		if l.id == lane_id:
			lane = l
	assert_not_null(lane, "%s has lane %s" % [map_id, lane_id])
	if lane == null:
		return
	var route := PackedVector2Array(lane.points)
	if reverse:
		route.reverse()
	# arrive inside the enemy spawn ring
	var spawn: ObjectiveDef = null
	for o in m.state.map.objectives_of_kind(&"spawn"):
		if o.team == 1 - team:
			spawn = o
	assert_not_null(spawn, "enemy spawn objective")
	var res := _follow(m, route, spawn.pos, spawn.radius_m)
	gut.p("%s %s%s: %s in %.1f s over %.0f m (top speed %.1f m/s)" % [map_id, lane_id, " (reverse)" if reverse else "",
		"arrived" if res["arrived"] else "FAILED", res["ticks"] / 30.0, res["length"], res["vmax"]])
	assert_false(res["stuck"], "%s %s: never stuck (stuck at tick %d, pos %s)" % [map_id, lane_id, res["ticks"], res["pos"]])
	assert_true(res["arrived"], "%s %s: reached the enemy spawn within %d ticks (ended %s)" % [map_id, lane_id,
		res["budget"], res["pos"]])


func _drive_route(map_id: String, pts: Array[Vector2], label: String, tol: float) -> void:
	var m := _match(map_id, "hq", 0)
	var route := PackedVector2Array(pts)
	SimTestUtil.place(m, 0, route[0], rad_to_deg(SimMath.heading_of(route[1] - route[0])))
	var res := _follow(m, route, route[route.size() - 1], tol)
	gut.p("%s %s: %s in %.1f s over %.0f m" % [map_id, label, "arrived" if res["arrived"] else "FAILED",
		res["ticks"] / 30.0, res["length"]])
	assert_false(res["stuck"], "%s %s: never stuck (stuck at tick %d, pos %s)" % [map_id, label, res["ticks"], res["pos"]])
	assert_true(res["arrived"], "%s %s: arrived (ended %s)" % [map_id, label, res["pos"]])


## Pure-pursuit drive of tank 0 along [param route] until it is within [param tol] of [param goal]. Returns `arrived`,
## `stuck`, `ticks` (used, or the tick it got stuck), `budget`, `length`, `vmax`, `pos`.
func _follow(m: Match, route: PackedVector2Array, goal: Vector2, tol: float) -> Dictionary:
	var cum := PackedFloat64Array([0.0])
	for i in range(1, route.size()):
		cum.append(cum[i - 1] + route[i].distance_to(route[i - 1]))
	var total: float = cum[cum.size() - 1]
	var vmax: float = float(_db.tank(TANK)["mobility"]["max_fwd_mps"])
	var budget := int(2.5 * total / vmax * 30.0)
	var t := m.state.tanks[0]
	var hist := PackedVector2Array()
	var s := 0.0
	var res := {"arrived": false, "stuck": false, "ticks": budget, "budget": budget, "length": total, "vmax": vmax,
		"pos": t.pos}
	for tick in budget:
		if t.pos.distance_to(goal) <= tol:
			res["arrived"] = true
			res["ticks"] = tick
			break
		hist.append(t.pos)
		if tick >= STUCK_TICKS and t.pos.distance_to(hist[tick - STUCK_TICKS]) < STUCK_M:
			res["stuck"] = true
			res["ticks"] = tick
			break
		s = _project(route, cum, t.pos, s)
		var target := _point_at(route, cum, minf(s + LOOK_M, total))
		var err := SimMath.angle_diff(t.heading, SimMath.heading_of(target - t.pos))
		var steer := clampf(err / deg_to_rad(30.0), -1.0, 1.0)
		var throttle := clampf(1.0 - absf(err) / deg_to_rad(70.0), 0.25, 1.0)
		m.step({0: TankCommand.make(throttle, steer, target)})
	res["pos"] = t.pos
	return res


## Arc length of the closest route point to [param p] within a window around [param s] (never goes backwards).
func _project(route: PackedVector2Array, cum: PackedFloat64Array, p: Vector2, s: float) -> float:
	var best_d := INF
	var best_s := s
	for i in range(route.size() - 1):
		if cum[i + 1] < s - 5.0 or cum[i] > s + 40.0:
			continue
		var a := route[i]
		var b := route[i + 1]
		var ab := b - a
		var u := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var d := (a + ab * u).distance_to(p)
		if d < best_d:
			best_d = d
			best_s = cum[i] + u * ab.length()
	return maxf(s, best_s)


func _point_at(route: PackedVector2Array, cum: PackedFloat64Array, s: float) -> Vector2:
	for i in range(route.size() - 1):
		if s <= cum[i + 1]:
			var len := cum[i + 1] - cum[i]
			return route[i].lerp(route[i + 1], 0.0 if len <= 0.0 else (s - cum[i]) / len)
	return route[route.size() - 1]

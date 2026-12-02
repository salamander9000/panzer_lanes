extends GutTest
## A wave vehicle pushed by a tank (ADR 0043 fixes, review round): it keeps the place it was pushed to and walks back to its path at its own
## speed (no teleport), is never pushed into an obstacle, water or out of the map, never ends inside the tank hull, and two tanks pushing
## one unit give a result that does not depend on the tank order. The tank is never moved by a unit. Real data on lanes_01 (lane_main along z = 0).

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray(), "res://data must validate")


func after_each() -> void:
	SimTestUtil.cleanup()


# --- helpers -------------------------------------------------------------------------------------------------------

func _match(tank_a: String = "pz4h", tank_b: String = "m4_75") -> Match:
	var s := MatchSetup.new()
	s.map_id = "lanes_01"
	s.start = "hq"
	s.match_rules = true
	s.add_seat(0, tank_a)
	s.add_seat(1, tank_b)
	var m := Match.new(_db, s, 1)
	assert_eq(m.errors, PackedStringArray(), "match setup")
	for u in m.state.units:
		u.reload_left_s = 1.0e9   # the structures hold their fire
	SimTestUtil.place(m, 1, Vector2(0, 140), 180.0)   # the other tank is far away from the road
	return m


## A released team-0 vehicle on lane 0 (the road) at world x, facing east, [param speed] m/s (0 = keeps its def's).
func _on_lane(m: Match, def_id: String, x: float, speed: float = 0.0) -> UnitState:
	var def: UnitDef = m.state.unit_defs[def_id]
	if speed > 0.0:
		def.speed_mps = speed
	var s := x + 245.0
	var path: LanePath = m.state.lane_paths[0][0]
	var u := UnitState.make_vehicle(m.state.next_unit_id, 0, def, path.pos_offset(s, 0.0), deg_to_rad(90.0), 0, 0, 0, 0)
	u.released = true
	u.path_s = s
	u.reload_left_s = 1.0e9
	m.state.next_unit_id += 1
	m.state.units.append(u)
	return u


func _base_of(m: Match, u: UnitState) -> Vector2:
	var path: LanePath = m.state.lane_paths[u.team][u.lane]
	return path.pos_offset(u.path_s, LanePath.slot_offset(u.slot, m.state.match_rules.fan_spacing_m) + u.lateral_m)


func _hits_tank(m: Match, u: UnitState) -> bool:
	return Collision.sat(u.hull_obb().to_poly(), m.state.tanks[0].hull_obb().to_poly())["hit"]


func _in_obstacle(m: Match, u: UnitState) -> bool:
	return not Collision.unit_hull_clear(m.state, u.hull_obb().to_poly())


func _wall(m: Match, id: String, center: Vector2, w: float, d: float) -> ObstacleDef:
	var ob := ObstacleDef.new()
	ob.id = id
	ob.high = true
	ob.height_m = 6.0
	ob.poly = Obb.make(center, 0.0, d, w).to_poly()   # w east-west, d north-south (a box's length runs along its heading, 0 = north)
	m.state.map.obstacles.append(ob)
	return ob


# --- a tank drives onto a unit -------------------------------------------------------------------------------------

func test_a_tank_driving_onto_a_unit_never_moves_and_the_unit_comes_back_without_a_jump() -> void:
	var with_unit := _match()
	var control := _match()
	SimTestUtil.place(with_unit, 0, Vector2(-70, 0), 90.0)
	SimTestUtil.place(control, 0, Vector2(-70, 0), 90.0)
	var u := _on_lane(with_unit, "sdkfz251_1", -45.0, 2.0)   # slow: the tank catches it from behind and drives on
	var cmd := {0: TankCommand.make(1.0)}
	var pushed := false
	for i in 150:
		with_unit.step(cmd)
		control.step(cmd)
		assert_eq(with_unit.state.tanks[0].pos, control.state.tanks[0].pos, "the unit never moves, slows or turns the tank (tick %d)" % i)
		# ADR 0048: a tank sitting on it for a second makes it pass through (no collision until they separate)
		assert_true(u.pass_tanks.has(0) or not _hits_tank(with_unit, u), "the unit is never inside the hull unless it passes through (tick %d)" % i)
		assert_false(_in_obstacle(with_unit, u), "nor inside an obstacle or out of the map (tick %d)" % i)
		pushed = pushed or u.displaced
	assert_true(pushed, "the tank drove onto the unit and pushed it off its path position")
	assert_true(u.displaced)
	assert_gt(u.pos.distance_to(_base_of(with_unit, u)), 1.0, "it was bulldozed a good way off")
	# the tank leaves the lane: the unit walks back at its speed, every tick a step of at most speed x dt
	SimTestUtil.place(with_unit, 0, Vector2(-100, 60), 0.0)
	var dt := with_unit.rules.dt
	var most := u.def.speed_mps * dt + 1.0e-4   # (positions are float32)
	var ticks := 0
	var last := u.pos
	var base := _base_of(with_unit, u)
	var path_s := u.path_s
	while u.displaced and ticks < 600:
		with_unit.step({})
		assert_lte(u.pos.distance_to(last), most, "no jump while it returns (tick %d)" % ticks)
		assert_eq(u.path_s, path_s, "it does not advance along the path while displaced")
		last = u.pos
		ticks += 1
	assert_false(u.displaced, "it is back on its path")
	assert_lt(ticks, 600)
	assert_eq(u.pos, base, "exactly at its path position")
	var s_before := u.path_s
	for i in 10:
		with_unit.step({})
	assert_gt(u.path_s, s_before, "and it walks on along the lane")
	assert_false(u.displaced)


func test_a_pushed_unit_is_never_pushed_into_an_obstacle() -> void:
	var m := _match()
	SimTestUtil.place(m, 0, Vector2(-70, 0), 90.0)
	var u := _on_lane(m, "sdkfz251_1", -45.0, 2.0)
	_wall(m, "pillar", Vector2(-30, 0), 2.0, 4.0)   # on the road ahead of the unit: the push east would end in it
	var cmd := {0: TankCommand.make(1.0)}
	var slid := false
	for i in 200:
		m.step(cmd)
		assert_false(_in_obstacle(m, u), "the unit is never inside the pillar (tick %d)" % i)
		slid = slid or absf(u.pos.y) > 3.0
	assert_true(slid, "it was pushed aside (sideways) instead")


func test_a_push_that_would_leave_the_map_slides_the_unit_instead() -> void:
	var m := _match()
	m.state.map.bounds_max = Vector2(-34.0, 100.0)   # the map ends 11 m east of the unit's start
	SimTestUtil.place(m, 0, Vector2(-70, 0), 90.0)
	var u := _on_lane(m, "sdkfz251_1", -45.0, 2.0)
	var cmd := {0: TankCommand.make(1.0)}
	for i in 100:
		m.step(cmd)
		assert_false(_in_obstacle(m, u), "the unit stays inside the map (tick %d)" % i)
		assert_lte(u.hull_obb().to_poly().max_pt.x, -34.0 + 1.0e-6, "its hull is inside the bounds (tick %d)" % i)


func test_unit_hull_clear_knows_obstacles_water_and_bounds() -> void:
	var m := _match()
	var def: UnitDef = m.state.unit_defs["sdkfz251_1"]
	var at := func(p: Vector2) -> ConvexPoly: return Obb.make(p, 0.0, def.length_m, def.width_m).to_poly()
	assert_true(Collision.unit_hull_clear(m.state, at.call(Vector2(-40, 0))), "open road")
	_wall(m, "w", Vector2(-40, 0), 3.0, 3.0)
	assert_false(Collision.unit_hull_clear(m.state, at.call(Vector2(-40, 0))), "inside an obstacle")
	assert_false(Collision.unit_hull_clear(m.state, at.call(Vector2(-300, 0))), "on the map edge: the hull sticks out")
	assert_false(Collision.unit_hull_clear(m.state, at.call(Vector2(-400, 0))), "outside the map")


# --- the way back is blocked --------------------------------------------------------------------------------------

## A unit displaced 6 m north of its path position, a long wall between (z 2 .. 3, x -50 .. -30).
func _behind_a_wall(m: Match) -> UnitState:
	var u := _on_lane(m, "sdkfz251_1", -40.0, 4.0)
	u.pos = Vector2(-40, 6)
	u.prev_pos = u.pos
	u.displaced = true
	_wall(m, "long_wall", Vector2(-40, 2.5), 20.0, 1.0)
	return u


func test_a_unit_that_cannot_walk_back_for_a_wall_jumps_to_its_path_position_once() -> void:
	var m := _match()
	var u := _behind_a_wall(m)
	var jumps := 0
	var last := u.pos
	for i in 120:
		m.step({})
		assert_false(_in_obstacle(m, u), "never inside the wall (tick %d)" % i)
		if u.pos.distance_to(last) > u.def.speed_mps * m.rules.dt + 1.0e-4:
			jumps += 1
		last = u.pos
	assert_eq(jumps, 1, "one jump, when the wall stops it")
	assert_false(u.displaced)
	assert_lt(absf(u.pos.y), 1.0, "back on the road (and walking on along it)")


func test_a_unit_waits_rather_than_jumping_into_a_tank_on_its_path_position() -> void:
	var m := _match()
	var u := _behind_a_wall(m)
	SimTestUtil.place(m, 0, Vector2(-40, 0), 90.0)   # a tank stands on the path position
	for i in 120:
		m.step({})
		assert_false(_hits_tank(m, u), "never inside the hull (tick %d)" % i)
	assert_true(u.displaced, "it still waits behind the wall")


# --- two tanks, one unit -------------------------------------------------------------------------------------------

func test_a_unit_squeezed_between_two_tanks_ends_where_it_does_whichever_tank_has_the_lower_id() -> void:
	# the tanks overlap the unit by 1.0 m on one side and 0.5 m on the other (no place between them fits it): the old one-tank-after-the-other
	# push made the result depend on which tank came first; the pushes of a pass are added and applied once
	var finals: Array[Vector2] = []
	for swapped in [false, true]:
		var m := _match("pz4h", "pz4h")
		var u := _on_lane(m, "sdkfz251_1", -100.0)
		u.def.speed_mps = 0.0   # stands still: only the push moves it
		var hull := 0.5 * (u.def.length_m + m.state.tanks[0].def.hull_length_m)
		var west := u.pos + Vector2(-(hull - 1.0), 0.0)   # 1.0 m of overlap
		var east := u.pos + Vector2(hull - 0.5, 0.0)      # 0.5 m of overlap
		SimTestUtil.place(m, 0, east if swapped else west, 90.0)
		SimTestUtil.place(m, 1, west if swapped else east, 90.0)
		m.step({})
		finals.append(u.pos)
		assert_lt(absf(u.pos.x + 100.0), 1.0, "not flung out of the gap")
	assert_eq(finals[0], finals[1], "the same place with the tank ids swapped")


func test_a_unit_overlapping_one_tank_takes_the_whole_separation_in_one_tick() -> void:
	var m := _match()
	var u := _on_lane(m, "sdkfz251_1", -100.0)
	u.def.speed_mps = 0.0
	var hull := 0.5 * (u.def.length_m + m.state.tanks[0].def.hull_length_m)
	SimTestUtil.place(m, 0, u.pos + Vector2(-(hull - 1.0), 0.0), 90.0)
	m.step({})
	assert_false(_hits_tank(m, u), "pushed clear")
	assert_almost_eq(u.pos.x, -99.0, 0.001, "by the overlap (1.0 m), along the minimum-translation axis")
	assert_true(u.displaced)

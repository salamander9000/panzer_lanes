extends GutTest
## A tank never blocks a lane (ADR 0048): wave vehicles steer round a tank (own or enemy) where there is room and pass through it when a tank has
## held their step up for `pass_through_after_s`; a tank is never moved by a unit; walls still stop them; same seed, same state hash.
## Real data on lanes_01 (lane_main along z = 0, team 0 walks east).

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray(), "res://data must validate")


func after_each() -> void:
	SimTestUtil.cleanup()


# --- helpers -------------------------------------------------------------------------------------------------------

## A match with the unit defs unarmed (nobody stops to fire: only the path decides) and the structures holding their fire. The tank of team 0 stands at
## [param tank0] (a tank of team 0 = an own tank of the team-0 units), the one of team 1 at [param tank1]; both face east.
func _match(tank0: Vector2, tank1: Vector2, seed_: int = 1) -> Match:
	var s := MatchSetup.new()
	s.map_id = "lanes_01"
	s.start = "hq"
	s.match_rules = true
	s.add_seat(0, "pz4h")
	s.add_seat(1, "m4_75")
	var m := Match.new(_db, s, seed_)
	assert_eq(m.errors, PackedStringArray(), "match setup")
	for u in m.state.units:
		u.reload_left_s = 1.0e9
	for id: String in m.state.unit_defs:
		(m.state.unit_defs[id] as UnitDef).gun = null
	SimTestUtil.place(m, 0, tank0, 90.0)
	SimTestUtil.place(m, 1, tank1, 90.0)
	return m


## A released team-0 vehicle in lane column [param slot] of lane 0 at world x (facing east), walking [param speed] m/s.
func _on_lane(m: Match, x: float, slot: int = 0, speed: float = 7.5) -> UnitState:
	var def: UnitDef = m.state.unit_defs["sdkfz251_1"]
	def.speed_mps = speed
	var s := x + 245.0
	var path: LanePath = m.state.lane_paths[0][0]
	var u := UnitState.make_vehicle(m.state.next_unit_id, 0, def, path.pos_offset(s, LanePath.slot_offset(slot, m.state.match_rules.fan_spacing_m)),
			deg_to_rad(90.0), 0, 0, 0, slot)
	u.released = true
	u.path_s = s
	m.state.next_unit_id += 1
	m.state.units.append(u)
	return u


func _hits(m: Match, u: UnitState, tank: int) -> bool:
	return Collision.sat(u.hull_obb().to_poly(), m.state.tanks[tank].hull_obb().to_poly())["hit"]


func _wall(m: Match, id: String, center: Vector2, w: float, d: float) -> void:
	var ob := ObstacleDef.new()
	ob.id = id
	ob.high = true
	ob.height_m = 6.0
	ob.poly = Obb.make(center, 0.0, d, w).to_poly()   # w east-west, d north-south
	m.state.map.obstacles.append(ob)


## Steps [param m] up to [param ticks] ticks until every unit of [param units] is east of [param x]; returns the tick it took (or -1).
func _run_until_past(m: Match, units: Array[UnitState], x: float, ticks: int) -> int:
	for i in ticks:
		m.step({})
		var all_past := true
		for u in units:
			if u.pos.x <= x:
				all_past = false
		if all_past:
			return i + 1
	return -1


# --- steering round a tank -----------------------------------------------------------------------------------------

func test_a_wave_steers_round_a_tank_parked_on_the_lane_without_touching_it() -> void:
	var m := _match(Vector2(-60, 0), Vector2(0, 140))
	var tank := m.state.tanks[0]
	var start := tank.pos
	var units: Array[UnitState] = []
	for k in 4:   # a wave: three columns side by side, one more behind the first
		units.append(_on_lane(m, -100.0 - 15.0 * float(k / 3), k % 3))
	var steered := false
	var done := -1
	for i in 900:
		m.step({})
		for u in units:
			assert_false(_hits(m, u, 0), "unit %d never enters the tank (tick %d)" % [u.id, i])
			assert_true(u.pass_tanks.is_empty(), "there is room: nobody needs to pass through (tick %d)" % i)
			steered = steered or absf(u.lateral_m) > 1.0
		if units.all(func(u: UnitState) -> bool: return u.pos.x > -40.0):
			done = i + 1
			break
	assert_true(steered, "the column on the lane line swerved")
	assert_gt(done, 0, "the whole wave got past the tank within 30 s")
	assert_lt(done, 600, "in good time (20 s for 60 m)")
	assert_eq(tank.pos, start, "the tank was never moved")
	for u in units:
		assert_almost_eq(u.lateral_m, 0.0, 0.01, "and went back onto its column (unit %d)" % u.id)


func test_a_wave_steers_round_an_enemy_tank_too_and_the_tank_stays_put() -> void:
	var m := _match(Vector2(0, 140), Vector2(-60, 0))
	var tank := m.state.tanks[1]
	var start := tank.pos
	var units: Array[UnitState] = []
	for k in 3:
		units.append(_on_lane(m, -100.0, k))
	var done := _run_until_past(m, units, -40.0, 900)
	assert_gt(done, 0, "unarmed units on an enemy tank's lane get past it (not stuck)")
	assert_eq(tank.pos, start, "the enemy tank was never moved")
	assert_eq(tank.heading, deg_to_rad(90.0))
	for u in units:
		assert_true(u.pass_tanks.is_empty())


# --- no room: pass through after the hold time ---------------------------------------------------------------------

func test_a_tank_in_a_narrow_gap_is_passed_through_after_the_hold_time() -> void:
	var m := _match(Vector2(-60, 0), Vector2(0, 140))
	_wall(m, "wall_n", Vector2(-60, 3.9), 70.0, 4.0)   # the gap between the walls is 3.8 m: the tank (3 m) fills it, a unit (2.2 m) cannot go round
	_wall(m, "wall_s", Vector2(-60, -3.9), 70.0, 4.0)
	var tank := m.state.tanks[0]
	var start := tank.pos
	var a := _on_lane(m, -85.0)
	var b := _on_lane(m, -100.0)   # a follow gap behind
	var pass_ticks := m.state.match_rules.pass_through_ticks
	assert_eq(pass_ticks, 30, "1 s at 30 Hz")
	var held_since := -1
	var passed_at := -1
	for i in 900:
		m.step({})
		if held_since < 0 and a.held_ticks > 0:
			held_since = i
		if passed_at < 0 and not a.pass_tanks.is_empty():
			passed_at = i
		if a.pos.x > -40.0 and b.pos.x > -40.0:
			break
	assert_gt(held_since, 0, "a was held up at the tank")
	assert_gt(passed_at, held_since + pass_ticks - 3, "it started passing after the hold time ...")
	assert_lt(passed_at, held_since + pass_ticks + 3, "... and not much later")
	assert_gt(a.pos.x, -40.0, "unit a got through the tank")
	assert_gt(b.pos.x, -40.0, "and so did the one behind it")
	assert_eq(tank.pos, start, "the tank was never moved")
	assert_eq(tank.speed, 0.0)
	assert_true(a.pass_tanks.is_empty() and b.pass_tanks.is_empty(), "passing ended once the footprints were apart")
	assert_eq(a.held_ticks, 0)


func test_a_unit_that_passed_a_tank_collides_with_it_again_once_they_separated() -> void:
	var m := _match(Vector2(-60, 0), Vector2(0, 140))
	_wall(m, "wall_n", Vector2(-60, 3.9), 70.0, 4.0)
	_wall(m, "wall_s", Vector2(-60, -3.9), 70.0, 4.0)
	var u := _on_lane(m, -85.0)
	assert_gt(_run_until_past(m, [u], -40.0, 900), 0)
	for i in 5:
		m.step({})
	# the same tank drives onto the unit from behind: it is a normal collision again (the unit yields, the tank is not moved by it)
	var tank := m.state.tanks[0]
	SimTestUtil.place(m, 0, u.pos + Vector2(-5.0, 0.0), 90.0)
	var at := tank.pos
	m.step({})
	assert_false(_hits(m, u, 0), "pushed out of the hull as before")
	assert_eq(tank.pos, at, "the tank is still never pushed by a unit")


func test_an_enemy_tank_in_a_narrow_gap_is_passed_through_too() -> void:
	var m := _match(Vector2(0, 140), Vector2(-60, 0))
	_wall(m, "wall_n", Vector2(-60, 3.9), 70.0, 4.0)
	_wall(m, "wall_s", Vector2(-60, -3.9), 70.0, 4.0)
	var tank := m.state.tanks[1]
	var start := tank.pos
	var u := _on_lane(m, -85.0)
	var t := _run_until_past(m, [u], -40.0, 900)
	assert_gt(t, 0, "an unarmed unit is not stuck behind an enemy tank")
	assert_gt(t, 30, "it had to wait the hold time")
	assert_eq(tank.pos, start, "the tank was never moved")


func test_a_unit_in_a_walled_gap_never_steers_into_the_walls() -> void:
	var m := _match(Vector2(-60, 0), Vector2(0, 140))
	_wall(m, "wall_n", Vector2(-60, 3.9), 70.0, 4.0)
	_wall(m, "wall_s", Vector2(-60, -3.9), 70.0, 4.0)
	var u := _on_lane(m, -85.0)
	for i in 900:
		m.step({})
		assert_true(u.lateral_m == 0.0, "no steering into a wall (tick %d)" % i)
		if u.pos.x > -40.0:
			break
	assert_lt(absf(u.pos.y), 1.0, "it stayed in the gap the whole way")


# --- the hold definition -------------------------------------------------------------------------------------------

func test_the_hold_counter_restarts_when_the_tank_lets_go() -> void:
	var m := _match(Vector2(-60, 0), Vector2(0, 140))
	_wall(m, "wall_n", Vector2(-60, 3.9), 70.0, 4.0)
	_wall(m, "wall_s", Vector2(-60, -3.9), 70.0, 4.0)
	var u := _on_lane(m, -85.0)
	var ticks := 0
	while u.held_ticks < 10 and ticks < 600:
		m.step({})
		ticks += 1
	assert_eq(u.held_ticks, 10, "held up for 10 ticks")
	SimTestUtil.place(m, 0, Vector2(-60, 60), 90.0)   # the tank drives off the road
	m.step({})
	assert_eq(u.held_ticks, 0, "free again: the count starts from zero")
	assert_true(u.pass_tanks.is_empty())


# --- determinism ----------------------------------------------------------------------------------------------------

func _run_hash(seed_: int) -> int:
	var m := _match(Vector2(-60, 0), Vector2(-20, 0), seed_)
	_wall(m, "wall_n", Vector2(-20, 3.9), 30.0, 4.0)
	_wall(m, "wall_s", Vector2(-20, -3.9), 30.0, 4.0)
	for k in 5:
		_on_lane(m, -110.0 - 8.0 * float(k / 3), k % 3)
	for i in 600:
		m.step({})
	return m.state_hash()


func test_same_seed_same_hash_with_tanks_in_the_way() -> void:
	assert_eq(_run_hash(7), _run_hash(7), "steering and passing through are deterministic")


# --- real waves ----------------------------------------------------------------------------------------------------

func test_real_waves_in_both_directions_flow_past_a_tank_parked_on_the_road() -> void:
	# the regular waves of both teams (no weapons, so nobody stops to fight) with a tank of team 0 standing in the middle of lane_main:
	# nobody is stuck at it, units of both teams get past, the tank is never moved
	var m := _match(Vector2(-60, 0), Vector2(0, 140))
	m.state.tanks[1].alive = false
	var tank := m.state.tanks[0]
	var start := tank.pos
	var longest_hold := 0
	var west_of := 0
	var east_of := 0
	for i in 3000:
		m.step({})
		for u in m.state.units:
			if u.is_active() and not u.is_structure():
				longest_hold = maxi(longest_hold, u.held_ticks)
				if u.lane == 0 and u.team == 0 and u.pos.x > -40.0:
					east_of += 1
				if u.lane == 0 and u.team == 1 and u.pos.x < -80.0:
					west_of += 1
	assert_eq(tank.pos, start, "the tank was never moved")
	assert_lt(longest_hold, m.state.match_rules.pass_through_ticks, "no unit was held up for the full hold time on an open road (it steered round)")
	assert_gt(east_of, 0, "team 0 vehicles got past the tank")
	assert_gt(west_of, 0, "and team 1 vehicles came the other way past it")

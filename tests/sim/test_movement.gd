extends GutTest
## Movement: acceleration, coasting, braking, turn rates, reverse steering (both settings), command handling.
## Test tank: 10 m/s, accel 5 (60 ticks to top speed), brake 10, turn 60 / 30 deg/s standing / moving, reverse 4 m/s.


func after_each() -> void:
	SimTestUtil.cleanup()


func _m(opts: Dictionary = {}) -> Match:
	var m := SimTestUtil.new_match(opts)
	SimTestUtil.place(m, 0, Vector2(0, 0), 0.0)
	SimTestUtil.place(m, 1, Vector2(80, 80), 0.0)   # out of the way
	return m


func test_accelerates_to_max_speed_in_the_expected_ticks() -> void:
	var m := _m()
	var cmd := TankCommand.make(1.0)
	m.step({0: cmd})
	assert_almost_eq(m.state.tanks[0].speed, 5.0 / 30.0, 1e-9, "accel x dt after one tick")
	var ticks := 1
	while m.state.tanks[0].speed < 10.0 and ticks < 200:
		m.step({0: cmd})
		ticks += 1
	assert_between(ticks, 60, 61, "10 m/s at 5 m/s2 = 2 s = 60 ticks")
	assert_eq(m.state.tanks[0].speed, 10.0, "never above max_fwd")
	m.step({0: cmd})
	assert_eq(m.state.tanks[0].speed, 10.0)


func test_partial_throttle_targets_a_fraction() -> void:
	var m := _m()
	for i in 100:
		m.step({0: TankCommand.make(0.5)})
	assert_eq(m.state.tanks[0].speed, 5.0)


func test_position_integrates_along_the_heading() -> void:
	var m := _m()
	SimTestUtil.place(m, 0, Vector2(0, 0), 90.0)   # east
	for i in 30:
		m.step({0: TankCommand.make(1.0)})
	var t := m.state.tanks[0]
	assert_gt(t.pos.x, 0.0, "heading 90 moves +x")
	assert_almost_eq(t.pos.y, 0.0, 1e-3)
	var m2 := _m()
	for i in 30:
		m2.step({0: TankCommand.make(1.0)})
	assert_lt(m2.state.tanks[0].pos.y, 0.0, "heading 0 moves -z (north)")
	assert_almost_eq(m2.state.tanks[0].pos.x, 0.0, 1e-3)


func test_coasting_brakes_to_zero_and_never_reverses() -> void:
	var m := _m()
	m.state.tanks[0].speed = 10.0
	m.step({0: TankCommand.make(0.0)})
	assert_almost_eq(m.state.tanks[0].speed, 10.0 - 10.0 / 30.0, 1e-9, "brake rate")
	for i in 40:
		m.step({0: TankCommand.make(0.0)})
	assert_eq(m.state.tanks[0].speed, 0.0, "10 m/s at 10 m/s2 = 1 s = 30 ticks")


func test_reverse_speed_and_braking_before_reversing() -> void:
	var m := _m()
	m.state.tanks[0].speed = 5.0
	m.step({0: TankCommand.make(-1.0)})
	assert_almost_eq(m.state.tanks[0].speed, 5.0 - 10.0 / 30.0, 1e-9, "slowing down uses brake, not accel")
	m.state.tanks[0].speed = 0.0
	m.step({0: TankCommand.make(-1.0)})
	assert_almost_eq(m.state.tanks[0].speed, -5.0 / 30.0, 1e-9, "from standstill reversing uses accel")
	for i in 100:
		m.step({0: TankCommand.make(-1.0)})
	assert_eq(m.state.tanks[0].speed, -4.0, "max_rev_mps")
	assert_gt(m.state.tanks[0].pos.y, 0.0, "backing up moves south")


func test_standing_vs_moving_turn_rate() -> void:
	var m := _m()
	m.step({0: TankCommand.make(0.0, 1.0)})
	assert_almost_eq(rad_to_deg(m.state.tanks[0].heading), 2.0, 1e-6, "standing 60 deg/s = 2 deg per tick")
	m.state.tanks[0].heading = 0.0
	m.state.tanks[0].speed = 10.0
	m.step({0: TankCommand.make(1.0, 1.0)})
	assert_almost_eq(rad_to_deg(m.state.tanks[0].heading), 1.0, 1e-6, "moving 30 deg/s = 1 deg per tick")


func test_standing_speed_threshold_comes_from_data() -> void:
	var m := _m({"sim_mut": func(d: Dictionary) -> void: d["movement"]["standing_speed_mps"] = 1.0})
	m.state.tanks[0].speed = 0.5
	m.step({0: TankCommand.make(1.0, 1.0)})   # speed 0.67 < 1.0: still the standing rate (2 deg per tick)
	assert_almost_eq(rad_to_deg(m.state.tanks[0].heading), 2.0, 1e-6)
	var m2 := _m({"sim_mut": func(d: Dictionary) -> void: d["movement"]["standing_speed_mps"] = 0.1})
	m2.state.tanks[0].speed = 0.5
	m2.step({0: TankCommand.make(1.0, 1.0)})
	assert_almost_eq(rad_to_deg(m2.state.tanks[0].heading), 1.0, 1e-6, "above the threshold: moving rate")


func test_steer_right_turns_clockwise() -> void:
	var m := _m()
	m.step({0: TankCommand.make(0.0, 1.0)})
	assert_gt(SimMath.dir(m.state.tanks[0].heading).x, 0.0, "steer +1 turns from north towards east")
	m.step({0: TankCommand.make(0.0, -1.0)})
	m.step({0: TankCommand.make(0.0, -1.0)})
	assert_lt(m.state.tanks[0].heading, 0.0, "steer -1 turns left (heading decreases)")


func test_reverse_steering_inverted_true() -> void:
	var m := _m({"tank_mut": func(_id: String, d: Dictionary) -> void: d["mobility"]["reverse_steer_inverted"] = true})
	m.state.tanks[0].speed = -2.0
	m.step({0: TankCommand.make(-1.0, 1.0)})
	assert_lt(m.state.tanks[0].heading, 0.0, "car-like: steer right while reversing turns the hull anticlockwise")
	assert_almost_eq(rad_to_deg(m.state.tanks[0].heading), -1.0, 1e-6, "moving rate")


func test_reverse_steering_inverted_false() -> void:
	var m := _m({"tank_mut": func(_id: String, d: Dictionary) -> void: d["mobility"]["reverse_steer_inverted"] = false})
	m.state.tanks[0].speed = -2.0
	m.step({0: TankCommand.make(-1.0, 1.0)})
	assert_gt(m.state.tanks[0].heading, 0.0, "not inverted: steer right turns clockwise even in reverse")


func test_reverse_steering_default_comes_from_rules() -> void:
	var m := _m({"sim_mut": func(d: Dictionary) -> void: d["reverse_steer_inverted_default"] = true})
	m.state.tanks[0].speed = -2.0
	m.step({0: TankCommand.make(-1.0, 1.0)})
	assert_lt(m.state.tanks[0].heading, 0.0, "tank without its own setting uses reverse_steer_inverted_default")
	var m2 := _m()   # fixture default is false
	m2.state.tanks[0].speed = -2.0
	m2.step({0: TankCommand.make(-1.0, 1.0)})
	assert_gt(m2.state.tanks[0].heading, 0.0)


func test_forward_steering_never_inverted() -> void:
	var m := _m({"tank_mut": func(_id: String, d: Dictionary) -> void: d["mobility"]["reverse_steer_inverted"] = true})
	m.state.tanks[0].speed = 2.0
	m.step({0: TankCommand.make(1.0, 1.0)})
	assert_gt(m.state.tanks[0].heading, 0.0)


func test_missing_command_keeps_throttle_and_steer() -> void:
	var m := _m()
	m.step({0: TankCommand.make(1.0, 1.0)})
	var s1 := m.state.tanks[0].speed
	var h1 := m.state.tanks[0].heading
	m.step({})
	assert_gt(m.state.tanks[0].speed, s1, "still accelerating without a new command")
	assert_gt(m.state.tanks[0].heading, h1, "still steering")


func test_commands_are_clamped() -> void:
	var m := _m()
	m.step({0: TankCommand.make(5.0, -9.0)})
	assert_almost_eq(m.state.tanks[0].speed, 5.0 / 30.0, 1e-9, "throttle clamped to 1")
	assert_almost_eq(rad_to_deg(m.state.tanks[0].heading), -1.0, 1e-6, "steer clamped to -1 (moving rate 1 deg per tick)")


func test_prev_values_are_stored_for_interpolation() -> void:
	var m := _m()
	m.state.tanks[0].speed = 3.0
	var before := m.state.tanks[0].pos
	m.step({0: TankCommand.make(1.0)})
	assert_eq(m.state.tanks[0].prev_pos, before)
	assert_ne(m.state.tanks[0].pos, before)
	assert_eq(m.state.tick, 1)


func test_dead_tank_ignores_commands() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	t.alive = false
	t.hp = 0
	m.step({0: TankCommand.make(1.0, 1.0, Vector2(0, -50), true)})
	assert_eq(t.speed, 0.0)
	assert_eq(t.pos, Vector2(0, 0))
	assert_eq(m.state.shells.size(), 0, "a dead tank does not fire")

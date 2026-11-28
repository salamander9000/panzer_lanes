extends GutTest
## MatchSetup.reverse_steer_inverted_override: -1 keeps the data, 0 / 1 force reverse steering for every seat.


func after_each() -> void:
	SimTestUtil.cleanup()


## Match on the test map with the override set; `tank_inverted` (null = leave the key out) is the data value.
func _match(override: int, tank_inverted: Variant = null) -> Match:
	var db := SimTestUtil.new_db({"tank_mut": func(_id: String, d: Dictionary) -> void:
		if tank_inverted != null:
			d["mobility"]["reverse_steer_inverted"] = tank_inverted})
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.add_seat(0, "t_med")
	setup.add_seat(1, "t_med")
	setup.reverse_steer_inverted_override = override
	var m := Match.new(db, setup, 1)
	SimTestUtil.place(m, 0, Vector2(0, 0), 0.0)
	SimTestUtil.place(m, 1, Vector2(80, 80), 0.0)
	return m


## Heading after one tick of reversing at speed with steer +1.
func _reverse_heading(m: Match) -> float:
	m.state.tanks[0].speed = -2.0
	m.step({0: TankCommand.make(-1.0, 1.0)})
	return m.state.tanks[0].heading


func test_default_override_leaves_the_data_alone() -> void:
	var setup := MatchSetup.new()
	assert_eq(setup.reverse_steer_inverted_override, -1, "default = use the data")
	assert_gt(_reverse_heading(_match(-1)), 0.0, "fixture default (not inverted): steer right turns clockwise")
	assert_lt(_reverse_heading(_match(-1, true)), 0.0, "tank data says inverted: stays inverted")
	assert_gt(_reverse_heading(_match(-1, false)), 0.0, "tank data says not inverted: stays")


func test_override_one_inverts_every_tank() -> void:
	var m := _match(1)
	assert_lt(_reverse_heading(m), 0.0, "override 1: steer right while reversing turns anticlockwise")
	assert_true(m.defs[0].reverse_steer_inverted and m.defs[1].reverse_steer_inverted, "both seats")


func test_override_zero_beats_tank_data() -> void:
	assert_gt(_reverse_heading(_match(0, true)), 0.0, "override 0 turns the tank's own inverted setting off")


func test_override_does_not_touch_forward_steering() -> void:
	var m := _match(1)
	m.state.tanks[0].speed = 2.0
	m.step({0: TankCommand.make(1.0, 1.0)})
	assert_gt(m.state.tanks[0].heading, 0.0)


func test_override_is_part_of_the_setup_same_setup_same_result() -> void:
	var a := _match(1)
	var b := _match(1)
	for i in 30:
		a.step({0: TankCommand.make(-1.0, 0.5)})
		b.step({0: TankCommand.make(-1.0, 0.5)})
	assert_eq(a.state_hash(), b.state_hash())
	var c := _match(0)
	for i in 30:
		c.step({0: TankCommand.make(-1.0, 0.5)})
	assert_ne(a.state_hash(), c.state_hash(), "the override changes the outcome")


func test_override_out_of_range_is_a_setup_error() -> void:
	var db := SimTestUtil.new_db()
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.add_seat(0, "t_med")
	setup.add_seat(1, "t_med")
	setup.reverse_steer_inverted_override = 2
	assert_false(Match.check_setup(db, setup).is_empty())
	setup.reverse_steer_inverted_override = -2
	assert_false(Match.check_setup(db, setup).is_empty())

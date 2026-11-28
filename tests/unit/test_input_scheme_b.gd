extends GutTest
## SchemeB: screen-relative WASD -> (throttle, steer).

var _tune: Dictionary = {"deadband_deg": 4.0, "full_steer_deg": 30.0, "slow_start_deg": 35.0, "stop_deg": 100.0,
	"min_throttle": 0.0}


func _map(dir: Vector2, heading_deg: float, speed: float = 5.0, inverted: bool = false) -> Vector2:
	return SchemeB.map(dir, false, deg_to_rad(heading_deg), speed, inverted, _tune)


func test_direction_of_keys() -> void:
	assert_eq(SchemeB.direction_of(true, false, false, false), Vector2(0, -1), "W = north")
	assert_eq(SchemeB.direction_of(false, true, false, true).x > 0.0, true, "S+D = south-east")
	assert_almost_eq(SchemeB.direction_of(true, false, false, true).length(), 1.0, 1e-6, "diagonal is normalised")
	assert_eq(SchemeB.direction_of(true, true, false, false), Vector2.ZERO, "W+S cancel")
	assert_eq(SchemeB.direction_of(false, false, false, false), Vector2.ZERO)


func test_reverse_only_is_s_alone() -> void:
	assert_true(SchemeB.is_reverse_only(false, true, false, false))
	assert_false(SchemeB.is_reverse_only(false, true, false, true), "S+D is a direction")
	assert_false(SchemeB.is_reverse_only(true, true, false, false))


func test_ahead_is_full_throttle_no_steer() -> void:
	assert_eq(_map(Vector2(0, -1), 0.0), Vector2(1, 0), "facing north, W")
	assert_eq(_map(Vector2(1, 0), 90.0), Vector2(1, 0), "facing east, D")
	assert_eq(_map(Vector2(0, -1), 2.0), Vector2(1, 0), "inside the dead band")


func test_right_turn_is_positive_steer() -> void:
	var r := _map(Vector2(1, 0), 0.0, 0.0)   # facing north, east pressed
	assert_gt(r.y, 0.0, "steer right")
	assert_eq(r.y, 1.0, "90 deg off: full steer")
	assert_almost_eq(r.x, 1.0 - (90.0 - 35.0) / (100.0 - 35.0), 1e-6, "throttle eased by the angle")


func test_left_turn_is_negative_steer() -> void:
	assert_lt(_map(Vector2(-1, 0), 0.0, 0.0).y, 0.0)


func test_small_angle_gives_proportional_steer() -> void:
	var r := _map(Vector2.from_angle(deg_to_rad(-90.0 + 15.0)), 0.0)   # 15 deg right of north
	assert_almost_eq(r.y, 0.5, 1e-6, "15 / 30")
	assert_eq(r.x, 1.0, "within slow_start: full throttle")


func test_big_angle_turns_on_the_spot() -> void:
	var r := _map(Vector2(0, 1), 0.0, 0.0)   # facing north, south pressed with another key... (direction south)
	assert_eq(r.x, 0.0, "min throttle past stop_deg")
	assert_eq(absf(r.y), 1.0)


func test_angle_wrapping_takes_the_short_way() -> void:
	# heading 350 deg, wanted 10 deg: 20 deg clockwise, not 340 anticlockwise
	var r := _map(Vector2(sin(deg_to_rad(10.0)), -cos(deg_to_rad(10.0))), 350.0)
	assert_gt(r.y, 0.0)
	assert_almost_eq(r.y, 20.0 / 30.0, 1e-6)
	# heading 10, wanted 350: turn left
	var l := _map(Vector2(sin(deg_to_rad(350.0)), -cos(deg_to_rad(350.0))), 10.0)
	assert_lt(l.y, 0.0)
	# heading -170 (= 190), wanted 170: 20 deg anticlockwise
	var w := _map(Vector2(sin(deg_to_rad(170.0)), -cos(deg_to_rad(170.0))), -170.0)
	assert_almost_eq(w.y, -20.0 / 30.0, 1e-6)


func test_s_alone_reverses_along_heading() -> void:
	var r := SchemeB.map(Vector2(0, 1), true, deg_to_rad(123.0), 0.0, false, _tune)
	assert_eq(r, Vector2(-1, 0))


func test_no_keys_is_nothing() -> void:
	assert_eq(SchemeB.map(Vector2.ZERO, false, 1.0, 5.0, false, _tune), Vector2.ZERO)


func test_inverted_reverse_steer_is_flipped_back_while_reversing() -> void:
	# still rolling backwards, W+D pressed (east) facing north, steering inverted in the sim: send the opposite sign
	var normal := _map(Vector2(1, 0), 0.0, 3.0, true)
	var reversing := _map(Vector2(1, 0), 0.0, -3.0, true)
	assert_eq(normal.y, 1.0)
	assert_eq(reversing.y, -1.0, "the sim will flip it again: the hull still turns right")
	assert_eq(_map(Vector2(1, 0), 0.0, -3.0, false).y, 1.0, "not inverted: unchanged")


func test_sim_agreement_the_hull_ends_up_facing_the_key() -> void:
	# drive the real sim: scheme B holding east from heading north reaches east, with either reverse setting,
	# also when the tank starts out rolling backwards
	for inverted in [false, true]:
		var db := DataDB.new()
		assert_eq(db.load_dir("res://data"), PackedStringArray())
		var setup := MatchSetup.new()
		setup.map_id = "duel_arena"
		setup.start = "headon"
		setup.add_seat(0, "pz4h")
		setup.add_seat(1, "m4_75")
		setup.reverse_steer_inverted_override = 1 if inverted else 0
		var m := Match.new(db, setup, 1)
		var t := m.state.tanks[0]
		t.speed = -3.0
		for i in 150:
			var c := SchemeB.map(Vector2(1, 0), false, t.heading, t.speed, t.def.reverse_steer_inverted, _tune)
			m.step({0: TankCommand.make(c.x, c.y)})
		assert_almost_eq(rad_to_deg(t.heading), 90.0, 4.0, "heading east (inverted=%s)" % inverted)

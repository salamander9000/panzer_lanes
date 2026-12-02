extends GutTest
## AimLeash (ADR 0048): the pure maths of the leashed aim cursor. A flat "camera" stands in for the real one: 10 px per metre,
## ground = screen / 10, so the circle of radius r m around the tank at (50, 40) m is r x 10 px around (500, 400) px.

const VIEW := Vector2(1000.0, 800.0)
const CENTRE := Vector2(50.0, 40.0)


func _ground(s: Vector2) -> Vector2:
	return s / 10.0


func _screen(g: Vector2) -> Vector2:
	return g * 10.0


func _leash(start: Vector2) -> AimLeash:
	var l := AimLeash.new()
	l.begin(start, VIEW)
	l.on_motion(Vector2(5.0, 5.0))   # the first event after begin is dropped
	l.pos = start
	return l


func _run(l: AimLeash, radius: float) -> bool:
	return l.leash(_ground, _screen, CENTRE, radius)


# --- pure helpers --------------------------------------------------------------------------------------------------------

func test_clamp_to_circle_keeps_inside_points_and_projects_outside_ones() -> void:
	assert_eq(AimLeash.clamp_to_circle(Vector2(52.0, 40.0), CENTRE, 5.0), Vector2(52.0, 40.0), "inside: unchanged")
	assert_eq(AimLeash.clamp_to_circle(Vector2(55.0, 40.0), CENTRE, 5.0), Vector2(55.0, 40.0), "exactly on the circle: unchanged")
	var p := AimLeash.clamp_to_circle(Vector2(50.0, 140.0), CENTRE, 5.0)
	assert_almost_eq(p.x, 50.0, 0.0001)
	assert_almost_eq(p.y, 45.0, 0.0001, "outside: on the circle in the same direction")
	var diag := AimLeash.clamp_to_circle(CENTRE + Vector2(30.0, 40.0), CENTRE, 5.0)
	assert_almost_eq(diag.distance_to(CENTRE), 5.0, 0.0001)
	assert_almost_eq((diag - CENTRE).angle(), Vector2(30.0, 40.0).angle(), 0.0001)
	assert_eq(AimLeash.clamp_to_circle(CENTRE, CENTRE, 5.0), CENTRE, "the centre itself")


func test_radius_is_max_range_times_factor_and_the_shipped_factor_is_ten_percent() -> void:
	assert_almost_eq(AimLeash.radius_of(100.0, 1.1), 110.0, 0.0001)
	var db := DataDB.new()
	assert_true(db.load_dir("res://data").is_empty())
	var cfg: Dictionary = db.view("controls")["aim_leash"]
	assert_almost_eq(float(cfg["range_factor"]), 1.10, 0.0001)
	assert_true(str(cfg["method"]) in [CursorMode.LEASH_VIRTUAL, CursorMode.LEASH_WARP])


func test_clamp_to_view() -> void:
	assert_eq(AimLeash.clamp_to_view(Vector2(-5.0, 900.0), VIEW), Vector2(0.0, 800.0))
	assert_eq(AimLeash.clamp_to_view(Vector2(10.0, 20.0), VIEW), Vector2(10.0, 20.0))


func test_wanted_only_in_the_follow_camera_while_playing() -> void:
	assert_true(AimLeash.wanted(true, false, true))
	assert_false(AimLeash.wanted(false, false, true), "setting off")
	assert_false(AimLeash.wanted(true, true, true), "third person")
	assert_false(AimLeash.wanted(true, false, false), "menu")


# --- the virtual cursor ----------------------------------------------------------------------------------------------------

func test_motion_moves_one_to_one_and_stays_in_the_view() -> void:
	var l := _leash(Vector2(500.0, 400.0))
	assert_true(l.on_motion(Vector2(12.0, -7.0)))
	assert_eq(l.pos, Vector2(512.0, 393.0), "1:1 px")
	l.on_motion(Vector2(300.0, 0.0))
	l.on_motion(Vector2(300.0, 0.0))
	assert_eq(l.pos.x, 1000.0, "stops at the right edge of the view")
	l.on_motion(Vector2(-300.0, 0.0))
	assert_eq(l.pos.x, 700.0, "and comes back at once")


func test_the_first_event_after_begin_is_dropped() -> void:
	var l := AimLeash.new()
	l.begin(Vector2(500.0, 400.0), VIEW)
	assert_false(l.on_motion(Vector2(300.0, 300.0)), "captured mode's bogus first event (relative = position)")
	assert_eq(l.pos, Vector2(500.0, 400.0))
	assert_true(l.on_motion(Vector2(3.0, 4.0)))
	assert_eq(l.pos, Vector2(503.0, 404.0))
	assert_eq(l.dropped_events, 1)
	l.begin(Vector2(10.0, 10.0), VIEW)
	assert_false(l.on_motion(Vector2(1.0, 1.0)), "a new begin drops one again")


func test_an_over_long_event_is_ignored_but_exactly_the_cap_is_not() -> void:
	var l := _leash(Vector2(500.0, 400.0))
	assert_false(l.on_motion(Vector2(400.1, 0.0)), "an absolute jump read as relative motion")
	assert_eq(l.pos, Vector2(500.0, 400.0))
	assert_true(l.on_motion(Vector2(400.0, 0.0)), "exactly max_event_px still counts")
	assert_eq(l.pos.x, 900.0)


func test_inactive_cursor_ignores_motion() -> void:
	var l := AimLeash.new()
	assert_false(l.on_motion(Vector2(5.0, 5.0)))
	l.begin(Vector2(5.0, 5.0), VIEW)
	l.end()
	assert_false(l.active)
	assert_false(l.on_motion(Vector2(5.0, 5.0)))


# --- the leash -------------------------------------------------------------------------------------------------------------

func test_inside_the_circle_nothing_moves_and_exactly_on_it_neither() -> void:
	var l := _leash(Vector2(520.0, 400.0))   # 2 m from the tank
	assert_false(_run(l, 10.0))
	assert_eq(l.pos, Vector2(520.0, 400.0))
	l.pos = Vector2(600.0, 400.0)   # 10 m: on the circle
	assert_false(_run(l, 10.0), "armour-at-pen style border: exactly on the circle is inside")
	assert_eq(l.pos, Vector2(600.0, 400.0))


func test_beyond_the_circle_it_is_pulled_back_slightly_inside_and_stays_there() -> void:
	var l := _leash(Vector2(500.0, 400.0))
	l.pos = Vector2(900.0, 400.0)   # 40 m away, circle 10 m
	assert_true(_run(l, 10.0))
	var ground := _ground(l.pos)
	assert_almost_eq(ground.distance_to(CENTRE), 10.0 - l.inset_m, 0.001, "on the circle, inset_m inside it")
	assert_false(_run(l, 10.0), "a second frame: already inside, no further change")


func test_reverse_motion_responds_at_once_with_no_dead_travel() -> void:
	var l := _leash(Vector2(500.0, 400.0))
	for i in 20:   # push far beyond the leash, frame after frame
		l.on_motion(Vector2(60.0, 0.0))
		_run(l, 10.0)
	var edge := l.pos.x
	assert_almost_eq(_ground(l.pos).distance_to(CENTRE), 10.0 - l.inset_m, 0.001, "held on the circle")
	l.on_motion(Vector2(-10.0, 0.0))
	_run(l, 10.0)
	assert_almost_eq(l.pos.x, edge - 10.0, 0.001, "the first reverse px moves the cursor: the excess was never stored")


func test_the_leash_follows_a_moving_tank() -> void:
	var l := _leash(Vector2(500.0, 400.0))
	l.pos = Vector2(590.0, 400.0)   # 9 m east of the tank: inside
	assert_false(l.leash(_ground, _screen, CENTRE, 10.0))
	assert_true(l.leash(_ground, _screen, CENTRE - Vector2(20.0, 0.0), 10.0), "the tank drove away: the cursor is dragged along")
	assert_almost_eq(_ground(l.pos).distance_to(CENTRE - Vector2(20.0, 0.0)), 10.0 - l.inset_m, 0.001)


func test_no_ground_hit_or_no_screen_position_leaves_the_cursor_alone() -> void:
	var l := _leash(Vector2(900.0, 400.0))
	var miss := func(_s: Vector2) -> Vector2: return Vector2.INF
	assert_false(l.leash(miss, _screen, CENTRE, 10.0), "the cursor ray misses the ground")
	var behind := func(_g: Vector2) -> Vector2: return Vector2.INF
	assert_false(l.leash(_ground, behind, CENTRE, 10.0), "the circle point is not on screen")
	assert_eq(l.pos, Vector2(900.0, 400.0))


func test_a_circle_partly_off_screen_ends_on_screen() -> void:
	var l := _leash(Vector2(500.0, 400.0))
	l.pos = Vector2(800.0, 400.0)
	assert_true(l.leash(_ground, _screen, Vector2(110.0, 40.0), 10.0), "the tank is off the right edge: the circle's near point is beyond the view")
	assert_eq(l.pos.x, VIEW.x, "clamped to the view's edge")
	assert_gte(l.pos.x, 0.0)

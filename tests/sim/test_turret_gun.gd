extends GutTest
## Turret traverse and the gun: reload, firing, dispersion bloom, rng use.
## Test tank: traverse 45 deg/s = 1.5 deg per tick (casemate tank: 30 deg/s, arc 10 deg); reload 3 s = 90 ticks.


func after_each() -> void:
	SimTestUtil.cleanup()


func _m(opts: Dictionary = {}, seats: Array = [[0, "t_med"], [1, "t_med"]]) -> Match:
	var m := SimTestUtil.new_match(opts, seats)
	SimTestUtil.place(m, 0, Vector2(0, 0), 0.0)
	SimTestUtil.place(m, 1, Vector2(80, 80), 0.0)
	return m


## Aim point at a bearing from the pivot of tank 0 at (0, 0) heading 0 (the pivot is 0.5 m north for t_med).
func _aim(deg: float, dist: float = 1000.0) -> Vector2:
	return Vector2(0, -0.5) + SimMath.dir(deg_to_rad(deg)) * dist


# --- turret ---------------------------------------------------------------------------------------------------

func test_traverse_limit_per_tick() -> void:
	var m := _m()
	m.step({0: TankCommand.make(0.0, 0.0, _aim(90.0))})
	assert_almost_eq(rad_to_deg(m.state.tanks[0].turret_yaw), 1.5, 1e-4, "45 deg/s = 1.5 deg in a tick")
	m.step({0: TankCommand.make(0.0, 0.0, _aim(90.0))})
	assert_almost_eq(rad_to_deg(m.state.tanks[0].turret_yaw), 3.0, 1e-4)


func test_traverse_reaches_target_without_overshoot() -> void:
	var m := _m()
	m.step({0: TankCommand.make(0.0, 0.0, _aim(1.0))})
	assert_almost_eq(rad_to_deg(m.state.tanks[0].turret_yaw), 1.0, 1e-4, "closer than one step: lands on it")
	for i in 5:
		m.step({0: TankCommand.make(0.0, 0.0, _aim(1.0))})
	assert_almost_eq(rad_to_deg(m.state.tanks[0].turret_yaw), 1.0, 1e-4, "and stays")


func test_traverse_takes_the_shortest_way_across_180() -> void:
	var m := _m()
	m.state.tanks[0].turret_yaw = deg_to_rad(170.0)
	m.step({0: TankCommand.make(0.0, 0.0, _aim(-170.0))})   # 20 deg clockwise is shorter than 340 anticlockwise
	assert_almost_eq(rad_to_deg(SimMath.angle_diff(deg_to_rad(170.0), m.state.tanks[0].turret_yaw)), 1.5, 1e-4,
		"turned clockwise (increasing heading)")
	for i in 20:
		m.step({0: TankCommand.make(0.0, 0.0, _aim(-170.0))})
	assert_almost_eq(rad_to_deg(SimMath.angle_diff(deg_to_rad(-170.0), m.state.tanks[0].turret_yaw)), 0.0, 1e-3)
	var m2 := _m()
	m2.step({0: TankCommand.make(0.0, 0.0, _aim(-90.0))})
	assert_lt(SimMath.angle_diff(0.0, m2.state.tanks[0].turret_yaw), 0.0, "aim to the west turns anticlockwise")


func test_hull_rotation_carries_the_turret() -> void:
	var m := _m()
	m.state.tanks[0].steer = 1.0
	m.step({})   # no aim yet: standing turn 2 deg per tick
	assert_almost_eq(rad_to_deg(m.state.tanks[0].turret_yaw), 2.0, 1e-4, "rides the hull")
	# with an aim point straight ahead of the original heading the turret counter-steers by at most 1.5 deg
	var m2 := _m()
	m2.step({0: TankCommand.make(0.0, 1.0, _aim(0.0))})
	assert_almost_eq(rad_to_deg(m2.state.tanks[0].turret_yaw), 2.0 - 1.5, 1e-3, "carry +2, traverse -1.5")


func test_casemate_arc_clamp() -> void:
	var m := _m({}, [[0, "t_case"], [1, "t_med"]])
	for i in 80:
		m.step({0: TankCommand.make(0.0, 0.0, _aim(90.0))})   # wants 90 deg, arc is +-10
	assert_almost_eq(rad_to_deg(m.state.tanks[0].turret_yaw), 10.0, 1e-3, "stops at the arc limit")
	for i in 10:
		m.step({0: TankCommand.make(0.0, 0.0, _aim(-90.0))})
	assert_lt(m.state.tanks[0].turret_yaw, deg_to_rad(10.0), "turns back (1 deg per tick)")
	for i in 80:
		m.step({0: TankCommand.make(0.0, 0.0, _aim(-90.0))})
	assert_almost_eq(rad_to_deg(m.state.tanks[0].turret_yaw), -10.0, 1e-3)


func test_casemate_arc_follows_the_hull() -> void:
	var m := _m({}, [[0, "t_case"], [1, "t_med"]])
	for i in 30:
		m.step({0: TankCommand.make(0.0, 0.0, _aim(90.0))})
	m.step({0: TankCommand.make(0.0, 1.0, _aim(90.0))})   # hull turns 2 deg: the gun stays 10 deg off the hull axis
	var t := m.state.tanks[0]
	assert_almost_eq(rad_to_deg(SimMath.angle_diff(t.heading, t.turret_yaw)), 10.0, 1e-3)
	assert_lte(rad_to_deg(t.heading), 2.0 + 1e-6)


func test_pivot_is_ahead_of_the_hull_centre() -> void:
	var m := _m()
	assert_true(m.state.tanks[0].pivot().is_equal_approx(Vector2(0, -0.5)), "pivot offset +0.5 along the hull axis")
	var c := _m({}, [[0, "t_case"], [1, "t_med"]])
	assert_true(c.state.tanks[0].pivot().is_equal_approx(Vector2(0, 0)), "casemate: hull centre")
	assert_null(c.state.tanks[0].turret_obb())


# --- gun -----------------------------------------------------------------------------------------------------

func test_fire_spawns_a_shell_at_the_muzzle() -> void:
	var m := _m()
	var events := m.step({0: TankCommand.make(0.0, 0.0, _aim(0.0), true)})
	var shot := SimTestUtil.of_type(events, &"shot_fired")
	assert_eq(shot.size(), 1)
	assert_eq(shot[0].data["tank"], 0)
	assert_eq(shot[0].data["shell"], 0)
	assert_eq(shot[0].data["ammo"], "ap")
	var pos: Array = shot[0].data["pos"]
	assert_almost_eq(float(pos[0]), 0.0, 1e-5)
	assert_almost_eq(float(pos[1]), -3.5, 1e-5, "pivot -0.5 + barrel 3.0 north")
	var dir: Array = shot[0].data["dir"]
	assert_almost_eq(float(dir[1]), -1.0, 1e-6, "no dispersion: straight along the turret")
	assert_eq(m.state.tanks[0].reload_left_s, 3.0)


func test_reload_timing_and_no_fire_while_loading() -> void:
	var m := _m()
	var shots: Array[int] = []
	for i in 200:
		var ev := m.step({0: TankCommand.make(0.0, 0.0, _aim(0.0), true)})
		if not SimTestUtil.of_type(ev, &"shot_fired").is_empty():
			shots.append(i)
		if i == 50:
			assert_almost_eq(m.state.tanks[0].reload_left_s, 3.0 - 50.0 / 30.0, 1e-6, "counts down by dt")
	assert_eq(shots, [0, 90, 180] as Array[int], "reload 3 s = 90 ticks, fire flag held all the time")


func test_no_fire_without_the_fire_flag() -> void:
	var m := _m()
	for i in 10:
		m.step({0: TankCommand.make(0.0, 0.0, _aim(0.0), false)})
	assert_eq(m.state.shells.size(), 0)
	assert_eq(m.state.tanks[0].reload_left_s, 0.0, "starts loaded")


func test_fire_is_not_sticky() -> void:
	var m := _m()
	m.step({0: TankCommand.make(0.0, 0.0, _aim(0.0), true)})
	for i in 100:
		m.step({})   # no command: fire false
	assert_eq(m.state.next_shell_id, 1, "only the first shot")


func test_exactly_two_rng_draws_per_shot() -> void:
	# horizontal deviation, then the vertical error (ADR 0015), always in this order, also with zero dispersion
	var m := _m()
	var ref := RandomNumberGenerator.new()
	ref.seed = 1
	var state_before := m.state.rng.state
	assert_eq(state_before, ref.state)
	m.step({0: TankCommand.make(0.0, 0.0, _aim(0.0), false)})
	assert_eq(m.state.rng.state, ref.state, "no shot, no draw")
	m.step({0: TankCommand.make(0.0, 0.0, _aim(0.0), true)})
	ref.randf_range(-1.0, 1.0)
	ref.randf_range(-1.0, 1.0)
	assert_eq(m.state.rng.state, ref.state, "one shot, two draws (even with zero dispersion)")


func test_draw_order_horizontal_then_vertical_values() -> void:
	# a reference rng with the same state: the first draw x cone is the yaw deviation, the second x cone x
	# vertical_dispersion_mult is the elevation error added to the elevation that goes through the aimed point
	var m := _m({"gun_mut": func(g: Dictionary) -> void: g["dispersion"]["base_deg"] = 2.0,
		"sim_mut": func(d: Dictionary) -> void: d["shells"]["vertical_dispersion_mult"] = 0.5})
	var t := m.state.tanks[0]
	SimTestUtil.place(m, 1, Vector2(0, -60), 180.0)
	t.aim_point = Vector2(0, -60)
	t.has_aim = true
	var ref := RandomNumberGenerator.new()
	ref.seed = m.state.rng.seed
	ref.state = m.state.rng.state
	var cone := deg_to_rad(2.0)
	var first := ref.randf_range(-1.0, 1.0)
	var second := ref.randf_range(-1.0, 1.0)
	assert_ne(first, second, "sanity: two different draws")
	var shell := Gun.update(t, true, 0.0, m.rules, m.state.rng, m.state)
	assert_almost_eq(SimMath.angle_diff(t.turret_yaw, SimMath.heading_of(shell.dir)), first * cone, 1e-6, "draw 1 x cone: yaw")
	var muzzle := t.pivot() + SimMath.dir(t.turret_yaw) * t.def.barrel_length_m
	var dist := muzzle.distance_to(m.state.tanks[1].pos)
	var aimed := 0.5 * m.defs[1].hull_height_m
	assert_almost_eq(shell.aim_height, aimed, 1e-9)
	var solved := Ballistics.launch(t.def.gun, m.rules, t.def.muzzle_height_m, dist, aimed)
	assert_almost_eq(deg_to_rad(shell.launch_elevation_deg), float(solved["elevation_rad"]) + second * cone * 0.5, 1e-9,
		"draw 2 x cone x mult: the elevation error on top of the solution")
	assert_almost_eq(shell.hit_height, aimed + dist * tan(second * cone * 0.5), 0.05 * dist * absf(tan(second * cone * 0.5)) + 1e-6,
		"and at the aimed distance it is the old distance x tan(error) off the aimed height")
	assert_eq(m.state.rng.state, ref.state, "exactly those two draws")


func test_dispersion_deviation_within_total_and_uses_rng() -> void:
	var m := _m({"gun_mut": func(d: Dictionary) -> void: d["dispersion"]["base_deg"] = 1.0})
	var t := m.state.tanks[0]
	var devs: Array[float] = []
	for i in 100:
		t.reload_left_s = 0.0
		var shell := Gun.update(t, true, 0.0, m.rules, m.state.rng, m.state)
		devs.append(SimMath.angle_diff(t.turret_yaw, SimMath.heading_of(shell.dir)))
	var biggest := 0.0
	var spread := false
	for d in devs:
		biggest = maxf(biggest, absf(d))
		if absf(d) > 1e-6:
			spread = true
	assert_lte(rad_to_deg(biggest), 1.0 + 1e-6, "never beyond base_deg when standing")
	assert_true(spread, "dispersion actually deviates")
	assert_gt(rad_to_deg(biggest), 0.5, "and uses most of the range over 100 shots")


func test_bloom_grows_while_moving_and_decays_over_recovery() -> void:
	var m := _m({"gun_mut": func(d: Dictionary) -> void:
		d["dispersion"]["moving_add_deg"] = 2.0
		d["dispersion"]["turret_turn_add_deg"] = 1.0})
	var t := m.state.tanks[0]
	t.speed = 10.0   # max_fwd
	Gun.update(t, false, 0.0, m.rules, m.state.rng, m.state)
	assert_almost_eq(rad_to_deg(t.bloom_rad), 2.0, 1e-6, "full speed: moving_add_deg")
	t.speed = 5.0
	Gun.update(t, false, 0.0, m.rules, m.state.rng, m.state)
	assert_almost_eq(rad_to_deg(t.bloom_rad), 2.0 - 3.0 / 1.5 / 30.0, 1e-6, "decays by (2 + 1) / recovery per second, not instantly")
	t.speed = 0.0
	for i in 14:
		Gun.update(t, false, 0.0, m.rules, m.state.rng, m.state)
	# 15 ticks of decay in total at 3 deg / 1.5 s
	assert_almost_eq(rad_to_deg(t.bloom_rad), 2.0 - 15.0 * 3.0 / 1.5 / 30.0, 1e-6)
	for i in 20:
		Gun.update(t, false, 0.0, m.rules, m.state.rng, m.state)
	assert_eq(t.bloom_rad, 0.0, "fully recovered, floor 0")


func test_bloom_from_turret_turning_and_shot_uses_it() -> void:
	var m := _m({"gun_mut": func(d: Dictionary) -> void: d["dispersion"]["turret_turn_add_deg"] = 1.0})
	var t := m.state.tanks[0]
	var full := t.def.traverse_rad_s * m.rules.dt
	Gun.update(t, false, full, m.rules, m.state.rng, m.state)
	assert_almost_eq(rad_to_deg(t.bloom_rad), 1.0, 1e-6, "full traverse speed: turret_turn_add_deg")
	Gun.update(t, false, full * 0.5, m.rules, m.state.rng, m.state)
	assert_almost_eq(rad_to_deg(t.bloom_rad), 1.0 - 1.0 / 1.5 / 30.0, 1e-6, "half speed target 0.5 is below the decaying bloom")


func test_dead_tank_does_not_fire_or_reload() -> void:
	var m := _m()
	m.state.tanks[0].alive = false
	m.step({0: TankCommand.make(0.0, 0.0, _aim(0.0), true)})
	assert_eq(m.state.shells.size(), 0)


# --- does the gun bear (B303) ---------------------------------------------------------------------------------

func test_bears_on_follows_the_turret_yaw() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	var tol := deg_to_rad(1.0)
	assert_true(Turret.bears_on(t, _aim(0.0), tol), "straight ahead at the start")
	assert_false(Turret.bears_on(t, _aim(5.0), tol), "5 deg off")
	for i in 4:
		m.step({0: TankCommand.make(0.0, 0.0, _aim(5.0))})
	assert_true(Turret.bears_on(t, _aim(5.0), tol), "the turret turned 1.5 deg a tick and now bears")
	assert_true(Turret.bears_on(t, t.pivot(), tol), "a point on the pivot has no bearing: it bears")


func test_bears_on_edge_at_exactly_the_tolerance() -> void:
	var t := _m().state.tanks[0]
	assert_true(Turret.bears_on(t, _aim(1.0), deg_to_rad(1.0) + 1.0e-6), "just inside")
	assert_false(Turret.bears_on(t, _aim(1.0), deg_to_rad(1.0) - 1.0e-6), "just outside")
	assert_false(Turret.bears_on(t, _aim(-179.0), deg_to_rad(1.0)), "behind: across the +-180 seam it is far")
	t.turret_yaw = deg_to_rad(179.5)
	assert_true(Turret.bears_on(t, _aim(-179.5), deg_to_rad(1.5)), "1 deg apart across the seam")


func test_a_casemate_bears_only_after_the_hull_pivots() -> void:
	var m := _m({}, [[0, "t_case"], [1, "t_med"]])
	var t := m.state.tanks[0]
	var tol := deg_to_rad(1.0)
	for i in 15:
		m.step({0: TankCommand.make(0.0, 0.0, _aim(90.0))})
	assert_false(Turret.bears_on(t, _aim(90.0), tol), "stopped at the arc limit: 80 deg off")
	assert_true(Turret.bears_on(t, _aim(10.0), tol), "its own arc edge is where it points")
	t.heading = deg_to_rad(85.0)   # the hull has pivoted: the gun can swing onto the point
	for i in 60:
		m.step({0: TankCommand.make(0.0, 0.0, _aim(90.0))})
	assert_true(Turret.bears_on(t, _aim(90.0), tol), "bears once the hull is round")

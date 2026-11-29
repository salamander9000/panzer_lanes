extends GutTest
## ADR 0018 "Hull-down means a smaller target": the extra elevation error of shots at a hull-down target
## (`shells.hull_down_vertical_mult`), the wall / over-the-turret borders that decide where those shots end (ADR 0020:
## the 1.0 m wall stops what flies below it), the
## `hull_down` flag on the shot and hit events, the one expected-hit helper [method ShellAim.hit_chance], determinism.
## Test tanks (sim_test_util): hull 6 x 3 x 1.5 m high, turret 2 x 2 from 1.5 to 2.2 m. Rules fixture: aim_hull_frac 0.5
## (hull centre 0.75 m), turret centre 1.85 m, vertical dispersion mult 0.5, hull-down mult 2.0, low_cover_m 12.

const HULL_H: float = 1.5
const TURRET_TOP: float = 2.2


func after_each() -> void:
	SimTestUtil.cleanup()


func _wall() -> Dictionary:
	return {"map_mut": func(m: Dictionary) -> void:
		m["obstacles"].append(SimTestUtil.box("hedge", "low", Vector2(0, 10), 10.0, 1.0))}


## Shooter (tank 0) at (0, 40) facing north, target (tank 1) at the origin facing south; `hull_down` puts a low wall
## 10 m in front of the target (6.5 m before its hull front: hull-down).
func _scene(hull_down: bool, opts: Dictionary = {}) -> Match:
	var o := opts.duplicate()
	var gun_mut: Callable = o.get("gun_mut", func(_g: Dictionary) -> void: pass)
	o["gun_mut"] = func(g: Dictionary) -> void:
		g["dispersion"]["base_deg"] = 2.0
		gun_mut.call(g)
	if hull_down:
		o["map_mut"] = _wall()["map_mut"]
	var m := SimTestUtil.new_match(o)
	SimTestUtil.place(m, 0, Vector2(0, 40), 0.0)
	SimTestUtil.place(m, 1, Vector2.ZERO, 180.0)
	return m


## Fires [param n] shots at the target's hull centre; returns the elevation error angle (rad) of each: the launch
## elevation minus the error-free solution through the aimed point.
func _errors(m: Match, aim: Vector2, n: int) -> Array[float]:
	var t := m.state.tanks[0]
	var out: Array[float] = []
	for i in n:
		t.reload_left_s = 0.0
		t.bloom_rad = 0.0
		t.aim_point = aim
		t.has_aim = true
		var shell := Gun.update(t, true, 0.0, m.rules, m.state.rng, m.state)
		var d := shell.origin.distance_to(m.state.tanks[1].pos) if shell.aim_target >= 0 else shell.origin.distance_to(aim)
		var solved := Ballistics.launch(t.def.gun, m.rules, t.def.muzzle_height_m, d, shell.aim_height)
		out.append(deg_to_rad(shell.launch_elevation_deg) - float(solved["elevation_rad"]))
	return out


## A flat shell (no gravity) of tank 0 flying north at [param height].
func _manual_shell(m: Match, pos: Vector2, height: float) -> void:
	var s := ShellState.make(0, pos, height, Vector2(0, -1), m.defs[0].gun.shell_speed_mps)
	s.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	m.state.shells.append(s)


func _run(m: Match, ticks: int = 20) -> Array[SimEvent]:
	var events: Array[SimEvent] = []
	for i in ticks:
		events.append_array(m.step({}))
	return events


# --- the spread -------------------------------------------------------------------------------------------------

func test_vertical_error_is_the_hull_down_mult_times_wider_with_the_same_draws() -> void:
	var open := _errors(_scene(false), Vector2.ZERO, 60)
	var down := _errors(_scene(true), Vector2.ZERO, 60)
	var widest := 0.0
	for i in open.size():
		widest = maxf(widest, absf(open[i]))
		assert_almost_eq(down[i], 2.0 * open[i], 1e-9, "shot %d: the same draw, twice the angle" % i)
	assert_gt(widest, 0.001, "sanity: there is a vertical error")


func test_the_mult_comes_from_the_data() -> void:
	var open := _errors(_scene(false), Vector2.ZERO, 20)
	var triple := _errors(_scene(true, {"sim_mut": func(d: Dictionary) -> void: d["shells"]["hull_down_vertical_mult"] = 3.0}),
			Vector2.ZERO, 20)
	var one := _errors(_scene(true, {"sim_mut": func(d: Dictionary) -> void: d["shells"]["hull_down_vertical_mult"] = 1.0}),
			Vector2.ZERO, 20)
	for i in open.size():
		assert_almost_eq(triple[i], 3.0 * open[i], 1e-9)
		assert_almost_eq(one[i], open[i], 1e-9, "mult 1: hull-down changes nothing")


func test_no_extra_spread_without_a_hull_down_target() -> void:
	# a wall exists but the aim point has no tank near it: no intended target, no hull-down, no extra spread
	var aim := Vector2(40.0, -60.0)
	var with_wall := _errors(_scene(true), aim, 20)
	var without := _errors(_scene(false), aim, 20)
	for i in with_wall.size():
		assert_almost_eq(with_wall[i], without[i], 1e-9)
	# a target that stands in the open (wall to the side): the same
	var side := _scene(false, {"map_mut": func(m: Dictionary) -> void:
		m["obstacles"].append(SimTestUtil.box("hedge", "low", Vector2(30, 10), 10.0, 1.0))})
	var side_errors := _errors(side, Vector2.ZERO, 20)
	var plain := _errors(_scene(false), Vector2.ZERO, 20)
	for i in plain.size():
		assert_almost_eq(side_errors[i], plain[i], 1e-9, "the wall is not between the two tanks")


func test_a_high_wall_does_not_make_a_hull_down_target() -> void:
	var high := _scene(false, {"map_mut": func(m: Dictionary) -> void:
		m["obstacles"].append(SimTestUtil.box("barn", "high", Vector2(0, 10), 10.0, 1.0))})
	var e := high.step({0: TankCommand.make(0.0, 0.0, Vector2.ZERO, true)})
	assert_false(SimTestUtil.of_type(e, &"shot_fired")[0].data["hull_down"])


# --- borders: wall stop vs flying over --------------------------------------------------------------------------

func test_hull_down_target_borders_wall_turret_and_over() -> void:
	# below the 1.0 m wall: stopped by it (reason low_cover)
	var m := _scene(true)
	_manual_shell(m, Vector2(0, 30), 0.9)
	var events := _run(m)
	assert_eq(SimTestUtil.of_type(events, &"shell_hit").size(), 0)
	var ex := SimTestUtil.of_type(events, &"shell_expired")
	assert_eq(ex.size(), 1)
	assert_eq(ex[0].data["reason"], "low_cover", "the wall stops what flies below its height")
	# exactly the wall height clears it; the hull is then hit above the wall's line
	var edge := _scene(true)
	_manual_shell(edge, Vector2(0, 30), 1.0)
	var eh := SimTestUtil.of_type(_run(edge), &"shell_hit")
	assert_eq(eh.size(), 1, "exactly at the wall height: over it")
	assert_eq(eh[0].data["part"], "hull")
	# exactly the hull height: a hull hit, over the wall
	var hull_top := _scene(true)
	_manual_shell(hull_top, Vector2(0, 30), HULL_H)
	assert_eq(SimTestUtil.of_type(_run(hull_top), &"shell_hit")[0].data["part"], "hull")
	# just above: a turret hit (the wall never stops those)
	var above := _scene(true)
	_manual_shell(above, Vector2(0, 30), HULL_H + 0.001)
	var hits := SimTestUtil.of_type(_run(above), &"shell_hit")
	assert_eq(hits.size(), 1)
	assert_eq(hits[0].data["part"], "turret")
	# exactly the turret top: still a turret hit
	var top := _scene(true)
	_manual_shell(top, Vector2(0, 30), TURRET_TOP)
	assert_eq(SimTestUtil.of_type(_run(top), &"shell_hit")[0].data["part"], "turret")
	# just above the turret top: flies over, no wall stop, no hit
	var over := _scene(true)
	_manual_shell(over, Vector2(0, 30), TURRET_TOP + 0.001)
	var oe := _run(over, 40)
	assert_eq(SimTestUtil.of_type(oe, &"shell_hit").size(), 0)
	for e in SimTestUtil.of_type(oe, &"shell_expired"):
		assert_ne(e.data["reason"], "low_cover")
		assert_eq(e.data["over"], 1, "it passed over the target")


# --- events -----------------------------------------------------------------------------------------------------

func test_shot_and_hit_events_carry_hull_down() -> void:
	for down: bool in [true, false]:
		var m := _scene(down, {"gun_mut": func(g: Dictionary) -> void:
			g["dispersion"]["base_deg"] = 0.0})
		var events := m.step({0: TankCommand.make(0.0, 0.0, Vector2.ZERO, true)})
		events.append_array(_run(m, 20))
		var shot := SimTestUtil.of_type(events, &"shot_fired")[0]
		assert_eq(shot.data["hull_down"], down)
		var hits := SimTestUtil.of_type(events, &"shell_hit")
		assert_eq(hits.size(), 1, "no spread: the shot aimed at the turret (or the hull) hits")
		assert_eq(hits[0].data["hull_down"], down, "shell_hit carries the flag of the shot")
		assert_eq(hits[0].data["part"], "turret" if down else "hull")


func test_shell_expired_carries_hull_down() -> void:
	var m := _scene(true)
	_manual_shell(m, Vector2(0, 30), 0.9)
	m.state.shells[0].aim_hull_down = true
	var ex := SimTestUtil.of_type(_run(m), &"shell_expired")[0]
	assert_true(ex.data["hull_down"])


# --- the expected-hit helper -------------------------------------------------------------------------------------

func test_vertical_mult_helper() -> void:
	var m := _scene(false)
	assert_almost_eq(ShellAim.vertical_mult(false, m.rules), 0.5, 1e-9)
	assert_almost_eq(ShellAim.vertical_mult(true, m.rules), 1.0, 1e-9, "0.5 x 2.0")


func test_hit_chance_values() -> void:
	var m := _scene(false)
	var def := m.defs[1]
	# no spread: all or nothing at the aimed height
	assert_eq(ShellAim.hit_chance(def, 80.0, 0.0, false, m.rules), 1.0, "aimed at the hull centre: hits")
	assert_eq(ShellAim.hit_chance(def, 80.0, 0.0, true, m.rules), 1.0, "aimed at the turret centre: hits")
	# 80 m, 4 deg: not hull-down cone +-0.5 x 4 deg; everything up to the turret top (2.2 m) hits, the rest flies over
	var cone := deg_to_rad(4.0) * 0.5
	var expect_open := (atan((TURRET_TOP - 0.75) / 80.0) + cone) / (2.0 * cone)
	assert_almost_eq(ShellAim.hit_chance(def, 80.0, deg_to_rad(4.0), false, m.rules), expect_open, 1e-9)
	# hull-down: cone x 2, only the turret band 1.5 .. 2.2 around the 1.85 m aim counts
	var cone_hd := 2.0 * cone
	var expect_hd := (atan(0.35 / 80.0) * 2.0) / (2.0 * cone_hd)
	assert_almost_eq(ShellAim.hit_chance(def, 80.0, deg_to_rad(4.0), true, m.rules), expect_hd, 1e-9)
	assert_almost_eq(ShellAim.turret_share(def, 80.0, deg_to_rad(4.0), true, m.rules), expect_hd, 1e-9,
			"turret_share uses the hull-down spread too")
	assert_eq(ShellAim.hit_chance(def, 0.0, deg_to_rad(4.0), false, m.rules), 1.0, "no distance: no vertical error")


func test_hull_down_hit_chance_is_lower_and_the_mult_is_what_lowers_it() -> void:
	var m := _scene(false)
	var def := m.defs[1]
	var open := ShellAim.hit_chance(def, 60.0, deg_to_rad(1.0), false, m.rules)
	var down := ShellAim.hit_chance(def, 60.0, deg_to_rad(1.0), true, m.rules)
	assert_lt(down, open)
	var plain := _scene(false, {"sim_mut": func(d: Dictionary) -> void: d["shells"]["hull_down_vertical_mult"] = 1.0})
	var down1 := ShellAim.hit_chance(def, 60.0, deg_to_rad(1.0), true, plain.rules)
	assert_gt(down1, down, "a wider hull-down spread lowers the chance")
	assert_lt(down1, 1.0 + 1e-9)


func test_hit_chance_never_rises_with_distance() -> void:
	var m := _scene(false)
	var def := m.defs[1]
	for hull_down: bool in [false, true]:
		var prev := 2.0
		for d in range(10, 260, 10):
			var c := ShellAim.hit_chance(def, float(d), deg_to_rad(0.5), hull_down, m.rules)
			assert_true(c >= 0.0 and c <= 1.0, "a share")
			assert_lte(c, prev + 1e-9, "distance %d (hull_down %s)" % [d, hull_down])
			prev = c
		if hull_down:
			assert_lt(prev, 0.5, "far away most shots miss a hull-down tank")


func test_hit_chance_casemate_is_never_hull_down() -> void:
	var m := SimTestUtil.new_match({}, [[0, "t_med"], [1, "t_case"]])
	var def := m.defs[1]
	var a := ShellAim.hit_chance(def, 80.0, deg_to_rad(4.0), false, m.rules)
	assert_eq(ShellAim.hit_chance(def, 80.0, deg_to_rad(4.0), true, m.rules), a, "asked hull-down: counted as open")
	assert_gt(a, 0.0)
	# top = the hull height 1.5, aimed at 0.75
	var cone := deg_to_rad(4.0) * 0.5
	assert_almost_eq(a, (atan(0.75 / 80.0) + cone) / (2.0 * cone), 1e-9)


func test_expected_vs_tank_reports_the_hit_chance() -> void:
	var m := _scene(false)
	var shooter := m.state.tanks[0]
	var target := m.state.tanks[1]
	var gun := shooter.def.gun
	var plain := Armour.expected_vs_tank(gun, shooter.pivot(), target, m.rules.armour)
	assert_eq(plain["hit_chance"], 1.0, "no sim rules: 1")
	var open := Armour.expected_vs_tank(gun, shooter.pivot(), target, m.rules.armour, "ap", Vector2.INF, false, m.rules)
	var down := Armour.expected_vs_tank(gun, shooter.pivot(), target, m.rules.armour, "ap", Vector2.INF, true, m.rules)
	var d := shooter.pivot().distance_to(target.pos)
	assert_almost_eq(float(open["hit_chance"]), ShellAim.hit_chance(target.def, d, gun.base_disp_rad, false, m.rules), 1e-12)
	assert_almost_eq(float(down["hit_chance"]), ShellAim.hit_chance(target.def, d, gun.base_disp_rad, true, m.rules), 1e-12)
	assert_lt(float(down["hit_chance"]), float(open["hit_chance"]))


# --- determinism ------------------------------------------------------------------------------------------------

func _log(m: Match) -> String:
	var parts: Array[String] = []
	for e in m.event_log:
		parts.append(JSON.stringify(e.to_dict(), "", true))
	return "\n".join(parts)


## Tank 0 keeps shooting at the hull-down tank 1 (and tank 1 back) for 20 s.
func _play(seed_value: int) -> Match:
	var opts := _wall()
	opts["gun_mut"] = func(g: Dictionary) -> void:
		g["dispersion"]["base_deg"] = 1.5
		g["reload_s"] = 1.0
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.add_seat(0, "t_med")
	setup.add_seat(1, "t_med")
	var m := Match.new(SimTestUtil.new_db(opts), setup, seed_value)
	SimTestUtil.place(m, 0, Vector2(0, 40), 0.0)
	SimTestUtil.place(m, 1, Vector2.ZERO, 180.0)
	for i in 600:
		m.step({
			0: TankCommand.make(0.0, 0.0, m.state.tanks[1].pos, true),
			1: TankCommand.make(0.0, 0.0, m.state.tanks[0].pos, true),
		})
	return m


func test_same_seed_gives_the_same_log_with_hull_down_fields_and_the_same_hash() -> void:
	var a := _play(5)
	var b := _play(5)
	var c := _play(6)
	var log := _log(a)
	assert_true(log.contains("\"hull_down\":true"), "the log has hull-down shots")
	assert_true(log.contains("\"hull_down\":false"), "and the open shots of tank 1, which stands in the open")
	assert_eq(log, _log(b))
	assert_eq(a.state_hash(), b.state_hash())
	assert_ne(log, _log(c))


# --- the muzzle ---------------------------------------------------------------------------------------------------

func test_muzzle_is_pivot_plus_barrel_along_the_turret_yaw() -> void:
	var m := _scene(false)
	var t := m.state.tanks[0]   # heading north, turret north: pivot 0.5 ahead, barrel 3 m
	assert_almost_eq(t.muzzle(), t.pivot() + SimMath.dir(t.turret_yaw) * 3.0, Vector2(1e-5, 1e-5))
	t.turret_yaw = deg_to_rad(90.0)
	assert_almost_eq(t.muzzle(), t.pivot() + Vector2(3.0, 0.0), Vector2(1e-4, 1e-4), "follows the turret, not the hull")
	assert_almost_eq(t.muzzle().distance_to(t.pivot()), t.def.barrel_length_m, 1e-5)


func test_shell_starts_at_the_muzzle_and_the_hull_down_origin_is_the_muzzle() -> void:
	var m := _scene(true)
	var t := m.state.tanks[0]
	var e := m.step({0: TankCommand.make(0.0, 0.0, Vector2.ZERO, true)})
	var pos: Array = SimTestUtil.of_type(e, &"shot_fired")[0].data["pos"]
	var expected := t.muzzle()
	# the turret may have turned a little this tick: the shell starts at the muzzle of the tick it was fired in
	assert_almost_eq(Vector2(float(pos[0]), float(pos[1])), expected, Vector2(0.1, 0.1))
	assert_true(ShellAim.hull_down(m.state.map, t.muzzle(), m.state.tanks[1], m.rules))

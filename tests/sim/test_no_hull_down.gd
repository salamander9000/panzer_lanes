extends GutTest
## ADR 0032 "Hull-down removed": `low` obstacles block movement only, shells fly over them (also the ballistic arc checks) while
## `high` obstacles still stop shells; no hull-down field in the events, no hull-down key in the rules; the aimed height and the
## elevation error do not depend on walls; bots never choose a hull-down behaviour.
## Test tanks (sim_test_util): hull 6 x 3 x 1.5 m high, turret 2 x 2 from 1.5 to 2.2 m. Rules fixture: aim_hull_frac 0.5
## (hull centre 0.75 m), vertical dispersion mult 0.5. Shooter (tank 0) at (0, 40) facing north, target (tank 1) at the origin.

const HULL_H: float = 1.5
const TURRET_TOP: float = 2.2


func after_each() -> void:
	SimTestUtil.cleanup()


func _wall(height: String, height_m: float = 0.0, center: Vector2 = Vector2(0, 10)) -> Dictionary:
	return {"map_mut": func(m: Dictionary) -> void:
		m["obstacles"].append(SimTestUtil.box("wall", height, center, 10.0, 1.0, 0.0, height_m))}


func _scene(opts: Dictionary = {}) -> Match:
	var o := opts.duplicate()
	var gun_mut: Callable = o.get("gun_mut", func(_g: Dictionary) -> void: pass)
	o["gun_mut"] = func(g: Dictionary) -> void:
		g["dispersion"]["base_deg"] = 2.0
		gun_mut.call(g)
	var m := SimTestUtil.new_match(o)
	SimTestUtil.place(m, 0, Vector2(0, 40), 0.0)
	SimTestUtil.place(m, 1, Vector2.ZERO, 180.0)
	return m


## A flat shell (no gravity) of tank 0 flying north at [param height] from [param pos].
func _manual_shell(m: Match, pos: Vector2, height: float) -> ShellState:
	var s := ShellState.make(0, pos, height, Vector2(0, -1), m.defs[0].gun.shell_speed_mps)
	s.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	m.state.shells.append(s)
	return s


func _run(m: Match, ticks: int = 20) -> Array[SimEvent]:
	var events: Array[SimEvent] = []
	for i in ticks:
		events.append_array(m.step({}))
	return events


## Fires [param n] shots at [param aim]; returns the elevation error angle (rad) of each.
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


# --- shells and walls ---------------------------------------------------------------------------------------------

func test_shells_pass_over_low_walls_at_every_height() -> void:
	# below, at and above the wall's own 1.0 m height (and the 5 m of a tall one): not stopped, not even remembered as flown over
	for wall_h in [0.0, 5.0]:
		for h in [0.1, 0.5, 0.99, 1.0, 1.01, 3.0]:
			var m := _scene(_wall("low", wall_h))
			var s := _manual_shell(m, Vector2(0, 30), h)
			var events := _run(m, 10)
			for e in SimTestUtil.of_type(events, &"shell_expired"):
				assert_ne(e.data["reason"], "obstacle", "height %s wall %s" % [h, wall_h])
				assert_ne(e.data["reason"], "low_cover")
			assert_false(s.over_obstacle, "a low wall is invisible to the shell (h %s)" % h)


func test_a_low_wall_does_not_change_which_part_is_hit_or_the_log() -> void:
	# the same shot with and without a hedge 6.5 m in front of the target: identical event log, hull hit
	var logs: Array[String] = []
	for wall in [true, false]:
		var m := _scene(_wall("low") if wall else {})
		var events := m.step({0: TankCommand.make(0.0, 0.0, Vector2.ZERO, true)})
		events.append_array(_run(m, 20))
		var parts: Array[String] = []
		for e in events:
			parts.append(JSON.stringify(e.to_dict(), "", true))
		logs.append("\n".join(parts))
		var hits := SimTestUtil.of_type(events, &"shell_hit")
		assert_eq(hits.size(), 1)
		assert_eq(hits[0].data["part"], "hull", "the hull is the target (ADR 0015 / 0032)")
	assert_eq(logs[0], logs[1], "a low wall makes no difference to the events")


func test_high_obstacles_still_stop_flat_shells_below_their_height() -> void:
	var m := _scene(_wall("high"))   # 6 m (the default of the class)
	_manual_shell(m, Vector2(0, 30), 2.0)
	var events := _run(m)
	var ex := SimTestUtil.of_type(events, &"shell_expired")
	assert_eq(ex.size(), 1)
	assert_eq(ex[0].data["reason"], "obstacle", "a house stops it")
	assert_eq(SimTestUtil.of_type(events, &"shell_hit").size(), 0)
	# exactly at the house's height it clears it (the strict rule of ADR 0020)
	var edge := _scene(_wall("high", 3.0))
	_manual_shell(edge, Vector2(0, 30), 3.0)
	for e in SimTestUtil.of_type(_run(edge), &"shell_expired"):
		assert_ne(e.data["reason"], "obstacle", "exactly at the height: over it")
	# the same line over a low wall of the same height_m: nothing stops it either way
	var low := _scene(_wall("low", 3.0))
	_manual_shell(low, Vector2(0, 30), 2.0)
	for e in SimTestUtil.of_type(_run(low), &"shell_expired"):
		assert_ne(e.data["reason"], "obstacle")


func test_the_arc_checks_ignore_low_walls_and_respect_high_ones() -> void:
	var lob := func(g: Dictionary) -> void:
		g["shell_speed_mps"] = 110
		g["max_range_m"] = 110
		g["arcing"] = true
		g["gravity_mult"] = 3.5
		g["max_elevation_deg"] = 20
		g["min_elevation_deg"] = -10
	# a wall 30 m in front of the shooter, 12 m wide, 3 m tall: the flat gun is stopped by the house, the lob clears it, and a
	# low wall of the same size stops neither of them
	for case: Array in [["high", false, "obstacle"], ["high", true, "tank"], ["low", false, "tank"], ["low", true, "tank"]]:
		var opts := {"map_mut": func(m: Dictionary) -> void:
			m["obstacles"].append(SimTestUtil.box("wall", case[0], Vector2(0, 20), 12.0, 2.0, 0.0, 3.0))}
		if case[1]:
			opts["gun_mut"] = lob
		var m := SimTestUtil.new_match(opts)
		SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
		SimTestUtil.place(m, 1, Vector2(0, -10), 180.0)
		var view := ShotPreview.view_state(m.state, 0, [1] as Array[int])
		var pv := ShotPreview.preview(view, m.state.tanks[0], Vector2(0, -10), m.rules)
		assert_eq(pv["end_kind"], case[2], str(case))
		assert_eq(pv["path_blocked"], case[2] != "tank", str(case))
		if case[0] == "high" and case[1]:
			assert_true(pv["over_obstacle"], "the lob flew over the house")
		if case[0] == "low":
			assert_false(pv["over_obstacle"], "a low wall is not even counted")
		# the live shell ends where the prediction does
		var ev := m.step({0: TankCommand.make(0.0, 0.0, Vector2(0, -10), true)})
		for i in 60:
			ev.append_array(m.step({}))
		var hits := SimTestUtil.of_type(ev, &"shell_hit")
		var expired := SimTestUtil.of_type(ev, &"shell_expired")
		if case[2] == "tank":
			assert_eq(hits.size(), 1, "the live shell hits the tank (%s)" % str(case))
		else:
			assert_eq(hits.size(), 0, str(case))
			assert_eq(expired[0].data["reason"], "obstacle", str(case))


# --- events and rules have no hull-down ---------------------------------------------------------------------------

func test_events_have_no_hull_down_field() -> void:
	for wall in [true, false]:
		var m := _scene(_wall("low") if wall else {"gun_mut": func(g: Dictionary) -> void: g["dispersion"]["base_deg"] = 0.0})
		var events := m.step({0: TankCommand.make(0.0, 0.0, Vector2.ZERO, true)})
		events.append_array(_run(m, 20))
		var shot := SimTestUtil.of_type(events, &"shot_fired")[0]
		assert_false(shot.data.has("hull_down"), "shot_fired")
		for key: String in ["tank", "shell", "pos", "dir", "ammo", "hit_height", "aim_target", "aim_height", "elevation_deg",
				"reachable", "clamped", "prep"]:
			assert_true(shot.data.has(key), "shot_fired.%s" % key)
		for h in SimTestUtil.of_type(events, &"shell_hit"):
			assert_false(h.data.has("hull_down"), "shell_hit")
	# an expired shell too
	var m2 := _scene(_wall("high"))
	_manual_shell(m2, Vector2(0, 30), 2.0)
	for e in SimTestUtil.of_type(_run(m2), &"shell_expired"):
		assert_false(e.data.has("hull_down"), "shell_expired")
		assert_true(e.data.has("over_obstacle"))


func test_loaded_rules_have_no_hull_down_keys_and_ShellAim_has_no_hull_down() -> void:
	var m := _scene()
	for p in m.rules.get_property_list():
		assert_false(str(p["name"]).contains("hull_down"), "SimRules.%s" % p["name"])
		assert_false(str(p["name"]).contains("low_cover"), "SimRules.%s" % p["name"])
	for p in m.rules.armour.get_property_list():
		var n := str(p["name"])
		for gone: String in ["partial_r_min", "partial_min_mult", "partial_curve_exp", "he_splash_damage_mult", "he_armour_factor",
				"he_reference_mm"]:
			assert_ne(n, gone, "ArmourRules.%s is gone" % n)
	assert_true(m.rules.armour.damage_curve.size() >= 2)
	assert_false(ShellAim.new().has_method("hull_down"), "ShellAim.hull_down is gone")
	assert_false(Shells.new().has_method("low_cover_blocks"), "Shells.low_cover_blocks is gone")
	var real := DataDB.new()
	assert_eq(real.load_dir("res://data"), PackedStringArray())
	assert_false((real.rules("sim")["shells"] as Dictionary).has("low_cover_m"))
	assert_false((real.rules("sim")["shells"] as Dictionary).has("hull_down_vertical_mult"))
	assert_false((real.rules("armour") as Dictionary).has("partial_r_min"))
	assert_true((real.rules("armour") as Dictionary).has("damage_curve"))
	assert_false((real.view("hud") as Dictionary).has("hull_down_tag"))


# --- aim and spread ---------------------------------------------------------------------------------------------------

func test_the_aimed_height_and_the_elevation_error_ignore_walls() -> void:
	var open := _errors(_scene(), Vector2.ZERO, 40)
	var low := _errors(_scene(_wall("low")), Vector2.ZERO, 40)
	var widest := 0.0
	for i in open.size():
		widest = maxf(widest, absf(open[i]))
		assert_almost_eq(low[i], open[i], 1e-12, "shot %d: the same draw, the same error with a wall in front" % i)
	assert_gt(widest, 0.001, "sanity: there is a vertical error")
	var e := _scene(_wall("low")).step({0: TankCommand.make(0.0, 0.0, Vector2.ZERO, true)})
	var shot := SimTestUtil.of_type(e, &"shot_fired")[0]
	assert_almost_eq(float(shot.data["aim_height"]), 0.75, 1e-6, "the hull centre, not the turret")


func test_vertical_mult_and_cone() -> void:
	var m := _scene()
	assert_almost_eq(ShellAim.vertical_mult(m.rules), 0.5, 1e-9)
	var t := m.state.tanks[0]
	assert_almost_eq(Gun.vertical_cone_rad(t, m.rules), Gun.cone_rad(t) * 0.5, 1e-12)
	assert_almost_eq(Gun.vertical_dispersion_deg(t, m.rules), Gun.dispersion_deg(t) * 0.5, 1e-9)


func test_hit_chance_values() -> void:
	var m := _scene()
	var def := m.defs[1]
	assert_eq(ShellAim.hit_chance(def, 80.0, 0.0, m.rules), 1.0, "no spread: aimed at the hull centre: hits")
	# 80 m, 4 deg: cone +-0.5 x 4 deg; everything up to the turret top (2.2 m) hits, the rest flies over
	var cone := deg_to_rad(4.0) * 0.5
	var expect := (atan((TURRET_TOP - 0.75) / 80.0) + cone) / (2.0 * cone)
	assert_almost_eq(ShellAim.hit_chance(def, 80.0, deg_to_rad(4.0), m.rules), expect, 1e-9)
	assert_eq(ShellAim.hit_chance(def, 0.0, deg_to_rad(4.0), m.rules), 1.0, "no distance: no vertical error")
	# a casemate's top is its hull height 1.5, aimed at 0.75
	var c := SimTestUtil.new_match({}, [[0, "t_med"], [1, "t_case"]])
	assert_almost_eq(ShellAim.hit_chance(c.defs[1], 80.0, deg_to_rad(4.0), c.rules),
			(atan(0.75 / 80.0) + cone) / (2.0 * cone), 1e-9)


func test_hit_chance_never_rises_with_distance() -> void:
	var m := _scene()
	var def := m.defs[1]
	var prev := 2.0
	for d in range(10, 260, 10):
		var c := ShellAim.hit_chance(def, float(d), deg_to_rad(0.5), m.rules)
		assert_true(c >= 0.0 and c <= 1.0, "a share")
		assert_lte(c, prev + 1e-9, "distance %d" % d)
		prev = c


func test_expected_vs_tank_reports_the_hit_chance() -> void:
	var m := _scene()
	var shooter := m.state.tanks[0]
	var target := m.state.tanks[1]
	var gun := shooter.def.gun
	var plain := Armour.expected_vs_tank(gun, shooter.pivot(), target, m.rules.armour)
	assert_eq(plain["hit_chance"], 1.0, "no sim rules: 1")
	var open := Armour.expected_vs_tank(gun, shooter.pivot(), target, m.rules.armour, "ap", Vector2.INF, m.rules)
	assert_eq(open["part"], "hull")
	var d := shooter.pivot().distance_to(target.pos)
	assert_almost_eq(float(open["hit_chance"]), ShellAim.hit_chance(target.def, d, gun.base_disp_rad, m.rules), 1e-12)
	assert_almost_eq(float(open["turret_share"]), ShellAim.turret_share(target.def, d, gun.base_disp_rad, m.rules), 1e-12)


# --- the muzzle ---------------------------------------------------------------------------------------------------

func test_muzzle_is_pivot_plus_barrel_along_the_turret_yaw() -> void:
	var m := _scene()
	var t := m.state.tanks[0]   # heading north, turret north: pivot 0.5 ahead, barrel 3 m
	assert_almost_eq(t.muzzle(), t.pivot() + SimMath.dir(t.turret_yaw) * 3.0, Vector2(1e-5, 1e-5))
	t.turret_yaw = deg_to_rad(90.0)
	assert_almost_eq(t.muzzle(), t.pivot() + Vector2(3.0, 0.0), Vector2(1e-4, 1e-4), "follows the turret, not the hull")
	assert_almost_eq(t.muzzle().distance_to(t.pivot()), t.def.barrel_length_m, 1e-5)


# --- determinism ---------------------------------------------------------------------------------------------------

func _log(m: Match) -> String:
	var parts: Array[String] = []
	for e in m.event_log:
		parts.append(JSON.stringify(e.to_dict(), "", true))
	return "\n".join(parts)


func _play(seed_value: int) -> Match:
	var opts := _wall("low")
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


func test_same_seed_gives_the_same_log_and_hash_and_the_log_has_no_hull_down() -> void:
	var a := _play(5)
	var b := _play(5)
	var c := _play(6)
	var log := _log(a)
	assert_false(log.contains("hull_down"), "no hull-down anywhere in the log")
	assert_true(log.contains("shell_hit"), "there were hits")
	assert_eq(log, _log(b))
	assert_eq(a.state_hash(), b.state_hash())
	assert_ne(log, _log(c))


# --- bots -----------------------------------------------------------------------------------------------------------

func test_bots_never_choose_a_hull_down_behaviour_on_the_duel_arena() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	var allowed: Array[StringName] = [DuelBot.ENGAGE, DuelBot.FLANK, DuelBot.COVER, DuelBot.PUSH, DuelBot.RETREAT, DuelBot.SEARCH]
	var seen := {}
	for seed_value in [1, 2, 3]:
		for start in ["headon", "flank"]:
			var setup := MatchSetup.new()
			setup.map_id = "duel_arena"
			setup.start = start
			setup.add_seat(0, "pz4g")
			setup.add_seat(1, "m4_75")
			var m := Match.new(db, setup, seed_value)
			var b0 := DuelBot.new(db, m, 0, "normal")
			var b1 := DuelBot.new(db, m, 1, "hard")
			for i in 900:
				m.step({0: b0.command_for_tick(m), 1: b1.command_for_tick(m)})
				seen[b0.last_behaviour] = true
				seen[b1.last_behaviour] = true
			assert_false(b0.behaviour_ticks.has(&"hull_down"), "no counter")
			assert_false(b1.behaviour_ticks.has(&"hull_down"), "no counter")
			assert_eq(b0.errors, PackedStringArray())
	for b: StringName in seen:
		assert_true(b in allowed, "behaviour %s is a known one" % b)
	assert_false(seen.has(&"hull_down"))
	assert_gt(seen.size(), 1, "the bots did more than one thing")

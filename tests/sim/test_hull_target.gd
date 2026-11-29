extends GutTest
## ADR 0015 "The hull is the main target" under the ballistic shells of ADR 0020: aimed height and the intended target,
## the elevation error (the old vertical spread), the part a flat shell at a given height hits (hull / turret / over:
## manual shells with no gravity), casemates, tick-phase independence, determinism.
## Test tanks (sim_test_util): hull 6 x 3 x 1.5 m high, turret 2 x 2 from 1.5 to 2.2 m (pivot +0.5), casemate `t_case`
## hull 1.5 m. Rules fixture: aim_hull_frac 0.5 (hull centre 0.75 m), turret centre 1.85 m, snap 6 m, default aim
## height 1.2 m, vertical dispersion mult 0.5, low_cover_m 12. Shells: 300 m/s = 10 m per tick.

const HULL_H: float = 1.5
const TURRET_TOP: float = 2.2


func after_each() -> void:
	SimTestUtil.cleanup()


func _box(id: String, height: String, center: Vector2, w: float = 10.0, d: float = 1.0) -> Dictionary:
	return {"map_mut": func(m: Dictionary) -> void: m["obstacles"].append(SimTestUtil.box(id, height, center, w, d))}


## Shooter (tank 0) at `shooter` facing north, target (tank 1) at the origin facing south.
func _scene(opts: Dictionary = {}, shooter: Vector2 = Vector2(0, 40), target: Vector2 = Vector2.ZERO) -> Match:
	var m := SimTestUtil.new_match(opts)
	SimTestUtil.place(m, 0, shooter, 0.0)
	SimTestUtil.place(m, 1, target, 180.0)
	return m


## Three seats: `teams` (e.g. [0, 1, 1]) of t_med; the start gets places for them.
func _three(teams: Array) -> Match:
	var opts := {"map_mut": func(d: Dictionary) -> void:
		d["starts"]["a"].append({"team": 0, "pos": [-50, 50], "heading_deg": 0})
		d["starts"]["a"].append({"team": 1, "pos": [50, -50], "heading_deg": 180})}
	var seats: Array = []
	for t: int in teams:
		seats.append([t, "t_med"])
	return SimTestUtil.new_match(opts, seats)


func _fire(m: Match, aim: Vector2) -> Array[SimEvent]:
	return m.step({0: TankCommand.make(0.0, 0.0, aim, true)})


func _shot(events: Array[SimEvent]) -> SimEvent:
	return SimTestUtil.of_type(events, &"shot_fired")[0]


## A flat shell (no gravity, no climb) of tank 0 at [param height] flying along [param heading_deg].
func _manual_shell(m: Match, pos: Vector2, height: float, heading_deg: float = 0.0) -> ShellState:
	var s := ShellState.make(0, pos, height, SimMath.dir(deg_to_rad(heading_deg)), m.defs[0].gun.shell_speed_mps)
	s.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	m.state.shells.append(s)
	return s


func _run(m: Match, ticks: int = 20) -> Array[SimEvent]:
	var events: Array[SimEvent] = []
	for i in ticks:
		events.append_array(m.step({}))
	return events


func _hits(events: Array[SimEvent]) -> Array[SimEvent]:
	return SimTestUtil.of_type(events, &"shell_hit")


# --- aimed height and the intended target ----------------------------------------------------------------------

func test_aim_snaps_to_the_tank_near_the_aim_point() -> void:
	var m := _scene()
	var e := _shot(_fire(m, Vector2(4.0, 0.0)))   # 4 m beside the hull centre: within the 6 m snap
	assert_eq(e.data["aim_target"], 1)
	assert_almost_eq(float(e.data["aim_height"]), 0.5 * HULL_H, 1e-6, "hull centre of mass")
	assert_almost_eq(float(e.data["hit_height"]), 0.5 * HULL_H, 1e-6, "no dispersion: no vertical error")
	assert_false(e.data["hull_down"])


func test_snap_boundary_is_inclusive_and_nearest_tank_wins() -> void:
	var m := _scene()
	assert_eq(ShellAim.intended_target(m.state, m.state.tanks[0], Vector2(6.0, 0.0), m.rules), m.state.tanks[1], "exactly 6 m")
	assert_null(ShellAim.intended_target(m.state, m.state.tanks[0], Vector2(6.01, 0.0), m.rules), "6.01 m: none")
	var m3 := _three([0, 1, 1])
	m3.state.tanks[1].pos = Vector2(0, 0)
	m3.state.tanks[2].pos = Vector2(8, 0)
	var near := ShellAim.intended_target(m3.state, m3.state.tanks[0], Vector2(5, 0), m3.rules)
	assert_eq(near.id, 2, "5 m from tank 2 (3 m), 5 m from tank 1: the closer one; here tank 2 at 3 m")
	var tie := ShellAim.intended_target(m3.state, m3.state.tanks[0], Vector2(4, 0), m3.rules)
	assert_eq(tie.id, 1, "an exact tie goes to the lower id")


func test_friends_and_wrecks_are_not_intended_targets() -> void:
	var m := _three([0, 0, 1])
	SimTestUtil.place(m, 1, Vector2(0, 0), 0.0)
	SimTestUtil.place(m, 2, Vector2(30, 0), 180.0)
	assert_null(ShellAim.intended_target(m.state, m.state.tanks[0], Vector2(1, 0), m.rules), "a friend is no target")
	m.state.tanks[2].alive = false
	assert_null(ShellAim.intended_target(m.state, m.state.tanks[0], Vector2(30, 0), m.rules), "a dead tank is none")


func test_default_aim_height_when_no_tank_is_near_the_aim_point() -> void:
	var m := _scene()
	var e := _shot(_fire(m, Vector2(0.0, -1000.0)))
	assert_eq(e.data["aim_target"], -1)
	assert_almost_eq(float(e.data["aim_height"]), 1.2, 1e-6)
	assert_almost_eq(float(e.data["hit_height"]), 1.2, 1e-6)
	var custom := _scene({"sim_mut": func(d: Dictionary) -> void: d["shells"]["default_aim_height_m"] = 2.0})
	assert_almost_eq(float(_shot(_fire(custom, Vector2(0.0, -1000.0))).data["hit_height"]), 2.0, 1e-6, "from the data")


func test_hull_down_target_is_aimed_at_the_turret_centre() -> void:
	# hedge z 9.5..10.5, hull front at z = 3: 6.5 m behind the wall (<= 12): hull-down
	var m := _scene(_box("hedge", "low", Vector2(0, 10)))
	var e := _shot(_fire(m, Vector2(0.0, 0.0)))
	assert_true(e.data["hull_down"])
	assert_almost_eq(float(e.data["aim_height"]), 1.5 + 0.35, 1e-6, "turret ring 1.5 + half the turret height 0.7")
	# the same wall far in front of the tank (hull entry 46.5 m behind it): not hull-down
	var far := _scene(_box("hedge", "low", Vector2(0, 10)), Vector2(0, 40), Vector2(0, -40))
	var f := _shot(_fire(far, Vector2(0.0, -40.0)))
	assert_false(f.data["hull_down"])
	assert_almost_eq(float(f.data["aim_height"]), 0.75, 1e-6)
	# a high wall is not "low cover": it never makes the aim switch to the turret
	var high := _scene(_box("house", "high", Vector2(0, 10)))
	assert_false(_shot(_fire(high, Vector2(0.0, 0.0))).data["hull_down"])


func test_hull_down_boundary_follows_low_cover_m() -> void:
	# wall exit at z = 10.5 - gap: the hull front is at z = 3, so the wall at z 15 +- 0.5 ends 11.5 m before: covered;
	# at z 16 +- 0.5: 12.5 m: exposed (12 m is inclusive, as in ADR 0014)
	var covered := _scene(_box("w", "low", Vector2(0, 14.5)))   # exit at z = 14.0 .. travelling south the exit is the z = 14 face
	assert_true(ShellAim.hull_down(covered.state.map, Vector2(0, 40), covered.state.tanks[1], covered.rules), "11 m")
	var edge := _scene(_box("w", "low", Vector2(0, 15.5)))   # the exit face is z = 15: 12 m
	assert_true(ShellAim.hull_down(edge.state.map, Vector2(0, 40), edge.state.tanks[1], edge.rules), "exactly 12 m")
	var exposed := _scene(_box("w", "low", Vector2(0, 15.6)))   # exit at z = 15.1: 12.1 m
	assert_false(ShellAim.hull_down(exposed.state.map, Vector2(0, 40), exposed.state.tanks[1], exposed.rules), "12.1 m")


func test_casemate_is_never_aimed_at_a_turret() -> void:
	var m := SimTestUtil.new_match(_box("hedge", "low", Vector2(0, 10)), [[0, "t_med"], [1, "t_case"]])
	SimTestUtil.place(m, 0, Vector2(0, 40), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, 0), 180.0)
	var e := _shot(_fire(m, Vector2(0.0, 0.0)))
	assert_false(e.data["hull_down"])
	assert_almost_eq(float(e.data["aim_height"]), 0.75, 1e-6)


# --- vertical spread ---------------------------------------------------------------------------------------------

func _spread(m: Match, aim: Vector2, shots: int, bloom: float = 0.0) -> float:
	var t := m.state.tanks[0]
	var biggest := 0.0
	for i in shots:
		t.reload_left_s = 0.0
		t.bloom_rad = bloom
		t.aim_point = aim
		t.has_aim = true
		var shell := Gun.update(t, true, 0.0, m.rules, m.state.rng, m.state)
		biggest = maxf(biggest, absf(shell.hit_height - shell.aim_height))
	return biggest


func test_vertical_error_grows_with_distance() -> void:
	var opts := {"gun_mut": func(g: Dictionary) -> void: g["dispersion"]["base_deg"] = 2.0}
	var near := _scene(opts, Vector2(0, 40), Vector2(0, 0))
	var far := _scene(opts, Vector2(0, 120), Vector2(0, 0))
	var s_near := _spread(near, Vector2(0, 0), 200)
	var s_far := _spread(far, Vector2(0, 0), 200)
	assert_gt(s_near, 0.1, "there is a vertical error")
	assert_gt(s_far, 2.0 * s_near, "three times the distance, about three times the error")
	# about distance x tan(base cone x mult) = 36.5 m x tan(1 deg) at most at 40 m (muzzle is 3.5 m ahead of the pivot); the
	# elevation error acts through the arc, so allow a few percent
	assert_lte(s_near, 36.5 * tan(deg_to_rad(1.0)) * 1.05)


func test_vertical_error_grows_with_dispersion_state() -> void:
	var opts := {"gun_mut": func(g: Dictionary) -> void: g["dispersion"]["base_deg"] = 1.0}
	var calm := _spread(_scene(opts), Vector2(0, 0), 200)
	var bloomed := _spread(_scene(opts), Vector2(0, 0), 200, deg_to_rad(3.0))
	assert_gt(bloomed, 2.0 * calm, "moving / turret-turn bloom widens the vertical cone too")


func test_vertical_error_goes_up_and_down() -> void:
	var m := _scene({"gun_mut": func(g: Dictionary) -> void: g["dispersion"]["base_deg"] = 2.0})
	var t := m.state.tanks[0]
	var up := 0
	var down := 0
	for i in 100:
		t.reload_left_s = 0.0
		t.aim_point = Vector2.ZERO
		t.has_aim = true
		var shell := Gun.update(t, true, 0.0, m.rules, m.state.rng, m.state)
		if shell.hit_height > shell.aim_height:
			up += 1
		else:
			down += 1
	assert_gt(up, 20)
	assert_gt(down, 20)


func test_vertical_mult_zero_means_a_flat_shot() -> void:
	var m := _scene({"gun_mut": func(g: Dictionary) -> void: g["dispersion"]["base_deg"] = 2.0,
		"sim_mut": func(d: Dictionary) -> void: d["shells"]["vertical_dispersion_mult"] = 0.0})
	assert_almost_eq(_spread(m, Vector2.ZERO, 50), 0.0, 1e-9)


func test_turret_share_from_the_cone() -> void:
	var m := _scene()
	var def := m.defs[1]
	assert_eq(ShellAim.turret_share(def, 80.0, 0.0, false, m.rules), 0.0, "no spread: the aimed height is the hull")
	assert_eq(ShellAim.turret_share(def, 80.0, 0.0, true, m.rules), 1.0, "no spread, hull-down: the turret centre")
	assert_eq(ShellAim.turret_share(def, 80.0, deg_to_rad(1.0), false, m.rules), 0.0, "cone (0.5 deg) too narrow to reach the turret band at 80 m")
	var wide := ShellAim.turret_share(def, 80.0, deg_to_rad(4.0), false, m.rules)
	assert_gt(wide, 0.0, "a wider cone reaches it")
	assert_lt(wide, 0.5)
	# 80 m, cone +-0.035 rad: band 1.5..2.2 m over a 0.75 m aim is atan(0.75/80) .. atan(1.45/80): 0.00937 .. 0.01812
	assert_almost_eq(wide, (atan(1.45 / 80.0) - atan(0.75 / 80.0)) / (2.0 * deg_to_rad(4.0) * 0.5), 1e-6)
	assert_eq(ShellAim.turret_share(m.defs[1], 0.0, deg_to_rad(2.0), false, m.rules), 0.0, "no distance, no share")
	var c := SimTestUtil.new_match({}, [[0, "t_med"], [1, "t_case"]])
	assert_eq(ShellAim.turret_share(c.defs[1], 80.0, deg_to_rad(2.0), false, c.rules), 0.0, "casemates have no turret band")


# --- hit height -> part ----------------------------------------------------------------------------------------

func test_tank_hit_box_borders() -> void:
	var m := _scene()
	var tank := m.state.tanks[1]
	var z0 := 30.0
	var cases := [[1.0, "hull"], [HULL_H, "hull"], [HULL_H + 0.001, "turret"], [TURRET_TOP, "turret"], [TURRET_TOP + 0.001, ""]]
	for c: Array in cases:
		var hit := Shells.tank_hit(tank, Vector3(0, c[0], z0), Vector3(0, c[0], -z0))
		if c[1] == "":
			assert_true(hit.is_empty(), "above the turret top (%.3f): passes over" % c[0])
		else:
			assert_eq(hit["part"], c[1], "height %.3f" % c[0])
	assert_true(Shells.tank_hit(tank, Vector3(1.2, 1.8, z0), Vector3(1.2, 1.8, -z0)).is_empty(), "over the hull beside the turret")
	assert_eq(Shells.tank_hit(tank, Vector3(1.2, 1.0, z0), Vector3(1.2, 1.0, -z0))["part"], "hull")


func test_shell_exactly_at_hull_height_is_a_hull_hit_through_the_turret_line() -> void:
	var m := _scene()
	_manual_shell(m, Vector2(0, 30), HULL_H)
	var hits := _hits(_run(m))
	assert_eq(hits.size(), 1)
	assert_eq(hits[0].data["part"], "hull")
	assert_almost_eq(float(hits[0].data["hit_height"]), HULL_H, 1e-6)


func test_shell_above_hull_height_crossing_the_turret_is_a_turret_hit() -> void:
	var m := _scene()
	_manual_shell(m, Vector2(0, 30), HULL_H + 0.01)
	var hits := _hits(_run(m))
	assert_eq(hits[0].data["part"], "turret")
	assert_eq(hits[0].data["face"], "front")


func test_shell_exactly_at_turret_top_is_a_turret_hit_and_above_it_passes_over() -> void:
	var m := _scene()
	_manual_shell(m, Vector2(0, 30), TURRET_TOP)
	assert_eq(_hits(_run(m))[0].data["part"], "turret")
	var over := _scene()
	_manual_shell(over, Vector2(0, 30), TURRET_TOP + 0.01)
	var events := _run(over)
	assert_eq(_hits(events).size(), 0, "flew over the whole tank")
	assert_eq(over.state.tanks[1].hp, over.state.tanks[1].max_hp)
	var ex := SimTestUtil.of_type(events, &"shell_expired")
	assert_eq(ex.size(), 1)
	assert_eq(ex[0].data["over"], 1, "the event counts the tank it passed over")
	assert_almost_eq(float(ex[0].data["hit_height"]), TURRET_TOP + 0.01, 1e-6)


func test_shell_above_hull_beside_the_turret_passes_over_the_hull() -> void:
	var m := _scene()
	_manual_shell(m, Vector2(1.2, 30), 1.8)   # x = 1.2: beside the turret (x +-1) but over the hull
	var events := _run(m)
	assert_eq(_hits(events).size(), 0)
	assert_eq(m.state.tanks[1].hp, m.state.tanks[1].max_hp)
	assert_eq(SimTestUtil.of_type(events, &"shell_expired")[0].data["over"], 1)


func test_shell_passing_over_a_tank_can_hit_a_tank_behind() -> void:
	# tank 1 at the origin (line x = 1.2 passes beside its turret), tank 2 behind it with its turret on that line
	var m := _three([0, 1, 1])
	SimTestUtil.place(m, 0, Vector2(1.2, 60), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, 0), 180.0)
	SimTestUtil.place(m, 2, Vector2(1.2, -30), 180.0)
	_manual_shell(m, Vector2(1.2, 40), 1.8)
	var hits := _hits(_run(m, 30))
	assert_eq(hits.size(), 1)
	assert_eq(hits[0].data["target"], 2, "over tank 1, into the turret of tank 2")
	assert_eq(hits[0].data["part"], "turret")
	assert_eq(hits[0].data["over"], 1)
	assert_eq(m.state.tanks[1].hp, m.state.tanks[1].max_hp)


func test_shell_passing_over_a_tank_still_hits_a_high_obstacle_behind() -> void:
	var m := _scene(_box("house", "high", Vector2(0, -20), 20.0, 2.0))
	_manual_shell(m, Vector2(0, 30), 3.0)
	var ex := SimTestUtil.of_type(_run(m, 30), &"shell_expired")
	assert_eq(ex[0].data["reason"], "obstacle", "high obstacles block every height")
	assert_eq(ex[0].data["over"], 1)


func test_a_tank_behind_a_nearer_obstacle_is_not_counted_as_passed_over() -> void:
	var m := _scene(_box("house", "high", Vector2(0, 10), 20.0, 2.0))
	_manual_shell(m, Vector2(0, 30), 3.0)
	var ex := SimTestUtil.of_type(_run(m, 30), &"shell_expired")
	assert_eq(ex[0].data["reason"], "obstacle")
	assert_eq(ex[0].data["over"], 0, "stopped by the house before reaching the tank")


func test_a_pass_over_is_counted_once_however_many_ticks_it_spends_in_the_hull() -> void:
	var m := _scene()
	var s := _manual_shell(m, Vector2(1.2, 30), 1.8)
	_run(m, 15)
	assert_eq(s.over_ids.size(), 1)
	assert_eq(s.over_ids[0], 1)


func test_low_wall_is_ignored_by_a_shell_above_the_hull() -> void:
	# ADR 0020: a low obstacle is 1.0 m high: a shell above it flies on, one below it is stopped
	var m := _scene(_box("hedge", "low", Vector2(0, 10)))
	_manual_shell(m, Vector2(0, 30), 1.8)
	var events := _run(m)
	assert_eq(_hits(events)[0].data["part"], "turret")
	assert_eq(SimTestUtil.of_type(events, &"shell_expired").size(), 0)
	var m2 := _scene(_box("hedge", "low", Vector2(0, 10)))
	_manual_shell(m2, Vector2(1.2, 30), 0.9)   # a low shell beside the turret: stopped by the 1.0 m wall
	assert_eq(SimTestUtil.of_type(_run(m2), &"shell_expired")[0].data["reason"], "low_cover")


func test_hull_down_target_hit_at_the_turret_when_the_shooter_aims_at_it() -> void:
	# the whole chain: wall in front, shot aimed at the tank, no dispersion: aimed at the turret centre = a turret hit
	var m := _scene(_box("hedge", "low", Vector2(0, 10)))
	var events := _fire(m, Vector2.ZERO)
	events.append_array(_run(m, 20))
	var hits := _hits(events)
	assert_eq(hits.size(), 1)
	assert_eq(hits[0].data["part"], "turret")
	assert_almost_eq(float(hits[0].data["hit_height"]), 1.85, 0.05, "the arc passes through the aimed turret centre")
	# the same shot from a tank not behind a wall: a hull hit
	var open := _scene()
	var e2 := _fire(open, Vector2.ZERO)
	e2.append_array(_run(open, 20))
	assert_eq(_hits(e2)[0].data["part"], "hull")


# --- casemates --------------------------------------------------------------------------------------------------

func _casemate_scene() -> Match:
	var m := SimTestUtil.new_match({}, [[0, "t_med"], [1, "t_case"]])
	SimTestUtil.place(m, 0, Vector2(0, 40), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, 0), 180.0)
	return m


func test_casemate_takes_everything_up_to_its_height_as_hull_and_nothing_above() -> void:
	for h: float in [0.2, 1.0, HULL_H]:
		var m := _casemate_scene()
		_manual_shell(m, Vector2(0, 30), h)
		var hits := _hits(_run(m))
		assert_eq(hits.size(), 1, "height %.2f" % h)
		assert_eq(hits[0].data["part"], "hull", "height %.2f" % h)
	var over := _casemate_scene()
	_manual_shell(over, Vector2(0, 30), HULL_H + 0.01)
	var events := _run(over)
	assert_eq(_hits(events).size(), 0, "above the superstructure")
	assert_eq(SimTestUtil.of_type(events, &"shell_expired")[0].data["over"], 1)


# --- tick-phase independence --------------------------------------------------------------------------------------

func test_part_and_entry_point_do_not_depend_on_the_tick_phase() -> void:
	# a shell starting 3.1 .. 12.1 m before the hull front sees every position of the 10 m segments
	var cases := [[0.0, 1.0, "hull"], [0.0, 1.8, "turret"], [1.2, 1.8, "over"], [1.2, 1.0, "hull"], [0.0, 2.5, "over"]]
	for c: Array in cases:
		var first_point := Vector2.ZERO
		for phase in 10:
			var m := _scene({}, Vector2(0, 80), Vector2(0, 0))
			_manual_shell(m, Vector2(float(c[0]), 3.1 + float(phase)), float(c[1]))
			var events := _run(m, 30)
			var label := "x %.1f h %.1f phase %d" % [c[0], c[1], phase]
			if c[2] == "over":
				assert_eq(_hits(events).size(), 0, label)
				assert_eq(SimTestUtil.of_type(events, &"shell_expired")[0].data["over"], 1, label)
				continue
			var hits := _hits(events)
			assert_eq(hits.size(), 1, label)
			assert_eq(hits[0].data["part"], c[2], label)
			var p: Array = hits[0].data["point"]
			if phase == 0:
				first_point = Vector2(float(p[0]), float(p[1]))
			assert_almost_eq(float(p[1]), first_point.y, 1e-3, "entry point " + label)


func test_distance_of_a_turret_hit_is_the_turret_entry_whatever_the_phase() -> void:
	for phase in 10:
		var m := _scene({}, Vector2(0, 80), Vector2(0, 0))
		var start := 3.1 + float(phase)
		_manual_shell(m, Vector2(0, start), 1.8)
		var hits := _hits(_run(m, 30))
		assert_almost_eq(float(hits[0].data["distance"]), start - 1.5, 1e-3, "turret front plane z = 1.5, phase %d" % phase)


# --- events, hash, determinism -------------------------------------------------------------------------------------

func test_events_carry_the_hit_height_and_keep_their_old_fields() -> void:
	var m := _scene()
	var events := _fire(m, Vector2.ZERO)
	events.append_array(_run(m, 20))
	var shot := _shot(events)
	for key: String in ["tank", "shell", "pos", "dir", "ammo", "hit_height", "aim_target", "aim_height", "hull_down",
			"elevation_deg", "reachable", "clamped"]:
		assert_true(shot.data.has(key), "shot_fired.%s" % key)
	var hit := _hits(events)[0]
	for key: String in ["shell", "owner", "target", "part", "face", "impact_deg", "theta_deg", "effective_mm", "pen",
			"distance", "r", "result", "damage", "hp", "point", "hit_height", "over", "over_obstacle"]:
		assert_true(hit.data.has(key), "shell_hit.%s" % key)
	assert_almost_eq(float(hit.data["hit_height"]), float(shot.data["hit_height"]), 0.2, "the shot is aimed at the hull centre; it meets the front face a little before, the arc is still coming down")


func test_hit_height_is_part_of_the_state_hash() -> void:
	var a := _scene()
	_manual_shell(a, Vector2(0, 60), 1.0)
	var b := _scene()
	_manual_shell(b, Vector2(0, 60), 1.8)
	assert_ne(a.state_hash(), b.state_hash())


func _log(m: Match) -> String:
	var parts: Array[String] = []
	for e in m.event_log:
		parts.append(JSON.stringify(e.to_dict(), "", true))
	return "\n".join(parts)


## Both tanks fire whenever loaded while tank 0 drives, with real dispersion: uses both rng draws every shot.
func _play(seed_value: int) -> Match:
	var opts := {"gun_mut": func(g: Dictionary) -> void:
		g["dispersion"]["base_deg"] = 1.0
		g["dispersion"]["moving_add_deg"] = 2.0
		g["reload_s"] = 1.0}
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.add_seat(0, "t_med")
	setup.add_seat(1, "t_med")
	var m := Match.new(SimTestUtil.new_db(opts), setup, seed_value)
	for i in 600:
		var a := m.state.tanks[0]
		var b := m.state.tanks[1]
		m.step({
			0: TankCommand.make(0.6, 0.2 * sin(float(i) * 0.05), b.pos, true),
			1: TankCommand.make(0.0, 0.0, a.pos, true),
		})
	return m


func test_same_seed_gives_the_same_log_and_hash_and_another_seed_differs() -> void:
	var a := _play(11)
	var b := _play(11)
	var c := _play(12)
	assert_gt(SimTestUtil.of_type(a.event_log, &"shell_hit").size() + SimTestUtil.of_type(a.event_log, &"shell_expired").size(), 5, "sanity: shots flew")
	assert_eq(_log(a), _log(b))
	assert_eq(a.state_hash(), b.state_hash())
	assert_ne(_log(a), _log(c))
	assert_ne(a.state_hash(), c.state_hash())


# --- turret box offset (B018, `shape.turret.box_offset_m`) -------------------------------------------------------

func _offset_opts(offset: float) -> Dictionary:
	return {"tank_mut": func(_id: String, t: Dictionary) -> void:
		if (t["shape"] as Dictionary).has("turret"):
			t["shape"]["turret"]["box_offset_m"] = offset}


func test_turret_box_centre_follows_box_offset_along_the_turret_axis() -> void:
	var plain := _scene()
	var t0 := plain.state.tanks[1]   # at the origin facing south (+z): pivot at (0, 0.5)
	assert_eq(t0.def.turret_box_offset_m, 0.0, "default: the box is centred on the pivot")
	assert_almost_eq(t0.turret_obb().center, t0.pivot(), Vector2(1e-5, 1e-5))
	var m := _scene(_offset_opts(1.0))
	var t := m.state.tanks[1]
	assert_almost_eq(t.turret_obb().center, Vector2(0, 1.5), Vector2(1e-5, 1e-5), "1 m ahead of the pivot along the turret axis")
	t.turret_yaw = deg_to_rad(90.0)   # turret turned east: the offset turns with it, the pivot stays
	assert_almost_eq(t.turret_obb().center, t.pivot() + Vector2(1.0, 0.0), Vector2(1e-5, 1e-5))
	var behind := _scene(_offset_opts(-1.0)).state.tanks[1]
	assert_almost_eq(behind.turret_obb().center, Vector2(0, -0.5), Vector2(1e-5, 1e-5), "negative: behind the pivot")


func test_bound_radius_covers_an_offset_turret() -> void:
	var def := _scene(_offset_opts(5.0)).defs[1]
	assert_almost_eq(def.bound_radius_m, 0.5 + 5.0 + 0.5 * Vector2(2.0, 2.0).length(), 1e-5)
	assert_almost_eq(_scene().defs[1].bound_radius_m, 0.5 * Vector2(6.0, 3.0).length(), 1e-5, "no offset: the hull decides")


func test_shell_hits_the_turret_only_where_the_offset_box_is() -> void:
	# an eastbound shell 1.8 m high at z = 2.2: the turret box spans z -0.5 .. 1.5 (centred on the pivot, z 0.5) and
	# 0.5 .. 2.5 with a 1 m offset toward the front; the hull (z -3 .. 3) is below the shell either way
	var plain := _scene()
	_manual_shell(plain, Vector2(-30, 2.2), 1.8, 90.0)
	var events := _run(plain)
	assert_eq(_hits(events).size(), 0, "without the offset the shell passes over the hull beside the turret")
	assert_eq(plain.state.tanks[1].hp, plain.state.tanks[1].max_hp)
	var m := _scene(_offset_opts(1.0))
	_manual_shell(m, Vector2(-30, 2.2), 1.8, 90.0)
	var hits := _hits(_run(m))
	assert_eq(hits.size(), 1, "with the offset the box is there")
	assert_eq(hits[0].data["part"], "turret")
	assert_eq(hits[0].data["face"], "side")
	# and the same shell at z = -0.3 hits the plain turret but misses the offset one
	var plain2 := _scene()
	_manual_shell(plain2, Vector2(-30, -0.3), 1.8, 90.0)
	assert_eq(_hits(_run(plain2)).size(), 1)
	var m2 := _scene(_offset_opts(1.0))
	_manual_shell(m2, Vector2(-30, -0.3), 1.8, 90.0)
	assert_eq(_hits(_run(m2)).size(), 0, "z = -0.3 is behind the moved box (0.5 .. 2.5)")


func test_armour_query_uses_the_offset_turret_box() -> void:
	var m := _scene(_offset_opts(1.0), Vector2(0, 40))
	var shooter := m.state.tanks[0]
	var target := m.state.tanks[1]
	var e := Armour.expected_vs_tank(shooter.def.gun, shooter.pivot(), target, m.rules.armour, "ap", Vector2.INF, true)
	assert_true(e["hit"])
	assert_eq(e["part"], "turret")
	# the line runs to the pivot and enters the moved box through its front face 1.5 m beyond the pivot's front-face entry
	var plain := _scene({}, Vector2(0, 40))
	var e0 := Armour.expected_vs_tank(plain.state.tanks[0].def.gun, plain.state.tanks[0].pivot(), plain.state.tanks[1],
		plain.rules.armour, "ap", Vector2.INF, true)
	assert_almost_eq(float(e0["distance"]) - float(e["distance"]), 1.0, 1e-4, "entry 1 m nearer the shooter")

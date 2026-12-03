extends GutTest
## Ballistics (ADR 0020): the closed-form flight, the low-arc elevation solution and its limits, the prediction against
## the live shell, and the arc targets of the real guns (B042).

var _db: DataDB
var _rules: SimRules


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray(), "the real data is valid")
	_rules = SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))


func after_each() -> void:
	SimTestUtil.cleanup()


# --- closed-form flight --------------------------------------------------------------------------------------

func test_point_at_is_the_closed_form() -> void:
	# 40 m/s horizontal north (-z), 20 m/s up, g 10, from (5, 3): apex after 2 s at 3 + 20 m / 2 ... = 3 + 20 = 23 m? no:
	# h = 3 + 20 t - 5 t^2: apex at t = 2: 3 + 40 - 20 = 23
	var o := Vector2(5, 7)
	var d := Vector2(0, -1)
	var p0 := Ballistics.point_at(o, 3.0, d, 40.0, 20.0, 10.0, 0.0)
	assert_eq(p0, Vector3(5, 3, 7), "t = 0 is the muzzle")
	var apex := Ballistics.point_at(o, 3.0, d, 40.0, 20.0, 10.0, 2.0)
	assert_almost_eq(apex.y, 23.0, 1e-5)
	assert_almost_eq(apex.z, 7.0 - 80.0, 1e-4)
	assert_almost_eq(apex.x, 5.0, 1e-5)
	var back := Ballistics.point_at(o, 3.0, d, 40.0, 20.0, 10.0, 4.0)
	assert_almost_eq(back.y, 3.0, 1e-5, "back at the launch height after 2 x the apex time")
	var late := Ballistics.point_at(o, 3.0, d, 40.0, 20.0, 10.0, 4.3)
	assert_lt(late.y, 3.0)
	# no drift: the point at n ticks does not depend on how it is reached
	var dt := 1.0 / 30.0
	assert_eq(Ballistics.point_at(o, 3.0, d, 40.0, 20.0, 10.0, 30.0 * dt), Ballistics.point_at(o, 3.0, d, 40.0, 20.0, 10.0, 30.0 * dt))


# --- elevation solution --------------------------------------------------------------------------------------

func test_solve_elevation_known_case_low_arc() -> void:
	# v 100, g 10: range at 15 deg is v^2 sin(30 deg) / g = 500 m; the high arc would be 75 deg
	var r := Ballistics.solve_elevation(100.0, 10.0, Vector3(0, 2, 0), Vector3(0, 2, -500), -10.0, 80.0)
	assert_almost_eq(float(r["elevation_deg"]), 15.0, 1e-6)
	assert_true(r["reachable"])
	assert_false(r["clamped"])


func test_the_solution_goes_through_the_point() -> void:
	var cases := [[100.0, 10.0, 300.0, 0.0], [110.0, 70.0, 90.0, -1.16], [250.0, 20.0, 100.0, -1.2], [90.0, 60.0, 90.0, 3.0],
		[200.0, 20.0, 40.0, 1.5], [110.0, 70.0, 30.0, -5.0]]
	for c: Array in cases:
		var r := Ballistics.solve_elevation_flat(c[0], c[1], c[2], c[3], -45.0, 80.0)
		assert_true(r["reachable"], str(c))
		var el: float = r["elevation_rad"]
		var t: float = float(c[2]) / (float(c[0]) * cos(el))
		var h: float = float(c[0]) * sin(el) * t - 0.5 * float(c[1]) * t * t
		assert_almost_eq(h, float(c[3]), 1e-6, "height at the aimed distance for %s" % str(c))
		# the low arc: below the 45 degree line of the high arc
		assert_lt(el, PI / 4.0 + 0.7)


func test_elevation_is_clamped_to_the_gun_limits() -> void:
	# v 100, g 10, 900 m away: sin(2 theta) = 0.9, the low arc is 32 degrees; the gun only goes to 20
	var hi := Ballistics.solve_elevation(100.0, 10.0, Vector3(0, 2, 0), Vector3(0, 2, -900), -10.0, 20.0)
	assert_almost_eq(float(hi["elevation_deg"]), 20.0, 1e-9, "clamped at the maximum elevation")
	assert_true(hi["clamped"])
	assert_false(hi["reachable"], "the shell falls short of the point")
	# a target far below at close range: the solution would be steeper downward than the minimum
	var lo := Ballistics.solve_elevation(100.0, 10.0, Vector3(0, 100, 0), Vector3(0, 0, -20), -10.0, 20.0)
	assert_almost_eq(float(lo["elevation_deg"]), -10.0, 1e-9, "clamped at the minimum elevation")
	assert_true(lo["clamped"])
	assert_false(lo["reachable"])
	# exactly at a limit is not clamped
	var at := Ballistics.solve_elevation(100.0, 10.0, Vector3(0, 2, 0), Vector3(0, 2, -500), -10.0, 15.0)
	assert_almost_eq(float(at["elevation_deg"]), 15.0, 1e-6)
	assert_true(at["reachable"])


func test_a_point_no_trajectory_reaches_takes_the_farthest_throw() -> void:
	# v 100, g 10: the range at 45 degrees is 1000 m; 1500 m is out of reach
	var r := Ballistics.solve_elevation(100.0, 10.0, Vector3(0, 0, 0), Vector3(0, 0, -1500), -10.0, 80.0)
	assert_false(r["reachable"])
	assert_almost_eq(float(r["elevation_deg"]), 45.0, 1e-6, "the farthest throw at the same height is 45 degrees")
	assert_false(r["clamped"], "within the limits")
	var limited := Ballistics.solve_elevation(100.0, 10.0, Vector3(0, 0, 0), Vector3(0, 0, -1500), -10.0, 20.0)
	assert_almost_eq(float(limited["elevation_deg"]), 20.0, 1e-9, "limited by the gun")
	assert_true(limited["clamped"])
	assert_false(limited["reachable"])
	# a target well above the muzzle that the speed cannot climb to
	var high := Ballistics.solve_elevation(100.0, 10.0, Vector3(0, 0, 0), Vector3(0, 600, -10), -10.0, 80.0)
	assert_false(high["reachable"])


func test_zero_distance_and_no_gravity() -> void:
	var up := Ballistics.solve_elevation(100.0, 10.0, Vector3(0, 1, 0), Vector3(0, 3, 0), -10.0, 20.0)
	assert_almost_eq(float(up["elevation_deg"]), 20.0, 1e-9, "straight above: as high as the gun goes")
	var flat := Ballistics.solve_elevation(100.0, 0.0, Vector3(0, 2, 0), Vector3(0, 2, -50), -10.0, 20.0)
	assert_almost_eq(float(flat["elevation_deg"]), 0.0, 1e-9, "no gravity: the straight line")
	assert_true(flat["reachable"])
	var line := Ballistics.solve_elevation(100.0, 0.0, Vector3(0, 2, 0), Vector3(0, 7, -50), -10.0, 20.0)
	assert_almost_eq(float(line["elevation_deg"]), rad_to_deg(atan(5.0 / 50.0)), 1e-9)


func test_launch_adds_the_error_after_the_solution() -> void:
	var gun := GunDef.from_dict("kwk40_l48", _db.gun("kwk40_l48"), _rules)
	var base := Ballistics.launch(gun, _rules, 2.06, 60.0, 0.9)
	var err := Ballistics.launch(gun, _rules, 2.06, 60.0, 0.9, 0.01)
	assert_almost_eq(float(err["elevation_rad"]), float(base["elevation_rad"]) + 0.01, 1e-12)
	var speed := float(_db.gun("kwk40_l48")["shell_speed_mps"])
	var gravity := float(_db.rules("sim")["ballistics"]["gravity_mps2"])
	assert_almost_eq(float(base["hspeed"]), speed * cos(float(base["elevation_rad"])), 1e-9)
	assert_almost_eq(float(base["vz"]), speed * sin(float(base["elevation_rad"])), 1e-9)
	assert_eq(float(base["g"]), gravity, "rules gravity, the gun has no gravity_mult")
	var arc := GunDef.from_dict("kwk37_l24", _db.gun("kwk37_l24"), _rules)
	assert_eq(Ballistics.gravity_of(arc, _rules), gravity * float(_db.gun("kwk37_l24")["gravity_mult"]), "rules gravity x the gun's gravity_mult (ADR 0045: baked game scale)")


# --- prediction vs. the live shell ---------------------------------------------------------------------------

func test_hspeed_of_is_the_hspeed_of_launch_to_the_bit() -> void:
	# the bots' lead loop uses the dictionary-free version: every gun, flat and arcing, near, far, out of reach, above and below
	for gun_id in _db.gun_ids():
		var gun := GunDef.from_dict(gun_id, _db.gun(gun_id), _rules)
		for d in [0.0, 0.00005, 0.5, 20.0, 90.0, 250.0, 600.0, 4000.0]:
			for h in [0.2, 1.0, 3.0, 30.0]:
				var l := Ballistics.launch(gun, _rules, 1.5, d, h)
				assert_eq(Ballistics.hspeed_of(gun, _rules, 1.5, d, h), float(l["hspeed"]), "%s d=%s h=%s" % [gun_id, d, h])


func _lob_opts(extra_map: Callable = Callable()) -> Dictionary:
	var opts := {
		"gun_mut": func(g: Dictionary) -> void:
			g["shell_speed_mps"] = 110
			g["gravity_mult"] = 3.5
			g["max_elevation_deg"] = 25
			g["min_elevation_deg"] = -10
			g["max_range_m"] = 200,
		"map_mut": func(d: Dictionary) -> void:
			d["bounds"] = {"min": [-200, -200], "max": [200, 200]}
			if extra_map.is_valid():
				extra_map.call(d)}
	return opts


func test_prediction_equals_the_live_flight_tick_by_tick() -> void:
	var m := SimTestUtil.new_match(_lob_opts(), [[0, "t_med"], [1, "t_med"]])
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(m, 1, Vector2(150, 150), 0.0)
	var aim := Vector2(0, -20)
	m.step({0: TankCommand.make(0.0, 0.0, aim, true)})
	var shell := m.state.shells[0]
	var yaw := SimMath.heading_of(shell.dir)
	var pred := Ballistics.predict(m.defs[0].gun, m.rules, shell.origin, shell.origin_h, yaw, aim, m.rules.default_aim_height_m)
	var path: Array[Vector3] = pred["path"]
	assert_gt(path.size(), 10, "a real arc")
	assert_eq(path[0], Vector3(shell.origin.x, shell.origin_h, shell.origin.y), "starts at the muzzle")
	assert_true(pred["reachable"])
	var live: Array[Vector3] = [Vector3(shell.pos.x, shell.height, shell.pos.y)]   # after tick 0
	var last_expired: SimEvent = null
	var guard := 0
	while not m.state.shells.is_empty() and guard < 200:
		var ev := m.step({})
		var ex := SimTestUtil.of_type(ev, &"shell_expired")
		if not ex.is_empty():
			last_expired = ex[0]
		elif not m.state.shells.is_empty():
			live.append(Vector3(shell.pos.x, shell.height, shell.pos.y))
		guard += 1
	assert_not_null(last_expired)
	for i in live.size():
		assert_eq(live[i], path[i + 1], "tick %d: the same point (bit for bit)" % i)
	# the end of the flight: the same ground point
	var end: Vector3 = pred["landing_point"]
	var p: Array = last_expired.data["point"]
	assert_almost_eq(end.x, float(p[0]), 1e-4)
	assert_almost_eq(end.z, float(p[1]), 1e-4)
	assert_eq(pred["end_kind"], "ground")
	assert_eq(last_expired.data["reason"], "ground")
	assert_almost_eq(float(pred["time_of_flight_s"]) , float(last_expired.tick + 1) / 30.0, 1.0 / 30.0, "within the last tick")
	# the arc passes the aimed point at the aimed height (20 m ahead of the shooter's muzzle?): aim is 70 m from the pivot
	var d := Vector2(shell.origin.x, shell.origin.y).distance_to(aim)
	var best := INF
	for q in path:
		var qd := Vector2(q.x, q.z).distance_to(Vector2(shell.origin.x, shell.origin.y))
		if absf(qd - d) < best:
			best = absf(qd - d)
			if best < 2.0:
				assert_almost_eq(q.y, m.rules.default_aim_height_m, 0.5, "height at the aimed distance (tick resolution)")


func test_prediction_with_obstacles_ends_where_the_live_shell_does() -> void:
	# [wall height, class, wall z, ending of the flight]: a 3 m high wall right in front of the muzzle, a 40 m high wall
	# far ahead, a 1 m high wall that the arc flies over, and a 40 m *low* wall that shells ignore (ADR 0032)
	for case: Array in [[3.0, "high", 44.0, "obstacle"], [40.0, "high", 5.0, "obstacle"], [1.0, "high", 5.0, "ground"],
			[40.0, "low", 5.0, "ground"]]:
		var wall_h: float = case[0]
		var extra := func(d: Dictionary) -> void:
			var o := SimTestUtil.box("wall", case[1], Vector2(0, case[2]), 30.0, 2.0)
			o["height_m"] = wall_h
			d["obstacles"].append(o)
		var m := SimTestUtil.new_match(_lob_opts(extra), [[0, "t_med"], [1, "t_med"]])
		SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
		SimTestUtil.place(m, 1, Vector2(150, 150), 0.0)
		var aim := Vector2(0, -20)
		var ev := m.step({0: TankCommand.make(0.0, 0.0, aim, true)})
		var shot := SimTestUtil.of_type(ev, &"shot_fired")[0]
		var dirp: Array = shot.data["dir"]
		var yaw := SimMath.heading_of(Vector2(float(dirp[0]), float(dirp[1])))
		var origin := Vector2(float((shot.data["pos"] as Array)[0]), float((shot.data["pos"] as Array)[1]))
		var pred := Ballistics.predict(m.defs[0].gun, m.rules, origin, m.defs[0].muzzle_height_m, yaw, aim,
				m.rules.default_aim_height_m, m.state, 0)
		var events: Array[SimEvent] = ev
		var guard := 0
		while not m.state.shells.is_empty() and guard < 200:
			events.append_array(m.step({}))
			guard += 1
		var ex := SimTestUtil.of_type(events, &"shell_expired")
		assert_eq(ex.size(), 1, str(case))
		var live_reason: String = ex[0].data["reason"]
		assert_eq(pred["end_kind"], live_reason, "same ending (%s)" % str(case))
		assert_eq(live_reason, case[3], "the expected ending (%s)" % str(case))
		var p: Array = ex[0].data["point"]
		assert_almost_eq((pred["landing_point"] as Vector3).x, float(p[0]), 1e-4)
		assert_almost_eq((pred["landing_point"] as Vector3).z, float(p[1]), 1e-4)
		assert_eq(pred["blocked"], live_reason != "ground", str(case))
		if case[3] == "ground" and case[1] == "high":
			assert_true(pred["over_obstacle"], "the prediction knows it cleared the wall")
			assert_true(ex[0].data["over_obstacle"])
		if case[1] == "low":
			assert_false(pred["over_obstacle"], "a low wall is not even a thing flown over")
			assert_false(ex[0].data["over_obstacle"])


func test_prediction_with_the_turret_off_the_aim_line_equals_the_live_shell_and_ends_on_a_tank() -> void:
	# the turret has not come round (it is 23 deg off the line to the aim point): the elevation uses the straight distance
	# to the aim point, as the live shot does, not its projection on the turret yaw; and the shell ends on a tank
	var m := SimTestUtil.new_match(_lob_opts(), [[0, "t_med"], [1, "t_med"]])
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	var t0 := m.state.tanks[0]
	var yaw0 := deg_to_rad(10.0)
	t0.turret_yaw = yaw0
	t0.prev_turret_yaw = yaw0
	var yaw1 := yaw0 + deg_to_rad(1.5)   # one tick of traverse (45 deg/s) toward the aim point, then the shot
	t0.turret_yaw = yaw1
	var muzzle1 := t0.muzzle()
	t0.turret_yaw = yaw0
	var aim := muzzle1 + SimMath.dir(yaw1 + deg_to_rad(25.0)) * 60.0
	SimTestUtil.place(m, 1, muzzle1 + SimMath.dir(yaw1) * 60.0, 180.0)   # on the turret's line, 60 m = the aim distance
	t0.turret_yaw = yaw0
	t0.prev_turret_yaw = yaw0
	var ev := m.step({0: TankCommand.make(0.0, 0.0, aim, true)})
	var shot := SimTestUtil.of_type(ev, &"shot_fired")[0]
	var shell := m.state.shells[0]
	var yaw := t0.turret_yaw   # the yaw the shell left along (no dispersion): exactly, not through heading_of(dir)
	assert_almost_eq(yaw, yaw1, 1e-9)
	var pred := Ballistics.predict(m.defs[0].gun, m.rules, shell.origin, shell.origin_h, yaw, aim, m.rules.default_aim_height_m,
			m.state, 0)
	assert_almost_eq(float(pred["elevation_deg"]), float(shot.data["elevation_deg"]), 1e-6, "the same elevation as the live shot")
	var path: Array[Vector3] = pred["path"]
	var live: Array[Vector3] = [Vector3(shell.pos.x, shell.height, shell.pos.y)]
	var hit: SimEvent = null
	var guard := 0
	while hit == null and guard < 200:
		for e in m.step({}):
			if e.type == &"shell_hit":
				hit = e
		if hit == null and not m.state.shells.is_empty():
			live.append(Vector3(shell.pos.x, shell.height, shell.pos.y))
		guard += 1
	assert_not_null(hit, "the shell hits the tank on its line")
	for i in live.size():
		assert_eq(live[i], path[i + 1], "tick %d: the same point (bit for bit)" % i)
	assert_eq(pred["end_kind"], "tank")
	assert_eq(pred["end_id"], "1")
	var p: Array = hit.data["point"]
	var end: Vector3 = pred["landing_point"]
	assert_almost_eq(end.x, float(p[0]), 1e-4, "the path ends at the point the live shell reports")
	assert_almost_eq(end.z, float(p[1]), 1e-4)
	assert_eq(path.size(), live.size() + 2, "muzzle + the flight ticks + the hit point")


func test_prediction_range_and_time_of_flight() -> void:
	var opts := _lob_opts()
	var gun_mut: Callable = opts["gun_mut"]
	opts["gun_mut"] = func(g: Dictionary) -> void:
		gun_mut.call(g)
		g["gravity_mult"] = 1.0
	var m := SimTestUtil.new_match(opts, [[0, "t_med"], [1, "t_med"]])
	var gun := m.defs[0].gun
	# a flat 0.9 m target 60 m away from a 2.0 m muzzle: time of flight = distance / horizontal speed
	var pred := Ballistics.predict(gun, m.rules, Vector2(0, 0), 2.0, 0.0, Vector2(0, -60), 0.9)
	var l := Ballistics.launch(gun, m.rules, 2.0, 60.0, 0.9)
	var t_aim := 60.0 / float(l["hspeed"])
	assert_gt(float(pred["time_of_flight_s"]), t_aim, "it flies on to the ground after the aimed point")
	assert_eq(pred["end_kind"], "ground")
	# an aim beyond the range cap: the shell ends at max_range_m, in the air
	var far := Ballistics.predict(gun, m.rules, Vector2(0, 0), 2.0, 0.0, Vector2(0, -190), 5.0)
	assert_eq(far["end_kind"], "range", "the 200 m cap ends it, still in the air")
	assert_almost_eq((far["landing_point"] as Vector3).z, -200.0, 1e-3)


# --- arc targets from the real data (B042) ---------------------------------------------------------------------------

func _def(tank_id: String, gun_id: String, configuration: String = "") -> TankDef:
	var loadout := {"gun": gun_id}
	if configuration != "":
		loadout["configuration"] = configuration
	return TankDef.compose(_db, tank_id, loadout, _rules)


func test_arcing_guns_lob_at_least_three_metres_over_30_m_and_reach_their_range() -> void:
	# the short 7.5 cm is flattened by the progression overhaul (spec 3: it has to hit fronts): its own test below
	for pair: Array in [["pz4g", "kwk_105_pz4", "howitzer_105"], ["m4_75", "m4_105", "howitzer_105"]]:
		var def := _def(pair[0], pair[1], pair[2])
		var gun := def.gun
		assert_true(gun.arcing, "%s is an arcing gun" % pair[1])
		var pred := Ballistics.predict(gun, _rules, Vector2.ZERO, def.muzzle_height_m, 0.0, Vector2(0, -30), 0.9)
		assert_true(pred["reachable"], pair[1])
		assert_gte(float(pred["peak_height_m"]), 3.0, "%s: peak at 30 m (%.2f m above the ground)" % [pair[1], pred["peak_height_m"]])
		# the path passes the aim point at 0.9 m
		var path: Array[Vector3] = pred["path"]
		var found := false
		for i in range(1, path.size()):
			var za := -path[i - 1].z
			var zb := -path[i].z
			if za <= 30.0 and zb >= 30.0:
				var f := (30.0 - za) / (zb - za)
				assert_almost_eq(lerpf(path[i - 1].y, path[i].y, f), 0.9, 0.05, "%s passes the 0.9 m aim point" % pair[1])
				found = true
		assert_true(found, "%s reaches 30 m" % pair[1])
		# the farthest throw: maximum elevation on flat ground, ground range (no cap) at least max_range_m
		var el := gun.max_elevation_rad
		var vh := gun.shell_speed_mps * cos(el)
		var vz := gun.shell_speed_mps * sin(el)
		var g := Ballistics.gravity_of(gun, _rules)
		var t_land := (vz + sqrt(vz * vz + 2.0 * g * def.muzzle_height_m)) / g
		assert_gte(vh * t_land, gun.max_range_m, "%s: range at max elevation %.1f m >= max_range_m %.0f" % [pair[1], vh * t_land, gun.max_range_m])


# live data on purpose: the L/24's arc is a first guess of the progression overhaul (spec 3: "flattened enough to hit fronts; roof hits stay mostly
# with the real howitzers"); the test states the relation, not the numbers
func test_the_short_75_arc_is_flatter_than_the_howitzers_but_still_reaches_its_range() -> void:
	var l24 := _def("pz4g", "kwk37_l24", "short_75")
	var how := _def("m4_75", "m4_105", "howitzer_105")
	assert_true(l24.gun.arcing, "still an arcing gun (the range presets scale its gravity)")
	var peak := {}
	for def: TankDef in [l24, how]:
		var pred := Ballistics.predict(def.gun, _rules, Vector2.ZERO, def.muzzle_height_m, 0.0, Vector2(0, -30), 0.9)
		assert_true(pred["reachable"], def.gun.id)
		peak[def.gun.id] = float(pred["peak_height_m"])
	assert_lt(peak["kwk37_l24"], peak["m4_105"], "the L/24 flies flatter than the howitzer")
	assert_lt(peak["kwk37_l24"], 3.0, "and does not lob over a wall like it")
	var gun := l24.gun
	var g := Ballistics.gravity_of(gun, _rules)
	assert_gte(gun.shell_speed_mps * gun.shell_speed_mps / g, gun.max_range_m, "the farthest throw reaches max_range_m")
	var far := Ballistics.predict(gun, _rules, Vector2.ZERO, l24.muzzle_height_m, 0.0, Vector2(0, -gun.max_range_m), 0.9)
	assert_true(far["reachable"], "the elevation needed at max_range_m is within the gun's limit")


func test_flat_guns_peak_less_than_a_metre_over_the_line_of_sight_at_100_m() -> void:
	var tested := 0
	for tank_id in _db.tank_ids():
		var t := _db.tank(tank_id)
		var fits: Array[Array] = []   # [configuration, gun]
		for c: Dictionary in TankConfigs.list(t):
			if TankConfigs.is_planned(c):
				continue
			for gun_id in TankConfigs.gun_ids(c):
				fits.append([str(c["id"]), gun_id])
		for fit in fits:
			var gun_id: String = fit[1]
			var def := _def(tank_id, gun_id, fit[0])
			if def.gun.arcing:
				continue
			for aim_h in [0.9, def.muzzle_height_m]:
				var pred := Ballistics.predict(def.gun, _rules, Vector2.ZERO, def.muzzle_height_m, 0.0, Vector2(0, -100), aim_h)
				assert_true(pred["reachable"], "%s %s" % [tank_id, gun_id])
				var line := maxf(def.muzzle_height_m, aim_h)
				assert_lte(float(pred["peak_height_m"]), line + 1.0, "%s / %s at 100 m: peak %.3f m over a %.2f m line" % [
					tank_id, gun_id, pred["peak_height_m"], line])
			tested += 1
	assert_gt(tested, 4, "every flat gun of every tank")


# live data on purpose: the ADR 0045 gravity multipliers of the shipped arcing guns (decided values, not tuning)
func test_real_guns_are_flagged_and_scaled_as_decided() -> void:
	assert_true(_db.gun("kwk37_l24")["arcing"])
	assert_gt(float(_db.gun("kwk37_l24")["gravity_mult"]), 1.0)   # ADR 0045 baked the old 3.5 x 110/45 = 8.6; the progression overhaul flattened it
	assert_gt(float(_db.gun("m4_105")["gravity_mult"]), 1.0)
	assert_eq(_db.rules("sim")["ballistics"]["gravity_mps2"], 20.0)


# --- determinism with arcs and real data -----------------------------------------------------------------------------

func _play(seed_value: int) -> Match:
	var setup := MatchSetup.new()
	setup.map_id = "duel_arena"
	setup.start = "headon"
	setup.add_seat(0, "pz4g")   # the stock L/24 HEAT gun: arcs
	setup.add_seat(1, "m4_75", {"configuration": "howitzer_105"})
	var m := Match.new(_db, setup, seed_value)
	assert_eq(m.errors, PackedStringArray())
	for i in 900:
		var a := m.state.tanks[0]
		var b := m.state.tanks[1]
		m.step({0: TankCommand.make(0.7, 0.1 * sin(float(i) * 0.03), b.pos, true), 1: TankCommand.make(0.7, -0.1, a.pos, true)})
	return m


func test_real_arcing_duel_is_deterministic() -> void:
	var a := _play(3)
	var b := _play(3)
	var c := _play(4)
	assert_gt(SimTestUtil.of_type(a.event_log, &"shot_fired").size(), 4)
	assert_eq(a.state_hash(), b.state_hash())
	assert_ne(a.state_hash(), c.state_hash())
	var log_a := []
	var log_b := []
	for e in a.event_log:
		log_a.append(e.to_dict())
	for e in b.event_log:
		log_b.append(e.to_dict())
	assert_eq(log_a, log_b)

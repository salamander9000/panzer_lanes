extends GutTest
## Shells under ADR 0020: closed-form flight per tick, range, obstacles of any height (low / high, over and under, from
## the side and from above), the ground, hull vs turret vs roof by the first box entered, faces from the turret yaw,
## hit events and damage, kills, wrecks, simultaneous kills.
## Gun: 300 m/s = 10 m per tick (horizontal, a flat shell), range 200, pen 150 / 100 / 50 mm at 0 / 100 / 200 m, damage
## 100, muzzle height 2.0 m. Test tank hull 6 x 3 x 1.5 m (z +-3 at heading 0), turret 2 x 2 from 1.5 to 2.2 m at pivot
## +0.5, one armour set front 100 / side 50 / rear 20, roof 10. Face multipliers of the fixture: front 0.8, side / rear /
## roof 1.15. A shooter at (x, z) heading 0 has its muzzle at (x, z - 3.5). A target at heading 180 shows its front to a
## shooter south of it. "Flat shell" = [method ShellState.make] without gravity.


## Height of a turret hit on the test tanks (hull 1.5 m, turret 1.5 .. 2.2 m).
const TURRET_H: float = 2.0


func after_each() -> void:
	SimTestUtil.cleanup()


func _wall(id: String, height: String, center: Vector2, w: float = 10.0, d: float = 1.0, height_m: float = -1.0) -> Dictionary:
	return {"map_mut": func(m: Dictionary) -> void:
		var o := SimTestUtil.box(id, height, center, w, d)
		if height_m >= 0.0:
			o["height_m"] = height_m
		m["obstacles"].append(o)}


## Match with the shooter (tank 0) at `shooter` heading north and the target (tank 1) at `target` heading south.
func _scene(opts: Dictionary, shooter: Vector2, target: Vector2, target_heading: float = 180.0) -> Match:
	# the shell mechanics are written for a 200 m range (the sight follows the gun in the test data, ADR 0045); a test's own gun_mut wins
	var prev: Callable = opts.get("gun_mut", Callable())
	var o := opts.duplicate()
	o["gun_mut"] = func(g: Dictionary) -> void:
		g["max_range_m"] = 200
		if prev.is_valid():
			prev.call(g)
	var m := SimTestUtil.new_match(o)
	SimTestUtil.place(m, 0, shooter, 0.0)
	SimTestUtil.place(m, 1, target, target_heading)
	return m


## Fires tank 0 straight ahead on the first tick (aim: the point of the target's column), then steps without commands;
## returns all events.
func _shoot(m: Match, ticks: int = 30) -> Array[SimEvent]:
	var events: Array[SimEvent] = []
	var aim := Vector2(m.state.tanks[0].pos.x, m.state.tanks[1].pos.y)
	events.append_array(m.step({0: TankCommand.make(0.0, 0.0, aim, true)}))
	for i in ticks - 1:
		events.append_array(m.step({}))
	return events


## A flat shell (no gravity, no climb) of [param owner] at [param height] flying along [param heading_deg].
func _flat(m: Match, owner: int, pos: Vector2, heading_deg: float, height: float = 0.0) -> ShellState:
	var s := ShellState.make(owner, pos, height, SimMath.dir(deg_to_rad(heading_deg)), m.defs[owner].gun.shell_speed_mps)
	s.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	m.state.shells.append(s)
	return s


func _run(m: Match, ticks: int) -> Array[SimEvent]:
	var events: Array[SimEvent] = []
	for i in ticks:
		events.append_array(m.step({}))
	return events


func _point(e: SimEvent) -> Vector2:
	var p: Array = e.data["point"]
	return Vector2(float(p[0]), float(p[1]))


# --- flight ---------------------------------------------------------------------------------------------------

func test_a_fired_shell_follows_the_closed_form_arc() -> void:
	var m := _scene({}, Vector2(0, 50), Vector2(80, 80))
	m.step({0: TankCommand.make(0.0, 0.0, Vector2(0, -20), true)})
	var s := m.state.shells[0]
	assert_true(s.prev_pos.is_equal_approx(Vector2(0, 46.5)), "started at the muzzle")
	assert_almost_eq(s.prev_height, 2.0, 1e-6, "at the muzzle height")
	assert_eq(s.ticks, 1)
	var dt := m.rules.dt
	for n in 5:
		m.step({})
		if m.state.shells.is_empty():
			break
		var expected := Ballistics.point_at(s.origin, s.origin_h, s.dir, s.speed, s.vz, s.gravity, float(s.ticks) * dt)
		assert_almost_eq(s.pos.x, expected.x, 1e-4)
		assert_almost_eq(s.pos.y, expected.z, 1e-4)
		assert_almost_eq(s.height, expected.y, 1e-4, "height from the closed form")
	assert_almost_eq(s.travelled, s.speed * float(s.ticks) * dt, 1e-6, "horizontal distance flown")
	assert_gt(s.speed, 290.0, "a flat gun at 300 m/s keeps most of its speed horizontally")
	assert_eq(s.gravity, 20.0, "rules gravity x the gun's gravity_mult (none: 1)")


func test_flat_shell_travels_speed_times_dt_per_tick() -> void:
	var m := _scene({}, Vector2(0, 50), Vector2(80, 80))
	var s := _flat(m, 0, Vector2(0, 46.5), 0.0, 1.0)
	m.step({})
	assert_true(s.prev_pos.is_equal_approx(Vector2(0, 46.5)))
	assert_true(s.pos.is_equal_approx(Vector2(0, 36.5)), "fired this tick: already swept its first 10 m")
	assert_almost_eq(s.travelled, 10.0, 1e-6)
	m.step({})
	assert_true(s.prev_pos.is_equal_approx(Vector2(0, 36.5)))
	assert_true(s.pos.is_equal_approx(Vector2(0, 26.5)))
	assert_almost_eq(s.travelled, 20.0, 1e-6)


func test_max_range_expiry() -> void:
	var opts := {"map_mut": func(d: Dictionary) -> void: d["bounds"] = {"min": [-500, -500], "max": [500, 500]}}
	var m := _scene(opts, Vector2(300, 300), Vector2(-300, 300))
	_flat(m, 0, Vector2(0, -3.5), 0.0, 1.0)
	var events := _run(m, 40)
	var ex := SimTestUtil.of_type(events, &"shell_expired")
	assert_eq(ex.size(), 1)
	assert_eq(ex[0].data["reason"], "range")
	assert_eq(ex[0].tick, 19, "20 segments of 10 m = 200 m")
	assert_almost_eq(_point(ex[0]).y, -3.5 - 200.0, 1e-3, "ends exactly at max range")
	assert_eq(m.state.shells.size(), 0)


func test_range_caps_the_horizontal_distance_of_an_arc() -> void:
	var opts := {"map_mut": func(d: Dictionary) -> void: d["bounds"] = {"min": [-500, -500], "max": [500, 500]}}
	var m := _scene(opts, Vector2(300, 300), Vector2(-300, 300))
	# a lob (g 20, 60 m/s up, 100 m/s horizontal) flies 12 s: it would land 1200 m away; the 200 m range ends it first
	var s := ShellState.make(0, Vector2(0, 0), 2.0, Vector2(0, -1), 100.0, 60.0, 20.0)
	s.id = 0
	m.state.next_shell_id = 1
	m.state.shells.append(s)
	var ex := SimTestUtil.of_type(_run(m, 100), &"shell_expired")
	assert_eq(ex.size(), 1)
	assert_eq(ex[0].data["reason"], "range")
	assert_almost_eq(_point(ex[0]).y, -200.0, 1e-3)


func test_shell_leaving_the_bounds_expires() -> void:
	var m := _scene({}, Vector2(0, -90), Vector2(80, 80))
	var s := _flat(m, 0, Vector2(0, -93.5), 0.0, 1.0)
	var ex := SimTestUtil.of_type(_run(m, 5), &"shell_expired")
	assert_eq(ex.size(), 1)
	assert_eq(ex[0].data["reason"], "bounds")
	assert_almost_eq(_point(ex[0]).y, -100.0, 1e-3, "at the edge")
	assert_eq(s.owner, 0)


func test_the_ground_ends_a_shell() -> void:
	var m := _scene({}, Vector2(80, 80), Vector2(-80, 80))
	# 2 m high, falling: 20 m/s horizontal, g 20: lands after sqrt(2 * 2 / 20) = 0.447 s = 8.94 m
	var s := ShellState.make(0, Vector2(0, 0), 2.0, Vector2(0, -1), 20.0, 0.0, 20.0)
	s.id = 0
	m.state.next_shell_id = 1
	m.state.shells.append(s)
	var events := _run(m, 30)
	var ex := SimTestUtil.of_type(events, &"shell_expired")
	assert_eq(ex.size(), 1)
	assert_eq(ex[0].data["reason"], "ground")
	assert_almost_eq(_point(ex[0]).y, -sqrt(2.0 * 2.0 / 20.0) * 20.0, 0.02, "where the height reaches 0")
	assert_almost_eq(float(ex[0].data["hit_height"]), 0.0, 1e-4)
	assert_eq(m.state.shells.size(), 0)


# --- obstacles of any height ---------------------------------------------------------------------------------

func test_high_obstacle_stops_a_shell_below_its_height() -> void:
	var opts := _wall("house", "high", Vector2(0, -20), 20.0, 2.0)
	var m := _scene(opts, Vector2(0, 0), Vector2(0, -60))
	var events := _shoot(m)
	var ex := SimTestUtil.of_type(events, &"shell_expired")
	assert_eq(ex.size(), 1)
	assert_eq(ex[0].data["reason"], "obstacle")
	assert_eq(ex[0].data["obstacle"], "house")
	assert_almost_eq(_point(ex[0]).y, -19.0, 1e-3, "at the wall's near face")
	assert_eq(m.state.tanks[1].hp, m.state.tanks[1].max_hp, "target behind the wall untouched")
	assert_eq(SimTestUtil.of_type(events, &"shell_hit").size(), 0)


func test_obstacle_height_border_exactly_at_the_height_clears_it() -> void:
	# a 3.0 m high house (height_m) 20 m ahead of a flat shell: below stops it, exactly 3.0 and above clear it
	var cases := [[2.99, true], [3.0, false], [3.01, false]]
	for c: Array in cases:
		var m := _scene(_wall("house", "high", Vector2(0, -20), 20.0, 2.0, 3.0), Vector2(80, 80), Vector2(-80, 80))
		_flat(m, 0, Vector2(0, 0), 0.0, c[0])
		var ex := SimTestUtil.of_type(_run(m, 30), &"shell_expired")
		assert_eq(ex[0].data["reason"] == "obstacle", c[1], "shell height %s" % c[0])
		if not c[1]:
			assert_true(bool(ex[0].data["over_obstacle"]), "the event says it flew over an obstacle")
			assert_eq(ex[0].data["reason"], "bounds", "it flew on")


func test_default_obstacle_heights_come_from_the_rules() -> void:
	var m := _scene(_wall("a", "low", Vector2(0, -20)), Vector2(80, 80), Vector2(-80, 80))
	assert_eq(m.state.map.obstacles[0].height_m, 1.0, "low: rules ballistics.obstacle_height_default_m")
	var h := _scene(_wall("b", "high", Vector2(0, -20)), Vector2(80, 80), Vector2(-80, 80))
	assert_eq(h.state.map.obstacles[0].height_m, 6.0)
	var o := _scene(_wall("c", "low", Vector2(0, -20), 10.0, 1.0, 2.5), Vector2(80, 80), Vector2(-80, 80))
	assert_eq(o.state.map.obstacles[0].height_m, 2.5, "the map's own height_m")
	var custom := _scene(_wall("d", "high", Vector2(0, -20)).merged({"sim_mut": func(d: Dictionary) -> void:
		d["ballistics"]["obstacle_height_default_m"]["high"] = 9.0}), Vector2(80, 80), Vector2(-80, 80))
	assert_eq(custom.state.map.obstacles[0].height_m, 9.0)


func test_low_obstacle_never_stops_a_shell() -> void:
	# ADR 0032: low walls and hedges block movement only, whatever height the shell has
	for h in [0.1, 0.9, 1.0, 1.5]:
		var m := _scene(_wall("hedge", "low", Vector2(0, 10)), Vector2(80, 80), Vector2(-80, 80))
		_flat(m, 0, Vector2(0, 30), 0.0, h)
		var events := _run(m, 10)
		assert_eq(SimTestUtil.of_type(events, &"shell_expired").size(), 0, "height %s: flies on" % h)
		assert_false(m.state.shells[0].over_obstacle, "and does not even remember a low wall")


func test_high_obstacle_stops_what_is_below_its_height() -> void:
	var m := _scene(_wall("house", "high", Vector2(0, 10)), Vector2(80, 80), Vector2(-80, 80))
	_flat(m, 0, Vector2(0, 30), 0.0, 5.9)
	var ex := SimTestUtil.of_type(_run(m, 10), &"shell_expired")
	assert_eq(ex.size(), 1)
	assert_eq(ex[0].data["reason"], "obstacle")
	assert_eq(ex[0].data["obstacle"], "house")
	assert_almost_eq(_point(ex[0]).y, 10.5, 1e-3, "at the entry face, the side the shell comes from")
	var over := _scene(_wall("house", "high", Vector2(0, 10)), Vector2(80, 80), Vector2(-80, 80))
	_flat(over, 0, Vector2(0, 30), 0.0, 6.5)
	var events := _run(over, 10)
	assert_eq(SimTestUtil.of_type(events, &"shell_expired").size(), 0, "above the 6 m house: flies on")
	assert_true(over.state.shells[0].over_obstacle, "and remembers it")


func test_a_shell_coming_down_into_the_footprint_hits_the_top_of_a_house() -> void:
	# house z 19..21 (2 deep), 6 m high; the shell crosses z = 21 at 6.3 m and z = 19 at 5.9 m: it enters through the roof
	var m := _scene(_wall("house", "high", Vector2(0, 20), 20.0, 2.0), Vector2(80, 80), Vector2(-80, 80))
	var s := ShellState.make(0, Vector2(0, 41), 10.3, Vector2(0, -1), 20.0, -4.0, 0.0)   # slope -0.2: 10.3 m at z = 41
	s.id = 0
	m.state.next_shell_id = 1
	m.state.shells.append(s)
	var ex := SimTestUtil.of_type(_run(m, 40), &"shell_expired")
	assert_eq(ex[0].data["reason"], "obstacle")
	assert_almost_eq(_point(ex[0]).y, 41.0 - 4.3 / 0.2, 0.02, "z where the height falls to 6 m (the roof), inside the footprint")
	assert_almost_eq(float(ex[0].data["hit_height"]), 6.0, 0.02)


func test_a_lob_clears_a_wall_and_lands_behind_it() -> void:
	var m := _scene(_wall("wall", "high", Vector2(0, -20), 30.0, 2.0, 4.0), Vector2(80, 80), Vector2(-80, 80))
	var s := ShellState.make(0, Vector2(0, 0), 2.0, Vector2(0, -1), 30.0, 20.0, 20.0)   # apex 2 + 20^2/20 = 22 m, lands 63 m on
	s.id = 0
	m.state.next_shell_id = 1
	m.state.shells.append(s)
	var ex := SimTestUtil.of_type(_run(m, 120), &"shell_expired")
	assert_eq(ex[0].data["reason"], "ground", "over the wall, down behind it")
	assert_lt(_point(ex[0]).y, -22.0)
	assert_true(bool(ex[0].data["over_obstacle"]))


func test_no_self_hit() -> void:
	var m := _scene({}, Vector2(0, 0), Vector2(80, 80))
	_flat(m, 0, Vector2(0, 10), 0.0, 0.5)   # flies north straight through the shooter's own hull
	var events := _run(m, 5)
	assert_eq(SimTestUtil.of_type(events, &"shell_hit").size(), 0)
	assert_eq(m.state.tanks[0].hp, m.state.tanks[0].max_hp)


# --- hull / turret / roof by the first box entered ------------------------------------------------------------------

func test_hull_or_turret_by_the_first_box_entered() -> void:
	# a flat shell at turret height through the middle meets the turret box first; beside it, the hull
	var m := _scene({}, Vector2(0, 80), Vector2(0, 0))
	_flat(m, 0, Vector2(0, 12.5), 0.0, TURRET_H)
	var hits := SimTestUtil.of_type(_run(m, 4), &"shell_hit")
	assert_eq(hits[0].data["part"], "turret", "through the middle: turret box first")
	assert_eq(hits[0].data["face"], "front")
	assert_almost_eq(_point(hits[0]).y, 1.5, 1e-3, "turret front plane z = 1.5")
	var m2 := _scene({}, Vector2(0, 80), Vector2(0, 0))
	_flat(m2, 0, Vector2(1.2, 12.5), 0.0, 1.0)
	hits = SimTestUtil.of_type(_run(m2, 4), &"shell_hit")
	assert_eq(hits[0].data["part"], "hull", "beside the turret: hull")
	assert_almost_eq(float(hits[0].data["impact_deg"]), 0.0, 1e-3)
	assert_almost_eq(_point(hits[0]).y, 3.0, 1e-3, "hull front plane z = 3")


func test_a_shell_above_the_hull_beside_the_turret_flies_over() -> void:
	var m := _scene({}, Vector2(0, 80), Vector2(0, 0))
	_flat(m, 0, Vector2(1.2, 12.5), 0.0, 1.8)
	var events := _run(m, 20)
	assert_eq(SimTestUtil.of_type(events, &"shell_hit").size(), 0)
	assert_eq(SimTestUtil.of_type(events, &"shell_expired")[0].data["over"], 1)


func test_a_steep_shell_hits_the_roof_and_a_flat_one_ricochets_off_it() -> void:
	# the hull top is 1.5 m; the shell comes down at 40 degrees onto x = 1.2 (beside the turret): hull roof, 10 mm
	var m := _scene({}, Vector2(0, 80), Vector2(0, 0))
	var s := ShellState.make(0, Vector2(1.2, 5.4), 6.0, Vector2(0, -1), 100.0, -84.0, 0.0)   # 40 degrees down
	s.id = 0
	m.state.next_shell_id = 1
	m.state.shells.append(s)
	var hits := SimTestUtil.of_type(_run(m, 10), &"shell_hit")
	assert_eq(hits.size(), 1)
	assert_eq(hits[0].data["part"], "hull")
	assert_eq(hits[0].data["face"], "roof")
	assert_almost_eq(float(hits[0].data["impact_deg"]), 90.0 - rad_to_deg(atan2(84.0, 100.0)), 0.5, "from the vertical")
	assert_eq(hits[0].data["result"], "pen", "pen 150 vs 10 mm roof")
	assert_eq(hits[0].data["damage"], 115, "100 x the roof face multiplier 1.15")
	# nearly flat (2 degrees down) onto the turret roof: the angle from the vertical is 88 degrees: ricochet
	var f := _scene({"tank_mut": func(_id: String, d: Dictionary) -> void: d["armour"]["roof_mm"] = 100}, Vector2(0, 80), Vector2(0, 0))
	var flat_roof := ShellState.make(0, Vector2(0, 6.0), 2.37, Vector2(0, -1), 300.0, -10.5, 0.0)   # ~2 degrees: meets the turret top at z 1.2
	flat_roof.id = 0
	f.state.next_shell_id = 1
	f.state.shells.append(flat_roof)
	var fh := SimTestUtil.of_type(_run(f, 20), &"shell_hit")
	assert_eq(fh.size(), 1)
	assert_eq(fh[0].data["face"], "roof")
	assert_eq(fh[0].data["part"], "turret")
	assert_gt(float(fh[0].data["impact_deg"]), 85.0)
	assert_eq(fh[0].data["result"], "ricochet", "a flat shot glances off a (100 mm) roof: pen 150 < 3 x 100")


func test_turret_faces_follow_the_turret_yaw() -> void:
	# target hull faces south (front towards the shooter) but its turret points east: the shell meets the turret side
	for case: Array in [[90.0, "side"], [0.0, "rear"], [180.0, "front"]]:
		var m := _scene({}, Vector2(0, 80), Vector2(0, 0))
		m.state.tanks[1].turret_yaw = deg_to_rad(case[0])
		_flat(m, 0, Vector2(0, 12.5), 0.0, TURRET_H)
		var hits := SimTestUtil.of_type(_run(m, 4), &"shell_hit")
		assert_eq(hits[0].data["part"], "turret")
		assert_eq(hits[0].data["face"], case[1], "turret yaw %s" % case[0])


func test_turret_hits_use_the_one_armour_set_of_the_tank() -> void:
	# ADR 0023: a turret front hit uses the tank's front plate (100 mm) like a hull front hit: same effective armour
	var m := _scene({}, Vector2(0, 80), Vector2(0, 0))
	_flat(m, 0, Vector2(0, 12.5), 0.0, TURRET_H)
	var th := SimTestUtil.of_type(_run(m, 4), &"shell_hit")[0]
	var m2 := _scene({}, Vector2(0, 80), Vector2(0, 0))
	_flat(m2, 0, Vector2(1.2, 12.5), 0.0, 1.0)
	var hh := SimTestUtil.of_type(_run(m2, 4), &"shell_hit")[0]
	assert_eq(th.data["part"], "turret")
	assert_eq(hh.data["part"], "hull")
	assert_almost_eq(float(th.data["effective_mm"]), float(hh.data["effective_mm"]), 1e-9)
	assert_eq(th.data["damage"], hh.data["damage"])


func test_every_face_of_hull_and_turret_uses_its_plate() -> void:
	# plates 100 / 50 / 20 (square on) with pen 150 close up: effective armour = the plate; hull and turret alike
	var cases := [
		# [part, shooter pos, heading to fire, tank heading, height, face, mm]
		["hull", Vector2(1.2, 30), 0.0, 180.0, 1.0, "front", 100.0],
		["hull", Vector2(1.2, -30), 180.0, 180.0, 1.0, "rear", 20.0],
		["hull", Vector2(30, 1.2), 270.0, 180.0, 1.0, "side", 50.0],
		["turret", Vector2(0, 30), 0.0, 180.0, TURRET_H, "front", 100.0],
		["turret", Vector2(0, -30), 180.0, 180.0, TURRET_H, "rear", 20.0],
		["turret", Vector2(30, 0.5), 270.0, 180.0, TURRET_H, "side", 50.0],
	]
	for c: Array in cases:
		var m := _scene({}, Vector2(80, 80), Vector2(0, 0), c[3])
		_flat(m, 0, c[1], c[2], c[4])
		var hits := SimTestUtil.of_type(_run(m, 8), &"shell_hit")
		assert_eq(hits.size(), 1, str(c))
		assert_eq(hits[0].data["part"], c[0], str(c))
		assert_eq(hits[0].data["face"], c[5], str(c))
		assert_almost_eq(float(hits[0].data["effective_mm"]), float(c[6]), 1e-6, "square on: eff = the %s plate" % c[5])


func test_hit_uses_penetration_at_flight_distance_and_ammo() -> void:
	var m := _scene({}, Vector2(1.2, 40), Vector2(0, 0))
	var hits := SimTestUtil.of_type(_shoot(m), &"shell_hit")
	var gun: GunDef = m.defs[0].gun
	assert_almost_eq(float(hits[0].data["pen"]), gun.pen_of(), 1e-3)
	assert_almost_eq(float(hits[0].data["distance"]), 40.0 - 3.5 - 3.0, 0.3, "the horizontal flight distance to the hull front")
	assert_eq(hits[0].data["result"], "pen")
	assert_eq(hits[0].data["ammo"], "ap")
	assert_eq(hits[0].data["damage"], 80, "100 x the front face multiplier 0.8")
	assert_eq(m.state.tanks[1].hp, 520)
	assert_eq(hits[0].data["hp"], 520)


func test_ricochet_event_stops_the_shell_without_damage() -> void:
	var opts := {"tank_mut": func(_id: String, d: Dictionary) -> void: d["armour"]["front"]["slope_deg"] = 80}
	var m := _scene(opts, Vector2(1.2, 40), Vector2(0, 0))
	var events := _shoot(m)
	var hits := SimTestUtil.of_type(events, &"shell_hit")
	assert_eq(hits.size(), 1)
	assert_eq(hits[0].data["result"], "ricochet")
	assert_eq(hits[0].data["damage"], 0)
	assert_eq(m.state.tanks[1].hp, 600)
	assert_eq(m.state.shells.size(), 0, "a ricochet ends the shell")


func test_casemate_hits_are_hull_hits_up_to_its_height() -> void:
	var m := SimTestUtil.new_match({}, [[0, "t_med"], [1, "t_case"]])
	SimTestUtil.place(m, 0, Vector2(0, 40), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, 0), 180.0)
	var hits := SimTestUtil.of_type(_shoot(m), &"shell_hit")
	assert_eq(hits[0].data["part"], "hull")
	var over := SimTestUtil.new_match({}, [[0, "t_med"], [1, "t_case"]])
	SimTestUtil.place(over, 0, Vector2(0, 80), 0.0)
	SimTestUtil.place(over, 1, Vector2(0, 0), 180.0)
	_flat(over, 0, Vector2(0, 12.5), 0.0, 1.51)
	assert_eq(SimTestUtil.of_type(_run(over, 10), &"shell_hit").size(), 0, "above the superstructure: no turret to hit")


func test_shell_fired_this_tick_can_hit_this_tick() -> void:
	# target hull front 5 m ahead of the muzzle: the shot and the hit are in the same step
	var m := _scene({}, Vector2(1.2, 0), Vector2(0, -11.5))   # hull front z = -8.5; muzzle z = -3.5
	var events := m.step({0: TankCommand.make(0.0, 0.0, Vector2(1.2, -11.5), true)})
	assert_eq(SimTestUtil.of_type(events, &"shot_fired").size(), 1)
	assert_eq(SimTestUtil.of_type(events, &"shell_hit").size(), 1)
	assert_eq(m.state.shells.size(), 0)


func test_nearest_entry_wins_and_ties_go_to_the_lower_id() -> void:
	var opts := {"map_mut": func(d: Dictionary) -> void:
		d["starts"]["a"].append({"team": 1, "pos": [50, -50], "heading_deg": 180})}
	var m := SimTestUtil.new_match(opts, [[0, "t_med"], [1, "t_med"], [1, "t_med"]], 1)
	SimTestUtil.place(m, 0, Vector2(1.2, 40), 0.0)
	SimTestUtil.place(m, 1, Vector2(1.2, -40), 180.0)
	SimTestUtil.place(m, 2, Vector2(1.2, 0), 180.0)   # nearer, in the line
	var hits := SimTestUtil.of_type(_shoot(m, 40), &"shell_hit")
	assert_eq(hits.size(), 1)
	assert_eq(hits[0].data["target"], 2)
	# two tanks on top of each other: the same entry, the lower id
	var tie := SimTestUtil.new_match(opts, [[0, "t_med"], [1, "t_med"], [1, "t_med"]], 1)
	SimTestUtil.place(tie, 0, Vector2(0, 80), 0.0)
	SimTestUtil.place(tie, 1, Vector2(0, 0), 180.0)
	SimTestUtil.place(tie, 2, Vector2(0, 0), 180.0)
	_flat(tie, 0, Vector2(1.2, 12.5), 0.0, 1.0)
	assert_eq(SimTestUtil.of_type(_run(tie, 4), &"shell_hit")[0].data["target"], 1)


func test_the_box_entered_first_decides_between_overlapping_tanks() -> void:
	# tank A at the origin (hull front z = 3), tank B 0.3 m behind it (front z = 2.7): A's front is entered first
	for a_id: int in [1, 2]:
		var b_id: int = 3 - a_id
		var opts := {"map_mut": func(d: Dictionary) -> void:
			d["starts"]["a"].append({"team": 1, "pos": [50, -50], "heading_deg": 180})}
		var m := SimTestUtil.new_match(opts, [[0, "t_med"], [1, "t_med"], [1, "t_med"]], 1)
		SimTestUtil.place(m, 0, Vector2(0, 80), 0.0)
		SimTestUtil.place(m, a_id, Vector2(0, 0), 180.0)
		SimTestUtil.place(m, b_id, Vector2(0, -0.3), 180.0)
		_flat(m, 0, Vector2(1.2, 12.5), 0.0, 1.0)
		var events: Array[SimEvent] = []
		Shells.step_all(m.state, m.rules, events)   # no collision phase: the two tanks overlap on purpose
		var hits := SimTestUtil.of_type(events, &"shell_hit")
		assert_eq(hits.size(), 1)
		assert_eq(hits[0].data["target"], a_id, "the tank entered first is hit (A = %d)" % a_id)


# --- kills, wrecks -------------------------------------------------------------------------------------------

func test_kill_destroys_the_tank_and_leaves_a_wreck() -> void:
	var m := _scene({}, Vector2(1.2, 40), Vector2(0, 0))
	m.state.tanks[1].hp = 80
	var events := _shoot(m)
	var killed := SimTestUtil.of_type(events, &"tank_destroyed")
	assert_eq(killed.size(), 1)
	assert_eq(killed[0].data["tank"], 1)
	assert_eq(killed[0].data["by"], 0)
	assert_false(m.state.tanks[1].alive)
	assert_eq(m.state.tanks[1].hp, 0)
	assert_eq(m.state.tanks[1].killed_by, 0)
	assert_eq(m.state.wrecks.size(), 1)
	assert_eq(m.state.wrecks[0].id, "wreck_1")


func _wreck_opts() -> Dictionary:
	return {"map_mut": func(d: Dictionary) -> void:
		d["starts"]["a"].append({"team": 1, "pos": [20, 50], "heading_deg": 0})}


func test_a_wreck_stops_no_shell_but_still_blocks_tanks() -> void:
	# ADR 0043: a tank wreck blocks movement only. Tank 1 dies at (0, 0); the next shell from tank 0 flies through the wreck
	# (below its old height, aimed right at it) and hits tank 2 standing behind it
	var m := SimTestUtil.new_match(_wreck_opts(), [[0, "t_med"], [1, "t_med"], [1, "t_med"]])
	SimTestUtil.place(m, 0, Vector2(1.2, 40), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, 0), 180.0)
	SimTestUtil.place(m, 2, Vector2(1.2, -30), 180.0)
	m.state.tanks[1].hp = 80
	_shoot(m)
	assert_false(m.state.tanks[1].alive)
	assert_eq(m.state.wrecks.size(), 1)
	m.state.tanks[0].reload_left_s = 0.0
	var events: Array[SimEvent] = m.step({0: TankCommand.make(0.0, 0.0, Vector2(1.2, -30), true)})
	events.append_array(_run(m, 30))
	assert_eq(SimTestUtil.of_type(events, &"shell_expired").size(), 0, "the wreck stops nothing")
	var hits := SimTestUtil.of_type(events, &"shell_hit")
	assert_eq(hits.size(), 1)
	assert_eq(hits[0].data["target"], 2, "the tank behind the wreck is hit")
	# a shell fired low straight at the wreck carries on too (it used to expire on `wreck_1`)
	var m1 := _scene({}, Vector2(1.2, 40), Vector2(0, 0))
	m1.state.tanks[1].hp = 80
	_shoot(m1)
	m1.state.tanks[0].reload_left_s = 0.0
	var ex := SimTestUtil.of_type(_shoot(m1, 40), &"shell_expired")
	assert_eq(ex.size(), 1)
	assert_ne(ex[0].data["reason"], "obstacle", "no wreck obstacle any more")
	# a tank driving into it collides
	var m2 := _scene({}, Vector2(0, 20), Vector2(0, 0))
	m2.state.tanks[1].hp = 80
	_flat(m2, 0, Vector2(1.2, 10), 0.0, 1.0)
	m2.step({})
	m2.step({})
	assert_false(m2.state.tanks[1].alive)
	var col: Array[SimEvent] = []
	for i in 120:
		col.append_array(SimTestUtil.of_type(m2.step({0: TankCommand.make(1.0)}), &"collision"))
	assert_eq(col.size(), 1)
	assert_eq(col[0].data["obstacle"], "wreck_1")
	assert_gt(m2.state.tanks[0].pos.y, 0.0, "the wreck held the hull back")


func test_the_shot_preview_and_the_bot_shot_check_see_a_clear_line_through_a_wreck() -> void:
	var m := SimTestUtil.new_match(_wreck_opts(), [[0, "t_med"], [1, "t_med"], [1, "t_med"]])
	SimTestUtil.place(m, 0, Vector2(1.2, 40), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, 0), 180.0)
	SimTestUtil.place(m, 2, Vector2(1.2, -30), 180.0)
	m.state.tanks[1].hp = 80
	_shoot(m)
	assert_eq(m.state.wrecks.size(), 1)
	var view := ShotPreview.view_state(m.state, 0, [2] as Array[int])
	var pv := ShotPreview.preview(view, m.state.tanks[0], Vector2(1.2, -30), m.rules)
	assert_false(pv["path_blocked"], "a wreck in the way is no blocker")
	assert_eq(pv["blocker"], "")
	assert_eq(pv["end_kind"], "tank")
	assert_eq(str(pv["end_id"]), "2")


func test_wreck_expires_after_its_lifetime() -> void:
	var opts := {"sim_mut": func(d: Dictionary) -> void: d["wreck_lifetime_s"] = 1.0}
	var m := _scene(opts, Vector2(1.2, 40), Vector2(0, 0))
	m.state.tanks[1].hp = 80
	var died_tick := -1
	for i in 40:
		var ev := m.step({0: TankCommand.make(0.0, 0.0, Vector2(1.2, 0), true)} if i == 0 else {})
		if not SimTestUtil.of_type(ev, &"tank_destroyed").is_empty():
			died_tick = ev[0].tick
			break
	assert_gt(died_tick, 0)
	assert_eq(m.state.wrecks.size(), 1)
	for i in 29:
		m.step({})
	assert_eq(m.state.wrecks.size(), 1, "still there after 29 ticks")
	var ev := m.step({})
	assert_eq(m.state.wrecks.size(), 0, "gone after 30 ticks = wreck_lifetime_s")
	assert_eq(SimTestUtil.of_type(ev, &"wreck_expired").size(), 1)
	assert_eq(ev[0].tick, died_tick + 30)
	assert_false(m.state.tanks[1].alive, "the tank stays dead")


func test_wreck_lifetime_zero_means_forever() -> void:
	var opts := {"sim_mut": func(d: Dictionary) -> void: d["wreck_lifetime_s"] = 0.0}
	var m := _scene(opts, Vector2(1.2, 40), Vector2(0, 0))
	m.state.tanks[1].hp = 80
	_shoot(m, 10)
	for i in 600:
		m.step({})
	assert_eq(m.state.wrecks.size(), 1)


func test_simultaneous_kill_both_destroyed() -> void:
	var results: Array = []
	for run in 2:
		var m := _scene({}, Vector2(1.2, 20), Vector2(1.2, -20))
		m.state.tanks[0].hp = 50
		m.state.tanks[1].hp = 50
		var events := m.step({
			0: TankCommand.make(0.0, 0.0, Vector2(1.2, -20), true),
			1: TankCommand.make(0.0, 0.0, Vector2(1.2, 20), true),
		})
		for i in 20:
			events.append_array(m.step({}))
		assert_eq(SimTestUtil.of_type(events, &"shell_hit").size(), 2, "both shells hit")
		var killed := SimTestUtil.of_type(events, &"tank_destroyed")
		assert_eq(killed.size(), 2, "both tanks destroyed")
		assert_eq(killed[0].tick, killed[1].tick, "on the same tick")
		assert_false(m.state.tanks[0].alive)
		assert_false(m.state.tanks[1].alive)
		assert_eq(m.state.tanks[0].killed_by, 1)
		assert_eq(m.state.tanks[1].killed_by, 0)
		assert_eq(m.state.wrecks.size(), 2)
		results.append([m.state_hash(), events.map(func(e: SimEvent) -> Dictionary: return e.to_dict())])
	assert_eq(results[0], results[1], "deterministic")


func _three_tank_opts() -> Dictionary:
	return {"map_mut": func(d: Dictionary) -> void:
		d["starts"]["a"].append({"team": 0, "pos": [20, 50], "heading_deg": 0})}


func test_two_shells_on_one_tank_in_the_same_tick_all_count() -> void:
	# tanks 0 and 1 fire from x = +1.2 / -1.2 (or swapped) and both shells reach tank 2's hull front on the same tick;
	# tank 2 has 50 hp, each hit does 80: both hits are reported, hp clamps at 0, the lower shell id gets the kill
	var outcomes: Array = []
	for swap in [false, true]:
		var m := SimTestUtil.new_match(_three_tank_opts(), [[0, "t_med"], [0, "t_med"], [1, "t_med"]])
		SimTestUtil.place(m, 0, Vector2(-1.2 if swap else 1.2, 40), 0.0)
		SimTestUtil.place(m, 1, Vector2(1.2 if swap else -1.2, 40), 0.0)
		SimTestUtil.place(m, 2, Vector2(0, 0), 180.0)
		m.state.tanks[2].hp = 50
		var events := m.step({
			0: TankCommand.make(0.0, 0.0, Vector2(m.state.tanks[0].pos.x, 0), true),
			1: TankCommand.make(0.0, 0.0, Vector2(m.state.tanks[1].pos.x, 0), true),
		})
		for i in 10:
			events.append_array(m.step({}))
		var hits := SimTestUtil.of_type(events, &"shell_hit")
		var killed := SimTestUtil.of_type(events, &"tank_destroyed")
		assert_eq(hits.size(), 2, "both hits count (swap %s)" % swap)
		assert_eq(hits[0].tick, hits[1].tick)
		assert_eq(hits[0].data["shell"], 0, "applied in shell id order")
		assert_eq(hits[1].data["shell"], 1)
		assert_eq(hits[1].data["hp"], 0, "hp clamps at 0")
		assert_eq(killed.size(), 1, "destroyed once")
		assert_eq(killed[0].data["by"], 0, "kill credit: owner of the lowest shell id, whoever sat where")
		assert_eq(m.state.tanks[2].killed_by, 0)
		assert_eq(m.state.wrecks.size(), 1)
		outcomes.append([killed[0].data["by"], m.state.tanks[2].hp, hits.size(), m.state.wrecks.size()])
	assert_eq(outcomes[0], outcomes[1], "outcome does not depend on which shooter stands where")


func test_a_hit_in_the_same_tick_is_not_blocked_by_a_wreck_made_that_tick() -> void:
	# shell 0 kills tank 2 on the same tick shell 1 passes through its hull: the second shell still hits tank 2
	# (the tank is still alive in that phase, the wreck appears after it)
	var m := SimTestUtil.new_match(_three_tank_opts(), [[0, "t_med"], [0, "t_med"], [1, "t_med"]])
	SimTestUtil.place(m, 0, Vector2(1.2, 40), 0.0)
	SimTestUtil.place(m, 1, Vector2(-1.2, 40), 0.0)
	SimTestUtil.place(m, 2, Vector2(0, 0), 180.0)
	m.state.tanks[2].hp = 1
	var events := m.step({
		0: TankCommand.make(0.0, 0.0, Vector2(1.2, 0), true),
		1: TankCommand.make(0.0, 0.0, Vector2(-1.2, 0), true),
	})
	for i in 10:
		events.append_array(m.step({}))
	assert_eq(SimTestUtil.of_type(events, &"shell_hit").size(), 2)
	assert_eq(SimTestUtil.of_type(events, &"shell_expired").size(), 0, "no shell expired against the fresh wreck")


func test_dead_tank_shell_in_flight_still_hits() -> void:
	# tank 0 fires, then is destroyed by tank 1's shell while its own shell is still flying; its shell still lands
	var m := _scene({}, Vector2(1.2, 40), Vector2(1.2, -40))
	m.step({0: TankCommand.make(0.0, 0.0, Vector2(1.2, -40), true)})
	m.state.tanks[0].alive = false
	m.state.tanks[0].hp = 0
	var events: Array[SimEvent] = []
	for i in 10:
		events.append_array(m.step({}))
	assert_eq(SimTestUtil.of_type(events, &"shell_hit").size(), 1, "the shell flies on after its owner died")


# --- HEAT --------------------------------------------------------------------------------------------------------

func _heat_opts(pen: float = 100.0) -> Dictionary:
	return {"gun_mut": func(g: Dictionary) -> void:
		g["ammo"] = {"heat": {"pen_mm": pen, "damage_mult": 1.0}}
		g["default_ammo"] = "heat"}


func test_heat_penetration_is_flat_at_every_range() -> void:
	for dist: float in [10.0, 40.0, 70.0, 95.0]:
		var m := _scene(_heat_opts(), Vector2(0, 80), Vector2(0, 0))
		var s := _flat(m, 0, Vector2(1.2, 3.0 + dist), 0.0, 1.0)
		s.ammo = "heat"
		var hits := SimTestUtil.of_type(_run(m, 20), &"shell_hit")
		assert_eq(hits.size(), 1, "at %s m" % dist)
		assert_eq(hits[0].data["pen"], 100.0, "HEAT pen does not fall with the distance (%s m)" % dist)
		assert_eq(hits[0].data["ammo"], "heat")
		assert_almost_eq(float(hits[0].data["distance"]), dist, 1e-3)


func test_fired_shells_use_the_guns_default_ammo() -> void:
	var m := _scene(_heat_opts(), Vector2(1.2, 40), Vector2(0, 0))
	var events := _shoot(m)
	assert_eq(SimTestUtil.of_type(events, &"shot_fired")[0].data["ammo"], "heat")
	assert_eq(SimTestUtil.of_type(events, &"shell_hit")[0].data["pen"], 100.0)


func test_heat_ricochets_above_its_own_angle() -> void:
	var opts := _heat_opts(100.0)
	opts["armour_mut"] = func(d: Dictionary) -> void: d["heat_ricochet_deg"] = 50
	# a 55 degree hit on the 100 mm side-on plate: AP (70) would not ricochet, HEAT (50) does; pen 100 < 3 x 100
	var m := _scene(opts, Vector2(80, 80), Vector2(0, 0))
	var s := _flat(m, 0, Vector2(1.2 + 20.0 * tan(deg_to_rad(55.0)), 23.0), 0.0, 1.0)
	s.dir = Vector2(-sin(deg_to_rad(55.0)), -cos(deg_to_rad(55.0)))
	s.ammo = "heat"
	var hits := SimTestUtil.of_type(_run(m, 20), &"shell_hit")
	assert_eq(hits.size(), 1)
	assert_eq(hits[0].data["face"], "front")
	assert_gt(float(hits[0].data["impact_deg"]), 50.0)
	assert_eq(hits[0].data["result"], "ricochet")
	var m2 := _scene(opts, Vector2(80, 80), Vector2(0, 0))
	var s2 := _flat(m2, 0, Vector2(1.2 + 20.0 * tan(deg_to_rad(55.0)), 23.0), 0.0, 1.0)
	s2.dir = s.dir
	s2.ammo = "ap"
	var h2 := SimTestUtil.of_type(_run(m2, 20), &"shell_hit")
	assert_ne(h2[0].data["result"], "ricochet", "the same shot with AP is under its 70 degrees")


# --- HE (ADR 0020 amendment: the howitzers) ---------------------------------------------------------------------

func _he_opts(pen: float = 50.0) -> Dictionary:
	return {"gun_mut": func(g: Dictionary) -> void:
		g["ammo"] = {"he": {"pen_mm": pen, "damage_mult": 1.0}}
		g["default_ammo"] = "he"}


func test_he_shell_on_a_thick_front_is_the_floor_partial_with_the_exact_number() -> void:
	# t_med front 100 mm @ 0, gun damage 100, he pen 50: r = 0.5, below the curve (ADR 0032): HE floor 0.30; front x0.8
	var m := _scene(_he_opts(), Vector2(0, 40), Vector2(0, 0))
	var events := _shoot(m)
	var shot := SimTestUtil.of_type(events, &"shot_fired")[0]
	assert_eq(shot.data["ammo"], "he")
	var hits := SimTestUtil.of_type(events, &"shell_hit")
	assert_eq(hits.size(), 1)
	assert_eq(hits[0].data["ammo"], "he")
	assert_eq(hits[0].data["face"], "front")
	assert_eq(hits[0].data["result"], "partial")
	assert_eq(hits[0].data["damage"], 24, "100 * 0.30 * 0.8")
	assert_eq(hits[0].data["pen"], 50.0, "flat pen at every range")
	assert_eq(m.state.tanks[1].hp, 600 - 24)


func test_he_shell_on_a_thin_rear_pens_for_full_damage_and_the_face_bonus() -> void:
	var m := _scene(_he_opts(), Vector2(0, 40), Vector2(0, 0), 0.0)   # the target's rear faces the shooter: 20 mm
	var hits := SimTestUtil.of_type(_shoot(m), &"shell_hit")
	assert_eq(hits[0].data["face"], "rear")
	assert_eq(hits[0].data["result"], "pen")
	assert_eq(hits[0].data["damage"], 115, "100 * 1.15 (a square rear hit keeps its bonus)")


func test_he_never_ricochets_where_ap_would() -> void:
	var opts := _he_opts(100.0)
	opts["armour_mut"] = func(d: Dictionary) -> void: d["ricochet_deg"] = 50
	var results: Dictionary = {}
	for ammo: String in ["he", "ap"]:
		var m := _scene(opts, Vector2(80, 80), Vector2(0, 0))
		var s := _flat(m, 0, Vector2(1.2 + 20.0 * tan(deg_to_rad(55.0)), 23.0), 0.0, 1.0)
		s.dir = Vector2(-sin(deg_to_rad(55.0)), -cos(deg_to_rad(55.0)))
		s.ammo = ammo
		var hits := SimTestUtil.of_type(_run(m, 20), &"shell_hit")
		assert_eq(hits.size(), 1)
		results[ammo] = hits[0].data
	assert_eq(results["he"]["result"], "pen" if float(results["he"]["r"]) >= 1.0 else "partial", "HE bursts on impact: never a ricochet")
	assert_gt(int(results["he"]["damage"]), 0)
	assert_ne(results["he"]["result"], "ricochet")
	assert_eq(results["ap"]["result"], "ricochet", "the same shot with AP is over its (lowered) 50 degrees")


## Re-pinned for roadmap 2.1b (configuration id in the hash) and 2.4 (abilities, crew assist record state in the hash); the events (108) and the rng stream are unchanged.
## Re-pinned 2026-12-02 (ADR 0048: crew picks wait, no timeout: `offer_deadline_tick` left the crew state hash); was -427418514916856281, events unchanged.
const GOLDEN_SPREAD_ZERO_HASH: int = -7539573183655620764
const GOLDEN_SPREAD_ZERO_EVENTS: int = 108

# --- spread knobs (B027) ---------------------------------------------------------------------------------------------

func _spread_match(pen_f: float, dmg_f: float, keys: bool = true, seed_value: int = 5) -> Match:
	var opts := {"armour_mut": func(d: Dictionary) -> void:
		if keys:
			d["pen_spread_frac"] = pen_f
			d["damage_spread_frac"] = dmg_f,
		"gun_mut": func(g: Dictionary) -> void:
			g["dispersion"]["base_deg"] = 0.5
			g["reload_s"] = 0.5}
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.add_seat(0, "t_med")
	setup.add_seat(1, "t_med")
	var m := Match.new(SimTestUtil.new_db(opts), setup, seed_value)
	SimTestUtil.place(m, 0, Vector2(0, 30), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -30), 180.0)
	m.state.tanks[0].hp = 100000
	m.state.tanks[1].hp = 100000
	for i in 400:
		m.step({0: TankCommand.make(0.0, 0.0, m.state.tanks[1].pos, true),
			1: TankCommand.make(0.0, 0.0, m.state.tanks[0].pos, true)})
	return m


func test_spread_knobs_at_zero_change_nothing() -> void:
	var absent := _spread_match(0.0, 0.0, false)
	var zero := _spread_match(0.0, 0.0, true)
	assert_gt(SimTestUtil.of_type(absent.event_log, &"shell_hit").size(), 10, "sanity: many hits")
	assert_eq(zero.state_hash(), absent.state_hash(), "knobs 0: byte-identical to the keys being absent")
	assert_eq(zero.rules.armour.pen_spread_frac, 0.0)


func test_spread_knobs_at_zero_hash_to_the_pinned_golden_value() -> void:
	# regression guard for the random-number order of a duel (two draws per shot, none for the knobs at 0): fixture tanks,
	# gun with 0.5 deg dispersion, both firing every reload for 400 ticks, seed 5. The constant is the hash recorded when
	# the knobs were added; change it only when the rules deliberately change the random stream or the outcome.
	var m := _spread_match(0.0, 0.0, true, 5)
	assert_eq(m.state_hash(), GOLDEN_SPREAD_ZERO_HASH, "state hash after 400 ticks (%d shots hit)" % SimTestUtil.of_type(m.event_log, &"shell_hit").size())
	assert_eq(m.event_log.size(), GOLDEN_SPREAD_ZERO_EVENTS, "and the number of events")


func test_spread_knobs_scale_pen_and_damage_deterministically() -> void:
	var a := _spread_match(0.1, 0.2)
	var b := _spread_match(0.1, 0.2)
	var plain := _spread_match(0.0, 0.0)
	assert_eq(a.state_hash(), b.state_hash(), "same seed, same knobs: same match")
	assert_ne(a.state_hash(), plain.state_hash())
	var pens: Dictionary = {}
	var dmgs: Dictionary = {}
	for e in SimTestUtil.of_type(a.event_log, &"shell_hit"):
		pens[snappedf(float(e.data["pen"]), 0.001)] = true
		dmgs[int(e.data["damage"])] = true
	assert_gt(pens.size(), 5, "penetration varies per hit")
	assert_gt(dmgs.size(), 5, "and so does the damage")
	for e in SimTestUtil.of_type(a.event_log, &"shell_hit"):
		var base: float = a.defs[0].gun.pen_of()
		assert_between(float(e.data["pen"]), base * 0.9 - 1e-6, base * 1.1 + 1e-6, "pen within +-10 %")
		assert_lte(int(e.data["damage"]), roundi(100.0 * 1.2 * 1.15))
	# one knob only: only the pen varies
	var pen_only := _spread_match(0.1, 0.0)
	var d1: Dictionary = {}
	for e in SimTestUtil.of_type(pen_only.event_log, &"shell_hit"):
		if e.data["result"] == "pen":
			d1[int(e.data["damage"])] = true
	assert_eq(d1.size(), 1, "damage is fixed when only the pen spread is on (pen results do 100 x 0.8 or 1.15)")


func test_batch_override_of_the_spread_knobs_is_a_rules_field() -> void:
	var m := SimTestUtil.new_match()
	assert_eq(m.rules.armour.pen_spread_frac, 0.0)
	m.rules.armour.pen_spread_frac = 0.05
	assert_eq(m.rules.armour.pen_spread_frac, 0.05)

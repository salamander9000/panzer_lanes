extends GutTest
## Shells: flight per tick, range, obstacles (low / high), hull-down cover, hull vs turret, faces from turret yaw,
## hit events and damage, kills, wrecks, simultaneous kills.
## Gun: 300 m/s = 10 m per tick, range 200, pen 150 / 100 / 50 mm at 0 / 100 / 200 m, damage 100. Test tank hull 6 x 3
## (z +-3 at heading 0), turret 2 x 2 at pivot +0.5, hull front 100 mm, turret front 100 mm. A shooter at (x, z) heading
## 0 has its muzzle at (x, z - 3.5). A target at heading 180 shows its front to a shooter south of it.


## Hit height of a turret hit on the test tanks (hull 1.5 m, turret 1.5 .. 2.2 m); manual shells default to 0 (hull).
const TURRET_H: float = 2.0


func after_each() -> void:
	SimTestUtil.cleanup()


func _wall(id: String, height: String, center: Vector2, w: float = 10.0, d: float = 1.0) -> Dictionary:
	return {"map_mut": func(m: Dictionary) -> void: m["obstacles"].append(SimTestUtil.box(id, height, center, w, d))}


## Match with the shooter (tank 0) at `shooter` heading north and the target (tank 1) at `target` heading south.
func _scene(opts: Dictionary, shooter: Vector2, target: Vector2, target_heading: float = 180.0) -> Match:
	var m := SimTestUtil.new_match(opts)
	SimTestUtil.place(m, 0, shooter, 0.0)
	SimTestUtil.place(m, 1, target, target_heading)
	return m


## Fires tank 0 straight ahead on the first tick, then steps without commands; returns all events.
func _shoot(m: Match, ticks: int = 30) -> Array[SimEvent]:
	var events: Array[SimEvent] = []
	var aim := Vector2(m.state.tanks[0].pos.x, -1000.0)
	events.append_array(m.step({0: TankCommand.make(0.0, 0.0, aim, true)}))
	for i in ticks - 1:
		events.append_array(m.step({}))
	return events


## Options making every shot without a tank near the aim point fly at a turret height (between the test hull top 1.5
## and the turret top 2.2); merges into [param opts].
func _turret_height(opts: Dictionary = {}) -> Dictionary:
	opts["sim_mut"] = func(d: Dictionary) -> void: d["shells"]["default_aim_height_m"] = TURRET_H
	return opts


func _manual_shell(m: Match, owner: int, pos: Vector2, heading_deg: float, height: float = 0.0) -> ShellState:
	var s := ShellState.new()
	s.hit_height = height
	s.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	s.owner = owner
	s.pos = pos
	s.prev_pos = pos
	s.dir = SimMath.dir(deg_to_rad(heading_deg))
	s.speed = m.defs[owner].gun.shell_speed_mps
	m.state.shells.append(s)
	return s


func _point(e: SimEvent) -> Vector2:
	var p: Array = e.data["point"]
	return Vector2(float(p[0]), float(p[1]))


# --- flight ---------------------------------------------------------------------------------------------------

func test_shell_travels_speed_times_dt_per_tick() -> void:
	var m := _scene({}, Vector2(0, 50), Vector2(80, 80))
	m.step({0: TankCommand.make(0.0, 0.0, Vector2(0, -1000), true)})
	var s := m.state.shells[0]
	assert_true(s.prev_pos.is_equal_approx(Vector2(0, 46.5)), "started at the muzzle")
	assert_true(s.pos.is_equal_approx(Vector2(0, 36.5)), "fired this tick: already swept its first 10 m")
	assert_almost_eq(s.travelled, 10.0, 1e-6)
	m.step({})
	assert_true(s.prev_pos.is_equal_approx(Vector2(0, 36.5)))
	assert_true(s.pos.is_equal_approx(Vector2(0, 26.5)))
	assert_almost_eq(s.travelled, 20.0, 1e-6)


func test_max_range_expiry() -> void:
	var opts := {"map_mut": func(d: Dictionary) -> void: d["bounds"] = {"min": [-500, -500], "max": [500, 500]}}
	var m := _scene(opts, Vector2(0, 0), Vector2(300, 300))
	var events := _shoot(m, 40)
	var ex := SimTestUtil.of_type(events, &"shell_expired")
	assert_eq(ex.size(), 1)
	assert_eq(ex[0].data["reason"], "range")
	assert_eq(ex[0].tick, 19, "20 segments of 10 m = 200 m")
	assert_almost_eq(_point(ex[0]).y, -3.5 - 200.0, 1e-3, "ends exactly at max range")
	assert_eq(m.state.shells.size(), 0)


func test_shell_leaving_the_bounds_expires() -> void:
	var m := _scene({}, Vector2(0, -90), Vector2(80, 80))
	var events := _shoot(m, 5)
	var ex := SimTestUtil.of_type(events, &"shell_expired")
	assert_eq(ex.size(), 1)
	assert_eq(ex[0].data["reason"], "bounds")
	assert_almost_eq(_point(ex[0]).y, -100.0, 1e-3, "at the edge")


func test_high_obstacle_stops_the_shell() -> void:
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


func test_no_self_hit() -> void:
	var m := _scene({}, Vector2(0, 0), Vector2(80, 80))
	_manual_shell(m, 0, Vector2(0, 10), 0.0)   # flies north straight through the shooter
	var events: Array[SimEvent] = []
	for i in 5:
		events.append_array(m.step({}))
	assert_eq(SimTestUtil.of_type(events, &"shell_hit").size(), 0)
	assert_eq(m.state.tanks[0].hp, m.state.tanks[0].max_hp)


# --- hull-down cover -----------------------------------------------------------------------------------------

func test_low_wall_blocks_a_hull_hit_close_behind_it() -> void:
	# hedge z 9.5..10.5, target hull front at z = 3 (gap 6.5 m <= 12); x = 1.2 misses the turret (x +-1)
	for phase in 10:   # shift the shooter so that wall and hull entry fall into every position of the 10 m segments
		var opts := _wall("hedge", "low", Vector2(0, 10))
		var m := _scene(opts, Vector2(1.2, 40.0 + phase), Vector2(0, 0))
		var events := _shoot(m)
		var ex := SimTestUtil.of_type(events, &"shell_expired")
		assert_eq(ex.size(), 1, "phase %d" % phase)
		assert_eq(ex[0].data["reason"], "low_cover", "phase %d" % phase)
		assert_eq(ex[0].data["obstacle"], "hedge")
		assert_almost_eq(_point(ex[0]).y, 9.5, 1e-3, "the wall's exit point")
		assert_eq(SimTestUtil.of_type(events, &"shell_hit").size(), 0, "phase %d" % phase)
		assert_eq(m.state.tanks[1].hp, m.state.tanks[1].max_hp)
		assert_eq(m.state.shells.size(), 0)


func test_low_wall_does_not_block_a_turret_hit() -> void:
	var opts := _turret_height(_wall("hedge", "low", Vector2(0, 10)))
	var m := _scene(opts, Vector2(0, 40), Vector2(0, 0))
	var events := _shoot(m)
	var hits := SimTestUtil.of_type(events, &"shell_hit")
	assert_eq(hits.size(), 1)
	assert_eq(hits[0].data["part"], "turret", "hull-down: only the turret can be hit")
	assert_eq(hits[0].data["target"], 1)
	assert_eq(SimTestUtil.of_type(events, &"shell_expired").size(), 0)


func test_low_wall_never_blocks_a_turret_hit_whatever_the_tick_phase() -> void:
	# same as the hull test above but through the turret line (x = 0): the result must not depend on where the
	# 10 m segments fall (a segment ending between hull front and turret face used to become a blocked hull hit)
	for phase in 10:
		var opts := _turret_height(_wall("hedge", "low", Vector2(0, 10)))
		var m := _scene(opts, Vector2(0, 40.0 + phase), Vector2(0, 0))
		var events := _shoot(m)
		var hits := SimTestUtil.of_type(events, &"shell_hit")
		assert_eq(hits.size(), 1, "phase %d" % phase)
		assert_eq(hits[0].data["part"], "turret", "phase %d" % phase)
		assert_eq(SimTestUtil.of_type(events, &"shell_expired").size(), 0, "phase %d" % phase)


func test_low_wall_does_not_cover_a_hull_far_behind_it() -> void:
	var opts := _wall("hedge", "low", Vector2(0, 10))
	var m := _scene(opts, Vector2(1.2, 40), Vector2(0, -40))   # hull entry z = -37: 46.5 m behind the wall
	var events := _shoot(m, 40)
	var hits := SimTestUtil.of_type(events, &"shell_hit")
	assert_eq(hits.size(), 1)
	assert_eq(hits[0].data["part"], "hull")


func test_shooter_behind_its_own_low_wall_hits_a_distant_hull() -> void:
	var opts := _wall("hedge", "low", Vector2(0, 10))
	var m := _scene(opts, Vector2(1.2, 15), Vector2(0, -40))   # muzzle z = 11.5, wall in front of it
	var events := _shoot(m, 40)
	var hits := SimTestUtil.of_type(events, &"shell_hit")
	assert_eq(hits.size(), 1, "the shell flew over the wall and hit the far hull")
	assert_eq(hits[0].data["part"], "hull")
	assert_eq(SimTestUtil.of_type(events, &"shell_expired").size(), 0)


func test_low_cover_boundary_at_low_cover_m() -> void:
	# wall exit at z = 9.5; hull entry exactly 12 m later (z = -2.5) is covered, 12.5 m is not
	for case: Array in [[-2.5 + 0.0, true], [-3.0, false]]:
		var hull_front_z: float = case[0]
		var opts := _wall("hedge", "low", Vector2(0, 10))
		var m := _scene(opts, Vector2(1.2, 40), Vector2(0, hull_front_z - 3.0))
		var events := _shoot(m)
		var covered := not SimTestUtil.of_type(events, &"shell_expired").is_empty()
		assert_eq(covered, case[1], "hull front at z = %s" % hull_front_z)


func test_cover_still_applies_when_a_segment_ends_exactly_at_the_wall_exit() -> void:
	# wall z 26.5..27.5; shooter muzzle z = 36.5, so the first 10 m segment ends exactly on the wall's far face (26.5);
	# the hull front is at z = 20 (6.5 m on): covered, decided next tick from the flight memory
	var opts := _wall("hedge", "low", Vector2(0, 27.0))
	var m := _scene(opts, Vector2(1.2, 40), Vector2(0, 17.0))
	var events := _shoot(m)
	var ex := SimTestUtil.of_type(events, &"shell_expired")
	assert_eq(ex.size(), 1)
	assert_eq(ex[0].data["reason"], "low_cover")
	assert_eq(ex[0].data["obstacle"], "hedge")
	assert_almost_eq(_point(ex[0]).y, 26.5, 1e-3)
	assert_eq(m.state.tanks[1].hp, m.state.tanks[1].max_hp)


# --- hull vs turret, faces, damage ---------------------------------------------------------------------------

func test_hull_or_turret_by_where_the_line_crosses() -> void:
	# at a turret height the line through the middle meets the turret box; at the default (hull) height beside it: hull
	var m := _scene(_turret_height(), Vector2(0, 40), Vector2(0, 0))
	var hits := SimTestUtil.of_type(_shoot(m), &"shell_hit")
	assert_eq(hits[0].data["part"], "turret", "through the middle: turret box first")
	assert_eq(hits[0].data["face"], "front")
	var m2 := _scene({}, Vector2(1.2, 40), Vector2(0, 0))
	hits = SimTestUtil.of_type(_shoot(m2), &"shell_hit")
	assert_eq(hits[0].data["part"], "hull", "beside the turret: hull")
	assert_eq(hits[0].data["face"], "front")
	assert_almost_eq(float(hits[0].data["impact_deg"]), 0.0, 1e-3)
	assert_almost_eq(_point(hits[0]).y, 3.0, 1e-3, "hull front plane z = 3")


func test_segment_ending_between_hull_front_and_turret_is_a_turret_hit() -> void:
	# target at the origin facing south: hull front plane z = 3, turret box z -0.5..1.5 (pivot +0.5, 2 m deep).
	# A manual shell from z = 12.5 sweeps 12.5 -> 2.5: enters the hull at z = 3, ends 1 m in, before the turret face.
	var m := _scene({}, Vector2(0, 80), Vector2(0, 0))
	var turret_front_z := m.state.tanks[1].turret_obb().center.y + m.state.tanks[1].turret_obb().half_len
	assert_gt(turret_front_z, 0.0, "sanity: turret front plane is on the shooter's side of the centre")
	assert_lt(turret_front_z, 2.5, "sanity: the segment end (z = 2.5) is before the turret face")
	_manual_shell(m, 0, Vector2(0, 12.5), 0.0, TURRET_H)
	var events := m.step({})
	var hits := SimTestUtil.of_type(events, &"shell_hit")
	assert_eq(hits.size(), 1)
	assert_eq(hits[0].data["part"], "turret")
	assert_eq(hits[0].data["face"], "front")
	assert_almost_eq(_point(hits[0]).y, turret_front_z, 1e-3, "entry point on the turret face, beyond the segment end")
	assert_lt(_point(hits[0]).y, 2.5)
	assert_eq(m.state.shells.size(), 0)
	# same result for every position of the segments relative to the target
	for phase in 10:
		var m2 := _scene({}, Vector2(0, 80), Vector2(0, 0))
		_manual_shell(m2, 0, Vector2(0, 3.0 + 0.1 + float(phase)), 0.0, TURRET_H)
		var h2 := SimTestUtil.of_type(m2.step({}), &"shell_hit")
		assert_eq(h2.size(), 1, "phase %d" % phase)
		assert_eq(h2[0].data["part"], "turret", "phase %d" % phase)


func test_hit_distance_of_a_continued_turret_hit_is_the_turret_entry() -> void:
	var m := _scene({}, Vector2(0, 80), Vector2(0, 0))
	var turret_front_z := m.state.tanks[1].turret_obb().center.y + m.state.tanks[1].turret_obb().half_len
	_manual_shell(m, 0, Vector2(0, 12.5), 0.0, TURRET_H)
	var hits := SimTestUtil.of_type(m.step({}), &"shell_hit")
	var gun: GunDef = m.defs[0].gun
	assert_almost_eq(float(hits[0].data["pen"]), gun.pen_at(12.5 - turret_front_z), 1e-3)


func test_line_missing_the_turret_box_stays_a_hull_hit_even_when_the_segment_ends_early() -> void:
	# x = 1.2 passes beside the turret (x +-1): the same short segment 12.5 -> 2.5 is a hull hit (hull height)
	var m := _scene({}, Vector2(1.2, 80), Vector2(0, 0))
	_manual_shell(m, 0, Vector2(1.2, 12.5), 0.0, 1.0)
	var hits := SimTestUtil.of_type(m.step({}), &"shell_hit")
	assert_eq(hits.size(), 1)
	assert_eq(hits[0].data["part"], "hull")
	assert_eq(hits[0].data["face"], "front")
	assert_almost_eq(_point(hits[0]).y, 3.0, 1e-3)


func test_continued_turret_line_stops_at_max_range() -> void:
	# the shell's range ends 0.5 m inside the hull, before the turret face: it never reaches the turret; at a turret
	# height that is not a hull hit either, the shell just ends at max range (having passed over the tank)
	var m := _scene({}, Vector2(0, 80), Vector2(0, 0))
	var s := _manual_shell(m, 0, Vector2(0, 12.5), 0.0, TURRET_H)
	s.travelled = m.defs[0].gun.max_range_m - 10.0   # this tick is the last: segment 12.5 -> 2.5
	var events := m.step({})
	assert_eq(SimTestUtil.of_type(events, &"shell_hit").size(), 0, "range ends before the turret: no turret hit")
	var ex := SimTestUtil.of_type(events, &"shell_expired")
	assert_eq(ex.size(), 1)
	assert_eq(ex[0].data["reason"], "range")
	assert_eq(ex[0].data["over"], 1, "it passed over the tank")


func test_turret_faces_follow_the_turret_yaw() -> void:
	# target hull faces south (front towards the shooter) but its turret points east: the shell meets the turret side
	var m := _scene(_turret_height(), Vector2(0, 40), Vector2(0, 0))
	m.state.tanks[1].turret_yaw = deg_to_rad(90.0)
	var hits := SimTestUtil.of_type(_shoot(m), &"shell_hit")
	assert_eq(hits[0].data["part"], "turret")
	assert_eq(hits[0].data["face"], "side", "turret oriented by turret yaw, not by the hull")
	var m2 := _scene(_turret_height(), Vector2(0, 40), Vector2(0, 0))
	m2.state.tanks[1].turret_yaw = deg_to_rad(0.0)   # turret turned away from the shooter
	hits = SimTestUtil.of_type(_shoot(m2), &"shell_hit")
	assert_eq(hits[0].data["face"], "rear")
	assert_eq(hits[0].data["part"], "turret")


func test_hull_faces_front_side_rear() -> void:
	var cases := [
		[Vector2(1.2, 40), Vector2(0, 0), 180.0, "front"],   # target faces the shooter
		[Vector2(1.2, 40), Vector2(0, 0), 0.0, "rear"],
		[Vector2(30, 1.2), Vector2(0, 0), 0.0, "side"],
	]
	for c: Array in cases:
		var m := _scene({}, c[0], c[1], c[2])
		if c[3] == "side":
			# shooter east of the target firing west
			SimTestUtil.place(m, 0, Vector2(30, 1.2), 270.0)   # z = 1.2: beside the turret box (z up to 0.5)
			var aim := Vector2(-1000, 1.2)
			var events: Array[SimEvent] = m.step({0: TankCommand.make(0.0, 0.0, aim, true)})
			for i in 20:
				events.append_array(m.step({}))
			var hits := SimTestUtil.of_type(events, &"shell_hit")
			assert_eq(hits[0].data["face"], "side")
			assert_eq(hits[0].data["part"], "hull", "z = 1.2 passes beside the turret box")
		else:
			var hits := SimTestUtil.of_type(_shoot(m), &"shell_hit")
			assert_eq(hits[0].data["part"], "hull")
			assert_eq(hits[0].data["face"], c[3])


func test_hit_uses_penetration_at_flight_distance() -> void:
	var m := _scene({}, Vector2(1.2, 40), Vector2(0, 0))
	var hits := SimTestUtil.of_type(_shoot(m), &"shell_hit")
	var distance := 40.0 - 3.5 - 3.0   # muzzle z 36.5 to the hull front at z = 3
	var gun: GunDef = m.defs[0].gun
	assert_almost_eq(float(hits[0].data["pen"]), gun.pen_at(distance), 1e-3)
	assert_almost_eq(float(hits[0].data["distance"]), distance, 1e-3, "the event carries the flight distance")
	assert_eq(hits[0].data["result"], "pen")
	assert_eq(hits[0].data["damage"], 100)
	assert_eq(m.state.tanks[1].hp, 500)
	assert_eq(hits[0].data["hp"], 500)


func test_ricochet_event_stops_the_shell_without_damage() -> void:
	var opts := {"tank_mut": func(_id: String, d: Dictionary) -> void: d["armour"]["hull"]["front"]["slope_deg"] = 80}
	var m := _scene(opts, Vector2(1.2, 40), Vector2(0, 0))
	var events := _shoot(m)
	var hits := SimTestUtil.of_type(events, &"shell_hit")
	assert_eq(hits.size(), 1)
	assert_eq(hits[0].data["result"], "ricochet")
	assert_eq(hits[0].data["damage"], 0)
	assert_eq(m.state.tanks[1].hp, 600)
	assert_eq(m.state.shells.size(), 0, "Phase 1: a ricochet ends the shell")


func test_casemate_hits_are_hull_hits() -> void:
	var m := SimTestUtil.new_match({}, [[0, "t_med"], [1, "t_case"]])
	SimTestUtil.place(m, 0, Vector2(0, 40), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, 0), 180.0)
	var hits := SimTestUtil.of_type(_shoot(m), &"shell_hit")
	assert_eq(hits[0].data["part"], "hull")


func test_shell_fired_this_tick_can_hit_this_tick() -> void:
	# target hull front 5 m ahead of the muzzle: the shot and the hit are in the same step
	var m := _scene({}, Vector2(1.2, 0), Vector2(0, -11.5))   # hull front z = -8.5; muzzle z = -3.5
	var events := m.step({0: TankCommand.make(0.0, 0.0, Vector2(1.2, -1000), true)})
	assert_eq(SimTestUtil.of_type(events, &"shot_fired").size(), 1)
	assert_eq(SimTestUtil.of_type(events, &"shell_hit").size(), 1)
	assert_eq(m.state.shells.size(), 0)


func test_nearest_target_wins() -> void:
	var opts := {"map_mut": func(d: Dictionary) -> void:
		d["starts"]["a"].append({"team": 1, "pos": [50, -50], "heading_deg": 180})}
	var m := SimTestUtil.new_match(opts, [[0, "t_med"], [1, "t_med"], [1, "t_med"]], 1)
	SimTestUtil.place(m, 0, Vector2(1.2, 40), 0.0)
	SimTestUtil.place(m, 1, Vector2(1.2, -40), 180.0)
	SimTestUtil.place(m, 2, Vector2(1.2, 0), 180.0)   # nearer, in the line
	var hits := SimTestUtil.of_type(_shoot(m, 40), &"shell_hit")
	assert_eq(hits.size(), 1)
	assert_eq(hits[0].data["target"], 2)


# --- kills, wrecks -------------------------------------------------------------------------------------------

func test_kill_destroys_the_tank_and_leaves_a_wreck() -> void:
	var m := _scene({}, Vector2(1.2, 40), Vector2(0, 0))
	m.state.tanks[1].hp = 100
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


func test_wreck_is_a_high_obstacle_for_shells_and_tanks() -> void:
	var m := _scene({}, Vector2(1.2, 40), Vector2(0, 0))
	m.state.tanks[1].hp = 100
	_shoot(m)
	m.state.tanks[0].reload_left_s = 0.0
	var events := _shoot(m, 40)   # second shot at the wreck
	var ex := SimTestUtil.of_type(events, &"shell_expired")
	assert_eq(ex.size(), 1)
	assert_eq(ex[0].data["reason"], "obstacle")
	assert_eq(ex[0].data["obstacle"], "wreck_1")
	assert_eq(SimTestUtil.of_type(events, &"shell_hit").size(), 0, "a dead tank cannot be hit again")
	# a tank driving into it collides
	var m2 := _scene({}, Vector2(0, 20), Vector2(0, 0))
	m2.state.tanks[1].hp = 100
	_manual_shell(m2, 0, Vector2(1.2, 10), 0.0)
	m2.step({})
	m2.step({})
	assert_false(m2.state.tanks[1].alive)
	var col: Array[SimEvent] = []
	for i in 120:
		col.append_array(SimTestUtil.of_type(m2.step({0: TankCommand.make(1.0)}), &"collision"))
	assert_eq(col.size(), 1)
	assert_eq(col[0].data["obstacle"], "wreck_1")


func test_wreck_expires_after_its_lifetime() -> void:
	var opts := {"sim_mut": func(d: Dictionary) -> void: d["wreck_lifetime_s"] = 1.0}
	var m := _scene(opts, Vector2(1.2, 40), Vector2(0, 0))
	m.state.tanks[1].hp = 100
	var died_tick := -1
	for i in 40:
		var ev := m.step({0: TankCommand.make(0.0, 0.0, Vector2(1.2, -1000), true)} if i == 0 else {})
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
	m.state.tanks[1].hp = 100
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
			0: TankCommand.make(0.0, 0.0, Vector2(1.2, -1000), true),
			1: TankCommand.make(0.0, 0.0, Vector2(1.2, 1000), true),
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
	# tank 2 has 100 hp, each hit does 100: both hits are reported, hp clamps at 0, the lower shell id gets the kill
	var outcomes: Array = []
	for swap in [false, true]:
		var m := SimTestUtil.new_match(_three_tank_opts(), [[0, "t_med"], [0, "t_med"], [1, "t_med"]])
		SimTestUtil.place(m, 0, Vector2(-1.2 if swap else 1.2, 40), 0.0)
		SimTestUtil.place(m, 1, Vector2(1.2 if swap else -1.2, 40), 0.0)
		SimTestUtil.place(m, 2, Vector2(0, 0), 180.0)
		m.state.tanks[2].hp = 100
		var events := m.step({
			0: TankCommand.make(0.0, 0.0, Vector2(m.state.tanks[0].pos.x, -1000), true),
			1: TankCommand.make(0.0, 0.0, Vector2(m.state.tanks[1].pos.x, -1000), true),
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
	# shell 0 kills tank 2 on the same tick shell 1 passes through its hull: the second shell still hits tank 2,
	# it does not stop at a wreck (wrecks appear after the shell phase)
	var m := SimTestUtil.new_match(_three_tank_opts(), [[0, "t_med"], [0, "t_med"], [1, "t_med"]])
	SimTestUtil.place(m, 0, Vector2(1.2, 40), 0.0)
	SimTestUtil.place(m, 1, Vector2(-1.2, 40), 0.0)
	SimTestUtil.place(m, 2, Vector2(0, 0), 180.0)
	m.state.tanks[2].hp = 1
	var events := m.step({
		0: TankCommand.make(0.0, 0.0, Vector2(1.2, -1000), true),
		1: TankCommand.make(0.0, 0.0, Vector2(-1.2, -1000), true),
	})
	for i in 10:
		events.append_array(m.step({}))
	assert_eq(SimTestUtil.of_type(events, &"shell_hit").size(), 2)
	assert_eq(SimTestUtil.of_type(events, &"shell_expired").size(), 0, "no shell expired against the fresh wreck")


func test_dead_tank_shell_in_flight_still_hits() -> void:
	# tank 0 fires, then is destroyed by tank 1's shell while its own shell is still flying; its shell still lands
	var m := _scene({}, Vector2(1.2, 40), Vector2(1.2, -40))
	m.step({0: TankCommand.make(0.0, 0.0, Vector2(1.2, -1000), true)})
	m.state.tanks[0].alive = false
	m.state.tanks[0].hp = 0
	var events: Array[SimEvent] = []
	for i in 10:
		events.append_array(m.step({}))
	assert_eq(SimTestUtil.of_type(events, &"shell_hit").size(), 1, "the shell flies on after its owner died")


# --- turret hit along the flight line: ordering, turret orientation, casemates, low walls --------------------------

## Shooter tank 0 far away, tanks 1 and 2 on team 1 (start `a` gets a third place).
func _two_targets() -> Match:
	var opts := {"map_mut": func(d: Dictionary) -> void:
		d["starts"]["a"].append({"team": 1, "pos": [50, -50], "heading_deg": 180})}
	var m := SimTestUtil.new_match(opts, [[0, "t_med"], [1, "t_med"], [1, "t_med"]], 1)
	SimTestUtil.place(m, 0, Vector2(0, 80), 0.0)
	return m


func test_continued_turret_hit_is_ordered_by_its_hull_entry() -> void:
	# tank A at the origin (hull front plane z = 3), tank B overlapping it (placed, no collision phase here) with its
	# hull front at z = 2.7: both are entered by the segment 12.5 -> 2.5 and both would be continued turret hits; A's hull
	# entry is first, so A is hit whatever the ids (the ordering distance is the hull entry)
	for a_id: int in [1, 2]:
		var b_id: int = 3 - a_id
		var m := _two_targets()
		SimTestUtil.place(m, a_id, Vector2(0, 0), 180.0)
		SimTestUtil.place(m, b_id, Vector2(0, -0.3), 180.0)
		_manual_shell(m, 0, Vector2(0, 12.5), 0.0, TURRET_H)
		var events: Array[SimEvent] = []
		Shells.step_all(m.state, m.rules, events)
		var hits := SimTestUtil.of_type(events, &"shell_hit")
		assert_eq(hits.size(), 1, "one hit (A = %d)" % a_id)
		assert_eq(hits[0].data["target"], a_id, "the tank entered first is hit")
		assert_eq(hits[0].data["part"], "turret", "still resolved as a turret hit")


func test_continued_turret_hit_with_the_turret_turned_off_the_hull_axis() -> void:
	# turret turned east: the flight line from the south meets its side face, not a front or rear plane of the hull axis
	var m := _scene({}, Vector2(0, 80), Vector2(0, 0))
	m.state.tanks[1].turret_yaw = deg_to_rad(90.0)
	var turret := m.state.tanks[1].turret_obb()
	assert_lt(turret.center.y + turret.half_wid, 2.5, "sanity: the turret side plane is beyond the segment end (z = 2.5)")
	_manual_shell(m, 0, Vector2(0, 12.5), 0.0, TURRET_H)
	var hits := SimTestUtil.of_type(m.step({}), &"shell_hit")
	assert_eq(hits.size(), 1)
	assert_eq(hits[0].data["part"], "turret")
	assert_eq(hits[0].data["face"], "side", "oriented by the turret yaw")
	assert_almost_eq(_point(hits[0]).y, turret.center.y + turret.half_wid, 1e-3, "entry on the turret's side plane")
	assert_almost_eq(float(hits[0].data["distance"]), 12.5 - (turret.center.y + turret.half_wid), 1e-3)


func test_casemate_with_a_short_segment_is_still_a_hull_hit() -> void:
	var m := SimTestUtil.new_match({}, [[0, "t_med"], [1, "t_case"]])
	SimTestUtil.place(m, 0, Vector2(0, 80), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, 0), 180.0)
	_manual_shell(m, 0, Vector2(0, 12.5), 0.0)   # segment 12.5 -> 2.5 ends inside the hull
	var hits := SimTestUtil.of_type(m.step({}), &"shell_hit")
	assert_eq(hits.size(), 1)
	assert_eq(hits[0].data["part"], "hull", "no turret to continue into")
	assert_almost_eq(_point(hits[0]).y, 3.0, 1e-3)
	assert_almost_eq(float(hits[0].data["distance"]), 9.5, 1e-3)


## A shell flying at 20 degrees that crosses the hull front plane (z = 3) at x = [param x_front] and ends 0.5 m of flight
## inside the hull; the target tank 1 sits at the origin facing south (turret z -0.5..1.5, x -1..1).
func _oblique_shell(m: Match, x_front: float, height: float) -> void:
	var dir := SimMath.dir(deg_to_rad(20.0))
	# the point of the line on the plane z = 3, then back 9.5 m along the flight to the segment start
	_manual_shell(m, 0, Vector2(x_front, 3.0) - dir * 9.5, 20.0, height)


func test_low_wall_in_front_does_not_block_an_oblique_continued_turret_hit() -> void:
	var opts := _wall("low_wall", "low", Vector2(0, 4.5), 20.0, 1.0)   # z 4..5, across the whole flight line
	var m := _scene(opts, Vector2(0, 80), Vector2(0, 0))
	_oblique_shell(m, -0.3, TURRET_H)   # reaches the turret front plane at x = 0.25
	var events := m.step({})
	var hits := SimTestUtil.of_type(events, &"shell_hit")
	assert_eq(hits.size(), 1, "hit")
	assert_eq(hits[0].data["part"], "turret", "continued into the turret")
	assert_eq(SimTestUtil.of_type(events, &"shell_expired").size(), 0, "a low wall never stops a turret hit")
	# control: the same wall and angle, but a line that stays beside the turret (hull hit) is covered
	var m2 := _scene(opts, Vector2(0, 80), Vector2(0, 0))
	_oblique_shell(m2, 1.4, 0.0)
	var events2 := m2.step({})
	var ex := SimTestUtil.of_type(events2, &"shell_expired")
	assert_eq(ex.size(), 1, "the hull hit behind the wall is stopped")
	assert_eq(ex[0].data["reason"], "low_cover")

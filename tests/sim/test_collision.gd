extends GutTest
## Collisions: push-out against boxes, polygons, tanks (mass shares) and bounds, speed loss, contact-begin events.
## Rules fixture: speed keep 0.3 (obstacle) / 0.5 (tank vs tank), push shares medium 0.6 / heavy 0.3.


func after_each() -> void:
	SimTestUtil.cleanup()


func _map_with(obstacles: Array) -> Dictionary:
	return {"map_mut": func(d: Dictionary) -> void: d["obstacles"] = obstacles}


func _no_overlap(m: Match, id: int) -> bool:
	var hull := m.state.tanks[id].hull_obb().to_poly()
	for ob in m.state.map.obstacles:
		if Collision.sat(hull, ob.poly)["hit"]:
			return false
	return true


func test_push_out_of_a_box_obstacle() -> void:
	# wall: x -10..10, z -11..-9; the tank (6 long) at z = -6.5 reaches z = -9.5 with its front
	var m := SimTestUtil.new_match(_map_with([SimTestUtil.box("wall", "high", Vector2(0, -10), 20, 2)]))
	SimTestUtil.place(m, 0, Vector2(0, -6.5), 0.0)
	SimTestUtil.place(m, 1, Vector2(80, 80), 0.0)
	var events := m.step({})
	var t := m.state.tanks[0]
	assert_almost_eq(t.pos.y, -6.0, 1e-3, "pushed back 0.5 m along the shortest axis")
	assert_almost_eq(t.pos.x, 0.0, 1e-6)
	assert_true(_no_overlap(m, 0))
	var col := SimTestUtil.of_type(events, &"collision")
	assert_eq(col.size(), 1)
	assert_eq(col[0].data["kind"], "obstacle")
	assert_eq(col[0].data["obstacle"], "wall")
	assert_eq(col[0].data["a"], 0)
	assert_eq(col[0].data["b"], -1)


func test_low_obstacle_blocks_movement_too() -> void:
	var m := SimTestUtil.new_match(_map_with([SimTestUtil.box("hedge", "low", Vector2(0, -10), 20, 2)]))
	SimTestUtil.place(m, 0, Vector2(0, -6.5), 0.0)
	SimTestUtil.place(m, 1, Vector2(80, 80), 0.0)
	m.step({})
	assert_almost_eq(m.state.tanks[0].pos.y, -6.0, 1e-3)


func test_speed_loss_on_obstacle_contact() -> void:
	var m := SimTestUtil.new_match(_map_with([SimTestUtil.box("wall", "high", Vector2(0, -10), 20, 2)]))
	SimTestUtil.place(m, 0, Vector2(0, -6.5), 0.0)
	SimTestUtil.place(m, 1, Vector2(80, 80), 0.0)
	m.state.tanks[0].speed = 5.0
	m.step({0: TankCommand.make(0.0)})
	# coasting: 5 - brake*dt, then x speed_keep_mult 0.3
	assert_almost_eq(m.state.tanks[0].speed, (5.0 - 10.0 / 30.0) * 0.3, 1e-6)


func test_push_out_of_a_rotated_box_and_polygon() -> void:
	var obstacles := [
		SimTestUtil.box("house", "high", Vector2(10, 0), 6, 6, 30.0),
		{"id": "rock", "kind": "poly", "height": "high", "points": [[-14, -2], [-7, -2], [-8, 4], [-14, 3]]},
	]
	var m := SimTestUtil.new_match(_map_with(obstacles))
	SimTestUtil.place(m, 0, Vector2(6.5, 0), 0.0)     # hull x 5..8 overlaps the house (x ~7..13)
	SimTestUtil.place(m, 1, Vector2(-6.0, 0), 0.0)    # hull x -7.5..-4.5 overlaps the rock edge (x about -7.3)
	var events := m.step({})
	assert_true(_no_overlap(m, 0), "tank 0 is out of the rotated house")
	assert_true(_no_overlap(m, 1), "tank 1 is out of the polygon")
	assert_lt(m.state.tanks[0].pos.x, 6.5, "pushed away from the house")
	assert_gt(m.state.tanks[1].pos.x, -6.0 - 0.001, "pushed away from the rock")
	assert_eq(SimTestUtil.of_type(events, &"collision").size(), 2)


func test_collision_event_only_when_contact_begins() -> void:
	var m := SimTestUtil.new_match(_map_with([SimTestUtil.box("wall", "high", Vector2(0, -10), 20, 2)]))
	SimTestUtil.place(m, 0, Vector2(0, -6.2), 0.0)
	SimTestUtil.place(m, 1, Vector2(80, 80), 0.0)
	var count := 0
	for i in 20:
		count += SimTestUtil.of_type(m.step({0: TankCommand.make(1.0)}), &"collision").size()
	assert_eq(count, 1, "pushing against the wall for 20 ticks: one event")
	for i in 30:
		count += SimTestUtil.of_type(m.step({0: TankCommand.make(-1.0)}), &"collision").size()
	assert_eq(count, 1, "backing away ends the contact without events")
	assert_eq(m.state.contacts.size(), 0)
	for i in 120:
		count += SimTestUtil.of_type(m.step({0: TankCommand.make(1.0)}), &"collision").size()
	assert_eq(count, 2, "driving into the wall again starts a new contact")


func test_tank_vs_tank_push_by_mass_share() -> void:
	var m := SimTestUtil.new_match({}, [[0, "t_med"], [1, "t_heavy"]])
	# A heading north at z 0 (front z = -3); B heading south at z = -5.5 (its front z = -2.5): 0.5 overlap
	SimTestUtil.place(m, 0, Vector2(0, 0), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -5.5), 180.0)
	m.state.tanks[0].speed = 0.0
	var events := m.step({})
	var a := m.state.tanks[0]
	var b := m.state.tanks[1]
	var moved_a := absf(a.pos.y - 0.0)
	var moved_b := absf(b.pos.y - (-5.5))
	assert_almost_eq(moved_a + moved_b, 0.5, 1e-3, "together they separate by the overlap")
	assert_almost_eq(moved_a / (moved_a + moved_b), 0.6 / 0.9, 1e-3, "medium takes 0.6 of 0.9, heavy 0.3")
	assert_gt(a.pos.y, 0.0, "A pushed south, away from B")
	assert_lt(b.pos.y, -5.5, "B pushed north")
	var col := SimTestUtil.of_type(events, &"collision")
	assert_eq(col.size(), 1)
	assert_eq(col[0].data["kind"], "tank")
	assert_eq(col[0].data["a"], 0)
	assert_eq(col[0].data["b"], 1)


func test_tank_vs_tank_equal_masses_and_speed_loss() -> void:
	var m := SimTestUtil.new_match()
	SimTestUtil.place(m, 0, Vector2(0, 0), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -5.5), 180.0)
	m.state.tanks[0].speed = 4.0
	m.state.tanks[1].speed = -2.0
	m.step({0: TankCommand.make(0.0), 1: TankCommand.make(0.0)})
	assert_almost_eq(m.state.tanks[0].pos.y - 0.0, 0.25 - 4.0 / 30.0 * 0.0, 0.2, "roughly half each")
	assert_almost_eq(m.state.tanks[0].speed, (4.0 - 10.0 / 30.0) * 0.5, 1e-6, "tank_speed_keep_mult 0.5")
	assert_almost_eq(m.state.tanks[1].speed, (-2.0 + 10.0 / 30.0) * 0.5, 1e-6)


func test_bounds_push_in_and_event() -> void:
	var m := SimTestUtil.new_match()
	SimTestUtil.place(m, 0, Vector2(99.0, 0), 90.0)    # heading east: front at x = 102 > 100
	SimTestUtil.place(m, 1, Vector2(-80, 80), 0.0)
	m.state.tanks[0].speed = 5.0
	var events := m.step({0: TankCommand.make(0.0)})
	var poly := m.state.tanks[0].hull_obb().to_poly()
	assert_lte(poly.max_pt.x, 100.0, "hull inside the bounds")
	assert_almost_eq(m.state.tanks[0].speed, (5.0 - 10.0 / 30.0) * 0.3, 1e-6)
	var col := SimTestUtil.of_type(events, &"collision")
	assert_eq(col.size(), 1)
	assert_eq(col[0].data["kind"], "bounds")
	assert_eq(col[0].data["b"], -1)
	assert_eq(col[0].data["obstacle"], "")


func test_collision_resolution_is_deterministic() -> void:
	var hashes: Array[int] = []
	for run in 2:
		var m := SimTestUtil.new_match(_map_with([SimTestUtil.box("wall", "high", Vector2(0, 0), 4, 4, 20.0)]))
		SimTestUtil.place(m, 0, Vector2(0, 8), 0.0)
		SimTestUtil.place(m, 1, Vector2(0, -8), 180.0)
		for i in 120:
			m.step({0: TankCommand.make(1.0, 0.2), 1: TankCommand.make(1.0, -0.1)})
		hashes.append(m.state_hash())
	assert_eq(hashes[0], hashes[1])

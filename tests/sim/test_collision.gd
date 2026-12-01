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


# --- the box / near-list rejects of resolve_all give exactly what the plain scan gives --------------------------------

## The plain algorithm (every tank against every obstacle, water and wreck of the map in order, then bounds, then pairs; 4 passes), written
## without any reject, to compare `Collision.resolve_all` with. Returns the contact keys.
func _reference_resolve(state: MatchState, rules: SimRules) -> Array[String]:
	var now: Dictionary = {}
	var tanks := state.tanks
	for _iter in Collision.ITERATIONS:
		var moved := false
		for t in tanks:
			if not t.alive:
				continue
			var lists: Array = [state.map.obstacles, state.map.water, state.wrecks]
			for list: Array in lists:
				for ob in list:
					var r := Collision.sat(t.hull_obb().to_poly(), ob.poly)
					if not r["hit"]:
						continue
					t.pos += (r["normal"] as Vector2) * (float(r["depth"]) + Collision.PUSH_SKIN)
					var key := "o:%d:%s" % [t.id, ob.id]
					if not now.has(key):
						now[key] = true
						t.speed *= rules.speed_keep_mult
					moved = true
			var poly := t.hull_obb().to_poly()
			var push := Vector2.ZERO
			if poly.min_pt.x < state.map.bounds_min.x:
				push.x = state.map.bounds_min.x - poly.min_pt.x
			elif poly.max_pt.x > state.map.bounds_max.x:
				push.x = state.map.bounds_max.x - poly.max_pt.x
			if poly.min_pt.y < state.map.bounds_min.y:
				push.y = state.map.bounds_min.y - poly.min_pt.y
			elif poly.max_pt.y > state.map.bounds_max.y:
				push.y = state.map.bounds_max.y - poly.max_pt.y
			if push != Vector2.ZERO:
				t.pos += push + push.sign() * Collision.PUSH_SKIN
				var bkey := "b:%d" % t.id
				if not now.has(bkey):
					now[bkey] = true
					t.speed *= rules.speed_keep_mult
				moved = true
		for i in tanks.size():
			for j in range(i + 1, tanks.size()):
				var r2 := Collision.sat(tanks[i].hull_obb().to_poly(), tanks[j].hull_obb().to_poly())
				if not r2["hit"]:
					continue
				var a := tanks[i]
				var b := tanks[j]
				var share_a := rules.push_share(a.def.mass_class)
				var share_b := rules.push_share(b.def.mass_class)
				var frac_a := 0.5 if share_a + share_b <= 0.0 else share_a / (share_a + share_b)
				var push2 := (r2["normal"] as Vector2) * (float(r2["depth"]) + Collision.PUSH_SKIN)
				a.pos += push2 * frac_a
				b.pos -= push2 * (1.0 - frac_a)
				var tkey := "t:%d:%d" % [a.id, b.id]
				if not now.has(tkey):
					now[tkey] = true
					a.speed *= rules.tank_speed_keep_mult
					b.speed *= rules.tank_speed_keep_mult
				moved = true
		if not moved:
			break
	var keys: Array[String] = []
	for key: String in now:
		keys.append(key)
	keys.sort()
	return keys


func test_resolve_all_equals_the_plain_scan_on_a_crowded_map() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var obstacles: Array = []
	for i in 40:   # boxes up to 18 m (a push from deep inside is several metres), some of them water, scattered over 90 x 90 m
		var o := SimTestUtil.box("ob%d" % i, "high" if i % 3 != 0 else "low", Vector2(rng.randf_range(-45, 45), rng.randf_range(-45, 45)),
				rng.randf_range(2, 18), rng.randf_range(2, 18), rng.randf_range(0, 90))
		if i % 7 == 0:
			o["terrain"] = "water"
			o.erase("height")
		obstacles.append(o)
	var m := SimTestUtil.new_match(_map_with(obstacles))
	var rules := m.rules
	var w := WreckState.from_tank(m.state.tanks[0], -1)
	w.id = "wreck_9"
	for trial in 80:
		w.poly = Obb.make(Vector2(rng.randf_range(-40, 40), rng.randf_range(-40, 40)), rng.randf_range(0, 6.0), 6.0, 3.0).to_poly()
		var wrecks: Array[WreckState] = []
		if trial % 2 == 0:
			wrecks.append(w)
		m.state.wrecks = wrecks
		for id in 2:   # near the bounds now and then
			var spread := 98.0 if trial % 5 == 0 else 50.0
			SimTestUtil.place(m, id, Vector2(rng.randf_range(-spread, spread), rng.randf_range(-spread, spread)), rng.randf_range(0, 360))
			m.state.tanks[id].speed = 4.0
		m.state.contacts = [] as Array[String]
		var before: Array[Dictionary] = []
		for t in m.state.tanks:
			before.append({"pos": t.pos, "speed": t.speed})
		var ref_keys := _reference_resolve(m.state, rules)
		var ref_pos: Array[Vector2] = [m.state.tanks[0].pos, m.state.tanks[1].pos]
		var ref_speed: Array[float] = [m.state.tanks[0].speed, m.state.tanks[1].speed]
		for id in 2:
			m.state.tanks[id].pos = before[id]["pos"]
			m.state.tanks[id].speed = before[id]["speed"]
		var events: Array[SimEvent] = []
		Collision.resolve_all(m.state, rules, events)
		for id in 2:
			assert_eq(m.state.tanks[id].pos, ref_pos[id], "trial %d tank %d position" % [trial, id])
			assert_eq(m.state.tanks[id].speed, ref_speed[id], "trial %d tank %d speed" % [trial, id])
		assert_eq(m.state.contacts, ref_keys, "trial %d contacts" % trial)

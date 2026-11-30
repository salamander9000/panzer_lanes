extends GutTest
## Map schema extensions (data/README.md `maps/<id>.json`): water, cliffs, ground, lanes, objectives and the repair yard.
## Fixture: `m_test` (+-100 m), tank 0 team 0 and tank 1 team 1, hull 6 x 3, gun 10 m per tick, vision 100 m.
## Repair yard: heal_frac_s 0.02 of 600 hp = 12 hp/s = 0.4 hp per tick.


func after_each() -> void:
	SimTestUtil.cleanup()


func _water(id: String, center: Vector2, w: float, d: float) -> Dictionary:
	return {"id": id, "kind": "box", "terrain": "water", "look": "river", "center": [center.x, center.y], "size": [w, d]}


func _cliff(id: String, center: Vector2, w: float, d: float) -> Dictionary:
	return {"id": id, "kind": "box", "terrain": "cliff", "look": "rock", "height": "high", "height_m": 12,
		"center": [center.x, center.y], "size": [w, d]}


func _yard(pos: Vector2, radius: float, frac: float, id: String = "yard") -> Dictionary:
	return {"id": id, "kind": "repair", "team": null, "pos": [pos.x, pos.y], "radius_m": radius, "label": "Yard",
		"heal_frac_s": frac}


## Map mutation appending obstacles (`obstacles`) and objectives.
func _opts(obstacles: Array = [], objectives: Array = []) -> Dictionary:
	return {"map_mut": func(m: Dictionary) -> void:
		(m["obstacles"] as Array).append_array(obstacles)
		if not objectives.is_empty():
			m["objectives"] = objectives}


func _scene(opts: Dictionary, p0: Vector2, p1: Vector2) -> Match:
	var m := SimTestUtil.new_match(opts)
	SimTestUtil.place(m, 0, p0, 0.0)
	SimTestUtil.place(m, 1, p1, 180.0)
	return m


func _run(m: Match, ticks: int) -> Array[SimEvent]:
	var events: Array[SimEvent] = []
	for i in ticks:
		events.append_array(m.step({}))
	return events


# --- MapDef ---------------------------------------------------------------------------------------------------

func test_map_def_without_new_keys_has_empty_extras() -> void:
	var map := SimTestUtil.new_match().state.map
	assert_eq(map.water.size(), 0)
	assert_eq(map.ground.size(), 0)
	assert_eq(map.lanes.size(), 0)
	assert_eq(map.objectives.size(), 0)
	assert_eq(SimTestUtil.new_match(_opts([SimTestUtil.box("w", "low", Vector2(0, 0), 2, 2)])).state.map.obstacles[0].terrain,
			&"obstacle", "default terrain")


func test_water_goes_to_map_water_not_obstacles_and_cliff_is_a_high_obstacle() -> void:
	var map := SimTestUtil.new_match(_opts([
		SimTestUtil.box("house", "high", Vector2(50, 0), 4, 4), _water("river", Vector2(0, -20), 40, 6),
		_cliff("ridge", Vector2(-50, 0), 10, 4), _water("pond", Vector2(0, 20), 6, 6)])).state.map
	assert_eq(map.obstacles.size(), 2, "house and cliff, in file order")
	assert_eq(map.obstacles[0].id, "house")
	assert_eq(map.obstacles[1].id, "ridge")
	assert_true(map.obstacles[1].high)
	assert_eq(map.obstacles[1].height_m, 12.0)
	assert_eq(map.obstacles[1].terrain, &"cliff")
	assert_eq(map.obstacles[1].look, "rock")
	assert_eq(map.water.size(), 2)
	assert_eq(map.water[0].id, "river", "map order")
	assert_eq(map.water[1].id, "pond")
	assert_eq(map.water[0].terrain, &"water")
	assert_eq(map.water[0].look, "river")
	assert_false(map.water[0].high)


func test_ground_lanes_and_objectives_are_parsed() -> void:
	var opts := {"map_mut": func(d: Dictionary) -> void:
		d["ground"] = [
			{"id": "road", "look": "road", "kind": "box", "center": [0, 0], "size": [4, 20]},
			{"id": "ford", "look": "ford", "kind": "poly", "points": [[0, 0], [5, 0], [5, 5], [0, 5]]}]
		d["lanes"] = [{"id": "mid", "name": "Middle", "points": [[0, 40], [10, 0], [0, -40]], "width_m": 20}]
		d["objectives"] = [
			{"id": "hq_a", "kind": "hq", "team": 0, "pos": [0, 90], "radius_m": 6, "label": "HQ"},
			{"id": "yard", "kind": "repair", "team": null, "pos": [10, 10], "radius_m": 8, "label": "Yard", "heal_frac_s": 0.02},
			{"id": "yard2", "kind": "repair", "team": 1, "pos": [-10, 10], "radius_m": 8, "label": "Yard 2"}]}
	var map := SimTestUtil.new_match(opts).state.map
	assert_eq(map.ground.size(), 2)
	assert_eq(map.ground[0].id, "road")
	assert_eq(map.ground[0].terrain, &"ground")
	assert_eq(map.ground[0].look, "road")
	assert_false(map.ground[0].high)
	assert_eq(map.ground[0].height_m, 0.0)
	assert_eq(map.ground[1].look, "ford")
	assert_eq(map.obstacles.size(), 0, "ground never collides")
	assert_eq(map.lanes.size(), 1)
	assert_eq(map.lanes[0].id, "mid")
	assert_eq(map.lanes[0].name, "Middle")
	assert_eq(map.lanes[0].width_m, 20.0)
	assert_eq(map.lanes[0].points, PackedVector2Array([Vector2(0, 40), Vector2(10, 0), Vector2(0, -40)]))
	assert_eq(map.objectives.size(), 3)
	assert_eq(map.objectives[0].kind, &"hq")
	assert_eq(map.objectives[0].team, 0)
	assert_eq(map.objectives[0].pos, Vector2(0, 90))
	assert_eq(map.objectives[0].radius_m, 6.0)
	assert_eq(map.objectives[0].label, "HQ")
	assert_eq(map.objectives[0].heal_frac_s, 0.0, "absent: 0")
	assert_eq(map.objectives[1].team, -1, "null team: neutral")
	assert_eq(map.objectives[1].heal_frac_s, 0.02)
	var yards := map.objectives_of_kind(&"repair")
	assert_eq(yards.size(), 2)
	assert_eq(yards[0].id, "yard", "file order")
	assert_eq(yards[1].id, "yard2")
	assert_eq(map.objectives_of_kind(&"depot").size(), 0)


# --- water ----------------------------------------------------------------------------------------------------

func test_a_tank_driving_into_water_is_stopped_and_gets_a_collision_event() -> void:
	# water z -11..-9; the tank (6 long) at z = -6.5 reaches z = -9.5 with its front
	var m := _scene(_opts([_water("river", Vector2(0, -10), 20, 2)]), Vector2(0, -6.5), Vector2(80, 80))
	var events := m.step({})
	var t := m.state.tanks[0]
	assert_almost_eq(t.pos.y, -6.0, 1e-3, "pushed back 0.5 m")
	var col := SimTestUtil.of_type(events, &"collision")
	assert_eq(col.size(), 1)
	assert_eq(col[0].data["kind"], "obstacle")
	assert_eq(col[0].data["obstacle"], "river")
	assert_eq(col[0].data["b"], -1)
	# keeps driving into it: held back, no second event while the contact lasts
	var driven: Array[SimEvent] = []
	for i in 90:
		driven.append_array(m.step({0: TankCommand.make(1.0)}))
	assert_lte(t.pos.y, -6.0 + 0.5, "never gets in")
	assert_gt(t.pos.y, -9.0 + 3.0 - 0.01, "front stays south of the water")
	assert_false(Collision.sat(t.hull_obb().to_poly(), m.state.map.water[0].poly)["hit"], "no overlap")


func test_water_is_pushed_out_after_obstacles_and_before_wrecks_in_map_order() -> void:
	# a tank overlapping a house and (once pushed out of it) water gets the obstacle event first, then the water one
	var m := _scene(_opts([SimTestUtil.box("house", "high", Vector2(0, -10), 20, 2), _water("river", Vector2(0, -8.6), 20, 1.2)]),
			Vector2(0, -6.5), Vector2(80, 80))
	var col := SimTestUtil.of_type(m.step({}), &"collision")
	assert_eq(col.size(), 2)
	assert_eq(col[0].data["obstacle"], "house")
	assert_eq(col[1].data["obstacle"], "river")


func test_a_shell_flies_over_water_and_hits_the_target_behind_it() -> void:
	var m := _scene(_opts([_water("river", Vector2(0, -20), 20, 2)]), Vector2(0, 0), Vector2(0, -60))
	var events: Array[SimEvent] = []
	events.append_array(m.step({0: TankCommand.make(0.0, 0.0, Vector2(0, -60), true)}))
	events.append_array(_run(m, 29))
	assert_eq(SimTestUtil.of_type(events, &"shot_fired").size(), 1)
	assert_eq(SimTestUtil.of_type(events, &"shell_hit").size(), 1, "the shell reached the tank")
	assert_lt(m.state.tanks[1].hp, m.state.tanks[1].max_hp)
	for e in SimTestUtil.of_type(events, &"shell_expired"):
		assert_ne(e.data.get("obstacle", ""), "river")


func test_vision_sees_across_water_but_not_across_a_cliff() -> void:
	var w := _scene(_opts([_water("river", Vector2(0, -30), 40, 4)]), Vector2(0, 0), Vector2(0, -60))
	assert_true(Vision.can_see(w.state, 0, 1), "water does not block sight")
	assert_true(Vision.can_see(w.state, 1, 0))
	var c := _scene(_opts([_cliff("ridge", Vector2(0, -30), 40, 4)]), Vector2(0, 0), Vector2(0, -60))
	assert_false(Vision.can_see(c.state, 0, 1), "a cliff does")
	assert_false(Vision.can_see(c.state, 1, 0))


# --- cliff ----------------------------------------------------------------------------------------------------

func test_a_cliff_stops_the_tank_and_the_shell() -> void:
	var m := _scene(_opts([_cliff("ridge", Vector2(0, -10), 20, 2)]), Vector2(0, -6.5), Vector2(80, 80))
	var col := SimTestUtil.of_type(m.step({}), &"collision")
	assert_eq(col.size(), 1)
	assert_eq(col[0].data["obstacle"], "ridge")
	assert_almost_eq(m.state.tanks[0].pos.y, -6.0, 1e-3)
	var s := _scene(_opts([_cliff("ridge", Vector2(0, -20), 20, 2)]), Vector2(0, 0), Vector2(0, -60))
	var events: Array[SimEvent] = []
	events.append_array(s.step({0: TankCommand.make(0.0, 0.0, Vector2(0, -60), true)}))
	events.append_array(_run(s, 29))
	var ex := SimTestUtil.of_type(events, &"shell_expired")
	assert_eq(ex.size(), 1)
	assert_eq(ex[0].data["reason"], "obstacle")
	assert_eq(ex[0].data["obstacle"], "ridge")
	assert_eq(s.state.tanks[1].hp, s.state.tanks[1].max_hp)


# --- bots -----------------------------------------------------------------------------------------------------

func test_bot_nav_treats_water_as_a_blocker() -> void:
	var m := _scene(_opts([_water("river", Vector2(0, -10), 20, 4)]), Vector2(0, 40), Vector2(80, 80))
	var profile := BotProfile.from_dict(SimTestUtil.new_db().ai("difficulty"), "normal", 30)
	var nav := BotNav.new(m.state.map, profile)
	assert_gte(nav.first_block(Vector2(0, 30), Vector2(0, -30)), 0, "the straight line crosses the river")
	assert_lt(nav.probe(Vector2(0, 0), Vector2(0, -1), 40.0), 1.0, "a probe ray meets it")
	assert_false(nav.point_free(Vector2(0, -10)), "not a place to drive to")
	var around := nav.detour(Vector2(0, 30), Vector2(0, -30))
	assert_ne(around, Vector2(0, -30), "the detour goes round it")
	assert_eq(nav.first_block(Vector2(60, 30), Vector2(60, -30)), -1, "clear beside it")


# --- repair yard ----------------------------------------------------------------------------------------------

func test_a_damaged_tank_in_a_repair_yard_heals_and_outside_does_not() -> void:
	var m := _scene(_opts([], [_yard(Vector2(0, 50), 10, 0.02)]), Vector2(0, 50), Vector2(30, 50))
	m.state.tanks[0].hp = 300
	m.state.tanks[1].hp = 300   # enemy team, outside the radius
	var events := _run(m, 60)   # 2 s = 24 hp
	assert_between(m.state.tanks[0].hp, 323, 325, "+12 hp per second")
	assert_eq(m.state.tanks[1].hp, 300, "outside the radius: nothing")
	var healed := SimTestUtil.of_type(events, &"tank_healed")
	assert_gt(healed.size(), 0)
	var sum := 0
	for h in healed:
		assert_eq(h.data["tank"], 0)
		assert_eq(h.data["source"], "repair_yard")
		sum += int(h.data["amount"])
	assert_between(sum, 11, 25, "events flush once a second: at least the first second's worth")


func test_the_repair_yard_heals_any_team_and_stops_at_the_radius_edge() -> void:
	var m := _scene(_opts([], [_yard(Vector2(0, 50), 10, 0.02)]), Vector2(10, 50), Vector2(10.01, 50))
	SimTestUtil.place(m, 1, Vector2(0, 50), 180.0)
	SimTestUtil.place(m, 0, Vector2(10, 50), 0.0)
	m.state.tanks[0].hp = 300
	m.state.tanks[1].hp = 300
	_run(m, 30)
	assert_gt(m.state.tanks[1].hp, 300, "the enemy team heals in the yard too")
	assert_gt(m.state.tanks[0].hp, 300, "exactly on the radius counts as inside")
	SimTestUtil.place(m, 0, Vector2(10.01, 50), 0.0)
	var before := m.state.tanks[0].hp
	_run(m, 30)
	assert_eq(m.state.tanks[0].hp, before, "just outside")


func test_the_repair_yard_does_not_overheal() -> void:
	var m := _scene(_opts([], [_yard(Vector2(0, 50), 10, 0.02)]), Vector2(0, 50), Vector2(80, 80))
	m.state.tanks[0].hp = 599
	var events := _run(m, 90)
	assert_eq(m.state.tanks[0].hp, 600, "full hp, no more")
	assert_eq(m.state.tanks[0].heal_accum, 0.0)
	var sum := 0
	for h in SimTestUtil.of_type(events, &"tank_healed"):
		sum += int(h.data["amount"])
	assert_eq(sum, 1)


func test_the_strongest_source_wins_and_a_zero_rate_yard_heals_nothing() -> void:
	var weak := _scene(_opts([], [_yard(Vector2(0, 50), 10, 0.01, "a"), _yard(Vector2(0, 50), 10, 0.03, "b"),
			_yard(Vector2(0, 50), 10, 0.02, "c")]), Vector2(0, 50), Vector2(80, 80))
	weak.state.tanks[0].hp = 300
	_run(weak, 60)
	assert_between(weak.state.tanks[0].hp, 335, 337, "0.03 x 600 = 18 hp/s over 2 s, not the sum")
	var none := _scene(_opts([], [_yard(Vector2(0, 50), 10, 0.0)]), Vector2(0, 50), Vector2(80, 80))
	none.state.tanks[0].hp = 300
	_run(none, 60)
	assert_eq(none.state.tanks[0].hp, 300, "heal_frac_s 0")
	var other := _scene(_opts([], [{"id": "d", "kind": "depot", "team": 0, "pos": [0, 50], "radius_m": 10, "label": "D"}]),
			Vector2(0, 50), Vector2(80, 80))
	other.state.tanks[0].hp = 300
	_run(other, 60)
	assert_eq(other.state.tanks[0].hp, 300, "only repair objectives heal")


## Tank 0 (damaged to 300 hp) stands in a yard of `yard_frac`; it also has a running Repair Aura of its own when
## [param aura] (rate from the abilities data) and Field Repairs of [param regen] (out of combat; 0 = none).
## Returns the `tank_healed` sources seen over 2 s.
func _sources(yard_frac: float, aura: bool, regen: float) -> Array:
	var m := _scene(_opts([], [_yard(Vector2(0, 50), 10, yard_frac)]), Vector2(0, 50), Vector2(80, 80))
	var t := m.state.tanks[0]
	t.hp = 300
	t.def.regen_frac_s = regen
	t.last_combat_tick = -100000
	if aura:
		t.statuses.append(StatusState.make("repair_aura", 0, -1, 0, "repair_aura"))
	var out: Array = []
	for e in _run(m, 60):
		if e.type == &"tank_healed" and e.data["tank"] == 0 and not out.has(e.data["source"]):
			out.append(e.data["source"])
	return out


func test_a_stronger_aura_or_field_repairs_beats_the_yard() -> void:
	var aura_rate := float(SimTestUtil.new_match().state.ability_rules.params("repair_aura")["heal_frac_s"])
	assert_eq(aura_rate, 0.01, "fixture aura 1 %/s")
	assert_eq(_sources(0.005, true, 0.0), ["repair_aura"], "aura 0.01 > yard 0.005")
	assert_eq(_sources(0.01, false, 0.02), ["field_repairs"], "regen 0.02 > yard 0.01")
	assert_eq(_sources(0.015, true, 0.02), ["field_repairs"], "regen 0.02 > aura 0.01 and yard 0.015")


func test_a_stronger_yard_beats_aura_and_field_repairs() -> void:
	assert_eq(_sources(0.03, true, 0.02), ["repair_yard"])
	assert_eq(_sources(0.03, false, 0.0), ["repair_yard"], "alone, too")
	var m := _scene(_opts([], [_yard(Vector2(0, 50), 10, 0.03)]), Vector2(0, 50), Vector2(80, 80))
	m.state.tanks[0].hp = 300
	m.state.tanks[0].def.regen_frac_s = 0.02
	m.state.tanks[0].last_combat_tick = -100000
	_run(m, 60)
	assert_between(m.state.tanks[0].hp - 300, 35, 37, "0.03 x 600 hp = 18 hp/s over 2 s: the strongest, not the sum")


func test_equal_rates_keep_the_earlier_source_not_the_yard() -> void:
	assert_eq(_sources(0.01, true, 0.0), ["repair_aura"], "aura 0.01 = yard 0.01: the aura, the yard compares with a strict >")
	assert_eq(_sources(0.02, false, 0.02), ["field_repairs"], "regen 0.02 = yard 0.02: Field Repairs")
	assert_eq(_sources(0.02, true, 0.02), ["field_repairs"], "regen 0.02 > aura 0.01, = yard 0.02")


func test_a_dead_tank_in_the_yard_is_not_healed() -> void:
	var m := _scene(_opts([], [_yard(Vector2(0, 50), 10, 0.02)]), Vector2(0, 50), Vector2(80, 80))
	m.state.tanks[0].hp = 0
	m.state.tanks[0].alive = false
	assert_eq(SimTestUtil.of_type(_run(m, 30), &"tank_healed").size(), 0)
	assert_eq(m.state.tanks[0].hp, 0)


# --- determinism ----------------------------------------------------------------------------------------------

func test_a_match_with_water_cliffs_and_a_yard_is_deterministic() -> void:
	var hashes: Array[int] = []
	for run in 2:
		var m := _scene(_opts([_water("river", Vector2(0, 0), 30, 4), _cliff("ridge", Vector2(25, 5), 4, 10)],
				[_yard(Vector2(0, 30), 12, 0.02)]), Vector2(0, 30), Vector2(0, -30))
		m.state.tanks[0].hp = 300
		for i in 150:
			m.step({0: TankCommand.make(1.0, 0.1), 1: TankCommand.make(1.0, -0.1)})
		hashes.append(m.state_hash())
	assert_eq(hashes[0], hashes[1])

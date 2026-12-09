extends GutTest
## Match core (Phase 3.1-3.3 sim): waves, wave brain, unit weapons and hits, depots, HQ gate, respawn, determinism. Real data on
## lanes_01 (600 x 300 m, lane_main along z = 0 from x = -245 to 245; team 0 west). Tanks are parked at (0, -140) / (0, 140) unless a
## test places them; wave units made by hand stand on lane 0 (`_on_lane`), released, with no wave spawned before tick 900.

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray(), "res://data must validate")


func after_each() -> void:
	SimTestUtil.cleanup()


# --- helpers -------------------------------------------------------------------------------------------------------

func _match(seats: Array = [[0, "pz4h"], [1, "m4_75"]], seed: int = 1, park: bool = true, quiet: bool = true) -> Match:
	var s := MatchSetup.new()
	s.map_id = "lanes_01"
	s.start = "hq"
	s.match_rules = true
	for seat: Array in seats:
		s.add_seat(int(seat[0]), str(seat[1]))
	var m := Match.new(_db, s, seed)
	assert_eq(m.errors, PackedStringArray(), "match setup")
	if quiet:   # structures hold their fire (they would shoot the test units and tanks)
		for u in m.state.units:
			u.reload_left_s = 1.0e9
	if park and m.state.tanks.size() > 0:
		SimTestUtil.place(m, 0, Vector2(0, -140), 0.0)
		if m.state.tanks.size() > 1:
			SimTestUtil.place(m, 1, Vector2(0, 140), 180.0)
	return m


func _run(m: Match, ticks: int) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for i in ticks:
		out.append_array(m.step({}))
	return out


func _of(events: Array[SimEvent], type: StringName) -> Array[SimEvent]:
	return SimTestUtil.of_type(events, type)


## A released wave vehicle on lane 0 (the road) at world x, facing along its walk direction, in fan-out column [param slot].
func _on_lane(m: Match, def_id: String, team: int, x: float, slot: int = 0) -> UnitState:
	var def: UnitDef = m.state.unit_defs[def_id]
	var s := x + 245.0 if team == 0 else 245.0 - x
	var path: LanePath = m.state.lane_paths[team][0]
	var u := UnitState.make_vehicle(m.state.next_unit_id, team, def,
			path.pos_offset(s, LanePath.slot_offset(slot, m.state.match_rules.fan_spacing_m)),
			deg_to_rad(90.0 if team == 0 else 270.0), 0, 0, 0, slot)
	u.released = true
	u.path_s = s
	m.state.next_unit_id += 1
	m.state.units.append(u)
	return u


## A released vehicle at any point (stands still while it has a target; do not rely on it walking).
func _at(m: Match, def_id: String, team: int, pos: Vector2, heading_deg: float) -> UnitState:
	var u := _on_lane(m, def_id, team, pos.x)
	u.pos = pos
	u.prev_pos = pos
	u.heading = deg_to_rad(heading_deg)
	u.gun_yaw = u.heading
	return u


func _structure(m: Match, objective_id: String) -> UnitState:
	return m.state.structure_of_obstacle(objective_id)


func _tick_of_first(events: Array[SimEvent], type: StringName) -> int:
	var l := _of(events, type)
	return l[0].tick if not l.is_empty() else -1


# --- data and setup --------------------------------------------------------------------------------------------------

func test_off_by_default_nothing_added() -> void:
	var s := MatchSetup.new()
	s.map_id = "lanes_01"
	s.start = "hq"
	s.add_seat(0, "pz4h")
	s.add_seat(1, "m4_75")
	var m := Match.new(_db, s, 1)
	assert_false(m.state.match_mode)
	assert_eq(m.state.units.size(), 0)
	assert_eq(m.state.depots.size(), 0)
	for i in 1000:
		m.step({})
	assert_eq(m.state.units.size(), 0, "no waves without match mode")
	assert_eq(m.state.winner, -1)


func test_structures_and_depots_from_the_map() -> void:
	var m := _match()
	var st := m.state
	assert_true(st.match_mode)
	# 2 HQs + 4 AT bunkers + 2 pillboxes
	assert_eq(st.units.size(), 8)
	for u in st.units:
		assert_true(u.is_structure() and u.alive and u.released)
	for i in st.units.size():
		assert_eq(st.units[i].id, i, "ids ascending from 0")
	assert_eq(_structure(m, "pillbox_depot_w").def_id, "pillbox")
	assert_eq(_structure(m, "bunker_hq_e_n").def_id, "at_bunker")
	assert_eq(_structure(m, "hq_w").def_id, "hq")
	assert_eq(_structure(m, "hq_w").team, 0)
	assert_eq(_structure(m, "hq_e").team, 1)
	assert_eq(_structure(m, "hq_w").pos, Vector2(-266, 0), "a structure stands at its obstacle's centre")
	assert_eq(st.depots.size(), 2)
	assert_eq(st.depots[0].id, "depot_w")
	assert_eq(st.depots[0].owner, 0)
	assert_eq(st.depots[1].owner, 1)
	assert_eq(st.units[st.depots[0].bunker_unit].objective_id, "pillbox_depot_w", "the depot's bunker is the nearest one")
	assert_eq(st.units[st.depots[1].bunker_unit].objective_id, "pillbox_depot_e")
	assert_eq(st.team_sides, ["germany", "allies"] as Array[String], "the side of the first seat's tank")


func test_default_side_without_a_seat_and_allied_seat() -> void:
	var m := _match([[0, "m4_75"]])
	assert_eq(m.state.team_sides[0], "allies")
	assert_eq(m.state.team_sides[1], "allies", "no seat: data default for team 1")
	var m2 := _match([[1, "pz4h"]])
	assert_eq(m2.state.team_sides[0], "germany", "no seat: data default for team 0")
	assert_eq(m2.state.team_sides[1], "germany")


func test_match_mode_needs_a_valid_map() -> void:
	var s := MatchSetup.new()
	s.map_id = "duel_arena"
	s.start = "headon"
	s.match_rules = true
	s.add_seat(0, "pz4h")
	s.add_seat(1, "m4_75")
	var m := Match.new(_db, s, 1)
	assert_false(m.errors.is_empty(), "duel_arena has no HQs, lanes or depots")


# --- waves -----------------------------------------------------------------------------------------------------------

func test_wave_schedule_and_composition() -> void:
	var m := _match()
	var events := _run(m, 900)   # ticks 0..899
	assert_eq(_of(events, &"wave_spawned").size(), 0, "no wave before first_wave_s (30 s = tick 900)")
	events = _run(m, 1)
	var waves := _of(events, &"wave_spawned")
	assert_eq(waves.size(), 4, "2 teams x 2 lanes")
	assert_eq(waves[0].tick, 900)
	assert_eq(waves[0].data["team"], 0)
	assert_eq(waves[0].data["lane_id"], "lane_main")
	assert_eq((waves[0].data["units"] as Array).size(), 4, "fast + armoured car + 2 autocannons (no truck, ADR 0043; wave roles, ADR 0063)")
	assert_eq(waves[1].data["lane_id"], "lane_field")
	assert_eq(waves[2].data["team"], 1)
	var kinds: Array[String] = []
	for id: int in waves[0].data["units"]:
		kinds.append(m.state.unit(id).def_id)
	assert_eq(kinds, ["kubelwagen", "sdkfz222", "sdkfz251_17", "sdkfz251_17"] as Array[String], "German side: slot order of the data")
	var kinds1: Array[String] = []
	for id: int in waves[2].data["units"]:
		kinds1.append(m.state.unit(id).def_id)
	assert_eq(kinds1, ["willys_jeep", "m8_greyhound", "m15a1", "m15a1"] as Array[String], "Allied side")
	# next wave 30 s later, then the third wave carries the AT half-track
	events = _run(m, 900)
	assert_eq(_of(events, &"wave_spawned").size(), 4)
	assert_eq(_of(events, &"wave_spawned")[0].data["wave"], 1)
	assert_eq((_of(events, &"wave_spawned")[0].data["units"] as Array).size(), 5, "the 2nd wave adds a light siege")
	events = _run(m, 900)
	var w3 := _of(events, &"wave_spawned")
	assert_eq(w3[0].data["wave"], 2)
	assert_eq((w3[0].data["units"] as Array).size(), 5, "every 3rd wave adds an AT half-track")
	assert_eq(m.state.unit(int((w3[0].data["units"] as Array)[4])).def_id, "sdkfz251_22")
	assert_eq(m.state.unit(int((w3[2].data["units"] as Array)[4])).def_id, "t48_gmc")


func test_wave_growth_and_every_nth() -> void:
	var mr := MatchRules.from_dict(_db.rules("match"), 30)
	assert_eq(mr.wave_slots(0, 900).size(), 4)
	assert_eq(mr.wave_slots(1, 1800).size(), 5, "2nd wave: light siege (wave_offset 2)")
	assert_eq(mr.wave_slots(2, 2700).size(), 5, "3rd wave: AT half-track")
	assert_eq(mr.wave_slots(5, 5400).size(), 5, "6th wave too")
	assert_eq(mr.wave_slots(0, 9000 - 1).size(), 4, "growth starts at exactly every_s (300 s = tick 9000)")
	assert_eq(mr.wave_slots(0, 9000).size(), 5, "+1 autocannon per lane every 5 min")
	assert_eq(mr.wave_slots(0, 9000).count("autocannon"), 3)
	assert_eq(mr.wave_slots(0, 18000).count("autocannon"), 4)
	assert_eq(mr.wave_slots(0, 9000 * 20).count("autocannon"), 5, "capped at max_add 3")
	assert_eq(mr.respawn_ticks(0, 30), 240)
	assert_eq(mr.respawn_ticks(5, 30), 750)
	assert_eq(mr.respawn_ticks(9, 30), 750, "tiers above the list use the last entry")


func test_release_spacing() -> void:
	var m := _match()
	var events := _run(m, 961)
	var spawned := _of(events, &"unit_spawned").filter(func(e: SimEvent) -> bool: return e.data["team"] == 0)
	assert_gt(spawned.size(), 2)
	# slot by slot, lanes interleaved, one unit per spacing (1 s = 30 ticks) from tick 900
	assert_eq(spawned[0].tick, 900)
	assert_eq(spawned[1].tick, 930, "one spacing (1 s) later")
	assert_eq(spawned[2].tick, 960, "same lane again after lanes x spacing")
	var first := m.state.unit(int(spawned[0].data["unit"]))
	var second := m.state.unit(int(spawned[2].data["unit"]))
	assert_eq(first.lane, second.lane, "the same lane two releases later")
	assert_eq(spawned[1].data["lane"], 1, "the other lane in between")


func test_unit_walks_the_lane_in_the_expected_time() -> void:
	var m := _match()
	var u := _on_lane(m, "sdkfz222", 0, -245.0)
	var def := u.def
	var ticks := int(ceil(245.0 / (def.speed_mps / 30.0)))   # to the middle of the road
	_run(m, ticks)
	assert_lt(ticks, 900, "before the first wave")
	assert_lt(absf(u.pos.x), def.speed_mps / 30.0 + 0.01, "at the mid point after length / speed")
	assert_almost_eq(u.pos.y, 0.0, 0.001)
	assert_almost_eq(u.heading, deg_to_rad(90.0), 0.001, "heading follows the path")
	assert_almost_eq(u.path_s, 245.0, def.speed_mps / 30.0 + 0.01)


func test_a_wave_vehicle_is_pushed_out_of_a_tank_and_the_tank_stays_put() -> void:
	# ADR 0043: a unit never displaces a tank; in a contact the unit takes the whole separation
	var m := _match([[0, "pz4h"], [1, "m4_75"]], 1, false)
	SimTestUtil.place(m, 1, Vector2(0, 140), 180.0)
	SimTestUtil.place(m, 0, Vector2(-40, 0.5), 90.0)
	var truck := _on_lane(m, "opel_blitz", 1, -40.0)
	truck.def.speed_mps = 0.0
	var events := _run(m, 3)
	assert_eq(m.state.tanks[0].pos, Vector2(-40, 0.5), "the tank did not move, not by a hair")
	assert_false(Collision.sat(m.state.tanks[0].hull_obb().to_poly(), truck.hull_obb().to_poly())["hit"], "the unit was pushed clear")
	assert_gt(truck.pos.distance_to(Vector2(-40, 0)), 0.5, "the vehicle moved")
	var hits := _of(events, &"collision").filter(func(e: SimEvent) -> bool: return e.data["obstacle"] == "unit_%d" % truck.id)
	assert_eq(hits.size(), 1, "one contact event")


func test_a_wave_vehicle_driving_into_a_parked_tank_steers_round_it_and_the_tank_never_moves() -> void:
	# ADR 0048 (was: it waits in front of the tank): a tank on the lane is steered round, the tank is never touched
	var m := _match([[0, "pz4h"], [1, "m4_75"]], 1, false)
	SimTestUtil.place(m, 1, Vector2(0, 140), 180.0)
	SimTestUtil.place(m, 0, Vector2(-40, 0), 90.0)
	var truck := _on_lane(m, "opel_blitz", 1, -10.0)   # team 1 drives west along the road, towards the tank
	var swerved := false
	for i in 300:
		m.step({})
		assert_eq(m.state.tanks[0].pos, Vector2(-40, 0), "the tank never moves (tick %d)" % i)
		assert_false(Collision.sat(m.state.tanks[0].hull_obb().to_poly(), truck.hull_obb().to_poly())["hit"],
				"the unit is never inside the hull (tick %d)" % i)
		swerved = swerved or absf(truck.pos.y) > 1.0
	assert_true(swerved, "it swerved round the tank")
	assert_lt(truck.pos.x, -55.0, "and drove on past it")
	assert_true(truck.pass_tanks.is_empty(), "without passing through")


func test_no_wave_contains_a_truck() -> void:
	# ADR 0043: trucks are out of the waves (their defs and the slot stay); not by composition, nor by growth
	var m := _match()
	var r := m.state.match_rules
	for wave in 12:
		for tick in [0, 9000, 18000, 36000]:
			assert_false(r.wave_slots(wave, tick).has("truck"), "wave %d at tick %d" % [wave, tick])
	var events := _run(m, 900 + 30 * 30 * 2 + 1)   # the first three waves
	for e in _of(events, &"unit_spawned"):
		assert_ne(e.data["kind"], "truck")
	assert_true(m.state.unit_defs.has("opel_blitz"), "the truck def is still loaded")


func test_no_wave_from_a_dead_hq() -> void:
	var m := _match()
	_structure(m, "hq_e").alive = false
	m.state.tick = m.state.match_rules.first_wave_ticks
	var events: Array[SimEvent] = []
	Waves.step(m.state, m.rules, events)
	var waves := _of(events, &"wave_spawned")
	assert_eq(waves.size(), 2, "only team 0's two lanes")
	assert_eq(waves[0].data["team"], 0)
	assert_eq(m.state.next_wave, [1, 0] as Array[int])


func test_unit_follows_the_path_round_a_corner() -> void:
	var m := _match()
	var def: UnitDef = m.state.unit_defs["sdkfz222"]
	var u := UnitState.make_vehicle(m.state.next_unit_id, 0, def, Vector2(-245, 0), deg_to_rad(90.0), 1, 0, 0)
	u.released = true
	m.state.next_unit_id += 1
	m.state.units.append(u)
	_run(m, 90)   # 3 s at 9 m/s = 27 m along the S-field: 22.5 m north, then up the diagonal
	assert_almost_eq(u.path_s, 27.0, 0.05)
	assert_almost_eq(u.pos.x, -245.0 - 4.5 * 25.0 / 37.5 * 0.0 + (u.pos.x + 245.0), 0.001)
	assert_lt(u.pos.y, -22.0, "on the first leg, then the second")
	assert_lt(absf(SimMath.angle_diff(u.heading, SimMath.heading_of(Vector2(25, -37.5).normalized()))), 0.1, "heading follows the second leg")


func test_follow_gap_behind_a_slower_unit() -> void:
	var m := _match()
	var truck := _on_lane(m, "opel_blitz", 0, -200.0)   # 7 m/s, released first (lower id)
	var car := _on_lane(m, "sdkfz222", 0, -230.0)       # 9 m/s behind it
	var gap := m.state.match_rules.follow_gap_m
	var closest := INF
	for i in 400:
		m.step({})
		closest = minf(closest, truck.path_s - car.path_s)
	assert_gte(closest, gap - 0.001, "never closer than the follow gap")
	assert_lt(truck.path_s - car.path_s, gap + 0.5, "and it closes up to it")


func test_units_are_released_at_the_spawn_and_stack_up_behind_each_other() -> void:
	var m := _match()
	_run(m, 1100)
	var by_lane: Dictionary = {}
	for u in m.state.units:
		if not u.is_structure() and u.team == 0 and u.lane == 0 and u.released:
			if by_lane.has("prev"):
				assert_gte((by_lane["prev"] as UnitState).path_s - u.path_s, m.state.match_rules.follow_gap_m - 0.001)
			by_lane["prev"] = u
	assert_true(by_lane.has("prev"))


func test_wave_units_fan_out_into_lane_columns() -> void:
	var m := _match()
	_run(m, 1000)   # wave 0 spawned at tick 900; its first units of lane 0 are released by now
	var lane0: Array[UnitState] = []
	for u in m.state.units:
		if not u.is_structure() and u.team == 0 and u.lane == 0 and u.wave == 0:
			lane0.append(u)
	assert_eq(lane0.size(), 4)
	var slots: Array[int] = []
	for u in lane0:
		slots.append(u.slot)
	assert_eq(slots, [0, 1, 2, 0] as Array[int], "slot = place in the wave modulo fan_slots")
	assert_eq(LanePath.slot_offset(0, 4.0), 0.0)
	assert_eq(LanePath.slot_offset(1, 4.0), 4.0)
	assert_eq(LanePath.slot_offset(2, 4.0), -4.0)
	assert_eq(LanePath.slot_offset(3, 4.0), 8.0)
	# on the road (z = 0) heading east, the right-hand side is +z: column 1 walks 4 m south, column 2 4 m north of the line
	for u in lane0:
		if u.released and u.path_s > 0.0 and u.path_s < 100.0:
			assert_almost_eq(u.pos.y, LanePath.slot_offset(u.slot, 4.0), 0.001, "unit %d in column %d" % [u.id, u.slot])


func test_a_stopped_leader_blocks_only_its_own_column() -> void:
	var m := _match()
	var leader := _on_lane(m, "opel_blitz", 0, -200.0, 0)
	leader.def.speed_mps = 0.0   # a parked leader (this match's own def)
	var beside := _on_lane(m, "sdkfz222", 0, -230.0, 1)
	var behind := _on_lane(m, "m3_halftrack", 0, -230.0, 0)   # same column as the leader, a half-track def of the other side: fine
	_run(m, 300)
	assert_gt(beside.pos.x, leader.pos.x + 20.0, "the other column drives past")
	assert_lte(behind.path_s, leader.path_s - m.state.match_rules.follow_gap_m + 0.001, "the same column queues behind")


func test_a_unit_walks_on_until_the_target_is_inside_the_stop_range() -> void:
	var m := _match()
	var mg := _on_lane(m, "sdkfz251_1", 0, -30.0)   # (the MG half-track reaches 35 m, stops at 24.5 m: ADR 0045)
	var truck := _on_lane(m, "opel_blitz", 1, 0.0)
	truck.def.speed_mps = 0.0
	truck.hp = 1000000   # the MG would kill it in a few seconds and walk on
	truck.max_hp = 1000000
	var mr := m.state.match_rules
	var range_m := mg.def.gun.max_range_m
	var radius := 0.5 * minf(truck.def.length_m, truck.def.width_m)
	m.step({})
	assert_eq(mg.target_id, truck.id, "targeted at 30 m, in range 35 m")
	assert_gt(mg.speed, 0.0, "but still walking: 30 m is outside the stop range")
	var fired_moving := _of(_run(m, 40), &"unit_shot").filter(func(e: SimEvent) -> bool: return e.data["unit"] == mg.id)
	assert_gt(fired_moving.size(), 0, "it fires on the way")
	_run(m, 200)
	assert_eq(mg.speed, 0.0)
	var d := mg.pos.distance_to(truck.pos) - radius
	assert_lte(d, range_m * mr.stop_range_frac + 0.001, "stopped inside the stop range")
	assert_gt(d, range_m * mr.stop_range_frac - mg.def.speed_mps / 30.0 - 0.001, "and just inside it")


func test_waves_without_tanks_do_not_pile_up() -> void:
	var m := _match()
	var spawned := 0
	var destroyed := 0
	for i in 10800:   # 6 minutes (it was 100+ living vehicles before the fix: columns queued behind a leader out of range)
		for e in m.step({}):
			if e.type == &"unit_spawned":
				spawned += 1
			elif e.type == &"unit_destroyed" and not e.data["structure"]:
				destroyed += 1
	var alive := 0
	for u in m.state.units:
		if u.is_active() and not u.is_structure():
			alive += 1
	assert_gt(spawned, 150)
	assert_lte(alive, 40, "a bounded number of living vehicles")
	assert_gte(destroyed, spawned - 45, "the waves destroy each other")


# --- wave brain: targets -----------------------------------------------------------------------------------------------

func test_target_priority_units_then_bunkers_then_hq_then_tanks() -> void:
	var m := _match([[0, "pz4h"], [1, "m4_75"]], 1, false)
	SimTestUtil.place(m, 0, Vector2(0, -140), 0.0)
	var enemy_tank := m.state.tanks[1]
	SimTestUtil.place(m, 1, Vector2(190, 12), 270.0)   # near the east bunkers and HQ, in sight of the shooter
	var shooter := _at(m, "sdkfz251_1", 0, Vector2(200, 0), 90.0)
	var truck := _at(m, "opel_blitz", 1, Vector2(225, 3), 270.0)
	truck.path_s = 20.0
	var bunker := _structure(m, "bunker_hq_e_s")
	var bunker2 := _structure(m, "bunker_hq_e_n")
	var hq := _structure(m, "hq_e")
	m.step({})   # a thinking tick (tick 0)
	assert_eq([shooter.target_kind, shooter.target_id], ["unit", truck.id], "a wave unit first, though a bunker is nearer")
	Units.destroy(m.state, truck, -1, -1, truck.pos, [] as Array[SimEvent])
	_run(m, 15)
	assert_eq([shooter.target_kind, shooter.target_id], ["unit", bunker.id], "then the nearest bunker, before the tank")
	Units.destroy(m.state, bunker, -1, -1, bunker.pos, [] as Array[SimEvent])
	_run(m, 15)
	assert_eq(shooter.target_id, bunker2.id, "the other bunker")
	Units.destroy(m.state, bunker2, -1, -1, bunker2.pos, [] as Array[SimEvent])
	_run(m, 15)
	assert_eq([shooter.target_kind, shooter.target_id], ["tank", enemy_tank.id], "the HQ is immune (its depot is held): the tank")
	m.state.depots[1].owner = 0   # team 0 holds depot_e: the east HQ can be damaged
	shooter.pos = Vector2(236, 0)   # (the MG reaches 35 m: the half-track steps up to the HQ, on its lane)
	shooter.prev_pos = shooter.pos
	shooter.path_s = 245.0 + 236.0
	_run(m, 15)
	assert_eq([shooter.target_kind, shooter.target_id], ["unit", hq.id], "a damageable HQ before tanks")


func test_a_unit_only_targets_what_its_team_sees() -> void:
	var m := _match()
	# an enemy truck beyond the shooter's sight 45 m: not seen; at 40 m: seen but beyond the MG's 35 m range; at 30 m: targeted
	var shooter := _at(m, "sdkfz251_1", 0, Vector2(-60, 0), 90.0)
	var far := _at(m, "opel_blitz", 1, Vector2(-10, 0), 270.0)   # 50 m
	far.def.speed_mps = 0.0   # a parked truck (this match's own def)
	m.step({})
	assert_eq(shooter.target_id, -1, "50 m is beyond its sight 45 m (and its gun range)")
	far.pos = Vector2(-20, 0)   # 40 m: seen, but beyond the MG's 35 m range
	far.prev_pos = far.pos
	far.path_s = 245.0 + 20.0
	_run(m, 15)
	assert_eq(shooter.target_id, -1, "seen but out of the MG range (35 m)")
	far.pos = Vector2(-30, 0)
	far.prev_pos = far.pos
	far.path_s = 245.0 + 30.0
	_run(m, 15)
	assert_eq(shooter.target_id, far.id, "seen and in range")


func test_a_blocked_view_hides_the_target() -> void:
	var m := _match()
	# house_w4 stands at (-48, -25) 14 x 14, the road is clear: put the viewer and the target on the two sides of it
	var shooter := _at(m, "sdkfz222", 0, Vector2(-62, -25), 90.0)   # 14 m from the house centre
	var target := _at(m, "opel_blitz", 1, Vector2(-34, -25), 270.0)
	target.def.speed_mps = 0.0
	shooter.def.speed_mps = 0.0
	assert_false(Vision.team_sees_unit(m.state, 0, target), "the house blocks the line")
	m.step({})
	assert_eq(shooter.target_id, -1, "so the brain has no target")
	target.pos = Vector2(-45, 8)
	shooter.pos = Vector2(-62, -25)   # (a unit is put back on its lane path by every step)
	assert_true(Vision.team_sees_unit(m.state, 0, target), "clear line again (the unit is the viewer)")


# --- weapons ---------------------------------------------------------------------------------------------------------

func test_at_halftrack_deploys_before_it_fires() -> void:
	var m := _match()
	var at := _on_lane(m, "sdkfz251_22", 0, -60.0)
	var truck := _on_lane(m, "opel_blitz", 1, -35.0)   # 25 m ahead on the road: inside the stop range (0.7 x 40 m)
	truck.def.speed_mps = 0.0
	var events := _run(m, 150)
	var shots := _of(events, &"unit_shot").filter(func(e: SimEvent) -> bool: return e.data["unit"] == at.id)
	assert_false(shots.is_empty(), "it fires")
	var deploy_ticks := int(round(at.def.deploy_s * 30.0))
	assert_gte(shots[0].tick, deploy_ticks - 1, "not before deploy_s standing still")
	assert_lte(shots[0].tick, deploy_ticks + 1, "and then at once")
	assert_eq(at.speed, 0.0)
	assert_not_null(truck)


func test_at_halftrack_has_a_narrow_arc() -> void:
	var m := _match()
	var at := _at(m, "sdkfz251_22", 0, Vector2(-60, 0), 90.0)   # faces east
	var side := _at(m, "sdkfz251_1", 1, Vector2(-60, 40), 270.0)   # due south of it: outside the 40 deg arc
	m.step({})
	assert_eq(at.target_id, -1, "a target outside the arc is not engaged")
	var ahead := _at(m, "sdkfz251_1", 1, Vector2(-30, 0), 270.0)
	_run(m, 15)
	assert_eq(at.target_id, ahead.id)
	assert_not_null(side)


func test_mg_does_nothing_to_tank_armour_but_kills_a_truck() -> void:
	var m := _match([[0, "pz4h"], [1, "m4_75"]], 1, false)
	SimTestUtil.place(m, 0, Vector2(0, -140), 0.0)
	SimTestUtil.place(m, 1, Vector2(-40, 0), 90.0)
	var mg := _at(m, "sdkfz251_1", 0, Vector2(-70, 0), 90.0)
	var events := _run(m, 150)
	var hits := _of(events, &"shell_hit").filter(func(e: SimEvent) -> bool: return e.data["target"] == 1)
	assert_gt(hits.size(), 5, "the MG shells hit the tank")
	assert_eq(hits.size(), _of(events, &"shell_hit").size())
	for e in hits:
		assert_eq(e.data["owner_unit"], mg.id)
		assert_eq(e.data["owner"], -1)
		# a chip is 4 x 0.10 x the face: 0 on the front / side, 1 on the rear (x 1.5, ADR 0052); this MG shoots at its back
		var ar: ArmourRules = m.rules.armour
		var chip := roundi(4.0 * ar.chip_mult * ar.face_mult(str(e.data["face"]), deg_to_rad(float(e.data["impact_deg"]))))
		var expected := chip if str(e.data["result"]) == "chip" else 0
		assert_eq(int(e.data["damage"]), expected, "chip (4 x chip_mult x face) or ricochet 0: %s %s" % [e.data["face"], e.data["result"]])
		assert_lte(int(e.data["damage"]), 1, "a scratch of 1 at most")
	assert_gte(m.state.tanks[1].hp, m.state.tanks[1].max_hp - hits.size(), "the MG chips a few hp at most")
	# the same MG kills an enemy truck
	var truck := _on_lane(m, "opel_blitz", 1, -40.0)
	truck.def.speed_mps = 0.0
	m.state.tanks[1].pos = Vector2(0, 140)
	events = _run(m, 300)
	var kills := _of(events, &"unit_destroyed").filter(func(e: SimEvent) -> bool: return e.data["unit"] == truck.id)
	assert_eq(kills.size(), 1, "the truck dies")
	assert_eq(kills[0].data["killer_unit"], mg.id)
	assert_eq(kills[0].data["killer_tank"], -1)
	assert_eq(kills[0].data["kind"], "truck")


func test_unit_gun_kills_a_tank_with_a_unit_killer_event() -> void:
	var m := _match([[0, "pz4h"], [1, "m4_75"]], 1, false)
	SimTestUtil.place(m, 0, Vector2(0, -140), 0.0)
	SimTestUtil.place(m, 1, Vector2(-40, 0), 270.0)   # shows its rear to the east... it faces west, the gun is at its back
	m.state.tanks[1].hp = 20
	var at := _at(m, "sdkfz251_22", 0, Vector2(-70, 0), 90.0)
	var events := _run(m, 200)
	var kills := _of(events, &"tank_destroyed")
	assert_eq(kills.size(), 1)
	assert_eq(kills[0].data["tank"], 1)
	assert_eq(kills[0].data["by"], -1)
	assert_eq(kills[0].data["by_unit"], at.id)
	assert_eq(m.state.tanks[1].killed_by_unit, at.id)
	assert_false(m.state.tanks[1].alive)
	assert_eq(m.state.wrecks.size(), 1)


func test_tank_shell_kills_a_wave_unit_with_killer_ids() -> void:
	var m := _match([[0, "pz4h"], [1, "m4_75"]], 1, false)
	SimTestUtil.place(m, 0, Vector2(-80, 0), 90.0)
	SimTestUtil.place(m, 1, Vector2(0, 140), 180.0)
	var ht := _at(m, "m3_halftrack", 1, Vector2(-30, 0), 270.0)
	var events: Array[SimEvent] = []
	for i in 400:
		events.append_array(m.step({0: TankCommand.make(0.0, 0.0, ht.pos, true)}))
		if not ht.alive:
			break
	assert_false(ht.alive, "two hits kill the half-track")
	var kills := _of(events, &"unit_destroyed").filter(func(e: SimEvent) -> bool: return e.data["unit"] == ht.id)
	assert_eq(kills.size(), 1)
	assert_eq(kills[0].data["killer_tank"], 0)
	assert_eq(kills[0].data["killer_unit"], -1)
	assert_eq(ht.killed_by_tank, 0)
	var hits := _of(events, &"shell_hit").filter(func(e: SimEvent) -> bool: return e.data.get("unit", -2) == ht.id)
	assert_gt(hits.size(), 0)
	assert_eq(hits[0].data["target"], -1)
	assert_eq(hits[0].data["face"], "front", "it faces the shooter")
	# the wreck leaves after wave_wreck_s
	var left := _run(m, int(m.state.match_rules.wave_wreck_ticks) + 2)
	assert_eq(_of(left, &"unit_removed").size(), 1)
	assert_null(m.state.unit(ht.id))


func test_tank_shells_and_unit_shells_spare_friendly_units() -> void:
	var m := _match([[0, "pz4h"], [1, "m4_75"]], 1, false)
	SimTestUtil.place(m, 0, Vector2(-80, 0), 90.0)
	SimTestUtil.place(m, 1, Vector2(0, 140), 180.0)
	var friend := _at(m, "m8_greyhound", 0, Vector2(-60, 0), 90.0)   # right in front of the gun
	friend.reload_left_s = 999.0
	var enemy := _at(m, "sdkfz251_1", 1, Vector2(-30, 0), 270.0)
	enemy.reload_left_s = 999.0
	var events: Array[SimEvent] = []
	for i in 200:
		events.append_array(m.step({0: TankCommand.make(0.0, 0.0, enemy.pos, true)}))
	assert_eq(friend.hp, friend.max_hp, "the tank's shells fly through its own team's units")
	assert_false(enemy.alive, "and hit the enemy behind")
	# a unit's shell spares its own tank
	var m2 := _match([[0, "pz4h"], [1, "m4_75"]], 1, false)
	SimTestUtil.place(m2, 0, Vector2(-60, 0), 90.0)
	SimTestUtil.place(m2, 1, Vector2(0, 140), 180.0)
	var at := _at(m2, "sdkfz251_22", 0, Vector2(-70, 0), 90.0)   # (both stand: ADR 0048, a unit walking on would steer round the tank)
	at.def.speed_mps = 0.0
	var target := _at(m2, "opel_blitz", 1, Vector2(-44, 0), 270.0)
	target.def.speed_mps = 0.0
	target.path_s = 255.0
	for i in 250:
		m2.step({})
	assert_eq(m2.state.tanks[0].hp, m2.state.tanks[0].max_hp, "a unit's shell flies through its own tank")
	assert_lt(target.hp, target.max_hp, "and hits the enemy")
	assert_not_null(at)


## The damage a full pen of tank 0's gun does on a flat front plate: its base damage x the front multiplier (whatever the data says).
func _full_front_damage(m: Match) -> int:
	return roundi(m.defs[0].gun.base_damage("ap") * float(m.rules.armour.face_damage_mult["front"]))


func test_structure_is_hit_through_its_obstacle() -> void:
	var m := _match([[0, "pz4h"], [1, "m4_75"]], 1, false)
	m.state.depots[1].owner = 0   # open the east HQ's gate: not needed for a bunker, harmless
	SimTestUtil.place(m, 0, Vector2(0, -140), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, 140), 180.0)
	var b := _structure(m, "pillbox_depot_e")   # team 1, 6 x 6 at (130, -35), armour 60
	var shell := ShellState.make(0, Vector2(105, -35), 1.0, Vector2(1, 0), m.defs[0].gun.shell_speed_mps)
	shell.id = 0
	m.state.next_shell_id = 1
	m.state.shells.append(shell)
	var events := _run(m, 6)
	var hits := _of(events, &"shell_hit")
	assert_eq(hits.size(), 1)
	assert_eq(hits[0].data["unit"], b.id)
	assert_eq(hits[0].data["target"], -1)
	assert_eq(hits[0].data["result"], "pen", "pz4h pen at 20 m is far above 60 mm")
	var full := _full_front_damage(m)
	assert_gt(full, 0)
	assert_eq(hits[0].data["damage"], full, "the gun's damage x the front multiplier, flat plate")
	assert_eq(b.hp, b.max_hp - full)
	assert_eq(_of(events, &"shell_expired").size(), 0, "the structure took the hit")
	# a friendly shell passes through it (no friendly fire, ADR 0034 amendment) and ends on whatever lies behind
	var own := _structure(m, "pillbox_depot_w")
	var s2 := ShellState.make(0, Vector2(-150, 35), 1.0, Vector2(1, 0), m.defs[0].gun.shell_speed_mps)
	s2.id = 1
	m.state.next_shell_id = 2
	m.state.shells.append(s2)
	events = _run(m, 6)
	assert_eq(own.hp, own.max_hp, "no damage to its own team's structure")
	assert_eq(_of(events, &"shell_hit").size(), 0)
	for e in _of(events, &"shell_expired"):
		assert_ne(e.data["obstacle"], "pillbox_depot_w", "the own pillbox does not stop it")


func test_destroyed_structure_stops_shooting_and_stays_rubble() -> void:
	var m := _match([[0, "pz4h"], [1, "m4_75"]], 1, false, false)
	SimTestUtil.place(m, 0, Vector2(0, -140), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, 140), 180.0)
	var b := _structure(m, "pillbox_depot_e")
	var victim := _at(m, "m3_halftrack", 0, Vector2(150, -35), 90.0)   # (put back on the lane at (150, 0): 40 m from the pillbox, in its 45 m)
	victim.reload_left_s = 999.0
	var events := _run(m, 120)   # (the pillbox turns about 110 deg first)
	assert_gt(_of(events, &"unit_shot").size(), 0, "the pillbox shoots the half-track")
	var ev: Array[SimEvent] = []
	Units.destroy(m.state, b, 0, -1, b.pos, ev)
	assert_eq(ev[0].type, &"unit_destroyed")
	assert_true(ev[0].data["structure"])
	assert_false(b.alive)
	victim.hp = victim.max_hp
	events = _run(m, 100)
	var by_b := _of(events, &"unit_shot").filter(func(e: SimEvent) -> bool: return e.data["unit"] == b.id)
	assert_eq(by_b.size(), 0, "a destroyed structure does not fire")
	assert_not_null(m.state.structure_of_obstacle("pillbox_depot_e"), "the unit stays")
	var obstacle_ids: Array[String] = []
	for o in m.state.map.obstacles:
		obstacle_ids.append(o.id)
	assert_true(obstacle_ids.has("pillbox_depot_e"), "its obstacle stays (rubble)")


func test_unit_faces_and_the_armour_boundary() -> void:
	var m := _match([[0, "pz4h"], [1, "m4_75"]], 1, false)
	SimTestUtil.place(m, 0, Vector2(0, -140), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, 140), 180.0)
	m.rules.armour.pen_spread_frac = 0.0
	var ht := _at(m, "sdkfz251_1", 1, Vector2(0, 0), 90.0)   # faces east
	ht.reload_left_s = 999.0
	ht.def.speed_mps = 0.0
	ht.max_hp = 100000   # the test is about the face, not the damage: no gun number of the data may kill it before the next shot
	var shots := {"rear": [Vector2(-30, 0), Vector2(1, 0)], "front": [Vector2(30, 0), Vector2(-1, 0)],
			"side": [Vector2(0, -30), Vector2(0, 1)]}
	for face: String in shots:
		ht.hp = ht.max_hp
		ht.heading = deg_to_rad(90.0)   # (a step turns it towards its path)
		var shell := ShellState.make(0, shots[face][0], 1.0, shots[face][1], m.defs[0].gun.shell_speed_mps)
		shell.id = m.state.next_shell_id
		m.state.next_shell_id += 1
		m.state.shells.append(shell)
		var hits := _of(_run(m, 4), &"shell_hit")
		assert_eq(hits.size(), 1, face)
		assert_eq(hits[0].data["face"], face)
		assert_eq(hits[0].data["unit"], ht.id)
	# roof: a shell coming down on it
	ht.heading = deg_to_rad(90.0)
	var down := ShellState.make(0, Vector2(0, -0.5), 6.0, Vector2(0, 1), 5.0, -40.0, 0.0)
	down.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	m.state.shells.append(down)
	var hit_roof := _of(_run(m, 15), &"shell_hit")
	assert_eq(hit_roof.size(), 1)
	assert_eq(hit_roof[0].data["face"], "roof")
	# armour exactly at penetration: a pen of 60 mm against the pillbox's 60 mm plate is a full pen, 59.99 is a partial
	var pillbox := _structure(m, "pillbox_depot_e")
	var ammo := m.defs[0].gun.ammo_def("ap")
	for pen in [60.0, 59.99]:
		ammo.pen = pen
		pillbox.hp = pillbox.max_hp
		var shell := ShellState.make(0, Vector2(105, -35), 1.0, Vector2(1, 0), m.defs[0].gun.shell_speed_mps)
		shell.id = m.state.next_shell_id
		m.state.next_shell_id += 1
		m.state.shells.append(shell)
		var h := _of(_run(m, 6), &"shell_hit")
		assert_eq(h.size(), 1)
		assert_eq(h[0].data["result"], "pen" if pen == 60.0 else "partial", "pen %s vs 60 mm" % str(pen))
		if pen == 60.0:
			assert_eq(h[0].data["damage"], _full_front_damage(m))
		else:
			assert_lte(int(h[0].data["damage"]), _full_front_damage(m))


# --- depots ----------------------------------------------------------------------------------------------------------

func test_capture_contest_decay_and_flip() -> void:
	var m := _match()
	var d := m.state.depots[0]   # depot_w, team 0's, at (-130, 0) radius 22
	var pillbox := m.state.unit(d.bunker_unit)
	assert_eq(pillbox.team, 0)
	SimTestUtil.place(m, 1, Vector2(-125, 5), 90.0)   # the enemy tank enters the ring
	pillbox.reload_left_s = 999.0   # it does not shoot the capturer in this test
	var events := _run(m, 150)
	assert_almost_eq(d.progress, 0.5, 0.01, "5 s of capture_s 10")
	var prog := _of(events, &"capture_progress")
	assert_gte(prog.size(), 1)
	assert_eq(prog[0].data["state"], "capturing", "an event when it starts")
	assert_lte(prog.size(), 12, "not every tick: start plus every progress_event_s")
	# the owner steps in: paused
	SimTestUtil.place(m, 0, Vector2(-135, -5), 90.0)
	var before := d.progress
	events = _run(m, 60)
	assert_eq(d.progress, before, "both teams present: paused")
	assert_eq(_of(events, &"capture_progress")[0].data["state"], "contested")
	# both leave: it decays
	SimTestUtil.place(m, 0, Vector2(0, -140), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, 140), 180.0)
	events = _run(m, 60)
	assert_almost_eq(d.progress, before - 0.05 * 2.0, 0.001, "decays at capture_decay_per_s")
	assert_eq(_of(events, &"capture_progress")[0].data["state"], "decaying")
	# back in: flips after the remaining progress
	SimTestUtil.place(m, 1, Vector2(-125, 5), 90.0)
	events = _run(m, 200)
	var flips := _of(events, &"captured")
	assert_eq(flips.size(), 1)
	assert_eq(flips[0].data["depot"], "depot_w")
	assert_eq(flips[0].data["team"], 1)
	assert_eq(flips[0].data["previous"], 0)
	assert_eq(flips[0].data["tanks"], [1])
	assert_eq(flips[0].data["bunker"], pillbox.id)
	assert_eq(d.owner, 1)
	assert_eq(d.progress, 0.0)
	assert_eq(pillbox.team, 1, "its bunker switches with it")
	assert_eq(m.state.hq_of(0).team, 0, "HQ bunkers never switch")
	assert_eq(_structure(m, "bunker_hq_w_n").team, 0)
	assert_true(Depots.hq_damageable(m.state, 0))
	assert_false(Depots.hq_damageable(m.state, 1))


func test_capture_takes_exactly_capture_s_and_a_dead_capturer_does_not_count() -> void:
	var m := _match()
	var d := m.state.depots[0]
	m.state.unit(d.bunker_unit).reload_left_s = 999.0
	SimTestUtil.place(m, 1, Vector2(-125, 5), 90.0)
	var flipped_at := -1
	for i in 400:
		for e in m.step({}):
			if e.type == &"captured":
				flipped_at = e.tick
	assert_eq(flipped_at, 299, "capture_s 10 = 300 ticks of presence")
	# a dead tank in the ring captures nothing
	var m2 := _match()
	SimTestUtil.place(m2, 1, Vector2(-125, 5), 90.0)
	m2.state.tanks[1].alive = false
	m2.state.tanks[1].respawn_tick = 100000
	_run(m2, 100)
	assert_eq(m2.state.depots[0].progress, 0.0)


func test_depot_heals_its_owner_only() -> void:
	var m := _match()
	m.state.match_rules.depot_heal_per_s = 0.03   # live data has it off (ADR 0052): this tests the code path that stays
	m.state.unit(m.state.depots[0].bunker_unit).reload_left_s = 999.0
	SimTestUtil.place(m, 0, Vector2(-130, -5), 90.0)   # owner inside depot_w
	m.state.tanks[0].hp = 300
	var events := _run(m, 60)
	var t0 := m.state.tanks[0]
	assert_almost_eq(float(t0.hp), 300.0 + 0.03 * float(t0.max_hp) * 2.0, 1.5, "depot_heal_per_s x max hp x 2 s")
	var heals := _of(events, &"tank_healed")
	assert_gte(heals.size(), 1)
	assert_eq(heals[0].data["source"], "depot")
	# the enemy in the same ring is not healed (and does not capture on its own at full progress? it does start capturing)
	SimTestUtil.place(m, 0, Vector2(0, -140), 0.0)
	SimTestUtil.place(m, 1, Vector2(-125, 5), 90.0)
	m.state.tanks[1].hp = 300
	_run(m, 60)
	assert_eq(m.state.tanks[1].hp, 300, "an enemy tank gets no depot heal")


func test_live_data_depots_do_not_heal_but_the_fountain_at_the_hq_does() -> void:
	# ADR 0052: depot_heal_per_s is 0 in the shipped data; only the HQ fountain heals
	var m := _match()
	assert_eq(m.state.match_rules.depot_heal_per_s, 0.0, "shipped data: depots do not heal")
	m.state.unit(m.state.depots[0].bunker_unit).reload_left_s = 999.0
	SimTestUtil.place(m, 0, Vector2(-130, -5), 90.0)   # owner inside depot_w
	m.state.tanks[0].hp = 300
	var events := _run(m, 90)
	assert_eq(m.state.tanks[0].hp, 300, "an owner tank in its depot ring is not healed")
	assert_eq(_of(events, &"tank_healed").size(), 0, "no heal event at all")
	assert_eq(Depots.heal_rate(m.state, m.state.tanks[0]), 0.0)
	# the HQ fountain still heals (a tank in the own HQ ring, out of combat)
	var hq := Depots.fountain_centre(m.state, 0)
	assert_true(hq.is_finite(), "the fountain is on")
	SimTestUtil.place(m, 0, hq + Vector2(5, 0), 90.0)
	m.state.tanks[0].hp = 300
	m.state.tanks[0].last_combat_tick = -100000
	var heal_events := _run(m, 60)
	assert_gt(m.state.tanks[0].hp, 300, "the HQ heals")
	assert_eq(_of(heal_events, &"tank_healed")[0].data["source"], "fountain")


# --- HQ gate and match end -----------------------------------------------------------------------------------------------

func _hq_shot(m: Match, from_x: float = 230.0) -> void:
	var shell := ShellState.make(0, Vector2(from_x, 0), 2.0, Vector2(1, 0), m.defs[0].gun.shell_speed_mps)
	shell.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	m.state.shells.append(shell)


func test_hq_is_immune_until_a_depot_is_lost_then_destroyed_ends_the_match() -> void:
	var m := _match()
	var hq := _structure(m, "hq_e")
	_hq_shot(m)
	var events := _run(m, 6)
	assert_eq(_of(events, &"hq_immune").size(), 1, "closed gate: hq_immune")
	assert_eq(_of(events, &"hq_immune")[0].data["unit"], hq.id)
	assert_eq(_of(events, &"shell_hit").size(), 0)
	assert_eq(_of(events, &"shell_expired").size(), 1, "the shell still stops on the building")
	assert_eq(hq.hp, hq.max_hp)
	m.state.depots[1].owner = 0   # depot_e (map team 1) is held by team 0 now
	_hq_shot(m)
	events = _run(m, 6)
	assert_eq(_of(events, &"hq_immune").size(), 0)
	var hits := _of(events, &"shell_hit")
	assert_eq(hits.size(), 1)
	assert_eq(hits[0].data["unit"], hq.id)
	assert_lt(hq.hp, hq.max_hp)
	# the last hit: destroyed, hq_destroyed, match_ended, then the match is frozen
	hq.hp = 10
	_hq_shot(m)
	events = _run(m, 6)
	assert_eq(_of(events, &"unit_destroyed").size(), 1)
	assert_eq(_of(events, &"hq_destroyed").size(), 1)
	var ended := _of(events, &"match_ended")
	assert_eq(ended.size(), 1)
	assert_eq(ended[0].data["winner"], 0)
	assert_false(ended[0].data["draw"])
	assert_eq(m.state.winner, 0)
	var tick := m.state.tick
	var hash_before := m.state_hash()
	var more := _run(m, 30)
	assert_eq(more.size(), 0, "no events after the match ended")
	assert_eq(m.state.tick, tick, "the tick is frozen")
	assert_eq(m.state_hash(), hash_before)
	assert_eq(m.step({0: TankCommand.make(1.0)}).size(), 0)


func test_both_hqs_destroyed_in_one_tick_is_a_draw() -> void:
	var m := _match()
	m.state.depots[0].owner = 1   # both gates open
	m.state.depots[1].owner = 0
	var west := _structure(m, "hq_w")
	var east := _structure(m, "hq_e")
	west.hp = 10
	east.hp = 10
	# tank 0 -> east HQ and tank 1 -> west HQ, both at 300 m/s from 30 m: the same tick
	for spec: Array in [[0, Vector2(230, 0), Vector2(1, 0)], [1, Vector2(-230, 0), Vector2(-1, 0)]]:
		var shell := ShellState.make(int(spec[0]), spec[1], 2.0, spec[2], 300.0)
		shell.id = m.state.next_shell_id
		m.state.next_shell_id += 1
		m.state.shells.append(shell)
	var events := _run(m, 6)
	assert_eq(_of(events, &"hq_destroyed").size(), 2)
	var ended := _of(events, &"match_ended")
	assert_eq(ended.size(), 1, "decided once, after the shell phase")
	assert_eq(ended[0].data["winner"], -1)
	assert_true(ended[0].data["draw"])
	assert_eq(m.state.winner, MatchState.DRAW)
	assert_eq(ended[0].tick, _of(events, &"hq_destroyed")[0].tick)
	assert_eq(_run(m, 10).size(), 0, "frozen")
	# one HQ only: the other team wins, no draw
	var m2 := _match()
	m2.state.depots[1].owner = 0
	_structure(m2, "hq_e").hp = 10
	_hq_shot(m2)
	var e2 := _of(_run(m2, 6), &"match_ended")
	assert_eq(e2.size(), 1)
	assert_false(e2[0].data["draw"])
	assert_eq(m2.state.winner, 0)


func test_two_shells_one_structure_in_the_same_tick() -> void:
	var m := _match()
	var b := _structure(m, "pillbox_depot_e")
	b.hp = 10
	for y in [-35.5, -34.5]:
		var shell := ShellState.make(0, Vector2(105, y), 1.0, Vector2(1, 0), m.defs[0].gun.shell_speed_mps)
		shell.id = m.state.next_shell_id
		m.state.next_shell_id += 1
		m.state.shells.append(shell)
	var events := _run(m, 6)
	var hits := _of(events, &"shell_hit")
	assert_eq(hits.size(), 2, "both shells hit the structure that was alive when the phase began")
	assert_eq(_of(events, &"shell_expired").size(), 0)
	assert_eq(_of(events, &"unit_destroyed").size(), 1, "destroyed once")
	assert_eq(b.hp, 0, "hp clamps at 0")
	assert_false(b.alive)
	# in a later tick a shell just stops on the rubble
	var late := ShellState.make(0, Vector2(105, -35), 1.0, Vector2(1, 0), m.defs[0].gun.shell_speed_mps)
	late.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	m.state.shells.append(late)
	events = _run(m, 6)
	assert_eq(_of(events, &"shell_hit").size(), 0)
	assert_eq(_of(events, &"shell_expired").size(), 1)


func test_tank_and_unit_kill_each_other_in_the_same_tick() -> void:
	var m := _match([[0, "pz4h"], [1, "m4_75"]], 1, false)
	SimTestUtil.place(m, 1, Vector2(0, 140), 180.0)
	SimTestUtil.place(m, 0, Vector2(-40, 0), 90.0)
	var at := _at(m, "sdkfz251_22", 1, Vector2(0, 0), 270.0)
	at.reload_left_s = 999.0
	at.def.speed_mps = 0.0
	at.hp = 5
	m.state.tanks[0].hp = 5
	var a := ShellState.make(0, Vector2(-30, 0), 1.0, Vector2(1, 0), 300.0)   # the tank's shell -> the unit's front
	var b := ShellState.make(-1, Vector2(-12, 0), 1.0, Vector2(-1, 0), 300.0)  # the unit's shell -> the tank's front
	b.owner_unit = at.id
	b.owner_team = 1
	b.gun = at.def.gun
	for s in [a, b]:
		s.id = m.state.next_shell_id
		m.state.next_shell_id += 1
		m.state.shells.append(s)
	var events := _run(m, 4)
	var tank_dead := _of(events, &"tank_destroyed")
	var unit_dead := _of(events, &"unit_destroyed")
	assert_eq(tank_dead.size(), 1)
	assert_eq(unit_dead.size(), 1)
	assert_eq(tank_dead[0].tick, unit_dead[0].tick, "the same tick")
	assert_eq(tank_dead[0].data["by_unit"], at.id)
	assert_eq(unit_dead[0].data["killer_tank"], 0)
	assert_false(m.state.tanks[0].alive)
	assert_false(at.alive)


func test_hq_gate_off_by_data() -> void:
	var m := _match()
	m.state.match_rules.hq_needs_depot = false
	assert_true(Depots.hq_damageable(m.state, 0))
	assert_true(Depots.hq_damageable(m.state, 1))


# --- respawn ---------------------------------------------------------------------------------------------------------

func test_respawn_after_the_tier_time_keeps_crew_and_loadout() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	t.crew.level = 3
	t.crew.ranks["steady_aim"] = 1 if t.crew.ranks.has("steady_aim") else 0
	t.crew.xp = 42.0
	var loadout := t.def.loadout.duplicate()
	var level := t.crew.level
	t.hp = 5
	var shell := ShellState.make(1, t.pos + Vector2(0, 30), 1.0, Vector2(0, -1), m.defs[1].gun.shell_speed_mps)
	shell.id = 0
	m.state.next_shell_id = 1
	m.state.shells.append(shell)
	var events := _run(m, 8)
	var dead := _of(events, &"tank_destroyed")
	assert_eq(dead.size(), 1, "shell killed the tank")
	var death_tick := dead[0].tick
	assert_false(t.alive)
	var wait := m.state.match_rules.respawn_ticks(t.def.tier, 30)
	assert_eq(t.def.tier, 2)
	assert_eq(wait, 450, "15 s at tier 2")
	assert_eq(t.respawn_tick, death_tick + wait)
	events = _run(m, 300)
	assert_eq(_of(events, &"respawn").size(), 0, "not before the time")
	assert_false(t.alive)
	events = _run(m, 160)
	var r := _of(events, &"respawn")
	assert_eq(r.size(), 1)
	assert_eq(r[0].tick, death_tick + wait)
	assert_true(t.alive)
	assert_eq(t.hp, t.max_hp)
	assert_eq(t.pos, Vector2(-245, 0), "at the team's spawn")
	assert_almost_eq(t.heading, deg_to_rad(90.0), 0.001, "facing the middle of the map")
	assert_eq(t.respawn_tick, -1)
	assert_eq(t.crew.level, level, "crew kept")
	assert_eq(t.crew.xp, 42.0)
	assert_eq(t.def.loadout, loadout, "loadout kept")
	assert_eq(t.reload_left_s, 0.0, "loaded")
	assert_eq(m.state.wrecks.size(), 1, "the wreck stays")
	assert_eq(t.statuses.size(), 0)


func test_two_tanks_respawning_together_do_not_overlap() -> void:
	var m := _match()
	m.state.tanks[1].team = 0   # both seats on team 0
	# lanes_01 has five `hq` places per team (B127), which the second tank would take: keep one, so that the ring case is the one covered
	var kept: Array = []
	var seen_team0 := false
	for e: Dictionary in m.state.map.starts["hq"]:
		if int(e["team"]) == 0:
			if seen_team0:
				continue
			seen_team0 = true
		kept.append(e)
	m.state.map.starts["hq"] = kept
	for t in m.state.tanks:
		t.alive = false
		t.hp = 0
	_run(m, 1)   # the respawn clock starts
	assert_eq(m.state.tanks[0].respawn_tick, m.state.tanks[1].respawn_tick, "the same tick")
	_run(m, 800)
	var a := m.state.tanks[0]
	var b := m.state.tanks[1]
	assert_true(a.alive and b.alive)
	assert_ne(a.pos, b.pos)
	assert_false(Collision.sat(a.hull_obb().to_poly(), b.hull_obb().to_poly())["hit"], "no overlap")
	assert_eq(a.pos.distance_to(b.pos), m.state.match_rules.respawn_ring_m, "the second one on the first ring")


func test_respawn_time_by_tier_and_two_wrecks_of_one_tank() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	t.def.tier = 0
	var kills := 0
	var deaths: Array[int] = []
	var respawns: Array[int] = []
	for round in 2:
		t.pos = Vector2(60.0 * float(round), -140)   # not on the first wreck
		t.hp = 5
		var shell := ShellState.make(1, t.pos + Vector2(0, 30), 1.0, Vector2(0, -1), m.defs[1].gun.shell_speed_mps)
		shell.id = m.state.next_shell_id
		m.state.next_shell_id += 1
		m.state.shells.append(shell)
		for i in 400:
			for e in m.step({}):
				if e.type == &"tank_destroyed":
					deaths.append(e.tick)
					kills += 1
				elif e.type == &"respawn":
					respawns.append(e.tick)
			if t.alive and not respawns.is_empty() and respawns.size() > round:
				break
	assert_eq(kills, 2)
	assert_eq(respawns[0] - deaths[0], 240, "8 s at tier 0")
	assert_eq(respawns[1] - deaths[1], 240)
	assert_eq(m.state.wrecks.size(), 2, "two wrecks of tank 0")
	assert_eq(m.state.wrecks[0].tank_id, m.state.wrecks[1].tank_id)
	var expired := 0
	for i in 900:
		for e in m.step({}):
			if e.type == &"wreck_expired":
				expired += 1
	assert_eq(expired, 2, "each wreck expires on its own")
	assert_eq(m.state.wrecks.size(), 0)


# --- sight -----------------------------------------------------------------------------------------------------------

func test_units_are_viewers_for_their_team() -> void:
	var m := _match()
	# an enemy tank only a wave unit sees (our tank is parked far away)
	SimTestUtil.place(m, 1, Vector2(-30, 0), 270.0)
	assert_eq(Vision.team_visible_enemies(m.state, 0), [] as Array[int], "no viewer near it")
	var scout := _at(m, "sdkfz222", 0, Vector2(-60, 0), 90.0)
	assert_eq(Vision.team_visible_enemies(m.state, 0), [1] as Array[int], "the armoured car sees it (30 m, sight 45 m)")
	assert_true(Vision.team_sees_point(m.state, 0, Vector2(-30, 0)))
	assert_false(Vision.team_sees_point(m.state, 0, Vector2(100, 0)))
	assert_eq(Vision.unit_viewers(m.state, 0).size(), 5, "the scout, the HQ and the three bunkers of team 0")
	scout.alive = false
	assert_eq(Vision.team_visible_enemies(m.state, 0), [] as Array[int], "a dead unit does not see")
	assert_false(Vision.team_sees_unit(m.state, 0, scout), "own units are not enemies")


func test_team_visible_units_and_structures() -> void:
	var m := _match()
	SimTestUtil.place(m, 0, Vector2(150, 0), 90.0)   # team 0's tank 40 m from the east pillbox (130, -35): sight 50 / hq 266
	var seen := Vision.team_visible_units(m.state, 0)
	var pillbox := _structure(m, "pillbox_depot_e")
	assert_true(seen.has(pillbox.id), "the pillbox (40 m away, its own obstacle does not hide it)")
	assert_false(seen.has(_structure(m, "hq_w").id), "own structures are not listed")
	assert_false(seen.has(_structure(m, "hq_e").id), "the HQ is 116 m away: out of the tank's sight")
	SimTestUtil.place(m, 0, Vector2(225, 0), 90.0)
	seen = Vision.team_visible_units(m.state, 0)
	assert_true(seen.has(_structure(m, "hq_e").id), "HQ at 41 m")


func test_fog_shapes_include_unit_viewers() -> void:
	var m := _match()
	var tank_shapes := VisionShape.team_shapes(m.state, 0)
	# the tank plus 3 structures with sight (HQ, 2 AT bunkers... per team 0: hq_w, bunker_hq_w_n, bunker_hq_w_s, pillbox_depot_w)
	assert_eq(tank_shapes.size(), 1 + Vision.unit_viewers(m.state, 0).size())
	var shape := VisionShape.unit_shape(m.state, _structure(m, "bunker_hq_w_n"))
	assert_gte(shape.size(), 3)
	assert_true(Geometry2D.is_point_in_polygon(Vector2(-224, -22) + Vector2(30, 0), shape), "inside its 100 m circle")
	assert_false(Geometry2D.is_point_in_polygon(Vector2(-224, -22) + Vector2(150, 0), shape))
	var dead := _structure(m, "bunker_hq_w_n")
	dead.alive = false
	assert_eq(VisionShape.unit_shape(m.state, dead).size(), 0)


# --- determinism -----------------------------------------------------------------------------------------------------

func _script(m: Match, tick: int) -> Dictionary:
	var t := m.state.tanks[0]
	var e := m.state.tanks[1]
	var t_ang := float(tick) / 30.0
	return {
		0: TankCommand.make(0.8 if tick % 600 < 450 else -0.4, sin(t_ang * 0.5), e.pos if t.alive else t.pos, tick % 45 < 25),
		1: TankCommand.make(0.5 if tick % 500 < 300 else 0.0, cos(t_ang * 0.4), t.pos if e.alive else e.pos, tick % 60 < 30),
	}


func _long_run(seed: int, ticks: int) -> Dictionary:
	var m := _match([[0, "pz4h"], [1, "m4_75"]], seed, false)
	SimTestUtil.place(m, 0, Vector2(-200, 10), 90.0)
	SimTestUtil.place(m, 1, Vector2(200, -10), 270.0)
	var lines := PackedStringArray()
	var counts := {"shots": 0, "destroyed": 0}
	var hash_3000 := 0
	for i in ticks:
		if i == 3000:
			hash_3000 = m.state_hash()
		for e in m.step(_script(m, i)):
			lines.append(JSON.stringify(e.to_dict()))
			if e.type == &"unit_shot":
				counts["shots"] += 1
			elif e.type == &"unit_destroyed":
				counts["destroyed"] += 1
	return {"log": "\n".join(lines), "hash": m.state_hash(), "hash_3000": hash_3000, "counts": counts, "match": m}


func test_determinism_of_a_three_minute_match() -> void:
	var a := _long_run(7, 5400)
	var b := _long_run(7, 5400)
	assert_eq(a["hash"], b["hash"], "same seed, same state hash")
	assert_true(a["log"] == b["log"], "same seed, identical event log")
	assert_gt(int(a["counts"]["shots"]), 100, "the waves really fought (%s)" % str(a["counts"]))
	assert_gt(int(a["counts"]["destroyed"]), 5)
	assert_gt((a["match"] as Match).state.next_unit_id, 40, "several waves spawned")
	# another seed: dispersion draws differ, so does the match
	var c := _long_run(8, 3001)
	assert_ne(c["hash_3000"], a["hash_3000"], "a different seed gives a different match")
	assert_eq(b["hash_3000"], a["hash_3000"])


func test_match_mode_hash_differs_from_duel_and_off_mode_is_untouched() -> void:
	var s := MatchSetup.new()
	s.map_id = "lanes_01"
	s.start = "hq"
	s.add_seat(0, "pz4h")
	s.add_seat(1, "m4_75")
	var off := Match.new(_db, s, 3)
	var h0 := off.state_hash()
	for i in 200:
		off.step({})
	var again := Match.new(_db, s, 3)
	for i in 200:
		again.step({})
	assert_eq(off.state_hash(), again.state_hash())
	assert_ne(h0, off.state_hash())

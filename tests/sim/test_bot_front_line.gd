extends GutTest
## The match brain on the front line of lanes_03 v2 (design/specs/ai_and_balance.md "As built: the siege order"; sim/ai/match_bot.gd `_gate_target`,
## `_gate_defend_goal`, data/ai/match.json brain `gate_*`): a depot with living front pillboxes is `locked`; the bots do not capture it or stand in
## its ring, they attack the pillbox that gates it (lane pillboxes first, the bot's own lane before the other, the inner ones last) and go back to
## the depot once the half's pillboxes are dead. The data is the frozen snapshot's lanes_01 (lane 0 = the road along z = 0, lane 1 = the S-field
## loop; depot_e at (130, 0) of team 1, depot_w at (-130, 0) of team 0) with front pillboxes added by `_add_front_line`:
##   team 1: `front_e_lane0` (95, -12) on lane 0, `front_e_lane1` (140, 80) on lane 1, `front_e_inner` (95, -60) off both lanes, all gating depot_e;
##   team 0: `front_w_lane0` (-95, -12) gating depot_w.
## and the `gate_*` brain keys of data/ai/match.json set here (the snapshot predates them), so a retune of the live numbers does not move the tests.

const LANE0_GATE := Vector2(95, -12)
const LANE1_GATE := Vector2(140, 80)
const INNER_GATE := Vector2(95, -60)
const DEPOT_E := Vector2(130, 0)

const GATE_KEYS: Array[String] = ["gate_lane_m", "gate_defend_window_s", "gate_defend_range_m", "gate_defend_enemy_m", "gate_defend_back_m",
		"gate_group_min", "gate_stage_m", "gate_gather_s", "gate_group_range_m", "gate_gather_arrive_m", "gate_threat_m"]

var _db: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.snapshot_edited_db(_add_front_line)


func after_all() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


## The sim needs no view data: the snapshot's view files must not tie these tests to the view schema.
static func _strip_view(files: Dictionary) -> void:
	for rel: String in files.keys():
		if rel.begins_with("view/"):
			files.erase(rel)


## The edit: the `front_pillbox` unit (armour 30: every tier 0 gun hurts it), its label, the objectives with `gates`, their obstacles, the brain keys.
static func _add_front_line(files: Dictionary) -> void:
	_strip_view(files)
	var fp: Dictionary = (files["units/pillbox.json"] as Dictionary).duplicate(true)
	fp["id"] = "front_pillbox"
	fp["name"] = "Front pillbox"
	fp["hp"] = 1000
	fp["armour"] = {"front": 30, "side": 30, "rear": 30, "roof": 30}
	files["units/front_pillbox.json"] = fp
	files["rules/match.json"]["structures"]["labels"]["Front pillbox"] = "front_pillbox"
	var map: Dictionary = files["maps/lanes_01.json"]
	var gates: Array = [["front_e_lane0", 1, LANE0_GATE, "depot_e"], ["front_e_lane1", 1, LANE1_GATE, "depot_e"],
			["front_e_inner", 1, INNER_GATE, "depot_e"], ["front_w_lane0", 0, Vector2(-95, -12), "depot_w"]]
	for e: Array in gates:
		var pos: Vector2 = e[2]
		(map["objectives"] as Array).append({"id": e[0], "kind": "bunker", "team": e[1], "pos": [pos.x, pos.y], "radius_m": 6,
				"label": "Front pillbox", "gates": [e[3]]})
		(map["obstacles"] as Array).append({"id": e[0], "kind": "box", "height": "high", "height_m": 2.5, "look": "pillbox",
				"center": [pos.x, pos.y], "size": [6, 6], "heading_deg": 0})
	var brain: Dictionary = files["ai/match.json"]["brain"]
	brain["gate_lane_m"] = 30
	brain["gate_defend_window_s"] = 6
	brain["gate_defend_range_m"] = 120
	brain["gate_defend_enemy_m"] = 60
	brain["gate_defend_back_m"] = 14
	brain["gate_group_min"] = 2
	brain["gate_stage_m"] = 70
	brain["gate_gather_s"] = 20
	brain["gate_group_range_m"] = 250
	brain["gate_gather_arrive_m"] = 24
	brain["gate_threat_m"] = 14


## A 2v2 bot match (seat ids interleave the teams: 0, 2 = team 0), structures quiet, no tank bot driven but the ones a test names.
func _bots(db: DataDB = null, waves: bool = false, seed: int = 1) -> Dictionary:
	var d := db if db != null else _db
	var setup := MatchSeats.make_setup(d, "lanes_01", 2, ["germany", "allies"])
	var m := Match.new(d, setup, seed)
	assert_eq(m.errors, PackedStringArray(), "match setup")
	for u in m.state.units:
		u.reload_left_s = 1.0e9
	m.state.match_rules.waves_on = waves
	var bots: Array[MatchBot] = []
	for seat in m.state.tanks.size():
		var b := MatchBot.new(d, m, seat, "normal")
		assert_eq(b.errors, PackedStringArray(), "bot %d" % seat)
		bots.append(b)
	return {"m": m, "bots": bots}


## Parks every tank far from the action (the corners), then the test places the ones it needs.
func _park(m: Match) -> void:
	var spots: Array[Vector2] = [Vector2(-250, 130), Vector2(250, -130), Vector2(-250, -130), Vector2(250, 130)]
	for i in m.state.tanks.size():
		SimTestUtil.place(m, i, spots[i % spots.size()], 0.0)


## One think of [param bot] with the match as it stands (the tick it thinks on).
func _think(m: Match, bot: MatchBot, ticks: int = 8) -> void:
	for i in ticks:
		bot.command_for_tick(m)
		bot._visit_on = false   # a spawn is a shop visit; these tests are about the objectives
		m.step({})


func _kill(m: Match, objective: String) -> void:
	var u := m.state.structure_of_obstacle(objective)
	Units.destroy(m.state, u, -1, -1, u.pos, [] as Array[SimEvent])


func _unit(m: Match, objective: String) -> UnitState:
	return m.state.structure_of_obstacle(objective)


# --- the siege order -------------------------------------------------------------------------------------------------------

func test_the_fixture_locks_depot_e_and_its_gates_hurt() -> void:
	var r := _bots()
	var m: Match = r["m"]
	m.step({})
	var d := m.state.depot("depot_e")
	assert_true(d.locked, "depot_e is locked by its three pillboxes")
	assert_eq(d.gates_alive, 3)
	var bot: MatchBot = (r["bots"] as Array)[0]
	assert_true(bot.unit_gun.hurts(m.state.tanks[0], _unit(m, "front_e_lane0"), 32.0, m.rules), "a tier 0 gun hurts armour 30")


func test_locked_depot_the_objective_is_the_lane_pillbox_not_the_depot() -> void:
	var r := _bots()
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	_park(m)
	SimTestUtil.place(m, 0, Vector2(40, -4), 90.0)   # waves off: the gate is open for the team
	_think(m, bots[0])
	assert_eq(bots[0].mode, MatchBot.ASSAULT, "attacks a structure")
	assert_lt(bots[0].goal.distance_to(LANE0_GATE), 45.0, "near the lane pillbox on the bot's lane")
	assert_gt(bots[0].goal.distance_to(DEPOT_E), 60.0, "not the depot ring")


func test_own_lane_pillbox_first_even_when_the_other_is_nearer() -> void:
	var r := _bots()
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	_park(m)
	assert_eq(bots[0].lane, 0, "seat 0 plays lane 0")
	SimTestUtil.place(m, 0, Vector2(120, 78), 90.0)   # 20 m from the lane 1 pillbox, 90 m from the lane 0 one
	_think(m, bots[0])
	assert_lt(bots[0].goal.distance_to(LANE0_GATE), 45.0, "goes for the pillbox of its own lane")


func test_the_other_lane_pillbox_then_the_inner_one_when_the_closer_ones_are_dead() -> void:
	var r := _bots()
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	_park(m)
	SimTestUtil.place(m, 0, Vector2(40, -4), 90.0)
	_kill(m, "front_e_lane0")
	m.step({})
	_think(m, bots[0])
	assert_lt(bots[0].goal.distance_to(LANE1_GATE), 45.0, "the other lane pillbox before the inner one")
	_kill(m, "front_e_lane1")
	m.step({})
	assert_true(m.state.depot("depot_e").locked, "one pillbox left")
	_think(m, bots[0])
	assert_lt(bots[0].goal.distance_to(INNER_GATE), 45.0, "the inner pillbox last")
	assert_eq(bots[0].mode, MatchBot.ASSAULT)


func test_back_to_the_depot_once_the_gates_are_dead() -> void:
	var r := _bots()
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	_park(m)
	SimTestUtil.place(m, 0, Vector2(40, -4), 90.0)
	for id in ["front_e_lane0", "front_e_lane1", "front_e_inner"]:
		_kill(m, id)
	m.step({})
	assert_false(m.state.depot("depot_e").locked, "unlocked")
	_think(m, bots[0])
	assert_eq(bots[0].mode, MatchBot.CAPTURE, "the depot is the objective again")
	assert_lt(bots[0].goal.distance_to(DEPOT_E), m.state.depot("depot_e").radius_m, "a spot inside the ring")


func test_a_bot_standing_in_the_locked_ring_leaves_for_the_pillbox() -> void:
	var r := _bots(null, true)   # waves on, none released yet: no wave front, so the gate is not open by the wave rule
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	_park(m)
	SimTestUtil.place(m, 0, Vector2(130, 8), 90.0)   # inside the ring of the locked depot_e
	_think(m, bots[0])
	assert_ne(bots[0].mode, MatchBot.CAPTURE, "never captures a locked depot")
	assert_eq(bots[0].mode, MatchBot.ASSAULT, "goes for a pillbox")
	assert_gt(bots[0].goal.distance_to(DEPOT_E), m.state.depot("depot_e").radius_m, "the goal lies outside the ring")


func test_no_lead_into_the_pillboxes_without_a_wave_in_front() -> void:
	var r := _bots(null, true)
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	_park(m)
	SimTestUtil.place(m, 0, Vector2(-20, 0), 90.0)   # outside the ring, no wave vehicle on the lane
	_think(m, bots[0])
	assert_ne(bots[0].mode, MatchBot.ASSAULT, "waits behind the wave front (it follows the lane)")
	assert_ne(bots[0].mode, MatchBot.CAPTURE)


func test_a_gun_that_only_chips_the_pillbox_does_not_siege_it() -> void:
	var db := EconomyTestUtil.snapshot_edited_db(func(files: Dictionary) -> void:
		_add_front_line(files)
		files["units/front_pillbox.json"]["armour"] = {"front": 400, "side": 400, "rear": 400, "roof": 400})
	var r := _bots(db)
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	_park(m)
	SimTestUtil.place(m, 0, Vector2(40, -4), 90.0)
	_think(m, bots[0])
	assert_false(bots[0].unit_gun.hurts(m.state.tanks[0], _unit(m, "front_e_lane0"), 32.0, m.rules), "the plate stops the shell")
	assert_ne(bots[0].mode, MatchBot.ASSAULT, "it escorts the wave instead")
	assert_ne(bots[0].mode, MatchBot.CAPTURE)


# --- defending an own pillbox ----------------------------------------------------------------------------------------------

func test_an_own_pillbox_under_attack_calls_a_defender() -> void:
	var r := _bots()
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	_park(m)
	SimTestUtil.place(m, 0, Vector2(-30, -6), 90.0)
	SimTestUtil.place(m, 1, Vector2(-100, 30), 270.0)   # an enemy tank 43 m from the pillbox, 76 m from the bot (out of its fight radius)
	_think(m, bots[0], 4)
	var gate := _unit(m, "front_w_lane0")
	gate.hp -= 100
	_think(m, bots[0], 8)
	assert_eq(bots[0].mode, MatchBot.DEFEND, "defends")
	assert_lt(bots[0].goal.distance_to(gate.pos), 30.0, "the goal is behind the pillbox")
	assert_lt(bots[0].goal.x, gate.pos.x, "on the HQ side of it")


func test_no_defence_without_an_enemy_tank_near() -> void:
	var r := _bots()
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	_park(m)
	SimTestUtil.place(m, 0, Vector2(-30, -6), 90.0)
	_think(m, bots[0], 4)
	_unit(m, "front_w_lane0").hp -= 100   # only wave fire, no enemy tank in view
	_think(m, bots[0], 8)
	assert_ne(bots[0].mode, MatchBot.DEFEND)


# --- the group siege ([GateSiege]) -------------------------------------------------------------------------------------------

## One tick of every bot in [param bots] (their commands are dropped: the tanks stay where the test put them) [param ticks] times. The spawn visit
## each bot starts with is cleared first (a bot on a shop visit is busy and no member).
func _run_bots(m: Match, bots: Array[MatchBot], ticks: int, busy: Array[int] = []) -> void:
	for b in bots:
		b.command_for_tick(m)
	for b in bots:
		b._visit_on = busy.has(b.seat_id)
	for i in ticks:
		for b in bots:
			b.command_for_tick(m)
			b._visit_on = busy.has(b.seat_id)
		m.step({})


## The 2v2 match with the two team 0 tanks (seats 0 and 2) at [param a] / [param b] and the team 1 tanks parked.
func _group(a: Vector2, b: Vector2, db: DataDB = null) -> Dictionary:
	var r := _bots(db)
	var m: Match = r["m"]
	_park(m)
	SimTestUtil.place(m, 0, a, 90.0)
	SimTestUtil.place(m, 2, b, 90.0)
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	return {"m": m, "bots": bots, "siege": GateSiege.of(m.state)}


func test_two_bots_that_hurt_form_a_group_and_gather_at_the_staging_point() -> void:
	var r := _group(Vector2(-100, 0), Vector2(-110, 8))
	var m: Match = r["m"]
	var bots: Array[MatchBot] = r["bots"]
	var siege: GateSiege = r["siege"]
	_run_bots(m, bots, 36)
	assert_eq(siege.phase(0), GateSiege.GATHER, "a group of two forms")
	assert_eq(siege.target(m.state, 0).objective_id, "front_e_lane0", "a lane pillbox first (no wave anywhere: the lowest id)")
	assert_eq(siege.members(0), [0, 2] as Array[int])
	assert_lt(siege.stage(0).distance_to(LANE0_GATE), 80.0)
	assert_gt(siege.stage(0).distance_to(LANE0_GATE), 69.0, "the staging point is out of the pillbox's 50 m range")
	assert_eq(bots[0].mode, MatchBot.GATHER)
	assert_eq(bots[2].mode, MatchBot.GATHER)
	assert_lt(bots[0].goal.distance_to(siege.stage(0)), 24.0, "the goal is the staging point (spread by the lateral offset)")
	assert_eq(siege.phase(1), GateSiege.NONE, "the other team has no group")


func test_the_gather_ends_when_everyone_has_arrived() -> void:
	var r := _group(Vector2(24, 0), Vector2(26, 6))   # at the staging point (25, 0) already
	var m: Match = r["m"]
	var bots: Array[MatchBot] = r["bots"]
	var siege: GateSiege = r["siege"]
	_run_bots(m, bots, 36)
	assert_eq(siege.phase(0), GateSiege.ATTACK, "all at the point: attack at once")
	assert_eq(bots[0].mode, MatchBot.ASSAULT)
	assert_lt(bots[0].goal.distance_to(LANE0_GATE), 45.0)
	assert_lte(bots[0].goal.distance_to(LANE0_GATE), bots[0].duel.fire_range() - 3.0, "the stand-off place is inside the bot's own gun range")


func test_the_gather_attacks_at_the_limit_with_enough_at_the_point_and_gives_up_without() -> void:
	var r := _group(Vector2(-100, 0), Vector2(-110, 8))   # both far from the staging point
	var m: Match = r["m"]
	var bots: Array[MatchBot] = r["bots"]
	var siege: GateSiege = r["siege"]
	_run_bots(m, bots, 300)   # 10 s
	assert_eq(siege.phase(0), GateSiege.GATHER)
	_run_bots(m, bots, 360)   # 22 s: past gate_gather_s, but nobody is at the point
	assert_eq(siege.phase(0), GateSiege.GATHER, "no attack without the minimum at the point")
	_run_bots(m, bots, 660)   # 44 s: past twice the limit
	assert_eq(siege.counts(0)["gather_aborts"], 1, "given up once")
	assert_eq(siege.counts(0)["attacks"], 0)


func test_the_gather_attacks_at_the_limit_when_the_minimum_is_there_and_one_is_late() -> void:
	var setup := MatchSeats.make_setup(_db, "lanes_01", 3, ["germany", "allies"])
	var m := Match.new(_db, setup, 1)
	for u in m.state.units:
		u.reload_left_s = 1.0e9
	m.state.match_rules.waves_on = false
	_park(m)
	SimTestUtil.place(m, 0, Vector2(24, 0), 90.0)
	SimTestUtil.place(m, 2, Vector2(26, 6), 90.0)
	SimTestUtil.place(m, 4, Vector2(-120, 0), 90.0)   # in range of the point, 145 m away
	var bots: Array[MatchBot] = []
	for seat in m.state.tanks.size():
		bots.append(MatchBot.new(_db, m, seat, "normal"))
	var siege := GateSiege.of(m.state)
	_run_bots(m, bots, 200)   # 6.7 s
	assert_eq(siege.phase(0), GateSiege.GATHER, "waits for the third while it is early")
	_run_bots(m, bots, 480)   # 22.7 s
	assert_eq(siege.phase(0), GateSiege.ATTACK, "attacks at the limit with the two that are there")
	assert_eq(siege.counts(0)["gather_timeouts"], 1)


func test_the_group_prefers_the_lane_whose_own_wave_is_furthest_forward() -> void:
	var r := _group(Vector2(-100, 0), Vector2(-110, 8))
	var m: Match = r["m"]
	var bots: Array[MatchBot] = r["bots"]
	var siege: GateSiege = r["siege"]
	var car := EconomyTestUtil.add_unit(m, "sdkfz222", 0, Vector2(60, 90))   # an own wave vehicle on lane 1
	car.lane = 1
	car.path_s = 330.0
	_run_bots(m, bots, 36)
	assert_eq(siege.target(m.state, 0).objective_id, "front_e_lane1", "the pillbox of the lane with the wave ahead")
	assert_eq(siege.stage_lane(0), 1)


func test_a_wave_in_front_is_no_condition_of_the_group_siege() -> void:
	var r := _group(Vector2(-100, 0), Vector2(-110, 8))
	var m: Match = r["m"]
	m.state.match_rules.waves_on = true   # a wave is due but none is released yet: no front on any lane
	var bots: Array[MatchBot] = r["bots"]
	_run_bots(m, bots, 36)
	assert_eq(GateSiege.of(m.state).phase(0), GateSiege.GATHER)


func test_the_plan_moves_on_when_the_pillbox_dies_and_ends_when_the_depot_unlocks() -> void:
	var r := _group(Vector2(24, 0), Vector2(26, 6))
	var m: Match = r["m"]
	var bots: Array[MatchBot] = r["bots"]
	var siege: GateSiege = r["siege"]
	_run_bots(m, bots, 36)
	assert_eq(siege.target(m.state, 0).objective_id, "front_e_lane0")
	_kill(m, "front_e_lane0")
	_run_bots(m, bots, 36)
	assert_eq(siege.phase(0), GateSiege.ATTACK, "the next pillbox, no new gather")
	assert_eq(siege.target(m.state, 0).objective_id, "front_e_lane1")
	_kill(m, "front_e_lane1")
	_run_bots(m, bots, 36)
	assert_eq(siege.target(m.state, 0).objective_id, "front_e_inner", "the inner pillbox last")
	_kill(m, "front_e_inner")
	_run_bots(m, bots, 36)
	assert_eq(siege.phase(0), GateSiege.NONE, "no pillbox left: the depot is unlocked, the plan is over")
	assert_false(m.state.depot("depot_e").locked)
	assert_eq(bots[0].mode, MatchBot.CAPTURE, "and the depot is the objective")


func test_the_plan_ends_when_the_group_falls_below_the_minimum() -> void:
	var r := _group(Vector2(-100, 0), Vector2(-110, 8))
	var m: Match = r["m"]
	var bots: Array[MatchBot] = r["bots"]
	var siege: GateSiege = r["siege"]
	_run_bots(m, bots, 36)
	assert_eq(siege.phase(0), GateSiege.GATHER)
	m.state.tanks[2].alive = false
	_run_bots(m, bots, 36)
	assert_eq(siege.phase(0), GateSiege.NONE, "one tank is no group")
	assert_ne(bots[0].mode, MatchBot.GATHER)


func test_a_busy_bot_is_no_member_and_a_seat_without_a_bot_never_is() -> void:
	var r := _group(Vector2(-100, 0), Vector2(-110, 8))
	var m: Match = r["m"]
	var bots: Array[MatchBot] = r["bots"]
	var siege: GateSiege = r["siege"]
	_run_bots(m, bots, 36, [2])   # seat 2 is on a shop visit
	assert_eq(siege.phase(0), GateSiege.NONE, "a group of one")
	_run_bots(m, bots, 36)   # fit again
	assert_eq(siege.phase(0), GateSiege.GATHER, "it joins when it is fit")
	var setup := MatchSeats.make_setup(_db, "lanes_01", 2, ["germany", "allies"])
	var m2 := Match.new(_db, setup, 1)
	for u in m2.state.units:
		u.reload_left_s = 1.0e9
	m2.state.match_rules.waves_on = false
	_park(m2)
	SimTestUtil.place(m2, 0, Vector2(-100, 0), 90.0)
	SimTestUtil.place(m2, 2, Vector2(-110, 8), 90.0)
	var only: Array[MatchBot] = [MatchBot.new(_db, m2, 0, "normal")]   # seat 2 is a human: no bot, not registered
	_run_bots(m2, only, 36)
	assert_eq(GateSiege.of(m2.state).phase(0), GateSiege.NONE, "a human seat does not make a group")


func test_a_chip_only_gun_makes_no_group() -> void:
	var db := EconomyTestUtil.snapshot_edited_db(func(files: Dictionary) -> void:
		_add_front_line(files)
		files["units/front_pillbox.json"]["armour"] = {"front": 400, "side": 400, "rear": 400, "roof": 400})
	var r := _group(Vector2(-100, 0), Vector2(-110, 8), db)
	_run_bots(r["m"], r["bots"], 36)
	assert_eq((r["siege"] as GateSiege).phase(0), GateSiege.NONE, "no gun hurts the pillbox")


func test_while_sieging_the_pillbox_is_the_target_unless_a_wave_vehicle_is_close() -> void:
	var r := _group(Vector2(24, 0), Vector2(26, 6))   # at the staging point: the attack starts at once
	var m: Match = r["m"]
	var bots: Array[MatchBot] = r["bots"]
	var siege: GateSiege = r["siege"]
	_run_bots(m, bots, 36)
	SimTestUtil.place(m, 0, Vector2(65, -8), 90.0)   # then at the stand-off place, about 30 m from the lane pillbox
	SimTestUtil.place(m, 2, Vector2(60, 2), 90.0)
	var car := EconomyTestUtil.add_unit(m, "m8_greyhound", 1, Vector2(75, 28))   # an enemy armed car, 38 m from the bot, not a threat
	car.reload_left_s = 1.0e9
	for i in 36:   # the wave brain walks the car: it is put back every tick
		car.pos = Vector2(75, 28)
		_run_bots(m, bots, 1)
	assert_eq(siege.phase(0), GateSiege.ATTACK)
	assert_eq(bots[0].unit_gun.target_id, _unit(m, "front_e_lane0").id, "the pillbox, not the car the priority table would take first")
	for i in 20:
		car.pos = Vector2(67, -16)   # 8 m from the bot: it threatens / blocks
		_run_bots(m, bots, 1)
	assert_eq(bots[0].unit_gun.target_id, car.id, "a close armed wave vehicle first")


func test_without_a_siege_the_priority_table_decides() -> void:
	var r := _group(Vector2(-100, 0), Vector2(-110, 8))
	var m: Match = r["m"]
	var bots: Array[MatchBot] = r["bots"]
	SimTestUtil.place(m, 0, Vector2(65, -8), 90.0)
	var car := EconomyTestUtil.add_unit(m, "m8_greyhound", 1, Vector2(75, 28))
	car.reload_left_s = 1.0e9
	m.state.tanks[2].alive = false   # no group
	_run_bots(m, bots, 36)
	assert_eq(GateSiege.of(m.state).phase(0), GateSiege.NONE)
	assert_eq(bots[0].unit_gun.target_id, car.id, "the armoured car ranks before a bunker")


# --- data -------------------------------------------------------------------------------------------------------------------

func test_validator_wants_the_gate_keys_together() -> void:
	var r := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		_add_front_line(files)
		(files["ai/match.json"]["brain"] as Dictionary).erase("gate_defend_range_m"))
	assert_gt((r["errors"] as PackedStringArray).size(), 0, "four of five keys are refused")
	assert_true(" ".join(r["errors"] as PackedStringArray).contains("front-line keys"), str(r["errors"]))
	var none := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		_strip_view(files)
		for k: String in GATE_KEYS:
			(files["ai/match.json"]["brain"] as Dictionary).erase(k))
	assert_eq(none["errors"], PackedStringArray(), "none of them is valid (the frozen snapshot has none)")
	var bad := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		_add_front_line(files)
		files["ai/match.json"]["brain"]["gate_defend_range_m"] = 0)
	assert_true(" ".join(bad["errors"] as PackedStringArray).contains("gate_defend_range_m"), "a range must be positive: " + str(bad["errors"]))


# --- determinism -----------------------------------------------------------------------------------------------------------

func test_a_short_bot_match_on_the_front_line_is_deterministic() -> void:
	var hashes: Array[int] = []
	var logs: Array[String] = []
	for i in 2:
		var r := _bots(null, true, 7)
		var m: Match = r["m"]
		var bots: Array[MatchBot] = []
		bots.assign(r["bots"])
		for u in m.state.units:
			u.reload_left_s = 0.0   # structures fire: the pillboxes play
		for t in 900:
			var cmds := {}
			for b in bots:
				cmds[b.seat_id] = b.command_for_tick(m)
			m.step(cmds)
		hashes.append(m.state_hash())
		var parts := PackedStringArray()
		for e in m.event_log:
			parts.append(JSON.stringify(e.to_dict()))
		logs.append("\n".join(parts))
	assert_eq(hashes[0], hashes[1], "same seed: same hash")
	assert_eq(logs[0], logs[1], "same seed: same event log")
	assert_true(logs[0].contains("depot_lock"), "the front line is live in the match")

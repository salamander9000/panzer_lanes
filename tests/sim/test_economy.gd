extends GutTest
## Match economy, the gold half (ADR 0036; sim/economy/economy.gd): start state, wave gold split, bounty and assists, depot pay,
## passive growth, survival over respawn, crew XP hooks, determinism. Rule tests on the frozen data snapshot (EconomyTestUtil.SNAPSHOT:
## its gold numbers are the literals below, e.g. start gold 250, armoured car 105, bunker 525, bounty 220 + 0.22 x worth, free tank worth 600;
## `data/` can be retuned without touching this file), map lanes_01; team 0 = Germany (pz2), team 1 = Allies (stuart).

var _db: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.snapshot_db()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _match(seats: Array = [[0, "pz2"], [1, "stuart"]], crew_xp: bool = false) -> Match:
	return EconomyTestUtil.new_match(_db, seats, 1, crew_xp)


## Destroys unit [param u] by tank [param killer] (-1: by another unit) and pays what the shell phase would; returns the events.
func _kill_unit(m: Match, u: UnitState, killer: int) -> Array[SimEvent]:
	var events: Array[SimEvent] = []
	Units.destroy(m.state, u, killer, -1 if killer >= 0 else 99, u.pos, events)
	Economy.after_shell_phase(m.state, events, 0)
	return events


func _kill_tank(m: Match, victim: int, by: int, by_unit: int = -1) -> Array[SimEvent]:
	var v := m.state.tanks[victim]
	v.alive = false
	var events: Array[SimEvent] = [SimEvent.new(m.state.tick, &"tank_destroyed", {"tank": victim, "by": by,
			"point": SimEvent.vec(v.pos)})]
	if by_unit >= 0:
		events[0].data["by_unit"] = by_unit
	Economy.after_shell_phase(m.state, events, 0)
	return events


func _golds(events: Array[SimEvent], reason: String) -> Dictionary:
	var out: Dictionary = {}
	for e in EconomyTestUtil.of(events, &"gold"):
		if e.data["reason"] == reason:
			out[int(e.data["tank"])] = int(e.data["amount"])
	return out


# --- start state ---------------------------------------------------------------------------------------------------

func test_start_gold_and_the_seat_tank_is_owned() -> void:
	var m := _match()
	for t in m.state.tanks:
		assert_not_null(t.econ)
		assert_eq(t.econ.gold, 250)
		assert_eq(t.econ.slot_item.size(), 6)
		assert_true(t.econ.owns_family(t.tank_id))
	var fam := m.state.tanks[0].econ.family("pz2")
	assert_true(fam.has_config("gun_20"))
	assert_true(fam.has_gun("gun_20", "kwk38_l55_20"))
	assert_eq(fam.last["configuration"], "gun_20")


func test_a_setup_loadout_is_owned_at_tick_0() -> void:
	var m := _match([[0, "pz4g", {"configuration": "long_75", "hull": "hull_2", "ammo": "apcr"}], [1, "stuart"]])
	var fam := m.state.tanks[0].econ.family("pz4g")
	assert_true(fam.has_config("short_75") and fam.has_config("long_75"), "the stock configuration comes with the family")
	assert_true(fam.has_gun("long_75", "kwk40_l48"))
	assert_eq(fam.hull_step, 1, "hull_2 is set up: steps 1 and 2 are owned")
	assert_true(fam.has_round("long_75", "kwk40_l48", "apcr"), "the set-up round is owned")
	assert_eq(fam.fees_paid, 0, "set up, not bought: no fees")


func test_duel_mode_has_no_economy() -> void:
	var m := SimTestUtil.new_match()
	assert_null(m.state.economy)
	for t in m.state.tanks:
		assert_null(t.econ)
	m.step({0: EconomyTestUtil.shop_cmd("buy_item", "", "repair_kit")})
	assert_eq(m.state.tanks[0].def.id, "t_med", "a shop command does nothing outside match mode")


func test_a_match_without_economy_files_runs_with_none() -> void:
	var db := EconomyTestUtil.snapshot_edited_db(func(files: Dictionary) -> void:
		files.erase("economy.json")
		files.erase("items.json")
		(files["ai/builds.json"]["shop"] as Dictionary).erase("stat_items"))   # the bots' item lists name items
	var m := EconomyTestUtil.new_match(db)
	assert_null(m.state.economy)
	assert_null(m.state.tanks[0].econ)
	EconomyTestUtil.run(m, 5)


# --- wave gold -----------------------------------------------------------------------------------------------------

func test_wave_gold_is_split_among_the_living_allied_tanks_in_range_rounded_down() -> void:
	var m := _match()
	EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(0, -20))
	EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(0, 20))
	for t in m.state.tanks:
		t.pos = Vector2(0, 0) if t.team == 0 else Vector2(200, 0)
	var u := EconomyTestUtil.add_unit(m, "m8_greyhound", 1, Vector2(10, 0))   # armoured car: 105
	var events := _kill_unit(m, u, 0)
	assert_eq(_golds(events, "wave"), {0: 35, 2: 35, 3: 35})
	assert_eq(m.state.tanks[0].econ.gold, 285)
	var ht := EconomyTestUtil.add_unit(m, "m3_halftrack", 1, Vector2(10, 0))   # half-track: 70 / 3 = 23
	assert_eq(_golds(_kill_unit(m, ht, 0), "wave"), {0: 23, 2: 23, 3: 23}, "rounded down")
	assert_eq(m.state.tanks[1].econ.gold, 250, "the enemy tank is not paid")


func test_wave_gold_radius_edge_and_nobody_near() -> void:
	var m := _match()
	m.state.tanks[0].pos = Vector2(0, 0)
	m.state.tanks[1].pos = Vector2(250, 100)
	var radius := float(_db.economy()["wave_share_radius_m"])   # 60 m (ADR 0045)
	var u := EconomyTestUtil.add_unit(m, "m8_greyhound", 1, Vector2(radius, 0))   # exactly at the radius
	assert_eq(_golds(_kill_unit(m, u, 0), "wave"), {0: 105}, "exactly at the radius is in")
	var far := EconomyTestUtil.add_unit(m, "m8_greyhound", 1, Vector2(radius + 0.01, 0))
	var events := _kill_unit(m, far, -1)
	assert_eq(_golds(events, "wave"), {}, "just outside: nobody paid")
	assert_eq(m.state.tanks[0].econ.gold, 355)


func test_wave_gold_skips_dead_tanks_and_pays_without_a_last_hit() -> void:
	var m := _match([[0, "pz2"], [1, "stuart"]])
	var buddy := EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(5, 0))
	m.state.tanks[0].pos = Vector2(0, 0)
	m.state.tanks[1].pos = Vector2(0, 10)
	buddy.alive = false
	var u := EconomyTestUtil.add_unit(m, "sdkfz222", 0, Vector2(0, 0))   # a German unit: the allied tank is paid
	var events := _kill_unit(m, u, 1)
	assert_eq(_golds(events, "wave"), {1: 105}, "the killer is the only one near")
	var u2 := EconomyTestUtil.add_unit(m, "m3_halftrack", 1, Vector2(10, 0))
	assert_eq(_golds(_kill_unit(m, u2, -1), "wave"), {0: 70}, "killed by a unit, still paid to whoever is near; the dead buddy is not")


func test_wave_gold_by_kind_hq_pays_nothing_and_a_structure_pays() -> void:
	var m := _match()
	m.state.tanks[0].pos = Vector2(260, 0)
	var hq := m.state.hq_of(1)
	var bunker: UnitState = null
	for u in m.state.units:
		if u.team == 1 and u.def.kind == UnitDef.KIND_BUNKER:
			bunker = u
			break
	m.state.tanks[0].pos = bunker.pos
	assert_eq(_golds(_kill_unit(m, bunker, 0), "wave"), {0: 525}, "a bunker pays 525")
	m.state.tanks[0].pos = hq.pos
	assert_eq(_golds(_kill_unit(m, hq, 0), "wave"), {}, "the HQ pays 0")
	var truck := EconomyTestUtil.add_unit(m, "gmc_cckw", 1, hq.pos)
	assert_eq(_golds(_kill_unit(m, truck, 0), "wave"), {0: 140})


func test_wave_gold_through_a_real_kill() -> void:
	var m := _match([[0, "pz4g"], [1, "stuart"]])
	m.state.tanks[1].pos = Vector2(250, 100)
	SimTestUtil.place(m, 0, Vector2(-30, 0), 90.0)
	var truck := EconomyTestUtil.add_unit(m, "gmc_cckw", 1, Vector2(0, 0))
	truck.hp = 1
	var cmd := TankCommand.make(0.0, 0.0, Vector2(0, 0), true)
	var events: Array[SimEvent] = []
	for i in 120:
		events.append_array(m.step({0: cmd}))
		if not truck.alive:
			break
	assert_false(truck.alive, "the truck was shot")
	assert_eq(_golds(events, "wave"), {0: 140})
	assert_true(m.state.tanks[0].econ.gold >= 390, "start 250 + the truck's 140 (+ passive)")


# --- bounty and assists --------------------------------------------------------------------------------------------

func test_bounty_formula_is_base_plus_a_share_of_worth() -> void:
	var m := _match([[0, "pz4g"], [1, "stuart"]])
	var t := m.state.tanks[0]
	assert_eq(Economy.worth_of(m.state, t), 1500, "the tank price; a set-up loadout has no fees")
	assert_eq(Economy.bounty_of(m.state, t), 220 + 330, "base 220 + 0.22 x 1500")
	# worth = the price + the fees paid on the family: a long_75 gun line (fee 120) and hull_2 (fee 180) bought with tank XP
	t.econ.gold = 5000
	t.econ.family("pz4g").xp = 500.0
	m.step({0: EconomyTestUtil.shop_cmd("buy_upgrade", "configuration", "long_75")})
	m.step({0: EconomyTestUtil.shop_cmd("buy_upgrade", "hull", "hull_2")})
	assert_eq(t.econ.family("pz4g").fees_paid, 300)
	assert_eq(Economy.worth_of(m.state, t), 1800)
	assert_eq(Economy.bounty_of(m.state, t), 220 + 396)
	assert_eq(Economy.bounty_of(m.state, m.state.tanks[1]), 220 + 132, "a free starter counts free_tank_price 600")
	assert_eq(Economy.bounty_of(SimTestUtil.new_match().state, SimTestUtil.new_match().state.tanks[0]), 0, "no economy: 0")


func test_the_killer_gets_the_bounty_and_assists_split_half_of_it_within_the_window() -> void:
	var m := _match([[0, "pz2"], [1, "pz4g"]])   # victim worth 1500 -> bounty 550
	EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(0, 0))   # tank 2
	EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(0, 0))   # tank 3
	m.state.tick = 2000
	var victim := m.state.tanks[1]
	victim.econ.damagers = {0: 1990, 2: 2000 - 450, 3: 2000 - 451}   # tank 2 exactly at the window (15 s = 450 ticks), tank 3 one tick late
	var events := _kill_tank(m, 1, 0)
	assert_eq(_golds(events, "bounty"), {0: 550})
	assert_eq(_golds(events, "assist"), {2: 275}, "half of 550 for the one assistant inside the window; the killer is no assistant")
	var b := EconomyTestUtil.of(events, &"bounty")
	assert_eq(b.size(), 1)
	assert_eq(b[0].data["killer"], 0)
	assert_eq(b[0].data["victim"], 1)
	assert_eq(b[0].data["amount"], 550)
	assert_eq(b[0].data["assists"], [2])
	assert_true(victim.econ.damagers.is_empty(), "the record is cleared on the kill")


func test_two_assists_split_the_pool_rounded_down() -> void:
	var m := _match([[0, "pz2"], [1, "pz4g"]])
	EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(0, 0))
	EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(0, 0))
	m.state.tick = 1000
	m.state.tanks[1].econ.damagers = {2: 990, 3: 995}
	var events := _kill_tank(m, 1, 0)
	assert_eq(_golds(events, "assist"), {2: 137, 3: 137}, "floor(550 / 2 = 275) / 2")


func test_a_unit_kill_pays_only_the_assists() -> void:
	var m := _match([[0, "pz2"], [1, "pz4g"]])
	m.state.tick = 1000
	m.state.tanks[1].econ.damagers = {0: 990}
	var events := _kill_tank(m, 1, -1, 7)
	assert_eq(_golds(events, "bounty"), {}, "nobody gets the bounty")
	assert_eq(_golds(events, "assist"), {0: 275})
	var b := EconomyTestUtil.of(events, &"bounty")
	assert_eq(b[0].data["killer"], -1)
	assert_eq(b[0].data["amount"], 550)


func test_a_team_kill_pays_nothing() -> void:
	var m := _match([[0, "pz2"], [1, "stuart"]])
	var mate := EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(0, 0))
	m.state.tick = 1000
	mate.econ.damagers = {1: 990}
	var events := _kill_tank(m, mate.id, 0)
	assert_eq(EconomyTestUtil.of(events, &"gold").size(), 0)
	assert_eq(EconomyTestUtil.of(events, &"bounty").size(), 0)
	assert_true(mate.econ.damagers.is_empty())


func test_damage_enters_the_record_only_from_an_enemy_tank() -> void:
	var m := _match([[0, "pz2"], [1, "stuart"]])
	var mate := EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(0, 0))
	var events: Array[SimEvent] = []
	var victim := m.state.tanks[1]
	m.state.tick = 77
	Economy.on_hit(m.state, mate, victim, 20, events)
	assert_eq(victim.econ.damagers, {2: 77})
	Economy.on_hit(m.state, m.state.tanks[1], mate, 20, events)   # an enemy hits the mate: recorded there
	assert_eq(mate.econ.damagers, {1: 77})
	Economy.on_hit(m.state, mate, m.state.tanks[0], 20, events)   # friendly fire: not recorded
	assert_true(m.state.tanks[0].econ.damagers.is_empty())
	Economy.on_hit(m.state, mate, victim, 0, events)   # a bounce does nothing
	assert_eq(victim.econ.damagers, {2: 77})


func test_a_real_kill_pays_the_bounty_and_assist_end_to_end() -> void:
	var m := _match([[0, "pz4g"], [1, "stuart"]])
	var buddy := EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(-200, 100))
	SimTestUtil.place(m, 0, Vector2(-20, 0), 90.0)
	SimTestUtil.place(m, 1, Vector2(20, 0), 90.0)   # its rear faces the shooter (40 m: in range)
	m.state.tanks[1].hp = 1
	m.state.tick = 100
	m.state.tanks[1].econ.damagers = {buddy.id: 95}
	var cmd := TankCommand.make(0.0, 0.0, Vector2(20, 0), true)
	var events: Array[SimEvent] = []
	for i in 150:
		events.append_array(m.step({0: cmd}))
		if not m.state.tanks[1].alive:
			break
	assert_false(m.state.tanks[1].alive, "the stuart was destroyed")
	assert_eq(_golds(events, "bounty"), {0: 352})
	assert_eq(_golds(events, "assist"), {buddy.id: 176})
	assert_eq(EconomyTestUtil.of(events, &"bounty").size(), 1)


## Two tanks (a, b) shoot each other's rear on the same tick, both at 1 hp; tanks 2 / 3 (one per team) have damaged them. Returns
## the gold of every tank afterwards and the events. [param swap]: tank 0 stands where tank 1 would (the shell ids swap).
func _mutual_kill(swap: bool) -> Dictionary:
	var m := _match([[0, "pz2"], [1, "pz2"]])
	var helper_a := EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(-250, 100))
	var helper_b := EconomyTestUtil.add_tank(m, 1, "pz2", Vector2(250, 100))
	var north := Vector2(0, -15)   # 30 m apart: inside the 20 mm's 35 m (ADR 0045)
	var south := Vector2(0, 15)
	var first := m.state.tanks[0]
	var second := m.state.tanks[1]
	# hulls face away from each other, turrets at each other: rear hits
	SimTestUtil.place(m, 0, south if not swap else north, 180.0 if not swap else 0.0)
	SimTestUtil.place(m, 1, north if not swap else south, 0.0 if not swap else 180.0)
	first.turret_yaw = 0.0 if not swap else PI
	first.prev_turret_yaw = first.turret_yaw
	second.turret_yaw = PI if not swap else 0.0
	second.prev_turret_yaw = second.turret_yaw
	first.hp = 1
	second.hp = 1
	m.state.tick = 600
	first.econ.damagers = {helper_b.id: 595}
	second.econ.damagers = {helper_a.id: 595}
	var events := m.step({
		0: TankCommand.make(0.0, 0.0, second.pos, true),
		1: TankCommand.make(0.0, 0.0, first.pos, true),
	})
	for i in 25:
		events.append_array(m.step({}))
	return {"events": events, "gold": m.state.tanks.map(func(t: TankState) -> int: return t.econ.gold)}


func test_a_same_tick_mutual_kill_pays_both_bounties_and_assists_whatever_the_shell_order() -> void:
	var a := _mutual_kill(false)
	var events: Array[SimEvent] = a["events"]
	assert_eq(EconomyTestUtil.of(events, &"tank_destroyed").size(), 2, "both tanks died")
	var bounty := EconomyTestUtil.of(events, &"bounty")
	assert_eq(bounty.size(), 2)
	assert_eq(_golds(events, "bounty"), {0: 352, 1: 352}, "each killer gets the other's bounty (a free pz2: 220 + 0.22 x 600)")
	assert_eq(_golds(events, "assist"), {2: 176, 3: 176}, "and each victim's assistant half of it")
	var swapped := _mutual_kill(true)
	var events_b: Array[SimEvent] = swapped["events"]
	assert_eq(_golds(events_b, "bounty"), {0: 352, 1: 352})
	assert_eq(_golds(events_b, "assist"), {2: 176, 3: 176})
	assert_eq(a["gold"], swapped["gold"], "the payout does not depend on which shell was applied first")
	assert_eq(a["gold"][0], a["gold"][1], "the two sides end equal")


## Both tank_destroyed events of one shell phase, in [param order], paid with the damage records set: the gold of every tank.
func _mutual_events(order: Array) -> Array:
	var m := _match([[0, "pz4g"], [1, "pz2"]])
	EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(0, 0))   # tank 2 assists against tank 1
	EconomyTestUtil.add_tank(m, 1, "pz2", Vector2(0, 0))   # tank 3 assists against tank 0
	m.state.tick = 1000
	m.state.tanks[0].econ.damagers = {1: 999, 3: 990}
	m.state.tanks[1].econ.damagers = {0: 999, 2: 990}
	var events: Array[SimEvent] = []
	for victim: int in order:
		m.state.tanks[victim].alive = false
		events.append(SimEvent.new(1000, &"tank_destroyed", {"tank": victim, "by": 1 - victim, "point": [0.0, 0.0]}))
	Economy.after_shell_phase(m.state, events, 0)
	return m.state.tanks.map(func(t: TankState) -> int: return t.econ.gold)


func test_the_bounties_of_two_kills_in_one_phase_do_not_depend_on_the_event_order() -> void:
	var one := _mutual_events([0, 1])
	var two := _mutual_events([1, 0])
	assert_eq(one, two)
	# tank 1 (pz2, free): bounty 352 to tank 0, assist 176 to tank 2; tank 0 (pz4g, 1500): 550 to tank 1, 275 to tank 3
	assert_eq(one, [250 + 352, 250 + 550, 250 + 176, 250 + 275])


# --- depots and passive income -------------------------------------------------------------------------------------

func test_depots_pay_every_depot_tick_to_every_tank_of_the_owner_dead_ones_too() -> void:
	var m := _match()
	m.state.tanks[1].alive = false
	m.state.tanks[1].respawn_tick = 1000000
	m.state.tick = 299
	var events := EconomyTestUtil.run(m, 2)   # ticks 299 and 300: depot pay at tick 300 (10 s)
	var depot := _golds(events, "depot")
	assert_eq(depot.size(), 2, "both tanks (each owns its own depot)")
	assert_eq(depot[0], 10)
	assert_eq(depot[1], 10, "a dead tank is paid too")
	assert_eq(EconomyTestUtil.of(events, &"gold").size(), 2, "no event for the passive income")
	# the second depot changes owner: its new owner is paid for it as well
	m.state.depots[1].owner = 0
	m.state.tick = 599
	events = EconomyTestUtil.run(m, 2)
	var by_tank := {0: 0, 1: 0}
	for e in EconomyTestUtil.of(events, &"gold"):
		by_tank[int(e.data["tank"])] += int(e.data["amount"])
	assert_eq(by_tank, {0: 20, 1: 0}, "team 0 now holds both depots")


func test_passive_income_grows_in_steps_and_is_capped() -> void:
	# the snapshot's passive income is flat (1 per second); the growth rule is pinned with its own numbers
	var db := EconomyTestUtil.snapshot_edited_db(func(files: Dictionary) -> void:
		(files["economy.json"] as Dictionary)["passive"] = {"tick_s": 1, "base": 2, "add": 1, "add_every_s": 300, "max": 4})
	var m := EconomyTestUtil.new_match(db)
	var r := m.state.economy
	assert_eq(r.passive_amount(0), 2)
	assert_eq(r.passive_amount(300 * 30 - 1), 2)
	assert_eq(r.passive_amount(300 * 30), 3, "+1 after 5 minutes")
	assert_eq(r.passive_amount(600 * 30), 4)
	assert_eq(r.passive_amount(900 * 30), 4, "capped at max")
	assert_eq(Economy.passive_amount(m.state), 2)
	# paid silently every second, never at tick 0
	var t0 := m.state.tanks[0]
	var gold_events := EconomyTestUtil.of(EconomyTestUtil.run(m, 30), &"gold")
	assert_eq(t0.econ.gold, 250, "ticks 0..29: nothing yet")
	assert_eq(gold_events.size(), 0)
	EconomyTestUtil.run(m, 1)
	assert_eq(t0.econ.gold, 252, "the first payment at tick 30")
	var events: Array[SimEvent] = []
	m.state.tick = 300 * 30 - 30
	Economy.step_income(m.state, events)
	assert_eq(t0.econ.gold, 254, "still 2 at minute 4:59")
	m.state.tick = 300 * 30
	Economy.step_income(m.state, events)
	assert_eq(t0.econ.gold, 254 + 3 + 10, "3 from minute 5 (+ the depot pay that lands on the same tick)")


func test_owned_items_and_upgrades_survive_death_and_respawn() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	t.econ.gold = 1000
	t.econ.family("pz2").xp = 100.0
	EconomyTestUtil.step_cmd(m, 0, EconomyTestUtil.shop_cmd("buy_item", "", "repair_kit"))
	EconomyTestUtil.step_cmd(m, 0, EconomyTestUtil.shop_cmd("buy_upgrade", "configuration", "gun_37"))
	EconomyTestUtil.step_cmd(m, 0, EconomyTestUtil.shop_cmd("buy_upgrade", "hull", "hull_2"))
	var gold := t.econ.gold
	var xp := t.econ.family("pz2").xp
	assert_eq(t.econ.slot_item[0], "repair_kit")
	assert_eq(t.def.loadout["hull"], "hull_2")
	t.hp = 0
	t.alive = false
	t.respawn_tick = m.state.tick + 5
	var events := EconomyTestUtil.run(m, 8)
	assert_eq(EconomyTestUtil.of(events, &"respawn").size(), 1, "it respawned")
	assert_true(t.alive)
	assert_true(t.econ.gold >= gold, "gold kept (and only grows)")
	assert_eq(t.econ.slot_item[0], "repair_kit")
	assert_true(t.econ.family("pz2").has_config("gun_37"))
	assert_eq(t.econ.family("pz2").hull_step, 1, "the hull step is kept")
	assert_true(t.econ.family("pz2").xp >= xp, "tank XP kept")
	assert_eq(t.def.loadout["configuration"], "gun_37", "the loadout stays too")
	assert_eq(t.def.loadout["hull"], "hull_2")


# --- clock queries -------------------------------------------------------------------------------------------------


# --- crew XP -------------------------------------------------------------------------------------------------------

func test_the_killer_of_a_wave_unit_gets_wave_kill_xp() -> void:
	var m := _match([[0, "pz2"], [1, "stuart"]])
	var u := EconomyTestUtil.add_unit(m, "m3_halftrack", 1, Vector2(0, 0))
	var events := _kill_unit(m, u, 0)
	var xp := EconomyTestUtil.of(events, &"crew_xp")
	assert_eq(xp.size(), 1)
	assert_eq(xp[0].data["tank"], 0)
	assert_eq(xp[0].data["reason"], "wave_kill")
	assert_eq(xp[0].data["amount"], 5.0)
	var u3 := EconomyTestUtil.add_unit(m, "m3_halftrack", 1, Vector2(0, 0))
	assert_eq(EconomyTestUtil.of(_kill_unit(m, u3, -1), &"crew_xp").size(), 0, "a unit kill by a unit: nobody")


func test_capturing_tanks_in_the_ring_get_depot_capture_xp() -> void:
	var m := _match([[0, "pz2"], [1, "stuart"]], true)
	var buddy := EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(0, 0))
	var depot := m.state.depot("depot_e")
	SimTestUtil.place(m, 0, depot.pos + Vector2(5, 0), 90.0)
	SimTestUtil.place(m, 1, Vector2(250, 100), 0.0)
	SimTestUtil.place(m, buddy.id, depot.pos + Vector2(-5, 3), 90.0)
	depot.progress = 0.99999
	var events := EconomyTestUtil.run(m, 20)
	var captured := EconomyTestUtil.of(events, &"captured")
	assert_eq(captured.size(), 1, "the depot flipped")
	var who: Array = []
	for e in EconomyTestUtil.of(events, &"crew_xp"):
		if e.data["reason"] == "depot_capture":
			who.append(int(e.data["tank"]))
			assert_eq(e.data["amount"], 40.0)
	assert_eq(who, [0, buddy.id], "both tanks in the ring, in id order; the tank outside gets none")


func test_a_match_always_earns_crew_xp_and_a_duel_keeps_its_setup_flag() -> void:
	var m := _match([[0, "pz2"], [1, "stuart"]], false)   # the setup's crew_xp is off
	assert_true(m.state.crew_xp, "match_rules switches crew XP on")
	var plain := SimTestUtil.new_match()
	assert_false(plain.state.crew_xp, "a duel without crew_xp: off")
	var s := MatchSetup.new()
	s.map_id = "duel_arena"
	s.start = "headon"
	s.crew_xp = true
	s.add_seat(0, "pz4h")
	s.add_seat(1, "m4_75")
	assert_true(Match.new(_db, s, 1).state.crew_xp, "a duel with crew_xp: on")
	s.crew_xp = false
	assert_false(Match.new(_db, s, 1).state.crew_xp)


# --- determinism ---------------------------------------------------------------------------------------------------

func _scripted(seed: int) -> Dictionary:
	var m := EconomyTestUtil.new_match(_db, [[0, "pz2"], [1, "stuart"]], seed, true)
	m.state.tanks[1].econ.family("stuart").xp = 100.0   # the twin_50 upgrade at tick 40 is bought with XP
	var script: Dictionary = {
		10: [0, EconomyTestUtil.shop_cmd("buy_item", "", "repair_kit")],
		40: [1, EconomyTestUtil.shop_cmd("buy_upgrade", "configuration", "twin_50")],
		700: [0, EconomyTestUtil.shop_cmd("buy_item", "", "repair_kit")],
		2000: [0, EconomyTestUtil.item_cmd(0)],
	}
	for i in 2700:
		var cmds: Dictionary = {}
		if script.has(i):
			cmds[script[i][0]] = script[i][1]
		# both tanks drive to the middle and shoot at each other, so the rng, damage and economy all get used
		for id in 2:
			var c: TankCommand = cmds.get(id, TankCommand.new())
			c.throttle = 1.0 if m.state.tanks[id].pos.distance_to(Vector2.ZERO) > 60.0 else 0.0
			c.aim_point = m.state.tanks[1 - id].pos
			c.fire = true
			cmds[id] = c
		if i == 0:
			SimTestUtil.place(m, 0, Vector2(-245, 0), 90.0)
			SimTestUtil.place(m, 1, Vector2(245, 0), 270.0)
		m.step(cmds)
		if m.state.winner >= 0:
			break
	return {"hash": m.state_hash(), "log": m.event_log.size(), "gold": [m.state.tanks[0].econ.gold, m.state.tanks[1].econ.gold]}


func test_a_match_with_shop_commands_is_deterministic() -> void:
	var a := _scripted(7)
	var b := _scripted(7)
	assert_eq(a, b, "same data + seed + commands: same hash, log length and gold")
	var c := _scripted(8)
	assert_ne(a["hash"], c["hash"], "another seed differs")

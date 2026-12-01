extends GutTest
## Match economy, the gold half (ADR 0035; sim/economy/economy.gd): start state, wave gold split, bounty and assists, depot pay,
## passive growth, survival over respawn, crew XP hooks, determinism. Real data on lanes_01; team 0 = Germany (pz2), team 1 = Allies (stuart).

var _db: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.load_db()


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
		assert_eq(t.econ.slot_item.size(), 4)
		assert_true(t.econ.owns_family(t.tank_id))
	var fam := m.state.tanks[0].econ.family("pz2")
	assert_true(fam.has_config("gun_20"))
	assert_true(fam.has_gun("gun_20", "kwk38_l55_20"))
	assert_eq(fam.last["configuration"], "gun_20")


func test_a_setup_loadout_is_owned_at_tick_0() -> void:
	var m := _match([[0, "pz4g", {"configuration": "long_75", "kit": "pz4_schuerzen", "engine": "pz4_hl120_tune"}], [1, "stuart"]])
	var fam := m.state.tanks[0].econ.family("pz4g")
	assert_true(fam.has_config("short_75") and fam.has_config("long_75"), "the stock configuration comes with the family")
	assert_true(fam.has_kit("pz4_schuerzen") and fam.has_engine("pz4_hl120_tune"))
	assert_true(fam.has_gun("long_75", "kwk40_l48"))


func test_duel_mode_has_no_economy() -> void:
	var m := SimTestUtil.new_match()
	assert_null(m.state.economy)
	for t in m.state.tanks:
		assert_null(t.econ)
	m.step({0: EconomyTestUtil.shop_cmd("buy_item", "", "repair_kit")})
	assert_eq(m.state.tanks[0].def.id, "t_med", "a shop command does nothing outside match mode")


func test_a_match_without_economy_files_runs_with_none() -> void:
	var db := EconomyTestUtil.edited_db(func(files: Dictionary) -> void:
		files.erase("economy.json")
		files.erase("items.json"))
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
	var u := EconomyTestUtil.add_unit(m, "m8_greyhound", 1, Vector2(10, 0))   # armoured car: 30
	var events := _kill_unit(m, u, 0)
	assert_eq(_golds(events, "wave"), {0: 10, 2: 10, 3: 10})
	assert_eq(m.state.tanks[0].econ.gold, 260)
	var ht := EconomyTestUtil.add_unit(m, "m3_halftrack", 1, Vector2(10, 0))   # half-track: 20 / 3 = 6
	assert_eq(_golds(_kill_unit(m, ht, 0), "wave"), {0: 6, 2: 6, 3: 6}, "rounded down")
	assert_eq(m.state.tanks[1].econ.gold, 250, "the enemy tank is not paid")


func test_wave_gold_radius_edge_and_nobody_near() -> void:
	var m := _match()
	m.state.tanks[0].pos = Vector2(0, 0)
	m.state.tanks[1].pos = Vector2(250, 100)
	var u := EconomyTestUtil.add_unit(m, "m8_greyhound", 1, Vector2(120, 0))   # exactly 120 m away
	assert_eq(_golds(_kill_unit(m, u, 0), "wave"), {0: 30}, "exactly at the radius is in")
	var far := EconomyTestUtil.add_unit(m, "m8_greyhound", 1, Vector2(120.01, 0))
	var events := _kill_unit(m, far, -1)
	assert_eq(_golds(events, "wave"), {}, "just outside: nobody paid")
	assert_eq(m.state.tanks[0].econ.gold, 280)


func test_wave_gold_skips_dead_tanks_and_pays_without_a_last_hit() -> void:
	var m := _match([[0, "pz2"], [1, "stuart"]])
	var buddy := EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(5, 0))
	m.state.tanks[0].pos = Vector2(0, 0)
	m.state.tanks[1].pos = Vector2(0, 10)
	buddy.alive = false
	var u := EconomyTestUtil.add_unit(m, "sdkfz222", 0, Vector2(0, 0))   # a German unit: the allied tank is paid
	var events := _kill_unit(m, u, 1)
	assert_eq(_golds(events, "wave"), {1: 30}, "the killer is the only one near")
	var u2 := EconomyTestUtil.add_unit(m, "m3_halftrack", 1, Vector2(10, 0))
	assert_eq(_golds(_kill_unit(m, u2, -1), "wave"), {0: 20}, "killed by a unit, still paid to whoever is near; the dead buddy is not")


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
	assert_eq(_golds(_kill_unit(m, bunker, 0), "wave"), {0: 150}, "a bunker pays 150")
	m.state.tanks[0].pos = hq.pos
	assert_eq(_golds(_kill_unit(m, hq, 0), "wave"), {}, "the HQ pays 0")
	var truck := EconomyTestUtil.add_unit(m, "gmc_cckw", 1, hq.pos)
	assert_eq(_golds(_kill_unit(m, truck, 0), "wave"), {0: 40})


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
	assert_eq(_golds(events, "wave"), {0: 40})
	assert_true(m.state.tanks[0].econ.gold >= 290, "start 250 + the truck's 40 (+ passive)")


# --- bounty and assists --------------------------------------------------------------------------------------------

func test_bounty_formula_is_base_plus_a_tenth_of_worth() -> void:
	var m := _match([[0, "pz4g", {"configuration": "long_75", "kit": "pz4_schuerzen"}], [1, "stuart"]])
	var t := m.state.tanks[0]
	# worth = family 1500 + configuration long_75 400 + kit 300 (the stock configuration and gun cost 0)
	assert_eq(Economy.worth_of(m.state, t), 2200)
	assert_eq(Economy.bounty_of(m.state, t), 100 + 220)
	assert_eq(Economy.bounty_of(m.state, m.state.tanks[1]), 100, "a free starter tank: the base only")
	assert_eq(Economy.bounty_of(SimTestUtil.new_match().state, SimTestUtil.new_match().state.tanks[0]), 0, "no economy: 0")


func test_the_killer_gets_the_bounty_and_assists_split_half_of_it_within_the_window() -> void:
	var m := _match([[0, "pz2"], [1, "pz4g"]])   # victim worth 1500 -> bounty 250
	EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(0, 0))   # tank 2
	EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(0, 0))   # tank 3
	m.state.tick = 2000
	var victim := m.state.tanks[1]
	victim.econ.damagers = {0: 1990, 2: 2000 - 450, 3: 2000 - 451}   # tank 2 exactly at the window (15 s = 450 ticks), tank 3 one tick late
	var events := _kill_tank(m, 1, 0)
	assert_eq(_golds(events, "bounty"), {0: 250})
	assert_eq(_golds(events, "assist"), {2: 125}, "half of 250 for the one assistant inside the window; the killer is no assistant")
	var b := EconomyTestUtil.of(events, &"bounty")
	assert_eq(b.size(), 1)
	assert_eq(b[0].data["killer"], 0)
	assert_eq(b[0].data["victim"], 1)
	assert_eq(b[0].data["amount"], 250)
	assert_eq(b[0].data["assists"], [2])
	assert_true(victim.econ.damagers.is_empty(), "the record is cleared on the kill")


func test_two_assists_split_the_pool_rounded_down() -> void:
	var m := _match([[0, "pz2"], [1, "pz4g"]])
	EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(0, 0))
	EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(0, 0))
	m.state.tick = 1000
	m.state.tanks[1].econ.damagers = {2: 990, 3: 995}
	var events := _kill_tank(m, 1, 0)
	assert_eq(_golds(events, "assist"), {2: 62, 3: 62}, "floor(250 / 2 = 125) / 2")


func test_a_unit_kill_pays_only_the_assists() -> void:
	var m := _match([[0, "pz2"], [1, "pz4g"]])
	m.state.tick = 1000
	m.state.tanks[1].econ.damagers = {0: 990}
	var events := _kill_tank(m, 1, -1, 7)
	assert_eq(_golds(events, "bounty"), {}, "nobody gets the bounty")
	assert_eq(_golds(events, "assist"), {0: 125})
	var b := EconomyTestUtil.of(events, &"bounty")
	assert_eq(b[0].data["killer"], -1)
	assert_eq(b[0].data["amount"], 250)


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
	SimTestUtil.place(m, 0, Vector2(-30, 0), 90.0)
	SimTestUtil.place(m, 1, Vector2(30, 0), 90.0)   # its rear faces the shooter
	m.state.tanks[1].hp = 1
	m.state.tick = 100
	m.state.tanks[1].econ.damagers = {buddy.id: 95}
	var cmd := TankCommand.make(0.0, 0.0, Vector2(30, 0), true)
	var events: Array[SimEvent] = []
	for i in 150:
		events.append_array(m.step({0: cmd}))
		if not m.state.tanks[1].alive:
			break
	assert_false(m.state.tanks[1].alive, "the stuart was destroyed")
	assert_eq(_golds(events, "bounty"), {0: 100})
	assert_eq(_golds(events, "assist"), {buddy.id: 50})
	assert_eq(EconomyTestUtil.of(events, &"bounty").size(), 1)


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
	var m := _match()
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


func test_gold_owned_items_and_upgrades_survive_death_and_respawn() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	t.econ.gold = 1000
	EconomyTestUtil.step_cmd(m, 0, EconomyTestUtil.shop_cmd("buy_item", "", "repair_kit"))
	EconomyTestUtil.step_cmd(m, 0, EconomyTestUtil.shop_cmd("buy_upgrade", "configuration", "gun_37"))
	var gold := t.econ.gold
	assert_eq(t.econ.slot_item[0], "repair_kit")
	t.hp = 0
	t.alive = false
	t.respawn_tick = m.state.tick + 5
	var events := EconomyTestUtil.run(m, 8)
	assert_eq(EconomyTestUtil.of(events, &"respawn").size(), 1, "it respawned")
	assert_true(t.alive)
	assert_true(t.econ.gold >= gold, "gold kept (and only grows)")
	assert_eq(t.econ.slot_item[0], "repair_kit")
	assert_true(t.econ.family("pz2").has_config("gun_37"))
	assert_eq(t.def.loadout["configuration"], "gun_37", "the loadout stays too")


# --- clock queries -------------------------------------------------------------------------------------------------

func test_tier_unlocks_follow_the_match_clock() -> void:
	var m := _match()
	assert_true(Economy.tier_unlocked(m.state, 0))
	assert_false(Economy.tier_unlocked(m.state, 1))
	assert_almost_eq(Economy.tier_unlock_in_s(m.state, 1), 180.0, 0.001)
	assert_almost_eq(Economy.tier_unlock_in_s(m.state, 0), 0.0, 0.001)
	EconomyTestUtil.set_minute(m, 3.0)
	assert_true(Economy.tier_unlocked(m.state, 1), "exactly at minute 3")
	assert_false(Economy.tier_unlocked(m.state, 2))
	EconomyTestUtil.set_minute(m, 6.999)
	assert_false(Economy.tier_unlocked(m.state, 2))
	EconomyTestUtil.set_minute(m, 7.0)
	assert_true(Economy.tier_unlocked(m.state, 2))
	assert_eq(Economy.tier_unlock_in_s(m.state, 9), -1.0, "no such tier")
	assert_false(Economy.tier_unlocked(m.state, -1))


# --- crew XP -------------------------------------------------------------------------------------------------------

func test_the_killer_of_a_wave_unit_gets_wave_kill_xp_only_with_crew_xp() -> void:
	var m := _match([[0, "pz2"], [1, "stuart"]], true)
	var u := EconomyTestUtil.add_unit(m, "m3_halftrack", 1, Vector2(0, 0))
	var events := _kill_unit(m, u, 0)
	var xp := EconomyTestUtil.of(events, &"crew_xp")
	assert_eq(xp.size(), 1)
	assert_eq(xp[0].data["tank"], 0)
	assert_eq(xp[0].data["reason"], "wave_kill")
	assert_eq(xp[0].data["amount"], 5.0)
	var off := _match()
	var u2 := EconomyTestUtil.add_unit(off, "m3_halftrack", 1, Vector2(0, 0))
	assert_eq(EconomyTestUtil.of(_kill_unit(off, u2, 0), &"crew_xp").size(), 0, "crew_xp off: no XP")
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


# --- determinism ---------------------------------------------------------------------------------------------------

func _scripted(seed: int) -> Dictionary:
	var m := EconomyTestUtil.new_match(_db, [[0, "pz2"], [1, "stuart"]], seed, true)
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

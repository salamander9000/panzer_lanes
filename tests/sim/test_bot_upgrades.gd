extends GutTest
## The bots buy by the upgrade tree (progression overhaul, task tu-flip; sim/ai/bot_shopper.gd, data/ai/builds.json `shop.upgrades`): hull
## steps, the upgrade gun and rounds in the order of the role's policy, XP waited out without refused requests, the next plan tank still
## bought, the reserve for it, and a deployed tank never changes anything. Rule tests on [method EconomyTestUtil.hull_db] (`pz2`: hulls
## `hull_2` 30 XP + 50 gold, `hull_3` 60 XP + 90 gold; stock gun `kwk38_l55_20` round `ap_tungsten` 20 XP + 40 gold; configuration `gun_37`
## `slot: "upgrade"` 50 XP + 100 gold; gun `kwk36_l45_37` of `gun_20` 40 XP + 60 gold, round `ap_tungsten` 25 + 50 and `he_big` 10 + 10), the policy
## and the plan set per test. One test runs on live data on purpose (the Brummbär's Deploy).


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


## `hull_db` with the germany light plan [param plan] and the light upgrade policy [param order].
func _db_with(order: Array, plan: Array = [{"family": "pz2"}]) -> DataDB:
	return EconomyTestUtil.hull_db(func(files: Dictionary) -> void:
		var shop: Dictionary = files["ai/builds.json"]["shop"]
		shop["upgrades"]["light"] = order
		shop["items"] = []   # these tests are about upgrades
		shop["plans"]["germany"]["light"] = plan)


## A match of a `pz2` (seat 0, team 0) and a stuart, with its shopper; `gold` / `xp` of tank 0 set.
func _setup(db: DataDB, gold: int, xp: float) -> Dictionary:
	var m := EconomyTestUtil.new_match(db, [[0, "pz2"], [1, "stuart"]], 1, true)
	var t := m.state.tanks[0]
	t.econ.gold = gold
	t.econ.family("pz2").xp = xp
	var profile := MatchProfile.from_dict(db.ai("match"), "normal", m.rules.tick_hz)
	return {"m": m, "t": t, "shopper": BotShopper.new(db, profile, "germany", "light")}


## Asks the shopper and sends what it names for one tick; `{act, events}`.
func _buy(r: Dictionary) -> Dictionary:
	var m: Match = r["m"]
	var act: Dictionary = (r["shopper"] as BotShopper).next_action(m.state, r["t"])
	if act.is_empty():
		return {"act": act, "events": [] as Array[SimEvent]}
	return {"act": act, "events": m.step({0: EconomyTestUtil.shop_cmd(act["action"], act["kind"], act["id"])})}


func _next(r: Dictionary) -> Dictionary:
	return (r["shopper"] as BotShopper).next_action((r["m"] as Match).state, r["t"])


func test_a_bot_with_xp_and_gold_buys_the_hull_steps_in_order() -> void:
	var r := _setup(_db_with(["hull", "hull"]), 400, 100.0)
	var first := _buy(r)
	assert_eq(first["act"], {"action": "buy_upgrade", "kind": "hull", "id": "hull_2"})
	assert_eq(str((r["t"] as TankState).def.loadout["hull"]), "hull_2", "fitted at once")
	assert_eq((r["t"] as TankState).econ.gold, 350)
	assert_eq(_buy(r)["act"], {"action": "buy_upgrade", "kind": "hull", "id": "hull_3"}, "the second occurrence buys step 3")
	assert_eq(_next(r), {}, "the line is done")
	assert_eq((r["t"] as TankState).econ.family("pz2").xp, 10.0, "30 + 60 of 100 XP spent")


func test_it_waits_for_xp_without_sending_a_refused_request() -> void:
	var r := _setup(_db_with(["hull", "ammo"]), 1000, 0.0)
	var m: Match = r["m"]
	var refused := 0
	var bought := 0
	for i in 90:
		var res := _buy(r)
		assert_true((res["act"] as Dictionary).is_empty(), "no XP: nothing to buy")
		refused += EconomyTestUtil.of(res["events"], &"shop_refused").size()
		bought += EconomyTestUtil.of(res["events"], &"bought").size()
	assert_eq(refused + bought, 0)
	(r["t"] as TankState).econ.family("pz2").xp = 25.0
	var res := _buy(r)
	assert_eq(res["act"], {"action": "buy_upgrade", "kind": "ammo", "id": "ap_tungsten"},
			"hull_2 needs 30 XP and is skipped: the later kind with 20 XP goes first")
	assert_eq(EconomyTestUtil.of(res["events"], &"shop_refused").size(), 0)
	assert_eq(m.state.tanks[0].econ.family("pz2").xp, 5.0)


func test_xp_exactly_at_the_cost_buys() -> void:
	var r := _setup(_db_with(["hull"]), 50, 30.0)
	assert_eq(_buy(r)["act"], {"action": "buy_upgrade", "kind": "hull", "id": "hull_2"}, "30 XP and 50 gold are exactly the price")
	assert_eq((r["t"] as TankState).econ.gold, 0)


func test_a_step_with_xp_but_no_gold_is_saved_for_nothing_is_bought_behind_it() -> void:
	var r := _setup(_db_with(["hull", "ammo"]), 45, 30.0)   # hull_2 has its XP but wants 50 gold; the round (20 XP, 40 gold) is affordable
	assert_eq(_next(r), {}, "it saves for the hull step")
	(r["t"] as TankState).econ.gold = 50
	assert_eq(_next(r)["kind"], "hull")


func test_it_buys_the_gun_the_plan_pins_and_fits_it() -> void:
	var plan := [{"family": "pz2", "config": "gun_20", "gun": "kwk36_l45_37"}]
	var r := _setup(_db_with(["gun"], plan), 300, 100.0)
	assert_eq(_buy(r)["act"], {"action": "buy_upgrade", "kind": "gun", "id": "kwk36_l45_37"}, "the pinned gun, not the line's upgrade configuration")
	assert_eq(str((r["t"] as TankState).def.loadout["gun"]), "kwk36_l45_37")
	assert_eq(_next(r), {}, "nothing left")
	assert_eq((r["t"] as TankState).econ.family("pz2").xp, 60.0)


func test_without_a_pin_it_buys_the_lines_upgrade_configuration_then_equips_it_when_it_was_changed_away() -> void:
	var r := _setup(_db_with(["gun"]), 300, 100.0)
	assert_eq(_buy(r)["act"], {"action": "buy_upgrade", "kind": "configuration", "id": "gun_37"})
	assert_eq(str((r["t"] as TankState).def.loadout["configuration"]), "gun_37")
	assert_eq(_next(r), {})
	var m: Match = r["m"]
	m.step({0: EconomyTestUtil.shop_cmd("equip_config", "", "gun_20")})
	assert_eq(_next(r), {"action": "equip_config", "kind": "", "id": "gun_37"}, "owned but not fitted: it equips it (free)")


func test_a_gun_pinned_in_the_stock_configuration_is_equipped_when_owned_but_not_fitted() -> void:
	var plan := [{"family": "pz2", "config": "gun_20", "gun": "kwk36_l45_37"}]
	var r := _setup(_db_with(["gun"], plan), 300, 100.0)
	_buy(r)
	var m: Match = r["m"]
	m.step({0: EconomyTestUtil.shop_cmd("equip_gun", "", "kwk38_l55_20")})
	assert_eq(_next(r), {"action": "equip_gun", "kind": "", "id": "kwk36_l45_37"})
	_buy(r)
	assert_eq(str((r["t"] as TankState).def.loadout["gun"]), "kwk36_l45_37")
	assert_eq(_next(r), {})


func test_it_buys_the_next_round_of_the_fitted_gun_and_loads_it() -> void:
	var r := _setup(_db_with(["ammo", "ammo"]), 200, 100.0)
	var t: TankState = r["t"]
	assert_eq(_buy(r)["act"], {"action": "buy_upgrade", "kind": "ammo", "id": "ap_tungsten"})
	assert_eq(str(t.def.loadout["ammo"]), "ap_tungsten", "loaded at once")
	assert_eq(_next(r), {}, "the stock gun has one unlockable round")


func test_an_owned_round_that_is_not_loaded_is_loaded_free() -> void:
	var r := _setup(_db_with(["ammo"]), 200, 100.0)
	var m: Match = r["m"]
	_buy(r)
	m.step({0: EconomyTestUtil.shop_cmd("equip_ammo", "", "")})   # back to the default round
	assert_eq(str((r["t"] as TankState).def.loadout["ammo"]), "")
	assert_eq(_buy(r)["act"], {"action": "equip_ammo", "kind": "", "id": "ap_tungsten"})
	assert_eq(str((r["t"] as TankState).def.loadout["ammo"]), "ap_tungsten")
	assert_eq((r["t"] as TankState).econ.family("pz2").xp, 80.0, "loading it again cost nothing")


func test_the_second_ammo_occurrence_buys_the_second_round_of_a_gun_with_two() -> void:
	var plan := [{"family": "pz2", "config": "gun_20", "gun": "kwk36_l45_37"}]
	var r := _setup(_db_with(["gun", "ammo", "ammo", "ammo"], plan), 1000, 500.0)
	var bought: Array[String] = []
	for i in 6:
		var a := _buy(r)["act"] as Dictionary
		if not a.is_empty():
			bought.append("%s:%s" % [a["kind"], a["id"]])
	assert_eq(bought, ["gun:kwk36_l45_37", "ammo:ap_tungsten", "ammo:he_big"], "the third occurrence finds no round left")


func test_the_next_plan_tank_comes_before_an_upgrade() -> void:
	var r := _setup(_db_with(["hull"], [{"family": "pz2"}, {"family": "luchs"}]), 5000, 100.0)
	assert_eq(_buy(r)["act"], {"action": "buy_tank", "kind": "", "id": "luchs"}, "the tank first")
	assert_eq((r["t"] as TankState).tank_id, "luchs")
	assert_eq(_next(r), {}, "luchs has no XP of its own and no hull steps in this data")
	assert_eq((r["t"] as TankState).econ.family("pz2").xp, 100.0, "the pz2's XP stays with the pz2")


func test_the_reserve_keeps_the_gold_of_the_next_plan_tank_once_it_is_in_reach() -> void:
	var plan := [{"family": "pz2"}, {"family": "luchs"}]
	var db := _db_with(["hull"], plan)
	var r := _setup(db, 1400, 100.0)   # luchs costs 1500: gold + 90 s of passive income is far over it: reserve
	var shopper: BotShopper = r["shopper"]
	var t: TankState = r["t"]
	var m: Match = r["m"]
	assert_eq(_next(r), {}, "the hull step (50) would leave 1350 of 1500: the reserve holds it back")
	assert_eq(shopper.reserve_gold(m.state, t.econ.gold), 1500)
	t.econ.gold = 600   # far from the tank: upgrades first
	assert_eq(shopper.reserve_gold(m.state, t.econ.gold), 0)
	assert_eq(_buy(r)["act"], {"action": "buy_upgrade", "kind": "hull", "id": "hull_2"})
	t.econ.gold = 1500   # affordable: the tank is bought, the upgrade waits
	assert_eq(_next(r), {"action": "buy_tank", "kind": "", "id": "luchs"})


func test_a_deployed_tank_buys_nothing_and_the_bots_have_no_deploy_rule() -> void:
	# live data on purpose: the Brummbär's Deploy and the bot ability rules are shipped data
	var db := EconomyTestUtil.edited_db(func(files: Dictionary) -> void:
		files["ai/builds.json"]["shop"]["items"] = []
		files["ai/builds.json"]["shop"]["stat_items"] = {})
	assert_false((db.ai("abilities")["rules"] as Dictionary).has("deploy"), "no bot rule uses Deploy: bots never deploy")
	var m := EconomyTestUtil.new_match(db, [[0, "brummbaer"], [1, "m4_75"]], 1, true)
	var t := m.state.tanks[0]
	t.econ.gold = 400
	t.econ.family("brummbaer").xp = 500.0
	var profile := MatchProfile.from_dict(db.ai("match"), "normal", m.rules.tick_hz)
	var shopper := BotShopper.new(db, profile, "germany", "heavy")
	assert_eq(shopper.next_action(m.state, t)["kind"], "hull", "mobile: it would buy the hull step")
	var c := TankCommand.new()
	c.ability = "E"
	m.step({0: c})
	m.step({0: TankCommand.new()})
	assert_true(Abilities.has_status(t, Abilities.STATUS_DEPLOY), "deploying")
	assert_eq(shopper.next_action(m.state, t), {}, "deployed: no hull, gun or round bought (the sim would refuse them)")
	assert_false(shopper.trip_ready(m.state, t))
	var refused := 0
	for i in 150:
		refused += EconomyTestUtil.of(m.step({0: TankCommand.new()}), &"shop_refused").size()
	assert_eq(refused, 0)


func test_the_old_kinds_still_buy_on_the_snapshot() -> void:
	# retires with kits and engines (progression overhaul 1): the snapshot's plans are `engine` / `kit_front`
	var db := EconomyTestUtil.snapshot_db()
	var m := EconomyTestUtil.new_match(db, [[0, "pz3"], [1, "stuart"]], 1, true)
	var t := m.state.tanks[0]
	t.econ.gold = 400
	var profile := MatchProfile.from_dict(db.ai("match"), "normal", m.rules.tick_hz)
	var shopper := BotShopper.new(db, profile, "germany", "medium")
	var act := shopper.next_action(m.state, t)
	assert_eq(str(act.get("kind", "")), "engine", "the snapshot policy of the medium role starts with the engine")
	assert_false(shopper.trip_ready(m.state, t), "an old kind never makes a trip")


func test_an_upgrade_that_could_be_bought_makes_a_trip_and_not_without_xp() -> void:
	var r := _setup(_db_with(["hull"]), 400, 0.0)
	var shopper: BotShopper = r["shopper"]
	var m: Match = r["m"]
	assert_false(shopper.trip_ready(m.state, r["t"]), "no XP: no trip")
	assert_false(shopper.trip_wanted(m.state, r["t"]))
	(r["t"] as TankState).econ.family("pz2").xp = 30.0
	assert_true(shopper.trip_ready(m.state, r["t"]))
	assert_true(shopper.trip_wanted(m.state, r["t"]), "the last trip is long ago")
	shopper.trip_started(m.state.tick)
	assert_false(shopper.trip_wanted(m.state, r["t"]), "one trip per shop_trip_gap_s")

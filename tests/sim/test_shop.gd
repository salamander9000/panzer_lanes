extends GutTest
## The HQ shop (ADR 0036; sim/economy/shop.gd): every refusal reason, buying a tank (skipping a tier), switching back, configurations,
## guns, kits, engines, items, the team caps, the pure query API against the command outcome. Lanes_01; tank 0 = Germany (pz2, tier 0,
## at its HQ), tank 1 = Allies (stuart).
##
## Runs on the frozen data SNAPSHOT (`EconomyTestUtil.snapshot_db` / `snapshot_edited_db`, progression overhaul 1.0), not on the live
## `data/`: the literal prices, hp and timers below are the snapshot's and survive a retune of the live files. Every test here is a
## rule test; none pins live content.
##
## Tests of features the progression overhaul retires carry `# retires with <feature> (progression overhaul 1)` directly above the func
## (feature: `kits`, `engines`, `tier timers`, `gold gun lines`), with a trailing note where a rule must be re-homed; the step that
## removes the feature deletes or rewrites them (grep `retires with`).

var _db: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.snapshot_db()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _match(seats: Array = [[0, "pz2"], [1, "stuart"]], map_id: String = "lanes_01") -> Match:
	var m := EconomyTestUtil.new_match(_db, seats, 1, false, map_id)
	EconomyTestUtil.unlock_all(m)
	return m


## One tick with tank [param id] sending a shop command; returns the events.
func _shop(m: Match, id: int, action: String, kind: String = "", item: String = "", slot: int = -1) -> Array[SimEvent]:
	return m.step({id: EconomyTestUtil.shop_cmd(action, kind, item, slot)})


func _reason(events: Array[SimEvent]) -> String:
	var r := EconomyTestUtil.of(events, &"shop_refused")
	return "" if r.is_empty() else str(r[0].data["reason"])


## Asserts that the command is refused with [param reason] and that [method Shop.check] said the same beforehand.
func _refused(m: Match, action: String, kind: String, item: String, reason: String, slot: int = -1, id: int = 0) -> void:
	var t := m.state.tanks[id]
	var before := Shop.check(m.state, _db, t, action, kind, item, slot)
	var events := _shop(m, id, action, kind, item, slot)
	assert_eq(before, reason, "check: %s %s %s" % [action, kind, item])
	assert_eq(_reason(events), reason, "command: %s %s %s" % [action, kind, item])
	assert_eq(EconomyTestUtil.of(events, &"bought").size(), 0)


## Asserts that the command succeeds and that [method Shop.check] allowed it.
func _ok(m: Match, action: String, kind: String, item: String, slot: int = -1, id: int = 0) -> Array[SimEvent]:
	var t := m.state.tanks[id]
	assert_eq(Shop.check(m.state, _db, t, action, kind, item, slot), "", "check: %s %s %s" % [action, kind, item])
	var events := _shop(m, id, action, kind, item, slot)
	assert_eq(_reason(events), "", "refused: %s %s %s" % [action, kind, item])
	assert_eq(EconomyTestUtil.of(events, &"bought").size(), 1)
	return events


# --- refusals ------------------------------------------------------------------------------------------------------

# retires with kits (progression overhaul 1): re-home the 'equip_kit owned' refusal on hull steps
# retires with gold gun lines (progression overhaul 1): re-home the configuration / equip_config refusals on gun upgrades
func test_refusal_reasons() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	_refused(m, "buy_tank", "", "pz3", "gold")   # 900 > 250
	t.econ.gold = 100
	_refused(m, "buy_item", "", "repair_kit", "gold")
	t.econ.gold = 9999
	_refused(m, "buy_tank", "", "bergepanther", "planned")
	_refused(m, "buy_tank", "", "m4_75", "wrong_side")
	_refused(m, "buy_tank", "", "pz2", "owned")
	_refused(m, "buy_tank", "", "no_such_tank", "unknown")
	_refused(m, "switch_tank", "", "pz3", "not_owned")
	_refused(m, "teleport", "", "pz3", "unknown")
	_refused(m, "buy_upgrade", "wheel", "x", "unknown")
	_refused(m, "buy_upgrade", "configuration", "nope", "unknown")
	_refused(m, "buy_upgrade", "configuration", "gun_20", "owned")   # the stock configuration
	_refused(m, "equip_config", "", "gun_37", "not_owned")
	_refused(m, "equip_config", "", "gun_20", "owned")   # already equipped
	_refused(m, "equip_gun", "", "kwk36_l45_37", "unknown")   # not a gun of the active configuration
	_refused(m, "equip_kit", "", "", "owned")   # no kit already
	_refused(m, "buy_item", "", "grenade", "unknown")
	_refused(m, "sell_item", "", "", "empty_slot", 2)
	_refused(m, "sell_item", "", "", "unknown", 9)
	_refused(m, "sell_item", "", "", "unknown", -1)


# retires with tier timers (progression overhaul 1): re-home the range / dead / own-HQ rules (they stay)
func test_tier_lock_range_and_death() -> void:
	var m := EconomyTestUtil.new_match(_db)   # tiers locked
	var t := m.state.tanks[0]
	t.econ.gold = 9999
	_refused(m, "buy_tank", "", "pz3", "tier_locked")
	_refused(m, "buy_tank", "", "pz4g", "tier_locked")
	EconomyTestUtil.set_minute(m, 3.0)
	assert_eq(Shop.check(m.state, _db, t, "buy_tank", "", "pz3", -1), "", "tier 1 opens at minute 3")
	assert_eq(Shop.check(m.state, _db, t, "buy_tank", "", "pz4g", -1), "tier_locked")
	# range: 40 m from the HQ objective point (-260, 0), exactly at the radius still works
	SimTestUtil.place(m, 0, Vector2(-220, 0), 90.0)
	assert_eq(Shop.check(m.state, _db, t, "buy_item", "", "repair_kit", -1), "")
	SimTestUtil.place(m, 0, Vector2(-219.9, 0), 90.0)
	assert_eq(Shop.check(m.state, _db, t, "buy_item", "", "repair_kit", -1), "out_of_range")
	_refused(m, "buy_item", "", "repair_kit", "out_of_range")
	SimTestUtil.place(m, 0, Vector2(-245, 0), 90.0)
	t.alive = false
	_refused(m, "buy_item", "", "repair_kit", "dead")
	# the enemy tank uses its own HQ: it stands at (245, 0)
	assert_eq(Shop.check(m.state, _db, m.state.tanks[1], "buy_item", "", "repair_kit", -1), "")
	SimTestUtil.place(m, 1, Vector2(-245, 0), 90.0)
	assert_eq(Shop.check(m.state, _db, m.state.tanks[1], "buy_item", "", "repair_kit", -1), "out_of_range", "not at its own HQ")


func test_not_match_in_a_duel() -> void:
	var m := SimTestUtil.new_match()
	var t := m.state.tanks[0]
	assert_eq(Shop.check(m.state, _db, t, "buy_item", "", "repair_kit", -1), "not_match")
	assert_eq(Items.check(m.state, t, 0), "not_match")
	var events := m.step({0: EconomyTestUtil.shop_cmd("buy_item", "", "repair_kit")})
	assert_eq(events.size(), 0, "no event at all outside match mode")
	assert_eq(Shop.tank_offers(m.state, _db, t).size(), 0)


# --- buying tanks --------------------------------------------------------------------------------------------------

# retires with kits (progression overhaul 1): the loadout kit assert goes
# retires with gold gun lines (progression overhaul 1): the stock configuration / gun asserts move to the new gun line
func test_buy_a_tank_skipping_a_tier_starts_stock_at_full_hp() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	t.econ.gold = 2000
	t.hp = 10
	var events := _ok(m, "buy_tank", "", "pz4g")
	var bought := EconomyTestUtil.of(events, &"bought")[0]
	assert_eq(bought.data["price"], 1500)
	assert_eq(bought.data["gold"], 500)
	assert_eq(bought.data["id"], "pz4g")
	assert_eq(t.econ.gold, 500)
	assert_eq(t.tank_id, "pz4g")
	assert_eq(t.def.id, "pz4g")
	assert_eq(m.defs[0], t.def)
	assert_eq(t.def.tier, 2)
	assert_eq(t.def.role, "medium")
	assert_eq(t.def.loadout["configuration"], "short_75", "the stock configuration and gun")
	assert_eq(t.def.loadout["gun"], "kwk37_l24")
	assert_eq(t.def.loadout["kit"], "")
	assert_eq(t.hp, t.max_hp, "a new family starts at full hp")
	assert_eq(t.max_hp, t.def.max_hp)
	var eq := EconomyTestUtil.of(events, &"equipped")
	assert_eq(eq.size(), 1)
	assert_eq(eq[0].data["tank_id"], "pz4g")
	assert_eq(eq[0].data["hp"], t.max_hp)
	assert_eq(eq[0].data["loadout"]["configuration"], "short_75")
	assert_true(t.econ.owns_family("pz2") and t.econ.owns_family("pz4g"), "the old tank stays owned")


# retires with kits (progression overhaul 1): re-home 'switching back keeps the upgrades and the hp fraction' on hull steps and gun upgrades
# retires with engines (progression overhaul 1)
# retires with gold gun lines (progression overhaul 1)
func test_switch_back_keeps_the_upgrades_and_the_hp_fraction() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	t.econ.gold = 9999
	_ok(m, "buy_tank", "", "pz4g")
	_ok(m, "buy_upgrade", "configuration", "long_75")
	_ok(m, "buy_upgrade", "kit", "pz4_schuerzen")
	_ok(m, "buy_upgrade", "engine", "pz4_hl120_tune")
	assert_eq(t.def.loadout, {"configuration": "long_75", "gun": "kwk40_l48", "kit": "pz4_schuerzen", "engine": "pz4_hl120_tune", "hull": "", "ammo": ""})
	var max_g := t.max_hp
	t.hp = max_g / 2
	var events := _ok(m, "switch_tank", "", "pz2")
	assert_eq(t.tank_id, "pz2")
	assert_eq(t.def.loadout["configuration"], "gun_20", "pz2's last loadout")
	assert_eq(EconomyTestUtil.of(events, &"bought")[0].data["price"], 0)
	assert_eq(t.hp, roundi(float(max_g / 2) / float(max_g) * float(t.max_hp)), "the hp fraction is kept")
	t.econ.gold = 0
	_ok(m, "switch_tank", "", "pz4g")
	assert_eq(t.def.loadout, {"configuration": "long_75", "gun": "kwk40_l48", "kit": "pz4_schuerzen", "engine": "pz4_hl120_tune", "hull": "", "ammo": ""},
			"the upgrades are back, nothing was bought again")
	assert_eq(t.econ.gold, 0)
	assert_eq(t.def.gun.id, "kwk40_l48")
	_refused(m, "switch_tank", "", "pz4g", "owned")   # already in it


# retires with gold gun lines (progression overhaul 1): re-home 'a purchase keeps the hp fraction' on the new gun upgrade
func test_a_configuration_or_gun_purchase_changes_the_gun_and_keeps_the_hp_fraction() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	t.econ.gold = 1000
	assert_eq(t.def.gun.id, "kwk38_l55_20")
	var hp_before := t.max_hp
	t.hp = hp_before / 2
	_ok(m, "buy_upgrade", "configuration", "gun_37")
	assert_eq(t.econ.gold, 700)
	assert_eq(t.def.gun.id, "kwk36_l45_37", "the new configuration's stock gun")
	assert_eq(t.def.loadout["configuration"], "gun_37")
	assert_eq(t.hp, roundi(float(hp_before / 2) / float(hp_before) * float(t.max_hp)))
	assert_true(t.hp < t.max_hp)
	_refused(m, "buy_upgrade", "configuration", "gun_37", "owned")
	_ok(m, "equip_config", "", "gun_20")   # free
	assert_eq(t.econ.gold, 700)
	assert_eq(t.def.gun.id, "kwk38_l55_20")
	_ok(m, "equip_config", "", "gun_37")
	assert_eq(t.def.gun.id, "kwk36_l45_37")


# retires with gold gun lines (progression overhaul 1): re-home the requires / gold / worth rules on XP + fee upgrades
func test_a_gun_needs_its_requirement_and_costs_gold() -> void:
	var db := EconomyTestUtil.snapshot_edited_db(func(files: Dictionary) -> void:
		var tank: Dictionary = files["tanks/germany/pz4g.json"]
		for c: Dictionary in tank["configurations"]:
			if c["id"] == "long_75":
				(c["guns"] as Array).append({"gun": "kwk40_l43", "price": 300, "stock": false, "requires": null})
				(c["guns"] as Array).append({"gun": "kwk37_l24", "price": 200, "stock": false, "requires": "kwk40_l43"}))
	var m := EconomyTestUtil.new_match(db, [[0, "pz4g", {"configuration": "long_75"}], [1, "stuart"]])
	var t := m.state.tanks[0]
	t.econ.gold = 250
	var check := func(kind: String, id: String) -> String:
		return Shop.check(m.state, db, t, "buy_upgrade", kind, id, -1)
	assert_eq(check.call("gun", "kwk37_l24"), "requires", "needs kwk40_l43 first")
	assert_eq(check.call("gun", "kwk40_l43"), "gold", "300 > 250")
	t.econ.gold = 600
	var events := m.step({0: EconomyTestUtil.shop_cmd("buy_upgrade", "gun", "kwk40_l43")})
	assert_eq(EconomyTestUtil.of(events, &"bought")[0].data["price"], 300)
	assert_eq(t.def.gun.id, "kwk40_l43")
	assert_eq(t.econ.gold, 300)
	assert_eq(check.call("gun", "kwk40_l43"), "owned")
	assert_eq(check.call("gun", "kwk37_l24"), "")
	m.step({0: EconomyTestUtil.shop_cmd("buy_upgrade", "gun", "kwk37_l24")})
	assert_eq(t.def.gun.id, "kwk37_l24")
	assert_eq(t.econ.gold, 100)
	# equip back to the stock gun (owned for free)
	events = m.step({0: EconomyTestUtil.shop_cmd("equip_gun", "", "kwk40_l48")})
	assert_eq(t.def.gun.id, "kwk40_l48")
	assert_eq(EconomyTestUtil.of(events, &"bought")[0].data["price"], 0)
	assert_eq(t.econ.gold, 100)
	# the worth of the tank counts the guns it owns
	assert_eq(Economy.worth_of(m.state, t), 1500 + 400 + 300 + 200)


# retires with engines (progression overhaul 1)
func test_an_engine_that_requires_another_is_refused_until_it_is_owned() -> void:
	var db := EconomyTestUtil.snapshot_edited_db(func(files: Dictionary) -> void:
		var tank: Dictionary = files["tanks/germany/pz4g.json"]
		(tank["upgrades"]["engines"] as Array).append({"engine": "m4_r975_tune", "price": 400, "requires": "pz4_hl120_tune"}))
	var m := EconomyTestUtil.new_match(db, [[0, "pz4g"], [1, "stuart"]])
	var t := m.state.tanks[0]
	t.econ.gold = 5000
	assert_eq(Shop.check(m.state, db, t, "buy_upgrade", "engine", "m4_r975_tune", -1), "requires")
	m.step({0: EconomyTestUtil.shop_cmd("buy_upgrade", "engine", "pz4_hl120_tune")})
	assert_eq(Shop.check(m.state, db, t, "buy_upgrade", "engine", "m4_r975_tune", -1), "")


# retires with kits (progression overhaul 1): re-home 'plate mm and speed follow the step' on hull steps
# retires with engines (progression overhaul 1)
func test_kit_front_or_side_changes_the_face_mm_and_the_speed() -> void:
	var m := _match([[0, "pz4g"], [1, "stuart"]])
	var t := m.state.tanks[0]
	t.econ.gold = 5000
	var base_front := t.def.plate("front").x
	var base_side := t.def.plate("side").x
	var base_speed := t.def.max_fwd_mps
	_ok(m, "buy_upgrade", "kit", "pz4_front_plates")
	assert_eq(t.def.plate("front").x, base_front + 10.0)
	assert_eq(t.def.plate("side").x, base_side)
	assert_almost_eq(t.def.max_fwd_mps, base_speed * 0.97, 0.0001)
	assert_eq(t.econ.gold, 4750)
	_ok(m, "buy_upgrade", "kit", "pz4_schuerzen")
	assert_eq(t.def.plate("front").x, base_front, "the front kit is off again")
	assert_eq(t.def.plate("side").x, base_side + 10.0)
	assert_almost_eq(t.def.max_fwd_mps, base_speed * 0.95, 0.0001)
	assert_eq(t.econ.gold, 4450, "no refund for the front kit")
	_ok(m, "equip_kit", "", "pz4_front_plates")   # free swap back
	assert_eq(t.def.plate("front").x, base_front + 10.0)
	assert_eq(t.econ.gold, 4450)
	_ok(m, "equip_kit", "", "")
	assert_eq(t.def.plate("front").x, base_front)
	assert_almost_eq(t.def.max_fwd_mps, base_speed, 0.0001)
	_refused(m, "buy_upgrade", "kit", "pz4_schuerzen", "owned")
	_refused(m, "equip_kit", "", "m4_front_applique", "unknown")   # not a kit of this family
	_ok(m, "buy_upgrade", "engine", "pz4_hl120_tune")
	assert_almost_eq(t.def.max_fwd_mps, base_speed * 1.05, 0.0001)


# retires with kits (progression overhaul 1)
# retires with engines (progression overhaul 1)
# retires with gold gun lines (progression overhaul 1)
func test_a_configuration_that_excludes_the_kit_drops_it() -> void:
	# no shipped configuration excludes a kit any more (the M10, which did, is its own tank): the rule is data-driven, so a copy of the
	# data where the Sherman's 76 mm configuration excludes the side kit and the engine tune stands in
	var saved := _db
	_db = EconomyTestUtil.snapshot_edited_db(func(files: Dictionary) -> void:
		var cfg: Dictionary = ((files["tanks/allies/m4_75.json"] as Dictionary)["configurations"] as Array)[1]
		assert(cfg["id"] == "gun_76")
		cfg["exclude_kits"] = ["m4_side_applique"]
		cfg["exclude_engines"] = ["m4_r975_tune"])
	var m := EconomyTestUtil.new_match(_db, [[0, "pz2"], [1, "m4_75", {"kit": "m4_side_applique", "engine": "m4_r975_tune"}]])
	EconomyTestUtil.unlock_all(m)
	var t := m.state.tanks[1]
	t.econ.gold = 5000
	assert_eq(t.def.loadout["kit"], "m4_side_applique")
	_ok(m, "buy_upgrade", "configuration", "gun_76", -1, 1)
	assert_eq(t.def.loadout["configuration"], "gun_76")
	assert_eq(t.def.loadout["kit"], "", "the configuration cannot carry the kit")
	assert_eq(t.def.loadout["engine"], "", "nor the engine")
	assert_true(t.econ.family("m4_75").has_kit("m4_side_applique"), "but it stays owned")
	assert_eq(Shop.check(m.state, _db, t, "equip_kit", "", "m4_side_applique", -1), "unknown", "excluded by the configuration")
	_ok(m, "equip_config", "", "gun_75", -1, 1)
	assert_eq(Shop.check(m.state, _db, t, "equip_kit", "", "m4_side_applique", -1), "")
	_ok(m, "equip_kit", "", "m4_side_applique", -1, 1)
	_ok(m, "equip_engine", "", "m4_r975_tune", -1, 1)
	assert_eq(t.def.loadout["engine"], "m4_r975_tune")
	_db = saved


# --- items ---------------------------------------------------------------------------------------------------------

func test_items_buy_stack_fill_slots_and_sell() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	t.econ.gold = 5000
	_ok(m, "buy_item", "", "repair_kit")
	_ok(m, "buy_item", "", "repair_kit")
	assert_eq(t.econ.slot_item[0], "repair_kit")
	assert_eq(t.econ.slot_count[0], 2, "stacks to max_stack 2")
	_ok(m, "buy_item", "", "repair_kit")
	assert_eq(t.econ.slot_count[1], 1, "the third goes to the next slot")
	assert_eq(t.econ.gold, 5000 - 450)
	_ok(m, "buy_item", "", "binoculars")
	assert_eq(t.econ.slot_item, ["repair_kit", "repair_kit", "binoculars", ""] as Array[String])
	_refused(m, "buy_item", "", "binoculars", "owned")   # a passive item is carried once, not in a second slot
	_ok(m, "buy_item", "", "repair_kit")   # slot 1 still has room for one
	assert_eq(t.econ.slot_count[1], 2)
	_ok(m, "buy_item", "", "repair_kit")   # the last empty slot
	_ok(m, "buy_item", "", "repair_kit")
	assert_eq(t.econ.slot_count[3], 2)
	_refused(m, "buy_item", "", "repair_kit", "slots_full")
	var gold := t.econ.gold
	var events := _ok(m, "sell_item", "", "", 0)
	assert_eq(t.econ.gold, gold + 2 * 75, "the whole stack sells for floor(150 * 0.5) each")
	assert_eq(t.econ.slot_item[0], "")
	assert_eq(t.econ.slot_count[0], 0)
	var sold := EconomyTestUtil.of(events, &"bought")[0]
	assert_eq(sold.data["price"], -150)
	assert_eq(sold.data["id"], "repair_kit")
	assert_eq(sold.data["count"], 2)
	_refused(m, "buy_item", "", "binoculars", "owned")
	assert_eq(Shop.price(m.state, _db, t, "sell_item", "", "", 2), -100)
	var offers := Shop.item_offers(m.state, _db, t)
	assert_eq(offers[0]["id"], "binoculars")
	assert_eq(offers[0]["reason"], "owned", "the panel greys a carried passive item out with the sim's reason")
	_ok(m, "sell_item", "", "", 2)   # sell the binoculars: it can be bought again
	_ok(m, "buy_item", "", "binoculars")
	assert_eq(t.econ.slot_item[0], "binoculars", "the freed slot 0 takes it")


func test_selling_the_binoculars_switches_the_bonus_off_at_once() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	t.econ.gold = 1000
	_ok(m, "buy_item", "", "binoculars")
	EconomyTestUtil.run(m, 100)
	assert_true(t.econ.bino_on)
	var events := _ok(m, "sell_item", "", "", 0)
	assert_false(t.econ.bino_on, "off in the tick of the sale")
	assert_eq(Items.sight_bonus(t), 0.0)
	assert_eq(t.econ.still_ticks, 0)
	var bino := EconomyTestUtil.of(events, &"binoculars")
	assert_eq(bino.size(), 1, "exactly one event (not another one from the item step)")
	assert_eq(bino[0].data["on"], false)
	assert_eq(EconomyTestUtil.of(m.step({}), &"binoculars").size(), 0)
	# selling a repair kit does not touch the binoculars of another slot
	_ok(m, "buy_item", "", "binoculars")
	_ok(m, "buy_item", "", "repair_kit")
	EconomyTestUtil.run(m, 100)
	assert_true(t.econ.bino_on)
	events = _ok(m, "sell_item", "", "", 1)
	assert_true(t.econ.bino_on)
	assert_eq(EconomyTestUtil.of(events, &"binoculars").size(), 0)


# --- caps ----------------------------------------------------------------------------------------------------------

func test_the_medium_cap_counts_other_tanks_and_ignores_free_ones() -> void:
	var m := _match([[0, "pz2"], [1, "stuart"]])
	var t := m.state.tanks[0]
	t.econ.gold = 99999
	# two tier 1 mediums (free below tier 2) do not count
	EconomyTestUtil.add_tank(m, 0, "pz3", Vector2(-200, 100))
	EconomyTestUtil.add_tank(m, 0, "pz3", Vector2(-200, 120))
	assert_eq(Shop.check(m.state, _db, t, "buy_tank", "", "pz4g", -1), "", "free tanks are not counted")
	# two tier 2 mediums fill the cap of 2
	var a := EconomyTestUtil.add_tank(m, 0, "pz4g", Vector2(-200, 140))
	EconomyTestUtil.add_tank(m, 0, "pz4g", Vector2(-200, 160))
	_refused(m, "buy_tank", "", "pz4g", "cap")
	a.alive = false   # dead ones count too
	_refused(m, "buy_tank", "", "pz4g", "cap")
	assert_eq(Shop.check(m.state, _db, t, "buy_tank", "", "pz3", -1), "", "a tier 1 medium is free and never checked")
	assert_eq(Shop.check(m.state, _db, t, "buy_tank", "", "luchs", -1), "", "a light is a different group")
	# a buyer who is a medium himself is replaced, not counted twice
	var buyer := m.state.tanks[0]
	assert_false(Shop.cap_ok(m.state, buyer, "medium", 2))
	buyer.hp = buyer.max_hp
	var table := Shop.cap_status(m.state, buyer)
	assert_eq(table[2]["roles"], ["medium"])
	assert_eq(table[2]["used"], 2)
	assert_eq(table[2]["max"], 2)


func test_td_and_light_support_caps_and_the_tier_5_limit() -> void:
	var m := _match([[0, "pz2"], [1, "stuart"]])
	var t := m.state.tanks[0]
	t.econ.gold = 99999
	EconomyTestUtil.add_tank(m, 0, "stug3", Vector2(-200, 100))
	_refused(m, "buy_tank", "", "stug3", "cap")   # one TD per team of 5
	EconomyTestUtil.add_tank(m, 0, "luchs", Vector2(-200, 120))   # tier 2 light: counts for light + support
	_refused(m, "buy_tank", "", "luchs", "cap")
	assert_true(Shop.cap_ok(m.state, t, "medium", 4))
	m.state.tanks[2].def.tier = 5   # (no built tier 5 yet) a tier 5 tank of the team
	assert_false(Shop.cap_ok(m.state, t, "medium", 5), "one tier 5 tank per team")
	assert_true(Shop.cap_ok(m.state, t, "medium", 4))


func test_the_cap_table_follows_the_map_team_size() -> void:
	for map_id in ["lanes_01", "front_01"]:
		var m := EconomyTestUtil.new_match(_db, [[0, "pz2"], [1, "stuart"]], 1, false, map_id)
		EconomyTestUtil.unlock_all(m)
		var t := m.state.tanks[0]
		t.econ.gold = 99999
		for i in 2:
			EconomyTestUtil.add_tank(m, 0, "pz4g", Vector2(-200, 100 + 20 * i))
		var expect := "cap" if map_id == "lanes_01" else ""
		assert_eq(Shop.check(m.state, _db, t, "buy_tank", "", "pz4g", -1), expect, map_id)
	assert_eq(MapDef.from_dict("x", _db.map("lanes_01"), SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))).team_size, 5)
	assert_eq(_db.economy()["caps"].size(), 2)


func test_switching_and_equipping_check_the_cap_of_the_target_role() -> void:
	var m := _match([[0, "pz2"], [1, "stuart"]])
	var t := m.state.tanks[0]
	t.econ.gold = 99999
	_ok(m, "buy_tank", "", "stug3")   # a TD while the team has none
	_ok(m, "switch_tank", "", "pz2")
	var mate := EconomyTestUtil.add_tank(m, 0, "stug3", Vector2(-200, 100))
	_refused(m, "switch_tank", "", "stug3", "cap")
	mate.alive = false
	_refused(m, "switch_tank", "", "stug3", "cap")


# retires with gold gun lines (progression overhaul 1): re-home 'equipping a role-changing option checks the role cap' if any option keeps a role
func test_equipping_a_configuration_checks_the_cap_of_its_role() -> void:
	# no shipped configuration changes its role any more (the Jagdpanzer IV, which did, is its own tank): a copy of the data where the
	# Pz IV's 10.5 cm configuration is a TD stands in
	var saved := _db
	_db = EconomyTestUtil.snapshot_edited_db(func(files: Dictionary) -> void:
		var cfg: Dictionary = ((files["tanks/germany/pz4g.json"] as Dictionary)["configurations"] as Array)[2]
		assert(cfg["id"] == "howitzer_105")
		cfg["role"] = "td")
	var m := EconomyTestUtil.new_match(_db, [[0, "pz2"], [1, "stuart"]])
	EconomyTestUtil.unlock_all(m)
	var t := m.state.tanks[0]
	t.econ.gold = 99999
	_ok(m, "buy_tank", "", "pz4g")
	_ok(m, "buy_upgrade", "configuration", "howitzer_105")
	_ok(m, "equip_config", "", "short_75")
	EconomyTestUtil.add_tank(m, 0, "stug3", Vector2(-200, 100))
	_refused(m, "equip_config", "", "howitzer_105", "cap")
	_db = saved


func test_a_conversion_is_bought_as_a_tank_with_the_cap_of_its_own_role() -> void:
	# ADR 0026 amendment 2026-12-01: the Jagdpanzer IV is its own family (buy_tank, its own price, tier gate, role cap); owning the
	# Pz IV G does not own it
	var m := _match([[0, "pz2"], [1, "stuart"]])
	var t := m.state.tanks[0]
	t.econ.gold = 99999
	_ok(m, "buy_tank", "", "pz4g")
	assert_false(t.econ.owns_family("jagdpanzer_iv"), "the Pz IV G does not bring it")
	assert_eq(Shop.price(m.state, _db, t, "buy_tank", "", "jagdpanzer_iv"), 2200, "the Pz IV's 1500 + the old conversion price 700")
	assert_eq(Shop.price(m.state, _db, t, "buy_tank", "", "brummbaer"), 2300)
	_refused(m, "buy_upgrade", "configuration", "jagdpanzer_iv", "unknown", -1, 0)   # no longer a configuration of the Pz IV G
	var gold := t.econ.gold
	var events := _ok(m, "buy_tank", "", "jagdpanzer_iv")
	assert_eq(events[0].data["action"], "buy_tank")
	assert_eq(events[0].data["price"], 2200)
	assert_eq(t.tank_id, "jagdpanzer_iv")
	assert_eq(t.econ.gold, gold - 2200)
	assert_eq(t.def.role, "td")
	assert_eq(t.hp, t.max_hp, "a new tank starts at full hp")
	assert_true(t.econ.owns_family("jagdpanzer_iv") and t.econ.owns_family("pz4g"))
	_ok(m, "switch_tank", "", "pz4g")
	# the TD cap (1 per team of 5) counts the Jagdpanzer IV like any TD
	var mate := EconomyTestUtil.add_tank(m, 0, "stug3", Vector2(-200, 100))
	_refused(m, "switch_tank", "", "jagdpanzer_iv", "cap")
	mate.alive = false
	_refused(m, "switch_tank", "", "jagdpanzer_iv", "cap")   # dead tanks of the team still count
	# a fresh buyer: refused `cap` with a TD on the team, `gold` one short of the price, then bought
	var m2 := _match([[0, "pz2"], [1, "stuart"]])
	var t2 := m2.state.tanks[0]
	t2.econ.gold = 99999
	EconomyTestUtil.add_tank(m2, 0, "stug3", Vector2(-200, 100))
	_refused(m2, "buy_tank", "", "jagdpanzer_iv", "cap")
	_refused(m2, "buy_tank", "", "m10", "wrong_side")
	var m3 := _match([[0, "pz2"], [1, "stuart"]])
	m3.state.tanks[0].econ.gold = 2199
	_refused(m3, "buy_tank", "", "jagdpanzer_iv", "gold")
	m3.state.tanks[0].econ.gold = 2200
	_ok(m3, "buy_tank", "", "jagdpanzer_iv")
	assert_eq(m3.state.tanks[0].econ.gold, 0)


func test_a_conversion_is_listed_at_tier_2_in_the_tank_grid() -> void:
	var m := EconomyTestUtil.new_match(_db)
	var t := m.state.tanks[0]
	var by_id: Dictionary = {}
	for o in Shop.tank_offers(m.state, _db, t):
		by_id[o["family"]] = o
	for id: String in ["jagdpanzer_iv", "brummbaer"]:
		assert_true(by_id[id]["built"] and by_id[id]["tier"] == 2, id)
	assert_eq([by_id["jagdpanzer_iv"]["role"], by_id["brummbaer"]["role"]], ["td", "heavy"])
	assert_eq([by_id["jagdpanzer_iv"]["price"], by_id["brummbaer"]["price"]], [2200, 2300])
	assert_eq(by_id["jagdpanzer_iv"]["action"], "buy_tank")
	for id: String in ["bergepanther", "jagdtiger"]:
		assert_true(by_id[id]["planned"], id)
	assert_true(by_id["jagdpanther"]["built"] and by_id["jagdpanther"]["tier"] == 3, "the Jagdpanther is built at tier 3")
	assert_eq(by_id["jagdtiger"]["tier"], 4)
	var grid := Shop.tank_grid(m.state, _db, t)
	var row2 := grid[2]
	var ids_td: Array[String] = []
	for o: Dictionary in row2["td"]:
		ids_td.append(str(o["family"]))
	assert_eq(ids_td, ["jagdpanzer_iv"], "tier 2 Germany TD cell")
	var ids_heavy: Array[String] = []
	for o: Dictionary in row2["heavy"]:
		ids_heavy.append(str(o["family"]))
	assert_eq(ids_heavy, ["brummbaer"])
	var allies := EconomyTestUtil.new_match(_db, [[0, "stuart"], [1, "pz2"]])
	var grid_a := Shop.tank_grid(allies.state, _db, allies.state.tanks[0])
	var td_a: Array[String] = []
	for o: Dictionary in grid_a[2]["td"]:
		td_a.append(str(o["family"]))
	assert_eq(td_a, ["m10"], "tier 2 Allies TD cell")


# --- the query API -------------------------------------------------------------------------------------------------

# retires with tier timers (progression overhaul 1): re-home the offers / reasons / grid asserts; the tier_locked / unlock_in_s ones go
func test_offers_list_everything_with_the_sims_reasons() -> void:
	var m := EconomyTestUtil.new_match(_db)
	var t := m.state.tanks[0]
	t.econ.gold = 1000
	var offers := Shop.tank_offers(m.state, _db, t)
	var by_id: Dictionary = {}
	for o in offers:
		by_id[o["family"]] = o
	assert_true(by_id.has("pz2") and by_id.has("panther") and by_id.has("maus"), "every roster tier is listed")
	assert_false(by_id.has("stuart"), "only the own side's roster")
	assert_eq(by_id["pz2"]["reason"], "owned", "the active tank: switching to it is refused 'owned'")
	assert_true(by_id["pz2"]["owned"] and by_id["pz2"]["active"])
	assert_eq(by_id["pz2"]["action"], "switch_tank")
	assert_eq(by_id["pz3"]["reason"], "tier_locked")
	assert_almost_eq(float(by_id["pz3"]["unlock_in_s"]), 180.0, 0.001)
	assert_eq(by_id["pz3"]["price"], 900)
	assert_eq(by_id["pz3"]["role"], "medium")
	assert_eq(by_id["pz3"]["tier"], 1)
	assert_eq(by_id["bergepanther"]["reason"], "planned")
	assert_true(by_id["bergepanther"]["planned"])
	assert_eq(by_id["bergepanther"]["price"], -1)
	assert_eq(by_id["panther"]["reason"], "tier_locked", "built at tier 3, locked at minute 0")
	assert_eq(by_id["stug3"]["role"], "td")
	assert_eq(by_id["pz4g"]["roles"], ["medium"], "the Pz IV family is all medium now; its TD and heavy conversions are tanks of their own")
	assert_true((by_id["pz4g"]["planned_roles"] as Array).has("support"))
	var grid := Shop.tank_grid(m.state, _db, t)
	assert_eq(grid.size(), 6)
	assert_eq((grid[1]["medium"] as Array)[0]["family"], "pz3")
	assert_eq((grid[1]["td"] as Array)[0]["family"], "stug3")
	assert_true((grid[0]["light"] as Array).size() == 1 and (grid[0]["heavy"] as Array).is_empty())
	# every reason of the offers equals the check of the action they name
	EconomyTestUtil.unlock_all(m)
	for o in Shop.tank_offers(m.state, _db, t):
		assert_eq(o["reason"], Shop.check(m.state, _db, t, str(o["action"]), "", str(o["family"]), -1), str(o["family"]))


# retires with kits (progression overhaul 1)
# retires with engines (progression overhaul 1)
# retires with gold gun lines (progression overhaul 1): re-home the upgrade_offers / item_offers shape on the new upgrade lines
func test_upgrade_item_and_inventory_offers() -> void:
	var m := _match([[0, "pz4g", {"configuration": "long_75"}], [1, "stuart"]])
	var t := m.state.tanks[0]
	t.econ.gold = 260
	var up := Shop.upgrade_offers(m.state, _db, t)
	assert_eq(up["family"], "pz4g")
	assert_eq(up["configuration"], "long_75")
	var cfgs: Array = up["configurations"]
	var by_cfg: Dictionary = {}
	for c: Dictionary in cfgs:
		by_cfg[c["id"]] = c
	assert_true(by_cfg["long_75"]["equipped"] and by_cfg["long_75"]["owned"])
	assert_eq(by_cfg["long_75"]["reason"], "owned")
	assert_eq(by_cfg["short_75"]["action"], "equip_config")
	assert_eq(by_cfg["short_75"]["reason"], "")
	assert_eq(by_cfg["howitzer_105"]["action"], "buy_upgrade")
	assert_eq(by_cfg["howitzer_105"]["price"], 500)
	assert_eq(by_cfg["howitzer_105"]["reason"], "gold")
	assert_eq(by_cfg["engineer"]["reason"], "planned")
	assert_true(by_cfg["engineer"]["planned"])
	assert_eq(by_cfg["long_75"]["role"], "medium")
	assert_false(by_cfg.has("jagdpanzer_iv"), "no conversion configurations in the Pz IV family")
	var guns: Array = up["guns"]
	assert_eq(guns.size(), 1)
	assert_eq(guns[0]["id"], "kwk40_l48")
	assert_true(guns[0]["equipped"])
	var kits: Array = up["kits"]
	assert_eq(kits[0]["id"], "", "the no-kit entry first")
	assert_true(kits[0]["equipped"])
	assert_eq(kits[1]["id"], "pz4_front_plates")
	assert_eq(kits[1]["reason"], "")   # 250 <= 300
	assert_eq(kits[2]["id"], "pz4_schuerzen")
	assert_eq(kits[2]["reason"], "gold", "300 > 260")
	assert_eq((up["engines"] as Array)[0]["id"], "pz4_hl120_tune")
	var items := Shop.item_offers(m.state, _db, t)
	assert_eq(items.size(), 2)
	assert_eq(items[0]["id"], "binoculars")
	assert_eq(items[0]["reason"], "", "200 <= 260")
	assert_eq(items[1]["id"], "repair_kit")


func test_inventory_lists_slots_with_sell_value_and_cooldown() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	t.econ.gold = 1000
	_ok(m, "buy_item", "", "repair_kit")
	_ok(m, "buy_item", "", "repair_kit")
	_ok(m, "buy_item", "", "binoculars")
	var inv := Shop.inventory(m.state, t)
	assert_eq(inv.size(), 4)
	assert_eq(inv[0]["item"], "repair_kit")
	assert_eq(inv[0]["count"], 2)
	assert_eq(inv[0]["sell_value"], 150)
	assert_eq(inv[1]["item"], "binoculars")
	assert_true(inv[1]["passive"])
	assert_eq(inv[1]["sell_value"], 100)
	assert_eq(inv[2]["item"], "")
	assert_eq(inv[3]["name"], "")


# retires with gold gun lines (progression overhaul 1): the configuration price assert goes; the tank / item / switch prices stay
func test_price_query() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	assert_eq(Shop.price(m.state, _db, t, "buy_tank", "", "pz3"), 900)
	assert_eq(Shop.price(m.state, _db, t, "buy_upgrade", "configuration", "gun_37"), 300)
	assert_eq(Shop.price(m.state, _db, t, "buy_item", "", "binoculars"), 200)
	assert_eq(Shop.price(m.state, _db, t, "switch_tank", "", "pz2"), 0)
	assert_eq(Shop.price(m.state, _db, t, "equip_config", "", "gun_20"), 0)


# --- review fixes --------------------------------------------------------------------------------------------------

## Two tanks of team 0 (ids 0 and 2) both ask for the one TD slot of the team on tick [param tick]; returns who got it (-1 nobody).
func _td_race(tick: int) -> Dictionary:
	var m := _match([[0, "pz2"], [1, "stuart"]])
	EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(-250, 20))   # tank 2 (the HQ shop is at (-260, 0), radius 40)
	m.state.tanks[0].econ.gold = 5000
	m.state.tanks[2].econ.gold = 5000
	m.state.tick = tick
	var events := m.step({0: EconomyTestUtil.shop_cmd("buy_tank", "", "stug3"), 2: EconomyTestUtil.shop_cmd("buy_tank", "", "stug3")})
	var winner := -1
	for e in EconomyTestUtil.of(events, &"bought"):
		assert_eq(winner, -1, "only one tank gets the slot")
		winner = int(e.data["tank"])
	var refused := EconomyTestUtil.of(events, &"shop_refused")
	assert_eq(refused.size(), 1)
	assert_eq(refused[0].data["reason"], "cap")
	return {"winner": winner, "hash": m.state_hash()}


func test_the_last_capped_slot_goes_to_different_tanks_on_even_and_odd_ticks() -> void:
	var even := _td_race(0)
	var odd := _td_race(1)
	assert_eq(even["winner"], 0, "tick 0 starts at tank 0")
	assert_eq(odd["winner"], 2, "tick 1 starts at tank 1, then 2: the higher id wins")
	assert_eq(_td_race(2)["winner"], 2, "tick 2 of 3 tanks starts at tank 2")
	assert_eq(_td_race(3)["winner"], 0, "tick 3 starts at tank 0 again")
	assert_eq(_td_race(1), odd, "deterministic: the same tick, the same winner and state")


# retires with engines (progression overhaul 1)
func test_equip_engine_with_an_empty_id_is_the_stock_engine() -> void:
	var m := _match([[0, "pz4g"], [1, "stuart"]])
	var t := m.state.tanks[0]
	t.econ.gold = 5000
	_refused(m, "equip_engine", "", "", "owned")   # already stock
	_ok(m, "buy_upgrade", "engine", "pz4_hl120_tune")
	assert_eq(t.def.loadout["engine"], "pz4_hl120_tune")
	var tuned := t.def.max_fwd_mps
	_ok(m, "equip_engine", "", "")
	assert_eq(t.def.loadout["engine"], "")
	assert_true(t.def.max_fwd_mps < tuned)
	assert_true(t.econ.family("pz4g").has_engine("pz4_hl120_tune"), "still owned")
	assert_eq(t.econ.gold, 4750, "free")
	_ok(m, "equip_engine", "", "pz4_hl120_tune")
	assert_eq(t.def.max_fwd_mps, tuned)


# retires with gold gun lines (progression overhaul 1)
func test_equip_config_restores_the_last_gun_used_in_that_configuration() -> void:
	var db := EconomyTestUtil.snapshot_edited_db(func(files: Dictionary) -> void:
		var tank: Dictionary = files["tanks/germany/pz4g.json"]
		for c: Dictionary in tank["configurations"]:
			if c["id"] == "long_75":
				(c["guns"] as Array).append({"gun": "kwk40_l43", "price": 300, "stock": false, "requires": null}))
	var m := EconomyTestUtil.new_match(db, [[0, "pz4g", {"configuration": "long_75"}], [1, "stuart"]])
	EconomyTestUtil.unlock_all(m)
	var t := m.state.tanks[0]
	t.econ.gold = 5000
	m.step({0: EconomyTestUtil.shop_cmd("buy_upgrade", "gun", "kwk40_l43")})
	assert_eq(t.def.gun.id, "kwk40_l43")
	m.step({0: EconomyTestUtil.shop_cmd("equip_config", "", "short_75")})
	assert_eq(t.def.loadout["configuration"], "short_75")
	assert_eq(t.def.gun.id, "kwk37_l24", "never left the stock gun in short_75")
	m.step({0: EconomyTestUtil.shop_cmd("equip_config", "", "long_75")})
	assert_eq(t.def.gun.id, "kwk40_l43", "the gun used last in long_75 is back")
	m.step({0: EconomyTestUtil.shop_cmd("equip_gun", "", "kwk40_l48")})
	m.step({0: EconomyTestUtil.shop_cmd("equip_config", "", "short_75")})
	m.step({0: EconomyTestUtil.shop_cmd("equip_config", "", "long_75")})
	assert_eq(t.def.gun.id, "kwk40_l48", "and it follows the last equip_gun")
	# a config bought now comes with its stock gun, and remembers it
	m.step({0: EconomyTestUtil.shop_cmd("buy_upgrade", "configuration", "howitzer_105")})
	var jp := t.def.gun.id
	assert_eq(jp, "kwk_105_pz4")
	m.step({0: EconomyTestUtil.shop_cmd("equip_config", "", "short_75")})
	m.step({0: EconomyTestUtil.shop_cmd("equip_config", "", "howitzer_105")})
	assert_eq(t.def.gun.id, jp)


# retires with kits (progression overhaul 1): re-home the 'swap keeps reload' rule on hull steps
# retires with engines (progression overhaul 1)
# retires with gold gun lines (progression overhaul 1): re-home 'a new gun comes loaded' on a gun upgrade
func test_a_reload_is_not_free_through_a_swap_of_kit_or_engine() -> void:
	var m := _match([[0, "pz4g"], [1, "stuart"]])
	var t := m.state.tanks[0]
	t.econ.gold = 5000
	t.reload_left_s = 4.0
	_ok(m, "buy_upgrade", "kit", "pz4_front_plates")
	assert_true(t.reload_left_s > 3.9, "a kit swap keeps the reload running (%f)" % t.reload_left_s)
	_ok(m, "buy_upgrade", "engine", "pz4_hl120_tune")
	assert_true(t.reload_left_s > 3.8)
	_ok(m, "equip_kit", "", "")
	assert_true(t.reload_left_s > 3.7)
	# a new gun comes loaded
	_ok(m, "buy_upgrade", "configuration", "long_75")
	assert_eq(t.reload_left_s, 0.0, "another gun: loaded")
	# a new family comes loaded too
	t.reload_left_s = 4.0
	_ok(m, "buy_tank", "", "pz3")
	assert_eq(t.reload_left_s, 0.0)
	# switching to another family is a new gun again
	t.reload_left_s = 4.0
	_ok(m, "switch_tank", "", "pz4g")
	assert_eq(t.reload_left_s, 0.0, "another family: loaded")


# retires with kits (progression overhaul 1): re-home 'a swap keeps and clamps the magazine' on hull steps
# retires with gold gun lines (progression overhaul 1): re-home 'another gun: a full clip' on a gun upgrade
func test_a_magazine_is_kept_and_clamped_by_a_swap_that_keeps_the_gun() -> void:
	var db := EconomyTestUtil.snapshot_edited_db(func(files: Dictionary) -> void:
		(files["guns/kwk37_l24.json"] as Dictionary)["magazine"] = {"rounds": 3, "interval_s": 0.3})
	var m := EconomyTestUtil.new_match(db, [[0, "pz4g"], [1, "stuart"]])
	var t := m.state.tanks[0]
	assert_eq(t.def.gun.mag_rounds, 3)
	t.econ.gold = 5000
	t.mag_left = 1
	t.reload_left_s = 2.0
	m.step({0: EconomyTestUtil.shop_cmd("buy_upgrade", "kit", "pz4_front_plates")})
	assert_eq(t.mag_left, 1, "the half-empty magazine stays")
	assert_true(t.reload_left_s > 1.9)
	t.mag_left = 9   # (more than the clip holds: clamped)
	m.step({0: EconomyTestUtil.shop_cmd("equip_kit", "", "")})
	assert_eq(t.mag_left, 3)
	m.step({0: EconomyTestUtil.shop_cmd("buy_upgrade", "configuration", "long_75")})
	assert_eq(t.mag_left, t.def.gun.mag_rounds, "another gun: a full clip")


func test_a_swap_that_changes_the_max_hp_cancels_a_running_repair_kit() -> void:
	var m := _match([[0, "pz4g"], [1, "stuart"]])
	var t := m.state.tanks[0]
	t.econ.gold = 5000
	_ok(m, "buy_item", "", "repair_kit")
	t.hp = t.max_hp / 2
	var events := m.step({0: EconomyTestUtil.item_cmd(0)})
	assert_true(t.econ.repair_active())
	assert_eq(EconomyTestUtil.of(events, &"item_used").size(), 1)
	# the Brummbaer tank has its own max hp (750): the heal total was computed on the old one
	var old_max := t.max_hp
	events = _ok(m, "buy_tank", "", "brummbaer")
	assert_ne(t.max_hp, old_max)
	var ended := EconomyTestUtil.of(events, &"item_ended")
	assert_eq(ended.size(), 1)
	assert_eq(ended[0].data["reason"], "swap")
	assert_false(t.econ.repair_active())


# retires with kits (progression overhaul 1): re-home 'a swap that keeps the max hp keeps the repair kit running' on a hull step
func test_a_swap_that_keeps_the_max_hp_keeps_the_repair_kit_running() -> void:
	var m := _match([[0, "pz4g"], [1, "stuart"]])
	var t := m.state.tanks[0]
	t.econ.gold = 5000
	_ok(m, "buy_item", "", "repair_kit")
	t.hp = t.max_hp / 2
	m.step({0: EconomyTestUtil.item_cmd(0)})
	var events := _ok(m, "buy_upgrade", "kit", "pz4_front_plates")
	assert_eq(t.max_hp, t.def.max_hp)
	assert_eq(EconomyTestUtil.of(events, &"item_ended").size(), 0)
	assert_true(t.econ.repair_active())


func test_the_shop_range_is_inclusive_at_exactly_the_radius_for_both_teams() -> void:
	var m := _match()
	var radius := m.state.economy.shop_radius_m
	for team in 2:
		var t := m.state.tanks[team]
		var hq_pos := Vector2.ZERO
		for o in m.state.map.objectives_of_kind(&"hq"):
			if o.team == team:
				hq_pos = o.pos   # the shop measures to the HQ objective point
		var dir := Vector2(1, 0) if team == 0 else Vector2(-1, 0)
		SimTestUtil.place(m, team, hq_pos + dir * radius, 90.0)
		assert_eq(Shop.hq_distance(m.state, t), radius)
		assert_true(Shop.in_range(m.state, t), "exactly at the radius: inside")
		assert_eq(Shop.check(m.state, _db, t, "buy_item", "", "repair_kit", -1), "")
		SimTestUtil.place(m, team, hq_pos + dir * (radius + 0.01), 90.0)
		assert_false(Shop.in_range(m.state, t), "just beyond: outside")
		assert_eq(Shop.check(m.state, _db, t, "buy_item", "", "repair_kit", -1), "out_of_range")


# retires with kits (progression overhaul 1): re-home 'ranks survive a later swap' on a hull step
func test_crew_ranks_and_level_survive_a_swap() -> void:
	var s := MatchSetup.new()
	s.map_id = "lanes_01"
	s.start = "hq"
	s.match_rules = true
	s.add_seat(0, "pz2")
	s.add_seat(1, "stuart")
	s.set_seat_crew(0, 4, {"fast_loader": 1, "mobility": 2})
	var m := Match.new(_db, s, 1)
	assert_eq(m.errors.size(), 0, str(m.errors))
	EconomyTestUtil.unlock_all(m)
	var t := m.state.tanks[0]
	t.econ.gold = 5000
	_ok(m, "buy_tank", "", "pz3")
	assert_eq(t.crew.level, 4)
	assert_eq(t.crew.ranks, {"fast_loader": 1, "mobility": 2})
	var stock_gun_id := TankConfigs.stock_gun_id(_db.tank("pz3"), TankConfigs.stock_id(_db.tank("pz3")))
	assert_true(t.def.gun.reload_s < float(_db.gun(stock_gun_id)["reload_s"]), "the fast_loader rank still shortens the new tank's reload")
	_ok(m, "buy_upgrade", "kit", "pz3_schuerzen")   # a later swap recomposes the def with the ranks again
	assert_eq(t.crew.ranks, {"fast_loader": 1, "mobility": 2})
	assert_true(t.def.gun.reload_s < float(_db.gun(stock_gun_id)["reload_s"]))


# retires with kits (progression overhaul 1): swap the kit purchase for another loadout change
func test_match_does_not_mutate_the_setup_seats() -> void:
	var s := MatchSetup.new()
	s.map_id = "lanes_01"
	s.start = "hq"
	s.match_rules = true
	s.add_seat(0, "pz2")
	s.add_seat(1, "stuart")
	var before := s.seats.duplicate(true)
	var m := Match.new(_db, s, 1)
	assert_eq(m.errors.size(), 0, str(m.errors))
	EconomyTestUtil.unlock_all(m)
	m.state.tanks[0].econ.gold = 5000
	_ok(m, "buy_tank", "", "pz4g")
	_ok(m, "buy_upgrade", "kit", "pz4_front_plates")
	assert_eq(m.state.tanks[0].tank_id, "pz4g")
	assert_eq(s.seats, before, "the shop changed the match's own copy of the seats, not the setup")
	assert_eq(s.seats[0]["tank_id"], "pz2")

extends GutTest
## Stat items in a match (ADR 0040; sim/economy/shop.gd `item_plan` / `buy_item` / `sell_item`, core/match.gd `_sync_items`, def_key, sim/combat/shells.gd
## `damage_taken`, economy.gd `worth_of`): buying components, combined items and levels (recipe cost, consumed parts, slots), the per-seat def, the hp fraction,
## death / tank change, damage taken on every face, worth and bounty, offers, determinism. The layer itself is in test_stat_mods.gd.
## Data: the snapshot with the first-guess stat items ([method EconomyTestUtil.items_db]); lanes_01, tank 0 = `pz2` (hp 360, front 25, side 15) at its HQ, tank 1 = `stuart`
## (gun `m6_37`: damage 52, pen 40, reload 2.4 x 1.1 = 2.64). Start gold 250; `_rich` gives a tank plenty.

var _db: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.items_db()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _match(seats: Array = [[0, "pz2"], [1, "stuart"]], db: DataDB = null) -> Match:
	var m := EconomyTestUtil.new_match(db if db != null else _db, seats, 1)
	m.rules.armour.pen_spread_frac = 0.0
	m.rules.armour.damage_spread_frac = 0.0
	return m


func _rich(m: Match, gold: int = 100000, tank: int = 0) -> TankEconomy:
	m.state.tanks[tank].econ.gold = gold
	return m.state.tanks[tank].econ


func _do(m: Match, action: String, id: String = "", slot: int = -1, tank: int = 0) -> Array[SimEvent]:
	return m.step({tank: EconomyTestUtil.shop_cmd(action, "", id, slot)})


func _buy(m: Match, id: String, tank: int = 0) -> Array[SimEvent]:
	return _do(m, "buy_item", id, -1, tank)


func _buy_all(m: Match, ids: Array, tank: int = 0) -> void:
	for id: String in ids:
		var ev := _buy(m, id, tank)
		assert_eq(EconomyTestUtil.of(ev, &"shop_refused").size(), 0, "buying %s" % id)


func _reason(ev: Array[SimEvent]) -> String:
	var r := EconomyTestUtil.of(ev, &"shop_refused")
	return "" if r.is_empty() else str(r[0].data["reason"])


func _check(m: Match, id: String, tank: int = 0) -> String:
	return Shop.check(m.state, _db, m.state.tanks[tank], "buy_item", "", id)


func _slots(m: Match, tank: int = 0) -> Array[String]:
	return m.state.tanks[tank].econ.slot_item.duplicate()


# --- buying ---------------------------------------------------------------------------------------------------------

func test_a_component_costs_its_price_and_changes_the_def_of_that_seat_only() -> void:
	var m := _match([[0, "pz2"], [1, "pz2"]])
	var other_def := m.state.tanks[1].def
	_rich(m, 1000)
	var ev := _buy(m, "sandbags")
	var t := m.state.tanks[0]
	assert_eq(_slots(m)[0], "sandbags")
	assert_eq(t.econ.gold, 650)
	assert_eq(t.def.max_hp, 420)
	assert_eq(t.max_hp, 420)
	assert_eq(t.hp, 420, "a full tank stays full")
	assert_eq(m.state.tanks[1].def, other_def, "the other seat's def is the same object, unchanged")
	assert_eq(m.state.tanks[1].def.max_hp, 360)
	assert_eq(m.state.tanks[1].max_hp, 360)
	assert_ne(t.def, other_def)
	var b := EconomyTestUtil.of(ev, &"bought")[0]
	assert_eq([b.data["id"], b.data["price"], b.data["slot"]], ["sandbags", 350, 0])
	assert_false(b.data.has("consumed"), "nothing was consumed")
	assert_eq(m._seats[0]["items"], ["sandbags"])
	assert_false(m._seats[1].has("items"))


func test_def_key_is_unchanged_without_items_and_names_the_sorted_items_otherwise() -> void:
	var seat := {"team": 0, "tank_id": "pz2", "loadout": {}, "pen_mult": 1.0}
	var plain := Match.def_key(seat)
	seat["items"] = []
	assert_eq(Match.def_key(seat), plain, "no items: the key and so the shared def are the old ones")
	seat["items"] = ["sandbags", "track_links"]
	assert_eq(Match.def_key(seat), plain + "|items=sandbags,track_links")


func test_the_boosted_values_reach_the_sim() -> void:
	var m := _match()
	_rich(m)
	var base := TankDef.compose(_db, "pz2", {}, m.rules, 1.0, {}, null, false)
	_buy_all(m, ["extra_plating", "hardened_cores", "engine_tune"])
	var d := m.state.tanks[0].def
	assert_almost_eq((d.plates["front"] as Vector2).x, 25.0 * 1.08, 0.0001)
	assert_almost_eq(d.gun.pen_of(), base.gun.pen_of() * 1.08, 0.0001)
	assert_almost_eq(d.max_fwd_mps, 12.0 * 1.06, 0.0001)
	assert_almost_eq(Armour.expected(m.state.tanks[1].def.gun, 0.0, d, "front", 0.0, m.rules.armour)["effective_mm"] as float,
			(d.plates["front"] as Vector2).x / cos((d.plates["front"] as Vector2).y), 0.01, "a prediction reads the boosted plate")


func test_a_held_stat_item_cannot_be_used() -> void:
	var m := _match()
	_rich(m)
	_buy(m, "sandbags")
	var ev := m.step({0: EconomyTestUtil.item_cmd(0)})
	assert_eq(str(EconomyTestUtil.of(ev, &"item_refused")[0].data["reason"]), "passive")


func test_a_stat_item_is_carried_at_most_once_but_a_combined_item_stacks_with_its_components() -> void:
	var m := _match()
	_rich(m)
	_buy(m, "sandbags")
	assert_eq(_check(m, "sandbags"), "owned")
	_buy(m, "assault_kit")   # consumes the sandbags (held) and buys track_links along
	assert_false(_slots(m).has("sandbags"))
	assert_eq(_check(m, "assault_kit"), "owned")
	assert_eq(_check(m, "sandbags"), "", "its component can be bought again: they stack")
	_buy(m, "sandbags")
	var t := m.state.tanks[0]
	assert_eq(t.def.max_hp, 468, "(360 + 60) x (1 + 0.12) = 470.4, limited by the cap 360 x 1.30 = 468")
	assert_almost_eq((t.def.plates["front"] as Vector2).x, 25.0 * 1.12, 0.0001)


func test_a_lower_level_is_refused_while_a_higher_one_is_carried() -> void:
	var m := _match()
	_rich(m)
	_buy(m, "spall_liners_2")
	assert_eq(_check(m, "spall_liners"), "owned")
	assert_eq(_check(m, "spall_liners_2"), "owned")
	assert_eq(_check(m, "spall_liners_3"), "", "the next level is fine")
	assert_almost_eq(m.state.tanks[0].def.damage_taken_mult, 0.80, 0.0001)


func test_refusals_follow_the_order_unknown_owned_gold_slots() -> void:
	var m := _match()
	assert_eq(_check(m, "nope"), "unknown")
	assert_eq(_check(m, "sandbags"), "gold", "250 start gold, 350 price")
	_rich(m, 100000)
	_buy(m, "sandbags")
	_rich(m, 0)
	assert_eq(_check(m, "sandbags"), "owned", "owned before gold")


# --- recipes ----------------------------------------------------------------------------------------------------------

func test_combining_eats_the_components_pays_the_recipe_and_frees_a_slot() -> void:
	var m := _match()
	var e := _rich(m, 2000)
	_buy_all(m, ["sandbags", "track_links"])
	assert_eq(e.gold, 1300)
	assert_eq(Shop.price(m.state, _db, m.state.tanks[0], "buy_item", "", "assault_kit"), 300, "recipe price only")
	var ev := _buy(m, "assault_kit")
	assert_eq(e.gold, 1000)
	assert_eq(_slots(m), ["assault_kit", "", "", "", "", ""] as Array[String], "the new item takes the lowest freed slot, the other slot is free")
	var b := EconomyTestUtil.of(ev, &"bought")[0]
	assert_eq([b.data["price"], b.data["slot"], b.data["consumed"]], [300, 0, [0, 1]])
	var t := m.state.tanks[0]
	assert_eq(t.def.max_hp, 403, "360 x 1.12 = 403.2: the components' own bonuses are gone")
	assert_almost_eq((t.def.plates["front"] as Vector2).x, 28.0, 0.0001)
	assert_almost_eq((t.def.plates["side"] as Vector2).x, 16.8, 0.0001)


func test_buying_a_combined_item_with_no_parts_pays_everything_and_takes_one_slot() -> void:
	var m := _match()
	var e := _rich(m, 2000)
	assert_eq(Shop.price(m.state, _db, m.state.tanks[0], "buy_item", "", "assault_kit"), 1000, "300 + 350 + 350")
	_buy(m, "assault_kit")
	assert_eq(e.gold, 1000)
	assert_eq(_slots(m), ["assault_kit", "", "", "", "", ""] as Array[String])
	assert_eq(m.state.tanks[0].def.max_hp, 403)


func test_buying_a_combined_item_with_one_part_pays_the_missing_part() -> void:
	var m := _match()
	var e := _rich(m, 2000)
	_buy(m, "track_links")
	_buy(m, "reinforced_hull")
	assert_eq(Shop.price(m.state, _db, m.state.tanks[0], "buy_item", "", "assault_kit"), 650, "300 + the 350 sandbags, the track links are consumed")
	var ev := _buy(m, "assault_kit")
	assert_eq(e.gold, 2000 - 700 - 650)
	assert_eq(_slots(m), ["assault_kit", "reinforced_hull", "", "", "", ""] as Array[String], "slot 0 was the track links: freed, then refilled")
	assert_eq(EconomyTestUtil.of(ev, &"bought")[0].data["consumed"], [0])


func test_level_items_consume_the_lower_level_or_pay_the_chain() -> void:
	var m := _match()
	var e := _rich(m, 10000)
	var t := m.state.tanks[0]
	assert_eq(Shop.price(m.state, _db, t, "buy_item", "", "spall_liners_3"), 2100, "1000 + 700 + 400 with nothing held")
	assert_eq(Shop.price(m.state, _db, t, "buy_item", "", "spall_liners_2"), 1100)
	_buy(m, "spall_liners")
	assert_eq(Shop.price(m.state, _db, t, "buy_item", "", "spall_liners_3"), 1700, "the level 1 is held: 1000 + 700")
	_buy(m, "spall_liners_2")
	assert_eq(e.gold, 10000 - 400 - 700)
	assert_eq(_slots(m), ["spall_liners_2", "", "", "", "", ""] as Array[String], "level 1 was eaten")
	assert_almost_eq(t.def.damage_taken_mult, 0.80, 0.0001)
	assert_eq(Shop.price(m.state, _db, t, "buy_item", "", "spall_liners_3"), 1000)
	_buy(m, "spall_liners_3")
	assert_almost_eq(t.def.damage_taken_mult, 0.70, 0.0001)
	assert_eq(_slots(m), ["spall_liners_3", "", "", "", "", ""] as Array[String])


func test_a_level_of_a_combined_item_with_nothing_held_buys_the_whole_chain() -> void:
	var m := _match()
	var e := _rich(m, 10000)
	var t := m.state.tanks[0]
	assert_eq(Shop.price(m.state, _db, t, "buy_item", "", "assault_kit_2"), 1900, "900 + (300 + 350 + 350)")
	_buy(m, "sandbags")
	assert_eq(Shop.price(m.state, _db, t, "buy_item", "", "assault_kit_2"), 1550, "the held sandbags are eaten through the recipe")
	var ev := _buy(m, "assault_kit_2")
	assert_eq(e.gold, 10000 - 350 - 1550)
	assert_eq(_slots(m), ["assault_kit_2", "", "", "", "", ""] as Array[String])
	assert_eq(EconomyTestUtil.of(ev, &"bought")[0].data["consumed"], [0])
	assert_eq(t.def.max_hp, roundi(360.0 * 1.19))


func test_a_combine_is_refused_for_gold_by_what_it_would_pay() -> void:
	var m := _match()
	_rich(m, 5000)
	_buy_all(m, ["sandbags", "track_links"])
	_rich(m, 299)
	assert_eq(_check(m, "assault_kit"), "gold")
	_rich(m, 300)
	assert_eq(_check(m, "assault_kit"), "", "exactly the recipe price")


# --- six slots ---------------------------------------------------------------------------------------------------------

func test_six_slots_the_seventh_item_is_refused() -> void:
	var m := _match()
	_rich(m)
	assert_eq(m.state.tanks[0].econ.slot_item.size(), 6)
	_buy_all(m, ["sandbags", "track_links", "extra_plating", "reinforced_hull", "capped_shot", "hardened_cores"])
	assert_false(_slots(m).has(""), "full")
	assert_eq(_check(m, "bursting_charge"), "slots_full")
	assert_eq(_reason(_buy(m, "bursting_charge")), "slots_full")


func test_a_combine_on_a_full_inventory_is_allowed_when_it_frees_a_slot() -> void:
	var m := _match()
	_rich(m)
	_buy_all(m, ["sandbags", "track_links", "extra_plating", "reinforced_hull", "capped_shot", "hardened_cores"])
	assert_eq(_check(m, "assault_kit"), "", "two parts eaten, one slot needed")
	assert_eq(_check(m, "tank_hunter_rounds"), "", "one part held (hardened_cores): eaten, one slot needed; the other part is bought along")
	assert_eq(_check(m, "tuned_running_gear"), "slots_full", "no part held: it would need a 7th slot")
	_buy(m, "assault_kit")
	assert_eq(_slots(m), ["assault_kit", "", "extra_plating", "reinforced_hull", "capped_shot", "hardened_cores"] as Array[String])
	_buy(m, "tuned_running_gear")
	assert_eq(_slots(m)[1], "tuned_running_gear", "the free slot")


# --- selling -----------------------------------------------------------------------------------------------------------

func test_selling_returns_half_the_full_price_and_drops_the_stat() -> void:
	var m := _match()
	var e := _rich(m, 5000)
	var t := m.state.tanks[0]
	_buy(m, "assault_kit_2")   # full price 1900
	assert_eq(e.gold, 5000 - 1900)
	var inv := Shop.inventory(m.state, t)[0]
	assert_eq([inv["item"], inv["level"], inv["sell_value"]], ["assault_kit_2", 2, 950])
	assert_eq(t.def.max_hp, 428)
	var ev := _do(m, "sell_item", "", 0)
	assert_eq(e.gold, 5000 - 1900 + 950)
	assert_eq(EconomyTestUtil.of(ev, &"bought")[0].data["price"], -950)
	assert_eq(t.def.max_hp, 360)
	assert_eq(t.max_hp, 360)
	assert_eq(_slots(m)[0], "")
	assert_false(m._seats[0].has("items"), "the seat is back to the plain key")
	assert_eq((t.def.plates["front"] as Vector2).x, 25.0)


func test_the_sale_value_is_floored() -> void:
	var db := EconomyTestUtil.items_db(func(files: Dictionary) -> void: files["items.json"]["items"]["sandbags"]["price"] = 351)
	var m := EconomyTestUtil.new_match(db)
	m.state.tanks[0].econ.gold = 1000
	m.step({0: EconomyTestUtil.shop_cmd("buy_item", "", "sandbags")})
	assert_eq(Shop.inventory(m.state, m.state.tanks[0])[0]["sell_value"], 175, "floor(351 x 0.5)")
	assert_eq(Shop.price(m.state, db, m.state.tanks[0], "sell_item", "", "", 0), -175)


func test_the_hp_fraction_is_kept_on_a_buy_and_a_sell_and_never_kills_or_overheals() -> void:
	var m := _match()
	_rich(m)
	var t := m.state.tanks[0]
	t.hp = 180   # half
	_buy(m, "sandbags")   # 420
	assert_eq([t.max_hp, t.hp], [420, 210])
	_do(m, "sell_item", "", 0)
	assert_eq([t.max_hp, t.hp], [360, 180], "back to half")
	t.hp = 1
	_buy(m, "sandbags")
	assert_eq(t.hp, 1, "never killed: at least 1")
	_do(m, "sell_item", "", 0)
	assert_eq(t.hp, 1)
	t.hp = 360
	_buy(m, "reinforced_hull")
	assert_eq([t.max_hp, t.hp], [396, 396], "full stays full")
	_do(m, "sell_item", "", 0)
	assert_eq([t.max_hp, t.hp], [360, 360], "and never above the new max")


func test_a_new_max_hp_cancels_a_running_repair_kit() -> void:
	var m := _match()
	_rich(m)
	_buy(m, "repair_kit")
	var t := m.state.tanks[0]
	t.hp = 100
	m.step({0: EconomyTestUtil.item_cmd(0)})
	assert_true(t.econ.repair_active())
	var ev := _buy(m, "sandbags")
	assert_false(t.econ.repair_active())
	var ended := EconomyTestUtil.of(ev, &"item_ended")
	assert_eq(ended.size(), 1)
	assert_eq(str(ended[0].data["reason"]), "swap")
	_buy(m, "binoculars")
	assert_eq(EconomyTestUtil.of(_buy(m, "capped_shot"), &"item_ended").size(), 0, "no hp change: nothing to cancel")


func test_a_reload_in_progress_keeps_its_fraction_of_the_new_reload_time() -> void:
	var m := _match()
	_rich(m, 100000, 1)
	var t := m.state.tanks[1]
	var old_reload := t.def.gun.reload_s
	assert_eq(old_reload, 2.64, "stuart m6_37: 2.4 x the configuration's reload share 1.1")
	t.reload_left_s = 0.5 * old_reload
	_buy(m, "ready_rack", 1)
	assert_almost_eq(t.def.gun.reload_s, 2.64 * 0.94, 0.0001)
	var dt := 1.0 / float(m.rules.tick_hz)   # the gun counts down once in the tick of the buy, after the shop
	assert_almost_eq(t.reload_left_s + dt, 0.5 * 2.64 * 0.94, 0.0001, "half way stays half way")
	t.reload_left_s = 0.0
	_buy(m, "sandbags", 1)
	assert_eq(t.reload_left_s, 0.0, "a loaded gun stays loaded")


func test_the_wait_between_the_rounds_of_a_burst_is_not_rescaled_but_the_magazine_reload_is() -> void:
	var m := _match()
	_rich(m)
	var t := m.state.tanks[0]
	var g := t.def.gun
	assert_true(g.mag_rounds > 0, "pz2's 20 mm is a magazine gun")
	t.mag_left = 5
	t.reload_left_s = 0.2   # the interval wait between two rounds
	_buy(m, "ready_rack")
	var dt := 1.0 / float(m.rules.tick_hz)
	assert_almost_eq(t.reload_left_s + dt, 0.2, 0.0001, "mid-burst: the interval is no reload, not rescaled")
	assert_eq(t.mag_left, 5)
	var full := t.def.gun.reload_s
	t.mag_left = 0
	t.reload_left_s = 0.5 * full   # the magazine reload, half done
	_buy(m, "capped_shot")   # (no reload change: nothing to rescale)
	assert_almost_eq(t.reload_left_s + dt, 0.5 * full, 0.0001)
	var left_frac := t.reload_left_s / full
	_do(m, "sell_item", "", 0)   # drops ready_rack: the reload gets longer again, the fraction stays
	assert_almost_eq(t.reload_left_s + dt, left_frac * (full / 0.94), 0.0001)


# --- the items stay ---------------------------------------------------------------------------------------------------------

func test_items_survive_death_and_respawn() -> void:
	var m := _match()
	_rich(m)
	_buy_all(m, ["sandbags", "spall_liners_2"])
	var t := m.state.tanks[0]
	t.alive = false
	t.hp = 0
	t.respawn_tick = m.state.tick + 1
	EconomyTestUtil.run(m, 3)
	assert_true(t.alive)
	assert_eq(t.hp, 420, "back at the boosted max")
	assert_eq(t.def.max_hp, 420)
	assert_almost_eq(t.def.damage_taken_mult, 0.80, 0.0001)
	assert_eq(_slots(m)[0], "sandbags")


func test_items_apply_to_the_next_tank_after_a_tank_change() -> void:
	var m := _match()
	_rich(m)
	_buy_all(m, ["sandbags", "extra_plating"])
	_do(m, "buy_tank", "pz3")
	var t := m.state.tanks[0]
	assert_eq(t.tank_id, "pz3")
	var plain := TankDef.compose(_db, "pz3", {}, m.rules, 1.0, {}, null, false)
	var boosted := TankDef.compose(_db, "pz3", {}, m.rules, 1.0, {}, null, false, ["extra_plating", "sandbags"])
	assert_eq(t.def.max_hp, boosted.max_hp)
	assert_ne(boosted.max_hp, plain.max_hp)
	assert_eq(t.max_hp, boosted.max_hp)
	assert_almost_eq((t.def.plates["front"] as Vector2).x, (boosted.plates["front"] as Vector2).x, 0.0001)
	assert_eq(_slots(m)[0], "sandbags")
	_do(m, "switch_tank", "pz2")
	assert_eq(t.def.max_hp, 420, "and back to the first one with the same items")


func test_the_deployed_def_of_a_seat_carries_the_items_too() -> void:
	var db := EconomyTestUtil.edited_db(func(files: Dictionary) -> void:   # live data on purpose: only live data has an artillery gun (Brummbaer)
		var f: Dictionary = files["items.json"]
		(f["caps"] as Dictionary).merge(EconomyTestUtil.stat_item_caps(), true)   # keeps the live ricochet caps
		(f["items"] as Dictionary).merge(EconomyTestUtil.stat_items(), true))
	var m := _match([[0, "brummbaer"], [1, "m4_75"]], db)
	var t := m.state.tanks[0]
	t.econ.gold = 100000
	var mobile_damage := t.def.gun.damage
	var c := TankCommand.make()
	c.ability = "E"
	m.step({0: c})
	EconomyTestUtil.run(m, 95)
	assert_true(Abilities.is_deployed(t), "deployed")
	var plain_deployed_damage := t.def.gun.damage
	assert_true(t.def.gun.deployed)
	m.step({0: EconomyTestUtil.shop_cmd("buy_item", "", "hot_loads")})
	assert_true(t.def.gun.deployed, "still the deployed def")
	assert_almost_eq(t.def.gun.damage, plain_deployed_damage * 1.08, 0.0001, "the deployed gun has the bonus")
	m.step({0: EconomyTestUtil.shop_cmd("buy_item", "", "sandbags")})
	EconomyTestUtil.run(m, 5)
	var pack := TankCommand.make()
	pack.ability = "E"
	m.step({0: pack})
	EconomyTestUtil.run(m, 120)
	assert_false(t.def.gun.deployed, "packed up again")
	assert_almost_eq(t.def.gun.damage, mobile_damage * 1.08, 0.0001, "and the mobile gun has it too")


# --- damage taken ---------------------------------------------------------------------------------------------------------

## One hit of tank 1's gun (stuart, damage 52, pen 40) on [param target] (a pz2) at [param face], square on; returns the damage dealt.
func _hit(m: Match, target: TankState, face: String, splash: float = -1.0, fresh_hp: int = -1) -> int:
	if fresh_hp > 0:
		target.hp = fresh_hp
	var before := target.hp
	var s := ShellState.make(1, target.pos, 1.0, Vector2(1, 0), 100.0)
	s.gun = m.state.tanks[1].def.gun
	s.ammo = s.gun.default_ammo
	s.id = 900
	var ev: Array[SimEvent] = []
	Shells._hit_tank(s, m.state, m.rules, ev, target, "hull", face, 0.0, Vector3(target.pos.x, 1.0, target.pos.y), 10.0, splash)
	return before - target.hp


func test_damage_taken_scales_the_damage_of_a_direct_hit_on_every_face() -> void:
	var m := _match([[0, "pz2"], [1, "stuart"]])
	var plain := EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(100, 100))
	m.state.tanks[0].econ.gold = 100000
	var base := {}
	for face: String in ["front", "side", "rear", "roof"]:
		base[face] = _hit(m, plain, face, -1.0, 360)
	assert_eq(base, {"front": 52, "side": 62, "rear": 78, "roof": 60}, "the unmodified hits: 52 x the face multiplier (1.0, 1.2, 1.5, 1.15)")
	for item: Array in [["spall_liners", 0.9], ["spall_liners_2", 0.8], ["spall_liners_3", 0.7]]:
		_buy(m, str(item[0]))
		var t := m.state.tanks[0]
		assert_almost_eq(t.def.damage_taken_mult, float(item[1]), 0.0001)
		for face: String in ["front", "side", "rear", "roof"]:
			var got := _hit(m, t, face, -1.0, 360)
			assert_eq(got, roundi(float(base[face]) * float(item[1])), "%s with %s" % [face, item[0]])
	assert_eq(_hit(m, m.state.tanks[0], "front", -1.0, 360), 36, "level 3 front: 52 x 0.7 = 36.4 -> 36")


func test_damage_taken_scales_splash_damage_too() -> void:
	var m := _match()
	var plain := EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(100, 100))
	_rich(m)
	_buy(m, "spall_liners_3")
	var base := _hit(m, plain, "roof", 0.5, 360)
	var got := _hit(m, m.state.tanks[0], "roof", 0.5, 360)
	assert_eq(base, roundi(60.0 * 0.5), "splash: half of the 60")
	assert_eq(got, roundi(float(base) * 0.7))


func test_damage_taken_can_turn_a_kill_into_a_survival() -> void:
	var m := _match()
	_rich(m)
	_buy(m, "spall_liners_3")
	var t := m.state.tanks[0]
	t.hp = 40
	var got := _hit(m, t, "front")   # 52 x 0.7 = 36
	assert_eq(got, 36)
	assert_true(t.alive)
	assert_eq(t.hp, 4)
	var plain := EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(100, 100))
	plain.hp = 40
	_hit(m, plain, "front")
	assert_false(plain.alive, "the same hit kills a tank without the item")


func test_without_the_item_a_hit_is_exactly_as_before() -> void:
	var m := _match()
	assert_eq(m.state.tanks[0].def.damage_taken_mult, 1.0)
	assert_eq(_hit(m, m.state.tanks[0], "front"), 52)


func test_the_damage_prediction_includes_damage_taken() -> void:
	var m := _match()
	_rich(m)
	var gun := m.state.tanks[1].def.gun
	var before := Armour.expected(gun, 0.0, m.state.tanks[0].def, "front", 0.0, m.rules.armour)
	assert_eq(before["damage"], 52)
	_buy(m, "spall_liners_2")
	var after := Armour.expected(gun, 0.0, m.state.tanks[0].def, "front", 0.0, m.rules.armour)
	assert_eq(after["damage"], 42, "52 x 0.8 = 41.6")
	assert_eq(after["result"], before["result"])


func test_the_shot_preview_includes_damage_taken() -> void:
	var m := _match()
	_rich(m)
	var pv := {"end_kind": "tank", "end_id": 0, "hit_face": "front", "hit_distance_m": 10.0, "hit_h": 0.0, "hit_part": "hull"}
	var before := ShotPreview.predict_hit(m.state, m.state.tanks[1], pv, m.rules)
	assert_eq([before["hit"], before["damage"]], [true, 52])
	_buy(m, "spall_liners_3")
	var after := ShotPreview.predict_hit(m.state, m.state.tanks[1], pv, m.rules)
	assert_eq(after["damage"], 36, "52 x 0.7 = 36.4")
	assert_eq(after["result"], before["result"])
	assert_eq(after["pen"], before["pen"])


# --- worth and bounty --------------------------------------------------------------------------------------------------------

func test_stat_items_count_with_their_full_price_in_worth_and_bounty() -> void:
	var m := _match()
	_rich(m)
	var t := m.state.tanks[0]
	var base := Economy.worth_of(m.state, t)
	var sale_before := Economy.family_sale_worth(m.state, t, "pz2")
	_buy(m, "assault_kit_2")   # full price 1900
	assert_eq(Economy.worth_of(m.state, t), base + 1900)
	_buy(m, "sandbags")
	assert_eq(Economy.worth_of(m.state, t), base + 1900 + 350)
	var rules := m.state.economy
	assert_eq(Economy.bounty_of(m.state, t), rules.bounty_base + ((base + 2250) * rules.bounty_worth_permille + 500) / 1000)
	assert_eq(Economy.family_sale_worth(m.state, t, "pz2"), sale_before, "the tank sale value does not include the items")
	_buy(m, "repair_kit")
	assert_eq(Economy.worth_of(m.state, t), base + 2250, "a repair kit is not counted, as before")


func test_a_combined_item_is_worth_the_same_as_its_parts_plus_the_recipe() -> void:
	var m := _match()
	_rich(m)
	var t := m.state.tanks[0]
	var base := Economy.worth_of(m.state, t)
	_buy_all(m, ["sandbags", "track_links"])
	assert_eq(Economy.worth_of(m.state, t), base + 700)
	_buy(m, "assault_kit")
	assert_eq(Economy.worth_of(m.state, t), base + 1000, "700 of parts + the 300 recipe")


# --- offers and inventory ---------------------------------------------------------------------------------------------------

func test_the_offers_describe_what_this_tank_pays() -> void:
	var m := _match()
	_rich(m, 700)
	_buy(m, "sandbags")
	var t := m.state.tanks[0]
	var by_id := {}
	for o in Shop.item_offers(m.state, _db, t):
		by_id[o["id"]] = o
	var kit: Dictionary = by_id["assault_kit"]
	assert_eq(kit["full_price"], 1000)
	assert_eq(kit["price"], 1000)
	assert_eq(kit["cost"], 650)
	assert_eq(kit["consumes"], [0])
	assert_eq(kit["components"], ["sandbags", "track_links"])
	assert_eq(kit["next"], "assault_kit_2")
	assert_eq(kit["from"], "")
	assert_eq(kit["level"], 1)
	assert_eq(kit["stats"], {"hp": {"flat": 0.0, "pct": 0.12}, "armour": {"flat": 0.0, "pct": 0.12}})
	assert_eq(kit["reason"], "gold", "350 gold left, the combine costs 650")
	var lvl: Dictionary = by_id["spall_liners_3"]
	assert_eq([lvl["level"], lvl["from"], lvl["next"], lvl["cost"], lvl["full_price"]], [3, "spall_liners_2", "", 2100, 2100])
	assert_eq(by_id["sandbags"]["reason"], "owned")
	assert_eq(by_id["sandbags"]["carried"], 1)
	assert_eq(by_id["sandbags"]["cost"], 350)
	var rk: Dictionary = by_id["repair_kit"]
	assert_eq([rk["level"], rk["stats"], rk["components"], rk["cost"], rk["consumes"]], [0, {}, [], 150, []])
	var inv := Shop.inventory(m.state, t)[0]
	assert_eq([inv["item"], inv["level"], inv["passive"], inv["sell_value"]], ["sandbags", 1, true, 175])
	assert_eq(inv["stats"], {"hp": {"flat": 60.0, "pct": 0.0}})
	assert_eq(Shop.inventory(m.state, t)[1]["level"], 0)


# --- determinism ----------------------------------------------------------------------------------------------------------------

func _script(plan_b: bool = false) -> Dictionary:
	var m := _match()
	var rich := _rich(m)
	_rich(m, 100000, 1)
	var buys := {5: "sandbags", 10: "track_links", 15: "assault_kit", 40: "spall_liners_2", 60: "hardened_cores", 65: "hot_loads", 70: "tank_hunter_rounds",
			90: "engine_tune"}
	if plan_b:
		buys[90] = "turret_drive"
	for i in 400:
		var cmds: Dictionary = {}
		if buys.has(i):
			cmds[0] = EconomyTestUtil.shop_cmd("buy_item", "", str(buys[i]))
		if i == 120:
			cmds[0] = EconomyTestUtil.shop_cmd("sell_item", "", "", 1)
		if i == 150:
			cmds[1] = EconomyTestUtil.shop_cmd("buy_item", "", "sandbags")
		if i > 200:   # a little fighting: both tanks fire at each other
			var fire := TankCommand.make(0.0, 0.0, m.state.tanks[1 - (i % 2)].pos, true)
			cmds[i % 2] = fire
		m.step(cmds)
	return {"hash": m.state_hash(), "events": m.event_log.size(), "slots": rich.slot_item.duplicate(), "hp": m.state.tanks[0].max_hp}


func test_a_scripted_match_with_item_buys_is_deterministic() -> void:
	var a := _script()
	var b := _script()
	assert_eq(a["hash"], b["hash"])
	assert_eq(a["events"], b["events"])
	assert_eq(a["slots"], b["slots"])
	assert_ne(a["slots"], ["", "", "", "", "", ""] as Array[String], "the script did buy")
	assert_ne(_script(true)["hash"], a["hash"], "another purchase plan is another match")

extends GutTest
## The shop of the tank upgrade tree, part A (progression overhaul 1b-1d; sim/economy/shop.gd): the XP path of a configuration / gun
## entry (tank XP + gold fee, reason `xp`), `sell_tank`, no tier timers, worth and bounty with fees and `free_tank_price`, the new offer
## fields. Lanes_01; tank 0 = Germany (`pz2`, tier 0, at its HQ), tank 1 = Allies (`stuart`).
##
## Data: [method EconomyTestUtil.tree_db] (the frozen snapshot with XP entries on `pz2`, no tier timers, `tank_sell_frac` 0.6,
## `free_tank_price` 600): pz2 `gun_37` configuration 50 XP + 100 gold; in `gun_20` the gun `kwk36_l45_37` 40 XP + 60 gold, `kwk39_l60`
## 80 XP + 120 gold (requires the 37). `stuart` keeps the old gold path (`twin_50` 250). Start gold 250.

var _db: DataDB
var _plain: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.tree_db()
	_plain = EconomyTestUtil.snapshot_db()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _match(db: DataDB = _db, seats: Array = [[0, "pz2"], [1, "stuart"]]) -> Match:
	return EconomyTestUtil.new_match(db, seats, 1, true)


func _shop(m: Match, id: int, action: String, kind: String = "", item: String = "") -> Array[SimEvent]:
	return m.step({id: EconomyTestUtil.shop_cmd(action, kind, item)})


func _check(m: Match, action: String, kind: String, id: String, tank: int = 0) -> String:
	return Shop.check(m.state, m.state.economy.db, m.state.tanks[tank], action, kind, id)


func _reason(events: Array[SimEvent]) -> String:
	var r := EconomyTestUtil.of(events, &"shop_refused")
	return "" if r.is_empty() else str(r[0].data["reason"])


## Gives tank 0 [param xp] tank XP and [param gold] gold.
func _fund(m: Match, xp: float, gold: int) -> OwnedFamily:
	var t := m.state.tanks[0]
	t.econ.gold = gold
	var fam := t.econ.family(t.tank_id)
	fam.xp = xp
	return fam


# --- the XP path --------------------------------------------------------------------------------------------------

func test_an_xp_entry_is_refused_xp_without_enough_tank_xp_whatever_the_gold() -> void:
	var m := _match()
	_fund(m, 49.0, 5000)
	assert_eq(_check(m, "buy_upgrade", "configuration", "gun_37"), "xp", "49 of 50 XP")
	assert_eq(_reason(_shop(m, 0, "buy_upgrade", "configuration", "gun_37")), "xp", "the command says the same")
	assert_eq(_check(m, "buy_upgrade", "gun", "kwk36_l45_37"), "", "49 XP is enough for the 40 XP gun entry")
	_fund(m, 39.9, 5000)
	assert_eq(_check(m, "buy_upgrade", "gun", "kwk36_l45_37"), "xp", "39.9 of 40")
	_fund(m, 40.0, 5000)
	assert_eq(_check(m, "buy_upgrade", "gun", "kwk36_l45_37"), "", "exactly the XP: allowed")


func test_the_xp_boundary_exact_allowed_a_bit_less_refused_and_float_noise_forgiven() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	var fam := _fund(m, 50.0, 5000)
	assert_eq(_check(m, "buy_upgrade", "configuration", "gun_37"), "", "exactly the cost")
	fam.xp = 49.99
	assert_eq(_check(m, "buy_upgrade", "configuration", "gun_37"), "xp", "cost - 0.01")
	fam.xp = 50.0 - 1.0e-9   # accumulated damage fractions can land a hair short of the cost
	assert_ne(fam.xp, 50.0)
	assert_eq(_check(m, "buy_upgrade", "configuration", "gun_37"), "", "float noise is forgiven")
	var events := _shop(m, 0, "buy_upgrade", "configuration", "gun_37")
	assert_eq(_reason(events), "")
	assert_eq(fam.xp, 0.0, "spending clamps at 0, never a tiny negative")
	assert_true(fam.has_xp(0))
	assert_false(fam.has_xp(1))
	assert_true(t.econ.family("pz2").has_config("gun_37"))


func test_an_xp_entry_is_refused_gold_with_the_xp_but_not_the_fee() -> void:
	var m := _match()
	_fund(m, 500.0, 99)
	assert_eq(_check(m, "buy_upgrade", "configuration", "gun_37"), "gold", "fee 100; the old price 300 is not the gate")
	_fund(m, 500.0, 100)
	assert_eq(_check(m, "buy_upgrade", "configuration", "gun_37"), "", "exactly the fee")
	_fund(m, 500.0, 60)
	assert_eq(_check(m, "buy_upgrade", "gun", "kwk36_l45_37"), "", "fee 60, the price 200 is ignored")
	_fund(m, 500.0, 59)
	assert_eq(_check(m, "buy_upgrade", "gun", "kwk36_l45_37"), "gold")


func test_xp_is_tested_before_gold() -> void:
	var m := _match()
	_fund(m, 0.0, 0)
	assert_eq(_check(m, "buy_upgrade", "configuration", "gun_37"), "xp", "no XP and no gold: xp first")
	assert_eq(_check(m, "buy_upgrade", "gun", "kwk36_l45_37"), "xp")


func test_the_reason_order_of_a_configuration_and_a_gun() -> void:
	var m := _match()
	_fund(m, 0.0, 0)
	assert_eq(_check(m, "buy_upgrade", "configuration", "nope"), "unknown")
	m.state.tanks[0].econ.family("pz2").add_config("gun_37")
	assert_eq(_check(m, "buy_upgrade", "configuration", "gun_37"), "owned", "owned before xp")
	# gun: requires before xp
	assert_eq(_check(m, "buy_upgrade", "gun", "kwk39_l60"), "requires", "the 37 mm is not owned: requires before xp / gold")
	assert_eq(_check(m, "buy_upgrade", "gun", "nope"), "unknown")
	m.state.tanks[0].econ.family("pz2").add_gun("gun_20", "kwk36_l45_37")
	assert_eq(_check(m, "buy_upgrade", "gun", "kwk36_l45_37"), "owned", "owned before requires / xp")
	assert_eq(_check(m, "buy_upgrade", "gun", "kwk39_l60"), "xp", "requirement met: now xp, then gold")


func test_out_of_range_comes_first_but_remote_asks_could_it_buy() -> void:
	var m := _match()
	_fund(m, 500.0, 5000)
	m.state.tanks[0].pos = Vector2(0, 0)
	assert_eq(_check(m, "buy_upgrade", "configuration", "gun_37"), "out_of_range")
	assert_eq(Shop.check(m.state, _db, m.state.tanks[0], "buy_upgrade", "configuration", "gun_37", -1, true), "")
	var before := m.state.tanks[0].econ.gold
	assert_eq(_reason(_shop(m, 0, "buy_upgrade", "configuration", "gun_37")), "out_of_range")
	assert_eq(m.state.tanks[0].econ.gold, before)
	assert_eq(m.state.tanks[0].econ.family("pz2").xp, 500.0, "nothing was spent")


func test_buying_a_configuration_spends_xp_and_the_fee_and_records_the_fee() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	var fam := _fund(m, 130.0, 250)
	assert_eq(Shop.xp_cost(m.state, _db, t, "buy_upgrade", "configuration", "gun_37"), 50)
	assert_eq(Shop.price(m.state, _db, t, "buy_upgrade", "configuration", "gun_37"), 100, "price = the fee")
	var events := _shop(m, 0, "buy_upgrade", "configuration", "gun_37")
	assert_eq(_reason(events), "")
	assert_eq(fam.xp, 80.0)
	assert_eq(t.econ.gold, 150)
	assert_eq(fam.fees_paid, 100)
	assert_true(fam.has_config("gun_37"))
	assert_eq(t.def.loadout["configuration"], "gun_37", "equipped at once")
	var b := EconomyTestUtil.of(events, &"bought")
	assert_eq(b.size(), 1)
	assert_eq(b[0].data["price"], 100, "price = gold spent")
	assert_eq(b[0].data["xp"], 50)
	assert_eq(b[0].data["fee"], 100)
	assert_eq(b[0].data["family"], "pz2")
	assert_eq(b[0].data["gold"], 150)
	assert_eq(EconomyTestUtil.of(events, &"equipped").size(), 1)


func test_buying_a_gun_entry_spends_xp_and_the_fee_and_the_second_needs_the_first() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	var fam := _fund(m, 130.0, 250)
	assert_eq(_reason(_shop(m, 0, "buy_upgrade", "gun", "kwk39_l60")), "requires")
	var events := _shop(m, 0, "buy_upgrade", "gun", "kwk36_l45_37")
	assert_eq(_reason(events), "")
	assert_eq(fam.xp, 90.0)
	assert_eq(t.econ.gold, 190)
	assert_eq(fam.fees_paid, 60)
	assert_eq(t.def.loadout["gun"], "kwk36_l45_37")
	assert_eq(EconomyTestUtil.of(events, &"bought")[0].data["xp"], 40)
	_shop(m, 0, "buy_upgrade", "gun", "kwk39_l60")
	assert_eq(fam.xp, 10.0)
	assert_eq(t.econ.gold, 70)
	assert_eq(fam.fees_paid, 180)


func test_an_old_path_entry_still_costs_its_gold_price_and_no_xp() -> void:
	var m := _match()
	var t := m.state.tanks[1]   # stuart: no xp keys on its entries
	t.econ.gold = 300
	assert_eq(Shop.xp_cost(m.state, _db, t, "buy_upgrade", "configuration", "twin_50"), 0)
	assert_eq(Shop.price(m.state, _db, t, "buy_upgrade", "configuration", "twin_50"), 250)
	var events := _shop(m, 1, "buy_upgrade", "configuration", "twin_50")
	assert_eq(_reason(events), "")
	assert_eq(t.econ.gold, 50)
	assert_eq(t.econ.family("stuart").fees_paid, 0, "a gold buy is no fee")
	assert_eq(t.econ.family("stuart").xp, 0.0)
	var b := EconomyTestUtil.of(events, &"bought")[0]
	assert_eq(b.data["xp"], 0)
	assert_eq(b.data["fee"], 0)
	assert_eq(b.data["price"], 250)
	t.econ.gold = 100
	var m2 := _match()
	m2.state.tanks[1].econ.gold = 249
	assert_eq(_check(m2, "buy_upgrade", "configuration", "twin_50", 1), "gold", "exactly one short")


func test_free_equip_and_switch_back_cost_nothing_after_an_xp_buy() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	var fam := _fund(m, 130.0, 250)
	_shop(m, 0, "buy_upgrade", "configuration", "gun_37")
	var gold := t.econ.gold
	_shop(m, 0, "equip_config", "", "gun_20")
	_shop(m, 0, "equip_config", "", "gun_37")
	assert_eq(t.econ.gold, gold)
	assert_eq(fam.xp, 80.0)
	assert_eq(fam.fees_paid, 100)


# --- selling a tank -----------------------------------------------------------------------------------------------

## Tank 0 owns pz2 (active, with [param fees] fees paid on it) and pz3 (bought with gold); it stands in [param active].
func _two_tanks(db: DataDB, active: String, fees: int = 0) -> Match:
	var m := _match(db)
	EconomyTestUtil.unlock_all(m)
	var t := m.state.tanks[0]
	t.econ.gold = 5000
	t.econ.family("pz2").fees_paid = fees
	_shop(m, 0, "buy_tank", "", "pz3")
	if active == "pz2":
		_shop(m, 0, "switch_tank", "", "pz2")
	assert_eq(t.tank_id, active)
	return m


func test_selling_returns_the_fraction_of_price_plus_fees() -> void:
	var m := _two_tanks(_db, "pz3", 100)
	var t := m.state.tanks[0]
	assert_eq(Shop.tank_sale_value(m.state, t, "pz2"), 60, "a free starter counts its fees only: 0.6 x (0 + 100)")
	assert_eq(Shop.price(m.state, _db, t, "sell_tank", "", "pz2"), -60)
	var gold := t.econ.gold
	var events := _shop(m, 0, "sell_tank", "", "pz2")
	assert_eq(_reason(events), "")
	assert_eq(t.econ.gold, gold + 60)
	assert_false(t.econ.owns_family("pz2"))
	assert_eq(t.tank_id, "pz3", "the def did not change")
	assert_eq(EconomyTestUtil.of(events, &"bought").size(), 0, "a sale is no `bought`")
	assert_eq(EconomyTestUtil.of(events, &"equipped").size(), 0)


func test_a_free_starter_without_fees_sells_for_nothing_and_selling_it_never_prints_gold() -> void:
	var m := _two_tanks(_db, "pz3")
	var t := m.state.tanks[0]
	assert_eq(Shop.tank_sale_value(m.state, t, "pz2"), 0, "free_tank_price (600) is a bounty base, not money back")
	var before := t.econ.gold
	_shop(m, 0, "sell_tank", "", "pz2")
	_shop(m, 0, "buy_tank", "", "pz2")   # price 0
	assert_eq(t.econ.gold, before, "sell + re-buy of a free starter: no gold gained")
	# with fees F paid: the loop pays floor(0.6 F) once, then the fees are gone and the loop pays 0
	var fam := t.econ.family("pz2")
	fam.fees_paid = 100
	_shop(m, 0, "switch_tank", "", "pz3")
	before = t.econ.gold
	_shop(m, 0, "sell_tank", "", "pz2")
	_shop(m, 0, "buy_tank", "", "pz2")
	assert_eq(t.econ.gold, before + 60, "floor(0.6 x 100)")
	assert_eq(t.tank_id, "pz2")
	assert_eq(Economy.worth_of(m.state, t), 600, "the bounty of a fresh starter still uses free_tank_price")
	assert_eq(Economy.bounty_of(m.state, t), 100 + 60)
	_shop(m, 0, "switch_tank", "", "pz3")
	before = t.econ.gold
	_shop(m, 0, "sell_tank", "", "pz2")
	_shop(m, 0, "buy_tank", "", "pz2")
	assert_eq(t.econ.gold, before, "second loop: nothing")


func test_the_sale_value_counts_fees_and_floors() -> void:
	var m := _two_tanks(_db, "pz3", 100)
	var t := m.state.tanks[0]
	assert_eq(Shop.tank_sale_value(m.state, t, "pz2"), 60, "0.6 x (0 + 100)")
	t.econ.family("pz2").fees_paid = 1
	assert_eq(Shop.tank_sale_value(m.state, t, "pz2"), 0, "floor(0.6 x 1 = 0.6)")
	t.econ.family("pz2").fees_paid = 4
	assert_eq(Shop.tank_sale_value(m.state, t, "pz2"), 2, "floor(0.6 x 4 = 2.4)")
	var m2 := _two_tanks(_db, "pz2")
	assert_eq(Shop.tank_sale_value(m2.state, m2.state.tanks[0], "pz3"), 540, "a priced tank: 0.6 x 900")
	m2.state.tanks[0].econ.family("pz3").fees_paid = 55
	assert_eq(Shop.tank_sale_value(m2.state, m2.state.tanks[0], "pz3"), 573, "0.6 x (900 + 55)")
	assert_eq(Economy.family_worth(m2.state, m2.state.tanks[0], "pz2"), 600, "the bounty base of the starter stays 600")


func test_the_sale_event_and_what_is_lost() -> void:
	var m := _two_tanks(_db, "pz3", 100)
	var t := m.state.tanks[0]
	t.econ.family("pz2").xp = 33.5
	t.econ.family("pz2").add_config("gun_37")
	var gold := t.econ.gold
	var events := _shop(m, 0, "sell_tank", "", "pz2")
	var sold := EconomyTestUtil.of(events, &"sold")
	assert_eq(sold.size(), 1)
	assert_eq(sold[0].data, {"tank": 0, "action": "sell_tank", "kind": "tank", "id": "pz2", "family": "pz2",
			"gold_gained": 60, "gold": gold + 60, "xp_lost": 33.5})
	assert_null(t.econ.family("pz2"))
	_shop(m, 0, "switch_tank", "", "pz3")   # still pz3: owned and active
	_shop(m, 0, "buy_tank", "", "pz2")
	var fresh := t.econ.family("pz2")
	assert_eq(fresh.xp, 0.0, "bought again: no XP")
	assert_eq(fresh.fees_paid, 0)
	assert_false(fresh.has_config("gun_37"), "and no upgrades")


func test_sell_tank_refusals_in_order() -> void:
	var m := _two_tanks(_db, "pz3")
	assert_eq(_check(m, "sell_tank", "", "pz3"), "active")
	assert_eq(_check(m, "sell_tank", "", "pz4g"), "not_owned")
	assert_eq(_check(m, "sell_tank", "", "no_such_tank"), "unknown")
	assert_eq(_check(m, "sell_tank", "", "pz2"), "")
	assert_eq(_reason(_shop(m, 0, "sell_tank", "", "pz3")), "active")
	assert_true(m.state.tanks[0].econ.owns_family("pz3"), "nothing sold")
	var t := m.state.tanks[0]
	t.pos = Vector2(0, 0)
	assert_eq(_check(m, "sell_tank", "", "pz2"), "out_of_range")
	t.pos = Vector2(-245, 0)
	t.alive = false
	assert_eq(_check(m, "sell_tank", "", "pz2"), "dead")
	assert_eq(Shop.price(m.state, _db, t, "sell_tank", "", "pz3"), 0, "the active tank has no sale price")
	assert_eq(Shop.price(m.state, _db, t, "sell_tank", "", "pz4g"), 0)


func test_the_last_family_cannot_be_sold() -> void:
	var m := _two_tanks(_db, "pz3")
	var t := m.state.tanks[0]
	# unreachable in play (the active family is always owned), so corrupt the record to test the rule
	t.econ.owned = {"pz2": t.econ.owned["pz2"]}
	assert_eq(_check(m, "sell_tank", "", "pz2"), "last")


func test_tanks_cannot_be_sold_without_tank_sell_frac() -> void:
	var m := _match(_plain)
	EconomyTestUtil.unlock_all(m)
	var t := m.state.tanks[0]
	t.econ.gold = 5000
	_shop(m, 0, "buy_tank", "", "pz3")
	assert_eq(m.state.economy.tank_sell_frac, -1.0)
	assert_eq(_check(m, "sell_tank", "", "pz2"), "unknown")
	assert_eq(Shop.price(m.state, _plain, t, "sell_tank", "", "pz2"), 0)
	assert_eq(Shop.tank_sale_value(m.state, t, "pz2"), 0)
	assert_eq(_reason(_shop(m, 0, "sell_tank", "", "pz2")), "unknown")
	assert_true(t.econ.owns_family("pz2"))


# --- no tier timers -----------------------------------------------------------------------------------------------

func test_without_timers_every_tier_is_buyable_with_gold_at_tick_zero() -> void:
	var m := _match()
	assert_false(m.state.economy.tier_timers)
	for tier in 6:
		assert_true(Economy.tier_unlocked(m.state, tier), "tier %d" % tier)
		assert_eq(Economy.tier_unlock_in_s(m.state, tier), 0.0)
	assert_false(Economy.tier_unlocked(m.state, 6))
	assert_eq(Economy.tier_unlock_in_s(m.state, 6), -1.0)
	var t := m.state.tanks[0]
	t.econ.gold = 3200
	assert_eq(m.state.tick, 0)
	assert_eq(_check(m, "buy_tank", "", "tiger1"), "", "tier 3 at tick 0")
	t.econ.gold = 3199
	assert_eq(_check(m, "buy_tank", "", "tiger1"), "gold", "only gold gates it")
	for o in Shop.tank_offers(m.state, _db, t):
		assert_eq(o["unlock_in_s"], 0.0)
		assert_ne(o["reason"], "tier_locked")


func test_all_zero_timers_mean_no_timers() -> void:
	var db := EconomyTestUtil.snapshot_edited_db(func(files: Dictionary) -> void:
		(files["economy.json"] as Dictionary)["tier_unlock_min"] = [0, 0, 0, 0, 0, 0])
	var m := _match(db)
	assert_false(m.state.economy.tier_timers)
	assert_true(Economy.tier_unlocked(m.state, 4))
	assert_eq(Economy.tier_unlock_in_s(m.state, 4), 0.0)


func test_with_timers_nothing_changes() -> void:
	var m := _match(_plain)
	assert_true(m.state.economy.tier_timers)
	assert_true(Economy.tier_unlocked(m.state, 0))
	assert_false(Economy.tier_unlocked(m.state, 1))
	assert_almost_eq(Economy.tier_unlock_in_s(m.state, 1), 180.0, 0.001)
	m.state.tanks[0].econ.gold = 5000
	assert_eq(_check(m, "buy_tank", "", "pz3"), "tier_locked")


# --- worth and bounty ------------------------------------------------------------------------------------------------

func test_worth_is_the_free_tank_price_plus_fees_and_bounty_follows() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	assert_eq(Economy.worth_of(m.state, t), 600, "price 0 counts as free_tank_price")
	assert_eq(Economy.bounty_of(m.state, t), 100 + 60, "base 100 + 0.1 x 600")
	var fam := _fund(m, 130.0, 250)
	_shop(m, 0, "buy_upgrade", "configuration", "gun_37")
	assert_eq(fam.fees_paid, 100)
	assert_eq(Economy.worth_of(m.state, t), 700, "the configuration's old price 300 is not counted: 600 + the fee 100")
	assert_eq(Economy.bounty_of(m.state, t), 100 + 70)
	_shop(m, 0, "equip_config", "", "gun_20")
	_fund(m, 130.0, 250)
	_shop(m, 0, "buy_upgrade", "gun", "kwk36_l45_37")
	assert_eq(Economy.worth_of(m.state, t), 760)


func test_worth_of_a_priced_tank_and_old_path_upgrades() -> void:
	var m := _match()
	var s := m.state.tanks[1]
	assert_eq(Economy.worth_of(m.state, s), 600)
	s.econ.gold = 300
	_shop(m, 1, "buy_upgrade", "configuration", "twin_50")
	assert_eq(Economy.worth_of(m.state, s), 850, "600 + the old price 250 (no fee, no XP)")
	assert_eq(Economy.family_worth(m.state, s, "stuart"), 850)
	var m2 := _two_tanks(_db, "pz3")
	assert_eq(Economy.worth_of(m2.state, m2.state.tanks[0]), 900)
	assert_eq(Economy.family_worth(m2.state, m2.state.tanks[0], "pz2"), 600, "any owned family, not just the active one")
	assert_eq(Economy.family_worth(m2.state, m2.state.tanks[0], "pz4g"), 1500, "not owned: the base")


func test_old_data_worth_and_bounty_are_unchanged() -> void:
	var m := _match(_plain, [[0, "pz4g", {"configuration": "long_75"}], [1, "stuart"]])
	assert_false(m.state.economy.tank_xp_on)
	assert_eq(Economy.worth_of(m.state, m.state.tanks[0]), 1900, "1500 + long_75 400")
	assert_eq(Economy.worth_of(m.state, m.state.tanks[1]), 0, "free starter, no free_tank_price")
	assert_eq(Economy.bounty_of(m.state, m.state.tanks[1]), 100)


# --- offers ------------------------------------------------------------------------------------------------------------

func test_upgrade_offers_carry_xp_fee_slot_tag_and_the_tank_xp() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	_fund(m, 42.5, 250)
	var o := Shop.upgrade_offers(m.state, _db, t)
	assert_eq(o["tank_xp"], 42.5)
	var cfgs: Array = o["configurations"]
	var stock: Dictionary = cfgs[0]
	assert_eq(stock["id"], "gun_20")
	assert_eq([stock["xp"], stock["fee"], stock["slot"], stock["tag"]], [0, 0, "stock", ""])
	var g37: Dictionary = cfgs[1]
	assert_eq([g37["xp"], g37["fee"], g37["price"], g37["slot"], g37["tag"]], [50, 100, 100, "upgrade", "invented"])
	assert_eq(g37["reason"], "xp")
	var guns: Array = o["guns"]
	assert_eq(guns.size(), 3)
	assert_eq([guns[0]["slot"], guns[0]["xp"]], ["stock", 0])
	assert_eq([guns[1]["id"], guns[1]["xp"], guns[1]["fee"], guns[1]["price"], guns[1]["slot"], guns[1]["tag"]],
			["kwk36_l45_37", 40, 60, 60, "option", "real"])
	assert_eq([guns[2]["slot"], guns[2]["tag"], guns[2]["requires"]], ["option", "", "kwk36_l45_37"], "slot defaults to option")
	for key in ["kind", "id", "name", "price", "owned", "equipped", "planned", "requires", "action", "reason"]:
		assert_true(stock.has(key), "old key %s kept" % key)


func test_upgrade_offers_of_old_data_have_zero_xp_and_the_old_price() -> void:
	var m := _match(_plain)
	var o := Shop.upgrade_offers(m.state, _plain, m.state.tanks[0])
	assert_eq(o["tank_xp"], 0.0)
	var g37: Dictionary = o["configurations"][1]
	assert_eq([g37["price"], g37["xp"], g37["fee"], g37["slot"]], [300, 0, 0, "option"])


func test_tank_offers_carry_sell_value_and_reason() -> void:
	var m := _two_tanks(_db, "pz3", 100)
	var t := m.state.tanks[0]
	var by_id: Dictionary = {}
	for o in Shop.tank_offers(m.state, _db, t):
		by_id[o["family"]] = o
	assert_eq(by_id["pz2"]["sell_value"], 60)
	assert_eq(by_id["pz2"]["sell_reason"], "")
	assert_eq(by_id["pz3"]["sell_value"], 0, "the active one is not for sale")
	assert_eq(by_id["pz3"]["sell_reason"], "active")
	assert_eq(by_id["pz4g"]["sell_value"], 0)
	assert_eq(by_id["pz4g"]["sell_reason"], "not_owned")
	assert_eq(by_id["pz2"]["unlock_in_s"], 0.0)
	var plain := _match(_plain)
	for o in Shop.tank_offers(plain.state, _plain, plain.state.tanks[0]):
		assert_eq(o["sell_value"], 0, "no tank_sell_frac: nothing sells")

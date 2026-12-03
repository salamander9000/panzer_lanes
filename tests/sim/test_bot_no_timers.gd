extends GutTest
## The match bots on data without tier timers (progression overhaul 1b-1d part A): `Economy.tier_unlock_in_s` is 0.0 everywhere, so
## [method BotShopper.reserve_gold] keeps the price of the tank the bot saves for once that price is within `shop_save_window_s` of
## passive income (task timers-off: reserving at all times stopped every item and most upgrade buys), and the bots still send only
## what `Shop.check` accepts. Data: [method EconomyTestUtil.tree_db] (XP entries on `pz2`, no timers).


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func test_without_timers_the_reserve_starts_when_the_next_tank_is_in_reach_and_nothing_is_refused() -> void:
	var db := EconomyTestUtil.tree_db()
	var setup := MatchSeats.make_setup(db, "lanes_01", 1, ["germany", "allies"])
	var m := Match.new(db, setup, 1, true)
	var bots: Array[MatchBot] = []
	for seat in m.state.tanks.size():
		bots.append(MatchBot.new(db, m, seat, "normal"))
	for u in m.state.units:
		u.reload_left_s = 1.0e9
	var shopper: BotShopper = bots[0].shopper
	assert_false(m.state.economy.tier_timers)
	m.state.tanks[0].econ.gold = 500   # a tier 1 tank (>= 800) is the next plan step and out of reach: it saves for it
	var refused := 0
	var reserved := false
	for i in 60:
		var cmds: Dictionary = {}
		for b in bots:
			cmds[b.seat_id] = b.command_for_tick(m)
		var ev := m.step(cmds)
		refused += SimTestUtil.of_type(ev, &"shop_refused").size()
		if shopper.reserve_gold(m.state, m.state.tanks[0].econ.gold) > 0:
			reserved = true
	assert_eq(refused, 0)
	assert_false(reserved, "500 gold + 90 s of passive income (2 / s) is short of the tank: no reserve, upgrades and items stay open")
	var cost: int = shopper._save_cost
	assert_gt(cost, 680, "it saves for a tank out of reach of 500 + 180")
	var pays := 90   # shop_save_window_s 90 at 1 passive payment per second
	var passive := Economy.passive_amount(m.state)
	assert_eq(shopper.reserve_gold(m.state, cost - passive * pays), cost, "exactly in reach of the window's passive income")
	assert_eq(shopper.reserve_gold(m.state, cost - passive * pays - 1), 0, "one gold short")
	assert_eq(shopper.reserve_gold(m.state, cost + 10), cost, "already affordable: kept for the tank")

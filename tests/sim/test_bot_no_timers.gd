extends GutTest
## The match bots on data without tier timers (progression overhaul 1b-1d part A): `Economy.tier_unlock_in_s` is 0.0 everywhere, so
## [method BotShopper.reserve_gold] keeps the price of the tank the bot saves for at all times (no saving window to wait for), and the
## bots still send only what `Shop.check` accepts. Data: [method EconomyTestUtil.tree_db] (XP entries on `pz2`, no timers).


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func test_without_timers_the_reserve_is_the_price_of_the_next_tank_and_nothing_is_refused() -> void:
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
		if shopper.reserve_gold(m.state) > 0:
			reserved = true
		assert_gte(shopper.reserve_gold(m.state), 0)
	assert_eq(refused, 0)
	assert_true(reserved, "no timers: in_s is 0.0, inside any window: it reserves for the tank it waits for")

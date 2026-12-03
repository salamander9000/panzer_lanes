extends GutTest
## The bots' stat item buying (match-items; [method BotShopper._stat_item_action], `ai/builds.json` `shop.stat_items`): the goals of the role in
## order, the whole item when it is affordable, else the cheapest affordable missing part (a component, the lower level), a goal done when the
## tank carries it / a higher level / an item built from it, waiting for an unaffordable goal (later goals do not jump the queue), the reserve of
## the tank the bot saves for, slots_full skipped, the repair kit first. Data: [method EconomyTestUtil.items_db] (the snapshot with the first-guess
## stat items: component 350, recipe 300, spall_liners 400 / 700 / 1000, levels 900) with the goals each test names; lanes_01, a `pz3` at its HQ
## (tier 1: the repair kit / item gate `shop_kit_min_tier` 1 is open).

const PINNED_GOALS := {
	"light": ["engine_tune", "tuned_running_gear", "sandbags"],
	"medium": ["tank_hunter_rounds", "spall_liners", "assault_kit"],
	"heavy": ["sandbags", "track_links", "assault_kit", "spall_liners", "spall_liners_2", "assault_kit_2", "spall_liners_3"],
	"td": ["hardened_cores", "ready_rack", "tank_hunter_rounds", "tank_hunter_rounds_2"],
}


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


## A match, its bot shopper and the tank. [param goals]: `role` -> ids; [param items]: the consumables list.
func _setup(role: String, goals: Array, items: Array = [], reserve_plan_tank: Variant = null) -> Dictionary:
	var db := EconomyTestUtil.items_db(func(files: Dictionary) -> void:
		var shop: Dictionary = files["ai/builds.json"]["shop"]
		shop["items"] = items
		shop["stat_items"] = {role: goals}
		if reserve_plan_tank != null:
			shop["stat_items_reserve_plan_tank"] = reserve_plan_tank)
	var m := EconomyTestUtil.new_match(db, [[0, "pz3"], [1, "stuart"]], 1)
	var me := m.state.tanks[0]
	var profile := MatchProfile.from_dict(db.ai("match"), "normal", m.rules.tick_hz)
	var shopper := BotShopper.new(db, profile, "germany", role)
	assert_eq(shopper.errors.size(), 0, str(shopper.errors))
	return {"m": m, "me": me, "shopper": shopper, "db": db}


## Asks the shopper and, when it names an action, sends it as the tank's command for one tick. Returns the action ({} = nothing) .
func _act(s: Dictionary) -> Dictionary:
	var m: Match = s["m"]
	var act: Dictionary = (s["shopper"] as BotShopper)._item_action(m.state, s["me"])   # the item part (next_action puts the tank and upgrades first)
	if not act.is_empty():
		var ev := m.step({0: EconomyTestUtil.shop_cmd(str(act["action"]), str(act["kind"]), str(act["id"]))})
		assert_eq(EconomyTestUtil.of(ev, &"shop_refused").size(), 0, "the bot never sends what the shop refuses: %s" % str(act))
	return act


## Which plan steps the bot buys in a row with [param gold] gold: the ids it buys until it waits.
func _run(s: Dictionary, gold: int, limit: int = 12) -> Array[String]:
	var me: TankState = s["me"]
	me.econ.gold = gold
	var out: Array[String] = []
	for i in limit:
		var act := _act(s)
		if act.is_empty():
			break
		assert_eq(act["action"], "buy_item")
		out.append(str(act["id"]))
	return out


func _carried(s: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for id in (s["me"] as TankState).econ.slot_item:
		if id != "":
			out.append(id)
	return out


func test_every_role_buys_its_first_goal_when_it_has_the_gold() -> void:
	var first := {"light": "engine_tune", "medium": "tank_hunter_rounds", "heavy": "sandbags", "td": "hardened_cores"}
	for role: String in first:
		var s := _setup(role, PINNED_GOALS[role])
		var me: TankState = s["me"]
		me.econ.gold = 1000
		var act := _act(s)
		assert_eq(act.get("id", ""), first[role], "%s buys its first goal" % role)
		assert_true(me.econ.carries_item(first[role]), "%s carries it" % role)


func test_a_combined_goal_is_bought_whole_when_affordable() -> void:
	var s := _setup("medium", ["tank_hunter_rounds"])
	var bought := _run(s, 1000)
	assert_eq(bought, ["tank_hunter_rounds"], "1000 = 350 + 350 + 300: one purchase, both parts in it")
	assert_eq(_carried(s), ["tank_hunter_rounds"])
	assert_eq((s["me"] as TankState).econ.gold, 0)


func test_the_cheapest_missing_component_first_then_the_combine() -> void:
	var s := _setup("medium", ["tank_hunter_rounds"])
	assert_eq(_run(s, 400), ["hardened_cores"], "999 short: a component, the data order breaks the price tie")
	assert_eq(_run(s, 400), ["hot_loads"], "the other component: 50 gold + 400 left, 350 paid")
	assert_eq(_carried(s), ["hardened_cores", "hot_loads"])
	assert_eq(_run(s, 299), [], "the recipe costs 300: it waits")
	assert_eq(_run(s, 300), ["tank_hunter_rounds"], "then the combine, which eats both parts")
	assert_eq(_carried(s), ["tank_hunter_rounds"], "the combine freed the slots")


func test_a_level_goal_buys_its_lower_level_first_when_short() -> void:
	var s := _setup("heavy", ["spall_liners_2"])
	assert_eq(_run(s, 500), ["spall_liners"], "1100 for both: the lower level (400) first")
	assert_eq(_run(s, 699), [], "level II costs 700")
	assert_eq(_run(s, 700), ["spall_liners_2"])
	assert_eq(_carried(s), ["spall_liners_2"], "the lower level was consumed")
	assert_eq(_run(s, 5000), [], "the goal is done")
	var s2 := _setup("heavy", ["spall_liners_2"])
	assert_eq(_run(s2, 1100), ["spall_liners_2"], "affordable whole: one purchase")


func test_an_unaffordable_goal_is_waited_for_later_goals_do_not_jump_the_queue() -> void:
	var s := _setup("heavy", ["spall_liners", "sandbags"])
	assert_eq(_run(s, 399), [], "spall_liners (400) is next; sandbags (350) would be affordable but must wait")
	assert_eq(_run(s, 400), ["spall_liners"])
	assert_eq(_run(s, 350), ["sandbags"], "then the next goal")


func test_a_goal_built_into_another_item_is_done_and_never_bought_again() -> void:
	var s := _setup("heavy", PINNED_GOALS["heavy"])
	var bought := _run(s, 100000, 30)
	assert_eq(bought, ["sandbags", "track_links", "assault_kit", "spall_liners", "spall_liners_2", "assault_kit_2", "spall_liners_3"],
			"parts, their combine, the lines level by level: nothing twice")
	assert_eq(_carried(s), ["assault_kit_2", "spall_liners_3"])
	assert_eq(_run(s, 100000), [], "everything done")


func test_goals_met_by_a_higher_level_are_skipped() -> void:
	var s := _setup("heavy", ["spall_liners", "assault_kit", "sandbags"])
	var me: TankState = s["me"]
	me.econ.gold = 100000
	for id in ["spall_liners", "spall_liners_2", "spall_liners_3", "assault_kit", "assault_kit_2"]:
		(s["m"] as Match).step({0: EconomyTestUtil.shop_cmd("buy_item", "", id)})
	assert_eq(_carried(s), ["spall_liners_3", "assault_kit_2"])
	assert_eq(_run(s, 100000), [], "spall_liners and assault_kit are held at a higher level, sandbags sits inside assault_kit_2")


func test_the_reserve_of_the_tank_it_saves_for_is_kept() -> void:
	var s := _setup("light", ["engine_tune"])
	var shopper: BotShopper = s["shopper"]
	EconomyTestUtil.unlock_all(s["m"])
	shopper._save_tier = 1
	shopper._save_cost = 1500
	var me: TankState = s["me"]
	me.econ.gold = 1849
	# next_action recomputes the saving target from the plan, so ask the item part directly with the reserve of the tank
	assert_eq(shopper.reserve_gold(s["m"].state, me.econ.gold), 1500)
	assert_eq(shopper._item_action((s["m"] as Match).state, me), {}, "1849 - 1500 = 349 < 350: nothing")
	me.econ.gold = 1850
	assert_eq(shopper._item_action((s["m"] as Match).state, me).get("id", ""), "engine_tune", "exactly the price above the reserve")


func test_the_reserve_holds_back_a_part_too() -> void:
	var s := _setup("medium", ["tank_hunter_rounds"])
	var shopper: BotShopper = s["shopper"]
	EconomyTestUtil.unlock_all(s["m"])
	shopper._save_tier = 1
	shopper._save_cost = 1000
	var me: TankState = s["me"]
	me.econ.gold = 1300
	assert_eq(shopper._item_action((s["m"] as Match).state, me), {}, "300 spare: no component (350), no whole (1000)")
	me.econ.gold = 1350
	assert_eq(shopper._item_action((s["m"] as Match).state, me).get("id", ""), "hardened_cores")


func test_with_the_switch_a_stat_item_uses_only_gold_above_the_plan_tank_from_the_first_tick() -> void:
	# far from the tier unlock: reserve_gold is 0 (the saving window has not started), the plan tank costs 1500
	var off := _setup("light", ["engine_tune"], ["repair_kit"])
	var on := _setup("light", ["engine_tune"], ["repair_kit"], true)
	for s: Dictionary in [off, on]:
		var shopper: BotShopper = s["shopper"]
		shopper._save_tier = 1
		shopper._save_cost = 1500
		assert_eq(shopper.reserve_gold((s["m"] as Match).state, 400), 0, "outside the saving window")
	var me_off: TankState = off["me"]
	me_off.econ.gold = 400
	assert_eq((off["shopper"] as BotShopper)._item_action((off["m"] as Match).state, me_off).get("id", ""), "repair_kit", "kit first")
	var me: TankState = on["me"]
	var shopper_on: BotShopper = on["shopper"]
	var state := (on["m"] as Match).state
	me.econ.gold = 400
	assert_eq(shopper_on._item_action(state, me).get("id", ""), "repair_kit", "the consumable keeps the normal rule")
	me.econ.slot_item[0] = "repair_kit"
	me.econ.slot_count[0] = 1
	assert_eq(shopper_on._item_action(state, me), {}, "400 < 1500 + 350: the stat item waits for the tank")
	me.econ.gold = 1849
	assert_eq(shopper_on._item_action(state, me), {}, "1849 - 1500 = 349 < 350")
	me.econ.gold = 1850
	assert_eq(shopper_on._item_action(state, me).get("id", ""), "engine_tune")
	shopper_on._save_tier = -1   # nothing left to save for (the plan is done / capped): the items are free to buy
	shopper_on._save_cost = 0
	me.econ.gold = 400
	assert_eq(shopper_on._item_action(state, me).get("id", ""), "engine_tune")
	# the same bot without the switch (the old rule): the item is bought at once
	var shopper_off: BotShopper = off["shopper"]
	me_off.econ.gold = 400
	me_off.econ.slot_item[0] = "repair_kit"
	me_off.econ.slot_count[0] = 1
	assert_eq(shopper_off._item_action((off["m"] as Match).state, me_off).get("id", ""), "engine_tune", "absent = today's behaviour")


func test_the_switch_is_read_from_the_live_data() -> void:
	var db := EconomyTestUtil.load_db()   # live data on purpose: the shipped bots keep stat items behind the plan tank
	assert_true(bool(db.ai("builds")["shop"].get("stat_items_reserve_plan_tank", false)))


func test_a_goal_the_shop_refuses_for_slots_is_skipped() -> void:
	var s := _setup("heavy", ["spall_liners", "assault_kit"])
	var me: TankState = s["me"]
	me.econ.gold = 100000
	for id in ["sandbags", "track_links", "extra_plating", "reinforced_hull", "capped_shot", "bursting_charge"]:
		(s["m"] as Match).step({0: EconomyTestUtil.shop_cmd("buy_item", "", id)})
	assert_eq(_carried(s).size(), 6, "six slots full")
	assert_eq(Shop.check((s["m"] as Match).state, s["db"], me, "buy_item", "", "spall_liners"), "slots_full")
	assert_eq(_run(s, 100000, 1), ["assault_kit"], "spall_liners is refused for slots, the combine of two held parts frees one")


func test_the_repair_kit_comes_first_and_is_bought_again_after_use() -> void:
	var s := _setup("light", ["engine_tune"], ["repair_kit"])
	assert_eq(_run(s, 1000), ["repair_kit", "engine_tune"])
	var me: TankState = s["me"]
	var slot := me.econ.slot_item.find("repair_kit")
	me.econ.slot_item[slot] = ""
	me.econ.slot_count[slot] = 0
	assert_eq(_run(s, 1000), ["repair_kit"], "a used kit is replaced, the goal stays done")


func test_without_stat_items_in_the_data_nothing_changes() -> void:
	var db := EconomyTestUtil.snapshot_db()
	var m := EconomyTestUtil.new_match(db, [[0, "pz3"], [1, "stuart"]], 1)
	var profile := MatchProfile.from_dict(db.ai("match"), "normal", m.rules.tick_hz)
	var shopper := BotShopper.new(db, profile, "germany", "heavy")
	var me := m.state.tanks[0]
	me.econ.gold = 100000
	EconomyTestUtil.unlock_all(m)
	assert_eq(shopper._stat_item_action(m.state, me, 0), {})


# --- the data and the validator ----------------------------------------------------------------------------------

func _with_stat_items(table: Variant) -> Dictionary:
	return EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		var f: Dictionary = files["items.json"]
		f["slots"] = 6
		f["caps"] = EconomyTestUtil.stat_item_caps()
		(f["items"] as Dictionary).merge(EconomyTestUtil.stat_items(), true)
		files["ai/builds.json"]["shop"]["stat_items"] = table)


func _has(errors: PackedStringArray, part: String) -> bool:
	for e in errors:
		if part in e:
			return true
	return false


func test_the_validator_checks_the_stat_item_goals() -> void:
	var ok := _with_stat_items({"heavy": ["assault_kit", "spall_liners_2"]})
	assert_eq((ok["errors"] as PackedStringArray).size(), 0, str(ok["errors"]))
	var unknown := _with_stat_items({"heavy": ["nope"]})
	assert_true(_has(unknown["errors"], "unknown item id"), str(unknown["errors"]))
	var not_stat := _with_stat_items({"heavy": ["repair_kit"]})
	assert_true(_has(not_stat["errors"], "not a stat item"), str(not_stat["errors"]))
	var bad_role := _with_stat_items({"pilot": ["sandbags"]})
	assert_true(_has(bad_role["errors"], "unknown role"), str(bad_role["errors"]))
	var dup := _with_stat_items({"heavy": ["sandbags", "sandbags"]})
	assert_true(_has(dup["errors"], "duplicate goal"), str(dup["errors"]))
	var not_array := _with_stat_items({"heavy": "sandbags"})
	assert_true(_has(not_array["errors"], "expected an array"), str(not_array["errors"]))
	var not_obj := _with_stat_items(["sandbags"])
	assert_true(_has(not_obj["errors"], "expected an object"), str(not_obj["errors"]))
	var bad_switch := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		files["ai/builds.json"]["shop"]["stat_items_reserve_plan_tank"] = "yes")
	assert_true(_has(bad_switch["errors"], "stat_items_reserve_plan_tank"), str(bad_switch["errors"]))


# live data on purpose: the shipped goals of every roster role validate and name stat items
func test_the_live_data_has_stat_item_goals_for_the_four_plan_roles() -> void:
	var db := EconomyTestUtil.load_db()
	var table: Dictionary = db.ai("builds")["shop"]["stat_items"]
	for role in ["light", "medium", "heavy", "td"]:
		assert_true(table.has(role) and not (table[role] as Array).is_empty(), "goals for %s" % role)

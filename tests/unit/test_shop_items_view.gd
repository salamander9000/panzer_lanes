extends GutTest
## The Items tab of the HQ shop and its pure helpers (game/ui/shop_model.gd items section, game/ui/shop_panel.gd): effect words from `stats`, the
## summed bonus, the groups (recipe rows, parts, chains, consumables), the state and footer of each offer, and the panel built over a real match
## (the snapshot's stat items, [method EconomyTestUtil.snapshot_db]). Rules are tested in tests/sim/test_stat_items.gd.

var _db: DataDB
var _cfg: Dictionary   # hud.json shop.items
var _shop: Dictionary  # hud.json shop
var _hud: Dictionary   # hud.json (the live view data: the snapshot db is for the rules)


func before_all() -> void:
	_db = EconomyTestUtil.snapshot_db()
	var real := DataDB.new()
	assert_eq(real.load_dir("res://data"), PackedStringArray())
	_hud = real.view("hud")
	_shop = _hud["shop"]
	_cfg = _shop["items"]


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _match() -> Match:
	return EconomyTestUtil.new_match(_db, [[0, "pz2"], [1, "stuart"]], 1)


func _buy(m: Match, id: String) -> void:
	m.state.tanks[0].econ.gold = maxi(m.state.tanks[0].econ.gold, 20000)
	var ev := m.step({0: EconomyTestUtil.shop_cmd("buy_item", "", id)})
	assert_eq(EconomyTestUtil.of(ev, &"shop_refused").size(), 0, "buying %s" % id)


func _offer(m: Match, id: String) -> Dictionary:
	for o in Shop.item_offers(m.state, _db, m.state.tanks[0]):
		if o["id"] == id:
			return o
	return {}


# --- words ---------------------------------------------------------------------------------------------------------------------

func test_effect_text_reads_the_stats_in_plain_numbers() -> void:
	assert_eq(ShopModel.effect_text({"hp": {"flat": 60}}, _cfg), "+60 HP")
	assert_eq(ShopModel.effect_text({"armour": {"pct": 0.08}}, _cfg), "+8 % armour")
	assert_eq(ShopModel.effect_text({"damage_taken": {"pct": -0.1}}, _cfg), "-10 % damage taken")
	assert_eq(ShopModel.effect_text({"reload": {"pct": -0.06}}, _cfg), "reload -6 %")
	assert_eq(ShopModel.effect_text({"pen": {"flat": 8}}, _cfg), "+8 mm pen")
	assert_eq(ShopModel.effect_text({"speed": {"pct": 0.06}}, _cfg), "+6 % speed")
	assert_eq(ShopModel.effect_text({}, _cfg), "", "no stats, no text")


func test_effect_text_orders_stats_by_the_data_and_splits_flat_and_pct() -> void:
	var s := {"traverse": {"pct": 0.2}, "speed": {"pct": 0.08}, "hull_turn": {"pct": 0.1}}
	assert_eq(ShopModel.effect_text(s, _cfg), "+8 % speed, +10 % hull turn, +20 % turret traverse", "stat_order, not insertion order")
	assert_eq(ShopModel.effect_text({"armour": {"flat": 8, "pct": 0.05}}, _cfg), "+8 mm armour, +5 % armour", "flat first, then pct")
	assert_eq(ShopModel.effect_text({"hp": {"pct": 0.12}, "armour": {"pct": 0.12}}, _cfg), "+12 % armour, +12 % HP")


func test_effect_numbers_edge_cases() -> void:
	assert_eq(ShopModel.signed_number(0.0), "0")
	assert_eq(ShopModel.signed_number(6.5), "+6.5")
	assert_eq(ShopModel.signed_number(-6.0), "-6")
	assert_eq(ShopModel.signed_number(0.18 * 100.0), "+18", "float noise is rounded away")
	assert_eq(ShopModel.effect_text({"hp": {"pct": 0.065}}, _cfg), "+6.5 % HP")
	assert_eq(ShopModel.effect_text({"hp": {"flat": 0}}, _cfg), "", "a zero part says nothing")
	assert_eq(ShopModel.effect_text({"mystery": {"flat": 3}}, _cfg), "+3 mystery", "an unknown stat still shows itself")


func test_every_stat_of_the_live_items_has_a_text() -> void:
	var real := DataDB.new()
	real.load_dir("res://data")
	var effects: Dictionary = _cfg["effects"]
	for id: String in real.items()["items"]:
		var it: Dictionary = real.items()["items"][id]
		for stat: String in it.get("stats", {}):
			assert_true(effects.has(stat), "%s: stat %s has an effect text" % [id, stat])
			for form: String in (it["stats"][stat] as Dictionary):
				assert_true((effects[stat] as Dictionary).has(form), "%s: %s.%s" % [id, stat, form])


func test_sum_stats_adds_per_stat_and_drops_what_cancels() -> void:
	var inv: Array[Dictionary] = [
		{"item": "a", "count": 1, "stats": {"hp": {"flat": 60}, "armour": {"pct": 0.08}}},
		{"item": "b", "count": 1, "stats": {"hp": {"pct": 0.1}, "armour": {"pct": 0.12}}},
		{"item": "", "count": 0, "stats": {}},
		{"item": "c", "count": 1, "stats": {"reload": {"pct": -0.06}}},
		{"item": "d", "count": 1, "stats": {"reload": {"pct": 0.06}}},
	]
	var sum := ShopModel.sum_stats(inv)
	assert_eq(float(sum["hp"]["flat"]), 60.0)
	assert_almost_eq(float(sum["hp"]["pct"]), 0.1, 0.0001)
	assert_almost_eq(float(sum["armour"]["pct"]), 0.2, 0.0001)
	assert_false(sum.has("reload"), "-6 % and +6 % cancel")
	assert_eq(ShopModel.bonus_lines(inv, _cfg), ["+20 % armour", "+60 HP", "+10 % HP"] as Array[String])
	assert_eq(ShopModel.bonus_lines([] as Array[Dictionary], _cfg), [] as Array[String])


# --- states and footers ----------------------------------------------------------------------------------------------------------

func test_item_state_follows_the_sims_reason() -> void:
	assert_eq(ShopModel.item_state({"reason": "", "carried": 0}), ShopModel.BUYABLE)
	assert_eq(ShopModel.item_state({"reason": "owned", "carried": 1}), ShopModel.HELD)
	assert_eq(ShopModel.item_state({"reason": "owned", "carried": 0}), ShopModel.HIGHER, "owned without a stack = a higher level is carried")
	assert_eq(ShopModel.item_state({"reason": "gold", "carried": 0}), ShopModel.LOCKED)
	assert_eq(ShopModel.item_state({"reason": "slots_full", "carried": 0}), ShopModel.LOCKED)
	assert_eq(ShopModel.item_look(ShopModel.HELD), ShopModel.ACTIVE)
	assert_eq(ShopModel.item_look(ShopModel.HIGHER), ShopModel.LOCKED)
	assert_eq(ShopModel.item_look(ShopModel.BUYABLE), ShopModel.BUYABLE)


func test_footer_says_the_price_this_tank_pays_and_what_it_uses() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	var texts: Dictionary = _cfg["texts"]
	var reasons: Dictionary = _shop["reasons"]
	t.econ.gold = 2000
	var inv := Shop.inventory(m.state, t)
	assert_eq(ShopModel.item_line(_offer(m, "sandbags"), 2000, texts, reasons, inv), "350 gold")
	assert_eq(ShopModel.item_line(_offer(m, "assault_kit"), 2000, texts, reasons, inv), "1000 gold", "from scratch: 300 recipe + 350 + 350")
	_buy(m, "sandbags")
	t.econ.gold = 2000
	inv = Shop.inventory(m.state, t)
	assert_eq(ShopModel.item_line(_offer(m, "sandbags"), 2000, texts, reasons, inv), "in slot 1", "a held part says where it is")
	var kit := _offer(m, "assault_kit")
	assert_eq(ShopModel.item_line(kit, 2000, texts, reasons, inv), "650 gold, uses Sandbags", "recipe 300 + the missing 350")
	assert_eq(kit["full_price"], 1000)
	assert_true(ShopModel.item_tip(kit, texts, inv).contains("Uses Sandbags"), ShopModel.item_tip(kit, texts, inv))
	assert_true(ShopModel.item_tip(kit, texts, inv).contains("1000"), "the tip names the full price")
	_buy(m, "track_links")
	t.econ.gold = 2000
	inv = Shop.inventory(m.state, t)
	assert_eq(ShopModel.item_line(_offer(m, "assault_kit"), 2000, texts, reasons, inv), "300 gold, uses 2 parts")
	t.econ.gold = 100
	assert_eq(ShopModel.item_line(_offer(m, "assault_kit"), 100, texts, reasons, inv), "need 200 more", "the gap is cost - gold, not full price - gold")


func test_footer_for_levels_a_higher_level_and_a_full_inventory() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	var texts: Dictionary = _cfg["texts"]
	var reasons: Dictionary = _shop["reasons"]
	_buy(m, "spall_liners")
	_buy(m, "spall_liners_2")
	t.econ.gold = 5000
	var inv := Shop.inventory(m.state, t)
	assert_eq(ShopModel.item_line(_offer(m, "spall_liners"), 5000, texts, reasons, inv), "higher level owned")
	assert_eq(ShopModel.item_state(_offer(m, "spall_liners")), ShopModel.HIGHER)
	assert_eq(ShopModel.item_line(_offer(m, "spall_liners_2"), 5000, texts, reasons, inv), "in slot 1", "level 2 took the slot of level 1")
	assert_eq(ShopModel.item_line(_offer(m, "spall_liners_3"), 5000, texts, reasons, inv), "1000 gold, uses Spall liners II")
	var full := ["sandbags", "extra_plating", "capped_shot", "bursting_charge", "ready_rack"]
	for id in full:
		_buy(m, id)
	t.econ.gold = 5000
	inv = Shop.inventory(m.state, t)
	assert_eq(ShopModel.item_line(_offer(m, "reinforced_hull"), 5000, texts, reasons, inv), "slots full")
	assert_eq(ShopModel.item_line(_offer(m, "binoculars"), 5000, texts, reasons, inv), "slots full")


func test_a_stackable_consumable_you_carry_shows_the_count() -> void:
	var m := _match()
	var texts: Dictionary = _cfg["texts"]
	_buy(m, "repair_kit")
	m.state.tanks[0].econ.gold = 5000
	var inv := Shop.inventory(m.state, m.state.tanks[0])
	assert_eq(ShopModel.item_line(_offer(m, "repair_kit"), 5000, texts, _shop["reasons"], inv), "150 gold, have 1")
	assert_eq(ShopModel.item_state(_offer(m, "repair_kit")), ShopModel.BUYABLE, "one more still fits")


# --- groups ------------------------------------------------------------------------------------------------------------------

func _ids(row: Array) -> Array:
	return row.map(func(c: Dictionary) -> String: return str(c.get("id", "<%s>" % c.get("op", ""))))


func test_sections_group_recipes_parts_chain_and_consumables() -> void:
	var m := _match()
	var secs := ShopModel.item_sections(Shop.item_offers(m.state, _db, m.state.tanks[0]), _cfg)
	assert_eq(secs.map(func(s: Dictionary) -> String: return s["id"]), ["recipes", "parts", "chains", "consumables"])
	var recipes: Array = secs[0]["rows"]
	assert_eq(recipes.size(), 5, "one row per combined item")
	var by_result: Dictionary = {}
	for row: Array in recipes:
		by_result[_ids(row)[4]] = _ids(row)
	assert_eq(by_result["assault_kit"], ["sandbags", "<plus>", "track_links", "<to>", "assault_kit", "<to>", "assault_kit_2"])
	assert_eq(by_result["tank_hunter_rounds"], ["hardened_cores", "<plus>", "hot_loads", "<to>", "tank_hunter_rounds", "<to>", "tank_hunter_rounds_2"])
	assert_true(by_result.has("tuned_running_gear") and by_result.has("hardened_steel") and by_result.has("gun_crew_drill"))
	assert_eq(_ids((secs[1]["rows"] as Array)[0]), ["reinforced_hull", "capped_shot", "bursting_charge"],
			"the parts that belong to no recipe, by stat order")
	assert_eq(_ids((secs[2]["rows"] as Array)[0]), ["spall_liners", "<to>", "spall_liners_2", "<to>", "spall_liners_3"])
	assert_eq(_ids((secs[3]["rows"] as Array)[0]), ["binoculars", "repair_kit"], "in the order of the offers (by id)")


func test_every_item_of_the_data_is_in_a_group_exactly_once() -> void:
	var m := _match()
	var offers := Shop.item_offers(m.state, _db, m.state.tanks[0])
	var seen: Dictionary = {}
	for sec in ShopModel.item_sections(offers, _cfg):
		for row: Array in sec["rows"]:
			for c: Dictionary in row:
				if c.has("id"):
					seen[c["id"]] = int(seen.get(c["id"], 0)) + 1
	for o in offers:
		assert_eq(int(seen.get(o["id"], 0)), 1, "%s shows once" % o["id"])


func test_sections_with_few_items_leave_empty_groups_out() -> void:
	var m := _match()
	assert_eq(ShopModel.item_sections([] as Array[Dictionary], _cfg), [] as Array[Dictionary])
	var only: Array[Dictionary] = []
	for o in Shop.item_offers(m.state, _db, m.state.tanks[0]):
		if o["kind"] != "stat":
			only.append(o)
	var secs := ShopModel.item_sections(only, _cfg)
	assert_eq(secs.size(), 1)
	assert_eq(secs[0]["id"], "consumables")
	var broken: Array[Dictionary] = [{"id": "x", "kind": "stat", "from": "", "components": ["missing_a", "missing_b"], "next": "", "stats": {}}]
	var rows: Array = ShopModel.item_sections(broken, _cfg)[0]["rows"]
	assert_eq(_ids(rows[0]), ["missing_a", "<plus>", "missing_b", "<to>", "x"], "a part the list lacks is left to the panel to skip")


# --- the panel ---------------------------------------------------------------------------------------------------------------------

func _panel(m: Match) -> ShopPanel:
	var p: ShopPanel = autofree(ShopPanel.new())
	add_child(p)
	p.setup(_db, _hud)
	p.bind(m, 0)
	p.open()
	p.select_tab(2)
	p._refresh_now()
	return p


func test_panel_shows_each_item_once_with_effect_price_and_state() -> void:
	var m := _match()
	m.state.tanks[0].econ.gold = 500
	var p := _panel(m)
	var cells: Array = p._item_rows["sandbags"]
	assert_eq(cells.size(), 1, "a part of one recipe shows once")
	var c: Dictionary = cells[0]
	assert_eq((c["name"] as Label).text, "Sandbags")
	assert_eq((c["effect"] as Label).text, "+60 HP")
	assert_eq((c["foot"] as Label).text, "350 gold")
	assert_true(ShopPanel.is_actionable(c["button"]))
	var kit: Dictionary = (p._item_rows["assault_kit"] as Array)[0]
	assert_eq((kit["foot"] as Label).text, "need 500 more", "1000 gold from scratch; you hold 500")
	assert_false(ShopPanel.is_actionable(kit["button"]), "refused: a click only explains")
	assert_eq((kit["effect"] as Label).text, "+12 % armour, +12 % HP")
	assert_eq(p._inv_rows.size(), 6, "six inventory slots")


func test_panel_marks_the_parts_you_hold_and_prices_the_recipe_by_them() -> void:
	var m := _match()
	_buy(m, "sandbags")
	m.state.tanks[0].econ.gold = 700
	var p := _panel(m)
	var held: Dictionary = (p._item_rows["sandbags"] as Array)[0]
	assert_eq((held["foot"] as Label).text, "in slot 1")
	assert_false(ShopPanel.is_actionable(held["button"]), "a carried passive item cannot be bought twice")
	var kit: Dictionary = (p._item_rows["assault_kit"] as Array)[0]
	assert_eq((kit["foot"] as Label).text, "650 gold, uses Sandbags")
	assert_true(ShopPanel.is_actionable(kit["button"]), "700 gold pays the 650")
	var lvl: Dictionary = (p._item_rows["assault_kit_2"] as Array)[0]
	assert_false(ShopPanel.is_actionable(lvl["button"]), "level 2 needs the kit and 900 more")


func test_panel_clicks_buy_and_sell_through_one_action() -> void:
	var m := _match()
	_buy(m, "capped_shot")
	m.state.tanks[0].econ.gold = 700
	var p := _panel(m)
	var got: Array = []
	p.action_requested.connect(func(a: String, k: String, id: String, slot: int) -> void: got.append([a, k, id, slot]))
	((p._item_rows["sandbags"] as Array)[0]["button"] as Button).pressed.emit()
	((p._inv_rows[0])["button"] as Button).pressed.emit()
	assert_eq(got, [["buy_item", "", "sandbags", -1], ["sell_item", "", "", 0]])
	var inv: Dictionary = p._inv_rows[0]
	assert_eq((inv["name"] as Label).text, "[1] Capped shot")
	assert_eq((inv["effect"] as Label).text, "+8 mm pen")
	assert_eq((inv["foot"] as Label).text, "Sell 175 gold", "half of 350")
	assert_true(ShopPanel.is_actionable(inv["button"]))
	var empty: Dictionary = p._inv_rows[5]
	assert_eq((empty["foot"] as Label).text, "-")
	assert_false(ShopPanel.is_actionable(empty["button"]), "nothing to sell")


func test_panel_follows_a_purchase_in_place() -> void:
	var m := _match()
	m.state.tanks[0].econ.gold = 2000
	var p := _panel(m)
	var before: Button = (p._item_rows["track_links"] as Array)[0]["button"]
	_buy(m, "track_links")
	p.mark_dirty()
	p._refresh_now()
	assert_eq((p._item_rows["track_links"] as Array)[0]["button"], before, "the controls are kept (a rebuild would lose a click)")
	assert_eq(((p._item_rows["track_links"] as Array)[0]["foot"] as Label).text, "in slot 1")
	assert_eq((p._inv_rows[0]["name"] as Label).text, "[1] Spare track links")


func test_panel_shows_a_level_chain_after_buying_the_lower_level() -> void:
	var m := _match()
	_buy(m, "spall_liners")
	var p := _panel(m)
	assert_eq(((p._item_rows["spall_liners"] as Array)[0]["foot"] as Label).text, "in slot 1")
	var two: Dictionary = (p._item_rows["spall_liners_2"] as Array)[0]
	assert_eq((two["effect"] as Label).text, "-20 % damage taken")
	assert_eq((two["foot"] as Label).text, "700 gold, uses Spall liners", "the level price, the lower level is eaten")


# --- the numbers the HUD shows ------------------------------------------------------------------------------------------------------

func test_tank_readouts_follow_the_bought_items() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	var hp_before := t.max_hp
	var st0 := TankStats.of(t, t, m.rules.armour)
	_buy(m, "sandbags")
	_buy(m, "track_links")
	_buy(m, "capped_shot")
	_buy(m, "bursting_charge")
	_buy(m, "engine_tune")
	m.step({})
	var st1 := TankStats.of(t, t, m.rules.armour)
	assert_eq(t.max_hp, hp_before + 60, "the cluster's HP and the Alt plate read max_hp")
	assert_eq(int(st1["pen"]), int(st0["pen"]) + 8, "pen readout")
	assert_gt(int(st1["damage"]), int(st0["damage"]), "damage readout (the round multiplier scales the +8)")
	assert_gt(int(st1["speed_kmh"]), int(st0["speed_kmh"]), "speed readout")
	for i in 3:
		assert_gt(int(st1["armour"][i]["mm"]), int(st0["armour"][i]["mm"]), "armour face %d" % i)


func test_alt_info_plate_of_an_enemy_shows_its_item_values() -> void:
	var m := _match()
	var enemy := m.state.tanks[1]
	var hud: Dictionary = _hud
	var before := InfoPlates.content(m, 0, enemy, _db, hud)
	m.state.tanks[1].econ.gold = 20000
	m.step({1: EconomyTestUtil.shop_cmd("buy_item", "", "sandbags")})
	m.step({})
	var after := InfoPlates.content(m, 0, enemy, _db, hud)
	assert_eq(int(after["hp_text"]), int(before["hp_text"]) + 60)
	assert_ne(after["key"], before["key"], "the plate is re-measured")

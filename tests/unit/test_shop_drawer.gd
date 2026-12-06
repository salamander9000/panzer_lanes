extends GutTest
## The match shop drawer (ADR 0058, task shop-redesign): view only away from the HQ (every action greyed, the rows coloured by the sim's remote answer), the
## refusal footer (B288: the sim's reason and what is missing), the configuration names with arrows (B295), the compare deltas against what is fitted /
## loaded now (B321), the "Now driving" toast. The rules are tested in tests/sim/test_shop.gd (the `remote` flag) and tests/unit/test_upgrade_tree.gd.
## Data: the tree data set of [method EconomyTestUtil.hull_db] with the **live** `hud.json` (seat 0 = Germany `pz2` at its HQ; hulls 30 XP + 50 gold and
## 60 XP + 90 gold, start gold 250), and the live data for the real tank names.

var _db: DataDB
var _live: DataDB
var _hud: Dictionary


func before_all() -> void:
	_db = EconomyTestUtil.hull_db()
	_live = DataDB.new()
	assert_eq(_live.load_dir("res://data"), PackedStringArray())
	_hud = _live.view("hud")


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _match(db: DataDB = null, seats: Array = [[0, "pz2"], [1, "stuart"]]) -> Match:
	return EconomyTestUtil.new_match(db if db != null else _db, seats, 1, true)


func _fund(m: Match, xp: float, gold: int) -> void:
	var t := m.state.tanks[0]
	t.econ.gold = gold
	t.econ.family(t.tank_id).xp = xp


func _panel(m: Match, tab: int, db: DataDB = null) -> ShopPanel:
	var p := ShopPanel.new()
	p.setup(db if db != null else _db, _hud)
	add_child_autofree(p)
	p.bind(m, 0)
	p.open()
	p.select_tab(tab)
	p._refresh_now()
	return p


func _go_away(m: Match) -> void:
	m.state.tanks[0].pos = m.state.tanks[0].pos + Vector2(2000.0, 0.0)


func _rows(m: Match, db: DataDB = null) -> Dictionary:
	var d := db if db != null else _db
	var own := m.state.tanks[0]
	var out: Dictionary = {}
	for r in UpgradeTree.rows(Shop.upgrade_offers(m.state, d, own), d, _hud["shop"], m.rules, own.econ.gold):
		out[str(r["key"])] = r
	return out


func _look(b: Button) -> String:
	return str(b.get_meta("look", ""))


# --- pure words --------------------------------------------------------------------------------------------------------------

func test_split_arrow_makes_a_title_and_a_gun_list() -> void:
	var s := ShopModel.split_arrow("3.7 cm KwK 36 -> 5 cm KwK 39 L/60")
	assert_eq(s["title"], "3.7 cm KwK 36")
	assert_eq(s["guns"], ["3.7 cm KwK 36", "5 cm KwK 39 L/60"] as Array[String])
	var b := ShopModel.split_arrow("M36 Jackson (3-inch -> 90 mm M3)")
	assert_eq(b["title"], "M36 Jackson", "the arrow inside brackets: the name before them is the title")
	assert_eq(b["guns"], ["3-inch", "90 mm M3"] as Array[String])
	var plain := ShopModel.split_arrow("10.5 cm howitzer (game fit)")
	assert_eq(plain["title"], "10.5 cm howitzer (game fit)", "no arrow: untouched, brackets and all")
	assert_eq((plain["guns"] as Array).size(), 0)
	assert_eq(ShopModel.split_arrow("")["title"], "")


func test_refusal_carries_the_sims_words_and_what_is_missing() -> void:
	var reasons: Dictionary = _hud["shop"]["reasons"]
	var footer: Dictionary = _hud["shop"]["footer"]
	var g := ShopModel.refusal("gold", {"need_gold": 50, "gold": 1250, "price": 1300}, reasons, footer)
	assert_eq([g["text"], g["detail"]], ["need 50 more", "gold 1250 / 1300"])
	var x := ShopModel.refusal("xp", {"need_xp": 15, "xp": 45, "xp_cost": 60}, reasons, footer)
	assert_eq([x["text"], x["detail"]], ["need 15 more XP", "Tank XP 45 / 60"])
	var r := ShopModel.refusal("out_of_range", {"hq_m": 212.4}, reasons, footer)
	assert_eq([r["text"], r["detail"]], ["go back to your HQ", "HQ 212 m away"])
	assert_eq(ShopModel.refusal("out_of_range", {"hq_m": INF}, reasons, footer)["detail"], "", "no HQ on the map: no distance")
	var c := ShopModel.refusal("cap", {}, reasons, footer)
	assert_eq([c["text"], c["detail"]], ["role full", ""], "a reason with nothing to count has no detail")
	assert_eq(ShopModel.refusal("something_new", {}, reasons, footer)["text"], "something_new", "an unknown reason shows itself, none is invented")


func test_a_delta_is_green_when_better_and_red_when_worse_and_reload_is_the_other_way() -> void:
	assert_eq(ShopModel.delta_part("pen +15", 15.0)["good"], 1)
	assert_eq(ShopModel.delta_part("pen -15", -15.0)["good"], -1)
	assert_eq(ShopModel.delta_part("reload -0.8 s", -0.8, true)["good"], 1, "a shorter reload is better")
	assert_eq(ShopModel.delta_part("reload +1 s", 1.0, true)["good"], -1)
	assert_eq(ShopModel.delta_part("same", 0.0)["good"], 0)
	var parts: Array[Dictionary] = [ShopModel.delta_part("pen +15", 15.0), ShopModel.delta_part("dmg -5", -5.0), {"text": "same", "good": 0}]
	var bb := ShopModel.parts_bbcode(parts, Color(0, 1, 0), Color(1, 0, 0))
	assert_eq(bb, "[color=#00ff00]pen +15[/color]  [color=#ff0000]dmg -5[/color]  same")
	assert_eq(ShopModel.parts_text(parts), "pen +15  dmg -5  same")


# --- the rows: names and compare deltas -------------------------------------------------------------------------------------

func test_a_configuration_with_arrows_is_a_title_and_a_guns_line_and_its_role_is_a_chip() -> void:
	var m := _match(_live, [[0, "pz3"], [1, "stuart"]])
	var r := _rows(m, _live)
	var row: Dictionary = r["configuration|gun_50"]
	assert_eq(row["name"], "3.7 cm KwK 36", "the title, not an arrow path")
	assert_eq(row["sub"], "guns: 3.7 cm KwK 36, 5 cm KwK 39 L/60")
	assert_eq(row["role"], "medium", "the role is a chip of its own, not '(medium)' in the name")
	assert_eq(row["tip"], "3.7 cm KwK 36 -> 5 cm KwK 39 L/60 (medium)", "the data name in full as the tooltip")


func test_a_name_with_brackets_is_never_split_or_wrapped() -> void:
	var m := _match(_live, [[0, "pz4g"], [1, "stuart"]])
	var rows := _rows(m, _live)
	var row := {}
	for k: String in rows:
		if str(rows[k].get("name", "")).contains("(game fit)"):
			row = rows[k]
	assert_false(row.is_empty(), "the Pz IV has the howitzer configuration")
	assert_eq(row["name"], "10.5 cm howitzer (game fit)", "the whole name; the role is a chip")
	assert_false(str(row["name"]).contains("(support)"))
	var p := _panel(m, 1, _live)
	var name_l := (p._tree_rows[row["key"]]["name"] as Label)
	assert_eq(name_l.text, "10.5 cm howitzer (game fit)")
	assert_eq(name_l.autowrap_mode, TextServer.AUTOWRAP_OFF, "one line: it clips, it never wraps inside the brackets")


func test_every_other_node_is_compared_with_the_loaded_round_not_the_stock_shell() -> void:
	var m := _match()
	_fund(m, 200.0, 1000)
	m.step({0: EconomyTestUtil.shop_cmd("buy_upgrade", "ammo", "ap_tungsten")})   # the fitted 20 mm loads its tungsten round at once
	var offers := Shop.upgrade_offers(m.state, _db, m.state.tanks[0])
	var loaded_pen := 0.0
	for g: Dictionary in offers["guns"]:
		if bool(g["equipped"]):
			for r: Dictionary in g["rounds"]:
				if bool(r["loaded"]):
					loaded_pen = float(r["pen"])
	assert_eq(loaded_pen, 52.0, "the tungsten round is loaded")
	var stock_pen := float((_db.gun("kwk38_l55_20")["ammo"] as Dictionary)["ap"]["pen_mm"])
	assert_ne(stock_pen, loaded_pen, "the data really has another stock number")
	var rows := _rows(m)
	var ap_row: Dictionary = rows["ammo|kwk38_l55_20/ap"]
	var want := "pen %s mm" % ShopModel.signed_number(roundi(stock_pen) - roundi(loaded_pen))
	assert_true(ShopModel.parts_text(ap_row["parts"]).contains(want), "the standard round against the LOADED one: %s in %s" % [want, ShopModel.parts_text(ap_row["parts"])])
	var gun37: Dictionary = rows["gun|kwk36_l45_37"]
	var pen37 := float((_db.gun("kwk36_l45_37")["ammo"] as Dictionary)["ap"]["pen_mm"])
	assert_true(ShopModel.parts_text(gun37["parts"]).contains("pen %s mm" % ShopModel.signed_number(roundi(pen37) - roundi(loaded_pen))),
			"a gun against the loaded round of the fitted one: " + ShopModel.parts_text(gun37["parts"]))
	var fitted: Dictionary = rows["gun|kwk38_l55_20"]
	assert_string_contains(str(fitted["numbers"]), "pen 52", "the fitted gun shows the pen of what is loaded in it")
	assert_string_contains(str(fitted["numbers"]), "Tungsten core loaded")
	assert_eq(ShopModel.parts_text(fitted["parts"]), fitted["numbers"], "the fitted one shows its own numbers, no change")
	assert_eq(ShopModel.parts_text(rows["ammo|kwk38_l55_20/ap_tungsten"]["parts"]), rows["ammo|kwk38_l55_20/ap_tungsten"]["numbers"], "so does the loaded round")


func test_a_hull_step_is_compared_with_the_fitted_one_and_the_deltas_have_colours() -> void:
	var m := _match()
	_fund(m, 100.0, 1000)
	m.step({0: EconomyTestUtil.shop_cmd("buy_upgrade", "hull", "hull_2")})
	var rows := _rows(m)
	var hull_1: Dictionary = rows["hull|hull_1"]   # owned, not fitted: what it changes against hull 2
	var parts: Array[Dictionary] = hull_1["parts"]
	var hp_part := {}
	for p in parts:
		if str(p["text"]).begins_with("HP"):
			hp_part = p
	assert_false(hp_part.is_empty(), ShopModel.parts_text(parts))
	assert_eq(hp_part["good"], -1, "the early hull has less HP than the fitted one: red")
	assert_eq(ShopModel.parts_text(rows["hull|hull_2"]["parts"]), rows["hull|hull_2"]["numbers"], "the fitted step shows its own numbers")
	var third: Array[Dictionary] = rows["hull|hull_3"]["parts"]
	assert_gt(int(third.filter(func(p: Dictionary) -> bool: return str(p["text"]).begins_with("HP"))[0]["good"]), 0, "hull 3 has more HP: green")


# --- the drawer at the HQ and in the field ----------------------------------------------------------------------------------

func _all_buttons(p: ShopPanel, tab: int) -> Array[Button]:
	var out: Array[Button] = []
	match tab:
		0:
			for f: String in p._tank_buttons:
				out.append(p._tank_buttons[f])
			for f: String in p._sell_buttons:
				out.append(p._sell_buttons[f])
		1:
			for key: String in p._tree_rows:
				out.append(p._tree_rows[key]["button"])
		_:
			for id: String in p._item_rows:
				for c: Dictionary in p._item_rows[id]:
					out.append(c["button"])
			for c: Dictionary in p._inv_rows:
				out.append(c["button"])
	return out


func test_at_the_hq_the_drawer_buys_and_has_no_stamp() -> void:
	var m := _match()
	_fund(m, 45.0, 250)
	var p := _panel(m, 1)
	assert_false(p.view_only())
	assert_false(p._stamp.visible)
	assert_eq(p._where.text, "AT THE HQ")
	assert_true(ShopPanel.is_actionable(p._tree_rows["hull|hull_2"]["button"]), "hull 2: 30 XP + 50 gold, you have 45 / 250")
	assert_eq(_look(p._tree_rows["hull|hull_2"]["button"]), ShopModel.BUYABLE)


func test_away_from_the_hq_it_is_view_only_and_every_action_is_greyed() -> void:
	var m := _match()
	_fund(m, 100.0, 5000)
	var own := m.state.tanks[0]
	own.econ.owned["pz3"] = OwnedFamily.new()   # an owned spare tank: Switch / Sell exist
	var p := _panel(m, 1)
	var sent: Array = []
	p.action_requested.connect(func(a: String, k: String, i: String, s: int) -> void: sent.append([a, k, i, s]))
	_go_away(m)
	for tab in 3:
		p.select_tab(tab)
		p._refresh_now()
		assert_true(p.view_only(), "tab %d" % tab)
		assert_true(p._stamp.visible, "the VIEW ONLY stamp")
		assert_eq(p._where.text, "IN THE FIELD")
		assert_gt(_all_buttons(p, tab).size(), 5, "tab %d has rows" % tab)
		for b in _all_buttons(p, tab):
			assert_false(ShopPanel.is_actionable(b), "tab %d: %s greyed" % [tab, b.get_meta("key", "?")])
		assert_string_contains(p._stamp_dist.text, "m away")
		for b in _all_buttons(p, tab):
			b.pressed.emit()
	assert_eq(sent, [], "no button of the view-only drawer sends anything")
	p.select_tab(1)
	p._refresh_now()
	assert_eq(p._tree_rows["hull|hull_2"]["state"].text, "Buy", "the chip still names the action (greyed)")


func test_view_only_rows_are_coloured_by_the_sims_remote_answer() -> void:
	var m := _match()
	_fund(m, 45.0, 250)
	_go_away(m)
	var p := _panel(m, 1)
	assert_eq(_look(p._tree_rows["hull|hull_2"]["button"]), ShopModel.BUYABLE, "you could buy it at the HQ: a gold frame, though it is greyed here")
	assert_eq(_look(p._tree_rows["hull|hull_3"]["button"]), ShopModel.LOCKED, "needs hull 2 first: grey")
	assert_eq(p._tree_rows["hull|hull_3"]["state"].text, "needs Bolted plates", "with the sim's own reason, not 'go back to your HQ'")
	p.select_tab(0)
	p._refresh_now()
	var any_gold_short := false
	for f: String in p._tank_rows:
		var o: Dictionary = Shop.tank_offers(m.state, _db, m.state.tanks[0], true).filter(func(x: Dictionary) -> bool: return x["family"] == f)[0]
		if o["reason"] == "gold":
			any_gold_short = true
			assert_eq(_look(p._tank_buttons[f]), ShopModel.LOCKED)
			assert_true(str(p._tank_rows[f]["state"].text).contains("need"), "grey with 'need N more'")
	assert_true(any_gold_short, "250 gold buys no other tank")


func test_a_click_on_a_refused_row_outlines_it_and_writes_the_reason_in_the_footer() -> void:
	var m := _match()
	_fund(m, 45.0, 250)
	var p := _panel(m, 1)
	assert_false(p.footer()["shown"], "nothing refused: the hint line")
	assert_string_contains(p.footer()["hint"], "Click a row")
	# not enough XP (hull 3 needs hull 2 first, so look at a node that is only short of XP: the 37 mm configuration, 50 XP)
	var cfg_btn: Button = p._tree_rows["configuration|gun_37"]["button"]
	cfg_btn.pressed.emit()
	var f := p.footer()
	assert_true(f["shown"])
	assert_eq(f["reason"], "need 5 more XP", "the sim's reason in hud.json's words")
	assert_eq(f["detail"], "\u00b7 Tank XP 45 / 50", "and what is missing")
	assert_eq(f["name"], "%s:" % p._tree_rows["configuration|gun_37"]["name"].text)
	assert_eq(_look(cfg_btn), ShopPanel.REFUSED, "outlined")
	p._refresh_now()
	assert_eq(_look(cfg_btn), ShopPanel.REFUSED, "still outlined after the next refresh")
	var other: Button = p._tree_rows["hull|hull_2"]["button"]
	other.pressed.emit()
	assert_ne(_look(cfg_btn), ShopPanel.REFUSED, "an allowed click buys (and clears the outline)")
	assert_false(p.footer()["shown"])


func test_a_buyable_row_clicked_in_the_field_says_go_back_to_your_hq_with_the_distance() -> void:
	var m := _match()
	_fund(m, 45.0, 250)
	_go_away(m)
	var p := _panel(m, 1)
	var b: Button = p._tree_rows["hull|hull_2"]["button"]
	b.pressed.emit()
	var f := p.footer()
	assert_true(f["shown"])
	assert_eq(f["reason"], "go back to your HQ", "the sim's check without the remote flag")
	assert_eq(f["detail"], "\u00b7 HQ %d m away" % roundi(Shop.hq_distance(m.state, m.state.tanks[0])))
	assert_eq(_look(b), ShopPanel.REFUSED)
	b.mouse_entered.emit()
	assert_true(p.footer()["shown"], "hovering shows it as well")
	p.select_tab(2)
	assert_false(p.footer()["shown"], "another tab: the outline and the footer go")


func test_a_gold_short_tank_says_how_much_gold_it_needs() -> void:
	var m := _match()
	_fund(m, 0.0, 120)
	var p := _panel(m, 0)
	var family := ""
	for o in Shop.tank_offers(m.state, _db, m.state.tanks[0], true):
		if o["reason"] == "gold":
			family = str(o["family"])
			var price := int(o["price"])
			(p._tank_buttons[family] as Button).pressed.emit()
			assert_eq(p.footer()["reason"], "need %d more" % (price - 120))
			assert_eq(p.footer()["detail"], "\u00b7 gold 120 / %d" % price)
			break
	assert_ne(family, "")


func test_walking_into_and_out_of_the_radius_switches_the_mode_live() -> void:
	var m := _match()
	_fund(m, 45.0, 250)
	var p := _panel(m, 1)
	var start := m.state.tanks[0].pos
	assert_false(p.view_only())
	_go_away(m)
	p._refresh_now()
	assert_true(p.is_open(), "leaving the radius does not close the drawer")
	assert_true(p.view_only())
	assert_false(ShopPanel.is_actionable(p._tree_rows["hull|hull_2"]["button"]))
	m.state.tanks[0].pos = start
	p._refresh_now()
	assert_false(p.view_only())
	assert_true(ShopPanel.is_actionable(p._tree_rows["hull|hull_2"]["button"]), "back in the radius: buys again")
	assert_false(p._stamp.visible)


func test_the_drawer_covers_only_its_own_rectangle() -> void:
	var m := _match()
	var p := _panel(m, 0)
	await wait_frames(2)
	var r := p.get_global_rect()
	assert_gt(r.size.x, 100.0)
	assert_true(p.covers(r.get_center()))
	assert_true(p.covers(r.position + Vector2(1.0, 1.0)))
	assert_false(p.covers(Vector2(r.position.x - 5.0, r.get_center().y)), "the world beside the drawer")
	assert_eq(r.end.x, get_viewport().get_visible_rect().size.x - float(_hud["shop"]["drawer"]["right_px"]), "it hugs the right edge")
	p.close()
	assert_false(p.covers(r.get_center()), "closed: covers nothing")


# --- the toast --------------------------------------------------------------------------------------------------------------

func test_buying_or_switching_a_tank_toasts_now_driving() -> void:
	var m := _match()
	var eco := EconomyHud.new()
	var skin := HudSkin.new()
	skin.load_data(HudSkin.read_data())
	eco.setup(_db, _hud, "B", HudFrame.layout(), skin)
	add_child_autofree(eco)
	eco.bind(m, 0, null)
	var toasts: Array[String] = []
	eco.toast_requested.connect(func(t: String) -> void: toasts.append(t))
	eco.on_step([SimEvent.new(5, &"bought", {"tank": 0, "action": "buy_tank", "kind": "", "id": "stuart", "family": "stuart"})] as Array[SimEvent])
	eco.on_step([SimEvent.new(6, &"bought", {"tank": 0, "action": "switch_tank", "kind": "", "id": "pz2", "family": "pz2"})] as Array[SimEvent])
	eco.on_step([SimEvent.new(7, &"bought", {"tank": 0, "action": "buy_upgrade", "kind": "hull", "id": "hull_2", "family": "pz2"})] as Array[SimEvent])
	eco.on_step([SimEvent.new(8, &"bought", {"tank": 1, "action": "buy_tank", "kind": "", "id": "pz2", "family": "pz2"})] as Array[SimEvent])
	assert_eq(toasts, ["Now driving %s" % _db.tank("stuart")["name"], "Now driving %s" % _db.tank("pz2")["name"]] as Array[String],
			"a tank bought or switched to; not an upgrade, not another tank's purchase")


func test_fitted_now_lists_every_carried_item_by_name_and_the_stat_bonuses_apart() -> void:
	var m := _match()
	_fund(m, 0.0, 20000)
	m.step({0: EconomyTestUtil.shop_cmd("buy_item", "", "repair_kit")})
	m.step({0: EconomyTestUtil.shop_cmd("buy_item", "", "sandbags")})
	var p := _panel(m, 0)
	p._wide = true
	p._update_build(m.state, m.state.tanks[0])
	var text: String = p._detail_build.text
	assert_string_contains(text, "Items: ")
	assert_string_contains(text, str(m.state.economy.item("repair_kit").name), "a kit without stat bonus is listed")
	assert_string_contains(text, str(m.state.economy.item("sandbags").name))
	assert_string_contains(text, "Item bonuses: +60 HP", "the stat bonuses on their own line")
	assert_false(text.contains("Items: none"))

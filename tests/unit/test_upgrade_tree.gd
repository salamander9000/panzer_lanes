extends GutTest
## The view half of the tank upgrade tree (progression overhaul, task tu-flip): the Upgrades tab's rows ([UpgradeTree]), the panel's controls and
## clicks ([ShopPanel]), the sell control of the Tanks tab, the tank XP readout, the round name on the HUD, the "upgrade ready" toast and the new refusal
## toasts ([EconomyHud]). The rules are tested in tests/sim/ (test_hull_ammo, test_shop_tree).
##
## Data: [method EconomyTestUtil.hull_db] (the frozen snapshot as a tree data set; `pz2` has hulls `hull_1` free, `hull_2` 30 XP + 50 gold, `hull_3` 60 XP +
## 90 gold; configurations `gun_20` (stock 20 mm `kwk38_l55_20` with round `ap_tungsten` 20 XP + 40 gold, 37 mm `kwk36_l45_37` 40 XP + 60 gold with rounds
## `ap_tungsten` and `he_big`, 5 cm `kwk39_l60` 80 XP + 120 gold needing the 37) and `gun_37` 50 XP + 100 gold; start gold 250) with the **live** `hud.json`
## (the texts under test; the snapshot's copy is frozen). Seat 0 = Germany `pz2` at its HQ, seat 1 = Allies `stuart`.

var _db: DataDB
var _hud: Dictionary
var _layout: Dictionary


func before_all() -> void:
	_db = EconomyTestUtil.hull_db()
	var live := DataDB.new()
	assert_eq(live.load_dir("res://data"), PackedStringArray())
	_hud = live.view("hud")
	_layout = HudFrame.layout()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _match(seats: Array = [[0, "pz2"], [1, "stuart"]], db: DataDB = null) -> Match:
	return EconomyTestUtil.new_match(db if db != null else _db, seats, 1, true)


func _fund(m: Match, xp: float, gold: int) -> OwnedFamily:
	var t := m.state.tanks[0]
	t.econ.gold = gold
	var fam := t.econ.family(t.tank_id)
	fam.xp = xp
	return fam


func _do(m: Match, action: String, kind: String = "", id: String = "") -> Array[SimEvent]:
	return m.step({0: EconomyTestUtil.shop_cmd(action, kind, id)})


## The tree rows of tank 0 by key.
func _rows(m: Match, db: DataDB = null) -> Dictionary:
	var d := db if db != null else _db
	var own := m.state.tanks[0]
	var out: Dictionary = {}
	for r in UpgradeTree.rows(Shop.upgrade_offers(m.state, d, own), d, _hud["shop"], m.rules, own.econ.gold):
		out[str(r["key"])] = r
	return out


func _panel(m: Match, db: DataDB = null) -> ShopPanel:
	var p := ShopPanel.new()
	p.setup(db if db != null else _db, _hud)
	add_child_autofree(p)
	p.bind(m, 0)
	return p


# --- the rows -----------------------------------------------------------------------------------------------------------------

func test_rows_list_the_hull_line_then_configurations_then_guns_with_their_rounds() -> void:
	var m := _match()
	var rows := UpgradeTree.rows(Shop.upgrade_offers(m.state, _db, m.state.tanks[0]), _db, _hud["shop"], m.rules, 250)
	var keys: Array[String] = []
	for r in rows:
		keys.append(str(r["key"]))
	assert_eq(keys, [
		"xp", "head|hull", "hull|hull_1", "hull|hull_2", "hull|hull_3",
		"head|configuration", "configuration|gun_20", "configuration|gun_37",
		"head|gun", "gun|kwk38_l55_20", "ammo|kwk38_l55_20/ap", "ammo|kwk38_l55_20/ap_tungsten",
		"gun|kwk36_l45_37", "ammo|kwk36_l45_37/ap", "ammo|kwk36_l45_37/ap_tungsten", "ammo|kwk36_l45_37/he_big",
		"gun|kwk39_l60",
	] as Array[String], "hull steps in order, then the configurations, then each gun with its rounds under it")
	assert_eq(rows[0]["kind"], "xp", "the tank XP header comes first")
	assert_eq(int((rows[keys.find("ammo|kwk38_l55_20/ap_tungsten")] as Dictionary)["depth"]), 1, "rounds are indented under their gun")


func test_a_tank_with_one_gun_has_a_short_tree() -> void:
	var db := EconomyTestUtil.hull_db(func(files: Dictionary) -> void:
		var pz2: Dictionary = files["tanks/germany/pz2.json"]
		var gun_20: Dictionary = (pz2["configurations"] as Array)[0]
		(gun_20["guns"] as Array).resize(1)
		(gun_20["guns"][0] as Dictionary).erase("ammo")
		pz2["configurations"] = [gun_20])
	var m := _match([[0, "pz2"], [1, "stuart"]], db)
	var rows := _rows(m, db)
	var kinds: Array[String] = []
	for k: String in rows:
		kinds.append(str((rows[k] as Dictionary)["kind"]))
	assert_false(rows.has("head|configuration"), "one configuration: no configuration section")
	assert_eq(kinds.count("gun"), 1, "one gun")
	assert_eq(kinds.count("ammo"), 0, "a gun with only its standard round has nothing to choose")
	assert_eq(kinds.count("hull"), 3)


func test_a_tank_without_hulls_has_no_hull_section_and_no_xp_header() -> void:
	var m := _match([[0, "pz4h"], [1, "stuart"]])   # the Phase 1 tank: no hulls, no XP entries
	var own := m.state.tanks[0]
	var offers := Shop.upgrade_offers(m.state, _db, own)
	var rows := UpgradeTree.rows(offers, _db, _hud["shop"], m.rules, 250)
	for r in rows:
		assert_ne(r["kind"], "hull")
		assert_ne(r["kind"], "xp", "no XP cost anywhere on this tank: no tank XP header")


func test_hull_states_follow_the_sims_reason_xp_gold_and_order() -> void:
	var m := _match()
	_fund(m, 0.0, 250)
	var r := _rows(m)
	assert_eq(r["hull|hull_1"]["look"], ShopModel.ACTIVE)
	assert_eq(r["hull|hull_1"]["state_text"], "Fitted")
	assert_eq(r["hull|hull_2"]["look"], ShopModel.LOCKED)
	assert_eq(r["hull|hull_2"]["state_text"], "need 30 more XP")
	assert_eq(r["hull|hull_2"]["xp_text"], "XP 0 / 30", "the tank's XP against the cost")
	assert_false(r["hull|hull_2"]["xp_ok"])
	assert_eq(r["hull|hull_2"]["gold_text"], "50 g")
	assert_true(r["hull|hull_2"]["gold_ok"])
	assert_false(r["hull|hull_2"]["clickable"])
	assert_eq(r["hull|hull_3"]["state_text"], "needs Bolted plates", "locked by order: the step it needs first")
	assert_eq(r["hull|hull_3"]["xp_text"], "60 XP", "a step that is not next shows its plain cost")
	assert_eq(r["hull|hull_3"]["tip"], "Extra plates: needs Bolted plates", "a locked row's tooltip has the reason in full")
	_fund(m, 44.9, 250)
	r = _rows(m)
	assert_eq(r["hull|hull_2"]["look"], ShopModel.BUYABLE)
	assert_eq(r["hull|hull_2"]["state_text"], "Buy")
	assert_eq(r["hull|hull_2"]["xp_text"], "XP 44 / 30", "never shows more XP than there is")
	assert_true(r["hull|hull_2"]["clickable"])
	assert_eq([r["hull|hull_2"]["action"], r["hull|hull_2"]["send_kind"], r["hull|hull_2"]["send_id"]], ["buy_upgrade", "hull", "hull_2"])
	_fund(m, 30.0, 50)
	assert_eq(_rows(m)["hull|hull_2"]["look"], ShopModel.BUYABLE, "exactly the XP and the fee")
	_fund(m, 30.0, 49)
	r = _rows(m)
	assert_eq(r["hull|hull_2"]["look"], ShopModel.LOCKED)
	assert_eq(r["hull|hull_2"]["state_text"], "need 1 more", "the XP is there, one gold is missing")
	assert_false(r["hull|hull_2"]["gold_ok"])
	assert_true(r["hull|hull_2"]["xp_ok"])


func test_buying_a_hull_fits_it_and_the_steps_before_it_are_owned() -> void:
	var m := _match()
	_fund(m, 100.0, 1000)
	_do(m, "buy_upgrade", "hull", "hull_2")
	var r := _rows(m)
	assert_eq(r["hull|hull_2"]["look"], ShopModel.ACTIVE)
	assert_eq(r["hull|hull_1"]["look"], ShopModel.OWNED)
	assert_eq(r["hull|hull_1"]["state_text"], "Owned")
	assert_false(r["hull|hull_1"]["clickable"], "no going back to an earlier hull")
	assert_eq(r["hull|hull_1"]["xp_text"], "", "an owned step shows no cost")
	assert_eq(r["hull|hull_3"]["look"], ShopModel.BUYABLE, "the next step is open now")
	assert_eq(r["xp"]["text"], "Tank XP 70", "the XP left after paying 30")


func test_hull_numbers_are_the_effective_mm_and_hp_the_cluster_shows() -> void:
	var m := _match()
	_fund(m, 100.0, 1000)
	_do(m, "buy_upgrade", "hull", "hull_2")
	var own := m.state.tanks[0]
	var st := TankStats.of(own, own, m.rules.armour)
	var a: Array = st["armour"]
	var text := str(_rows(m)["hull|hull_2"]["numbers"])
	assert_true(text.begins_with("F %d" % int(a[0]["mm"])), "front: %s" % text)
	assert_true(text.contains("S %d" % int(a[1]["mm"])), text)
	assert_true(text.contains("R %d" % int(a[2]["mm"])), text)
	assert_true(text.contains("HP %d" % own.max_hp), text)
	assert_true(text.contains("(+"), "the change against the step before is shown: %s" % text)
	assert_true(text.contains("speed -5%"), "the step's speed penalty: %s" % text)
	var first := str(_rows(m)["hull|hull_1"]["numbers"])
	assert_false(first.contains("(+"), "step 1 has nothing to compare with: %s" % first)


func test_a_later_hull_row_equals_the_composed_def_of_that_step() -> void:
	var m := _match()
	var row_texts: Array[String] = []
	for id in ["hull_2", "hull_3"]:
		var d := TankDef.compose(_db, "pz2", {"configuration": "gun_20", "hull": id}, m.rules)
		var row := str(_rows(m)["hull|%s" % id]["numbers"])
		row_texts.append(row)
		assert_true(row.contains("HP %d" % d.max_hp), "%s: %s" % [id, row])
		var faces: Array[int] = []
		for face in ["front", "side", "rear"]:
			faces.append(roundi(float(Armour.expected(d.gun, 0.0, d, face, 0.0, m.rules.armour)["effective_mm"])))
		assert_true(row.begins_with("F %d" % faces[0]), "%s front: %s" % [id, row])
		assert_true(row.contains("S %d" % faces[1]) and row.contains("R %d" % faces[2]), "%s: %s" % [id, row])
	var stats := UpgradeTree.hull_stats(_db, "pz2", "gun_20", Shop.upgrade_offers(m.state, _db, m.state.tanks[0])["hulls"], m.rules)
	assert_eq(stats.size(), 3)
	assert_eq(int(stats[0]["speed_pct"]), 0, "step 1 is the reference")
	assert_eq(int(stats[1]["speed_pct"]), -5, "hull_2 has speed x0.95")
	assert_eq(int(stats[1]["hp"]), 440)


func test_gun_rows_show_damage_reload_and_penetration() -> void:
	var m := _match()
	var own := m.state.tanks[0]
	var g := own.def.gun
	var text := str(_rows(m)["gun|kwk38_l55_20"]["numbers"])
	assert_true(text.contains("dmg %d" % roundi(g.damage)), text)
	assert_true(text.contains("pen %d" % roundi(g.pen_of())), text)
	assert_true(text.contains("clip %s s" % UpgradeTree.num1(g.reload_s)), "a magazine gun shows its clip reload: %s" % text)
	var f: Dictionary = _hud["shop"]["tree"]["formats"]
	assert_eq(UpgradeTree.gun_text(_db, "kwk36_l45_37", 1.0, 40.0, f), "dmg %d  reload %s s  pen 40" % [
		roundi(float(_db.gun("kwk36_l45_37")["damage"])), UpgradeTree.num1(float(_db.gun("kwk36_l45_37")["reload_s"]))])
	var with_share := UpgradeTree.gun_text(_db, "kwk36_l45_37", 1.1, 40.0, f)
	assert_true(with_share.contains(UpgradeTree.num1(float(_db.gun("kwk36_l45_37")["reload_s"]) * 1.1)), "the tank's reload share counts: %s" % with_share)
	assert_eq(UpgradeTree.num1(3.0), "3")
	assert_eq(UpgradeTree.num1(3.54), "3.5")


func test_gun_states_and_the_equip_click_after_buying() -> void:
	var m := _match()
	_fund(m, 0.0, 250)
	var r := _rows(m)
	assert_eq(r["gun|kwk38_l55_20"]["look"], ShopModel.ACTIVE)
	assert_eq(r["gun|kwk36_l45_37"]["state_text"], "need 40 more XP")
	assert_eq(r["gun|kwk39_l60"]["state_text"], "needs %s" % _db.gun("kwk36_l45_37")["name"], "locked by order: the gun it needs")
	assert_eq(r["gun|kwk36_l45_37"]["xp_text"], "XP 0 / 40")
	assert_eq(r["gun|kwk36_l45_37"]["gold_text"], "60 g")
	_fund(m, 40.0, 250)
	r = _rows(m)
	assert_eq([r["gun|kwk36_l45_37"]["look"], r["gun|kwk36_l45_37"]["action"]], [ShopModel.BUYABLE, "buy_upgrade"])
	_do(m, "buy_upgrade", "gun", "kwk36_l45_37")
	r = _rows(m)
	assert_eq(r["gun|kwk36_l45_37"]["look"], ShopModel.ACTIVE, "buying fits it")
	assert_eq(r["gun|kwk38_l55_20"]["look"], ShopModel.OWNED, "the stock gun is owned: one click fits it")
	assert_eq([r["gun|kwk38_l55_20"]["state_text"], r["gun|kwk38_l55_20"]["action"], r["gun|kwk38_l55_20"]["send_kind"]], ["Equip", "equip_gun", "gun"])
	assert_eq(r["gun|kwk38_l55_20"]["xp_text"], "")


func test_configuration_rows_carry_their_cost_and_the_tag() -> void:
	var m := _match()
	_fund(m, 50.0, 100)
	var r := _rows(m)
	assert_eq(r["configuration|gun_20"]["look"], ShopModel.ACTIVE)
	assert_eq(r["configuration|gun_37"]["look"], ShopModel.BUYABLE, "50 XP + 100 gold exactly")
	assert_eq(r["configuration|gun_37"]["xp_text"], "XP 50 / 50")
	assert_eq(r["configuration|gun_37"]["gold_text"], "100 g")
	assert_eq(r["configuration|gun_37"]["tag"], "invented", "provenance tag, from the data")
	assert_eq(r["hull|hull_2"]["tag"], "real")
	assert_eq([r["configuration|gun_37"]["action"], r["configuration|gun_37"]["send_kind"], r["configuration|gun_37"]["send_id"]],
			["buy_upgrade", "configuration", "gun_37"])


func test_round_rows_buy_then_load_and_a_gun_that_is_not_fitted_only_owns_them() -> void:
	var m := _match()
	_fund(m, 0.0, 250)
	var r := _rows(m)
	assert_eq([r["ammo|kwk38_l55_20/ap"]["look"], r["ammo|kwk38_l55_20/ap"]["state_text"], r["ammo|kwk38_l55_20/ap"]["tag"]], [ShopModel.ACTIVE, "Loaded", "standard"])
	assert_eq(r["ammo|kwk38_l55_20/ap_tungsten"]["state_text"], "need 20 more XP")
	assert_eq(r["ammo|kwk38_l55_20/ap_tungsten"]["name"], "Tungsten core")
	var g := m.state.tanks[0].def.gun
	assert_eq(r["ammo|kwk38_l55_20/ap_tungsten"]["numbers"], "pen %d  dmg %d" % [roundi(g.pen_of("ap_tungsten")), roundi(g.base_damage("ap_tungsten"))])
	assert_eq(r["ammo|kwk38_l55_20/ap_tungsten"]["tag"], "real")
	assert_eq(r["ammo|kwk36_l45_37/ap_tungsten"]["state_text"], "needs %s" % _db.gun("kwk36_l45_37")["name"], "a round of a gun you do not own")
	_fund(m, 20.0, 40)
	r = _rows(m)
	assert_eq([r["ammo|kwk38_l55_20/ap_tungsten"]["look"], r["ammo|kwk38_l55_20/ap_tungsten"]["action"], r["ammo|kwk38_l55_20/ap_tungsten"]["send_kind"], r["ammo|kwk38_l55_20/ap_tungsten"]["send_id"]],
			[ShopModel.BUYABLE, "buy_upgrade", "ammo", "ap_tungsten"])
	_do(m, "buy_upgrade", "ammo", "ap_tungsten")
	r = _rows(m)
	assert_eq([r["ammo|kwk38_l55_20/ap_tungsten"]["look"], r["ammo|kwk38_l55_20/ap_tungsten"]["state_text"]], [ShopModel.ACTIVE, "Loaded"], "buying loads it")
	assert_eq([r["ammo|kwk38_l55_20/ap"]["look"], r["ammo|kwk38_l55_20/ap"]["state_text"], r["ammo|kwk38_l55_20/ap"]["action"], r["ammo|kwk38_l55_20/ap"]["send_id"]], [ShopModel.OWNED, "Load", "equip_ammo", "ap"])
	_do(m, "equip_ammo", "ammo", "ap")
	assert_eq(_rows(m)["ammo|kwk38_l55_20/ap"]["look"], ShopModel.ACTIVE, "one click on an owned round loads it again")


func test_a_round_of_another_owned_gun_is_owned_but_not_a_click() -> void:
	var m := _match()
	_fund(m, 200.0, 1000)
	_do(m, "buy_upgrade", "gun", "kwk36_l45_37")
	_do(m, "equip_gun", "gun", "kwk38_l55_20")
	_do(m, "buy_upgrade", "ammo", "kwk36_l45_37/ap_tungsten")   # owned, not loaded: the 37 is not the fitted gun
	var r := _rows(m)
	var row: Dictionary = r["ammo|kwk36_l45_37/ap_tungsten"]
	assert_eq([row["look"], row["state_text"], row["clickable"]], [ShopModel.OWNED, "Owned", false])


# --- the panel --------------------------------------------------------------------------------------------------------------------

func test_panel_builds_the_tree_and_a_click_sends_the_buy_action() -> void:
	var m := _match()
	_fund(m, 45.4, 250)
	var p := _panel(m)
	var sent: Array = []
	p.action_requested.connect(func(a: String, k: String, i: String, s: int) -> void: sent.append([a, k, i, s]))
	p.open()
	p.select_tab(1)
	p._refresh_now()
	for key in ["hull|hull_1", "hull|hull_2", "gun|kwk38_l55_20", "ammo|kwk38_l55_20/ap_tungsten", "configuration|gun_37"]:
		assert_true(p._tree_rows.has(key), key)
	assert_eq((p._tree_xp as Label).text, "Tank XP 45", "the header shows the tank's XP")
	var b: Button = p._tree_rows["hull|hull_2"]["button"]
	assert_true(ShopPanel.is_actionable(b))
	assert_eq((p._tree_rows["hull|hull_2"]["state"] as Label).text, "Buy")
	assert_eq((p._tree_rows["hull|hull_2"]["xp"] as Label).text, "XP 45 / 30")
	b.pressed.emit()
	assert_eq(sent, [["buy_upgrade", "hull", "hull_2", -1]])
	var locked: Button = p._tree_rows["hull|hull_3"]["button"]
	assert_false(ShopPanel.is_actionable(locked), "locked by order: greyed")
	locked.pressed.emit()
	assert_eq(sent.size(), 1, "a locked row sends nothing")
	(p._tree_rows["ammo|kwk38_l55_20/ap_tungsten"]["button"] as Button).pressed.emit()
	assert_eq(sent[1], ["buy_upgrade", "ammo", "ap_tungsten", -1])


func test_panel_owned_gun_and_round_click_equips_and_the_row_follows_the_state() -> void:
	var m := _match()
	_fund(m, 200.0, 1000)
	_do(m, "buy_upgrade", "gun", "kwk36_l45_37")
	var p := _panel(m)
	var sent: Array = []
	p.action_requested.connect(func(a: String, k: String, i: String, s: int) -> void: sent.append([a, k, i, s]))
	p.open()
	p.select_tab(1)
	p._refresh_now()
	(p._tree_rows["gun|kwk38_l55_20"]["button"] as Button).pressed.emit()
	assert_eq(sent, [["equip_gun", "gun", "kwk38_l55_20", -1]], "an owned gun: one click fits it")
	# the sim applies it; the same controls now read the new state (the rows are not rebuilt, the click reads the current action)
	_do(m, "equip_gun", "gun", "kwk38_l55_20")
	var key_before := p._up_key
	p._refresh_now()
	assert_eq(p._up_key, key_before, "same tank, same tree: the controls stay (a rebuild between press and release would lose the click)")
	assert_eq((p._tree_rows["gun|kwk38_l55_20"]["state"] as Label).text, "Fitted")
	assert_eq((p._tree_rows["gun|kwk36_l45_37"]["state"] as Label).text, "Equip")
	sent.clear()
	(p._tree_rows["gun|kwk36_l45_37"]["button"] as Button).pressed.emit()
	assert_eq(sent, [["equip_gun", "gun", "kwk36_l45_37", -1]], "the action follows the state: buy before, equip after")


func test_panel_shows_the_tree_and_xp_of_the_tank_you_switch_to() -> void:
	var m := _match()
	_fund(m, 30.0, 100000)
	var germany := ""
	for o in Shop.tank_offers(m.state, _db, m.state.tanks[0]):
		if o["family"] != "pz2" and o["reason"] == "" and o["built"]:
			germany = str(o["family"])
			break
	assert_ne(germany, "")
	_do(m, "buy_tank", "", germany)
	assert_eq(m.state.tanks[0].tank_id, germany)
	var p := _panel(m)
	p.open()
	p.select_tab(1)
	p._refresh_now()
	assert_true(p._up_key.begins_with(germany + "|"), "the tree of the tank you drive")
	assert_false(p._tree_rows.has("gun|kwk38_l55_20"), "not the pz2 tree")
	assert_eq((p._tree_xp as Label).text if p._tree_xp != null else "Tank XP 0", "Tank XP 0", "its own XP (pz2's 30 stay with pz2)")
	_do(m, "switch_tank", "", "pz2")
	p._refresh_now()
	assert_true(p._up_key.begins_with("pz2|"))
	assert_eq((p._tree_xp as Label).text, "Tank XP 30", "and back: the XP is kept per tank")


func _headings(p: ShopPanel) -> Array[String]:
	var out: Array[String] = []
	for c in p._up_page.get_children():
		if c is Label:
			out.append((c as Label).text)
	return out


func test_the_default_round_of_a_gun_that_is_not_fitted_is_not_loaded() -> void:
	var m := _match()
	_fund(m, 0.0, 250)
	var r := _rows(m)
	assert_eq(r["ammo|kwk36_l45_37/ap"]["state_text"], "", "the standard round of a gun you do not own: nothing")
	assert_ne(r["ammo|kwk36_l45_37/ap"]["look"], ShopModel.ACTIVE)
	assert_false(r["ammo|kwk36_l45_37/ap"]["clickable"])
	assert_eq(r["ammo|kwk38_l55_20/ap"]["state_text"], "Loaded", "the fitted gun's loaded round")
	_fund(m, 200.0, 1000)
	_do(m, "buy_upgrade", "gun", "kwk36_l45_37")
	_do(m, "equip_gun", "gun", "kwk38_l55_20")
	r = _rows(m)
	assert_ne(r["ammo|kwk36_l45_37/ap"]["state_text"], "Loaded", "owned but not fitted")
	assert_eq(r["ammo|kwk36_l45_37/ap"]["state_text"], "Owned")
	assert_eq(r["ammo|kwk38_l55_20/ap"]["state_text"], "Loaded")


func test_hull_tooltip_is_the_step_name_not_a_bare_note() -> void:
	var live := DataDB.new()
	assert_eq(live.load_dir("res://data"), PackedStringArray())
	var m := EconomyTestUtil.new_match(live, [[0, "stug3"], [1, "stuart"]], 1, true)
	var own := m.state.tanks[0]
	for r in UpgradeTree.rows(Shop.upgrade_offers(m.state, live, own), live, _hud["shop"], m.rules, 0):
		if r["kind"] == "hull":
			assert_true(r["tip"] == r["name"] or r["tip"] == "%s: %s" % [r["name"], r["state_text"]], "the step's name, or its name and why it is locked, never the data note: %s" % r["tip"])


func _match_with_a_spare_tank() -> Match:
	var m := _match()
	_fund(m, 100.0, 100000)
	_do(m, "buy_upgrade", "hull", "hull_2")
	for o in Shop.tank_offers(m.state, _db, m.state.tanks[0]):
		if o["family"] != "pz2" and o["reason"] == "" and o["built"]:
			_do(m, "buy_tank", "", str(o["family"]))
			break
	assert_ne(m.state.tanks[0].tank_id, "pz2")
	return m


func test_tank_offers_say_what_an_owned_tank_sells_for() -> void:
	var m := _match_with_a_spare_tank()
	var offers := Shop.tank_offers(m.state, _db, m.state.tanks[0])
	for o in offers:
		if o["family"] == "pz2":
			assert_eq(o["sell_reason"], "")
			assert_eq(int(o["sell_value"]), 30, "60 % of the 50 gold fee; a free starter sells for its fees only")


func test_sell_button_confirms_with_a_second_click_and_sends_sell_tank() -> void:
	var m := _match_with_a_spare_tank()
	var p := _panel(m)
	var sent: Array = []
	p.action_requested.connect(func(a: String, k: String, i: String, s: int) -> void: sent.append([a, k, i, s]))
	p.open()
	var sb: Button = p._sell_buttons["pz2"]
	assert_true(sb.visible, "an owned tank you do not sit in")
	assert_eq(sb.text, "Sell: 30 gold")
	assert_false(sb.disabled)
	var active: Button = p._sell_buttons[m.state.tanks[0].tank_id]
	assert_false(active.visible, "not the tank you sit in")
	for fam: String in p._sell_buttons:
		if fam != "pz2" and fam != m.state.tanks[0].tank_id:
			assert_false((p._sell_buttons[fam] as Button).visible, "a tank you do not own has no sell button")
	sb.pressed.emit()
	assert_eq(sent, [], "the first click only asks")
	p._refresh_now()
	assert_eq(sb.text, "Confirm: +30 gold")
	sb.pressed.emit()
	assert_eq(sent, [["sell_tank", "", "pz2", -1]], "the second click sells")
	p._refresh_now()
	assert_eq(sb.text, "Sell: 30 gold", "and it is back to the plain button")
	# the sim sells it for that value
	var gold := m.state.tanks[0].econ.gold
	var ev := _do(m, "sell_tank", "", "pz2")
	assert_eq(m.state.tanks[0].econ.gold, gold + 30)
	assert_eq(EconomyTestUtil.of(ev, &"sold").size(), 1)
	p._refresh_now()
	assert_false(sb.visible, "sold: it is not owned any more")


func test_sell_confirm_runs_out_and_other_clicks_cancel_it() -> void:
	var m := _match_with_a_spare_tank()
	var p := _panel(m)
	var sent: Array = []
	p.action_requested.connect(func(a: String, k: String, i: String, s: int) -> void: sent.append([a, k, i, s]))
	p.open()
	var sb: Button = p._sell_buttons["pz2"]
	sb.pressed.emit()
	assert_eq(p._sell_pending, "pz2")
	p._process(float(_hud["shop"]["sell"]["confirm_s"]) - 0.5)
	assert_eq(p._sell_pending, "pz2", "still waiting")
	p._process(0.6)
	assert_eq(p._sell_pending, "", "the confirm step runs out")
	sb.pressed.emit()
	p.select_tab(1)
	assert_eq(p._sell_pending, "", "leaving the tab cancels it")
	p.select_tab(0)
	sb.pressed.emit()
	p.close()
	assert_eq(p._sell_pending, "", "so does closing the shop")
	sb.pressed.emit()
	sb.pressed.emit()
	assert_eq(sent, [["sell_tank", "", "pz2", -1]] as Array, "one sale, only after its own confirm")


func test_a_free_starter_without_fees_shows_a_sale_value_of_zero_plainly() -> void:
	var m := _match()
	_fund(m, 0.0, 100000)
	for o in Shop.tank_offers(m.state, _db, m.state.tanks[0]):
		if o["family"] != "pz2" and o["reason"] == "" and o["built"]:
			_do(m, "buy_tank", "", str(o["family"]))
			break
	var p := _panel(m)
	p.open()
	var sb: Button = p._sell_buttons["pz2"]
	assert_true(sb.visible)
	assert_eq(sb.text, "Sell: 0 gold", "the sim's sell_value is 0: shown as it is")
	assert_true(ShopPanel.is_actionable(sb), "the sim's sell_reason is empty: still allowed")


func test_a_sale_away_from_the_hq_is_greyed_and_its_click_says_why() -> void:
	var m := _match_with_a_spare_tank()
	var p := _panel(m)
	p.open()
	m.state.tanks[0].pos = m.state.tanks[0].pos + Vector2(2000.0, 0.0)   # out of the HQ's reach: the sim says out_of_range
	p._refresh_now()
	var sb: Button = p._sell_buttons["pz2"]
	assert_true(p.view_only())
	assert_false(ShopPanel.is_actionable(sb), "view only: greyed")
	assert_eq(sb.text, "Sell: 30 gold", "the sale itself is fine (the sim's remote answer), only the HQ is far")
	var sent: Array = []
	p.action_requested.connect(func(a: String, k: String, i: String, s: int) -> void: sent.append([a, k, i, s]))
	sb.pressed.emit()
	sb.pressed.emit()
	assert_eq(sent, [], "a greyed sell button sends nothing, not even on the second click")
	assert_true(p.footer()["shown"])
	assert_eq(p.footer()["reason"], "go back to your HQ", "the sim's own check without the remote flag")
	assert_string_contains(p.footer()["detail"], "m away")


# --- the HUD ------------------------------------------------------------------------------------------------------------------------

func _skin() -> HudSkin:
	var s := HudSkin.new()
	s.load_data(HudSkin.read_data())
	return s


func _economy_hud(m: Match) -> EconomyHud:
	var eco := EconomyHud.new()
	eco.setup(_db, _hud, "B", _layout, _skin())
	add_child_autofree(eco)
	eco.bind(m, 0, null)
	return eco


func test_the_upgrade_ready_toast_comes_once_per_upgrade_when_xp_and_gold_are_both_there() -> void:
	var m := _match()
	var eco := _economy_hud(m)
	var toasts: Array[String] = []
	eco.toast_requested.connect(func(t: String) -> void: toasts.append(t))
	m.state.tick = 30
	eco.on_step([] as Array[SimEvent])
	assert_eq(toasts, [] as Array[String], "no XP, nothing ready")
	_fund(m, 30.0, 49)
	m.state.tick = 60
	eco.on_step([] as Array[SimEvent])
	assert_eq(toasts.size(), 1, "XP is there, one gold is missing for the hull: but the 20 XP + 40 gold round is ready")
	assert_true(toasts[0].contains("Tungsten core"), toasts[0])
	_fund(m, 30.0, 250)
	m.state.tick = 90
	eco.on_step([] as Array[SimEvent])
	assert_eq(toasts.size(), 2)
	assert_true(toasts[1].contains("Bolted plates") and toasts[1].contains("30 XP + 50 gold") and toasts[1].contains("(B)"), toasts[1])
	for tick in [120, 150, 180, 210]:
		m.state.tick = tick
		eco.on_step([] as Array[SimEvent])
	assert_eq(toasts.size(), 2, "told once per upgrade: the same ones do not come again")
	m.state.tick = 91   # between two checks: nothing is evaluated
	_fund(m, 80.0, 1000)
	eco.on_step([] as Array[SimEvent])
	assert_eq(toasts.size(), 2)
	m.state.tick = 240
	eco.on_step([] as Array[SimEvent])
	assert_eq(toasts.size(), 3, "a new one (the 37 mm, 40 XP + 60 gold) is announced on its own")
	assert_true(toasts[2].contains("upgrades ready"), "two ready at once (the 37 mm and the 37 mm configuration): one message, not a chain: %s" % toasts[2])


func test_the_toast_also_comes_away_from_the_hq_and_only_once() -> void:
	var m := _match()
	var eco := _economy_hud(m)
	var toasts: Array[String] = []
	eco.toast_requested.connect(func(t: String) -> void: toasts.append(t))
	_fund(m, 30.0, 250)
	var own := m.state.tanks[0]
	own.pos = own.pos + Vector2(m.state.economy.shop_radius_m + 50.0, 0.0)
	assert_eq(Shop.check(m.state, _db, own, "buy_upgrade", "hull", "hull_2"), "out_of_range", "the offer's own reason away from the HQ")
	for tick in [30, 60, 90, 120]:
		m.state.tick = tick
		eco.on_step([] as Array[SimEvent])
	assert_eq(toasts.size(), 1, "the round and the hull in one message, though the tank is far from its HQ")
	assert_true(toasts[0].contains("2 upgrades ready") and toasts[0].contains("Bolted plates"), str(toasts))
	own.pos = m.state.map.objectives_of_kind(&"hq")[0].pos if own.team == 0 else own.pos
	for tick in [150, 180]:
		m.state.tick = tick
		eco.on_step([] as Array[SimEvent])
	assert_eq(toasts.size(), 1, "back at the HQ: not told again")


func test_the_toast_does_not_fire_for_an_upgrade_that_is_locked_by_order() -> void:
	var m := _match()
	var eco := _economy_hud(m)
	var toasts: Array[String] = []
	eco.toast_requested.connect(func(t: String) -> void: toasts.append(t))
	_fund(m, 1000.0, 100000)
	for tick in [30, 60, 90, 120, 150, 180, 210, 240, 270, 300]:
		m.state.tick = tick
		eco.on_step([] as Array[SimEvent])
	var all := "|".join(PackedStringArray(toasts))
	assert_false(all.contains("Extra plates"), "hull 3 needs hull 2 first")
	assert_false(all.contains(str(_db.gun("kwk39_l60")["name"])), "the 5 cm needs the 37 first")
	assert_true(all.contains("Bolted plates"))


func test_new_refusal_reasons_have_toast_texts() -> void:
	var m := _match()
	var eco := _economy_hud(m)
	var toasts: Array[String] = []
	eco.toast_requested.connect(func(t: String) -> void: toasts.append(t))
	for reason in ["xp", "deployed", "not_owned", "active", "last", "requires", "owned", "gold"]:
		eco.on_step([SimEvent.new(5, &"shop_refused", {"tank": 0, "action": "buy_upgrade", "kind": "hull", "id": "x", "reason": reason})] as Array[SimEvent])
	assert_eq(toasts, [
		"Not enough tank XP", "Pack up the gun first", "You do not own that yet", "You are driving that tank",
		"You cannot sell your last tank", "Buy the earlier upgrade first", "Already owned", "Not enough gold",
	] as Array[String])
	toasts.clear()
	eco.on_step([SimEvent.new(5, &"sold", {"tank": 0, "action": "sell_tank", "kind": "", "id": "pz2", "family": "pz2", "gold_gained": 30, "gold": 100, "xp_lost": 5})] as Array[SimEvent])
	assert_eq(toasts, ["Sold %s for 30 gold" % _db.tank("pz2")["name"]] as Array[String])


func test_every_refusal_reason_of_the_upgrade_actions_has_a_text() -> void:
	var texts: Dictionary = _hud["economy"]["texts"]["shop_refused"]
	for reason in ["xp", "gold", "requires", "owned", "deployed", "not_owned", "active", "last", "unknown", "out_of_range"]:
		assert_true(texts.has(reason) and str(texts[reason]) != "", reason)
	var reasons: Dictionary = _hud["shop"]["reasons"]
	for reason in ["xp", "gold", "requires", "owned", "deployed", "not_owned", "active", "last"]:
		assert_true(reasons.has(reason), reason)
	assert_eq(ShopModel.reason_text("xp", reasons, {"need_xp": 15}), "need 15 more XP")
	assert_eq(ShopModel.reason_text("xp", reasons, {"need_xp": -3}), "need 0 more XP", "never negative")


func test_the_hud_names_the_loaded_round() -> void:
	var m := _match()
	_fund(m, 100.0, 1000)
	var own := m.state.tanks[0]
	var hud := Hud.new()
	hud.setup(_db, _hud, _db.view("world")["tank"])
	assert_eq(hud.ammo_label(own), "AP", "the standard round without a name: its kind")
	assert_eq(TankCluster.ammo_label(own), "AP")
	_do(m, "buy_upgrade", "ammo", "ap_tungsten")
	assert_eq(own.def.gun.default_ammo, "ap_tungsten", "the sim loaded it")
	assert_eq(hud.ammo_label(own), "Tungsten core", "by its data name (B283)")
	assert_eq(TankCluster.ammo_label(own), "TUNGSTEN CORE")
	assert_eq(TankStats.of(own, own, m.rules.armour)["round"], "Tungsten core")
	assert_eq(TankStats.round_label(own.def.gun, "he_big"), "HE_BIG", "a round this gun has no name for, with its own id: the id")
	_do(m, "equip_ammo", "ammo", "ap")
	assert_eq(hud.ammo_label(own), "AP", "back on the standard round")
	assert_eq(TankStats.round_label(own.def.gun, "apcr"), "Tungsten-core rounds", "a round the gun names: its data name")
	hud.free()


func test_enemy_plates_show_the_round_the_enemy_has_loaded() -> void:
	var m := _match([[0, "stuart"], [1, "pz2", {"ammo": "ap_tungsten"}]])
	var enemy := m.state.tanks[1]
	assert_eq(enemy.def.gun.default_ammo, "ap_tungsten", "the seat starts on the unlocked round")
	var plate := InfoPlates.content(m, 0, enemy, _db, _hud)
	assert_eq(int(plate["pen"]), roundi(enemy.def.gun.pen_of("ap_tungsten")), "the loaded round's penetration, not the standard round's")
	assert_ne(int(plate["pen"]), roundi(enemy.def.gun.pen_of("ap")))
	assert_eq(int(plate["dmg"]), roundi(enemy.def.gun.base_damage("ap_tungsten")))
	assert_eq(plate["pen_text"], "PEN %d" % int(plate["pen"]))
	var st := TankStats.of(m.state.tanks[0], enemy, m.rules.armour)
	assert_eq(st["round"], "Tungsten core")


func test_the_cluster_shows_the_tank_xp_and_the_round_name() -> void:
	var m := _match()
	_fund(m, 45.9, 1000)
	var parent := Control.new()
	parent.size = Vector2(1920, 1080)
	add_child_autofree(parent)
	var c := TankCluster.new()
	c.setup(_hud, {"Q": "Q", "E": "E"}, ["1", "2", "3", "4"], _layout, _skin())
	parent.add_child(c)
	c.bind(m, 0)
	c.tick(0.1)
	assert_true(c._tank_xp_text.begins_with("TANK") and c._tank_xp_text.contains("45"), "floored, never more than the tank has: %s" % c._tank_xp_text)
	var pick: Rect2 = c._lay["pick"]
	assert_lte(c.text_w("label", c._tank_xp_text, int(_hud["ability_ui"]["round_label"]["min_size"])), pick.size.x, "fits the pick slot at its smallest size")
	var redraws := c.redraws
	_fund(m, 46.0, 1000)
	c.tick(0.1)
	assert_true(c._tank_xp_text.contains("46"))
	assert_eq(c.redraws, redraws + 1, "a change of the XP is one redraw")
	_do(m, "buy_upgrade", "ammo", "ap_tungsten")
	c.tick(0.1)
	assert_eq(c._ammo, "TUNGSTEN CORE")
	var room := (c._lay["ammo"] as Rect2).size.x - c._mag_w - 8.0
	var fit: Array = c._fit_round(c._ammo, room, int(c._cfg["hp"]["shell_size"]))
	assert_lte(c.text_w("label", str(fit[0]), int(fit[1])), room, "a long round name is fitted into the ammo box")
	var long_fit: Array = c._fit_round("A VERY LONG ROUND NAME INDEED", 60.0, 15)
	assert_lte(c.text_w("label", str(long_fit[0]), int(long_fit[1])), 60.0)
	assert_true(str(long_fit[0]).ends_with("."), "cut with the ellipsis")


func test_no_tank_xp_readout_when_the_data_has_no_xp_costs() -> void:
	var m := _match([[0, "pz2"], [1, "stuart"]], EconomyTestUtil.snapshot_db())
	m.state.economy.tank_xp_on = false   # data without any XP cost
	var parent := Control.new()
	parent.size = Vector2(1920, 1080)
	add_child_autofree(parent)
	var c := TankCluster.new()
	c.setup(_hud, {"Q": "Q", "E": "E"}, ["1", "2", "3", "4"], _layout, _skin())
	parent.add_child(c)
	c.bind(m, 0)
	c.tick(0.1)
	assert_eq(c._tank_xp_text, "")


# --- the live data -------------------------------------------------------------------------------------------------------------------

# live data on purpose: every tank of the game must build a readable tree (structure only: rows exist, numbers and states are filled in, no numbers pinned)
func test_every_live_tank_builds_a_tree_with_filled_rows() -> void:
	var live := DataDB.new()
	assert_eq(live.load_dir("res://data"), PackedStringArray())
	var checked := 0
	for id in live.tank_ids():
		var side := str(live.tank(id).get("side", ""))
		var other := "pz2" if side == "allies" else "stuart"
		var m := EconomyTestUtil.new_match(live, [[0, id], [1, other]], 1, true)
		var own := m.state.tanks[0]
		own.econ.gold = 100000
		own.econ.family(id).xp = 100000.0
		var rows := UpgradeTree.rows(Shop.upgrade_offers(m.state, live, own), live, _hud["shop"], m.rules, own.econ.gold)
		var guns := 0
		for r in rows:
			if r["kind"] == "head" or r["kind"] == "xp":
				continue
			assert_ne(str(r["name"]), "", "%s %s: a name" % [id, r["key"]])
			assert_ne(str(r["numbers"]), "", "%s %s: numbers" % [id, r["key"]])
			if not (r["kind"] == "ammo" and r["tag"] == "standard"):   # (the standard round of a gun you do not own says nothing)
				assert_ne(str(r["state_text"]), "", "%s %s: a state" % [id, r["key"]])
			assert_false(str(r["numbers"]).contains("%d") or str(r["numbers"]).contains("%s"), "%s %s: unfilled format %s" % [id, r["key"], r["numbers"]])
			if r["kind"] == "gun":
				guns += 1
		assert_gte(guns, 1, "%s has a gun row" % id)
		if live.tank(id).has("hulls"):
			assert_true(rows.size() > 0 and rows[0]["kind"] == "xp", "%s: a tree tank shows its tank XP" % id)
		checked += 1
	assert_gt(checked, 15)


func test_the_tank_xp_readout_shows_four_digits() -> void:
	var m := _match()
	var parent := Control.new()
	parent.size = Vector2(1920, 1080)
	add_child_autofree(parent)
	var c := TankCluster.new()
	c.setup(_hud, {"Q": "Q", "E": "E"}, ["1", "2", "3", "4"], _layout, _skin())
	parent.add_child(c)
	c.bind(m, 0)
	var min_px := int(_hud["ability_ui"]["round_label"]["min_size"])
	var pick: Rect2 = c._lay["pick"]
	for xp in [7.0, 150.0, 1500.0, 9999.0]:
		_fund(m, xp, 100)
		c.tick(0.1)
		assert_true(c._tank_xp_text.contains(str(int(xp))), "%s shows its whole number: %s" % [xp, c._tank_xp_text])
		assert_lte(c.text_w("label", c._tank_xp_text, min_px), pick.size.x, "%s fits the slot at the smallest size" % xp)
		var fit: Array = c._fit_round(c._tank_xp_text, pick.size.x, int(c._cfg["label_size"]))
		assert_eq(str(fit[0]), c._tank_xp_text, "%s is drawn whole, not cut" % xp)


func test_a_long_round_name_falls_back_to_a_shorter_form_by_the_rule() -> void:
	var db := EconomyTestUtil.hull_db(func(files: Dictionary) -> void:
		((files["guns/kwk38_l55_20.json"]["ammo"] as Dictionary)["ap_tungsten"] as Dictionary)["name"] = "Tungsten rounds (hollow core)")
	var m := _match([[0, "pz2"], [1, "stuart"]], db)
	_fund(m, 100.0, 1000)
	m.step({0: EconomyTestUtil.shop_cmd("buy_upgrade", "ammo", "ap_tungsten")})
	var own := m.state.tanks[0]
	var rule: Array = _hud["ability_ui"]["round_label"]["short_rule"]
	assert_eq(TankCluster.ammo_candidates(own, rule), ["TUNGSTEN ROUNDS (HOLLOW CORE)", "TUNGSTEN ROUNDS", "AP"] as Array[String])
	assert_eq(TankCluster.ammo_label(own), "TUNGSTEN ROUNDS (HOLLOW CORE)", "the full name stays the label")
	var parent := Control.new()
	parent.size = Vector2(1920, 1080)
	add_child_autofree(parent)
	var c := TankCluster.new()
	c.setup(_hud, {"Q": "Q", "E": "E"}, ["1", "2", "3", "4"], _layout, _skin())
	parent.add_child(c)
	c.bind(m, 0)
	c.tick(0.1)
	var cands: Array[String] = c._ammo_cands
	assert_eq(c._fit_candidates(cands, 1000.0, 15)[0], "TUNGSTEN ROUNDS (HOLLOW CORE)", "a wide box: the whole name")
	var mid := c.text_w("label", "TUNGSTEN ROUNDS", 11) + 2.0
	assert_eq(c._fit_candidates(cands, mid, 15)[0], "TUNGSTEN ROUNDS", "the name up to the bracket")
	assert_eq(c._fit_candidates(cands, 30.0, 15)[0], "AP", "then the kind, never a cut word")
	var heat := EconomyTestUtil.snapshot_db()
	var m2 := _match([[0, "pz4g", {"gun": "kwk37_l24"}], [1, "m4_75"]], heat)
	assert_eq(TankCluster.ammo_candidates(m2.state.tanks[0], rule)[0], "HE", "a plain name has one form")
	assert_eq(TankCluster.ammo_candidates(m2.state.tanks[0], rule).size(), 1)

extends GutTest
## Stat items (ADR 0040, `TankDef.compose`: hull step, kit, engine, then the item layer, then the crew) together with the hull steps of the upgrade tree
## (progression overhaul 1b-1d part B), through the real shop and match: a seat that carries an HP or armour item and then buys hull step 2 gets the step's
## HP / plates **with the item applied**, keeps its HP fraction across the recompose, and the Alt plate (`InfoPlates.content` / [TankStats]) reads the same
## composed numbers. Relations to the data, not pinned numbers: the item is found in `items.json` by what it changes, the step in the tank's `hulls`.
##
## live data on purpose: items x hull steps of the flipped data (every tank has `hulls`, `items.json` has the stat items); the test finds an item by its
## stat form and the tanks by their `hulls`, so a retune moves nothing here. Tank 0 = the tree tank under test (team 0, at its HQ), tank 1 = an enemy.

## Tanks under test: [own id, enemy id]. One of each side; both have `hulls` with a step 2 priced in XP + gold.
const PAIRS: Array = [["m4_75", "pz4g"], ["pz4g", "m4_75"]]

var _db: DataDB
var _hud: Dictionary


func before_all() -> void:
	# live data on purpose: items x hull steps of the flipped data
	_db = EconomyTestUtil.load_db()
	_hud = _db.view("hud")


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _match(own: String, enemy: String, db: DataDB = null) -> Match:
	return EconomyTestUtil.new_match(db if db != null else _db, [[0, own], [1, enemy]], 1, true)


func _do(m: Match, action: String, kind: String = "", id: String = "", tank: int = 0) -> Array[SimEvent]:
	return m.step({tank: EconomyTestUtil.shop_cmd(action, kind, id)})


func _refused(events: Array[SimEvent]) -> String:
	var r := EconomyTestUtil.of(events, &"shop_refused")
	return "" if r.is_empty() else str(r[0].data["reason"])


## The first plain component stat item of `items.json` (no recipe, no level) whose only stat is [param stat] in the form [param form] ("flat" / "pct").
func _item_for(stat: String, form: String) -> String:
	var all: Dictionary = _db.items()["items"]
	var ids: Array = all.keys()
	ids.sort()
	for id: String in ids:
		var it: Dictionary = all[id]
		if str(it.get("kind", "")) != "stat" or it.has("components") or it.has("from"):
			continue
		var stats: Dictionary = it["stats"]
		if stats.size() == 1 and stats.has(stat) and (stats[stat] as Dictionary).has(form) and (stats[stat] as Dictionary).size() == 1:
			return id
	return ""


## [param base] with the item bonus and the cap of [param stat] (`items.json` `caps`, against [param base]), as the data describes it.
func _with_item(item_id: String, stat: String, form: String, base: float) -> float:
	var bonus := _bonus(item_id, stat, form)
	var v := base + bonus if form == "flat" else base * (1.0 + bonus)
	return minf(v, base * (1.0 + float(_db.items()["caps"][stat])))


func _bonus(item_id: String, stat: String, form: String) -> float:
	return float(_db.items()["items"][item_id]["stats"][stat][form])


## The hull step [param n] (1-based) of tank [param id] as data.
func _step(id: String, n: int) -> Dictionary:
	return (_db.tank(id)["hulls"] as Array)[n - 1]


## Gives tank 0 the XP of its family and the gold; the family's XP is what `buy_upgrade` hull spends.
func _fund(m: Match, xp: float, gold: int) -> void:
	var t := m.state.tanks[0]
	t.econ.gold = gold
	t.econ.family(t.tank_id).xp = xp


func _buy_item(m: Match, id: String) -> void:
	_fund(m, 0.0, 1000)
	assert_eq(_refused(_do(m, "buy_item", "", id)), "", "the shop sells %s at the HQ" % id)
	assert_true(m.state.tanks[0].econ.slot_item.has(id), "%s sits in a slot" % id)


func _buy_hull_2(m: Match, own: String) -> Array[SimEvent]:
	var step := _step(own, 2)
	_fund(m, float(step["xp"]), int(step["fee"]))   # exactly the XP and the fee
	var ev := _do(m, "buy_upgrade", "hull", "hull_2")
	assert_eq(_refused(ev), "", "%s: hull_2 for %s XP + %s gold" % [own, str(step["xp"]), str(step["fee"])])
	assert_eq(m.state.tanks[0].def.loadout["hull"], "hull_2")
	return ev


# --- 1. an HP item, then hull step 2 -------------------------------------------------------------------------------

func _hp_item_then_hull(form: String) -> void:
	var item := _item_for("hp", form)
	assert_ne(item, "", "items.json has an hp item of form %s" % form)
	if item == "":
		return
	for pair: Array in PAIRS:
		var own: String = pair[0]
		var m := _match(own, pair[1])
		var t := m.state.tanks[0]
		var base_1: int = int(_db.tank(own)["hp"])
		var hp_2: int = int(_step(own, 2)["hp"])
		assert_eq(t.max_hp, base_1, "%s starts on step 1 at its data hp" % own)
		_buy_item(m, item)
		var with_item_1 := t.max_hp
		assert_gt(with_item_1, base_1, "%s: the %s item raises the max hp of step 1" % [own, form])
		assert_eq(t.hp, with_item_1, "a full tank stays full when the item is bought")
		t.hp = roundi(float(with_item_1) * 0.6)   # took damage
		var frac := float(t.hp) / float(with_item_1)
		var ev := _buy_hull_2(m, own)
		var expected := roundi(_with_item(item, "hp", form, float(hp_2)))
		assert_eq(t.def.max_hp, expected, "%s: max_hp = the step's HP with the %s item applied (hull first, then the item)" % [own, form])
		assert_eq(t.max_hp, t.def.max_hp, "the tank state follows the def")
		assert_gt(t.max_hp, hp_2, "more than the bare step")
		assert_ne(t.max_hp, with_item_1, "not the stale step 1 + item value")
		assert_eq(t.hp, clampi(roundi(frac * float(t.max_hp)), 1, t.max_hp), "%s: the hp fraction is kept (as _equip does)" % own)
		assert_almost_eq(float(t.hp) / float(t.max_hp), frac, 1.0 / float(t.max_hp), "...about 60 % before and after")
		var eq := EconomyTestUtil.of(ev, &"equipped")
		assert_eq(eq.size(), 1)
		assert_eq(eq[0].data["max_hp"], t.max_hp, "the equipped event reports the composed max hp")
		assert_eq(eq[0].data["hp"], t.hp)
		assert_true(t.econ.slot_item.has(item), "the item is still carried after the hull purchase")
		EconomyTestUtil.cleanup()


func test_flat_hp_item_then_hull_step_2_composes_hull_first_then_the_item() -> void:
	_hp_item_then_hull("flat")


func test_pct_hp_item_then_hull_step_2_composes_hull_first_then_the_item() -> void:
	_hp_item_then_hull("pct")


func test_hull_step_2_first_then_the_hp_item_gives_the_same_max_hp() -> void:
	var item := _item_for("hp", "flat")
	for pair: Array in PAIRS:
		var own: String = pair[0]
		var a := _match(own, pair[1])
		_buy_item(a, item)
		_buy_hull_2(a, own)
		var b := _match(own, pair[1])
		_buy_hull_2(b, own)
		_buy_item(b, item)
		assert_eq(a.state.tanks[0].max_hp, b.state.tanks[0].max_hp, "%s: the order of item and hull does not matter" % own)
		assert_eq(a.state.tanks[0].def.max_hp, b.state.tanks[0].def.max_hp)
		EconomyTestUtil.cleanup()


# --- 2. an armour item, then hull step 2 ---------------------------------------------------------------------------

func _armour_item_then_hull(form: String) -> void:
	var item := _item_for("armour", form)
	assert_ne(item, "", "items.json has an armour item of form %s" % form)
	if item == "":
		return
	for pair: Array in PAIRS:
		var own: String = pair[0]
		var m := _match(own, pair[1])
		var t := m.state.tanks[0]
		_buy_item(m, item)
		_buy_hull_2(m, own)
		var armour: Dictionary = _step(own, 2)["armour"]
		for face: String in ["front", "side", "rear"]:
			var step_mm := float((armour[face] as Dictionary)["mm"])
			assert_almost_eq(t.def.plate(face).x, _with_item(item, "armour", form, step_mm), 1e-3, "%s %s: the fitted step 2 plate with the %s item" % [own, face, form])
			assert_gt(t.def.plate(face).x, step_mm, "%s %s: ...and above the bare plate" % [own, face])
			assert_almost_eq(t.def.plate(face).y, deg_to_rad(float((armour[face] as Dictionary)["slope_deg"])), 1e-5, "%s %s: the slope is the step's, the item does not touch it" % [own, face])
		var roof := float(armour["roof_mm"])
		assert_almost_eq(t.def.roof_mm, _with_item(item, "armour", form, roof), 1e-3, "%s: the roof too" % own)
		EconomyTestUtil.cleanup()


func test_flat_armour_item_adds_to_the_fitted_step_2_plates() -> void:
	_armour_item_then_hull("flat")


func test_pct_armour_item_scales_the_fitted_step_2_plates() -> void:
	_armour_item_then_hull("pct")


# --- 3. the Alt plate / TankStats ----------------------------------------------------------------------------------

## Alt plate of tank 0 seen by the enemy (tank 1); the plate does not check the sight rule.
func _plate_of_tank_0(m: Match) -> Dictionary:
	return InfoPlates.content(m, 1, m.state.tanks[0], _db, _hud)


func _front_mm(plate: Dictionary) -> int:
	return int((plate["armour"] as Array)[0]["text"])


func test_the_alt_plate_shows_hull_step_and_armour_item() -> void:
	var item := _item_for("armour", "flat")
	for pair: Array in PAIRS:
		var own: String = pair[0]
		var m := _match(own, pair[1])
		var plain := _plate_of_tank_0(m)
		assert_false(plain.is_empty(), "the enemy gets a plate of tank 0")
		_buy_item(m, item)
		var with_item := _plate_of_tank_0(m)
		_buy_hull_2(m, own)
		var both := _plate_of_tank_0(m)
		var m2 := _match(own, pair[1])
		_buy_hull_2(m2, own)
		var hull_only := _plate_of_tank_0(m2)
		assert_gt(_front_mm(with_item), _front_mm(plain), "%s: the item shows on the plate" % own)
		assert_gt(_front_mm(both), _front_mm(hull_only), "%s: hull step 2 + item reads above step 2 alone" % own)
		assert_gt(_front_mm(both), _front_mm(with_item), "%s: ...and above the family's step 1 + item" % own)
		var faces := (both["armour"] as Array).size()
		for i in faces:
			assert_gt(int((both["armour"] as Array)[i]["text"]), int((hull_only["armour"] as Array)[i]["text"]), "%s face %d: every face gets the item" % [own, i])
		# the plate reads the composed def: the same numbers TankStats gives
		var stats := TankStats.of(m.state.tanks[1], m.state.tanks[0], m.rules.armour)
		for i in faces:
			assert_eq(int((both["armour"] as Array)[i]["text"]), int((stats["armour"] as Array)[i]["mm"]))
		EconomyTestUtil.cleanup()


func test_the_alt_plate_shows_the_hp_of_hull_step_and_hp_item() -> void:
	var item := _item_for("hp", "flat")
	for pair: Array in PAIRS:
		var own: String = pair[0]
		var m := _match(own, pair[1])
		var step_1 := _plate_of_tank_0(m)
		_buy_item(m, item)
		_buy_hull_2(m, own)
		var plate := _plate_of_tank_0(m)
		var t := m.state.tanks[0]
		assert_gt(int(plate["max_hp"]), int(step_1["max_hp"]), "%s: the plate shows more max hp than the family's step 1" % own)
		assert_gt(int(plate["max_hp"]), int(_step(own, 2)["hp"]), "...and more than the bare step 2")
		assert_eq(int(plate["max_hp"]), t.max_hp)
		assert_eq(int(plate["hp"]), t.hp)
		EconomyTestUtil.cleanup()


func test_the_alt_plate_speed_and_pen_follow_the_composed_def() -> void:
	# a speed item and a pen item change the plate's speed / pen readout on top of the step's mobility
	var speed_item := _item_for("speed", "pct")
	var pen_item := _item_for("pen", "pct")
	assert_ne(speed_item, "")
	assert_ne(pen_item, "")
	for pair: Array in PAIRS:
		var own: String = pair[0]
		var bare := _match(own, pair[1])
		_buy_hull_2(bare, own)
		var hull_only := _plate_of_tank_0(bare)
		var m := _match(own, pair[1])
		_buy_item(m, speed_item)
		_buy_item(m, pen_item)
		_buy_hull_2(m, own)
		var plate := _plate_of_tank_0(m)
		var t := m.state.tanks[0]
		assert_eq(plate["speed_text"], "%d km/h" % roundi(t.def.max_fwd_mps * 3.6), "%s: the plate's speed is the composed top speed" % own)
		assert_gt(int(plate["speed_text"].split(" ")[0]), int(hull_only["speed_text"].split(" ")[0]), "%s: the speed item shows on top of the step's mobility" % own)
		assert_gt(int(plate["pen"]), int(hull_only["pen"]), "%s: the pen item shows" % own)
		EconomyTestUtil.cleanup()


# --- 4. selling / switching tanks keeps the items ------------------------------------------------------------------

func test_items_stay_with_the_player_when_a_tank_is_bought_and_the_old_one_sold() -> void:
	var item := _item_for("hp", "flat")
	var m := _match("m4_75", "pz4g")
	var t := m.state.tanks[0]
	_buy_item(m, item)
	_fund(m, 0.0, 5000)
	var fam := "stuart"   # tier 0: free below its tier, no cap trouble; an owned second family
	assert_eq(_refused(_do(m, "buy_tank", "", fam)), "", "a second tank")
	assert_eq(t.tank_id, fam)
	assert_true(t.econ.slot_item.has(item), "the item stays in the slot across a tank purchase")
	assert_eq(t.max_hp, int(_db.tank(fam)["hp"]) + roundi(_bonus(item, "hp", "flat")), "...and applies to the new tank's hp")
	var ev := _do(m, "sell_tank", "", "m4_75")
	assert_eq(_refused(ev), "", "the old tank sells")
	assert_true(t.econ.slot_item.has(item), "selling a tank does not touch the items")
	assert_eq(t.max_hp, int(_db.tank(fam)["hp"]) + roundi(_bonus(item, "hp", "flat")))

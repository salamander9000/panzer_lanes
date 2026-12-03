extends GutTest
## The ricochet chance in the HUD (ADR 0050, progression overhaul "Step 2 ricochet-chance" / "Prediction sites (HUD)"): the reticle suffix, the Alt plate
## and own-stats row, the shop texts of the two ricochet stats, and the hit log's "BOUNCE". The rule is tested in tests/sim/test_ricochet_chance.gd; the
## view only prints what the sim predicts. Fixture: `t_med` (medium, front 100 mm slope 0), gun `g_test` (flat pen 140 mm), ricochet table medium 0.20.

var _real: DataDB
var _hud: Dictionary


func before_all() -> void:
	_real = DataDB.new()
	assert_eq(_real.load_dir("res://data"), PackedStringArray())
	_hud = _real.view("hud")


func after_each() -> void:
	SimTestUtil.cleanup()


## A duel of two medium tanks; [param table] = the ricochet table of the armour rules ({} = the feature is off).
func _match(table: Dictionary, seats: Array = [[0, "t_med"], [1, "t_med"]]) -> Match:
	var opts: Dictionary = {"armour_mut": func(a: Dictionary) -> void:
		if not table.is_empty():
			a["ricochet_chance_by_class"] = table.duplicate(),
		"map_mut": func(map: Dictionary) -> void:
			(map["starts"]["a"] as Array).append({"team": 0, "pos": [10, 50], "heading_deg": 0})}
	var db := SimTestUtil.new_db(opts)
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	for s: Array in seats:
		setup.add_seat(s[0], s[1])
	var m := Match.new(db, setup, 1)
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(m, seats.size() - 1, Vector2(0, 0), 180.0)
	return m


func _plate(m: Match, id: int) -> Dictionary:
	return InfoPlates.content(m, 0, m.state.tanks[id], SimTestUtil.new_db(), _hud)


# --- the reticle readout ---------------------------------------------------------------------------------------------------

func test_result_text_without_a_chance_is_unchanged() -> void:
	var t: Dictionary = _hud["spread_preview"]["texts"]
	assert_eq(SpreadPreview.result_text({"hit": true, "result": "pen", "r": 1.18, "damage": 96, "ricochet_chance": 0.0}, t), "PEN 118 % · 96")
	assert_eq(SpreadPreview.result_text({"hit": true, "result": "pen", "r": 1.18, "damage": 96}, t), "PEN 118 % · 96", "a prediction without the key (unit / structure)")
	assert_eq(SpreadPreview.result_text({"hit": true, "result": "pen", "r": 1.18, "damage": 96, "ricochet_chance": 0.004}, t), "PEN 118 % · 96", "rounds to 0: nothing")


func test_result_text_appends_the_bounce_chance() -> void:
	var t: Dictionary = _hud["spread_preview"]["texts"]
	assert_eq(SpreadPreview.result_text({"hit": true, "result": "pen", "r": 1.18, "damage": 96, "ricochet_chance": 0.12}, t), "PEN 118 % · 96 · 12 % bounce")
	assert_eq(SpreadPreview.result_text({"hit": true, "result": "partial", "r": 0.74, "damage": 31, "ricochet_chance": 0.1}, t), "74 % · 31 · 10 % bounce")
	assert_eq(SpreadPreview.result_text({"hit": true, "result": "chip", "r": 0.2, "damage": 6, "ricochet_chance": 0.45}, t), "CHIP · 6 · 45 % bounce")
	assert_eq(SpreadPreview.result_text({"hit": true, "result": "pen", "r": 1.18, "damage": 96, "ricochet_chance": 0.1249}, t), "PEN 118 % · 96 · 12 % bounce", "whole percent")


func test_a_geometric_ricochet_keeps_its_own_text() -> void:
	var t: Dictionary = _hud["spread_preview"]["texts"]
	assert_eq(SpreadPreview.result_text({"hit": true, "result": "ricochet", "r": 1.2, "damage": 0, "ricochet_chance": 0.12}, t), "RICOCHET")
	assert_eq(SpreadPreview.bounce_percent({"hit": true, "result": "ricochet", "ricochet_chance": 0.12}), 0)
	assert_eq(SpreadPreview.result_text({"hit": false}, t), "")


func test_the_prediction_of_the_sim_feeds_the_text() -> void:
	var m := _match({"medium": 0.2})
	var view := ShotPreview.view_state(m.state, 0, [1])
	var pv := ShotPreview.preview(view, m.state.tanks[0], Vector2(0, 0), m.rules)
	var pred := ShotPreview.predict_any(view, m.state.tanks[0], pv, m.rules, m.state)
	assert_true(pred["hit"])
	assert_gt(float(pred["ricochet_chance"]), 0.0)
	var text := SpreadPreview.result_text(pred, _hud["spread_preview"]["texts"])
	assert_true(text.ends_with(" % bounce"), text)
	var off := _match({})
	var view2 := ShotPreview.view_state(off.state, 0, [1])
	var pv2 := ShotPreview.preview(view2, off.state.tanks[0], Vector2(0, 0), off.rules)
	var pred2 := ShotPreview.predict_any(view2, off.state.tanks[0], pv2, off.rules, off.state)
	assert_false(SpreadPreview.result_text(pred2, _hud["spread_preview"]["texts"]).contains("bounce"), "data without the table: no suffix")


# --- Alt plate and own stats -----------------------------------------------------------------------------------------------

func test_an_enemy_plate_shows_your_chance_against_its_front() -> void:
	var m := _match({"medium": 0.2})
	var c := _plate(m, 1)
	# pen 140 against 100 mm: the shell over-matches the plate, 0.20 x 100 / 140 = 14 %
	assert_eq(c["bounce"], 14)
	assert_eq(c["bounce_text"], "14 %")
	var stats := TankStats.of(m.state.tanks[0], m.state.tanks[1], m.rules.armour)
	assert_almost_eq(float(stats["bounce"]), 0.2 * 100.0 / 140.0, 1e-9)
	assert_almost_eq(float(stats["bounce_own"]), 0.2, 1e-9, "the tank's own chance")
	m.state.tanks[1].def.plates["front"] = Vector2(200.0, 0.0)   # armour above the pen: the whole chance
	assert_eq(_plate(m, 1)["bounce"], 20)
	assert_eq(c["armour"].size(), 3, "the armour row is as before")


func test_the_chance_against_a_thin_front_stops_at_the_half_floor() -> void:
	var m := _match({"medium": 0.2})
	m.state.tanks[1].def.plates["front"] = Vector2(50.0, 0.0)   # 50 mm front, pen 140
	assert_eq(_plate(m, 1)["bounce"], 10, "0.20 x 50 / 140 = 0.071 is under the half floor 0.10")


func test_an_ally_plate_and_the_own_stats_show_the_own_chance() -> void:
	var m := _match({"medium": 0.2}, [[0, "t_med"], [0, "t_med"], [1, "t_med"]])
	m.state.tanks[1].def.ricochet_add = 0.04   # items
	assert_eq(_plate(m, 1)["bounce"], 24, "class + items")
	m.state.tanks[0].mods.ricochet_add = 0.1   # Brace on the own tank
	var own := TankStats.of(m.state.tanks[0], m.state.tanks[0], m.rules.armour)   # (the two allies share the one composed def: items count for both)
	assert_almost_eq(float(own["bounce"]), 0.34, 1e-9, "class + items + Brace")
	assert_almost_eq(float(own["bounce_own"]), 0.34, 1e-9)


func test_no_table_no_bounce_group() -> void:
	var m := _match({})
	var c := _plate(m, 1)
	assert_eq(c["bounce"], 0)
	assert_eq(c["bounce_text"], "")
	assert_eq(float(TankStats.of(m.state.tanks[0], m.state.tanks[0], m.rules.armour)["bounce"]), 0.0)


func test_the_plate_key_changes_with_the_chance() -> void:
	var m := _match({"medium": 0.2})
	var k1 := str(_plate(m, 1)["key"])
	m.state.tanks[1].mods.ricochet_add = 0.05   # Brace on the target
	assert_ne(str(_plate(m, 1)["key"]), k1)


# --- shop texts ------------------------------------------------------------------------------------------------------------

func test_the_shop_texts_of_the_ricochet_stats() -> void:
	var cfg: Dictionary = _hud["shop"]["items"]
	assert_eq(ShopModel.effect_text({"ricochet_own": {"flat": 0.04}}, cfg), "+4 % own bounce")
	assert_eq(ShopModel.effect_text({"ricochet_target": {"flat": 0.04}}, cfg), "-4 % target bounce")
	assert_eq(ShopModel.effect_text({"armour": {"pct": 0.1}, "ricochet_own": {"flat": 0.06}}, cfg), "+10 % armour, +6 % own bounce", "stat_order")
	assert_eq(ShopModel.effect_text({"ricochet_own": {"flat": 0}}, cfg), "", "a zero part says nothing")
	assert_eq(ShopModel.effect_text({"hp": {"pct": 0.12}}, cfg), "+12 % HP", "stats without a scale are as before")


func test_the_alt_panel_sums_the_ricochet_stats() -> void:
	var cfg: Dictionary = _hud["shop"]["items"]
	var inv: Array[Dictionary] = [
		{"item": "deflector_plates", "count": 1, "stats": {"ricochet_own": {"flat": 0.04}}},
		{"item": "gun_crew_drill", "count": 1, "stats": {"ricochet_target": {"flat": 0.06}, "reload": {"pct": -0.08}}}]
	var lines := ShopModel.bonus_lines(inv, cfg)
	assert_true(lines.has("+4 % own bounce"), str(lines))
	assert_true(lines.has("-6 % target bounce"), str(lines))


func test_the_new_items_have_slot_names() -> void:
	var names: Dictionary = _real.view("hud_layout")["cluster"]["items"]["short_names"]
	for id in ["deflector_plates", "gunsight_optics", "hardened_steel", "gun_crew_drill"]:
		assert_true(names.has(id), id)
		assert_lte(str(names[id]).length(), 8, id)


# --- hit log ---------------------------------------------------------------------------------------------------------------

func test_the_hit_log_tells_a_chance_bounce_from_a_geometric_ricochet() -> void:
	var cfg: Dictionary = _hud["hit_marker"]
	var log_cfg: Dictionary = _hud["hit_log"]
	var base := {"result": "ricochet", "damage": 0, "r": 1.4, "pen": 150.0, "effective_mm": 100.0, "part": "hull", "face": "front", "ricochet_chance": 0.1}
	var geo := base.duplicate()
	geo["cause"] = "geometric"
	var chance := base.duplicate()
	chance["cause"] = "chance"
	assert_string_contains(HitFeedback.log_line(geo, "You", "M4", cfg, log_cfg), "RICOCHET")
	assert_string_contains(HitFeedback.log_line(chance, "You", "M4", cfg, log_cfg), "BOUNCE")
	assert_eq(HitFeedback.marker_text(chance, cfg), "RICOCHET", "the floating marker is the same cue")
	assert_eq(HitFeedback.log_line(base, "You", "M4", cfg, log_cfg), HitFeedback.log_line(geo, "You", "M4", cfg, log_cfg), "no cause (old events): ricochet")
	var pen := {"result": "pen", "damage": 120, "r": 1.4, "pen": 150.0, "effective_mm": 100.0, "part": "hull", "face": "front", "cause": "chance"}
	assert_string_contains(HitFeedback.log_line(pen, "You", "M4", cfg, log_cfg), "PEN 120")

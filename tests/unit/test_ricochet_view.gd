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

func test_result_rows_without_a_chance_leave_the_bounce_row_empty() -> void:
	var t: Dictionary = _hud["spread_preview"]["texts"]
	assert_eq(Array(SpreadPreview.result_rows({"hit": true, "result": "pen", "r": 1.18, "damage": 96, "ricochet_chance": 0.0}, t)), ["PEN 118 %", "DMG 96", ""])
	assert_eq(Array(SpreadPreview.result_rows({"hit": true, "result": "pen", "r": 1.18, "damage": 96}, t)), ["PEN 118 %", "DMG 96", ""], "a prediction without the key (unit / structure)")
	assert_eq(Array(SpreadPreview.result_rows({"hit": true, "result": "pen", "r": 1.18, "damage": 96, "ricochet_chance": 0.004}, t)), ["PEN 118 %", "DMG 96", ""], "rounds to 0: nothing")


func test_result_rows_show_the_bounce_chance_in_the_third_row() -> void:
	var t: Dictionary = _hud["spread_preview"]["texts"]
	assert_eq(SpreadPreview.result_rows({"hit": true, "result": "pen", "r": 1.18, "damage": 96, "ricochet_chance": 0.12}, t)[2], "BOUNCE 12 %")
	assert_eq(SpreadPreview.result_rows({"hit": true, "result": "partial", "r": 0.74, "damage": 31, "ricochet_chance": 0.1}, t)[2], "BOUNCE 10 %")
	assert_eq(SpreadPreview.result_rows({"hit": true, "result": "chip", "r": 0.2, "damage": 6, "ricochet_chance": 0.45}, t)[2], "BOUNCE 45 %")


func test_a_geometric_ricochet_keeps_its_own_text() -> void:
	var t: Dictionary = _hud["spread_preview"]["texts"]
	assert_eq(Array(SpreadPreview.result_rows({"hit": true, "result": "ricochet", "r": 1.2, "damage": 0, "ricochet_chance": 0.12}, t)), ["RICOCHET", "", ""])
	assert_eq(SpreadPreview.bounce_percent({"hit": true, "result": "ricochet", "ricochet_chance": 0.12}), 0)
	assert_eq(Array(SpreadPreview.result_rows({"hit": false}, t)), ["", "", ""])


func test_the_prediction_of_the_sim_feeds_the_text() -> void:
	var m := _match({"medium": 0.2})
	var view := ShotPreview.view_state(m.state, 0, [1])
	var pv := ShotPreview.preview(view, m.state.tanks[0], Vector2(0, 0), m.rules)
	var pred := ShotPreview.predict_any(view, m.state.tanks[0], pv, m.rules, m.state)
	assert_true(pred["hit"])
	assert_gt(float(pred["ricochet_chance"]), 0.0)
	var rows := SpreadPreview.result_rows(pred, _hud["spread_preview"]["texts"])
	assert_true(rows[2].begins_with("BOUNCE "), str(rows))
	var off := _match({})
	var view2 := ShotPreview.view_state(off.state, 0, [1])
	var pv2 := ShotPreview.preview(view2, off.state.tanks[0], Vector2(0, 0), off.rules)
	var pred2 := ShotPreview.predict_any(view2, off.state.tanks[0], pv2, off.rules, off.state)
	assert_eq(SpreadPreview.result_rows(pred2, _hud["spread_preview"]["texts"])[2], "", "data without the table: no bounce row")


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


# --- armour outline, threat cue, sandbox readout (B296) -------------------------------------------------------------------

func _outline(m: Match) -> ArmourOutline:
	var view: TankView = autofree(TankView.new())
	add_child(view)
	var own := m.state.tanks[0]
	view.setup(own.def, _real.view("world")["tank"], own.def.side, true, 75.0)
	var o: ArmourOutline = autofree(ArmourOutline.new())
	add_child(o)
	o.setup(own.def, _hud["outline"], view)
	return o


func test_the_outline_label_shows_the_chance_of_the_enemy_that_sets_the_front_colour() -> void:
	var m := _match({"medium": 0.2})
	var o := _outline(m)
	var label: Label3D = o._bounce_label
	assert_false(label.visible, "nothing before the first refresh")
	o.refresh(m, m.state.tanks[0], [1] as Array[int])
	var per: Dictionary = Armour.expected_per_face(m.state.tanks[1].def.gun, m.state.tanks[1].pivot(), m.state.tanks[0], m.rules.armour)["hull"]["front"]
	var want := roundi(float(per["ricochet_chance"]) * 100.0)
	assert_eq(want, 14, "pen 140 against the 100 mm front: 0.20 x 100 / 140")
	assert_eq(o.bounce_percent, 14)
	assert_true(label.visible)
	assert_eq(label.text, "14 %")
	m.state.tanks[0].mods.ricochet_add = 0.1   # Brace: the label follows the sim's number
	o.refresh(m, m.state.tanks[0], [1] as Array[int])
	assert_eq(label.text, "21 %", "0.30 x 100 / 140")


func test_the_outline_label_is_absent_without_a_chance_an_enemy_or_a_live_tank() -> void:
	var off := _match({})
	var o := _outline(off)
	o.refresh(off, off.state.tanks[0], [1] as Array[int])
	assert_false(o._bounce_label.visible, "data without the chance: the outline looks as before")
	assert_eq(o.bounce_percent, 0)
	var m := _match({"medium": 0.2})
	var o2 := _outline(m)
	o2.refresh(m, m.state.tanks[0], [] as Array[int])
	assert_false(o2._bounce_label.visible, "no enemy in sight: no prediction")
	o2.refresh(m, m.state.tanks[0], [1] as Array[int])
	assert_true(o2._bounce_label.visible)
	m.state.tanks[0].alive = false
	o2.refresh(m, m.state.tanks[0], [1] as Array[int])
	assert_false(o2._bounce_label.visible, "dead: all hidden")
	m.state.tanks[0].alive = true
	m.state.tanks[0].heading = deg_to_rad(90.0)   # side on: a side hit has no chance
	o2.refresh(m, m.state.tanks[0], [1] as Array[int])
	assert_false(o2._bounce_label.visible, "only the front has a chance")


func test_bounce_text_rounds_and_hides_zero() -> void:
	assert_eq(ArmourOutline.bounce_text(0.14, "%d %%"), "14 %")
	assert_eq(ArmourOutline.bounce_text(0.004, "%d %%"), "", "rounds to 0: nothing")
	assert_eq(ArmourOutline.bounce_text(0.005, "%d %%"), "1 %")
	assert_eq(ThreatCue.bounce_text(0.45, "%d %%"), "45 %")
	assert_eq(ThreatCue.bounce_text(0.0, "%d %%"), "")
	assert_eq(ThreatCue.bounce_text(1.4, "%d %%"), "100 %", "never above 100")


func test_the_threat_cue_carries_the_chance_of_the_face_it_hits() -> void:
	var m := _match({"medium": 0.2})
	var own := m.state.tanks[0]
	var enemy := m.state.tanks[1]
	var vd := ThreatCue.verdict_for(enemy, own, m.rules.armour)
	assert_eq(vd["face"], "front")
	assert_almost_eq(float(vd["bounce"]), 0.2 * 100.0 / 140.0, 1e-9)
	var threats := ThreatCue.evaluate(m, own, [1] as Array[int], null, _hud["threat_cue"])
	assert_eq(threats.size(), 1, "the enemy's gun bears on us")
	assert_almost_eq(float(threats[0]["bounce"]), float(vd["bounce"]), 1e-9)
	own.mods.ricochet_add = 0.1   # Brace
	assert_almost_eq(float(ThreatCue.verdict_for(enemy, own, m.rules.armour)["bounce"]), 0.3 * 100.0 / 140.0, 1e-9)
	own.heading = deg_to_rad(90.0)
	assert_eq(float(ThreatCue.verdict_for(enemy, own, m.rules.armour)["bounce"]), 0.0, "the side: no chance")
	var off := _match({})
	assert_eq(float(ThreatCue.verdict_for(off.state.tanks[1], off.state.tanks[0], off.rules.armour)["bounce"]), 0.0, "data without the table")


func test_the_sandbox_readout_names_the_own_chance_on_its_first_line_only_above_zero() -> void:
	var db := EconomyTestUtil.load_db()
	var seat := SandboxSettings.defaults(db).player
	SandboxSettings.set_tank(db, seat, "brummbaer")
	var lines := SandboxSettings.tank_readout(db, seat).split("\n")
	assert_true(lines[0].ends_with(", bounce 20 %"), lines[0])
	var rules := SandboxSettings.readout_rules(db)
	var def := TankDef.compose(db, "brummbaer", seat.loadout(), rules, 1.0, seat.ranks)
	assert_eq(roundi(Armour.own_ricochet(def, rules.armour) * 100.0), 20, "the sim's own chance, not a number of the view")
	SandboxSettings.set_tank(db, seat, "stuart")
	assert_true(SandboxSettings.tank_readout(db, seat).split("\n")[0].ends_with(", bounce 5 %"), "a light tank has its own class chance")
	assert_eq(SandboxSettings.bounce_part(0), "", "no chance: nothing is added")
	assert_eq(SandboxSettings.bounce_part(20), ", bounce 20 %")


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
		assert_lte(str(names[id]).length(), 12, id)   # two short words: they wrap to two lines in the slot (test_hud_layout checks the width)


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

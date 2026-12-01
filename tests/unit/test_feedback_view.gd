extends GutTest
## Feedback in the view: hit marker / hit log texts ([HitFeedback], [HitLog]), the ALT stats cards ([StatCards],
## [StatCardsLayer]) and the forward chevron ([ForwardMarker]). Texts and colours are the data's; the numbers of a hit come
## from the sim's `shell_hit` event; the cards ask the sim's own [Armour.expected].

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())


func after_each() -> void:
	SimTestUtil.cleanup()


func _hm() -> Dictionary:
	return _db.view("hud")["hit_marker"]


func _hit(result: String, damage: int, r: float) -> Dictionary:
	return {"shell": 1, "owner": 0, "target": 1, "part": "hull", "face": "front", "impact_deg": 10.0, "theta_deg": 10.0,
		"effective_mm": 100.0, "pen": 100.0 * r, "distance": 80.0, "r": r, "result": result, "damage": damage, "hp": 100,
		"point": [0.0, 0.0], "hit_height": 1.0, "over": 0}


# --- hit marker / hit log texts ---------------------------------------------------------------------------------

func test_marker_text_per_result() -> void:
	assert_eq(HitFeedback.marker_text(_hit("pen", 120, 1.3), _hm()), "PEN 120")
	assert_eq(HitFeedback.marker_text(_hit("partial", 54, 0.62), _hm()), "PARTIAL 62 % · 54")
	assert_eq(HitFeedback.marker_text(_hit("chip", 6, 0.3), _hm()), "CHIP · 6")
	assert_eq(HitFeedback.marker_text(_hit("ricochet", 0, 0.9), _hm()), "RICOCHET", "a ricochet shows no numbers")


func test_marker_text_without_numbers_is_just_the_word() -> void:
	var cfg := (_hm() as Dictionary).duplicate(true)
	cfg["show_numbers"] = false
	assert_eq(HitFeedback.marker_text(_hit("partial", 54, 0.62), cfg), "PARTIAL")
	assert_eq(HitFeedback.marker_text(_hit("pen", 120, 1.3), cfg), "PEN")


func test_partial_never_reads_100_percent() -> void:
	# r just under 1 rounds to 100 % but a partial is not a pen: it shows 99 %
	assert_eq(HitFeedback.marker_text(_hit("partial", 90, 0.9996), _hm()), "PARTIAL 99 % · 90")
	# the lowest partial and the exact border to a pen
	assert_eq(HitFeedback.marker_text(_hit("partial", 30, 0.6), _hm()), "PARTIAL 60 % · 30")
	assert_eq(HitFeedback.marker_text(_hit("pen", 100, 1.0), _hm()), "PEN 100", "r exactly 1 is a pen")


func test_template_placeholders() -> void:
	var d := _hit("partial", 54, 0.624)
	assert_eq(HitFeedback.fill("{name}|{damage}|{pct}|{pen}|{eff}", d, "X"), "X|54|62|62|100")


func test_log_line_and_generic_line() -> void:
	var log_cfg: Dictionary = _db.view("hud")["hit_log"]
	var line := HitFeedback.log_line(_hit("partial", 54, 0.62), "You", "Pz IV G", _hm(), log_cfg)
	assert_eq(line, "You -> Pz IV G   hull front   PARTIAL 62 % · 54")
	var generic := HitFeedback.log_line(_hit("pen", 120, 1.3), "You", "?", _hm(), log_cfg, true)
	assert_eq(generic, "You -> ?   HIT", "a blind hit tells no part, face or numbers")


func test_hit_log_keeps_the_last_lines_and_fades() -> void:
	var hud_cfg := (_db.view("hud") as Dictionary).duplicate(true)
	var log: HitLog = autofree(HitLog.new())
	log.setup(hud_cfg)
	var n: int = hud_cfg["hit_log"]["max_lines"]
	for i in n + 3:
		log.add("line %d" % i, Color.WHITE)
	var lines := log.lines()
	assert_eq(lines.size(), n, "only the last max_lines")
	assert_eq(lines[0]["text"], "line 3", "oldest dropped first")
	assert_almost_eq(float(lines[n - 1]["alpha"]), 1.0, 1e-6, "a new line is fully visible")
	log._process(float(hud_cfg["hit_log"]["duration_s"]) - float(hud_cfg["hit_log"]["fade_s"]) * 0.5)
	assert_almost_eq(float(log.lines()[0]["alpha"]), 0.5, 1e-4, "half way through the fade")
	log._process(100.0)
	assert_eq(log.lines().size(), 0, "old lines are gone")


func test_hit_log_can_be_switched_off() -> void:
	var hud_cfg := (_db.view("hud") as Dictionary).duplicate(true)
	hud_cfg["hit_log"]["enabled"] = false
	var log: HitLog = autofree(HitLog.new())
	log.setup(hud_cfg)
	log.add("x", Color.WHITE)
	assert_eq(log.lines().size(), 0)


## A started duel as in test_fair_view: player (0, 60) facing north, enemy (0, -60), 120 m apart = out of the 100 m sight.
func _duel() -> Node:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	await get_tree().process_frame
	duel._seed_arg = 3
	duel._start_panel._range.select(2)   # the long preset: the 100 m sight these view tests were written for (the default is 50 m, ADR 0045)
	duel._on_start_requested("pz4h", "m4_75", "headon", "still")
	return duel


func test_hud_marker_and_log_for_a_seen_hit_and_a_blind_hit() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	var ev := SimEvent.new(1, &"shell_hit", _hit("partial", 54, 0.62))
	hud.on_step([ev] as Array[SimEvent])   # the enemy is 120 m away: unseen, our own shot -> generic
	assert_eq(hud._markers[0]["text"], _hm()["generic_text"], "blind hit: only 'HIT'")
	var generic_lines: Array[Dictionary] = hud._alt.hit_log().lines()
	assert_eq(generic_lines[0]["text"], "You -> ?   HIT", "and the log does not name the enemy either")
	duel._match.state.tanks[1].pos = Vector2(0, 0)
	duel._match.state.tanks[1].prev_pos = Vector2(0, 0)
	duel._sight.refresh(duel._match.state)
	hud._markers.clear()
	hud.on_step([ev] as Array[SimEvent])
	assert_eq(hud._markers[0]["text"], "PARTIAL 62 % · 54")
	var lines: Array[Dictionary] = hud._alt.hit_log().lines()
	assert_eq(lines.size(), 2)
	assert_true(String(lines[1]["text"]).begins_with("You -> "), "own hit")
	assert_true(String(lines[1]["text"]).ends_with("hull front   PARTIAL 62 % · 54"), String(lines[1]["text"]))


func test_log_line_of_a_hit_taken_names_the_shooter_you() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	duel._match.state.tanks[1].pos = Vector2(0, 40)   # in sight
	duel._match.state.tanks[1].prev_pos = Vector2(0, 40)
	duel._sight.refresh(duel._match.state)
	var d := _hit("pen", 120, 1.4)
	d["owner"] = 1
	d["target"] = 0
	hud.on_step([SimEvent.new(1, &"shell_hit", d)] as Array[SimEvent])
	var text: String = hud._alt.hit_log().lines()[0]["text"]
	assert_true(text.ends_with("-> You   hull front   PEN 120"), text)


func test_stats_cards_follow_the_key_and_the_flag() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	assert_false(hud.stats_wanted(), "off by default")
	Input.action_press(&"show_stats")
	assert_true(hud.stats_wanted(), "Alt held")
	Input.action_release(&"show_stats")
	assert_false(hud.stats_wanted())
	hud.stats_forced = true
	assert_true(hud.stats_wanted(), "--show-stats")
	hud.menu_open = true
	assert_false(hud.stats_wanted(), "not over a menu")


# --- stat cards ---------------------------------------------------------------------------------------------------

## Fixture match: t_med (plates 100 / 50 / 20 mm, slope 0), gun with the flat pen `pen` mm (ADR 0045), sight 400 m; tank 0 at the
## origin (team 0), tank 1 `gap` m ahead (team 1).
func _pair(gap: float, front_slope_deg: float = 0.0, four_seats: bool = false, pen: float = 140.0) -> Dictionary:
	var opts := {
		"gun_mut": func(g: Dictionary) -> void: g["ammo"]["ap"]["pen_mm"] = pen,
		"sim_mut": func(d: Dictionary) -> void: d["vision"]["default_m"] = 400,
		"tank_mut": func(_id: String, t: Dictionary) -> void: t["armour"]["front"]["slope_deg"] = front_slope_deg,
		"map_mut": func(m: Dictionary) -> void:
			if four_seats:
				m["starts"]["a"] = [
					{"team": 0, "pos": [0, 50], "heading_deg": 0}, {"team": 0, "pos": [20, 50], "heading_deg": 0},
					{"team": 1, "pos": [0, -50], "heading_deg": 180}, {"team": 1, "pos": [20, -50], "heading_deg": 180}],
	}
	var db := SimTestUtil.new_db(opts)
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.add_seat(0, "t_med")
	if four_seats:
		setup.add_seat(0, "t_med")
	setup.add_seat(1, "t_med")
	if four_seats:
		setup.add_seat(1, "t_med")
	var m := Match.new(db, setup, 1)
	SimTestUtil.place(m, 0, Vector2.ZERO, 0.0)
	var enemy := 3 if four_seats else 1
	SimTestUtil.place(m, enemy, Vector2(0, -gap), 180.0)
	var sight := SightView.new(0, 0)
	sight.refresh(m.state)
	return {"db": db, "match": m, "sight": sight, "enemy": enemy}


func _verdicts(card: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for a: Dictionary in card["armour"]:
		out.append(str(a["verdict"]))
	return out


func test_enemy_card_colours_each_face_by_what_your_gun_does_at_this_distance() -> void:
	var p := _pair(50.0, 0.0, false, 125.0)   # pen 125 mm: pens the 100 mm front
	var c := StatCards.card_for(p["match"], 0, p["enemy"], p["db"], p["sight"])
	assert_true(c["enemy"])
	assert_eq(_verdicts(c), ["pen", "pen", "pen"] as Array[String])
	assert_eq([c["armour"][0]["mm"], c["armour"][1]["mm"], c["armour"][2]["mm"]], [100, 50, 20], "square-on, no slope")
	assert_almost_eq(float(c["pen_mm"]), 125.0, 0.01, "its gun's pen at this distance to us")
	assert_eq(c["damage"], 100)
	p = _pair(130.0, 0.0, false, 85.0)   # pen 85 mm: partial on the front (r 0.85), pen on the side
	c = StatCards.card_for(p["match"], 0, p["enemy"], p["db"], p["sight"])
	assert_eq(_verdicts(c), ["partial", "pen", "pen"] as Array[String])
	# pen 55 mm against the front sloped 60 deg (200 mm effective): r 0.275 is below the last curve point (0.7) = no pen, side still pens
	p = _pair(190.0, 60.0, false, 55.0)
	c = StatCards.card_for(p["match"], 0, p["enemy"], p["db"], p["sight"])
	assert_eq(_verdicts(c), ["none", "pen", "pen"] as Array[String])
	# every verdict is what the sim's own Armour.expected says for the card's distance and the plate square-on
	var own: TankState = p["match"].state.tanks[0]
	var foe: TankState = p["match"].state.tanks[p["enemy"]]
	var faces: Array[String] = ["front", "side", "rear"]
	for i in 3:
		var e := Armour.expected(own.def.gun, own.pos.distance_to(foe.pos), foe.def, faces[i], 0.0, p["match"].rules.armour)
		var want := "pen" if e["result"] == "pen" else ("partial" if e["result"] == "partial" else "none")
		assert_eq(c["armour"][i]["verdict"], want, faces[i])
		assert_eq(c["armour"][i]["mm"], roundi(float(e["effective_mm"])), faces[i])


func test_enemy_card_verdict_at_the_exact_penetration_border() -> void:
	var p := _pair(100.0, 0.0, false, 100.0)   # pen exactly 100 mm against 100 mm: r = 1 is a pen
	var c := StatCards.card_for(p["match"], 0, p["enemy"], p["db"], p["sight"])
	assert_eq(c["armour"][0]["verdict"], "pen")
	p = _pair(200.0, 0.0, false, 50.0)   # pen exactly 50 mm (the table's last value) against 100 mm: r = 0.5 is below the real curve's last point 0.7
	c = StatCards.card_for(p["match"], 0, p["enemy"], p["db"], p["sight"])
	assert_eq(c["armour"][0]["verdict"], "none")
	p["match"].rules.armour.damage_curve.assign([[1.0, 1.0], [0.5, 0.2]])   # r = 0.5 is now the last point: still a partial
	c = StatCards.card_for(p["match"], 0, p["enemy"], p["db"], p["sight"])
	assert_eq(c["armour"][0]["verdict"], "partial")
	p = _pair(200.0, 0.0, false, 50.0)
	p["match"].rules.armour.damage_curve.assign([[1.0, 1.0], [0.5000001, 0.2]])   # just above: below the curve
	c = StatCards.card_for(p["match"], 0, p["enemy"], p["db"], p["sight"])
	assert_eq(c["armour"][0]["verdict"], "none")


func test_card_armour_is_the_effective_value_square_on() -> void:
	var p := _pair(50.0, 60.0, false, 125.0)   # front plate 100 mm sloped 60 deg: 200 mm effective
	var c := StatCards.card_for(p["match"], 0, p["enemy"], p["db"], p["sight"])
	assert_eq(c["armour"][0]["mm"], 200)
	assert_eq(c["armour"][0]["verdict"], "none", "pen 125 against 200 mm: r 0.625, below the last curve point (0.7)")
	assert_eq(c["armour"][1]["mm"], 50, "the side is not sloped")


func test_a_hidden_enemy_gets_no_card() -> void:
	var p := _pair(300.0)
	assert_true((p["sight"] as SightView).seen.has(p["enemy"]), "in the 400 m sight")
	assert_false(StatCards.card_for(p["match"], 0, p["enemy"], p["db"], p["sight"]).is_empty())
	p["match"].state.tanks[p["enemy"]].pos = Vector2(0, -500)   # beyond the sight
	(p["sight"] as SightView).refresh(p["match"].state)
	assert_true(StatCards.card_for(p["match"], 0, p["enemy"], p["db"], p["sight"]).is_empty(), "unseen: no card")
	var ids: Array[int] = []
	for c in StatCards.cards(p["match"], 0, p["db"], p["sight"]):
		ids.append(int(c["id"]))
	assert_eq(ids, [0] as Array[int], "only the own tank")
	assert_true(StatCards.card_for(p["match"], 0, p["enemy"], p["db"], null).is_empty(), "without a sight an enemy is never shown")


func test_dead_tanks_get_no_card() -> void:
	var p := _pair(50.0)
	p["match"].state.tanks[p["enemy"]].alive = false
	assert_true(StatCards.card_for(p["match"], 0, p["enemy"], p["db"], p["sight"]).is_empty())


func test_own_card_has_no_verdict_and_its_pen_is_at_the_aim_point() -> void:
	var p := _pair(50.0, 0.0, false, 100.0)
	var m: Match = p["match"]
	var pivot := m.state.tanks[0].pivot()
	var c := StatCards.card_for(m, 0, 0, p["db"], p["sight"], pivot + Vector2(0, -100))
	assert_true(c["own"])
	assert_eq(_verdicts(c), ["", "", ""] as Array[String], "no colouring on your own plates")
	assert_almost_eq(float(c["distance_m"]), 100.0, 0.01)
	assert_almost_eq(float(c["pen_mm"]), 100.0, 0.01, "pen at the aim distance")
	assert_eq(c["hp"], 600)
	c = StatCards.card_for(m, 0, 0, p["db"], p["sight"], pivot + Vector2(0, -900))
	assert_almost_eq(float(c["distance_m"]), 100.0, 0.01, "an aim beyond the range counts at the range (100 m in the fixture)")
	assert_almost_eq(float(c["pen_mm"]), 100.0, 0.01, "the pen is flat: the same at the range")
	c = StatCards.card_for(m, 0, 0, p["db"], p["sight"])
	assert_eq(c["pen_mm"], -1.0, "no aim point: no pen")


func test_an_ally_card_has_no_verdict_but_shows_its_own_gun_at_our_distance() -> void:
	var p := _pair(50.0, 0.0, true)
	var m: Match = p["match"]
	SimTestUtil.place(m, 1, Vector2(20, 0), 0.0)
	var c := StatCards.card_for(m, 0, 1, p["db"], p["sight"])   # tank 1 = the second team-0 tank, 20 m beside us
	assert_false(c.is_empty())
	assert_false(c["enemy"])
	assert_eq(_verdicts(c), ["", "", ""] as Array[String])
	assert_almost_eq(float(c["distance_m"]), 20.0, 0.01)


func test_real_tank_card_names_the_tank_configuration_and_kit() -> void:
	var setup := MatchSetup.new()
	setup.map_id = "duel_arena"
	setup.start = "headon"
	setup.add_seat(0, "pz4g", {"configuration": "long_75", "gun": "kwk40_l48", "kit": "pz4_schuerzen"})
	setup.add_seat(1, "tiger1")
	var m := Match.new(_db, setup, 1)
	var sight := SightView.new(0, 0)
	m.state.tanks[1].pos = m.state.tanks[0].pos + Vector2(0, -40)
	sight.refresh(m.state)
	var c := StatCards.card_for(m, 0, 0, _db, sight)
	assert_eq(c["title"], _db.tank("pz4g")["name"])
	assert_string_contains(c["loadout_line"], _db.kit("pz4_schuerzen")["name"])
	assert_eq(c["gun_name"], _db.gun("kwk40_l48")["name"])
	var t := StatCards.card_for(m, 0, 1, _db, sight)
	assert_eq(t["title"], _db.tank("tiger1")["name"])
	assert_eq(t["loadout_line"], "", "a stock tank has nothing to add")


func test_cards_are_pushed_apart_and_the_lowest_stays() -> void:
	var anchors: Array[Vector2] = [Vector2(500, 300), Vector2(520, 310), Vector2(900, 300)]
	var sizes: Array[Vector2] = [Vector2(200, 80), Vector2(200, 80), Vector2(200, 80)]
	var rects := StatCards.separate(anchors, sizes, 6.0, Rect2(0, 0, 1920, 1080))
	assert_eq(rects[1], Rect2(420, 230, 200, 80), "the lowest card stays above its anchor")
	assert_false(rects[0].intersects(rects[1]), "no overlap")
	assert_almost_eq(rects[0].end.y, rects[1].position.y - 6.0, 1e-4, "stacked above with the gap")
	assert_eq(rects[2], Rect2(800, 220, 200, 80), "a far card does not move")


func test_cards_stay_inside_the_screen_sideways() -> void:
	var rects := StatCards.separate([Vector2(10, 300), Vector2(1915, 300)] as Array[Vector2],
		[Vector2(200, 80), Vector2(200, 80)] as Array[Vector2], 6.0, Rect2(0, 0, 1920, 1080))
	assert_eq(rects[0].position.x, 0.0)
	assert_eq(rects[1].end.x, 1920.0)


func test_card_rows_colour_the_armour_values_by_verdict() -> void:
	var layer: StatCardsLayer = autofree(StatCardsLayer.new())
	var hud_cfg: Dictionary = _db.view("hud")
	layer.setup(hud_cfg, _db)
	var vc: Dictionary = hud_cfg["stat_cards"]["verdict_colors"]
	var card := {"own": false, "enemy": true, "title": "T", "loadout_line": "", "hp": 5, "max_hp": 10, "gun_name": "G",
		"pen_mm": 90.0, "damage": 40, "distance_m": 55.0,
		"armour": [{"face": "front", "mm": 100, "verdict": "none"}, {"face": "side", "mm": 50, "verdict": "partial"},
			{"face": "rear", "mm": 20, "verdict": "pen"}]}
	var rows := layer.rows(card)
	assert_eq(rows.size(), 3, "title, armour, gun (no loadout line)")
	var armour_row: Array = rows[1]
	assert_eq(armour_row[1]["color"], ViewUtil.color(vc["none"]))
	assert_eq(armour_row[2]["color"], ViewUtil.color(vc["partial"]))
	assert_eq(armour_row[3]["color"], ViewUtil.color(vc["pen"]))
	assert_string_contains(armour_row[1]["text"], "100")
	assert_eq(rows[2][0]["text"], "G: pen 90 mm @ 55 m · dmg 40")
	assert_eq(rows[0][1]["text"], "   HP 5 / 10")
	assert_gt(layer.card_size(card).x, float(hud_cfg["stat_cards"]["min_width_px"]) - 1.0)


# --- forward marker -----------------------------------------------------------------------------------------------

func test_forward_marker_scale_keeps_a_minimum_on_screen() -> void:
	assert_eq(ForwardMarker.scale_for(1.4, 40.0, 14.0), 1.0, "big enough at 40 px / m (56 px)")
	assert_almost_eq(ForwardMarker.scale_for(1.4, 5.0, 14.0), 2.0, 1e-5, "7 px long: doubled")
	assert_eq(ForwardMarker.scale_for(1.4, 0.0, 14.0), 1.0, "behind the camera: unchanged")


func test_chevron_points_forward_and_marker_hides_when_dead() -> void:
	var cfg: Dictionary = _db.view("hud")["forward_marker"]
	var mesh := ForwardMarker.chevron_mesh(float(cfg["size_m"]), float(cfg["thickness_m"]))
	var aabb := mesh.get_aabb()
	assert_lt(aabb.position.z, -float(cfg["size_m"]) * 0.9, "the tip is at -z (forward)")
	assert_almost_eq(aabb.end.z, 0.0, float(cfg["thickness_m"]), "the base is at the origin")
	assert_almost_eq(aabb.size.y, 0.0, 1e-4, "flat on the ground")
	var m: ForwardMarker = autofree(ForwardMarker.new())
	m.setup(cfg, 6.0)
	assert_almost_eq(m.position.z, -(3.0 + float(cfg["ahead_m"])), 1e-5, "beyond the nose")
	m.update(true, 40.0)
	assert_true(m.visible)
	m.update(false, 40.0)
	assert_false(m.visible, "own tank dead")
	var off := cfg.duplicate(true)
	off["enabled"] = false
	var m2: ForwardMarker = autofree(ForwardMarker.new())
	m2.setup(off, 6.0)
	m2.update(true, 40.0)
	assert_false(m2.visible, "switched off in the data")


func test_duel_own_tank_carries_the_forward_marker() -> void:
	var duel := await _duel()
	var own: TankView = duel._views[0]
	var fm: ForwardMarker = null
	for c in own.hull_root.get_children():
		if c is ForwardMarker:
			fm = c
	assert_not_null(fm, "a child of the own hull")
	duel._render(0.0, 0.0)
	assert_true(fm.visible)
	var enemy: TankView = duel._views[1]
	for c in enemy.hull_root.get_children():
		assert_false(c is ForwardMarker, "own tank only")
	duel._match.state.tanks[0].alive = false
	duel._render(0.0, 0.0)
	assert_false(fm.visible, "hidden when dead")


func test_another_tanks_prepared_ammo_does_not_change_its_card() -> void:
	var p := _pair(50.0)
	var m: Match = p["match"]
	var before := StatCards.card_for(m, 0, p["enemy"], p["db"], p["sight"])
	m.state.tanks[p["enemy"]].mods.prep_ammo = "apcr"   # hidden information
	var after := StatCards.card_for(m, 0, p["enemy"], p["db"], p["sight"])
	assert_eq(after["pen_mm"], before["pen_mm"], "the enemy's pen is its default ammo's")
	assert_eq(after["damage"], before["damage"])
	m.state.tanks[0].mods.prep_ammo = "apcr"   # your own prepared shot does count (own gun fires it)
	var own := StatCards.card_for(m, 0, 0, p["db"], p["sight"], m.state.tanks[0].pivot() + Vector2(0, -50))
	assert_eq(own["pen_mm"], m.state.tanks[0].def.gun.pen_at(50.0, "apcr"))


func test_hud_drops_the_spread_sample_cache_on_bind_and_unbind() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	hud._spread = {"status": "clear"}
	hud._spread_key = [1]
	hud.unbind()
	assert_true(hud._spread.is_empty() and hud._spread_key.is_empty(), "unbind clears it")
	hud._spread = {"status": "clear"}
	hud._spread_key = [1]
	duel._start_panel._range.select(2)   # the long preset: the 100 m sight these view tests were written for (the default is 50 m, ADR 0045)
	duel._on_start_requested("pz4h", "m4_75", "headon", "still")   # a new match binds again
	assert_true(hud._spread.is_empty() and hud._spread_key.is_empty(), "bind starts clean")

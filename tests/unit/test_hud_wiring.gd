extends GutTest
## The regrouped HUD wired into [Hud] (ADR 0044, step 2b part 1): the Hud owns the cluster, the message slot, the event feed and the Alt
## panel; toasts, kills, bounty and hits go to them; the reticle line, the reload arc and the hit marker numbers come from `hud.json`; the
## info plates and the threat cue follow the skin; the pause menu lists the keys. Never touches the real settings file.

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())


func _duel() -> Node:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	await get_tree().process_frame
	duel._seed_arg = 3
	duel._on_start_requested("pz4h", "m4_75", "headon", "still")
	return duel


# --- ownership and routing ------------------------------------------------------------------------------------------------

func test_the_hud_owns_the_regrouped_parts_and_a_toast_goes_to_the_one_slot() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	assert_not_null(hud.cluster())
	assert_not_null(hud.event_feed())
	assert_not_null(hud.alt_panel())
	assert_true(hud.cluster().visible, "bound with the match")
	hud.show_toast("Camera: follow")
	hud.show_toast("Spread preview: Band")
	var q := hud.message_slot().queue()
	assert_eq(q.count(), 2, "queued, not replacing each other")
	assert_eq(str(q.current()["text"]), "CAMERA: FOLLOW")
	hud.show_toast("Careful", "warning")
	assert_eq(q.count(), 3)
	assert_eq(str(q.current()["kind"]), "info", "the shown message is not replaced by a later one")


func test_kills_go_to_the_event_feed_in_the_skin_ink_colours() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	var skin := HudSkin.shared()
	hud._on_tank_destroyed({"tank": 1, "by": 0})
	var m := hud.event_feed().model()
	assert_eq(m.count(), 1)
	assert_true(m.text_of(0).contains("destroyed"))
	var segs := m.segments_of(0)
	assert_eq(segs[0]["color"], skin.color("own_ink"), "the own tank's name: own ink")
	assert_eq(segs[2]["color"], skin.color("enemy_ink"), "the victim of the other team: enemy ink")
	hud._on_bounty({"killer": 0, "victim": 1, "amount": 110, "assists": []})
	assert_true(m.text_of(0).ends_with("+110 gold"))
	assert_eq((m.segments_of(0)[3] as Dictionary)["color"], skin.color("gold_ink"))


func test_a_hit_goes_to_the_alt_panel_log_and_the_marker_keeps_its_width() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	var d := {"shell": 1, "owner": 0, "target": 1, "point": [0.0, -60.0], "part": "hull", "face": "front", "result": "pen", "damage": 120,
			"r": 1.4, "pen": 150.0, "effective_mm": 100.0}
	hud.on_step([SimEvent.new(1, &"shell_hit", d)] as Array[SimEvent])
	assert_eq(hud.alt_panel().hit_log().count(), 1)
	assert_eq(hud._markers.size(), 1)
	assert_true(hud._markers[0].has("tw"), "the text width is measured once, when the hit happens")


func test_markers_and_directions_age_in_place_and_expire() -> void:
	var list: Array = [{"ttl": 0.5}, {"ttl": 0.1}, {"ttl": 0.3}]
	Hud._age_in_place(list, 0.2)
	assert_eq(list.size(), 2, "the expired one is gone")
	assert_almost_eq(float(list[0]["ttl"]), 0.3, 0.0001)
	Hud._age_in_place(list, 0.1)
	Hud._age_in_place(list, 0.1)
	assert_eq(list.size(), 1)
	Hud._age_in_place(list, 0.1)
	assert_eq(list.size(), 0, "ttl exactly 0 is expired")


func test_the_aim_text_is_rebuilt_only_when_what_it_shows_changed() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	var pen := {"hit": true, "result": "pen", "r": 1.18, "damage": 96}
	var a := hud._aim_key_of(pen)
	assert_eq(a, Vector4i(0, 118, 96, 0))
	assert_eq(hud._aim_key_of({"hit": true, "result": "pen", "r": 1.181, "damage": 96}), a, "the same rounded numbers: the same key")
	assert_ne(hud._aim_key_of({"hit": true, "result": "partial", "r": 0.8, "damage": 54}), a)
	assert_ne(hud._aim_key_of({"hit": true, "result": "pen", "r": 1.18, "damage": 96, "ricochet_chance": 0.12}), a, "a bounce chance rebuilds the text")
	assert_eq(hud._aim_key_of({"hit": true, "result": "pen", "r": 1.18, "damage": 96, "ricochet_chance": 0.0}), a, "no chance: the key of before")
	assert_eq(hud._aim_key_of({"hit": false}), Vector4i(-1, 0, 0, 0))


func test_the_edge_arrow_distance_text_is_cached_per_metre() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	assert_eq(hud._edge_label(1, 84), "84 m")
	var cached: Dictionary = hud._edge_labels[1]
	assert_eq(hud._edge_label(1, 84), "84 m")
	assert_same(hud._edge_labels[1], cached, "unchanged distance: no new string")
	assert_eq(hud._edge_label(1, 85), "85 m")


func test_the_duel_sends_every_toast_to_the_slot_and_places_the_feed_above_the_minimap() -> void:
	var duel := await _duel()
	var slot_q: MessageQueue = duel._hud.message_slot().queue()
	duel._econ_hud.toast_requested.emit("Shop: go back to your HQ")
	duel._match_hud.toast_requested.emit("HQ is immune")
	assert_eq(slot_q.count(), 2, "the economy and the match HUD toast into the one slot")
	var mm: Rect2 = duel._minimap.canvas_rect()
	assert_eq(duel._hud.event_feed().bottom_y(), mm.position.y - float(HudFrame.layout()["feed"]["gap_px"]), "the feed ends above the minimap")
	assert_eq(duel._hud.alt_panel()._bottom_y, duel._hud.event_feed().bottom_y())
	duel._set_scheme(PlayerController.Scheme.B)
	assert_true(slot_q.count() >= 3, "a scheme change is a message too")


func test_the_feed_and_the_alt_panel_sit_above_the_minimap_rect() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	hud.place_above_minimap(Rect2(1600, 800, 300, 200))
	var gap := float(HudFrame.layout()["feed"]["gap_px"])
	assert_eq(hud.event_feed().bottom_y(), 800.0 - gap)


# --- the data --------------------------------------------------------------------------------------------------------------------

func test_reticle_reload_and_hit_marker_numbers_are_data() -> void:
	var hud: Dictionary = _db.view("hud")
	assert_true(float(hud["hit_marker"]["font_size"]) <= 20.0, "hit markers are small (about 18 px)")
	assert_true(float(hud["hit_marker"]["duration_s"]) < 1.2, "and fade fast")
	for k: String in ["tick_px", "tick_gap_px", "outline_px"]:
		assert_true(hud["hit_marker"].has(k), k)
	for k: String in ["radius_px", "width_px", "track_alpha", "loading_color", "mag_text_size", "mag_dx_px", "mag_dy_px"]:
		assert_true(hud["reload_ring"].has(k), k)
	for gone_pip: String in ["ready_alpha", "pip_px", "pip_gap_px", "pips_dy_px"]:
		assert_false(hud["reload_ring"].has(gone_pip), "%s: the magazine is a number now (ADR 0048)" % gone_pip)
	for k: String in ["text_dx_px", "text_dy_px", "text_gap_px"]:
		assert_true(hud["reticle"].has(k), k)
	for gone: String in ["kill_feed", "indicator", "toast_s", "enemy_bar", "stat_cards", "own_marker"]:
		assert_false(hud.has(gone), "%s left hud.json (the cluster, the feed, the slot and the Alt plates own it now)" % gone)
	assert_true(hud.has("hp_bar"), "the fixed-size HP bar over the tanks (ADR 0048)")
	assert_true((hud["menu"]["help_lines"] as Array).size() >= 1)


# --- the skin on the plates and the cue ---------------------------------------------------------------------------------------------

func test_info_plates_and_the_threat_cue_follow_a_theme_switch() -> void:
	var duel := await _duel()
	var skin := HudSkin.shared()
	var old_choice := skin.choice
	var old_side := skin.side
	var plates: InfoPlatesLayer = duel._hud._plates
	var cue: ThreatCueLayer = duel._hud._threat
	skin.set_choice("map_table")
	var before_text: Color = plates._col["text"]
	assert_eq(before_text, skin.color("text"))
	assert_eq(cue._col["none"], Color(skin.color("ink"), 0.92))
	skin.set_choice("faction")
	skin.set_side("german")
	assert_eq(plates._col["text"], skin.color("text"), "colours follow the switch")
	assert_ne(plates._col["text"], before_text)
	assert_eq(plates._col["fill_ally"], skin.color("ally"), "the bar fill is the skin's team colour")
	assert_eq(plates._col["fill_enemy"], skin.color("enemy"))
	assert_eq(plates._col["line_enemy"], skin.color("enemy"), "the team line keeps the team colour")
	assert_eq(cue._col["none_outline"], skin.color("text_dim"))
	assert_eq(cue._col["pen"], ViewUtil.color(_db.view("hud")["threat_cue"]["colors"]["pen"]), "the pen / partial colours stay the data's")
	skin.set_choice(old_choice)
	skin.set_side(old_side)


# --- the pause menu ----------------------------------------------------------------------------------------------------------------

func test_pause_menu_has_sections_the_keys_and_a_plain_width_label() -> void:
	var menu := PauseMenu.new()
	add_child_autofree(menu)
	menu.setup(_db.view("hud")["menu"])
	var texts: Array[String] = []
	_collect(menu, texts)
	var all := "\n".join(texts)
	assert_false(all.contains("(new layout)"), "the width option is plain now")
	assert_true(all.contains("HUD width: "), all)
	assert_true(all.contains("HUD theme: "))
	for section in ["CONTROLS AND CAMERA", "AIM AND READABILITY", "OPPONENT", "HUD"]:
		assert_true(texts.has(section), section)
	assert_true(all.replace("\u00a0", " ").contains("F3 bot debug"), "the keys the old bottom-left line listed (their spaces are no-break spaces so a wrap only happens at a |)")
	assert_true(all.contains("Threat cue"), "fight-readability's options stay")
	assert_true(all.contains("HP bars over tanks"), "the info plates choice became the HP bars switch (ADR 0048)")
	assert_true(all.contains("Armour outline"))


func _collect(n: Node, out: Array[String]) -> void:
	if n is OptionButton:
		for i in (n as OptionButton).item_count:
			out.append((n as OptionButton).get_item_text(i))
	elif n is Label:
		out.append((n as Label).text)
	elif n is Button:
		out.append((n as Button).text)
	for c in n.get_children():
		_collect(c, out)


# --- fix round 1 (critic): colour calm, cards above the world, markers, plates, own tank, pause ---------------------------------------

func test_health_and_hq_colours_are_muted_and_never_the_pen_scale_green() -> void:
	var skin := HudSkin.new()
	skin.load_data(HudSkin.read_data())
	for id in ["map_table", "faction_german", "faction_allied"]:
		skin.force_theme(id)
		var hp := skin.color("hp_fill")
		var pen := skin.color("pen")
		assert_lt(hp.s, 0.62, "%s: the HP fill is desaturated (the old one was 0.6+ lime)" % id)
		assert_lt(hp.s, pen.s, "%s: calmer than the pen green" % id)
		assert_gt(absf(hp.h - pen.h) * 360.0 + absf(hp.s - pen.s) * 100.0, 15.0, "%s: clearly different from the pen green" % id)
		for k in ["hq_own", "hq_enemy", "depot_own", "depot_enemy"]:
			assert_lt(skin.color(k).s, 0.62, "%s %s is muted" % [id, k])
			assert_lt(skin.color(k).v, 0.86, "%s %s is not a full-brightness tile" % [id, k])


func test_hit_marker_ticks_use_the_pen_scale_never_amber() -> void:
	var skin := HudSkin.shared()
	assert_false(_db.view("hud")["hit_marker"].has("colors"), "the old amber / orange marker colours are gone")
	for result: String in ["pen", "partial", "chip", "ricochet"]:
		var c: Color = skin.color(Hud._RESULT_COLOR[result])
		assert_ne(c, skin.color("warning"), "%s is not the warning amber" % result)
	assert_eq(skin.color(Hud._RESULT_COLOR["pen"]), skin.color("pen"))
	assert_eq(float(_db.view("hud")["hit_marker"]["clear_px"]), 20.0, "keeps 20 px off the bars and plates")


func test_the_reload_ring_is_thin_and_the_ready_ring_is_green() -> void:
	var rr: Dictionary = _db.view("hud")["reload_ring"]
	assert_gte(float(rr["radius_px"]), 30.0, "was 17 px")
	assert_lte(float(rr["width_px"]), 2.5, "thinner than the old 4 px ring (ADR 0048)")
	assert_gt(float(rr["width_px"]), 0.0)
	var loading := ViewUtil.color(rr["loading_color"])
	assert_gt(loading.r, loading.g, "the loading sweep is amber, not green")
	assert_gt(loading.g, loading.b)
	var green := HudSkin.shared().color("pen")
	assert_gt(green.g, green.r, "the ready ring is the skin's pen green")


func test_a_plate_text_never_goes_below_the_floor_and_the_plate_sits_just_above_its_tank() -> void:
	var cfg: Dictionary = _db.view("hud")["info_plates"]
	assert_gte(int(cfg["min_text_px"]), 10)
	for k: String in ["name_size", "num_size", "compact_num_size"]:
		assert_gte(maxi(int(cfg[k]), int(cfg["min_text_px"])), 10, k)
	assert_true(float(cfg["gap_px"]) >= 6.0 and float(cfg["gap_px"]) <= 8.0, "a 6-8 px gap above its own tank")
	assert_gt(float(cfg["notch_px"]), 0.0, "a pointer notch")


func test_the_own_tank_has_no_ring_and_no_marker_but_allies_and_enemies_keep_theirs() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	duel._render(0.0, 0.0)
	assert_false(hud.has_method("_fill_own_ring"), "no ring round the own tank (ADR 0048)")
	assert_false(_db.view("hud").has("own_marker"))
	assert_false(_db.view("hud")["tank_marker"].has("own_color"))
	for m in hud.tank_markers():
		assert_ne(int(m["id"]), 0, "the own tank has no ground marker")
	assert_true(hud.has_method("_fill_ring"), "the spawn shield ring keeps its helper")


func test_pause_menu_dims_the_hud_and_stays_inside_the_safe_frame() -> void:
	var layer := CanvasLayer.new()
	add_child_autofree(layer)
	var below := ColorRect.new()
	layer.add_child(below)
	var menu := PauseMenu.new()
	layer.add_child(menu)
	menu.setup(_db.view("hud")["menu"])
	await get_tree().process_frame
	await get_tree().process_frame
	var kids := layer.get_children()
	var mi := kids.find(menu)
	assert_gt(mi, 1, "the dimmer was added")
	assert_true(kids[mi - 1] is ColorRect and kids[mi - 1] != below, "a dimmer sits right before the menu: over the HUD layers, under the menu")
	menu.visible = true
	await get_tree().process_frame
	assert_true((kids[mi - 1] as Control).visible, "dim while the menu is open")
	menu.visible = false
	await get_tree().process_frame
	assert_false((kids[mi - 1] as Control).visible)
	var safe: Dictionary = HudFrame.layout()["pause"]
	var vp := menu.get_viewport_rect().size
	menu.visible = true
	await get_tree().process_frame
	await get_tree().process_frame
	assert_lte(menu.size.y, vp.y - float(safe["safe_px"]) - float(safe["safe_bottom_px"]) + 1.0, "the panel is capped to the band between the top strip and the cluster (scrolls beyond)")
	assert_gte(menu.position.y, float(safe["safe_px"]) - 1.0, "below the top strip")
	assert_lte(menu.position.y + menu.size.y, vp.y - float(safe["safe_bottom_px"]) + 1.0, "and above the tank cluster")


func test_faction_body_lines_are_trimmed_so_menus_are_not_taller_than_the_map_table() -> void:
	var th: Dictionary = HudSkin.read_data()["themes"]
	for id: String in ["faction_german", "faction_allied"]:
		assert_gt(float(th[id]["fonts"]["body"]["line_trim_px"]), 0.0, id)
	var skin := HudSkin.new()
	skin.load_data(HudSkin.read_data())
	skin.force_theme("faction_allied")
	assert_lt(skin.font("body").spacing_top, 0, "Oswald's tall lines are trimmed")


func test_the_range_text_x_does_not_depend_on_the_readout_rows() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	var sc: Dictionary = _db.view("hud")["spread_preview"]
	var texts: Dictionary = sc["texts"]
	var widths: Array[float] = []
	for pred: Dictionary in [{"hit": true, "result": "pen", "r": 0.95, "damage": 90}, {"hit": true, "result": "pen", "r": 1.75, "damage": 120, "ricochet_chance": 0.2},
			{"hit": true, "result": "ricochet", "r": 1.2, "damage": 0}]:
		hud._update_aim_rows(pred, texts, sc)
		widths.append(hud._aim_text_w)
	assert_eq(widths[0], widths[1], "the block width (where the range text starts) is the same for narrow and wide rows")
	assert_eq(widths[0], widths[2])
	assert_gt(widths[0], 0.0)
	hud._update_aim_rows({"hit": false}, texts, sc)
	assert_eq(hud._aim_text_w, 0.0, "no target: no block")


func test_the_reticle_keepout_covers_the_ring_and_the_prediction_text_and_is_empty_without_a_reticle() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	duel._render(0.0, 0.0)
	hud._aim_text_w = 120.0
	hud._range_w = 40.0
	var keep := hud.reticle_keepout()
	assert_true(keep.has_area())
	assert_true(keep.has_point(hud._reticle_screen), "the cross")
	var in_text := hud._reticle_screen + Vector2(float(_db.view("hud")["reticle"]["text_dx_px"]) + 100.0, 0.0)
	assert_true(keep.has_point(in_text), "the result text (readout always, the default)")
	var sp: Dictionary = _db.view("hud")["spread_preview"]
	var third_row := hud._reticle_screen + Vector2(float(_db.view("hud")["reticle"]["text_dx_px"]) + 20.0, float(_db.view("hud")["reticle"]["text_dy_px"]) + 2.0 * float(sp["row_dy_px"]))
	assert_true(keep.has_point(third_row), "the third readout row (bounce) is inside the keep-out too")
	hud._cfg = hud._cfg.duplicate(true)   # the loaded view data is read-only
	hud._cfg["spread_preview"]["readout"] = "alt"
	assert_false(hud.reticle_keepout().has_point(in_text), "readout alt, no Alt held: the keep-out is only the ring and the range")
	hud.stats_forced = true   # Alt held: the readout is drawn before the range
	assert_true(hud.reticle_keepout().has_point(in_text), "the result text with Alt")
	hud.stats_forced = false
	hud._cfg["spread_preview"]["readout"] = "always"
	hud._mag_w = 30.0   # a magazine number to the left of the ring
	var rr: Dictionary = _db.view("hud")["reload_ring"]
	assert_true(hud.reticle_keepout().has_point(hud._reticle_screen - Vector2(float(rr["radius_px"]) + float(rr["mag_dx_px"]) + 20.0, 0.0)), "the magazine number")
	hud.menu_open = true
	assert_false(hud.reticle_keepout().has_area(), "no reticle while a menu is open")

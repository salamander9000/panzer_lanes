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
	assert_eq(a, Vector3i(0, 118, 96))
	assert_eq(hud._aim_key_of({"hit": true, "result": "pen", "r": 1.181, "damage": 96}), a, "the same rounded numbers: the same key")
	assert_ne(hud._aim_key_of({"hit": true, "result": "partial", "r": 0.8, "damage": 54}), a)
	assert_eq(hud._aim_key_of({"hit": false}), Vector3i(-1, 0, 0))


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
	for k: String in ["radius_px", "ready_alpha", "pip_px", "pip_gap_px", "pips_dy_px"]:
		assert_true(hud["reload_ring"].has(k), k)
	for k: String in ["text_dx_px", "text_dy_px", "text_gap_px"]:
		assert_true(hud["reticle"].has(k), k)
	for gone: String in ["hp_bar", "kill_feed", "indicator", "toast_s"]:
		assert_false(hud.has(gone), "%s left hud.json (the cluster, the feed and the slot own it now)" % gone)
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
	assert_eq(plates._col["seg_on"], skin.color("text"), "the HP segments are neutral")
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
	assert_true(all.contains("F3 bot debug"), "the keys the old bottom-left line listed")
	assert_true(all.contains("Threat cue"), "fight-readability's options stay")
	assert_true(all.contains("Info plates"))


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

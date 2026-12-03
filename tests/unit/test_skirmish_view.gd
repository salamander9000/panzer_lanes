extends GutTest
## The game side of the skirmish (ADR 0043): the start panel's Mode / Teams / Tier, the duel scene's mode and command line values, the score
## label and the end banner. The rules are tested in tests/sim/test_skirmish.gd.

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())


func _fresh_duel() -> Node:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	return duel


func _panel(default_mode: String = "duel") -> StartPanel:
	var panel: StartPanel = autofree(StartPanel.new())
	var duel_cfg: Dictionary = _db.view("duel")
	panel.match_start = String(duel_cfg["match_start"])
	panel.skirmish_cfg = duel_cfg["skirmish"]
	panel.skirmish_tier = int(duel_cfg["skirmish"]["default_tier"])
	panel.waves_choices = duel_cfg["waves"]
	panel.default_waves = String(duel_cfg["default_waves"])
	var maps := MapMath.map_choices(duel_cfg, "duel_arena", "headon")
	panel.setup(_db, PackedStringArray(["headon"]), "pz4g", "m4_75", "headon", "normal", _db.view("hud")["menu"], null, {}, maps, "duel_arena",
		default_mode, duel_cfg["teams"], "5v5")
	add_child(panel)
	return panel


func _pick_mode(panel: StartPanel, mode: String) -> void:
	for i in panel._mode.item_count:
		if panel._mode.get_item_metadata(i) == mode:
			panel._mode.select(i)
			panel._mode.item_selected.emit(i)


func test_the_data_names_the_skirmish_map_start_teams_and_tiers() -> void:
	var sk: Dictionary = _db.view("duel")["skirmish"]
	assert_true(_db.has_map(str(sk["map"])))
	assert_true((_db.map(str(sk["map"]))["starts"] as Dictionary).has(str(sk["start"])), "the map has the start the skirmish uses")
	assert_true(MatchTeams.is_known(_db.view("duel"), str(sk["default_teams"])))
	assert_eq(str(sk["default_teams"]), "2v2")
	assert_eq((sk["tiers"] as Array).size(), 4, "tiers 0, 1, 2, 3")


func test_the_start_panel_offers_skirmish_with_teams_2v2_and_the_tier_option() -> void:
	var panel := _panel()
	assert_eq(panel._mode.item_count, 3, "Duel, Match, Skirmish")
	assert_false(panel._tier.visible, "no Tier in Duel")
	_pick_mode(panel, "skirmish")
	assert_eq(panel.selected_mode(), "skirmish")
	assert_eq(panel.selected_map(), "skirmish_01", "the Mode moves the Map to the skirmish map")
	assert_true(panel._teams.visible and panel._tier.visible and panel._tier_label.visible)
	assert_eq(panel.selected_teams(), "2v2", "2v2 is the skirmish default (the Match default is 5v5)")
	assert_eq(panel.selected_tier(), 2)
	assert_true(panel._start.disabled, "the start is the map's `hq` start")
	panel._tier.select(0)
	assert_eq(panel.selected_tier(), 0)
	_pick_mode(panel, "match")
	assert_eq(panel.selected_teams(), "5v5", "each mode starts with its own Teams default")
	assert_false(panel._tier.visible, "Tier is a skirmish option")
	_pick_mode(panel, "duel")
	assert_false(panel._teams.visible)


func test_skirmish_is_offered_only_on_a_map_with_hq_places_for_both_teams() -> void:
	var panel := _panel()
	assert_false(panel.map_supports_skirmish("duel_arena"))
	assert_true(panel.map_supports_skirmish("skirmish_01"))
	assert_true(panel.map_supports_skirmish("lanes_01"), "a map with an `hq` start hosts one without lanes being used")
	assert_eq(panel.max_per_team("skirmish_01"), 5, "5 `hq` places per team: every Teams size fits")


func test_the_panel_can_start_in_skirmish() -> void:
	var panel := _panel("skirmish")
	assert_eq(panel.selected_mode(), "skirmish")
	assert_eq(panel.selected_map(), "skirmish_01")
	assert_eq(panel.selected_teams(), "2v2")


func test_a_skirmish_started_from_the_panel_has_four_tanks_no_economy_and_the_score_label() -> void:
	var duel := _fresh_duel()
	await get_tree().process_frame
	var panel: StartPanel = duel._start_panel
	_pick_mode(panel, "skirmish")
	panel._opponent.select(Opponent.index_of("normal"))
	duel._on_start_requested("pz4g", "m4_75", "hq", "normal")
	assert_not_null(duel._match)
	assert_eq(duel._match.errors, PackedStringArray())
	var st: MatchState = duel._match.state
	assert_true(duel._skirmish and not duel._match_mode)
	assert_eq(st.map.id, "skirmish_01")
	assert_eq(st.tanks.size(), 4, "2v2")
	assert_true(st.match_rules.skirmish)
	assert_null(st.economy)
	assert_eq(st.tanks[0].tank_id, "pz4g", "seat 0 is the player's pick")
	for id in range(1, 4):
		assert_true(duel.controllers[id] is MatchBotController, "seat %d is a bot" % id)
		assert_not_null((duel.controllers[id] as MatchBotController).bot.skirmish, "playing the skirmish brain")
		assert_eq((duel.controllers[id] as MatchBotController).bot.errors, PackedStringArray())
	for id in range(1, 4):
		assert_eq(int(_db.tank(st.tanks[id].tank_id)["tier"]), 2, "seat %d is a tier 2 tank" % id)
	var strip: TopStrip = duel._match_hud.strip()
	assert_true(strip.visible, "the score in the top strip")
	assert_false(duel._econ_hud.visible, "no gold counter")
	assert_eq((duel._hud.cluster()._lay["items"] as Array).size(), 0, "no item slots in the cluster")
	for i in 60:
		duel._process(1.0 / 30.0)
	assert_eq(st.tick, 60)
	duel._back_to_start()
	assert_false(strip.visible)


func test_skirmish_tier_and_teams_from_the_command_line_values() -> void:
	var duel := _fresh_duel()
	await get_tree().process_frame
	duel._skirmish = true
	duel._tier = 0
	duel._teams = "3v3"
	duel._map_id = "skirmish_01"
	duel._opponent = "normal"
	var setup: MatchSetup = duel._make_setup(5)
	assert_true(setup.skirmish and setup.match_rules)
	assert_eq(setup.start, "hq", "the skirmish start of duel.json")
	assert_eq(setup.seats.size(), 6)
	for i in range(1, 6):
		assert_eq(int(_db.tank(str(setup.seats[i]["tank_id"]))["tier"]), 0)
	duel._opponent = "none"
	assert_true((duel._make_setup(5) as MatchSetup).skirmish, "never a silent duel")
	duel._start_match()
	assert_null(duel._match, "a skirmish without bots does not start")
	assert_push_error("Skirmish needs bots")
	assert_string_contains(duel._error_label.text, "Skirmish needs bots")


func test_the_strip_shows_the_kill_score_own_team_first_the_target_and_no_hq_bars() -> void:
	var duel := _fresh_duel()
	await get_tree().process_frame
	duel._skirmish = true
	duel._teams = "2v2"
	duel._map_id = "skirmish_01"
	duel._opponent = "still"
	duel._start_match()
	var strip: TopStrip = duel._match_hud.strip()
	var st: MatchState = duel._match.state
	st.kills[0] = 4
	st.kills[1] = 2
	strip._poll()
	assert_eq(strip._score, Vector2i(4, 2), "the own team first")
	assert_eq(strip._target, st.kill_target, "and the kills the first team needs")
	assert_false(strip._hq_mode(), "a skirmish strip has no HQ bars and no depot row")
	var lay := TopStrip.compute_layout(_db.view("hud_layout")["strip"], Rect2(0, 0, 1920, 1080), 24.0, false)
	assert_eq((strip._lay["panel"] as Rect2).size, (lay["panel"] as Rect2).size, "just the dial panel")
	st.tanks[1].team = 1 - st.tanks[1].team   # the own seat is team 0 here; with the teams swapped the score would swap too
	strip._own_team = 1
	strip._poll()
	assert_eq(strip._score, Vector2i(2, 4))


func test_the_respawn_countdown_is_the_message_slots_status_line() -> void:
	var duel := _fresh_duel()
	await get_tree().process_frame
	duel._skirmish = true
	duel._teams = "2v2"
	duel._map_id = "skirmish_01"
	duel._opponent = "still"
	duel._start_match()
	var own: TankState = duel._match.state.tanks[0]
	var slot: MessageSlot = duel._hud.message_slot()
	duel._hud._update_respawn()
	slot._poll()
	assert_eq(slot._text, "", "alive: nothing")
	own.alive = false
	own.respawn_tick = duel._match.state.tick + 4 * 30
	duel._hud._update_respawn()
	slot._poll()
	assert_eq(slot._text, "RESPAWN IN 4 S")
	assert_eq(slot.queue().count(), 0, "a status line, not a queued message")
	slot.push("Camera: follow")
	slot._poll()
	assert_eq(slot._text, "CAMERA: FOLLOW", "a queued message goes first")
	own.alive = true
	duel._hud._update_respawn()
	slot.clear()
	slot._poll()
	assert_eq(slot._text, "")


func test_a_spawn_protected_own_tank_says_so_in_the_status_line_and_has_a_shield_ring() -> void:
	var duel := _fresh_duel()
	await get_tree().process_frame
	duel._skirmish = true
	duel._teams = "2v2"
	duel._map_id = "skirmish_01"
	duel._opponent = "still"
	duel._start_match()
	var own: TankState = duel._match.state.tanks[0]
	var slot: MessageSlot = duel._hud.message_slot()
	own.spawn_protect_until_tick = duel._match.state.tick + 100   # (B193) as after a respawn
	duel._hud._update_respawn()
	slot._poll()
	assert_eq(slot._text, "SPAWN PROTECTED")
	assert_eq(slot.queue().count(), 0, "a status line, not a queued message")
	duel._render(0.0, 0.0)
	var n := int(_db.view("hud")["spawn_shield"]["segments"])
	var ring := PackedVector2Array()
	assert_true(duel._hud._fill_ring(ring, duel._hud._tank_ground(0), 6.0, n))
	assert_eq(ring.size(), n + 1, "a closed ring of the data's segments")
	own.spawn_protect_until_tick = -1   # fired / left / time
	duel._hud._update_respawn()
	slot._poll()
	assert_eq(slot._text, "", "the status line goes with the protection")


func test_the_end_banner_of_a_kill_score_win_and_loss() -> void:
	var duel := _fresh_duel()
	await get_tree().process_frame
	duel._skirmish = true
	duel._map_id = "skirmish_01"
	duel._start_match()
	var hud: Hud = duel._hud
	hud.on_step([SimEvent.new(5, &"match_ended", {"winner": 0, "draw": false, "reason": "kill_score", "kills": [6, 2], "target": 6})])
	assert_eq(hud.end_banner_text(), "YOU WIN")
	duel._start_match()
	hud = duel._hud
	hud.on_step([SimEvent.new(5, &"match_ended", {"winner": 1, "draw": false, "reason": "kill_score", "kills": [2, 6], "target": 6})])
	assert_eq(hud.end_banner_text(), "YOU LOSE")


# --- engagement range (ADR 0043; rules/ranges.json) ---------------------------------------------------------------

func test_the_start_panel_has_a_range_option_in_every_mode_that_starts_at_the_game_scale() -> void:
	var panel := _panel()
	assert_eq(panel._range.item_count, 3, "Short, Medium, Long")
	assert_eq(panel.selected_range(), "short", "Duel starts with short (ADR 0045)")
	assert_true(panel._range.visible)
	_pick_mode(panel, "skirmish")
	assert_eq(panel.selected_range(), "short", "Skirmish starts with short")
	assert_true(panel._range.visible)
	panel._range.select(1)
	panel._range.item_selected.emit(1)
	assert_eq(panel.selected_range(), "medium")
	_pick_mode(panel, "duel")
	assert_eq(panel.selected_range(), "short", "back in Duel: its own entry")
	_pick_mode(panel, "skirmish")
	assert_eq(panel.selected_range(), "medium", "a pick in a mode is kept for that mode")
	_pick_mode(panel, "match")
	assert_true(panel._range.visible, "the lane match has the Range option too (ADR 0045)")
	assert_eq(panel.selected_range(), "short")


func test_a_range_argument_is_the_start_entry_of_every_mode() -> void:
	var duel_cfg: Dictionary = _db.view("duel")
	var panel: StartPanel = autofree(StartPanel.new())
	panel.match_start = String(duel_cfg["match_start"])
	panel.skirmish_cfg = duel_cfg["skirmish"]
	panel.range_override = "medium"
	panel.setup(_db, PackedStringArray(["headon"]), "pz4g", "m4_75", "headon", "normal", _db.view("hud")["menu"], null, {},
		MapMath.map_choices(duel_cfg, "duel_arena", "headon"), "duel_arena", "duel", duel_cfg["teams"], "5v5")
	add_child(panel)
	assert_eq(panel.selected_range(), "medium")
	_pick_mode(panel, "skirmish")
	assert_eq(panel.selected_range(), "medium")
	_pick_mode(panel, "match")
	assert_eq(panel.selected_range(), "medium", "--range= reaches the lane match too")


func test_the_duel_builds_its_setup_with_the_range_and_every_mode_starts_short() -> void:
	var duel := _fresh_duel()
	await get_tree().process_frame
	var panel: StartPanel = duel._start_panel
	_pick_mode(panel, "skirmish")
	panel._opponent.select(Opponent.index_of("normal"))
	duel._on_start_requested("pz4g", "m4_75", "hq", "normal")
	assert_eq(duel._range, "short")
	assert_eq(duel._match.rules.range_scale, 1.0, "short: the data as written")
	assert_almost_eq(duel._match.state.tanks[0].def.vision_m, 50.0, 1e-9, "short: the sight of the game scale")
	assert_lte(duel._match.state.tanks[0].def.gun.max_range_m, duel._match.state.tanks[0].def.vision_m + 1e-9)
	var def_rect: Vector2 = duel._cam.rect_at(float(_db.view("camera")["follow"]["zoom_default"]))
	assert_gte(def_rect.y, 2.0 * duel._match.state.tanks[0].def.vision_m, "the default zoom holds the sight circle")
	duel._back_to_start()
	_pick_mode(panel, "duel")
	panel._range.select(2)
	duel._on_start_requested("pz4g", "m4_75", "headon", "normal")
	assert_eq(duel._range, "long")
	assert_eq(duel._match.rules.range_scale, 2.0)
	assert_eq(duel._cam.rect_at(float(_db.view("camera")["follow"]["zoom_default"])), Vector2(_db.view("camera")["follow"]["zoom_rects_m"]["default"][0], _db.view("camera")["follow"]["zoom_rects_m"]["default"][1]), "long: the data rectangle")


# --- the Waves option of Mode Match (ADR 0045) ----------------------------------------------------------------------------

func test_the_waves_option_is_a_match_option_that_starts_light() -> void:
	var panel := _panel()
	assert_eq(panel._waves.item_count, 3, "Off, Light, Normal")
	assert_false(panel._waves.visible, "not in Duel")
	_pick_mode(panel, "skirmish")
	assert_false(panel._waves.visible, "a skirmish has no waves")
	_pick_mode(panel, "match")
	assert_true(panel._waves.visible)
	assert_eq(panel.selected_waves(), "light", "the match default (duel.json default_waves)")
	assert_eq(panel.selected_map(), "lanes_02", "the match map comes first in the list (ADR 0029 amendment 2026-12-03)")
	for i in panel._waves.item_count:
		assert_true(MatchRules.wave_profile_ids(_db.rules("match")).has(String(panel._waves.get_item_metadata(i))), "the entries are profiles of the data")


func test_the_duel_takes_the_waves_from_the_panel_and_the_match_defaults() -> void:
	var duel := _fresh_duel()
	await get_tree().process_frame
	assert_eq(duel._waves, "light", "duel.json default_waves")
	assert_eq(duel._teams, "3v3")
	var panel: StartPanel = duel._start_panel
	_pick_mode(panel, "match")
	assert_eq(panel.selected_waves(), "light")
	for i in panel._waves.item_count:
		if panel._waves.get_item_metadata(i) == "off":
			panel._waves.select(i)
	duel._on_start_requested("pz4g", "m4_75", "hq", "normal")
	assert_eq(duel._waves, "off")
	assert_eq(duel._match.state.match_rules.waves_profile, "off")
	assert_eq(duel._match.rules.range_scale, 1.0, "range short by default")


func test_without_waves_choices_the_panel_answers_the_default_not_an_empty_id() -> void:
	var panel: StartPanel = autofree(StartPanel.new())
	var duel_cfg: Dictionary = _db.view("duel")
	panel.match_start = String(duel_cfg["match_start"])
	panel.skirmish_cfg = duel_cfg["skirmish"]
	panel.default_waves = "light"   # no `waves_choices`: no Waves option
	var maps := MapMath.map_choices(duel_cfg, "duel_arena", "headon")
	panel.setup(_db, PackedStringArray(["headon"]), "pz4g", "m4_75", "headon", "normal", _db.view("hud")["menu"], null, {}, maps, "duel_arena",
		"duel", duel_cfg["teams"], "3v3")
	add_child(panel)
	assert_eq(panel._waves.item_count, 0)
	assert_eq(panel.selected_waves(), "light", "never \"\" (it would fail Match.check_setup)")

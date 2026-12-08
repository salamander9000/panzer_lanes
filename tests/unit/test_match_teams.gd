extends GutTest
## The game side of the 5v5 start (B127): the Teams option, the seats it builds ([MatchTeams] over [MatchSeats]), the controllers per seat,
## the HUD's bot list and name tags, and that the match still runs with ten tanks. Rules are not tested here.

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())


func _settings(player: String = "pz2", opponent: String = "stuart") -> SandboxSettings:
	var s := SandboxSettings.defaults(_db)
	MatchPick.set_stock_tank(_db, s.player, player)
	MatchPick.set_stock_tank(_db, s.bot, opponent)
	return s


func _fresh_duel() -> Node:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	return duel


## Starts a match through the start panel: map lanes_01, Mode Match, the Teams id and the opponent level.
func _start(duel: Node, teams: String, opponent: String, player: String = "pz2") -> void:
	var panel: StartPanel = duel._start_panel
	var maps: Array[Dictionary] = duel._maps
	for i in maps.size():
		if maps[i]["id"] == "lanes_01":
			panel._map.select(i)
			panel._map.item_selected.emit(i)
	panel._mode.select(1)
	panel._mode.item_selected.emit(1)
	for i in panel._teams.item_count:
		if panel._teams.get_item_metadata(i) == teams:
			panel._teams.select(i)
	duel._on_start_requested(player, "stuart" if player == "pz2" else "pz2", "hq", opponent)


# --- Teams ids --------------------------------------------------------------------------------------------------

func test_per_team_reads_the_id() -> void:
	assert_eq(MatchTeams.per_team("5v5"), 5)
	assert_eq(MatchTeams.per_team("3v3"), 3)
	assert_eq(MatchTeams.per_team("1v1"), 1)
	assert_eq(MatchTeams.per_team("junk"), 1, "anything else: one per team")
	assert_eq(MatchTeams.per_team("3v5"), 1, "unequal teams are not a Teams id")


func test_the_data_offers_1v1_2v2_3v3_5v5_with_3v3_default() -> void:
	var cfg: Dictionary = _db.view("duel")
	assert_eq(MatchTeams.ids(cfg), PackedStringArray(["1v1", "2v2", "3v3", "5v5"]))
	assert_eq(cfg["default_teams"], "3v3", "the match default (ADR 0045)")
	assert_eq(cfg["default_waves"], "light", "and its waves")
	assert_true(MatchTeams.is_known(cfg, "3v3"))
	assert_true(MatchTeams.is_known(cfg, "2v2"))
	assert_false(MatchTeams.is_known(cfg, "4v4"))


# --- the setup ------------------------------------------------------------------------------------------------------

func test_5v5_setup_seats_and_sides() -> void:
	var setup := MatchTeams.make_setup(_db, _settings("pz2", "stuart"), "lanes_01", "hq", 5)
	assert_eq(setup.seats.size(), 10)
	assert_true(setup.match_rules)
	assert_eq(setup.start, "hq")
	for i in 10:
		assert_eq(setup.seats[i]["team"], i % 2, "seats interleave the teams: the player is seat 0 / team 0")
		var side := "germany" if i % 2 == 0 else "allies"
		assert_eq(MatchPick.side_of(_db, setup.seats[i]["tank_id"]), side, "seat %d plays %s" % [i, side])
	assert_eq(setup.seats[0]["tank_id"], "pz2", "seat 0 is the player's pick")
	assert_eq(setup.seats[1]["tank_id"], "stuart", "seat 1 is the opponent pick")
	assert_eq(Match.check_setup(_db, setup), PackedStringArray(), "the match can be built")


func test_the_1v1_setup_uses_the_duel_config_teams() -> void:
	var setup := MatchTeams.make_setup(_db, _settings("pz2", "stuart"), "lanes_01", "hq", 1, 1, 0)
	assert_eq(setup.seats.size(), 2)
	assert_eq(setup.seats[0]["team"], 1, "the player is on the configured team (duel.json player_team)")
	assert_eq(setup.seats[1]["team"], 0, "the opponent on target_team")
	var default := MatchTeams.make_setup(_db, _settings("pz2", "stuart"), "lanes_01", "hq", 1)
	assert_eq(default.seats[0]["team"], 0)
	assert_eq(default.seats[1]["team"], 1)


func test_the_player_picks_the_side() -> void:
	var setup := MatchTeams.make_setup(_db, _settings("stuart", "pz2"), "lanes_01", "hq", 5)
	assert_eq(MatchPick.side_of(_db, setup.seats[0]["tank_id"]), "allies")
	assert_eq(MatchPick.side_of(_db, setup.seats[1]["tank_id"]), "germany")
	assert_eq(MatchPick.side_of(_db, setup.seats[8]["tank_id"]), "allies", "his allies are allies too")
	assert_eq(MatchPick.side_of(_db, setup.seats[9]["tank_id"]), "germany")


func test_an_opponent_pick_on_the_players_side_moves_to_the_other_side() -> void:
	var s := _settings("pz2", "pz2")   # both germany: the sides of the teams still differ
	assert_eq(MatchTeams.sides_of(_db, s), ["germany", "allies"])
	var setup := MatchTeams.make_setup(_db, s, "lanes_01", "hq", 3)
	assert_eq(setup.seats.size(), 6)
	assert_eq(MatchPick.side_of(_db, setup.seats[3]["tank_id"]), "allies", "seat 3 is a team 1 tank")


func test_3v3_and_1v1_seat_counts() -> void:
	assert_eq(MatchTeams.make_setup(_db, _settings(), "lanes_01", "hq", 3).seats.size(), 6)
	var one := MatchTeams.make_setup(_db, _settings(), "lanes_01", "hq", 1)
	assert_eq(one.seats.size(), 2, "1v1 is the two picks")
	assert_eq(one.seats[0]["team"], 0)
	assert_eq(one.seats[1]["team"], 1)
	assert_true(one.match_rules)
	assert_eq(one.start, "hq")


func test_loadout_and_crew_of_the_two_picks_come_from_the_settings() -> void:
	var s := _settings()
	SandboxSettings.set_level(_db, s.player, 3)
	var setup := MatchTeams.make_setup(_db, s, "lanes_01", "hq", 5)
	assert_eq(setup.seats[0]["loadout"], s.player.loadout())
	assert_eq(setup.seats[0]["crew_level"], 3)
	assert_eq(setup.seats[2].get("crew_level", 1), 1, "the bot allies start at crew level 1")
	assert_eq(setup.abilities_enabled, s.abilities_enabled)


func test_name_tag_text() -> void:
	var cfg: Dictionary = (_db.view("hud") as Dictionary)["name_tag"]
	assert_eq(MatchTeams.tag_text(cfg, 3, "heavy"), "Bot 3 \u00b7 heavy")
	assert_eq(MatchTeams.tag_text(cfg, 7, ""), "Bot 7", "a bot without a role has no suffix")


# --- the start panel ----------------------------------------------------------------------------------------------------

func test_start_panel_shows_teams_for_match_only() -> void:
	var panel: StartPanel = autofree(StartPanel.new())
	var maps := MapMath.map_choices(_db.view("duel"), "lanes_01", "hq")
	panel.setup(_db, PackedStringArray(["hq"]), "pz2", "stuart", "hq", "normal", _db.view("hud")["menu"], null, {}, maps, "lanes_01", "match",
		_db.view("duel")["teams"], "5v5")
	add_child(panel)
	assert_eq(panel.selected_teams(), "5v5", "5v5 by default")
	assert_true(panel._teams.visible and panel._teams_label.visible, "shown in Match")
	assert_false(panel._teams.disabled)
	panel._opponent.select(Opponent.index_of("none"))
	panel._opponent.item_selected.emit(Opponent.index_of("none"))
	assert_true(panel._teams.disabled, "nobody to play with: Teams is greyed out")
	panel._opponent.select(Opponent.index_of("hard"))
	panel._opponent.item_selected.emit(Opponent.index_of("hard"))
	assert_false(panel._teams.disabled)
	panel._mode.select(0)
	panel._mode.item_selected.emit(0)
	assert_false(panel._teams.visible or panel._teams_label.visible, "hidden in Duel")
	panel._mode.select(1)
	panel._mode.item_selected.emit(1)
	for i in panel._teams.item_count:
		if panel._teams.get_item_metadata(i) == "3v3":
			panel._teams.select(i)
	assert_eq(panel.selected_teams(), "3v3")


# --- the scene -----------------------------------------------------------------------------------------------------------

func test_5v5_match_has_ten_tanks_nine_match_bots_and_runs() -> void:
	var duel := _fresh_duel()
	await get_tree().process_frame
	_start(duel, "5v5", "normal")
	assert_not_null(duel._match)
	assert_true(duel._match.errors.is_empty(), str(duel._match.errors))
	assert_eq(duel._match.state.tanks.size(), 10)
	assert_true(duel.controllers[0] is PlayerController)
	for seat in range(1, 10):
		assert_true(duel.controllers[seat] is MatchBotController, "seat %d is a match bot" % seat)
		assert_eq((duel.controllers[seat] as MatchBotController).bot.seat_id, seat)
		assert_eq((duel.controllers[seat] as MatchBotController).level, "normal")
		assert_eq((duel.controllers[seat] as MatchBotController).bot.errors, PackedStringArray())
	assert_eq(duel._hud.match_bots.size(), 9, "the HUD knows the bots")
	assert_eq(duel._views.size(), 10)
	for i in 90:
		duel._process(1.0 / 30.0)
	assert_eq(duel._match.state.tick, 90)
	assert_gt(duel._hud.name_tags().size(), 0, "allies are tagged")
	for tag in duel._hud.name_tags():
		var t: TankState = duel._match.state.tanks[int(tag["id"])]
		assert_true(t.team == 0 or duel._sight.seen.has(t.id), "an enemy is tagged only while seen")
		assert_true(str(tag["text"]).begins_with("Bot "))
	# the F3 overlay follows the same rule: an enemy bot's label only while its tank is seen
	var labels: Array[Dictionary] = duel._hud.debug_labels()
	for label in labels:
		var t: TankState = duel._match.state.tanks[int(label["id"])]
		assert_true(t.team == 0 or duel._sight.seen.has(t.id), "an enemy bot is labelled only while seen")
	var enemy_unseen := -1
	for id in range(1, 10):
		var t: TankState = duel._match.state.tanks[id]
		if t.team != 0 and t.alive and not duel._sight.seen.has(id):
			enemy_unseen = id
			break
	assert_ne(enemy_unseen, -1, "(some enemy is in the fog at the start)")
	for label in labels:
		assert_ne(int(label["id"]), enemy_unseen, "no label for the fogged enemy")
	duel._sight.seen.append(enemy_unseen)   # seen now: it gets a label as soon as it is on screen
	var again: Array = duel._hud.debug_labels().map(func(l: Dictionary) -> int: return int(l["id"]))
	assert_true(again.has(enemy_unseen) or not duel._hud._on_screen(duel._match.state.tanks[enemy_unseen]), "a seen enemy on screen is labelled")
	duel._back_to_start()
	assert_true(duel._hud.match_bots.is_empty())


func test_1v1_match_uses_a_match_bot_and_still_gives_idle_tanks() -> void:
	var duel := _fresh_duel()
	await get_tree().process_frame
	_start(duel, "1v1", "hard")
	assert_eq(duel._match.state.tanks.size(), 2)
	assert_true(duel.controllers[1] is MatchBotController, "the 1v1 opponent is a match bot, not the duel brain")
	assert_eq((duel.controllers[1] as MatchBotController).level, "hard")
	_start(duel, "3v3", "still")
	assert_eq(duel._match.state.tanks.size(), 6)
	for seat in range(1, 6):
		assert_true(duel.controllers[seat] is IdleController, "still: idle tanks")
	assert_true(duel._hud.match_bots.is_empty())


func test_opponent_none_is_a_one_seat_match_whatever_the_teams() -> void:
	var duel := _fresh_duel()
	await get_tree().process_frame
	_start(duel, "5v5", "none")
	assert_eq(duel._match.state.tanks.size(), 1)
	assert_eq(duel.controllers.size(), 1)
	assert_true(duel._match.state.match_mode)


func test_duel_mode_is_unchanged() -> void:
	var duel := _fresh_duel()
	await get_tree().process_frame
	duel._on_start_requested("pz4h", "m4_75", "headon", "normal")
	assert_false(duel._match.state.match_mode)
	assert_eq(duel._match.state.tanks.size(), 2)
	assert_true(duel.controllers[1] is BotController, "the duel keeps the duel brain")
	assert_true(duel._hud.match_bots.is_empty())


func test_teams_default_comes_from_the_data() -> void:
	var duel := _fresh_duel()
	await get_tree().process_frame
	assert_true(MatchTeams.is_known(duel._cfg["duel"], "3v3"))
	assert_eq(duel._teams, "3v3", "the data default")
	assert_eq(duel._waves, "light", "the waves default")


# --- maps too small for a Teams size, errors on screen, ally markers (start-fixes) -------------------------------------

func test_start_panel_caps_teams_by_the_maps_hq_places() -> void:
	var panel: StartPanel = autofree(StartPanel.new())
	panel.match_start = String(_db.view("duel")["match_start"])
	var maps := MapMath.map_choices(_db.view("duel"), "front_01", "hq")
	panel.setup(_db, PackedStringArray(["hq"]), "pz2", "stuart", "hq", "normal", _db.view("hud")["menu"], null, {}, maps, "front_01", "match",
		_db.view("duel")["teams"], "5v5")
	add_child(panel)
	assert_eq(panel.max_per_team("lanes_01"), 5)
	assert_eq(panel.max_per_team("front_01"), 1)
	assert_eq(panel.selected_map(), "front_01")
	assert_eq(panel.selected_teams(), "1v1", "front_01 has one HQ place per team: 5v5 falls back to 1v1")
	assert_true(panel._teams_note.visible and panel._teams_note.text.begins_with("front_01: match not ready yet"), panel._teams_note.text)
	for i in panel._teams.item_count:
		assert_eq(panel._teams.is_item_disabled(i), String(panel._teams.get_item_metadata(i)) != "1v1")
	for i in maps.size():
		if maps[i]["id"] == "lanes_01":
			panel._map.select(i)
			panel._map.item_selected.emit(i)
	assert_false(panel._teams_note.visible, "lanes_01 hosts every size")
	assert_eq(panel.selected_teams(), "5v5", "the wanted 5v5 comes back on lanes_01")
	for i in panel._teams.item_count:
		assert_false(panel._teams.is_item_disabled(i))


func test_a_failed_start_shows_its_error_on_screen() -> void:
	var duel := _fresh_duel()
	await get_tree().process_frame
	duel._show_error("Match setup failed: test")
	assert_push_error("Match setup failed: test")
	assert_not_null(duel._error_label)
	assert_true(duel._error_label.is_visible_in_tree())
	assert_eq(duel._error_label.text, "Match setup failed: test")
	assert_true((duel._error_label.get_parent() as CanvasLayer).layer > (duel._ui as CanvasLayer).layer, "over the start panel")


func test_ally_bots_get_the_ally_marker_colour() -> void:
	assert_eq(TankView.marker_color_key(true, false), "player_marker_color")
	assert_eq(TankView.marker_color_key(false, true), "ally_marker_color")
	assert_eq(TankView.marker_color_key(false, false), "enemy_marker_color")
	var duel := _fresh_duel()
	await get_tree().process_frame
	_start(duel, "5v5", "normal")
	assert_not_null(duel._match)
	var cfg: Dictionary = _db.view("world")["tank"]
	var own_team: int = duel._match.state.tanks[0].team
	for t: TankState in duel._match.state.tanks:
		var want := "player_marker_color" if t.id == 0 else ("ally_marker_color" if t.team == own_team else "enemy_marker_color")
		var view: TankView = duel._views[t.id]
		if t.id == 0:
			assert_false(view.has_ground_marker(), "the own tank has no ground plate (ADR 0048)")
			continue
		var mat := (view._marker as MeshInstance3D).material_override as StandardMaterial3D
		assert_eq(mat.albedo_color, ViewUtil.color(cfg[want]), "tank %d gets %s" % [t.id, want])


func test_choosing_match_on_the_duel_arena_moves_to_a_map_that_seats_5v5() -> void:
	var panel: StartPanel = autofree(StartPanel.new())
	panel.match_start = String(_db.view("duel")["match_start"])
	var maps := MapMath.map_choices(_db.view("duel"), "duel_arena", "headon")
	panel.setup(_db, PackedStringArray(["headon"]), "pz2", "stuart", "headon", "normal", _db.view("hud")["menu"], null, {}, maps,
		"duel_arena", "duel", _db.view("duel")["teams"], "5v5")
	add_child(panel)
	assert_eq(panel.selected_map(), "duel_arena")
	assert_false(panel._mode.is_item_disabled(1), "Match is offered: some map hosts it")
	panel._mode.select(1)
	panel._mode.item_selected.emit(1)
	assert_eq(panel.selected_mode(), "match")
	assert_eq(panel.selected_map(), "lanes_03", "front_01 seats only 1v1: the first map for 5v5 is lanes_03 (the match map, listed first, David 2026-12-08)")
	assert_true(panel.map_supports_match("lanes_01"), "lanes_01 stays selectable for a match")
	assert_eq(panel.selected_teams(), "5v5")
	assert_eq(panel._start.get_item_text(panel._start.selected), "hq")


func test_lanes_03_is_the_first_map_of_match_mode_and_lanes_02_stays_selectable() -> void:
	var maps := MapMath.map_choices(_db.view("duel"), "duel_arena", "headon")
	var ids: Array[String] = []
	for c in maps:
		ids.append(str(c["id"]))
	assert_eq(ids.find("lanes_02"), ids.find("lanes_03") + 1, "lanes_02 is listed right after lanes_03 (the Match default)")
	var panel: StartPanel = autofree(StartPanel.new())
	panel.match_start = String(_db.view("duel")["match_start"])
	panel.setup(_db, PackedStringArray(["headon"]), "pz2", "stuart", "headon", "normal", _db.view("hud")["menu"], null, {}, maps,
		"lanes_03", "match", _db.view("duel")["teams"], "5v5")
	add_child(panel)
	assert_true(panel.map_supports_match("lanes_03"), "the island chain hosts a match")
	assert_eq(panel.selected_map(), "lanes_03", "a given lanes_03 stays selected in Mode Match (5v5 is seated)")
	assert_eq(panel.selected_teams(), "5v5")

extends GutTest
## HUD round 2, the bottom cluster and the menus (ADR 0048): the own stats under the HP bar, the gold in the cluster (no top-left
## panel), the readable ability-name floor, the Esc-menu toggles with their saved defaults, the start panel's title and the loadout's armour
## readout. Private skins / temp settings files only; never the real settings file.

var _db: DataDB
var _layout: Dictionary
var _tmp: Array[String] = []


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	_layout = HudFrame.layout()


func after_each() -> void:
	for p in _tmp:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	_tmp.clear()
	SimTestUtil.remove_tmp_root_if_empty()


func _skin(theme_id: String = "") -> HudSkin:
	var s := HudSkin.new()
	s.load_data(HudSkin.read_data())
	if theme_id != "":
		s.force_theme(theme_id)
	return s


func _match(match_mode: bool = true) -> Match:
	var s := MatchSetup.new()
	s.map_id = "lanes_01" if match_mode else "duel_arena"
	s.start = "hq" if match_mode else "headon"
	s.match_rules = match_mode
	s.add_seat(0, "pz4g")
	s.add_seat(1, "m4_75")
	var m := Match.new(_db, s, 1)
	assert_eq(m.errors, PackedStringArray())
	return m


func _cluster(m: Match, skin: HudSkin, canvas: Vector2 = Vector2(1920, 1080)) -> TankCluster:
	var parent := Control.new()
	parent.size = canvas
	add_child_autofree(parent)
	var c := TankCluster.new()
	c.setup(_db.view("hud"), {"Q": "Q", "E": "E"}, ["1", "2", "3", "4"], _layout, skin)
	parent.add_child(c)
	c.bind(m, 0)
	return c


# --- own stats under the HP bar ------------------------------------------------------------------------------------------

func test_the_stats_line_shows_the_numbers_of_tank_stats() -> void:
	var m := _match()
	var c := _cluster(m, _skin())
	var own := m.state.tanks[0]
	var st := TankStats.of(own, own, m.rules.armour)
	var values: Array[String] = []
	var labels: Array[String] = []
	for part in c._stat_parts:
		values.append(str(part["value"]))
		labels.append(str(part["label"]))
	var bounce := roundi(float(st["bounce"]) * 100.0)   # the live data has the ricochet table: the own chance is a BNC part before the speed (ADR 0050)
	assert_gt(bounce, 0, "the live rules give this tank a ricochet chance")
	assert_eq(labels, ["F", "S", "R", "PEN", "DMG", "BNC", ""], "armour F / S / R, PEN, DMG, BNC, then the speed")
	var expected: Array[String] = []
	for a: Dictionary in st["armour"]:
		expected.append(str(int(a["mm"])))
	expected.append(str(int(st["pen"])))
	expected.append(str(int(st["damage"])))
	expected.append("%d %%" % bounce)
	expected.append("%d km/h" % int(st["speed_kmh"]))
	assert_eq(values, expected, "the same numbers the Alt plate reads")
	assert_eq(c._mag_text, "", "a one-shot gun shows no magazine count")


func test_the_stats_line_sits_under_the_hp_bar_inside_the_dock() -> void:
	for n in [0, 4, 6]:
		var lay := TankCluster.compute_layout(_layout["cluster"], Rect2(0, 0, 1920, 1080), 24.0, n, true, n > 0)
		var stats: Rect2 = lay["stats"]
		var hp: Rect2 = lay["hp"]
		assert_true((lay["dock"] as Rect2).encloses(stats), "%d slots: the stats row is inside the dock" % n)
		assert_gte(stats.position.y, hp.end.y, "%d slots: under the HP bar" % n)
		assert_eq(stats.position.x, hp.position.x, "%d slots: starts at the HP bar's left edge" % n)
		assert_gte(stats.position.y, (lay["info"] as Rect2).end.y, "%d slots: under the info row" % n)
		for r: Rect2 in [lay["q"], lay["e"]] + lay["items"]:
			assert_false(stats.intersects(r), "%d slots: clear of the tiles" % n)


func test_the_stats_line_is_rebuilt_only_when_a_number_changed() -> void:
	var m := _match()
	var c := _cluster(m, _skin())
	c.tick(0.1)
	var key := c._stats_key
	var parts_before: Array[Dictionary] = c._stat_parts
	c.tick(0.1)
	assert_eq(c._stats_key, key)
	assert_same(c._stat_parts, parts_before, "unchanged numbers keep the cached parts")
	var redraws := c.redraws
	for i in 10:
		c.tick(0.1)
	assert_eq(c.redraws, redraws, "no redraw while nothing changed")
	m.state.tanks[0].mods.prep_ammo = "hvap" if m.state.tanks[0].def.gun.ammo.has("hvap") else m.state.tanks[0].mods.prep_ammo
	m.state.tanks[0].hp -= 10
	c.tick(0.1)
	assert_eq(c.redraws, redraws + 1, "an HP change is one redraw")


func test_a_magazine_gun_shows_rounds_left_over_the_clip_as_a_number() -> void:
	var m := _match()
	var own := m.state.tanks[0]
	own.def.gun.mag_rounds = 10
	own.mag_left = 7
	var c := _cluster(m, _skin())
	assert_eq(c._mag_text, "7/10")
	own.mag_left = 6
	c.tick(0.1)
	assert_eq(c._mag_text, "6/10", "follows the clip")
	assert_gt(c._mag_w, 0.0)


func test_the_stats_line_fits_under_the_hp_bar_in_every_theme_and_never_below_the_floor() -> void:
	for theme_id in ["map_table", "faction_german", "faction_allied"]:
		var c := _cluster(_match(), _skin(theme_id))
		var room := (c._lay["stats"] as Rect2).size.x
		var last: Dictionary = c._stat_parts[c._stat_parts.size() - 1]
		var end := float(last["vx"]) + c.text_w("numbers", str(last["value"]), c._stat_size)
		assert_lte(end, room + 0.5, "%s: the line fits" % theme_id)
		assert_gte(c._stat_size, int(_layout["cluster"]["stats"]["min_size"]), theme_id)


# --- gold in the tab ---------------------------------------------------------------------------------------------------------

func test_gold_and_tank_xp_sit_in_the_tab_on_the_dock_and_clear_of_everything_at_the_three_resolutions() -> void:
	for canvas in [Vector2(1920, 1080), Vector2(2560, 1440), Vector2(2580, 1080)]:   # 1080p, 1440p, 3440x1440 (a 2580x1080 canvas)
		for theme_id in ["map_table", "faction_german", "faction_allied"]:
			var c := _cluster(_match(), _skin(theme_id), canvas)
			var lay: Dictionary = c._lay
			var gold: Rect2 = lay["gold"]
			var xp: Rect2 = lay["xp"]
			var where := "%s %s" % [canvas, theme_id]
			assert_true(gold.has_area() and xp.has_area(), where + ": a match has a gold cell and an XP cell")
			assert_false(gold.intersects(xp), where + ": two cells")
			assert_eq(gold.end.y, (lay["dock"] as Rect2).position.y - float(_layout["cluster"]["tab"]["gap_px"]), where + ": the tab stands on the dock's top edge")
			assert_false((lay["tab"] as Rect2).intersects(lay["dock"]), where + ": clear of the dock")
			for r: Rect2 in [lay["q"], lay["e"]] + lay["items"]:
				assert_false((lay["tab"] as Rect2).intersects(r), where + ": clear of the tiles")
			var frame := HudFrame.rect_for(canvas, c.skin.width, HudFrame.aspect_of(_layout))   # the skin's width: the default, screen edges
			for r: Rect2 in c.keepout_rects():
				assert_true(frame.encloses(r), where + ": every plate is inside the HUD frame")
	assert_false((TankCluster.compute_layout(_layout["cluster"], Rect2(0, 0, 1920, 1080), 24.0, 4, false, false)["gold"] as Rect2).has_area(), "no gold cell without gold (duel)")


func test_the_gold_line_follows_the_gold_and_the_gain_lines_and_the_bounty_is_alt_only() -> void:
	var m := _match()
	var c := _cluster(m, _skin())
	c.tick(0.1)
	assert_eq(c._gold, m.state.tanks[0].econ.gold)
	assert_eq(c._bounty_text, "", "the bounty on you is an Alt detail")
	c.alt_forced = true
	c.tick(0.1)
	assert_ne(c._bounty_text, "", "shown while Alt is held")
	c.alt_forced = false
	var n := c.redraws
	m.state.tanks[0].econ.gold += 25
	c.tick(0.1)
	assert_eq(c._gold, m.state.tanks[0].econ.gold)
	assert_gt(c.redraws, n, "a gold change redraws")
	var ev: Array[SimEvent] = [
		SimEvent.new(5, &"gold", {"tank": 0, "amount": 10, "reason": "depot", "gold": 300, "pos": [1.0, 2.0]}),
		SimEvent.new(5, &"gold", {"tank": 1, "amount": 99, "reason": "depot", "gold": 300, "pos": [1.0, 2.0]}),
		SimEvent.new(5, &"gold", {"tank": 0, "amount": 30, "reason": "wave", "gold": 330, "pos": [3.0, 4.0]}),
	]
	c.on_step(ev)
	assert_eq(c._lines.size(), 1, "only the own tank's non-wave gold is a line here (wave gold floats in the world)")
	c.tick(0.1)
	assert_eq(c._gain_text, "+10 depot")
	assert_gt(c._gain_alpha, 0)


func test_no_gold_slot_and_no_gain_lines_without_an_economy() -> void:
	var c := _cluster(_match(false), _skin())
	assert_false((c._lay["gold"] as Rect2).has_area())
	c.on_step([SimEvent.new(5, &"gold", {"tank": 0, "amount": 10, "reason": "depot", "gold": 300, "pos": [1.0, 2.0]})] as Array[SimEvent])
	assert_true(c._lines.is_empty())


func test_the_pick_slot_is_reserved_in_the_info_row_clear_of_the_crew_text_and_the_shell_kind() -> void:
	for n in [0, 4, 6]:
		var lay := TankCluster.compute_layout(_layout["cluster"], Rect2(0, 0, 1920, 1080), 24.0, n, true, true)
		var pick: Rect2 = lay["pick"]
		assert_true(pick.has_area())
		assert_false(pick.intersects(lay["ammo"]), "%d slots: clear of the shell kind" % n)
		assert_false(pick.intersects(lay["crew"]), "%d slots: clear of the crew text" % n)
		assert_true((lay["info"] as Rect2).encloses(pick), "%d slots: in the info row under the HP bar" % n)
		assert_gt((lay["crew"] as Rect2).size.x, 90.0, "the crew text keeps a usable width")
	var c := _cluster(_match(), _skin())
	assert_eq(c.pick_slot_rect(), c._lay["pick"], "canvas coordinates")


# --- B201: the ability names ---------------------------------------------------------------------------------------------

func test_every_ability_name_fits_its_tile_at_a_readable_size_in_every_theme() -> void:
	var ab: Dictionary = _layout["cluster"]["ability"]
	var floor_px := int(ab["name_min_size"])
	var room := float(ab["cell_w_px"]) - 4.0
	var q: Array[String] = []
	var e: Array[String] = []
	var abilities: Dictionary = _db.abilities()["abilities"]
	for id: String in abilities:
		(q if str(abilities[id]["slot"]) == "Q" else e).append(id)
	assert_gt(q.size(), 0)
	assert_gt(e.size(), 0)
	for theme_id in ["map_table", "faction_german", "faction_allied"]:
		var c := TankCluster.new()
		c.setup(_db.view("hud"), {"Q": "Q", "E": "E"}, ["1"], _layout, _skin(theme_id))
		for qi in q:
			for ei in e:
				c._fit_name(0, str(abilities[qi]["name"]), qi)
				c._fit_name(1, str(abilities[ei]["name"]), ei)
				c._unify_names()
				for i in 2:
					var w := c.text_w(c._name_role[i], c._names[i], c._name_size[i])
					assert_lte(w, room + 0.5, "%s: %s / %s: tile %d fits (%d px)" % [theme_id, qi, ei, i, roundi(w)])
					assert_gte(c._name_size[i], floor_px, "%s: %s / %s: not below the floor" % [theme_id, qi, ei])
		c.free()


func test_a_name_that_fits_nowhere_is_clipped_at_the_floor_not_shrunk() -> void:
	var c := TankCluster.new()
	c.setup(_db.view("hud"), {"Q": "Q", "E": "E"}, ["1"], _layout, _skin("faction_german"))
	c._fit_name(0, "A Very Long Ability Name Indeed", "no_such_id")
	c._fit_name(1, "Sprint", "sprint")
	c._unify_names()
	assert_eq(c._name_size[0], int(_layout["cluster"]["ability"]["name_min_size"]))
	assert_true(c._names[0].ends_with("."), "clipped with a dot")
	c.free()


# --- toggles and saved settings ----------------------------------------------------------------------------------------------

func _tmp_path(tag: String) -> String:
	var p := SimTestUtil.tmp_path("pl_test_round2_%s_%d.cfg" % [tag, _tmp.size()])
	_tmp.append(p)
	return p


func test_the_view_switches_default_to_threat_cue_off_outline_off_hp_bars_on() -> void:
	var s := UserSettings.load_from("faction", "frame", _tmp_path("none"))
	assert_false(s.threat_cue, "the threat arrowheads are off by default")
	assert_false(s.armour_outline, "the coloured hull outline is off by default")
	assert_true(s.hp_bars, "the HP bars are on by default")
	assert_eq(s.theme, "faction")


func test_the_view_switches_persist_and_keep_the_theme_and_foreign_keys() -> void:
	var path := _tmp_path("persist")
	var cf := ConfigFile.new()
	cf.set_value("other", "x", 7)
	cf.set_value("hud", "theme", "map_table")
	cf.save(path)
	assert_eq(UserSettings.save_view("threat_cue", true, "faction", "frame", path), OK)
	assert_eq(UserSettings.save_view("armour_outline", true, "faction", "frame", path), OK)
	assert_eq(UserSettings.save_view("hp_bars", false, "faction", "frame", path), OK)
	var back := UserSettings.load_from("faction", "frame", path)
	assert_true(back.threat_cue)
	assert_true(back.armour_outline)
	assert_false(back.hp_bars)
	assert_eq(back.theme, "map_table", "a toggle never changes the saved theme")
	var again := ConfigFile.new()
	again.load(path)
	assert_eq(again.get_value("other", "x"), 7, "foreign keys stay")
	assert_eq(UserSettings.save_view("threat_cue", false, "faction", "frame", path), OK)
	assert_false(UserSettings.load_from("faction", "frame", path).threat_cue, "and back off")
	assert_true(UserSettings.load_from("faction", "frame", path).armour_outline, "the others are untouched")


func _duel_with_settings(path: String) -> Node:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	duel.user_settings_path = path
	add_child(duel)
	await get_tree().process_frame
	return duel


func test_the_duel_applies_the_saved_switches_and_the_pause_menu_saves_a_change() -> void:
	var path := _tmp_path("duel")
	var duel := await _duel_with_settings(path)
	assert_false(duel._hud.threat_cue_on, "default off without a saved file")
	assert_false(duel._armour_outline_on)
	assert_true(duel._hp_bars_on)
	duel._pause_menu.threat_cue_changed.emit(true)
	duel._pause_menu.armour_outline_changed.emit(true)
	duel._pause_menu.hp_bars_changed.emit(false)
	assert_true(duel._hud.threat_cue_on)
	assert_true(duel._armour_outline_on)
	assert_false(duel._hp_bars_on)
	var saved := UserSettings.load_from("faction", "frame", path)
	assert_true(saved.threat_cue and saved.armour_outline and not saved.hp_bars, "the three choices are saved")
	var duel2 := await _duel_with_settings(path)   # the next run starts from the saved values
	assert_true(duel2._hud.threat_cue_on)
	assert_true(duel2._armour_outline_on)
	assert_false(duel2._hp_bars_on)


func test_the_hit_log_debug_switch_is_off_saved_and_esc_on_the_settings_page_goes_back() -> void:
	var path := _tmp_path("hitlog")
	var duel := await _duel_with_settings(path)
	assert_false(duel._hit_log_on, "off by default")
	assert_false(duel._hud.alt_panel().hit_log_on)
	duel._on_start_requested("pz4h", "m4_75", "headon", "still")
	duel._pause_menu.hit_log_changed.emit(true)
	assert_true(duel._hud.alt_panel().hit_log_on)
	assert_true(UserSettings.load_from("faction", "frame", path).hit_log, "saved")
	var duel2 := await _duel_with_settings(path)
	assert_true(duel2._hud.alt_panel().hit_log_on, "the next run starts from the saved value")
	duel._pause()
	duel._pause_menu.open_settings()
	var esc := InputEventAction.new()
	esc.action = &"pause"
	esc.pressed = true
	duel._unhandled_input(esc)
	assert_false(duel._pause_menu.is_settings_open(), "Esc closes the Settings page")
	assert_eq(duel._phase, duel.Phase.PAUSED, "and stays on the pause menu")
	duel._unhandled_input(esc)
	assert_eq(duel._phase, duel.Phase.PLAYING, "the next Esc resumes")


func test_the_command_line_overrides_the_saved_threat_cue_for_one_run_without_saving() -> void:
	var path := _tmp_path("cli")
	UserSettings.save_view("threat_cue", true, "faction", "frame", path)
	var duel := await _duel_with_settings(path)
	assert_true(duel._hud.threat_cue_on, "the saved value")
	duel._set_threat_cue(false, false)   # what `--threat-cue=off` does
	assert_false(duel._hud.threat_cue_on)
	assert_true(UserSettings.load_from("faction", "frame", path).threat_cue, "the file still says on")


func test_the_pause_menu_has_the_three_switches_and_no_info_plates_choice() -> void:
	var menu := PauseMenu.new()
	add_child_autofree(menu)
	menu.setup(_db.view("hud")["menu"])
	var texts: Array[String] = []
	_collect(menu, texts)
	var all := "\n".join(texts)
	assert_true(all.contains("HP bars over tanks"), all)
	assert_true(all.contains("Threat cue"))
	assert_true(all.contains("Armour outline"))
	assert_false(all.contains("Info plates"), "the full / compact / off choice is gone")
	menu.sync_readability(true, false, false)
	assert_true(menu._hp_bars.button_pressed)
	assert_false(menu._threat.button_pressed)
	assert_false(menu._outline.button_pressed)
	var got: Array[bool] = []
	menu.armour_outline_changed.connect(func(on: bool) -> void: got.append(on))
	menu._outline.button_pressed = true
	assert_eq(got, [true] as Array[bool])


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


func test_faction_is_the_default_theme() -> void:
	var s := _skin()
	assert_eq(s.choice, "faction")
	assert_eq(UserSettings.load_from(s.choice, s.width, _tmp_path("theme")).theme, "faction")


# --- B204 / B205 -----------------------------------------------------------------------------------------------------------------

func test_the_loadout_readout_says_effective_and_agrees_with_the_plate_numbers() -> void:
	var settings := SandboxSettings.defaults(_db)
	SandboxSettings.set_tank(_db, settings.player, "stuart")
	var text := SandboxSettings.tank_readout(_db, settings.player)
	assert_true(text.contains("armour mm (effective, square-on)"), text)
	var rules := SandboxSettings.readout_rules(_db)
	var def := TankDef.compose(_db, "stuart", settings.player.loadout(), rules, 1.0, settings.player.ranks)
	for face in ["front", "side", "rear"]:
		var mm := roundi(float(Armour.expected(def.gun, 0.0, def, face, 0.0, rules.armour)["effective_mm"]))
		assert_true(text.contains("%s %d" % [face, mm]), "%s %d is in: %s" % [face, mm, text])


func test_the_start_panel_title_shows_the_chosen_mode() -> void:
	assert_eq(StartPanel.title_text("match"), "PANZER LANES · MATCH")
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	duel.user_settings_path = _tmp_path("title")
	add_child(duel)
	await get_tree().process_frame
	var panel: StartPanel = duel._start_panel
	assert_eq(panel.title(), "PANZER LANES · DUEL")
	for i in panel._mode.item_count:
		panel._mode.select(i)
		panel._mode.item_selected.emit(i)
		assert_eq(panel.title(), StartPanel.title_text(panel.selected_mode()), "mode %d" % i)

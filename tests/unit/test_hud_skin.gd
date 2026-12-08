extends GutTest
## HudSkin (ADR 0044): theme data, faction by side, in-place switching of the shared fonts / styles, UserSettings and the
## validator of `view/hud_themes.json`. Uses private `HudSkin.new()` instances (never the shared one or the real settings file).

const FIXTURE := "res://tests/fixtures/data_valid"
const THEME_IDS: Array[String] = ["map_table", "faction_german", "faction_allied"]

var _tmp: Array[String] = []


func after_each() -> void:
	for p in _tmp:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
		elif DirAccess.dir_exists_absolute(p):
			_remove_recursive(p)
	_tmp.clear()
	SimTestUtil.remove_tmp_root_if_empty()


func _skin() -> HudSkin:
	var s := HudSkin.new()
	s.load_data(HudSkin.read_data())
	return s


func _remove_recursive(dir: String) -> void:
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		_remove_recursive(dir + "/" + d)
	DirAccess.remove_absolute(dir)


func _copy_recursive(src: String, dst: String) -> void:
	DirAccess.make_dir_recursive_absolute(dst)
	for f in DirAccess.get_files_at(src):
		DirAccess.copy_absolute(src + "/" + f, dst + "/" + f)
	for d in DirAccess.get_directories_at(src):
		_copy_recursive(src + "/" + d, dst + "/" + d)


func _errors_with_themes(mutate: Callable) -> PackedStringArray:
	var dir := SimTestUtil.tmp_path("pl_test_hud_themes_%d" % _tmp.size())
	_tmp.append(dir)
	_copy_recursive(FIXTURE, dir)
	var d := HudSkin.read_data()
	mutate.call(d)
	DirAccess.make_dir_recursive_absolute(dir + "/view")
	var f := FileAccess.open(dir + "/view/hud_themes.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	return DataDB.new().load_dir(dir)


func _has(errors: PackedStringArray, parts: Array) -> bool:
	for e in errors:
		var ok := true
		for p: String in parts:
			ok = ok and e.contains(p)
		if ok:
			return true
	return false


# --- data ---------------------------------------------------------------------------------------------------------

func test_real_data_validates_and_has_every_role_colour_and_panel() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	assert_true(db.has_view("hud_themes"))
	var themes: Dictionary = db.view("hud_themes")["themes"]
	for id in THEME_IDS:
		assert_true(themes.has(id), id)
		for role in DataDB.HUD_THEME_ROLES:
			assert_true((themes[id]["fonts"] as Dictionary).has(role), "%s font %s" % [id, role])
		for c in DataDB.HUD_THEME_COLORS:
			assert_true((themes[id]["colors"] as Dictionary).has(c), "%s colour %s" % [id, c])
		for p in DataDB.HUD_THEME_PANELS:
			assert_true((themes[id]["panels"] as Dictionary).has(p), "%s panel %s" % [id, p])


func test_skin_resolves_every_theme_with_all_roles_colours_and_panels() -> void:
	var s := _skin()
	for id in THEME_IDS:
		s.force_theme(id)
		assert_eq(s.theme_id, id)
		for role in HudSkin.ROLES:
			assert_not_null(s.font(role).base_font, "%s font %s has a base font" % [id, role])
		for c in DataDB.HUD_THEME_COLORS:
			assert_true(s.color(c).a > 0.0, "%s colour %s" % [id, c])
		for p in DataDB.HUD_THEME_PANELS:
			assert_not_null(s.panel(p).texture, "%s panel %s has a texture" % [id, p])
		assert_not_null(s.number_field()["panel"])
		assert_true(int(s.icon_style()["stroke_px"]) > 0)


func test_pen_scale_and_team_colours_are_the_approved_hud_json_values_in_every_theme() -> void:
	var hud := JSON.parse_string(FileAccess.get_file_as_string("res://data/view/hud.json")) as Dictionary
	var scale: Dictionary = hud["spread_preview"]["result_colors"]
	var marker: Dictionary = hud["tank_marker"]
	var s := _skin()
	for id in THEME_IDS:
		s.force_theme(id)
		for k: String in scale:
			assert_eq(s.color(k), ViewUtil.color(scale[k]), "%s %s" % [id, k])
		assert_eq(s.color("own"), Color(0.35, 0.65, 1.0, 1.0), "%s: the own-team blue (hud.json tank_marker has no own colour any more: the own tank has no marker, ADR 0048)" % id)
		assert_eq(s.color("ally"), ViewUtil.color(marker["ally_color"]), id)
		assert_eq(s.color("enemy"), ViewUtil.color(marker["enemy_color"]), id)


# --- faction by side ----------------------------------------------------------------------------------------------

func test_default_is_faction_which_follows_the_side_and_map_table_stays_a_choice() -> void:
	var s := _skin()
	assert_eq(s.choice, "faction", "Faction is the default theme (ADR 0048)")
	assert_eq(s.theme_id, "faction_allied", "before a match the side is allied")
	s.set_side_of("germany")
	assert_eq(s.theme_id, "faction_german")
	s.set_side_of("allies")
	assert_eq(s.theme_id, "faction_allied")
	assert_true(s.set_choice("map_table"))
	assert_eq(s.theme_id, "map_table", "the side only matters for the faction choice")
	s.set_side("german")
	assert_eq(s.theme_id, "map_table")


func test_the_default_hud_width_is_the_screen_edges() -> void:
	var data := HudSkin.read_data()
	assert_eq(str(data["width_default"]), "edges", "data/view/hud_themes.json (David 2026-12-08)")
	assert_eq(_skin().width, "edges")
	assert_eq(UserSettings.load_from("faction", str(data["width_default"]), "user://pl_no_such_settings.cfg").width, "edges", "no settings file: the data default")
	var ids: Array = []
	for o: Dictionary in data["width_options"]:
		ids.append(o["id"])
	assert_true(ids.has("frame") and ids.has("edges"), "both widths stay on the Settings page")


func test_unknown_choice_and_side_are_refused() -> void:
	var s := _skin()
	assert_false(s.set_choice("neon"))
	assert_false(s.set_side("martian"))
	assert_false(s.set_width("wide"))
	assert_eq(s.theme_id, "faction_allied")
	assert_eq(s.side, "allied", "before a match the side is allied")


# --- live switching in place --------------------------------------------------------------------------------------

func test_switching_mutates_the_shared_font_and_styles_in_place() -> void:
	var s := _skin()
	var label := s.font("label")
	var numbers := s.font("numbers")
	var panel := s.panel("panel")
	var button := s.panel("button")
	var theme := s.make_theme()
	var base_before := label.base_font
	var tex_before := panel.texture
	var text_before := s.color("text")
	s.set_choice("faction")
	s.set_side("german")
	assert_same(s.font("label"), label, "same FontVariation instance")
	assert_same(s.font("numbers"), numbers)
	assert_same(s.panel("panel"), panel, "same StyleBoxTexture instance")
	assert_same(s.panel("button"), button)
	assert_ne(label.base_font, base_before, "label font changed in place: Oswald -> Allerta Stencil")
	assert_ne(panel.texture, tex_before, "panel texture changed in place")
	assert_ne(s.color("text"), text_before)
	assert_same(theme.get_stylebox("normal", "Button"), button, "a made theme holds the shared styles")
	assert_eq(theme.get_color("font_color", "Button"), s.color("text"), "and its colours follow the switch")
	assert_same(theme.default_font, s.font("body"))


func test_switch_emits_changed_and_back_restores_the_first_look() -> void:
	var s := _skin()
	s.set_choice("map_table")   # (Faction is the default; the first look here is the map table)
	var count := [0]
	s.changed.connect(func() -> void: count[0] += 1)
	var margins := s.panel("menu_bg").texture_margin_left
	s.set_choice("faction")
	assert_eq(count[0], 1)
	s.set_choice("faction")
	assert_eq(count[0], 1, "no change, no signal")
	s.set_choice("map_table")
	assert_eq(count[0], 2)
	assert_eq(s.panel("menu_bg").texture_margin_left, margins)
	assert_eq(s.font("label").spacing_glyph, 2)


func test_variable_font_weight_is_set_and_cleared() -> void:
	var s := _skin()
	var tag := 0x77676874
	assert_eq(s.font("numbers").variation_opentype.get(tag), 500.0)
	s.force_theme("faction_german")
	assert_eq(s.font("label").variation_opentype, {}, "a static font has no weight axis")


func test_halo_comes_from_the_theme() -> void:
	var s := _skin()
	assert_eq(s.halo_px, 4)
	assert_eq(s.halo_color, s.color("halo"))


# --- user settings ------------------------------------------------------------------------------------------------

func test_user_settings_round_trip_to_a_temp_path() -> void:
	var path := SimTestUtil.tmp_path("pl_test_settings_%d.cfg" % _tmp.size())
	_tmp.append(path)
	var d := UserSettings.load_from("map_table", "frame", path)
	assert_eq(d.theme, "map_table", "a missing file gives the defaults")
	assert_eq(d.width, "frame")
	d.theme = "faction"
	d.width = "edges"
	assert_eq(d.save_to(path), OK)
	var back := UserSettings.load_from("map_table", "frame", path)
	assert_eq(back.theme, "faction")
	assert_eq(back.width, "edges")
	# the aim leash switch lives in its own section and does not disturb the HUD keys
	assert_true(UserSettings.read_bool("controls", "aim_leash", true, path), "absent: the default")
	assert_eq(UserSettings.write_bool("controls", "aim_leash", false, path), OK)
	assert_false(UserSettings.read_bool("controls", "aim_leash", true, path))
	assert_eq(UserSettings.load_from("map_table", "frame", path).theme, "faction", "the HUD keys are kept")
	assert_eq(d.save_to(path), OK)
	assert_false(UserSettings.read_bool("controls", "aim_leash", true, path), "and saving the HUD keys keeps the switch")


func test_user_settings_keep_foreign_keys() -> void:
	var path := SimTestUtil.tmp_path("pl_test_settings_keep_%d.cfg" % _tmp.size())
	_tmp.append(path)
	var cf := ConfigFile.new()
	cf.set_value("other", "x", 7)
	cf.save(path)
	var s := UserSettings.new()
	s.theme = "faction"
	s.width = "frame"
	s.save_to(path)
	var again := ConfigFile.new()
	again.load(path)
	assert_eq(again.get_value("other", "x"), 7)
	assert_eq(again.get_value("hud", "theme"), "faction")


# --- validator ----------------------------------------------------------------------------------------------------

func test_validator_rejects_a_missing_theme() -> void:
	var errors := _errors_with_themes(func(d: Dictionary) -> void: (d["themes"] as Dictionary).erase("faction_allied"))
	assert_true(_has(errors, ["hud_themes.json", "themes.faction_allied", "missing"]), str(errors))


func test_validator_rejects_a_missing_font_role_colour_and_panel() -> void:
	var errors := _errors_with_themes(func(d: Dictionary) -> void:
		d["themes"]["map_table"]["fonts"].erase("accent")
		d["themes"]["faction_german"]["colors"].erase("warning")
		d["themes"]["faction_allied"]["panels"].erase("slip"))
	assert_true(_has(errors, ["themes.map_table.fonts.accent", "missing"]), str(errors))
	assert_true(_has(errors, ["themes.faction_german.colors.warning", "missing"]), str(errors))
	assert_true(_has(errors, ["themes.faction_allied.panels.slip", "missing"]), str(errors))


func test_validator_rejects_bad_colour_missing_file_and_bad_margins() -> void:
	var errors := _errors_with_themes(func(d: Dictionary) -> void:
		d["themes"]["map_table"]["colors"]["gold"] = [1.0, 2.0, 0.0]
		d["themes"]["map_table"]["panels"]["panel"]["texture"] = "res://assets/ui/map_table/nope.png"
		d["themes"]["map_table"]["fonts"]["body"]["file"] = "res://assets/fonts/nope.ttf"
		d["themes"]["map_table"]["panels"]["slip"]["margins"] = [1.0, 2.0])
	assert_true(_has(errors, ["themes.map_table.colors.gold", "colour"]), str(errors))
	assert_true(_has(errors, ["panels.panel.texture", "not found"]), str(errors))
	assert_true(_has(errors, ["fonts.body.file", "not found"]), str(errors))
	assert_true(_has(errors, ["panels.slip.margins", "four numbers"]), str(errors))


func test_validator_rejects_a_default_that_is_not_an_option() -> void:
	var errors := _errors_with_themes(func(d: Dictionary) -> void: d["default"] = "neon")
	assert_true(_has(errors, ["default", "neon"]), str(errors))

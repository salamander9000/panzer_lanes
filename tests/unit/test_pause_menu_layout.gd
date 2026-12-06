extends GutTest
## The Esc menu's footer (wrapped key-help lines, then the seed line) must not overlap or be clipped: a wrapping label reports a one-line
## minimum height until it is laid out, which cut the scroll area too small (playtest 2026-12-02). The help lines are measured up front.

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())


func _menu() -> PauseMenu:
	var layer := CanvasLayer.new()
	add_child_autofree(layer)
	var menu := PauseMenu.new()
	layer.add_child(menu)
	menu.setup(_db.view("hud")["menu"], _db, SandboxSettings.defaults(_db))
	menu.sync(0, 0, false, 12345, "still")
	menu.visible = true
	return menu


func _labels(n: Node, out: Array[Label]) -> void:
	if n is Label:
		out.append(n)
	for c in n.get_children():
		_labels(c, out)


func test_the_wrapped_help_lines_reserve_the_height_of_their_wrapped_text() -> void:
	var menu := _menu()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_gt(menu._help.size(), 0)
	var fs := int(_db.view("hud")["menu"]["seed_font_size"])
	for help in menu._help:
		var one_line := help.get_theme_font("font").get_height(fs)
		assert_gte(help.custom_minimum_size.y, one_line, "at least one line")
		var wrapped := help.get_line_count()
		assert_gte(help.custom_minimum_size.y + 1.0, one_line * float(wrapped) - 1.0, "room for every wrapped line: %s" % help.text)


func test_the_seed_line_sits_below_the_last_help_line_and_everything_fits_the_scroll_content() -> void:
	var menu := _menu()
	await get_tree().process_frame
	await get_tree().process_frame
	var last: Label = menu._help[menu._help.size() - 1]
	var seed_label: Label = menu._seed_label
	assert_gte(seed_label.global_position.y, last.global_position.y + last.size.y - 0.5, "the seed line starts under the last help line")
	for i in range(1, menu._help.size()):
		var prev: Label = menu._help[i - 1]
		assert_gte((menu._help[i] as Label).global_position.y, prev.global_position.y + prev.size.y - 0.5, "help lines do not overlap")
	assert_gte(menu._content.size.y + 0.5, menu._content.get_combined_minimum_size().y, "the content is at least its minimum height")
	assert_gte(seed_label.global_position.y + seed_label.size.y, seed_label.global_position.y, "sane")
	var content_bottom: float = menu._content.global_position.y + menu._content.size.y
	assert_lte(seed_label.global_position.y + seed_label.size.y, content_bottom, "the seed line is inside the scrolled content (reachable by scrolling)")
	var cap := menu.get_viewport_rect().size.y - 2.0 * float(HudFrame.layout()["pause"]["safe_px"])
	assert_lte(menu.size.y, cap + 2.0, "the panel stays inside the safe frame: the rest scrolls")


# --- the Settings page (David 2026-12-06) -------------------------------------------------------------------------------------------

func _page_of(menu: PauseMenu, node: Node) -> String:
	var n := node
	while n != null:
		if n == menu._settings_page:
			return "settings"
		if n == menu._row:
			return "main"
		n = n.get_parent()
	return ""


func test_the_display_toggles_live_on_the_settings_page_and_the_main_page_keeps_the_essentials() -> void:
	var menu := _menu()
	await get_tree().process_frame
	for toggle: Control in [menu._hp_bars, menu._threat, menu._outline, menu._hit_log, menu._leash, menu._hud_theme, menu._hud_width, menu._scheme, menu._camera, menu._reverse]:
		assert_eq(_page_of(menu, toggle), "settings", "%s is on the Settings page" % toggle)
	assert_eq(_page_of(menu, menu._opponent), "main", "the opponent (restarts) stays on the main page")
	var main_texts: Array[String] = []
	for l in menu._row.find_children("*", "Button", true, false):
		main_texts.append((l as Button).text)
	for want in ["Resume", "Restart (R)", "Settings", "Back to start panel", "Quit"]:
		assert_true(main_texts.has(want), "main page button: %s" % want)
	assert_false(menu.is_settings_open(), "the menu opens on the main page")
	assert_true(menu._row.visible and menu._footer.visible)


func test_settings_button_opens_the_page_back_and_closing_the_menu_return_to_the_main_page() -> void:
	var menu := _menu()
	await get_tree().process_frame
	menu.open_settings()
	assert_true(menu.is_settings_open())
	assert_false(menu._row.visible, "the main columns are hidden")
	assert_true(menu._settings_page.visible)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_lte(menu._content.get_combined_minimum_size().y, menu._scroll.size.y + 1.0, "the page fits without scrolling")
	menu.close_settings()
	assert_false(menu.is_settings_open())
	assert_true(menu._row.visible)
	menu.open_settings()
	menu.visible = false   # Resume / Esc closes the whole menu
	await get_tree().process_frame
	assert_false(menu.is_settings_open(), "it opens on the main page next time")


func test_the_settings_button_and_back_button_exist_and_work() -> void:
	var menu := _menu()
	var settings_btn: Button = null
	for b in menu._row.find_children("*", "Button", true, false):
		if (b as Button).text == "Settings":
			settings_btn = b
	assert_not_null(settings_btn)
	settings_btn.pressed.emit()
	assert_true(menu.is_settings_open())
	var back: Button = null
	for b in menu._settings_page.find_children("*", "Button", true, false):
		if (b as Button).text == "Back":
			back = b
	assert_not_null(back)
	back.pressed.emit()
	assert_false(menu.is_settings_open())


func test_the_hit_log_switch_signals_and_syncs_without_a_signal() -> void:
	var menu := _menu()
	var got: Array[bool] = []
	menu.hit_log_changed.connect(func(on: bool) -> void: got.append(on))
	menu._hit_log.button_pressed = true
	assert_eq(got, [true] as Array[bool])
	menu.sync_readability(true, false, false, false)
	assert_false(menu._hit_log.button_pressed)
	assert_eq(got, [true] as Array[bool], "syncing does not emit")

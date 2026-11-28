extends GutTest
## CursorMode: which mouse mode and cursor image the duel uses (B017, Steam Remote Play).

const CFG := {"mode": "custom_visible", "dot_px": 3, "outline_px": 1, "color": [1, 1, 1, 1], "outline_color": [0, 0, 0, 1]}


func test_default_fight_cursor_is_visible() -> void:
	assert_eq(CursorMode.mouse_mode_for(CursorMode.CUSTOM_VISIBLE, true, false), Input.MOUSE_MODE_VISIBLE,
		"Steam must not see a hidden cursor in the fight")
	assert_true(CursorMode.uses_custom_image(CursorMode.CUSTOM_VISIBLE, true, false))


func test_menus_use_the_system_arrow() -> void:
	for m: String in CursorMode.MODES:
		assert_eq(CursorMode.mouse_mode_for(m, false, false), Input.MOUSE_MODE_VISIBLE)
		assert_false(CursorMode.uses_custom_image(m, false, false))


func test_confined_hidden_switch_and_third_person() -> void:
	assert_eq(CursorMode.mouse_mode_for(CursorMode.CONFINED_HIDDEN, true, false), Input.MOUSE_MODE_CONFINED_HIDDEN)
	assert_false(CursorMode.uses_custom_image(CursorMode.CONFINED_HIDDEN, true, false))
	for m: String in CursorMode.MODES:
		assert_eq(CursorMode.mouse_mode_for(m, true, true), Input.MOUSE_MODE_CAPTURED)
		assert_false(CursorMode.uses_custom_image(m, true, true))


func test_unknown_mode_falls_back() -> void:
	assert_eq(CursorMode.mode_of({"mode": "nope"}), CursorMode.CUSTOM_VISIBLE)
	assert_eq(CursorMode.mode_of({}), CursorMode.CUSTOM_VISIBLE)
	assert_eq(CursorMode.mode_of({"mode": "confined_hidden"}), CursorMode.CONFINED_HIDDEN)


func test_dot_image_is_centred_and_opaque_in_the_middle() -> void:
	var img := CursorMode.make_image(CFG)
	assert_eq(img.get_width(), img.get_height())
	var h := CursorMode.hotspot_of(img)
	assert_eq(h, Vector2(img.get_width(), img.get_height()) * 0.5)
	assert_eq(img.get_pixel(int(h.x), int(h.y)), Color(1, 1, 1, 1), "dot colour in the centre")
	assert_eq(img.get_pixel(0, 0).a, 0.0, "transparent corner")


func test_shipped_data_uses_a_known_mode() -> void:
	var db := DataDB.new()
	assert_true(db.load_dir("res://data").is_empty())
	var cur: Dictionary = db.view("hud")["cursor"]
	assert_true(str(cur["mode"]) in CursorMode.MODES)
	assert_gt(CursorMode.make_image(cur).get_width(), 2)

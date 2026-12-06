extends GutTest
## The whole-pixel rules of the HUD ("UI pixel rules"): the snapping helpers, the dash row and the bracket corners drawn from code, the
## Balkenkreuz geometry, the pause menu's band and its wrap-safe key help, the badge shapes. Pure functions at the three scales
## (1, 4/3 at 2560x1440 and 3440x1440).

const SCALES: Array[float] = [1.0, 4.0 / 3.0, 2.0]

var _layout: Dictionary


func before_all() -> void:
	_layout = HudFrame.layout()


func test_snap_puts_a_value_on_a_whole_screen_pixel() -> void:
	for s in SCALES:
		for v in [0.0, 13.4, 36.0, 100.7, 1919.9]:
			var px := UiPixels.snap(v, s) * s
			assert_almost_eq(px, roundf(px), 1e-3, "%s at %s" % [v, s])
	assert_almost_eq(UiPixels.snap(36.0, 4.0 / 3.0), 36.0, 1e-4, "a multiple of 3 stays")
	var r := UiPixels.snap_rect(Rect2(10.3, 20.6, 33.1, 17.2), 4.0 / 3.0)
	for v in [r.position.x, r.position.y, r.end.x, r.end.y]:
		assert_almost_eq(v * 4.0 / 3.0, roundf(v * 4.0 / 3.0), 1e-3)


func test_odd_gives_the_nearest_odd_whole_pixel_count() -> void:
	assert_eq(UiPixels.odd(36.0), 37)
	assert_eq(UiPixels.odd(48.0), 49)
	assert_eq(UiPixels.odd(37.0), 37)
	assert_eq(UiPixels.odd(35.6), 35, "an even 36 below the value rounds down")
	assert_eq(UiPixels.odd(0.2), 1)
	for s in SCALES:
		var r := UiPixels.odd_square(Rect2(100.4, 200.2, 18.0, 20.0), s)
		var n := roundi(r.size.x * s)
		assert_eq(n % 2, 1, "an odd square at %s" % s)
		assert_almost_eq(r.size.x, r.size.y, 1e-6)
		assert_almost_eq(r.position.x * s, roundf(r.position.x * s), 1e-3, "on a whole pixel")


func test_stroke_is_a_whole_number_of_pixels_and_at_least_one() -> void:
	for s in SCALES:
		for u in [0.4, 1.0, 1.5, 2.0, 3.0]:
			var px := UiPixels.stroke(u, s) * s
			assert_almost_eq(px, roundf(px), 1e-3)
			assert_gte(px, 1.0 - 1e-3)


func test_cap_baseline_centres_the_cap_height_with_equal_margins() -> void:
	for s in SCALES:
		for size in [11.0, 13.0, 25.0, 27.0]:
			var base := UiPixels.cap_baseline(100.0, 0.81, size, s)
			var cap_px := roundf(0.81 * size * s)
			var top_px := base * s - cap_px
			assert_almost_eq(base * s, roundf(base * s), 1e-3, "the baseline is on a whole pixel")
			var above := 100.0 * s - top_px
			var below := base * s - 100.0 * s
			assert_lte(absf(above - below), 1.0 + 1e-3, "%s px at %s: equal margins within a pixel" % [size, s])


func test_the_dash_row_has_whole_dashes_an_even_pitch_and_equal_margins() -> void:
	for width in range(120, 3000, 7):
		var segs := PanelDecor.dash_layout(width, 16, 59, 8)
		assert_gt(segs.size(), 0)
		var mid := segs.size() / 2
		for i in segs.size():
			assert_true(segs[i].y == 59 or (segs.size() % 2 == 1 and i == mid and segs[i].y == 60), "no stub: dash %d of %d px wide at width %d" % [i, segs.size(), width])
			if i > 0:
				var gap: int = segs[i].x - (segs[i - 1].x + segs[i - 1].y)
				assert_true(gap == 8 or (segs.size() % 2 == 0 and i == mid and gap == 9), "the gap %d is the pitch's" % gap)
		var left: int = segs[0].x
		var right: int = width - (segs[-1].x + segs[-1].y)
		assert_eq(left, right, "the same inset at both ends (width %d)" % width)
		assert_gte(left, 16)
	assert_eq(PanelDecor.dash_layout(30, 16, 59, 8).size(), 0, "too narrow for a single dash")


func test_the_dash_count_is_floored() -> void:
	# 16 + 16 inset: 1000 - 32 = 968 = 14 pitches of 67 less one gap: 14 dashes fit (14 x 59 + 13 x 8 = 930), a 15th does not (997 - 8 > 968)
	assert_eq(PanelDecor.dash_layout(1000, 16, 59, 8).size(), 14)


func test_bracket_corners_are_symmetric_and_inside_the_panel() -> void:
	var rects := PanelDecor.bracket_rects(200, 100, 5, 11, 2)
	assert_eq(rects.size(), 8)
	var panel := Rect2i(0, 0, 200, 100)
	for r in rects:
		assert_true(panel.encloses(r))
	assert_eq(rects[0], Rect2i(5, 5, 11, 2), "top-left horizontal arm")
	assert_eq(rects[1], Rect2i(5, 5, 2, 11), "top-left vertical arm")
	assert_eq(rects[2], Rect2i(200 - 5 - 11, 5, 11, 2), "top-right mirrors it")
	assert_eq(rects[3], Rect2i(200 - 5 - 2, 5, 2, 11))
	assert_eq(rects[4], Rect2i(5, 100 - 5 - 2, 11, 2), "bottom-left")
	assert_eq(rects[7], Rect2i(200 - 5 - 2, 100 - 5 - 11, 2, 11), "bottom-right")


func test_the_balkenkreuz_is_exactly_symmetric_on_odd_sizes_with_open_arm_ends() -> void:
	var art: Dictionary = _layout["cluster"]["emblem_art"]
	for n in [25, 37, 49, 61]:
		var g := TankCluster.cross_geometry(n, art)
		assert_eq(int(g["arm"]) % 2, 1, "n=%d: odd arm length (a middle pixel)" % n)
		assert_eq(int(g["bar"]) % 2, 1, "n=%d: odd outer width" % n)
		assert_eq(int(g["inner_bar"]) % 2, 1, "n=%d: odd black width, so it sits on the middle pixel" % n)
		assert_gte(int(g["inner_bar"]), 1)
		var room: int = n - 2 * (int(g["inset"]) + int(g["rim"]))
		assert_lte(int(g["arm"]), room, "n=%d: the cross fits inside the keyline" % n)
		assert_gt(room - int(g["arm"]), -1)
		assert_gte(int(g["edge"]), 1, "a white outline bar on both sides of the black")
		assert_eq(int(g["bar"]) - 2 * int(g["edge"]), int(g["inner_bar"]), "equal white edges each side")
		assert_lte(absf(float(g["bar"]) - float(g["arm"]) * 7.0 / 15.0), 1.5, "n=%d: the arm is 7 of 15 cells wide, like the tank texture" % n)
		assert_lte(absf(float(g["edge"]) - float(g["arm"]) / 15.0), 1.0, "n=%d: the white border is one cell" % n)


## Rasterises the German emblem like [method TankCluster._draw_emblem] does (rectangles on an n x n plate) and checks the open ends: the black runs to the
## last column / row of every arm, the white only along the arm sides, and the picture is mirror-exact.
func test_the_balkenkreuz_arm_ends_are_black_between_white_side_bars_and_mirror_exact() -> void:
	var art: Dictionary = _layout["cluster"]["emblem_art"]
	for n in [37, 49]:
		var g := TankCluster.cross_geometry(n, art)
		var arm: int = g["arm"]
		var bar: int = g["bar"]
		var inner: int = g["inner_bar"]
		var m: int = n / 2
		var img: Array[int] = []
		img.resize(n * n)   # 0 = plate black, 1 = white
		img.fill(0)
		var white := func(x0: int, y0: int, w: int, h: int, v: int) -> void:
			for y in range(y0, y0 + h):
				for x in range(x0, x0 + w):
					img[y * n + x] = v
		white.call(m - arm / 2, m - bar / 2, arm, bar, 1)
		white.call(m - bar / 2, m - arm / 2, bar, arm, 1)
		white.call(m - arm / 2, m - inner / 2, arm, inner, 0)
		white.call(m - inner / 2, m - arm / 2, inner, arm, 0)
		var x_end: int = m + arm / 2   # the last column of the right arm
		assert_eq(int(img[m * n + x_end]), 0, "n=%d: the black reaches the arm's last column" % n)
		assert_eq(int(img[(m - bar / 2) * n + x_end]), 1, "n=%d: the white side bar runs to the end too" % n)
		assert_eq(int(img[(m + bar / 2) * n + x_end]), 1)
		assert_eq(int(img[m * n + x_end + 1]), 0, "n=%d: nothing past the arm end" % n)
		for y in n:
			for x in n:
				assert_eq(int(img[y * n + x]), int(img[y * n + (n - 1 - x)]), "mirror left-right at %d,%d" % [x, y])
				assert_eq(int(img[y * n + x]), int(img[(n - 1 - y) * n + x]), "mirror up-down at %d,%d" % [x, y])
		gut.p("balkenkreuz n=%d: arm %d, outer %d, black %d, edge %d" % [n, arm, bar, inner, int(g["edge"])])


func test_the_emblem_plate_is_an_odd_square_on_whole_pixels_at_every_scale() -> void:
	var lay := TankCluster.compute_layout(_layout["cluster"], Rect2(0, 0, 1920, 1080), 24.0, 4, true, true)
	var em: Rect2 = lay["emblem"]
	assert_almost_eq(em.size.x, em.size.y, 1e-6, "a square plate in the layout")
	for s in SCALES:
		var n := UiPixels.odd(em.size.x * s)
		assert_eq(n % 2, 1, "odd at %s" % s)
		assert_lte(absf(float(n) - em.size.x * s), 1.0, "and close to the layout size")


func test_key_help_wraps_only_at_the_separators() -> void:
	var line := "Keys:  Alt stats  |  B shop (at your HQ)  |  Q / E abilities"
	var kept := PauseMenu.keep_items_whole(line)
	var parts := kept.split("  |  ")
	assert_eq(parts.size(), 3)
	for p in parts:
		assert_false(p.contains(" "), "no breakable space inside '%s'" % p)
	assert_true(kept.contains("Q\u00a0/\u00a0E"), "the slash group stays together")


func test_the_pause_panel_sits_in_the_band_clear_of_the_top_strip_and_the_cluster() -> void:
	var layer := CanvasLayer.new()
	add_child_autofree(layer)
	var menu := PauseMenu.new()
	layer.add_child(menu)
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	menu.setup(db.view("hud")["menu"])
	menu.visible = true
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var safe: Dictionary = _layout["pause"]
	var vp := menu.get_viewport_rect().size
	assert_gte(menu.position.y, float(safe["safe_px"]) - 1.0)
	assert_lte(menu.position.y + menu.size.y, vp.y - float(safe["safe_bottom_px"]) + 1.0, "the panel ends above the tank cluster")
	assert_almost_eq(menu.position.x * UiPixels.scale_of(menu), roundf(menu.position.x * UiPixels.scale_of(menu)), 1e-3, "on a whole pixel")


func test_the_theme_decor_blocks_exist_where_the_texture_lost_them() -> void:
	var skin := HudSkin.new()
	skin.load_data(HudSkin.read_data())
	skin.force_theme("faction_german")
	assert_false(skin.decor_block("dashes").is_empty())
	assert_eq(str(skin.decor("badge")), "square")
	skin.force_theme("faction_allied")
	assert_false(skin.decor_block("brackets").is_empty())
	assert_eq(str(skin.decor("badge")), "round")
	skin.force_theme("map_table")
	assert_true(skin.decor_block("dashes").is_empty())
	assert_eq(str(skin.decor("badge")), "texture")
	assert_gt(skin.cap_ratio("numbers"), 0.5)


func _pause_in_1080p(theme_id: String, settings_page: bool = false) -> Array:
	var sv := SubViewport.new()
	sv.size = Vector2i(1920, 1080)
	add_child_autofree(sv)
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	var skin := HudSkin.shared()
	var old_choice := skin.choice
	var old_side := skin.side
	skin.force_theme(theme_id)
	var layer := CanvasLayer.new()
	sv.add_child(layer)
	var menu := PauseMenu.new()
	layer.add_child(menu)
	menu.setup(db.view("hud")["menu"], db, SandboxSettings.defaults(db))
	menu.visible = true
	if settings_page:
		menu.open_settings()
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var need := menu._content.get_combined_minimum_size()
	var shown := menu._scroll.size
	skin.set_choice(old_choice)
	skin.set_side(old_side)
	return [need, shown, menu.position, menu.size]


func test_the_full_pause_menu_fits_its_band_at_1080p_without_scrolling_in_both_skins() -> void:
	var safe: Dictionary = _layout["pause"]
	for theme_id in ["faction_german", "faction_allied", "map_table"]:
		var r: Array = await _pause_in_1080p(theme_id)
		var need: Vector2 = r[0]
		var pos: Vector2 = r[2]
		var size: Vector2 = r[3]
		assert_lte(need.y, (r[1] as Vector2).y + 1.0, "%s: the content (%d px) fits the scroll area (%d px): nothing is cut" % [theme_id, need.y, (r[1] as Vector2).y])
		assert_gte(pos.y, float(safe["safe_px"]) - 1.0, theme_id)
		assert_lte(pos.y + size.y, 1080.0 - float(safe["safe_bottom_px"]) + 1.0, "%s: above the cluster" % theme_id)


func test_the_settings_page_fits_its_band_at_1080p_without_scrolling_in_both_skins() -> void:
	var safe: Dictionary = _layout["pause"]
	for theme_id in ["faction_german", "faction_allied", "map_table"]:
		var r: Array = await _pause_in_1080p(theme_id, true)
		var need: Vector2 = r[0]
		var pos: Vector2 = r[2]
		var size: Vector2 = r[3]
		assert_lte(need.y, (r[1] as Vector2).y + 1.0, "%s: the Settings content (%d px) fits the scroll area (%d px): nothing is cut" % [theme_id, need.y, (r[1] as Vector2).y])
		assert_gte(pos.y, float(safe["safe_px"]) - 1.0, theme_id)
		assert_lte(pos.y + size.y, 1080.0 - float(safe["safe_bottom_px"]) + 1.0, "%s: above the cluster" % theme_id)


func test_the_dial_is_centred_vertically_in_the_strip() -> void:
	var lay := TopStrip.compute_layout(_layout["strip"], Rect2(0, 0, 1920, 1080), 24.0, true)
	var panel: Rect2 = lay["panel"]
	var dial: Rect2 = lay["dial"]
	assert_almost_eq(dial.position.y - panel.position.y, panel.end.y - dial.end.y, 0.01, "the same margin above and below")


func test_the_icon_centre_corrections_cover_the_asymmetric_shapes() -> void:
	var dy: Dictionary = _layout["cluster"]["ability"]["glyph_dy"]
	for shape in ["chevron", "back", "cloud", "shield"]:
		assert_true(dy.has(shape), shape)
	assert_gt(float(dy["chevron"]), 0.0, "the chevron pair's extent lies below its draw point")


func test_the_crew_line_keeps_its_xp_in_the_faction_skins() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	var s := MatchSetup.new()
	s.map_id = "lanes_01"
	s.start = "hq"
	s.match_rules = true
	s.add_seat(0, "stuart")
	s.add_seat(1, "pz2")
	var m := Match.new(db, s, 1)
	for theme_id in ["faction_german", "faction_allied", "map_table"]:
		var skin := HudSkin.new()
		skin.load_data(HudSkin.read_data())
		skin.force_theme(theme_id)
		var c := TankCluster.new()
		c.setup(db.view("hud"), {"Q": "Q", "E": "E"}, ["1", "2", "3", "4"], _layout, skin)
		c.bind(m, 0)
		assert_true(c._crew_text.contains("XP"), "%s: '%s' shows the XP" % [theme_id, c._crew_text])
		assert_gt(c.text_w("label", c._crew_text, int(_layout["cluster"]["label_size"])), 0.0)
		assert_lte(c.text_w("label", c._crew_text, int(_layout["cluster"]["label_size"])), (c._lay["crew"] as Rect2).size.x + 0.5, theme_id)
		c.free()

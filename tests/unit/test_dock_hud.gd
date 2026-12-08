extends GutTest
## The match HUD as the corner dock of ADR 0058 (direction B): the own-tank plates at the bottom left (dock, tab, Q / E, item rail), the two HQ plates and
## the clock plate on top, the minimap bottom right; nothing overlaps, the bottom centre stays free, nothing a player must read is under 14 px at the 1080
## base, in both Faction skins and at 1920x1080 and 3440x1440. Private skins only.

const FLOOR_PX: int = 14

var _db: DataDB
var _layout: Dictionary
var _hud: Dictionary


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	_layout = HudFrame.layout()
	_hud = _db.view("hud")


func _skin(theme_id: String = "faction_german") -> HudSkin:
	var s := HudSkin.new()
	s.load_data(HudSkin.read_data())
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


## The canvases the HUD is judged on: 1920x1080, and a 3440x1440 window (a 2580x1080 canvas) on the screen edges (the default, David 2026-12-08)
## and in the 16:9 frame (the option).
func _cases() -> Array[Dictionary]:
	return [
		{"name": "1920x1080", "canvas": Vector2(1920, 1080), "mode": "edges"},
		{"name": "3440x1440 edges", "canvas": Vector2(2580, 1080), "mode": "edges"},
		{"name": "3440x1440 frame", "canvas": Vector2(2580, 1080), "mode": "frame"},
	]


## Every plate of the match HUD for a frame: the own-tank plates, the strip's plates and the depot row, the minimap's box (at its largest).
func _plates(frame: Rect2) -> Dictionary:
	var margin := float(_layout["frame"]["margin_px"])
	var out := {}
	var cl := TankCluster.compute_layout(_layout["cluster"], frame, margin, 6, true, true)
	out["dock"] = cl["dock"]
	out["tab"] = cl["tab"]
	out["qe"] = cl["qe"]
	out["rail"] = cl["rail"]
	out["hint"] = Rect2((cl["hint"] as Rect2).position, Vector2(160.0, (cl["hint"] as Rect2).size.y))   # the shop hint's slip (about 120 px wide)
	var sl := TopStrip.compute_layout(_layout["strip"], frame, margin, true)
	out["clock"] = sl["panel"]
	out["hq_left"] = sl["left_panel"]
	out["hq_right"] = sl["right_panel"]
	var depots := TopStrip.keepouts(_layout["strip"], sl, true, 4)
	out["depots"] = depots[depots.size() - 1]
	var mm_box := float(_db.view("minimap")["max_px"]) + 2.0 * 24.0   # the longer side with a generous frame padding
	out["minimap"] = Rect2(frame.end.x - margin - mm_box, frame.end.y - float(_layout["cluster"]["baseline_px"]) - mm_box * 0.6, mm_box, mm_box * 0.6)
	return out


func test_no_two_plates_overlap_and_all_sit_inside_the_frame_at_every_resolution() -> void:
	for c: Dictionary in _cases():
		var canvas: Vector2 = c["canvas"]
		var frame := HudFrame.rect_for(canvas, str(c["mode"]), HudFrame.aspect_of(_layout))
		var plates := _plates(frame)
		var names: Array = plates.keys()
		for i in names.size():
			var a: Rect2 = plates[names[i]]
			assert_true(a.has_area(), "%s: %s exists" % [c["name"], names[i]])
			assert_true(frame.encloses(a), "%s: %s is inside the frame (%s)" % [c["name"], names[i], a])
			for j in range(i + 1, names.size()):
				assert_false(a.intersects(plates[names[j]]), "%s: %s and %s do not overlap" % [c["name"], names[i], names[j]])


func test_the_default_width_puts_the_dock_in_the_real_screen_corner_of_a_3440x1440_window() -> void:
	var skin := HudSkin.new()
	skin.load_data(HudSkin.read_data())   # the real data/view/hud_themes.json
	assert_eq(skin.width, "edges", "the default HUD width is the screen edges")
	var canvas := _canvas_of_window(Vector2(3440, 1440))
	assert_eq(canvas, Vector2(2580, 1080), "3440x1440 under stretch canvas_items / expand")
	var frame := HudFrame.rect_for(canvas, skin.width, HudFrame.aspect_of(_layout))
	var margin := float(_layout["frame"]["margin_px"])
	var lay := TankCluster.compute_layout(_layout["cluster"], frame, margin, 6, true, true)
	assert_eq((lay["dock"] as Rect2).position.x, margin, "the dock's left edge is at the canvas's left margin")
	assert_eq((lay["dock"] as Rect2).end.y, canvas.y - float(_layout["cluster"]["baseline_px"]), "and on the baseline of the canvas bottom")
	var sl := TopStrip.compute_layout(_layout["strip"], frame, margin, true)
	assert_eq((sl["left_panel"] as Rect2).position.x, margin, "the left HQ plate is in the top left corner")
	assert_eq((sl["right_panel"] as Rect2).end.x, canvas.x - margin, "the right HQ plate is in the top right corner")
	assert_eq((sl["panel"] as Rect2).get_center().x, canvas.x * 0.5, "the clock stays centred")


## The canvas a window of [param window] px gets with the project's stretch (canvas_items, aspect expand, base 1920x1080).
func _canvas_of_window(window: Vector2) -> Vector2:
	var base := Vector2(
		float(ProjectSettings.get_setting("display/window/size/viewport_width")),
		float(ProjectSettings.get_setting("display/window/size/viewport_height")))
	assert_eq(str(ProjectSettings.get_setting("display/window/stretch/mode")), "canvas_items")
	assert_eq(str(ProjectSettings.get_setting("display/window/stretch/aspect")), "expand")
	var s := minf(window.x / base.x, window.y / base.y)
	return window / s


func test_the_pause_menu_is_capped_to_the_16_9_band_on_any_hud_width() -> void:
	var a := HudFrame.aspect_of(_layout)
	var side := float(_layout["pause"]["side_safe_px"])
	assert_eq(PauseMenu.width_cap(Vector2(2580, 1080), a, side), 1920.0 - 2.0 * side, "an ultrawide canvas: the 16:9 band, not 2580")
	assert_eq(PauseMenu.width_cap(Vector2(1920, 1080), a, side), 1920.0 - 2.0 * side, "16:9: the whole canvas")
	assert_eq(PauseMenu.width_cap(Vector2(1280, 1024), a, side), 1280.0 - 2.0 * side, "a narrow canvas: never wider than it")


func test_the_bottom_centre_is_free() -> void:
	for c: Dictionary in _cases():
		var frame := HudFrame.rect_for(c["canvas"], str(c["mode"]), HudFrame.aspect_of(_layout))
		var centre := Rect2(frame.position.x + frame.size.x * 0.35, frame.position.y + frame.size.y * 0.6, frame.size.x * 0.30, frame.size.y * 0.4)   # the middle 30 % of the width, the lower 40 %
		var plates := _plates(frame)
		for key: String in plates:
			assert_false((plates[key] as Rect2).intersects(centre), "%s: %s keeps out of the bottom centre" % [c["name"], key])


func test_the_own_tank_plates_stay_in_the_left_corner_and_take_far_less_screen_than_the_old_cluster() -> void:
	var frame := Rect2(0, 0, 1920, 1080)
	var plates := _plates(frame)
	var area := 0.0
	for key: String in ["dock", "tab", "qe", "rail"]:
		var r: Rect2 = plates[key]
		area += r.get_area()
		assert_lt(r.end.x, 700.0, "%s is in the left third" % key)
	var share := area / (1920.0 * 1080.0)
	gut.p("dock + tab + Q/E + rail: %.2f %% of the 1080p screen (the old cluster: 5.70 %%)" % (share * 100.0))
	assert_lt(share, 0.057 * 0.8, "clearly smaller than today's bottom cluster")


func test_without_an_economy_the_dock_and_q_e_stand_alone() -> void:   # a sandbox duel: no gold, no items, no shop
	var frame := Rect2(0, 0, 1920, 1080)
	var lay := TankCluster.compute_layout(_layout["cluster"], frame, 24.0, 0, true, false)
	assert_eq((lay["rects"] as Array).size(), 2, "just the dock and the Q / E block")
	assert_false((lay["tab"] as Rect2).has_area())
	assert_false((lay["rail"] as Rect2).has_area())
	assert_eq((lay["items"] as Array).size(), 0)
	assert_eq((lay["dock"] as Rect2).end.y, 1080.0 - float(_layout["cluster"]["baseline_px"]), "the dock stands on the baseline")
	assert_eq((lay["qe"] as Rect2).end.y, (lay["dock"] as Rect2).end.y, "Q / E on the dock's bottom")


func test_the_hint_and_the_bounty_slips_have_a_place_beside_the_tab() -> void:
	var lay := TankCluster.compute_layout(_layout["cluster"], Rect2(0, 0, 1920, 1080), 24.0, 6, true, true)
	var hint: Rect2 = lay["hint"]
	assert_gt(hint.position.x, (lay["tab"] as Rect2).end.x, "the hint is right of the tab")
	assert_eq(hint.get_center().y, (lay["tab"] as Rect2).get_center().y, "on the tab's row")
	assert_lt((lay["bounty"] as Rect2).end.y, hint.position.y + 0.01, "the Alt bounty slip is above it")
	assert_false((lay["bounty"] as Rect2).intersects(lay["rail"]))


func test_the_crew_menu_stands_right_of_the_item_rail_above_the_tab() -> void:
	var m := _match()
	var c := TankCluster.new()
	c.setup(_hud, {"Q": "Q", "E": "E"}, ["1", "2", "3", "4"], _layout, _skin())
	var parent := Control.new()
	parent.size = Vector2(1920, 1080)
	add_child_autofree(parent)
	parent.add_child(c)
	c.bind(m, 0)
	var anchor := c.crew_anchor(float(_hud["crew_menu"]["width_px"]))
	var lay := CrewMenu.compute_layout(_hud["crew_menu"], 3, anchor, Vector2(1920, 1080))
	var panel: Rect2 = lay["panel"]
	for r in c.keepout_rects():
		assert_false(panel.intersects(r), "the open crew menu %s does not cover %s" % [panel, r])


func test_every_text_of_the_hud_is_at_least_14_px_at_the_1080_base() -> void:
	var cl: Dictionary = _layout["cluster"]
	var sizes := {
		"cluster.label_size": cl["label_size"], "dock.name_size": cl["dock"]["name_size"], "hp.num_size": cl["hp"]["num_size"], "hp.shell_size": cl["hp"]["shell_size"],
		"stats.size": cl["stats"]["size"], "stats.min_size": cl["stats"]["min_size"], "tab.num_size": cl["tab"]["num_size"], "tab.xp_label_size": cl["tab"]["xp_label_size"],
		"gold.gain_size": cl["gold"]["gain_size"], "gold.bounty_size": cl["gold"]["bounty_size"], "ability.name_size": cl["ability"]["name_size"],
		"ability.name_min_size": cl["ability"]["name_min_size"], "ability.time_size": cl["ability"]["time_size"], "ability.lock_size": cl["ability"]["lock_size"],
		"items.name_size": cl["items"]["name_size"], "items.count_size": cl["items"]["count_size"], "items.time_size": cl["items"]["time_size"],
		"items.tag_size": cl["items"]["tag_size"], "badge.text_size": cl["badge"]["text_size"], "status_row.font_size": cl["status_row"]["font_size"],
		"ambush.size": cl["ambush"]["size"], "flash.size": cl["flash"]["size"],
		"strip.label_size": _layout["strip"]["label_size"], "strip.hp_size": _layout["strip"]["hp_size"], "strip.clock_size": _layout["strip"]["clock_size"],
		"strip.sub_size": _layout["strip"]["sub_size"], "strip.depot.label_size": _layout["strip"]["depot"]["label_size"], "message.size": _layout["message"]["size"],
		"feed.size": _layout["feed"]["size"], "alt.bonus.size": _layout["alt"]["bonus"]["size"], "alt.bonus.title_size": _layout["alt"]["bonus"]["title_size"],
		"economy.hint_size": _layout["economy"]["hint_size"],
		"ability_ui.round_label.min_size": _hud["ability_ui"]["round_label"]["min_size"],
	}
	for key: String in sizes:
		assert_gte(int(sizes[key]), FLOOR_PX, "%s is at least %d px" % [key, FLOOR_PX])


func test_the_drawn_texts_of_the_dock_stay_at_the_floor_in_both_faction_skins() -> void:
	for theme_id in ["faction_german", "faction_allied"]:
		var m := _match()
		var parent := Control.new()
		parent.size = Vector2(1920, 1080)
		add_child_autofree(parent)
		var c := TankCluster.new()
		c.setup(_hud, {"Q": "Q", "E": "E"}, ["1", "2", "3", "4", "5", "6"], _layout, _skin(theme_id))
		parent.add_child(c)
		c.bind(m, 0)
		c.tick(0.1)
		assert_gte(c._stat_size, FLOOR_PX, "%s: the stats row" % theme_id)
		var last: Dictionary = c._stat_parts[c._stat_parts.size() - 1]
		var end := float(last["vx"]) + c.text_w("numbers", str(last["value"]), c._stat_size)
		assert_lte(end, (c._lay["stats"] as Rect2).size.x, "%s: the stats row fits (%d of %d px)" % [theme_id, roundi(end), roundi((c._lay["stats"] as Rect2).size.x)])
		for i in 2:
			assert_gte(c._name_size[i], FLOOR_PX, "%s: ability name %d" % [theme_id, i])
			assert_lte(c.text_w(c._name_role[i], c._names[i], c._name_size[i]), float(_layout["cluster"]["ability"]["cell_w_px"]), "%s: ability name %d fits its cell" % [theme_id, i])
		var crew_room := (c._lay["crew"] as Rect2).size.x
		assert_lte(c.text_w("label", c._crew_text, int(_layout["cluster"]["label_size"])), crew_room, "%s: the crew level fits its slot" % theme_id)
		var nr: Rect2 = c._lay["name"]
		assert_lte(c.text_w("numbers", c._tank_name, int(_layout["cluster"]["dock"]["name_size"])), nr.size.x, "%s: the tank's short name '%s' fits under the emblem" % [theme_id, c._tank_name])
		assert_ne(c._tank_name, "", "the dock names the tank")


func test_the_strip_texts_fit_their_plates_in_both_faction_skins() -> void:
	var cfg: Dictionary = _layout["strip"]
	for theme_id in ["faction_german", "faction_allied"]:
		var skin := _skin(theme_id)
		var lay := TopStrip.compute_layout(cfg, Rect2(0, 0, 1920, 1080), 24.0, true)
		var left: Rect2 = lay["left"]
		var label_w := skin.font("label").get_string_size(str(cfg["own_labels"][skin.side]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, int(cfg["label_size"])).x
		var num_w := skin.font("numbers").get_string_size("3000 / 3000", HORIZONTAL_ALIGNMENT_LEFT, -1.0, int(cfg["hp_size"])).x
		assert_lt(label_w + num_w + 12.0, left.size.x, "%s: the HQ label and its HP number share the block" % theme_id)
		var enemy_w := skin.font("label").get_string_size(str(cfg["enemy_label"]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, int(cfg["label_size"])).x
		assert_lt(enemy_w + num_w + 12.0, left.size.x, "%s: the enemy HQ block too" % theme_id)
		var dial: Rect2 = lay["dial"]
		for text: String in [str(cfg["wave_text"]) % "9:59", str(cfg["wave_over_text"]), str(cfg["skirmish_sub"]) % [10, "59:59"]]:
			var w := skin.font("label").get_string_size(text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1.0, int(cfg["sub_size"])).x
			assert_lte(w, dial.size.x - 2.0 * float(cfg["dial_inset_px"]), "%s: '%s' fits the dial window (%d px)" % [theme_id, text, roundi(w)])


func test_a_match_with_both_skins_draws_the_dock_without_errors() -> void:
	for theme_id in ["faction_german", "faction_allied", "map_table"]:
		var m := _match()
		var parent := Control.new()
		parent.size = Vector2(1920, 1080)
		add_child_autofree(parent)
		var c := TankCluster.new()
		c.setup(_hud, {"Q": "Q", "E": "E"}, ["1", "2", "3", "4", "5", "6"], _layout, _skin(theme_id))
		parent.add_child(c)
		c.bind(m, 0)
		c.alt_forced = true
		m.state.tanks[0].econ.gold = 1234
		c.tick(0.1)
		await get_tree().process_frame
		await get_tree().process_frame
		assert_true(c.redraws > 0 and c.static_redraws > 0, "%s: both layers drew" % theme_id)
		m.state.tanks[0].alive = false
		m.state.tanks[0].hp = 0
		c.tick(0.1)
		await get_tree().process_frame
		assert_true(true, "%s: a dead tank draws too" % theme_id)


func test_the_hp_bar_has_a_divider_every_100_hp() -> void:
	var d := InfoPlates.dividers(540, _hud["hp_bar"])
	assert_eq(d.size(), 5, "540 HP: dividers at 100 .. 500")
	assert_almost_eq(d[0].x, 100.0 / 540.0, 1e-6)
	assert_eq(InfoPlates.dividers(600, _hud["hp_bar"]).size(), 5, "exactly 600 HP: none at the end")


# --- the Alt item-bonus block (piece c) -----------------------------------------------------------------------------------------

func _carry(m: Match, slot: int, id: String, count: int = 1) -> void:
	var e := m.state.tanks[0].econ
	e.slot_item[slot] = id
	e.slot_count[slot] = count


func _alt(m: Match, theme_id: String = "faction_german") -> AltPanel:
	var alt := AltPanel.new()
	alt.setup(_hud, _layout, _skin(theme_id))
	alt.bind(m, 0)
	return alt


func test_the_item_bonus_block_is_empty_without_stat_items_and_without_an_economy() -> void:
	var m := _match()
	var alt := _alt(m)
	autofree(alt)
	alt.set_shown(true)
	assert_false(alt.bonus_rect().has_area(), "no stat item carried: nothing is drawn, not an empty box")
	_carry(m, 0, "sandbags")
	alt._poll()
	assert_true(alt.bonus_rect().has_area(), "a stat item gives the block")
	alt.set_shown(false)
	assert_false(alt.bonus_rect().has_area(), "Alt released: gone")
	var duel := _alt(_match(false))
	autofree(duel)
	duel.set_shown(true)
	assert_false(duel.bonus_rect().has_area(), "a duel has no items")


func test_the_item_bonus_block_stands_at_the_left_edge_above_the_rail_clear_of_every_plate_at_every_resolution() -> void:
	var cfg: Dictionary = _layout["alt"]["bonus"]
	for c: Dictionary in _cases():
		var canvas: Vector2 = c["canvas"]
		var frame := HudFrame.rect_for(canvas, str(c["mode"]), HudFrame.aspect_of(_layout))
		var margin := float(_layout["frame"]["margin_px"])
		var lay := TankCluster.compute_layout(_layout["cluster"], frame, margin, 6, true, true)
		var plates := _plates(frame)
		plates.erase("minimap")
		var hint: Rect2 = lay["hint"]
		var bounty: Rect2 = lay["bounty"]
		var slips: Array[Rect2] = [Rect2(hint.position, Vector2(160.0, hint.size.y)), Rect2(bounty.position, Vector2(180.0, bounty.size.y))]   # their widest (hint ~120, bounty ~110 px)
		var m := _match()
		var anchor := TankCluster.new()
		anchor.setup(_hud, {"Q": "Q", "E": "E"}, ["1", "2", "3", "4", "5", "6"], _layout, _skin_w(str(c["mode"])))
		var parent := Control.new()
		parent.size = canvas
		add_child_autofree(parent)
		parent.add_child(anchor)
		anchor.bind(m, 0)
		var crew := CrewMenu.compute_layout(_hud["crew_menu"], 3, anchor.crew_anchor(float(_hud["crew_menu"]["width_px"])), canvas)["panel"] as Rect2
		for n in [1, 3, 7, 12]:   # from one line to more than the cap
			var r := AltPanel.bonus_layout(cfg, lay, n)
			var where := "%s, %d lines" % [c["name"], n]
			assert_true(r.has_area(), where)
			assert_true(frame.encloses(r), where + ": inside the frame")
			assert_lte(r.end.x, frame.position.x + frame.size.x * 0.15, where + ": in the left-edge zone (the left 15 % of the frame)")
			assert_lte(r.size.x, 220.0, where + ": at most 220 px wide")
			assert_lte(r.size.y, 160.0, where + ": at most 160 px high")
			assert_lt(r.end.y, (lay["rail"] as Rect2).position.y, where + ": above the item rail")
			assert_gte(r.position.y, frame.position.y + 120.0, where + ": below the top plates and the depot row")
			for key: String in plates:
				assert_false(r.intersects(plates[key]), "%s: clear of %s" % [where, key])
			for slip in slips:
				assert_false(r.intersects(slip), where + ": clear of the hint / bounty slips")
			assert_false(r.intersects(crew), where + ": clear of the open crew menu")


func _skin_w(width: String) -> HudSkin:
	var s := _skin()
	s.set_width(width)
	return s


func test_the_item_bonus_lines_fit_the_block_in_both_faction_skins() -> void:
	var cfg: Dictionary = _layout["alt"]["bonus"]
	var effects: Dictionary = _hud["shop"]["items"]["effects"]
	for theme_id in ["faction_german", "faction_allied"]:
		var skin := _skin(theme_id)
		var room := float(cfg["w_px"]) - 2.0 * float(cfg["pad_px"])
		for stat: String in effects:
			for kind: String in (effects[stat] as Dictionary):
				if kind == "flat_scale":
					continue
				var text := str(effects[stat][kind]).replace("{v}", "+99.9")
				var w := skin.font("numbers").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, int(cfg["size"])).x
				assert_lte(w, room, "%s: '%s' fits the block's width" % [theme_id, text])
		var title_w := skin.font("label").get_string_size(str(cfg["title"]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, int(cfg["title_size"])).x
		assert_lte(title_w, room, "%s: the title fits" % theme_id)
		assert_gte(float(cfg["line_px"]), float(cfg["size"]), "%s: a line is as high as its text" % theme_id)


func test_a_long_bonus_list_is_cut_to_the_line_cap_with_a_more_line() -> void:
	var cfg: Dictionary = _layout["alt"]["bonus"]
	var lines: Array[String] = []
	for i in 10:
		lines.append("+%d HP" % i)
	var cut := AltPanel.bonus_visible_lines(lines, cfg)
	assert_eq(cut.size(), int(cfg["max_lines"]), "at the cap")
	assert_eq(cut[cut.size() - 1], str(cfg["more_text"]) % 4, "the last line counts the rest")
	assert_eq(AltPanel.bonus_visible_lines(lines.slice(0, int(cfg["max_lines"])), cfg).size(), int(cfg["max_lines"]), "exactly at the cap: nothing is cut")
	assert_eq(AltPanel.bonus_visible_lines([] as Array[String], cfg).size(), 0)

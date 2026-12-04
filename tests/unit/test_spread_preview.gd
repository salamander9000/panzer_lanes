extends GutTest
## SpreadPreview (game/ui/spread_preview.gd): the deterministic sample of the dispersion cone along the aim line (edge rays,
## fan, clear share, status), the band geometry, the readout rule (always / Alt / off) and the HUD's always-on band. Fixture tanks / map from SimTestUtil: `t_med` (muzzle
## height 2 m), map `m_test` (north is -z; a tank at heading 0 looks toward -z), a gun with a 2 degree cone.

const CFG: Dictionary = {"yaw_rays": 11, "vertical_rays": 3}

var _db: DataDB


func after_each() -> void:
	SimTestUtil.cleanup()


## A match with the given obstacles; the player at (0, 50) looks north, the other tank at (0, -10) (placed by the tests).
func _match(obstacles: Array, disp_deg: float = 2.0) -> Match:
	var opts: Dictionary = {
		"map_mut": func(m: Dictionary) -> void:
			for o: Dictionary in obstacles:
				(m["obstacles"] as Array).append(o),
		"gun_mut": func(g: Dictionary) -> void:
			(g["dispersion"] as Dictionary)["base_deg"] = disp_deg,
	}
	var m := SimTestUtil.new_match(opts)
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -10), 180.0)
	return m


## The wall west edge at x = [param edge_x], 6 m wide, 2 m deep, across z = 20 (half way, 27 m from the muzzle).
func _wall(edge_x: float) -> Dictionary:
	return SimTestUtil.box("wall", "high", Vector2(edge_x + 3.0, 20), 6.0, 2.0)


func _view(m: Match, seen: Array[int] = []) -> MatchState:
	return ShotPreview.view_state(m.state, 0, seen)


func _sample(m: Match, aim: Vector2 = Vector2(0, -10), seen: Array[int] = [], cfg: Dictionary = CFG) -> Dictionary:
	var view := _view(m, seen)
	var pv := ShotPreview.preview(view, m.state.tanks[0], aim, m.rules)
	return SpreadPreview.sample(view, m.state.tanks[0], pv, m.rules, cfg)


# --- ShotPreview.ray (B085) ----------------------------------------------------------------------------------------------

## `ShotPreview.ray` with no yaw / elevation error must end at the same point as `preview` and give the same blocked flag.
func _assert_ray_parity(m: Match, aim: Vector2, want_blocked: bool, what: String) -> void:
	var view := _view(m)
	var shooter := m.state.tanks[0]
	var pv := ShotPreview.preview(view, shooter, aim, m.rules)
	var r := ShotPreview.ray(view, shooter, pv, m.rules, 0.0, 0.0)
	var end: Vector3 = r["end"]
	var want: Vector3 = pv["landing_point"]
	assert_almost_eq(end.x, want.x, 1e-4, "%s: end x" % what)
	assert_almost_eq(end.y, want.y, 1e-4, "%s: end y" % what)
	assert_almost_eq(end.z, want.z, 1e-4, "%s: end z" % what)
	assert_eq(r["end_kind"], pv["end_kind"], "%s: end kind" % what)
	assert_eq(r["blocked"], pv["path_blocked"], "%s: blocked flag" % what)
	assert_eq(r["blocked"], want_blocked, "%s: expected flag" % what)


func test_ray_matches_shot_preview_for_an_open_shot() -> void:
	_assert_ray_parity(_match([]), Vector2(0, -10), false, "open")


func test_ray_matches_shot_preview_blocked_by_a_house() -> void:
	_assert_ray_parity(_match([_wall(-3.0)]), Vector2(0, -10), true, "house across the line")


func test_ray_matches_shot_preview_when_the_shell_lands_short_of_the_aim() -> void:
	# aim beyond the gun's 200 m range: the shell falls short but nothing blocked it
	var m := _match([])
	_assert_ray_parity(m, Vector2(0, -300), false, "short of the aim")
	var pv := ShotPreview.preview(_view(m), m.state.tanks[0], Vector2(0, -300), m.rules)
	assert_true(pv["lands_short"], "the case really is a short landing")


# --- the sample ---------------------------------------------------------------------------------------------------------

func test_sample_is_deterministic() -> void:
	var m := _match([_wall(0.5)])
	var a := _sample(m)
	var b := _sample(m)
	assert_eq(a.hash(), b.hash(), "same inputs, same output")
	assert_eq(str(a), str(b))


func test_open_field_is_clear() -> void:
	var m := _match([])
	var s := _sample(m)
	assert_eq(s["status"], "clear")
	assert_eq(s["clear_share"], 1.0)
	assert_eq(s["clear"], s["rays"])
	assert_eq(s["first_partial_point"], Vector3.INF, "nothing blocked, no mark")
	assert_false(s["centre_blocked"])
	assert_almost_eq(float(s["cone_rad"]), deg_to_rad(2.0), 1e-6, "the gun's cone")


func test_aim_past_a_house_corner_is_partial() -> void:
	# the wall's edge is 0.5 m to the side of the line of fire; at 27 m the 2 degree cone is 0.94 m wide to each side
	var m := _match([_wall(0.5)])
	var s := _sample(m)
	assert_false(s["centre_blocked"], "the line itself passes the corner")
	assert_eq(s["status"], "partial")
	assert_gt(float(s["clear_share"]), 0.0)
	assert_lt(float(s["clear_share"]), 1.0)
	var p: Vector3 = s["first_partial_point"]
	assert_ne(p, Vector3.INF)
	assert_between(p.z, 18.0, 22.0, "the mark is where the ray meets the wall (z = 21 face)")


func test_a_corner_out_of_reach_of_the_cone_is_clear() -> void:
	var m := _match([_wall(2.0)])   # 2 m beside the line; the cone reaches 0.94 m there
	var s := _sample(m)
	assert_eq(s["status"], "clear")
	assert_eq(s["clear_share"], 1.0)


func test_centre_blocked_is_red() -> void:
	var m := _match([SimTestUtil.box("wall", "high", Vector2(0, 20), 10.0, 2.0)])
	var s := _sample(m)
	assert_true(s["centre_blocked"])
	assert_eq(s["status"], "blocked")
	assert_eq(s["clear_share"], 0.0, "the whole cone is behind the wall")
	assert_ne(s["first_partial_point"], Vector3.INF)


func test_zero_cone_gives_all_or_nothing() -> void:
	var m := _match([_wall(0.5)], 0.0)
	var s := _sample(m)
	assert_eq(s["status"], "clear", "no spread: the line passes the corner and so does every ray")
	assert_eq(s["clear_share"], 1.0)


func test_an_unseen_enemy_neither_stops_nor_ends_a_ray() -> void:
	var m := _match([])
	SimTestUtil.place(m, 1, Vector2(0, 20), 180.0)   # in the line of fire
	var pv_seen := ShotPreview.preview(_view(m, [1]), m.state.tanks[0], Vector2(0, -10), m.rules)
	var seen := ShotPreview.ray(_view(m, [1]), m.state.tanks[0], pv_seen, m.rules, 0.0, 0.0)
	assert_eq(seen["end_kind"], "tank", "a seen enemy is hit")
	assert_false(seen["blocked"], "an enemy tank is a target, not a blocker")
	var pv_unseen := ShotPreview.preview(_view(m, []), m.state.tanks[0], Vector2(0, -10), m.rules)
	var unseen := ShotPreview.ray(_view(m, []), m.state.tanks[0], pv_unseen, m.rules, 0.0, 0.0)
	assert_ne(unseen["end_kind"], "tank", "an unseen enemy is absent: the ray flies through")
	assert_false(unseen["blocked"])


func test_ray_count_comes_from_the_data() -> void:
	var m := _match([])
	assert_eq(_sample(m, Vector2(0, -10), [], {"yaw_rays": 5, "vertical_rays": 1})["rays"], 5)
	assert_eq(_sample(m, Vector2(0, -10), [], {"yaw_rays": 9, "vertical_rays": 3})["rays"], 27)
	assert_eq(_sample(m, Vector2(0, -10), [], {"yaw_rays": 4, "vertical_rays": 2})["rays"], 12, "an even vertical count is made odd")


func test_ray_with_a_yaw_error_flies_beside_the_line() -> void:
	var m := _match([_wall(0.5)])
	var view := _view(m)
	var shooter := m.state.tanks[0]
	var pv := ShotPreview.preview(view, shooter, Vector2(0, -10), m.rules)
	var left := ShotPreview.ray(view, shooter, pv, m.rules, deg_to_rad(2.0), 0.0)
	var right := ShotPreview.ray(view, shooter, pv, m.rules, -deg_to_rad(2.0), 0.0)
	assert_ne(left["blocked"], right["blocked"], "the wall edge is 0.5 m to one side: one edge ray hits it, the other passes")
	assert_gt(((left["end"] as Vector3) - (right["end"] as Vector3)).length(), 0.1)


func test_the_sampled_cones_are_the_guns() -> void:
	var m := _match([])
	var view := _view(m)
	var pv := ShotPreview.preview(view, m.state.tanks[0], Vector2(0, -10), m.rules)
	var s := SpreadPreview.sample(view, m.state.tanks[0], pv, m.rules, CFG)
	assert_almost_eq(float(s["vertical_cone_rad"]), Gun.vertical_cone_rad(m.state.tanks[0], m.rules), 1e-9)
	assert_almost_eq(float(s["cone_rad"]), Gun.cone_rad(m.state.tanks[0]), 1e-9)


# --- band, modes, text -----------------------------------------------------------------------------------------------------

func test_band_half_width_is_distance_times_tan_cone() -> void:
	var path: Array[Vector3] = [Vector3(0, 2, 50), Vector3(0, 2, 40), Vector3(0, 1, 0)]
	var b := SpreadPreview.band(path, Vector2(0, 50), 0.0, deg_to_rad(2.0), 0.3, 0, 2)
	var left: Array[Vector3] = b["left"]
	var right: Array[Vector3] = b["right"]
	assert_eq(left.size(), 3)
	assert_almost_eq(left[0].distance_to(right[0]), 0.6, 1e-6, "at the muzzle: the minimum width (2 x 0.3)")
	assert_almost_eq(left[2].distance_to(right[2]), 2.0 * 50.0 * tan(deg_to_rad(2.0)), 1e-6, "50 m out: 2 x d x tan(cone)")
	assert_almost_eq((left[2].x + right[2].x) * 0.5, 0.0, 1e-6, "centred on the path")
	assert_eq(left[2].y, 1.0, "the height of the path point")
	var part := SpreadPreview.band(path, Vector2(0, 50), 0.0, 0.01, 0.3, 1, 5)
	assert_eq((part["left"] as Array).size(), 2, "the range is clamped to the path")


func test_readout_shown_always_by_default_alt_and_off_still_work() -> void:
	assert_true(SpreadPreview.readout_shown("always", false), "always: shown without Alt")
	assert_true(SpreadPreview.readout_shown("always", true))
	assert_false(SpreadPreview.readout_shown("alt", false), "no Alt: no number")
	assert_true(SpreadPreview.readout_shown("alt", true), "Alt held: the number")
	assert_false(SpreadPreview.readout_shown("off", true), "off: never, even with Alt")
	assert_false(SpreadPreview.readout_shown("off", false))
	assert_true(SpreadPreview.readout_shown("ALT ", true), "case / spaces forgiven")
	assert_true(SpreadPreview.readout_shown("bogus", false), "an unknown value falls back to always")


func _colors() -> Dictionary:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	return db.view("hud")["spread_preview"]


func test_result_colors_by_result() -> void:
	var c := _colors()
	var rc: Dictionary = c["result_colors"]
	var r_min := 0.7
	assert_eq(SpreadPreview.result_color({"hit": false}, r_min, rc), ViewUtil.color(rc["none"]))
	assert_eq(SpreadPreview.result_color({"hit": true, "result": "pen", "r": 1.3}, r_min, rc), ViewUtil.color(rc["pen"]))
	assert_eq(SpreadPreview.result_color({"hit": true, "result": "chip", "r": 0.2}, r_min, rc), ViewUtil.color(rc["chip"]))
	assert_eq(SpreadPreview.result_color({"hit": true, "result": "ricochet", "r": 1.3}, r_min, rc), ViewUtil.color(rc["ricochet"]))
	var hi := SpreadPreview.result_color({"hit": true, "result": "partial", "r": 1.0}, r_min, rc)
	var lo := SpreadPreview.result_color({"hit": true, "result": "partial", "r": 0.7}, r_min, rc)
	var mid := SpreadPreview.result_color({"hit": true, "result": "partial", "r": 0.85}, r_min, rc)
	assert_eq(hi, ViewUtil.color(rc["partial_high"]), "yellow at r = 1")
	assert_eq(lo, ViewUtil.color(rc["partial_low"]), "orange at the last curve point (r 0.7)")
	assert_eq(mid, lo.lerp(hi, 0.5), "linear in between")
	var he := SpreadPreview.result_color({"hit": true, "result": "partial", "r": 0.3}, r_min, rc)
	assert_eq(he, lo, "an HE partial below the last curve point clamps to the low colour")


func _rows(pred: Dictionary) -> Array:
	return Array(SpreadPreview.result_rows(pred, _colors()["texts"]))


func test_readout_rows_full_pen_with_a_bounce_chance_are_pen_damage_bounce() -> void:
	assert_eq(_rows({"hit": true, "result": "pen", "r": 1.03, "damage": 120, "ricochet_chance": 0.19}), ["PEN 103 %", "DMG 120", "BOUNCE 19 %"])
	assert_eq(_rows({"hit": true, "result": "pen", "r": 1.18, "damage": 96, "ricochet_chance": 0.1249}), ["PEN 118 %", "DMG 96", "BOUNCE 12 %"], "whole percent")


func test_readout_rows_side_hit_without_a_bounce_keeps_an_empty_third_slot() -> void:
	var rows := SpreadPreview.result_rows({"hit": true, "result": "pen", "r": 1.18, "damage": 96, "ricochet_chance": 0.0}, _colors()["texts"])
	assert_eq(rows.size(), 3, "the slot stays")
	assert_eq(Array(rows), ["PEN 118 %", "DMG 96", ""])
	assert_eq(_rows({"hit": true, "result": "pen", "r": 1.18, "damage": 96}), ["PEN 118 %", "DMG 96", ""], "no chance key (unit / structure)")
	assert_eq(_rows({"hit": true, "result": "pen", "r": 1.18, "damage": 96, "ricochet_chance": 0.004}), ["PEN 118 %", "DMG 96", ""], "rounds to 0")


func test_readout_rows_he_has_no_bounce_row() -> void:
	# HE has no ricochet chance (0); a pen and a partial HE hit read like a shell's, with the third row empty
	assert_eq(_rows({"hit": true, "result": "pen", "r": 1.4, "damage": 150, "ricochet_chance": 0.0}), ["PEN 140 %", "DMG 150", ""])
	assert_eq(_rows({"hit": true, "result": "partial", "r": 0.8, "damage": 70, "ricochet_chance": 0.0}), ["PEN 80 %", "DMG 70", ""])


func test_readout_rows_partial_shows_its_percent_and_damage() -> void:
	assert_eq(_rows({"hit": true, "result": "partial", "r": 0.74, "damage": 31}), ["PEN 74 %", "DMG 31", ""])
	assert_eq(_rows({"hit": true, "result": "partial", "r": 0.74, "damage": 31, "ricochet_chance": 0.1}), ["PEN 74 %", "DMG 31", "BOUNCE 10 %"])


func test_readout_rows_chip_is_the_word_and_the_chip_damage() -> void:
	assert_eq(_rows({"hit": true, "result": "chip", "r": 0.2, "damage": 6}), ["CHIP", "DMG 6", ""])
	assert_eq(_rows({"hit": true, "result": "chip", "r": 0.2, "damage": 6, "ricochet_chance": 0.45}), ["CHIP", "DMG 6", "BOUNCE 45 %"])


func test_readout_rows_ricochet_is_the_word_with_nothing_below() -> void:
	assert_eq(_rows({"hit": true, "result": "ricochet", "r": 1.2, "damage": 0}), ["RICOCHET", "", ""])
	assert_eq(_rows({"hit": true, "result": "ricochet", "r": 1.2, "damage": 0, "ricochet_chance": 0.12}), ["RICOCHET", "", ""], "the angle ricochet has no chance row")


func test_readout_rows_no_target_is_three_empty_rows() -> void:
	var rows := SpreadPreview.result_rows({"hit": false}, _colors()["texts"])
	assert_eq(rows.size(), 3)
	assert_eq(Array(rows), ["", "", ""], "no visible enemy hit: nothing")
	assert_eq(_rows({"hit": true, "result": "unknown", "r": 1.0, "damage": 1}), ["", "", ""], "an unknown result: nothing")


func test_readout_row_texts_and_spacing_are_data() -> void:
	var c := _colors()
	assert_gt(float(c["row_dy_px"]), float(c["text_size"]) * 0.8, "the line spacing leaves the rows apart")
	var t := {"pen": "P%d", "damage": "D%d", "bounce": "B%d"}
	assert_eq(Array(SpreadPreview.result_rows({"hit": true, "result": "pen", "r": 1.2, "damage": 5, "ricochet_chance": 0.3}, t)), ["P120", "D5", "B30"])


func test_rows_width_is_fixed_and_covers_every_row_the_formats_can_make() -> void:
	var c := _colors()
	var font := ThemeDB.fallback_font
	var size := int(c["text_size"])
	var w := SpreadPreview.rows_width(c["texts"], c["row_max"], font, size)
	assert_gt(w, 0.0)
	assert_eq(SpreadPreview.rows_width(c["texts"], c["row_max"], font, size), w, "the same data: the same width, whatever the rows are")
	var preds: Array[Dictionary] = [
		{"hit": true, "result": "pen", "r": 0.95, "damage": 7, "ricochet_chance": 0.0},
		{"hit": true, "result": "pen", "r": 1.75, "damage": 120, "ricochet_chance": 0.19},
		{"hit": true, "result": "partial", "r": 0.74, "damage": 31},
		{"hit": true, "result": "chip", "r": 0.2, "damage": 6, "ricochet_chance": 1.0},
		{"hit": true, "result": "ricochet", "r": 1.2, "damage": 0},
	]
	for pred in preds:
		for row in SpreadPreview.result_rows(pred, c["texts"]):
			assert_lte(font.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x, w, row)
	var wide: Dictionary = (c["row_max"] as Dictionary).duplicate()
	wide["damage"] = 99999999
	assert_gt(SpreadPreview.rows_width(c["texts"], wide, font, size), w, "the worst-case numbers are data")


func test_the_clear_line_is_brighter_than_the_dim_text() -> void:
	var clear := ViewUtil.color(_colors()["clear_color"])
	assert_gt(clear.get_luminance(), HudSkin.shared().color("text_dim").get_luminance(), "readable over grass")


func test_dash_segments_stay_on_the_path() -> void:
	var path: Array[Vector3] = [Vector3(0, 2, 50), Vector3(0, 2, 30), Vector3(0, 1, 10)]
	var muzzle := Vector2(0, 50)
	var d := SpreadPreview.dash_segments(path, muzzle, 20.0, 4.0, 1.0, 1.0)
	assert_eq(d.size(), 4, "16 .. 24 m: dashes at 16, 18, 20, 22")
	for seg: Array in d:
		for p: Vector3 in seg:
			assert_between(Vector2(p.x - muzzle.x, p.z - muzzle.y).length(), 15.99, 24.01)
	var near_end := SpreadPreview.dash_segments(path, muzzle, 38.0, 6.0, 1.0, 0.5)
	for seg: Array in near_end:
		assert_lte(((seg[1] as Vector3).z), 50.0)
		assert_gte(((seg[1] as Vector3).z), 10.0, "never past the end of the path")
	assert_eq(SpreadPreview.dash_segments(path, muzzle, 100.0, 4.0, 1.0, 1.0).size(), 0, "a blocked point far past the path: nothing")
	assert_eq(SpreadPreview.point_at_distance(path, muzzle, 30.0), Vector3(0, 1.5, 20))


func test_percent_rounds_down() -> void:
	assert_eq(SpreadPreview.percent(1.0), 100)
	assert_eq(SpreadPreview.percent(32.0 / 33.0), 96, "one blocked ray of 33 never reads 100")
	assert_eq(SpreadPreview.percent(0.0), 0)
	assert_eq(SpreadPreview.percent(0.5), 50)


func test_the_real_data_is_valid() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	var c: Dictionary = db.view("hud")["spread_preview"]
	assert_true(SpreadPreview.READOUTS.has(String(c["readout"])), "readout is a known value")
	assert_eq(c["readout"], "always", "the number is always shown by default (corrected 2026-12-03, David)")
	assert_false(c.has("mode"), "the Line + % variant is gone")
	assert_false(c.has("presets"), "no pause-menu variants")
	assert_false(c.has("band_text_size"))
	assert_between(int(c["yaw_rays"]), 9, 15)
	assert_gt(float(c["band_alpha"]), 0.0)


func test_a_bad_readout_value_is_a_data_error() -> void:
	var bad: PackedStringArray = EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		files["view/hud.json"]["spread_preview"]["readout"] = "sometimes")["errors"]
	assert_true(" ".join(bad).contains("readout"), "readout 'sometimes' is reported: " + str(bad))
	var missing: PackedStringArray = EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		(files["view/hud.json"]["spread_preview"] as Dictionary).erase("readout"))["errors"]
	assert_true(" ".join(missing).contains("readout"), "a missing readout is reported: " + str(missing))


# --- the HUD and the pause menu -------------------------------------------------------------------------------------------

func _duel_in_fight() -> Node:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	await get_tree().process_frame
	duel._on_start_requested("pz4h", "m4_75", "headon", "still")
	duel.cursor_override = duel.get_viewport().get_visible_rect().size * 0.5
	duel._hud.size = Vector2(1920, 1080)
	return duel


func _draw_frame(duel: Node) -> void:
	duel._render(0.0, 0.0)
	duel._hud.queue_redraw()
	await get_tree().process_frame


func test_hud_always_draws_the_band_and_the_menu_has_no_spread_option() -> void:
	var duel: Node = await _duel_in_fight()
	var hud: Hud = duel._hud
	await _draw_frame(duel)
	assert_false(hud._spread.is_empty(), "the fan sample is taken")
	assert_gt(hud.band_quads_drawn, 0, "the band is drawn with the aim line, no setting needed")
	assert_false(hud.get("spread_mode") != null, "no spread mode var")
	var menu: Node = duel._pause_menu
	assert_false(menu.has_signal("spread_preview_changed"), "no spread signal")
	assert_false(menu.has_method("set_spread_presets"))
	assert_false(menu.has_method("sync_spread"))
	assert_null(menu.get("_spread"), "no spread option button")
	duel._pause()
	duel._start_match()
	await _draw_frame(duel)
	assert_gt(hud.band_quads_drawn, 0, "still drawn after a restart")


func test_the_band_follows_the_aim_line_to_other_aim_points() -> void:
	var duel: Node = await _duel_in_fight()
	var hud: Hud = duel._hud
	var mid: Vector2 = duel.get_viewport().get_visible_rect().size * 0.5
	for off: Vector2 in [Vector2(0, 0), Vector2(120, -60), Vector2(-150, 90)]:
		duel.cursor_override = mid + off
		await _draw_frame(duel)
		assert_gt(hud.band_quads_drawn, 0, "band with the cursor %s off centre" % str(off))


func test_readout_text_always_by_default_and_alt_or_off_on_request() -> void:
	var duel: Node = await _duel_in_fight()
	var hud: Hud = duel._hud
	await _draw_frame(duel)
	assert_false(hud.stats_forced)
	assert_true(hud.readout_wanted(), "default always: shown without Alt")
	hud._cfg = hud._cfg.duplicate(true)   # the loaded view data is read-only
	hud._cfg["spread_preview"]["readout"] = "alt"
	assert_false(hud.readout_wanted(), "alt, no Alt held: the percent readout is not shown")
	hud.stats_forced = true
	assert_true(hud.readout_wanted(), "Alt held: shown at the reticle")
	hud._cfg["spread_preview"]["readout"] = "off"
	assert_false(hud.readout_wanted(), "off: never, even with Alt")
	hud._cfg["spread_preview"]["readout"] = "garbage"
	hud.stats_forced = false
	assert_true(hud.readout_wanted(), "an unknown value falls back to always")
	hud.stats_forced = true
	hud._cfg["spread_preview"]["readout"] = "alt"
	hud.menu_open = true
	assert_false(hud.readout_wanted(), "a menu open hides it like the other Alt detail")
	hud.menu_open = false


## Best (smallest) time in ms of one call of [param f] over [param reps] rounds of [param n] calls: the minimum drops the load spikes of a
## shared machine (a busy box made the old 20 ms wall-clock limit fail with a sample that costs 3-9 ms).
func _best_ms(f: Callable, n: int, reps: int) -> float:
	var best := INF
	for r in reps:
		var t0 := Time.get_ticks_usec()
		for i in n:
			f.call()
		best = minf(best, float(Time.get_ticks_usec() - t0) / float(n) / 1000.0)
	return best


func test_one_sample_is_cheap() -> void:
	# no wall-clock limit: the cost of a sample is compared with a fixed loop of plain GDScript arithmetic timed the same way in the same run
	# (both slow down together on a loaded machine); the milliseconds are only printed. The work is fixed: yaw_rays x vertical_rays flights.
	var m := _match([_wall(0.5)])
	var sample_ms := _best_ms(func() -> void: _sample(m), 10, 7)
	var cal_ms := _best_ms(func() -> void:
		var x := 0.0
		for i in 20000:
			x += sqrt(float(i)) * 0.5, 10, 7)
	var ratio := sample_ms / maxf(cal_ms, 1.0e-6)
	gut.p("full fan (33 flights): %.2f ms per sample, calibration loop %.2f ms, ratio %.1f" % [sample_ms, cal_ms, ratio])
	assert_eq(int(_sample(m)["rays"]), int(CFG["yaw_rays"]) * int(CFG["vertical_rays"]), "the work is the fan: 33 flights")
	assert_lt(ratio, 40.0, "a sample costs about as much as a few calibration loops (measured 1 to 7 under load 30); a regression of the work shows as a several-fold ratio")

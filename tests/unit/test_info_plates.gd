extends GutTest
## The HP bar and the Alt plate (ADR 0048): the dividers every 100 HP / strong every 1000, the bar kept clear of the reticle box, the plate
## content from the sim's own queries ([TankStats]), which tank is aimed, and the crowding layout (collapse, stack, flip below the own tank,
## keep off the reticle box).
## Fixture tanks / map: SimTestUtil `t_med` (hull 6 x 3 m, 600 HP, armour front 100 / side 50 / rear 20 mm), gun `g_test` (pen 150 / 100 / 50 mm
## at 0 / 100 / 200 m, damage 100, range 200 m). Own tank = 0 at (0, 50); the other tank is on x = 0.

var _real: DataDB
var _hud: Dictionary
var _cfg: Dictionary
var _bar: Dictionary


func before_all() -> void:
	_real = DataDB.new()
	assert_eq(_real.load_dir("res://data"), PackedStringArray())
	_hud = _real.view("hud")
	_cfg = _hud["info_plates"]
	_bar = _hud["hp_bar"]


func after_each() -> void:
	SimTestUtil.cleanup()


func _match(tank_mut: Callable = Callable(), seats: Array = [[0, "t_med"], [1, "t_med"]], second_ally_start: bool = false) -> Match:
	var opts: Dictionary = {}
	if tank_mut.is_valid():
		opts["tank_mut"] = tank_mut
	if second_ally_start:
		opts["map_mut"] = func(map: Dictionary) -> void:
			(map["starts"]["a"] as Array).append({"team": 0, "pos": [10, 50], "heading_deg": 0})
	var db := SimTestUtil.new_db(opts)
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	for s: Array in seats:
		setup.add_seat(s[0], s[1])
	return Match.new(db, setup, 1)


func _plate(m: Match, id: int, hud_cfg: Dictionary = {}) -> Dictionary:
	var db := SimTestUtil.new_db()
	return InfoPlates.content(m, 0, m.state.tanks[id], db, _hud if hud_cfg.is_empty() else hud_cfg)


# --- the HP bar ------------------------------------------------------------------------------------------------------------

func _fractions(max_hp: int) -> Array[float]:
	var out: Array[float] = []
	for d in InfoPlates.dividers(max_hp, _bar):
		out.append(d.x)
	return out


func test_a_divider_every_100_hp_none_at_the_end() -> void:
	var d := InfoPlates.dividers(600, _bar)
	assert_eq(d.size(), 5, "600 HP: dividers at 100 .. 500, none at the end of the bar")
	assert_almost_eq(d[0].x, 100.0 / 600.0, 1.0e-6)
	assert_almost_eq(d[4].x, 500.0 / 600.0, 1.0e-6)
	assert_eq(InfoPlates.dividers(780, _bar).size(), 7, "780 HP: 100 .. 700")
	assert_eq(InfoPlates.dividers(100, _bar).size(), 0, "exactly one step: nothing to divide")
	assert_eq(InfoPlates.dividers(101, _bar).size(), 1, "one HP over: one divider")
	assert_eq(InfoPlates.dividers(0, _bar).size(), 0)


func test_a_stronger_divider_every_1000_hp() -> void:
	var d := InfoPlates.dividers(2500, _bar)
	assert_eq(d.size(), 24)
	var strong: Array[float] = []
	for x in d:
		if x.y > 0.5:
			strong.append(x.x)
	assert_eq(strong.size(), 2, "at 1000 and 2000")
	assert_almost_eq(strong[0], 1000.0 / 2500.0, 1.0e-6)
	assert_almost_eq(strong[1], 2000.0 / 2500.0, 1.0e-6)
	for x in InfoPlates.dividers(1000, _bar):
		assert_lt(x.y, 0.5, "a 1000 HP tank has no strong divider: it would sit on the end of the bar")


func test_the_divider_points_are_whole_pixel_lines_as_tall_as_the_bar() -> void:
	var pts := InfoPlates.bar_points(2000, 112, 11, 1, 3, _bar)   # a 2560 x 1440 bar: 84 x 8 canvas units = 112 x 11 device pixels
	var thin: PackedVector2Array = pts["thin"]
	var strong: PackedVector2Array = pts["strong"]
	assert_eq(thin.size(), 2 * 18, "18 thin dividers (the 19th, at 1000, is strong), two points each")
	assert_eq((pts["thin_x"] as PackedFloat32Array).size(), 18)
	assert_eq(strong.size(), 2, "one strong at 1000")
	assert_eq(strong[0], Vector2(56.5, 0.0), "3 px wide centred on the pixel boundary 56: covers pixels 55 .. 57")
	assert_eq(strong[1], Vector2(56.5, 11.0), "as tall as the bar")
	for i in thin.size():
		assert_eq(thin[i].x - 0.5, roundf(thin[i].x - 0.5), "a 1 px line covers one whole pixel")


func test_segments_are_as_equal_as_whole_pixels_allow_and_the_lines_never_leave_the_bar() -> void:
	for w: int in [84, 112, 126]:
		for max_hp: int in [400, 600, 780, 1000, 2500]:
			var pts := InfoPlates.bar_points(max_hp, w, 8, 1, 2, _bar)
			var edges: Array[int] = [0]
			for x: float in pts["thin_x"]:
				edges.append(floori(x))
			for k in range(0, (pts["strong"] as PackedVector2Array).size(), 2):
				edges.append(floori((pts["strong"] as PackedVector2Array)[k].x))
			edges.sort()
			edges.append(w)
			# the last segment is the remainder (max HP is not always a multiple of 100): leave it out of the comparison
			var widths: Array[int] = []
			for k in range(1, edges.size() - 1):
				widths.append(edges[k] - edges[k - 1])
			if widths.size() > 1:
				assert_lte(widths.max() - widths.min(), 1, "%d HP at %d px: whole segments differ by at most a pixel (%s)" % [max_hp, w, str(widths)])
			for x: float in pts["thin_x"]:
				assert_true(x > 0.0 and x < float(w), "inside the bar")


func test_the_bar_fill_is_the_hp_share() -> void:
	assert_eq(InfoPlates.fill_fraction(300, 600), 0.5)
	assert_eq(InfoPlates.fill_fraction(0, 600), 0.0)
	assert_eq(InfoPlates.fill_fraction(700, 600), 1.0, "clamped")
	assert_eq(InfoPlates.fill_fraction(10, 0), 0.0, "no max HP: empty, no division by zero")


func test_a_bar_on_the_reticle_box_moves_clear_never_fades() -> void:
	var bounds := Rect2(0, 0, 1000, 800)
	var keep := Rect2(450, 280, 300, 70)   # the ring and its text
	var bar := Rect2(460, 290, 84, 8)
	var moved := InfoPlates.clear_of_keepout(bar, keep, 4.0, bounds)
	assert_eq(moved.size, bar.size, "same size")
	assert_eq(moved.position.x, bar.position.x, "straight up: the same x")
	assert_false(moved.intersects(keep))
	assert_eq(moved.end.y, keep.position.y - 4.0, "the gap above the box")
	var clear := Rect2(460, 100, 84, 8)
	assert_eq(InfoPlates.clear_of_keepout(clear, keep, 4.0, bounds), clear, "a bar that does not touch the box stays")
	assert_eq(InfoPlates.clear_of_keepout(bar, Rect2(), 4.0, bounds), bar, "no reticle: nothing moves")
	# at the top of the screen it goes below the box instead
	var top_keep := Rect2(450, 0, 300, 70)
	var top_bar := Rect2(460, 10, 84, 8)
	var below := InfoPlates.clear_of_keepout(top_bar, top_keep, 4.0, bounds)
	assert_eq(below.position.y, 74.0, "below the box: 70 + 4")
	assert_false(below.intersects(top_keep))
	# exactly touching the box edge is not overlapping (Rect2.intersects is exclusive)
	assert_eq(InfoPlates.clear_of_keepout(Rect2(460, 272, 84, 8), keep, 4.0, bounds), Rect2(460, 272, 84, 8))


func test_bars_come_from_the_data() -> void:
	assert_gt(float(_bar["width_px"]), 0.0)
	assert_eq(int(_bar["divider_step_hp"]), 100, "a divider every 100 HP (David, ADR 0048)")
	assert_eq(int(_bar["strong_divider_step_hp"]), 1000, "a stronger one every 1000")


# --- names -----------------------------------------------------------------------------------------------

func test_short_name_from_the_table_else_cut() -> void:
	assert_eq(InfoPlates.short_name("tiger1", "Tiger I", _cfg), "Tiger I")
	assert_eq(InfoPlates.short_name("pz4h", "Panzer IV Ausf. H", _cfg), "Pz IV H")
	var long_name := InfoPlates.short_name("not_in_table", "Infantry Tank Mk II Matilda", _cfg)
	assert_eq(long_name.length(), int(_cfg["name_max_chars"]), "cut to name_max_chars with an ellipsis")
	assert_true(long_name.ends_with("…"))
	assert_eq(InfoPlates.short_name("x", "Short", _cfg), "Short", "a short name stays whole")


func test_every_tank_of_the_data_has_a_short_name_that_fits() -> void:
	for id: String in _real.tank_ids():
		assert_true((_cfg["short_names"] as Dictionary).has(id), "short name for %s" % id)
		assert_lte(str(_cfg["short_names"][id]).length(), 14, id)


# --- content ---------------------------------------------------------------------------------------------------------------

## Enemy plates front 400 / side 150 / rear 20 mm: the gun's flat pen is 140 mm (ADR 0045) -> front no pen, side partial, rear pen.
func _verdict_match() -> Match:
	var m := _match(func(_id: String, d: Dictionary) -> void:
		d["armour"]["front"] = {"mm": 400, "slope_deg": 0}
		d["armour"]["side"] = {"mm": 150, "slope_deg": 0})
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, 0), 180.0)
	return m


func test_an_enemy_plate_colours_each_face_by_your_gun() -> void:
	var m := _verdict_match()
	var c := _plate(m, 1)
	assert_true(c["enemy"])
	var a: Array = c["armour"]
	assert_eq([a[0]["label"], a[1]["label"], a[2]["label"]], ["F", "S", "R"])
	assert_eq([a[0]["text"], a[1]["text"], a[2]["text"]], ["400", "150", "20"], "the plate square-on, in mm")
	assert_eq(a[0]["verdict"], TankStats.VERDICT_NONE, "400 mm against 140 mm of pen: no pen (the strike-through)")
	assert_eq(a[1]["verdict"], TankStats.VERDICT_PARTIAL)
	assert_eq(a[2]["verdict"], TankStats.VERDICT_PEN)


func test_the_plate_numbers_are_the_tank_stats_numbers() -> void:
	var m := _verdict_match()
	var c := _plate(m, 1)
	var stats := TankStats.of(m.state.tanks[0], m.state.tanks[1], m.rules.armour)
	for i in 3:
		assert_eq(c["armour"][i]["text"], str(stats["armour"][i]["mm"]), "the same effective armour as the stats helper")
		assert_eq(c["armour"][i]["verdict"], stats["armour"][i]["verdict"], "the same verdict")
	assert_eq(c["pen"], stats["pen"])
	assert_eq(c["dmg"], stats["damage"])


func test_an_ally_plate_has_no_verdicts() -> void:
	var m := _match(Callable(), [[0, "t_med"], [0, "t_med"], [1, "t_med"]], true)
	var c := _plate(m, 1)
	assert_false(c["enemy"])
	for a: Dictionary in c["armour"]:
		assert_eq(a["verdict"], "", "allies stay plain")


func test_pen_damage_speed_name_and_hp_of_the_plate() -> void:
	var m := _verdict_match()
	var c := _plate(m, 1)
	assert_eq(c["pen_text"], "PEN 140", "g_test: flat pen 140 mm")
	assert_eq(c["dmg_text"], "DMG 100")
	assert_eq(c["hp_text"], "600")
	assert_eq(c["speed_text"], "%d km/h" % roundi(m.state.tanks[1].def.max_fwd_mps * 3.6), "the composed top speed")
	assert_eq(c["name"], InfoPlates.short_name(m.state.tanks[1].tank_id, str(SimTestUtil.new_db().tank(m.state.tanks[1].tank_id).get("name", "")), _cfg))
	assert_false(str(c["name"]).is_empty())
	assert_false(c.has("seg_total"), "no HP segments any more: the bar has dividers")


func test_the_own_tank_and_a_dead_tank_get_no_plate() -> void:
	var m := _verdict_match()
	assert_true(_plate(m, 0).is_empty(), "no plate on the own tank")
	m.state.tanks[1].alive = false
	assert_true(_plate(m, 1).is_empty())


func test_the_key_changes_only_when_the_plate_changes() -> void:
	var m := _verdict_match()
	var k1 := str(_plate(m, 1)["key"])
	assert_eq(str(_plate(m, 1)["key"]), k1, "same state, same key (no re-measuring)")
	m.state.tanks[1].hp -= 10
	var k2 := str(_plate(m, 1)["key"])
	assert_ne(k2, k1, "HP changed")
	SimTestUtil.place(m, 1, Vector2(0, -20), 180.0)
	assert_eq(str(_plate(m, 1)["key"]), k2, "the distance is not on the plate (flat pen): moving does not change it")


func test_an_enemy_plate_verdicts_do_not_depend_on_the_distance() -> void:
	var m := _verdict_match()
	# flat pen 140 mm (ADR 0045): the side 150 mm is a partial at 150 m as it is at 50 m
	SimTestUtil.place(m, 1, Vector2(0, -100), 180.0)   # 150 m
	var c := _plate(m, 1)
	assert_eq(c["armour"][1]["verdict"], TankStats.VERDICT_PARTIAL)
	assert_eq(c["armour"][2]["verdict"], TankStats.VERDICT_PEN)


# --- crowding choices ---------------------------------------------------------------------------------------------------------

# --- crowding choices ---------------------------------------------------------------------------------------------------------

func test_the_aimed_tank_is_the_aim_lines_target_else_the_nearest_to_the_reticle() -> void:
	var ids: Array[int] = [1, 2, 3]
	var screens: Array[Vector2] = [Vector2(100, 100), Vector2(300, 100), Vector2(310, 130)]
	assert_eq(InfoPlates.aimed_id(2, ids, screens, Vector2(100, 100), 80.0), 2, "the aim line's target wins")
	assert_eq(InfoPlates.aimed_id(-1, ids, screens, Vector2(305, 110), 80.0), 2, "nearest to the reticle")
	assert_eq(InfoPlates.aimed_id(-1, ids, screens, Vector2(500, 500), 80.0), -1, "none within the radius")
	assert_eq(InfoPlates.aimed_id(9, ids, screens, Vector2(100, 100), 80.0), 1, "a hint that is not drawn is ignored")
	assert_eq(InfoPlates.aimed_id(1, ids, screens, Vector2.INF, 80.0), -1, "no reticle (menu): none")


# --- layout ----------------------------------------------------------------------------------------------------------------

const _FULL: Vector2 = Vector2(100, 50)
const _COMPACT: Vector2 = Vector2(60, 14)
const _BOUNDS: Rect2 = Rect2(0, 0, 1000, 800)


func _entry(id: int, top: Vector2, dist: float, aimed: bool = false, want_full: bool = true) -> Dictionary:
	return {"id": id, "top": top, "below": top + Vector2(0, 90), "full_size": _FULL, "compact_size": _COMPACT,
		"want_full": want_full, "aimed": aimed, "dist": dist}


func _layout(entries: Array[Dictionary], own: Rect2 = Rect2()) -> Array[Dictionary]:
	return InfoPlates.layout(entries, _BOUNDS, own, _cfg)


func test_a_lone_plate_sits_centred_above_its_tank() -> void:
	var out := _layout([_entry(1, Vector2(500, 300), 10.0)])
	assert_eq(out.size(), 1)
	assert_eq(out[0]["rect"], Rect2(450, 250, 100, 50), "bottom centre on the anchor")
	assert_true(out[0]["full"])
	assert_false(out[0]["flipped"])


func test_a_compact_wanting_plate_stays_compact() -> void:
	var out := _layout([_entry(1, Vector2(500, 300), 10.0, false, false)])
	assert_false(out[0]["full"])
	assert_eq((out[0]["rect"] as Rect2).size, _COMPACT)


func test_a_plate_that_would_cover_the_own_tank_flips_below_its_tank() -> void:
	var own := Rect2(470, 220, 60, 60)   # the own tank sits where the plate would be
	var out := _layout([_entry(1, Vector2(500, 300), 10.0)], own)
	assert_true(out[0]["flipped"])
	assert_eq((out[0]["rect"] as Rect2).position, Vector2(450, 390), "top centre on the below anchor")


func test_overlapping_plates_the_one_farther_from_the_reticle_collapses_then_stacks_up() -> void:
	var a := _entry(1, Vector2(500, 300), 10.0)
	var b := _entry(2, Vector2(520, 305), 90.0)   # nearly the same spot, farther from the reticle
	var out := _layout([b, a])   # input order does not matter
	assert_eq(out[0]["id"], 1, "the plate nearer the reticle is placed first")
	assert_true(out[0]["full"])
	assert_eq(out[1]["id"], 2)
	assert_false(out[1]["full"], "the farther plate collapsed to compact")
	var ra: Rect2 = out[0]["rect"]
	var rb: Rect2 = out[1]["rect"]
	assert_false(ra.intersects(rb), "no overlap left")
	assert_lt(rb.position.y, ra.position.y, "the collapsed plate moved up")


func test_the_aimed_plate_stays_full_and_in_place_whoever_is_nearer() -> void:
	var near := _entry(1, Vector2(500, 300), 5.0)
	var aimed := _entry(2, Vector2(500, 300), 200.0, true)
	var out := _layout([near, aimed])
	assert_eq(out[0]["id"], 2, "the aimed plate is first")
	assert_true(out[0]["full"])
	assert_eq(out[0]["rect"], Rect2(450, 250, 100, 50), "never moved")
	assert_false(out[1]["full"], "the other one collapses")
	assert_false((out[1]["rect"] as Rect2).intersects(out[0]["rect"]))


func test_a_plate_is_kept_inside_the_screen() -> void:
	var out := _layout([_entry(1, Vector2(10, 20), 1.0)])
	var r: Rect2 = out[0]["rect"]
	assert_gte(r.position.x, 0.0)
	assert_gte(r.position.y, 0.0, "not above the top edge")


func test_a_flipped_plate_stacks_downward() -> void:
	var own := Rect2(470, 220, 60, 80)   # tall enough that even the collapsed plate would cover it
	var out := _layout([_entry(1, Vector2(500, 300), 10.0), _entry(2, Vector2(500, 300), 20.0)], own)
	assert_true(out[0]["flipped"] and out[1]["flipped"])
	assert_gt((out[1]["rect"] as Rect2).position.y, (out[0]["rect"] as Rect2).position.y, "the second flipped plate moves further down")
	assert_false((out[0]["rect"] as Rect2).intersects(out[1]["rect"]))


func test_plates_that_do_not_overlap_are_left_alone() -> void:
	var out := _layout([_entry(1, Vector2(200, 300), 10.0), _entry(2, Vector2(700, 300), 20.0)])
	assert_true(out[0]["full"] and out[1]["full"])
	assert_eq(out[1]["rect"], Rect2(650, 250, 100, 50))


func test_a_plate_never_covers_the_reticle_box() -> void:
	var keep := Rect2(430, 230, 200, 70)   # the ring and its text, where the plate would sit
	var out := InfoPlates.layout([_entry(1, Vector2(500, 300), 10.0)], _BOUNDS, Rect2(), _cfg, keep)
	var r: Rect2 = out[0]["rect"]
	assert_false(r.intersects(keep), "moved clear of the reticle box")
	assert_eq(r.position.x, 450.0, "straight up")
	assert_eq(r.end.y, keep.position.y - float(_cfg["stack_gap_px"]), "just above the box")
	assert_true(out[0]["full"])
	var aimed := InfoPlates.layout([_entry(2, Vector2(500, 300), 10.0, true)], _BOUNDS, Rect2(), _cfg, keep)
	assert_false((aimed[0]["rect"] as Rect2).intersects(keep), "the aimed plate (the one under the reticle) moves too")
	var free := InfoPlates.layout([_entry(3, Vector2(500, 600), 10.0)], _BOUNDS, Rect2(), _cfg, keep)
	assert_eq(free[0]["rect"], Rect2(450, 550, 100, 50), "a plate away from the box stays")


func test_a_plate_keeps_off_the_own_tank_and_the_cue_ring_box() -> void:
	var ring := Rect2(380, 160, 240, 240)   # the own hull grown to the threat cue ring
	var out := _layout([_entry(1, Vector2(500, 300), 10.0)], ring)
	assert_true(out[0]["flipped"], "below its tank, off the ring")
	assert_eq((out[0]["rect"] as Rect2).position, Vector2(450, 390))


# --- floating hit text stays off the plates --------------------------------------------------------------------------------------

func test_hit_text_over_a_plate_moves_beside_it() -> void:
	var plate := Rect2(450, 250, 100, 50)
	var text := Rect2(480, 270, 60, 16)   # printed on the plate
	var out := InfoPlates.clear_of(text, [plate], 1000.0, 8.0)
	assert_eq(out.position.x, 558.0, "right of the plate, the gap apart")
	assert_eq(out.position.y, 270.0, "same height")
	assert_eq(out.size, text.size)
	assert_false(out.intersects(plate))


func test_hit_text_goes_left_when_the_right_side_is_off_screen_and_stays_when_clear() -> void:
	var plate := Rect2(450, 250, 100, 50)
	var out := InfoPlates.clear_of(Rect2(480, 270, 60, 16), [plate], 600.0, 8.0)
	assert_eq(out.position.x, 382.0, "left of the plate: 450 - 8 - 60")
	var clear := Rect2(700, 270, 60, 16)
	assert_eq(InfoPlates.clear_of(clear, [plate], 1000.0, 8.0), clear, "no overlap: untouched")
	assert_eq(InfoPlates.clear_of(clear, [] as Array[Rect2], 1000.0, 8.0), clear, "no plates")


func test_hit_text_moving_off_one_plate_does_not_land_on_the_next() -> void:
	var a := Rect2(450, 250, 100, 50)
	var b := Rect2(560, 250, 100, 50)
	var out := InfoPlates.clear_of(Rect2(480, 270, 60, 16), [a, b], 1000.0, 8.0)
	assert_false(out.intersects(a) or out.intersects(b))

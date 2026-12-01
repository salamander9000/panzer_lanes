extends GutTest
## The always-on info plates (ADR 0043): HP segments (the >800 HP rule), the quantised distance band of the armour verdicts, the plate content
## from the sim's own queries, the fair-view rule, which tank is aimed, and the crowding layout (collapse, stack, flip below the own tank).
## Fixture tanks / map: SimTestUtil `t_med` (hull 6 x 3 m, 600 HP, armour front 100 / side 50 / rear 20 mm), gun `g_test` (pen 150 / 100 / 50 mm
## at 0 / 100 / 200 m, damage 100, range 200 m). Own tank = 0 at (0, 50); the other tank is on x = 0.

var _real: DataDB
var _hud: Dictionary
var _cfg: Dictionary


func before_all() -> void:
	_real = DataDB.new()
	assert_eq(_real.load_dir("res://data"), PackedStringArray())
	_hud = _real.view("hud")
	_cfg = _hud["info_plates"]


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


func _plate(m: Match, id: int, hud_cfg: Dictionary = {}, prev_band: float = -1.0) -> Dictionary:
	var db := SimTestUtil.new_db()
	return InfoPlates.content(m, 0, m.state.tanks[id], db, _hud if hud_cfg.is_empty() else hud_cfg, prev_band)


# --- HP segments ----------------------------------------------------------------------------------------------------------

func test_one_segment_per_100_hp_up_to_800_max_hp() -> void:
	assert_eq(InfoPlates.segments(600, 600, _cfg), Vector2i(6, 6))
	assert_eq(InfoPlates.segments(450, 600, _cfg), Vector2i(6, 5), "450 HP fills 5 of 6: a started segment counts")
	assert_eq(InfoPlates.segments(1, 600, _cfg), Vector2i(6, 1))
	assert_eq(InfoPlates.segments(0, 600, _cfg), Vector2i(6, 0))
	assert_eq(InfoPlates.segments(780, 780, _cfg), Vector2i(8, 8), "780 HP = 8 segments")


func test_above_800_max_hp_one_segment_per_200() -> void:
	assert_eq(InfoPlates.hp_per_segment(800, _cfg), 100, "exactly 800 keeps 100 per segment")
	assert_eq(InfoPlates.hp_per_segment(801, _cfg), 200, "above 800 the segment is 200 HP")
	assert_eq(InfoPlates.segments(800, 800, _cfg), Vector2i(8, 8))
	assert_eq(InfoPlates.segments(1000, 1000, _cfg), Vector2i(5, 5), "a Tiger: 1000 HP = 5 segments")
	assert_eq(InfoPlates.segments(730, 1000, _cfg), Vector2i(5, 4))


# --- names, the distance band -----------------------------------------------------------------------------------------------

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


func test_distance_band_rounds_to_the_band_and_keeps_it_inside_the_hysteresis() -> void:
	assert_eq(InfoPlates.band_distance(49.0, 25.0, -1.0, 4.0), 50.0)
	assert_eq(InfoPlates.band_distance(62.0, 25.0, -1.0, 4.0), 50.0, "62 m is still the 50 m band")
	assert_eq(InfoPlates.band_distance(63.0, 25.0, -1.0, 4.0), 75.0)
	# an enemy hovering at the 62.5 m edge does not flip the band while it stays within half a band + hysteresis of the old one
	assert_eq(InfoPlates.band_distance(65.0, 25.0, 50.0, 4.0), 50.0, "kept: 15 m from 50 <= 12.5 + 4")
	assert_eq(InfoPlates.band_distance(66.5, 25.0, 50.0, 4.0), 50.0, "exactly at the limit (16.5 m from 50) is still kept")
	assert_eq(InfoPlates.band_distance(66.6, 25.0, 50.0, 4.0), 75.0, "past it: the next band")
	assert_eq(InfoPlates.band_distance(0.0, 25.0, -1.0, 4.0), 0.0)


# --- content ---------------------------------------------------------------------------------------------------------------

## Enemy plates front 400 / side 150 / rear 20 mm: the gun's flat pen is 140 mm (ADR 0045) -> front no pen, side partial, rear pen.
func _verdict_match() -> Match:
	var m := _match(func(_id: String, d: Dictionary) -> void:
		d["armour"]["front"] = {"mm": 400, "slope_deg": 0}
		d["armour"]["side"] = {"mm": 150, "slope_deg": 0})
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, 0), 180.0)
	return m


func test_an_enemy_plate_colours_each_face_by_your_gun_at_the_band_distance() -> void:
	var m := _verdict_match()
	var c := _plate(m, 1)
	assert_true(c["enemy"])
	assert_eq(c["band_m"], 50.0)
	var a: Array = c["armour"]
	assert_eq([a[0]["label"], a[1]["label"], a[2]["label"]], ["F", "S", "R"])
	assert_eq([a[0]["text"], a[1]["text"], a[2]["text"]], ["400", "150", "20"], "the plate square-on, in mm")
	assert_eq(a[0]["verdict"], StatCards.VERDICT_NONE, "400 mm against 140 mm of pen: no pen (the strike-through)")
	assert_eq(a[1]["verdict"], StatCards.VERDICT_PARTIAL)
	assert_eq(a[2]["verdict"], StatCards.VERDICT_PEN)


func test_the_plate_numbers_are_the_alt_cards_numbers() -> void:
	var m := _verdict_match()
	var c := _plate(m, 1)
	var card := StatCards.card_for(m, 0, 1, SimTestUtil.new_db(), _seen([1]), Vector2.INF)
	for i in 3:
		assert_eq(c["armour"][i]["text"], str(card["armour"][i]["mm"]), "the same effective armour as the ALT card")
	assert_eq(c["armour"][2]["verdict"], card["armour"][2]["verdict"], "the same verdict (the card judges at 50 m too)")


func test_an_ally_plate_has_no_verdicts() -> void:
	var m := _match(Callable(), [[0, "t_med"], [0, "t_med"], [1, "t_med"]], true)
	var c := _plate(m, 1)
	assert_false(c["enemy"])
	assert_eq(c["band_m"], -1.0)
	for a: Dictionary in c["armour"]:
		assert_eq(a["verdict"], "", "allies stay plain")


func test_pen_and_damage_of_the_tanks_own_gun_at_the_reference_range() -> void:
	var m := _verdict_match()
	var c := _plate(m, 1)
	assert_eq(c["gun_text"], "140 / 100", "g_test: flat pen 140 mm, damage 100")
	assert_eq(c["hp_text"], "600")
	assert_eq([c["seg_total"], c["seg_filled"]], [6, 6])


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
	SimTestUtil.place(m, 1, Vector2(0, -20), 180.0)   # 70 m: band 75, front still no pen but the band moved
	assert_eq(_plate(m, 1)["band_m"], 75.0)


func test_an_enemy_plate_follows_the_distance_band() -> void:
	var m := _verdict_match()
	# flat pen 140 mm (ADR 0045): the band moves with the distance, the verdicts do not: the side 150 mm stays a partial at 150 m
	SimTestUtil.place(m, 1, Vector2(0, -100), 180.0)   # 150 m
	var c := _plate(m, 1)
	assert_eq(c["band_m"], 150.0)
	assert_eq(c["armour"][1]["verdict"], StatCards.VERDICT_PARTIAL)
	assert_eq(c["armour"][2]["verdict"], StatCards.VERDICT_PEN)


func _seen(ids: Array[int]) -> SightView:
	var s := SightView.new(0, 0)
	s.seen = ids
	return s


# --- crowding choices ---------------------------------------------------------------------------------------------------------

func test_compact_in_far_zoom_in_compact_mode_and_far_in_third_person() -> void:
	assert_false(InfoPlates.wants_compact("full", 0.5, false, 50.0, _cfg), "default zoom: full")
	assert_true(InfoPlates.wants_compact("full", float(_cfg["far_zoom"]), false, 50.0, _cfg), "far zoom exactly at the threshold: compact")
	assert_true(InfoPlates.wants_compact("full", 1.0, false, 50.0, _cfg))
	assert_true(InfoPlates.wants_compact("compact", 0.0, false, 10.0, _cfg), "the compact setting is compact at any zoom")
	assert_false(InfoPlates.wants_compact("full", 1.0, true, 10.0, _cfg), "third person ignores the wheel zoom")
	assert_true(InfoPlates.wants_compact("full", 0.0, true, float(_cfg["third_person_compact_m"]) + 1.0, _cfg), "far tank in third person")
	assert_false(InfoPlates.wants_compact("full", 0.0, true, float(_cfg["third_person_compact_m"]), _cfg), "exactly at the limit is still full")


func test_the_aimed_tank_is_the_aim_lines_target_else_the_nearest_to_the_reticle() -> void:
	var ids: Array[int] = [1, 2, 3]
	var screens: Array[Vector2] = [Vector2(100, 100), Vector2(300, 100), Vector2(310, 130)]
	assert_eq(InfoPlates.aimed_id(2, ids, screens, Vector2(100, 100), 80.0), 2, "the aim line's target wins")
	assert_eq(InfoPlates.aimed_id(-1, ids, screens, Vector2(305, 110), 80.0), 2, "nearest to the reticle")
	assert_eq(InfoPlates.aimed_id(-1, ids, screens, Vector2(500, 500), 80.0), -1, "none within the radius")
	assert_eq(InfoPlates.aimed_id(9, ids, screens, Vector2(100, 100), 80.0), 1, "a hint that is not drawn is ignored")
	assert_eq(InfoPlates.aimed_id(1, ids, screens, Vector2.INF, 80.0), -1, "no reticle (menu): none")


func test_modes() -> void:
	assert_true(InfoPlates.is_mode("full"))
	assert_true(InfoPlates.is_mode("Compact"))
	assert_true(InfoPlates.is_mode("OFF"))
	assert_false(InfoPlates.is_mode("on"))
	assert_false(InfoPlates.is_mode(""))
	assert_true(InfoPlates.MODES.has(str(_cfg["default_mode"])), "the data default is a mode")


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

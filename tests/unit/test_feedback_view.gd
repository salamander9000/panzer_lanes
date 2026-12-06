extends GutTest
## Feedback in the view: hit marker / hit log texts ([HitFeedback], [HitLog]), the own-damage-only rule (ADR 0048), the Alt switch and the
## forward chevron ([ForwardMarker]). Texts and colours are the data's; the numbers of a hit come from the sim's `shell_hit` event. The Alt
## plate numbers are tested in test_info_plates.gd / test_tank_stats.gd.

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())


func after_each() -> void:
	SimTestUtil.cleanup()


func _hm() -> Dictionary:
	return _db.view("hud")["hit_marker"]


func _hit(result: String, damage: int, r: float) -> Dictionary:
	return {"shell": 1, "owner": 0, "target": 1, "part": "hull", "face": "front", "impact_deg": 10.0, "theta_deg": 10.0,
		"effective_mm": 100.0, "pen": 100.0 * r, "distance": 80.0, "r": r, "result": result, "damage": damage, "hp": 100,
		"point": [0.0, 0.0], "hit_height": 1.0, "over": 0}


# --- hit marker / hit log texts ---------------------------------------------------------------------------------

func test_marker_text_per_result() -> void:
	assert_eq(HitFeedback.marker_text(_hit("pen", 120, 1.3), _hm()), "PEN 120")
	assert_eq(HitFeedback.marker_text(_hit("partial", 54, 0.62), _hm()), "PARTIAL 62 % · 54")
	assert_eq(HitFeedback.marker_text(_hit("chip", 6, 0.3), _hm()), "CHIP · 6")
	assert_eq(HitFeedback.marker_text(_hit("ricochet", 0, 0.9), _hm()), "RICOCHET", "a ricochet shows no numbers")


func test_the_floating_marker_is_the_damage_number_only_and_the_log_keeps_the_words() -> void:   # David 2026-12-06
	assert_eq(HitFeedback.floating_text(_hit("pen", 120, 1.3), _hm()), "120")
	assert_eq(HitFeedback.floating_text(_hit("partial", 54, 0.62), _hm()), "54")
	assert_eq(HitFeedback.floating_text(_hit("chip", 6, 0.3), _hm()), "6")
	assert_eq(HitFeedback.floating_text(_hit("ricochet", 0, 0.9), _hm()), "RICOCHET", "a ricochet keeps its word")
	assert_eq(HitFeedback.floating_text({"target_kind": "tank", "damage": 24, "result": "pen"}, _hm()), "SPLASH 24", "and a blast its text")
	assert_eq(HitFeedback.marker_text(_hit("pen", 120, 1.3), _hm()), "PEN 120", "the hit log text is as before")
	assert_true(HitFeedback.log_line(_hit("partial", 54, 0.62), "You", "Tiger I", _hm(), _db.view("hud")["hit_log"]).contains("PARTIAL 62 % · 54"))


func test_number_colours_by_result_and_side() -> void:
	var skin := HudSkin.new()
	skin.load_data(HudSkin.read_data())
	for theme_id in ["faction_german", "faction_allied", "map_table"]:
		skin.force_theme(theme_id)
		var cfg := _hm()
		assert_eq(HitFeedback.number_color("pen", false, cfg, skin), skin.color("pen"), "%s: dealt pen is the green" % theme_id)
		assert_eq(HitFeedback.number_color("pen", true, cfg, skin), ViewUtil.color(cfg["taken_pen_color"]), "taken pen is red")
		assert_gt(ViewUtil.color(cfg["taken_pen_color"]).r, ViewUtil.color(cfg["taken_pen_color"]).g * 2.0, "and it is red")
		for taken in [false, true]:
			assert_eq(HitFeedback.number_color("partial", taken, cfg, skin), skin.color("partial_high"), "partial is yellow either way")
			assert_eq(HitFeedback.number_color("chip", taken, cfg, skin), skin.color("chip"), "chip is grey either way")
		assert_ne(HitFeedback.number_color("pen", false, cfg, skin), HitFeedback.number_color("pen", true, cfg, skin))


func test_marker_text_without_numbers_is_just_the_word() -> void:
	var cfg := (_hm() as Dictionary).duplicate(true)
	cfg["show_numbers"] = false
	assert_eq(HitFeedback.marker_text(_hit("partial", 54, 0.62), cfg), "PARTIAL")
	assert_eq(HitFeedback.marker_text(_hit("pen", 120, 1.3), cfg), "PEN")


func test_partial_never_reads_100_percent() -> void:
	# r just under 1 rounds to 100 % but a partial is not a pen: it shows 99 %
	assert_eq(HitFeedback.marker_text(_hit("partial", 90, 0.9996), _hm()), "PARTIAL 99 % · 90")
	# the lowest partial and the exact border to a pen
	assert_eq(HitFeedback.marker_text(_hit("partial", 30, 0.6), _hm()), "PARTIAL 60 % · 30")
	assert_eq(HitFeedback.marker_text(_hit("pen", 100, 1.0), _hm()), "PEN 100", "r exactly 1 is a pen")


func test_template_placeholders() -> void:
	var d := _hit("partial", 54, 0.624)
	assert_eq(HitFeedback.fill("{name}|{damage}|{pct}|{pen}|{eff}", d, "X"), "X|54|62|62|100")


func test_log_line_and_generic_line() -> void:
	var log_cfg: Dictionary = _db.view("hud")["hit_log"]
	var line := HitFeedback.log_line(_hit("partial", 54, 0.62), "You", "Pz IV G", _hm(), log_cfg)
	assert_eq(line, "You -> Pz IV G   hull front   PARTIAL 62 % · 54")
	var generic := HitFeedback.log_line(_hit("pen", 120, 1.3), "You", "?", _hm(), log_cfg, true)
	assert_eq(generic, "You -> ?   HIT", "a blind hit tells no part, face or numbers")


func test_hit_log_keeps_the_last_lines_and_fades() -> void:
	var hud_cfg := (_db.view("hud") as Dictionary).duplicate(true)
	var log: HitLog = autofree(HitLog.new())
	log.setup(hud_cfg)
	var n: int = hud_cfg["hit_log"]["max_lines"]
	for i in n + 3:
		log.add("line %d" % i, Color.WHITE)
	var lines := log.lines()
	assert_eq(lines.size(), n, "only the last max_lines")
	assert_eq(lines[0]["text"], "line 3", "oldest dropped first")
	assert_almost_eq(float(lines[n - 1]["alpha"]), 1.0, 1e-6, "a new line is fully visible")
	log._process(float(hud_cfg["hit_log"]["duration_s"]) - float(hud_cfg["hit_log"]["fade_s"]) * 0.5)
	assert_almost_eq(float(log.lines()[0]["alpha"]), 0.5, 1e-4, "half way through the fade")
	log._process(100.0)
	assert_eq(log.lines().size(), 0, "old lines are gone")


func test_hit_log_can_be_switched_off() -> void:
	var hud_cfg := (_db.view("hud") as Dictionary).duplicate(true)
	hud_cfg["hit_log"]["enabled"] = false
	var log: HitLog = autofree(HitLog.new())
	log.setup(hud_cfg)
	log.add("x", Color.WHITE)
	assert_eq(log.lines().size(), 0)


## A started duel as in test_fair_view: player (0, 60) facing north, enemy (0, -60), 120 m apart = out of the 100 m sight.
func _duel() -> Node:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	await get_tree().process_frame
	duel._seed_arg = 3
	duel._start_panel._range.select(2)   # the long preset: the 100 m sight these view tests were written for (the default is 50 m, ADR 0045)
	duel._on_start_requested("pz4h", "m4_75", "headon", "still")
	return duel


func test_hud_marker_and_log_for_a_seen_hit_and_a_blind_hit() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	var ev := SimEvent.new(1, &"shell_hit", _hit("partial", 54, 0.62))
	hud.on_step([ev] as Array[SimEvent])   # the enemy is 120 m away: unseen, our own shot -> generic
	assert_eq(hud._markers[0]["text"], _hm()["generic_text"], "blind hit: only 'HIT'")
	var generic_lines: Array[Dictionary] = hud._alt.hit_log().lines()
	assert_eq(generic_lines[0]["text"], "You -> ?   HIT", "and the log does not name the enemy either")
	duel._match.state.tanks[1].pos = Vector2(0, 0)
	duel._match.state.tanks[1].prev_pos = Vector2(0, 0)
	duel._sight.refresh(duel._match.state)
	hud._markers.clear()
	hud.on_step([ev] as Array[SimEvent])
	assert_eq(hud._markers[0]["text"], "54", "the floating marker: the damage number only")
	var skin := HudSkin.shared()
	assert_eq(hud._markers[0]["text_color"], skin.color("partial_high"), "yellow for a partial you deal")
	var lines: Array[Dictionary] = hud._alt.hit_log().lines()
	assert_eq(lines.size(), 2)
	assert_true(String(lines[1]["text"]).begins_with("You -> "), "own hit")
	assert_true(String(lines[1]["text"]).ends_with("hull front   PARTIAL 62 % · 54"), String(lines[1]["text"]))


func test_log_line_of_a_hit_taken_names_the_shooter_you() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	duel._match.state.tanks[1].pos = Vector2(0, 40)   # in sight
	duel._match.state.tanks[1].prev_pos = Vector2(0, 40)
	duel._sight.refresh(duel._match.state)
	var d := _hit("pen", 120, 1.4)
	d["owner"] = 1
	d["target"] = 0
	hud.on_step([SimEvent.new(1, &"shell_hit", d)] as Array[SimEvent])
	var text: String = hud._alt.hit_log().lines()[0]["text"]
	assert_true(text.ends_with("-> You   hull front   PEN 120"), text)


func test_alt_plates_follow_the_key_and_the_flag() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	assert_false(hud.stats_wanted(), "off by default")
	Input.action_press(&"show_stats")
	assert_true(hud.stats_wanted(), "Alt held")
	Input.action_release(&"show_stats")
	assert_false(hud.stats_wanted())
	hud.stats_forced = true
	assert_true(hud.stats_wanted(), "--show-stats")
	hud.menu_open = true
	assert_false(hud.stats_wanted(), "not over a menu")


# --- own damage only (ADR 0048) ------------------------------------------------------------------------------------

func test_is_own_hit_needs_the_own_tank_as_shooter_or_target() -> void:
	assert_true(HitFeedback.is_own_hit(0, 1, 0), "you shot someone")
	assert_true(HitFeedback.is_own_hit(1, 0, 0), "someone shot you")
	assert_true(HitFeedback.is_own_hit(-1, 0, 0), "a wave unit shot you")
	assert_true(HitFeedback.is_own_hit(0, -1, 0), "you shot a wave unit or a structure")
	assert_false(HitFeedback.is_own_hit(1, 2, 0), "two other tanks")
	assert_false(HitFeedback.is_own_hit(2, -1, 0), "another tank shot a unit")
	assert_false(HitFeedback.is_own_hit(-1, 3, 0), "a unit shot another tank")
	assert_false(HitFeedback.is_own_hit(-1, -1, 0), "unit on unit")


func test_hits_between_other_tanks_show_no_marker_and_no_log_line() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	# make a third tank id exist in the event: tank 0 = us, tank 1 = the enemy; a hit by tank 1 on tank 1 stands for "not ours"
	var d := _hit("pen", 120, 1.4)
	d["owner"] = 1
	d["target"] = 1
	duel._match.state.tanks[1].pos = Vector2(0, 0)
	duel._match.state.tanks[1].prev_pos = Vector2(0, 0)
	duel._sight.refresh(duel._match.state)
	hud.on_step([SimEvent.new(1, &"shell_hit", d)] as Array[SimEvent])
	assert_eq(hud._markers.size(), 0, "no floating text for a hit between other tanks")
	assert_eq(hud._alt.hit_log().lines().size(), 0, "and no log line")
	d["owner"] = 0
	hud.on_step([SimEvent.new(1, &"shell_hit", d)] as Array[SimEvent])
	assert_eq(hud._markers.size(), 1, "the same hit shot by you shows")
	assert_eq(hud._alt.hit_log().lines().size(), 1)


func test_a_hit_on_a_wave_unit_shows_only_for_your_own_shot() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	var d := _hit("pen", 80, 1.2)
	d["target"] = -1
	d["unit"] = 0
	d["owner"] = 1   # another tank's shot
	hud.on_step([SimEvent.new(1, &"shell_hit", d)] as Array[SimEvent])
	assert_eq(hud._markers.size(), 0, "an ally's shot at a creep shows nothing")
	d["owner"] = 0
	hud.on_step([SimEvent.new(1, &"shell_hit", d)] as Array[SimEvent])
	assert_eq(hud._markers.size(), 1, "your own shot at a creep shows")


# --- the hit marker stack is capped (ADR 0048 polish) -----------------------------------------------------------------

func test_a_stack_takes_the_next_row_and_drops_the_oldest_when_full() -> void:
	assert_eq(HitFeedback.next_slot([], 4), {"slot": 0, "drop": -1}, "the first marker of a place is the lowest row")
	assert_eq(HitFeedback.next_slot([0], 4), {"slot": 1, "drop": -1})
	assert_eq(HitFeedback.next_slot([0, 1, 2], 4), {"slot": 3, "drop": -1}, "the last free row")
	assert_eq(HitFeedback.next_slot([0, 1, 2, 3], 4), {"slot": 3, "drop": 0}, "full: the oldest goes, the new one takes the top row")
	assert_eq(HitFeedback.next_slot([1, 2, 3], 4)["slot"], 3, "a gap below does not push the new row above the cap")
	assert_eq(HitFeedback.next_slot([0, 1], 1), {"slot": 0, "drop": 0}, "a one-row stack keeps only the newest")


func test_a_flurry_on_one_place_stays_four_rows_in_one_column_and_on_screen() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	duel._match.state.tanks[1].pos = Vector2(0, 0)   # in sight
	duel._match.state.tanks[1].prev_pos = Vector2(0, 0)
	duel._sight.refresh(duel._match.state)
	duel._render(0.0, 0.0)
	var cap := int(_hm()["max_stack"])
	assert_gt(cap, 0)
	for i in 30:   # an autocannon flurry on one target: every hit lands within the stack radius
		var d := _hit("pen", 21, 1.4)
		d["shell"] = 100 + i
		d["point"] = [float(i % 3) * 0.2, 0.0]   # a hand's width apart
		hud.on_step([SimEvent.new(1, &"shell_hit", d)] as Array[SimEvent])
	assert_lte(hud._markers.size(), cap, "never more rows than max_stack")
	var slots: Array[int] = []
	for m: Dictionary in hud._markers:
		slots.append(int(m["slot"]))
	slots.sort()
	assert_eq(slots, range(cap).slice(0, hud._markers.size()), "rows 0 .. n-1, none twice")
	assert_eq(hud._alt.hit_log().lines().size(), mini(30, int(_db.view("hud")["hit_log"]["max_lines"])), "the log still takes every hit")
	hud.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame   # the column and the top clamp are decided while drawing
	var xs: Array[float] = []
	for m: Dictionary in hud._markers:
		xs.append(float(m["col_x"]))
	assert_gt(xs.size(), 1, "a stack to look at")
	assert_gt(hud._drawn.size(), 1, "and it was drawn")
	for x in xs:
		assert_eq(x, xs[0], "all rows start at the same x")
	for box: Rect2 in hud._drawn:
		assert_gte(box.position.y, 0.0, "never above the top of the screen")


## The plate rect of a drawn marker box (the box plus the pad the plate adds), as `_draw_hit_markers` draws it.
func _plate_of(box: Rect2) -> Rect2:
	var pad := float(_hm()["plate_pad_px"])
	return Rect2(box.position - Vector2(pad, pad * 0.5), box.size + Vector2(pad * 2.0, pad))


## Counts, over [param boxes], the largest group of plates that touch or overlap each other (a column / stack of rows).
func _largest_stack(boxes: Array[Rect2]) -> int:
	var grown: Array[Rect2] = []
	for b in boxes:
		grown.append(_plate_of(b).grow(2.0))
	var seen: Array[bool] = []
	seen.resize(boxes.size())
	seen.fill(false)
	var best := 0
	for i in boxes.size():
		if seen[i]:
			continue
		var stack: Array[int] = [i]
		seen[i] = true
		var n := 0
		while not stack.is_empty():
			var a: int = stack.pop_back()
			n += 1
			for j in boxes.size():
				if not seen[j] and grown[a].intersects(grown[j]):
					seen[j] = true
					stack.append(j)
		best = maxi(best, n)
	return best


func test_a_long_flurry_never_draws_more_than_the_cap_in_a_column_and_the_rows_never_overlap() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	duel._match.state.tanks[1].pos = Vector2(0, 0)
	duel._match.state.tanks[1].prev_pos = Vector2(0, 0)
	duel._sight.refresh(duel._match.state)
	duel._cam.zoom = 1.0   # fully out: a 4 m stack radius is only a few dozen pixels, so stacks of neighbouring places run into one column
	duel._cam.reset()
	duel._render(0.0, 0.0)
	var cap := int(_hm()["max_stack"])
	var dur := float(_hm()["duration_s"])
	var worst := 0
	var overlaps := 0
	# hits every 0.12 s for 3 s (an autocannon on one target, the oldest rows fading while new ones arrive); a second place 4.6 m away (just outside the stack radius) that lands in the same screen column
	for i in 26:
		var d := _hit("pen", 21 + i, 1.4)
		d["shell"] = 200 + i
		d["point"] = [0.0, 0.0] if i % 2 == 0 else [0.0, 4.6]
		hud.on_step([SimEvent.new(1, &"shell_hit", d)] as Array[SimEvent])
		hud._process(0.12)
		hud.queue_redraw()
		await get_tree().process_frame
		var boxes: Array[Rect2] = []
		boxes.assign(hud._drawn)
		worst = maxi(worst, _largest_stack(boxes))
		for a in boxes.size():
			for b in range(a + 1, boxes.size()):
				if _plate_of(boxes[a]).intersects(_plate_of(boxes[b])):
					overlaps += 1
	gut.p("largest stack %d (cap %d), overlapping pairs %d, fade %.1f s" % [worst, cap, overlaps, dur])
	assert_lte(worst, cap, "never more than max_stack plates in one column, fading ones included")
	assert_eq(overlaps, 0, "no two plates overlap")


func test_touching_rows_from_different_places_are_one_column_and_capped_together() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	var cap := int(_hm()["max_stack"])
	var pad := float(_hm()["plate_pad_px"])
	var step := 22.5 + pad * 2.0 + 2.0   # the pitch the layout gives rows that were pushed apart
	hud._markers.clear()
	var rows: Array[Dictionary] = []
	for i in 7:   # seven rows in one column, each a marker of its own place (the oldest first), and one row far away
		var m := {"id": i}
		hud._markers.append(m)
		rows.append({"m": m, "box": Rect2(400.0, 600.0 - float(i) * step, 80.0, 22.5)})
	var far := {"id": 99}
	hud._markers.append(far)
	rows.append({"m": far, "box": Rect2(400.0, 100.0, 80.0, 22.5)})
	assert_true(hud._cap_marker_columns(rows, cap), "something was removed")
	assert_eq(hud._markers.size(), cap + 1, "the column keeps max_stack rows, the far row is its own column")
	assert_true(hud._markers.has(far))
	for i in range(0, 7 - cap):
		assert_false(hud._markers.has(rows[i]["m"]), "the oldest rows go first: %d" % i)
	for i in range(7 - cap, 7):
		assert_true(hud._markers.has(rows[i]["m"]), "the newest rows stay: %d" % i)
	assert_false(hud._cap_marker_columns(rows.slice(7 - cap), cap), "a column at the cap is left alone")


# --- the hit flash on the screen edge (ADR 0048) -------------------------------------------------------------------

func test_edge_flash_finds_the_edge_the_direction_meets() -> void:
	var rect := Rect2(10, 10, 980, 580)   # the inset screen
	var down := HitFeedback.edge_flash(Vector2(500, 300), Vector2.DOWN, rect, 100.0)
	assert_eq(down["pos"], Vector2(500, 590))
	assert_eq(down["normal"], Vector2.DOWN)
	var left := HitFeedback.edge_flash(Vector2(500, 300), Vector2.LEFT, rect, 100.0)
	assert_eq(left["pos"], Vector2(10, 300))
	assert_eq(left["normal"], Vector2.LEFT)
	var diag := HitFeedback.edge_flash(Vector2(500, 300), Vector2(1, 1).normalized(), rect, 100.0)
	assert_eq(diag["normal"], Vector2.DOWN, "the bottom edge is nearer (290 against 490)")
	assert_almost_eq((diag["pos"] as Vector2).y, 590.0, 1e-3)


func test_edge_flash_stays_off_the_corners_and_handles_an_origin_outside() -> void:
	var rect := Rect2(10, 10, 980, 580)
	var corner := HitFeedback.edge_flash(Vector2(500, 300), Vector2(1, 0.5).normalized(), rect, 100.0)   # towards the lower right, past the bar's reach of the corner
	var p: Vector2 = corner["pos"]
	assert_eq(corner["normal"], Vector2.RIGHT, "the right edge is met first")
	assert_lte(p.y, 590.0 - 100.0 + 1e-3, "kept half a bar from the corner along the edge")
	var outside := HitFeedback.edge_flash(Vector2(-300, 300), Vector2.RIGHT, rect, 100.0)
	assert_eq(outside["normal"], Vector2.RIGHT, "an origin off screen is taken at its nearest inside point")
	assert_eq((outside["pos"] as Vector2).x, 990.0)


func test_a_hit_by_an_enemy_flashes_the_edge_seen_or_not_and_an_ally_or_a_third_party_does_not() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	duel._render(0.0, 0.0)
	duel._match.state.tanks[1].pos = Vector2(0, 0)   # in sight
	duel._match.state.tanks[1].prev_pos = Vector2(0, 0)
	duel._sight.refresh(duel._match.state)
	var fire := {"shell": 5, "tank": 1, "dir": [0.0, 1.0], "pos": [0.0, 0.0], "ammo": "ap"}
	hud.on_step([SimEvent.new(1, &"shot_fired", fire)] as Array[SimEvent])
	var d := _hit("pen", 120, 1.4)
	d["shell"] = 5
	d["owner"] = 1
	d["target"] = 0
	hud.on_step([SimEvent.new(1, &"shell_hit", d)] as Array[SimEvent])
	assert_eq(hud._hit_dirs.size(), 1, "the shooter is in sight and the own tank is hit: the flash shows anyway")
	var dur := float(_db.view("hud")["hit_direction"]["duration_s"])
	assert_lte(dur, 1.0, "a short fade")
	assert_almost_eq(float(hud._hit_dirs[0]["ttl"]), dur, 1e-5)


# --- forward marker -----------------------------------------------------------------------------------------------

func test_forward_marker_scale_keeps_a_minimum_on_screen() -> void:
	assert_eq(ForwardMarker.scale_for(1.4, 40.0, 14.0), 1.0, "big enough at 40 px / m (56 px)")
	assert_almost_eq(ForwardMarker.scale_for(1.4, 5.0, 14.0), 2.0, 1e-5, "7 px long: doubled")
	assert_eq(ForwardMarker.scale_for(1.4, 0.0, 14.0), 1.0, "behind the camera: unchanged")


func test_chevron_points_forward_and_marker_hides_when_dead() -> void:
	var cfg: Dictionary = _db.view("hud")["forward_marker"]
	var mesh := ForwardMarker.chevron_mesh(float(cfg["size_m"]), float(cfg["thickness_m"]))
	var aabb := mesh.get_aabb()
	assert_lt(aabb.position.z, -float(cfg["size_m"]) * 0.9, "the tip is at -z (forward)")
	assert_almost_eq(aabb.end.z, 0.0, float(cfg["thickness_m"]), "the base is at the origin")
	assert_almost_eq(aabb.size.y, 0.0, 1e-4, "flat on the ground")
	var m: ForwardMarker = autofree(ForwardMarker.new())
	m.setup(cfg, 6.0)
	assert_almost_eq(m.position.z, -(3.0 + float(cfg["ahead_m"])), 1e-5, "beyond the nose")
	m.update(true, 40.0)
	assert_true(m.visible)
	m.update(false, 40.0)
	assert_false(m.visible, "own tank dead")
	var off := cfg.duplicate(true)
	off["enabled"] = false
	var m2: ForwardMarker = autofree(ForwardMarker.new())
	m2.setup(off, 6.0)
	m2.update(true, 40.0)
	assert_false(m2.visible, "switched off in the data")


func test_duel_own_tank_carries_the_forward_marker() -> void:
	var duel := await _duel()
	var own: TankView = duel._views[0]
	var fm: ForwardMarker = null
	for c in own.hull_root.get_children():
		if c is ForwardMarker:
			fm = c
	assert_not_null(fm, "a child of the own hull")
	duel._render(0.0, 0.0)
	assert_true(fm.visible)
	var enemy: TankView = duel._views[1]
	for c in enemy.hull_root.get_children():
		assert_false(c is ForwardMarker, "own tank only")
	duel._match.state.tanks[0].alive = false
	duel._render(0.0, 0.0)
	assert_false(fm.visible, "hidden when dead")


func test_hud_drops_the_spread_sample_cache_on_bind_and_unbind() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	hud._spread = {"status": "clear"}
	hud._spread_key = [1]
	hud.unbind()
	assert_true(hud._spread.is_empty() and hud._spread_key.is_empty(), "unbind clears it")
	hud._spread = {"status": "clear"}
	hud._spread_key = [1]
	duel._start_panel._range.select(2)   # the long preset: the 100 m sight these view tests were written for (the default is 50 m, ADR 0045)
	duel._on_start_requested("pz4h", "m4_75", "headon", "still")   # a new match binds again
	assert_true(hud._spread.is_empty() and hud._spread_key.is_empty(), "bind starts clean")


func test_the_floating_number_is_green_when_dealt_and_red_when_taken_and_grey_for_a_chip() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	duel._match.state.tanks[1].pos = Vector2(0, 40)   # in sight, so the hit shows
	duel._match.state.tanks[1].prev_pos = Vector2(0, 40)
	duel._sight.refresh(duel._match.state)
	var skin := HudSkin.shared()
	var dealt := _hit("pen", 96, 1.3)   # owner 0 (you) -> target 1
	hud.on_step([SimEvent.new(1, &"shell_hit", dealt)] as Array[SimEvent])
	assert_eq(hud._markers[0]["text"], "96")
	assert_eq(hud._markers[0]["text_color"], skin.color("pen"), "dealt pen: green")
	hud._markers.clear()
	var taken := _hit("pen", 40, 1.3)
	taken["owner"] = 1
	taken["target"] = 0
	hud.on_step([SimEvent.new(2, &"shell_hit", taken)] as Array[SimEvent])
	assert_eq(hud._markers[0]["text"], "40")
	assert_eq(hud._markers[0]["text_color"], ViewUtil.color(_hm()["taken_pen_color"]), "taken pen: red")
	hud._markers.clear()
	taken["result"] = "chip"
	taken["damage"] = 6
	hud.on_step([SimEvent.new(3, &"shell_hit", taken)] as Array[SimEvent])
	assert_eq(hud._markers[0]["text"], "6")
	assert_eq(hud._markers[0]["text_color"], skin.color("chip"), "taken chip: grey")
	hud._markers.clear()
	var bounce := _hit("ricochet", 0, 0.9)
	hud.on_step([SimEvent.new(4, &"shell_hit", bounce)] as Array[SimEvent])
	assert_eq(hud._markers[0]["text"], "RICOCHET", "a ricochet is unchanged")
	assert_eq(hud._markers[0]["text_color"], skin.color("text"))

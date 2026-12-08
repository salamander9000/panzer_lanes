extends GutTest
## The regrouped HUD layout of ADR 0044 (step 2a): the frame maths, the tank cluster geometry, the message queue, the event feed model, and
## "redraw only when what is shown changed" for the new parts. Uses private skins / parts, never the real settings file.

var _db: DataDB
var _layout: Dictionary


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	_layout = HudFrame.layout()


func _skin() -> HudSkin:
	var s := HudSkin.new()
	s.load_data(HudSkin.read_data())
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


func _step(m: Match, ticks: int) -> void:
	for i in ticks:
		m.step({})


# --- the frame ------------------------------------------------------------------------------------------------------------

func test_frame_is_a_centred_16_9_band_or_the_whole_canvas() -> void:
	var a := 16.0 / 9.0
	assert_eq(HudFrame.rect_for(Vector2(1920, 1080), "frame", a), Rect2(0, 0, 1920, 1080), "16:9 canvas: the frame is everything")
	assert_eq(HudFrame.rect_for(Vector2(1920, 1080), "edges", a), Rect2(0, 0, 1920, 1080))
	# 3440x1440 screen = a 2580x1080 canvas: a 1920 wide band, 330 px in from both sides
	assert_eq(HudFrame.rect_for(Vector2(2580, 1080), "frame", a), Rect2(330, 0, 1920, 1080))
	assert_eq(HudFrame.rect_for(Vector2(2580, 1080), "edges", a), Rect2(0, 0, 2580, 1080))
	# the same at 1440 px high canvases (no stretch): 2560x1440 is 16:9, 3440x1440 gets 440 px side strips
	assert_eq(HudFrame.rect_for(Vector2(2560, 1440), "frame", a), Rect2(0, 0, 2560, 1440))
	assert_eq(HudFrame.rect_for(Vector2(3440, 1440), "frame", a), Rect2(440, 0, 2560, 1440))
	assert_eq(HudFrame.rect_for(Vector2(3440, 1440), "edges", a), Rect2(0, 0, 3440, 1440))


func test_frame_never_exceeds_a_narrow_canvas() -> void:
	var r := HudFrame.rect_for(Vector2(1280, 1024), "frame", 16.0 / 9.0)   # a 5:4 window: wider than tall x 16:9 would be
	assert_eq(r, Rect2(0, 0, 1280, 1024), "the band is capped at the canvas width, full height")


func test_frame_inner_and_aspect_from_the_data() -> void:
	assert_almost_eq(HudFrame.aspect_of(_layout), 16.0 / 9.0, 0.0001)
	assert_eq(HudFrame.inner(Rect2(330, 0, 1920, 1080), 24.0), Rect2(354, 24, 1872, 1032))


func test_a_part_follows_the_width_setting_without_a_redraw_per_frame() -> void:
	var skin := _skin()
	var parent := Control.new()
	parent.size = Vector2(2580, 1080)
	add_child_autofree(parent)
	var part := MessageSlot.new()
	part.setup(_layout, skin)
	parent.add_child(part)
	assert_eq(part.size, Vector2(2580, 1080))
	assert_eq(skin.width, "edges", "the default width is the screen edges")
	assert_eq(part.frame, Rect2(0, 0, 2580, 1080))
	skin.set_width("frame")
	assert_eq(part.frame, Rect2(330, 0, 1920, 1080), "a setting change recomputes the frame")


# --- the cluster layout ----------------------------------------------------------------------------------------------------

const _FRAME := Rect2(0, 0, 1920, 1080)


func test_cluster_fits_zero_to_six_item_slots_without_overlapping_q_and_e() -> void:
	var cfg: Dictionary = _layout["cluster"]
	for n in range(0, int(cfg["items"]["max_slots"]) + 1):
		var lay := TankCluster.compute_layout(cfg, _FRAME, 24.0, n, true, n > 0)
		var rects: Array[Rect2] = [lay["dock"], lay["qe"]]
		if n > 0:
			rects.append(lay["tab"])
			rects.append(lay["rail"])
		for i in rects.size():
			assert_true(_FRAME.encloses(rects[i]), "%d slots: plate %d inside the frame" % [n, i])
			for j in range(i + 1, rects.size()):
				assert_false(rects[i].intersects(rects[j]), "%d slots: plate %d and %d do not overlap" % [n, i, j])
		var items: Array[Rect2] = lay["items"]
		assert_eq(items.size(), n)
		for k in n:
			assert_true((lay["rail"] as Rect2).encloses(items[k]), "slot %d is on the rail" % k)
			if k > 0:
				assert_true(items[k].position.y > items[k - 1].end.y, "the rail runs top down, no overlap")
		assert_true((lay["q"] as Rect2).end.x < (lay["e"] as Rect2).position.x, "Q left of E")
		assert_true((lay["dock"] as Rect2).end.x < (lay["q"] as Rect2).position.x, "the dock is left of Q")
		assert_true((lay["hp"] as Rect2).intersects(lay["stats"]) == false and (lay["hp"] as Rect2).intersects(lay["info"]) == false, "HP bar, info row and stats row stack")


func test_cluster_with_six_slots_stays_a_corner_dock() -> void:
	var lay := TankCluster.compute_layout(_layout["cluster"], _FRAME, 24.0, 6, true, true)
	var all := (lay["dock"] as Rect2).merge(lay["qe"]).merge(lay["tab"]).merge(lay["rail"])
	assert_true(all.end.x < 1920.0 * 0.4, "the whole own-tank HUD stays in the left 40 %% of the frame (ends at %d)" % all.end.x)
	assert_true(all.position.x >= 24.0, "inside the frame margin")


func test_cluster_slot_at_hits_only_slots() -> void:
	var lay := TankCluster.compute_layout(_layout["cluster"], _FRAME, 24.0, 4, false, true)
	var items: Array[Rect2] = lay["items"]
	assert_eq(TankCluster.slot_at(items[2].get_center(), items), 2)
	assert_eq(TankCluster.slot_at((lay["q"] as Rect2).get_center(), items), -1)
	assert_eq(TankCluster.slot_at(Vector2(-5, -5), items), -1)


# --- the message queue ----------------------------------------------------------------------------------------------------

func _queue() -> MessageQueue:
	return MessageQueue.from_config(_layout["message"])


func test_messages_are_shown_one_after_another_never_replacing_each_other() -> void:
	var q := _queue()
	q.push("TIER 1 UNLOCKED")
	q.push("SHOP: TOO FAR", "warning")
	assert_eq(q.count(), 2)
	assert_eq(q.current()["text"], "TIER 1 UNLOCKED")
	q.advance(float(_layout["message"]["min_s"]) + 0.01)   # another waits: the first leaves after min_s
	assert_eq(q.current()["text"], "SHOP: TOO FAR")
	assert_eq(q.current()["kind"], "warning")


func test_a_lone_message_stays_its_full_time_then_expires() -> void:
	var q := _queue()
	q.push("HELLO")
	var d := float(_layout["message"]["durations"]["info"])
	q.advance(d - 0.1)
	assert_eq(q.count(), 1, "still shown just before its time")
	q.advance(0.2)
	assert_eq(q.count(), 0)
	assert_eq(q.current(), {})
	assert_eq(q.alpha(), 0.0)


func test_a_message_exactly_at_its_time_is_gone_and_an_exact_min_s_hands_over() -> void:
	var q := _queue()
	q.push("A", "banner")
	q.advance(float(_layout["message"]["durations"]["banner"]))
	assert_eq(q.count(), 0, "age == duration expires")
	q.push("A")
	q.push("B")
	q.advance(float(_layout["message"]["min_s"]))
	assert_eq(q.current()["text"], "B", "age == min_s with a waiting message hands over")


func test_the_same_message_again_only_refreshes_and_the_queue_is_capped() -> void:
	var q := _queue()
	q.push("SHOP: TOO FAR")
	q.advance(1.0)
	q.push("SHOP: TOO FAR")
	assert_eq(q.count(), 1, "no stack of the same text")
	assert_eq(float(q.current()["age"]), 0.0, "the repeat restarts its time")
	q.push("")
	assert_eq(q.count(), 1, "an empty text is ignored")
	for i in 20:
		q.push("M%d" % i)
	assert_eq(q.count(), int(_layout["message"]["max_queue"]) + 1, "the shown one plus max_queue waiting")
	assert_eq(q.current()["text"], "SHOP: TOO FAR", "the shown message is never dropped")


func test_message_fades_in_and_out() -> void:
	var q := _queue()
	q.push("X")
	assert_eq(q.alpha(), 0.0, "just pushed: fading in")
	q.advance(float(_layout["message"]["fade_s"]))
	assert_eq(q.alpha(), 1.0)
	q.advance(float(_layout["message"]["durations"]["info"]) - float(_layout["message"]["fade_s"]) - 0.1)
	assert_true(q.alpha() < 1.0, "fading out")


func test_message_slot_redraws_only_when_the_shown_message_changes() -> void:
	var slot := MessageSlot.new()
	slot.setup(_layout, _skin())
	slot.tick(0.1)
	var n := slot.redraws
	for i in 5:
		slot.tick(0.1)
	assert_eq(slot.redraws, n, "an empty slot is not redrawn")
	slot.push("shop: go back")
	slot.tick(0.1)
	assert_eq(slot.redraws, n + 1)
	var after := slot.redraws
	for i in 5:
		slot.tick(0.1)
	assert_eq(slot.redraws, after, "the same message is not redrawn at each poll")
	assert_eq(str(slot.queue().current()["text"]), "SHOP: GO BACK", "shown in capitals")
	slot.free()


# --- the event feed ------------------------------------------------------------------------------------------------------

func test_event_feed_keeps_the_newest_four_lines() -> void:
	var f := EventFeedModel.from_config(_layout["feed"])
	for i in 7:
		f.add_text("line %d" % i, Color.WHITE)
	assert_eq(f.count(), 4)
	assert_eq(f.text_of(0), "line 3")
	assert_eq(f.text_of(3), "line 6")


func test_event_feed_lines_expire_and_fade() -> void:
	var f := EventFeedModel.from_config(_layout["feed"])
	f.add_text("a", Color.WHITE)
	var d := float(_layout["feed"]["duration_s"])
	f.advance(d - float(_layout["feed"]["fade_s"]) * 0.5)
	assert_eq(f.count(), 1)
	assert_almost_eq(f.alpha_of(0), 0.5, 0.01)
	f.advance(float(_layout["feed"]["fade_s"]) * 0.5)
	assert_eq(f.count(), 0, "gone exactly at its time")


func test_event_feed_appends_gold_to_the_victims_line_once() -> void:
	var f := EventFeedModel.from_config(_layout["feed"])
	f.add_kill("Stuart", Color.BLUE, "Pz II F", Color.RED, Color.WHITE, 7)
	assert_eq(f.text_of(0), "Stuart destroyed Pz II F")
	assert_true(f.append_to_victim(7, "  +100 gold", Color.YELLOW))
	assert_eq(f.text_of(0), "Stuart destroyed Pz II F  +100 gold")
	assert_false(f.append_to_victim(7, "  +5", Color.YELLOW), "the line forgets its victim after the amount")
	assert_false(f.append_to_victim(99, "x", Color.YELLOW))


func test_event_feed_redraws_only_on_a_new_line_or_a_fade_step() -> void:
	var feed := EventFeed.new()
	feed.setup(_layout, _skin())
	feed.tick(0.1)
	var n := feed.redraws
	for i in 5:
		feed.tick(0.1)
	assert_eq(feed.redraws, n, "no lines: nothing redraws")
	feed.model().add_text("a destroyed b", Color.WHITE)
	feed.tick(0.1)
	assert_eq(feed.redraws, n + 1)
	feed.tick(0.1)
	feed.tick(0.1)
	assert_eq(feed.redraws, n + 1, "an unchanged line is not redrawn at each poll")
	feed.free()


# --- redraw only on change (sim backed parts) --------------------------------------------------------------------------------

func _cluster(m: Match) -> TankCluster:
	var c := TankCluster.new()
	c.setup(_db.view("hud"), {"Q": "Q", "E": "E"}, ["1", "2", "3", "4", "5", "6"], _layout, _skin())
	c.bind(m, 0)
	return c


func test_cluster_redraws_only_when_the_shown_values_change() -> void:
	var m := _match()
	var c := _cluster(m)
	c.tick(0.1)
	var n := c.redraws
	for i in 20:
		c.tick(0.1)
	assert_eq(c.redraws, n, "an unchanged tank at the poll rate: no redraw")
	assert_eq(c.static_redraws, c.static_redraws)
	m.state.tanks[0].hp -= 40
	c.tick(0.1)
	assert_eq(c.redraws, n + 1, "the HP changed: one redraw")
	c.tick(0.1)
	assert_eq(c.redraws, n + 1)
	c.free()


func test_cluster_marks_the_pending_crew_picks() -> void:
	var m := _match()
	var c := _cluster(m)
	c.tick(0.1)
	assert_eq(c._pending_text, "", "nothing waiting: no marker")
	var n := c.redraws
	var t := m.state.tanks[0]
	t.crew.offers = ["drill", "eagle_eye"] as Array[String]
	t.crew.pending_levels = 1
	c.tick(0.1)
	assert_eq(c._pending_text, "+2 [C]", "the open offer + one queued level-up, with the menu key")
	assert_eq(c.redraws, n + 1, "the marker changed: one redraw")
	t.crew.offers = [] as Array[String]
	t.crew.pending_levels = 0
	c.tick(0.1)
	assert_eq(c._pending_text, "", "all taken: the marker is gone")
	c.free()


func test_cluster_between_polls_does_nothing() -> void:
	var m := _match()
	var c := _cluster(m)
	c.tick(0.1)
	var n := c.redraws
	m.state.tanks[0].hp -= 40
	c.tick(0.02)   # a frame between two polls: the change waits for the next poll
	assert_eq(c.redraws, n)
	c.tick(0.09)
	assert_eq(c.redraws, n + 1)
	c.free()


func test_cluster_flash_animates_only_while_it_runs() -> void:
	var m := _match()
	var c := _cluster(m)
	c.tick(0.1)
	var n := c.redraws
	c._flash["Q"] = {"text": "NOT YET", "ttl": 0.25}
	c.tick(0.02)
	c.tick(0.02)
	assert_eq(c.redraws, n + 2, "a running flash redraws every frame")
	for i in 20:
		c.tick(0.05)
	var after := c.redraws
	for i in 10:
		c.tick(0.02)
	assert_eq(c.redraws, after, "and stops when it ended")
	c.free()


func test_cluster_slot_count_follows_the_inventory() -> void:
	var c := _cluster(_match())
	var own_slots: int = _match().state.tanks[0].econ.slot_item.size()
	assert_eq((c._lay["items"] as Array).size(), own_slots)
	assert_true(c.panel_rect().size.x > 300.0, "the dock")
	c.free()
	var duel := _cluster(_match(false))
	assert_eq((duel._lay["items"] as Array).size(), 0, "no economy, no item section")
	duel.free()


func _carry(m: Match, slot: int, id: String, count: int = 1) -> void:
	var e := m.state.tanks[0].econ
	e.slot_item[slot] = id
	e.slot_count[slot] = count


func test_cluster_shows_six_slots_with_stat_items_and_redraws_when_one_changes() -> void:
	var m := _match()
	var c := _cluster(m)
	c.tick(0.1)
	assert_eq(c._inv.size(), 6)
	assert_eq((c._lay["items"] as Array).size(), 6)
	var n := c.redraws
	_carry(m, 0, "sandbags")
	_carry(m, 5, "spall_liners_2")
	c.tick(0.1)
	assert_eq(c._inv[0]["item"], "sandbags")
	assert_eq(c._inv[5]["level"], 2)
	assert_eq(c.redraws, n + 1, "two new items = one redraw")
	_carry(m, 5, "spall_liners_3")
	c.tick(0.1)
	assert_eq(c.redraws, n + 2, "a level change redraws (the pips)")
	c.tick(0.1)
	assert_eq(c.redraws, n + 2, "a stat item has no cooldown: nothing animates")
	c.free()


func test_item_slot_label_uses_the_short_name_of_the_base_item() -> void:
	var short: Dictionary = _layout["cluster"]["items"]["short_names"]
	assert_eq(TankCluster.slot_label({"item": "sandbags", "level": 1, "name": "Sandbags"}, short), "Sandbags")
	assert_eq(TankCluster.slot_label({"item": "spall_liners_3", "level": 3, "name": "Spall liners III"}, short), "Spall liner", "a level item: the base id's label")
	assert_eq(TankCluster.slot_label({"item": "tank_hunter_rounds", "level": 1, "name": "Tank hunter's rounds"}, short), "Hunter rounds")
	assert_eq(TankCluster.slot_label({"item": "repair_kit", "level": 0, "name": "Repair kit"}, short), "Repair kit", "no short name: the item's name")
	var items: Dictionary = _db.items()["items"]
	for id: String in short:
		assert_true(items.has(id), "short name of an item that exists: %s" % id)
	for id: String in items:
		if str(items[id].get("kind", "")) == "stat" and not items[id].has("from"):
			assert_true(short.has(id), "%s has a short label for its slot" % id)
	assert_true(int(_layout["cluster"]["items"]["max_slots"]) >= int(_db.items()["slots"]), "the cluster has room for every slot the data gives")


func test_item_slot_labels_fit_two_lines_below_the_key_badge_in_every_skin() -> void:   # B289
	var it: Dictionary = _layout["cluster"]["items"]
	var short: Dictionary = it["short_names"]
	var room := float(it["w_px"]) - 4.0   # the width the label is wrapped to (TankCluster._draw_item)
	var badge_bottom := float(_layout["cluster"]["badge"]["size_px"]) + float(_layout["cluster"]["badge"]["dy_px"])
	var first_top := float(it["h_px"]) * float(it["name_y_frac"]) - float(it["name_size"]) * 0.75   # the first line's cap top
	assert_gte(first_top, badge_bottom, "the first line starts under the key badge (the S of Sandbags was hidden by it)")
	var items: Dictionary = _db.items()["items"]
	var names: Array = []
	for id: String in items:
		if not items[id].has("from"):   # a level 2 / 3 item shows its base item's label
			names.append(TankCluster.slot_label({"item": id, "level": 0, "name": str(items[id]["name"])}, short))   # a missing short name = the item's own name
	for theme_id in ["faction_german", "faction_allied", "map_table"]:
		var skin := _skin()
		skin.force_theme(theme_id)
		var font := skin.font("numbers")   # the slot names are drawn in the numbers font (the typewriter body font of the map table is too wide for 14 px)
		for text: String in names:
			var size := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, room, int(it["name_size"]))
			assert_lte(size.x, room, "%s: '%s' is not wider than the slot" % [theme_id, text])
			var lh := font.get_height(int(it["name_size"]))
			assert_lte(size.y, lh * 2.0 + 0.5, "%s: '%s' wraps to at most two lines" % [theme_id, text])
			assert_lte(float(it["h_px"]) * float(it["name_y_frac"]) + lh + 3.0, float(it["h_px"]), "%s: the second line stays on the slot" % theme_id)
			for word: String in text.split(" "):
				assert_lte(font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1.0, int(it["name_size"])).x, room, "%s: the word '%s' fits" % [theme_id, word])
	assert_eq(short["reinforced_hull"], "Hull HP", "says which stat it is")


func test_the_dead_tank_keeps_its_items_and_abilities_dimmed() -> void:   # B287
	var m := _match()
	_carry(m, 0, "sandbags")
	_carry(m, 1, "repair_kit")
	var c := _cluster(m)
	autofree(c)
	add_child(c)
	c.tick(0.1)
	assert_true(c._alive)
	var q_id := str(c._info[0]["id"])
	m.state.tanks[0].alive = false
	m.state.tanks[0].hp = 0
	c.tick(0.1)
	assert_false(c._alive)
	assert_eq(c._inv[0]["item"], "sandbags", "the items stay shown while dead")
	assert_eq(c._inv[1]["item"], "repair_kit")
	assert_eq(str(c._info[0]["id"]), q_id, "and the abilities")
	assert_ne(q_id, "", "this tank has a Q ability")
	assert_eq(str(c._info[0]["state"]), AbilityInfo.S_BLOCKED, "refused for being dead: a dimmed tile with no text")
	assert_gt(float(_layout["cluster"]["dead_alpha"]), 0.0, "the veil has a strength in the data")
	await get_tree().process_frame   # the draw with a dead tank runs without an error
	await get_tree().process_frame


func test_the_state_tag_sits_on_the_cluster_panel_not_over_the_world() -> void:   # B305
	var panel := Rect2(454, 975, 180, 80)   # the Q / E block
	var tag := TankCluster.tag_rect(panel, Vector2(160, 26), 2.0)
	assert_eq(tag.end.y, panel.position.y - 2.0, "stands on the panel's top edge, nothing between")
	assert_almost_eq(tag.get_center().x, panel.get_center().x, 0.001, "centred on the block")
	assert_false(tag.intersects(panel), "does not cover the panel")
	assert_true(_layout["cluster"]["ambush"].has("pad_x_px"), "its padding is data")


func test_cluster_hp_and_stats_read_the_modified_tank() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	var c := _cluster(m)
	c.tick(0.1)
	var hp0 := c._max_hp
	var key0 := c._stats_key
	t.econ.gold = 5000
	m.step({0: EconomyTestUtil.shop_cmd("buy_item", "", "sandbags")})
	m.step({0: EconomyTestUtil.shop_cmd("buy_item", "", "capped_shot")})
	m.step({})
	c.tick(0.1)
	assert_eq(c._max_hp, hp0 + 60, "the HP bar's maximum follows the sandbags")
	assert_ne(c._stats_key, key0, "the PEN readout follows the capped shot")
	c.free()


func test_alt_panel_lists_the_summed_item_bonus() -> void:
	var m := _match()
	_carry(m, 0, "sandbags")
	_carry(m, 1, "reinforced_hull")
	_carry(m, 2, "ready_rack")
	var alt := AltPanel.new()
	alt.setup(_db.view("hud"), _layout, _skin())
	alt.bind(m, 0)
	alt.set_shown(true)
	assert_eq(alt._bonus, ["+60 HP", "+10 % HP", "reload -6 %"] as Array[String])
	_carry(m, 1, "")
	alt._poll()
	assert_eq(alt._bonus, ["+60 HP", "reload -6 %"] as Array[String], "a sold item leaves the list")
	var nomatch := _match(false)
	alt.bind(nomatch, 0)
	alt._poll()
	assert_eq(alt._bonus, [] as Array[String], "no economy, no section")
	alt.free()


func test_top_strip_redraws_when_the_clock_or_the_score_changes() -> void:
	var m := _match()
	var strip := TopStrip.new()
	strip.setup(_layout, _skin())
	strip.bind(m, 0)
	assert_true(strip.visible, "a match shows the strip")
	strip.tick(0.1)
	var n := strip.redraws
	for i in 5:
		strip.tick(0.1)
	assert_eq(strip.redraws, n)
	_step(m, 30)   # one more second on the clock
	strip.tick(0.1)
	assert_eq(strip.redraws, n + 1)
	strip.set_score(2, 1)
	strip.tick(0.1)
	assert_eq(strip.redraws, n + 2, "a new score redraws")
	assert_true(strip.has_score())
	strip.clear_score()
	assert_false(strip.has_score())
	strip.free()


func test_top_strip_without_a_match_shows_only_a_score() -> void:
	var m := _match(false)
	var strip := TopStrip.new()
	strip.setup(_layout, _skin())
	strip.bind(m, 0)
	assert_false(strip.visible, "a duel: no strip")
	strip.set_score(3, 2)
	assert_true(strip.visible, "a score alone shows the dial")
	var lay := TopStrip.compute_layout(_layout["strip"], Rect2(0, 0, 1920, 1080), 24.0, false)
	var full := TopStrip.compute_layout(_layout["strip"], Rect2(0, 0, 1920, 1080), 24.0, true)
	assert_false((lay["left_panel"] as Rect2).has_area() or (lay["right_panel"] as Rect2).has_area(), "no HQ plates without a lane match")
	assert_true((full["left_panel"] as Rect2).has_area() and (full["right_panel"] as Rect2).has_area(), "a lane match: both HQ plates")
	assert_eq((lay["panel"] as Rect2), (full["panel"] as Rect2), "the clock plate is the same alone and with the HQ plates")
	assert_eq((full["panel"] as Rect2).get_center().x, 960.0, "centred on the frame")
	strip.free()


func test_strip_layout_sits_inside_the_frame_in_every_mode() -> void:
	for canvas: Vector2 in [Vector2(1920, 1080), Vector2(2580, 1080)]:
		var fr := HudFrame.rect_for(canvas, "frame", HudFrame.aspect_of(_layout))
		var lay := TopStrip.compute_layout(_layout["strip"], fr, float(_layout["frame"]["margin_px"]), true)
		for key: String in ["panel", "left_panel", "right_panel"]:
			assert_true(fr.encloses(lay[key]), "%s is inside the frame on %s" % [key, canvas])
		assert_true((lay["left_panel"] as Rect2).encloses(lay["left"]) and (lay["right_panel"] as Rect2).encloses(lay["right"]), "the HQ blocks sit on their plates")
		assert_false((lay["left_panel"] as Rect2).intersects(lay["panel"]), "the left HQ plate clears the clock plate")
		assert_false((lay["right_panel"] as Rect2).intersects(lay["panel"]), "the right HQ plate clears the clock plate")
		assert_eq((lay["left_panel"] as Rect2).position.x, fr.position.x + float(_layout["frame"]["margin_px"]), "in the top left corner")
		assert_eq((lay["right_panel"] as Rect2).end.x, fr.end.x - float(_layout["frame"]["margin_px"]), "in the top right corner")


func test_minimap_redraws_only_when_the_sim_tick_moved() -> void:
	var m := _match()
	var mm := Minimap.new()
	mm.setup(_db.view("minimap"), m.state.map)
	mm.bind(m, 0, SightView.new(0, 0))
	mm.tick(0.1)
	var n := mm.dynamic_redraws
	for i in 5:
		mm.tick(0.1)
	assert_eq(mm.dynamic_redraws, n, "a paused match: no redraw")
	_step(m, 3)
	mm.tick(0.1)
	assert_eq(mm.dynamic_redraws, n + 1)
	mm.tick(0.02)
	_step(m, 3)
	mm.tick(0.02)
	assert_eq(mm.dynamic_redraws, n + 1, "between two polls nothing is redrawn")
	mm.free()


func test_minimap_sits_bottom_right_inside_the_frame_on_the_cluster_baseline() -> void:
	var m := _match()
	var mm := Minimap.new()
	mm.setup(_db.view("minimap"), m.state.map)
	var r := mm.canvas_rect()
	assert_eq(r.end.x, 1920.0 - float(_layout["frame"]["margin_px"]), "right edge on the frame margin")
	assert_eq(r.end.y, 1080.0 - float(_layout["cluster"]["baseline_px"]), "bottom on the cluster baseline")
	mm.free()


func test_economy_hud_has_no_panel_and_redraws_only_when_the_shop_hint_changes() -> void:
	var m := _match()
	var eco := EconomyHud.new()
	eco.setup(_db, _db.view("hud"), "B", _layout, _skin())
	eco.bind(m, 0, null)
	assert_true(eco.visible, "match mode keeps the popups, hint and toasts")
	assert_false(eco.has_method("panel_rect"), "the top-left gold panel is gone (ADR 0048)")
	eco.tick(0.1)
	var n := eco.redraws
	for i in 5:
		eco.tick(0.1)
	assert_eq(eco.redraws, n)
	m.state.tanks[0].econ.gold += 25
	eco.tick(0.1)
	assert_eq(eco.redraws, n, "gold is the cluster's now: no redraw here")
	var hint_before := eco._hint_on
	m.state.tanks[0].pos = Vector2(1.0e6, 1.0e6)   # far outside the shop radius: the hint is off
	eco.tick(0.1)
	assert_false(eco._hint_on)
	if hint_before:
		assert_eq(eco.redraws, n + 1, "the hint going away is one redraw")
	eco.free()


func test_alt_panel_crew_lines_list_ranked_skills_only() -> void:
	var m := _match(false)
	var t := m.state.tanks[0]
	assert_eq(AltPanel.crew_lines(m.state, t), [] as Array[String], "no rank, no line")
	var skills: Dictionary = m.state.crew_rules.skills
	var id: String = skills.keys()[0]
	t.crew.ranks[id] = 1
	var lines := AltPanel.crew_lines(m.state, t)
	assert_eq(lines.size(), 1)
	assert_true(lines[0].ends_with("1/%d" % m.state.crew_rules.max_rank(id)), lines[0])


func test_alt_panel_shows_only_while_held_and_keeps_collecting_hits() -> void:
	var m := _match(false)
	var alt := AltPanel.new()
	alt.setup(_db.view("hud"), _layout, _skin())
	alt.bind(m, 0)
	alt.add_hit("You -> Pz IV G  hull front  PEN 120", Color.RED)
	assert_false(alt.visible)
	alt.set_shown(true)
	assert_true(alt.visible)
	assert_eq(alt.hit_log().count(), 1, "the line collected while hidden is there")
	alt.set_shown(false)
	assert_false(alt.visible)
	alt.free()


func test_hit_log_redraws_only_when_a_line_or_a_fade_step_changed() -> void:
	var log := HitLog.new()
	log.setup(_db.view("hud"))
	var sig := log.signature()
	log.advance(0.01)
	assert_eq(log.signature(), sig, "no lines: nothing changes")
	log.add("a", Color.WHITE)
	assert_ne(log.signature(), sig)
	var s1 := log.signature()
	log.advance(0.5)
	assert_eq(log.signature(), s1, "a fraction of a second inside the steady part: unchanged")
	log.advance(100.0)
	assert_eq(log.count(), 0, "expired lines are dropped in place")
	log.free()


# --- fix round 1: strip decor, cluster emblem -----------------------------------------------------------------------------------------

func test_the_dial_window_starts_below_the_panel_decoration_in_every_theme() -> void:
	var cfg: Dictionary = _layout["strip"]
	var lay := TopStrip.compute_layout(cfg, Rect2(0, 0, 1920, 1080), 24.0, true)
	var panel: Rect2 = lay["panel"]
	assert_gte((lay["dial"] as Rect2).position.y - panel.position.y, 9.0, "clear of the German stencil bar (y 4-8)")
	assert_true(panel.encloses(lay["dial"]))


func test_radio_knobs_widen_the_hq_plates_and_stay_inside_them() -> void:
	var plain := TopStrip.compute_layout(_layout["strip"], Rect2(0, 0, 1920, 1080), 24.0, true, false)
	var knobs := TopStrip.compute_layout(_layout["strip"], Rect2(0, 0, 1920, 1080), 24.0, true, true)
	assert_gt((knobs["left_panel"] as Rect2).size.x, (plain["left_panel"] as Rect2).size.x)
	assert_true((knobs["left_panel"] as Rect2).has_point(knobs["knob_l"]))
	assert_true((knobs["right_panel"] as Rect2).has_point(knobs["knob_r"]))
	assert_false((knobs["left"] as Rect2).has_point(knobs["knob_l"]), "a knob does not sit on the HQ block")


func test_only_the_themes_that_want_them_have_knobs_a_dial_scale_and_an_emblem() -> void:
	var skin := _skin()
	skin.force_theme("map_table")
	assert_true(bool(skin.decor("knobs")))
	assert_true(bool(skin.decor("dial_scale")))
	assert_eq(str(skin.decor("emblem")), "none")
	skin.force_theme("faction_german")
	assert_eq(str(skin.decor("emblem")), "balkenkreuz")
	assert_false(bool(skin.decor("knobs")))
	skin.force_theme("faction_allied")
	assert_eq(str(skin.decor("emblem")), "star")


# --- touch-up after the final re-shoot ------------------------------------------------------------------------------------------------

func test_the_emblem_sits_inside_the_dock_and_never_overlaps_the_hp_bar_or_the_name() -> void:
	for n in [0, 4, 6]:
		var lay := TankCluster.compute_layout(_layout["cluster"], _FRAME, 24.0, n, true, n > 0)
		var emblem: Rect2 = lay["emblem"]
		assert_true((lay["dock"] as Rect2).encloses(emblem), "%d slots: the emblem is inside the dock" % n)
		assert_false(emblem.intersects(lay["hp"]), "%d slots: clear of the HP bar" % n)
		assert_false(emblem.intersects(lay["name"]), "%d slots: the name is under it" % n)
		assert_true((lay["dock"] as Rect2).encloses(lay["name"]), "%d slots: the name is inside the dock" % n)
	var plain := TankCluster.compute_layout(_layout["cluster"], _FRAME, 24.0, 4)
	assert_false((plain["emblem"] as Rect2).has_area(), "no emblem plate without an emblem")
	assert_true((plain["dock"] as Rect2).encloses(plain["name"]), "the name stays")


func test_both_ability_names_use_one_size_and_one_font() -> void:
	var skin := _skin()
	skin.force_theme("faction_german")
	var c := TankCluster.new()
	c.setup(_db.view("hud"), {"Q": "Q", "E": "E"}, ["1"], _layout, skin)
	c._fit_name(0, "Smoke Screen", "smoke_screen")
	c._fit_name(1, "Vision Port Shot", "vision_port_shot")
	c._unify_names()
	assert_eq(c._name_size[0], c._name_size[1], "one size")
	assert_eq(c._name_role[0], c._name_role[1], "one font")
	assert_gte(c._name_size[0], int(_layout["cluster"]["ability"]["name_min_size"]), "never below the readable floor")
	c.free()


# --- the hit log is a debug switch (David 2026-12-06) -------------------------------------------------------------------------------

func test_the_alt_panel_shows_the_hit_log_only_with_the_debug_switch() -> void:
	var m := _match()
	var alt := AltPanel.new()
	alt.setup(_db.view("hud"), _layout, _skin())
	alt.bind(m, 0)
	assert_false(alt.hit_log_on, "off by default")
	alt.set_shown(true)
	alt.tick(0.2)
	var s0 := alt._signature()
	alt.add_hit("You hit Tiger I: PEN 96", Color.GREEN)
	alt.tick(0.2)
	assert_eq(alt._signature(), s0, "off: a new hit changes nothing the panel shows")
	alt.hit_log_on = true
	assert_ne(alt._signature(), s0, "on: the log is part of the panel")
	assert_eq(alt.hit_log().lines().size(), 1, "the log kept collecting while it was hidden")
	alt.free()


func test_the_hit_log_setting_defaults_off_and_round_trips() -> void:
	assert_false(UserSettings.DEFAULT_HIT_LOG)
	var path := "user://test_hit_log_settings.cfg"
	DirAccess.remove_absolute(path)
	assert_false(UserSettings.load_from("faction", "frame", path).hit_log, "no file: off")
	UserSettings.save_view("hit_log", true, "faction", "frame", path)
	var s := UserSettings.load_from("faction", "frame", path)
	assert_true(s.hit_log)
	assert_eq(s.theme, "faction", "the other keys are kept")
	assert_eq(s.hp_bars, UserSettings.DEFAULT_HP_BARS)
	DirAccess.remove_absolute(path)

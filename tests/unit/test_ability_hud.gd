extends GutTest
## The view side of abilities and the crew (roadmap 2.5): the Q / E / 1-3 input -> command mapping, the HUD's reading of the sim
## state ([AbilityInfo]: slot states, cooldown fractions, refusal texts, status icons, crew line, offer cards), the smoke look's
## timing, the personal sight (blinded mask) and the small HUD fixes (ammo label B059, hull-on-screen arrows B073).
## The rules themselves are tested in tests/sim/test_abilities.gd, test_statuses_vision.gd, test_crew.gd.

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())


func after_each() -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right"]:
		Input.action_release(a)


## pz4g (long_75: E = Vision Port Shot, medium: Q = Smoke Screen) vs m4_75, headon.
## [param db] = another data set (the snapshot of a rule test), null = the live data of this file.
func _match(level: int = 1, abilities: bool = true, xp: bool = false, player: String = "pz4g", db: DataDB = null) -> Match:
	var s := MatchSetup.new()
	s.map_id = "duel_arena"
	s.start = "headon"
	s.add_seat(0, player, {"configuration": "long_75", "gun": "kwk40_l48"} if player == "pz4g" else {"configuration": "gun_75"})
	s.add_seat(1, "m4_75", {"configuration": "gun_75"})
	s.abilities_enabled = abilities
	s.crew_xp = xp
	s.set_seat_crew(0, level)
	s.set_seat_crew(1, level)
	var m := Match.new(db if db != null else _db, s, 1)
	assert_eq(m.errors.size(), 0, str(m.errors))
	return m


func _key(code: Key, pressed: bool = true, echo: bool = false) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = pressed
	e.echo = echo
	return e


func _use(m: Match, slot: String) -> Array[SimEvent]:
	var c := TankCommand.make()
	c.ability = slot
	return m.step({0: c})


func _texts() -> Dictionary:
	return _db.view("hud")["ability_ui"]["texts"]


# --- input -> command ---------------------------------------------------------------------------------------------------

func test_pressing_q_sends_the_ability_once_with_the_cursor_ground_point() -> void:
	var m := _match()
	var pc := PlayerController.new()
	pc.aim_point = Vector2(12, -34)
	pc.press_ability("Q")
	var c := pc.command_for(m, 0)
	assert_eq(c.ability, "Q")
	assert_eq(c.ability_target, Vector2(12, -34), "the ability target is the aim (cursor ground) point")
	assert_eq(pc.command_for(m, 0).ability, "", "once per press: the next tick carries none")


func test_two_presses_in_one_tick_go_out_on_two_ticks_in_order() -> void:
	var m := _match()
	var pc := PlayerController.new()
	pc.press_ability("E")
	pc.press_ability("Q")
	pc.press_ability("Q")   # the queue is capped
	assert_eq(pc.command_for(m, 0).ability, "E")
	assert_eq(pc.command_for(m, 0).ability, "Q")
	assert_eq(pc.command_for(m, 0).ability, "", "nothing lost, nothing sent twice")


func test_ability_press_is_ignored_while_disabled_or_for_an_unknown_slot() -> void:
	var m := _match()
	var pc := PlayerController.new()
	pc.press_ability("X")
	assert_eq(pc.command_for(m, 0).ability, "", "unknown slot")
	pc.enabled = false
	pc.press_ability("Q")
	pc.enabled = true
	assert_eq(pc.command_for(m, 0).ability, "", "a press while the menu is open is dropped")
	pc.press_ability("Q")
	pc.enabled = false
	assert_null(pc.command_for(m, 0), "a disabled controller sends no command")
	pc.enabled = true
	assert_eq(pc.command_for(m, 0).ability, "", "and the queue was cleared")


func test_the_command_reaches_the_sim_and_starts_the_cooldown() -> void:
	var m := _match()
	var pc := PlayerController.new()
	pc.press_ability("Q")
	var events := m.step({0: pc.command_for(m, 0)})
	assert_eq(events.filter(func(e: SimEvent) -> bool: return e.type == &"ability_used").size(), 1, "Smoke Screen was used")
	assert_ne(AbilityInfo.slot_info(m.state, m.state.tanks[0], "Q")["state"], AbilityInfo.S_READY)


func test_crew_pick_by_card_index() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	t.crew.offers = ["drill", "eagle_eye"] as Array[String]
	var pc := PlayerController.new()
	pc.queue_pick(1)
	assert_eq(pc.command_for(m, 0).crew_pick, "eagle_eye", "the second card")
	assert_eq(pc.command_for(m, 0).crew_pick, "", "once")
	pc.queue_pick(2)
	assert_eq(pc.command_for(m, 0).crew_pick, "", "out of range: nothing")
	t.crew.offers = [] as Array[String]
	pc.queue_pick(0)
	assert_eq(pc.command_for(m, 0).crew_pick, "", "no open offer: nothing")


func test_key_events_map_to_slots_and_cards() -> void:
	var keys: Dictionary = _db.view("controls")["abilities"]["keys"]
	var picks: Array = _db.view("controls")["abilities"]["pick_keys"]
	assert_eq(PlayerController.ability_slot_for(_key(KEY_Q), keys), "Q")
	assert_eq(PlayerController.ability_slot_for(_key(KEY_E), keys), "E")
	assert_eq(PlayerController.ability_slot_for(_key(KEY_W), keys), "", "movement keys are not abilities")
	assert_eq(PlayerController.ability_slot_for(_key(KEY_Q, false), keys), "", "a release is not a press")
	assert_eq(PlayerController.ability_slot_for(_key(KEY_Q, true, true), keys), "", "a held key's echo is not a new press")
	assert_eq(PlayerController.ability_slot_for(InputEventMouseButton.new(), keys), "")
	assert_eq(PlayerController.pick_index_for(_key(KEY_1), picks), 0)
	assert_eq(PlayerController.pick_index_for(_key(KEY_3), picks), 2)
	assert_eq(PlayerController.pick_index_for(_key(KEY_4), picks), -1)
	assert_eq(PlayerController.pick_index_for(_key(KEY_2, true, true), picks), -1)


# --- slot state ------------------------------------------------------------------------------------------------------------

func test_slot_states_ready_cooldown_locked_disabled_none() -> void:
	var m := _match(1)
	var t := m.state.tanks[0]
	var q := AbilityInfo.slot_info(m.state, t, "Q")
	assert_eq(q["state"], AbilityInfo.S_READY)
	assert_eq(q["id"], "smoke_screen")
	assert_eq(q["name"], "Smoke Screen")
	var e := AbilityInfo.slot_info(m.state, t, "E")
	assert_eq(e["id"], "vision_port_shot")
	assert_eq(e["state"], AbilityInfo.S_LOCKED, "E unlocks at crew level 3")
	assert_eq(e["unlock_level"], 3)
	_use(m, "Q")
	q = AbilityInfo.slot_info(m.state, t, "Q")
	assert_eq(q["state"], AbilityInfo.S_COOLDOWN, "Smoke Screen has no status of its own: cooldown right away")
	assert_between(float(q["cooldown_left_s"]), 29.9, 30.0, "30 s cooldown from the use")
	assert_between(float(q["cooldown_frac"]), 0.99, 1.0)
	var m3 := _match(3)
	assert_eq(AbilityInfo.slot_info(m3.state, m3.state.tanks[0], "E")["state"], AbilityInfo.S_READY, "level 3: unlocked")
	var off := _match(3, false)
	assert_eq(AbilityInfo.slot_info(off.state, off.state.tanks[0], "Q")["state"], AbilityInfo.S_DISABLED, "abilities off")
	assert_eq(AbilityInfo.slot_info(m.state, t, "Z")["state"], AbilityInfo.S_NONE, "no such slot")


func test_a_slot_the_sim_refuses_is_blocked_not_ready() -> void:
	var s := MatchSetup.new()
	s.map_id = "duel_arena"
	s.start = "headon"
	s.add_seat(0, "pz4g", {"configuration": "long_75", "gun": "kwk40_l48"})
	s.add_seat(1, "m4_75", {"configuration": "gun_75"})
	var m := Match.new(_db, s, 1)
	assert_eq(m.errors.size(), 0, str(m.errors))
	var t := m.state.tanks[0]
	t.def.ability_q = "ambush"   # no built configuration has a Q that needs the hull to stand still yet
	var q := AbilityInfo.slot_info(m.state, t, "Q")
	assert_eq(q["id"], "ambush")
	assert_eq(q["state"], AbilityInfo.S_READY, "standing still: ready")
	assert_eq(q["reason"], "")
	t.speed = 5.0
	q = AbilityInfo.slot_info(m.state, t, "Q")
	assert_eq(Abilities.refusal(m.state, t, "Q"), "moving", "the sim refuses it while the hull moves")
	assert_eq(q["state"], AbilityInfo.S_BLOCKED, "so the icon is not 'ready'")
	assert_eq(q["reason"], "moving")
	assert_true((_db.view("hud")["ability_ui"]["blocked_texts"] as Dictionary).has("moving"), "and has a short text")
	t.alive = false
	assert_eq(AbilityInfo.slot_info(m.state, t, "Q")["reason"], "dead")
	assert_ne(AbilityInfo.slot_info(m.state, t, "Q")["state"], AbilityInfo.S_READY)


func test_the_cooldown_fraction_runs_down_to_ready() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	_use(m, "Q")
	var total := 30 * 30
	for i in total / 2:
		m.step({})
	var info := AbilityInfo.slot_info(m.state, t, "Q")
	assert_almost_eq(float(info["cooldown_frac"]), 0.5, 0.02, "about half left")
	assert_almost_eq(float(info["cooldown_left_s"]), 15.0, 0.1)
	for i in total / 2 + 1:
		m.step({})
	info = AbilityInfo.slot_info(m.state, t, "Q")
	assert_eq(info["state"], AbilityInfo.S_READY, "off cooldown")
	assert_eq(float(info["cooldown_frac"]), 0.0)


func test_an_active_status_shows_its_time_left() -> void:
	var m := _match(3)
	var t := m.state.tanks[0]
	_use(m, "E")   # a prepared shot: 6 s window
	var info := AbilityInfo.slot_info(m.state, t, "E")
	assert_eq(info["state"], AbilityInfo.S_ACTIVE)
	assert_between(float(info["active_left_s"]), 5.9, 6.0)
	assert_between(float(info["active_frac"]), 0.99, 1.0)
	for i in 90:
		m.step({})
	info = AbilityInfo.slot_info(m.state, t, "E")
	assert_almost_eq(float(info["active_frac"]), 0.5, 0.02)
	var icons := AbilityInfo.status_icons(m.state, t)
	assert_eq(icons.size(), 1)
	assert_eq(icons[0]["id"], "vision_port_shot")
	assert_eq(icons[0]["name"], "Vision Port Shot")


func test_seconds_text() -> void:
	assert_eq(AbilityInfo.seconds_text(12.0), "12")
	assert_eq(AbilityInfo.seconds_text(11.2), "12", "rounded up while it still counts down from 12")
	assert_eq(AbilityInfo.seconds_text(10.0), "10")
	assert_eq(AbilityInfo.seconds_text(9.96), "10.0")
	assert_eq(AbilityInfo.seconds_text(4.34), "4.3")
	assert_eq(AbilityInfo.seconds_text(0.0), "0.0")
	assert_eq(AbilityInfo.seconds_text(-1.0), "0.0")


# --- refusal texts ------------------------------------------------------------------------------------------------------------

func test_every_refusal_reason_has_readable_text() -> void:
	var m := _match(1)
	var t := m.state.tanks[0]
	# locked: E at level 1
	var ev := _use(m, "E")
	var refused := ev.filter(func(e: SimEvent) -> bool: return e.type == &"ability_refused")
	assert_eq(refused.size(), 1)
	assert_eq(refused[0].data["reason"], "locked")
	assert_eq(AbilityInfo.refusal_text(m.state, t, "E", "locked", refused[0].tick, _texts()), "Locked: level 3")
	# cooldown: Q right after use, seconds from the event tick
	_use(m, "Q")
	for i in 30 * 18:
		m.step({})
	ev = _use(m, "Q")
	refused = ev.filter(func(e: SimEvent) -> bool: return e.type == &"ability_refused")
	assert_eq(refused[0].data["reason"], "cooldown")
	assert_eq(AbilityInfo.refusal_text(m.state, t, "Q", "cooldown", refused[0].tick, _texts()), "Cooldown 12 s", "30 s - 18 s")
	assert_eq(AbilityInfo.refusal_text(m.state, t, "Q", "disabled", 0, _texts()), "Abilities are off")
	assert_eq(AbilityInfo.refusal_text(m.state, t, "Q", "dead", 0, _texts()), "", "dead: no text")
	assert_eq(AbilityInfo.refusal_text(m.state, t, "Q", "mystery", 0, _texts()), "mystery", "unknown reason: the reason itself")
	for reason in ["cooldown", "locked", "moving", "no_ammo", "active", "prepared", "disabled", "no_ability", "not_implemented", "dead"]:
		assert_true(_texts().has(reason), "text for %s" % reason)


func test_no_ammo_and_moving_texts_name_the_ability() -> void:
	var m := _match(3)
	var t := m.state.tanks[0]
	assert_eq(AbilityInfo.refusal_text(m.state, t, "E", "no_ammo", 0, _texts()), "No Vision Port Shot ammo")
	assert_eq(AbilityInfo.refusal_text(m.state, t, "Q", "moving", 0, _texts()), "Must stand still")


func test_the_cluster_flashes_the_refusal_of_the_own_tank_only() -> void:
	var m := _match(1)
	var bar := TankCluster.new()
	bar.setup(_db.view("hud"), {"Q": "Q", "E": "E"}, ["1", "2", "3", "4"])
	bar.bind(m, 0)
	var c := TankCommand.make()
	c.ability = "E"
	var c1 := TankCommand.make()
	c1.ability = "E"   # the other seat is refused too (locked), but it is not ours
	var events := m.step({0: c, 1: c1})
	bar.on_step(events)
	assert_eq(bar.flash_text("E"), "Locked: level 3")
	assert_eq(bar.flash_text("Q"), "")
	bar.free()


# --- statuses, ambush, blinded -----------------------------------------------------------------------------------------------

func test_ambush_label_phases_and_shimmer_only_when_active() -> void:
	var m := _match(1)
	var t := m.state.tanks[0]
	assert_false(AbilityInfo.ambush_info(m.state, t)["on"])
	assert_false(AbilityInfo.shimmer_wanted(t))
	var ar := m.state.ability_rules
	t.statuses.append(StatusState.make("ambush", m.state.tick, m.state.tick + ar.ticks(2.0), 0, "ambush", 0, "arming"))
	var info := AbilityInfo.ambush_info(m.state, t)
	assert_true(info["on"])
	assert_eq(info["phase"], "arming")
	assert_almost_eq(float(info["frac"]), 1.0, 0.01)
	assert_false(AbilityInfo.shimmer_wanted(t), "arming: no shimmer yet")
	assert_eq(AbilityInfo.status_icons(m.state, t).size(), 0, "ambush has its own label, not an icon")
	t.statuses[0].phase = "active"
	t.statuses[0].end_tick = m.state.tick + ar.ticks(10.0)
	assert_true(AbilityInfo.shimmer_wanted(t), "active: shimmer")
	assert_almost_eq(float(AbilityInfo.ambush_info(m.state, t)["left_s"]), 10.0, 0.05)
	t.alive = false
	assert_false(AbilityInfo.shimmer_wanted(t), "a dead tank does not shimmer")


func test_blind_info_and_the_personal_sight_mask() -> void:
	var m := _match()
	var a := m.state.tanks[0]
	var b := m.state.tanks[1]
	a.pos = Vector2(0, 0)
	b.pos = Vector2(0, -40)
	var team := SightView.new(0)
	var personal := SightView.new(0, 0)
	team.refresh(m.state)
	personal.refresh(m.state)
	assert_true(team.seen.has(1) and personal.seen.has(1), "40 m: seen by everyone's rule")
	a.statuses.append(StatusState.make("blinded", m.state.tick, m.state.tick + 90, 1, "vision_port_shot"))
	team.refresh(m.state)
	personal.refresh(m.state)
	assert_true(Vision.team_visible_enemies(m.state, 0).is_empty(), "(a one-tank team: the blinded tank's own contribution shrinks too)")
	assert_false(personal.seen.has(1), "blinded: the enemy beyond 10 m is not drawn")
	assert_false(personal.tank_shown(b), "so it is hidden")
	var info := AbilityInfo.blind_info(m.state, a)
	assert_true(info["on"])
	assert_almost_eq(float(info["left_s"]), 3.0, 0.05)
	b.pos = Vector2(0, -8)
	personal.refresh(m.state)
	assert_true(personal.seen.has(1), "inside the blind range (10 m) it stays")
	assert_false(AbilityInfo.blind_info(m.state, b)["on"], "the enemy is not blinded")


func test_blind_overlay_cracks_are_deterministic_and_inside_the_data() -> void:
	var cfg: Dictionary = _db.view("hud")["blind_overlay"]
	var a := BlindOverlay.make_cracks(cfg, 16.0 / 9.0)
	var b := BlindOverlay.make_cracks(cfg, 16.0 / 9.0)
	assert_eq(a, b, "same seed, same cracks")
	assert_gte(a.size(), int(cfg["crack_rays"]) * (cfg["crack_origins"] as Array).size(), "at least one polyline per ray")
	for line: PackedVector2Array in a:
		assert_gte(line.size(), 2)


# --- crew --------------------------------------------------------------------------------------------------------------------

func test_crew_info_level_only_and_with_xp() -> void:
	var m := _match(4)
	var t := m.state.tanks[0]
	var info := AbilityInfo.crew_info(m.state, t)
	assert_eq(info["level"], 4)
	assert_false(info["xp_on"], "the sandbox default: just the set level")
	var mx := _match(2, true, true)
	var tx := mx.state.tanks[0]
	tx.crew.xp = 50.0
	info = AbilityInfo.crew_info(mx.state, tx)
	assert_true(info["xp_on"])
	assert_eq(float(info["needed"]), 150.0, "level 2 -> 3 costs 150 (crew.json)")
	assert_almost_eq(float(info["frac"]), 50.0 / 150.0, 0.001)
	tx.crew.level = 10
	info = AbilityInfo.crew_info(mx.state, tx)
	assert_true(info["maxed"], "level 10 is the top")
	assert_eq(float(info["frac"]), 0.0)


func test_offer_cards_come_from_crew_json() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	assert_eq(AbilityInfo.offer_cards(m.state, t).size(), 0, "no offer, no cards")
	t.crew.ranks["drill"] = 1
	t.crew.offers = ["drill", "fast_loader", "eagle_eye"] as Array[String]
	var cards := AbilityInfo.offer_cards(m.state, t)
	assert_eq(cards.size(), 3)
	assert_eq(cards[0]["name"], "Drill")
	assert_eq(cards[0]["member"], "loader")
	assert_eq(cards[0]["rank"], 1, "the current rank; the pick makes it 2")
	assert_eq(cards[0]["max_rank"], 3)
	assert_ne(cards[1]["line"], "", "every offerable skill has its one line")
	assert_eq(AbilityInfo.pending_picks(t), 1, "the open offer")
	t.crew.pending_levels = 2
	assert_eq(AbilityInfo.pending_picks(t), 3, "open offer + queued level-ups")
	t.crew.offers = [] as Array[String]
	t.crew.pending_levels = 0
	assert_eq(AbilityInfo.pending_picks(t), 0, "nothing waiting: no marker")


func test_every_skill_has_a_line_and_every_ability_an_icon() -> void:
	for id: String in _db.crew()["skills"]:
		assert_true((_db.crew()["skills"][id] as Dictionary).has("line"), "skill %s has a line" % id)
	var icons: Dictionary = _db.view("hud")["ability_ui"]["icons"]
	for id: String in _db.abilities()["abilities"]:
		assert_true(icons.has(id), "ability %s has an icon" % id)


func test_crew_menu_layout_sits_above_the_cluster_and_on_screen() -> void:
	var cfg: Dictionary = _db.view("hud")["crew_menu"]
	var anchor := Rect2(600, 900, 720, 130)
	var lay := CrewMenu.compute_layout(cfg, 3, anchor, Vector2(1920, 1080))
	var panel: Rect2 = lay["panel"]
	assert_almost_eq(panel.get_center().x, anchor.get_center().x, 0.01, "centred on the cluster")
	assert_almost_eq(panel.end.y, anchor.position.y - float(cfg["gap_px"]), 0.01, "gap_px above the cluster")
	var rows: Array[Rect2] = lay["rows"]
	assert_eq(rows.size(), 3)
	for r in rows:
		assert_true(panel.encloses(r), "rows inside the panel")
	assert_lt(rows[0].end.y, rows[1].position.y, "rows do not overlap")
	var two := CrewMenu.compute_layout(cfg, 2, anchor, Vector2(1920, 1080))
	assert_lt((two["panel"] as Rect2).size.y, panel.size.y, "two entries: a shorter panel")
	var edge := CrewMenu.compute_layout(cfg, 3, Rect2(0, 900, 200, 100), Vector2(1920, 1080))
	assert_gte((edge["panel"] as Rect2).position.x, 0.0, "kept on the screen")
	assert_eq((CrewMenu.compute_layout(cfg, 0, Rect2(), Vector2(1920, 1080))["rows"] as Array).size(), 0)


# --- smoke look -----------------------------------------------------------------------------------------------------------------

func test_smoke_envelope_rises_to_the_form_tick_and_fades_before_the_end() -> void:
	# spawned at 10, formed at 25, ends at 200, fades over the last 45 ticks
	assert_eq(SmokeView.envelope(10.0, 10, 25, 200, 45.0), 0.0, "nothing at the spawn")
	assert_almost_eq(SmokeView.envelope(17.5, 10, 25, 200, 45.0), 0.5, 0.001, "half way to formed")
	assert_eq(SmokeView.envelope(25.0, 10, 25, 200, 45.0), 1.0, "formed")
	assert_eq(SmokeView.envelope(100.0, 10, 25, 200, 45.0), 1.0, "standing")
	assert_almost_eq(SmokeView.envelope(177.5, 10, 25, 200, 45.0), 0.5, 0.001, "fading")
	assert_eq(SmokeView.envelope(200.0, 10, 25, 200, 45.0), 0.0, "gone at the sim end")
	assert_eq(SmokeView.envelope(10.0, 10, 10, 200, 0.0), 1.0, "no form time, no fade: simply there")


func test_smoke_view_follows_the_sim_clouds() -> void:
	var m := _match()
	var view := SmokeView.new()
	add_child_autofree(view)
	var cfg: Dictionary = _db.view("effects")["smoke_cloud"]
	view.setup(m, cfg)
	view.update(1.0)
	assert_eq(view.cloud_count(), 0)
	var events := _use(m, "Q")
	view.on_step(events)
	view.update(1.0)
	assert_eq(view.cloud_count(), 1, "one cloud for Smoke Screen")
	var radius := float(_db.abilities()["abilities"]["smoke_screen"]["params"]["radius_m"])
	assert_eq(m.state.smokes[0].radius_m, radius)
	assert_between(SmokeView.puff_count(cfg, radius), int(cfg["puff_min"]), int(cfg["puff_max"]))
	for i in 30 * 7:
		m.step({})
	view.update(1.0)
	assert_eq(m.state.smokes.size(), 0, "the sim removed it")
	assert_eq(view.cloud_count(), 0, "so the view does too")


# --- HUD fixes -----------------------------------------------------------------------------------------------------------------------

## Rule: the label shows the round the tank's gun fires from the first tick, by its name (B283); on the frozen snapshot (L/24 = HEAT only, the M4's 75 = AP).
func test_ammo_label_is_right_from_the_start_b059() -> void:
	var db := EconomyTestUtil.snapshot_db()
	var s := MatchSetup.new()
	s.map_id = "duel_arena"
	s.start = "headon"
	s.add_seat(0, "pz4g", {"gun": "kwk37_l24"})
	s.add_seat(1, "m4_75")
	var m := Match.new(db, s, 1)
	assert_eq(m.errors.size(), 0, str(m.errors))
	var hud := Hud.new()
	hud.setup(db, db.view("hud"), db.view("world")["tank"])
	assert_eq(hud.ammo_label(m.state.tanks[0]), "HEAT", "the L/24 fires HEAT only")
	assert_eq(hud.ammo_label(m.state.tanks[1]), "AP")
	var m3 := _match(3, true, false, "pz4g", db)
	_use(m3, "E")   # Vision Port Shot: still the gun's ammo
	assert_eq(hud.ammo_label(m3.state.tanks[0]), "AP")
	var hv := _match(3, true, false, "pz4g", db)
	hv.state.tanks[0].statuses.append(StatusState.make("hvap", hv.state.tick, hv.state.tick + 300, 0, "hvap", 2))
	Abilities.refresh_mods(hv.state)
	assert_eq(hud.ammo_label(hv.state.tanks[0]), "APCR", "a prepared HVAP shot: the label follows (no round name in the frozen data: the id)")
	hud.free()


func _duel() -> Node:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	await get_tree().process_frame
	duel._seed_arg = 3
	duel._start_panel._range.select(2)   # the long preset: the 100 m sight these view tests were written for (the default is 50 m, ADR 0045)
	duel._on_start_requested("pz4h", "m4_75", "headon", "still")
	duel.cursor_override = duel.get_viewport().get_visible_rect().size * 0.5
	return duel


func _place(duel: Node, id: int, p: Vector2) -> void:
	var t: TankState = duel._match.state.tanks[id]
	t.pos = p
	t.prev_pos = p
	t.heading = 0.0
	t.prev_heading = 0.0
	t.turret_yaw = 0.0
	t.prev_turret_yaw = 0.0


func test_a_hull_half_over_the_screen_edge_has_no_edge_arrow_b073() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	var vp: Vector2 = duel.get_viewport().get_visible_rect().size
	_place(duel, 0, Vector2(0, 0))
	# walk the enemy east until its ground point is just past the right edge (its hull still overlaps the screen)
	var x := 40.0
	while x < 99.0:
		_place(duel, 1, Vector2(x, 0))
		duel._sight.refresh(duel._match.state)
		duel._render(0.0, 0.0)
		if duel._cam.screen_of(ViewUtil.v3(Vector2(x, 0), 0.0)).x > vp.x + 6.0:
			break
		x += 0.25
	var ground: Vector2 = duel._cam.screen_of(ViewUtil.v3(Vector2(x, 0), 0.0))
	assert_gt(ground.x, vp.x, "the ground point is just off screen (x %.1f m, screen %s, viewport %s)" % [x, ground, vp])
	assert_lt(hud.hull_screen_rect(duel._match.state.tanks[1]).position.x, vp.x, "but its hull still overlaps the screen")
	assert_true(duel._sight.seen.has(1), "in sight")
	assert_eq(hud.edge_arrows().size(), 0, "no arrow together with a hull slice")
	assert_eq(hud.enemy_bar_ids(), [1] as Array[int], "it counts as on screen: bar and marker logic")
	# wholly off screen: the arrow, no bar
	_place(duel, 1, Vector2(x + 6.0, 0))
	duel._sight.refresh(duel._match.state)
	duel._render(0.0, 0.0)
	if duel._sight.seen.has(1):
		assert_eq(hud.edge_arrows().size(), 1, "wholly off screen: the arrow")
		assert_eq(hud.enemy_bar_ids(), [] as Array[int])


# --- duel setup ---------------------------------------------------------------------------------------------------------------------

func test_the_duel_setup_comes_from_the_sandbox_settings() -> void:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	await get_tree().process_frame
	var st: SandboxSettings = duel.settings
	st.abilities_enabled = false
	st.crew_xp = true
	SandboxSettings.set_level(_db, st.player, 4)
	SandboxSettings.set_level(_db, st.bot, 2)
	SandboxSettings.set_rank(_db, st.player, "fast_loader", 2)
	duel._reverse_override = 1
	var s: MatchSetup = duel._make_setup()
	assert_false(s.abilities_enabled)
	assert_true(s.crew_xp)
	assert_eq(s.seats.size(), 2)
	assert_eq(s.seats[0]["crew_level"], 4)
	assert_eq(s.seats[0]["crew_ranks"], {"fast_loader": 2})
	assert_eq(s.seats[1]["crew_level"], 2, "per seat")
	assert_eq(s.reverse_steer_inverted_override, 1)
	assert_eq(s.seats[0]["loadout"]["configuration"], "long_75", "the default loadout of the tank")
	assert_eq(s.seats[0]["team"], int(_db.view("duel")["player_team"]))
	assert_eq(Match.check_setup(_db, s).size(), 0)
	var d: SandboxSettings = SandboxSettings.defaults(_db)
	assert_eq(d.abilities_enabled, bool(_db.view("sandbox")["abilities_enabled"]), "sandbox.json defaults")
	assert_false(d.crew_xp)


func test_cli_value_parsers() -> void:
	assert_true(Duel.parse_on_off("on", false))
	assert_true(Duel.parse_on_off("TRUE", false))
	assert_false(Duel.parse_on_off("off", true))
	assert_false(Duel.parse_on_off("0", true))
	assert_true(Duel.parse_on_off("maybe", true), "unknown: the fallback")
	assert_eq(Duel._parse_use_ability("Q@60"), {"seat": 0, "slot": "Q", "tick": 60})
	assert_eq(Duel._parse_use_ability("b:E@30"), {"seat": 1, "slot": "E", "tick": 30})
	assert_eq(Duel._parse_use_ability("X@3"), {})
	assert_eq(Duel._parse_use_ability("Q@x"), {})


func test_the_duel_applies_the_switches_and_passes_the_bot_setting() -> void:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	await get_tree().process_frame
	assert_true(duel.settings.abilities_enabled, "defaults from sandbox.json")
	assert_true(duel.settings.bot_abilities)
	assert_eq(duel.settings.player.level, 1)
	duel.settings.abilities_enabled = false
	duel.settings.bot_abilities = false
	SandboxSettings.set_level(_db, duel.settings.player, 3)
	duel._start_panel._range.select(2)   # the long preset: the 100 m sight these view tests were written for (the default is 50 m, ADR 0045)
	duel._on_start_requested("pz4g", "m4_75", "headon", "normal")
	assert_false(duel._match.state.abilities_enabled)
	assert_eq(duel._match.state.tanks[0].crew.level, 3)
	assert_false((duel.controllers[1] as BotController).bot.use_abilities)
	duel.settings.bot_abilities = true
	duel._restart()
	assert_true((duel.controllers[1] as BotController).bot.use_abilities)
	# Q through the player controller: the command reaches the sim
	duel.settings.abilities_enabled = true
	duel._restart()
	duel._player.press_ability("Q")
	duel._step_once()
	var used: Array = duel._match.event_log.filter(func(e: SimEvent) -> bool: return e.type == &"ability_used" and int(e.data["tank"]) == 0)
	assert_eq(used.size(), 1)


func test_keys_in_the_duel_queue_abilities_and_pick_cards() -> void:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	await get_tree().process_frame
	SandboxSettings.set_level(_db, duel.settings.player, 3)
	duel._start_panel._range.select(2)   # the long preset: the 100 m sight these view tests were written for (the default is 50 m, ADR 0045)
	duel._on_start_requested("pz4g", "m4_75", "headon", "still")
	var q := InputEventKey.new()
	q.physical_keycode = KEY_Q
	q.pressed = true
	duel._unhandled_input(q)
	duel._step_once()
	var used: Array = duel._match.event_log.filter(func(e: SimEvent) -> bool: return e.type == &"ability_used")
	assert_eq(used.size(), 1, "Q key -> Smoke Screen used")
	assert_eq(used[0].data["slot"], "Q")
	# ADR 0048: 1-3 pick only while the crew menu (C) is open; otherwise they are item keys
	var one := InputEventKey.new()
	one.physical_keycode = KEY_2
	one.pressed = true
	var c := InputEventKey.new()
	c.physical_keycode = KEY_C
	c.pressed = true
	var tank: TankState = duel._match.state.tanks[0]
	duel._unhandled_input(c)
	assert_false(duel._hud.crew_menu.is_open(), "C with nothing to pick: the menu stays closed")
	tank.crew.offers = ["drill", "eagle_eye", "steady_aim"] as Array[String]
	tank.crew.pending_levels = 1
	duel._unhandled_input(one)
	duel._step_once()
	assert_eq(tank.crew.ranks.size(), 0, "an offer is open but the menu is not: key 2 does not pick")
	duel._unhandled_input(c)
	assert_true(duel._hud.crew_menu.is_open(), "C opens the menu")
	duel._unhandled_input(one)
	duel._step_once()
	assert_eq(tank.crew.ranks.get("eagle_eye", 0), 1, "key 2 picked the second entry")
	assert_eq(tank.crew.pending_levels, 0, "the queued level-up's offer opened in the same step")
	assert_eq(tank.crew.offers.size(), 3)
	duel._hud.crew_menu.sync()
	assert_true(duel._hud.crew_menu.is_open(), "a pick is still pending: the menu stays open")
	duel._unhandled_input(one)
	duel._step_once()
	var picked_ranks := 0
	for r: int in tank.crew.ranks.values():
		picked_ranks += r
	assert_eq(picked_ranks, 2, "the second pick, from the next offer")
	assert_true(tank.crew.offers.is_empty())
	duel._hud.crew_menu.sync()
	assert_false(duel._hud.crew_menu.is_open(), "nothing pending: it closed itself")
	# Esc closes the menu before it pauses; C toggles
	tank.crew.offers = ["drill", "eagle_eye"] as Array[String]
	duel._unhandled_input(c)
	assert_true(duel._hud.crew_menu.is_open())
	var esc := InputEventAction.new()
	esc.action = &"pause"
	esc.pressed = true
	duel._unhandled_input(esc)
	assert_false(duel._hud.crew_menu.is_open(), "Esc closes the menu")
	assert_eq(duel._phase, duel.Phase.PLAYING, "and does not pause")
	duel._unhandled_input(c)
	duel._unhandled_input(c)
	assert_false(duel._hud.crew_menu.is_open(), "C again closes it")
	duel._unhandled_input(c)
	duel._pause()
	assert_false(duel._hud.crew_menu.is_open(), "the pause menu closes it")
	duel._resume()
	tank.crew.offers = [] as Array[String]
	# paused: keys do nothing
	duel._pause()
	duel._unhandled_input(q)
	duel._resume()
	duel._step_once()
	var used2: Array = duel._match.event_log.filter(func(e: SimEvent) -> bool: return e.type == &"ability_used")
	assert_eq(used2.size(), 1, "the paused Q press was dropped")

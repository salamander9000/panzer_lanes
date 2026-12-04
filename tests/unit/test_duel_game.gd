extends GutTest
## Game-side pieces of the duel: the scene end to end (headless), the player controller's command mapping, the tank
## view interpolation and the armour outline wiring. No rules are tested here; those live in tests/sim.

var _db: DataDB
const _SEEN: Array[int] = [1]   # the enemy the outline may use


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())


func after_each() -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right"]:
		Input.action_release(a)


func _match(player: String = "pz4h", target: String = "m4_75", start: String = "headon") -> Match:
	var s := MatchSetup.new()
	s.map_id = "duel_arena"
	s.start = start
	s.add_seat(0, player)
	s.add_seat(1, target)
	return Match.new(_db, s, 1)


# --- the scene ------------------------------------------------------------------------------------------------

func test_duel_scene_starts_steps_and_pauses() -> void:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	await get_tree().process_frame
	assert_null(duel._match, "the start panel is up, no match yet")
	duel._on_start_requested("pz4h", "tiger1", "flank", "still")
	assert_not_null(duel._match)
	assert_true(duel._match.errors.is_empty())
	assert_true(duel.controllers[0] is PlayerController, "seat 0 is the player")
	assert_true(duel.controllers[1] is IdleController, "seat 1 is the idle target for the still opponent")
	for i in 60:
		duel._process(1.0 / 30.0)
	assert_eq(duel._match.state.tick, 60, "one tick per 1/30 s of frame time")
	duel._pause()
	var tick: int = duel._match.state.tick
	duel._process(1.0)
	assert_eq(duel._match.state.tick, tick, "paused: no stepping")
	duel._resume()
	duel._process(5.0)
	var ran: int = duel._match.state.tick - tick
	assert_between(ran, 1, int(duel._cfg["duel"]["max_steps_per_frame"]), "spiral guard: capped per frame (and by the sim time budget)")
	duel._process(1.0 / 30.0)
	assert_true(duel._match.state.tick - tick - ran <= 1, "the owed time was dropped: the next frame runs one tick, not the backlog")
	duel._set_scheme(PlayerController.Scheme.B)
	duel._set_camera_mode(CameraRig.Mode.THIRD_PERSON)
	duel._process(1.0 / 30.0)
	duel._set_camera_mode(CameraRig.Mode.FOLLOW)
	duel._on_reverse_changed(true)
	assert_eq(duel._match.state.tick, 0, "changing reverse steering restarts")
	assert_true(duel._match.defs[0].reverse_steer_inverted)
	duel._restart()
	assert_eq(duel._match.state.tick, 0)
	assert_true(duel._match.defs[0].reverse_steer_inverted, "the setting survives a restart")
	duel._back_to_start()
	assert_null(duel._match)


func _fresh_duel() -> Node:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	return duel


func test_opponent_option_maps_to_controller_type() -> void:
	var duel := _fresh_duel()
	await get_tree().process_frame
	duel._on_start_requested("pz4h", "m4_75", "headon", "still")
	assert_true(duel.controllers[1] is IdleController)
	assert_null(duel._hud.bot, "no bot for the still target")
	for level in ["easy", "normal", "hard"]:
		duel._on_start_requested("pz4h", "m4_75", "headon", level)
		assert_true(duel.controllers[1] is BotController, "bot for %s" % level)
		assert_eq((duel.controllers[1] as BotController).level, level)
		assert_eq((duel.controllers[1] as BotController).bot.seat_id, 1)
		assert_eq((duel.controllers[1] as BotController).bot.errors, PackedStringArray())
		assert_eq(duel._hud.bot, duel.controllers[1], "the HUD debug overlay reads the same bot")
	assert_true(duel.controllers[0] is PlayerController)
	assert_true(Opponent.make_controller("nonsense", _db, duel._match, 1) is IdleController, "unknown id: idle target")


func test_pause_menu_opponent_change_restarts_with_new_controller() -> void:
	var duel := _fresh_duel()
	await get_tree().process_frame
	duel._on_start_requested("pz4h", "m4_75", "headon", "normal")
	for i in 20:
		duel._process(1.0 / 30.0)
	duel._pause()
	assert_eq(duel._pause_menu._opponent.selected, Opponent.index_of("normal"), "menu shows the current opponent")
	duel._pause_menu._opponent.select(Opponent.index_of("hard"))
	duel._pause_menu._opponent.item_selected.emit(Opponent.index_of("hard"))
	assert_eq(duel._match.state.tick, 0, "changing the opponent restarts the duel")
	assert_eq((duel.controllers[1] as BotController).level, "hard")
	duel._pause()
	assert_eq(duel._pause_menu._opponent.selected, Opponent.index_of("hard"))
	duel._pause_menu._opponent.item_selected.emit(Opponent.index_of("still"))
	assert_true(duel.controllers[1] is IdleController)


func test_restart_recreates_the_bot() -> void:
	var duel := _fresh_duel()
	await get_tree().process_frame
	duel._on_start_requested("pz4h", "m4_75", "headon", "normal")
	var first: BotController = duel.controllers[1]
	for i in 30:
		duel._process(1.0 / 30.0)
	duel._restart()
	var second: BotController = duel.controllers[1]
	assert_ne(second, first, "a fresh controller")
	assert_ne(second.bot, first.bot, "a fresh bot for the new match")
	assert_eq(second.level, "normal", "the opponent setting survives the restart")
	assert_eq(duel._match.state.tick, 0)
	assert_eq(duel._hud.bot, second)


func test_bot_debug_toggle_and_overlay_draws() -> void:
	var duel := _fresh_duel()
	await get_tree().process_frame
	assert_false(duel._hud.bot_debug, "off by default")
	duel._on_start_requested("pz4h", "m4_75", "headon", "normal")
	duel._toggle_bot_debug()
	assert_true(duel._hud.bot_debug)
	for i in 5:
		duel._process(1.0 / 30.0)
	duel._hud.queue_redraw()
	await get_tree().process_frame   # the overlay path with a bot must not error (GUT fails the test on engine errors)
	await get_tree().process_frame
	duel._on_start_requested("pz4h", "m4_75", "headon", "still")
	await get_tree().process_frame   # ... nor without one
	await get_tree().process_frame
	duel._toggle_bot_debug()
	assert_false(duel._hud.bot_debug)


# --- bot controller ---------------------------------------------------------------------------------------------

func _bot_run(seed_value: int, ticks: int) -> Array:
	var s := MatchSetup.new()
	s.map_id = "duel_arena"
	s.start = "headon"
	s.add_seat(0, "pz4h")
	s.add_seat(1, "m4_75")
	var m := Match.new(_db, s, seed_value)
	var bot := BotController.new(_db, m, 1, "normal")
	var log: Array = []
	for i in ticks:
		var c := bot.command_for(m, 1)
		assert_not_null(c, "the bot always answers")
		log.append([c.throttle, c.steer, c.aim_point, c.fire])
		m.step({1: c})
	log.append(m.state_hash() if m.has_method("state_hash") else m.state.tick)
	return log


func test_bot_controller_gives_commands_and_is_deterministic() -> void:
	var a := _bot_run(7, 240)
	var b := _bot_run(7, 240)
	assert_eq(a, b, "same match seed => same command sequence")
	var moved := false
	for i in 240:
		if float(a[i][0]) != 0.0 or float(a[i][1]) != 0.0:
			moved = true
	assert_true(moved, "the bot drives")


func test_bot_controller_reports_bad_level_without_crashing() -> void:
	var m := _match()
	var bot := BotController.new(_db, m, 1, "godlike")
	assert_false(bot.bot.errors.is_empty())
	assert_not_null(bot.command_for(m, 1), "neutral command")
	assert_push_warning_count(1)


func test_idle_target_stands_still_and_never_fires() -> void:
	var m := _match()
	var idle := IdleController.new()
	assert_null(idle.command_for(m, 1))
	var start := m.state.tanks[1].pos
	for i in 90:
		m.step({0: TankCommand.make(0.0, 0.0, m.state.tanks[1].pos, true)})
	assert_eq(m.state.tanks[1].pos, start)
	assert_eq(m.state.tanks[1].reload_left_s, m.defs[1].gun.reload_s if m.state.tanks[1].reload_left_s > 0.0 else 0.0)


# --- player controller -------------------------------------------------------------------------------------

func test_scheme_a_maps_keys_to_throttle_and_steer() -> void:
	var m := _match()
	var p := PlayerController.new()
	p.aim_point = Vector2(5, 6)
	Input.action_press("move_forward")
	Input.action_press("move_right")
	var c := p.command_for(m, 0)
	assert_eq(c.throttle, 1.0)
	assert_eq(c.steer, 1.0)
	assert_eq(c.aim_point, Vector2(5, 6))
	assert_false(c.fire)
	Input.action_release("move_forward")
	Input.action_press("move_back")
	Input.action_release("move_right")
	Input.action_press("move_left")
	c = p.command_for(m, 0)
	assert_eq(c.throttle, -1.0)
	assert_eq(c.steer, -1.0)


func test_scheme_b_keys_go_through_the_mapping() -> void:
	var m := _match()
	var p := PlayerController.new()
	p.scheme = PlayerController.Scheme.B
	p.scheme_b_tune = _db.view("controls")["scheme_b"]
	Input.action_press("move_right")   # facing north, east wanted
	var c := p.command_for(m, 0)
	assert_gt(c.steer, 0.0)
	Input.action_release("move_right")
	Input.action_press("move_back")    # S alone
	c = p.command_for(m, 0)
	assert_eq(c.throttle, -1.0)
	assert_eq(c.steer, 0.0)


func test_a_short_click_still_fires_once_and_disabled_gives_nothing() -> void:
	var m := _match()
	var p := PlayerController.new()
	p.press_fire()
	p.release_fire()
	assert_true(p.command_for(m, 0).fire, "latched click")
	assert_false(p.command_for(m, 0).fire, "only once")
	p.fire_held = true
	assert_true(p.command_for(m, 0).fire, "held")
	p.enabled = false
	assert_null(p.command_for(m, 0))


# --- views --------------------------------------------------------------------------------------------------

func test_tank_view_interpolates_position_and_angles() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	var view: TankView = autofree(TankView.new())
	add_child(view)
	view.setup(t.def, _db.view("world")["tank"], t.def.side, true, 75.0)
	t.prev_pos = Vector2(0, 0)
	t.pos = Vector2(10, 0)
	t.prev_heading = deg_to_rad(350.0)
	t.heading = deg_to_rad(10.0)
	t.prev_turret_yaw = t.prev_heading
	t.turret_yaw = t.heading
	view.update(t, 0.5)
	assert_almost_eq(view.hull_root.position.x, 5.0, 1e-5)
	assert_almost_eq(angle_difference(view.hull_root.rotation.y, 0.0), 0.0, 1e-5, "350 -> 10 deg interpolates through north, not through 180")
	view.update(t, 1.0)
	assert_almost_eq(angle_difference(view.hull_root.rotation.y, -deg_to_rad(10.0)), 0.0, 1e-5)
	assert_almost_eq(angle_difference(view.turret_root.rotation.y, 0.0), 0.0, 1e-5, "turret follows the hull when yaw = heading")
	t.turret_yaw = deg_to_rad(100.0)
	t.prev_turret_yaw = t.turret_yaw
	view.update(t, 1.0)
	assert_almost_eq(angle_difference(view.turret_root.rotation.y, -deg_to_rad(90.0)), 0.0, 1e-5, "relative to the hull")


func test_world_view_extrudes_every_obstacle() -> void:
	var m := _match()
	var wv: WorldView = autofree(WorldView.new())
	add_child(wv)
	wv.build(m.state.map, _db.view("world"))
	for ob in m.state.map.obstacles:
		assert_not_null(wv.get_node_or_null(NodePath(ob.id)), ob.id)
	var low := wv.get_node("hedge_e") as MeshInstance3D
	var high := wv.get_node("house_w") as MeshInstance3D
	assert_almost_eq(low.mesh.get_aabb().size.y, float(_db.view("world")["obstacles"]["low_height_m"]), 1e-4)
	assert_almost_eq(high.mesh.get_aabb().size.y, float(_db.view("world")["obstacles"]["high_height_m"]), 1e-4)


func _outline(m: Match) -> Array:
	var view: TankView = autofree(TankView.new())
	add_child(view)
	var own := m.state.tanks[0]
	view.setup(own.def, _db.view("world")["tank"], own.def.side, true, 75.0)
	var o: ArmourOutline = autofree(ArmourOutline.new())
	add_child(o)
	o.setup(own.def, _db.view("hud")["outline"], view)
	return [o, view]


func _color_of(o: ArmourOutline, key: String) -> Color:
	return (o._mats[key] as StandardMaterial3D).albedo_color


func test_outline_uses_the_sim_query_and_neutral_for_faces_turned_away() -> void:
	var m := _match("pz4h", "tiger1")
	var made := _outline(m)
	var o: ArmourOutline = made[0]
	var own := m.state.tanks[0]
	var enemy := m.state.tanks[1]   # 120 m north, facing us; we face north
	o.refresh(m, own, _SEEN)
	var cols: Dictionary = _db.view("hud")["outline"]["colors"]
	var per := Armour.expected_per_face(enemy.def.gun, enemy.pivot(), own, m.rules.armour)
	assert_eq(_color_of(o, "front"), ViewUtil.color(cols[per["hull"]["front"]["result"]]), "front = the sim's answer")
	assert_false(o._mats.has("turret_front"), "one ring on the hull (ADR 0023: one armour set)")
	var hidden := ViewUtil.color(_db.view("hud")["outline"]["hidden_color"])
	assert_eq(_color_of(o, "rear"), hidden, "rear points away from the enemy")


func test_outline_changes_when_the_hull_is_angled() -> void:
	var m := _match("m4_75", "tiger1")
	var made := _outline(m)
	var o: ArmourOutline = made[0]
	var own := m.state.tanks[0]
	o.refresh(m, own, _SEEN)
	var square := _color_of(o, "front")
	assert_ne(square, ViewUtil.color(_db.view("hud")["outline"]["hidden_color"]), "square on: the front faces the enemy")
	own.heading = deg_to_rad(75.0)   # sideways to the enemy: the left / right strip faces it now
	o.refresh(m, own, _SEEN)
	var hidden := ViewUtil.color(_db.view("hud")["outline"]["hidden_color"])
	assert_ne(_color_of(o, "left"), hidden, "a side now faces the Tiger")
	assert_eq(_color_of(o, "right"), hidden, "the far side does not")


func test_outline_neutral_without_a_living_enemy_and_hidden_when_dead() -> void:
	var m := _match()
	var made := _outline(m)
	var o: ArmourOutline = made[0]
	m.state.tanks[1].alive = false
	o.refresh(m, m.state.tanks[0], _SEEN)
	var hidden := ViewUtil.color(_db.view("hud")["outline"]["hidden_color"])
	for key: String in o._mats:
		assert_eq(_color_of(o, key), hidden, key)
	m.state.tanks[0].alive = false
	o.refresh(m, m.state.tanks[0], _SEEN)
	assert_false((o._strips["front"] as MeshInstance3D).visible)


# --- loadouts in the duel ---------------------------------------------------------------------------------------

func test_loadout_args_compose_the_tank_and_the_view_uses_the_sim_muzzle() -> void:
	assert_eq(Duel_parse("gun=kwk37_l24, hull=hull_2"), {"gun": "kwk37_l24", "hull": "hull_2"})
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	await get_tree().process_frame
	assert_eq(SandboxSettings.set_loadout_arg(duel._db, duel.settings.player, {"configuration": "short_75", "gun": "kwk37_l24"}),
		PackedStringArray())
	duel._seed_arg = 5
	duel._on_start_requested("pz4g", "m4_75", "headon", "still")
	var own: TankState = duel._match.state.tanks[0]
	assert_eq(own.def.gun.id, "kwk37_l24", "the args replace the default_loadouts configuration and L/48")
	assert_almost_eq(own.muzzle().distance_to(own.pivot()), 2.05, 1e-4, "the muzzle uses the equipped gun's barrel")
	duel._player.aim_point = Vector2(0, 0)
	var p: Dictionary = duel._hud.aim_preview()
	assert_eq((p["path"] as Array)[0], Vector3(own.muzzle().x, own.def.muzzle_height_m, own.muzzle().y), "the aim line starts at the sim muzzle")
	assert_gt(float(p["elevation_deg"]), 3.0, "the L/24 lobs: the gun is elevated")
	var stock: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(stock)
	await get_tree().process_frame
	stock._seed_arg = 5
	stock._on_start_requested("pz4g", "m4_75", "headon", "still")
	assert_eq(stock._match.state.tanks[0].def.gun.id, "kwk40_l48", "without the arg the duel keeps its default L/48")


func test_placement_args() -> void:
	assert_eq(Duel_place("-25,20,180"), Vector3(-25, 20, 180))
	assert_true(is_nan(Duel_place("3,4").z), "no heading: keep the start's")


func Duel_parse(text: String) -> Dictionary:
	return (load("res://game/duel/duel.gd") as GDScript).call("_parse_loadout", text)


func Duel_place(text: String) -> Vector3:
	return (load("res://game/duel/duel.gd") as GDScript).call("_parse_place", text)


# --- control state across restarts -----------------------------------------------------------------------------

func _duel_started() -> Node:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	return duel


func _assert_player_has_control(duel: Node, label: String) -> void:
	assert_true(duel._player.enabled, "%s: player controller enabled" % label)
	assert_eq(duel._phase, duel.Phase.PLAYING, "%s: playing" % label)
	assert_false(duel._pause_menu.visible, "%s: pause menu hidden" % label)
	assert_false(duel._start_panel.visible, "%s: start panel hidden" % label)
	assert_false(duel._hud.menu_open, "%s: HUD knows no menu is open" % label)
	assert_eq(duel._hud.end_state, Hud.End.NONE, "%s: no end banner" % label)
	Input.action_press("move_forward")
	var cmd: TankCommand = duel._player.command_for(duel._match, 0)
	Input.action_release("move_forward")
	assert_not_null(cmd, "%s: command_for gives a command" % label)
	if cmd != null:
		assert_eq(cmd.throttle, 1.0, "%s: W is forward" % label)
	var before: int = duel._match.state.tick
	duel._process(1.0 / 30.0)
	assert_eq(duel._match.state.tick, before + 1, "%s: the sim steps" % label)


func test_player_keeps_control_after_pause_then_restart_reverse_toggle_or_back_to_panel() -> void:
	await get_tree().process_frame
	var duel := _duel_started()
	await get_tree().process_frame
	duel._on_start_requested("pz4h", "m4_75", "headon", "still")
	_assert_player_has_control(duel, "first start")
	duel._pause()
	assert_false(duel._player.enabled, "pause turns control off")
	assert_true(duel._hud.menu_open)
	duel._hud.end_state = Hud.End.WON   # a win banner left over from the old match
	duel._restart()
	_assert_player_has_control(duel, "pause -> Restart")
	duel._pause()
	duel._on_reverse_changed(true)
	_assert_player_has_control(duel, "pause -> reverse steering toggle")
	duel._pause()
	duel._back_to_start()
	assert_false(duel._player.enabled, "start panel: no control")
	assert_true(duel._start_panel.visible)
	duel._on_start_requested("m4_75", "pz4h", "flank", "still")
	_assert_player_has_control(duel, "pause -> back to panel -> Start")
	duel._pause()
	var ev := InputEventAction.new()
	ev.action = &"pause"
	ev.pressed = true
	duel._unhandled_input(ev)   # Esc again resumes
	_assert_player_has_control(duel, "Esc, Esc")
	duel._pause()
	var restart := InputEventAction.new()
	restart.action = &"restart"
	restart.pressed = true
	duel._resume()
	duel._unhandled_input(restart)   # R after a pause
	_assert_player_has_control(duel, "pause -> resume -> R")


func test_end_banner_and_reticle_are_hidden_while_a_menu_is_open() -> void:
	var duel := _duel_started()
	await get_tree().process_frame
	duel._on_start_requested("pz4h", "m4_75", "headon", "still")
	assert_false(duel._hud.menu_open)
	duel._pause()
	assert_true(duel._hud.menu_open)
	duel._resume()
	assert_false(duel._hud.menu_open)
	duel._back_to_start()
	assert_true(duel._hud.menu_open, "start panel counts as a menu")


func test_seed_is_shown_in_the_pause_menu() -> void:
	var duel := _duel_started()
	await get_tree().process_frame
	duel._seed_arg = 4242
	duel._on_start_requested("pz4h", "m4_75", "headon", "still")
	duel._pause()
	assert_eq(duel._pause_menu._seed_label.text, "match seed 4242")
	assert_eq(duel._match.seed_value, 4242)


# --- ricochet end to end --------------------------------------------------------------------------------------

## Scripted seat: fixed aim point, fires every tick.
class ScriptedSeat extends SeatController:
	var aim: Vector2 = Vector2.ZERO

	func command_for(_match: Match, _tank_id: int) -> TankCommand:
		return TankCommand.make(0.0, 0.0, aim, true)


## Aim offsets (metres across the line, at the target) that make a [param shooter_id] shot at [param target_id] turned
## [param yaw_deg] away from the shooter ricochet off the hull front at [param dist] m, by the sim's own query.
func _ricochet_offsets(shooter_id: String, target_id: String, yaw_deg: float, dist: float) -> Array[float]:
	var m := _match(shooter_id, target_id)
	var sh := m.state.tanks[0]
	var tg := m.state.tanks[1]
	sh.pos = Vector2(0, 0)
	tg.pos = Vector2(0, -dist)
	tg.heading = deg_to_rad(180.0 + yaw_deg)
	tg.turret_yaw = tg.heading
	var out: Array[float] = []
	for i in range(-50, 51):
		var off := float(i) * 0.1
		var r := Armour.expected_vs_tank(sh.def.gun, sh.pivot(), tg, m.rules.armour, "ap", tg.pos + Vector2(off, 0.0))
		if r["hit"] and r["part"] == "hull" and r["face"] == "front" and r["result"] == "ricochet":
			out.append(off)
	return out


func test_every_tank_front_can_be_angled_into_a_ricochet() -> void:
	# documents the data: hull-front yaw (away from squarely facing the shooter) that bounces a 40 m shot
	# target -> [shooter, yaw]: a front bounces only below overmatch_ratio x its plate (pen < 3 x mm): the early Sherman hull (34 mm plate after the
	# progression overhaul) is paper against the pz4h's 105, so the Stuart's 37 mm shoots at it
	var need := {"m4_75": ["stuart", 55.0], "pz4h": ["pz4h", 70.0], "tiger1": ["pz4h", 70.0]}
	for target_id: String in need:
		var shooter_id: String = need[target_id][0]
		var yaw := 0.0
		var found := false
		while yaw <= 90.0:
			if not _ricochet_offsets(shooter_id, target_id, yaw, 40.0).is_empty():
				found = true
				break
			yaw += 5.0
		assert_true(found, "%s hull front ricochets at some yaw" % target_id)
		assert_lte(yaw, float(need[target_id][1]), "%s hull front bounces by this yaw" % target_id)
		assert_true(_ricochet_offsets(shooter_id, target_id, 0.0, 40.0).is_empty(), "%s: square on never bounces" % target_id)


func test_a_real_ricochet_reaches_marker_bounce_streak_and_sound_without_errors() -> void:
	var duel := _duel_started()
	await get_tree().process_frame
	duel._seed_arg = 7
	duel._on_start_requested("pz4h", "tiger1", "headon", "still")   # tiger1: its front bounces the pz4h's gun (the early Sherman hull is too thin for it)
	var m: Match = duel._match
	var me := m.state.tanks[0]
	var target := m.state.tanks[1]
	me.pos = Vector2(0, 60)
	target.pos = Vector2(0, 20)
	target.heading = deg_to_rad(180.0 + 68.0)   # the front turned 68 deg away from us
	target.turret_yaw = target.heading
	target.prev_pos = target.pos
	target.prev_heading = target.heading
	target.prev_turret_yaw = target.heading
	# aim at the middle of the longest ricochet band of the sim's own query
	var offs := _ricochet_offsets("pz4h", "tiger1", 68.0, 40.0)
	assert_gt(offs.size(), 8, "a band wider than the dispersion exists at 68 deg")
	var best: Array[float] = []
	var run: Array[float] = []
	for o in offs:
		if not run.is_empty() and o - run[run.size() - 1] > 0.15:
			run = []
		run.append(o)
		if run.size() > best.size():
			best = run.duplicate()
	var aim := target.pos + Vector2(best[best.size() / 2], 0.0)
	me.turret_yaw = SimMath.heading_of(aim - me.pivot())
	me.prev_turret_yaw = me.turret_yaw
	var seat := ScriptedSeat.new()
	seat.aim = aim
	duel.controllers[0] = seat
	var hit: SimEvent = null
	for i in 120:
		duel._process(1.0 / 30.0)
		for e in m.event_log:
			if e.type == &"shell_hit":
				hit = e
				break
		if hit != null:
			break
	assert_not_null(hit, "the shot hit the target")
	assert_eq(hit.data["result"], "ricochet", "and bounced")
	assert_eq(hit.data["face"], "front")
	assert_gt(float(hit.data["theta_deg"]), 70.0, "past the ricochet angle")
	assert_eq(hit.data["damage"], 0)
	# the view saw it
	var marker_texts: Array = []
	for mk: Dictionary in duel._hud._markers:
		marker_texts.append(mk["text"])
	assert_has(marker_texts, "RICOCHET", "HUD marker")
	var bounce_dirs: Array[Vector2] = []
	for t: FxView.Timed in duel._fx._timed:
		if t.fade_material != null:
			bounce_dirs.append(Vector2(t.velocity.x, t.velocity.z).normalized())
	assert_eq(bounce_dirs.size(), 1, "one bounced tracer")
	assert_gt(bounce_dirs[0].dot(SimMath.dir(target.heading)), 0.0, "it flies away from the front face")
	for i in 5:
		duel._process(1.0 / 30.0)   # tracer end, fade, audio update keep running without errors
	assert_eq(m.defs[0].gun.id, "kwk40_l48")

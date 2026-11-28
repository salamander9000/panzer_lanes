extends GutTest
## Game-side pieces of the duel: the scene end to end (headless), the player controller's command mapping, the tank
## view interpolation and the armour outline wiring. No rules are tested here; those live in tests/sim.

var _db: DataDB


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
	duel._on_start_requested("pz4h", "tiger1", "flank")
	assert_not_null(duel._match)
	assert_true(duel._match.errors.is_empty())
	assert_true(duel.controllers[0] is PlayerController, "seat 0 is the player")
	assert_true(duel.controllers[1] is IdleController, "seat 1 is the idle target (the bot hook)")
	for i in 60:
		duel._process(1.0 / 30.0)
	assert_eq(duel._match.state.tick, 60, "one tick per 1/30 s of frame time")
	duel._pause()
	var tick: int = duel._match.state.tick
	duel._process(1.0)
	assert_eq(duel._match.state.tick, tick, "paused: no stepping")
	duel._resume()
	duel._process(5.0)
	assert_eq(duel._match.state.tick, tick + int(duel._cfg["duel"]["max_steps_per_frame"]), "spiral guard: capped per frame")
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
	o.refresh(m, own)
	var cols: Dictionary = _db.view("hud")["outline"]["colors"]
	var per := Armour.expected_per_face(enemy.def.gun, enemy.pivot(), own, m.rules.armour)
	assert_eq(_color_of(o, "hull_front"), ViewUtil.color(cols[per["hull"]["front"]["result"]]), "front = the sim's answer")
	assert_eq(_color_of(o, "turret_front"), ViewUtil.color(cols[per["turret"]["front"]["result"]]))
	var hidden := ViewUtil.color(_db.view("hud")["outline"]["hidden_color"])
	assert_eq(_color_of(o, "hull_rear"), hidden, "rear points away from the enemy")
	assert_eq(_color_of(o, "turret_rear"), hidden)


func test_outline_changes_when_the_hull_is_angled() -> void:
	var m := _match("m4_75", "tiger1")
	var made := _outline(m)
	var o: ArmourOutline = made[0]
	var own := m.state.tanks[0]
	o.refresh(m, own)
	var square := _color_of(o, "hull_front")
	assert_ne(square, ViewUtil.color(_db.view("hud")["outline"]["hidden_color"]), "square on: the front faces the enemy")
	own.heading = deg_to_rad(75.0)   # sideways to the enemy: the left / right strip faces it now
	o.refresh(m, own)
	var hidden := ViewUtil.color(_db.view("hud")["outline"]["hidden_color"])
	assert_ne(_color_of(o, "hull_left"), hidden, "a side now faces the Tiger")
	assert_eq(_color_of(o, "hull_right"), hidden, "the far side does not")


func test_outline_neutral_without_a_living_enemy_and_hidden_when_dead() -> void:
	var m := _match()
	var made := _outline(m)
	var o: ArmourOutline = made[0]
	m.state.tanks[1].alive = false
	o.refresh(m, m.state.tanks[0])
	var hidden := ViewUtil.color(_db.view("hud")["outline"]["hidden_color"])
	for key: String in o._mats:
		assert_eq(_color_of(o, key), hidden, key)
	m.state.tanks[0].alive = false
	o.refresh(m, m.state.tanks[0])
	assert_false((o._strips["hull_front"] as MeshInstance3D).visible)

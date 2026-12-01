extends GutTest
## The readability aids in the duel scene (ADR 0043): the info plates and the threat cue follow the fair view (never a tank the team does
## not see), the settings turn them on / off and swap the old enemy bars, the ALT cards hide the plates, and both work in the third-person
## camera. The rules themselves: test_info_plates.gd, test_threat_cue.gd.

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())


func _duel(opponent: String = "still") -> Node:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	await get_tree().process_frame
	duel._seed_arg = 3
	duel._start_panel._range.select(2)   # the long preset: the 100 m sight these view tests were written for (the default is 50 m, ADR 0045)
	duel._on_start_requested("pz4h", "m4_75", "headon", opponent)
	duel.cursor_override = duel.get_viewport().get_visible_rect().size * 0.5
	return duel


func _place(duel: Node, id: int, p: Vector2, heading: float = 0.0) -> void:
	var t: TankState = duel._match.state.tanks[id]
	t.pos = p
	t.prev_pos = p
	t.heading = heading
	t.prev_heading = heading
	t.turret_yaw = heading
	t.prev_turret_yaw = heading


func _refresh(duel: Node) -> void:
	duel._sight.refresh(duel._match.state)
	duel._render(0.0, 0.0)
	duel._hud._plates.refresh()


func test_defaults_come_from_the_data_and_the_layers_are_shown() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	assert_eq(hud.plates_mode, str(_db.view("hud")["info_plates"]["default_mode"]))
	assert_eq(hud.threat_cue_on, bool(_db.view("hud")["threat_cue"]["default_on"]))
	_refresh(duel)
	hud._process(0.0)
	assert_true(hud._plates.visible)
	assert_true(hud._threat.visible)


func test_the_settings_hide_the_layers_and_bring_the_old_enemy_bars_back() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	_place(duel, 0, Vector2(0, 0))
	_place(duel, 1, Vector2(30, 0))
	_refresh(duel)
	hud.plates_mode = "off"
	hud.threat_cue_on = false
	hud._process(0.0)
	assert_false(hud._plates.visible)
	assert_false(hud._threat.visible)
	hud.plates_mode = "compact"
	hud._process(0.0)
	assert_true(hud._plates.visible)
	assert_eq(hud._plates.mode, "compact")
	hud.stats_forced = true   # the ALT cards say the same and more: the plates step aside
	hud._process(0.0)
	assert_true(hud._cards.visible)
	assert_false(hud._plates.visible)


func test_a_plate_only_for_a_tank_the_team_sees() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	_place(duel, 0, Vector2(0, 0))
	_place(duel, 1, Vector2(0, 160))   # beyond the 100 m sight
	_refresh(duel)
	assert_false(duel._sight.seen.has(1))
	assert_false(hud._plates._plates.has(1), "an unseen enemy has no plate (fair view, ADR 0016)")
	assert_false(hud._plates._plates.has(0), "never on the own tank")
	assert_eq(hud._plates.placed().size(), 0)
	_place(duel, 1, Vector2(30, 0))
	_refresh(duel)
	assert_true(duel._sight.seen.has(1))
	assert_true(hud._plates._plates.has(1), "in sight: a plate")
	var placed := hud._plates.placed()
	assert_eq(placed.size(), 1)
	assert_true(Rect2(Vector2.ZERO, duel.get_viewport().get_visible_rect().size).intersects(placed[0]["rect"]), "on screen")


func test_the_threat_cue_names_only_a_seen_gun_that_bears_on_you() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	_place(duel, 0, Vector2(0, 0))
	_place(duel, 1, Vector2(0, -60), PI)   # facing the own tank
	duel._sight.refresh(duel._match.state)
	hud._threat.bind(duel._match, 0, duel._cam, duel._views, duel._sight, null)
	hud._threat.visible = true
	hud._threat._process(1.0)
	assert_eq(hud._threat.threats().size(), 1, "its gun is on you")
	_place(duel, 1, Vector2(0, -60), 0.0)   # turned away
	hud._threat._process(1.0)
	assert_eq(hud._threat.threats().size(), 0)


func test_third_person_shows_plates_and_the_cue_without_errors() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	_place(duel, 0, Vector2(0, 0))
	_place(duel, 1, Vector2(0, -40), PI)
	duel._set_camera_mode(CameraRig.Mode.THIRD_PERSON)
	duel._tp_yaw = 0.0
	_refresh(duel)
	duel._sight.refresh(duel._match.state)
	hud._process(0.0)
	hud._threat._process(1.0)
	hud._plates._process(1.0)
	assert_eq(hud._threat.threats().size(), 1)
	var placed := hud._plates.placed()
	assert_eq(placed.size(), 1, "the enemy ahead has a plate")
	hud.queue_redraw()
	await get_tree().process_frame


func test_the_cue_direction_behind_the_third_person_camera_uses_the_camera_axes() -> void:
	var duel := await _duel()
	_place(duel, 0, Vector2(0, 0))
	duel._set_camera_mode(CameraRig.Mode.THIRD_PERSON)
	duel._tp_yaw = 0.0   # looking north
	_refresh(duel)
	var cam: CameraRig = duel._cam
	var own: Vector3 = duel._views[0].hull_root.global_position
	var ahead := cam.screen_angle(own, own + Vector3(0, 0, -30))
	var behind := cam.screen_angle(own, own + Vector3(0, 0, 30))   # behind the camera: not projectable
	var right := cam.screen_angle(own, own + Vector3(30, 0, 0))
	assert_almost_eq(ahead, -PI * 0.5, 0.35, "north is up on the screen")
	assert_almost_eq(behind, PI * 0.5, 0.35, "south is down")
	assert_almost_eq(right, 0.0, 0.35, "east is right")


func test_in_third_person_an_enemy_behind_the_camera_still_gets_an_edge_arrow_and_a_hit_arc() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	_place(duel, 0, Vector2(0, 0))
	_place(duel, 1, Vector2(0, 40))   # south, behind the camera that looks north
	duel._set_camera_mode(CameraRig.Mode.THIRD_PERSON)
	duel._tp_yaw = 0.0
	_refresh(duel)
	assert_true(duel._sight.seen.has(1))
	var arrows := hud.edge_arrows()
	assert_eq(arrows.size(), 1, "an arrow for the enemy we cannot project")
	assert_gt((arrows[0]["dir"] as Vector2).y, 0.9, "pointing down: it is behind us")
	hud._hit_dirs.append({"dir": Vector2(0, 1), "ttl": 1.0})   # a shell that came from the south
	var arcs := hud.hit_indicators()
	assert_eq(arcs.size(), 1, "a hit from behind is shown")
	assert_almost_eq(float(arcs[0]["angle"]), PI * 0.5, 0.35)

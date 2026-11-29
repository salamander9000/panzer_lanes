extends GutTest
## View fairness (ADR 0016 B031, ADR 0018, B023 / B040): the shared world rectangle (pure maths on every aspect ratio, and in
## the duel: enemies outside it are edge arrows only), the HULL-DOWN tag, the end banner. Sight itself:
## tests/sim/test_vision.gd; the older drawing-follows-sight tests: test_fair_view.gd.

const SCREENS: Array[Vector2] = [Vector2(3440, 1440), Vector2(2560, 1440), Vector2(1920, 1080), Vector2(1920, 1200)]

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())


func _rect(u: float) -> Vector2:
	var f: Dictionary = _db.view("camera")["follow"]
	var r: Dictionary = f["zoom_rects_m"]
	return CameraMath.zoom_rect(u, float(f["zoom_default"]), Vector2(r["close"][0], r["close"][1]),
		Vector2(r["default"][0], r["default"][1]), Vector2(r["far"][0], r["far"][1]))


# --- the pure rectangle maths ----------------------------------------------------------------------------------------

func test_world_rect_and_contains_with_the_border_inside() -> void:
	var focus := Vector2(10, -20)
	var size := Vector2(130, 88)
	var r := CameraMath.world_rect(focus, size)
	assert_eq(r.position, Vector2(-55, -64))
	assert_eq(r.size, size)
	assert_true(CameraMath.rect_contains(focus, size, focus))
	assert_true(CameraMath.rect_contains(focus, size, Vector2(75, -20)), "exactly on the east border: inside")
	assert_false(CameraMath.rect_contains(focus, size, Vector2(75.01, -20)), "just outside east")
	assert_true(CameraMath.rect_contains(focus, size, Vector2(10, 24)), "exactly on the south border")
	assert_false(CameraMath.rect_contains(focus, size, Vector2(10, 24.01)), "just outside south")
	assert_false(CameraMath.rect_contains(focus, size, Vector2(-55.01, -64.01)), "outside both ways")
	assert_true(CameraMath.rect_contains(focus, size, Vector2(-55, -64)), "the corner is inside")


func test_border_point_lies_on_the_border_along_the_ray_from_the_centre() -> void:
	var focus := Vector2(5, 5)
	var size := Vector2(130, 88)
	var east := CameraMath.rect_border_point(focus, size, Vector2(205, 5))
	assert_eq(east, Vector2(70, 5), "straight east: the east border")
	var north := CameraMath.rect_border_point(focus, size, Vector2(5, -500))
	assert_eq(north, Vector2(5, -39), "straight north (the sim's -z)")
	var diag := CameraMath.rect_border_point(focus, size, focus + Vector2(130, 130))
	assert_almost_eq(diag.x, 5.0 + 44.0, 1e-4, "a steep diagonal leaves through the north / south border")
	assert_almost_eq(diag.y, 5.0 + 44.0, 1e-4)
	var inside := CameraMath.rect_border_point(focus, size, focus + Vector2(10, 0))
	assert_eq(inside, Vector2(70, 5), "a point inside is pushed out to the border on the same ray")
	assert_eq(CameraMath.rect_border_point(focus, size, focus), focus, "the centre itself has no direction")
	for p: Vector2 in [Vector2(300, 40), Vector2(-90, 200), Vector2(7, -300), Vector2(-60, -50)]:
		var b := CameraMath.rect_border_point(focus, size, p)
		assert_true(CameraMath.rect_contains(focus, size, b + (focus - b).normalized() * 1e-3), "just inside the border")
		assert_false(CameraMath.rect_contains(focus, size, b + (b - focus).normalized() * 1e-3), "just beyond it is outside")
		assert_lt(absf((b - focus).cross(p - focus)), 1e-2, "on the ray towards the point")


func test_the_rectangle_is_the_same_world_size_on_every_aspect_and_fits_every_screen() -> void:
	var f: Dictionary = _db.view("camera")["follow"]
	for u: float in [float(f["zoom_default"]), 1.0]:
		var size := _rect(u)
		for sc in SCREENS:
			var aspect := sc.x / sc.y
			var d := CameraMath.fit_distance(size, float(f["focus_height_m"]), float(f["pitch_deg"]), float(f["fov_deg"]), aspect)
			var focus := Vector2(33, -12)
			var worst := 0.0
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					var corner := focus + Vector2(sx * size.x * 0.5, sz * size.y * 0.5)
					assert_true(CameraMath.rect_contains(focus, size, corner), "corner of the rectangle at %s zoom %.1f" % [sc, u])
					var n := CameraMath.ground_ndc(corner, 0.0, focus, float(f["focus_height_m"]), float(f["pitch_deg"]), d,
						float(f["fov_deg"]), aspect)
					worst = maxf(worst, maxf(absf(n.x), absf(n.y)))
			assert_almost_eq(worst, 1.0, 2e-3, "the whole rectangle is visible and touches the screen edge at %s zoom %.1f" % [sc, u])
			# arrow points on the border land on the screen as well
			for p: Vector2 in [Vector2(500, -12), Vector2(33, 500), Vector2(-400, -400), Vector2(33, -500)]:
				var b := CameraMath.rect_border_point(focus, size, p)
				var nb := CameraMath.ground_ndc(b, 0.0, focus, float(f["focus_height_m"]), float(f["pitch_deg"]), d,
					float(f["fov_deg"]), aspect)
				assert_lte(maxf(absf(nb.x), absf(nb.y)), 1.0 + 2e-3, "arrow point on the border is on screen: %s %s" % [sc, p])


func test_the_default_rectangle_is_the_data_one_whatever_the_screen() -> void:
	var f: Dictionary = _db.view("camera")["follow"]
	assert_eq(_rect(float(f["zoom_default"])), Vector2(f["zoom_rects_m"]["default"][0], f["zoom_rects_m"]["default"][1]))
	assert_eq(_rect(1.0), Vector2(f["zoom_rects_m"]["far"][0], f["zoom_rects_m"]["far"][1]))
	assert_gte(_rect(1.0).x, 200.0, "far is at least 200 m across (ADR 0016)")


# --- in the duel -------------------------------------------------------------------------------------------------------

func _duel(opponent: String = "still") -> Node:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	await get_tree().process_frame
	duel._seed_arg = 3
	duel._on_start_requested("pz4h", "m4_75", "headon", opponent)
	duel.cursor_override = duel.get_viewport().get_visible_rect().size * 0.5   # no look-ahead: focus = own tank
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


func test_enemy_in_sight_outside_the_rectangle_is_only_an_edge_arrow() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	_place(duel, 0, Vector2(0, 0))
	_place(duel, 1, Vector2(50, 0))   # 50 m east: in sight (100 m), inside the 130 m wide rectangle (half 65)
	_refresh(duel)
	assert_true(duel._views[1].visible, "inside the rectangle: drawn")
	assert_eq(hud.enemy_bar_ids(), [1] as Array[int], "with its bar")
	assert_eq(hud.edge_arrows().size(), 0, "and no arrow")
	_place(duel, 1, Vector2(80, 0))   # in sight, 15 m outside the rectangle
	_refresh(duel)
	assert_true(duel._sight.seen.has(1), "still in the team's sight")
	assert_false(duel._views[1].visible, "outside the rectangle: no hull, no plate")
	assert_eq(hud.enemy_bar_ids(), [] as Array[int], "no HP bar")
	for m in hud.tank_markers():
		assert_ne(int(m["id"]), 1, "no team marker for it either")
	assert_eq(hud.hull_down_tags().size(), 0, "no tag")
	var arrows := hud.edge_arrows()
	assert_eq(arrows.size(), 1, "an edge arrow instead")
	assert_almost_eq(float(arrows[0]["dist"]), 80.0, 0.5)
	assert_gt((arrows[0]["dir"] as Vector2).x, 0.9, "pointing east")
	var vp: Vector2 = duel.get_viewport().get_visible_rect().size
	var rect: Array[Vector2] = duel._sight.view_rect()
	var border := CameraMath.rect_border_point(rect[0], rect[1], Vector2(80, 0))
	assert_almost_eq(border.x, rect[0].x + rect[1].x * 0.5, 1e-3, "the arrow sits on the east border of the rectangle")
	var margin := float(_db.view("hud")["edge_arrow"]["margin_px"])
	var want: Vector2 = duel._cam.screen_of(ViewUtil.v3(border, 0.0))
	assert_almost_eq((arrows[0]["pos"] as Vector2).x, clampf(want.x, margin, vp.x - margin), 0.5)
	# it walks back in: drawn again, no arrow
	_place(duel, 1, Vector2(64.9, 0))
	_refresh(duel)
	assert_true(duel._views[1].visible)
	assert_eq(hud.edge_arrows().size(), 0)


func test_the_arrow_follows_the_zoom_the_rectangle_grows_with() -> void:
	var duel := await _duel()
	_place(duel, 0, Vector2(0, 0))
	_place(duel, 1, Vector2(80, 0))
	_refresh(duel)
	assert_eq(duel._hud.edge_arrows().size(), 1, "default zoom: 80 m is outside")
	duel._cam.zoom = 1.0   # far: 310 m wide
	duel._cam.reset()
	_refresh(duel)
	assert_eq(duel._hud.edge_arrows().size(), 0, "far zoom: inside the rectangle, no arrow")
	assert_true(duel._views[1].visible, "drawn")


func test_third_person_has_no_rectangle() -> void:
	var duel := await _duel()
	_place(duel, 0, Vector2(0, 0))
	_place(duel, 1, Vector2(80, 0))
	duel._cam.mode = CameraRig.Mode.THIRD_PERSON
	_refresh(duel)
	assert_true(duel._sight.view_rect().is_empty())
	assert_true(duel._views[1].visible, "only sight limits the debug third-person camera")


func test_effects_of_a_shooter_outside_the_rectangle_are_not_drawn_but_its_hit_arc_is() -> void:
	var duel := await _duel()
	var fx: FxView = duel._fx
	var hud: Hud = duel._hud
	_place(duel, 0, Vector2(0, 0))
	_place(duel, 1, Vector2(85, 0), PI)   # in sight, outside the rectangle, facing west
	_refresh(duel)
	var before := fx._timed.size()
	var events: Array[SimEvent] = duel._match.step({1: TankCommand.make(0.0, 0.0, Vector2(0, 0), true)})
	duel._sight.refresh(duel._match.state)
	fx.on_step(events)
	hud.on_step(events)
	assert_eq(events.filter(func(e: SimEvent) -> bool: return e.type == &"shot_fired").size(), 1, "the enemy fired")
	assert_eq(fx._timed.size(), before, "no muzzle flash or smoke from outside the rectangle")
	var tr: FxView.Tracer = fx._tracers.values()[0]
	assert_false(tr.shown, "no tracer while it is outside")
	assert_eq(hud.edge_arrows().size(), 1)
	assert_true(hud.edge_arrows()[0]["flash"], "its shot flashes the arrow")
	# the shell hits us: the hit direction arc still shows
	var hit := {"shell": int(fx._tracers.keys()[0]), "owner": 1, "target": 0, "part": "hull", "face": "front", "impact_deg": 10.0,
		"theta_deg": 10.0, "effective_mm": 80.0, "pen": 100.0, "distance": 85.0, "r": 1.0, "result": "pen", "damage": 40,
		"hp": 100, "point": [3.0, 0.0], "hit_height": 1.0, "over": 0}
	hud.on_step([SimEvent.new(2, &"shell_hit", hit)] as Array[SimEvent])
	assert_eq(hud.hit_indicators().size(), 1, "a hit from a shooter outside the rectangle shows the arc")
	# the same shot with the shooter inside the rectangle: flash and tracer are drawn, no arc
	fx.clear()
	_place(duel, 1, Vector2(55, 0), PI)
	duel._match.state.tanks[1].reload_left_s = 0.0   # loaded again
	_refresh(duel)
	before = fx._timed.size()
	events = duel._match.step({1: TankCommand.make(0.0, 0.0, Vector2(0, 0), true)})
	duel._sight.refresh(duel._match.state)
	fx.on_step(events)
	assert_gt(fx._timed.size(), before, "inside: muzzle flash drawn")
	assert_true((fx._tracers.values()[0] as FxView.Tracer).shown)


# --- HULL-DOWN tag ------------------------------------------------------------------------------------------------------

func test_hull_down_tag_over_a_drawn_enemy_behind_a_low_wall() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	# the low wall wall_nw is at (-18, -30), 1.2 m thick in x: the enemy stands right behind it (west), we shoot from the east
	_place(duel, 0, Vector2(12, -30), PI)
	_place(duel, 1, Vector2(-23, -30), 0.0)
	_refresh(duel)
	assert_true(duel._views[1].visible, "35 m: drawn")
	var tags := hud.hull_down_tags()
	assert_eq(tags.size(), 1, "one tag, over the enemy")
	assert_eq(tags[0]["id"], 1)
	assert_false(tags[0]["own"])
	var bar_top: Vector2 = duel._cam.screen_of(ViewUtil.v3(Vector2(-23, -30), 0.0))
	assert_lt((tags[0]["screen"] as Vector2).y, bar_top.y, "above the tank")
	# in the open: no tag
	_place(duel, 1, Vector2(-5, -30), 0.0)
	_refresh(duel)
	assert_eq(hud.hull_down_tags().size(), 0, "no wall between: no tag")
	# a hull-down enemy that is outside the rectangle gets no tag (it is not drawn)
	_place(duel, 0, Vector2(70, -30), PI)
	_place(duel, 1, Vector2(-23, -30), 0.0)
	_refresh(duel)
	assert_false(duel._views[1].visible)
	assert_eq(hud.hull_down_tags().size(), 0)


func test_hull_down_tag_on_the_own_tank_when_it_is_the_one_behind_the_wall() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	_place(duel, 0, Vector2(-23, -30), 0.0)   # we are behind the wall, the enemy east of it
	_place(duel, 1, Vector2(12, -30), PI)
	_refresh(duel)
	var tags := hud.hull_down_tags()
	assert_eq(tags.size(), 1, "only the own tag: the enemy stands in the open")
	assert_true(tags[0]["own"])
	assert_eq(tags[0]["id"], 0)
	duel._match.state.tanks[1].alive = false   # a dead shooter does not count
	_refresh(duel)
	assert_eq(hud.hull_down_tags().size(), 0)


func test_hull_down_tag_keys_are_in_the_data() -> void:
	var tag: Dictionary = _db.view("hud")["hull_down_tag"]
	assert_eq(tag["text"], "HULL-DOWN")
	assert_gt(float(tag["font_size"]), 0.0)
	assert_eq((tag["color"] as Array).size(), 4)
	assert_true(tag.has("offset_px"))


# --- end banner ---------------------------------------------------------------------------------------------------------

func test_banner_wording_win_lose_and_target_practice() -> void:
	var duel := await _duel("still")
	var hud: Hud = duel._hud
	hud.end_state = Hud.End.WON
	assert_eq(hud.end_banner_text(), "TARGET DESTROYED", "still target = target practice")
	hud.end_state = Hud.End.LOST
	assert_eq(hud.end_banner_text(), "YOU LOSE")
	var bot_duel := await _duel("normal")
	bot_duel._hud.end_state = Hud.End.WON
	assert_eq(bot_duel._hud.end_banner_text(), "YOU WIN", "against a bot")
	bot_duel._hud.end_state = Hud.End.LOST
	assert_eq(bot_duel._hud.end_banner_text(), "YOU LOSE")
	bot_duel._hud.end_state = Hud.End.NONE
	assert_eq(bot_duel._hud.end_banner_text(), "")


func test_banner_sits_toward_the_top_and_is_smaller() -> void:
	var cfg: Dictionary = _db.view("hud")
	var y: float = cfg["end_banner"]["y_frac"]
	assert_gt(y, 0.0)
	assert_lt(y, 0.25, "toward the top: the wreck at the screen centre stays visible")
	assert_lte(float(cfg["end_banner"]["font_size"]), 44.0)

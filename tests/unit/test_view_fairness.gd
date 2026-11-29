extends GutTest
## View fairness (ADR 0016 B066, ADR 0018, B023 / B040): every enemy in sight that is on screen is drawn, off screen ones are
## edge arrows (in the duel); the camera fit's data; the HULL-DOWN tag; the end banner. Sight itself:
## tests/sim/test_vision.gd; the older drawing-follows-sight tests: test_fair_view.gd.

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())


func _rect(u: float) -> Vector2:
	var f: Dictionary = _db.view("camera")["follow"]
	var r: Dictionary = f["zoom_rects_m"]
	return CameraMath.zoom_rect(u, float(f["zoom_default"]), Vector2(r["close"][0], r["close"][1]),
		Vector2(r["default"][0], r["default"][1]), Vector2(r["far"][0], r["far"][1]))


# --- the camera fit (the shared rectangle is a camera guarantee only) -----------------------------------------------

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


## B066 (ADR 0016, 2026-11-30 amendment): every enemy in sight that is on screen is drawn, wherever the camera fit's
## rectangle ends; edge arrows only for enemies in sight whose screen position is outside the viewport.
func test_enemy_in_sight_on_screen_beyond_the_old_rectangle_is_drawn_and_has_no_arrow() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	var vp: Vector2 = duel.get_viewport().get_visible_rect().size
	_place(duel, 0, Vector2(0, 0))
	# the fit guarantees 130 x 88 m on every screen but a wider screen shows more ground on the focus row (here: 16:9 shows
	# about +-81 m): a tank 72 m east is beyond the old rectangle (half 65 m) and on screen
	_place(duel, 1, Vector2(72, 0))
	_refresh(duel)
	var s: Vector2 = duel._cam.screen_of(ViewUtil.v3(Vector2(72, 0), 0.0))
	assert_true(Rect2(Vector2.ZERO, vp).has_point(s), "that point is on screen (viewport %s, point %s)" % [vp, s])
	assert_true(duel._sight.seen.has(1), "in the team's sight")
	assert_true(duel._sight.tank_shown(duel._match.state.tanks[1]))
	assert_true(duel._views[1].visible, "drawn: hull and team plate")
	assert_eq(hud.enemy_bar_ids(), [1] as Array[int], "with its name / HP bar")
	assert_eq(hud.edge_arrows().size(), 0, "no edge arrow for a tank that is on screen")


func test_enemy_in_sight_off_screen_is_an_edge_arrow_without_bar_or_marker() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	_place(duel, 0, Vector2(0, 0))
	_place(duel, 1, Vector2(95, 0))   # in sight, far east of any window here
	_refresh(duel)
	var vp: Vector2 = duel.get_viewport().get_visible_rect().size
	var s: Vector2 = duel._cam.screen_of(ViewUtil.v3(Vector2(95, 0), 0.0))
	assert_false(Rect2(Vector2.ZERO, vp).has_point(s), "off screen (viewport %s, point %s)" % [vp, s])
	assert_true(duel._sight.seen.has(1), "still in the team's sight")
	assert_eq(hud.enemy_bar_ids(), [] as Array[int], "no bar off screen")
	for m in hud.tank_markers():
		assert_ne(int(m["id"]), 1, "no team marker off screen")
	var arrows := hud.edge_arrows()
	assert_eq(arrows.size(), 1, "an edge arrow")
	assert_eq(arrows[0]["id"], 1)
	assert_gt((arrows[0]["dir"] as Vector2).x, 0.9, "pointing east")
	var margin := float(_db.view("hud")["edge_arrow"]["margin_px"])
	assert_almost_eq((arrows[0]["pos"] as Vector2).x, vp.x - margin, 0.5, "on the inset right edge")
	# it walks back on screen: bar, no arrow
	_place(duel, 1, Vector2(20, 0))
	_refresh(duel)
	assert_eq(hud.enemy_bar_ids(), [1] as Array[int])
	assert_eq(hud.edge_arrows().size(), 0)


func test_unseen_enemy_has_neither_bar_nor_arrow_on_or_off_screen() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	_place(duel, 0, Vector2(0, 0))
	for p: Vector2 in [Vector2(0, 110), Vector2(160, 0)]:   # out of the 100 m sight: ahead (on screen at far zoom) and far east
		_place(duel, 1, p)
		_refresh(duel)
		assert_false(duel._sight.seen.has(1), "beyond 100 m: not seen at %s" % p)
		assert_false(duel._views[1].visible)
		assert_eq(hud.enemy_bar_ids(), [] as Array[int], "no bar at %s" % p)
		assert_eq(hud.edge_arrows().size(), 0, "no arrow at %s" % p)
		assert_eq(hud.tank_markers().filter(func(m: Dictionary) -> bool: return int(m["id"]) == 1).size(), 0, "no marker at %s" % p)


func test_effects_of_an_enemy_in_sight_are_drawn_on_screen_beyond_the_old_rectangle() -> void:
	var duel := await _duel()
	var fx: FxView = duel._fx
	_place(duel, 0, Vector2(0, 0))
	_place(duel, 1, Vector2(70, 0), PI)   # in sight, beyond the old 65 m half-width, facing west
	_refresh(duel)
	var before := fx._timed.size()
	var events: Array[SimEvent] = duel._match.step({1: TankCommand.make(0.0, 0.0, Vector2(0, 0), true)})
	duel._sight.refresh(duel._match.state)
	fx.on_step(events)
	assert_eq(events.filter(func(e: SimEvent) -> bool: return e.type == &"shot_fired").size(), 1, "the enemy fired")
	assert_gt(fx._timed.size(), before, "muzzle flash drawn")
	assert_true((fx._tracers.values()[0] as FxView.Tracer).shown, "tracer drawn")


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

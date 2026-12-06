extends GutTest
## Fair view (ADR 0016), game side: what is drawn follows the sim's sight rule. Enemy meshes, bars, markers, tracers,
## effects and the armour outline only for enemies the team sees; wrecks always; markers when zoomed out; the sight ring;
## edge arrows for visible enemies off screen; a direction arc for hits from an unseen shooter. Sight itself is tested
## in tests/sim/test_vision.gd; camera fitting in test_camera_math.gd.

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())


## A started duel (headon: player (0, 60) facing north, enemy (0, -60), 120 m apart = out of the 100 m sight).
func _duel(opponent: String = "still") -> Node:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	await get_tree().process_frame
	duel._seed_arg = 3
	duel._start_panel._range.select(2)   # the long preset: the 100 m sight these view tests were written for (the default is 50 m, ADR 0045)
	duel._on_start_requested("pz4h", "m4_75", "headon", opponent)
	return duel


func _place(t: TankState, p: Vector2) -> void:
	t.pos = p
	t.prev_pos = p


## Moves the enemy, asks the sight again and redraws.
func _move_enemy(duel: Node, p: Vector2) -> void:
	_place(duel._match.state.tanks[1], p)
	duel._sight.refresh(duel._match.state)
	duel._render(0.0, 0.0)


## The cursor on the screen centre (no look-ahead), as the headless test window has no real mouse.
func _centre_cursor(duel: Node) -> void:
	duel.cursor_override = duel.get_viewport().get_visible_rect().size * 0.5


# --- drawing follows sight ---------------------------------------------------------------------------------------

func test_enemy_out_of_sight_is_not_drawn_in_sight_is_and_a_wreck_always_is() -> void:
	var duel := await _duel()
	var enemy: TankState = duel._match.state.tanks[1]
	duel._render(0.0, 0.0)
	assert_false(duel._views[1].visible, "120 m away: out of the 100 m sight, mesh and team plate hidden")
	assert_true(duel._views[0].visible, "the own tank is always drawn")
	assert_eq(duel._hud.enemy_bar_ids(), [] as Array[int], "no name / HP bar for an unseen enemy")
	_move_enemy(duel, Vector2(0, 0))   # 60 m: clear line of sight along the x = 0 corridor
	assert_true(duel._views[1].visible, "in sight: drawn")
	assert_eq(duel._hud.enemy_bar_ids(), [1] as Array[int], "with its HP bar")
	_move_enemy(duel, Vector2(0, -60))
	assert_false(duel._views[1].visible, "out of sight again")
	enemy.alive = false
	enemy.hp = 0
	duel._sight.refresh(duel._match.state)
	duel._render(0.0, 0.0)
	assert_true(duel._views[1].visible, "a wreck is always drawn, seen or not")
	assert_eq(duel._hud.enemy_bar_ids(), [] as Array[int], "but a dead enemy has no HP bar")
	duel._views[1].expired = true
	duel._render(0.0, 0.0)
	assert_false(duel._views[1].visible, "a wreck that expired is gone")


func _brace(duel: Node, t: TankState, ticks: int) -> void:
	var st: MatchState = duel._match.state
	t.statuses.append(StatusState.make("brace", st.tick, st.tick + ticks, t.id, "brace"))
	Abilities.refresh_mods(st)


func test_a_braced_enemy_shows_a_tag_only_while_seen_and_braced_b297() -> void:
	var duel := await _duel()
	var st: MatchState = duel._match.state
	var enemy: TankState = st.tanks[1]
	_move_enemy(duel, Vector2(0, 0))   # in sight, on screen
	assert_eq(duel._hud.braced_tags().size(), 0, "not braced: no tag")
	_brace(duel, enemy, 120)   # 4 s
	assert_gt(enemy.mods.ricochet_add, 0.0, "the status gives the points the bots read")
	var tags: Array[Dictionary] = duel._hud.braced_tags()
	assert_eq(tags.size(), 1)
	assert_eq(tags[0]["id"], 1)
	assert_almost_eq(float(tags[0]["left_s"]), 4.0, 0.05, "the status time left")
	var bar: Vector2 = duel._cam.screen_of(duel._hud._tank_top(enemy, float(_db.view("hud")["hp_bar"]["above_m"])))
	assert_lt(float((tags[0]["screen"] as Vector2).y), bar.y, "above the HP bar")
	var blind := AbilityInfo.blind_info(st, enemy)
	assert_false(blind["on"])
	enemy.statuses.append(StatusState.make("blinded", st.tick, st.tick + 90, 0, "blind"))
	var lifted: Array[Dictionary] = duel._hud.braced_tags()
	assert_lt(float((lifted[0]["screen"] as Vector2).y), float((tags[0]["screen"] as Vector2).y), "one line higher while the BLINDED tag stands under it")
	enemy.statuses.pop_back()
	_move_enemy(duel, Vector2(0, -60))   # out of sight: braced all the same, but the player sees nothing
	assert_eq(duel._hud.braced_tags().size(), 0, "an unseen enemy shows nothing")
	_move_enemy(duel, Vector2(0, 0))
	assert_eq(duel._hud.braced_tags().size(), 1)
	enemy.statuses.clear()
	Abilities.refresh_mods(st)
	assert_eq(duel._hud.braced_tags().size(), 0, "gone with the status")
	enemy.alive = false
	_brace(duel, enemy, 120)
	assert_eq(duel._hud.braced_tags().size(), 0, "a wreck is not braced")


func test_brace_info_reads_the_tanks_own_state() -> void:
	var duel := await _duel()
	var st: MatchState = duel._match.state
	var t: TankState = st.tanks[1]
	assert_false(AbilityInfo.brace_info(st, t)["on"])
	_brace(duel, t, 60)
	var info := AbilityInfo.brace_info(st, t)
	assert_true(info["on"])
	assert_almost_eq(float(info["left_s"]), 2.0, 0.05)
	t.statuses.clear()
	t.mods.ricochet_add = 0.1   # points from no brace status: shown, without a time
	assert_eq(AbilityInfo.brace_info(st, t)["left_s"], -1.0)
	t.alive = false
	assert_false(AbilityInfo.brace_info(st, t)["on"])


func test_armour_outline_ignores_enemies_out_of_sight() -> void:
	var duel := await _duel()
	var hidden := ViewUtil.color(_db.view("hud")["outline"]["hidden_color"])
	duel._outline.refresh(duel._match, duel._match.state.tanks[0], duel._sight.seen)
	for key: String in duel._outline._mats:
		assert_eq((duel._outline._mats[key] as StandardMaterial3D).albedo_color, hidden, "%s neutral: the enemy is not seen" % key)
	_move_enemy(duel, Vector2(0, 0))
	duel._outline.refresh(duel._match, duel._match.state.tanks[0], duel._sight.seen)
	assert_ne((duel._outline._mats["front"] as StandardMaterial3D).albedo_color, hidden, "seen: the front faces it")


# --- the aim line ----------------------------------------------------------------------------------------------

func test_aim_line_does_not_react_to_an_enemy_the_team_cannot_see() -> void:
	var duel := await _duel()
	var own: TankState = duel._match.state.tanks[0]
	# the enemy stands 60 m ahead but behind the house line: take a spot out of sight (beyond 100 m) straight on the line
	_move_enemy(duel, Vector2(0, -60))   # 120 m: unseen
	duel._player.aim_point = Vector2(0, -60)
	var blind: Dictionary = duel._hud.aim_preview()
	assert_ne(blind["end_kind"], "tank", "an unseen tank is not on the path")
	assert_eq(blind["target"], -1, "and not the intended target: nothing snaps to it")
	_move_enemy(duel, Vector2(100, 100))   # far away from the line: the same answer without any enemy there
	duel._player.aim_point = Vector2(0, -60)   # (the render step puts the aim point under the cursor)
	var elsewhere: Dictionary = duel._hud.aim_preview()
	assert_eq(blind["path"], elsewhere["path"], "the path is the same whether or not an unseen tank is on the line")
	assert_eq(blind["aim_height_m"], elsewhere["aim_height_m"])
	_move_enemy(duel, Vector2(0, 0))   # 60 m: seen
	duel._player.aim_point = Vector2(0, 0)
	var seen: Dictionary = duel._hud.aim_preview()
	assert_eq(seen["target"], 1)
	assert_eq(seen["end_kind"], "tank", "a seen tank ends the path")
	assert_eq((seen["path"] as Array)[0], Vector3(own.muzzle().x, own.def.muzzle_height_m, own.muzzle().y), "from the sim muzzle")


func test_aim_line_blocked_mark_is_data_driven_and_the_draw_runs() -> void:
	var duel := await _duel()
	_move_enemy(duel, Vector2(0, 0))
	duel._player.aim_point = Vector2(0, 0)
	duel._hud.size = Vector2(1920, 1080)
	duel._hud._cam = duel._cam
	duel._hud.queue_redraw()
	await get_tree().process_frame   # a real draw pass over the aim line and the spread circle
	assert_true(duel._hud.aim_preview().has("path"))
	for key in ["aim_line", "spread_circle"]:
		assert_true(_db.view("hud").has(key), key)


# --- tracers and effects ---------------------------------------------------------------------------------------

func _fire(duel: Node, shooter: int, aim: Vector2) -> Array[SimEvent]:
	var events: Array[SimEvent] = duel._match.step({shooter: TankCommand.make(0.0, 0.0, aim, true)})
	duel._sight.refresh(duel._match.state)
	duel._fx.on_step(events)
	duel._hud.on_step(events)
	return events


func test_unseen_enemy_shot_has_no_flash_and_a_hidden_tracer_until_it_enters_sight() -> void:
	var duel := await _duel()
	var fx: FxView = duel._fx
	var before := fx._timed.size()
	var events := _fire(duel, 1, Vector2(0, 60))
	assert_eq(events.filter(func(e: SimEvent) -> bool: return e.type == &"shot_fired").size(), 1, "the enemy fired")
	assert_eq(fx._timed.size(), before, "no muzzle flash or smoke from an unseen gun")
	assert_eq(fx._tracers.size(), 1)
	var tr: FxView.Tracer = fx._tracers.values()[0]
	assert_false(tr.shown, "tracer hidden while the shell is out of the team's sight")
	var became_visible := false
	for i in 40:
		var ev: Array[SimEvent] = duel._match.step({})
		duel._sight.refresh(duel._match.state)
		fx.on_step(ev)
		if fx._tracers.has(tr_id(fx, tr)) and tr.shown:
			became_visible = true
			break
		if not fx._tracers.has(tr_id(fx, tr)):
			break
	assert_true(became_visible or tr.shown, "the shell is drawn once it flies into the own tank's sight")


func tr_id(fx: FxView, tr: FxView.Tracer) -> int:
	for id: int in fx._tracers:
		if fx._tracers[id] == tr:
			return id
	return -1


func test_seen_enemy_shot_and_own_shots_are_drawn() -> void:
	var duel := await _duel()
	_move_enemy(duel, Vector2(0, 0))
	var fx: FxView = duel._fx
	var before := fx._timed.size()
	_fire(duel, 1, Vector2(0, 60))
	assert_gt(fx._timed.size(), before, "a seen enemy's muzzle flash and smoke are drawn")
	assert_true((fx._tracers.values()[0] as FxView.Tracer).shown)
	_move_enemy(duel, Vector2(0, -60))   # unseen again
	fx.clear()
	before = fx._timed.size()
	_fire(duel, 0, Vector2(0, -60))
	assert_gt(fx._timed.size(), before, "our own muzzle flash is always drawn, even firing blind")
	assert_true((fx._tracers.values()[0] as FxView.Tracer).shown, "and our own tracer")


func test_hit_on_the_own_tank_is_always_shown_even_from_an_unseen_shooter() -> void:
	var duel := await _duel()
	var fx: FxView = duel._fx
	var ev := SimEvent.new(1, &"shell_hit", _hit_data(1, 0))
	var before := fx._timed.size()
	fx.on_step([ev] as Array[SimEvent])
	assert_gt(fx._timed.size(), before, "hit flash on our own tank")
	# a hit on the unseen enemy by nobody we know (e.g. fired by the enemy at its own side): not shown
	var ev2 := SimEvent.new(1, &"shell_hit", _hit_data(1, 1))
	before = fx._timed.size()
	fx.on_step([ev2] as Array[SimEvent])
	assert_eq(fx._timed.size(), before, "an unseen enemy's impact is not drawn")


## ADR 0055: only a hit by an enemy tank kicks the camera; a wave unit's or a structure's shell (`owner` -1, `owner_unit`) keeps
## the flash but no kick. Wave units and structures both reach the view as `owner_unit` (sim UnitFire), so both take `unit`.
func test_own_hit_kicks_the_camera_only_from_a_tank() -> void:
	var duel := await _duel()
	var fx: FxView = duel._fx
	var shake: Dictionary = _db.view("effects")["shake"]
	for cal: float in [37.0, 75.0, 128.0]:
		assert_gt(HitKick.trauma(shake, cal, "pen", "tank"), 0.0, "a tank's hit kicks (%d mm)" % int(cal))
		assert_eq(HitKick.trauma(shake, cal, "pen", "unit"), 0.0, "a wave unit's or structure's hit does not (%d mm)" % int(cal))
	watch_signals(fx)
	var before := fx._timed.size()
	fx.on_step([SimEvent.new(1, &"shell_hit", _hit_data(1, 0))] as Array[SimEvent])
	assert_signal_emit_count(fx, "shake_requested", 1, "a hit by the enemy tank kicks the camera")
	assert_gt(fx._timed.size(), before, "and flashes")
	for shooter: String in ["wave unit", "structure"]:
		var d := _hit_data(-1, 0)
		d["owner_unit"] = 7 if shooter == "wave unit" else 8
		before = fx._timed.size()
		fx.on_step([SimEvent.new(1, &"shell_hit", d)] as Array[SimEvent])
		assert_signal_emit_count(fx, "shake_requested", 1, "a hit by a %s does not kick the camera" % shooter)
		assert_gt(fx._timed.size(), before, "but still flashes (%s)" % shooter)


func _hit_data(owner: int, target: int) -> Dictionary:
	return {"shell": 99, "owner": owner, "target": target, "part": "hull", "face": "front", "impact_deg": 10.0,
		"theta_deg": 10.0, "effective_mm": 80.0, "pen": 100.0, "distance": 80.0, "r": 1.0, "result": "pen", "damage": 40,
		"hp": 100, "point": [0.0, 59.0], "hit_height": 1.0, "over": 0}


func test_tracer_keeps_a_minimum_width_in_pixels_when_zoomed_out() -> void:
	var duel := await _duel()
	_move_enemy(duel, Vector2(0, 0))
	_fire(duel, 0, Vector2(0, 0))
	var fx: FxView = duel._fx
	for i in 5:   # let the shell get away from the muzzle (the streak is as long as the way flown, up to streak_len_m)
		var ev: Array[SimEvent] = duel._match.step({})
		fx.on_step(ev)
	fx.render(1.0, 0.0)
	var tr: FxView.Tracer = fx._tracers.values()[0]
	var thin := tr.node.scale.x
	assert_almost_eq(thin, float(_db.view("effects")["tracer"]["width_m"]), 1e-6, "no pixel info: the data width")
	fx.render(1.0, 1.0)   # 1 px per metre (far out)
	assert_almost_eq(tr.node.scale.x, float(_db.view("effects")["tracer"]["min_px"]), 1e-6, "min_px wide on screen")
	assert_gte(tr.node.scale.z, float(_db.view("effects")["tracer"]["min_len_px"]) * 0.99, "and min_len_px long")


# --- indicators ---------------------------------------------------------------------------------------------------

func _shot_event(shooter: int, shell: int, dir: Vector2) -> SimEvent:
	return SimEvent.new(1, &"shot_fired", {"tank": shooter, "shell": shell, "pos": [0.0, -60.0], "dir": [dir.x, dir.y],
		"ammo": "ap", "hit_height": 1.0, "aim_target": "hull", "aim_height": 1.0})


func test_hit_from_an_unseen_shooter_shows_the_direction_it_came_from() -> void:
	var duel := await _duel()
	_centre_cursor(duel)
	var hud: Hud = duel._hud
	duel._render(0.0, 0.0)
	var d := _hit_data(1, 0)
	hud.on_step([_shot_event(1, 99, Vector2(0, 1)), SimEvent.new(1, &"shell_hit", d)] as Array[SimEvent])   # flew south
	var arcs := hud.hit_indicators()
	assert_eq(arcs.size(), 1, "the shooter is not seen: a direction arc")
	assert_almost_eq(float(arcs[0]["angle"]), -PI * 0.5, 0.2, "the shell flew south, so the arc points up the screen (north)")
	assert_almost_eq(float(arcs[0]["alpha"]), 1.0, 1e-6)
	hud._process(float(_db.view("hud")["hit_direction"]["duration_s"]) + 0.1)
	assert_eq(hud.hit_indicators().size(), 0, "it fades away")


func test_hit_from_a_seen_shooter_flashes_the_edge_too_but_a_hit_by_us_never_does() -> void:
	var duel := await _duel()
	_move_enemy(duel, Vector2(0, 0))
	var hud: Hud = duel._hud
	var seen_hit := _hit_data(1, 0)
	seen_hit["shell"] = 98
	hud.on_step([_shot_event(1, 98, Vector2(0, 1)), SimEvent.new(1, &"shell_hit", seen_hit)] as Array[SimEvent])
	assert_eq(hud.hit_indicators().size(), 1, "ADR 0048: every hit taken from an enemy flashes the edge, seen or not")
	hud._hit_dirs.clear()
	# a hit on the enemy by us never makes a flash
	var ours := _hit_data(0, 1)
	ours["shell"] = 97
	hud.on_step([_shot_event(0, 97, Vector2(0, -1)), SimEvent.new(1, &"shell_hit", ours)] as Array[SimEvent])
	assert_eq(hud.hit_indicators().size(), 0)


func test_visible_enemy_off_screen_gets_an_edge_arrow_and_hit_markers_of_unseen_hits_are_not_shown() -> void:
	var duel := await _duel()
	_centre_cursor(duel)
	var hud: Hud = duel._hud
	assert_eq(hud.edge_arrows().size(), 0, "an unseen enemy gets no arrow")
	_move_enemy(duel, Vector2(0, 20))   # 40 m: on screen
	assert_eq(hud.edge_arrows().size(), 0, "on screen: no arrow")
	_move_enemy(duel, Vector2(90, 60))   # 90 m east: in sight, beyond the side of the default view (the test window is square)
	var arrows := hud.edge_arrows()
	assert_eq(arrows.size(), 1, "seen but off screen: an edge arrow")
	assert_eq(arrows[0]["id"], 1)
	assert_almost_eq(float(arrows[0]["dist"]), 90.0, 0.5, "with its distance")
	var vp := duel.get_viewport().get_visible_rect().size
	var p: Vector2 = arrows[0]["pos"]
	var margin := float(_db.view("hud")["edge_arrow"]["margin_px"])
	assert_lte(absf(p.x - (vp.x - margin)), 0.5, "on the right edge, inset by the margin")
	assert_true(Rect2(Vector2.ZERO, vp).has_point(p), "inside the screen")
	assert_gt((arrows[0]["dir"] as Vector2).x, 0.9, "pointing right")
	# an off-screen shot of that enemy flashes the arrow
	hud.on_step([_shot_event(1, 96, Vector2(0, 1))] as Array[SimEvent])
	assert_true(hud.edge_arrows()[0]["flash"], "muzzle flash marker for a seen enemy shooting off screen")
	# a hit marker of an unseen target is not added
	_move_enemy(duel, Vector2(0, -60))
	duel._sight.refresh(duel._match.state)   # a second tick out of sight (the last tick's sight still counts for its events)
	var n: int = hud._markers.size()
	hud.on_step([SimEvent.new(1, &"shell_hit", _hit_data(1, 1))] as Array[SimEvent])
	assert_eq(hud._markers.size(), n, "no hit marker on an unseen enemy by an enemy")


# --- zoom: markers ------------------------------------------------------------------------------------------------

func test_team_markers_appear_when_the_hull_gets_small() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	_move_enemy(duel, Vector2(0, 0))
	assert_eq(hud.tank_markers().size(), 0, "default zoom: hulls are big enough, no markers")
	duel._cam.zoom = 1.0   # fully out
	duel._cam.reset()
	duel._render(0.0, 0.0)
	var markers := hud.tank_markers()
	assert_eq(markers.size(), 1, "far zoom: a marker on the seen enemy, none on the own tank (ADR 0048)")
	var red := ViewUtil.color(_db.view("hud")["tank_marker"]["enemy_color"])
	for m in markers:
		var c: Color = m["color"]
		assert_almost_eq(c.a, float(m["alpha"]), 1e-4, "faded in by the size")
		assert_ne(int(m["id"]), 0, "never the own tank")
		assert_almost_eq(c.r, red.r, 1e-4, "enemy = red")
	_move_enemy(duel, Vector2(0, -60))
	var ids: Array[int] = []
	for m in hud.tank_markers():
		ids.append(int(m["id"]))
	assert_eq(ids, [] as Array[int], "an unseen enemy gets no marker (and the own tank never)")
	assert_lte(float(markers[0]["alpha"]), 1.0)


# --- sight ring ---------------------------------------------------------------------------------------------------

func test_sight_ring_sits_at_the_sight_range_and_hides_when_the_tank_dies() -> void:
	var duel := await _duel()
	var ring: SightRing = duel._ring
	var own: TankState = duel._match.state.tanks[0]
	ring.suppressed = false   # with the fog on the ring is hidden (fog.json hide_sight_ring, test_fog_view.gd)
	duel._render(0.0, 0.0)
	assert_true(ring.visible)
	assert_almost_eq(ring.position.x, own.pos.x, 1e-3)
	assert_almost_eq(ring.position.z, own.pos.y, 1e-3)
	var cfg: Dictionary = _db.view("hud")["sight_ring"]
	var box := ring.mesh.get_aabb()
	var r := own.def.vision_m
	assert_almost_eq(box.size.x, 2.0 * (r + float(cfg["width_m"]) * 0.5), 0.1, "outer radius = vision_m + half the width")
	ring.update(own.pos, true, 0.1)   # far out: a metre is 0.1 px, so the ring is widened to min_px
	assert_gt(ring.mesh.get_aabb().size.x, box.size.x, "never thinner than min_px on screen")
	own.alive = false
	duel._render(0.0, 0.0)
	assert_false(ring.visible, "no ring for a dead tank")


func test_sight_ring_mesh_is_a_closed_annulus() -> void:
	var m := SightRing.ring_mesh(100.0, 2.0, 32)
	var box := m.get_aabb()
	assert_almost_eq(box.size.x, 202.0, 1e-3)
	assert_almost_eq(box.size.z, 202.0, 1e-3)
	assert_almost_eq(box.size.y, 0.0, 1e-3, "flat")
	assert_eq(m.surface_get_array_len(0), 64)


# --- the view cache ---------------------------------------------------------------------------------------------

func test_sight_view_was_seen_covers_the_last_tick() -> void:
	var s := MatchSetup.new()
	s.map_id = "duel_arena"
	s.start = "headon"
	s.add_seat(0, "pz4h")
	s.add_seat(1, "m4_75")
	var m := Match.new(_db, s, 1)
	var sight := SightView.new(0)
	sight.refresh(m.state)
	assert_false(sight.was_seen(1))
	m.state.tanks[1].pos = Vector2(0, 20)   # 40 m from the own start (0, 60): inside the 50 m sight
	sight.refresh(m.state)
	assert_true(sight.was_seen(1), "seen now")
	assert_true(sight.tank_shown(m.state.tanks[1]))
	m.state.tanks[1].pos = Vector2(0, -60)
	sight.refresh(m.state)
	assert_true(sight.was_seen(1), "seen at the start of that tick: its shot or death still counts")
	assert_false(sight.tank_shown(m.state.tanks[1]), "but the tank itself is hidden now")
	sight.refresh(m.state)
	assert_false(sight.was_seen(1))
	m.state.tanks[1].alive = false
	assert_true(sight.tank_shown(m.state.tanks[1]), "a wreck is always shown")
	assert_true(sight.tank_shown(m.state.tanks[0]), "own tanks always")


# --- the rig ------------------------------------------------------------------------------------------------------

func test_camera_rig_fits_the_data_rectangle_with_the_vertical_fov_on_every_window() -> void:
	var cfg: Dictionary = _db.view("camera")
	var rig: CameraRig = autofree(CameraRig.new())
	add_child(rig)
	rig.setup(cfg, _db.view("effects")["shake"])
	var f: Dictionary = cfg["follow"]
	assert_eq(rig.zoom, float(f["zoom_default"]), "starts at the default zoom")
	for sc: Vector2 in [Vector2(3440, 1440), Vector2(2560, 1440), Vector2(1920, 1080), Vector2(1920, 1200), Vector2(1440, 1080)]:
		rig.update(0.0, Vector2(10, 20), Vector2.ZERO, false, 0.0, sc)
		assert_eq(rig.camera.keep_aspect, Camera3D.KEEP_HEIGHT, "no horizontal-fov clamp: always the vertical fov")
		assert_eq(rig.camera.fov, float(f["fov_deg"]))
		var want := CameraMath.fit_distance(rig.rect_at(), float(f["focus_height_m"]), float(f["pitch_deg"]), float(f["fov_deg"]),
			sc.x / sc.y)
		assert_almost_eq(rig.distance, want, 1e-6, "distance fits the rectangle on %s" % sc)
		assert_almost_eq(rig.camera.global_position.distance_to(Vector3(10, float(f["focus_height_m"]), 20)), want, 1e-3)
	rig.add_zoom_steps(-20)
	assert_eq(rig.zoom, 1.0, "wheel out stops at the far rectangle")
	rig.update(10.0, Vector2.ZERO, Vector2.ZERO, false, 0.0, Vector2(1920, 1080))
	assert_almost_eq(rig.rect_at().x, float(f["zoom_rects_m"]["far"][0]), 1.0, "after the zoom smoothing")
	assert_almost_eq(rig.rect_at().y, float(f["zoom_rects_m"]["far"][1]), 1.0)
	rig.add_zoom_steps(20)
	assert_eq(rig.zoom, 0.0, "wheel in stops at the close rectangle")


func test_hud_and_data_have_no_horizontal_fov_clamp_left() -> void:
	var cam: Dictionary = _db.view("camera")
	assert_false((cam["follow"] as Dictionary).has("max_h_fov_deg"))
	assert_false((cam["third_person"] as Dictionary).has("max_h_fov_deg"))
	assert_false((cam["follow"] as Dictionary).has("precise_zoom"), "RMB no longer zooms: it only looks further")


# --- review fixes ---------------------------------------------------------------------------------------------------

func test_enemy_engine_loops_are_silent_while_the_enemy_is_not_seen() -> void:
	var duel := await _duel()
	var silent := float(_db.view("audio")["engine"]["silent_db"])
	var pair: Dictionary = duel._audio._engines[1]
	duel._render(0.0, 0.0)
	assert_eq((pair["idle"] as AudioStreamPlayer3D).volume_db, silent, "unseen: idle loop muted")
	assert_eq((pair["drive"] as AudioStreamPlayer3D).volume_db, silent, "and the drive loop")
	_move_enemy(duel, Vector2(0, 0))
	assert_gt((pair["idle"] as AudioStreamPlayer3D).volume_db, silent, "seen: audible again")
	_move_enemy(duel, Vector2(0, -60))
	assert_eq((pair["idle"] as AudioStreamPlayer3D).volume_db, silent, "out of sight again: muted")
	var own_idle: AudioStreamPlayer3D = duel._audio._engines[0]["idle"]
	assert_gt(own_idle.volume_db, silent, "the own engine is always heard")


func test_own_blind_hit_on_an_unseen_enemy_is_a_generic_hit() -> void:
	var duel := await _duel()   # enemy 120 m away: not seen
	var hud: Hud = duel._hud
	var fx: FxView = duel._fx
	var ev := SimEvent.new(1, &"shell_hit", _hit_data(0, 1))
	var before := fx._timed.size()
	hud.on_step([ev] as Array[SimEvent])
	fx.on_step([ev] as Array[SimEvent])
	var cfg: Dictionary = _db.view("hud")["hit_marker"]
	assert_eq(hud._markers.size(), 1)
	assert_eq(hud._markers[0]["text"], cfg["generic_text"], "only 'HIT': no result text")
	assert_eq(hud._markers[0]["damage"], 0, "no damage number")
	assert_eq(hud._markers[0]["color"], ViewUtil.color(cfg["generic_color"]))
	assert_eq(fx._timed.size(), before + 1, "no flash and no burst at the target, only the dust of the impact")
	# the same hit on a seen enemy shows everything
	_move_enemy(duel, Vector2(0, 0))
	hud._markers.clear()
	before = fx._timed.size()
	hud.on_step([ev] as Array[SimEvent])
	fx.on_step([ev] as Array[SimEvent])
	assert_eq(hud._markers[0]["text"], "%s %d" % [cfg["texts"]["pen"], 40], "seen: the real result and the damage")
	assert_eq(hud._markers[0]["damage"], 40)
	assert_gt(fx._timed.size(), before + 1, "flash and burst")


func test_hit_arc_does_not_trigger_for_a_hit_by_an_ally() -> void:
	var duel := await _duel()
	duel._match.state.tanks[1].team = 0   # tank 1 is an ally now
	duel._sight.refresh(duel._match.state)
	var hud: Hud = duel._hud
	duel._render(0.0, 0.0)
	var ally_hit := _hit_data(1, 0)
	ally_hit["shell"] = 90
	hud.on_step([_shot_event(1, 90, Vector2(0, 1)), SimEvent.new(1, &"shell_hit", ally_hit)] as Array[SimEvent])
	assert_eq(hud.hit_indicators().size(), 0, "friendly fire gives no arc")
	duel._match.state.tanks[1].team = 1
	duel._sight.refresh(duel._match.state)
	var enemy_hit := _hit_data(1, 0)
	enemy_hit["shell"] = 91
	hud.on_step([_shot_event(1, 91, Vector2(0, 1)), SimEvent.new(1, &"shell_hit", enemy_hit)] as Array[SimEvent])
	assert_eq(hud.hit_indicators().size(), 1, "the same hit by an enemy does")


func test_turret_box_offset_moves_the_turret_mesh_but_not_the_hull_outline() -> void:
	var s := MatchSetup.new()
	s.map_id = "duel_arena"
	s.start = "headon"
	s.add_seat(0, "pz4h")
	s.add_seat(1, "m4_75")
	var m := Match.new(_db, s, 1)
	var def: TankDef = m.state.tanks[0].def
	var turret_mesh := func(view: TankView) -> MeshInstance3D:
		for c in view.turret_root.get_children():
			if c is MeshInstance3D and (c as MeshInstance3D).mesh is BoxMesh:
				return c
		return null
	var plain: TankView = autofree(TankView.new())
	add_child(plain)
	plain.setup(def, _db.view("world")["tank"], def.side, true, 75.0)
	var z0: float = (turret_mesh.call(plain) as MeshInstance3D).position.z
	var outline0: ArmourOutline = autofree(ArmourOutline.new())
	add_child(outline0)
	outline0.setup(def, _db.view("hud")["outline"], plain)
	var strip0: float = (outline0._strips["front"] as MeshInstance3D).position.z
	def.turret_box_offset_m = 1.5   # the box sits 1.5 m ahead of the pivot
	var moved: TankView = autofree(TankView.new())
	add_child(moved)
	moved.setup(def, _db.view("world")["tank"], def.side, true, 75.0)
	assert_almost_eq((turret_mesh.call(moved) as MeshInstance3D).position.z, z0 - 1.5, 1e-6, "turret box 1.5 m forward (-z)")
	var outline1: ArmourOutline = autofree(ArmourOutline.new())
	add_child(outline1)
	outline1.setup(def, _db.view("hud")["outline"], moved)
	assert_eq((outline1._strips["front"] as MeshInstance3D).position.z, strip0, "the hull ring does not follow the turret box")
	assert_false(outline1._strips.has("turret_front"))
	def.turret_box_offset_m = 0.0


func test_edge_arrow_is_big_enough_to_notice() -> void:
	var c: Dictionary = _db.view("hud")["edge_arrow"]
	assert_gte(float(c["size_px"]), 40.0, "arrow at least ~40 px at the 1080p base")
	assert_gte(int(c["font_size"]), 16, "distance text at least 16 px")
	assert_gte(float(c["margin_px"]), float(c["size_px"]), "inset enough that the whole arrow stays on screen")


func test_wreck_smoke_stops_after_smoke_s_and_a_structures_burn_frees_itself() -> void:
	# David 2026-12-01: a wreck must not hide what is behind it; structures never get `unit_removed`
	var duel := await _duel()
	var fx: FxView = duel._fx
	var s: Dictionary = _db.view("effects")["wreck_smoke"]
	var tank_fx := fx._wreck_smoke_at(Vector3.ZERO)
	var unit_fx := fx._wreck_smoke_at(Vector3(10, 0, 0), true)
	var smoke := tank_fx.get_node("smoke") as CPUParticles3D
	var fire := tank_fx.get_node("fire") as CPUParticles3D
	assert_true(smoke.emitting and fire.emitting)
	assert_lte(float(s["speed_mps"]) * float(s["lifetime_s"]), 3.0, "a short wisp, not a column")
	assert_lte(ViewUtil.color(s["color"]).a, 0.4, "and faint")
	fx._process(float(s["smoke_s"]) - 0.1)
	assert_true(smoke.emitting, "still smoking just before smoke_s")
	fx._process(0.2)
	assert_false(smoke.emitting, "the smoke stops")
	assert_true(fire.emitting, "a tank wreck keeps its small fire until it is removed")
	assert_false((unit_fx.get_node("fire") as CPUParticles3D).emitting, "a structure's fire stops too")
	fx._process(float(s["lifetime_s"]) + float(s["fire_lifetime_s"]) + 5.0)
	await get_tree().process_frame
	assert_false(is_instance_valid(unit_fx), "and the structure's holder is freed")
	assert_true(is_instance_valid(tank_fx), "the tank wreck's holder goes with the wreck")
	tank_fx.queue_free()

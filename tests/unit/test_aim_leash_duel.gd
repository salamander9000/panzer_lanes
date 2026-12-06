extends GutTest
## The aim leash inside the duel (ADR 0048): the virtual cursor is clamped to the gun's max range x 1.10 around the own tank, the aim point
## and the HUD reticle follow the leashed cursor, menus give the mouse back. The window has no real mouse here: motion goes in through
## `AimLeash.on_motion`, the pointer position seen by `_apply_mouse_mode` is whatever the headless viewport reports.

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())


func _duel(leash_on: bool = true) -> Node:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	await get_tree().process_frame
	duel._leash_on = leash_on
	duel._start_panel._range.select(2)   # long preset: the camera sees further than the gun reaches
	duel._on_start_requested("pz4g", "m4_75", "headon", "still")
	return duel


func _radius(duel: Node) -> float:
	var own: TankState = duel._match.state.tanks[0]
	return own.def.gun.max_range_m * float(_db.view("controls")["aim_leash"]["range_factor"])


func test_the_cursor_cannot_leave_the_circle_and_comes_back_at_once() -> void:
	var duel: Node = await _duel()
	assert_true(duel._virtual_on, "leash on: the virtual cursor is in charge of the mouse")
	assert_eq(duel._aim_leash.pos, duel.get_viewport().get_visible_rect().size * 0.5, "a new match starts the cursor at the centre")
	var own: TankState = duel._match.state.tanks[0]
	var corner := Vector2(1900.0, 60.0)
	duel._aim_leash.pos = corner
	var raw: Vector2 = duel._cam.ground_under(corner)
	assert_gt(raw.distance_to(own.pivot()), _radius(duel) + 1.0, "sanity: the screen corner lies beyond the leash")
	duel._render(0.0, 0.016)
	var aim: Vector2 = duel._player.aim_point
	assert_lte(aim.distance_to(own.pivot()), _radius(duel) + 0.05, "the aim point is on the circle at most")
	assert_gt(aim.distance_to(own.pivot()), _radius(duel) - 1.0, "and at it, not far inside")
	assert_eq(duel._hud.cursor_override, duel._aim_leash.pos, "the HUD reticle follows the leashed cursor")
	for i in 60:   # the camera's look-ahead settles; the cursor stays on the circle all the while
		duel._render(0.0, 0.016)
		assert_lte(duel._player.aim_point.distance_to(own.pivot()), _radius(duel) + 0.05, "frame %d" % i)
	var held: Vector2 = duel._aim_leash.pos
	aim = duel._player.aim_point
	# the first px back toward the tank moves the cursor: no dead travel
	duel._aim_leash.on_motion(Vector2(0.0, 0.0))   # (dropped first event, if any)
	duel._aim_leash.on_motion(Vector2(-25.0, 10.0))
	assert_almost_eq(duel._aim_leash.pos.x, held.x - 25.0, 3.0)
	duel._render(0.0, 0.016)
	assert_lt(duel._player.aim_point.distance_to(own.pivot()), aim.distance_to(own.pivot()), "the aim point moved back at once")


func test_menus_release_the_mouse_and_the_leash_resumes() -> void:
	var duel: Node = await _duel()
	assert_true(duel._virtual_on)
	duel._aim_leash.pos = Vector2(700.0, 300.0)
	duel._pause()
	assert_false(duel._virtual_on, "the pause menu frees the mouse")
	assert_eq(duel._hud.cursor_override, Vector2.INF)
	duel._resume()
	assert_true(duel._virtual_on)
	var tank: TankState = duel._match.state.tanks[0]
	tank.crew.offers = ["drill", "eagle_eye"] as Array[String]
	assert_true(duel._hud.crew_menu.open())
	duel._apply_mouse_mode()
	assert_false(duel._virtual_on, "the crew menu (C) frees the mouse too")
	duel._hud.crew_menu.close()
	duel._apply_mouse_mode()
	assert_true(duel._virtual_on, "closed: the virtual cursor is back")
	duel._set_camera_mode(CameraRig.Mode.THIRD_PERSON)
	assert_false(duel._virtual_on, "third person has its own capture, no virtual cursor")
	duel._set_camera_mode(CameraRig.Mode.FOLLOW)
	assert_true(duel._virtual_on)


func test_leash_off_is_the_old_cursor() -> void:
	var duel: Node = await _duel(false)
	assert_false(duel._virtual_on)
	duel._render(0.0, 0.016)
	assert_eq(duel._hud.cursor_override, Vector2.INF, "the HUD reads the real mouse")


func test_motion_and_clicks_go_through_input_not_the_gui() -> void:
	var duel: Node = await _duel()
	var before: Vector2 = duel._aim_leash.pos
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(400.0, 300.0)   # captured mode's bogus first event
	duel._input(motion)
	assert_eq(duel._aim_leash.pos, before, "dropped")
	motion = InputEventMouseMotion.new()
	motion.relative = Vector2(-20.0, 8.0)
	duel._input(motion)
	assert_eq(duel._aim_leash.pos, before + Vector2(-20.0, 8.0), "1:1 px")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(960.0, 1000.0)   # the frozen pointer may sit over the tank cluster: it must not swallow the shot
	duel._input(click)
	assert_true(duel._player.fire_held, "the click fired through the duel's own path")
	click = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = false
	duel._input(click)
	assert_false(duel._player.fire_held)


# --- the reload ring follows the dot smoothly at the leash edge (David 2026-12-06) ---------------------------------------------------

## Drives the render side by hand for [param frames] frames at 60 fps with the own tank moving [param speed] m/s east on 30 Hz sim ticks (`prev_pos` -> `pos`,
## the frame's alpha between them) while the leashed cursor slides [param sweep_px] px per frame along the circle's edge. Returns the per-frame
## `{ring, dot}` screen positions: the ring is where the HUD puts the reticle and the reload ring ([member Hud._reticle_screen]), the dot the leashed cursor.
func _sweep(duel: Node, frames: int, speed: float, sweep_px: float) -> Array[Dictionary]:
	var own: TankState = duel._match.state.tanks[0]
	var hud: Hud = duel._hud
	var out: Array[Dictionary] = []
	var tick_dt := 1.0 / 30.0
	var dt := 1.0 / 60.0
	var t := 0.0
	var start := own.pos
	own.pos = start
	own.prev_pos = start
	var cursor := Vector2.ZERO
	for f in frames:
		t += dt
		var tick := floorf(t / tick_dt)
		var alpha := (t - tick * tick_dt) / tick_dt
		own.prev_pos = start + Vector2(speed * tick_dt * tick, 0.0)
		own.pos = start + Vector2(speed * tick_dt * (tick + 1.0), 0.0)
		var out_dir: Vector2 = (duel._aim_leash.pos - duel._cam.screen_of(ViewUtil.v3(hud._tank_ground(0), 0.0))).normalized()   # away from the tank on the screen
		cursor = duel._aim_leash.pos + out_dir.orthogonal() * sweep_px + out_dir * 40.0   # slides along the circle, pushing out; the leash pulls it back every frame
		duel._aim_leash.pos = AimLeash.clamp_to_view(cursor, duel._aim_leash.view)
		duel._render(alpha, dt)
		hud._locate_cursor(own)
		out.append({"ring": hud._reticle_screen, "dot": hud._cursor_screen})
	return out


## Frame-to-frame smoothness of a [method _sweep] run: the largest second difference ("jerk", px) of the dot, of the ring and of (ring - dot). A cursor
## sliding along the edge at a steady speed has none; a 30 Hz step of the tank against the 60 Hz frames shows as a jerk of about a pixel (the tank moves a
## whole tick between two sim positions while the camera is smooth).
func _jerks(run: Array[Dictionary]) -> Dictionary:
	var out := {"dot": 0.0, "ring": 0.0, "gap": 0.0}
	for i in range(2, run.size()):
		for key: String in ["dot", "ring"]:
			var a: Vector2 = run[i][key]
			var b: Vector2 = run[i - 1][key]
			var c: Vector2 = run[i - 2][key]
			out[key] = maxf(float(out[key]), (a - b * 2.0 + c).length())
		var g0: Vector2 = (run[i]["ring"] as Vector2) - (run[i]["dot"] as Vector2)
		var g1: Vector2 = (run[i - 1]["ring"] as Vector2) - (run[i - 1]["dot"] as Vector2)
		var g2: Vector2 = (run[i - 2]["ring"] as Vector2) - (run[i - 2]["dot"] as Vector2)
		out["gap"] = maxf(float(out["gap"]), (g0 - g1 * 2.0 + g2).length())
	return out


func test_the_reload_ring_and_the_dot_move_smoothly_at_the_leash_edge_while_the_tank_drives() -> void:
	var duel: Node = await _duel()
	duel._aim_leash.pos = Vector2(1500.0, 300.0)
	for i in 90:
		duel._render(0.0, 1.0 / 60.0)   # the camera's look-ahead settles on the cursor first
	var ppm: float = duel._cam.px_per_m(duel._match.state.tanks[0].pos)
	for case: Array in [[0.0, 0.0], [14.0, 0.0], [14.0, 3.0], [14.0, -3.0]]:   # tank speed m/s, px the cursor slides along the circle per frame
		var run := _sweep(duel, 120, float(case[0]), float(case[1]))
		var j := _jerks(run)
		var gap: Vector2 = (run[60]["ring"] as Vector2) - (run[60]["dot"] as Vector2)
		assert_gt(gap.length(), 20.0, "sanity: the dot is at the +10 %% edge, the ring at the range (%.0f px apart)" % gap.length())
		gut.p("speed %.0f m/s, slide %.0f px/frame (%.1f px per m): jerk dot %.2f ring %.2f ring-dot %.2f px" % [case[0], case[1], ppm, j["dot"], j["ring"], j["gap"]])
		assert_lt(float(j["ring"]), 0.1, "the ring has no 30 Hz steps (speed %s slide %s)" % [case[0], case[1]])
		assert_lt(float(j["gap"]), 0.1, "the ring keeps its place against the dot (speed %s slide %s)" % [case[0], case[1]])
		assert_lt(float(j["dot"]), 0.1, "and the leashed dot is smooth too (speed %s slide %s)" % [case[0], case[1]])

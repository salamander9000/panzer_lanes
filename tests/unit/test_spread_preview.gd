extends GutTest
## SpreadPreview (game/ui/spread_preview.gd): the deterministic sample of the dispersion cone along the aim line (edge rays,
## fan, clear share, status), the band geometry and the mode text. Fixture tanks / map from SimTestUtil: `t_med` (muzzle
## height 2 m), map `m_test` (north is -z; a tank at heading 0 looks toward -z), a gun with a 2 degree cone.

const CFG: Dictionary = {"yaw_rays": 11, "vertical_rays": 3}

var _db: DataDB


func after_each() -> void:
	SimTestUtil.cleanup()


## A match with the given obstacles; the player at (0, 50) looks north, the other tank at (0, -10) (placed by the tests).
func _match(obstacles: Array, disp_deg: float = 2.0) -> Match:
	var opts: Dictionary = {
		"map_mut": func(m: Dictionary) -> void:
			for o: Dictionary in obstacles:
				(m["obstacles"] as Array).append(o),
		"gun_mut": func(g: Dictionary) -> void:
			(g["dispersion"] as Dictionary)["base_deg"] = disp_deg,
	}
	var m := SimTestUtil.new_match(opts)
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -10), 180.0)
	return m


## The wall west edge at x = [param edge_x], 6 m wide, 2 m deep, across z = 20 (half way, 27 m from the muzzle).
func _wall(edge_x: float) -> Dictionary:
	return SimTestUtil.box("wall", "high", Vector2(edge_x + 3.0, 20), 6.0, 2.0)


func _view(m: Match, seen: Array[int] = []) -> MatchState:
	return ShotPreview.view_state(m.state, 0, seen)


func _sample(m: Match, aim: Vector2 = Vector2(0, -10), seen: Array[int] = [], cfg: Dictionary = CFG,
		full: bool = true) -> Dictionary:
	var view := _view(m, seen)
	var pv := ShotPreview.preview(view, m.state.tanks[0], aim, m.rules)
	return SpreadPreview.sample(view, m.state.tanks[0], pv, m.rules, cfg, full)


# --- parity with the sim's aim line ----------------------------------------------------------------------------------------

## `ray()` repeats the launch and the blocked rule of ShotPreview.preview; with no yaw / elevation error it must end at the same point
## and give the same blocked flag.
func _assert_ray_parity(m: Match, aim: Vector2, want_blocked: bool, what: String) -> void:
	var view := _view(m)
	var shooter := m.state.tanks[0]
	var pv := ShotPreview.preview(view, shooter, aim, m.rules)
	var r := SpreadPreview.ray(view, shooter, pv, m.rules, 0.0, 0.0)
	var end: Vector3 = r["end"]
	var want: Vector3 = pv["landing_point"]
	assert_almost_eq(end.x, want.x, 1e-4, "%s: end x" % what)
	assert_almost_eq(end.y, want.y, 1e-4, "%s: end y" % what)
	assert_almost_eq(end.z, want.z, 1e-4, "%s: end z" % what)
	assert_eq(r["end_kind"], pv["end_kind"], "%s: end kind" % what)
	assert_eq(r["blocked"], pv["path_blocked"], "%s: blocked flag" % what)
	assert_eq(r["blocked"], want_blocked, "%s: expected flag" % what)


func test_ray_matches_shot_preview_for_an_open_shot() -> void:
	_assert_ray_parity(_match([]), Vector2(0, -10), false, "open")


func test_ray_matches_shot_preview_blocked_by_a_house() -> void:
	_assert_ray_parity(_match([_wall(-3.0)]), Vector2(0, -10), true, "house across the line")


func test_ray_matches_shot_preview_when_the_shell_lands_short_of_the_aim() -> void:
	# aim beyond the gun's 200 m range: the shell falls short but nothing blocked it
	var m := _match([])
	_assert_ray_parity(m, Vector2(0, -300), false, "short of the aim")
	var pv := ShotPreview.preview(_view(m), m.state.tanks[0], Vector2(0, -300), m.rules)
	assert_true(pv["lands_short"], "the case really is a short landing")


# --- the sample ---------------------------------------------------------------------------------------------------------

func test_sample_is_deterministic() -> void:
	var m := _match([_wall(0.5)])
	var a := _sample(m)
	var b := _sample(m)
	assert_eq(a.hash(), b.hash(), "same inputs, same output")
	assert_eq(str(a), str(b))


func test_open_field_is_clear() -> void:
	var m := _match([])
	var s := _sample(m)
	assert_eq(s["status"], "clear")
	assert_eq(s["clear_share"], 1.0)
	assert_eq(s["clear"], s["rays"])
	assert_eq(s["first_partial_point"], Vector3.INF, "nothing blocked, no mark")
	assert_false(s["centre_blocked"])
	var e0: Vector3 = s["edge_ends"][0]
	var e1: Vector3 = s["edge_ends"][1]
	assert_ne(e0, e1, "the two edges are different paths")
	assert_almost_eq((e0.x + e1.x) * 0.5, 0.0, 0.01, "mirrored about the line of fire")
	assert_almost_eq(float(s["cone_rad"]), deg_to_rad(2.0), 1e-6, "the gun's cone")


func test_aim_past_a_house_corner_is_partial() -> void:
	# the wall's edge is 0.5 m to the side of the line of fire; at 27 m the 2 degree cone is 0.94 m wide to each side
	var m := _match([_wall(0.5)])
	var s := _sample(m)
	assert_false(s["centre_blocked"], "the line itself passes the corner")
	assert_eq(s["status"], "partial")
	assert_gt(float(s["clear_share"]), 0.0)
	assert_lt(float(s["clear_share"]), 1.0)
	assert_true((s["edge_blocked"] as Array).has(true), "one edge ray hits the wall")
	assert_false((s["edge_blocked"] as Array).all(func(b: bool) -> bool: return b), "the other passes")
	var p: Vector3 = s["first_partial_point"]
	assert_ne(p, Vector3.INF)
	assert_between(p.z, 18.0, 22.0, "the mark is where the ray meets the wall (z = 21 face)")


func test_a_corner_out_of_reach_of_the_cone_is_clear() -> void:
	var m := _match([_wall(2.0)])   # 2 m beside the line; the cone reaches 0.94 m there
	var s := _sample(m)
	assert_eq(s["status"], "clear")
	assert_eq(s["clear_share"], 1.0)


func test_centre_blocked_is_red() -> void:
	var m := _match([SimTestUtil.box("wall", "high", Vector2(0, 20), 10.0, 2.0)])
	var s := _sample(m)
	assert_true(s["centre_blocked"])
	assert_eq(s["status"], "blocked")
	assert_eq(s["clear_share"], 0.0, "the whole cone is behind the wall")
	assert_ne(s["first_partial_point"], Vector3.INF)


func test_zero_cone_gives_all_or_nothing() -> void:
	var m := _match([_wall(0.5)], 0.0)
	var s := _sample(m)
	assert_eq(s["status"], "clear", "no spread: the line passes the corner and so does every ray")
	assert_eq(s["clear_share"], 1.0)
	assert_eq((s["edge_ends"] as Array)[0], (s["edge_ends"] as Array)[1], "both edges are the line itself")


func test_an_unseen_enemy_neither_stops_nor_ends_a_ray() -> void:
	var m := _match([])
	SimTestUtil.place(m, 1, Vector2(0, 20), 180.0)   # in the line of fire
	var pv_seen := ShotPreview.preview(_view(m, [1]), m.state.tanks[0], Vector2(0, -10), m.rules)
	var seen := SpreadPreview.ray(_view(m, [1]), m.state.tanks[0], pv_seen, m.rules, 0.0, 0.0)
	assert_eq(seen["end_kind"], "tank", "a seen enemy is hit")
	assert_false(seen["blocked"], "an enemy tank is a target, not a blocker")
	var pv_unseen := ShotPreview.preview(_view(m, []), m.state.tanks[0], Vector2(0, -10), m.rules)
	var unseen := SpreadPreview.ray(_view(m, []), m.state.tanks[0], pv_unseen, m.rules, 0.0, 0.0)
	assert_ne(unseen["end_kind"], "tank", "an unseen enemy is absent: the ray flies through")
	assert_false(unseen["blocked"])


func test_ray_count_comes_from_the_data() -> void:
	var m := _match([])
	assert_eq(_sample(m, Vector2(0, -10), [], {"yaw_rays": 5, "vertical_rays": 1})["rays"], 5)
	assert_eq(_sample(m, Vector2(0, -10), [], {"yaw_rays": 9, "vertical_rays": 3})["rays"], 27)
	assert_eq(_sample(m, Vector2(0, -10), [], {"yaw_rays": 4, "vertical_rays": 2})["rays"], 12, "an even vertical count is made odd")


func test_edges_only_flies_just_the_edges() -> void:
	var m := _match([_wall(0.5)])
	var s := _sample(m, Vector2(0, -10), [], CFG, false)
	assert_eq(s["rays"], 0, "no fan")
	assert_eq(s["clear_share"], 1.0)
	assert_eq((s["edge_paths"] as Array).size(), 2)
	assert_true((s["edge_paths"][0] as Array).size() >= 2)
	assert_true((s["edge_blocked"] as Array).has(true), "the edge rays still see the wall")


func test_hull_down_widens_the_vertical_cone_only() -> void:
	var m := _match([])
	var view := _view(m)
	var pv := ShotPreview.preview(view, m.state.tanks[0], Vector2(0, -10), m.rules)
	pv["hull_down"] = true
	var s := SpreadPreview.sample(view, m.state.tanks[0], pv, m.rules, CFG)
	assert_almost_eq(float(s["vertical_cone_rad"]), Gun.vertical_cone_rad(m.state.tanks[0], true, m.rules), 1e-9)
	assert_almost_eq(float(s["cone_rad"]), Gun.cone_rad(m.state.tanks[0]), 1e-9)


# --- band, modes, text -----------------------------------------------------------------------------------------------------

func test_band_half_width_is_distance_times_tan_cone() -> void:
	var path: Array[Vector3] = [Vector3(0, 2, 50), Vector3(0, 2, 40), Vector3(0, 1, 0)]
	var b := SpreadPreview.band(path, Vector2(0, 50), 0.0, deg_to_rad(2.0), 0.3, 0, 2)
	var left: Array[Vector3] = b["left"]
	var right: Array[Vector3] = b["right"]
	assert_eq(left.size(), 3)
	assert_almost_eq(left[0].distance_to(right[0]), 0.6, 1e-6, "at the muzzle: the minimum width (2 x 0.3)")
	assert_almost_eq(left[2].distance_to(right[2]), 2.0 * 50.0 * tan(deg_to_rad(2.0)), 1e-6, "50 m out: 2 x d x tan(cone)")
	assert_almost_eq((left[2].x + right[2].x) * 0.5, 0.0, 1e-6, "centred on the path")
	assert_eq(left[2].y, 1.0, "the height of the path point")
	var part := SpreadPreview.band(path, Vector2(0, 50), 0.0, 0.01, 0.3, 1, 5)
	assert_eq((part["left"] as Array).size(), 2, "the range is clamped to the path")


func test_mode_flags_and_validation() -> void:
	var f := SpreadPreview.flags("risk+chance")
	assert_true(f["risk"] and f["chance"])
	assert_false(f["cone"] or f["band"])
	assert_false(SpreadPreview.needs_fan(SpreadPreview.flags("cone+band")))
	assert_true(SpreadPreview.needs_fan(f))
	var all := SpreadPreview.flags("ALL")
	assert_true(all["cone"] and all["risk"] and all["chance"] and all["band"])
	var none := SpreadPreview.flags("ellipse")
	assert_false(none["cone"] or none["risk"] or none["chance"] or none["band"])
	assert_true(SpreadPreview.is_valid("ellipse"))
	assert_true(SpreadPreview.is_valid("cone+band"))
	assert_true(SpreadPreview.is_valid("all"))
	assert_false(SpreadPreview.is_valid("cone+banana"))
	assert_false(SpreadPreview.is_valid(""))


func test_percent_rounds_down() -> void:
	assert_eq(SpreadPreview.percent(1.0), 100)
	assert_eq(SpreadPreview.percent(32.0 / 33.0), 96, "one blocked ray of 33 never reads 100")
	assert_eq(SpreadPreview.percent(0.0), 0)
	assert_eq(SpreadPreview.percent(0.5), 50)


func test_aim_index() -> void:
	var path: Array[Vector3] = [Vector3(0, 2, 50), Vector3(0, 2, 40), Vector3(0, 1, 20)]
	assert_eq(SpreadPreview.aim_index(path, 10.0), 1)
	assert_eq(SpreadPreview.aim_index(path, 30.0), 2)
	assert_eq(SpreadPreview.aim_index(path, 31.0), -1, "the path ends short of it")


func test_the_real_data_is_valid() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	var c: Dictionary = db.view("hud")["spread_preview"]
	assert_true(SpreadPreview.is_valid(String(c["mode"])), "the default mode")
	assert_between(int(c["yaw_rays"]), 9, 15)
	assert_gt((c["presets"] as Array).size(), 0)
	for p: Dictionary in c["presets"]:
		assert_true(SpreadPreview.is_valid(String(p["mode"])), str(p["mode"]))
		assert_ne(String(p["label"]), "")


# --- the HUD and the pause menu -------------------------------------------------------------------------------------------

func test_hud_draws_every_mode_and_the_pause_menu_sets_it() -> void:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	await get_tree().process_frame
	duel._on_start_requested("pz4h", "m4_75", "headon", "still")
	duel.cursor_override = duel.get_viewport().get_visible_rect().size * 0.5
	duel._hud.size = Vector2(1920, 1080)
	var hud: Hud = duel._hud
	for p: Dictionary in hud._cfg["spread_preview"]["presets"]:
		duel._pause_menu.spread_preview_changed.emit(p["mode"])   # the menu's signal, as an OptionButton pick emits it
		assert_eq(hud.spread_mode, p["mode"])
		duel._render(0.0, 0.0)
		hud.queue_redraw()
		await get_tree().process_frame
		var flags := SpreadPreview.flags(hud.spread_mode)
		assert_eq(hud._spread.is_empty(), not (flags["cone"] or flags["risk"] or flags["chance"]), "sampled only when a mode needs it: " + p["mode"])
	duel._pause()
	assert_eq(duel._pause_menu._spread_modes[duel._pause_menu._spread.selected], hud.spread_mode, "the menu shows the current mode")
	duel._start_match()
	assert_eq(hud.spread_mode, hud._cfg["spread_preview"]["presets"][-1]["mode"], "kept across restarts")


func test_one_sample_is_cheap() -> void:
	var m := _match([_wall(0.5)])
	var t0 := Time.get_ticks_usec()
	for i in 20:
		_sample(m)
	var per_ms := float(Time.get_ticks_usec() - t0) / 20.0 / 1000.0
	gut.p("full fan (33 flights): %.2f ms per sample" % per_ms)
	assert_lt(per_ms, 20.0, "well under a frame even on a slow machine")

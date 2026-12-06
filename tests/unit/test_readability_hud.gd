extends GutTest
## The readability aids in the duel scene (ADR 0048): the HP bars and the Alt plates and the threat cue follow the fair view (never a tank the
## team does not see), the HP bars setting turns the bars off (Alt still shows the plates), the bar keeps clear of the reticle, and all work in
## the third-person camera. The rules themselves: test_info_plates.gd, test_threat_cue.gd.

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
	assert_true(hud.hp_bars_on, "the bars are on by default (always on over the tanks)")
	_refresh(duel)
	hud._process(0.0)
	assert_true(hud._plates.visible)
	assert_false(hud._plates.alt, "no Alt: the bars")


func test_the_hp_bars_setting_hides_the_bars_but_alt_still_shows_the_plates() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	_place(duel, 0, Vector2(0, 0))
	_place(duel, 1, Vector2(30, 0))
	_refresh(duel)
	hud.set_hp_bars(false)
	hud.threat_cue_on = false
	hud._process(0.0)
	assert_false(hud.hp_bars_on)
	assert_false(hud._plates.visible, "no bars, no Alt: nothing over the tanks")
	assert_false(hud._threat.visible)
	hud.stats_forced = true   # Alt: the plates show whatever the bar setting says
	hud._process(0.0)
	assert_true(hud._plates.visible)
	assert_true(hud._plates.alt)
	hud.set_hp_bars(true)
	hud.stats_forced = false
	hud._process(0.0)
	assert_true(hud._plates.visible)
	assert_false(hud._plates.alt)


func test_a_bar_only_for_a_tank_the_team_sees() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	_place(duel, 0, Vector2(0, 0))
	_place(duel, 1, Vector2(0, 160))   # beyond the 100 m sight
	_refresh(duel)
	assert_false(duel._sight.seen.has(1))
	assert_eq(hud._plates.bars().size(), 0, "an unseen enemy has no bar (fair view, ADR 0016), and never the own tank")
	_place(duel, 1, Vector2(30, 0))
	_refresh(duel)
	assert_true(duel._sight.seen.has(1))
	var bars := hud._plates.bars()
	assert_eq(bars.size(), 1, "in sight: a bar")
	assert_eq(bars[0]["id"], 1)
	assert_true(bars[0]["enemy"])
	var rect: Rect2 = bars[0]["rect"]
	assert_eq(rect.size, Vector2(float(_db.view("hud")["hp_bar"]["width_px"]), float(_db.view("hud")["hp_bar"]["height_px"])), "the fixed size")
	assert_true(Rect2(Vector2.ZERO, duel.get_viewport().get_visible_rect().size).intersects(rect), "on screen")


func test_the_bar_of_the_aimed_tank_stays_clear_of_the_reticle_box() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	_place(duel, 0, Vector2(0, 0))
	_place(duel, 1, Vector2(30, 0))
	_refresh(duel)
	var bar: Rect2 = hud._plates.bars()[0]["rect"]
	# a reticle box right on the bar: the bar must leave it (and keep its size)
	hud._plates.keepout_provider = func() -> Rect2: return bar.grow(6.0)
	var moved: Rect2 = hud._plates.bars()[0]["rect"]
	assert_false(moved.intersects(bar.grow(6.0)), "clear of the reticle box")
	assert_eq(moved.size, bar.size)
	hud._plates.keepout_provider = Callable()
	assert_eq(hud._plates.bars()[0]["rect"], bar, "without a reticle box it sits over its tank again")


func test_alt_plates_only_for_a_tank_the_team_sees_and_never_the_own_tank() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	hud._plates.alt = true
	_place(duel, 0, Vector2(0, 0))
	_place(duel, 1, Vector2(0, 160))
	_refresh(duel)
	assert_false(hud._plates._plates.has(1), "an unseen enemy has no plate")
	assert_false(hud._plates._plates.has(0), "never on the own tank")
	assert_eq(hud._plates.placed().size(), 0)
	_place(duel, 1, Vector2(30, 0))
	_refresh(duel)
	var placed := hud._plates.placed()
	assert_eq(placed.size(), 1)
	assert_true(placed[0]["full"], "the full Alt plate")
	var c: Dictionary = hud._plates._plates[1]["content"]
	assert_true(c.has("armour") and c.has("pen_text") and c.has("speed_text"), "armour, PEN, speed")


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


func test_third_person_shows_bars_and_the_cue_without_errors() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	_place(duel, 0, Vector2(0, 0))
	_place(duel, 1, Vector2(0, -40), PI)
	duel._set_camera_mode(CameraRig.Mode.THIRD_PERSON)
	duel._tp_yaw = 0.0
	hud.threat_cue_on = true   # off by default now (a setting, ADR 0048)
	_refresh(duel)
	duel._sight.refresh(duel._match.state)
	hud._process(0.0)
	hud._threat._process(1.0)
	hud._plates._process(1.0)
	assert_eq(hud._threat.threats().size(), 1)
	var bars := hud._plates.bars()
	assert_eq(bars.size(), 1, "the enemy ahead has a bar")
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
	assert_eq(arcs[0]["normal"], Vector2.DOWN, "the flash sits on the bottom edge of the screen")
	var vp := duel.get_viewport().get_visible_rect().size
	assert_almost_eq((arcs[0]["pos"] as Vector2).y, vp.y - float(_db.view("hud")["hit_direction"]["margin_px"]), 1.0, "anchored at the inset edge")


func test_the_bar_is_drawn_in_whole_device_pixels_with_dividers_across_the_whole_bar() -> void:
	var duel := await _duel()
	var layer: InfoPlatesLayer = duel._hud._plates
	layer._s = 4.0 / 3.0   # a 1440 p window on the 1080 base
	assert_eq(layer._snap(Vector2(10.4, 20.1)), Vector2(round(10.4 * 4.0 / 3.0) * 0.75, round(20.1 * 4.0 / 3.0) * 0.75), "positions land on device pixels")
	assert_almost_eq(layer._dev(8.0) * layer._s, 11.0, 1e-4, "8 canvas units = 10.67 device pixels -> 11 whole pixels")
	var r := layer._snap_rect(Rect2(1.1, 2.2, 84.0, 8.0))
	assert_almost_eq(r.size.x * layer._s, 112.0, 1e-4)
	assert_almost_eq(r.size.y * layer._s, 11.0, 1e-4)
	assert_gt(layer._col["bar_div_empty"].a, 0.0, "a divider colour for the empty part of the track")
	assert_ne(layer._col["bar_div_empty"], layer._col["bar_div"], "light on the empty part, dark on the filled part")
	assert_ne(layer._col["bar_div_empty"], layer._col["bar_track"])


# --- the edge arrow keeps off the HUD panels (David, 2026-12-06) -------------------------------------------------------------

func test_edge_arrow_place_slides_back_along_its_ray_out_of_a_panel() -> void:
	var centre := Vector2(960, 540)
	var half := Vector2(960 - 44, 540 - 44)
	var cluster := Rect2(484, 915, 953, 140)
	var none: Array[Rect2] = []
	assert_eq(EdgeArrowPlace.place(centre, Vector2(0, 1), half, none, 31.0), Vector2(960, 1036), "no panel: the edge point as before")
	var below := EdgeArrowPlace.place(centre, Vector2(0, 1), half, [cluster] as Array[Rect2], 31.0)
	assert_eq(below.x, 960.0, "straight down: the same ray")
	assert_lte(below.y + 31.0, cluster.position.y, "clear above the cluster")
	assert_gt(below.y, 540.0, "still pointing down from the centre")
	var left := EdgeArrowPlace.place(centre, Vector2(-2, 1), half, [cluster] as Array[Rect2], 31.0)
	assert_eq(left, centre + Vector2(-2, 1) * (half.x / 2.0), "a ray that ends beside the cluster is not moved")
	assert_eq(EdgeArrowPlace.place(centre, Vector2(0, 1), half, [Rect2()] as Array[Rect2], 31.0), Vector2(960, 1036), "an empty rect counts for nothing")


func test_edge_arrow_place_at_the_exact_border_and_a_blocked_centre() -> void:
	var centre := Vector2(960, 540)
	var half := Vector2(916, 496)
	var wall := Rect2(0, 1000, 1920, 80)   # the edge point (y 1036) is inside; the box top 1036 - 31 = 1005
	var p := EdgeArrowPlace.place(centre, Vector2(0, 1), half, [wall] as Array[Rect2], 30.0, 1.0)
	assert_lte(p.y + 30.0, 1000.0, "stops at the first free step")
	assert_gt(p.y + 30.0, 998.9, "and no further back than that step")
	var everything := Rect2(0, 0, 1920, 1080)
	assert_eq(EdgeArrowPlace.place(centre, Vector2(0, 1), half, [everything] as Array[Rect2], 30.0), Vector2(960, 1036), "nothing free: the edge point")


func test_an_enemy_below_you_gets_an_arrow_above_the_cluster_at_both_layouts() -> void:
	var layout := HudFrame.layout()
	var cfg: Dictionary = layout["cluster"]
	var edge: Dictionary = _db.view("hud")["edge_arrow"]
	var clear := float(edge["size_px"]) * 0.6 + float(edge["keepout_pad_px"])
	for canvas: Vector2 in [Vector2(1920, 1080), Vector2(2580, 1080)]:   # 1920x1080 and a 3440x1440 screen (a 1920 wide frame in the middle)
		var frame := HudFrame.rect_for(canvas, "frame", HudFrame.aspect_of(layout))
		var size: Vector2 = TankCluster.compute_layout(cfg, 6, true, true)["size"]
		var cluster := Rect2(Vector2(frame.position.x + (frame.size.x - size.x) * 0.5, frame.end.y - float(cfg["baseline_px"]) - size.y), size)
		var strip: Rect2 = TopStrip.compute_layout(layout["strip"], frame, float(layout["frame"]["margin_px"]), true)["panel"]
		var keep: Array[Rect2] = [cluster, strip]
		var centre := canvas * 0.5
		var half := centre - Vector2(float(edge["margin_px"]), float(edge["margin_px"]))
		for dir: Vector2 in [Vector2(0, 1), Vector2(0.2, 1), Vector2(-0.3, 1), Vector2(0, -1), Vector2(0.1, -1)]:   # below (the cluster) and above (the strip)
			var pos := EdgeArrowPlace.place(centre, dir, half, keep, clear)
			var box := Rect2(pos - Vector2(clear, clear), Vector2(clear, clear) * 2.0)
			assert_false(cluster.intersects(box) or strip.intersects(box), "%s %s: the arrow at %s is clear of the cluster %s and the strip %s" % [canvas, dir, pos, cluster, strip])
			assert_almost_eq((pos - centre).normalized().dot(dir.normalized()), 1.0, 1e-4, "still on its own ray")


func test_the_arrow_of_an_enemy_south_of_you_in_the_duel_avoids_the_hud_panels() -> void:
	var duel := await _duel()
	var hud: Hud = duel._hud
	_place(duel, 0, Vector2(0, 0))
	_place(duel, 1, Vector2(0, 90))   # south, in sight (100 m), off screen
	_refresh(duel)
	var arrows := hud.edge_arrows()
	assert_eq(arrows.size(), 1)
	var clear := float(_db.view("hud")["edge_arrow"]["size_px"]) * 0.6
	var box := Rect2((arrows[0]["pos"] as Vector2) - Vector2(clear, clear), Vector2(clear, clear) * 2.0)
	assert_gt(hud.hud_keepouts().size(), 0)
	assert_gt(hud.cluster().panel_rect().size.x, 0.0, "the cluster is laid out")
	for r in hud.hud_keepouts():
		assert_false(r.has_area() and r.intersects(box), "the arrow %s is not under %s" % [box, r])

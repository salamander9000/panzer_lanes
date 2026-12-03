extends GutTest
## PreviewCull (game/ui/preview_cull.gd): the broad phase of the HUD shot preview keeps the obstacles near the rays and nothing else
## changes: ShotPreview / SpreadPreview on the cut map give exactly the answer of the full map. Test map `m_test` (+-100 m, north is -z,
## tank 0 at (0, 50) looks north), gun `g_test` (range 200, 2 degree cone).

const CFG: Dictionary = {"yaw_rays": 11, "vertical_rays": 3}

var _db: DataDB


func after_each() -> void:
	SimTestUtil.cleanup()


## A grid of 4 x 4 m obstacles every 25 m (alternating high / low) apart from the lane the player stands in, plus [param extra].
func _grid(extra: Array = []) -> Array:
	var out: Array = []
	var n := 0
	for ix in range(-4, 5):
		for iz in range(-4, 4):
			var c := Vector2(ix * 25.0 + 7.0, iz * 25.0 + 9.0)
			out.append(SimTestUtil.box("g%d" % n, "high" if n % 2 == 0 else "low", c, 4.0, 4.0))
			n += 1
	out.append_array(extra)
	return out


func _match(obstacles: Array) -> Match:
	var m := SimTestUtil.new_match({"map_mut": func(d: Dictionary) -> void:
		for o: Dictionary in obstacles:
			(d["obstacles"] as Array).append(o),
		"gun_mut": func(g: Dictionary) -> void:
			(g["dispersion"] as Dictionary)["base_deg"] = 2.0})
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -10), 180.0)
	return m


func _cut(m: Match, view: MatchState, aim: Vector2, cone: float) -> MatchState:
	var t := m.state.tanks[0]
	return PreviewCull.new(m.state.map).view_for(view, t.muzzle(), t.turret_yaw, cone, t.def.gun.max_range_m, aim,
			m.rules.aim_snap_m + 1.0)


func test_far_obstacles_are_dropped_and_near_ones_kept() -> void:
	var m := _match(_grid([SimTestUtil.box("on_line", "high", Vector2(0, 20), 4.0, 2.0)]))
	var t := m.state.tanks[0]
	var cull := PreviewCull.new(m.state.map)
	var idx := cull.near_indices(t.muzzle(), t.turret_yaw, 0.0, t.def.gun.max_range_m, Vector2(0, -10), 7.0)
	assert_true(idx.has(m.state.map.obstacles.size() - 1), "the wall across the line of fire is kept")
	assert_lt(idx.size(), m.state.map.obstacles.size() / 3, "most of the grid is far from the line")
	for k in range(1, idx.size()):
		assert_gt(idx[k], idx[k - 1], "map order is kept")


func test_an_obstacle_behind_the_muzzle_is_dropped() -> void:
	var m := _match([SimTestUtil.box("behind", "high", Vector2(0, 80), 4.0, 2.0)])
	var cut := _cut(m, ShotPreview.view_state(m.state, 0, [1] as Array[int]), Vector2(0, -10), 0.0)
	assert_false(cut.map.obstacles.any(func(o: ObstacleDef) -> bool: return o.id == "behind"))


func test_wedge_edge_obstacle_is_kept_for_the_cone() -> void:
	# 100 m out the 2 degree cone is 3.5 m wide to either side: a wall whose edge is 3 m off the line is in reach of the edge ray
	var wall := SimTestUtil.box("edge", "high", Vector2(5.0, -50), 4.0, 2.0)
	var m := _match([wall])
	var t := m.state.tanks[0]
	var cull := PreviewCull.new(m.state.map)
	var centre_only := cull.near_indices(t.muzzle(), t.turret_yaw, 0.0, 200.0, Vector2(0, -10), 7.0)
	var with_cone := cull.near_indices(t.muzzle(), t.turret_yaw, deg_to_rad(2.0), 200.0, Vector2(0, -10), 7.0)
	var last := m.state.map.obstacles.size() - 1
	assert_false(centre_only.has(last), "off the centre line, outside the aim segment margin")
	assert_true(with_cone.has(last), "inside the cone's wedge")


func test_a_huge_cone_keeps_everything() -> void:
	var m := _match([])
	var t := m.state.tanks[0]
	var all := PreviewCull.new(m.state.map).near_indices(t.muzzle(), t.turret_yaw, 1.5, 200.0, Vector2(0, -10), 7.0)
	assert_eq(all.size(), m.state.map.obstacles.size())


func test_preview_equals_the_full_map_for_many_aims_and_turrets() -> void:
	var m := _match(_grid([SimTestUtil.box("across", "high", Vector2(0, 20), 6.0, 2.0)]))
	var t := m.state.tanks[0]
	var view := ShotPreview.view_state(m.state, 0, [1] as Array[int])
	var aims: Array[Vector2] = [Vector2(0, -10), Vector2(0, -300), Vector2(40, 10), Vector2(-60, -30), Vector2(90, 90), Vector2(0, 49)]
	for yaw_deg in [0.0, 37.0, 90.0, 133.0, 180.0, 250.0, 330.0]:
		t.turret_yaw = deg_to_rad(yaw_deg)
		for aim in aims:
			var full := ShotPreview.preview(view, t, aim, m.rules)
			var cut := ShotPreview.preview(_cut(m, view, aim, 0.0), t, aim, m.rules)
			for k: String in ["path", "landing_point", "end_kind", "end_id", "path_blocked", "blocker", "lands_short", "target", "aim_index"]:
				assert_eq(cut[k], full[k], "%s at yaw %s aim %s" % [k, yaw_deg, aim])


func test_fan_sample_equals_the_full_map() -> void:
	var m := _match(_grid())
	var t := m.state.tanks[0]
	var view := ShotPreview.view_state(m.state, 0, [1] as Array[int])
	for yaw_deg in [0.0, 20.0, 95.0, 180.0, 300.0]:
		t.turret_yaw = deg_to_rad(yaw_deg)
		var aim := t.muzzle() + SimMath.dir(t.turret_yaw) * 60.0
		var pv := ShotPreview.preview(view, t, aim, m.rules)
		var full := SpreadPreview.sample(view, t, pv, m.rules, CFG)
		var cut := SpreadPreview.sample(_cut(m, view, aim, Gun.cone_rad(t)), t, pv, m.rules, CFG)
		assert_eq(str(cut), str(full), "the sample at yaw %s" % yaw_deg)


func test_the_aimed_target_off_the_turret_line_is_the_same_on_the_cut_map() -> void:
	# the aimed tank stands to the side of the turret line behind a low wall: the aim (target, height) is the same on the cut map
	var wall := SimTestUtil.box("cover", "low", Vector2(15, 10), 6.0, 1.0)
	var m := _match([wall])
	var t := m.state.tanks[0]
	SimTestUtil.place(m, 1, Vector2(30, -30), 180.0)
	var view := ShotPreview.view_state(m.state, 0, [1] as Array[int])
	var aim := m.state.tanks[1].pos
	var full := ShellAim.aim_at(view, t, t.muzzle(), aim, m.rules)
	var cut := ShellAim.aim_at(_cut(m, view, aim, 0.0), t, t.muzzle(), aim, m.rules)
	assert_false(full.has("hull_down"))
	assert_eq(cut["height"], full["height"])
	assert_eq(cut["target"], full["target"])


# --- wave units (ADR 0048): the same corridor test as the obstacles -------------------------------------------------------------

func _units_match() -> Match:
	var db := EconomyTestUtil.load_db()
	var m := EconomyTestUtil.new_match(db, [[0, "m4_75"], [1, "stuart"]])
	SimTestUtil.place(m, 0, Vector2(0, 0), 90.0)   # lanes_01: facing east along z = 0
	SimTestUtil.place(m, 1, Vector2(0, 140), 180.0)
	return m


func test_units_off_the_corridor_are_left_out_and_those_in_it_or_behind_a_structure_obstacle_stay() -> void:
	var m := _units_match()
	var on_line := EconomyTestUtil.add_unit(m, "m3_halftrack", 1, Vector2(25, 0))
	var near_edge := EconomyTestUtil.add_unit(m, "m3_halftrack", 1, Vector2(30, 2.0))   # inside the cone at 30 m? a 2 m offset is within the unit's radius + slack of the line
	var far_side := EconomyTestUtil.add_unit(m, "m3_halftrack", 1, Vector2(25, 60))
	var behind := EconomyTestUtil.add_unit(m, "m3_halftrack", 1, Vector2(-40, 0))
	var beyond := EconomyTestUtil.add_unit(m, "m3_halftrack", 1, Vector2(300, 0))   # past the gun's range
	var t := m.state.tanks[0]
	var seen: Array[int] = []
	var full := ShotPreview.view_state(m.state, 0, seen)
	var all := MatchState.new()
	all.map = full.map
	all.tanks = full.tanks
	all.units = m.state.units   # every unit visible
	all.copy_structure_index(m.state)
	var cut := PreviewCull.new(m.state.map).view_for(all, t.muzzle(), t.turret_yaw, Gun.cone_rad(t), t.def.gun.max_range_m, Vector2(25, 0),
			m.rules.aim_snap_m + 1.0)
	assert_not_null(cut.unit(on_line.id), "a vehicle on the line stays")
	assert_not_null(cut.unit(near_edge.id), "one at the edge of the corridor stays")
	assert_null(cut.unit(far_side.id), "60 m to the side: out")
	assert_null(cut.unit(behind.id), "behind the muzzle: out")
	assert_null(cut.unit(beyond.id), "past the gun's range: out")
	assert_lt(cut.units.size(), all.units.size() / 2, "most of the (%d) units are rejected before any ray is flown" % all.units.size())
	for i in range(1, cut.units.size()):
		assert_gt(cut.units[i].id, cut.units[i - 1].id, "id order is kept: the view finds units by binary search")
	# a structure comes with its obstacle (a shell meets it there), and only with it
	for u in cut.units:
		if u.is_structure():
			assert_true(cut.map.obstacles.any(func(o: ObstacleDef) -> bool: return o.id == u.objective_id), "%s: its obstacle is in the cut map" % u.objective_id)
	for ob in cut.map.obstacles:
		var st := m.state.structure_of_obstacle(ob.id)
		if st != null:
			assert_not_null(cut.unit(st.id), "%s: a kept structure obstacle keeps its structure" % ob.id)


func test_the_cut_unit_list_gives_the_same_preview_and_spread_sample_as_the_whole_list() -> void:
	var m := _units_match()
	for k in 24:   # a crowd, some on the line, most not
		EconomyTestUtil.add_unit(m, "m3_halftrack", 1, Vector2(-100 + k * 11, -70 + (k % 7) * 23))
	var t := m.state.tanks[0]
	var seen: Array[int] = []
	var full := ShotPreview.view_state(m.state, 0, seen)
	var all := MatchState.new()
	all.map = full.map
	all.tanks = full.tanks
	all.units = m.state.units
	all.copy_structure_index(m.state)
	var cfg: Dictionary = EconomyTestUtil.load_db().view("hud")["spread_preview"]
	var cull := PreviewCull.new(m.state.map)
	var tested := 0
	for aim: Vector2 in [Vector2(20, 0), Vector2(40, 0), Vector2(30, 12), Vector2(15, -20)]:
		var cut := cull.view_for(all, t.muzzle(), t.turret_yaw, Gun.cone_rad(t), t.def.gun.max_range_m, aim, m.rules.aim_snap_m + 1.0)
		tested += all.units.size() - cut.units.size()
		var pv_all := ShotPreview.preview(all, t, aim, m.rules)
		var pv_cut := ShotPreview.preview(cut, t, aim, m.rules)
		assert_eq(pv_cut["end_kind"], pv_all["end_kind"], str(aim))
		assert_eq(pv_cut["end_id"], pv_all["end_id"], str(aim))
		assert_eq(pv_cut["landing_point"], pv_all["landing_point"], str(aim))
		assert_eq(ShotPreview.predict_any(cut, t, pv_cut, m.rules, m.state), ShotPreview.predict_any(all, t, pv_all, m.rules, m.state), str(aim))
		var a := SpreadPreview.sample(cut, t, pv_cut, m.rules, cfg)
		var b := SpreadPreview.sample(all, t, pv_all, m.rules, cfg)
		assert_eq(a["clear"], b["clear"], "spread sample %s" % str(aim))
		assert_eq(a["status"], b["status"])
	assert_gt(tested, 4 * 10, "the cut dropped units in every case: that is the work saved")


func test_wave_units_add_almost_nothing_to_a_culled_sample() -> void:
	# a ratio in the same run, best of several rounds, no wall-clock limit: a sample on a crowded lane against the same sample with no units
	var m := _units_match()
	for k in 36:
		EconomyTestUtil.add_unit(m, "m3_halftrack", 1, Vector2(-120 + k * 9, -80 + (k % 9) * 20))
	var t := m.state.tanks[0]
	var seen: Array[int] = []
	var full := ShotPreview.view_state(m.state, 0, seen)
	var with_units := MatchState.new()
	with_units.map = full.map
	with_units.tanks = full.tanks
	with_units.units = m.state.units
	with_units.copy_structure_index(m.state)
	var without := MatchState.new()
	without.map = full.map
	without.tanks = full.tanks
	without.copy_structure_index(m.state)
	var cfg: Dictionary = EconomyTestUtil.load_db().view("hud")["spread_preview"]
	var cull := PreviewCull.new(m.state.map)
	var aim := Vector2(30, 0)
	var run := func(base: MatchState) -> void:
		var v := cull.view_for(base, t.muzzle(), t.turret_yaw, Gun.cone_rad(t), t.def.gun.max_range_m, aim, m.rules.aim_snap_m + 1.0)
		SpreadPreview.sample(v, t, ShotPreview.preview(v, t, aim, m.rules), m.rules, cfg)
	var best_with := INF
	var best_without := INF
	for r in 7:   # interleaved, so a load spike hits both
		var t0 := Time.get_ticks_usec()
		for i in 5:
			run.call(with_units)
		best_with = minf(best_with, float(Time.get_ticks_usec() - t0) / 5000.0)
		t0 = Time.get_ticks_usec()
		for i in 5:
			run.call(without)
		best_without = minf(best_without, float(Time.get_ticks_usec() - t0) / 5000.0)
	gut.p("%d units: %.2f ms per sample, none: %.2f ms (ratio %.2f)" % [m.state.units.size(), best_with, best_without, best_with / best_without])
	assert_lt(best_with, best_without * 1.5, "the units cost at most half as much again (without the broad phase it was about 2x and more)")

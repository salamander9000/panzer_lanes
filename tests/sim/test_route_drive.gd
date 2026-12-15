extends GutTest
## The route-drive harness (tools/route_drive_lib.gd): real headless matches on a hand-made map (+-100 m, test tank `t_med` 6 x 3 m, top speed 10 m/s), a pure-pursuit
## driver, pass / fail by reaching the end, stalls and obstacle collisions. An open corridor passes; a corridor narrower than two hulls passes for one hull but fails the
## opposing pass; a wall across the route fails with its id; a planned path goes round a block; results are deterministic.

func after_each() -> void:
	SimTestUtil.cleanup()


# --- scenes --------------------------------------------------------------------------------------------------------------------------

## A db whose map has two long side walls leaving a corridor [param gap] m wide along x = 0 (z -60 .. 60), plus [param extra] obstacles.
func _db(gap: float, extra: Array = []) -> DataDB:
	return SimTestUtil.new_db({"map_mut": func(m: Dictionary) -> void:
		if gap > 0.0:
			m["obstacles"].append(SimTestUtil.box("side_w", "low", Vector2(-gap * 0.5 - 4.0, 0.0), 8.0, 120.0))
			m["obstacles"].append(SimTestUtil.box("side_e", "low", Vector2(gap * 0.5 + 4.0, 0.0), 8.0, 120.0))
		for o: Dictionary in extra:
			m["obstacles"].append(o)})


func _route(id: String = "r", points: Array = [[0, -90], [0, 90]], width: float = 0.0) -> Dictionary:
	return {"id": id, "kind": "north_south", "points": points, "width_m": width}


func _case(res: Dictionary, case_id: String) -> Dictionary:
	for c: Dictionary in res["cases"]:
		if c["case"] == case_id:
			return c
	return {}


# --- tests ---------------------------------------------------------------------------------------------------------------------------

func test_an_open_corridor_passes_every_case_including_the_opposing_pass() -> void:
	var db := _db(14.0)
	var res := RouteDriveLib.run_all(db, "m_test", [_route("open", [[0, -90], [0, 90]], 14.0)])
	for c: Dictionary in res["cases"]:
		assert_true(c["ok"], "%s: %s" % [c["case"], c["reasons"]])
		assert_eq(c["collisions"].size(), 0)
		assert_eq(c["stalls"].size(), 0)
	assert_not_null(_case(res, "pass"))
	assert_eq((_case(res, "pass")["traces"] as Array).size(), 2, "two hulls drove the pass case")
	assert_eq(res["summary"]["failed"], 0)
	assert_gt(_case(res, "fwd")["time_s"], 10.0, "it really drove the 180 m")
	assert_true(res["cases"].size() >= 5, "forward, reverse, backing, long hull, a lateral offset and the pass")


func test_a_corridor_for_one_hull_fails_the_opposing_pass_only() -> void:
	var db := _db(6.5)
	var res := RouteDriveLib.run_all(db, "m_test", [_route("pinch", [[0, -90], [0, 90]], 6.5)], false, ["fwd", "rev", "pass"])
	assert_true(_case(res, "fwd")["ok"], str(_case(res, "fwd")["reasons"]))
	assert_true(_case(res, "rev")["ok"])
	var pass_case := _case(res, "pass")
	assert_false(pass_case["ok"], "two 3 m hulls cannot keep to their right in 6.5 m")
	assert_false((pass_case["collisions"] as Array).is_empty() and (pass_case["stalls"] as Array).is_empty(), "with a recorded collision or stall")
	for col: Dictionary in pass_case["collisions"]:
		assert_true(String(col["obstacle"]) in ["side_w", "side_e"], "with a side wall")
	assert_eq(res["summary"]["failed"], 1)


func test_a_wall_across_the_route_fails_the_drive_and_names_the_obstacle() -> void:
	var db := _db(0.0, [SimTestUtil.box("block", "high", Vector2(0, 0), 60.0, 4.0)])
	var res := RouteDriveLib.run_all(db, "m_test", [_route()], false, ["fwd"])
	var c := _case(res, "fwd")
	assert_false(c["ok"])
	assert_gt((c["collisions"] as Array).size(), 0)
	assert_eq(c["collisions"][0]["obstacle"], "block")
	assert_almost_eq(float(c["collisions"][0]["pos"][1]), -2.0, 2.0, "at its near face (it drives from the north end, z = -90, southwards)")
	assert_false((c["reasons"] as Array).is_empty())


func test_a_breakable_tree_on_the_route_is_broken_not_a_failure() -> void:
	var tree := SimTestUtil.box("tree_x", "high", Vector2(0, 0), 2.0, 2.0, 0.0, 10.0)
	tree["look"] = "tree"
	tree["breakable"] = {"kind": "tree"}
	var db := _db(0.0, [tree])
	var res := RouteDriveLib.run_all(db, "m_test", [_route()], false, ["fwd"])
	var c := _case(res, "fwd")
	assert_true(c["ok"], str(c["reasons"]))
	assert_eq(c["broken"], ["tree_x"], "listed as broken by contact")
	assert_eq(c["collisions"].size(), 0)


func test_endpoints_only_plans_round_a_block_and_reports_no_path_when_walled_in() -> void:
	var db := _db(0.0, [SimTestUtil.box("block", "high", Vector2(0, 0), 40.0, 10.0)])
	var res := RouteDriveLib.run_all(db, "m_test", [_route("detour", [[0, -80], [0, 80]])], true, ["fwd", "rev"])
	for c: Dictionary in res["cases"]:
		assert_true(c["ok"], "%s: %s" % [c["case"], c["reasons"]])
		assert_gt(float(c["length_m"]), 165.0, "the planned path is longer than the straight 160 m: it goes round")
		assert_gt((c["path"] as Array).size(), 2)
	var walled := _db(0.0, [SimTestUtil.box("sea", "high", Vector2(0, 0), 400.0, 6.0)])
	var res2 := RouteDriveLib.run_all(walled, "m_test", [_route("walled", [[0, -80], [0, 80]])], true, ["fwd"])
	var c2 := _case(res2, "fwd")
	assert_false(c2["ok"])
	assert_true(String(c2["reasons"][0]).begins_with("no_path"), str(c2["reasons"]))


func test_a_planned_gap_narrower_than_the_hull_clearance_is_no_path() -> void:
	# a 5 m gap between two blocks: the 6 x 3 m hull's half-diagonal clearance (3.35 m) needs 6.7 m
	var db := _db(0.0, [SimTestUtil.box("b_w", "high", Vector2(-52.5, 0), 100.0, 4.0), SimTestUtil.box("b_e", "high", Vector2(52.5, 0), 100.0, 4.0)])
	var res := RouteDriveLib.run_all(db, "m_test", [_route("gap5", [[0, -60], [0, 60]])], true, ["fwd"])
	assert_false(_case(res, "fwd")["ok"])
	var db2 := _db(0.0, [SimTestUtil.box("b_w", "high", Vector2(-54.5, 0), 100.0, 4.0), SimTestUtil.box("b_e", "high", Vector2(54.5, 0), 100.0, 4.0)])
	var res2 := RouteDriveLib.run_all(db2, "m_test", [_route("gap9", [[0, -60], [0, 60]])], true, ["fwd"])
	assert_true(_case(res2, "fwd")["ok"], str(_case(res2, "fwd")["reasons"]))


func test_endpoints_only_pass_needs_a_two_way_corridor() -> void:
	# two blocks with a 9 m gap: one 6 x 3 m hull is planned through (clearance 3.35 m), two abreast (3.35 + 1.5 + 0.6 = 5.45 m each side, 10.9 m) are not
	var db := _db(0.0, [SimTestUtil.box("b_w", "high", Vector2(-54.5, 0), 100.0, 4.0), SimTestUtil.box("b_e", "high", Vector2(54.5, 0), 100.0, 4.0)])
	var res := RouteDriveLib.run_all(db, "m_test", [_route("gap9", [[0, -60], [0, 60]])], true, ["fwd", "pass"])
	assert_true(_case(res, "fwd")["ok"])
	assert_false(_case(res, "pass")["ok"])
	assert_true(String(_case(res, "pass")["reasons"][0]).begins_with("no_path"), str(_case(res, "pass")["reasons"]))
	var open := _db(0.0)
	var res2 := RouteDriveLib.run_all(open, "m_test", [_route("open", [[0, -60], [0, 60]])], true, ["pass"])
	assert_true(_case(res2, "pass")["ok"], str(_case(res2, "pass")["reasons"]))
	assert_true(_case(res2, "pass").has("offsets"), "the two hulls drove offset paths")


func test_the_narrowest_spot_of_a_path_is_reported() -> void:
	var db := _db(0.0, [SimTestUtil.box("b_w", "high", Vector2(-54.5, 0), 100.0, 4.0), SimTestUtil.box("b_e", "high", Vector2(54.5, 0), 100.0, 4.0)])
	var res := RouteDriveLib.run_all(db, "m_test", [_route("gap9", [[0, -60], [0, 60]])], false, ["fwd"])
	assert_almost_eq(float(_case(res, "fwd")["narrowest_m"]), 9.0, 0.3, "the 9 m gap")
	assert_almost_eq(float(_case(res, "fwd")["narrowest_at"][1]), 0.0, 3.0)


func test_offsets_and_paths_follow_the_right_of_the_direction_of_travel() -> void:
	var path := PackedVector2Array([Vector2(0, 0), Vector2(0, -10)])   # north: the right is east (+x)
	var off := RouteDriveLib.offset_path(path, 2.0)
	assert_almost_eq(off[0].x, 2.0, 0.001)
	assert_almost_eq(off[1].x, 2.0, 0.001)
	var back := RouteDriveLib.offset_path(RouteDriveLib.reversed(path), 2.0)   # south: the right is west
	assert_almost_eq(back[0].x, -2.0, 0.001)
	assert_almost_eq(RouteDriveLib.length_of(path), 10.0, 0.001)


func test_a_single_track_route_is_never_skipped_and_its_failures_count() -> void:
	var db := _db(6.5)
	var single := _route("track", [[0, -90], [0, 90]], 6.5)
	single["pass"] = false
	var res := RouteDriveLib.run_all(db, "m_test", [single, _route("two_way", [[0, -90], [0, 90]], 6.5)], false, ["fwd", "pass"])
	assert_eq(res["cases"].size(), 4, "every case ran on every route")
	var tpass: Dictionary = {}
	for c: Dictionary in res["cases"]:
		assert_false(c.get("skipped", false))
		if c["route"] == "track" and c["case"] == "pass":
			tpass = c
	assert_true(tpass["single_track"])
	assert_false(tpass["ok"], "two hulls cannot pass in 6.5 m, designed single-track or not")
	assert_gt((tpass["collisions"] as Array).size() + (tpass["stalls"] as Array).size(), 0)
	assert_eq(res["summary"]["cases"], 4)
	assert_eq(res["summary"]["failed"], 2, "both routes' passes fail")
	assert_eq(res["summary"]["failed_single_track"], 1, "one of them on the designed single-track lane")
	var text := RouteDriveLib.format_table(res)
	assert_true(text.contains("== single-track lanes (designed"), text)
	assert_true(text.contains("summary: 2/4 pass, 2 fail (of which 1 on designed single-track lanes)"), text)


func test_the_baseline_set_is_counted_first_extras_separately_and_missing_cases_are_no_passes() -> void:
	var db := _db(14.0)
	var base := ["a|fwd", "a|rev", "gone|fwd"]
	var res := RouteDriveLib.run_all(db, "m_test", [_route("a", [[0, -90], [0, 90]], 14.0), _route("b", [[0, -80], [0, 80]], 14.0)], false, ["fwd", "rev"], {}, base)
	var s: Dictionary = res["summary"]
	assert_eq(s["cases"], 2, "a|fwd and a|rev")
	assert_eq(s["passed"], 2)
	assert_eq(s["baseline_total"], 3, "the denominator is the whole baseline: the missing one is not a pass")
	assert_eq(s["baseline_missing"], ["gone|fwd"])
	assert_eq(s["extra"]["cases"], 2, "b|fwd and b|rev")
	var text := RouteDriveLib.format_table(res)
	assert_true(text.contains("summary: 2/3 pass, 0 fail"), text)
	assert_true(text.contains("baseline cases NOT run now"), text)
	assert_true(text.contains("extras (current drives no baseline case answers; unique current routes x cases): 2/2 pass"), text)


func test_the_results_are_deterministic() -> void:
	var db := _db(6.5)
	var a := JSON.stringify(RouteDriveLib.run_all(db, "m_test", [_route("pinch", [[0, -90], [0, 90]], 6.5)], false, ["fwd", "pass"]))
	var b := JSON.stringify(RouteDriveLib.run_all(db, "m_test", [_route("pinch", [[0, -90], [0, 90]], 6.5)], false, ["fwd", "pass"]))
	assert_eq(a, b)


func test_the_table_lists_failures_with_their_positions() -> void:
	var db := _db(0.0, [SimTestUtil.box("block", "high", Vector2(0, 0), 60.0, 4.0)])
	var text := RouteDriveLib.format_table(RouteDriveLib.run_all(db, "m_test", [_route()], false, ["fwd"]))
	assert_true(text.contains("FAIL"))
	assert_true(text.contains("collision: tank 0 with block at ("), text)
	assert_true(text.contains("summary: 0/1 pass, 1 fail (of which 0 on designed single-track lanes)"), text)


# --- pass_kr (keep right as far as the local free width allows) -----------------------------------------------------------------------

func test_keep_right_offsets_follow_the_free_width_between_the_declared_minimum_and_the_road_cap() -> void:
	var db := _db(14.0)
	var map := MapDef.from_dict("m_test", db.map("m_test"), SimRules.from_dicts(db.rules("sim"), db.rules("armour")))
	var path := PackedVector2Array([Vector2(0, -50), Vector2(0, 50)])   # drives south: its right is west (-x)
	var kr := RouteDriveLib.keep_right_paths(map, path, 3.0, 14.0)
	var mid := kr[0][kr[0].size() / 2]
	assert_almost_eq(mid.x, -4.5, 0.2, "free half-width 7 - hull / 2 1.5 - margin 1 = 4.5 (also the cap 7 - 1.5 - 1)")
	var other := kr[1][kr[1].size() / 2]
	assert_almost_eq(other.x, 4.5, 0.2, "the other tank drives north: its right is east")
	var tight := MapDef.from_dict("m_test", _db(6.5).map("m_test"), SimRules.from_dicts(db.rules("sim"), db.rules("armour")))
	var kr2 := RouteDriveLib.keep_right_paths(tight, path, 3.0, 6.5)
	assert_almost_eq(kr2[0][kr2[0].size() / 2].x, -2.1, 0.05, "never less than the declared-width offset (hull / 2 + 0.6)")


func test_pass_kr_runs_next_to_pass_and_passes_where_the_road_is_wide_enough() -> void:
	var res := RouteDriveLib.run_all(_db(14.0), "m_test", [_route("wide", [[0, -90], [0, 90]], 14.0)], false, ["pass", "pass_kr"])
	assert_true(_case(res, "pass")["ok"])
	assert_true(_case(res, "pass_kr")["ok"], str(_case(res, "pass_kr")["reasons"]))
	assert_eq((_case(res, "pass_kr")["traces"] as Array).size(), 2)
	var pinch := RouteDriveLib.run_all(_db(6.5), "m_test", [_route("pinch", [[0, -90], [0, 90]], 6.5)], false, ["pass", "pass_kr"])
	assert_false(_case(pinch, "pass_kr")["ok"], "a 6.5 m road gives no more room than the declared offset: pass_kr fails like pass")


func test_pass_kr_is_an_extra_outside_the_baseline_and_never_a_baseline_pass() -> void:
	var res := RouteDriveLib.run_all(_db(14.0), "m_test", [_route("wide", [[0, -90], [0, 90]], 14.0)], false, ["pass", "pass_kr"], {}, ["wide|pass", "wide|pass_gone"])
	assert_eq(res["summary"]["cases"], 1, "only wide|pass is a baseline case")
	assert_eq(res["summary"]["extra"]["cases"], 1, "pass_kr is an extra")
	assert_eq(res["summary"]["baseline_total"], 2)
	assert_eq(res["summary"]["baseline_missing"], ["wide|pass_gone"])


# --- aliases and the broken-state run -------------------------------------------------------------------------------------------------

func test_aliased_baseline_cases_are_driven_on_the_successor_and_undriven_ones_are_never_passes() -> void:
	var db := _db(14.0)
	var base := ["old_street|fwd", "old_street|rev", "kept|fwd", "gone|fwd"]
	var res := RouteDriveLib.run_all(db, "m_test", [_route("kept", [[0, -90], [0, 90]], 14.0), _route("new_street", [[0, -80], [0, 80]], 14.0)], false, ["fwd", "rev"], {}, base,
			{"old_street": "new_street"})
	var s: Dictionary = res["summary"]
	assert_eq(s["baseline_total"], 4)
	assert_eq(s["cases"], 3, "old_street|fwd, old_street|rev (driven as new_street) and kept|fwd")
	assert_eq(s["passed"], 3)
	assert_eq(s["baseline_missing"], ["gone|fwd"], "not driven: not a pass")
	assert_eq(s["aliases_used"], ["old_street -> new_street"])
	assert_eq(s["extra"]["cases"], 1, "kept|rev is the only driven case no baseline key points at")
	assert_true(RouteDriveLib.format_table(res).contains("old_street -> new_street"))


func test_break_all_runs_with_every_breakable_gone_and_says_so() -> void:
	var tree := SimTestUtil.box("tree_x", "high", Vector2(0, 0), 2.0, 2.0, 0.0, 10.0)
	tree["look"] = "tree"
	tree["breakable"] = {"kind": "tree"}
	var wall := SimTestUtil.box("wall_x", "high", Vector2(0, 30), 8.0, 1.6, 0.0, 2.5)
	wall["look"] = "wall"
	wall["breakable"] = {"kind": "wall"}
	var db := _db(0.0, [tree, wall])
	var res := RouteDriveLib.run_all(db, "m_test", [_route()], false, ["fwd"], {}, [], {}, true)
	assert_true(res["break_all"])
	var c := _case(res, "fwd")
	assert_true(c["ok"], str(c["reasons"]))
	assert_eq(c["broken"], [], "nothing left to break by contact: all broken before the start")
	assert_eq(c["collisions"].size(), 0, "the wall span is an opening now")
	var intact := RouteDriveLib.run_all(db, "m_test", [_route()], false, ["fwd"])
	assert_false(_case(intact, "fwd")["ok"], "the same route with the wall standing fails: it is solid")
	assert_true(RouteDriveLib.format_table(res).contains("BROKEN-STATE RUN"))


func test_strict_baseline_matching_answers_only_routes_with_matching_end_points_and_lists_the_rest_as_removed() -> void:
	var db := _db(14.0)
	var routes := [_route("same", [[0, -90], [0, 90]], 14.0), _route("moved9", [[9, -80], [9, 80]], 14.0), _route("moved15", [[15, -70], [15, 70]], 14.0)]
	var brs := {
		"same": {"a": [0, -90], "z": [0, 90], "kind": "north_south"},
		"was_moved9": {"a": [0, -80], "z": [0, 80], "kind": "north_south"},   # 9 m off: matches moved9 (not the same id)
		"was_moved15": {"a": [0, -70], "z": [0, 70], "kind": "north_south"},   # 15 m off: no match
		"other_kind": {"a": [0, -90], "z": [0, 90], "kind": "village"},
		"reversed": {"a": [0, 90], "z": [0, -90], "kind": "north_south"},   # reversed geometry: the same connection
	}
	var base: Array = []
	for id: String in brs:
		base.append(id + "|fwd")
		base.append(id + "|rev")
	var res := RouteDriveLib.run_all(db, "m_test", routes, false, ["fwd", "rev"], {}, base, {}, false, brs, 10.0)
	var s: Dictionary = res["summary"]
	assert_eq(s["baseline_total"], 10)
	var removed: Array = []
	for r: Dictionary in s["removed"]:
		removed.append(r["key"])
	removed.sort()
	assert_eq(removed, ["other_kind|fwd", "other_kind|rev", "was_moved15|fwd", "was_moved15|rev"], "kind mismatch and a 15 m move: removed, not run")
	assert_eq(s["cases"], 6, "same, was_moved9 (-> moved9) and reversed (-> same) were driven")
	assert_eq(s["passed"] + s["failed"], 6)
	var text := RouteDriveLib.format_table(res)
	assert_true(text.contains("summary: %d/10 baseline driven-pass, %d fail, 4 removed (listed below)" % [s["passed"], s["failed"]]), text)
	assert_true(text.contains("REMOVED baseline cases (NOT run, NOT passes"), text)
	assert_true(text.contains("was_moved15: fwd,rev"), text)

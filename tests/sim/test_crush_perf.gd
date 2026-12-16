extends GutTest
## Performance guard of the spatial index (ADR 0070 "no hot path scans all trees"): a synthetic `lanes_01` with about 5000 trees in two forest lattices (the size of the real
## lanes_03 forests) plus a 3v3 bot match for a few hundred ticks, against the same match without the trees. What is asserted is structural (the counter `MapDef.cache_builds`: no
## cache of all the obstacles is built per tick; a hull-sized window returns a handful of trees); the run times are only printed, so a loaded machine cannot fail the test.

const TICKS := 400
## How many obstacles a hull-sized window of the forest may return (a lattice of 4 m: a handful of trunks).
const WINDOW_MAX := 40


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _db(with_trees: bool) -> DataDB:
	return EconomyTestUtil.snapshot_edited_db(func(files: Dictionary) -> void:
		files["rules/scenery.json"] = SimTestUtil.base_scenery()
		if not with_trees:
			return
		var map: Dictionary = files["maps/lanes_01.json"]
		var groups: Array = []
		var n := 0
		for block in 2:
			var z0 := 40.0 if block == 0 else -140.0
			var id := "wood_%d" % block
			groups.append({"id": id, "points": [[-200, z0], [200, z0], [200, z0 + 100], [-200, z0 + 100]]})
			for ix in 101:
				for iz in 26:
					var o := {"id": "tree_%d_%d_%d" % [block, ix, iz], "kind": "box", "height": "high", "height_m": 9.0, "look": "tree",
							"center": [-200.0 + 4.0 * float(ix), z0 + 4.0 * float(iz)], "size": [0.9, 0.9],
							"breakable": {"kind": "tree", "crush": "tree_large", "canopy_m": 3.5, "group": id}}
					(map["obstacles"] as Array).append(o)
					n += 1
		map["tree_groups"] = groups)


func _run(db: DataDB) -> Dictionary:
	var m := Match.new(db, MatchSeats.make_setup(db, "lanes_01", 3, ["germany", "allies"]), 5)
	assert_eq(m.errors.size(), 0, str(m.errors))
	var bots: Array[MatchBot] = []
	for seat in m.state.tanks.size():
		bots.append(MatchBot.new(db, m, seat, "normal"))
	var builds0 := m.state.map.cache_builds   # (the index, the id map ... are built on first use: the first tick; what counts is that nothing is built per tick afterwards)
	m.step({})
	builds0 = m.state.map.cache_builds
	var t0 := Time.get_ticks_usec()
	for n in TICKS:
		var commands: Dictionary = {}
		for b in bots:
			commands[b.seat_id] = b.command_for_tick(m)
		m.step(commands)
	return {"ms_per_tick": float(Time.get_ticks_usec() - t0) / 1000.0 / float(TICKS), "builds": m.state.map.cache_builds - builds0, "match": m}


func test_thousands_of_trees_build_no_cache_of_all_obstacles_per_tick_in_a_bot_match() -> void:
	var plain := _run(_db(false))
	var forest := _run(_db(true))
	var m: Match = forest["match"]
	assert_gt(m.state.map.obstacles.size(), 5000, "the synthetic map has thousands of trees")
	gut.p("perf: plain lanes_01 %.2f ms/tick, with %d trees %.2f ms/tick (3v3 bots, %d ticks)" % [float(plain["ms_per_tick"]), m.state.map.obstacles.size() - 40,
			float(forest["ms_per_tick"]), TICKS])
	assert_eq(int(forest["builds"]), 0, "no cache of all the obstacles is built per tick, with thousands of trees or without")   # (times are only printed: a loaded machine must not fail this)
	assert_eq(int(plain["builds"]), 0)


func test_a_hull_or_a_sight_line_sees_a_few_trees_out_of_thousands() -> void:
	var db := _db(true)
	var m := Match.new(db, MatchSeats.make_setup(db, "lanes_01", 3, ["germany", "allies"]), 5)
	var map := m.state.map
	assert_gt(map.obstacles.size(), 5000)
	var near := map.obstacles_near(Vector2(-3, 60), Vector2(3, 66))
	assert_gt(near.size(), 0)
	assert_lt(near.size(), WINDOW_MAX)
	assert_lt(map.sight_blockers_near(Vector2(-3, 60), Vector2(3, 66)).size(), WINDOW_MAX)
	assert_lt(map.sight_polys_along(Vector2(-30, 60), Vector2(30, 66)).size(), 200, "a 60 m sight line: its corridor, not the forest")
	# a tree break is cheap: ten trees, no version bump, none left in the window
	for ob in near.slice(0, 10):
		map.break_tree(ob)
	assert_eq(map.version, 0)
	assert_lt(map.obstacles_near(Vector2(-3, 60), Vector2(3, 66)).size(), near.size())


func test_driving_a_heavy_tank_through_a_forest_breaks_trees_without_slowing_the_sim_to_a_crawl() -> void:
	var db := EconomyTestUtil.snapshot_edited_db(func(files: Dictionary) -> void:
		files["rules/scenery.json"] = SimTestUtil.base_scenery()
		for tank_file: String in ["tanks/germany/tiger1.json"]:
			(files[tank_file]["mobility"] as Dictionary)["weight_t"] = 57.0
		var map: Dictionary = files["maps/lanes_01.json"]
		for ix in 60:
			for iz in 40:
				(map["obstacles"] as Array).append({"id": "t_%d_%d" % [ix, iz], "kind": "box", "height": "high", "height_m": 9.0, "look": "tree",
						"center": [-100.0 + 3.0 * float(ix), 40.0 + 3.0 * float(iz)], "size": [0.9, 0.9],
						"breakable": {"kind": "tree", "crush": "tree_large", "canopy_m": 3.0}}))
	var setup := MatchSetup.new()
	setup.map_id = "lanes_01"
	setup.start = "hq"
	setup.add_seat(0, "tiger1")
	setup.add_seat(1, "m4_75")
	var m := Match.new(db, setup, 1)
	SimTestUtil.place(m, 0, Vector2(-70, 30), 180.0)
	SimTestUtil.place(m, 1, Vector2(200, -100), 0.0)
	var t0 := Time.get_ticks_usec()
	var breaks := 0
	for i in 600:
		for e in m.step({0: TankCommand.make(1.0, 0.0, Vector2(-70, 160))}):
			if e.type == &"scenery_broken":
				breaks += 1
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0 / 600.0
	gut.p("perf: a Tiger through a 2400 tree lattice (3 m spacing): %d trees broken, %.1f m driven in 20 s, %.2f ms/tick" % [breaks, m.state.tanks[0].pos.y - 30.0, ms])
	assert_gt(breaks, 20, "it flattens its way through")
	assert_eq(m.state.map.version, 0, "no cache invalidation per tree")


# --- tree breaks are O(local): no cache of all the obstacles is built while a tank crushes trees --------------------------

## The converted lanes_03 of coder C (forests as trees), when a copy is at hand: tests/fixtures is not the place for 2 MB of map, so the check runs where the file is.
const REAL_MAPS: Array[String] = ["/tmp/opencode/lanes_03_trees_only.json", "/data/worktrees/pl-itc-map/out/lanes_03_trees_only.json"]


## A 3v3 match (bots on seats 1-5) in which seat 0, a 57 t tank, drives [param from] along heading [param heading_deg] at full throttle for [param ticks], a new run from the next lane every [param pass_ticks]; every tick it also asks
## `Vision.high_polys` (what the fog does). Returns `{breaks, builds_during, high_polys_left, ms_per_tick, match}`.
func _crush_run(db: DataDB, map_id: String, from: Vector2, heading_deg: float, ticks: int, pass_ticks: int = 400) -> Dictionary:
	var m := Match.new(db, MatchSeats.make_setup(db, map_id, 3, ["germany", "allies"]), 5)
	assert_eq(m.errors.size(), 0, str(m.errors))
	var bots: Array[MatchBot] = []
	for seat in range(1, m.state.tanks.size()):
		bots.append(MatchBot.new(db, m, seat, "normal"))
	var crusher := m.state.tanks[0]
	crusher.def.weight_t = 57.0
	SimTestUtil.place(m, 0, from, heading_deg)
	var map := m.state.map
	for i in 3:   # warm up: the index, the id map, the high lists are built once
		m.step({0: TankCommand.make(0.0, 0.0, from)})
		Vision.high_polys(m.state)
		map.high_obstacles()
	SimTestUtil.place(m, 0, from, heading_deg)
	var builds0 := map.cache_builds
	var polys0 := Vision.high_polys(m.state).size()
	var breaks := 0
	var t0 := Time.get_ticks_usec()
	for n in ticks:
		if n > 0 and n % pass_ticks == 0:   # a fresh run-up from the next lane every [param pass_ticks]
			SimTestUtil.place(m, 0, from + SimMath.right(deg_to_rad(heading_deg)) * 3.1 * float(n / pass_ticks), heading_deg)
		var commands: Dictionary = {0: TankCommand.make(1.0, 0.0, crusher.pos + SimMath.dir(crusher.heading) * 20.0)}
		for b in bots:
			commands[b.seat_id] = b.command_for_tick(m)
		for e in m.step(commands):
			if e.type == &"scenery_broken":
				breaks += 1
		Vision.high_polys(m.state)
	return {"breaks": breaks, "builds_during": map.cache_builds - builds0, "polys_before": polys0, "polys_after": Vision.high_polys(m.state).size(),
			"ms_per_tick": float(Time.get_ticks_usec() - t0) / 1000.0 / float(ticks), "match": m}


func test_crushing_fifty_trees_in_a_bot_match_builds_no_cache_of_all_obstacles() -> void:
	var db := EconomyTestUtil.snapshot_edited_db(func(files: Dictionary) -> void:
		files["rules/scenery.json"] = SimTestUtil.base_scenery()
		var map: Dictionary = files["maps/lanes_01.json"]
		var n := 0
		for ix in 60:   # a forest the size of lanes_03's blocks: 60 x 40 trees, 2.5 m apart (z 40 .. 137)
			for iz in 40:
				(map["obstacles"] as Array).append({"id": "t_%d_%d" % [ix, iz], "kind": "box", "height": "high", "height_m": 9.0, "look": "tree",
						"center": [-90.0 + 2.5 * float(ix), 40.0 + 2.5 * float(iz)], "size": [0.9, 0.9],
						"breakable": {"kind": "tree", "crush": "tree_large", "canopy_m": 3.5}}))
	var r := _crush_run(db, "lanes_01", Vector2(-60, 25), 180.0, 1200)
	gut.p("perf: %d trees crushed in 1200 ticks of a 3v3 bot match, %d cache builds, %.2f ms/tick" % [int(r["breaks"]), int(r["builds_during"]), float(r["ms_per_tick"])])
	assert_gte(int(r["breaks"]), 50, "the tank flattens fifty trees")
	assert_eq(int(r["builds_during"]), 0, "and not one list of all the obstacles was built for it")
	assert_eq(int(r["polys_before"]) - int(r["polys_after"]), int(r["breaks"]), "yet Vision.high_polys follows every break")
	assert_eq((r["match"] as Match).state.map.version, 0)


func test_crushing_fifty_trees_on_the_converted_lanes_03_builds_no_cache_of_all_obstacles() -> void:
	var path := ""
	for candidate in REAL_MAPS:
		if FileAccess.file_exists(candidate):
			path = candidate
			break
	if path == "":
		pending("no copy of lanes_03_trees_only.json at hand (/tmp/opencode or coder C's out/)")
		return
	var map_dict: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var db := EconomyTestUtil.edited_db(func(files: Dictionary) -> void:   # live data: the real tanks, weights and rules
		files["maps/lanes_03.json"] = map_dict)   # live data on purpose: the real crush rules and tanks
	var from := Vector2(360, -70)   # north into forest_corner_n_e (x 287 .. 447, z -227 .. -77): a block of ~770 trees
	var r := _crush_run(db, "lanes_03", from, 0.0, 2000, 250)
	gut.p("perf: converted lanes_03: %d trees crushed in 2000 ticks, %d cache builds, %.2f ms/tick" % [int(r["breaks"]), int(r["builds_during"]), float(r["ms_per_tick"])])
	assert_gte(int(r["breaks"]), 50)
	assert_eq(int(r["builds_during"]), 0)
	assert_eq(int(r["polys_before"]) - int(r["polys_after"]), int(r["breaks"]))

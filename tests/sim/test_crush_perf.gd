extends GutTest
## Performance guard of the spatial index (ADR 0070 "no hot path scans all trees"): a synthetic `lanes_01` with about 5000 trees in two forest lattices (the size of the real
## lanes_03 forests) plus a 3v3 bot match for a few hundred ticks, against the same match without the trees. The budget is loose (shared CI machines): the point is that thousands
## of trees cost a small multiple, not the 50x of a scan of every tree per tank per tick.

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
	var t0 := Time.get_ticks_usec()
	for n in TICKS:
		var commands: Dictionary = {}
		for b in bots:
			commands[b.seat_id] = b.command_for_tick(m)
		m.step(commands)
	return {"ms_per_tick": float(Time.get_ticks_usec() - t0) / 1000.0 / float(TICKS), "match": m}


func test_thousands_of_trees_cost_a_small_multiple_of_the_plain_map() -> void:
	var plain := _run(_db(false))
	var forest := _run(_db(true))
	var m: Match = forest["match"]
	assert_gt(m.state.map.obstacles.size(), 5000, "the synthetic map has thousands of trees")
	gut.p("perf: plain lanes_01 %.2f ms/tick, with %d trees %.2f ms/tick (3v3 bots, %d ticks)" % [float(plain["ms_per_tick"]), m.state.map.obstacles.size() - 40,
			float(forest["ms_per_tick"]), TICKS])
	assert_lt(float(forest["ms_per_tick"]), maxf(float(plain["ms_per_tick"]) * 5.0, 8.0), "no scan of the trees per tick")
	assert_lt(float(forest["ms_per_tick"]), 25.0, "absolute guard")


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
	assert_lt(ms, 10.0)
	assert_eq(m.state.map.version, 0, "no cache invalidation per tree")

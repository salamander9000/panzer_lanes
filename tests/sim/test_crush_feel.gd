extends GutTest
## How crushing feels (ADR 0070 follow-up), scripted on the LIVE data (live data on purpose: the real weights, speeds and crush classes are what is judged): a tank drives straight
## at full throttle from 30 m into a staggered, jittered lattice of large trees (`lanes_01` with its trees replaced; 100 m deep) and the speeds it keeps are checked: a Tiger and a Panther
## plough through at a slow but steady pace, a Pz IV is slowed clearly (and stops in a dense lattice), a Stuart cannot break a large tree and bounces.

const DEPTH_M := 100.0
const TICKS := 1800


func after_each() -> void:
	EconomyTestUtil.cleanup()


func _db(spacing: float, jitter: float) -> DataDB:
	return EconomyTestUtil.edited_db(func(files: Dictionary) -> void:
		var map: Dictionary = files["maps/lanes_01.json"]
		var keep: Array = []
		var ids: Dictionary = {}
		for o: Dictionary in map["objectives"]:
			ids[o["id"]] = true
		for o: Dictionary in map["obstacles"]:
			if ids.has(o["id"]):   # (the structures' hit boxes: far away at the bases)
				keep.append(o)
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		for iz in int(DEPTH_M / spacing) + 1:
			for ix in range(-int(40.0 / spacing), int(40.0 / spacing) + 1):
				keep.append({"id": "t_%d_%d" % [ix, iz], "kind": "box", "height": "high", "height_m": 9.0, "look": "tree", "heading_deg": 0,
						"center": [spacing * float(ix) + (spacing * 0.5 if iz % 2 == 1 else 0.0) + rng.randf_range(-jitter, jitter), -30.0 - spacing * float(iz) + rng.randf_range(-jitter, jitter)],
						"size": [0.9, 0.9], "breakable": {"kind": "tree", "crush": "tree_large", "canopy_m": 3.5}})
		map["obstacles"] = keep
		map.erase("ground"))


## Drives [param tank_id] from the origin north into the lattice; returns `{depth_m (into the forest), breaks, avg_mps (over the time in the forest), max_mps}`.
func _drive(db: DataDB, tank_id: String) -> Dictionary:
	var setup := MatchSetup.new()
	setup.map_id = "lanes_01"
	setup.start = "hq"
	setup.add_seat(0, tank_id)
	setup.add_seat(1, "m4_75" if tank_id != "m4_75" else "pz4h")
	var m := Match.new(db, setup, 1)
	SimTestUtil.place(m, 0, Vector2(0, 0), 0.0)
	SimTestUtil.place(m, 1, Vector2(280, 140), 0.0)
	var t := m.state.tanks[0]
	var breaks := 0
	var entered := -1
	var done := -1
	for tick in TICKS:
		for e in m.step({0: TankCommand.make(1.0, 0.0, t.pos + Vector2(0, -20))}):
			if e.type == &"scenery_broken":
				breaks += 1
		if entered < 0 and t.pos.y < -30.0:
			entered = tick
		if t.pos.y < -30.0 - DEPTH_M + 5.0:
			done = tick
			break
	var depth := -30.0 - t.pos.y
	var seconds := float((done if done >= 0 else TICKS) - maxi(entered, 0)) / 30.0
	return {"depth_m": depth, "breaks": breaks, "avg_mps": depth / maxf(seconds, 0.001), "max_mps": t.def.max_fwd_mps, "weight_t": t.def.weight_t}


func test_a_tiger_and_a_panther_plough_through_a_5_m_forest_at_a_steady_pace() -> void:
	var db := _db(5.0, 1.0)
	var tiger := _drive(db, "tiger1")
	var panther := _drive(db, "panther")
	gut.p("5 m lattice: Tiger %.1f m, %d trees, %.1f of %.1f m/s; Panther %.1f m, %d trees, %.1f of %.1f m/s" % [tiger["depth_m"], tiger["breaks"], tiger["avg_mps"],
			tiger["max_mps"], panther["depth_m"], panther["breaks"], panther["avg_mps"], panther["max_mps"]])
	for r: Dictionary in [tiger, panther]:
		assert_gte(float(r["depth_m"]), 90.0, "through the whole forest")
		assert_gt(int(r["breaks"]), 10)
		assert_gt(float(r["avg_mps"]), 4.0, "at a steady pace")
		assert_lt(float(r["avg_mps"]), float(r["max_mps"]), "but not at full speed")


func test_a_tiger_and_a_panther_also_get_through_a_dense_3_5_m_forest() -> void:
	var db := _db(3.5, 0.8)
	for tank_id in ["tiger1", "panther"]:
		var r := _drive(db, tank_id)
		gut.p("3.5 m lattice: %s %.1f m, %d trees, %.1f of %.1f m/s" % [tank_id, r["depth_m"], r["breaks"], r["avg_mps"], r["max_mps"]])
		assert_gte(float(r["depth_m"]), 30.0, tank_id)
		assert_gt(float(r["avg_mps"]), 3.0, tank_id)


func test_a_pz_iv_is_slowed_clearly_and_a_stuart_bounces() -> void:
	var db := _db(5.0, 1.0)
	var pz := _drive(db, "pz4h")
	var stuart := _drive(db, "stuart")
	var tiger := _drive(db, "tiger1")
	gut.p("5 m lattice: Pz IV %.1f m, %d trees, %.1f of %.1f m/s; Stuart %.1f m, %d trees" % [pz["depth_m"], pz["breaks"], pz["avg_mps"], pz["max_mps"], stuart["depth_m"], stuart["breaks"]])
	assert_lt(float(pz["avg_mps"]) / float(pz["max_mps"]), float(tiger["avg_mps"]) / float(tiger["max_mps"]) + 0.01, "a medium keeps a smaller share of its speed than a heavy")
	assert_lt(float(pz["avg_mps"]) / float(pz["max_mps"]), 0.85, "a Pz IV is slowed clearly")
	assert_eq(int(stuart["breaks"]), 0, "a Stuart (15 t) cannot break a large tree")
	assert_lt(float(stuart["depth_m"]), 5.0, "it stops at the first trunk")
	var dense := _drive(_db(3.5, 0.8), "pz4h")
	assert_lt(float(dense["depth_m"]), 40.0, "a Pz IV does not get through a dense forest: it needs a run-up for every tree")

extends GutTest
## The pure part of `tools/batch.sh duel` (tools/duel_batch.gd): determinism of the JSON lines, seat swapping, result
## consistency, percentiles and the summary. Uses the real data on duel_arena with short duels.

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray(), "res://data must validate")


func _opts(extra: Dictionary = {}) -> Dictionary:
	var o := {"a": "pz4h", "b": "m4_75", "seed": 7, "start": "headon", "level_a": "normal", "level_b": "normal",
		"max_s": 60, "swap": true}
	o.merge(extra, true)
	return o


func _lines(o: Dictionary, n: int) -> PackedStringArray:
	var out := PackedStringArray()
	for i in n:
		out.append(DuelBatch.line(DuelBatch.run_one(_db, o, i)))
	return out


func test_same_options_give_identical_lines() -> void:
	var first := _lines(_opts(), 3)
	var second := _lines(_opts(), 3)
	assert_eq(first, second, "two batches with the same options are byte-identical")
	assert_false(first[0].contains("wall") or first[0].contains("usec"), "no timing fields in the lines")


func test_run_seed_and_swap() -> void:
	var r0 := DuelBatch.run_one(_db, _opts(), 0)
	var r1 := DuelBatch.run_one(_db, _opts(), 1)
	assert_eq(r0["seed"], 7)
	assert_eq(r1["seed"], 8)
	assert_eq(r0["seat_of_a"], 0)
	assert_eq(r1["seat_of_a"], 1, "odd runs: tank a takes seat 1")
	var off := DuelBatch.run_one(_db, _opts({"swap": false}), 1)
	assert_eq(off["seat_of_a"], 0, "--swap off keeps a in seat 0")
	assert_eq(r0["tank_a"], "pz4h")
	assert_eq(r1["tank_a"], "pz4h", "metrics stay per tank, whatever the seat")


func test_result_is_consistent() -> void:
	for i in 2:
		var r := DuelBatch.run_one(_db, _opts(), i)
		for key: String in ["a", "b"]:
			var t: Dictionary = r[key]
			var res_sum := 0
			for k: String in t["results"]:
				res_sum += int(t["results"][k])
			assert_eq(res_sum, int(t["hits"]), "result shares add up to the hits")
			var by_sum := 0
			for k: String in t["hits_by"]:
				by_sum += int(t["hits_by"][k])
			assert_eq(by_sum, int(t["hits"]), "hits_by adds up to the hits")
			assert_true(int(t["hits"]) <= int(t["shots"]))
			if int(t["hits"]) > 0:
				var mean_range := float(t["hit_range_sum"]) / float(t["hits"])
				assert_true(mean_range > 5.0 and mean_range < 250.0, "mean hit range %.1f m is a real distance" % mean_range)
			assert_true(t["stuck_at"] is Array)
			assert_eq((t["stuck_at"] as Array).size(), int(t["stuck"]), "one position per stuck event")
		assert_eq(r["end_reason"], "kill", "pz4h vs m4_75 end in a kill within 60 s")
		assert_true(r["winner"] == "a" or r["winner"] == "b")
		var loser: String = "b" if r["winner"] == "a" else "a"
		assert_eq(r[loser]["hp_left"], 0)
		assert_gt(r[r["winner"]]["hp_left"], 0)
		assert_eq(r[r["winner"]]["kills"], 1)
		assert_true(r["ttk_s"] != null and float(r["ttk_s"]) > 0.0)


func test_sight_metrics_first_sight_shot_distance_and_no_blind_shots() -> void:
	for start: String in ["headon", "flank"]:
		var r := DuelBatch.run_one(_db, _opts({"start": start}), 0)
		assert_true(r["first_sight_s"] != null, "%s: the tanks see each other at some point" % start)
		for key: String in ["a", "b"]:
			var t: Dictionary = r[key]
			assert_eq(int(t["shots_unseen"]), 0, "%s: a bot never fires at a tank it cannot see" % start)
			if int(t["shots"]) > 0:
				var mean := float(t["shot_dist_sum"]) / float(t["shots"])
				assert_true(mean > 5.0 and mean < 125.0, "mean shot distance %.1f m" % mean)
	var head := DuelBatch.run_one(_db, _opts({"start": "headon"}), 0)
	assert_gt(float(head["first_sight_s"]), 0.5, "120 m apart at the start: out of sight for a while (ADR 0016)")
	assert_lt(float(head["first_sight_s"]), 20.0, "but the bots search for each other and meet")
	var line := DuelBatch.line(head)
	for old_key in ["seat_of_a", "ttk_s", "hit_range_sum", "behaviour"]:
		assert_true(line.contains(old_key), "old field %s is still there" % old_key)


func test_timeout_is_a_draw_without_ttk() -> void:
	var r := DuelBatch.run_one(_db, _opts({"max_s": 1}), 0)
	assert_eq(r["end_reason"], "timeout")
	assert_eq(r["winner"], "draw")
	assert_null(r["ttk_s"])
	assert_gt(int(r["a"]["hp_left"]), 0)


func test_random_start_records_the_actual_scenario() -> void:
	var r := DuelBatch.run_one(_db, _opts({"start": "random", "max_s": 2}), 0)
	assert_true(r["start"] == "headon" or r["start"] == "flank")
	var again := DuelBatch.run_one(_db, _opts({"start": "random", "max_s": 2}), 0)
	assert_eq(again["start"], r["start"], "same seed, same scenario")


func test_check_reports_bad_options() -> void:
	assert_eq(DuelBatch.check(_db, _opts()), PackedStringArray())
	assert_false(DuelBatch.check(_db, _opts({"a": "no_such_tank"})).is_empty())
	assert_false(DuelBatch.check(_db, _opts({"level_b": "godlike"})).is_empty())
	assert_eq(DuelBatch.check(_db, _opts({"start": "random"})), PackedStringArray())


func test_percentile() -> void:
	var v: Array[float] = [10.0, 20.0, 30.0, 40.0, 50.0]
	assert_almost_eq(DuelBatch.percentile(v, 0.5), 30.0, 0.0001)
	assert_almost_eq(DuelBatch.percentile(v, 0.25), 20.0, 0.0001)
	assert_almost_eq(DuelBatch.percentile(v, 0.0), 10.0, 0.0001)
	assert_almost_eq(DuelBatch.percentile(v, 1.0), 50.0, 0.0001)
	assert_almost_eq(DuelBatch.percentile([10.0, 20.0] as Array[float], 0.5), 15.0, 0.0001)
	assert_eq(DuelBatch.percentile([] as Array[float], 0.5), 0.0, "empty gives 0")


func test_summary_counts_and_timeouts() -> void:
	var runs: Array[Dictionary] = []
	for i in 2:
		runs.append(DuelBatch.run_one(_db, _opts(), i))
	runs.append(DuelBatch.run_one(_db, _opts({"max_s": 1}), 2))
	var text := "\n".join(DuelBatch.summary(runs))
	assert_true(text.contains("3 runs"), text)
	assert_true(text.contains("timeout 1"), text)
	assert_true(text.contains("TTK s (2 kills)"), text)
	assert_true(text.contains("pz4h"), text)
	assert_true(text.contains("mean hit range"), text)
	assert_eq(DuelBatch.summary([] as Array[Dictionary]).size(), 0)


func test_hull_down_metrics_are_in_the_lines_and_the_summary() -> void:
	var r := DuelBatch.run_one(_db, _opts(), 0)
	for who: String in ["a", "b"]:
		var t: Dictionary = r[who]
		for key: String in ["shots_hd", "hits_hd", "hits_hd_turret", "low_cover_hd", "over_hd", "hull_down_share"]:
			assert_true(t.has(key), "%s.%s" % [who, key])
		assert_false(t.has("hull_down_ticks"), "the raw tick counters are folded into the share")
		assert_true(float(t["hull_down_share"]) >= 0.0 and float(t["hull_down_share"]) <= 1.0)
		assert_lte(int(t["hits_hd"]), int(t["shots_hd"]), "hull-down hits cannot exceed hull-down shots")
		assert_lte(int(t["hits_hd_turret"]), int(t["hits_hd"]))
	var text := "\n".join(DuelBatch.summary([r] as Array[Dictionary]))
	assert_true(text.contains("vs hull-down targets"), text)
	assert_true(text.contains("own time hull-down"), text)


func test_hull_down_tally_counts_flagged_shots_hits_and_expiries() -> void:
	var acc: Array[Dictionary] = [DuelBatch._new_acc(), DuelBatch._new_acc()]
	var dead: Array[bool] = [false, false]
	var sees: Array[bool] = [true, true]
	DuelBatch._tally(SimEvent.new(1, &"shot_fired", {"tank": 0, "hull_down": true, "aim_target": 1}), acc, dead, sees, 50.0)
	DuelBatch._tally(SimEvent.new(1, &"shot_fired", {"tank": 0, "hull_down": false, "aim_target": 1}), acc, dead, sees, 50.0)
	DuelBatch._tally(SimEvent.new(2, &"shell_hit", {"owner": 0, "target": 1, "part": "turret", "face": "front", "impact_deg": 5.0,
		"result": "pen", "damage": 100, "distance": 50.0, "over": 0, "hull_down": true}), acc, dead, sees, 50.0)
	DuelBatch._tally(SimEvent.new(2, &"shell_expired", {"owner": 0, "reason": "low_cover", "over": 0, "hull_down": true}),
			acc, dead, sees, 50.0)
	DuelBatch._tally(SimEvent.new(2, &"shell_expired", {"owner": 0, "reason": "range", "over": 1, "hull_down": true}),
			acc, dead, sees, 50.0)
	assert_eq(acc[0]["shots"], 2)
	assert_eq(acc[0]["shots_hd"], 1)
	assert_eq(acc[0]["hits_hd"], 1)
	assert_eq(acc[0]["hits_hd_turret"], 1)
	assert_eq(acc[0]["low_cover_hd"], 1)
	assert_eq(acc[0]["over_hd"], 1)
	assert_eq(acc[1]["shots_hd"], 0)


# --- loadouts, pen multiplier, spread knobs, ADR 0020 metrics ----------------------------------------------------------

func test_loadouts_are_applied_checked_and_recorded() -> void:
	var o := _opts({"a": "pz4g", "loadout_a": {"configuration": "long_75", "gun": "kwk40_l48"}})
	assert_eq(DuelBatch.check(_db, o), PackedStringArray())
	var r := DuelBatch.run_one(_db, o, 0)
	assert_eq(r["loadout_a"]["gun"], "kwk40_l48")
	assert_eq(r["loadout_a"]["configuration"], "long_75")
	assert_eq(r["loadout_b"]["configuration"], "gun_75", "no loadout: the stock configuration, written out")
	assert_eq(r["loadout_b"]["gun"], "m3_75", "no loadout: the stock gun, written out")
	var stock := DuelBatch.run_one(_db, _opts({"a": "pz4g"}), 0)
	assert_eq(stock["loadout_a"]["gun"], "kwk37_l24", "B044: pz4g without a loadout has the L/24")
	assert_eq(stock["loadout_a"]["configuration"], "short_75")
	var swapped := DuelBatch.run_one(_db, o, 1)
	assert_eq(swapped["loadout_a"]["gun"], "kwk40_l48", "tank a keeps its loadout when seated second")
	assert_ne(DuelBatch.line(r), DuelBatch.line(stock))
	var bad := DuelBatch.check(_db, _opts({"a": "pz4g", "loadout_a": {"gun": "m3_75"}}))
	assert_false(bad.is_empty(), "a gun that is not in the configuration's guns is a usage error")
	assert_true(bad[0].contains("m3_75") and bad[0].contains("guns of configuration 'short_75'"), bad[0])
	var no_gun := DuelBatch.check(_db, _opts({"a": "pz4g", "loadout_a": {"gun": "kwk40_l48"}}))
	assert_false(no_gun.is_empty(), "the L/48 belongs to long_75, the default configuration is short_75")
	var planned := DuelBatch.check(_db, _opts({"a": "pz4g", "loadout_a": {"configuration": "engineer"}}))
	assert_true(planned[0].contains("planned"), planned[0])
	var other := DuelBatch.run_one(_db, _opts({"a": "pz4g", "loadout_a": {"configuration": "howitzer_105"}}), 0)
	assert_eq(other["loadout_a"], {"configuration": "howitzer_105", "gun": "kwk_105_pz4", "kit": "", "engine": ""})


func test_pen_mult_b_and_the_spread_knobs_change_the_runs_and_stay_deterministic() -> void:
	var base := _lines(_opts(), 2)
	var weak := _lines(_opts({"pen_mult_b": 0.5}), 2)
	assert_ne(base, weak, "scaling b's penetration changes the duel")
	assert_eq(weak, _lines(_opts({"pen_mult_b": 0.5}), 2), "and is deterministic")
	var spread := _lines(_opts({"pen_spread": 0.2, "damage_spread": 0.2}), 2)
	assert_ne(base, spread)
	assert_eq(spread, _lines(_opts({"pen_spread": 0.2, "damage_spread": 0.2}), 2))
	var zero := DuelBatch.run_one(_db, _opts({"pen_spread": 0.0, "damage_spread": 0.0}), 0)
	assert_eq(zero["pen_spread"], 0.0, "the override is recorded")
	zero.erase("pen_spread")
	zero.erase("damage_spread")
	assert_eq(DuelBatch.line(zero), base[0], "0 = the rule's own value 0: the same duel")
	var r := DuelBatch.run_one(_db, _opts({"pen_mult_b": 0.5}), 0)
	assert_eq(r["pen_mult_b"], 0.5)


func test_adr_0020_metrics_are_in_the_lines_and_the_summary() -> void:
	var r := DuelBatch.run_one(_db, _opts({"a": "pz4g"}), 0)
	for key: String in ["a", "b"]:
		for k: String in ["roof_hits", "over_obstacle_hits", "ground_misses"]:
			assert_true((r[key] as Dictionary).has(k), "%s.%s" % [key, k])
	var text := "\n".join(DuelBatch.summary([r]))
	assert_true(text.contains("roof hits"), text)
	assert_true(text.contains("ground misses"), text)
	assert_true(text.contains("loadouts:"), text)


func test_tally_counts_roof_over_obstacle_and_ground() -> void:
	var acc: Array[Dictionary] = [DuelBatch._new_acc(), DuelBatch._new_acc()]
	var dead: Array[bool] = [false, false]
	var sees: Array[bool] = [true, true]
	var hit := {"owner": 0, "damage": 10, "distance": 30.0, "result": "pen", "part": "hull", "face": "roof", "impact_deg": 30.0,
		"over": 0, "over_obstacle": true, "hull_down": false}
	DuelBatch._tally(SimEvent.new(1, &"shell_hit", hit), acc, dead, sees, 50.0)
	DuelBatch._tally(SimEvent.new(2, &"shell_expired", {"owner": 0, "reason": "ground", "over": 0, "hull_down": false}), acc, dead, sees, 50.0)
	assert_eq(acc[0]["roof_hits"], 1)
	assert_eq(acc[0]["over_obstacle_hits"], 1)
	assert_eq(acc[0]["ground_misses"], 1)
	assert_eq(acc[1]["roof_hits"], 0)


func test_batch_option_parsing() -> void:
	var batch: GDScript = load("res://tools/batch.gd")
	assert_eq(batch.parse_loadout("gun=kwk40_l48,kit=pz4_schuerzen"), {"gun": "kwk40_l48", "kit": "pz4_schuerzen"})
	assert_eq(batch.parse_loadout(""), {})
	assert_eq(batch._loadout_error("gun=a,engine=b"), "")
	assert_eq(batch._loadout_error("configuration=long_75,gun=kwk40_l48"), "")
	assert_eq(batch.parse_loadout("configuration=long_75,gun=kwk40_l48"), {"configuration": "long_75", "gun": "kwk40_l48"})
	assert_ne(batch._loadout_error("gun"), "")
	assert_ne(batch._loadout_error("turbo=1"), "")
	assert_ne(batch._loadout_error("gun=a,gun=b"), "")

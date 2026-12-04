extends GutTest
## The pure part of `tools/batch.sh duel` (tools/duel_batch.gd): determinism of the JSON lines, seat swapping, result
## consistency, percentiles and the summary. Uses the real data on duel_arena with short duels.

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray(), "res://data must validate")


func _opts(extra: Dictionary = {}) -> Dictionary:
	var o := {"a": "pz4h", "b": "m4_75", "seed": 7, "start": "headon", "level_a": "normal", "level_b": "normal",
		"max_s": 150, "swap": true}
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
		assert_eq(r["end_reason"], "kill", "pz4h vs m4_75 end in a kill within 150 s")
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


func test_hull_down_metrics_are_gone_from_the_lines_and_the_summary() -> void:
	# ADR 0032: no hull-down stats, no low-cover count (low walls do not touch shells)
	var r := DuelBatch.run_one(_db, _opts(), 0)
	for who: String in ["a", "b"]:
		var t: Dictionary = r[who]
		for key: String in ["shots_hd", "hits_hd", "hits_hd_turret", "low_cover_hd", "over_hd", "hull_down_share", "hull_down_ticks",
				"low_cover", "alive_ticks"]:
			assert_false(t.has(key), "%s.%s" % [who, key])
	var text := "\n".join(DuelBatch.summary([r] as Array[Dictionary]))
	assert_false(text.contains("hull-down"), text)
	assert_false(text.contains("low-cover"), text)
	assert_true(text.contains("behaviour:"), "the behaviour shares stay")


func test_tally_ignores_old_hull_down_fields() -> void:
	var acc: Array[Dictionary] = [DuelBatch._new_acc(), DuelBatch._new_acc()]
	var dead: Array[bool] = [false, false]
	var sees: Array[bool] = [true, true]
	DuelBatch._tally(SimEvent.new(1, &"shot_fired", {"tank": 0, "aim_target": 1}), acc, dead, sees, 50.0)
	DuelBatch._tally(SimEvent.new(2, &"shell_hit", {"owner": 0, "target": 1, "part": "hull", "face": "front", "impact_deg": 5.0,
		"result": "pen", "damage": 100, "distance": 50.0, "over": 0}), acc, dead, sees, 50.0)
	DuelBatch._tally(SimEvent.new(2, &"shell_expired", {"owner": 0, "reason": "range", "over": 1}), acc, dead, sees, 50.0)
	assert_eq(acc[0]["shots"], 1)
	assert_eq(acc[0]["hits"], 1)
	assert_eq(acc[0]["over"], 1)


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
	assert_eq(other["loadout_a"], {"configuration": "howitzer_105", "gun": "kwk_105_pz4", "hull": "", "ammo": ""})


func test_pen_mult_b_and_the_spread_knobs_change_the_runs_and_stay_deterministic() -> void:
	# the data default pen spread is on (rules/armour.json pen_spread_frac 0.10); the comparisons below switch it off explicitly
	var off := {"pen_spread": 0.0, "damage_spread": 0.0}
	var base := _lines(_opts(off), 2)
	var weak := _lines(_opts({"pen_mult_b": 0.5}).merged(off), 2)
	assert_ne(base, weak, "scaling b's penetration changes the duel")
	assert_eq(weak, _lines(_opts({"pen_mult_b": 0.5}).merged(off), 2), "and is deterministic")
	var spread := _lines(_opts({"pen_spread": 0.2, "damage_spread": 0.2}), 2)
	assert_ne(base, spread)
	assert_eq(spread, _lines(_opts({"pen_spread": 0.2, "damage_spread": 0.2}), 2))
	var zero := DuelBatch.run_one(_db, _opts(off), 0)
	assert_eq(zero["pen_spread"], 0.0, "the override is recorded")
	zero.erase("pen_spread")
	zero.erase("damage_spread")
	var data_default := DuelBatch.run_one(_db, _opts(), 0)
	assert_false(data_default.has("pen_spread"), "no override: nothing recorded")
	assert_ne(DuelBatch.line(data_default), DuelBatch.line(zero), "the rule's own pen_spread_frac (0.10) is on without an override")
	var r := DuelBatch.run_one(_db, _opts({"pen_mult_b": 0.5}), 0)
	assert_eq(r["pen_mult_b"], 0.5)


func test_damage_by_result_adds_up_and_is_in_the_summary() -> void:
	var runs: Array[Dictionary] = []
	for i in 2:
		runs.append(DuelBatch.run_one(_db, _opts({"pen_spread": 0.0, "damage_spread": 0.0}), i))
	for r in runs:
		for key: String in ["a", "b"]:
			var t: Dictionary = r[key]
			var by: Dictionary = t["damage_by_result"]
			var sum := 0
			for k: String in by:
				sum += int(by[k])
				if int(t["results"][k]) == 0:
					assert_eq(int(by[k]), 0, "no hits of a result, no damage of it")
			assert_eq(sum, int(t["damage_dealt"]), "damage by result adds up to the damage dealt")
	var text := "\n".join(DuelBatch.summary(runs))
	assert_true(text.contains("mean damage per hit by result: pen "), text)
	var line_a := DuelBatch.line(runs[0])
	assert_eq(line_a, DuelBatch.line(DuelBatch.run_one(_db, _opts({"pen_spread": 0.0, "damage_spread": 0.0}), 0)),
			"deterministic")
	assert_true(line_a.contains("\"damage_by_result\""))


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
		"over": 0, "over_obstacle": true}
	DuelBatch._tally(SimEvent.new(1, &"shell_hit", hit), acc, dead, sees, 50.0)
	DuelBatch._tally(SimEvent.new(2, &"shell_expired", {"owner": 0, "reason": "ground", "over": 0}), acc, dead, sees, 50.0)
	assert_eq(acc[0]["roof_hits"], 1)
	assert_eq(acc[0]["over_obstacle_hits"], 1)
	assert_eq(acc[0]["ground_misses"], 1)
	assert_eq(acc[1]["roof_hits"], 0)


## B278: a `splash_hit` counts in damage_dealt and in its own splash_hits / splash_damage; hits, results, faces and the impact sums stay
## direct hits only. The keys are always there (0 without splash) and the summary line appears only with splash.
func test_tally_counts_splash_separately_from_direct_hits() -> void:
	var acc: Array[Dictionary] = [DuelBatch._new_acc(), DuelBatch._new_acc()]
	var dead: Array[bool] = [false, false]
	var sees: Array[bool] = [true, true]
	assert_eq([acc[0]["splash_hits"], acc[0]["splash_damage"]], [0, 0], "zero without splash")
	DuelBatch._tally(SimEvent.new(1, &"shell_hit", {"owner": 0, "target": 1, "part": "hull", "face": "front", "impact_deg": 5.0,
		"result": "pen", "damage": 100, "distance": 50.0, "over": 0}), acc, dead, sees, 50.0)
	var splash := {"owner": 0, "target": 1, "unit": -1, "target_kind": "tank", "part": "hull", "face": "roof", "distance": 3.0,
		"result": "pen", "damage": 30, "hp": 500}
	DuelBatch._tally(SimEvent.new(2, &"splash_hit", splash), acc, dead, sees, 50.0)
	DuelBatch._tally(SimEvent.new(3, &"splash_hit", splash), acc, dead, sees, 50.0)
	assert_eq(acc[0]["hits"], 1, "splash is not a direct hit")
	assert_eq(acc[0]["splash_hits"], 2)
	assert_eq(acc[0]["splash_damage"], 60)
	assert_eq(acc[0]["damage_dealt"], 160, "direct 100 + splash 60")
	assert_eq(acc[0]["results"]["pen"], 1, "results stay direct")
	assert_eq(acc[0]["damage_by_result"]["pen"], 100, "damage by result stays direct")
	assert_eq(acc[0]["roof_hits"], 0, "the roof face of a splash is not a roof hit")
	assert_eq(acc[0]["hits_by"].size(), 1, "hits_by stays direct")
	assert_eq(acc[1]["splash_hits"], 0)
	var run := DuelBatch.run_one(_db, _opts(), 0)   # a real run line with this tally in place of seat a's numbers
	run["a"]["splash_hits"] = acc[0]["splash_hits"]
	run["a"]["splash_damage"] = acc[0]["splash_damage"]
	var text := "\n".join(DuelBatch.summary([run] as Array[Dictionary]))
	assert_true(text.contains("splash hits 2, splash damage 60"), text)


func test_run_line_has_zero_splash_keys_and_no_splash_summary_line() -> void:
	var r := DuelBatch.run_one(_db, _opts(), 0)
	for who: String in ["a", "b"]:
		assert_eq([r[who]["splash_hits"], r[who]["splash_damage"]], [0, 0], who)
	assert_false("\n".join(DuelBatch.summary([r] as Array[Dictionary])).contains("splash"), "an older batch's text is unchanged")


func test_batch_option_parsing() -> void:
	var batch: GDScript = load("res://tools/batch.gd")
	assert_eq(batch.parse_loadout("gun=kwk40_l48,hull=hull_2"), {"gun": "kwk40_l48", "hull": "hull_2"})
	assert_eq(batch.parse_loadout(""), {})
	assert_eq(batch._loadout_error("gun=a,hull=b,ammo=c"), "")
	for key: String in ["kit", "engine"]:
		var err: String = batch._loadout_error("gun=a,%s=b" % key)
		assert_true(err.contains("key '%s' is retired" % key) and err.contains("ADR 0050"), err)
	assert_eq(batch._loadout_error("configuration=long_75,gun=kwk40_l48"), "")
	assert_eq(batch.parse_loadout("configuration=long_75,gun=kwk40_l48"), {"configuration": "long_75", "gun": "kwk40_l48"})
	assert_ne(batch._loadout_error("gun"), "")
	assert_ne(batch._loadout_error("turbo=1"), "")
	assert_ne(batch._loadout_error("gun=a,gun=b"), "")


# --- ability and crew options (roadmap 2.4) ----------------------------------------------------------------------------

func test_option_parsing_of_abilities_and_crew() -> void:
	var batch: GDScript = load("res://tools/batch.gd")
	var ok: Dictionary = batch.parse(PackedStringArray(["duel", "--a", "pz4g", "--b", "m4_75", "--abilities", "on",
		"--crew-level", "5", "--crew-xp", "off"]))
	assert_false(ok.has("error"), str(ok))
	var o: Dictionary = batch.duel_options(ok["opts"])
	assert_eq(o["abilities"], true)
	assert_eq(o["crew_level"], 5)
	assert_eq(o["crew_xp"], false)
	var plain: Dictionary = batch.duel_options(batch.parse(PackedStringArray(["duel", "--a", "pz4g", "--b", "m4_75"]))["opts"])
	assert_false(plain.has("abilities") or plain.has("crew_level") or plain.has("crew_xp"), "not given: not set (the old output)")
	for bad in [["--abilities", "maybe"], ["--crew-level", "0"], ["--crew-level", "x"], ["--crew-xp", "1"]]:
		var args := PackedStringArray(["duel", "--a", "pz4g", "--b", "m4_75"])
		args.append_array(PackedStringArray(bad))
		assert_true(batch.parse(args).has("error"), "rejects %s" % str(bad))
	assert_eq(DuelBatch.check(_db, _opts({"crew_level": 10})), PackedStringArray())
	assert_false(DuelBatch.check(_db, _opts({"crew_level": 11})).is_empty(), "above the max crew level")


func test_options_off_leave_the_lines_untouched_and_on_add_the_metrics() -> void:
	var plain := DuelBatch.run_one(_db, _opts(), 0)
	for key in ["abilities", "crew_level_opt", "crew_xp"]:
		assert_false(plain.has(key), key)
	assert_false(plain["a"].has("ability_uses"))
	assert_false("\n".join(DuelBatch.summary([plain] as Array[Dictionary])).contains("ability uses"))
	var on := DuelBatch.run_one(_db, _opts({"abilities": true, "crew_level": 5}), 0)
	assert_eq(on["abilities"], true)
	assert_eq(on["crew_level_opt"], 5)
	for who: String in ["a", "b"]:
		for key in ["ability_uses", "ability_refused", "blinds_applied", "level_ups", "picks", "crew_level", "crew_ranks"]:
			assert_true(on[who].has(key), "%s.%s" % [who, key])
		assert_eq(on[who]["crew_level"], 5)
		var spent := 0
		for skill: String in on[who]["crew_ranks"]:
			spent += int(on[who]["crew_ranks"][skill])
		assert_eq(spent, 4, "level 5 = 4 picks")
		assert_eq(on[who]["ability_refused"], 0, "the bots check before they ask")
	var text := "\n".join(DuelBatch.summary([on] as Array[Dictionary]))
	assert_true(text.contains("abilities on, crew level 5, crew xp off"), text)
	assert_true(text.contains("ability uses:"), text)
	var off := DuelBatch.run_one(_db, _opts({"abilities": false}), 0)
	assert_eq(off["a"]["ability_uses"], {}, "abilities off: the bots use none")


func test_abilities_and_crew_batch_is_deterministic() -> void:
	var o := _opts({"abilities": true, "crew_level": 5, "max_s": 40})
	var first := _lines(o, 3)
	assert_eq(first, _lines(o, 3), "same options, same lines")
	assert_ne(first, _lines(_opts({"max_s": 40}), 3), "the options change the duels")


func test_tally_counts_ability_blind_and_crew_events() -> void:
	var acc: Array[Dictionary] = [DuelBatch._new_acc(true), DuelBatch._new_acc(true)]
	var dead: Array[bool] = [false, false]
	var sees: Array[bool] = [true, true]
	DuelBatch._tally(SimEvent.new(1, &"ability_used", {"tank": 0, "slot": "Q", "ability": "sprint", "target": [0, 0]}), acc, dead, sees, 50.0)
	DuelBatch._tally(SimEvent.new(2, &"ability_used", {"tank": 0, "slot": "Q", "ability": "sprint", "target": [0, 0]}), acc, dead, sees, 50.0)
	DuelBatch._tally(SimEvent.new(2, &"ability_used", {"tank": 1, "slot": "E", "ability": "hvap", "target": [0, 0]}), acc, dead, sees, 50.0)
	DuelBatch._tally(SimEvent.new(3, &"ability_refused", {"tank": 1, "slot": "E", "ability": "hvap", "reason": "cooldown"}), acc, dead, sees, 50.0)
	DuelBatch._tally(SimEvent.new(4, &"status_applied", {"tank": 1, "status": "blinded", "source": 0, "end_tick": 99}), acc, dead, sees, 50.0)
	DuelBatch._tally(SimEvent.new(4, &"status_applied", {"tank": 1, "status": "sprint", "source": 1, "end_tick": 99}), acc, dead, sees, 50.0)
	DuelBatch._tally(SimEvent.new(5, &"crew_level_up", {"tank": 0, "level": 2, "offers": []}), acc, dead, sees, 50.0)
	DuelBatch._tally(SimEvent.new(5, &"crew_skill_picked", {"tank": 0, "skill": "fast_loader", "rank": 1, "timeout": false}), acc, dead, sees, 50.0)
	assert_eq(acc[0]["ability_uses"], {"sprint": 2})
	assert_eq(acc[1]["ability_uses"], {"hvap": 1})
	assert_eq(acc[1]["ability_refused"], 1)
	assert_eq(acc[0]["blinds_applied"], 1, "counted for the tank that caused it")
	assert_eq(acc[1]["blinds_applied"], 0)
	assert_eq(acc[0]["level_ups"], 1)
	assert_eq(acc[0]["picks"], 1)
	var plain: Array[Dictionary] = [DuelBatch._new_acc(), DuelBatch._new_acc()]
	DuelBatch._tally(SimEvent.new(1, &"ability_used", {"tank": 0, "slot": "Q", "ability": "sprint", "target": [0, 0]}), plain, dead, sees, 50.0)
	assert_false(plain[0].has("ability_uses"), "no extras requested: no keys")


# --- sandbox bots (roadmap 2.6): new metrics, --map / --start NAME ---------------------------------------------------------

func test_lines_carry_the_sandbox_bot_metrics_and_the_summary_prints_them() -> void:
	var r := DuelBatch.run_one(_db, _opts({"max_s": 30}), 0)
	for who: String in ["a", "b"]:
		for key in ["cover_entries", "arc_shots_over_cover", "stuck", "roof_hits", "over_obstacle_hits"]:
			assert_true(r[who].has(key), "%s.%s" % [who, key])
		for b in ["push", "engage", "cover"]:
			assert_true((r[who]["behaviour"] as Dictionary).has(b), "behaviour share %s" % b)
		assert_false((r[who]["behaviour"] as Dictionary).has("hull_down"), "no hull_down behaviour share")
	var text := "\n".join(DuelBatch.summary([r] as Array[Dictionary]))
	assert_true(text.contains("cover entries on reload"), text)
	assert_false(text.contains("hull_down"), "the behaviour line has no hull_down")
	assert_false(r.has("map"), "no --map given: the line is the old one")


func test_map_and_start_options_parse_and_reach_the_batch() -> void:
	var batch: GDScript = load("res://tools/batch.gd")
	var ok: Dictionary = batch.parse(PackedStringArray(["duel", "--a", "pz4g", "--b", "m4_75", "--map", "front_01", "--start", "bridge_duel"]))
	assert_false(ok.has("error"), str(ok))
	var o: Dictionary = batch.duel_options(ok["opts"])
	assert_eq(o["map"], "front_01")
	assert_eq(o["start"], "bridge_duel")
	var plain: Dictionary = batch.duel_options(batch.parse(PackedStringArray(["duel", "--a", "pz4g", "--b", "m4_75"]))["opts"])
	assert_false(plain.has("map"), "not given: not set")
	assert_eq(DuelBatch.check(_db, _opts({"map": "front_01", "start": "bridge_duel"})), PackedStringArray())
	assert_false(DuelBatch.check(_db, _opts({"map": "front_01", "start": "headon"})).is_empty(), "headon is not a start of front_01")
	assert_false(DuelBatch.check(_db, _opts({"map": "no_such_map"})).is_empty())
	assert_eq(DuelBatch.check(_db, _opts({"map": "lanes_01", "start": "random"})), PackedStringArray())


func test_bots_run_the_big_maps_from_their_duel_starts_without_getting_stuck_for_good() -> void:
	for pair: Array in [["front_01", "bridge_duel"], ["lanes_01", "mid_duel"]]:
		var o := _opts({"map": pair[0], "start": pair[1], "max_s": 25, "a": "pz4g", "b": "m4_75"})
		var first := _lines(o, 2)
		assert_eq(first, _lines(o, 2), "%s: deterministic" % pair[0])
		var r := DuelBatch.run_one(_db, o, 0)
		assert_eq(r["start"], pair[1])
		assert_eq(r["map"], pair[0])
		assert_lt(int(r["a"]["stuck"]) + int(r["b"]["stuck"]), 4, "%s: few stuck events" % pair[0])
		assert_gt(int(r["a"]["shots"]) + int(r["b"]["shots"]), 0, "%s: they fight" % pair[0])

extends GutTest
## Duel batch: start jitter (`--jitter`), mirrored pairs (`--pairs`), result by face and ricochet cause, the seat-bias / pair summary
## (tools/duel_batch.gd, tools/batch.gd) and the sim hook behind it (`MatchSetup.start_jitter_*`, `Match.jitter_starts`).

var _db: DataDB
var _batch: GDScript


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray(), "res://data must validate")
	_batch = load("res://tools/batch.gd")


func _opts(extra: Dictionary = {}) -> Dictionary:
	var o := {"a": "pz4h", "b": "m4_75", "seed": 7, "start": "headon", "level_a": "normal", "level_b": "normal",
		"max_s": 20, "swap": true}
	o.merge(extra, true)
	return o


func _setup(jitter_m: float, jitter_deg: float, jitter_seed: int, start: String = "headon", map: String = "duel_arena") -> MatchSetup:
	var s := MatchSetup.new()
	s.map_id = map
	s.start = start
	s.add_seat(0, "pz4h")
	s.add_seat(1, "m4_75")
	s.start_jitter_m = jitter_m
	s.start_jitter_deg = jitter_deg
	s.start_jitter_seed = jitter_seed
	return s


func _starts(m: Match) -> Array:
	var out: Array = []
	for t in m.state.tanks:
		out.append([t.pos, t.heading])
	return out


# --- the sim hook -------------------------------------------------------------------------------------------------------

func test_jitter_off_changes_nothing_and_draws_nothing() -> void:
	var plain := Match.new(_db, _setup(0.0, 0.0, 0), 5, false)
	var seeded := Match.new(_db, _setup(0.0, 0.0, 12345), 5, false)   # a seed alone does nothing
	var base: Array = plain.state.map.starts["headon"]
	assert_eq(plain.state.tanks[0].pos, base[0]["pos"], "no jitter: the map's own start place")
	assert_eq(plain.state.tanks[1].heading, base[1]["heading"])
	assert_eq(_starts(seeded), _starts(plain))
	for i in 30:
		plain.step({})
		seeded.step({})
	assert_eq(seeded.state_hash(), plain.state_hash(), "the hash after 30 ticks is the same with and without the (zero) jitter fields")


func test_jitter_does_not_touch_the_match_rng() -> void:
	var off := Match.new(_db, _setup(0.0, 0.0, 0), 5, false)
	var on := Match.new(_db, _setup(8.0, 20.0, 99), 5, false)
	assert_eq(on.state.rng.state, off.state.rng.state, "the jitter draws from its own generator, the match rng sequence is unchanged")
	assert_eq(on.state.rng.seed, off.state.rng.seed)
	assert_ne(_starts(on), _starts(off), "but the start places moved")


func test_jitter_is_deterministic_bounded_and_per_place() -> void:
	var a := Match.new(_db, _setup(8.0, 20.0, 41), 5, false)
	var b := Match.new(_db, _setup(8.0, 20.0, 41), 6, false)   # another MATCH seed: the same layout (the jitter has its own seed)
	assert_eq(_starts(a), _starts(b), "same jitter seed, same starts")
	var c := Match.new(_db, _setup(8.0, 20.0, 42), 5, false)
	assert_ne(_starts(a), _starts(c), "another jitter seed, other starts")
	var base: Array = a.state.map.starts["headon"]
	for seat in 2:
		var t := a.state.tanks[seat]
		assert_true(absf(t.pos.x - (base[seat]["pos"] as Vector2).x) <= 8.0 and absf(t.pos.y - (base[seat]["pos"] as Vector2).y) <= 8.0, "within +-8 m")
		assert_true(absf(rad_to_deg(t.heading - float(base[seat]["heading"]))) <= 20.0 + 0.001, "within +-20 deg")
	# the offset belongs to the place: a different tank on the same places stands on the same spots
	var s2 := MatchSetup.new()
	s2.map_id = "duel_arena"
	s2.start = "headon"
	s2.add_seat(0, "m4_75")
	s2.add_seat(1, "pz4h")
	s2.start_jitter_m = 8.0
	s2.start_jitter_deg = 20.0
	s2.start_jitter_seed = 41
	assert_eq(_starts(Match.new(_db, s2, 5, false)), _starts(a), "the places do not depend on the tanks")
	# the map is not changed by a jitter
	assert_eq(a.state.map.starts["headon"], base)
	assert_eq(Match.new(_db, _setup(0.0, 0.0, 0), 5, false).state.tanks[0].pos, (a.state.map.starts["headon"][0]["pos"] as Vector2))


func test_jitter_keeps_clear_of_obstacles_and_the_edge() -> void:
	var map := MapDef.from_dict("duel_arena", _db.map("duel_arena"), SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	for scenario: String in ["headon", "flank"]:
		var entries: Array = map.starts[scenario]
		for jseed in 40:
			var out := Match.jitter_starts(map, entries, 15.0, 30.0, jseed)
			assert_eq(out.size(), entries.size())
			for i in out.size():
				var p: Vector2 = out[i]["pos"]
				assert_eq(out[i]["team"], entries[i]["team"])
				assert_true(p.x > map.bounds_min.x and p.x < map.bounds_max.x and p.y > map.bounds_min.y and p.y < map.bounds_max.y, "inside the map")
				if p != (entries[i]["pos"] as Vector2):
					var bounds := map.obstacle_bounds()
					for j in range(0, bounds.size(), 4):
						var inside := p.x > bounds[j] - Match.JITTER_CLEARANCE_M and p.x < bounds[j + 2] + Match.JITTER_CLEARANCE_M \
							and p.y > bounds[j + 1] - Match.JITTER_CLEARANCE_M and p.y < bounds[j + 3] + Match.JITTER_CLEARANCE_M
						assert_false(inside, "%s seed %d place %d not in an obstacle's clearance" % [scenario, jseed, i])


func test_check_setup_refuses_bad_jitter() -> void:
	for bad in [[-1.0, 0.0], [0.0, -5.0], [NAN, 0.0], [0.0, INF]]:
		var errs := Match.check_setup(_db, _setup(bad[0], bad[1], 1))
		assert_false(errs.is_empty(), "refuses %s" % str(bad))
	assert_eq(Match.check_setup(_db, _setup(0.0, 0.0, 1)), PackedStringArray())
	assert_eq(Match.check_setup(_db, _setup(15.0, 30.0, 1)), PackedStringArray())
	assert_false(DuelBatch.check(_db, _opts({"jitter_m": -2.0, "jitter_deg": 1.0})).is_empty(), "the batch check passes the refusal on")


# --- options ----------------------------------------------------------------------------------------------------------

func test_jitter_and_pairs_options_parse() -> void:
	var p: Dictionary = _batch.parse(PackedStringArray(["duel", "--a", "pz4h", "--b", "m4_75", "--jitter", "on", "--pairs", "on"]))
	assert_false(p.has("error"), str(p.get("error")))
	var o: Dictionary = _batch.duel_options(p["opts"])
	assert_eq(o["jitter_m"], DuelBatch.DEFAULT_JITTER_M)
	assert_eq(o["jitter_deg"], DuelBatch.DEFAULT_JITTER_DEG)
	assert_true(o["pairs"])
	var custom: Dictionary = _batch.duel_options(_batch.parse(PackedStringArray(["duel", "--a", "x", "--b", "y", "--jitter", "12.5,30"]))["opts"])
	assert_eq([custom["jitter_m"], custom["jitter_deg"]], [12.5, 30.0])
	assert_false(custom.has("pairs"))
	for off in [["--jitter", "off"], ["--jitter", "0,0"], []]:
		var args := PackedStringArray(["duel", "--a", "x", "--b", "y"])
		args.append_array(PackedStringArray(off))
		var oo: Dictionary = _batch.duel_options(_batch.parse(args)["opts"])
		assert_false(oo.has("jitter_m"), "off / 0,0 / absent: no jitter options at all (the old lines)")
	for bad in [["--jitter", "-1,5"], ["--jitter", "5"], ["--jitter", "a,b"], ["--jitter", "1,2,3"], ["--jitter", "maybe"], ["--pairs", "maybe"], ["--pairs"]]:
		var args := PackedStringArray(["duel", "--a", "x", "--b", "y"])
		args.append_array(PackedStringArray(bad))
		assert_true(_batch.parse(args).has("error"), "rejects %s" % str(bad))


# --- the duel lines ---------------------------------------------------------------------------------------------------

func test_jitter_off_lines_are_the_old_lines() -> void:
	var r := DuelBatch.run_one(_db, _opts(), 0)
	for key in ["jitter", "pair", "start_a", "start_b"]:
		assert_false(r.has(key), key)
	var explicit := DuelBatch.run_one(_db, _opts({"jitter_m": 0.0, "jitter_deg": 0.0}), 0)
	assert_eq(DuelBatch.line(explicit), DuelBatch.line(r), "zero jitter = no jitter")


func test_jitter_lines_record_starts_and_are_deterministic() -> void:
	var o := _opts({"jitter_m": 8.0, "jitter_deg": 20.0})
	var r := DuelBatch.run_one(_db, o, 0)
	assert_eq(r["jitter"], [8.0, 20.0])
	assert_eq((r["start_a"] as Array).size(), 3)
	assert_ne(r["start_a"], [0.0, 60.0, 0.0], "tank a is not on the map's own place")
	assert_eq(DuelBatch.line(DuelBatch.run_one(_db, o, 0)), DuelBatch.line(r), "same options, same line")
	assert_false(r.has("pair"))
	# the jitter seed is a fixed mix of the run seed, not the run seed itself
	assert_ne(DuelBatch.jitter_seed_of(7), 7)
	var by_mix := Match.new(_db, _setup(8.0, 20.0, DuelBatch.jitter_seed_of(7)), 7, false)
	assert_eq(r["start_a"], [snappedf(by_mix.state.tanks[0].pos.x, 0.1), snappedf(by_mix.state.tanks[0].pos.y, 0.1),
		snappedf(fposmod(rad_to_deg(by_mix.state.tanks[0].heading), 360.0), 0.1)], "the line's start is the layout of jitter_seed_of(run seed)")
	var by_raw := Match.new(_db, _setup(8.0, 20.0, 7), 7, false)
	assert_ne(_starts(by_mix), _starts(by_raw), "and not the layout of the raw seed")
	# without pairs every run has its own jitter seed: run 1 has another layout
	var r1 := DuelBatch.run_one(_db, o, 1)
	assert_ne(r1["start_a"], r["start_b"], "run 1 is not run 0 mirrored without --pairs")


func test_pairs_are_exact_mirrors() -> void:
	var o := _opts({"jitter_m": 8.0, "jitter_deg": 20.0, "pairs": true, "swap": false})   # pairs imply swap
	var even := DuelBatch.run_one(_db, o, 0)
	var odd := DuelBatch.run_one(_db, o, 1)
	assert_eq(even["seed"], odd["seed"], "a pair shares the seed")
	assert_eq(even["seed"], 7)
	assert_eq(even["pair"], 0)
	assert_eq(odd["pair"], 0)
	assert_eq(even["seat_of_a"], 0)
	assert_eq(odd["seat_of_a"], 1, "pairs imply swap: a takes seat 1 in the odd run")
	assert_eq(odd["start_b"], even["start_a"], "the place tank a had in the even run is tank b's in the odd run")
	assert_eq(odd["start_a"], even["start_b"], "and the other way round")
	assert_eq(even["start"], odd["start"])
	var next := DuelBatch.run_one(_db, o, 2)
	assert_eq(next["seed"], 8, "pair k uses seed S + k")
	assert_eq(next["pair"], 1)
	assert_ne(next["start_a"], even["start_a"], "the next pair has its own layout")
	assert_eq(DuelBatch.run_one(_db, o, 3)["start_b"], next["start_a"])
	# the same pairs without jitter: seed shared, the starts the map's
	var plain := DuelBatch.run_one(_db, _opts({"pairs": true}), 1)
	assert_eq(plain["seed"], 7)
	assert_false(plain.has("start_a"), "no jitter: no start keys")


func test_random_start_is_shared_inside_a_pair() -> void:
	var o := _opts({"start": "random", "pairs": true, "jitter_m": 5.0, "jitter_deg": 10.0})
	for k in 3:
		assert_eq(DuelBatch.run_one(_db, o, 2 * k)["start"], DuelBatch.run_one(_db, o, 2 * k + 1)["start"], "pair %d plays one scenario" % k)


# --- result by face / ricochet cause ------------------------------------------------------------------------------------

func _hit(owner: int, result: String, part: String, face: String, extra: Dictionary = {}) -> SimEvent:
	var d := {"owner": owner, "damage": 10, "distance": 30.0, "result": result, "part": part, "face": face, "impact_deg": 10.0, "over": 0}
	d.merge(extra, true)
	return SimEvent.new(1, &"shell_hit", d)


func test_tally_counts_results_by_face_and_ricochet_cause() -> void:
	var acc: Array[Dictionary] = [DuelBatch._new_acc(), DuelBatch._new_acc()]
	var dead: Array[bool] = [false, false]
	var sees: Array[bool] = [true, true]
	for e in [_hit(0, "pen", "hull", "front"), _hit(0, "pen", "hull", "front"), _hit(0, "chip", "hull", "front"),
			_hit(0, "ricochet", "turret", "side"), _hit(0, "ricochet", "turret", "side", {"cause": "rng"}), _hit(1, "partial", "hull", "side")]:
		DuelBatch._tally(e, acc, dead, sees, 50.0)
	assert_eq(acc[0]["results_by_face"]["hull_front"], {"pen": 2, "partial": 0, "chip": 1, "ricochet": 0})
	assert_eq(acc[0]["results_by_face"]["turret_side"]["ricochet"], 2)
	assert_eq(acc[1]["results_by_face"]["hull_side"]["partial"], 1)
	assert_eq(acc[0]["ricochet_by_cause"], {"geometric": 1, "rng": 1}, "no cause field = geometric")
	assert_eq(acc[1]["ricochet_by_cause"], {})
	var text := "\n".join(DuelBatch._face_table(acc[0]["results_by_face"], acc[0]["ricochet_by_cause"]))
	assert_true(text.contains("hull_front"), text)
	assert_true(text.contains("ricochets by cause: geometric 1, rng 1"), text)


func test_result_by_face_adds_up_in_a_real_run() -> void:
	var r := DuelBatch.run_one(_db, _opts({"max_s": 40}), 0)
	for key: String in ["a", "b"]:
		var t: Dictionary = r[key]
		var cells := 0
		for face: String in t["results_by_face"]:
			var n := 0
			for rk: String in t["results_by_face"][face]:
				n += int(t["results_by_face"][face][rk])
			assert_eq(n, int(t["hits_by"][face]), "results of %s add up to its hits_by" % face)
			cells += n
		assert_eq(cells, int(t["hits"]))
		var ric := 0
		for c: String in t["ricochet_by_cause"]:
			ric += int(t["ricochet_by_cause"][c])
		assert_eq(ric, int(t["results"]["ricochet"]), "ricochet causes add up to the ricochets")
	var text := "\n".join(DuelBatch.summary([r] as Array[Dictionary]))
	assert_true(text.contains("result by part/face"), text)
	assert_true(text.contains("ricochets by cause"), text)


# --- the summary: seat bias, pairs, interval -------------------------------------------------------------------------------

func _fake(run: int, winner: String, seat_of_a: int, extra: Dictionary = {}) -> Dictionary:
	var side := {"shots": 1, "hits": 0, "kills": 0, "damage_dealt": 0, "stuck": 0, "results": {}, "hits_by": {}, "behaviour": {},
		"front_impact_deg_sum": 0.0, "front_hits": 0, "hull_front_impact_deg_sum": 0.0, "hull_front_hits": 0, "over": 0, "unsnapped": 0,
		"hit_range_sum": 0.0}
	var r := {"run": run, "start": "headon", "tank_a": "pz4h", "tank_b": "m4_75", "level_a": "normal", "level_b": "normal",
		"seat_of_a": seat_of_a, "winner": winner, "end_reason": "kill" if winner != "draw" else "timeout", "ttk_s": 10.0, "first_sight_s": 4.0,
		"a": side.duplicate(true), "b": side.duplicate(true)}
	r.merge(extra, true)
	return r


func test_summary_counts_seat_bias_and_pairs() -> void:
	# pair 0: a wins both; pair 1: a wins in seat 0, b wins in seat 0 (split: seat 0 won both); pair 2: b wins both; pair 3: a run timed out
	var runs: Array[Dictionary] = [
		_fake(0, "a", 0, {"pair": 0}), _fake(1, "a", 1, {"pair": 0}),
		_fake(2, "a", 0, {"pair": 1}), _fake(3, "b", 1, {"pair": 1}),
		_fake(4, "b", 0, {"pair": 2}), _fake(5, "b", 1, {"pair": 2}),
		_fake(6, "a", 0, {"pair": 3}), _fake(7, "draw", 1, {"pair": 3}),
		_fake(8, "a", 0, {"pair": 4}),   # an incomplete pair is not counted
	]
	var s := DuelBatch.summarise(runs)
	assert_eq(s["runs"], 9)
	assert_eq([s["a_wins"], s["b_wins"], s["draws"], s["timeouts"]], [5, 3, 1, 1])
	assert_eq(s["decided"], 8)
	assert_almost_eq(float(s["a_share"]), 5.0 / 8.0, 1e-9)
	# seat 0 winners: run 0 (a, seat 0) yes, 1 (a in seat 1) no, 2 yes, 3 (b, a in seat 1: b in seat 0) yes, 4 (b, a in 0) no, 5 (b, a in 1) yes, 6 yes, 8 yes
	assert_eq(s["seat0_wins"], 6)
	assert_almost_eq(float(s["seat0_wins_frac"]), 6.0 / 8.0, 1e-9)
	assert_eq(s["pairs"], {"complete": 4, "a_both": 1, "b_both": 1, "split": 1, "drawn": 1})
	var ci: Array = s["a_share_ci95"]
	assert_true(float(ci[0]) < 5.0 / 8.0 and float(ci[1]) > 5.0 / 8.0, "the interval holds the share")
	var text := "\n".join(DuelBatch.summary(runs))
	assert_true(text.contains("pairs: 4 complete"), text)
	assert_true(text.contains("a won both 1, b won both 1, split 1"), text)
	assert_true(text.contains("95 % interval"), text)
	assert_true(text.contains("seat 0 wins: 6 / 8"), text)


func test_summary_without_pairs_has_no_pair_keys_and_handles_no_decided_runs() -> void:
	var s := DuelBatch.summarise([_fake(0, "draw", 0)] as Array[Dictionary])
	assert_false(s.has("pairs"))
	assert_eq(s["a_share"], null)
	assert_eq(s["a_share_ci95"], null)
	assert_eq(s["seat0_wins_frac"], null)
	var text := "\n".join(DuelBatch.summary([_fake(0, "a", 0), _fake(1, "b", 1)] as Array[Dictionary]))
	assert_false(text.contains("pairs:"), text)
	assert_false(text.contains("start jitter"), text)


func test_wilson_interval() -> void:
	var ci := DuelBatch.wilson(50, 100)
	assert_almost_eq(float(ci[0]), 0.404, 0.002)
	assert_almost_eq(float(ci[1]), 0.596, 0.002)
	var all := DuelBatch.wilson(10, 10)
	assert_almost_eq(float(all[1]), 1.0, 1e-9)
	assert_gt(float(all[0]), 0.69, "10 of 10 is not certain")
	var none := DuelBatch.wilson(0, 10)
	assert_almost_eq(float(none[0]), 0.0, 1e-9)

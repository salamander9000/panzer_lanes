extends GutTest
## The waves batch (`tools/batch.sh waves`, tools/wave_batch.gd + tools/batch.gd): option parsing, the rules override, the pairing logic, the summary
## (Wilson interval, verdicts) and a short deterministic run on the real data (no tanks, two minutes of match time at most).

var _batch: GDScript
var _db: DataDB


func before_all() -> void:
	_batch = load("res://tools/batch.gd")
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray(), "res://data must validate")


func _fresh_db() -> DataDB:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	return db


func _opts(extra: Dictionary = {}) -> Dictionary:
	var o := {"seed": 3, "map": "lanes_03", "waves": "normal", "minutes": 2.0, "range": "short", "structures": "off", "roster": "sides",
		"mirror_side": "germany", "swap": true, "defender": "", "level": "normal", "hq_open": false}
	o.merge(extra, true)
	return o


# ---- option parsing -------------------------------------------------------------------------------------------------------------------------

func test_parse_waves_options() -> void:
	var p: Dictionary = _batch.parse(PackedStringArray(["waves", "--runs", "4", "--seed", "9", "--structures", "front", "--roster", "mirror", "--mirror-side", "allies",
		"--waves", "light", "--minutes", "7.5", "--swap", "off", "--jobs", "2", "--rules-override", "x.json", "--defender", "pz4h", "--hq-open", "on", "--no-parity", "on", "--quiet"]))
	assert_false(p.has("error"), str(p.get("error", "")))
	assert_eq(p["mode"], "waves")
	var o: Dictionary = _batch.waves_options(p["opts"])
	assert_eq(o["seed"], 9)
	assert_eq(o["structures"], "front")
	assert_eq(o["roster"], "mirror")
	assert_eq(o["mirror_side"], "allies")
	assert_eq(o["waves"], "light")
	assert_eq(o["minutes"], 7.5)
	assert_false(o["swap"])
	assert_eq(o["defender"], "pz4h")
	assert_true(o["hq_open"])


func test_waves_option_defaults() -> void:
	var o: Dictionary = _batch.waves_options(_batch.parse(PackedStringArray(["waves"]))["opts"])
	assert_eq(o["map"], "lanes_03")
	assert_eq(o["waves"], "normal")
	assert_eq(o["structures"], "off", "structures default to off")
	assert_eq(o["roster"], "sides")
	assert_true(o["swap"], "swap defaults to on")
	assert_eq(o["minutes"], WaveBatch.DEFAULT_MINUTES)
	assert_eq(o["defender"], "")
	assert_false(o["hq_open"])


func test_parse_rejects_bad_waves_usage() -> void:
	for bad: Array in [["--structures", "bogus"], ["--runs", "x"], ["--runs", "-1"], ["--jobs", "0"], ["--minutes", "0"], ["--roster", "none"],
			["--hq-open", "maybe"], ["--wat", "1"], ["--runs", "3", "--runs", "4"], ["--rules-override"], ["--no-parity", "maybe"], ["--tier", "2"], ["--defender", "Pz4H"]]:
		var args := PackedStringArray(["waves"])
		args.append_array(PackedStringArray(bad))
		assert_true(_batch.parse(args).has("error"), "rejects %s" % str(bad))
	assert_true(_batch.parse(PackedStringArray(["waves", "stray"])).has("error"), "a stray word")


func test_check_rejects_bad_options() -> void:
	assert_eq(WaveBatch.check(_db, _opts()), PackedStringArray(), "the plain options are fine")
	assert_false(WaveBatch.check(_db, _opts({"waves": "off"})).is_empty(), "no waves = nothing to measure")
	assert_false(WaveBatch.check(_db, _opts({"waves": "nonesuch"})).is_empty())
	assert_false(WaveBatch.check(_db, _opts({"structures": "bogus"})).is_empty())
	assert_false(WaveBatch.check(_db, _opts({"map": "nonesuch"})).is_empty())
	assert_false(WaveBatch.check(_db, _opts({"defender": "nonesuch"})).is_empty())
	assert_false(WaveBatch.check(_db, _opts({"defender": "m4_75", "roster": "mirror", "mirror_side": "germany"})).is_empty(), "an allied tank cannot defend in a German mirror")
	assert_eq(WaveBatch.check(_db, _opts({"defender": "pz4h"})), PackedStringArray(), "a German defender in a sides roster")


# ---- deep merge / rules override ------------------------------------------------------------------------------------------------------------

func test_deep_merge_objects_by_key_arrays_replace() -> void:
	var base := {"a": 1, "obj": {"x": 1, "y": 2, "deep": {"k": 1}}, "arr": [1, 2, 3], "keep": "me"}
	WaveBatch.deep_merge(base, {"a": 2, "obj": {"y": 5, "deep": {"j": 2}, "z": 9}, "arr": [7], "new": {"n": 1}})
	assert_eq(base["a"], 2)
	assert_eq(base["obj"]["x"], 1, "untouched keys of an object stay")
	assert_eq(base["obj"]["y"], 5)
	assert_eq(base["obj"]["z"], 9)
	assert_eq(base["obj"]["deep"], {"k": 1, "j": 2}, "merges recursively")
	assert_eq(base["arr"], [7], "arrays replace")
	assert_eq(base["keep"], "me")
	assert_eq(base["new"], {"n": 1})
	var over := {"o": {"v": [1]}}
	var target := {}
	WaveBatch.deep_merge(target, over)
	(target["o"]["v"] as Array).append(2)
	assert_eq(over["o"]["v"], [1], "the override is copied, not shared")


func test_apply_override_changes_match_units_and_economy_in_this_db_only() -> void:
	var db := _fresh_db()
	var hp_before := int(db.unit("sdkfz222")["hp"])
	var gold_before := int(db.economy()["wave_gold"]["armoured_car"])
	var ov := WaveBatch.build_override({"first_wave_s": 45, "units": {"sdkfz222": {"hp": hp_before + 1}}, "economy": {"wave_gold": {"armoured_car": gold_before + 1}}}, false, true)
	assert_eq(WaveBatch.apply_override(db, ov), PackedStringArray(), "with the parity check off the unit change is fine")
	assert_eq(int(db.rules("match")["first_wave_s"]), 45)
	assert_eq(int(db.unit("sdkfz222")["hp"]), hp_before + 1)
	assert_eq(db.unit("sdkfz222")["kind"], "armoured_car", "the rest of the unit stays")
	assert_eq(int(db.economy()["wave_gold"]["armoured_car"]), gold_before + 1)
	for kind: String in _db.economy()["wave_gold"]:
		if kind != "armoured_car":
			assert_eq(db.economy()["wave_gold"][kind], _db.economy()["wave_gold"][kind], "other gold untouched: " + kind)
	assert_eq(int(_db.unit("sdkfz222")["hp"]), hp_before, "another DataDB is not changed")
	assert_eq(WaveBatch.check(db, _opts()), PackedStringArray(), "a sane override still checks")


func test_apply_override_rejects_non_objects() -> void:
	var db := _fresh_db()
	assert_false(WaveBatch.apply_override(db, {"units": 3}).is_empty())
	assert_false(WaveBatch.apply_override(db, {"economy": []}).is_empty())
	assert_false(WaveBatch.apply_override(db, {"units": {"sdkfz222": 5}}).is_empty())


func test_build_override_flags() -> void:
	assert_eq(WaveBatch.build_override({}), {}, "no file, no flags: no override")
	assert_eq(WaveBatch.build_override({}, true), {"hq_needs_depot": false}, "--hq-open writes the rule")
	assert_eq(WaveBatch.build_override({"a": 1}, true, true), {"a": 1, "hq_needs_depot": false, "identical_slots": false})
	var file := {"hq_needs_depot": true}
	assert_eq(WaveBatch.build_override(file, true)["hq_needs_depot"], false, "the flag wins over the file")
	assert_eq(file["hq_needs_depot"], true, "the file's dictionary is not changed")


func test_parity_breaking_override_is_refused_unless_parity_is_off() -> void:
	var db := _fresh_db()
	var hp_before := int(db.unit("sdkfz222")["hp"])
	var errs := WaveBatch.apply_override(db, {"units": {"sdkfz222": {"hp": hp_before + 5}}})
	assert_false(errs.is_empty(), "one side's unit of a slot differs from the other side's")
	assert_true("\n".join(errs).contains("identical_slots"), str(errs))
	assert_eq(int(db.unit("sdkfz222")["hp"]), hp_before, "a refused override changes nothing")
	assert_eq(WaveBatch.apply_override(db, WaveBatch.build_override({"units": {"sdkfz222": {"hp": hp_before + 5}}}, false, true)), PackedStringArray())
	assert_eq(int(db.unit("sdkfz222")["hp"]), hp_before + 5)


func test_override_with_an_unknown_slot_is_refused() -> void:
	var db := _fresh_db()
	var before := JSON.stringify(db.rules("match"), "", true)
	var errs := WaveBatch.apply_override(db, {"composition": [{"slot": "no_such_slot", "count": 1}]})
	assert_false(errs.is_empty(), "a composition slot no side has is refused")
	assert_true("\n".join(errs).contains("no_such_slot"), str(errs))
	assert_eq(JSON.stringify(db.rules("match"), "", true), before, "nothing swapped")


func test_override_with_an_unknown_unit_id_is_refused() -> void:
	var db := _fresh_db()
	var slot := str(db.rules("match")["composition"][0]["slot"])
	var side_units: Dictionary = {}
	side_units[slot] = "no_such_unit"
	var errs := WaveBatch.apply_override(db, {"sides": {"germany": side_units}})
	assert_false(errs.is_empty(), "a side slot naming a missing unit is refused")
	assert_true("\n".join(errs).contains("no_such_unit"), str(errs))


func test_override_with_a_missing_wave_gold_is_refused() -> void:
	var db := _fresh_db()
	var errs := WaveBatch.apply_override(db, {"economy": {"wave_gold": {"autocannon": "lots"}}})
	assert_false(errs.is_empty(), "wave_gold must be whole gold")


func test_override_hash_follows_the_merged_data() -> void:
	var a := _fresh_db()
	var b := _fresh_db()
	var ov := WaveBatch.build_override({"first_wave_s": 40})
	assert_eq(WaveBatch.apply_override(a, ov), PackedStringArray())
	assert_eq(WaveBatch.apply_override(b, ov), PackedStringArray())
	var h := WaveBatch.override_hash(a, ov)
	assert_eq(h.length(), 12)
	assert_eq(h, WaveBatch.override_hash(b, ov), "the same override on the same data: the same hash")
	var c := _fresh_db()
	var ov2 := WaveBatch.build_override({"first_wave_s": 41})
	WaveBatch.apply_override(c, ov2)
	assert_ne(h, WaveBatch.override_hash(c, ov2))


func test_data_db_with_overrides_checks_and_swaps() -> void:
	var db := _fresh_db()
	assert_eq(db.with_overrides({}, {}, {}), PackedStringArray(), "nothing given: nothing to say")
	var m: Dictionary = db.rules("match").duplicate(true)
	m["first_wave_s"] = 77
	assert_eq(db.with_overrides(m, {}, {}), PackedStringArray())
	assert_eq(int(db.rules("match")["first_wave_s"]), 77)
	assert_true(db.rules("match").is_read_only(), "the swapped copy is read-only like the loaded data")
	var bad: Dictionary = db.rules("match").duplicate(true)
	bad["first_wave_s"] = -5
	var errs := db.with_overrides(bad, {}, {})
	assert_false(errs.is_empty(), "the schema of the file still applies")
	assert_eq(int(db.rules("match")["first_wave_s"]), 77, "refused: the data stays")
	assert_eq(db.errors().size(), 0, "the db's own error list is untouched")
	var unit: Dictionary = db.unit("sdkfz222").duplicate(true)
	unit["kind"] = "halftrack"
	assert_false(db.with_overrides({}, {}, {"sdkfz222": unit}).is_empty(), "a unit of the wrong kind for its slot is refused")
	assert_eq(db.unit("sdkfz222")["kind"], "armoured_car")


func test_override_changes_the_waves_that_spawn() -> void:
	var db := _fresh_db()
	var slot := str(db.rules("match")["composition"][0]["slot"])
	WaveBatch.apply_override(db, {"composition": [{"slot": slot, "count": 1}], "wave_growth": {"max_add": 0}, "super_waves": {"add": [{"slot": slot, "count": 1}]}})
	assert_eq(WaveBatch.check(db, _opts()), PackedStringArray())
	var r := WaveBatch.run_one(db, _opts({"minutes": 1.0}), 0)
	assert_eq((r["errors"] as Array).size(), 0)
	var kinds: Dictionary = {}
	for team: String in r["alive_end"]:
		for k: String in r["alive_end"][team]:
			kinds[k] = true
	assert_eq(kinds.keys(), [str(db.unit(str((db.rules("match")["sides"]["germany"] as Dictionary)[slot]))["kind"])], "only the one slot is on the lanes")


# ---- pairings ------------------------------------------------------------------------------------------------------------------------------

func test_pair_winner_decided_draw_and_undecided() -> void:
	assert_eq(WaveBatch.pair_winner(3, 0), 0, "team 0's wave still has units when team 1's is dead")
	assert_eq(WaveBatch.pair_winner(0, 1), 1)
	assert_eq(WaveBatch.pair_winner(0, 0), -1, "both dead in the same tick: a draw")
	assert_null(WaveBatch.pair_winner(2, 2), "both alive: undecided")
	assert_null(WaveBatch.pair_winner(-1, 0), "a wave that never spawned: undecided")
	assert_null(WaveBatch.pair_winner(0, -1))
	assert_eq(WaveBatch.pair_winner(1, 0), 0, "one unit left is enough")


func test_run_pairs_are_consistent_with_the_waves() -> void:
	var r := WaveBatch.run_one(_db, _opts({"minutes": 2.5}), 0)
	assert_eq((r["errors"] as Array).size(), 0)
	var seen := {}
	for p: Array in r["pairs"]:
		var key := "%s:%d" % [p[0], int(p[1])]
		assert_false(seen.has(key), "one entry per lane and wave")
		seen[key] = true
		if p[2] == null:
			assert_null(p[3], "an undecided pairing has no time")
		else:
			assert_true([-1, 0, 1].has(int(p[2])))
			assert_true(float(p[3]) > 30.0, "no pairing is decided before the first wave exists")
	assert_true((r["pairs"] as Array).size() >= 2, "both lanes have a first wave pairing")


# ---- summary: Wilson interval and verdicts -----------------------------------------------------------------------------------------------------

func _fake_run(pairs: Array, sides: Array = ["germany", "allies"], run: int = 0) -> Dictionary:
	return {"run": run, "map": "lanes_03", "waves": "normal", "structures": "off", "roster": "sides" if sides[0] != sides[1] else "mirror", "minutes": 5.0,
		"outcome": "timeout", "hq_fell": [], "errors": [], "length_s": 300.0, "push": {}, "contact": {}, "pairs": pairs, "structures_fell": [],
		"waves_spawned": [3, 3], "kills": {"0": {}, "1": {}}, "gold_offered": {"0": {}, "1": {}}, "killed_by": {}, "sides": sides, "defender_stats": null}


func _pairs_of(winners: Array) -> Array:
	var out: Array = []
	for i in winners.size():
		out.append(["lane_north", i, winners[i], 100.0 + float(i) if winners[i] != null else null])
	return out


func test_summary_with_no_decided_pairs_has_no_share() -> void:
	var s := WaveBatch.summarise([_fake_run(_pairs_of([-1, -1, null]))] as Array[Dictionary])
	var p: Dictionary = s["pairs"]
	assert_eq(p["decided"], 0)
	assert_eq(p["draws"], 2)
	assert_eq(p["undecided"], 1)
	assert_false(p.has("team0_share"), "no share and no verdict without a decided pair")
	assert_false(p.has("mirror_check"))
	assert_gt(WaveBatch.summary_lines(s).size(), 3, "the text still renders")


func test_summary_all_one_side_is_a_failed_mirror_check() -> void:
	var runs: Array[Dictionary] = [_fake_run(_pairs_of([0, 0, 0, 0, 0, 0, 0, 0, 0, 0]), ["germany", "germany"])]
	var p: Dictionary = WaveBatch.summarise(runs)["pairs"]
	assert_eq(p["team0_wins"], 10)
	assert_eq(p["team1_wins"], 0)
	assert_eq(p["team0_share"], 1.0)
	assert_eq(float(p["team0_ci95"][1]), 1.0, "the upper end reaches 1")
	assert_lt(float(p["team0_ci95"][0]), 1.0, "the lower end is below 1 (Wilson, not 1-1)")
	assert_gt(float(p["team0_ci95"][0]), 0.6)
	assert_true(str(p["mirror_check"]).begins_with("FAIL"))
	assert_false(p.has("germany_share"), "a mirror roster has no side share")
	var none_won: Dictionary = WaveBatch.summarise([_fake_run(_pairs_of([1, 1, 1, 1, 1, 1, 1, 1]), ["germany", "germany"])] as Array[Dictionary])["pairs"]
	assert_eq(none_won["team0_share"], 0.0)
	assert_eq(float(none_won["team0_ci95"][0]), 0.0)
	assert_true(str(none_won["mirror_check"]).begins_with("FAIL"))


func test_summary_even_split_passes_and_sides_follow_the_swap() -> void:
	var even: Array[Dictionary] = [_fake_run(_pairs_of([0, 1, 0, 1, 0, 1, 0, 1, 0, 1]))]
	var p: Dictionary = WaveBatch.summarise(even)["pairs"]
	assert_eq(p["team0_share"], 0.5)
	assert_true(str(p["mirror_check"]).begins_with("PASS"))
	assert_true(str(p["side_check"]).begins_with("PASS"))
	# team 0 wins every pairing; the sides swap between the two runs, so Germany wins exactly half
	var swapped: Array[Dictionary] = [_fake_run(_pairs_of([0, 0, 0, 0]), ["germany", "allies"], 0), _fake_run(_pairs_of([0, 0, 0, 0]), ["allies", "germany"], 1)]
	var q: Dictionary = WaveBatch.summarise(swapped)["pairs"]
	assert_eq(q["team0_share"], 1.0)
	assert_eq(q["germany_wins"], 4)
	assert_eq(q["allies_wins"], 4)
	assert_eq(q["germany_share"], 0.5, "the swap cancels a team-0-only advantage")
	assert_true(str(q["side_check"]).begins_with("PASS"))
	assert_true(str(q["mirror_check"]).begins_with("FAIL"))
	assert_eq(q["by_wave"]["0"], {"t0": 2, "t1": 0, "draw": 0, "open": 0})


func test_pairing_share_per_lane_shows_what_the_total_hides() -> void:
	var pairs: Array = []
	for i in 6:
		pairs.append(["lane_north", i, 0, 100.0 + float(i)])   # team 0 wins every north pairing
		pairs.append(["lane_south", i, 1, 100.0 + float(i)])   # team 1 wins every south pairing
	pairs.append(["lane_south", 6, -1, 200.0])
	pairs.append(["lane_south", 7, null, null])
	var p: Dictionary = WaveBatch.summarise([_fake_run(pairs, ["germany", "germany"])] as Array[Dictionary])["pairs"]
	assert_eq(p["team0_share"], 0.5)
	assert_true(str(p["mirror_check"]).begins_with("PASS"), "the lanes cancel in the total")
	var north: Dictionary = p["by_lane"]["lane_north"]
	var south: Dictionary = p["by_lane"]["lane_south"]
	assert_eq(north["team0_share"], 1.0)
	assert_eq(south["team0_share"], 0.0)
	assert_true(str(north["mirror_check"]).begins_with("FAIL"))
	assert_true(str(south["mirror_check"]).begins_with("FAIL"))
	assert_eq(south["draws"], 1)
	assert_eq(south["undecided"], 1)
	assert_eq(north["decided"] + south["decided"], p["decided"])
	var lines := "\n".join(WaveBatch.summary_lines(WaveBatch.summarise([_fake_run(pairs, ["germany", "germany"])] as Array[Dictionary])))
	assert_true(lines.contains("lane_north:") and lines.contains("lane_south:"), "the text has a line per lane")


func test_summary_carries_what_produced_the_lines() -> void:
	var run := _fake_run(_pairs_of([0, 1]))
	run["override"] = {"path": "x.json", "hash": "abc123abc123"}
	run["hq_open"] = true
	run["range"] = "medium"
	run["level"] = "hard"
	var s := WaveBatch.summarise([run] as Array[Dictionary])
	assert_eq(s["override"], {"path": "x.json", "hash": "abc123abc123"})
	assert_eq(s["hq_open"], true)
	assert_eq(s["range"], "medium")
	assert_eq(s["level"], "hard")
	var text := "\n".join(WaveBatch.summary_lines(s))
	assert_true(text.contains("abc123abc123") and text.contains("medium"), text)
	assert_true("\n".join(WaveBatch.summary_lines(WaveBatch.summarise([_fake_run([])] as Array[Dictionary]))).contains("override: none"))


func test_wilson_edges() -> void:
	var one := DuelBatch.wilson(1, 1)
	assert_eq(float(one[1]), 1.0)
	assert_lt(float(one[0]), 0.5)
	var zero := DuelBatch.wilson(0, 1)
	assert_eq(float(zero[0]), 0.0)
	assert_gt(float(zero[1]), 0.5)


func test_front_pillbox_summary_counts_runs_without_a_fall() -> void:
	var fell := {"label": WaveBatch.FRONT_LABEL, "objective": "pb", "def": "front_pillbox", "team": 1, "s": 300.0, "killer_wave": 2, "killer_kind": "autocannon", "enemy_waves_alive": [2]}
	var later := fell.duplicate()
	later["s"] = 500.0
	var a := _fake_run([])
	a["structures"] = "front"
	a["structures_fell"] = [fell, later]
	var b := _fake_run([], ["germany", "allies"], 1)
	b["structures"] = "front"
	var f: Dictionary = WaveBatch.summarise([a, b] as Array[Dictionary])["front_pillbox"]
	assert_eq(f["first_fall"]["team1"]["n"], 1, "one run had a fall; only its first counts")
	assert_eq(f["first_fall"]["team1"]["median"], 300.0)
	assert_eq(f["first_fall"]["team1"]["none"], 1)
	assert_eq(f["first_fall"]["team0"]["none"], 2)
	assert_eq(f["killer_wave"], {"2": 1})
	var off := WaveBatch.summarise([_fake_run([])] as Array[Dictionary])
	assert_true((off["front_pillbox"] as Dictionary).is_empty(), "structures off: no pillbox section")


# ---- a short real run -----------------------------------------------------------------------------------------------------------------------

func test_same_seed_gives_the_same_line_twice() -> void:
	var first := WaveBatch.line(WaveBatch.run_one(_db, _opts({"minutes": 2.0}), 0))
	var second := WaveBatch.line(WaveBatch.run_one(_db, _opts({"minutes": 2.0}), 0))
	assert_eq(first, second, "the same seed and options: byte-identical lines")
	assert_false(first.contains("wall") or first.contains("usec"), "no timing fields")
	var r: Dictionary = JSON.parse_string(first)
	assert_eq(r["errors"], [])
	assert_eq(r["outcome"], "timeout", "no tanks: the immune HQs never fall")
	assert_eq(int(r["ticks"]), 2 * 60 * int(_db.rules("sim")["tick_hz"]))
	assert_eq(r["hq_fell"], [])
	assert_eq(r["defender_stats"], null)
	assert_gte(int((r["waves_spawned"] as Array)[0]), 1)
	assert_eq(r["waves_spawned"][0], r["waves_spawned"][1], "both teams spawn the same number of waves")
	assert_eq((r["push"] as Dictionary).keys().size(), 2, "lanes_03 has two lanes")
	for lane_id: String in r["push"]:
		assert_eq((r["push"][lane_id] as Array).size(), 4, "a sample every 30 s: 30, 60, 90, 120")
	assert_eq(r["override"], null, "no override: null")
	assert_eq(r["hq_open"], false)
	assert_eq(r["range"], "short")
	assert_eq(r["level"], "normal")
	var tagged: Dictionary = WaveBatch.run_one(_db, _opts({"minutes": 0.5, "override": {"path": "o.json", "hash": "0123456789ab"}, "hq_open": true, "range": "short", "level": "hard"}), 0)
	assert_eq(tagged["override"], {"path": "o.json", "hash": "0123456789ab"})
	assert_eq(tagged["hq_open"], true)
	assert_eq(tagged["level"], "hard")
	var other := WaveBatch.line(WaveBatch.run_one(_db, _opts({"minutes": 2.0}), 2))
	assert_ne(first, other, "a different seed is a different run")


func test_swap_puts_the_sides_on_the_other_teams_in_odd_runs() -> void:
	var even := WaveBatch.run_one(_db, _opts({"minutes": 0.5}), 0)
	var odd := WaveBatch.run_one(_db, _opts({"minutes": 0.5}), 1)
	assert_eq(even["sides"], ["germany", "allies"])
	assert_eq(odd["sides"], ["allies", "germany"])
	assert_eq(odd["seed"], 4)
	var no_swap := WaveBatch.run_one(_db, _opts({"minutes": 0.5, "swap": false}), 1)
	assert_eq(no_swap["sides"], ["germany", "allies"])
	var mirror := WaveBatch.run_one(_db, _opts({"minutes": 0.5, "roster": "mirror", "mirror_side": "allies"}), 1)
	assert_eq(mirror["sides"], ["allies", "allies"])

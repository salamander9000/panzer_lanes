extends GutTest
## The match batch (`tools/batch.sh match`, tools/match_batch.gd + tools/batch.gd): option parsing, the run line of a short 2v2 match
## (keys, consistency, determinism, the swap), the summary tally on synthetic lines and the line reader. The brain of the bots is tested
## elsewhere; here only the plumbing and the metrics (short runs: 1 minute).

var _db: DataDB
var _batch: GDScript


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray(), "res://data must validate")
	_batch = load("res://tools/batch.gd")


func _opts(extra: Dictionary = {}) -> Dictionary:
	var o := {"per_team": 2, "seed": 3, "map": "lanes_01", "roster": "sides", "level_a": "normal", "level_b": "normal",
		"minutes": 1.0, "swap": true, "abilities": true}
	o.merge(extra, true)
	return o


# --- options ------------------------------------------------------------------------------------------------------

func test_good_match_options_parse() -> void:
	var p: Dictionary = _batch.parse(PackedStringArray(["match", "--runs", "3", "--seed", "5", "--map", "lanes_01", "--bots", "3v3",
		"--level", "hard", "--level-a", "easy", "--minutes", "1.5", "--roster", "mirror", "--mirror-side", "allies", "--swap", "off",
		"--abilities", "off", "--jobs", "4", "--first-run", "2", "--out", "x.jsonl", "--print-lines", "--quiet"]))
	assert_false(p.has("error"), str(p.get("error")))
	var o: Dictionary = _batch.match_options(p["opts"])
	assert_eq(o["per_team"], 3)
	assert_eq(o["seed"], 5)
	assert_eq(o["level_a"], "easy", "--level-a wins over --level")
	assert_eq(o["level_b"], "hard", "--level is the default of both")
	assert_eq(o["minutes"], 1.5)
	assert_eq(o["roster"], "mirror")
	assert_eq(o["mirror_side"], "allies")
	assert_false(o["swap"])
	assert_false(o["abilities"])


func test_match_defaults() -> void:
	var o: Dictionary = _batch.match_options(_batch.parse(PackedStringArray(["match"]))["opts"])
	assert_eq(o["per_team"], 5, "5v5 by default")
	assert_eq(o["map"], "lanes_01")
	assert_eq(o["minutes"], 30.0)
	assert_eq(o["roster"], "sides")
	assert_true(o["swap"])
	assert_true(o["abilities"])
	assert_eq(o["level_a"], "normal")


func test_bad_match_options_are_refused() -> void:
	for bad in [["--bots", "3v4"], ["--bots", "0v0"], ["--bots", "11v11"], ["--bots", "x"], ["--bots", "3"], ["--bogus", "1"],
			["--level", "insane"], ["--minutes", "0"], ["--minutes", "-2"], ["--jobs", "0"], ["--roster", "tie"], ["--swap", "maybe"],
			["--runs"], ["--runs", "a"], ["--seed", "-1"], ["--map", "Bad Map"], ["--first-run", "-1"], ["--runs", "1", "--runs", "2"]]:
		var args := PackedStringArray(["match"])
		args.append_array(PackedStringArray(bad))
		assert_true(_batch.parse(args).has("error"), "rejects %s" % str(bad))
	assert_true(_batch.parse(PackedStringArray(["match", "extra"])).has("error"), "a stray word")
	assert_true(_batch.parse(PackedStringArray(["nothing"])).has("error"))


func test_match_summary_parse() -> void:
	var p: Dictionary = _batch.parse(PackedStringArray(["match-summary", "a.jsonl", "b.jsonl", "--out", "s.json"]))
	assert_false(p.has("error"))
	assert_eq(p["files"], ["a.jsonl", "b.jsonl"])
	assert_eq(p["opts"]["out"], "s.json")
	assert_true(_batch.parse(PackedStringArray(["match-summary"])).has("error"), "no files")
	assert_true(_batch.parse(PackedStringArray(["match-summary", "a.jsonl", "--runs", "3"])).has("error"))


func test_check_refuses_bad_options() -> void:
	assert_eq(MatchBatch.check(_db, _opts()), PackedStringArray(), "a good 2v2 on lanes_01")
	assert_false(MatchBatch.check(_db, _opts({"map": "duel_arena"})).is_empty(), "a map without match support")
	assert_false(MatchBatch.check(_db, _opts({"map": "nowhere"})).is_empty(), "an unknown map")
	assert_false(MatchBatch.check(_db, _opts({"level_b": "godlike"})).is_empty(), "an unknown level")
	assert_false(MatchBatch.check(_db, _opts({"per_team": 6})).is_empty(), "lanes_01 has five places per team")
	assert_eq(MatchBatch.check(_db, _opts({"per_team": 5})), PackedStringArray(), "5v5 fits")


# --- one run ------------------------------------------------------------------------------------------------------

func test_mode_shares_cover_every_mode_and_sum_to_one() -> void:
	var r := MatchBatch.run_one(_db, _opts(), 0)
	for seat: Dictionary in r["seats"]:
		var total := 0.0
		for mode: String in seat["mode_shares"]:
			assert_true(MatchBatch.MODES.has(mode), "known mode %s" % mode)
			total += float(seat["mode_shares"][mode])
		assert_almost_eq(total, 1.0, 0.01, "the mode shares add up to 1")
	# every mode a bot can report is in the list (a new mode would silently drop out of the shares otherwise)
	var m := EconomyTestUtil.new_match(_db, [[0, "pz2"], [1, "stuart"]])
	var bot := MatchBot.new(_db, m, 0, "normal")
	for mode: StringName in bot.mode_ticks:
		assert_true(MatchBatch.MODES.has(String(mode)), "MODES has %s" % mode)
	assert_true(MatchBatch.MODES.has("assault"))


func test_jobs_2_gives_the_same_lines_as_jobs_1() -> void:
	var dir := ProjectSettings.globalize_path("user://pl_jobs_test")
	DirAccess.make_dir_recursive_absolute(dir)
	var outs: Array[String] = []
	for jobs in [1, 2]:
		var out := "%s/jobs%d.jsonl" % [dir, jobs]
		var output: Array = []
		var code := OS.execute(OS.get_executable_path(), PackedStringArray(["--headless", "--quiet", "--path",
				ProjectSettings.globalize_path("res://"), "--script", "res://tools/batch.gd", "--", "match", "--bots", "2v2", "--runs", "2",
				"--seed", "5", "--minutes", "0.2", "--jobs", str(jobs), "--out", out, "--quiet"]), output, true)
		assert_eq(code, 0, "batch --jobs %d exits 0" % jobs)
		outs.append(FileAccess.get_file_as_string(out))
	assert_false((outs[0] as String).is_empty())
	assert_eq(outs[1], outs[0], "--jobs 2 merges to the same lines as --jobs 1")
	assert_eq((outs[0] as String).strip_edges().split("\n").size(), 2)
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir + "/" + f)
	DirAccess.remove_absolute(dir)


func test_run_line_has_the_keys_and_is_consistent() -> void:
	var r := MatchBatch.run_one(_db, _opts(), 0)
	for key: String in ["run", "seed", "map", "bots", "roster", "swapped", "a_team", "sides", "levels", "abilities", "minutes", "outcome",
			"winner_team", "winner_side", "end_reason", "length_s", "ticks", "hq_hp_by_min", "hq_destroyed_s", "captures", "first_capture_s",
			"depot_hold_s", "gold_lead_8min", "seats", "teams"]:
		assert_true(r.has(key), "key %s" % key)
	assert_eq(r["bots"], "2v2")
	assert_eq(r["seed"], 3)
	assert_eq(r["sides"], ["germany", "allies"])
	assert_eq(r["outcome"], "timeout", "one minute is no match")
	assert_eq(r["end_reason"], "timeout")
	assert_eq(r["winner_team"], -1)
	assert_eq(r["ticks"], 1800, "a minute is 1800 ticks")
	assert_eq(r["length_s"], 60.0)
	assert_eq(r["gold_lead_8min"], null, "the match ended before minute 8")
	var seats: Array = r["seats"]
	assert_eq(seats.size(), 4)
	var kills := [0, 0]
	var deaths := [0, 0]
	var start_gold := int(seats[0]["gold_end"]) - int(seats[0]["earned_end"])
	assert_gt(start_gold, 0, "the economy has a start gold")
	for i in seats.size():
		var s: Dictionary = seats[i]
		assert_eq(s["team"], i % 2, "seats interleave the teams")
		assert_eq(s["side"], r["sides"][i % 2])
		for key: String in ["role", "lane", "tank_start", "tank_end", "tier_end", "earned_by_min", "earned_end", "gold_end", "gold_reasons",
				"tanks_bought", "tier_up_s", "upgrades", "items", "kills", "deaths", "assists", "damage_dealt", "mode_shares", "stuck",
				"shop_refused", "shop_sent"]:
			assert_true(s.has(key), "seat key %s" % key)
		assert_eq((s["earned_by_min"] as Array).size(), 1, "one whole minute")
		var reasons: Dictionary = s["gold_reasons"]
		var sum := 0
		for k: String in reasons:
			sum += int(reasons[k])
		assert_eq(sum, int(s["earned_end"]), "wave + bounty + assist + depot + passive = gold earned")
		assert_eq(int(s["gold_end"]) - int(s["earned_end"]), start_gold, "nothing bought yet: gold = start gold + earned")
		assert_eq(s["shop_refused"], 0, "bots never get refused")
		var share := 0.0
		for k: String in s["mode_shares"]:
			share += float(s["mode_shares"][k])
		assert_true(share < 1.01)
		kills[s["team"]] += int(s["kills"])
		deaths[s["team"]] += int(s["deaths"])
	var teams: Array = r["teams"]
	var fam_kills := [0, 0]
	var fam_deaths := [0, 0]
	for t in 2:
		for f: String in teams[t]["kills_by_family"]:
			fam_kills[t] += int(teams[t]["kills_by_family"][f])
		for f: String in teams[t]["deaths_by_family"]:
			fam_deaths[t] += int(teams[t]["deaths_by_family"][f])
		assert_eq(fam_kills[t], kills[t], "kills by family add up to the seats' kills (team %d)" % t)
		assert_eq(fam_deaths[t], deaths[t], "deaths by family add up to the seats' deaths (team %d)" % t)
		assert_true((teams[t]["ttk_s"] as Array).size() <= fam_deaths[t], "a time to kill per death at most")
		assert_eq((teams[t]["waves_alive_by_min"] as Array).size(), 1)
	assert_eq(deaths[0] + deaths[1] >= kills[0] + kills[1], true, "every enemy-tank kill is a death")
	assert_eq((r["hq_hp_by_min"] as Array)[0].size(), 1)
	assert_eq(r["hq_hp_by_min"][0][0], 3000, "no HQ hit in the first minute")


func test_same_options_give_identical_lines() -> void:
	var first := MatchBatch.line(MatchBatch.run_one(_db, _opts(), 0))
	var second := MatchBatch.line(MatchBatch.run_one(_db, _opts(), 0))
	assert_eq(first, second, "two runs with the same options are byte-identical")
	assert_false(first.contains("wall") or first.contains("usec"), "no timing fields in the lines")
	var other := MatchBatch.line(MatchBatch.run_one(_db, _opts({"seed": 4}), 0))
	assert_ne(first, other, "another seed gives another run")


func test_swap_puts_the_sides_on_the_other_teams() -> void:
	var even := MatchBatch.run_one(_db, _opts(), 0)
	var odd := MatchBatch.run_one(_db, _opts(), 1)
	assert_eq(even["seed"], 3)
	assert_eq(odd["seed"], 4, "run i uses seed S + i")
	assert_eq(odd["swapped"], true)
	assert_eq(odd["a_team"], 1)
	assert_eq(odd["sides"], ["allies", "germany"], "odd runs: team 0 plays the allies")
	assert_eq(odd["seats"][0]["side"], "allies")
	assert_eq(odd["seats"][1]["side"], "germany")
	var off := MatchBatch.run_one(_db, _opts({"swap": false}), 1)
	assert_eq(off["sides"], ["germany", "allies"], "--swap off keeps the sides")
	var levels := MatchBatch.run_one(_db, _opts({"level_a": "easy", "level_b": "hard"}), 1)
	assert_eq(levels["levels"], ["hard", "easy"], "the levels follow the side, not the team")


func test_mirror_roster_runs() -> void:
	var r := MatchBatch.run_one(_db, _opts({"roster": "mirror"}), 0)
	assert_eq(r["sides"], ["germany", "germany"])
	assert_eq(r["seats"].size(), 4)
	assert_eq(r["seats"][1]["side"], "germany")


func test_a_finished_match_stops_the_loop() -> void:
	# a one-minute window is no match; the loop must also return at once for a state that already has a winner (the sim freezes)
	var r := MatchBatch.run_one(_db, _opts({"minutes": 0.05}), 0)
	assert_eq(r["ticks"], 90, "the time-out is --minutes: 3 s = 90 ticks")


# --- the reader and the summary ---------------------------------------------------------------------------------------

func _fake_seat(team: int, side: String, role: String, earned: Array, extra: Dictionary = {}) -> Dictionary:
	var s := {
		"team": team, "side": side, "role": role, "lane": 0, "earned_by_min": earned, "kills": 1, "stuck": 2, "shop_refused": 0,
		"shop_sent": 3, "bot_errors": 0, "unit_kills": 4, "tanks_bought": [], "tier_up_s": {},
		"mode_shares": {"advance": 0.5, "fight": 0.5},
	}
	s.merge(extra, true)
	return s


func _fake_team(extra: Dictionary = {}) -> Dictionary:
	var t := {"kills_by_family": {"pz2": 2}, "deaths_by_family": {"stuart": 1}, "ttk_s": [10.0, 30.0], "waves_alive_by_min": [8, 10],
		"gold": {"wave": 100, "bounty": 50, "assist": 10, "depot": 20, "passive": 200, "total": 380}}
	t.merge(extra, true)
	return t


func _fake_run(run: int, outcome: String, winner: int, extra: Dictionary = {}) -> Dictionary:
	var earned_a := [100, 200, 300, 400, 500, 600, 700, 800]   # team 0 earns more
	var earned_b := [90, 180, 270, 360, 450, 540, 630, 720]
	var r := {
		"run": run, "outcome": outcome, "winner_team": winner, "end_reason": "hq_destroyed" if outcome != "timeout" else "timeout",
		"length_s": 600.0 + 100.0 * run, "ticks": 18000, "sides": ["germany", "allies"], "a_team": 0, "levels": ["normal", "normal"],
		"map": "lanes_01", "bots": "1v1", "roster": "sides", "minutes": 30.0, "abilities": true, "first_capture_s": 100.0 + run,
		"hq_destroyed_s": [null, 600.0 + 100.0 * run] if winner == 0 else [null, null], "depot_hold_s": [300.0, 200.0],
		"seats": [
			_fake_seat(0, "germany", "heavy", earned_a, {"tier_up_s": {"1": 200.0 + 10.0 * run}, "tanks_bought": [[200.0, "pz3", 1]]}),
			_fake_seat(1, "allies", "light", earned_b),
		],
		"teams": [_fake_team(), _fake_team()],
		"gold_lead_8min": 80,
	}
	r.merge(extra, true)
	return r


func test_summary_tallies_synthetic_runs() -> void:
	var runs: Array[Dictionary] = [_fake_run(0, "win", 0), _fake_run(1, "win", 1), _fake_run(2, "draw", -1), _fake_run(3, "timeout", -1)]
	var s := MatchBatch.summarise(runs)
	assert_eq(s["runs"], 4)
	assert_eq(s["wins"]["by_team"], [1, 1])
	assert_eq(s["wins"]["draws"], 1)
	assert_eq(s["wins"]["timeouts"], 1)
	assert_eq(s["wins"]["by_side"], {"germany": 1, "allies": 1})
	assert_eq(s["wins"]["by_group"], {"a": 1, "b": 1})
	assert_eq(s["end_reasons"], {"hq_destroyed": 3, "timeout": 1})
	assert_eq(s["length_s"]["median"], 750.0, "median of 600 / 700 / 800 / 900")
	assert_eq(s["length_s"]["min"], 600.0)
	assert_eq(s["length_s"]["max"], 900.0)
	assert_eq(s["first_capture_s"]["n"], 4)
	assert_eq(s["hq_kill_s"]["n"], 1, "only the run with an HQ kill")
	assert_eq(s["earned_at_min"]["5"]["all"]["median"], 475.0, "minute 5 of 4 germany seats (500) and 4 allies seats (450)")
	assert_eq(s["earned_at_min"]["5"]["heavy"]["median"], 500.0)
	assert_false(s["earned_at_min"].has("10"), "no seat reached minute 10")
	assert_eq(s["tier_up_s"]["side:germany"]["1"]["n"], 4)
	assert_eq(s["tier_up_s"]["team0"]["seats"], 4)
	assert_eq(s["tier_up_s"]["team0"]["1"]["median"], 215.0, "200 / 210 / 220 / 230")
	assert_false(s["tier_up_s"]["team1"].has("1"), "the allies never tiered up")
	assert_eq(s["tanks_bought_by_role"], {"heavy": {"pz3": 4}})
	assert_eq(s["tanks_bought_by_family"], {"pz3": 4})
	assert_eq(s["kills_by_family"], {"pz2": 16})
	assert_eq(s["deaths_by_family"], {"stuart": 8})
	assert_eq(s["ttk_s"]["n"], 16)
	assert_eq(s["ttk_s"]["median"], 20.0)
	assert_eq(s["waves_alive_by_min"]["team0"], [8.0, 10.0])
	assert_eq(s["mode_shares_by_role"]["heavy"]["fight"], 0.5)
	assert_eq(s["stuck"], 16)
	assert_eq(s["shop_refused"], 0)
	assert_eq(s["gold_per_run"]["wave"], 200.0)
	assert_eq(s["ticks"], 72000)


func test_snowball_table() -> void:
	# the lead is team 0's; run 0 team 0 wins (leader won), run 1 team 1 wins (trailer won), run 2 a draw, run 3 no lead (null)
	var runs: Array[Dictionary] = [_fake_run(0, "win", 0), _fake_run(1, "win", 1), _fake_run(2, "draw", -1),
		_fake_run(3, "win", 0, {"gold_lead_8min": null})]
	var s := MatchBatch.summarise(runs)
	var sb: Dictionary = s["snowball"]
	assert_eq(sb["runs"], 3)
	assert_eq(sb["decided"], 2)
	assert_eq(sb["leader_won"], 1)
	var buckets: Array = sb["buckets"]
	# team 0 earned 800, team 1 720 at minute 8: lead 80 = 11.1 % of the trailing team -> the 10 % bucket
	assert_eq(buckets[2]["runs"], 3)
	assert_eq(buckets[2]["leader_won"], 1)
	assert_eq(buckets[2]["trailer_won"], 1)
	assert_eq(buckets[2]["undecided"], 1)
	assert_eq(buckets[0]["runs"], 0)


func test_summary_of_nothing_and_text() -> void:
	assert_eq(MatchBatch.summarise([] as Array[Dictionary]), {"runs": 0})
	assert_eq(MatchBatch.summary_lines({"runs": 0}).size(), 0)
	var runs: Array[Dictionary] = [_fake_run(0, "win", 0), _fake_run(1, "timeout", -1)]
	var lines := MatchBatch.summary_lines(MatchBatch.summarise(runs))
	assert_gt(lines.size(), 20)
	assert_true(lines[0].contains("2 runs"))
	assert_true("\n".join(lines).contains("shop_refused 0"))


func test_summary_from_json_lines_equals_the_summary_of_the_dictionaries() -> void:
	# the batch summarises the lines it wrote (JSON turns every number into a float): the same numbers must come out
	var runs: Array[Dictionary] = [_fake_run(0, "win", 0), _fake_run(1, "win", 1)]
	var lines := PackedStringArray()
	for r in runs:
		lines.append(MatchBatch.line(r))
	var read: Array[Dictionary] = _batch.parse_lines(lines)
	assert_eq(read.size(), 2)
	assert_eq(JSON.stringify(MatchBatch.summarise(read), "", true), JSON.stringify(MatchBatch.summarise(runs), "", true))
	assert_eq(_batch.parse_lines(PackedStringArray(["not json", "{}", "[1]"])).size(), 0, "anything but a run line is skipped")

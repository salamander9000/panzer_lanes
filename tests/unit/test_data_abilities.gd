extends GutTest
## data/abilities.json, crew.json, ai/abilities.json, ai/builds.json: loading, the schema checks, the cross references (role Q
## ids, tank E ids through the legacy ids, skills, conditions), and the seat crew checks of [method Match.check_setup].
## Bad data is built by copying the valid fixture into user:// and mutating one file (as test_data_db.gd does).

const FIXTURE := "res://tests/fixtures/data_valid"
const PZ := "tanks/germany/test_pz.json"

var _tmp_dirs: Array[String] = []


func after_each() -> void:
	for dir in _tmp_dirs:
		_remove_recursive(dir)
	_tmp_dirs.clear()
	SimTestUtil.cleanup()


func _copy_fixture() -> String:
	var dst := SimTestUtil.tmp_path("pl_test_ability_data_%d" % _tmp_dirs.size())
	_remove_recursive(dst)
	_copy_recursive(FIXTURE, dst)
	_tmp_dirs.append(dst)
	return dst


func _copy_recursive(src: String, dst: String) -> void:
	DirAccess.make_dir_recursive_absolute(dst)
	for file in DirAccess.get_files_at(src):
		DirAccess.copy_absolute(src + "/" + file, dst + "/" + file)
	for sub in DirAccess.get_directories_at(src):
		_copy_recursive(src + "/" + sub, dst + "/" + sub)


func _remove_recursive(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for file in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir + "/" + file)
	for sub in DirAccess.get_directories_at(dir):
		_remove_recursive(dir + "/" + sub)
	DirAccess.remove_absolute(dir)


func _load_mutated(rel: String, mutate: Callable) -> PackedStringArray:
	var dir := _copy_fixture()
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/" + rel))
	mutate.call(d)
	var f := FileAccess.open(dir + "/" + rel, FileAccess.WRITE)
	f.store_string(JSON.stringify(d, "  "))
	f.close()
	return DataDB.new().load_dir(dir)


func _assert_error(errors: PackedStringArray, parts: Array) -> void:
	for e in errors:
		var all := true
		for part: String in parts:
			if not e.contains(part):
				all = false
				break
		if all:
			pass_test("found")
			return
	fail_test("expected an error with %s in %s" % [parts, errors])


# --- loading ---------------------------------------------------------------------------------------------------

func test_the_files_load_and_the_accessors_return_them() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir(FIXTURE), PackedStringArray())
	assert_true(db.has_abilities())
	assert_true(db.has_crew())
	assert_eq(db.abilities()["id"], "abilities")
	assert_eq(db.crew()["max_level"], 10.0)
	assert_true(db.abilities()["abilities"].has("sprint"))
	assert_eq(db.ai("abilities")["rules"]["sprint"]["when"], "retreating")
	assert_true(db.ai("builds")["builds"].has("medium"))
	assert_eq(db.crew()["skills"]["fast_loader"]["ranks"]["reload_mult"][2], 0.88)


func test_a_data_dir_without_the_files_is_valid() -> void:
	var dir := _copy_fixture()
	for f in ["abilities.json", "crew.json", "ai/abilities.json", "ai/builds.json"]:
		DirAccess.remove_absolute(dir + "/" + f)
	var db := DataDB.new()
	assert_eq(db.load_dir(dir), PackedStringArray())
	assert_false(db.has_abilities())
	assert_eq(db.abilities(), {})
	var m := Match.new(db, _setup(), 1)
	assert_eq(m.errors.size(), 0)
	assert_eq(m.defs[0].ability_q, "", "no ability data: no abilities")
	var c := TankCommand.make()
	c.ability = "Q"
	var ev := m.step({0: c})
	assert_eq(SimTestUtil.of_type(ev, &"ability_refused")[0].data["reason"], "no_ability")


func test_the_live_data_loads_and_every_tank_e_resolves() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	var rules := SimRules.from_dicts(db.rules("sim"), db.rules("armour"))
	assert_eq(TankDef.compose(db, "m4_75", {}, rules).ability_e, "stabilizer", "the stock configuration's E")
	assert_eq(TankDef.compose(db, "m4_75", {"configuration": "gun_76"}, rules).ability_e, "stabilizer", "HVAP is a round of the 76 mm now, its E is the placeholder (progression overhaul)")
	assert_eq(TankDef.compose(db, "m4_75", {}, rules).ability_q, "smoke_screen")
	assert_eq(TankDef.compose(db, "pz4g", {}, rules).ability_e, "quick_lay")
	assert_eq(TankDef.compose(db, "pz4g", {"configuration": "long_75"}, rules).ability_e, "vision_port_shot")
	assert_eq(TankDef.compose(db, "pz4g", {"configuration": "howitzer_105"}, rules).ability_e, "deploy",
			"the Pz IV howitzer deploys (ADR 0051; demo_shot is gone)")
	assert_false(db.abilities()["legacy_ids"].has("demo_shot"), "the demo_shot spelling is removed with the ability")
	assert_false(db.abilities()["abilities"].has("demolition_shot"))
	assert_eq(db.abilities()["legacy_ids"], {}, "no legacy spelling is used any more (apcr_burst is gone); the mechanism stays")
	assert_eq(TankDef.compose(db, "tiger1", {}, rules).ability_q, "brace")


# --- abilities.json --------------------------------------------------------------------------------------------

func test_the_demolition_shot_has_no_implementation_any_more() -> void:
	var errors := _load_mutated("abilities.json", func(d: Dictionary) -> void:
		d["abilities"]["demolition_shot"] = {"name": "Demolition Shot", "slot": "E", "effect": "prepared_shot", "implemented": true,
			"cooldown_s": 28, "params": {"window_s": 8, "emplacement_damage_mult": 1.5}})
	_assert_error(errors, ["abilities.json", "abilities.demolition_shot", "marked implemented but the sim has no implementation for 'demolition_shot'"])


func test_abilities_file_checks() -> void:
	var errors := _load_mutated("abilities.json", func(d: Dictionary) -> void: d.erase("stationary"))
	_assert_error(errors, ["abilities.json", "stationary", "missing required key"])
	errors = _load_mutated("abilities.json", func(d: Dictionary) -> void: d["role_q"]["td"] = "nope")
	_assert_error(errors, ["role_q.td", "unknown ability id"])
	errors = _load_mutated("abilities.json", func(d: Dictionary) -> void: d["role_q"]["heavy"] = "quick_lay")
	_assert_error(errors, ["role_q.heavy", "not a Q ability"])
	errors = _load_mutated("abilities.json", func(d: Dictionary) -> void: d["role_q"].erase("support"))
	_assert_error(errors, ["role_q.support", "missing role"])
	errors = _load_mutated("abilities.json", func(d: Dictionary) -> void: d["legacy_ids"]["old"] = "nope")
	_assert_error(errors, ["legacy_ids.old", "unknown ability id"])
	errors = _load_mutated("abilities.json", func(d: Dictionary) -> void: d["abilities"]["sprint"]["params"].erase("duration_s"))
	_assert_error(errors, ["abilities.sprint.params.duration_s", "missing required key"])
	errors = _load_mutated("abilities.json", func(d: Dictionary) -> void: d["abilities"]["sprint"]["cooldown_s"] = 0)
	_assert_error(errors, ["abilities.sprint.cooldown_s", "must be > 0"])
	errors = _load_mutated("abilities.json", func(d: Dictionary) -> void: d["abilities"]["sprint"]["slot"] = "F")
	_assert_error(errors, ["abilities.sprint.slot", "not one of"])
	errors = _load_mutated("abilities.json", func(d: Dictionary) -> void: d["abilities"]["sprint"]["effect"] = "magic")
	_assert_error(errors, ["abilities.sprint.effect", "not one of"])
	errors = _load_mutated("abilities.json", func(d: Dictionary) -> void:
		d["abilities"]["wizardry"] = {"name": "x", "slot": "E", "effect": "buff", "implemented": true, "cooldown_s": 5, "params": {}})
	_assert_error(errors, ["abilities.wizardry", "no implementation"])
	errors = _load_mutated("abilities.json", func(d: Dictionary) -> void: d["statuses"]["blinded"].erase("blind_sight_m"))
	_assert_error(errors, ["statuses.blinded.blind_sight_m", "missing required key"])


func test_a_tanks_e_must_be_a_known_e_ability() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["configurations"][0]["abilities"]["E"] = "test_ability")
	_assert_error(errors, [PZ, "configurations[0].abilities.E", "unknown ability 'test_ability'"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["configurations"][0]["abilities"]["E"] = "sprint")
	_assert_error(errors, [PZ, "configurations[0].abilities.E", "not an E ability"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["configurations"][0]["abilities"]["E"] = "apcr_burst")
	assert_eq(errors, PackedStringArray(), "a legacy id of the fixture's legacy_ids maps to hvap")
	# a tank without configurations (the implicit stock one) keeps its own `abilities`
	errors = _load_mutated("tanks/germany/test_jagd.json", func(d: Dictionary) -> void: d["abilities"] = {"E": "test_ability"})
	_assert_error(errors, ["test_jagd.json", "abilities.E", "unknown ability 'test_ability'"])


func test_every_configurations_e_must_be_a_known_e_ability() -> void:
	var family := "tanks/germany/test_family.json"
	var errors := _load_mutated(family, func(d: Dictionary) -> void: d["configurations"][0]["abilities"]["E"] = "nope")
	_assert_error(errors, [family, "configurations[0].abilities.E", "unknown ability 'nope'"])
	errors = _load_mutated(family, func(d: Dictionary) -> void: d["configurations"][1]["abilities"]["E"] = "sprint")
	_assert_error(errors, [family, "configurations[1].abilities.E", "not an E ability"])
	# a planned configuration is checked too
	errors = _load_mutated(family, func(d: Dictionary) -> void:
		for c: Dictionary in d["configurations"]:
			if c.get("planned") is bool and c["planned"]:
				c["abilities"] = {"E": "nope"})
	_assert_error(errors, [family, ".abilities.E", "unknown ability 'nope'"])


func test_a_configuration_without_e_falls_back_to_the_family_e_and_the_config_wins() -> void:
	var rules_data := DataDB.new()
	rules_data.load_dir(FIXTURE)
	var ar := AbilityRules.from_db(rules_data, 30.0)
	assert_eq(ar.e_for_config({"abilities": {"E": "hvap"}}, {"abilities": {"E": "quick_lay"}}), "hvap", "the configuration's E wins")
	assert_eq(ar.e_for_config({}, {"abilities": {"E": "quick_lay"}}), "quick_lay", "none on the configuration: the family's")
	assert_eq(ar.e_for_config({"abilities": {"E": "apcr_burst"}}), "hvap", "legacy id mapped")
	assert_eq(ar.e_for_config({}), "", "no E at all")


# --- crew.json -------------------------------------------------------------------------------------------------

func test_crew_file_checks() -> void:
	var errors := _load_mutated("crew.json", func(d: Dictionary) -> void: (d["xp_to_next"] as Array).pop_back())
	_assert_error(errors, ["crew.json", "xp_to_next", "needs max_level - 1 = 9 entries"])
	errors = _load_mutated("crew.json", func(d: Dictionary) -> void: d["max_level"] = 12)
	_assert_error(errors, ["xp_to_next", "needs max_level - 1 = 11 entries"])
	errors = _load_mutated("crew.json", func(d: Dictionary) -> void: d["skills"]["mobility"]["ranks"]["turn_mult"] = [1.03, 1.06])
	_assert_error(errors, ["skills.mobility.ranks.turn_mult", "same length"])
	errors = _load_mutated("crew.json", func(d: Dictionary) -> void: d["skills"]["fast_loader"]["ranks"]["reload_mult"] = [0.9, 0.8, 0.7, 0.6])
	_assert_error(errors, ["skills.fast_loader.ranks.reload_mult", "1..3"])
	errors = _load_mutated("crew.json", func(d: Dictionary) -> void: d["skills"]["fast_loader"]["ranks"]["reload_mult"] = [])
	_assert_error(errors, ["skills.fast_loader.ranks.reload_mult", "1..3"])
	errors = _load_mutated("crew.json", func(d: Dictionary) -> void: d["skills"]["fast_loader"]["ranks"]["bogus"] = [1.0])
	_assert_error(errors, ["skills.fast_loader.ranks.bogus", "unknown stat"])
	errors = _load_mutated("crew.json", func(d: Dictionary) -> void: d["skills"]["fast_loader"]["member"] = "cook")
	_assert_error(errors, ["skills.fast_loader.member", "not one of"])
	errors = _load_mutated("crew.json", func(d: Dictionary) -> void: d["skills"]["drill"]["abilities"] = ["nope"])
	_assert_error(errors, ["skills.drill.abilities", "unknown ability id"])
	errors = _load_mutated("crew.json", func(d: Dictionary) -> void: d["offer_count"] = 0)
	_assert_error(errors, ["offer_count"])


# --- ai files --------------------------------------------------------------------------------------------------

func test_ai_ability_rules_checks() -> void:
	var errors := _load_mutated("ai/abilities.json", func(d: Dictionary) -> void: d["rules"]["nope"] = {"when": "never"})
	_assert_error(errors, ["ai/abilities.json", "rules.nope", "unknown ability id"])
	errors = _load_mutated("ai/abilities.json", func(d: Dictionary) -> void: d["rules"]["sprint"]["when"] = "tuesday")
	_assert_error(errors, ["rules.sprint.when", "unknown condition"])
	errors = _load_mutated("ai/abilities.json", func(d: Dictionary) -> void: d["rules"]["sprint"].erase("hp_frac"))
	_assert_error(errors, ["rules.sprint.hp_frac", "missing required key"])
	errors = _load_mutated("ai/abilities.json", func(d: Dictionary) -> void: d["rules"]["sprint"]["extra"] = 1)
	_assert_error(errors, ["rules.sprint.extra", "unknown parameter"])
	errors = _load_mutated("ai/abilities.json", func(d: Dictionary) -> void: d["rules"]["sprint"]["hp_frac"] = 1.5)
	_assert_error(errors, ["rules.sprint.hp_frac", "between 0 and 1"])


func test_the_2_6_ability_conditions_validate_with_their_parameters() -> void:
	var good := _load_mutated("ai/abilities.json", func(d: Dictionary) -> void:
		var r: Dictionary = d["rules"]
		r["sprint"] = {"when": "withdrawing", "hp_frac": 0.5, "recent_s": 2.0, "min_goal_m": 15}
		r["brace"] = {"when": "hit_recently", "recent_s": 2.0}
		r["ambush"] = {"when": "holding_spot"}
		r["hvap"] = {"when": "hvap_needed", "reload_left_s": 0.5}
		r["precision_shot"] = {"when": "precise_shot", "reload_left_s": 0.5, "min_range_m": 55}
		r["steady_advance"] = {"when": "advancing", "reload_left_s": 0.5})
	assert_eq(good, PackedStringArray())
	var errors := _load_mutated("ai/abilities.json", func(d: Dictionary) -> void:
		d["rules"]["precision_shot"] = {"when": "precise_shot", "reload_left_s": 0.5})
	_assert_error(errors, ["rules.precision_shot.min_range_m", "missing required key"])
	errors = _load_mutated("ai/abilities.json", func(d: Dictionary) -> void:
		d["rules"]["sprint"] = {"when": "withdrawing", "hp_frac": 0.5, "recent_s": 2.0})
	_assert_error(errors, ["rules.sprint.min_goal_m", "missing required key"])


func test_the_sidestep_keys_are_checked() -> void:
	for key in ["line_block_s", "unblock_step_m", "unblock_max_m", "unblock_angles", "unblock_commit_s"]:
		var errors := _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["brain"].erase(key))
		_assert_error(errors, ["brain.%s" % key, "missing required key"])
	var errors := _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["brain"]["line_block_s"] = 0)
	_assert_error(errors, ["brain.line_block_s", "must be > 0"])
	errors = _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["brain"]["unblock_commit_s"] = 0)
	_assert_error(errors, ["brain.unblock_commit_s", "must be > 0"])
	errors = _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void:
		d["brain"]["unblock_step_m"] = 10
		d["brain"]["unblock_max_m"] = 5)
	_assert_error(errors, ["brain.unblock_max_m", "must not be below brain.unblock_step_m"])
	errors = _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void:
		d["brain"]["unblock_step_m"] = 5
		d["brain"]["unblock_max_m"] = 5)
	assert_eq(errors, PackedStringArray(), "equal is one ring")
	errors = _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["brain"]["unblock_angles"] = 0)
	_assert_error(errors, ["brain.unblock_angles", "must be >= 1"])


func test_the_2_6_difficulty_keys_and_arc_classes_are_checked() -> void:
	var errors := _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["levels"]["normal"].erase("cover_reload_frac"))
	_assert_error(errors, ["levels.normal.cover_reload_frac", "missing required key"])
	errors = _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["brain"].erase("push_score"))
	_assert_error(errors, ["brain.push_score", "missing required key"])
	errors = _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["brain"]["arc_classes"]["lob"].erase("stand_m"))
	_assert_error(errors, ["brain.arc_classes.lob.stand_m", "missing required key"])
	errors = _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["brain"]["arc_classes"]["lob"]["stand_m"] = 99)
	_assert_error(errors, ["brain.arc_classes.lob.stand_m", "between range_lo_m and range_hi_m"])
	errors = _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["brain"]["arc_classes"] = {})
	_assert_error(errors, ["brain.arc_classes", "at least one class"])
	errors = _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["brain"]["arc_gun_speed_mps"] = 400)
	_assert_error(errors, ["brain.arc_classes", "must reach brain.arc_gun_speed_mps"])
	assert_eq(_load_mutated("ai/difficulty.json", func(_d: Dictionary) -> void: pass), PackedStringArray())


func test_ai_builds_checks() -> void:
	var errors := _load_mutated("ai/builds.json", func(d: Dictionary) -> void: d["builds"]["medium"].append("nope"))
	_assert_error(errors, ["ai/builds.json", "builds.medium", "unknown skill id"])
	errors = _load_mutated("ai/builds.json", func(d: Dictionary) -> void: d["builds"]["medium"].append("relay"))
	_assert_error(errors, ["builds.medium", "not implemented"])
	errors = _load_mutated("ai/builds.json", func(d: Dictionary) -> void: d["builds"].erase("td"))
	_assert_error(errors, ["builds.td", "missing role"])
	errors = _load_mutated("ai/builds.json", func(d: Dictionary) -> void: d["builds"]["pilot"] = [])
	_assert_error(errors, ["builds.pilot", "unknown role"])


# --- seat crew (Match.check_setup) -----------------------------------------------------------------------------

func _setup() -> MatchSetup:
	var s := MatchSetup.new()
	s.map_id = "test_arena"
	s.start = "headon"
	s.add_seat(0, "test_pz")
	s.add_seat(1, "test_sherman")
	return s


func _db() -> DataDB:
	var db := DataDB.new()
	assert_eq(db.load_dir(FIXTURE), PackedStringArray())
	return db


func test_seat_crew_defaults_and_valid_values() -> void:
	var db := _db()
	var s := _setup()
	assert_eq(Match.check_setup(db, s), PackedStringArray())
	s.set_seat_crew(0, 5, {"fast_loader": 2, "eagle_eye": 2})
	s.set_seat_crew(1, 10, {"fast_loader": 3, "steady_aim": 3, "mobility": 3})
	assert_eq(Match.check_setup(db, s), PackedStringArray(), "ranks spent == level - 1 is fine")
	var m := Match.new(db, s, 1)
	assert_eq(m.state.tanks[0].crew.level, 5)
	assert_eq(m.state.tanks[0].crew.ranks, {"fast_loader": 2, "eagle_eye": 2})
	assert_eq(m.state.tanks[1].crew.level, 10)
	assert_eq(MatchSetup.new().abilities_enabled, true)
	assert_eq(MatchSetup.new().crew_xp, false)
	var plain := Match.new(db, _setup(), 1)
	assert_eq(plain.state.tanks[0].crew.level, 1)
	assert_true(plain.state.abilities_enabled)
	assert_false(plain.state.crew_xp)


func test_seat_crew_errors() -> void:
	var db := _db()
	for case: Array in [
			[0, {}, "crew level must be a whole number 1..10"],
			[11, {}, "crew level must be a whole number 1..10"],
			[3, {"nope": 1}, "unknown skill 'nope'"],
			[5, {"relay": 1}, "not implemented"],
			[9, {"fast_loader": 4}, "rank must be 1..3"],
			[9, {"fast_loader": 0}, "rank must be 1..3"],
			[3, {"fast_loader": 2, "steady_aim": 1}, "3 ranks spent but level 3 allows 2"],
			[1, {"fast_loader": 1}, "1 ranks spent but level 1 allows 0"]]:
		var s := _setup()
		s.set_seat_crew(1, case[0], case[1])
		var errors := Match.check_setup(db, s)
		var found := false
		for e in errors:
			if e.contains(case[2]):
				found = true
		assert_true(found, "%s -> %s" % [str(case), errors])
		assert_gt(Match.new(db, s, 1).errors.size(), 0, "the match is not built")


func test_the_new_state_is_part_of_the_hash() -> void:
	var db := _db()
	var a := Match.new(db, _setup(), 1)
	var base := a.state_hash()
	assert_eq(Match.new(db, _setup(), 1).state_hash(), base)
	var cases: Dictionary = {
		"crew level": func(m: Match) -> void: m.state.tanks[0].crew.level = 2,
		"crew rank": func(m: Match) -> void: m.state.tanks[0].crew.ranks["fast_loader"] = 1,
		"status": func(m: Match) -> void: m.state.tanks[0].statuses.append(StatusState.make("brace", 0, 5, 0, "brace")),
		"cooldown": func(m: Match) -> void: m.state.tanks[0].cooldowns["smoke"] = 7,
		"immunity": func(m: Match) -> void: m.state.tanks[0].immune_until["blinded"] = 9,
		"heal accum": func(m: Match) -> void: m.state.tanks[0].heal_accum = 0.5,
		"last combat": func(m: Match) -> void: m.state.tanks[0].last_combat_tick = 3,
		"smoke": func(m: Match) -> void: m.state.smokes.append(SmokeArea.make(0, 0, 0, Vector2.ONE, 5.0, 1, 9)),
		"offer": func(m: Match) -> void: m.state.tanks[0].crew.offers.append("fast_loader"),
	}
	for key: String in cases:
		var m := Match.new(db, _setup(), 1)
		(cases[key] as Callable).call(m)
		assert_ne(m.state_hash(), base, key)
	# dictionaries hash in sorted key order: insertion order must not matter
	var x := Match.new(db, _setup(), 1)
	var y := Match.new(db, _setup(), 1)
	x.state.tanks[0].cooldowns["a"] = 1
	x.state.tanks[0].cooldowns["b"] = 2
	y.state.tanks[0].cooldowns["b"] = 2
	y.state.tanks[0].cooldowns["a"] = 1
	assert_eq(x.state_hash(), y.state_hash())

extends GutTest
## The tank sandbox's choices ([SandboxSettings], roadmap 2.5): defaults, the mapping to a [MatchSetup], every combination
## the setters can reach is valid (TankConfigs + Match.check_setup), invalid picks are refused, configuration changes reset
## the gun, the skill cap (ranks spent <= level - 1) and that the readout texts carry the numbers of the data files.

const FIXTURE := "res://tests/fixtures/data_valid"

var _db: DataDB   # the live data: content tests (marked `live data on purpose`) and tests of what the data files say, whatever they say
var _snap: DataDB   # the frozen snapshot (tests/fixtures/data_snapshot): the rule tests; the numbers and ids they pin stay as written
var _fx: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	_snap = EconomyTestUtil.snapshot_db()
	_fx = DataDB.new()
	assert_eq(_fx.load_dir(FIXTURE), PackedStringArray())


func _setup_for(s: SandboxSettings) -> MatchSetup:
	var setup := MatchSetup.new()
	setup.map_id = "duel_arena"
	setup.start = "headon"
	s.apply_to_setup(setup)
	return setup


func _seat(tank: String, db: DataDB = null) -> SandboxSettings.Seat:
	var seat := SandboxSettings.Seat.new()
	SandboxSettings.set_tank(db if db != null else _db, seat, tank)
	return seat


# --- defaults and the mapping ---------------------------------------------------------------------------------------

func test_defaults_follow_the_data() -> void:
	var db := _snap   # rule: the defaults are what duel.json / sandbox.json say (the snapshot's: L/48 pz4g, M3 m4_75)
	var s := SandboxSettings.defaults(db)
	var duel: Dictionary = db.view("duel")
	assert_eq(s.player.tank_id, duel["default_player_tank"])
	assert_eq(s.bot.tank_id, duel["default_target_tank"])
	assert_eq(s.player.loadout(), {"configuration": "long_75", "gun": "kwk40_l48"}, "pz4g: the duel's default loadout")
	assert_eq(s.bot.loadout(), {"configuration": "gun_75", "gun": "m3_75"})
	assert_eq(s.pen_spread_frac_on, float(duel["sandbox_pen_spread_frac"]))
	assert_true(s.pen_spread, "pen spread starts on (B081)")
	assert_eq(s.pen_spread_frac(), s.pen_spread_frac_on)
	s.pen_spread = false
	assert_eq(s.pen_spread_frac(), 0.0, "switch off = 0")
	assert_eq(s.abilities_enabled, bool(db.view("sandbox")["abilities_enabled"]))
	assert_eq(s.bot_abilities, bool(db.view("sandbox")["bot_abilities"]))
	assert_false(s.crew_xp, "no XP in the sandbox")
	assert_eq(s.player.level, int(db.view("sandbox")["crew_level"]))


func test_apply_to_setup_maps_seats_loadouts_and_crews() -> void:
	var s := SandboxSettings.defaults(_snap)
	SandboxSettings.set_level(_snap, s.player, 6)
	SandboxSettings.set_rank(_snap, s.player, "fast_loader", 3)
	SandboxSettings.set_rank(_snap, s.player, "eagle_eye", 2)
	SandboxSettings.set_level(_snap, s.bot, 4)
	s.abilities_enabled = false
	s.crew_xp = false
	var setup := _setup_for(s)
	assert_eq(setup.seats.size(), 2)
	assert_eq(setup.seats[0]["team"], 0)
	assert_eq(setup.seats[1]["team"], 1)
	assert_eq(setup.seats[0]["tank_id"], "pz4g")
	assert_eq(setup.seats[0]["loadout"], {"configuration": "long_75", "gun": "kwk40_l48"})
	assert_eq(setup.seats[0]["crew_level"], 6)
	assert_eq(setup.seats[0]["crew_ranks"], {"fast_loader": 3, "eagle_eye": 2})
	assert_eq(setup.seats[1]["tank_id"], "m4_75")
	assert_eq(setup.seats[1]["loadout"], {"configuration": "gun_75", "gun": "m3_75"})
	assert_eq(setup.seats[1]["crew_level"], 4)
	assert_eq(setup.seats[1]["crew_ranks"], {})
	assert_false(setup.abilities_enabled)
	assert_false(setup.crew_xp)
	assert_eq(Match.check_setup(_snap, setup), PackedStringArray())
	var m := Match.new(_snap, setup, 1)
	assert_eq(m.errors, PackedStringArray())
	assert_eq(m.state.tanks[0].crew.level, 6)


# retires with kits (progression overhaul 1)
# retires with engines (progression overhaul 1)
func test_apply_to_setup_carries_the_kit_and_engine() -> void:
	var s := SandboxSettings.defaults(_snap)
	SandboxSettings.set_kit(_snap, s.player, "pz4_schuerzen")
	SandboxSettings.set_engine(_snap, s.player, "pz4_hl120_tune")
	var setup := _setup_for(s)
	assert_eq(setup.seats[0]["loadout"], {"configuration": "long_75", "gun": "kwk40_l48", "kit": "pz4_schuerzen",
		"engine": "pz4_hl120_tune"})
	assert_eq(Match.check_setup(_snap, setup), PackedStringArray())
	var m := Match.new(_snap, setup, 1)
	assert_eq(m.errors, PackedStringArray())
	assert_eq(m.state.tanks[0].def.loadout["kit"], "pz4_schuerzen")


func test_pen_spread_on_applies_the_sandbox_value_and_off_writes_zero() -> void:
	var s := SandboxSettings.defaults(_db)
	var m := Match.new(_db, _setup_for(s), 1)
	assert_gt(float(_db.rules("armour")["pen_spread_frac"]), 0.0, "the data value is on by default, so off must override it")
	s.apply_to_match(m)
	assert_eq(m.rules.armour.pen_spread_frac, float(_db.view("duel")["sandbox_pen_spread_frac"]), "default: on")
	assert_eq(s.pen_spread_frac(), m.rules.armour.pen_spread_frac)
	s.pen_spread = false
	s.apply_to_match(m)
	assert_eq(m.rules.armour.pen_spread_frac, 0.0, "switch off writes 0 explicitly")
	s.pen_spread = true
	s.apply_to_match(m)
	assert_eq(m.rules.armour.pen_spread_frac, float(_db.view("duel")["sandbox_pen_spread_frac"]))


# --- every reachable combination is valid ---------------------------------------------------------------------------

## Walks the panel's choices for [param tank_id] through the setters (configuration, then gun, kit, engine) and checks each
## seat with [method TankConfigs.loadout_problems] and a whole setup with [method Match.check_setup]. Returns the count.
func _walk_all_combos(db: DataDB, tank_id: String) -> int:
	var count := 0
	var seat := SandboxSettings.Seat.new()
	SandboxSettings.set_tank(db, seat, tank_id)
	for cfg: Dictionary in SandboxSettings.configurations(db, tank_id):
		if not cfg["selectable"]:
			assert_false(SandboxSettings.set_configuration(db, seat, cfg["id"]), "planned %s refused" % cfg["id"])
			continue
		assert_true(SandboxSettings.set_configuration(db, seat, cfg["id"]))
		var ch := SandboxSettings.choices(db, tank_id, cfg["id"])
		var kits: PackedStringArray = [""]
		kits.append_array(ch["kits"])
		var engines: PackedStringArray = [""]
		engines.append_array(ch["engines"])
		for gun: String in ch["guns"]:
			for kit in kits:
				for engine in engines:
					assert_true(SandboxSettings.set_configuration(db, seat, cfg["id"]))
					assert_true(SandboxSettings.set_gun(db, seat, gun))
					assert_true(SandboxSettings.set_kit(db, seat, kit))
					assert_true(SandboxSettings.set_engine(db, seat, engine))
					var problems := TankConfigs.loadout_problems(db.tank(tank_id), seat.loadout())
					assert_eq(problems, PackedStringArray(), "%s %s" % [tank_id, str(seat.loadout())])
					var setup := MatchSetup.new()
					setup.map_id = "duel_arena"
					setup.start = "headon"
					setup.add_seat(0, tank_id, seat.loadout())
					setup.set_seat_crew(0, seat.level, seat.ranks)
					setup.add_seat(1, tank_id, {})
					assert_eq(Match.check_setup(db, setup), PackedStringArray(), "%s %s" % [tank_id, str(seat.loadout())])
					count += 1
	return count


## How many seats [method _walk_all_combos] has to visit on [param db]: the selectable configurations' guns x (kits + none) x (engines +
## none), counted from the tank file itself.
func _expected_combos(db: DataDB, tank_id: String) -> int:
	var t := db.tank(tank_id)
	var n := 0
	for c: Dictionary in TankConfigs.list(t):
		if TankConfigs.is_planned(c):
			continue
		var kits := 1
		var engines := 1
		for id in TankConfigs.family_ids(t, "kit"):
			if not (c.get("exclude_kits", []) as Array).has(id):
				kits += 1
		for id in TankConfigs.family_ids(t, "engine"):
			if not (c.get("exclude_engines", []) as Array).has(id):
				engines += 1
		n += TankConfigs.gun_ids(c).size() * kits * engines
	return n


# live data on purpose: every loadout the panel can reach on the shipped pz4g file is a valid seat (the count is the file's own)
func test_every_pz4g_combination_is_valid() -> void:
	var expected := _expected_combos(_db, "pz4g")
	assert_gt(expected, 0)
	assert_eq(_walk_all_combos(_db, "pz4g"), expected, "every configuration x gun x kit x engine of the file")


# live data on purpose: the same for the shipped m4_75 file
func test_every_m4_75_combination_is_valid() -> void:
	var expected := _expected_combos(_db, "m4_75")
	assert_gt(expected, 0)
	assert_eq(_walk_all_combos(_db, "m4_75"), expected, "every configuration x gun x kit x engine of the file")


# retires with kits (progression overhaul 1): the kit loop
# retires with engines (progression overhaul 1): the engine loop
func test_every_pz4g_combination_with_kits_and_engines_is_valid_on_the_snapshot() -> void:
	assert_gt(_walk_all_combos(_snap, "pz4g"), 10, "short 1 + long 2 + howitzer 1 guns x kits x engines")


# retires with kits (progression overhaul 1): the kit loop
# retires with engines (progression overhaul 1): the engine loop
func test_every_m4_75_combination_with_kits_and_engines_is_valid_on_the_snapshot() -> void:
	assert_gt(_walk_all_combos(_snap, "m4_75"), 10)


func test_other_duel_tanks_have_the_implicit_stock_configuration() -> void:
	for id in ["pz4h", "tiger1"]:
		assert_gt(_walk_all_combos(_db, id), 0, id)
	var cfgs := SandboxSettings.configurations(_db, "pz4h")
	assert_eq(cfgs.size(), 1)
	assert_eq(cfgs[0]["id"], "stock")
	# the Tiger I became a roster family (2026-12-02): its stock gun_88 plus the planned breakthrough preset
	var tiger := SandboxSettings.configurations(_db, "tiger1")
	assert_eq([tiger[0]["id"], tiger[0]["selectable"]], ["gun_88", true])
	assert_eq(tiger.size(), 2)
	assert_false(tiger[1]["selectable"], "breakthrough is planned")


func test_a_real_match_builds_for_a_sample_of_combinations() -> void:
	var s := SandboxSettings.defaults(_db)
	for cfg in ["short_75", "long_75", "howitzer_105"]:
		assert_true(SandboxSettings.set_configuration(_db, s.player, cfg))
		var m := Match.new(_db, _setup_for(s), 1)
		assert_eq(m.errors, PackedStringArray(), cfg)
		assert_eq(m.state.tanks[0].def.loadout["configuration"], cfg)
		assert_eq(m.state.tanks[0].def.loadout["gun"], s.player.gun)


func test_tank_list_offers_the_built_families_and_the_duel_tanks() -> void:
	var ids := SandboxSettings.tank_ids(_db)
	for id in ["pz4g", "m4_75", "pz4h", "tiger1"]:
		assert_true(ids.has(id), id)


# --- refusals and resets ---------------------------------------------------------------------------------------------

func test_planned_and_unknown_configurations_are_refused() -> void:
	var seat := _seat("m4_75", _snap)
	var before := seat.loadout()
	assert_false(SandboxSettings.set_configuration(_snap, seat, "firefly"), "planned")
	assert_false(SandboxSettings.set_configuration(_snap, seat, "nope"))
	assert_eq(seat.loadout(), before)
	var planned := 0
	for c: Dictionary in SandboxSettings.configurations(_snap, "m4_75"):
		if c["planned"]:
			assert_false(c["selectable"], "planned configurations are listed greyed")
			planned += 1
	assert_gt(planned, 0)


func test_changing_the_configuration_resets_the_gun_to_its_stock_gun() -> void:
	var seat := _seat("pz4g", _snap)   # long_75 with the L/48
	assert_eq(seat.gun, "kwk40_l48")
	assert_true(SandboxSettings.set_configuration(_snap, seat, "howitzer_105"))
	assert_eq(seat.gun, "kwk_105_pz4")
	assert_true(SandboxSettings.set_configuration(_snap, seat, "long_75"))
	assert_eq(seat.gun, "kwk40_l48", "the configuration's stock gun (the L/48 is its only gun since 2026-11-30)")
	assert_true(SandboxSettings.set_configuration(_snap, seat, "short_75"))
	assert_eq(seat.gun, "kwk37_l24")


func test_a_gun_of_another_configuration_is_refused() -> void:
	var seat := _seat("pz4g", _snap)
	assert_true(SandboxSettings.set_configuration(_snap, seat, "short_75"))
	assert_false(SandboxSettings.set_gun(_snap, seat, "kwk40_l48"))
	assert_eq(seat.gun, "kwk37_l24")


# retires with kits (progression overhaul 1)
# retires with engines (progression overhaul 1)
func test_a_kit_or_engine_of_another_family_is_refused() -> void:
	var seat := _seat("pz4g", _snap)
	assert_true(SandboxSettings.set_configuration(_snap, seat, "short_75"))
	assert_false(SandboxSettings.set_kit(_snap, seat, "m4_front_applique"), "another family's kit")
	assert_false(SandboxSettings.set_engine(_snap, seat, "m4_r975_tune"))
	assert_eq(seat.kit, "")


func test_changing_the_tank_resets_the_loadout_but_keeps_the_crew() -> void:
	var seat := _seat("pz4g", _snap)
	SandboxSettings.set_configuration(_snap, seat, "howitzer_105")
	SandboxSettings.set_level(_snap, seat, 5)
	SandboxSettings.set_rank(_snap, seat, "mobility", 2)
	SandboxSettings.set_tank(_snap, seat, "m4_75")
	assert_eq(seat.loadout(), {"configuration": "gun_75", "gun": "m3_75"})
	assert_eq(seat.level, 5)
	assert_eq(seat.ranks, {"mobility": 2})
	SandboxSettings.set_tank(_snap, seat, "no_such_tank")
	assert_eq(seat.tank_id, "m4_75", "an unknown tank is ignored")


# retires with kits (progression overhaul 1)
func test_changing_the_tank_drops_the_kit() -> void:
	var seat := _seat("pz4g", _snap)
	SandboxSettings.set_kit(_snap, seat, "pz4_schuerzen")
	SandboxSettings.set_tank(_snap, seat, "m4_75")
	assert_eq(seat.loadout(), {"configuration": "gun_75", "gun": "m3_75"})


# retires with kits (progression overhaul 1): fixture data
# retires with engines (progression overhaul 1): fixture data
func test_excluded_kits_and_engines_are_not_offered_and_are_dropped() -> void:
	# fixture family: heavy_turret excludes kit test_plate, casemate excludes engine test_engine_b
	var seat := SandboxSettings.Seat.new()
	seat.tank_id = "test_family"
	assert_true(SandboxSettings.set_configuration(_fx, seat, "base"))
	assert_true(SandboxSettings.set_kit(_fx, seat, "test_plate"))
	assert_false(SandboxSettings.kits(_fx, "test_family", "heavy_turret").has("test_plate"))
	assert_true(SandboxSettings.kits(_fx, "test_family", "base").has("test_plate"))
	assert_true(SandboxSettings.set_configuration(_fx, seat, "heavy_turret"))
	assert_eq(seat.kit, "", "the excluded kit was dropped with the configuration change")
	assert_false(SandboxSettings.set_kit(_fx, seat, "test_plate"))
	assert_eq(TankConfigs.loadout_problems(_fx.tank("test_family"), seat.loadout()), PackedStringArray())
	assert_true(SandboxSettings.set_configuration(_fx, seat, "base"))
	assert_true(SandboxSettings.set_engine(_fx, seat, "test_engine_b"))
	assert_true(SandboxSettings.set_configuration(_fx, seat, "casemate"))
	assert_eq(seat.engine, "")
	assert_false(SandboxSettings.engines(_fx, "test_family", "casemate").has("test_engine_b"))


func test_loadout_arg_follows_the_command_line_rule() -> void:
	var seat := _seat("pz4g", _snap)
	# an arg naming a gun replaces the default loadout (stock configuration of the tank when it names none)
	assert_eq(SandboxSettings.set_loadout_arg(_snap, seat, {"configuration": "short_75", "gun": "kwk37_l24"}), PackedStringArray())
	assert_eq(seat.loadout(), {"configuration": "short_75", "gun": "kwk37_l24"})
	# an invalid arg reports the problem and leaves the seat alone
	SandboxSettings.set_tank(_snap, seat, "pz4g")
	var before := seat.loadout()
	var problems := SandboxSettings.set_loadout_arg(_snap, seat, {"configuration": "short_75", "gun": "kwk40_l48"})
	assert_false(problems.is_empty())
	assert_eq(seat.loadout(), before)
	assert_false(SandboxSettings.set_loadout_arg(_snap, seat, {"configuration": "firefly"}).is_empty())
	# the old conversion configuration ids are tanks of their own now: the problem says so (ADR 0026 amendment 2026-12-01)
	SandboxSettings.set_tank(_snap, seat, "m4_75")
	var moved := SandboxSettings.set_loadout_arg(_snap, seat, {"configuration": "m10"})
	assert_eq(moved.size(), 1)
	assert_true(moved[0].contains("configuration 'm10' is now its own tank (ADR 0026 amendment): pick tank m10"), moved[0])
	SandboxSettings.set_tank(_snap, seat, "m10")
	assert_eq(seat.configuration, "gun_3in", "picking the tank gives its stock configuration")


# retires with kits (progression overhaul 1): a kit-only arg is merged over the default loadout
func test_loadout_arg_with_a_kit_merges_over_the_default_loadout() -> void:
	var seat := _seat("pz4g", _snap)
	assert_eq(SandboxSettings.set_loadout_arg(_snap, seat, {"kit": "pz4_schuerzen"}), PackedStringArray())
	assert_eq(seat.loadout(), {"configuration": "long_75", "gun": "kwk40_l48", "kit": "pz4_schuerzen"})


# --- crew -----------------------------------------------------------------------------------------------------------

func test_skill_list_is_the_implemented_skills_of_the_data() -> void:
	var ids := SandboxSettings.skill_ids(_db)
	assert_eq(ids.size(), 8, "8 implemented skills (relay and signal_discipline are not)")
	assert_false(ids.has("relay"))
	assert_false(ids.has("signal_discipline"))
	assert_eq(SandboxSettings.max_level(_db), int(_db.crew()["max_level"]))
	assert_eq(SandboxSettings.max_rank(_db, "fast_loader"), 3)
	assert_eq(SandboxSettings.max_rank(_db, "nope"), 0)


func test_ranks_are_capped_by_level_minus_one() -> void:
	var seat := _seat("pz4g")
	SandboxSettings.set_level(_db, seat, 1)
	assert_eq(SandboxSettings.set_rank(_db, seat, "fast_loader", 1), 0, "level 1 has no points")
	SandboxSettings.set_level(_db, seat, 3)   # 2 points
	assert_eq(SandboxSettings.set_rank(_db, seat, "fast_loader", 3), 2, "capped by the points")
	assert_eq(SandboxSettings.points_left(seat), 0)
	assert_eq(SandboxSettings.set_rank(_db, seat, "drill", 1), 0, "no points left for another skill")
	assert_eq(SandboxSettings.set_rank(_db, seat, "fast_loader", 1), 1, "lowering frees points")
	assert_eq(SandboxSettings.set_rank(_db, seat, "drill", 3), 1)
	assert_eq(SandboxSettings.points_left(seat), 0)
	assert_eq(SandboxSettings.set_rank(_db, seat, "nope", 1), 0)
	assert_eq(SandboxSettings.set_rank(_db, seat, "relay", 1), 0, "not implemented: not selectable")
	assert_false(seat.ranks.has("relay"))


func test_max_level_gives_ten_skill_points_and_the_rank_cap() -> void:
	var seat := _seat("pz4g")
	SandboxSettings.set_level(_db, seat, 99)
	assert_eq(seat.level, SandboxSettings.max_level(_db), "clamped to max")
	SandboxSettings.set_level(_db, seat, -5)
	assert_eq(seat.level, 1, "clamped to 1")
	SandboxSettings.set_level(_db, seat, SandboxSettings.max_level(_db))
	var left := SandboxSettings.max_level(_db) - 1
	for id in SandboxSettings.skill_ids(_db):
		SandboxSettings.set_rank(_db, seat, id, 99)
	assert_eq(SandboxSettings.ranks_spent(seat), left, "the points run out before the skills do")
	for id: String in seat.ranks:
		assert_lte(int(seat.ranks[id]), SandboxSettings.max_rank(_db, id))


func test_lowering_the_level_trims_the_ranks_to_the_new_cap() -> void:
	var seat := _seat("pz4g")
	SandboxSettings.set_level(_db, seat, 10)
	SandboxSettings.set_rank(_db, seat, "fast_loader", 3)
	SandboxSettings.set_rank(_db, seat, "steady_aim", 3)
	SandboxSettings.set_rank(_db, seat, "eagle_eye", 3)
	assert_eq(SandboxSettings.ranks_spent(seat), 9)
	SandboxSettings.set_level(_db, seat, 5)   # 4 points
	assert_eq(SandboxSettings.ranks_spent(seat), 4)
	assert_eq(seat.ranks.get("fast_loader", 0), 3, "the first skills keep their ranks, the last ones are cut")
	assert_eq(seat.ranks.get("steady_aim", 0), 1)
	assert_false(seat.ranks.has("eagle_eye"), "a skill cut to 0 is removed from the dictionary")
	SandboxSettings.set_level(_db, seat, 1)
	assert_eq(seat.ranks, {})


func test_every_skill_set_passes_check_setup_at_every_level() -> void:
	# whatever the setters leave behind is a valid crew
	for level in range(1, SandboxSettings.max_level(_db) + 1):
		var s := SandboxSettings.defaults(_db)
		SandboxSettings.set_level(_db, s.player, level)
		for id in SandboxSettings.skill_ids(_db):
			SandboxSettings.set_rank(_db, s.player, id, 3)
		assert_lte(SandboxSettings.ranks_spent(s.player), level - 1)
		assert_eq(Match.check_setup(_db, _setup_for(s)), PackedStringArray(), "level %d" % level)


# --- readouts -------------------------------------------------------------------------------------------------------

func test_gun_line_carries_the_numbers_of_the_gun_file() -> void:
	var d := _snap.gun("kwk40_l43")
	var line := SandboxSettings.gun_line(_snap, "kwk40_l43")
	assert_string_contains(line, str(d["name"]))
	assert_string_contains(line, "pen %d mm" % int(d["ammo"]["ap"]["pen_mm"]), "the flat pen (ADR 0045)")
	assert_string_contains(line, "dmg %d" % int(d["damage"]))
	assert_string_contains(line, "reload %s s" % SandboxSettings.num(float(d["reload_s"])))
	assert_string_contains(line, "%d m/s" % int(d["shell_speed_mps"]))
	assert_string_contains(line, "flat")
	var short := SandboxSettings.gun_line(_snap, "kwk40_l43", true)
	assert_false(short.contains("mm"), "the short form drops the units")
	assert_string_contains(short, "pen %d" % int(d["ammo"]["ap"]["pen_mm"]))
	assert_string_contains(short, "dmg %d" % int(d["damage"]))
	assert_false(short.contains("m/s") or short.contains("reload"), "option text is short enough not to clip: " + short)


func test_player_note_keeps_the_first_player_facing_sentence() -> void:
	assert_eq(SandboxSettings.player_note("Light Q. Faster and quicker. The gun can't fire."), "Faster and quicker.")
	assert_eq(SandboxSettings.player_note("The next two shells are apcr; refused 'no_ammo' when the gun has none (old id x)."),
			"The next two shells are apcr.", "text from 'refused' on is dropped")
	assert_eq(SandboxSettings.player_note("Small cloud (Nebelwurfgeraet); shares the lock group."), "Small cloud; shares the lock group.")
	assert_eq(SandboxSettings.player_note(""), "")


func test_arcing_gun_line_shows_the_arc_and_the_he_pen() -> void:
	var d := _snap.gun("m4_105")
	var line := SandboxSettings.gun_line(_snap, "m4_105")
	assert_string_contains(line, "arcs x%s" % SandboxSettings.num(float(d["gravity_mult"])))
	assert_string_contains(line, "pen %d mm" % int(d["ammo"]["he"]["pen_mm"]))
	assert_string_contains(line, "dmg %d" % int(d["damage"]))


func test_apcr_pen_is_listed_for_guns_with_the_table() -> void:
	var d := _snap.gun("m1a1_76")
	assert_string_contains(SandboxSettings.gun_line(_snap, "m1a1_76"), "APCR %d mm" % int(d["ammo"]["apcr"]["pen_mm"]))
	assert_false(SandboxSettings.gun_line(_snap, "m3_75").contains("APCR"))


# retires with kits (progression overhaul 1)
# retires with engines (progression overhaul 1)
func test_kit_and_engine_lines_carry_their_numbers() -> void:
	var k := _snap.kit("pz4_schuerzen")
	var kl := SandboxSettings.kit_line(_snap, "pz4_schuerzen")
	assert_string_contains(kl, "+%d mm side" % int(k["armour_add"]["side"]))
	assert_string_contains(kl, "speed x%s" % SandboxSettings.num(float(k["speed_mult"])))
	assert_string_contains(kl, "accel x%s" % SandboxSettings.num(float(k["accel_mult"])))
	var e := _snap.engine("pz4_hl120_tune")
	var el := SandboxSettings.engine_line(_snap, "pz4_hl120_tune")
	assert_string_contains(el, "speed x%s" % SandboxSettings.num(float(e["speed_mult"])))
	assert_string_contains(el, "accel x%s" % SandboxSettings.num(float(e["accel_mult"])))
	assert_eq(SandboxSettings.kit_line(_snap, ""), "no kit")


func test_ability_and_skill_lines_come_from_the_data_files() -> void:
	var a: Dictionary = _db.abilities()["abilities"]["vision_port_shot"]
	var line := SandboxSettings.ability_line(_db, "vision_port_shot")
	assert_string_contains(line, str(a["name"]))
	assert_string_contains(line, "%d s cooldown" % int(a["cooldown_s"]))
	assert_string_contains(line, SandboxSettings.player_note(str(a["note"])))
	assert_eq(SandboxSettings.ability_line(_db, ""), "")
	var hv := SandboxSettings.ability_line(_db, "hvap").split(": ", true, 1)[1]
	assert_false(hv.contains("refused") or hv.contains("apcr_burst") or hv.contains("("), "no dev wording: " + hv)
	var sk := SandboxSettings.skill_line(_db, "fast_loader")
	assert_string_contains(sk, "Fast Loader")
	assert_string_contains(sk, "reload x0.96 / 0.92 / 0.88")
	assert_eq(SandboxSettings.skill_pick_line(_db, "fast_loader", 2), "Fast Loader 2: reload x0.92")
	assert_eq(SandboxSettings.skill_pick_line(_db, "fast_loader", 0), "")


func test_configuration_list_maps_legacy_e_ids_and_marks_planned() -> void:
	var cfgs := SandboxSettings.configurations(_db, "m4_75")
	var by_id: Dictionary = {}
	for c in cfgs:
		by_id[c["id"]] = c
	assert_eq(by_id["gun_75"]["e"], "stabilizer")
	assert_eq(by_id["gun_75"]["role"], "medium")
	assert_eq(by_id["howitzer_105"]["e"], "demolition_shot", "demo_shot is the legacy spelling")
	assert_true(by_id["firefly"]["planned"])
	assert_false(by_id["firefly"]["selectable"])
	assert_eq(by_id["gun_76"]["e"], "stabilizer", "HVAP is a round of the 76 mm now (progression overhaul); the apcr_burst legacy id is mapped in test_data_abilities")


func test_tank_readout_shows_the_composed_tank() -> void:
	var seat := _seat("pz4g", _snap)
	SandboxSettings.set_level(_snap, seat, 4)
	SandboxSettings.set_rank(_snap, seat, "fast_loader", 2)
	var def := TankDef.compose(_snap, "pz4g", seat.loadout(), SimRules.from_dicts(_snap.rules("sim"), _snap.rules("armour")), 1.0, seat.ranks)
	var text := SandboxSettings.tank_readout(_snap, seat)
	assert_string_contains(text, "HP %d" % def.max_hp)
	assert_string_contains(text, "side %s" % SandboxSettings.num((def.plates["side"] as Vector2).x), "the composed side armour")
	assert_string_contains(text, "Vision Port Shot")
	assert_string_contains(text, "Smoke Screen")
	assert_string_contains(text, "Fast Loader 2")
	assert_string_contains(text, "from crew level %d" % int(_snap.abilities()["unlock_level"]["E"]))


# retires with kits (progression overhaul 1)
func test_tank_readout_shows_the_kit_in_the_composed_tank() -> void:
	var seat := _seat("pz4g", _snap)
	SandboxSettings.set_kit(_snap, seat, "pz4_schuerzen")
	var def := TankDef.compose(_snap, "pz4g", seat.loadout(), SimRules.from_dicts(_snap.rules("sim"), _snap.rules("armour")), 1.0, seat.ranks)
	var text := SandboxSettings.tank_readout(_snap, seat)
	assert_string_contains(text, "side %s" % SandboxSettings.num((def.plates["side"] as Vector2).x), "the kit's side armour is in the composed number")
	assert_string_contains(text, str(_snap.kit("pz4_schuerzen")["name"]))


func test_readouts_show_the_ranges_and_sights_of_the_preset() -> void:
	var d := _snap.gun("kwk40_l43")
	var short := SandboxSettings.gun_line(_snap, "kwk40_l43")
	assert_string_contains(short, "range %d m" % int(d["max_range_m"]), "short: the data range")
	var long_line := SandboxSettings.gun_line(_snap, "kwk40_l43", false, "long")
	assert_string_contains(long_line, "range %d m" % int(float(d["max_range_m"]) * 2.0), "long: the scaled range")
	assert_string_contains(long_line, "pen %d mm" % int(d["ammo"]["ap"]["pen_mm"]), "the pen does not scale")
	var seat := _seat("pz4g")
	assert_string_contains(SandboxSettings.tank_readout(_snap, seat), "Sight 50 m")
	assert_string_contains(SandboxSettings.tank_readout(_snap, seat, "long"), "Sight 100 m")
	assert_eq(SandboxSettings.skill_line(_snap, "eagle_eye"), SandboxSettings.skill_line(_snap, "eagle_eye", "short"))
	assert_string_contains(SandboxSettings.skill_line(_snap, "eagle_eye"), "sight +2 / 4 / 6 m")
	assert_string_contains(SandboxSettings.skill_line(_snap, "eagle_eye", "long"), "sight +4 / 8 / 12 m")
	assert_string_contains(SandboxSettings.skill_pick_line(_snap, "eagle_eye", 3, "long"), "sight +12 m")


func test_num_formatting() -> void:
	assert_eq(SandboxSettings.num(76.0), "76")
	assert_eq(SandboxSettings.num(3.5), "3.5")
	assert_eq(SandboxSettings.num(0.96), "0.96")
	assert_eq(SandboxSettings.num(11.025), "11.03")


# --- the panel (controls only; no rules) ---------------------------------------------------------------------------

func test_panel_builds_and_edits_through_the_setters() -> void:
	var s := SandboxSettings.defaults(_db)
	var panel: SandboxPanel = autofree(SandboxPanel.new())
	add_child(panel)
	panel.setup(_db, s, 500.0, 14, _db.view("hud")["menu"])
	var lp: LoadoutPanel = null
	for n in panel.find_children("*", "LoadoutPanel", true, false):
		lp = n
		break
	assert_not_null(lp)
	var changed_count := [0]
	panel.changed.connect(func() -> void: changed_count[0] += 1)
	var opts := lp.find_children("*", "OptionButton", true, false)
	assert_eq(opts.size(), 7, "tank, configuration, gun, round, hull, kit, engine")
	var config_o: OptionButton = opts[1]
	var short_index := -1
	for i in config_o.item_count:
		if config_o.get_item_metadata(i) == "short_75":
			short_index = i
	assert_gte(short_index, 0)
	config_o.select(short_index)
	config_o.item_selected.emit(short_index)
	assert_eq(s.player.configuration, "short_75")
	assert_eq(s.player.gun, "kwk37_l24", "the gun went back to the configuration's stock gun")
	assert_eq(changed_count[0], 1)
	await get_tree().process_frame   # the deferred refresh
	var gun_o: OptionButton = opts[2]
	assert_eq(gun_o.item_count, 1)
	assert_eq(gun_o.get_item_metadata(gun_o.selected), "kwk37_l24")
	# a planned configuration is listed greyed
	var planned_disabled := 0
	var bot_cfg: OptionButton = panel.find_children("*", "OptionButton", true, false)[8]
	for i in bot_cfg.item_count:
		if bot_cfg.is_item_disabled(i):
			planned_disabled += 1
	assert_gt(planned_disabled, 0)
	# the level spin box caps the rank spin boxes
	var spins := lp.find_children("*", "SpinBox", true, false)
	var level_spin: SpinBox = spins[0]
	level_spin.value = 3
	await get_tree().process_frame
	assert_eq(s.player.level, 3)
	var rank_spin: SpinBox = spins[1]
	assert_eq(rank_spin.max_value, 2.0, "2 points at level 3")
	rank_spin.value = 2
	assert_eq(s.player.ranks, {"fast_loader": 2})
	await get_tree().process_frame
	assert_eq((spins[2] as SpinBox).max_value, 0.0, "no points left for the other skills")


# --- in the duel scene -----------------------------------------------------------------------------------------------

func _duel() -> Node:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	add_child(duel)
	await get_tree().process_frame
	duel._seed_arg = 3
	return duel


## The duel scene loads `res://data` itself (no way to hand it another data dir), so a rule test swaps its private `_db` for the frozen
## snapshot after `_ready` and puts both seats on the snapshot's defaults: every later match, readout and setter then runs on the snapshot.
func _duel_on_snapshot() -> Node:
	var duel: Node = await _duel()
	duel._db = _snap
	var d := SandboxSettings.defaults(_snap)
	for pair: Array in [[duel.settings.player, d.player], [duel.settings.bot, d.bot]]:
		var seat: SandboxSettings.Seat = pair[0]
		var want: SandboxSettings.Seat = pair[1]
		seat.tank_id = want.tank_id
		seat.configuration = want.configuration
		seat.gun = want.gun
		seat.kit = want.kit
		seat.engine = want.engine
		seat.level = want.level
		seat.ranks = want.ranks.duplicate()
	return duel


func test_pause_menu_apply_restarts_the_duel_with_the_new_loadout() -> void:
	var duel: Node = await _duel_on_snapshot()
	duel._on_start_requested("pz4g", "m4_75", "headon", "still")
	assert_eq(duel._match.state.tanks[0].def.loadout["configuration"], "long_75")
	var first_view: TankView = duel._views[0]
	duel._pause()
	assert_true(duel._pause_menu.visible)
	var st: SandboxSettings = duel.settings
	assert_true(SandboxSettings.set_configuration(_snap, st.player, "short_75"))
	SandboxSettings.set_tank(_snap, st.bot, "tiger1")
	SandboxSettings.set_level(_snap, st.player, 5)
	SandboxSettings.set_rank(_snap, st.player, "fast_loader", 3)
	st.abilities_enabled = false
	st.pen_spread = true   # the default
	assert_eq(duel._match.state.tanks[0].def.loadout["configuration"], "long_75", "nothing changes before Apply")
	duel._pause_menu.apply_requested.emit()
	var m: Match = duel._match
	assert_eq(m.state.tanks[0].def.loadout["configuration"], "short_75")
	assert_eq(m.state.tanks[0].def.gun.id, "kwk37_l24")
	assert_eq(m.state.tanks[1].def.id, "tiger1")
	assert_eq(m.state.tanks[0].crew.level, 5)
	assert_eq(m.state.tanks[0].crew.ranks.get("fast_loader", 0), 3)
	assert_false(m.state.abilities_enabled)
	assert_eq(m.rules.armour.pen_spread_frac, float(_snap.view("duel")["sandbox_pen_spread_frac"]))
	assert_eq(duel._views.size(), 2)
	assert_ne(duel._views[0], first_view, "the tank views were rebuilt")
	assert_eq(duel._views[1].get_parent(), duel._world_root)
	assert_false(duel._pause_menu.visible, "the duel runs again")


# retires with kits (progression overhaul 1): the pause menu's Apply carries a kit into the match
func test_pause_menu_apply_carries_a_kit() -> void:
	var duel: Node = await _duel_on_snapshot()
	duel._on_start_requested("pz4g", "m4_75", "headon", "still")
	duel._pause()
	var st: SandboxSettings = duel.settings
	assert_true(SandboxSettings.set_kit(_snap, st.player, "pz4_schuerzen"))
	duel._pause_menu.apply_requested.emit()
	assert_eq(duel._match.state.tanks[0].def.loadout["kit"], "pz4_schuerzen")


func test_start_panel_edits_reach_the_match() -> void:
	var duel: Node = await _duel_on_snapshot()
	var st: SandboxSettings = duel.settings
	SandboxSettings.set_configuration(_snap, st.player, "howitzer_105")
	duel._on_start_requested(st.player.tank_id, st.bot.tank_id, "headon", "still")   # what the panel's Start button sends
	assert_eq(duel._match.state.tanks[0].def.gun.id, "kwk_105_pz4", "the panel's loadout is kept, not reset to the default")
	assert_eq(duel._match.rules.armour.pen_spread_frac, float(_snap.view("duel")["sandbox_pen_spread_frac"]), "pen spread starts on")
	st.pen_spread = false
	duel._on_start_requested(st.player.tank_id, st.bot.tank_id, "headon", "still")
	assert_eq(duel._match.rules.armour.pen_spread_frac, 0.0, "pen spread off: 0, not the data value")


# retires with kits (progression overhaul 1): the start panel's kit pick reaches the match
func test_start_panel_kit_reaches_the_match() -> void:
	var duel: Node = await _duel_on_snapshot()
	var st: SandboxSettings = duel.settings
	SandboxSettings.set_kit(_snap, st.bot, "m4_side_applique")
	duel._on_start_requested(st.player.tank_id, st.bot.tank_id, "headon", "still")
	assert_eq(duel._match.state.tanks[1].def.loadout["kit"], "m4_side_applique")


func test_bot_abilities_switch_reaches_the_controller_and_the_hud_shows_abilities_off() -> void:
	var duel: Node = await _duel()
	duel.settings.bot_abilities = false
	duel.settings.abilities_enabled = false
	duel._on_start_requested("pz4g", "m4_75", "headon", "normal")
	assert_false((duel.controllers[1] as BotController).bot.use_abilities)
	assert_false(duel._match.state.abilities_enabled)


func test_the_start_and_pause_panels_share_the_duels_settings() -> void:
	var duel: Node = await _duel()
	assert_eq(duel._start_panel.settings, duel.settings)
	duel._on_start_requested("pz4g", "m4_75", "headon", "still")
	assert_not_null(duel._pause_menu._sandbox)

extends GutTest
## Validator checks of `units/*.json` and `rules/match.json` (match core), on a small data dir copied to user:// (the rules, the units
## and lanes_01 from res://data) and broken one key at a time.

var _dirs: Array[String] = []


func after_each() -> void:
	for d in _dirs:
		for sub in ["rules", "units", "maps"]:
			var path := "%s/%s" % [d, sub]
			for f in DirAccess.get_files_at(path):
				DirAccess.remove_absolute("%s/%s" % [path, f])
			DirAccess.remove_absolute(path)
		for f in DirAccess.get_files_at(d):   # (an economy.json some tests add at the root)
			DirAccess.remove_absolute("%s/%s" % [d, f])
		DirAccess.remove_absolute(d)
	_dirs.clear()
	SimTestUtil.remove_tmp_root_if_empty()


func _read(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _write(dir: String, rel: String, d: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute((dir + "/" + rel).get_base_dir())
	var f := FileAccess.open(dir + "/" + rel, FileAccess.WRITE)
	f.store_string(JSON.stringify(d, "  ", false))
	f.close()


## Copies the needed data; [param mutate] gets the file dictionaries by relative path before they are written.
func _check(mutate: Callable = Callable()) -> PackedStringArray:
	return _load(mutate).errors()


func _load(mutate: Callable = Callable()) -> DataDB:
	var dir := SimTestUtil.tmp_path("data_units_%d" % _dirs.size())
	_dirs.append(dir)
	var files: Dictionary = {}
	for rel in ["rules/sim.json", "rules/armour.json", "rules/match.json", "maps/lanes_01.json"]:
		files[rel] = _read("res://data/" + rel)
	for f in DirAccess.get_files_at("res://data/units"):
		files["units/" + f] = _read("res://data/units/" + f)
	if mutate.is_valid():
		mutate.call(files)
	for rel: String in files:
		_write(dir, rel, files[rel])
	var db := DataDB.new()
	db.load_dir(dir)
	return db


func _has(errors: PackedStringArray, fragment: String) -> bool:
	for e in errors:
		if e.contains(fragment):
			return true
	return false


func test_the_real_files_validate_and_load_typed() -> void:
	assert_eq(_check(), PackedStringArray())
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	assert_eq(db.unit_ids().size(), 20)
	assert_true(db.has_unit("sdkfz251_22"))
	assert_eq(db.unit("nope"), {})
	var rules := SimRules.from_dicts(db.rules("sim"), db.rules("armour"))
	var mr := MatchRules.from_dict(db.rules("match"), rules.tick_hz)
	assert_eq(mr.unit_ids().size(), 20)
	for id in mr.unit_ids():
		var def := UnitDef.from_dict(id, db.unit(id), rules)
		assert_eq(def.id, id)
		assert_gt(def.max_hp, 0)
		assert_eq(def.is_structure(), def.kind == UnitDef.KIND_BUNKER or def.kind == UnitDef.KIND_HQ)
		if def.kind == UnitDef.KIND_TRUCK or def.kind == UnitDef.KIND_HQ:
			assert_null(def.gun, "%s is unarmed" % id)
		else:
			assert_not_null(def.gun, "%s is armed" % id)
	var at := UnitDef.from_dict("sdkfz251_22", db.unit("sdkfz251_22"), rules)
	assert_gt(at.deploy_s, 0.0)
	assert_lt(at.arc_rad, PI)
	assert_eq(UnitDef.from_dict("sdkfz222", db.unit("sdkfz222"), rules).arc_rad, TAU, "all-round")
	assert_eq(mr.structure_def_id("bunker", "Pillbox"), "pillbox")
	assert_eq(mr.structure_def_id("bunker", "AT bunker"), "at_bunker")
	assert_eq(mr.structure_def_id("depot", "Depot"), "")
	# lanes_03 v2: the front pillbox, tank_damage_mult and scaling are read from the unit files
	assert_eq(mr.structure_def_id("bunker", "Front pillbox"), "front_pillbox")
	var fp := UnitDef.from_dict("front_pillbox", db.unit("front_pillbox"), rules)
	assert_eq(fp.kind, UnitDef.KIND_BUNKER)
	assert_eq(fp.max_hp, 600)
	assert_almost_eq(fp.tank_damage_mult, 0.5, 0.0001)
	assert_eq(fp.scale_every_ticks, roundi(300.0 * float(rules.tick_hz)))
	assert_eq(fp.scale_max_steps, 4)
	assert_true(fp.has_scaling())
	assert_almost_eq(fp.scale_hp_pct, 15.0, 0.0001)
	assert_almost_eq(fp.scale_pen_pct, 0.0, 0.0001)
	assert_almost_eq(UnitDef.from_dict("at_bunker", db.unit("at_bunker"), rules).tank_damage_mult, 0.75, 0.0001)
	assert_almost_eq(UnitDef.from_dict("pillbox", db.unit("pillbox"), rules).scale_hp_pct, 60.0, 0.0001)
	assert_false(UnitDef.from_dict("hq", db.unit("hq"), rules).has_scaling(), "the HQ does not scale")
	assert_almost_eq(UnitDef.from_dict("hq", db.unit("hq"), rules).tank_damage_mult, 1.0, 0.0)


func test_a_wave_vehicle_needs_side_speed_and_turn() -> void:
	var errors := _check(func(f: Dictionary) -> void:
		(f["units/sdkfz222.json"] as Dictionary).erase("side")
		(f["units/sdkfz222.json"] as Dictionary).erase("speed_mps"))
	assert_true(_has(errors, "units/sdkfz222.json: side"), str(errors))
	assert_true(_has(errors, "units/sdkfz222.json: speed_mps"), str(errors))


func test_a_structure_has_no_speed_and_a_truck_no_weapon() -> void:
	var errors := _check(func(f: Dictionary) -> void:
		(f["units/hq.json"] as Dictionary)["speed_mps"] = 3
		(f["units/opel_blitz.json"] as Dictionary)["weapon"] = (f["units/sdkfz222.json"] as Dictionary)["weapon"])
	assert_true(_has(errors, "units/hq.json: speed_mps"), str(errors))
	assert_true(_has(errors, "units/opel_blitz.json: weapon: a truck is unarmed"), str(errors))


func test_an_at_halftrack_needs_a_deploy_time_and_a_pen_table() -> void:
	var errors := _check(func(f: Dictionary) -> void:
		((f["units/t48_gmc.json"] as Dictionary)["weapon"] as Dictionary)["deploy_s"] = 0
		(((f["units/sdkfz222.json"] as Dictionary)["weapon"] as Dictionary)["gun"] as Dictionary)["ammo"]["ap"]["pen_mm"] = {"10": 20})
	assert_true(_has(errors, "units/t48_gmc.json: weapon.deploy_s"), str(errors))
	assert_true(_has(errors, "units/sdkfz222.json: weapon.gun.ammo.ap.pen_mm"), str(errors))


func test_match_rules_references_and_ranges() -> void:
	var errors := _check(func(f: Dictionary) -> void:
		var m: Dictionary = f["rules/match.json"]
		m["sides"]["germany"]["truck"] = "gmc_cckw"
		m["sides"]["allies"]["halftrack"] = "nonexistent"
		m["structures"]["hq"] = "pillbox"
		m["respawn_s"] = [8, 11, 7, 19, 22, 25]
		m["default_sides"] = ["germany"])
	assert_true(_has(errors, "sides.germany.truck"), str(errors))
	assert_true(_has(errors, "sides.allies.halftrack: unknown unit id 'nonexistent'"), str(errors))
	assert_true(_has(errors, "structures.hq"), str(errors))
	assert_true(_has(errors, "respawn_s[2]"), str(errors))
	assert_true(_has(errors, "default_sides"), str(errors))


func test_wave_profiles_are_checked_like_the_top_level_waves() -> void:
	var errors := _check(func(f: Dictionary) -> void:
		var wp: Dictionary = (f["rules/match.json"] as Dictionary)["wave_profiles"]
		wp["normal"] = {"wave_interval_s": 30}
		wp["light"]["composition"][0]["slot"] = "tank"
		wp["light"]["wave_interval_s"] = 0
		wp["light"]["super_waves"]["add"][0]["slot"] = "nope"
		wp["light"]["wave_growth"]["slot"] = "nope"
		wp["bad"] = 5)
	assert_true(_has(errors, "wave_profiles.normal"), str(errors))
	assert_true(_has(errors, "wave_profiles.light.composition[0].slot"), str(errors))
	assert_true(_has(errors, "wave_profiles.light.wave_interval_s"), str(errors))
	assert_true(_has(errors, "wave_profiles.light.super_waves.add[0].slot"), str(errors))
	assert_true(_has(errors, "wave_profiles.light.wave_growth.slot"), str(errors))
	assert_true(_has(errors, "wave_profiles.bad"), str(errors))


func test_a_profile_super_waves_needs_the_top_level_block() -> void:
	var errors := _check(func(f: Dictionary) -> void:
		var m: Dictionary = f["rules/match.json"]
		m.erase("super_waves"))
	assert_true(_has(errors, "wave_profiles.light.super_waves"), str(errors))


func test_a_structure_objective_needs_its_obstacle() -> void:
	var errors := _check(func(f: Dictionary) -> void:
		var obstacles: Array = (f["maps/lanes_01.json"] as Dictionary)["obstacles"]
		for i in obstacles.size():
			if obstacles[i]["id"] == "pillbox_depot_w":
				obstacles.remove_at(i)
				break)
	assert_true(_has(errors, "objectives.pillbox_depot_w"), str(errors))


func test_a_structure_fires_all_round() -> void:
	var errors := _check(func(f: Dictionary) -> void:
		((f["units/pillbox.json"] as Dictionary)["weapon"] as Dictionary)["arc_deg"] = 90)
	assert_true(_has(errors, "units/pillbox.json: weapon.arc_deg"), str(errors))


func test_lanes_must_start_on_team_0s_side() -> void:
	var ok := _load()
	assert_eq(MatchWorld.check(ok, "lanes_01", [0, 1] as Array[int]), PackedStringArray())
	var bad := _load(func(f: Dictionary) -> void:
		var lane: Dictionary = (f["maps/lanes_01.json"] as Dictionary)["lanes"][0]
		(lane["points"] as Array).reverse())
	var errors := MatchWorld.check(bad, "lanes_01", [0, 1] as Array[int])
	assert_eq(errors.size(), 1, str(errors))
	assert_true(_has(errors, "lane 'lane_main' starts nearer team 1's HQ"), str(errors))


# --- wave roles (ADR 0063) ---------------------------------------------------------------------------------------------

func _gun(f: Dictionary, unit: String) -> Dictionary:
	return ((f["units/%s.json" % unit] as Dictionary)["weapon"] as Dictionary)["gun"]


func _weapon(f: Dictionary, unit: String) -> Dictionary:
	return (f["units/%s.json" % unit] as Dictionary)["weapon"]


func test_the_two_sides_of_a_used_slot_must_have_identical_numbers() -> void:
	var errors := _check(func(f: Dictionary) -> void:
		_gun(f, "m15a1")["damage"] = 16   # a number
		(f["units/willys_jeep.json"] as Dictionary)["hp"] = 90
		_weapon(f, "cckw_rocket")["structure_damage_mult"] = 2.0
		_gun(f, "sdkfz251_9")["ammo"]["he"]["pen_mm"] = 31)
	assert_true(_has(errors, "identical_slots.autocannon"), str(errors))
	assert_true(_has(errors, "weapon.gun.damage"), str(errors))
	assert_true(_has(errors, "identical_slots.fast") and _has(errors, "at hp"), str(errors))
	assert_true(_has(errors, "identical_slots.heavy_siege") and _has(errors, "weapon.structure_damage_mult"), str(errors))
	assert_true(_has(errors, "identical_slots.light_siege") and _has(errors, "ammo.he.pen_mm"), str(errors))
	# the free keys may differ: names, caliber, history, the reference table
	var ok := _check(func(f: Dictionary) -> void:
		_gun(f, "m15a1")["name"] = "other gun"
		_gun(f, "m15a1")["caliber_mm"] = 40
		_gun(f, "m15a1")["ammo"]["ap"]["pen_mm_table_ref"] = {"0": 40, "50": 30}
		(f["units/m15a1.json"] as Dictionary)["note"] = "different"
		(f["units/m15a1.json"] as Dictionary)["historical"] = {"x": 1})
	assert_eq(ok, PackedStringArray())
	# a slot no composition uses is not compared, and without `identical_slots` nothing is
	var unused := _check(func(f: Dictionary) -> void:
		(f["units/m3_halftrack.json"] as Dictionary)["hp"] = 1)
	assert_eq(unused, PackedStringArray(), "the halftrack slot is in no composition")
	var off := _check(func(f: Dictionary) -> void:
		(f["rules/match.json"] as Dictionary).erase("identical_slots")
		_gun(f, "m15a1")["damage"] = 16)
	assert_eq(off, PackedStringArray())


func test_wave_offset_and_time_band_keys_are_checked() -> void:
	var errors := _check(func(f: Dictionary) -> void:
		var comp: Array = (f["rules/match.json"] as Dictionary)["composition"]
		comp[0]["wave_offset"] = 1   # an every-wave entry has no offset
		comp[3]["wave_offset"] = 3   # every_n_waves is 3
		comp[1]["from_s"] = -1
		comp[2]["from_s"] = 100
		comp[2]["until_s"] = 100)
	assert_true(_has(errors, "composition[0].wave_offset"), str(errors))
	assert_true(_has(errors, "composition[3].wave_offset"), str(errors))
	assert_true(_has(errors, "composition[1].from_s"), str(errors))
	assert_true(_has(errors, "composition[2].until_s"), str(errors))


func test_a_slot_the_composition_uses_needs_its_side_entries() -> void:
	var errors := _check(func(f: Dictionary) -> void:
		((f["rules/match.json"] as Dictionary)["sides"]["allies"] as Dictionary).erase("heavy_siege"))
	assert_true(_has(errors, "sides.allies.heavy_siege"), str(errors))


func test_unit_weapon_role_keys_are_checked() -> void:
	var errors := _check(func(f: Dictionary) -> void:
		_weapon(f, "sdkfz251_9")["target_priority"] = ["structure", "structure", "ship"]
		_weapon(f, "sdkfz251_17")["stop_range_frac"] = 0
		_weapon(f, "sdkfz251_22")["structure_damage_mult"] = 0
		_gun(f, "kubelwagen")["magazine"] = {"rounds": 0, "interval_s": 0.2}
		_gun(f, "willys_jeep")["splash_radius_m"] = 3   # no splash_damage_frac, not an he round
		_weapon(f, "pillbox")["reach_past_sight"] = true)
	assert_true(_has(errors, "units/sdkfz251_9.json: weapon.target_priority[1]"), str(errors))
	assert_true(_has(errors, "units/sdkfz251_9.json: weapon.target_priority[2]"), str(errors))
	assert_true(_has(errors, "units/sdkfz251_17.json: weapon.stop_range_frac"), str(errors))
	assert_true(_has(errors, "units/sdkfz251_22.json: weapon.structure_damage_mult"), str(errors))
	assert_true(_has(errors, "units/kubelwagen.json: weapon.gun.magazine.rounds"), str(errors))
	assert_true(_has(errors, "units/willys_jeep.json: weapon.gun.splash_radius_m"), str(errors))
	assert_true(_has(errors, "units/pillbox.json: weapon.reach_past_sight"), str(errors))
	var splash_ap := _check(func(f: Dictionary) -> void:
		_gun(f, "m15a1")["splash_radius_m"] = 3
		_gun(f, "m15a1")["splash_damage_frac"] = 0.5
		_gun(f, "sdkfz251_17")["splash_radius_m"] = 3
		_gun(f, "sdkfz251_17")["splash_damage_frac"] = 0.5)
	assert_true(_has(splash_ap, "weapon.gun.splash_radius_m: only an `he` round splashes"), str(splash_ap))


func test_a_gun_range_beyond_the_sight_needs_reach_past_sight() -> void:
	var errors := _check(func(f: Dictionary) -> void:
		_weapon(f, "sdkfz251_9").erase("reach_past_sight")
		_gun(f, "sdkfz222")["max_range_m"] = 60)
	assert_true(_has(errors, "units/sdkfz251_9.json: weapon.gun.max_range_m"), str(errors))
	assert_true(_has(errors, "units/sdkfz222.json: weapon.gun.max_range_m"), str(errors))
	assert_false(_has(errors, "units/maultier_pzw42.json"), "the siege that has the flag is fine")


func test_wave_gold_is_required_for_a_used_new_kind() -> void:
	var ok := _check(func(f: Dictionary) -> void:
		f["economy.json"] = _read("res://data/economy.json"))
	assert_eq(ok, PackedStringArray(), "the shipped economy has the gold of every used slot")
	var errors := _check(func(f: Dictionary) -> void:
		f["economy.json"] = _read("res://data/economy.json")
		((f["economy.json"] as Dictionary)["wave_gold"] as Dictionary).erase("autocannon")
		((f["economy.json"] as Dictionary)["wave_gold"] as Dictionary).erase("halftrack"))
	assert_true(_has(errors, "economy.json: wave_gold.autocannon"), str(errors))
	assert_true(_has(errors, "economy.json: wave_gold.halftrack"), "an old kind is always required: " + str(errors))
	# a new kind no composition spawns may be left out
	var unused := _check(func(f: Dictionary) -> void:
		f["economy.json"] = _read("res://data/economy.json")
		var m: Dictionary = f["rules/match.json"]
		m["composition"] = (m["composition"] as Array).filter(func(e: Dictionary) -> bool: return e["slot"] != "heavy_siege")
		(m["wave_profiles"]["light"] as Dictionary)["composition"] = ((m["wave_profiles"]["light"] as Dictionary)["composition"] as Array).filter(
				func(e: Dictionary) -> bool: return e["slot"] != "heavy_siege")
		((f["economy.json"] as Dictionary)["wave_gold"] as Dictionary).erase("heavy_siege"))
	assert_eq(unused, PackedStringArray(), str(unused))


func test_an_empty_target_priority_is_rejected() -> void:
	var errors := _check(func(f: Dictionary) -> void:
		_weapon(f, "sdkfz251_9")["target_priority"] = [])
	assert_true(_has(errors, "units/sdkfz251_9.json: weapon.target_priority: needs at least one class"), str(errors))

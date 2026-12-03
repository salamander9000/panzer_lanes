extends GutTest
## DataDB: loading, accessors, listings and the schema checks of data/README.md ("Schemas (Phase 1)").
## Bad data is built by copying the valid fixture (tests/fixtures/data_valid) into user:// and mutating one file.

const FIXTURE := "res://tests/fixtures/data_valid"
const PZ := "tanks/germany/test_pz.json"
const JAGD := "tanks/germany/test_jagd.json"
const SHERMAN := "tanks/allies/test_sherman.json"
const GUN_A := "guns/test_gun_a.json"
const GUN_HEAT := "guns/test_gun_heat.json"
const KIT_SKIRT := "kits/test_skirt.json"
const KIT_PLATE := "kits/test_plate.json"
const ENGINE_A := "engines/test_engine_a.json"
const ROSTER_DE := "rosters/germany.json"
const ROSTER_AL := "rosters/allies.json"
const MAP := "maps/test_arena.json"

var _tmp_dirs: Array[String] = []


func after_each() -> void:
	for dir in _tmp_dirs:
		_remove_recursive(dir)
	_tmp_dirs.clear()
	SimTestUtil.remove_tmp_root_if_empty()


# --- helpers ---------------------------------------------------------------------------------------------------

## Copy of the valid fixture in user://, returns its path.
func _copy_fixture() -> String:
	var dst := SimTestUtil.tmp_path("pl_test_data_%d" % _tmp_dirs.size())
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


func _read(dir: String, rel: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(dir + "/" + rel))


func _write(dir: String, rel: String, d: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute((dir + "/" + rel).get_base_dir())
	var f := FileAccess.open(dir + "/" + rel, FileAccess.WRITE)
	f.store_string(JSON.stringify(d, "  "))
	f.close()


## Loads the fixture copy after `mutate` changed file `rel`; returns the errors.
func _load_mutated(rel: String, mutate: Callable) -> PackedStringArray:
	var dir := _copy_fixture()
	var d := _read(dir, rel)
	mutate.call(d)
	_write(dir, rel, d)
	return DataDB.new().load_dir(dir)


## True if some error contains every given part.
func _has_error(errors: PackedStringArray, parts: Array) -> bool:
	for e in errors:
		var all := true
		for part: String in parts:
			if not e.contains(part):
				all = false
				break
		if all:
			return true
	return false


func _assert_error(errors: PackedStringArray, parts: Array) -> void:
	assert_true(_has_error(errors, parts), "expected an error with %s in %s" % [parts, errors])


# --- valid data ------------------------------------------------------------------------------------------------

func test_valid_fixture_loads_clean() -> void:
	var db := DataDB.new()
	var errors := db.load_dir(FIXTURE)
	assert_eq(errors, PackedStringArray(), "no errors")
	assert_eq(db.file_count(), 22, "2 rules + 3 guns + 2 kits + 2 engines + 5 tanks + 2 rosters + 1 map + 3 ai + abilities + crew files read")


func test_listings_are_sorted() -> void:
	var db := DataDB.new()
	db.load_dir(FIXTURE)
	assert_eq(db.tank_ids(), PackedStringArray(["test_family", "test_jagd", "test_pz", "test_sherman", "test_tree"]))
	assert_eq(db.tank_ids("germany"), PackedStringArray(["test_family", "test_jagd", "test_pz"]))
	assert_eq(db.tank_ids("allies"), PackedStringArray(["test_sherman", "test_tree"]))
	assert_eq(db.gun_ids(), PackedStringArray(["test_gun_a", "test_gun_b", "test_gun_heat"]))
	assert_eq(db.kit_ids(), PackedStringArray(["test_plate", "test_skirt"]))
	assert_eq(db.engine_ids(), PackedStringArray(["test_engine_a", "test_engine_b"]))
	assert_eq(db.map_ids(), PackedStringArray(["test_arena"]))
	assert_eq(db.rule_names(), PackedStringArray(["armour", "sim"]))
	assert_eq(db.ai_names(), PackedStringArray(["abilities", "builds", "difficulty"]))


func test_accessors_return_the_data() -> void:
	var db := DataDB.new()
	db.load_dir(FIXTURE)
	assert_eq(db.tank("test_pz")["hp"], 500.0)
	assert_eq(db.tank("test_sherman")["nation"], "usa")
	assert_eq(db.gun("test_gun_a")["caliber_mm"], 75.0)
	assert_eq(db.gun("test_gun_a")["ammo"]["ap"]["pen_mm"], 95.0)
	assert_eq(db.gun("test_gun_a")["ammo"]["ap"]["pen_mm_table_ref"]["50"], 90.0, "the old table stays as reference")
	assert_eq(db.map("test_arena")["bounds"]["max"], [50.0, 50.0])
	assert_eq(db.rules("sim")["tick_hz"], 30.0)
	assert_eq(db.rules("armour")["ricochet_deg"], 70.0)
	assert_true(db.has_tank("test_pz") and db.has_gun("test_gun_b") and db.has_map("test_arena"))
	assert_true(db.has_rules("sim"))
	assert_eq(db.kit("test_skirt")["armour_add"]["side"], 5.0)
	assert_eq(db.engine("test_engine_b")["turn_mult"], 1.1)
	assert_eq(db.gun("test_gun_heat")["ammo"]["heat"]["pen_mm"], 110.0)
	assert_eq(db.tank("test_pz")["upgrades"]["guns"][0]["gun"], "test_gun_a")
	assert_eq(db.roster("germany")["tiers"][2]["families"], [{"id": "test_pz"}, {"id": "test_jagd"}])
	assert_true(db.has_kit("test_plate") and db.has_engine("test_engine_a"))
	assert_true(db.has_roster("germany") and db.has_roster("allies"))


func test_unknown_ids_give_empty_dictionaries() -> void:
	var db := DataDB.new()
	db.load_dir(FIXTURE)
	assert_true(db.tank("nope").is_empty())
	assert_true(db.kit("nope").is_empty())
	assert_true(db.engine("nope").is_empty())
	assert_true(db.roster("nope").is_empty())
	assert_false(db.has_kit("nope") or db.has_engine("nope") or db.has_roster("nope"))
	assert_true(db.gun("nope").is_empty())
	assert_true(db.map("nope").is_empty())
	assert_true(db.rules("nope").is_empty())
	assert_false(db.has_tank("nope"))


func test_dictionaries_are_read_only_recursively() -> void:
	var db := DataDB.new()
	db.load_dir(FIXTURE)
	var tank := db.tank("test_pz")
	assert_true(tank.is_read_only())
	assert_true(tank["armour"]["front"].is_read_only(), "nested dictionary")
	assert_true(db.map("test_arena")["obstacles"].is_read_only(), "nested array")
	assert_true(db.map("test_arena")["obstacles"][0].is_read_only(), "dictionary inside an array")
	assert_true(db.rules("sim").is_read_only())
	assert_true(db.tank("test_pz")["upgrades"]["guns"][0].is_read_only(), "upgrade entries")
	assert_true(db.kit("test_skirt")["armour_add"].is_read_only())
	assert_true(db.roster("germany")["tiers"][2]["families"].is_read_only())


func test_casemate_tank_without_turret_shape_is_valid() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir(FIXTURE), PackedStringArray())
	assert_false(db.tank("test_jagd")["shape"].has("turret"))


func test_reload_replaces_the_previous_data() -> void:
	var bad := _copy_fixture()
	var d := _read(bad, PZ)
	d.erase("hp")
	_write(bad, PZ, d)
	var db := DataDB.new()
	assert_false(db.load_dir(bad).is_empty())
	assert_eq(db.load_dir(FIXTURE), PackedStringArray(), "second load starts clean")
	assert_eq(db.tank_ids().size(), 5)


func test_real_data_dir_loads_clean() -> void:
	var db := DataDB.new()
	var errors := db.load_dir("res://data")
	assert_eq(errors, PackedStringArray(), "res://data must validate")
	assert_true(db.has_rules("sim"))
	assert_true(db.has_rules("armour"))
	assert_eq(db.rules("sim")["tick_hz"], 30.0)


func test_missing_data_dir_is_an_error() -> void:
	var errors := DataDB.new().load_dir(SimTestUtil.tmp_path("pl_test_no_such_dir"))
	_assert_error(errors, ["data directory not found"])


# --- empty / missing folders ----------------------------------------------------------------------------------

func test_empty_tanks_guns_maps_folders_are_valid() -> void:
	var dir := _copy_fixture()
	for sub in ["tanks/germany", "tanks/allies", "guns", "kits", "engines", "rosters", "maps", "ai"]:
		for file in DirAccess.get_files_at(dir + "/" + sub):
			DirAccess.remove_absolute(dir + "/" + sub + "/" + file)
	var db := DataDB.new()
	assert_eq(db.load_dir(dir), PackedStringArray())
	assert_eq(db.tank_ids().size(), 0)
	assert_eq(db.gun_ids().size(), 0)
	assert_eq(db.map_ids().size(), 0)


func test_missing_tanks_guns_maps_folders_are_valid() -> void:
	var dir := _copy_fixture()
	for sub in ["tanks", "guns", "kits", "engines", "rosters", "maps", "ai"]:
		_remove_recursive(dir + "/" + sub)
	var db := DataDB.new()
	assert_eq(db.load_dir(dir), PackedStringArray())
	assert_eq(db.file_count(), 4, "the two rules files plus abilities.json and crew.json")


func test_missing_rules_file_is_an_error() -> void:
	var dir := _copy_fixture()
	DirAccess.remove_absolute(dir + "/rules/armour.json")
	_assert_error(DataDB.new().load_dir(dir), ["rules/armour.json", "missing file"])


# --- file level problems --------------------------------------------------------------------------------------

func test_json_syntax_error_names_file_and_line() -> void:
	var dir := _copy_fixture()
	var f := FileAccess.open(dir + "/" + PZ, FileAccess.WRITE)
	f.store_string("{\n  \"id\": \"test_pz\",\n  \"hp\": ,\n}")
	f.close()
	_assert_error(DataDB.new().load_dir(dir), [PZ + ": line ", "JSON parse error"])


func test_id_must_match_file_name() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["id"] = "other_name")
	_assert_error(errors, [PZ + ": id:", "'other_name'", "'test_pz'"])


func test_missing_source_is_an_error() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d.erase("source"))
	_assert_error(errors, [PZ + ": source: missing required key"])


func test_duplicate_tank_id_across_sides() -> void:
	var dir := _copy_fixture()
	var d := _read(dir, PZ)
	d["side"] = "allies"
	d["nation"] = "usa"
	_write(dir, "tanks/allies/test_pz.json", d)
	var errors := DataDB.new().load_dir(dir)
	_assert_error(errors, ["tanks/allies/test_pz.json", "duplicate tank id 'test_pz'", PZ])


func test_unknown_side_folder_is_an_error() -> void:
	var dir := _copy_fixture()
	_write(dir, "tanks/japan/test_x.json", {"id": "test_x", "source": "estimated"})
	_assert_error(DataDB.new().load_dir(dir), ["tanks/japan", "unknown side folder"])


# --- tanks ----------------------------------------------------------------------------------------------------

func test_missing_required_key() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d.erase("hp"))
	assert_eq(errors.size(), 1, str(errors))
	_assert_error(errors, [PZ + ": hp: missing required key"])


func test_missing_nested_required_key_has_full_path() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["mobility"].erase("turn_dps_moving"))
	_assert_error(errors, [PZ + ": mobility.turn_dps_moving: missing required key"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["armour"]["front"].erase("slope_deg"))
	_assert_error(errors, [PZ + ": armour.front.slope_deg: missing required key"])


func test_wrong_type_and_range() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["hp"] = "500")
	_assert_error(errors, [PZ + ": hp: expected an integer", "string '500'"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["mobility"]["max_fwd_mps"] = 0)
	_assert_error(errors, ["mobility.max_fwd_mps: must be > 0"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["turret"]["casemate"] = "yes")
	_assert_error(errors, ["turret.casemate: expected true or false"])


func test_int_means_whole_number() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["hp"] = 500.5)
	_assert_error(errors, [PZ + ": hp: expected a whole number, got 500.5"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["hp"] = 500.0)
	assert_eq(errors, PackedStringArray(), "500.0 is a whole number")
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["tier"] = 0)
	_assert_error(errors, ["rosters/germany.json: tiers[2].families[0].id: tank 'test_pz' has tier 0, listed under tier 2"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["tier"] = -1)
	_assert_error(errors, [PZ + ": tier: must be >= 0"])


func test_enums() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["role"] = "artillery")
	_assert_error(errors, [PZ + ": role: 'artillery' is not one of"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["mobility"]["mass_class"] = "super")
	_assert_error(errors, ["mobility.mass_class: 'super' is not one of light, medium, heavy"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["nation"] = "japan")
	_assert_error(errors, [PZ + ": nation: 'japan' is not one of"])


func test_side_must_match_folder() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["side"] = "allies")
	_assert_error(errors, [PZ + ": side: 'allies' does not match the folder tanks/germany/"])
	errors = _load_mutated(SHERMAN, func(d: Dictionary) -> void: d["side"] = "germany")
	_assert_error(errors, [SHERMAN + ": side: 'germany' does not match the folder tanks/allies/"])


func test_nation_must_fit_side() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["nation"] = "usa")
	_assert_error(errors, [PZ + ": nation: 'usa' does not fit side 'germany'"])
	errors = _load_mutated(SHERMAN, func(d: Dictionary) -> void: d["nation"] = "germany")
	_assert_error(errors, [SHERMAN + ": nation: 'germany' does not fit side 'allies'"])


func test_broken_gun_reference() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["gun"] = "no_such_gun")
	assert_eq(errors.size(), 1, str(errors))
	_assert_error(errors, [PZ + ": gun: unknown gun id 'no_such_gun'"])


func test_casemate_without_gun_arc_is_an_error() -> void:
	var errors := _load_mutated(JAGD, func(d: Dictionary) -> void: d["turret"].erase("gun_arc_deg"))
	assert_eq(errors.size(), 1, str(errors))
	_assert_error(errors, [JAGD + ": turret.gun_arc_deg: required when turret.casemate is true"])


func test_turreted_tank_needs_turret_shape() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["shape"].erase("turret"))
	assert_eq(errors.size(), 1, str(errors))
	_assert_error(errors, [PZ + ": shape.turret: missing required key"])


func test_turret_shape_keys_are_checked_when_present() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["shape"]["turret"].erase("pivot_offset_m"))
	_assert_error(errors, [PZ + ": shape.turret.pivot_offset_m: missing required key"])


func test_negative_pivot_offset_is_fine() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["shape"]["turret"]["pivot_offset_m"] = -1.5)
	assert_eq(errors, PackedStringArray())


func test_turret_box_offset_is_optional_and_may_be_negative() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["shape"]["turret"]["box_offset_m"] = -0.8)
	assert_eq(errors, PackedStringArray(), "optional float, either sign")
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["shape"]["turret"]["box_offset_m"] = "far")
	assert_false(errors.is_empty(), "must be a number")


func test_zero_roof_armour_is_fine() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["armour"]["roof_mm"] = 0)
	assert_eq(errors, PackedStringArray(), "open-topped vehicles")


# --- guns -----------------------------------------------------------------------------------------------------

func test_pen_table_ref_must_be_ascending() -> void:
	var errors := _load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"]["ap"]["pen_mm_table_ref"] = {"0": 100, "150": 60, "50": 90})
	_assert_error(errors, [GUN_A + ": ammo.ap.pen_mm_table_ref[\"50\"]: keys must be strictly ascending"])


func test_pen_table_equal_keys_are_not_ascending() -> void:
	# JSON parsing keeps the last duplicate, so "50.0" vs "50" is the way to get equal distances
	var errors := _load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"]["ap"]["pen_mm_table_ref"] = {"0": 100, "50": 90, "50.0": 80})
	_assert_error(errors, ["keys must be strictly ascending"])


func test_pen_table_first_key_must_be_zero() -> void:
	var errors := _load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"]["ap"]["pen_mm_table_ref"] = {"10": 100, "50": 90})
	_assert_error(errors, [GUN_A + ": ammo.ap.pen_mm_table_ref: first key must be \"0\", got \"10\""])


func test_pen_table_keys_and_values_must_be_numbers() -> void:
	var errors := _load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"]["ap"]["pen_mm_table_ref"] = {"0": 100, "far": 90})
	_assert_error(errors, ["pen_mm_table_ref[\"far\"]: key is not a number"])
	errors = _load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"]["ap"]["pen_mm_table_ref"] = {"0": "lots"})
	_assert_error(errors, ["pen_mm_table_ref[\"0\"]: expected a number (mm)"])
	errors = _load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"]["ap"]["pen_mm_table_ref"] = {})
	_assert_error(errors, ["ammo.ap.pen_mm_table_ref: must have at least the entry \"0\""])


func test_pen_table_ref_is_checked_for_he_too() -> void:
	var errors := _load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"]["he"]["pen_mm_table_ref"] = {"5": 20})
	_assert_error(errors, [GUN_A + ": ammo.he.pen_mm_table_ref: first key must be \"0\""])


func test_gun_with_he_only_is_not_enough() -> void:
	# an he without penetration data cannot be fired: it does not count as a usable ammo kind
	var errors := _load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"].erase("ap")
		d["ammo"].erase("ap_tungsten")   # the fixture's second ap round is firable too
		d["ammo"]["he"].erase("pen_mm")
		d["default_ammo"] = "he")
	_assert_error(errors, [GUN_A + ": ammo: needs at least one of ap / heat / he", "he alone without penetration"])


func test_gun_dispersion_keys() -> void:
	var errors := _load_mutated(GUN_A, func(d: Dictionary) -> void: d["dispersion"].erase("recovery_s"))
	_assert_error(errors, [GUN_A + ": dispersion.recovery_s: missing required key"])


# --- maps -----------------------------------------------------------------------------------------------------

func test_map_requires_bounds_obstacles_starts() -> void:
	var errors := _load_mutated(MAP, func(d: Dictionary) -> void:
		d.erase("bounds")
		d.erase("starts"))
	_assert_error(errors, [MAP + ": bounds: missing required key"])
	_assert_error(errors, [MAP + ": starts: missing required key"])


func test_map_bounds_min_below_max() -> void:
	var errors := _load_mutated(MAP, func(d: Dictionary) -> void: d["bounds"]["min"] = [60, -50])
	_assert_error(errors, [MAP + ": bounds: min must be below max"])


func test_map_obstacle_checks() -> void:
	var errors := _load_mutated(MAP, func(d: Dictionary) -> void: d["obstacles"][1]["id"] = "house_1")
	_assert_error(errors, [MAP + ": obstacles[1].id: duplicate obstacle id 'house_1'"])
	errors = _load_mutated(MAP, func(d: Dictionary) -> void: d["obstacles"][0]["id"] = "wreck_3")
	_assert_error(errors, [MAP + ": obstacles[0].id: obstacle ids must not start with 'wreck_'"])
	errors = _load_mutated(MAP, func(d: Dictionary) -> void: d["obstacles"][0]["height"] = "medium")
	_assert_error(errors, [MAP + ": obstacles[0].height: 'medium' is not one of low, high"])
	errors = _load_mutated(MAP, func(d: Dictionary) -> void: d["obstacles"][0].erase("size"))
	_assert_error(errors, [MAP + ": obstacles[0].size: missing required key"])
	errors = _load_mutated(MAP, func(d: Dictionary) -> void: d["obstacles"][2]["points"] = [[0, 0], [4, 0]])
	_assert_error(errors, [MAP + ": obstacles[2].points: expected an array of at least 3"])


func test_map_poly_must_be_convex() -> void:
	var errors := _load_mutated(MAP, func(d: Dictionary) -> void:
		d["obstacles"][2]["points"] = [[0, 0], [10, 0], [2, 2], [0, 10]])
	_assert_error(errors, [MAP + ": obstacles[2].points: polygon must be convex"])


func test_map_start_checks() -> void:
	var errors := _load_mutated(MAP, func(d: Dictionary) -> void: d["starts"]["headon"][1]["team"] = 2)
	_assert_error(errors, [MAP + ": starts.headon[1].team: must be 0 or 1"])
	errors = _load_mutated(MAP, func(d: Dictionary) -> void: d["starts"]["headon"][0]["pos"] = [1])
	_assert_error(errors, [MAP + ": starts.headon[0].pos: expected [x, z]"])
	errors = _load_mutated(MAP, func(d: Dictionary) -> void: d["starts"] = {})
	_assert_error(errors, [MAP + ": starts: needs at least one scenario"])


## Adds every new map key (terrain, look, ground, lanes, objectives) to the fixture map.
func _full_map(d: Dictionary) -> void:
	d["obstacles"].append_array([
		{"id": "river_1", "kind": "box", "terrain": "water", "look": "river", "center": [30, 30], "size": [10, 4]},
		{"id": "cliff_1", "kind": "poly", "terrain": "cliff", "look": "rock", "height": "high", "height_m": 12,
			"points": [[30, -30], [40, -30], [40, -20], [30, -20]]},
		{"id": "pillbox_1", "kind": "box", "look": "pillbox", "height": "low", "center": [-30, 30], "size": [3, 3]},
	])
	d["ground"] = [
		{"id": "road_1", "look": "road", "kind": "box", "center": [0, 20], "size": [4, 30]},
		{"id": "ford_1", "look": "ford", "kind": "poly", "points": [[0, 0], [5, 0], [5, 5], [0, 5]]},
	]
	d["lanes"] = [{"id": "mid", "name": "Middle", "points": [[0, 40], [0, -40]], "width_m": 20}]
	d["objectives"] = [
		{"id": "hq_a", "kind": "hq", "team": 0, "pos": [0, 45], "radius_m": 6, "label": "HQ"},
		{"id": "yard", "kind": "repair", "team": null, "pos": [10, 10], "radius_m": 8, "label": "Yard", "heal_frac_s": 0.02},
		{"id": "depot_1", "kind": "depot", "team": 1, "pos": [-10, -10], "radius_m": 5, "label": "Depot"},
	]


func _load_full(mutate: Callable) -> PackedStringArray:
	return _load_mutated(MAP, func(d: Dictionary) -> void:
		_full_map(d)
		mutate.call(d))


func test_map_with_all_new_keys_is_valid() -> void:
	assert_eq(_load_full(func(_d: Dictionary) -> void: pass), PackedStringArray())


func test_map_water_and_cliff_checks() -> void:
	var errors := _load_full(func(d: Dictionary) -> void: d["obstacles"][3]["height"] = "high")
	_assert_error(errors, [MAP + ": obstacles[3].height: water has no height"])
	errors = _load_full(func(d: Dictionary) -> void: d["obstacles"][3]["height_m"] = 2)
	_assert_error(errors, [MAP + ": obstacles[3].height_m: water has no height"])
	errors = _load_full(func(d: Dictionary) -> void: d["obstacles"][4].erase("height_m"))
	_assert_error(errors, [MAP + ": obstacles[4].height_m: a cliff needs height_m"])
	errors = _load_full(func(d: Dictionary) -> void: d["obstacles"][4]["height"] = "low")
	_assert_error(errors, [MAP + ": obstacles[4].height: a cliff must have height"])
	errors = _load_full(func(d: Dictionary) -> void: d["obstacles"][4].erase("height"))
	_assert_error(errors, [MAP + ": obstacles[4].height: a cliff must have height"])
	errors = _load_full(func(d: Dictionary) -> void: d["obstacles"][3]["terrain"] = "lava")
	_assert_error(errors, [MAP + ": obstacles[3].terrain: 'lava' is not one of obstacle, water, cliff"])
	errors = _load_full(func(d: Dictionary) -> void: d["obstacles"][5]["prop"] = 7)
	_assert_error(errors, [MAP + ": obstacles[5].prop", "non-empty string"])
	errors = _load_full(func(d: Dictionary) -> void: d["obstacles"][5]["prop"] = "house_a")
	assert_eq(errors, PackedStringArray(), "an optional view-only prop id is accepted")
	errors = _load_full(func(d: Dictionary) -> void: d["obstacles"][5].erase("height"))
	_assert_error(errors, [MAP + ": obstacles[5].height: missing required key"])


func test_map_look_checks() -> void:
	var errors := _load_full(func(d: Dictionary) -> void: d["obstacles"][5]["look"] = "castle")
	_assert_error(errors, [MAP + ": obstacles[5].look: 'castle' is not one of house, barn"])
	errors = _load_full(func(d: Dictionary) -> void: d["ground"][0]["look"] = "river")
	_assert_error(errors, [MAP + ": ground[0].look: 'river' is not one of road, ford"])


func test_map_ground_checks() -> void:
	var errors := _load_full(func(d: Dictionary) -> void: d["ground"][1]["id"] = "road_1")
	_assert_error(errors, [MAP + ": ground[1].id: duplicate ground id 'road_1'"])
	errors = _load_full(func(d: Dictionary) -> void: d["ground"][0]["size"] = [0, 5])
	_assert_error(errors, [MAP + ": ground[0].size: width and depth must be > 0"])
	errors = _load_full(func(d: Dictionary) -> void: d["ground"][1]["points"] = [[0, 0], [10, 0], [2, 2], [0, 10]])
	_assert_error(errors, [MAP + ": ground[1].points: polygon must be convex"])
	errors = _load_full(func(d: Dictionary) -> void: d["ground"][0]["kind"] = "circle")
	_assert_error(errors, [MAP + ": ground[0].kind: 'circle' is not one of box, poly"])


func test_map_lane_checks() -> void:
	var errors := _load_full(func(d: Dictionary) -> void: d["lanes"][0]["points"] = [[0, 0]])
	_assert_error(errors, [MAP + ": lanes[0].points: a lane needs at least 2"])
	errors = _load_full(func(d: Dictionary) -> void: d["lanes"][0]["width_m"] = 0)
	_assert_error(errors, [MAP + ": lanes[0].width_m: must be > 0"])
	errors = _load_full(func(d: Dictionary) -> void: d["lanes"].append(d["lanes"][0].duplicate()))
	_assert_error(errors, [MAP + ": lanes[1].id: duplicate lane id 'mid'"])
	errors = _load_full(func(d: Dictionary) -> void: d["lanes"][0]["points"] = [[0, 0], [1]])
	_assert_error(errors, [MAP + ": lanes[0].points[1]: expected [x, z]"])
	errors = _load_full(func(d: Dictionary) -> void: d["lanes"][0].erase("name"))
	_assert_error(errors, [MAP + ": lanes[0].name: missing required key"])


func test_map_objective_checks() -> void:
	var errors := _load_full(func(d: Dictionary) -> void: d["objectives"][0]["kind"] = "castle")
	_assert_error(errors, [MAP + ": objectives[0].kind: 'castle' is not one of hq, depot"])
	errors = _load_full(func(d: Dictionary) -> void: d["objectives"][0]["team"] = 2)
	_assert_error(errors, [MAP + ": objectives[0].team: must be 0, 1 or null"])
	errors = _load_full(func(d: Dictionary) -> void: d["objectives"][0].erase("team"))
	_assert_error(errors, [MAP + ": objectives[0].team: missing required key"])
	errors = _load_full(func(d: Dictionary) -> void: d["objectives"][2]["heal_frac_s"] = 0.01)
	_assert_error(errors, [MAP + ": objectives[2].heal_frac_s: only a repair objective heals"])
	errors = _load_full(func(d: Dictionary) -> void: d["objectives"][1]["heal_frac_s"] = -0.01)
	_assert_error(errors, [MAP + ": objectives[1].heal_frac_s: must be >= 0"])
	errors = _load_full(func(d: Dictionary) -> void: d["objectives"][1]["radius_m"] = 0)
	_assert_error(errors, [MAP + ": objectives[1].radius_m: must be > 0"])
	errors = _load_full(func(d: Dictionary) -> void: d["objectives"][1]["pos"] = [51, 0])
	_assert_error(errors, [MAP + ": objectives[1].pos: objective is outside the map bounds"])
	errors = _load_full(func(d: Dictionary) -> void: d["objectives"][1]["pos"] = [50, -50])
	assert_eq(errors, PackedStringArray(), "exactly on the bounds edge is inside")
	errors = _load_full(func(d: Dictionary) -> void: d["objectives"][2]["id"] = "hq_a")
	_assert_error(errors, [MAP + ": objectives[2].id: duplicate objective id 'hq_a'"])
	errors = _load_full(func(d: Dictionary) -> void: d["objectives"][0].erase("label"))
	_assert_error(errors, [MAP + ": objectives[0].label: missing required key"])


func test_map_starts_must_be_inside_bounds() -> void:
	var errors := _load_mutated(MAP, func(d: Dictionary) -> void: d["starts"]["headon"][0]["pos"] = [0, 50.5])
	_assert_error(errors, [MAP + ": starts.headon[0].pos: start position is outside the map bounds"])
	errors = _load_mutated(MAP, func(d: Dictionary) -> void: d["starts"]["headon"][0]["pos"] = [0, 50])
	assert_eq(errors, PackedStringArray(), "on the edge is inside")


# --- rules ----------------------------------------------------------------------------------------------------

func test_sim_rules_checks() -> void:
	var errors := _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d["tick_hz"] = 30.5)
	_assert_error(errors, ["rules/sim.json: tick_hz: expected a whole number"])
	errors = _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d["collision"].erase("mass_push_share"))
	_assert_error(errors, ["rules/sim.json: collision.mass_push_share: missing required key"])
	errors = _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d["collision"]["speed_keep_mult"] = 1.5)
	_assert_error(errors, ["rules/sim.json: collision.speed_keep_mult: must be between 0 and 1"])
	errors = _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d["collision"]["mass_push_share"].erase("heavy"))
	_assert_error(errors, ["collision.mass_push_share.heavy: missing required key"])
	errors = _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d.erase("wreck_lifetime_s"))
	_assert_error(errors, ["rules/sim.json: wreck_lifetime_s: missing required key"])
	errors = _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d.erase("shells"))
	_assert_error(errors, ["rules/sim.json: shells: missing required key"])
	for key: String in ["aim_hull_frac", "aim_snap_m", "default_aim_height_m", "vertical_dispersion_mult"]:
		errors = _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d["shells"].erase(key))
		_assert_error(errors, ["rules/sim.json: shells.%s: missing required key" % key])
	errors = _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d["shells"]["aim_hull_frac"] = 1.5)
	_assert_error(errors, ["rules/sim.json: shells.aim_hull_frac: must be between 0 and 1"])
	errors = _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d["shells"]["aim_snap_m"] = 0)
	_assert_error(errors, ["rules/sim.json: shells.aim_snap_m: must be > 0"])
	errors = _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d["shells"]["vertical_dispersion_mult"] = -0.1)
	_assert_error(errors, ["rules/sim.json: shells.vertical_dispersion_mult: must be >= 0"])
	# ADR 0032: the hull-down keys are gone, the real and fixture rules do not have them
	for dir: String in ["res://data", "res://tests/fixtures/data_valid"]:
		var sim: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/rules/sim.json"))
		assert_false((sim["shells"] as Dictionary).has("low_cover_m"), dir)
		assert_false((sim["shells"] as Dictionary).has("hull_down_vertical_mult"), dir)
	errors = _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d.erase("movement"))
	_assert_error(errors, ["rules/sim.json: movement: missing required key"])
	errors = _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d["movement"]["standing_speed_mps"] = 0)
	_assert_error(errors, ["rules/sim.json: movement.standing_speed_mps: must be > 0"])


func test_armour_rules_checks() -> void:
	var errors := _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d.erase("chip_mult"))
	_assert_error(errors, ["rules/armour.json: chip_mult: missing required key"])
	errors = _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d.erase("damage_curve"))
	_assert_error(errors, ["rules/armour.json: damage_curve: missing required key"])


func test_armour_rules_new_keys_are_required_and_checked() -> void:
	for key in ["face_bonus_max_angle_deg", "damage_curve", "he_min_mult"]:
		var errors := _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d.erase(key))
		_assert_error(errors, ["rules/armour.json: %s: missing required key" % key])
	var errors := _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d["he_min_mult"] = 1.5)
	_assert_error(errors, ["rules/armour.json: he_min_mult: must be between 0 and 1"])
	errors = _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d["face_bonus_max_angle_deg"] = 91)
	_assert_error(errors, ["rules/armour.json: face_bonus_max_angle_deg: must be at most 90"])
	errors = _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d["face_bonus_max_angle_deg"] = 90)
	assert_eq(errors, PackedStringArray(), "90 is the largest angle (every glancing hit keeps the bonus)")


func test_damage_curve_checks() -> void:
	# ADR 0032: a list of [r, mult] pairs, r strictly descending from exactly 1.0, mult in (0, 1]
	var errors := _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d["damage_curve"] = "x")
	_assert_error(errors, ["rules/armour.json: damage_curve: expected an array"])
	errors = _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d["damage_curve"] = [])
	_assert_error(errors, ["rules/armour.json: damage_curve: needs at least one"])
	errors = _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d["damage_curve"] = [[0.95, 1.0], [0.7, 0.4]])
	_assert_error(errors, ["damage_curve[0]", "first point must have r exactly 1.0"])
	errors = _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d["damage_curve"] = [[1.0, 1.0], [0.8, 0.7], [0.8, 0.5]])
	_assert_error(errors, ["damage_curve[2]", "strictly descending"])
	errors = _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d["damage_curve"] = [[1.0, 1.0], [0.7, 0.4], [0.8, 0.5]])
	_assert_error(errors, ["damage_curve[2]", "strictly descending"])
	errors = _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d["damage_curve"] = [[1.0, 1.0], [0.7, 0.0]])
	_assert_error(errors, ["damage_curve[1]", "mult must be in (0, 1]"])
	errors = _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d["damage_curve"] = [[1.0, 1.0], [0.7, 1.2]])
	_assert_error(errors, ["damage_curve[1]", "mult must be in (0, 1]"])
	errors = _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d["damage_curve"] = [[1.0, 1.0], [0.0, 0.5]])
	_assert_error(errors, ["damage_curve[1]", "r must be > 0"])
	errors = _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d["damage_curve"] = [[1.0, 1.0], ["a", 0.5]])
	_assert_error(errors, ["damage_curve[1]", "expected [r, mult]"])
	errors = _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d["damage_curve"] = [[1.0]])
	_assert_error(errors, ["damage_curve[0]", "expected [r, mult]"])
	errors = _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d["damage_curve"] = [[1.0, 1.0]])
	assert_eq(errors, PackedStringArray(), "a single point is a valid curve (full damage down to r 1, then chip)")


func test_damage_curve_never_rises_and_the_chip_is_below_it() -> void:
	var errors := _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d["damage_curve"] = [[1.0, 0.8], [0.8, 0.9]])
	_assert_error(errors, ["damage_curve[1]", "must not rise as r falls"])
	errors = _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d["damage_curve"] = [[1.0, 1.0], [0.9, 0.5], [0.8, 0.6]])
	_assert_error(errors, ["damage_curve[2]", "must not rise as r falls"])
	errors = _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d["damage_curve"] = [[1.0, 1.0], [0.8, 1.0], [0.7, 0.4]])
	assert_eq(errors, PackedStringArray(), "equal neighbours are fine (a plateau)")
	errors = _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d["chip_mult"] = 0.4)
	_assert_error(errors, ["chip_mult", "must be below the last damage_curve mult"])
	errors = _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d["chip_mult"] = 0.5)
	_assert_error(errors, ["chip_mult", "must be below the last damage_curve mult"])
	errors = _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d["chip_mult"] = 0.39)
	assert_eq(errors, PackedStringArray(), "just below the last mult (0.4)")


func test_removed_hull_down_and_old_curve_keys_are_not_in_the_rules() -> void:
	for dir: String in ["res://data", "res://tests/fixtures/data_valid"]:
		var armour: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/rules/armour.json"))
		for key: String in ["partial_r_min", "partial_min_mult", "partial_curve_exp", "he_splash_damage_mult", "he_armour_factor",
				"he_reference_mm"]:
			assert_false(armour.has(key), "%s/rules/armour.json has no %s" % [dir, key])
		assert_true(armour.has("damage_curve"))
		var text := FileAccess.get_file_as_string(dir + "/rules/sim.json")
		assert_false(text.contains("\"low_cover_m\""), dir)
		assert_false(text.contains("\"hull_down_vertical_mult\""), dir)
		var ai: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/ai/difficulty.json"))
		for key: String in ["hull_down_flank_chance", "hold_score", "hold_seek_m", "push_seek_m", "arc_hold_score"]:
			assert_false((ai["brain"] as Dictionary).has(key), "%s has no brain.%s" % [dir, key])
		for lv: String in ai["levels"]:
			assert_false((ai["levels"][lv] as Dictionary).has("hull_down_engage_mult"))
			assert_false((ai["levels"][lv] as Dictionary).has("hold_hp_frac"))


func test_ai_file_needs_id_and_source() -> void:
	var errors := _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d.erase("source"))
	_assert_error(errors, ["ai/difficulty.json: source: missing required key"])


# --- view data -------------------------------------------------------------------------------------------------

## Fixture copy with a view/<name>.json written from `d`; returns the errors of loading it.
func _load_with_view(name: String, d: Dictionary) -> PackedStringArray:
	var dir := _copy_fixture()
	_write(dir, "view/%s.json" % name, d)
	return DataDB.new().load_dir(dir)


func test_view_files_are_optional_and_loaded_by_name() -> void:
	var dir := _copy_fixture()
	var db := DataDB.new()
	assert_eq(db.load_dir(dir), PackedStringArray())
	assert_eq(db.view_names(), PackedStringArray())
	assert_eq(db.view("camera"), {})
	_write(dir, "view/other.json", {"id": "other", "source": "estimated", "x": 1})
	assert_eq(db.load_dir(dir), PackedStringArray(), "unknown view names only need id and source")
	assert_true(db.has_view("other"))
	assert_eq(db.view("other")["x"], 1.0)
	assert_eq(db.view_names(), PackedStringArray(["other"]))


func test_real_view_files_are_all_loaded() -> void:
	var db := DataDB.new()
	db.load_dir("res://data")
	for n in ["audio", "camera", "controls", "duel", "effects", "hud", "models", "world"]:
		assert_true(db.has_view(n), "view/%s.json" % n)


func test_view_header_is_checked() -> void:
	_assert_error(_load_with_view("other", {"id": "wrong", "source": "estimated"}), ["view/other.json", "id"])
	_assert_error(_load_with_view("other", {"id": "other"}), ["view/other.json", "source"])


func test_view_schema_missing_key_wrong_type_and_colour() -> void:
	var real := JSON.parse_string(FileAccess.get_file_as_string("res://data/view/camera.json")) as Dictionary
	var broken := real.duplicate(true)
	(broken["follow"] as Dictionary).erase("pitch_deg")
	_assert_error(_load_with_view("camera", broken), ["view/camera.json", "follow.pitch_deg", "missing"])
	broken = real.duplicate(true)
	broken["follow"]["zoom_rects_m"]["close"] = [400.0, 300.0]
	_assert_error(_load_with_view("camera", broken), ["follow.zoom_rects_m", "close", "default"])
	broken = real.duplicate(true)
	broken["follow"]["zoom_rects_m"]["far"] = [200.0, -1.0]
	_assert_error(_load_with_view("camera", broken), ["follow.zoom_rects_m.far", "> 0"])
	broken = real.duplicate(true)
	broken["follow"]["zoom_rects_m"]["far"] = [400.0, 199.0]
	_assert_error(_load_with_view("camera", broken), ["follow.zoom_rects_m.far", "2 x", "vision.default_m"])
	broken["follow"]["zoom_rects_m"]["far"] = [400.0, 200.0]
	assert_eq(_load_with_view("camera", broken), PackedStringArray(), "exactly twice the sight range is enough")
	var hud := JSON.parse_string(FileAccess.get_file_as_string("res://data/view/hud.json")) as Dictionary
	hud["outline"]["colors"]["pen"] = [1.0, 0.0]
	_assert_error(_load_with_view("hud", hud), ["view/hud.json", "outline.colors.pen", "colour"])
	hud["outline"]["colors"]["pen"] = [1.0, 0.0, 2.0]
	_assert_error(_load_with_view("hud", hud), ["outline.colors.pen", "colour"])


func _real_view(name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/view/%s.json" % name)) as Dictionary


## duel.json pointing at the fixture's map, tanks and start.
func _fixture_duel() -> Dictionary:
	var d := _real_view("duel")
	d["default_map"] = "test_arena"
	d["default_player_tank"] = "test_pz"
	d["default_target_tank"] = "test_sherman"
	d["default_start"] = "headon"
	d["default_loadouts"] = {"test_pz": {"gun": "test_gun_b", "kit": "test_skirt"}}
	d["maps"] = [{"id": "test_arena", "label": "Test arena", "default_start": "headon"}]
	return d


func test_duel_default_loadouts_name_configurations() -> void:
	var d := _fixture_duel()
	d["default_loadouts"] = {"test_family": {"configuration": "heavy_turret", "gun": "test_gun_heat", "kit": "test_skirt"}}
	assert_eq(_load_with_view("duel", d), PackedStringArray(), "configuration + its gun + a kit it allows")
	d["default_loadouts"] = {"test_family": {}}
	assert_eq(_load_with_view("duel", d), PackedStringArray(), "no configuration: the stock one")
	d["default_loadouts"] = {"test_family": {"configuration": "ghost"}}
	_assert_error(_load_with_view("duel", d), ["default_loadouts.test_family", "configuration 'ghost' does not exist"])
	d["default_loadouts"] = {"test_family": {"configuration": "planned_support"}}
	_assert_error(_load_with_view("duel", d), ["default_loadouts.test_family", "configuration 'planned_support' is planned"])
	d["default_loadouts"] = {"test_family": {"gun": "test_gun_b"}}
	_assert_error(_load_with_view("duel", d), ["default_loadouts.test_family", "gun 'test_gun_b' is not in the guns of configuration 'base'"])
	d["default_loadouts"] = {"test_family": {"configuration": "heavy_turret", "gun": "test_gun_a"}}
	_assert_error(_load_with_view("duel", d), ["gun 'test_gun_a' is not in the guns of configuration 'heavy_turret'"])
	d["default_loadouts"] = {"test_family": {"configuration": "heavy_turret", "kit": "test_plate"}}
	_assert_error(_load_with_view("duel", d), ["kit 'test_plate' is excluded by configuration 'heavy_turret'"])
	d["default_loadouts"] = {"test_family": {"configuration": "casemate", "engine": "test_engine_b"}}
	_assert_error(_load_with_view("duel", d), ["engine 'test_engine_b' is excluded by configuration 'casemate'"])
	d["default_loadouts"] = {"test_family": {"wheels": "x"}}
	_assert_error(_load_with_view("duel", d), ["unknown loadout key 'wheels' (only configuration, gun, kit, engine, hull, ammo)"])
	d["default_loadouts"] = {"test_pz": {"configuration": "stock"}}
	assert_eq(_load_with_view("duel", d), PackedStringArray(), "a tank without configurations has the implicit stock one")
	d["default_loadouts"] = {"test_pz": {"configuration": "other"}}
	_assert_error(_load_with_view("duel", d), ["configuration 'other' does not exist"])


func test_view_duel_defaults_must_exist() -> void:
	assert_eq(_load_with_view("duel", _fixture_duel()), PackedStringArray(), "valid against the fixture")
	var d := _fixture_duel()
	d["default_map"] = "nowhere"
	_assert_error(_load_with_view("duel", d), ["view/duel.json", "default_map", "nowhere"])
	d = _fixture_duel()
	d["default_player_tank"] = "ghost"
	_assert_error(_load_with_view("duel", d), ["default_player_tank", "ghost"])
	d = _fixture_duel()
	d["default_target_tank"] = "ghost"
	_assert_error(_load_with_view("duel", d), ["default_target_tank", "ghost"])
	d = _fixture_duel()
	d["default_start"] = "flank"
	_assert_error(_load_with_view("duel", d), ["default_start", "flank"])


func test_view_audio_caliber_map_must_point_at_cues() -> void:
	assert_eq(_load_with_view("audio", _real_view("audio")), PackedStringArray())
	var a := _real_view("audio")
	a["fire_by_caliber_mm"]["88"] = "fire_999"
	_assert_error(_load_with_view("audio", a), ["fire_by_caliber_mm.88", "fire_999"])
	a = _real_view("audio")
	a["fire_by_caliber_mm"] = {}
	_assert_error(_load_with_view("audio", a), ["fire_by_caliber_mm"])
	a = _real_view("audio")
	a["fire_by_caliber_mm"] = {"big": "fire_75"}
	_assert_error(_load_with_view("audio", a), ["fire_by_caliber_mm.big", "caliber"])


func test_view_audio_requires_every_cue() -> void:
	var a := _real_view("audio")
	(a["cues"] as Dictionary).erase("ricochet")
	_assert_error(_load_with_view("audio", a), ["view/audio.json", "cues.ricochet", "missing"])


func test_real_view_data_has_no_dead_keys() -> void:
	# keys the code never reads were removed; the schema must not ask for them either
	var fx := _real_view("effects")
	assert_false((fx["tracer"] as Dictionary).has("head_color"))
	assert_false((fx["shake"] as Dictionary).has("max_roll_deg"))
	assert_false((fx["bounce"] as Dictionary).has("height_m"))
	assert_false((fx["dust"] as Dictionary).has("flash_duration_s"))


func test_ai_difficulty_keys_are_checked() -> void:
	var errors := _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["levels"]["hard"].erase("reaction_ticks"))
	_assert_error(errors, ["ai/difficulty.json: levels.hard.reaction_ticks: missing required key"])
	errors = _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["levels"].erase("easy"))
	_assert_error(errors, ["ai/difficulty.json: levels.easy: missing required key"])
	errors = _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["levels"]["normal"]["lead_accuracy"] = 1.5)
	_assert_error(errors, ["ai/difficulty.json: levels.normal.lead_accuracy: must be between 0 and 1"])
	errors = _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["levels"]["normal"]["reaction_ticks"] = 2.5)
	_assert_error(errors, ["ai/difficulty.json: levels.normal.reaction_ticks: expected a whole number"])
	errors = _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["levels"]["normal"]["reaction_ticks"] = 0)
	assert_eq(errors, PackedStringArray(), "0 reaction ticks is allowed")
	errors = _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["levels"]["normal"]["reaction_ticks"] = -1)
	_assert_error(errors, ["ai/difficulty.json: levels.normal.reaction_ticks: must be >= 0"])
	errors = _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["brain"]["think_x"] = 1; d["brain"].erase("steer_gain"))
	_assert_error(errors, ["ai/difficulty.json: brain.steer_gain: missing required key"])
	errors = _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["brain"].erase("flank_gain_frac"); d["brain"].erase("flank_step_deg"))
	_assert_error(errors, ["ai/difficulty.json: brain.flank_gain_frac: missing required key"])
	_assert_error(errors, ["ai/difficulty.json: brain.flank_step_deg: missing required key"])


func test_ai_difficulty_cross_checks() -> void:
	var errors := _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["brain"]["fire_tol_min_deg"] = 9)
	_assert_error(errors, ["ai/difficulty.json: brain.fire_tol_min_deg: must not be above brain.fire_tol_max_deg"])
	errors = _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["brain"]["cover_seek_m"] = 41)
	_assert_error(errors, ["ai/difficulty.json: brain.cover_seek_m: must not be above brain.cover_search_m"])
	errors = _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["brain"]["cover_seek_m"] = 40)
	assert_eq(errors, PackedStringArray(), "equal is fine")
	errors = _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["levels"]["hard"]["max_angle_deg"] = 85)
	_assert_error(errors, ["ai/difficulty.json: levels.hard.max_angle_deg: must be below 80"])
	errors = _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["brain"]["align_full_deg"] = 80)
	_assert_error(errors, ["ai/difficulty.json: brain.align_full_deg: must be below brain.align_zero_deg, which must be below 90"])
	errors = _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["brain"].erase("idle_aim_m"))
	_assert_error(errors, ["ai/difficulty.json: brain.idle_aim_m: missing required key"])


# --- tier data: tank upgrades ----------------------------------------------------------------------------------

func test_unknown_upgrade_references() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["upgrades"]["guns"][1]["gun"] = "no_such_gun")
	_assert_error(errors, [PZ + ": upgrades.guns[1].gun: unknown gun id 'no_such_gun'"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["upgrades"]["kits"][0]["kit"] = "no_such_kit")
	_assert_error(errors, [PZ + ": upgrades.kits[0].kit: unknown kit id 'no_such_kit'", "kits/no_such_kit.json"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["upgrades"]["engines"][1]["engine"] = "no_such_engine")
	_assert_error(errors, [PZ + ": upgrades.engines[1].engine: unknown engine id 'no_such_engine'"])


func test_duplicate_upgrade_ids() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["upgrades"]["guns"][2]["gun"] = "test_gun_b")
	_assert_error(errors, [PZ + ": upgrades.guns[2].gun: duplicate gun 'test_gun_b'"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["upgrades"]["kits"][1]["kit"] = "test_skirt")
	_assert_error(errors, [PZ + ": upgrades.kits[1].kit: duplicate kit 'test_skirt'"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["upgrades"]["engines"][1]["engine"] = "test_engine_a")
	_assert_error(errors, [PZ + ": upgrades.engines[1].engine: duplicate engine 'test_engine_a'"])


func test_exactly_one_stock_gun() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["upgrades"]["guns"][0]["stock"] = false)
	_assert_error(errors, [PZ + ": upgrades.guns: needs exactly one entry with stock true, found 0"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["upgrades"]["guns"][1]["stock"] = true)
	_assert_error(errors, [PZ + ": upgrades.guns: needs exactly one entry with stock true, found 2"])


func test_stock_gun_is_free_and_has_no_requires() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["upgrades"]["guns"][0]["price"] = 50)
	_assert_error(errors, [PZ + ": upgrades.guns[0].price: the stock entry must cost 0"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["upgrades"]["guns"][0]["requires"] = "test_gun_b")
	_assert_error(errors, [PZ + ": upgrades.guns[0].requires: the stock entry must have requires null"])


func test_requires_must_name_an_entry_of_the_same_list() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["upgrades"]["guns"][1]["requires"] = "test_gun_zzz")
	_assert_error(errors, [PZ + ": upgrades.guns[1].requires: 'test_gun_zzz' is not in upgrades.guns"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["upgrades"]["engines"][1]["requires"] = "test_engine_zzz")
	_assert_error(errors, [PZ + ": upgrades.engines[1].requires: 'test_engine_zzz' is not in upgrades.engines"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["upgrades"]["guns"][1]["requires"] = 7)
	_assert_error(errors, [PZ + ": upgrades.guns[1].requires: expected an id or null"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["upgrades"]["guns"][1].erase("requires"))
	assert_eq(errors, PackedStringArray(), "absent requires means null")


func test_requires_cycles_are_errors() -> void:
	# gun_a is the stock gun (requires must stay null), so the loop is gun_b <-> gun_heat
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["upgrades"]["guns"][1]["requires"] = "test_gun_heat")
	_assert_error(errors, [PZ + ": upgrades.guns", "requires loop: test_gun_b -> test_gun_heat -> test_gun_b"])
	assert_eq(errors.size(), 1, "one error per loop: " + str(errors))
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["upgrades"]["engines"][0]["requires"] = "test_engine_b")
	_assert_error(errors, [PZ + ": upgrades.engines", "requires loop: test_engine_a -> test_engine_b -> test_engine_a"])
	assert_eq(errors.size(), 1, "one error per loop: " + str(errors))
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["upgrades"]["engines"][1]["requires"] = "test_engine_b")
	_assert_error(errors, ["upgrades.engines[1].requires", "requires loop: test_engine_b -> test_engine_b"])


func test_tank_gun_must_be_the_stock_gun_of_its_upgrades() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["gun"] = "test_gun_heat")
	_assert_error(errors, [PZ + ": gun: 'test_gun_heat' must be the stock gun of upgrades.guns ('test_gun_a')"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void:
		d["upgrades"]["guns"].remove_at(2)
		d["gun"] = "test_gun_heat")
	_assert_error(errors, [PZ + ": gun: 'test_gun_heat' is not in upgrades.guns"])


func test_upgrades_guns_required_kits_and_engines_optional() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["upgrades"].erase("guns"))
	_assert_error(errors, [PZ + ": upgrades.guns: missing required key"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void:
		d["upgrades"].erase("kits")
		d["upgrades"].erase("engines"))
	assert_eq(errors, PackedStringArray(), "kits and engines may be absent")
	errors = _load_mutated(PZ, func(d: Dictionary) -> void:
		d["upgrades"]["kits"] = []
		d["upgrades"]["engines"] = [])
	assert_eq(errors, PackedStringArray(), "or empty")
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["upgrades"]["guns"][1]["price"] = -5)
	_assert_error(errors, [PZ + ": upgrades.guns[1].price: must be >= 0"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["upgrades"]["kits"][0].erase("price"))
	_assert_error(errors, [PZ + ": upgrades.kits[0].price: missing required key"])


func test_tank_price_is_a_nonnegative_whole_number() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["price"] = 0)
	assert_eq(errors, PackedStringArray(), "0 is fine")
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["price"] = -1)
	_assert_error(errors, [PZ + ": price: must be >= 0"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["price"] = 10.5)
	_assert_error(errors, [PZ + ": price: expected a whole number"])


func test_abilities_only_know_the_e_slot() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["abilities"]["Q"] = "something")
	_assert_error(errors, [PZ + ": abilities.Q: unknown ability slot"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["abilities"]["E"] = "")
	_assert_error(errors, [PZ + ": abilities.E: expected a non-empty string"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["abilities"]["E"] = 3)
	_assert_error(errors, [PZ + ": abilities.E: expected a non-empty string"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d.erase("abilities"))
	assert_eq(errors, PackedStringArray(), "abilities are optional")


func test_new_roles_are_accepted() -> void:
	for role in ["light", "support", "scout"]:
		var errors := _load_mutated(JAGD, func(d: Dictionary) -> void: d["role"] = role)
		# the roster lists test_jagd under medium, so only the roster check may complain
		for e in errors:
			assert_false(e.contains(JAGD), "role %s: %s" % [role, e])
	var errors := _load_mutated(JAGD, func(d: Dictionary) -> void: d["role"] = "artillery")
	_assert_error(errors, [JAGD + ": role: 'artillery' is not one of", "light", "support"])


# --- tier data: chassis families and configurations (ADR 0026, 0028) -----------------------------------------------------

func _cfg(d: Dictionary, i: int) -> Dictionary:
	return d["configurations"][i]


func test_family_fixture_has_every_configuration_key() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir(FIXTURE), PackedStringArray())
	var t := db.tank("test_family")
	assert_eq((t["configurations"] as Array).size(), 4)
	assert_true(t["configurations"].is_read_only())
	assert_false(t.has("abilities"))
	assert_false(t["upgrades"].has("guns"))
	var heavy: Dictionary = t["configurations"][1]
	for key in ["labels", "model", "shape", "armour_add", "mobility", "exclude_kits"]:
		assert_true(heavy.has(key), key)
	assert_true(t["configurations"][2]["casemate"])
	assert_true(t["configurations"][3]["planned"])


func test_configurations_move_abilities_and_guns_out_of_the_tank() -> void:
	var errors := _load_mutated(FAMILY, func(d: Dictionary) -> void: d["abilities"] = {"E": "x"})
	_assert_error(errors, [FAMILY + ": abilities: moved into configurations", "ADR 0026"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void:
		d["upgrades"]["guns"] = [{"gun": "test_gun_a", "price": 0, "stock": true, "requires": null}])
	_assert_error(errors, [FAMILY + ": upgrades.guns: moved into configurations", "ADR 0026"])
	# a tank without configurations still needs upgrades.guns inside upgrades (old rule)
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["upgrades"].erase("guns"))
	_assert_error(errors, [PZ + ": upgrades.guns: missing required key"])


func test_configurations_must_be_an_array_of_objects() -> void:
	var errors := _load_mutated(FAMILY, func(d: Dictionary) -> void: d["configurations"] = "stock")
	_assert_error(errors, [FAMILY + ": configurations: expected an array"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: d["configurations"][1] = 5)
	_assert_error(errors, [FAMILY + ": configurations[1]: expected an object"])


func test_top_level_role_and_gun_are_the_stock_configurations() -> void:
	var errors := _load_mutated(FAMILY, func(d: Dictionary) -> void: d["role"] = "heavy")
	_assert_error(errors, [FAMILY + ": role: 'heavy' must be the role of the stock configuration ('medium')"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: d["gun"] = "test_gun_b")
	_assert_error(errors, [FAMILY + ": gun: 'test_gun_b' must be the stock gun of the stock configuration 'base' ('test_gun_a')"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: d["role"] = "scout")
	_assert_error(errors, [FAMILY + ": role"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void:
		d["role"] = "scout"
		_cfg(d, 0)["role"] = "light")
	assert_eq(errors, PackedStringArray(), "scout counts as light")


func test_exactly_one_built_stock_configuration_that_costs_nothing() -> void:
	var errors := _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 0)["stock"] = false)
	_assert_error(errors, [FAMILY + ": configurations: needs exactly one built configuration with stock true, found 0"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["stock"] = true)
	_assert_error(errors, [FAMILY + ": configurations: needs exactly one built configuration with stock true, found 2"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 0)["price"] = 50)
	_assert_error(errors, [FAMILY + ": configurations[0].price: the stock configuration must cost 0"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["price"] = -1)
	_assert_error(errors, [FAMILY + ": configurations[1].price: must be >= 0"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 3)["stock"] = true)
	_assert_error(errors, [FAMILY + ": configurations[3].stock: a planned configuration cannot be the stock one"])
	assert_false(_has_error(errors, ["found 2"]), "a planned stock flag does not count as a second stock")
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: d["configurations"] = [])
	_assert_error(errors, [FAMILY + ": configurations: needs exactly one built configuration with stock true, found 0"])


func test_configuration_gun_line_follows_the_upgrade_list_rules() -> void:
	var errors := _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["guns"][0]["stock"] = false)
	_assert_error(errors, [FAMILY + ": configurations[1].guns: needs exactly one entry with stock true, found 0"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["guns"][1]["stock"] = true)
	_assert_error(errors, [FAMILY + ": configurations[1].guns: needs exactly one entry with stock true, found 2"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["guns"][0]["price"] = 5)
	_assert_error(errors, [FAMILY + ": configurations[1].guns[0].price: the stock entry must cost 0"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["guns"][0]["requires"] = "test_gun_heat")
	_assert_error(errors, [FAMILY + ": configurations[1].guns[0].requires: the stock entry must have requires null"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["guns"][1]["requires"] = "test_gun_a")
	_assert_error(errors, [FAMILY + ": configurations[1].guns[1].requires: 'test_gun_a' is not in configurations[1].guns"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void:
		_cfg(d, 1)["guns"][0]["requires"] = null
		_cfg(d, 1)["guns"].append({"gun": "test_gun_a", "price": 10, "stock": false, "requires": "test_gun_a"}))
	_assert_error(errors, [FAMILY + ": configurations[1].guns", "requires loop: test_gun_a -> test_gun_a"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["guns"][1]["gun"] = "no_such_gun")
	_assert_error(errors, [FAMILY + ": configurations[1].guns[1].gun: unknown gun id 'no_such_gun'"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["guns"][1]["gun"] = "test_gun_b")
	_assert_error(errors, [FAMILY + ": configurations[1].guns[1].gun: duplicate gun 'test_gun_b'"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1).erase("guns"))
	_assert_error(errors, [FAMILY + ": configurations[1].guns: missing required key"])
	# the same gun in two configurations is fine
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 2)["guns"][0]["gun"] = "test_gun_b")
	assert_eq(errors, PackedStringArray())


func test_configuration_required_keys_and_types() -> void:
	for key in ["id", "name", "role", "price", "abilities", "guns"]:
		var errors := _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1).erase(key))
		_assert_error(errors, [FAMILY + ": configurations[1].%s: missing required key" % key])
	var errors := _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["role"] = "scout")
	_assert_error(errors, [FAMILY + ": configurations[1].role: 'scout' is not one of light, medium, heavy, td, support"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["price"] = "300")
	_assert_error(errors, [FAMILY + ": configurations[1].price: expected an integer"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["stock"] = "no")
	_assert_error(errors, [FAMILY + ": configurations[1].stock: expected true or false"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["name"] = "")
	_assert_error(errors, [FAMILY + ": configurations[1].name: expected a non-empty string"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["wheels"] = 4)
	_assert_error(errors, [FAMILY + ": configurations[1].wheels: unknown configuration key"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void:
		_cfg(d, 1)["refs"] = ["x"]
		_cfg(d, 1)["source"] = "game"
		_cfg(d, 1)["note"] = "n")
	assert_eq(errors, PackedStringArray(), "note, refs, source are free")


func test_configuration_ids_are_unique_snake_case() -> void:
	var errors := _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 2)["id"] = "heavy_turret")
	_assert_error(errors, [FAMILY + ": configurations[2].id: duplicate configuration id 'heavy_turret' (also configurations[1])"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 3)["id"] = "base")
	_assert_error(errors, [FAMILY + ": configurations[3].id: duplicate configuration id 'base'"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 2)["id"] = "Case-Mate")
	_assert_error(errors, [FAMILY + ": configurations[2].id: must be a lowercase snake case id"])


func test_configuration_ability_labels_and_model_types() -> void:
	var errors := _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["abilities"]["E"] = "")
	_assert_error(errors, [FAMILY + ": configurations[1].abilities.E: expected a non-empty string"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["abilities"]["E"] = 3)
	_assert_error(errors, [FAMILY + ": configurations[1].abilities.E: expected a non-empty string"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["abilities"]["Q"] = "x")
	_assert_error(errors, [FAMILY + ": configurations[1].abilities.Q: unknown ability slot (only E)"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["abilities"] = {})
	_assert_error(errors, [FAMILY + ": configurations[1].abilities.E: missing required key"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["labels"] = ["fictional", "shiny"])
	_assert_error(errors, [FAMILY + ": configurations[1].labels[1]: 'shiny' is not one of fictional, game_fit, prototype, postwar, candidate"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["labels"] = "fictional")
	_assert_error(errors, [FAMILY + ": configurations[1].labels: expected an array of strings"])
	for label in ["fictional", "game_fit", "prototype", "postwar", "candidate"]:
		errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["labels"] = [label])
		assert_eq(errors, PackedStringArray(), label)
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["model"] = "t23")
	_assert_error(errors, [FAMILY + ": configurations[1].model: expected an object"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["model"] = {"turret": 5})
	_assert_error(errors, [FAMILY + ": configurations[1].model.turret: expected a non-empty string"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["model"] = {"hull": ""})
	_assert_error(errors, [FAMILY + ": configurations[1].model.hull: expected a non-empty string"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["model"] = {"gun": "x"})
	_assert_error(errors, [FAMILY + ": configurations[1].model.gun: unknown model part"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["model"] = {"hull": null, "turret": null})
	assert_eq(errors, PackedStringArray(), "null = the base part")


func test_configuration_shape_armour_and_mobility_values() -> void:
	var errors := _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["shape"]["turret"]["length_m"] = 0)
	_assert_error(errors, [FAMILY + ": configurations[1].shape.turret.length_m: must be > 0"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["shape"]["hull"]["width_m"] = -2)
	_assert_error(errors, [FAMILY + ": configurations[1].shape.hull.width_m: must be > 0"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["shape"]["muzzle"]["barrel_length_m"] = 0)
	_assert_error(errors, [FAMILY + ": configurations[1].shape.muzzle.barrel_length_m: must be > 0"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["shape"]["turret"]["box_offset_m"] = "x")
	_assert_error(errors, [FAMILY + ": configurations[1].shape.turret.box_offset_m: expected a number"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["shape"]["turret"]["box_offset_m"] = -0.5)
	assert_eq(errors, PackedStringArray(), "box_offset_m may be negative")
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["shape"]["gun"] = {})
	_assert_error(errors, [FAMILY + ": configurations[1].shape.gun: unknown key (only hull, turret, muzzle)"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["shape"]["hull"]["depth_m"] = 1)
	_assert_error(errors, [FAMILY + ": configurations[1].shape.hull.depth_m: unknown key"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["armour_add"]["front"] = -5)
	_assert_error(errors, [FAMILY + ": configurations[1].armour_add.front: must be >= 0"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["armour_add"]["top"] = 5)
	_assert_error(errors, [FAMILY + ": configurations[1].armour_add.top: unknown key (only front, side, rear, roof)"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["armour_add"] = {"front": 0, "side": 10, "rear": 5, "roof": 5})
	assert_eq(errors, PackedStringArray())
	for key in ["speed_mult", "accel_mult", "turn_mult", "traverse_mult"]:
		errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["mobility"][key] = 0)
		_assert_error(errors, [FAMILY + ": configurations[1].mobility.%s: must be > 0" % key])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["mobility"]["max_fwd_mps"] = 5)
	_assert_error(errors, [FAMILY + ": configurations[1].mobility.max_fwd_mps: unknown key"])


func test_casemate_configuration_needs_a_gun_arc() -> void:
	var errors := _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 2).erase("gun_arc_deg"))
	_assert_error(errors, [FAMILY + ": configurations[2].gun_arc_deg: required when casemate is true"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 2)["gun_arc_deg"] = 0)
	_assert_error(errors, [FAMILY + ": configurations[2].gun_arc_deg: must be > 0"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 2)["casemate"] = "yes")
	_assert_error(errors, [FAMILY + ": configurations[2].casemate: expected true or false"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void:
		_cfg(d, 2)["casemate"] = false
		_cfg(d, 2).erase("gun_arc_deg"))
	assert_eq(errors, PackedStringArray(), "casemate false needs no arc")


func test_configuration_exclusions_must_be_family_kits_and_engines() -> void:
	var errors := _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["exclude_kits"] = ["test_plate", "no_kit"])
	_assert_error(errors, [FAMILY + ": configurations[1].exclude_kits[1]: 'no_kit' is not in the family's upgrades.kits"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 2)["exclude_engines"] = ["no_engine"])
	_assert_error(errors, [FAMILY + ": configurations[2].exclude_engines[0]: 'no_engine' is not in the family's upgrades.engines"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 2)["exclude_engines"] = "test_engine_b")
	_assert_error(errors, [FAMILY + ": configurations[2].exclude_engines: expected an array of strings"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void:
		d["upgrades"].erase("kits")
		d["upgrades"].erase("engines"))
	_assert_error(errors, [FAMILY + ": configurations[1].exclude_kits[0]: 'test_plate' is not in the family's upgrades.kits"])


func test_planned_configuration_in_a_tank_file_is_minimal() -> void:
	var errors := _load_mutated(FAMILY, func(d: Dictionary) -> void:
		d["configurations"][3] = {"id": "later", "name": "Later", "role": "td", "planned": true})
	assert_eq(errors, PackedStringArray(), "id, name, role only: no price, no guns, no E")
	for key in ["id", "name", "role"]:
		errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 3).erase(key))
		_assert_error(errors, [FAMILY + ": configurations[3].%s: missing required key" % key])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 3)["abilities"] = {"E": "recovery_assist"})
	assert_eq(errors, PackedStringArray(), "a planned configuration may name its E")
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 3)["abilities"] = {"E": ""})
	_assert_error(errors, [FAMILY + ": configurations[3].abilities.E: expected a non-empty string"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 3)["labels"] = ["nope"])
	_assert_error(errors, [FAMILY + ": configurations[3].labels[0]"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 3)["guns"] = [{"gun": "no_such_gun"}])
	assert_eq(errors, PackedStringArray(), "nothing else is checked on a planned configuration")


func test_kit_model_block() -> void:
	var errors := _load_mutated(KIT_PLATE, func(d: Dictionary) -> void: d["model"] = {"hull": "m4a2"})
	assert_eq(errors, PackedStringArray())
	errors = _load_mutated(KIT_PLATE, func(d: Dictionary) -> void: d["model"] = {"hull": null, "turret": "x"})
	assert_eq(errors, PackedStringArray())
	errors = _load_mutated(KIT_PLATE, func(d: Dictionary) -> void: d["model"] = {"hull": 3})
	_assert_error(errors, [KIT_PLATE + ": model.hull: expected a non-empty string"])
	errors = _load_mutated(KIT_PLATE, func(d: Dictionary) -> void: d["model"] = "m4a2")
	_assert_error(errors, [KIT_PLATE + ": model: expected an object"])
	errors = _load_mutated(KIT_PLATE, func(d: Dictionary) -> void: d["model"] = {"wheel": "x"})
	_assert_error(errors, [KIT_PLATE + ": model.wheel: unknown model part"])


# --- tier data: guns -------------------------------------------------------------------------------------------

func test_heat_gun_without_ap_is_valid() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir(FIXTURE), PackedStringArray())
	assert_false(db.gun("test_gun_heat")["ammo"].has("ap"))
	var errors := _load_mutated(GUN_HEAT, func(d: Dictionary) -> void: d["ammo"].erase("he"))
	assert_eq(errors, PackedStringArray(), "heat alone is enough")


func test_gun_needs_ap_heat_or_he_with_pen_data() -> void:
	var errors := _load_mutated(GUN_HEAT, func(d: Dictionary) -> void:
		d["ammo"].erase("heat")
		d["ammo"]["he"].erase("pen_mm")
		d["default_ammo"] = "he")
	_assert_error(errors, [GUN_HEAT + ": ammo: needs at least one of ap / heat / he"])
	errors = _load_mutated(GUN_HEAT, func(d: Dictionary) -> void:
		d["ammo"].erase("heat")
		d["default_ammo"] = "he")
	assert_eq(errors, PackedStringArray(), "an he with a pen table is a usable ammo kind (ADR 0020 amendment)")
	errors = _load_mutated(GUN_HEAT, func(d: Dictionary) -> void:
		d["ammo"].erase("heat")
		d["ammo"]["he"] = {"pen_mm": 50, "damage_mult": 1.0}
		d["default_ammo"] = "he")
	assert_eq(errors, PackedStringArray(), "flat HE (the howitzers) is valid")
	errors = _load_mutated(GUN_HEAT, func(d: Dictionary) -> void:
		d["ammo"].erase("heat")
		d["ammo"]["he"] = {"pen_mm": 0, "damage_mult": 1.0}
		d["default_ammo"] = "he")
	_assert_error(errors, [GUN_HEAT + ": ammo.he.pen_mm: must be > 0"])
	errors = _load_mutated(GUN_HEAT, func(d: Dictionary) -> void: d["ammo"]["ap"] = {"pen_mm": 100, "damage_mult": 1.0})
	assert_eq(errors, PackedStringArray(), "ap and heat together are fine")


func test_default_ammo_must_name_an_ammo_kind() -> void:
	var errors := _load_mutated(GUN_HEAT, func(d: Dictionary) -> void:
		d["ammo"]["apcr"] = {"pen_mm": 100, "damage_mult": 1.0}
		d["default_ammo"] = "apcr")
	assert_eq(errors, PackedStringArray(), "apcr is an id of kind ap (progression overhaul): a valid default round")
	errors = _load_mutated(GUN_HEAT, func(d: Dictionary) -> void: d["default_ammo"] = "ap")
	_assert_error(errors, [GUN_HEAT + ": default_ammo: 'ap' is not a round of this gun"])
	errors = _load_mutated(GUN_HEAT, func(d: Dictionary) -> void: d["default_ammo"] = "")
	_assert_error(errors, [GUN_HEAT + ": default_ammo: '' is not a round of this gun"])
	errors = _load_mutated(GUN_HEAT, func(d: Dictionary) -> void: d.erase("default_ammo"))
	_assert_error(errors, [GUN_HEAT + ": default_ammo: required when the gun has no ap ammo"])
	# (the pen table is cut to one key: JSON.stringify sorts keys as strings, which would scramble "50" and "150")
	errors = _load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"]["ap"]["pen_mm"] = 100
		d["ammo"]["heat"] = {"pen_mm": 80, "damage_mult": 1.0}
		d["default_ammo"] = "heat")
	assert_eq(errors, PackedStringArray(), "an ap gun may default to the other kind it has (heat)")
	errors = _load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"]["ap"]["pen_mm"] = 100
		d["default_ammo"] = "he")
	assert_eq(errors, PackedStringArray(), "an ap gun may default to its he (with pen data)")
	errors = _load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"]["ap"]["pen_mm"] = 100
		d["ammo"]["he"] = {"damage_mult": 0.5}
		d["default_ammo"] = "he")
	_assert_error(errors, [GUN_A + ": default_ammo: 'he' needs pen_mm"])
	errors = _load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"]["ap"]["pen_mm"] = 100
		d["default_ammo"] = "heat")
	_assert_error(errors, [GUN_A + ": default_ammo: 'heat' is not a round of this gun"])
	errors = _load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"]["ap"]["pen_mm"] = 100
		d.erase("default_ammo"))
	assert_eq(errors, PackedStringArray(), "default_ammo is optional with ap")


func test_heat_pen_is_flat_and_positive() -> void:
	var errors := _load_mutated(GUN_HEAT, func(d: Dictionary) -> void: d["ammo"]["heat"]["pen_mm"] = 0)
	_assert_error(errors, [GUN_HEAT + ": ammo.heat.pen_mm: must be > 0"])
	errors = _load_mutated(GUN_HEAT, func(d: Dictionary) -> void: d["ammo"]["heat"].erase("damage_mult"))
	_assert_error(errors, [GUN_HEAT + ": ammo.heat.damage_mult: missing required key"])
	errors = _load_mutated(GUN_HEAT, func(d: Dictionary) -> void: d["ammo"]["heat"].erase("pen_mm"))
	_assert_error(errors, [GUN_HEAT + ": ammo.heat.pen_mm: missing required key"])


func test_gun_elevation_and_barrel_keys() -> void:
	var errors := _load_mutated(GUN_HEAT, func(d: Dictionary) -> void: d["min_elevation_deg"] = 41)
	_assert_error(errors, [GUN_HEAT + ": min_elevation_deg: must not be above max_elevation_deg"])
	errors = _load_mutated(GUN_HEAT, func(d: Dictionary) -> void: d["min_elevation_deg"] = 40)
	assert_eq(errors, PackedStringArray(), "min == max is allowed")
	errors = _load_mutated(GUN_HEAT, func(d: Dictionary) -> void: d.erase("max_elevation_deg"))
	assert_eq(errors, PackedStringArray(), "min alone is not compared")
	errors = _load_mutated(GUN_HEAT, func(d: Dictionary) -> void: d["max_elevation_deg"] = -20)
	_assert_error(errors, [GUN_HEAT + ": min_elevation_deg: must not be above max_elevation_deg"])
	errors = _load_mutated(GUN_HEAT, func(d: Dictionary) -> void: d.erase("min_elevation_deg"); d["max_elevation_deg"] = -20)
	_assert_error(errors, [GUN_HEAT + ": max_elevation_deg: is below the default minimum elevation"])
	errors = _load_mutated(GUN_HEAT, func(d: Dictionary) -> void: d.erase("max_elevation_deg"); d["min_elevation_deg"] = 30)
	_assert_error(errors, [GUN_HEAT + ": min_elevation_deg: is above the default maximum elevation"])
	errors = _load_mutated(GUN_HEAT, func(d: Dictionary) -> void: d["barrel_length_m"] = 0)
	_assert_error(errors, [GUN_HEAT + ": barrel_length_m: must be > 0"])
	errors = _load_mutated(GUN_HEAT, func(d: Dictionary) -> void: d["arcing"] = "yes")
	_assert_error(errors, [GUN_HEAT + ": arcing: expected true or false"])


func test_gun_elevation_limits_stay_inside_90_degrees() -> void:
	# 90 degrees would make the horizontal speed 0 (division by zero in the range cap)
	for deg in [90, 95, -90, -100]:
		var key := "max_elevation_deg" if deg > 0 else "min_elevation_deg"
		var errors := _load_mutated(GUN_HEAT, func(d: Dictionary) -> void: d[key] = deg)
		_assert_error(errors, [GUN_HEAT + ": %s: must be strictly between -90 and 90" % key])
	var ok := _load_mutated(GUN_HEAT, func(d: Dictionary) -> void:
		d["max_elevation_deg"] = 89.9
		d["min_elevation_deg"] = -89.9)
	assert_eq(ok, PackedStringArray(), "just inside is fine")


func test_default_elevation_limits_of_the_rules_are_checked() -> void:
	var errors := _load_mutated("rules/sim.json", func(d: Dictionary) -> void:
		d["ballistics"]["default_min_elevation_deg"] = 20
		d["ballistics"]["default_max_elevation_deg"] = 10)
	_assert_error(errors, ["rules/sim.json: ballistics.default_min_elevation_deg: must be below default_max_elevation_deg"])
	errors = _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d["ballistics"]["default_max_elevation_deg"] = 90)
	_assert_error(errors, ["rules/sim.json: ballistics.default_max_elevation_deg: must be strictly between -90 and 90"])
	errors = _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d["ballistics"]["default_min_elevation_deg"] = -90)
	_assert_error(errors, ["ballistics.default_min_elevation_deg: must be strictly between -90 and 90"])


# --- tier data: kits and engines -------------------------------------------------------------------------------

func test_kit_slot_is_front_or_side() -> void:
	var errors := _load_mutated(KIT_SKIRT, func(d: Dictionary) -> void: d["slot"] = "rear")
	_assert_error(errors, [KIT_SKIRT + ": slot: 'rear' is not one of front, side"])
	errors = _load_mutated(KIT_SKIRT, func(d: Dictionary) -> void: d.erase("armour_add"))
	_assert_error(errors, [KIT_SKIRT + ": armour_add: missing required key"])


func test_kit_armour_add_keys() -> void:
	var errors := _load_mutated(KIT_SKIRT, func(d: Dictionary) -> void: d["armour_add"]["top"] = 5)
	_assert_error(errors, [KIT_SKIRT + ": armour_add.top: unknown face"])
	errors = _load_mutated(KIT_SKIRT, func(d: Dictionary) -> void: d["armour_add"]["side"] = -1)
	_assert_error(errors, [KIT_SKIRT + ": armour_add.side: must be >= 0"])
	errors = _load_mutated(KIT_SKIRT, func(d: Dictionary) -> void: d["armour_add"]["side"] = "lots")
	_assert_error(errors, [KIT_SKIRT + ": armour_add.side: expected a number"])
	errors = _load_mutated(KIT_SKIRT, func(d: Dictionary) -> void: d["armour_add"] = {"hull": {"side": 5}})
	_assert_error(errors, [KIT_SKIRT + ": armour_add.hull: old per-part form"])
	for face in ["rear", "roof"]:
		errors = _load_mutated(KIT_SKIRT, func(d: Dictionary) -> void: d["armour_add"][face] = 3)
		_assert_error(errors, [KIT_SKIRT + ": armour_add.%s: unknown face" % face])   # ADR 0023: kits add to front or side only


func test_kit_must_add_something() -> void:
	var errors := _load_mutated(KIT_SKIRT, func(d: Dictionary) -> void: d["armour_add"] = {"side": 0, "front": 0})
	_assert_error(errors, [KIT_SKIRT + ": armour_add: must add armour to at least one face"])
	errors = _load_mutated(KIT_SKIRT, func(d: Dictionary) -> void: d["armour_add"] = {})
	_assert_error(errors, [KIT_SKIRT + ": armour_add: must add armour to at least one face"])


func test_kit_slot_must_match_the_faces_it_adds_to() -> void:
	var errors := _load_mutated(KIT_PLATE, func(d: Dictionary) -> void: d["armour_add"] = {"side": 10})
	_assert_error(errors, [KIT_PLATE + ": armour_add: a front kit must add armour to the front face"])
	errors = _load_mutated(KIT_SKIRT, func(d: Dictionary) -> void: d["armour_add"] = {"front": 10})
	_assert_error(errors, [KIT_SKIRT + ": armour_add: a side kit must add armour to the side face"])
	errors = _load_mutated(KIT_SKIRT, func(d: Dictionary) -> void: d["armour_add"] = {"side": 3, "front": 5})
	assert_eq(errors, PackedStringArray(), "the side face > 0 is enough")


func test_kit_multipliers_and_parts() -> void:
	var errors := _load_mutated(KIT_SKIRT, func(d: Dictionary) -> void: d["speed_mult"] = 0)
	_assert_error(errors, [KIT_SKIRT + ": speed_mult: must be > 0"])
	errors = _load_mutated(KIT_SKIRT, func(d: Dictionary) -> void: d["accel_mult"] = -1)
	_assert_error(errors, [KIT_SKIRT + ": accel_mult: must be > 0"])
	errors = _load_mutated(KIT_SKIRT, func(d: Dictionary) -> void: d["model_parts"] = [1])
	_assert_error(errors, [KIT_SKIRT + ": model_parts: expected an array of strings"])
	errors = _load_mutated(KIT_SKIRT, func(d: Dictionary) -> void:
		d.erase("speed_mult")
		d.erase("model_parts"))
	assert_eq(errors, PackedStringArray(), "mults and parts are optional")
	errors = _load_mutated(KIT_SKIRT, func(d: Dictionary) -> void: d["id"] = "other")
	_assert_error(errors, [KIT_SKIRT + ": id:", "'other'"])


func test_engine_multipliers_must_be_positive() -> void:
	for key in ["speed_mult", "accel_mult", "turn_mult"]:
		var errors := _load_mutated(ENGINE_A, func(d: Dictionary) -> void: d[key] = 0)
		_assert_error(errors, [ENGINE_A + ": %s: must be > 0" % key])
		errors = _load_mutated(ENGINE_A, func(d: Dictionary) -> void: d.erase(key))
		_assert_error(errors, [ENGINE_A + ": %s: missing required key" % key])
	var errors := _load_mutated(ENGINE_A, func(d: Dictionary) -> void: d.erase("name"))
	_assert_error(errors, [ENGINE_A + ": name: missing required key"])


# --- tier data: rosters (ADR 0026: families) ----------------------------------------------------------------------

const FAMILY := "tanks/germany/test_family.json"


func test_roster_file_name_must_be_a_side() -> void:
	var dir := _copy_fixture()
	_write(dir, "rosters/japan.json", _read(dir, ROSTER_AL).merged({"id": "japan"}, true))
	var db := DataDB.new()
	_assert_error(db.load_dir(dir), ["rosters/japan.json", "unknown roster file"])
	assert_false(db.has_roster("japan"))


func test_roster_files_are_optional_per_side() -> void:
	var dir := _copy_fixture()
	DirAccess.remove_absolute(dir + "/" + ROSTER_AL)
	var db := DataDB.new()
	assert_eq(db.load_dir(dir), PackedStringArray())
	assert_true(db.has_roster("germany"))
	assert_false(db.has_roster("allies"))


func test_roster_needs_every_tier_exactly_once() -> void:
	var errors := _load_mutated(ROSTER_DE, func(d: Dictionary) -> void: d["tiers"].pop_back())
	_assert_error(errors, [ROSTER_DE + ": tiers: missing tier 5"])
	errors = _load_mutated(ROSTER_DE, func(d: Dictionary) -> void: d["tiers"][0]["tier"] = 1)
	_assert_error(errors, [ROSTER_DE + ": tiers[1].tier: duplicate tier 1"])
	_assert_error(errors, [ROSTER_DE + ": tiers: missing tier 0"])
	errors = _load_mutated(ROSTER_DE, func(d: Dictionary) -> void: d["tiers"][5]["tier"] = 6)
	_assert_error(errors, [ROSTER_DE + ": tiers[5].tier: must be 0..5, got 6"])
	_assert_error(errors, [ROSTER_DE + ": tiers: missing tier 5"])
	errors = _load_mutated(ROSTER_DE, func(d: Dictionary) -> void: d["tiers"][0]["tier"] = -1)
	_assert_error(errors, [ROSTER_DE + ": tiers[0].tier: must be 0..5, got -1"])
	errors = _load_mutated(ROSTER_DE, func(d: Dictionary) -> void: d.erase("tiers"))
	_assert_error(errors, [ROSTER_DE + ": tiers: missing required key"])
	errors = _load_mutated(ROSTER_DE, func(d: Dictionary) -> void: d["tiers"][0].erase("families"))
	_assert_error(errors, [ROSTER_DE + ": tiers[0].families: missing required key"])
	errors = _load_mutated(ROSTER_DE, func(d: Dictionary) -> void: d["tiers"][0]["roles"] = {})
	assert_eq(errors, PackedStringArray(), "an old `roles` key is just an unchecked extra")


func test_roster_built_family_must_be_a_tank_of_that_side_and_tier() -> void:
	var errors := _load_mutated(ROSTER_DE, func(d: Dictionary) -> void: d["tiers"][2]["families"].append({"id": "test_ghost"}))
	_assert_error(errors, [ROSTER_DE + ": tiers[2].families[2].id: unknown tank id 'test_ghost'"])
	errors = _load_mutated(ROSTER_DE, func(d: Dictionary) -> void: d["tiers"][2]["families"].append({"id": "test_sherman"}))
	_assert_error(errors, [ROSTER_DE + ": tiers[2].families[2].id", "tank 'test_sherman' is on side 'allies', not 'germany'"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["tier"] = 0)
	_assert_error(errors, [ROSTER_DE + ": tiers[2].families[0].id: tank 'test_pz' has tier 0, listed under tier 2"])
	errors = _load_mutated(ROSTER_DE, func(d: Dictionary) -> void: d["tiers"][2]["families"][0].erase("id"))
	_assert_error(errors, [ROSTER_DE + ": tiers[2].families[0].id: missing required key"])
	errors = _load_mutated(ROSTER_DE, func(d: Dictionary) -> void: d["tiers"][2]["families"][0]["note"] = "a note")
	assert_eq(errors, PackedStringArray(), "a built family may carry a note")


func test_roster_built_family_must_not_list_configurations() -> void:
	var errors := _load_mutated(ROSTER_DE, func(d: Dictionary) -> void:
		d["tiers"][3]["families"][0]["configurations"] = [{"id": "base", "name": "Base", "role": "medium"}])
	_assert_error(errors, [ROSTER_DE + ": tiers[3].families[0].configurations", "tanks/germany/test_family.json"])


func test_roster_planned_family_rules() -> void:
	var errors := _load_mutated(ROSTER_DE, func(d: Dictionary) -> void: d["tiers"][3]["families"][1]["id"] = "test_pz")
	_assert_error(errors, [ROSTER_DE + ": tiers[3].families[1].id: 'test_pz' is an existing tank"])
	errors = _load_mutated(ROSTER_DE, func(d: Dictionary) -> void: d["tiers"][3]["families"][1].erase("name"))
	_assert_error(errors, [ROSTER_DE + ": tiers[3].families[1].name: missing required key"])
	errors = _load_mutated(ROSTER_DE, func(d: Dictionary) -> void: d["tiers"][3]["families"][1].erase("configurations"))
	_assert_error(errors, [ROSTER_DE + ": tiers[3].families[1].configurations: missing required key"])
	errors = _load_mutated(ROSTER_DE, func(d: Dictionary) -> void: d["tiers"][3]["families"][1].erase("nation"))
	_assert_error(errors, [ROSTER_DE + ": tiers[3].families[1].nation: missing required key"])
	errors = _load_mutated(ROSTER_DE, func(d: Dictionary) -> void: d["tiers"][3]["families"][1]["planned"] = "yes")
	_assert_error(errors, [ROSTER_DE + ": tiers[3].families[1].planned: expected true or false"])
	errors = _load_mutated(ROSTER_DE, func(d: Dictionary) -> void:
		d["tiers"][3]["families"][1]["year"] = 1944
		d["tiers"][3]["families"][1]["note"] = "x"
		d["tiers"][3]["families"][1]["refs"] = [])
	assert_eq(errors, PackedStringArray(), "note, refs and extra keys on planned families")


func test_roster_planned_configuration_rules() -> void:
	var path := ROSTER_DE + ": tiers[3].families[1].configurations[0]"
	var errors := _load_mutated(ROSTER_DE, func(d: Dictionary) -> void:
		d["tiers"][3]["families"][1]["configurations"][0]["role"] = "scout")
	_assert_error(errors, [path + ".role: 'scout' is not one of light, medium, heavy, td, support"])
	errors = _load_mutated(ROSTER_DE, func(d: Dictionary) -> void:
		d["tiers"][3]["families"][1]["configurations"][0]["role"] = "artillery")
	_assert_error(errors, [path + ".role"])
	errors = _load_mutated(ROSTER_DE, func(d: Dictionary) -> void: d["tiers"][3]["families"][1]["configurations"][0].erase("name"))
	_assert_error(errors, [path + ".name: missing required key"])
	errors = _load_mutated(ROSTER_DE, func(d: Dictionary) -> void: d["tiers"][3]["families"][1]["configurations"][1]["id"] = "gun_a")
	_assert_error(errors, [ROSTER_DE + ": tiers[3].families[1].configurations[1].id: duplicate configuration id 'gun_a'"])
	errors = _load_mutated(ROSTER_DE, func(d: Dictionary) -> void:
		d["tiers"][3]["families"][1]["configurations"][0]["labels"] = ["prototype", "shiny"])
	_assert_error(errors, [path + ".labels[1]: 'shiny' is not one of fictional, game_fit, prototype, postwar, candidate"])
	errors = _load_mutated(ROSTER_DE, func(d: Dictionary) -> void:
		d["tiers"][3]["families"][1]["configurations"][0]["abilities"]["E"] = "")
	_assert_error(errors, [path + ".abilities.E: expected a non-empty string"])
	errors = _load_mutated(ROSTER_DE, func(d: Dictionary) -> void:
		d["tiers"][3]["families"][1]["configurations"][0]["abilities"]["E"] = 4)
	_assert_error(errors, [path + ".abilities.E: expected a non-empty string"])
	errors = _load_mutated(ROSTER_DE, func(d: Dictionary) -> void:
		d["tiers"][3]["families"][1]["configurations"][0]["abilities"]["Q"] = "smoke")
	_assert_error(errors, [path + ".abilities.Q: unknown ability slot"])
	errors = _load_mutated(ROSTER_DE, func(d: Dictionary) -> void:
		d["tiers"][3]["families"][1]["configurations"][0].erase("abilities")
		d["tiers"][3]["families"][1]["configurations"][0].erase("labels"))
	assert_eq(errors, PackedStringArray(), "E and labels are optional: absent E = still open")


func test_roster_family_id_may_appear_only_once() -> void:
	var errors := _load_mutated(ROSTER_DE, func(d: Dictionary) -> void: d["tiers"][2]["families"].append({"id": "test_pz"}))
	_assert_error(errors, [ROSTER_DE + ": tiers[2].families[2].id", "'test_pz' appears twice in this roster"])
	errors = _load_mutated(ROSTER_DE, func(d: Dictionary) -> void:
		d["tiers"][4]["families"] = [{"id": "test_planned_heavy", "name": "Again", "nation": "germany", "planned": true, "configurations": []}])
	_assert_error(errors, [ROSTER_DE + ": tiers[4].families[0].id", "'test_planned_heavy' appears twice"])


func test_roster_nation_must_fit_the_side() -> void:
	# planned families by their nation
	var errors := _load_mutated(ROSTER_DE, func(d: Dictionary) -> void: d["tiers"][3]["families"][1]["nation"] = "usa")
	_assert_error(errors, [ROSTER_DE + ": tiers[3].families[1].nation", "'usa' does not fit the germany roster"])
	errors = _load_mutated(ROSTER_AL, func(d: Dictionary) -> void:
		d["tiers"][3]["families"] = [{"id": "p1", "name": "P1", "nation": "ussr", "planned": true, "configurations": []}])
	_assert_error(errors, [ROSTER_AL + ": tiers[3].families[0].nation", "'ussr' does not fit the allies roster", "usa, uk"])
	for nation in ["usa", "uk"]:
		errors = _load_mutated(ROSTER_AL, func(d: Dictionary) -> void:
			d["tiers"][3]["families"] = [{"id": "p1", "name": "P1", "nation": nation, "planned": true, "configurations": []}])
		assert_eq(errors, PackedStringArray(), "allies: %s" % nation)
	errors = _load_mutated(ROSTER_AL, func(d: Dictionary) -> void:
		d["tiers"][3]["families"] = [{"id": "p1", "name": "P1", "nation": "germany", "planned": true, "configurations": []}])
	_assert_error(errors, [ROSTER_AL, "'germany' does not fit the allies roster"])
	# built families by the tank's nation
	var dir := _copy_fixture()
	var tank := _read(dir, SHERMAN)
	tank["nation"] = "ussr"
	_write(dir, SHERMAN, tank)
	_assert_error(DataDB.new().load_dir(dir), [ROSTER_AL + ": tiers[2].families[0].id", "tank 'test_sherman' nation 'ussr' does not fit the allies roster"])


# --- view data: the keys added with the fair view, hull-down tag, models, light -----------------------------------

## The real view file `name` with `mutate` applied, loaded into the fixture; returns the errors.
func _view_mut(name: String, mutate: Callable) -> PackedStringArray:
	var d := _real_view(name)
	mutate.call(d)
	return _load_with_view(name, d)


func test_real_view_files_load_clean_against_the_fixture() -> void:
	# models.json names pz4g, which the fixture does not have: every other real file is valid as it is
	for n in ["audio", "camera", "controls", "effects", "hud", "sandbox", "world"]:
		assert_eq(_load_with_view(n, _real_view(n)), PackedStringArray(), "view/%s.json" % n)
	assert_eq(_load_with_view("duel", _fixture_duel()), PackedStringArray())


func test_hud_hitbox_overlay_is_checked() -> void:
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d.erase("hitbox_overlay")),
			["view/hud.json", "hitbox_overlay", "missing"])
	for key in ["key", "hull_color", "turret_color", "marker_color", "cross_m"]:
		_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["hitbox_overlay"].erase(key)),
				["view/hud.json", "hitbox_overlay." + key, "missing"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["hitbox_overlay"]["hull_color"] = [1, 1, 2, 1]),
			["hitbox_overlay.hull_color", "colour"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["hitbox_overlay"]["cross_m"] = 0),
			["hitbox_overlay.cross_m", "> 0"])


func test_hud_has_no_hull_down_tag_any_more() -> void:
	assert_false(_real_view("hud").has("hull_down_tag"), "ADR 0032")


func test_sandbox_and_ability_view_data_are_checked() -> void:
	for key: String in ["abilities_enabled", "bot_abilities", "crew_xp", "crew_level"]:
		_assert_error(_view_mut("sandbox", func(d: Dictionary) -> void: d.erase(key)), ["view/sandbox.json", key, "missing"])
	_assert_error(_view_mut("sandbox", func(d: Dictionary) -> void: d["crew_level"] = 0), ["sandbox.json", "crew_level", ">= 1"])
	_assert_error(_view_mut("sandbox", func(d: Dictionary) -> void: d["bot_abilities"] = "on"), ["bot_abilities", "true or false"])
	# controls: the ability keys
	_assert_error(_view_mut("controls", func(d: Dictionary) -> void: d["abilities"]["keys"].erase("E")),
			["view/controls.json", "abilities.keys.E", "missing"])
	_assert_error(_view_mut("controls", func(d: Dictionary) -> void: d["abilities"]["pick_keys"] = [1, 2]),
			["abilities.pick_keys", "strings"])
	# hud: ability_ui, blind overlay, crew panel
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["ability_ui"].erase("flash_s")), ["view/hud.json", "ability_ui.flash_s", "missing"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["ability_ui"]["crew"].erase("level_format")),
			["ability_ui.crew.level_format", "missing"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["ability_ui"]["icons"]["sprint"]["shape"] = "banana"),
			["ability_ui.icons.sprint.shape", "banana"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["ability_ui"]["icons"]["sprint"].erase("shape")),
			["ability_ui.icons.sprint.shape", "missing"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["ability_ui"]["texts"]["locked"] = 5), ["ability_ui.texts.locked", "string"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["ability_ui"]["blocked_texts"]["moving"] = 5),
			["ability_ui.blocked_texts.moving", "string"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["ability_ui"]["flash_s"] = 0), ["ability_ui.flash_s", "> 0"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["hit_marker"].erase("tick_px")), ["hit_marker.tick_px", "missing"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["reload_ring"]["track_alpha"] = 2), ["reload_ring.track_alpha", "between 0 and 1"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["hp_bar"]["width_px"] = 0), ["hp_bar.width_px", "> 0"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["hp_bar"].erase("strong_divider_step_hp")), ["hp_bar.strong_divider_step_hp", "missing"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["hit_direction"]["length_px"] = 0), ["hit_direction.length_px", "> 0"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["menu"].erase("help_lines")), ["menu.help_lines", "missing"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["menu"].erase("column_w_px")), ["menu.column_w_px", "missing"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d.erase("blind_overlay")), ["view/hud.json", "blind_overlay", "missing"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["blind_overlay"]["vignette_inner"] = 1.5), ["blind_overlay.vignette_inner", "between 0 and 1"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["crew_menu"]["width_px"] = 0), ["crew_menu.width_px", "> 0"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["blinded_tag"].erase("text")), ["blinded_tag.text", "missing"])
	# effects: the smoke cloud
	_assert_error(_view_mut("effects", func(d: Dictionary) -> void: d.erase("smoke_cloud")), ["view/effects.json", "smoke_cloud", "missing"])
	_assert_error(_view_mut("effects", func(d: Dictionary) -> void: d["smoke_cloud"]["puff_max"] = 0), ["smoke_cloud.puff_max", ">= 1"])


func test_hud_end_banner_y_frac_is_checked() -> void:
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["end_banner"].erase("y_frac")),
			["view/hud.json", "end_banner.y_frac", "missing"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["end_banner"]["y_frac"] = 1.2),
			["end_banner.y_frac", "between 0 and 1"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["end_banner"]["y_frac"] = -0.1),
			["end_banner.y_frac", "between 0 and 1"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["end_banner"]["y_frac"] = "top"),
			["end_banner.y_frac", "number"])
	assert_eq(_view_mut("hud", func(d: Dictionary) -> void: d["end_banner"]["y_frac"] = 0.0), PackedStringArray())
	assert_eq(_view_mut("hud", func(d: Dictionary) -> void: d["end_banner"]["y_frac"] = 1.0), PackedStringArray())
	for key: String in ["font_size", "sub_font_size", "win_color", "lose_color"]:
		_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["end_banner"].erase(key)),
				["end_banner." + key, "missing"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["end_banner"]["win_color"] = [1, 0]),
			["end_banner.win_color", "colour"])


func test_hud_cursor_and_bot_debug_are_checked() -> void:
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d.erase("cursor")), ["hud.json", "cursor", "missing"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["cursor"]["mode"] = "hidden"),
			["cursor.mode", "custom_visible"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["cursor"]["mode"] = 1),
			["cursor.mode", "string"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["cursor"]["dot_px"] = 0), ["cursor.dot_px", "> 0"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["cursor"].erase("outline_color")),
			["cursor.outline_color", "missing"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["cursor"]["color"] = [0.5]), ["cursor.color", "colour"])
	assert_eq(_view_mut("hud", func(d: Dictionary) -> void: d["cursor"]["mode"] = "confined_hidden"), PackedStringArray())
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["reticle"].erase("cursor_dot_px")),
			["reticle.cursor_dot_px", "missing"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["bot_debug"].erase("error_color")),
			["bot_debug.error_color", "missing"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["bot_debug"]["font_size"] = -1),
			["bot_debug.font_size", "> 0"])


func test_world_kit_is_checked() -> void:
	_assert_error(_view_mut("world", func(d: Dictionary) -> void: d["map"]["kit"]["looks"]["house"]["variants"] = ["house_a", "house_zz"]),
			["kit.looks.house.variants", "unknown kit prop 'house_zz'"])
	_assert_error(_view_mut("world", func(d: Dictionary) -> void: d["map"]["kit"]["looks"]["wall"]["rule"] = "pile"),
			["kit.looks.wall.rule", "expected one of"])
	_assert_error(_view_mut("world", func(d: Dictionary) -> void: d["map"]["kit"]["looks"]["wall"].erase("high")),
			["kit.looks.wall.high", "missing"])
	_assert_error(_view_mut("world", func(d: Dictionary) -> void: d["map"]["kit"]["props"]["ghost"] = {"fair": true, "shadows": true, "range_m": 0}),
			["kit.props.ghost", "not found"])
	_assert_error(_view_mut("world", func(d: Dictionary) -> void: d["map"]["kit"]["props"]["tree_oak"]["fair"] = "yes"),
			["kit.props.tree_oak.fair", "true or false"])
	_assert_error(_view_mut("world", func(d: Dictionary) -> void: d["map"]["kit"]["clutter"]["props"]["village"] = []),
			["kit.clutter.props.village", "non-empty"])
	_assert_error(_view_mut("world", func(d: Dictionary) -> void: d["map"]["kit"]["deck"]["prop"] = "nope"),
			["kit.deck.prop", "unknown kit prop"])


func test_world_light_is_checked() -> void:
	_assert_error(_view_mut("world", func(d: Dictionary) -> void: d["light"].erase("tonemap")),
			["world.json", "light.tonemap", "missing"])
	_assert_error(_view_mut("world", func(d: Dictionary) -> void: d["light"]["tonemap"] = "hdr"),
			["light.tonemap", "agx"])
	_assert_error(_view_mut("world", func(d: Dictionary) -> void: d["light"]["shadow_splits"] = 3),
			["light.shadow_splits", "1, 2, 4"])
	_assert_error(_view_mut("world", func(d: Dictionary) -> void: d["light"]["shadow_splits"] = 2.5),
			["light.shadow_splits", "1, 2, 4"])
	_assert_error(_view_mut("world", func(d: Dictionary) -> void: d["light"]["shadows"] = "yes"),
			["light.shadows", "true or false"])
	_assert_error(_view_mut("world", func(d: Dictionary) -> void: d["light"]["ambient_source"] = "flat"),
			["light.ambient_source", "sky"])
	_assert_error(_view_mut("world", func(d: Dictionary) -> void: d["light"]["exposure"] = 0),
			["light.exposure", "> 0"])
	_assert_error(_view_mut("world", func(d: Dictionary) -> void: d["light"]["shadow_fade_start"] = 1.5),
			["light.shadow_fade_start", "between 0 and 1"])
	_assert_error(_view_mut("world", func(d: Dictionary) -> void: d["light"].erase("ssao")),
			["light.ssao", "missing"])
	_assert_error(_view_mut("world", func(d: Dictionary) -> void: d["light"]["ssao"].erase("radius")),
			["light.ssao.radius", "missing"])
	_assert_error(_view_mut("world", func(d: Dictionary) -> void: d["light"]["ssao"]["enabled"] = 1),
			["light.ssao.enabled", "true or false"])
	_assert_error(_view_mut("world", func(d: Dictionary) -> void: d["light"]["shadow_split_2"] = 0.4),
			["light.shadow_split_2", "above the previous"])
	_assert_error(_view_mut("world", func(d: Dictionary) -> void: d["light"]["shadow_split_1"] = 0.0),
			["light.shadow_split_1", "above the previous"])


func test_effects_trail_dust_and_particles_are_checked() -> void:
	_assert_error(_view_mut("effects", func(d: Dictionary) -> void: d.erase("trail_dust")),
			["effects.json", "trail_dust", "missing"])
	_assert_error(_view_mut("effects", func(d: Dictionary) -> void: d["trail_dust"].erase("full_speed_mps")),
			["trail_dust.full_speed_mps", "missing"])
	_assert_error(_view_mut("effects", func(d: Dictionary) -> void: d["trail_dust"]["full_speed_mps"] = 0),
			["trail_dust.full_speed_mps", "> 0"])
	_assert_error(_view_mut("effects", func(d: Dictionary) -> void: d["trail_dust"]["min_scale"] = 2),
			["trail_dust.min_scale", "between 0 and 1"])
	_assert_error(_view_mut("effects", func(d: Dictionary) -> void: d["trail_dust"]["count"] = 2.5),
			["trail_dust.count", "whole number"])
	_assert_error(_view_mut("effects", func(d: Dictionary) -> void: d["trail_dust"]["color"] = [0.5, 0.5]),
			["trail_dust.color", "colour"])
	_assert_error(_view_mut("effects", func(d: Dictionary) -> void: d["particles"].erase("puff_mid")),
			["particles.puff_mid", "missing"])
	_assert_error(_view_mut("effects", func(d: Dictionary) -> void: d["particles"]["puff_texture_px"] = 0),
			["particles.puff_texture_px", ">= 1"])
	_assert_error(_view_mut("effects", func(d: Dictionary) -> void: d["particles"]["puff_mid_alpha"] = 1.5),
			["particles.puff_mid_alpha", "between 0 and 1"])
	_assert_error(_view_mut("effects", func(d: Dictionary) -> void: d["dust"].erase("height_m")),
			["effects.json", "dust.height_m", "missing"])
	_assert_error(_view_mut("effects", func(d: Dictionary) -> void: d["dust"]["lifetime_s"] = 0),
			["dust.lifetime_s", "> 0"])


func test_duel_default_opponent_is_checked() -> void:
	_assert_error(_load_with_view("duel", _fixture_duel().merged({"default_opponent": "godlike"}, true)),
			["default_opponent", "still, easy, normal, hard"])
	var d := _fixture_duel()
	d.erase("default_opponent")
	_assert_error(_load_with_view("duel", d), ["default_opponent", "missing"])
	d["default_opponent"] = "still"
	assert_eq(_load_with_view("duel", d), PackedStringArray())


func test_duel_sandbox_keys_are_checked() -> void:
	var d := _fixture_duel()
	d["sandbox_pen_spread_frac"] = 0.1
	assert_eq(_load_with_view("duel", d), PackedStringArray())
	_assert_error(_load_with_view("duel", _fixture_duel().merged({"sandbox_pen_spread_frac": 1.5}, true)), ["sandbox_pen_spread_frac"])
	_assert_error(_load_with_view("duel", _fixture_duel().merged({"sandbox_pen_spread_frac": "ten"}, true)), ["sandbox_pen_spread_frac"])


## The real models.json with the pz4g entry (without a per-configuration block, if it ever gets one) renamed to the fixture's `test_pz`, so tank ids resolve.
func _fixture_models() -> Dictionary:
	var d := _real_view("models")
	var entry: Dictionary = ((d["models"] as Dictionary)["pz4g"] as Dictionary).duplicate(true)
	entry.erase("configurations")   # real configuration ids are not the fixture's
	d["models"] = {"test_pz": entry}
	d["units"] = {}   # the fixture has no wave units (the real ids are checked against data/units)
	return d


func test_models_json_is_checked() -> void:
	assert_eq(_load_with_view("models", _fixture_models()), PackedStringArray(), "valid against the fixture")
	var ghost := _fixture_models()
	ghost["units"] = {"ghost": {"scene": "res://x.glb", "offset_m": [0.0, 0.0, 0.0]}}
	_assert_error(_load_with_view("models", ghost), ["units.ghost"])   # no such wave unit in the fixture's data/units
	var d := _fixture_models()
	d["models"] = {"ghost": d["models"]["test_pz"]}
	_assert_error(_load_with_view("models", d), ["view/models.json", "models.ghost", "unknown tank id"])
	d = _fixture_models()
	d["models"]["test_pz"]["scene"] = "assets/models/pz4g.glb"
	_assert_error(_load_with_view("models", d), ["models.test_pz.scene", "res://"])
	d = _fixture_models()
	d["models"]["test_pz"].erase("scene")
	_assert_error(_load_with_view("models", d), ["models.test_pz.scene", "missing"])
	# an entry may name another tank's glb (a conversion that is its own tank family keeps the parent's model, ADR 0038); the variants
	# glb follows the scene, not the tank id
	d = _fixture_models()
	d["models"]["test_pz"]["scene"] = "res://assets/models/tanks/some_other_tank.glb"
	assert_eq(_load_with_view("models", d), PackedStringArray(), "another tank's scene is fine")
	assert_eq(VariantAssembly.variants_path(d["models"]["test_pz"]["scene"]), "res://assets/models/tanks/some_other_tank_variants.glb")
	d = _fixture_models()
	d["models"]["test_pz"]["offset_m"] = [0, 0]
	_assert_error(_load_with_view("models", d), ["models.test_pz.offset_m", "three numbers"])
	d = _fixture_models()
	d["models"]["test_pz"] = "pz4g.glb"
	_assert_error(_load_with_view("models", d), ["models.test_pz", "expected an object"])
	d = _fixture_models()
	d["models"] = []
	_assert_error(_load_with_view("models", d), ["view/models.json", "models", "expected an object"])
	for block: String in ["team_plate", "motion", "wreck", "outline"]:
		d = _fixture_models()
		d.erase(block)
		_assert_error(_load_with_view("models", d), ["view/models.json", block, "missing"])
	d = _fixture_models()
	d["team_plate"]["size_m"] = [0.8]
	_assert_error(_load_with_view("models", d), ["team_plate.size_m", "two numbers"])
	d = _fixture_models()
	d["team_plate"]["top_enabled"] = "yes"
	_assert_error(_load_with_view("models", d), ["team_plate.top_enabled", "true or false"])
	d = _fixture_models()
	d["motion"]["bob_wavelength_m"] = 0
	_assert_error(_load_with_view("models", d), ["motion.bob_wavelength_m", "> 0"])
	d = _fixture_models()
	d["motion"].erase("wheel_radius_m")
	_assert_error(_load_with_view("models", d), ["motion.wheel_radius_m", "missing"])
	d = _fixture_models()
	d["wreck"]["tint"] = [0.4, 0.3]
	_assert_error(_load_with_view("models", d), ["wreck.tint", "colour"])
	d = _fixture_models()
	d["wreck"]["turret_tilt_deg"] = [3, 8]
	_assert_error(_load_with_view("models", d), ["wreck.turret_tilt_deg", "three numbers"])
	d = _fixture_models()
	d["outline"]["min_zoom"] = 1.5
	_assert_error(_load_with_view("models", d), ["outline.min_zoom", "between 0 and 1"])
	d = _fixture_models()
	d["outline"]["enabled"] = 0
	_assert_error(_load_with_view("models", d), ["outline.enabled", "true or false"])
	# shimmer block and the optional per-model team plate position
	d = _fixture_models()
	d.erase("shimmer")
	_assert_error(_load_with_view("models", d), ["view/models.json", "shimmer", "missing"])
	d = _fixture_models()
	d["shimmer"].erase("pulse_hz")
	_assert_error(_load_with_view("models", d), ["shimmer.pulse_hz", "missing"])
	d = _fixture_models()
	d["shimmer"]["transparency_max"] = 1.5
	_assert_error(_load_with_view("models", d), ["shimmer.transparency_max", "between 0 and 1"])
	d = _fixture_models()
	d["shimmer"]["color"] = [0.5, 0.5]
	_assert_error(_load_with_view("models", d), ["shimmer.color", "colour"])
	d = _fixture_models()
	d["models"]["test_pz"]["team_plate_position_m"] = [0.0, 0.8, -0.1]
	assert_eq(_load_with_view("models", d), PackedStringArray(), "optional plate position accepted")
	d["models"]["test_pz"]["team_plate_position_m"] = [0.0, 0.8]
	_assert_error(_load_with_view("models", d), ["models.test_pz.team_plate_position_m", "three numbers"])
	d = _fixture_models()
	d["models"]["test_pz"]["team_plate_size_m"] = [0.7, 0.5]
	assert_eq(_load_with_view("models", d), PackedStringArray(), "optional plate size accepted")
	d["models"]["test_pz"]["team_plate_size_m"] = [0.7]
	_assert_error(_load_with_view("models", d), ["models.test_pz.team_plate_size_m", "two numbers"])
	d["models"]["test_pz"]["team_plate_size_m"] = [0.7, 0.0]
	_assert_error(_load_with_view("models", d), ["models.test_pz.team_plate_size_m", "above 0"])
	d = _fixture_models()
	d["models"]["test_pz"]["camo"] = true
	assert_eq(_load_with_view("models", d), PackedStringArray(), "optional camo flag accepted")
	d["models"]["test_pz"]["camo"] = "yes"
	_assert_error(_load_with_view("models", d), ["models.test_pz.camo", "true or false"])


func test_models_json_per_configuration_team_plate_is_checked() -> void:
	var d := _fixture_models()
	d["models"]["test_pz"]["configurations"] = {"stock": {"team_plate_position_m": [0.0, 0.9, 0.2], "team_plate_size_m": [0.6, 0.4]}}
	assert_eq(_load_with_view("models", d), PackedStringArray(), "a configuration of the tank, both keys optional")
	d["models"]["test_pz"]["configurations"] = {"stock": {}}
	assert_eq(_load_with_view("models", d), PackedStringArray(), "an empty override is allowed")
	d["models"]["test_pz"]["configurations"] = {"nope": {"team_plate_size_m": [0.6, 0.4]}}
	_assert_error(_load_with_view("models", d), ["models.test_pz.configurations.nope", "no configuration 'nope'"])
	d["models"]["test_pz"]["configurations"] = {"stock": {"team_plate_position_m": [0.0, 0.9]}}
	_assert_error(_load_with_view("models", d), ["configurations.stock.team_plate_position_m", "three numbers"])
	d["models"]["test_pz"]["configurations"] = {"stock": {"team_plate_size_m": [0.6, 0.0]}}
	_assert_error(_load_with_view("models", d), ["configurations.stock.team_plate_size_m", "above 0"])
	d["models"]["test_pz"]["configurations"] = {"stock": "plate"}
	_assert_error(_load_with_view("models", d), ["configurations.stock", "expected an object"])
	d["models"]["test_pz"]["configurations"] = []
	_assert_error(_load_with_view("models", d), ["models.test_pz.configurations", "expected an object"])


func test_real_models_json_loads_clean_with_the_real_tanks() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	assert_true(db.has_view("models"))


# --- ballistics, one armour set, loadouts (ADR 0020, 0023, 0019) ------------------------------------------------------

func test_old_per_part_armour_is_rejected_with_a_clear_message() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void:
		var front: Dictionary = d["armour"]["front"].duplicate()
		d["armour"] = {"hull": {"front": front}, "turret": {"front": front}})
	_assert_error(errors, [PZ + ": armour.hull: old per-part armour form", "ADR 0023"])
	_assert_error(errors, [PZ + ": armour.turret: old per-part armour form"])


func test_armour_roof_is_required_and_faces_are_checked() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["armour"].erase("roof_mm"))
	_assert_error(errors, [PZ + ": armour.roof_mm: missing required key"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["armour"]["rear"]["mm"] = 0)
	_assert_error(errors, [PZ + ": armour.rear.mm: must be > 0"])


func test_sim_ballistics_block_is_checked() -> void:
	var errors := _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d.erase("ballistics"))
	_assert_error(errors, ["rules/sim.json: ballistics: missing required key"])
	errors = _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d["ballistics"]["gravity_mps2"] = 0)
	_assert_error(errors, ["rules/sim.json: ballistics.gravity_mps2: must be > 0"])
	errors = _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d["ballistics"]["obstacle_height_default_m"].erase("high"))
	_assert_error(errors, ["ballistics.obstacle_height_default_m.high: missing required key"])


func test_path_margin_and_the_aim_line_view_keys_are_checked() -> void:
	var errors := _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d["ballistics"].erase("path_margin_m"))
	_assert_error(errors, ["rules/sim.json: ballistics.path_margin_m: missing required key"])
	errors = _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d["ballistics"]["path_margin_m"] = 0)
	_assert_error(errors, ["ballistics.path_margin_m: must be > 0"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d.erase("aim_line")), ["view/hud.json", "aim_line", "missing"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["aim_line"]["beyond_alpha"] = 1.5), ["aim_line.beyond_alpha"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["spread_circle"].erase("segments")), ["spread_circle.segments", "missing"])
	_assert_error(_view_mut("hud", func(d: Dictionary) -> void: d["aim_line"]["color"] = [1, 1, 2, 1]), ["aim_line.color", "colour"])


func test_armour_rules_new_keys() -> void:
	var errors := _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d.erase("heat_ricochet_deg"))
	_assert_error(errors, ["rules/armour.json: heat_ricochet_deg: missing required key"])
	errors = _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d["face_damage_mult"].erase("roof"))
	_assert_error(errors, ["rules/armour.json: face_damage_mult.roof: missing required key"])
	errors = _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d["face_damage_mult"]["front"] = 0)
	_assert_error(errors, ["face_damage_mult.front: must be > 0"])
	errors = _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d.erase("face_damage_mult"))
	_assert_error(errors, ["rules/armour.json: face_damage_mult: missing required key"])
	errors = _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d["pen_spread_frac"] = 1.5)
	_assert_error(errors, ["rules/armour.json: pen_spread_frac: must be between 0 and 1"])
	errors = _load_mutated("rules/armour.json", func(d: Dictionary) -> void:
		d["pen_spread_frac"] = 0.1
		d["damage_spread_frac"] = 0.2)
	assert_eq(errors, PackedStringArray(), "the spread knobs are optional and fractions")


func test_hull_inset_keys_are_optional_and_checked() -> void:
	# fixture hull: 6.0 long, 1.5 high
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void:
		d["shape"]["hull"].merge({"front_inset_from_m": 0.8, "front_top_inset_m": 1.2, "rear_inset_from_m": 1.0,
			"rear_top_inset_m": 0.5}))
	assert_eq(errors, PackedStringArray(), "all four keys are valid")
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["shape"]["hull"]["front_top_inset_m"] = 0)
	assert_eq(errors, PackedStringArray(), "0 = a vertical end")
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["shape"]["hull"]["front_top_inset_m"] = -0.1)
	_assert_error(errors, [PZ + ": shape.hull.front_top_inset_m: must be >= 0"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["shape"]["hull"]["rear_inset_from_m"] = -1)
	_assert_error(errors, [PZ + ": shape.hull.rear_inset_from_m: must be >= 0"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["shape"]["hull"]["front_inset_from_m"] = 1.5)
	_assert_error(errors, [PZ + ": shape.hull.front_inset_from_m: must be below shape.hull.height_m"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void:
		d["shape"]["hull"].merge({"front_top_inset_m": 3.0, "rear_top_inset_m": 3.0}))
	_assert_error(errors, [PZ + ": shape.hull: front_top_inset_m + rear_top_inset_m", "must be below length_m"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["shape"]["hull"]["front_top_inset_m"] = "far")
	_assert_error(errors, [PZ + ": shape.hull.front_top_inset_m: expected a number"])
	# a kit / gun / configuration may carry them too (B057 skirts overriding the hull)
	errors = _load_mutated(KIT_PLATE, func(d: Dictionary) -> void:
		d["shape_override"] = {"hull": {"front_inset_from_m": 0.5, "front_top_inset_m": 0.4}})
	assert_eq(errors, PackedStringArray())
	errors = _load_mutated(KIT_PLATE, func(d: Dictionary) -> void: d["shape_override"] = {"hull": {"rear_top_inset_m": -1}})
	_assert_error(errors, [KIT_PLATE + ": shape_override.hull.rear_top_inset_m: must be >= 0"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["shape"]["hull"]["front_top_inset_m"] = 0.6)
	assert_eq(errors, PackedStringArray(), "a configuration may override the front too")
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 1)["shape"]["hull"]["rear_top_inset_m"] = -0.6)
	_assert_error(errors, [FAMILY + ": configurations[1].shape.hull.rear_top_inset_m: must be >= 0"])


func test_gun_gravity_mult_and_shape_override() -> void:
	var errors := _load_mutated(GUN_HEAT, func(d: Dictionary) -> void: d["gravity_mult"] = 3.5)
	assert_eq(errors, PackedStringArray())
	errors = _load_mutated(GUN_HEAT, func(d: Dictionary) -> void: d["gravity_mult"] = 0)
	_assert_error(errors, [GUN_HEAT + ": gravity_mult: must be > 0"])
	errors = _load_mutated(GUN_HEAT, func(d: Dictionary) -> void:
		d["shape_override"] = {"turret": {"length_m": 3.0, "box_offset_m": -0.4}})
	assert_eq(errors, PackedStringArray(), "ADR 0024: a gun may override turret box keys")
	errors = _load_mutated(GUN_HEAT, func(d: Dictionary) -> void: d["shape_override"] = {"turret": {"length_m": -1}})
	_assert_error(errors, [GUN_HEAT + ": shape_override.turret.length_m: must be > 0"])
	errors = _load_mutated(KIT_PLATE, func(d: Dictionary) -> void: d["shape_override"] = {"hull": {"height_m": 1.9}})
	assert_eq(errors, PackedStringArray(), "a kit may override hull box keys")


func test_obstacle_height_m_is_optional_and_positive() -> void:
	var errors := _load_mutated(MAP, func(d: Dictionary) -> void: d["obstacles"][0]["height_m"] = 3.5)
	assert_eq(errors, PackedStringArray())
	errors = _load_mutated(MAP, func(d: Dictionary) -> void: d["obstacles"][0]["height_m"] = 0)
	_assert_error(errors, [MAP + ": obstacles[0].height_m: must be > 0"])


func test_duel_default_loadouts_are_checked_against_the_tank_upgrades() -> void:
	var d := _fixture_duel()
	assert_eq(_load_with_view("duel", d), PackedStringArray(), "gun and kit of test_pz")
	d["default_loadouts"] = {"ghost": {"gun": "test_gun_a"}}
	_assert_error(_load_with_view("duel", d), ["default_loadouts.ghost", "unknown tank id"])
	d = _fixture_duel()
	d["default_loadouts"] = {"test_pz": {"gun": "g_nonexistent"}}
	_assert_error(_load_with_view("duel", d), ["default_loadouts.test_pz", "gun 'g_nonexistent' is not in its upgrades.guns"])
	d["default_loadouts"] = {"test_pz": {"engine": "test_engine_b", "wheels": "x"}}
	_assert_error(_load_with_view("duel", d), ["unknown loadout key 'wheels'"])
	d["default_loadouts"] = {"test_sherman": {"gun": "test_gun_b"}}
	assert_eq(_load_with_view("duel", d), PackedStringArray(), "a tank without upgrades: its own gun")
	d["default_loadouts"] = {"test_sherman": {"gun": "test_gun_a"}}
	_assert_error(_load_with_view("duel", d), ["default_loadouts.test_sherman", "gun 'test_gun_a'"])
	d.erase("default_loadouts")
	assert_eq(_load_with_view("duel", d), PackedStringArray(), "optional")


# --- view data: map choices, minimap, the map look of world.json ---------------------------------------------------

func test_duel_map_choices_are_checked() -> void:
	var d := _fixture_duel()
	d["maps"] = [{"id": "nowhere", "label": "X", "default_start": "headon"}]
	_assert_error(_load_with_view("duel", d), ["view/duel.json", "maps[0].id", "unknown map id 'nowhere'"])
	d["maps"] = [{"id": "test_arena", "label": "X", "default_start": "nope"}]
	_assert_error(_load_with_view("duel", d), ["maps[0].default_start", "no start 'nope'"])
	d["maps"] = [{"id": "test_arena", "label": "X", "default_start": "headon"}, {"id": "test_arena", "label": "Y", "default_start": "headon"}]
	_assert_error(_load_with_view("duel", d), ["maps[1].id", "duplicate map"])
	d["maps"] = [{"id": "test_arena", "label": "X", "default_start": "headon", "camera_margin_m": -3}]
	_assert_error(_load_with_view("duel", d), ["maps[0].camera_margin_m"])
	d["maps"] = ["test_arena"]
	_assert_error(_load_with_view("duel", d), ["maps[0]", "expected an object"])
	d["maps"] = []
	assert_eq(_load_with_view("duel", d), PackedStringArray(), "no list = no Map option")
	d["maps"] = [{"id": "test_arena", "label": "X", "default_start": "headon"}]
	d["default_opponent"] = "none"
	assert_eq(_load_with_view("duel", d), PackedStringArray(), "none is a valid default opponent")


func test_minimap_and_controls_keys_are_checked() -> void:
	assert_eq(_load_with_view("minimap", _real_view("minimap")), PackedStringArray(), "the real minimap.json")
	var m := _real_view("minimap")
	m["corner"] = "middle"
	_assert_error(_load_with_view("minimap", m), ["view/minimap.json", "corner", "top_left"])
	m = _real_view("minimap")
	m.erase("bunker_px")
	_assert_error(_load_with_view("minimap", m), ["view/minimap.json", "bunker_px", "missing required key"])
	m = _real_view("minimap")
	m.erase("max_px")
	_assert_error(_load_with_view("minimap", m), ["view/minimap.json", "max_px", "missing required key"])
	m = _real_view("minimap")
	m["team_colors"].erase("neutral")
	_assert_error(_load_with_view("minimap", m), ["team_colors.neutral", "missing required key"])
	var c := _real_view("controls")
	c.erase("minimap_key")
	_assert_error(_load_with_view("controls", c), ["view/controls.json", "minimap_key", "missing required key"])
	c = _real_view("controls")
	c["aim_leash"]["method"] = "teleport"
	_assert_error(_load_with_view("controls", c), ["aim_leash.method", "virtual"])
	c = _real_view("controls")
	c["aim_leash"]["range_factor"] = 0
	_assert_error(_load_with_view("controls", c), ["aim_leash.range_factor", "> 0"])
	c = _real_view("controls")
	c["aim_leash"].erase("max_event_px")
	_assert_error(_load_with_view("controls", c), ["aim_leash.max_event_px", "missing required key"])


func test_world_map_look_is_checked() -> void:
	var w := _real_view("world")
	w["map"]["looks"].erase("house")
	_assert_error(_load_with_view("world", w), ["view/world.json", "map.looks.house", "expected an object"])
	w = _real_view("world")
	w["map"]["ground_looks"]["road"]["color"] = [2, 0, 0]
	_assert_error(_load_with_view("world", w), ["map.ground_looks.road.color", "colour"])
	w = _real_view("world")
	w["map"]["structures"]["pillbox"]["model"] = "res://assets/models/structures/nope.glb"
	_assert_error(_load_with_view("world", w), ["map.structures.pillbox.model", "not found"])
	w = _real_view("world")
	w["map"]["structures"]["bunker"]["footprint_m"] = [6.4, 0]
	_assert_error(_load_with_view("world", w), ["map.structures.bunker.footprint_m", "above 0"])
	w["map"]["structures"]["bunker"]["footprint_m"] = [-1, 6.8]
	_assert_error(_load_with_view("world", w), ["map.structures.bunker.footprint_m", "above 0"])
	w = _real_view("world")
	w["map"].erase("structure_aspect_slack")
	_assert_error(_load_with_view("world", w), ["map.structure_aspect_slack", "missing required key"])
	w = _real_view("world")
	w["map"]["objective"].erase("label_north_frac")
	_assert_error(_load_with_view("world", w), ["map.objective.label_north_frac", "missing required key"])
	w = _real_view("world")
	w["map"]["objective"]["kinds"]["hq"]["prefix"] = 3
	_assert_error(_load_with_view("world", w), ["map.objective.kinds.hq.prefix", "string"])
	w = _real_view("world")
	w["map"]["tree"]["canopy_colors"] = []
	_assert_error(_load_with_view("world", w), ["map.tree.canopy_colors", "at least one"])
	w = _real_view("world")
	w["map"].erase("water")
	_assert_error(_load_with_view("world", w), ["view/world.json", "map.water", "missing required key"])


# --- magazine guns (ADR 0033) and configuration armour / hp ---------------------------------------------------------------

func test_a_magazine_gun_loads_and_its_keys_are_checked() -> void:
	var errors := _load_mutated(GUN_A, func(d: Dictionary) -> void: d["magazine"] = {"rounds": 10, "interval_s": 0.15})
	assert_false(_has_error(errors, ["magazine"]), "a valid magazine (interval below reload_s 4): %s" % [errors])   # (the re-written pen table keys sort as text: not this test's business)
	var g := GunDef.from_dict("t", {"reload_s": 4, "shell_speed_mps": 100, "max_range_m": 100, "damage": 10,
		"dispersion": {"base_deg": 0, "moving_add_deg": 0, "turret_turn_add_deg": 0, "recovery_s": 1},
		"ammo": {"ap": {"pen_mm": 10, "damage_mult": 1.0}}, "magazine": {"rounds": 10, "interval_s": 0.15}},
		SimRules.new())
	assert_true(g.is_magazine())
	assert_eq(g.mag_rounds, 10)
	assert_eq(g.mag_interval_s, 0.15)
	errors = _load_mutated(GUN_A, func(d: Dictionary) -> void: d["magazine"] = {"rounds": 1, "interval_s": 0.15})
	_assert_error(errors, [GUN_A + ": magazine.rounds: must be at least 2"])
	errors = _load_mutated(GUN_A, func(d: Dictionary) -> void: d["magazine"] = {"rounds": 2.5, "interval_s": 0.15})
	_assert_error(errors, [GUN_A + ": magazine.rounds"])
	errors = _load_mutated(GUN_A, func(d: Dictionary) -> void: d["magazine"] = {"rounds": 5, "interval_s": 4.0})
	_assert_error(errors, [GUN_A + ": magazine.interval_s: must be below reload_s"])
	errors = _load_mutated(GUN_A, func(d: Dictionary) -> void: d["magazine"] = {"rounds": 5, "interval_s": 3.9})
	assert_false(_has_error(errors, ["magazine"]), "just below the magazine reload is fine")
	errors = _load_mutated(GUN_A, func(d: Dictionary) -> void: d["magazine"] = {"rounds": 5, "interval_s": 0})
	_assert_error(errors, [GUN_A + ": magazine.interval_s"])
	errors = _load_mutated(GUN_A, func(d: Dictionary) -> void: d["magazine"] = {"rounds": 5})
	_assert_error(errors, [GUN_A + ": magazine.interval_s: missing required key"])
	errors = _load_mutated(GUN_A, func(d: Dictionary) -> void: d["magazine"] = 5)
	_assert_error(errors, [GUN_A + ": magazine: expected an object"])


func test_configuration_armour_and_hp_are_checked() -> void:
	var plates := {"front": {"mm": 60, "slope_deg": 40}, "side": {"mm": 35, "slope_deg": 0},
		"rear": {"mm": 25, "slope_deg": 5}, "roof_mm": 8}
	var errors := _load_mutated(FAMILY, func(d: Dictionary) -> void:
		_cfg(d, 2)["armour"] = plates.duplicate(true)
		_cfg(d, 2)["hp"] = 650)
	assert_eq(errors, PackedStringArray(), "a full armour set and an hp on a configuration")
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void:
		var a: Dictionary = plates.duplicate(true)
		a.erase("rear")
		_cfg(d, 2)["armour"] = a)
	_assert_error(errors, [FAMILY + ": configurations[2].armour.rear: missing required key"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void:
		var a: Dictionary = plates.duplicate(true)
		a["front"]["mm"] = 0
		_cfg(d, 2)["armour"] = a)
	_assert_error(errors, [FAMILY + ": configurations[2].armour.front.mm"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void:
		var a: Dictionary = plates.duplicate(true)
		a["turret"] = {"mm": 10, "slope_deg": 0}
		_cfg(d, 2)["armour"] = a)
	_assert_error(errors, [FAMILY + ": configurations[2].armour.turret", "unknown"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 2)["hp"] = 0)
	_assert_error(errors, [FAMILY + ": configurations[2].hp"])
	errors = _load_mutated(FAMILY, func(d: Dictionary) -> void: _cfg(d, 2)["hp"] = 12.5)
	_assert_error(errors, [FAMILY + ": configurations[2].hp"])


# --- rules/ranges.json (ADR 0043, 0045) -----------------------------------------------------------------------------

func _ranges() -> Dictionary:
	return {"id": "ranges", "source": "estimated", "arc_gravity_exp": 1.0,
		"presets": {"short": {"label": "Short", "range_mult": 1.0, "sight_mult": 1.0, "camera_fit": true},
			"long": {"label": "Long", "range_mult": 2.0, "sight_mult": 2.0, "camera_fit": false}},
		"defaults": {"duel": "short", "match": "short", "skirmish": "short"},
		"ai_scaled": {"levels": ["engage_range_m"], "brain": ["flank_radius_m"], "arc_classes": ["stand_m"], "abilities": {}},
		"ability_scaled": {"params": {}, "statuses": {}}, "sight_scaled": {"params": {}, "statuses": {}}}


func _load_ranges(mutate: Callable) -> PackedStringArray:
	var dir := _copy_fixture()
	var d := _ranges()
	mutate.call(d)
	_write(dir, "rules/ranges.json", d)
	return DataDB.new().load_dir(dir)


func test_ranges_rules_valid_and_the_real_data_loads() -> void:
	var errors := _load_ranges(func(_d: Dictionary) -> void: pass)
	assert_eq(errors, PackedStringArray(), "a valid ranges file in the fixture (its ai_scaled keys exist in the fixture's difficulty.json)")
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	assert_eq(RangePresets.ids(db), ["short", "medium", "long"] as Array[String])


func test_ranges_rules_problems_are_reported() -> void:
	_assert_error(_load_ranges(func(d: Dictionary) -> void: d["presets"].erase("short")), ["rules/ranges.json: presets", "'short'"])
	_assert_error(_load_ranges(func(d: Dictionary) -> void: d["presets"]["short"]["range_mult"] = 0.9), ["presets.short.range_mult", "must be 1"])
	_assert_error(_load_ranges(func(d: Dictionary) -> void: d["presets"]["short"]["sight_mult"] = 1.1), ["presets.short.sight_mult", "must be 1"])
	_assert_error(_load_ranges(func(d: Dictionary) -> void: d["presets"]["short"].erase("label")), ["presets.short.label", "missing"])
	_assert_error(_load_ranges(func(d: Dictionary) -> void: d["defaults"]["skirmish"] = "huge"), ["defaults.skirmish", "huge"])
	_assert_error(_load_ranges(func(d: Dictionary) -> void: d["defaults"].erase("duel")), ["defaults.duel", "missing"])
	_assert_error(_load_ranges(func(d: Dictionary) -> void: d["ai_scaled"]["brain"] = ["no_such_key_m"]), ["ai_scaled.brain", "no_such_key_m"])
	_assert_error(_load_ranges(func(d: Dictionary) -> void: d["ai_scaled"]["levels"] = ["no_such_key_m"]), ["ai_scaled.levels", "no_such_key_m"])
	_assert_error(_load_ranges(func(d: Dictionary) -> void: d["ai_scaled"]["arc_classes"] = ["nope"]), ["ai_scaled.arc_classes", "nope"])
	_assert_error(_load_ranges(func(d: Dictionary) -> void: d["ability_scaled"]["params"] = {"no_such_ability": ["range_m"]}), ["ability_scaled.params.no_such_ability", "no such ability"])
	_assert_error(_load_ranges(func(d: Dictionary) -> void: d["arc_gravity_exp"] = -1), ["arc_gravity_exp"])
	_assert_error(_load_ranges(func(d: Dictionary) -> void: d["presets"]["long"]["sight_mult"] = 1.5), ["presets.long.range_mult", "must not be above sight_mult"])
	_assert_error(_load_ranges(func(d: Dictionary) -> void: d["presets"]["short"].erase("sight_mult")), ["presets.short.sight_mult", "missing"])
	_assert_error(_load_ranges(func(d: Dictionary) -> void: d["sight_scaled"]["statuses"] = {"no_such_status": ["x"]}), ["sight_scaled.statuses.no_such_status", "no such status"])


func test_camera_default_from_sight_is_checked() -> void:
	var dir := "res://data/view/camera.json"
	var base: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir))
	var broken: Dictionary = base.duplicate(true)
	broken["follow"]["default_from_sight"]["far_mult"] = 0.5
	_assert_error(_load_with_view("camera", broken), ["default_from_sight.far_mult", "at least 1"])
	broken = base.duplicate(true)
	broken["follow"]["default_from_sight"]["close_max_frac"] = 1.5
	_assert_error(_load_with_view("camera", broken), ["default_from_sight.close_max_frac"])
	broken = base.duplicate(true)
	broken["follow"]["default_from_sight"].erase("margin_m")
	_assert_error(_load_with_view("camera", broken), ["default_from_sight.margin_m", "missing"])


func test_gun_range_above_the_sight_is_refused() -> void:
	var errors := _load_mutated(GUN_A, func(d: Dictionary) -> void: d["max_range_m"] = 101)
	_assert_error(errors, [GUN_A + ": max_range_m", "above the tank sight"])
	errors = _load_mutated(GUN_A, func(d: Dictionary) -> void: d["max_range_m"] = 100)
	assert_eq(errors, PackedStringArray(), "a gun exactly as far as the sight is fine")

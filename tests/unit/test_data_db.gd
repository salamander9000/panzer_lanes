extends GutTest
## DataDB: loading, accessors, listings and the schema checks of data/README.md ("Schemas (Phase 1)").
## Bad data is built by copying the valid fixture (tests/fixtures/data_valid) into user:// and mutating one file.

const FIXTURE := "res://tests/fixtures/data_valid"
const PZ := "tanks/germany/test_pz.json"
const JAGD := "tanks/germany/test_jagd.json"
const SHERMAN := "tanks/allies/test_sherman.json"
const GUN_A := "guns/test_gun_a.json"
const MAP := "maps/test_arena.json"

var _tmp_dirs: Array[String] = []


func after_each() -> void:
	for dir in _tmp_dirs:
		_remove_recursive(dir)
	_tmp_dirs.clear()


# --- helpers ---------------------------------------------------------------------------------------------------

## Copy of the valid fixture in user://, returns its path.
func _copy_fixture() -> String:
	var dst := "user://pl_test_data_%d" % _tmp_dirs.size()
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
	assert_eq(db.file_count(), 9, "2 rules + 2 guns + 3 tanks + 1 map + 1 ai files read")


func test_listings_are_sorted() -> void:
	var db := DataDB.new()
	db.load_dir(FIXTURE)
	assert_eq(db.tank_ids(), PackedStringArray(["test_jagd", "test_pz", "test_sherman"]))
	assert_eq(db.tank_ids("germany"), PackedStringArray(["test_jagd", "test_pz"]))
	assert_eq(db.tank_ids("allies"), PackedStringArray(["test_sherman"]))
	assert_eq(db.gun_ids(), PackedStringArray(["test_gun_a", "test_gun_b"]))
	assert_eq(db.map_ids(), PackedStringArray(["test_arena"]))
	assert_eq(db.rule_names(), PackedStringArray(["armour", "sim"]))
	assert_eq(db.ai_names(), PackedStringArray(["difficulty"]))


func test_accessors_return_the_data() -> void:
	var db := DataDB.new()
	db.load_dir(FIXTURE)
	assert_eq(db.tank("test_pz")["hp"], 500.0)
	assert_eq(db.tank("test_sherman")["nation"], "usa")
	assert_eq(db.gun("test_gun_a")["caliber_mm"], 75.0)
	assert_eq(db.gun("test_gun_a")["ammo"]["ap"]["pen_mm"]["150"], 60.0)
	assert_eq(db.map("test_arena")["bounds"]["max"], [50.0, 50.0])
	assert_eq(db.rules("sim")["tick_hz"], 30.0)
	assert_eq(db.rules("armour")["ricochet_deg"], 70.0)
	assert_true(db.has_tank("test_pz") and db.has_gun("test_gun_b") and db.has_map("test_arena"))
	assert_true(db.has_rules("sim"))


func test_unknown_ids_give_empty_dictionaries() -> void:
	var db := DataDB.new()
	db.load_dir(FIXTURE)
	assert_true(db.tank("nope").is_empty())
	assert_true(db.gun("nope").is_empty())
	assert_true(db.map("nope").is_empty())
	assert_true(db.rules("nope").is_empty())
	assert_false(db.has_tank("nope"))


func test_dictionaries_are_read_only_recursively() -> void:
	var db := DataDB.new()
	db.load_dir(FIXTURE)
	var tank := db.tank("test_pz")
	assert_true(tank.is_read_only())
	assert_true(tank["armour"]["hull"]["front"].is_read_only(), "nested dictionary")
	assert_true(db.map("test_arena")["obstacles"].is_read_only(), "nested array")
	assert_true(db.map("test_arena")["obstacles"][0].is_read_only(), "dictionary inside an array")
	assert_true(db.rules("sim").is_read_only())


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
	assert_eq(db.tank_ids().size(), 3)


func test_real_data_dir_loads_clean() -> void:
	var db := DataDB.new()
	var errors := db.load_dir("res://data")
	assert_eq(errors, PackedStringArray(), "res://data must validate")
	assert_true(db.has_rules("sim"))
	assert_true(db.has_rules("armour"))
	assert_eq(db.rules("sim")["tick_hz"], 30.0)


func test_missing_data_dir_is_an_error() -> void:
	var errors := DataDB.new().load_dir("user://pl_test_no_such_dir")
	_assert_error(errors, ["data directory not found"])


# --- empty / missing folders ----------------------------------------------------------------------------------

func test_empty_tanks_guns_maps_folders_are_valid() -> void:
	var dir := _copy_fixture()
	for sub in ["tanks/germany", "tanks/allies", "guns", "maps", "ai"]:
		for file in DirAccess.get_files_at(dir + "/" + sub):
			DirAccess.remove_absolute(dir + "/" + sub + "/" + file)
	var db := DataDB.new()
	assert_eq(db.load_dir(dir), PackedStringArray())
	assert_eq(db.tank_ids().size(), 0)
	assert_eq(db.gun_ids().size(), 0)
	assert_eq(db.map_ids().size(), 0)


func test_missing_tanks_guns_maps_folders_are_valid() -> void:
	var dir := _copy_fixture()
	for sub in ["tanks", "guns", "maps", "ai"]:
		_remove_recursive(dir + "/" + sub)
	var db := DataDB.new()
	assert_eq(db.load_dir(dir), PackedStringArray())
	assert_eq(db.file_count(), 2, "only the two rules files")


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
	errors = _load_mutated(PZ, func(d: Dictionary) -> void: d["armour"]["hull"]["front"].erase("slope_deg"))
	_assert_error(errors, [PZ + ": armour.hull.front.slope_deg: missing required key"])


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
	_assert_error(errors, [PZ + ": tier: must be >= 1"])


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
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["armour"]["turret"]["roof_mm"] = 0)
	assert_eq(errors, PackedStringArray(), "open-topped vehicles")


# --- guns -----------------------------------------------------------------------------------------------------

func test_pen_table_must_be_ascending() -> void:
	var errors := _load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"]["ap"]["pen_mm"] = {"0": 100, "150": 60, "50": 90})
	_assert_error(errors, [GUN_A + ": ammo.ap.pen_mm[\"50\"]: keys must be strictly ascending"])


func test_pen_table_equal_keys_are_not_ascending() -> void:
	# JSON parsing keeps the last duplicate, so "50.0" vs "50" is the way to get equal distances
	var errors := _load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"]["ap"]["pen_mm"] = {"0": 100, "50": 90, "50.0": 80})
	_assert_error(errors, ["keys must be strictly ascending"])


func test_pen_table_first_key_must_be_zero() -> void:
	var errors := _load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"]["ap"]["pen_mm"] = {"10": 100, "50": 90})
	_assert_error(errors, [GUN_A + ": ammo.ap.pen_mm: first key must be \"0\", got \"10\""])


func test_pen_table_keys_and_values_must_be_numbers() -> void:
	var errors := _load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"]["ap"]["pen_mm"] = {"0": 100, "far": 90})
	_assert_error(errors, ["pen_mm[\"far\"]: key is not a number"])
	errors = _load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"]["ap"]["pen_mm"] = {"0": "lots"})
	_assert_error(errors, ["pen_mm[\"0\"]: expected a number (mm)"])
	errors = _load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"]["ap"]["pen_mm"] = {})
	_assert_error(errors, ["ammo.ap.pen_mm: must have at least the entry \"0\""])


func test_pen_table_is_checked_for_he_too() -> void:
	var errors := _load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"]["he"]["pen_mm"] = {"5": 20})
	_assert_error(errors, [GUN_A + ": ammo.he.pen_mm: first key must be \"0\""])


func test_gun_missing_ap_ammo() -> void:
	var errors := _load_mutated(GUN_A, func(d: Dictionary) -> void: d["ammo"].erase("ap"))
	_assert_error(errors, [GUN_A + ": ammo.ap: missing required key"])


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
	errors = _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d["shells"]["low_cover_m"] = 0)
	_assert_error(errors, ["rules/sim.json: shells.low_cover_m: must be > 0"])
	for key: String in ["aim_hull_frac", "aim_snap_m", "default_aim_height_m", "vertical_dispersion_mult"]:
		errors = _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d["shells"].erase(key))
		_assert_error(errors, ["rules/sim.json: shells.%s: missing required key" % key])
	errors = _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d["shells"]["aim_hull_frac"] = 1.5)
	_assert_error(errors, ["rules/sim.json: shells.aim_hull_frac: must be between 0 and 1"])
	errors = _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d["shells"]["aim_snap_m"] = 0)
	_assert_error(errors, ["rules/sim.json: shells.aim_snap_m: must be > 0"])
	errors = _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d["shells"]["vertical_dispersion_mult"] = -0.1)
	_assert_error(errors, ["rules/sim.json: shells.vertical_dispersion_mult: must be >= 0"])
	errors = _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d.erase("movement"))
	_assert_error(errors, ["rules/sim.json: movement: missing required key"])
	errors = _load_mutated("rules/sim.json", func(d: Dictionary) -> void: d["movement"]["standing_speed_mps"] = 0)
	_assert_error(errors, ["rules/sim.json: movement.standing_speed_mps: must be > 0"])


func test_armour_rules_checks() -> void:
	var errors := _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d.erase("chip_mult"))
	_assert_error(errors, ["rules/armour.json: chip_mult: missing required key"])
	errors = _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d["partial_r_min"] = 1.5)
	_assert_error(errors, ["rules/armour.json: partial_r_min: must be between 0 and 1"])
	errors = _load_mutated("rules/armour.json", func(d: Dictionary) -> void: d.erase("he_armour_factor"))
	assert_eq(errors, PackedStringArray(), "he_armour_factor is optional")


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
	for n in ["audio", "camera", "controls", "duel", "effects", "hud", "world"]:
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
	return d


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
	errors = _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["levels"]["hard"]["max_angle_deg"] = 85)
	_assert_error(errors, ["ai/difficulty.json: levels.hard.max_angle_deg: must be below 80"])
	errors = _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["brain"]["align_full_deg"] = 80)
	_assert_error(errors, ["ai/difficulty.json: brain.align_full_deg: must be below brain.align_zero_deg, which must be below 90"])
	errors = _load_mutated("ai/difficulty.json", func(d: Dictionary) -> void: d["brain"].erase("idle_aim_m"))
	_assert_error(errors, ["ai/difficulty.json: brain.idle_aim_m: missing required key"])

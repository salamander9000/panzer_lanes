extends GutTest
## Validator checks of the tank upgrade tree keys (progression overhaul 1a, ADR 0053, design/specs/progression_overhaul.md "Data schema"):
## hull steps, unlock costs on gun-line entries and configurations, rounds of a gun's `ammo`, the economy keys and the bot shop keys.
## One error per test, on a copy of the valid fixture (tests/fixtures/data_valid; `test_tree` + `test_gun_a` hold the full tree) in user://.

const FIXTURE := "res://tests/fixtures/data_valid"
const TREE := "tanks/allies/test_tree.json"
const SHERMAN := "tanks/allies/test_sherman.json"
const PZ := "tanks/germany/test_pz.json"
const GUN_A := "guns/test_gun_a.json"
const GUN_HEAT := "guns/test_gun_heat.json"
const ROSTER_AL := "rosters/allies.json"

var _tmp_dirs: Array[String] = []


func after_each() -> void:
	for dir in _tmp_dirs:
		_remove_recursive(dir)
	_tmp_dirs.clear()
	SimTestUtil.remove_tmp_root_if_empty()
	EconomyTestUtil.cleanup()


# --- helpers ---------------------------------------------------------------------------------------------------

func _copy_fixture() -> String:
	var dst := SimTestUtil.tmp_path("pl_test_tree_%d" % _tmp_dirs.size())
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


## Errors of the fixture copy after `mutate` changed file `rel`.
func _load_mutated(rel: String, mutate: Callable) -> PackedStringArray:
	var dir := _copy_fixture()
	var d := _read(dir, rel)
	mutate.call(d)
	_write(dir, rel, d)
	return DataDB.new().load_dir(dir)


## Errors of the fixture copy after every file of `mutations` (rel -> Callable) was changed.
func _load_mutated_many(mutations: Dictionary) -> PackedStringArray:
	var dir := _copy_fixture()
	for rel: String in mutations:
		var d := _read(dir, rel)
		(mutations[rel] as Callable).call(d)
		_write(dir, rel, d)
	return DataDB.new().load_dir(dir)


## Errors after mutating the tree tank file.
func _tree(mutate: Callable) -> PackedStringArray:
	return _load_mutated(TREE, mutate)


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


func _assert_clean(errors: PackedStringArray, why: String = "") -> void:
	assert_eq(errors, PackedStringArray(), why)


func _step(d: Dictionary, i: int) -> Dictionary:
	return d["hulls"][i]


func _gun_line(d: Dictionary, config: int = 0) -> Array:
	return d["configurations"][config]["guns"]


# --- valid data ------------------------------------------------------------------------------------------------

func test_the_full_tree_fixture_loads_clean() -> void:
	var db := DataDB.new()
	_assert_clean(db.load_dir(FIXTURE))
	var t := db.tank("test_tree")
	assert_eq((t["hulls"] as Array).size(), 3)
	assert_eq(t["hulls"][0]["id"], "early")
	assert_false((t["hulls"][0] as Dictionary).has("xp"), "step 1 costs nothing")
	assert_eq(t["hulls"][2]["fee"], 260.0)
	assert_eq(t["reload_mult"], 1.1)
	assert_eq(t["configurations"][1]["slot"], "upgrade")
	assert_eq(t["configurations"][0]["guns"][0]["ammo"][0]["id"], "ap_tungsten")
	assert_eq(t["configurations"][0]["guns"][1]["slot"], "option")
	var g := db.gun("test_gun_a")
	assert_eq(g["ammo"]["ap_tungsten"]["kind"], "ap", "two rounds of one kind")
	assert_eq(g["ammo"]["ap"]["name"], "AP shot")


func test_live_data_loads_clean() -> void:
	# live data on purpose: the new keys are all optional, so the shipped files must validate unchanged
	_assert_clean(DataDB.new().load_dir("res://data"))


func test_the_tag_list_and_the_tag_enum_agree() -> void:
	for tag in DataDB.PROVENANCE_TAGS:
		_assert_clean(_tree(func(d: Dictionary) -> void: _step(d, 1)["tag"] = tag), "tag %s" % tag)
	assert_eq(DataDB.PROVENANCE_TAGS.size(), 4)


func test_hulls_are_allowed_on_a_tank_without_configurations() -> void:
	_assert_clean(_load_mutated(SHERMAN, func(d: Dictionary) -> void:
		d["hulls"] = [{"id": "a", "name": "A", "tag": "real"}, {"id": "b", "name": "B", "tag": "invented", "xp": 10, "fee": 0}]))


func test_a_tank_without_hulls_may_carry_costs_and_skip_them() -> void:
	_assert_clean(_load_mutated(PZ, func(d: Dictionary) -> void:
		var line: Array = d["upgrades"]["guns"]
		line[1]["xp"] = 50
		line[1]["fee"] = 300
		line[1]["slot"] = "upgrade"
		line[1]["tag"] = "real"
		line[0]["slot"] = "stock"), "a non-tree tank may use the keys (checked) but is not forced to")


func test_legacy_upgrades_guns_entries_are_checked_too() -> void:
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["upgrades"]["guns"][1]["xp"] = 50)
	_assert_error(errors, [PZ + ": upgrades.guns[1].fee", "xp and fee come together"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void:
		d["hulls"] = [{"id": "a", "name": "A", "tag": "real"}, {"id": "b", "name": "B", "tag": "real", "xp": 1, "fee": 0}])
	_assert_error(errors, [PZ + ": upgrades.guns[1]", "needs xp and fee"])


# --- hull steps ------------------------------------------------------------------------------------------------

func test_hulls_must_be_an_array() -> void:
	_assert_error(_tree(func(d: Dictionary) -> void: d["hulls"] = "early"), [TREE + ": hulls: expected an array"])


func test_hulls_need_two_to_three_steps() -> void:
	_assert_error(_tree(func(d: Dictionary) -> void: d["hulls"] = [_step(d, 0)]), [TREE + ": hulls: needs 2 to 3 steps", "got 1"])
	_assert_error(_tree(func(d: Dictionary) -> void: d["hulls"] = []), [TREE + ": hulls: needs 2 to 3 steps", "got 0"])
	_assert_error(_tree(func(d: Dictionary) -> void:
		var extra: Dictionary = _step(d, 2).duplicate(true)
		extra["id"] = "later"
		d["hulls"].append(extra)), [TREE + ": hulls: needs 2 to 3 steps", "got 4"])


func test_a_hull_step_must_be_an_object() -> void:
	_assert_error(_tree(func(d: Dictionary) -> void: d["hulls"][1] = "applique"), [TREE + ": hulls[1]: expected an object"])


func test_a_hull_step_needs_an_id_that_is_unique_snake_case() -> void:
	_assert_error(_tree(func(d: Dictionary) -> void: _step(d, 1).erase("id")), [TREE + ": hulls[1].id: missing required key"])
	_assert_error(_tree(func(d: Dictionary) -> void: _step(d, 2)["id"] = "early"), [TREE + ": hulls[2].id: duplicate hull step id 'early'"])
	_assert_error(_tree(func(d: Dictionary) -> void: _step(d, 1)["id"] = "Late Hull"), [TREE + ": hulls[1].id: must be a lowercase snake case id"])


func test_a_hull_step_needs_a_name_and_a_known_tag() -> void:
	_assert_error(_tree(func(d: Dictionary) -> void: _step(d, 0).erase("name")), [TREE + ": hulls[0].name: missing required key"])
	_assert_error(_tree(func(d: Dictionary) -> void: _step(d, 0).erase("tag")), [TREE + ": hulls[0].tag: missing required key"])
	_assert_error(_tree(func(d: Dictionary) -> void: _step(d, 1)["tag"] = "legendary"), [TREE + ": hulls[1].tag: 'legendary' is not one of real, prototype, field_mod, invented"])


func test_a_hull_step_refuses_unknown_keys() -> void:
	_assert_error(_tree(func(d: Dictionary) -> void: _step(d, 1)["paint"] = "red"), [TREE + ": hulls[1].paint: unknown hull step key"])
	_assert_clean(_tree(func(d: Dictionary) -> void:
		_step(d, 1)["refs"] = ["x"]
		_step(d, 1)["source"] = "estimated"
		_step(d, 1)["estimated"] = ["hp"]
		_step(d, 1)["historical"] = {"front_mm": 51}), "the free keys are allowed")


func test_the_first_hull_step_costs_nothing() -> void:
	_assert_error(_tree(func(d: Dictionary) -> void: _step(d, 0)["xp"] = 10), [TREE + ": hulls[0].xp", "the first hull step is fitted on purchase and costs nothing"])
	_assert_error(_tree(func(d: Dictionary) -> void: _step(d, 0)["fee"] = 0), [TREE + ": hulls[0].fee", "the first hull step is fitted on purchase and costs nothing"])


func test_later_hull_steps_need_xp_and_fee() -> void:
	_assert_error(_tree(func(d: Dictionary) -> void: _step(d, 1).erase("xp")), [TREE + ": hulls[1].xp: missing required key"])
	_assert_error(_tree(func(d: Dictionary) -> void: _step(d, 2).erase("fee")), [TREE + ": hulls[2].fee: missing required key"])
	_assert_error(_tree(func(d: Dictionary) -> void: _step(d, 1)["xp"] = 0), [TREE + ": hulls[1].xp: must be >= 1"])
	_assert_clean(_tree(func(d: Dictionary) -> void: _step(d, 1)["fee"] = 0), "a free fee is fine")


func test_a_hull_step_armour_is_a_full_block_without_unknown_keys() -> void:
	_assert_error(_tree(func(d: Dictionary) -> void: _step(d, 1)["armour"].erase("side")), [TREE + ": hulls[1].armour.side: missing required key"])
	_assert_error(_tree(func(d: Dictionary) -> void: _step(d, 1)["armour"]["hull"] = {"front": 1}), [TREE + ": hulls[1].armour.hull: unknown key"])
	_assert_error(_tree(func(d: Dictionary) -> void: _step(d, 2)["armour"]["front"]["mm"] = 0), [TREE + ": hulls[2].armour.front.mm: must be > 0"])


func test_a_hull_step_hp_mobility_shape_and_model_are_checked() -> void:
	_assert_error(_tree(func(d: Dictionary) -> void: _step(d, 1)["hp"] = 0), [TREE + ": hulls[1].hp: must be >= 1"])
	_assert_error(_tree(func(d: Dictionary) -> void: _step(d, 1)["mobility"]["max_fwd_mps"] = 9), [TREE + ": hulls[1].mobility.max_fwd_mps: unknown key"])
	_assert_error(_tree(func(d: Dictionary) -> void: _step(d, 1)["mobility"]["speed_mult"] = 0), [TREE + ": hulls[1].mobility.speed_mult: must be > 0"])
	_assert_error(_tree(func(d: Dictionary) -> void: _step(d, 1)["shape"]["hull"]["girth_m"] = 1), [TREE + ": hulls[1].shape.hull.girth_m: unknown key"])
	_assert_error(_tree(func(d: Dictionary) -> void: _step(d, 1)["shape"]["hull"]["width_m"] = -1), [TREE + ": hulls[1].shape.hull.width_m: must be > 0"])
	_assert_error(_tree(func(d: Dictionary) -> void: _step(d, 2)["shape"]["muzzle"]["x"] = 1), [TREE + ": hulls[2].shape.muzzle.x: unknown key"])
	_assert_error(_tree(func(d: Dictionary) -> void: _step(d, 2)["model"]["wheels"] = "x"), [TREE + ": hulls[2].model.wheels: unknown model part"])
	_assert_error(_tree(func(d: Dictionary) -> void: _step(d, 1)["model_parts"] = [1]), [TREE + ": hulls[1].model_parts: expected an array of strings"])


func test_reload_mult_must_be_positive() -> void:
	_assert_error(_tree(func(d: Dictionary) -> void: d["reload_mult"] = 0), [TREE + ": reload_mult: must be > 0"])
	_assert_error(_tree(func(d: Dictionary) -> void: d["reload_mult"] = -1.1), [TREE + ": reload_mult: must be > 0"])
	_assert_error(_tree(func(d: Dictionary) -> void: d["configurations"][1]["reload_mult"] = 0), [TREE + ": configurations[1].reload_mult: must be > 0"])
	_assert_clean(_tree(func(d: Dictionary) -> void: d["configurations"][1]["reload_mult"] = 0.9))


func test_a_tree_tank_configuration_has_no_stats_of_its_own() -> void:
	var own := {
		"armour": {"front": {"mm": 1, "slope_deg": 0}, "side": {"mm": 1, "slope_deg": 0}, "rear": {"mm": 1, "slope_deg": 0}, "roof_mm": 1},
		"hp": 400, "armour_add": {"front": 10}, "mobility": {"speed_mult": 0.9}}
	for key: String in own:
		var errors := _tree(func(d: Dictionary) -> void: d["configurations"][1][key] = own[key])
		_assert_error(errors, [TREE + ": configurations[1]." + key, "not allowed in a tree tank"])
	# a tank without hulls keeps them (test_family: armour_add, mobility on heavy_turret) and loads clean
	_assert_clean(DataDB.new().load_dir(FIXTURE))


# --- unlock costs on gun-line entries and configurations -------------------------------------------------------

func test_a_gun_entry_with_xp_needs_a_fee_and_back() -> void:
	_assert_error(_tree(func(d: Dictionary) -> void: _gun_line(d)[1].erase("fee")), [TREE + ": configurations[0].guns[1].fee", "xp and fee come together"])
	_assert_error(_tree(func(d: Dictionary) -> void: _gun_line(d)[1].erase("xp")), [TREE + ": configurations[0].guns[1].xp", "xp and fee come together"])


func test_a_stock_gun_entry_has_no_cost() -> void:
	_assert_error(_tree(func(d: Dictionary) -> void: _gun_line(d)[0]["xp"] = 5), [TREE + ": configurations[0].guns[0].xp", "the stock entry is fitted on purchase"])
	_assert_error(_tree(func(d: Dictionary) -> void: _gun_line(d)[0]["fee"] = 5), [TREE + ": configurations[0].guns[0].fee", "the stock entry is fitted on purchase"])


func test_gun_entry_slots() -> void:
	_assert_error(_tree(func(d: Dictionary) -> void: _gun_line(d)[0]["slot"] = "upgrade"), [TREE + ": configurations[0].guns[0].slot", "the stock entry's slot is 'stock'"])
	_assert_error(_tree(func(d: Dictionary) -> void: _gun_line(d)[1]["slot"] = "stock"), [TREE + ": configurations[0].guns[1].slot", "'stock' is the slot of the stock entry only"])
	_assert_error(_tree(func(d: Dictionary) -> void: _gun_line(d)[1]["slot"] = "bonus"), [TREE + ": configurations[0].guns[1].slot: 'bonus' is not one of stock, upgrade, option"])
	_assert_clean(_tree(func(d: Dictionary) -> void:
		_gun_line(d)[1]["slot"] = "upgrade"
		d["configurations"][1]["slot"] = "option"))
	_assert_clean(_tree(func(d: Dictionary) -> void: _gun_line(d)[1].erase("slot")), "slot is optional")


func test_a_gun_entry_tag_is_checked() -> void:
	_assert_error(_tree(func(d: Dictionary) -> void: _gun_line(d)[1]["tag"] = "legend"), [TREE + ": configurations[0].guns[1].tag", "is not one of real, prototype"])


func test_a_tree_tank_non_stock_gun_entry_needs_a_cost() -> void:
	_assert_error(_tree(func(d: Dictionary) -> void:
		_gun_line(d)[1].erase("xp")
		_gun_line(d)[1].erase("fee")), [TREE + ": configurations[0].guns[1]: needs xp and fee", "tree tank"])
	_assert_clean(_load_mutated(SHERMAN, func(d: Dictionary) -> void:
		d["upgrades"] = {"guns": [{"gun": "test_gun_b", "price": 0, "stock": true}, {"gun": "test_gun_a", "price": 90}]}),
		"without hulls a plain entry is fine")


func test_a_tree_tank_non_stock_configuration_needs_a_cost() -> void:
	_assert_error(_tree(func(d: Dictionary) -> void:
		d["configurations"][1].erase("xp")
		d["configurations"][1].erase("fee")), [TREE + ": configurations[1]: needs xp and fee", "tree tank"])


func test_configuration_cost_keys() -> void:
	_assert_error(_tree(func(d: Dictionary) -> void: d["configurations"][1].erase("fee")), [TREE + ": configurations[1].fee", "xp and fee come together"])
	_assert_error(_tree(func(d: Dictionary) -> void: d["configurations"][1].erase("xp")), [TREE + ": configurations[1].xp", "xp and fee come together"])
	_assert_error(_tree(func(d: Dictionary) -> void: d["configurations"][0]["xp"] = 10), [TREE + ": configurations[0].xp", "the stock entry is fitted on purchase"])
	_assert_error(_tree(func(d: Dictionary) -> void: d["configurations"][0]["slot"] = "option"), [TREE + ": configurations[0].slot", "the stock entry's slot is 'stock'"])
	_assert_error(_tree(func(d: Dictionary) -> void: d["configurations"][1]["slot"] = "stock"), [TREE + ": configurations[1].slot", "'stock' is the slot of the stock entry only"])
	_assert_error(_tree(func(d: Dictionary) -> void: d["configurations"][1]["slot"] = "bonus"), [TREE + ": configurations[1].slot: 'bonus' is not one of"])
	_assert_error(_tree(func(d: Dictionary) -> void: d["configurations"][1]["xp"] = 0), [TREE + ": configurations[1].xp: must be >= 1"])
	_assert_error(_tree(func(d: Dictionary) -> void: d["configurations"][1]["fee"] = -1), [TREE + ": configurations[1].fee: must be >= 0"])
	_assert_error(_tree(func(d: Dictionary) -> void: d["configurations"][1]["tag"] = "legend"), [TREE + ": configurations[1].tag: 'legend' is not one of"])
	_assert_clean(_tree(func(d: Dictionary) -> void: d["configurations"][1]["slot"] = "option"))


func test_requires_loops_are_still_reported_with_the_new_keys() -> void:
	var errors := _tree(func(d: Dictionary) -> void:
		var line := _gun_line(d)
		line.append({"gun": "test_gun_heat", "price": 100, "xp": 10, "fee": 10, "slot": "option", "requires": "test_gun_b"})
		line[1]["requires"] = "test_gun_heat")
	_assert_error(errors, [TREE + ": configurations[0].guns[", "requires loop: test_gun_b -> test_gun_heat -> test_gun_b"])


# --- the ammo list of a gun-line entry -------------------------------------------------------------------------

func test_an_ammo_list_entry_needs_id_xp_and_fee() -> void:
	_assert_error(_tree(func(d: Dictionary) -> void: _gun_line(d)[0]["ammo"][0].erase("id")), [TREE + ": configurations[0].guns[0].ammo[0].id: missing required key"])
	_assert_error(_tree(func(d: Dictionary) -> void: _gun_line(d)[0]["ammo"][0].erase("xp")), [TREE + ": configurations[0].guns[0].ammo[0].xp: missing required key"])
	_assert_error(_tree(func(d: Dictionary) -> void: _gun_line(d)[0]["ammo"][0].erase("fee")), [TREE + ": configurations[0].guns[0].ammo[0].fee: missing required key"])
	_assert_error(_tree(func(d: Dictionary) -> void: _gun_line(d)[0]["ammo"][0]["xp"] = 0), [TREE + ": configurations[0].guns[0].ammo[0].xp: must be >= 1"])
	_assert_error(_tree(func(d: Dictionary) -> void: _gun_line(d)[0]["ammo"][0]["fee"] = -5), [TREE + ": configurations[0].guns[0].ammo[0].fee: must be >= 0"])


func test_an_ammo_list_entry_refuses_unknown_keys_and_other_types() -> void:
	_assert_error(_tree(func(d: Dictionary) -> void: _gun_line(d)[0]["ammo"][0]["price"] = 5), [TREE + ": configurations[0].guns[0].ammo[0].price: unknown key"])
	_assert_error(_tree(func(d: Dictionary) -> void: _gun_line(d)[0]["ammo"][0] = "ap_tungsten"), [TREE + ": configurations[0].guns[0].ammo[0]: expected an object"])
	_assert_error(_tree(func(d: Dictionary) -> void: _gun_line(d)[0]["ammo"] = {"ap_tungsten": 1}), [TREE + ": configurations[0].guns[0].ammo: expected an array"])


func test_an_ammo_round_must_belong_to_the_gun() -> void:
	var errors := _tree(func(d: Dictionary) -> void: _gun_line(d)[0]["ammo"][0]["id"] = "apds")
	_assert_error(errors, [TREE + ": configurations[0].guns[0].ammo[0].id", "'apds' is not a round of gun 'test_gun_a'", "rounds: ap, ap_tungsten, he"])


func test_an_ammo_round_is_never_the_default_round() -> void:
	_assert_error(_tree(func(d: Dictionary) -> void: _gun_line(d)[0]["ammo"][0]["id"] = "ap"),
		[TREE + ": configurations[0].guns[0].ammo[0].id", "'ap' is the default round of gun 'test_gun_a'"])
	# the default round is the gun's `default_ammo`: here the HEAT gun's `heat`
	_assert_error(_tree(func(d: Dictionary) -> void: d["configurations"][1]["guns"][0]["ammo"] = [{"id": "heat", "xp": 1, "fee": 0}]),
		[TREE + ": configurations[1].guns[0].ammo[0].id", "'heat' is the default round of gun 'test_gun_heat'"])
	_assert_clean(_tree(func(d: Dictionary) -> void: d["configurations"][1]["guns"][0]["ammo"] = [{"id": "he", "xp": 1, "fee": 0}]), "its he is a legal extra round")


func test_an_ammo_round_is_listed_once() -> void:
	_assert_error(_tree(func(d: Dictionary) -> void: _gun_line(d)[0]["ammo"].append({"id": "ap_tungsten", "xp": 5, "fee": 5})),
		[TREE + ": configurations[0].guns[0].ammo[1].id", "duplicate round 'ap_tungsten'"])


func test_the_ammo_list_works_on_legacy_upgrades_guns() -> void:
	_assert_clean(_load_mutated(PZ, func(d: Dictionary) -> void: d["upgrades"]["guns"][0]["ammo"] = [{"id": "ap_tungsten", "xp": 5, "fee": 5}]), "a real round of the stock gun")
	var errors := _load_mutated(PZ, func(d: Dictionary) -> void: d["upgrades"]["guns"][0]["ammo"] = [{"id": "nope", "xp": 5, "fee": 5}])
	_assert_error(errors, [PZ + ": upgrades.guns[0].ammo[0].id", "'nope' is not a round of gun 'test_gun_a'"])


# --- rounds in a gun file ---------------------------------------------------------------------------------------

func test_two_rounds_of_one_kind_are_valid() -> void:
	_assert_clean(_load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"]["ap_sabot"] = {"kind": "ap", "pen_mm": 150, "damage_mult": 0.7, "name": "Sabot", "tag": "invented"}))


func test_apcr_without_a_kind_is_an_ap_round() -> void:
	_assert_clean(_load_mutated(GUN_A, func(d: Dictionary) -> void: d["ammo"]["apcr"] = {"pen_mm": 150, "damage_mult": 1.0}))


func test_a_round_id_that_is_not_a_kind_needs_a_kind() -> void:
	_assert_error(_load_mutated(GUN_A, func(d: Dictionary) -> void: d["ammo"]["ap_tungsten"].erase("kind")),
		[GUN_A + ": ammo.ap_tungsten.kind: required for a round id that is not ap / he / heat / apcr"])


func test_a_round_kind_must_be_ap_he_or_heat() -> void:
	_assert_error(_load_mutated(GUN_A, func(d: Dictionary) -> void: d["ammo"]["ap_tungsten"]["kind"] = "smoke"),
		[GUN_A + ": ammo.ap_tungsten.kind: 'smoke' is not one of ap, he, heat"])


func test_a_kind_name_id_cannot_have_another_kind() -> void:
	_assert_error(_load_mutated(GUN_A, func(d: Dictionary) -> void: d["ammo"]["he"]["kind"] = "ap"),
		[GUN_A + ": ammo.he.kind: 'he' is a kind name", "cannot have kind 'ap'"])
	_assert_clean(_load_mutated(GUN_A, func(d: Dictionary) -> void: d["ammo"]["he"]["kind"] = "he"), "the same kind is fine")


func test_round_ids_are_snake_case() -> void:
	_assert_error(_load_mutated(GUN_A, func(d: Dictionary) -> void: d["ammo"]["Ap Tungsten"] = {"kind": "ap", "pen_mm": 1, "damage_mult": 1.0}),
		[GUN_A + ": ammo.Ap Tungsten: round ids are lowercase snake case"])


func test_round_keys_are_checked() -> void:
	_assert_error(_load_mutated(GUN_A, func(d: Dictionary) -> void: d["ammo"]["ap_tungsten"].erase("pen_mm")), [GUN_A + ": ammo.ap_tungsten.pen_mm: missing required key"])
	_assert_error(_load_mutated(GUN_A, func(d: Dictionary) -> void: d["ammo"]["ap_tungsten"].erase("damage_mult")), [GUN_A + ": ammo.ap_tungsten.damage_mult: missing required key"])
	_assert_error(_load_mutated(GUN_A, func(d: Dictionary) -> void: d["ammo"]["ap_tungsten"]["damage_mult"] = 0), [GUN_A + ": ammo.ap_tungsten.damage_mult: must be > 0"])
	_assert_error(_load_mutated(GUN_A, func(d: Dictionary) -> void: d["ammo"]["ap_tungsten"]["tag"] = "legend"), [GUN_A + ": ammo.ap_tungsten.tag: 'legend' is not one of"])
	_assert_error(_load_mutated(GUN_A, func(d: Dictionary) -> void: d["ammo"]["ap_tungsten"]["name"] = ""), [GUN_A + ": ammo.ap_tungsten.name: expected a non-empty string"])
	_assert_error(_load_mutated(GUN_A, func(d: Dictionary) -> void: d["ammo"]["ap_tungsten"]["splash_radius_m"] = 2), [GUN_A + ": ammo.ap_tungsten.splash_radius_m: only a round of kind he splashes"])
	_assert_error(_load_mutated(GUN_A, func(d: Dictionary) -> void: d["ammo"]["ap_tungsten"]["paint"] = 1), [GUN_A + ": ammo.ap_tungsten.paint: unknown round key"])
	_assert_error(_load_mutated(GUN_A, func(d: Dictionary) -> void: d["ammo"]["ap_tungsten"]["pen_mm_table_ref"] = {"5": 20}), [GUN_A + ": ammo.ap_tungsten.pen_mm_table_ref: first key must be \"0\""])
	_assert_error(_load_mutated(GUN_A, func(d: Dictionary) -> void: d["ammo"]["ap"] = 5), [GUN_A + ": ammo.ap: expected an object"])
	_assert_error(_load_mutated(GUN_A, func(d: Dictionary) -> void: d["ammo"] = [1]), [GUN_A + ": ammo: expected an object"])


func test_an_he_round_without_pen_mm_is_legal_but_cannot_be_the_only_or_default_round() -> void:
	_assert_clean(_load_mutated(GUN_A, func(d: Dictionary) -> void: d["ammo"]["he"].erase("pen_mm")), "ap is firable")
	_assert_error(_load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"]["he"].erase("pen_mm")
		d["default_ammo"] = "he"), [GUN_A + ": default_ammo: 'he' needs pen_mm to be fired"])


func test_default_ammo_is_the_id_of_a_round() -> void:
	_assert_error(_load_mutated(GUN_A, func(d: Dictionary) -> void: d["default_ammo"] = "apds"),
		[GUN_A + ": default_ammo: 'apds' is not a round of this gun", "ammo has: ap, ap_tungsten, he"])
	_assert_clean(_load_mutated_many({
		GUN_A: func(d: Dictionary) -> void: d["default_ammo"] = "ap_tungsten",
		TREE: func(d: Dictionary) -> void: _gun_line(d)[0]["ammo"][0]["id"] = "ap"}), "a custom round may be the default")
	_assert_error(_load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"]["ap_tungsten"]["kind"] = "smoke"
		d["default_ammo"] = "ap_tungsten"), [GUN_A + ": ammo.ap_tungsten.kind: 'smoke' is not one of"])


func test_a_gun_whose_default_is_a_custom_round_may_have_no_ap() -> void:
	_assert_clean(_load_mutated_many({
		GUN_A: func(d: Dictionary) -> void:
			d["ammo"].erase("ap")
			d["default_ammo"] = "ap_tungsten",
		TREE: func(d: Dictionary) -> void: _gun_line(d)[0].erase("ammo")}))
	_assert_error(_load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"].erase("ap")), [GUN_A + ": default_ammo: required when the gun has no ap ammo"])


func test_the_default_round_is_what_an_ammo_list_may_not_name() -> void:
	# default_ammo = ap_tungsten makes `ap` the legal unlock and the tungsten round the forbidden one
	var errors := _load_mutated(GUN_A, func(d: Dictionary) -> void: d["default_ammo"] = "ap_tungsten")
	_assert_error(errors, [TREE + ": configurations[0].guns[0].ammo[0].id", "'ap_tungsten' is the default round"])


# --- economy ---------------------------------------------------------------------------------------------------

func _economy(mutate: Callable) -> PackedStringArray:
	return EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void: mutate.call(files["economy.json"]))["errors"]


func test_tier_unlock_min_is_retired() -> void:
	_assert_clean(_economy(func(e: Dictionary) -> void: pass))
	var msg := "economy.json: tier_unlock_min: retired (tier timers were removed by the progression overhaul, ADR 0050)"
	_assert_error(_economy(func(e: Dictionary) -> void: e["tier_unlock_min"] = [0, 0, 0, 0, 0, 0]), [msg])
	_assert_error(_economy(func(e: Dictionary) -> void: e["tier_unlock_min"] = [0, 5]), [msg])


func test_tank_sell_frac_and_free_tank_price() -> void:
	_assert_clean(_economy(func(e: Dictionary) -> void:
		e["tank_sell_frac"] = 0.6
		e["free_tank_price"] = 600))
	_assert_clean(_economy(func(e: Dictionary) -> void:
		e["tank_sell_frac"] = 0
		e["free_tank_price"] = 0))
	_assert_error(_economy(func(e: Dictionary) -> void: e["tank_sell_frac"] = 1.5), ["economy.json: tank_sell_frac: must be between 0 and 1, got 1.5"])
	_assert_error(_economy(func(e: Dictionary) -> void: e["tank_sell_frac"] = "most"), ["economy.json: tank_sell_frac: expected a number"])
	_assert_error(_economy(func(e: Dictionary) -> void: e["free_tank_price"] = -1), ["economy.json: free_tank_price: must be >= 0"])
	_assert_error(_economy(func(e: Dictionary) -> void: e["free_tank_price"] = 12.5), ["economy.json: free_tank_price: expected a whole number"])


# --- bot shop --------------------------------------------------------------------------------------------------

func _shop(mutate: Callable) -> PackedStringArray:
	return EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void: mutate.call(files["ai/builds.json"]["shop"]))["errors"]


func test_bot_upgrade_kinds_hull_gun_and_ammo_are_valid_and_repeat() -> void:
	_assert_clean(_shop(func(s: Dictionary) -> void: s["upgrades"]["medium"] = ["hull", "gun", "ammo", "hull", "ammo"]))


func test_the_retired_bot_upgrade_kinds_are_errors() -> void:
	for kind: String in ["engine", "kit_front", "kit_side"]:
		var errors := _shop(func(s: Dictionary) -> void: s["upgrades"]["medium"] = ["hull", kind])
		_assert_error(errors, ["ai/builds.json: shop.upgrades.medium[1]: retired plan kind '%s' (kits and engines were removed by the progression overhaul, ADR 0050; their contents are hull steps)" % kind])
		assert_eq(errors.size(), 1, "one error: " + str(errors))
	# in `fallback_roles` the words are not upgrade kinds at all: the plain unknown-role error
	_assert_error(_shop(func(s: Dictionary) -> void: s["fallback_roles"]["medium"] = ["engine"]), ["shop.fallback_roles.medium[0]: unknown role"])


func test_a_bot_upgrade_kind_must_be_known() -> void:
	_assert_error(_shop(func(s: Dictionary) -> void: s["upgrades"]["medium"] = ["hull", "armour"]),
		["ai/builds.json: shop.upgrades.medium[1]: unknown upgrade kind", "hull, gun, ammo"])


func test_a_plan_step_may_pin_a_gun_of_its_line() -> void:
	_assert_clean(_shop(func(s: Dictionary) -> void: s["plans"]["allies"]["medium"][2] = {"family": "m4_75", "config": "gun_76", "gun": "m1a1_76"}))
	_assert_clean(_shop(func(s: Dictionary) -> void: s["plans"]["allies"]["medium"][1] = {"family": "m4_75", "gun": "m3_75"}), "no config: the stock configuration's line")


func test_a_plan_step_gun_must_be_on_the_line() -> void:
	_assert_error(_shop(func(s: Dictionary) -> void: s["plans"]["allies"]["medium"][2] = {"family": "m4_75", "config": "gun_76", "gun": "m3_75"}),
		["shop.plans.allies.medium[2].gun: 'm3_75' is not on the gun line of m4_75 'gun_76'", "m1a1_76"])
	_assert_error(_shop(func(s: Dictionary) -> void: s["plans"]["allies"]["medium"][1] = {"family": "m4_75", "gun": "m1a1_76"}),
		["shop.plans.allies.medium[1].gun: 'm1a1_76' is not on the gun line of m4_75 'gun_75'"])
	_assert_error(_shop(func(s: Dictionary) -> void: s["plans"]["allies"]["medium"][1] = {"family": "m4_75", "gun": 5}),
		["shop.plans.allies.medium[1].gun: expected a gun id"])


func test_a_plan_step_refuses_other_keys() -> void:
	_assert_error(_shop(func(s: Dictionary) -> void: s["plans"]["allies"]["medium"][1] = {"family": "m4_75", "ammo": "ap"}),
		["shop.plans.allies.medium[1].ammo: unknown key (family, config, gun)"])


# --- review round: crash guard, step 1, one upgrade slot, firable unlocks, reserved id --------------------------

func test_a_round_that_is_not_an_object_is_an_error_not_a_crash() -> void:
	_assert_error(_load_mutated(GUN_A, func(d: Dictionary) -> void: d["ammo"]["he"] = 5), [GUN_A + ": ammo.he: expected an object"])
	var errors := _load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"]["he"] = 5
		d["default_ammo"] = "he")
	_assert_error(errors, [GUN_A + ": ammo.he: expected an object"])
	_assert_error(errors, [GUN_A + ": default_ammo", "not an object"])
	errors = _load_mutated(GUN_A, func(d: Dictionary) -> void:
		d["ammo"] = {"he": 5})
	_assert_error(errors, [GUN_A + ": ammo: needs at least one of ap / heat / he"])


func test_the_first_hull_step_has_no_armour_hp_or_mobility_of_its_own() -> void:
	for key in ["armour", "hp", "mobility"]:
		var errors := _tree(func(d: Dictionary) -> void: _step(d, 0)[key] = _step(d, 1)[key])
		_assert_error(errors, [TREE + ": hulls[0]." + key, "the first hull step is the family's own armour / hp / mobility"])
	_assert_clean(_tree(func(d: Dictionary) -> void:
		_step(d, 0)["shape"] = {"hull": {"width_m": 2.9}}
		_step(d, 0)["model"] = {"hull": "early"}
		_step(d, 0)["model_parts"] = ["hull"]), "shape, model and model_parts stay allowed on step 1")


func test_a_tank_has_at_most_one_upgrade_slot() -> void:
	# the fixture's configuration gun_heat is the one: a gun entry or a second configuration may not be another
	var errors := _tree(func(d: Dictionary) -> void: _gun_line(d)[1]["slot"] = "upgrade")
	_assert_error(errors, [TREE + ": configurations[1].slot", "at most one 'upgrade' slot", "configurations[0].guns[1].slot"])
	errors = _tree(func(d: Dictionary) -> void:
		_gun_line(d)[1]["slot"] = "upgrade"
		d["configurations"][1]["slot"] = "option")
	_assert_clean(errors, "one upgrade slot is fine, wherever it is")
	errors = _tree(func(d: Dictionary) -> void:
		d["configurations"][1]["slot"] = "option"
		_gun_line(d)[1]["slot"] = "upgrade"
		d["configurations"][1]["guns"].append({"gun": "test_gun_b", "price": 10, "xp": 1, "fee": 1, "slot": "upgrade"}))
	_assert_error(errors, [TREE + ": configurations[1].guns[1].slot", "at most one 'upgrade' slot", "configurations[0].guns[1].slot"])
	errors = _load_mutated(PZ, func(d: Dictionary) -> void:
		d["upgrades"]["guns"][1]["slot"] = "upgrade"
		d["upgrades"]["guns"][2]["slot"] = "upgrade")
	_assert_error(errors, [PZ + ": upgrades.guns[2].slot", "at most one 'upgrade' slot", "upgrades.guns[1].slot"])


func test_an_ammo_unlock_must_name_a_firable_round() -> void:
	var errors := _load_mutated_many({
		GUN_A: func(d: Dictionary) -> void: d["ammo"]["he"].erase("pen_mm"),
		TREE: func(d: Dictionary) -> void: _gun_line(d)[0]["ammo"].append({"id": "he", "xp": 5, "fee": 5})})
	_assert_error(errors, [TREE + ": configurations[0].guns[0].ammo[1].id", "round 'he' of gun 'test_gun_a' cannot be fired"])
	errors = _load_mutated(GUN_A, func(d: Dictionary) -> void: d["ammo"]["ap_tungsten"].erase("kind"))
	_assert_error(errors, [TREE + ": configurations[0].guns[0].ammo[0].id", "cannot be fired"])
	_assert_clean(_tree(func(d: Dictionary) -> void: _gun_line(d)[0]["ammo"].append({"id": "he", "xp": 5, "fee": 5})), "an he with pen_mm is firable")


func test_the_round_id_smoke_is_reserved() -> void:
	_assert_error(_load_mutated(GUN_A, func(d: Dictionary) -> void: d["ammo"]["smoke"] = {"kind": "he", "pen_mm": 10, "damage_mult": 1.0}),
		[GUN_A + ": ammo.smoke: round id 'smoke' is reserved"])


# --- loadouts of the view files (the validator hands the guns to the loadout check) -----------------------------------

## Errors of the fixture with a `view/duel.json` whose `default_loadouts` is [param loadouts] (the real duel file pointed at the fixture's map and tanks).
func _duel_loadouts(loadouts: Dictionary) -> PackedStringArray:
	var d := JSON.parse_string(FileAccess.get_file_as_string("res://data/view/duel.json")) as Dictionary
	d["default_map"] = "test_arena"
	d["default_player_tank"] = "test_pz"
	d["default_target_tank"] = "test_sherman"
	d["default_start"] = "headon"
	d["maps"] = [{"id": "test_arena", "label": "Test arena", "default_start": "headon"}]
	d["default_loadouts"] = loadouts
	var dir := _copy_fixture()
	_write(dir, "view/duel.json", d)
	return DataDB.new().load_dir(dir)


func test_a_default_loadout_may_name_the_default_round_or_a_listed_one_and_a_hull() -> void:
	_assert_clean(_duel_loadouts({"test_tree": {"ammo": "ap"}}), "the gun's default round (its file's default_ammo, here ap)")
	_assert_clean(_duel_loadouts({"test_tree": {"ammo": "ap_tungsten", "hull": "late"}}), "a round listed on the gun entry, a hull step")
	_assert_clean(_duel_loadouts({"test_tree": {"hull": "", "ammo": ""}}), "'' = the defaults")
	_assert_clean(_duel_loadouts({"test_tree": {"configuration": "gun_heat", "gun": "test_gun_heat", "ammo": "heat"}}), "the default round of another gun")


func test_a_default_loadout_with_an_unlisted_round_or_a_wrong_hull_is_an_error() -> void:
	_assert_error(_duel_loadouts({"test_tree": {"ammo": "he"}}), ["default_loadouts.test_tree", "ammo 'he' is not a round of gun 'test_gun_a'"])
	_assert_error(_duel_loadouts({"test_tree": {"ammo": "nope"}}), ["default_loadouts.test_tree", "ammo 'nope'"])
	_assert_error(_duel_loadouts({"test_tree": {"hull": "nope"}}), ["default_loadouts.test_tree", "hull 'nope' is not a hull step"])
	_assert_error(_duel_loadouts({"test_pz": {"hull": "early"}}), ["default_loadouts.test_pz", "the tank has no hull steps"])


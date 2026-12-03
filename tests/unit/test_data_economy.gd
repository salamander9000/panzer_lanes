extends GutTest
## Validator checks of `economy.json`, `items.json` and the map `team_size` (ADR 0036), on a small data dir copied to user:// and
## broken one key at a time; and the typed [EconomyRules] built from the real files.
##
## Data (progression overhaul 1.0): the validator rule tests and the exact-number checks run on the frozen snapshot
## (`EconomyTestUtil.SNAPSHOT`), so retuning `data/` never breaks them; the one test that the shipped files validate and build
## typed rules runs on the live `res://data` and asserts structure only.

var _dirs: Array[String] = []


func after_each() -> void:
	for d in _dirs:
		for sub in ["rules", "maps"]:
			var path := "%s/%s" % [d, sub]
			for f in DirAccess.get_files_at(path):
				DirAccess.remove_absolute("%s/%s" % [path, f])
			DirAccess.remove_absolute(path)
		for f in DirAccess.get_files_at(d):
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


func _check(mutate: Callable = Callable()) -> PackedStringArray:
	var dir := SimTestUtil.tmp_path("data_economy_%d" % _dirs.size())
	_dirs.append(dir)
	var files: Dictionary = {}
	for rel in ["rules/sim.json", "rules/armour.json", "economy.json", "items.json", "maps/lanes_01.json"]:
		files[rel] = _read(EconomyTestUtil.SNAPSHOT + "/" + rel)
	if mutate.is_valid():
		mutate.call(files)
	for rel: String in files:
		_write(dir, rel, files[rel])
	var db := DataDB.new()
	return db.load_dir(dir)


func _has(errors: PackedStringArray, fragment: String) -> bool:
	for e in errors:
		if e.contains(fragment):
			return true
	return false


func _econ(key: String, value: Variant) -> Callable:
	return func(files: Dictionary) -> void: (files["economy.json"] as Dictionary)[key] = value


func _item(id: String, key: String, value: Variant) -> Callable:
	return func(files: Dictionary) -> void: (files["items.json"]["items"][id] as Dictionary)[key] = value


# live data on purpose: the shipped files have to validate and build the typed rules; structure and relations only, no gold numbers
func test_the_real_files_validate_and_build_typed_rules() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir(EconomyTestUtil.LIVE), PackedStringArray())
	assert_true(db.has_economy())
	var r := EconomyRules.from_db(db, 30)
	assert_not_null(r)
	assert_true(r.start_gold >= 0)
	assert_true(r.shop_radius_m > 0.0)
	assert_true(r.assist_window_ticks > 0)
	assert_true(r.depot_tick_ticks > 0)
	assert_true(r.passive_add_every_ticks > 0)
	assert_true(r.slots > 0)
	assert_true(r.wave_gold["bunker"] > 0, "a structure pays")
	assert_true(r.wave_gold.has("hq"), "every unit kind has an entry")
	assert_false(r.item_ids.is_empty())
	for id in r.item_ids:
		assert_not_null(r.item(id), "item %s builds" % id)
	var small := int(r.caps_for(1)["max_team_size"])
	assert_true(small > 0)
	assert_true(int(r.caps_for(99)["max_team_size"]) >= small, "bigger than every table: the last one, never a smaller one")
	assert_true(int(db.map("lanes_01")["team_size"]) > 0)
	assert_true(int(db.map("front_01")["team_size"]) >= int(db.map("lanes_01")["team_size"]), "the big map holds at least as many tanks")
	for key in db.economy()["estimated"] as Array:
		assert_true(db.economy().has(key), "estimated names an existing key: %s" % key)


func test_the_frozen_snapshot_builds_the_typed_rules_with_their_numbers() -> void:
	assert_eq(_check(), PackedStringArray())
	var db := EconomyTestUtil.snapshot_db()
	assert_true(db.has_economy())
	var r := EconomyRules.from_db(db, 30)
	assert_eq(r.start_gold, 250)
	assert_eq(r.shop_radius_m, 40.0)
	assert_eq(r.wave_gold["bunker"], 150)
	assert_eq(r.assist_window_ticks, 450)
	assert_eq(r.depot_tick_ticks, 300)
	assert_eq(r.passive_add_every_ticks, 9000)
	assert_eq(r.slots, 4)
	assert_eq(r.item("repair_kit").duration_ticks, 150)
	assert_eq(r.item("repair_kit").cooldown_ticks, 450)
	assert_eq(r.item("binoculars").still_delay_ticks, 90)
	assert_eq(r.item_ids, ["binoculars", "repair_kit"] as Array[String])
	assert_eq(r.caps_for(5)["max_team_size"], 5)
	assert_eq(r.caps_for(6)["max_team_size"], 10)
	assert_eq(r.caps_for(10)["max_team_size"], 10)
	assert_eq(r.caps_for(99)["max_team_size"], 10, "bigger than every table: the last one")
	assert_eq(int(db.map("lanes_01")["team_size"]), 5)
	assert_eq(int(db.map("front_01")["team_size"]), 10)
	for key in ["start_gold", "shop_radius_m", "tier_unlock_min", "wave_share_radius_m", "wave_gold", "bounty_base", "bounty_worth_mult",
			"assist_window_s", "assist_share", "depot_income", "depot_tick_s", "passive", "caps", "free_below_tier"]:
		assert_true((db.economy()["estimated"] as Array).has(key), "%s is marked estimated" % key)


# retires with tier timers (progression overhaul 1)
func test_the_frozen_snapshot_builds_the_tier_unlock_ticks() -> void:
	var r := EconomyRules.from_db(EconomyTestUtil.snapshot_db(), 30)
	assert_eq(r.tier_unlock_ticks, [0, 5400, 12600, 21600, 28800, 36000] as Array[int])


func test_a_data_dir_without_the_files_is_fine_and_builds_no_rules() -> void:
	assert_eq(_check(func(files: Dictionary) -> void:
		files.erase("economy.json")
		files.erase("items.json")), PackedStringArray())
	var db := DataDB.new()
	db.load_dir("res://tests/fixtures/data_valid")
	assert_false(db.has_economy())
	assert_null(EconomyRules.from_db(db, 30))


func test_economy_values_are_checked() -> void:
	assert_true(_has(_check(_econ("start_gold", -5)), "start_gold"))
	assert_true(_has(_check(_econ("start_gold", 12.5)), "start_gold"))
	assert_true(_has(_check(_econ("shop_radius_m", 0)), "shop_radius_m"))
	assert_true(_has(_check(_econ("assist_share", 1.5)), "assist_share"))
	assert_true(_has(_check(_econ("bounty_worth_mult", -0.1)), "bounty_worth_mult"))
	assert_true(_has(_check(_econ("depot_tick_s", 0)), "depot_tick_s"))
	assert_true(_has(_check(_econ("passive", {"tick_s": 1, "base": 2, "add": 1, "add_every_s": 300})), "passive.max"))


# retires with tier timers (progression overhaul 1)
func test_the_unlock_list_must_cover_six_tiers_in_order_from_minute_zero() -> void:
	assert_true(_has(_check(_econ("tier_unlock_min", [0, 3, 7])), "one entry per tier"))
	assert_true(_has(_check(_econ("tier_unlock_min", [0, 3, 2, 12, 16, 20])), "tier_unlock_min[2]"))
	assert_true(_has(_check(_econ("tier_unlock_min", [1, 3, 7, 12, 16, 20])), "tier 0 must be available"))
	assert_true(_has(_check(_econ("tier_unlock_min", [0, "x", 7, 12, 16, 20])), "tier_unlock_min[1]"))


func test_wave_gold_needs_every_unit_kind_and_only_known_ones() -> void:
	var wave_gold := func(mut: Callable) -> Callable:
		return func(files: Dictionary) -> void: mut.call(files["economy.json"]["wave_gold"])
	assert_true(_has(_check(wave_gold.call(func(d: Dictionary) -> void: d.erase("truck"))), "wave_gold.truck"))
	assert_true(_has(_check(wave_gold.call(func(d: Dictionary) -> void: d["tank"] = 5)), "wave_gold.tank"))
	assert_true(_has(_check(wave_gold.call(func(d: Dictionary) -> void: d["hq"] = -1)), "wave_gold.hq"))
	assert_true(_has(_check(wave_gold.call(func(d: Dictionary) -> void: d["halftrack"] = 2.5)), "wave_gold.halftrack"))


func test_caps_tables_are_checked() -> void:
	var caps := func(mut: Callable) -> Callable:
		return func(files: Dictionary) -> void: mut.call(files["economy.json"]["caps"])
	assert_true(_has(_check(_econ("caps", [])), "at least one table"))
	assert_true(_has(_check(caps.call(func(c: Array) -> void: c[0]["limits"][0]["roles"] = ["battleship"])), "unknown role"))
	assert_true(_has(_check(caps.call(func(c: Array) -> void: c[0]["limits"][0]["max"] = 0)), "limits[0].max"))
	assert_true(_has(_check(caps.call(func(c: Array) -> void: c[1]["max_team_size"] = 5)), "ascending order"))
	assert_true(_has(_check(caps.call(func(c: Array) -> void: c[0]["limits"][0]["roles"] = [])), "at least one role"))
	assert_true(_has(_check(caps.call(func(c: Array) -> void: c[0]["tier_limits"][0]["min_tier"] = 9)), "at most 5"))
	assert_true(_has(_check(caps.call(func(c: Array) -> void: c[0].erase("tier_limits"))), "tier_limits"))
	assert_true(_has(_check(_econ("free_below_tier", {"hovercraft": 2})), "free_below_tier.hovercraft"))
	assert_true(_has(_check(_econ("free_below_tier", {"light": -1})), "free_below_tier.light"))


func test_items_are_checked() -> void:
	assert_true(_has(_check(_item("repair_kit", "kind", "grenade")), "items.repair_kit.kind"))
	assert_true(_has(_check(_item("repair_kit", "price", -1)), "items.repair_kit.price"))
	assert_true(_has(_check(_item("repair_kit", "max_stack", 0)), "max_stack"))
	assert_true(_has(_check(_item("repair_kit", "heal_frac", 0)), "heal_frac"))
	assert_true(_has(_check(_item("repair_kit", "duration_s", 0)), "duration_s"))
	assert_true(_has(_check(_item("binoculars", "sight_add_m", 0)), "sight_add_m"))
	assert_true(_has(_check(_item("binoculars", "consumable", true)), "cannot be consumable"))
	assert_true(_has(_check(func(files: Dictionary) -> void: (files["items.json"]["items"]["repair_kit"] as Dictionary).erase("line")), "line"))
	assert_true(_has(_check(func(files: Dictionary) -> void: files["items.json"]["items"]["Bad Id"] = files["items.json"]["items"]["repair_kit"].duplicate()), "snake case"))
	assert_true(_has(_check(func(files: Dictionary) -> void: files["items.json"]["slots"] = 0), "slots"))
	assert_true(_has(_check(func(files: Dictionary) -> void: files["items.json"]["sell_frac"] = 2), "sell_frac"))
	assert_true(_has(_check(func(files: Dictionary) -> void: files["items.json"]["items"] = {}), "at least one item"))


func test_map_team_size_is_checked() -> void:
	var team_size := func(v: Variant) -> Callable:
		return func(files: Dictionary) -> void: files["maps/lanes_01.json"]["team_size"] = v
	assert_eq(_check(team_size.call(8)), PackedStringArray())
	assert_true(_has(_check(team_size.call(0)), "team_size"))
	assert_true(_has(_check(team_size.call(2.5)), "team_size"))
	assert_true(_has(_check(team_size.call("five")), "team_size"))
	assert_eq(_check(func(files: Dictionary) -> void: files["maps/lanes_01.json"].erase("team_size")), PackedStringArray(),
			"optional (the economy then assumes 5)")
	assert_eq(MapDef.from_dict("x", {"bounds": {"min": [0, 0], "max": [1, 1]}, "obstacles": [], "starts": {}}, null).team_size, 5)

extends GutTest
## The stat modifier layer of the stat items (ADR 0040; sim/tank/stat_mods.gd, `TankDef.compose` `items`, `GunDef.pen_of`) and the validator of the stat
## item forms in `items.json` (sim/data/data_db.gd). Data: the frozen snapshot, whose `items.json` has the stat items ([method EconomyTestUtil.items_db]):
## `pz2` (hp 360, front 25 / side 15 / rear 15 / roof 10, speed 12 / 5 / accel 5.5, turn 75 / 62 deg/s, traverse 45, gun `kwk38_l55_20`: reload 5.9 x the
## tank's share, shell 330, damage 18, pen 38) and `stuart` (gun `m6_37`: reload 2.4 x the share, shell 270, damage 52, pen 40).

var _db: DataDB
var _rules: SimRules


func before_all() -> void:
	_db = EconomyTestUtil.items_db()
	_rules = SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _def(tank: String = "pz2", items: Array = [], db: DataDB = null, deployed: bool = false) -> TankDef:
	var d := db if db != null else _db
	return TankDef.compose(d, tank, {}, _rules, 1.0, {}, null, deployed, items)


## The items db plus one more stat item `boost` with [param stats] (a cap exists for every stat of the table).
func _boost_db(stats: Dictionary) -> DataDB:
	return EconomyTestUtil.items_db(func(files: Dictionary) -> void:
		(files["items.json"]["items"] as Dictionary)["boost"] = {"kind": "stat", "name": "boost", "line": "boost", "price": 100, "max_stack": 1,
				"passive": true, "stats": stats})


# --- stacking ---------------------------------------------------------------------------------------------------

func test_no_items_changes_nothing() -> void:
	var base := _def()
	var same := _def("pz2", [])
	assert_eq(same.max_hp, base.max_hp)
	assert_eq(same.plates, base.plates)
	assert_eq(same.gun.pen_of(), base.gun.pen_of())
	assert_eq(same.damage_taken_mult, 1.0)
	assert_true(StatMods.from_ids(_db, []).is_empty())
	assert_true(StatMods.from_ids(_db, ["repair_kit", "nope"]).is_empty(), "other kinds and unknown ids change nothing")


func test_flat_bonuses_add_first_then_the_percentages_multiply() -> void:
	var d := _def("pz2", ["reinforced_hull", "sandbags"])   # hp 360: (360 + 60) x 1.10 = 462 (percent first would give 456)
	assert_eq(d.max_hp, 462)


func test_percentages_of_one_stat_are_summed_not_compounded() -> void:
	var db := EconomyTestUtil.items_db(func(files: Dictionary) -> void:
		var items: Dictionary = files["items.json"]["items"]
		items["hp_a"] = {"kind": "stat", "name": "a", "line": "a", "price": 1, "max_stack": 1, "passive": true, "stats": {"hp": {"pct": 0.10}}}
		items["hp_b"] = {"kind": "stat", "name": "b", "line": "b", "price": 1, "max_stack": 1, "passive": true, "stats": {"hp": {"pct": 0.15}}})
	assert_eq(_def("pz2", ["hp_a", "hp_b"], db).max_hp, 450, "360 x (1 + 0.10 + 0.15), not 360 x 1.1 x 1.15 = 455")


func test_armour_flat_and_percent_apply_to_every_face_and_the_roof_and_keep_the_slope() -> void:
	var base := _def()
	var d := _def("pz2", ["extra_plating"])
	for face: String in ["front", "side", "rear"]:
		assert_almost_eq((d.plates[face] as Vector2).x, (base.plates[face] as Vector2).x * 1.08, 0.0001, face)
		assert_eq((d.plates[face] as Vector2).y, (base.plates[face] as Vector2).y, "the slope stays")
	assert_almost_eq(d.roof_mm, base.roof_mm * 1.08, 0.0001, "roof")
	var f := _def("pz2", ["track_links"])
	assert_almost_eq((f.plates["front"] as Vector2).x, 32.5, 0.0001, "+8 mm flat on the 25 mm front: 33 is limited by the cap to 32.5")
	assert_almost_eq(f.roof_mm, 13.0, 0.0001, "the 10 mm roof: +8 = 18 is limited by the cap to 13")


func test_the_cap_limits_the_result_against_the_tanks_own_value() -> void:
	var d := _def("pz2", ["track_links", "extra_plating"])   # side 15: (15 + 8) x 1.08 = 24.84 > the cap 15 x 1.30 = 19.5
	assert_almost_eq((d.plates["side"] as Vector2).x, 19.5, 0.0001)
	assert_almost_eq((d.plates["front"] as Vector2).x, 32.5, 0.0001, "front: (25 + 8) x 1.08 = 35.64 > 32.5")
	assert_almost_eq(d.roof_mm, 13.0, 0.0001)


func test_every_positive_cap_and_both_negative_caps() -> void:
	var db := _boost_db({"armour": {"pct": 5.0}, "hp": {"pct": 5.0}, "pen": {"pct": 5.0}, "damage": {"pct": 5.0}, "speed": {"pct": 5.0},
			"traverse": {"pct": 5.0}, "hull_turn": {"pct": 5.0}, "shell_speed": {"pct": 5.0}, "reload": {"pct": -0.9}, "damage_taken": {"pct": -0.9}})
	var base := _def("stuart", [], db)
	var d := _def("stuart", ["boost"], db)
	var caps := EconomyTestUtil.stat_item_caps()
	assert_eq(d.max_hp, roundi(float(base.max_hp) * 1.30), "hp")
	assert_almost_eq((d.plates["front"] as Vector2).x, (base.plates["front"] as Vector2).x * 1.30, 0.0001, "armour")
	assert_almost_eq(d.gun.pen_of(), base.gun.pen_of() * 1.25, 0.0001, "pen")
	assert_almost_eq(d.gun.damage, base.gun.damage * 1.25, 0.0001, "damage")
	assert_almost_eq(d.max_fwd_mps, base.max_fwd_mps * 1.15, 0.0001, "speed forwards")
	assert_almost_eq(d.max_rev_mps, base.max_rev_mps * 1.15, 0.0001, "speed backwards scales the same")
	assert_almost_eq(d.accel_mps2, base.accel_mps2 * 1.15, 0.0001, "acceleration scales the same")
	assert_almost_eq(d.traverse_rad_s, base.traverse_rad_s * 1.40, 0.0001, "traverse")
	assert_almost_eq(d.turn_rad_s, base.turn_rad_s * 1.25, 0.0001, "hull turn")
	assert_almost_eq(d.turn_moving_rad_s, base.turn_moving_rad_s * 1.25, 0.0001, "the moving turn rate scales the same")
	assert_almost_eq(d.gun.shell_speed_mps, base.gun.shell_speed_mps * 1.25, 0.0001, "shell speed")
	assert_almost_eq(d.gun.reload_s, base.gun.reload_s * 0.80, 0.0001, "reload: at most 20 % less (-0.9 asked)")
	assert_almost_eq(d.damage_taken_mult, 0.70, 0.0001, "damage taken: at most 30 % less")
	assert_eq(caps.size(), 12, "every stat has a cap: ten relative ones and the two absolute ricochet caps")


func test_a_value_just_inside_the_cap_is_not_limited() -> void:
	var d := _def("stuart", ["capped_shot"])   # pen 40: 40 + 8 = 48 < the cap 40 x 1.25 = 50
	assert_almost_eq(d.gun.pen_of(), 48.0, 0.0001)
	var e := _def("stuart", ["capped_shot", "hardened_cores"])   # pct 0.08: (40 + 8) x 1.08 = 51.84 -> 50
	assert_almost_eq(e.gun.pen_of(), 50.0, 0.0001)


func test_damage_reload_and_shell_speed() -> void:
	var base := _def("stuart")
	var d := _def("stuart", ["bursting_charge", "hot_loads", "ready_rack"])
	assert_almost_eq(d.gun.damage, (52.0 + 8.0) * 1.08, 0.0001, "damage: flat, then percent (64.8 < the cap 65)")
	assert_almost_eq(d.gun.reload_s, base.gun.reload_s * 0.94, 0.0001, "ready rack -6 %")
	var e := _def("stuart", ["bursting_charge", "hot_loads", "tank_hunter_rounds"])   # (52 + 8) x 1.18 = 70.8 -> the cap 52 x 1.25
	assert_almost_eq(e.gun.damage, 65.0, 0.0001)
	assert_almost_eq(e.gun.shell_speed_mps, base.gun.shell_speed_mps * 1.10, 0.0001)
	assert_almost_eq(e.gun.base_damage(), 65.0, 0.0001, "the round's multiplier comes after (1.0 here)")


func test_hp_is_rounded_to_a_whole_number_and_never_below_1() -> void:
	var db := _boost_db({"hp": {"pct": 0.00382}})   # 360 x 1.00382 = 361.375
	assert_eq(_def("pz2", ["boost"], db).max_hp, 361)
	var low := _boost_db({"hp": {"flat": -5000.0}})
	assert_eq(_def("pz2", ["boost"], low).max_hp, 1, "never below 1 hp")


func test_speed_hull_turn_and_traverse_of_the_combined_item() -> void:
	var base := _def()
	var d := _def("pz2", ["tuned_running_gear"])
	assert_almost_eq(d.max_fwd_mps, base.max_fwd_mps * 1.08, 0.0001)
	assert_almost_eq(d.traverse_rad_s, base.traverse_rad_s * 1.20, 0.0001)
	assert_almost_eq(d.turn_rad_s, base.turn_rad_s * 1.10, 0.0001)
	assert_almost_eq(d.turn_moving_rad_s, base.turn_moving_rad_s * 1.10, 0.0001)
	var both := _def("pz2", ["tuned_running_gear", "engine_tune"])   # components and the combined item stack: speed 0.08 + 0.06 = 0.14 < the cap 0.15
	assert_almost_eq(both.max_fwd_mps, base.max_fwd_mps * 1.14, 0.0001)


func test_a_flat_bonus_of_a_turn_rate_is_in_degrees_per_second() -> void:
	var db := _boost_db({"traverse": {"flat": 9.0}, "hull_turn": {"flat": 15.0}})
	var base := _def("pz2", [], db)
	var d := _def("pz2", ["boost"], db)
	assert_almost_eq(d.traverse_rad_s, base.traverse_rad_s + deg_to_rad(9.0), 0.0001)
	assert_almost_eq(d.turn_rad_s, base.turn_rad_s + deg_to_rad(15.0), 0.0001)
	assert_almost_eq(d.turn_moving_rad_s, base.turn_moving_rad_s * (base.turn_rad_s + deg_to_rad(15.0)) / base.turn_rad_s, 0.0001)


func test_damage_taken_levels() -> void:
	assert_almost_eq(_def("pz2", ["spall_liners"]).damage_taken_mult, 0.90, 0.0001)
	assert_almost_eq(_def("pz2", ["spall_liners_2"]).damage_taken_mult, 0.80, 0.0001)
	assert_almost_eq(_def("pz2", ["spall_liners_3"]).damage_taken_mult, 0.70, 0.0001)
	assert_almost_eq(_def("pz2", ["spall_liners", "spall_liners_3"]).damage_taken_mult, 0.70, 0.0001, "the cap -0.30 holds even if the levels were carried together")


func test_the_boosted_pen_reaches_every_round_and_the_cap_is_per_round() -> void:
	var db := EconomyTestUtil.items_db(func(files: Dictionary) -> void:
		var g: Dictionary = files["guns/m6_37.json"]
		(g["ammo"] as Dictionary)["ap_tungsten"] = {"kind": "ap", "name": "Tungsten", "pen_mm": 100, "damage_mult": 0.9})
	var base := _def("stuart", [], db)
	var d := _def("stuart", ["capped_shot", "hardened_cores"], db)
	assert_almost_eq(d.gun.pen_of("ap"), 50.0, 0.0001, "(40 + 8) x 1.08 = 51.84, limited by the cap 40 x 1.25")
	assert_almost_eq(d.gun.pen_of("ap_tungsten"), (100.0 + 8.0) * 1.08, 0.0001, "every round of the gun")
	var e := _def("stuart", ["capped_shot", "hardened_cores", "tank_hunter_rounds_2"], db)
	assert_almost_eq(e.gun.pen_of("ap"), 40.0 * 1.25, 0.0001, "capped against that round's own pen")
	assert_almost_eq(e.gun.pen_of("ap_tungsten"), 125.0, 0.0001)
	assert_eq(base.gun.pen_of("ap_tungsten"), 100.0)


# --- shared data is never mutated ------------------------------------------------------------------------------------

func test_composing_with_items_leaves_the_data_and_other_defs_alone() -> void:
	var before := _def()
	var gun_dict: Dictionary = _db.gun("kwk38_l55_20").duplicate(true)
	var boosted := _def("pz2", ["tank_hunter_rounds", "assault_kit", "tuned_running_gear", "spall_liners"])
	assert_ne(boosted.max_hp, before.max_hp)
	assert_ne(boosted.gun, before.gun)
	var after := _def()
	assert_eq(after.max_hp, before.max_hp)
	assert_eq(after.plates, before.plates)
	assert_eq(after.gun.pen_of(), before.gun.pen_of())
	assert_eq(after.gun.damage, before.gun.damage)
	assert_eq(_db.gun("kwk38_l55_20"), gun_dict, "the DataDB gun is unchanged")
	assert_eq((_db.tank("pz2")["armour"] as Dictionary)["front"]["mm"], 25.0, "and the DataDB tank")


func test_the_deployed_def_gets_the_layer_too() -> void:
	var db := EconomyTestUtil.edited_db(func(files: Dictionary) -> void:   # live data on purpose: the snapshot has no deployed gun (artillery mode)
		var f: Dictionary = files["items.json"]
		(f["caps"] as Dictionary).merge(EconomyTestUtil.stat_item_caps(), true)   # keeps the live ricochet caps
		(f["items"] as Dictionary).merge(EconomyTestUtil.stat_items(), true))
	var rules := SimRules.from_dicts(db.rules("sim"), db.rules("armour"))
	var plain := TankDef.compose(db, "brummbaer", {}, rules, 1.0, {}, null, true)
	var d := TankDef.compose(db, "brummbaer", {}, rules, 1.0, {}, null, true, ["tank_hunter_rounds", "assault_kit", "ready_rack"])
	assert_true(d.gun.deployed)
	assert_almost_eq(d.gun.damage, plain.gun.damage * 1.10, 0.0001, "deployed damage x the item")
	assert_almost_eq(d.gun.reload_s, plain.gun.reload_s * 0.94, 0.0001, "deployed reload")
	assert_almost_eq(d.gun.pen_of(), plain.gun.pen_of() * 1.10, 0.0001)
	assert_eq(d.max_hp, roundi(float(plain.max_hp) * 1.12))


# --- the derived full prices ---------------------------------------------------------------------------------------

func test_full_prices_are_derived_from_components_recipes_and_levels() -> void:
	var r := EconomyRules.from_db(_db, 30)
	assert_eq(r.item("sandbags").price, 350)
	assert_eq(r.item("assault_kit").price, 300 + 350 + 350, "recipe + components")
	assert_eq(r.item("assault_kit_2").price, 900 + 1000, "level price + the lower level's full price")
	assert_eq(r.item("spall_liners").price, 400)
	assert_eq(r.item("spall_liners_2").price, 700 + 400)
	assert_eq(r.item("spall_liners_3").price, 1000 + 700 + 400, "levels chain")
	assert_eq(r.item("spall_liners").next_id, "spall_liners_2")
	assert_eq(r.item("assault_kit").components, ["sandbags", "track_links"] as Array[String])
	assert_eq(r.item("assault_kit_2").from_id, "assault_kit")
	assert_eq(r.item("assault_kit_2").level, 2)
	assert_eq(r.item("repair_kit").price, 150, "a repair kit keeps its price")
	assert_eq(r.slots, 6)


# --- validator -------------------------------------------------------------------------------------------------------

func _load(mutate: Callable) -> PackedStringArray:
	return EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		var f: Dictionary = files["items.json"]
		f["caps"] = EconomyTestUtil.stat_item_caps()
		(f["items"] as Dictionary).merge(EconomyTestUtil.stat_items(), true)
		mutate.call(f["items"], f))["errors"]


func _has(errors: PackedStringArray, needle: String) -> bool:
	for e in errors:
		if e.contains(needle):
			return true
	return false


func test_the_stat_item_table_validates() -> void:
	assert_eq(_load(func(_items: Dictionary, _f: Dictionary) -> void: pass), PackedStringArray())


func test_a_stat_item_needs_known_stats_with_flat_or_pct_numbers() -> void:
	var one := func(stats: Variant) -> Callable:
		return func(items: Dictionary, _f: Dictionary) -> void: (items["sandbags"] as Dictionary)["stats"] = stats
	assert_true(_has(_load(one.call({"luck": {"pct": 0.1}})), "unknown stat 'luck'"))
	assert_false(_has(_load(one.call({"ricochet_own": {"flat": 0.04}})), "unknown stat"), "the ricochet stats are known now (their validator tests: test_ricochet_items.gd)")
	assert_true(_has(_load(one.call({"hp": {"pct": "ten"}})), "stats.hp.pct"), "a wrong type")
	assert_true(_has(_load(one.call({"hp": 5})), "stats.hp"), "not an object")
	assert_true(_has(_load(one.call({"hp": {}})), "needs flat or pct"))
	assert_true(_has(_load(one.call({"hp": {"bonus": 5}})), "unknown key"))
	assert_true(_has(_load(one.call({})), "at least one stat"))
	assert_true(_has(_load(one.call("hp")), "stats"), "stats not an object")
	assert_true(_has(_load(one.call({"damage_taken": {"flat": -5}})), "no flat bonus"))


func test_the_three_forms_of_a_stat_item_are_checked() -> void:
	assert_true(_has(_load(func(items: Dictionary, _f: Dictionary) -> void: (items["sandbags"] as Dictionary).erase("price")), "exactly one of price"))
	assert_true(_has(_load(func(items: Dictionary, _f: Dictionary) -> void: (items["assault_kit"] as Dictionary).erase("recipe_price")), "recipe_price"))
	assert_true(_has(_load(func(items: Dictionary, _f: Dictionary) -> void: (items["spall_liners_2"] as Dictionary).erase("level_price")), "level_price"))
	assert_true(_has(_load(func(items: Dictionary, _f: Dictionary) -> void: (items["spall_liners_2"] as Dictionary).erase("level")), "level"))
	assert_true(_has(_load(func(items: Dictionary, _f: Dictionary) -> void: (items["sandbags"] as Dictionary)["recipe_price"] = 5), "recipe_price"))
	assert_true(_has(_load(func(items: Dictionary, _f: Dictionary) -> void: (items["sandbags"] as Dictionary)["price"] = "much"), "price"))
	assert_true(_has(_load(func(items: Dictionary, _f: Dictionary) -> void: (items["repair_kit"] as Dictionary).erase("price")), "price"), "other kinds keep needing a price")
	assert_true(_has(_load(func(items: Dictionary, _f: Dictionary) -> void: (items["sandbags"] as Dictionary)["passive"] = false), "passive"))


func test_components_and_from_must_name_stat_items() -> void:
	assert_true(_has(_load(func(items: Dictionary, _f: Dictionary) -> void: (items["assault_kit"] as Dictionary)["components"] = ["sandbags", "nothing"]),
			"'nothing' is not a stat item"))
	assert_true(_has(_load(func(items: Dictionary, _f: Dictionary) -> void: (items["assault_kit"] as Dictionary)["components"] = ["sandbags", "repair_kit"]),
			"'repair_kit' is not a stat item"))
	assert_true(_has(_load(func(items: Dictionary, _f: Dictionary) -> void: (items["assault_kit"] as Dictionary)["components"] = ["sandbags"]), "exactly two"))
	assert_true(_has(_load(func(items: Dictionary, _f: Dictionary) -> void: (items["assault_kit"] as Dictionary)["components"] = ["sandbags", "sandbags"]),
			"two different item ids"), "duplicate components")
	assert_true(_has(_load(func(items: Dictionary, _f: Dictionary) -> void: (items["spall_liners_2"] as Dictionary)["from"] = "nothing"), "lower level"))
	assert_true(_has(_load(func(items: Dictionary, _f: Dictionary) -> void: (items["spall_liners_2"] as Dictionary)["from"] = "repair_kit"), "not a stat item"))


func test_levels_and_next_must_agree() -> void:
	assert_true(_has(_load(func(items: Dictionary, _f: Dictionary) -> void: (items["spall_liners_3"] as Dictionary)["level"] = 2), "one above"))
	assert_true(_has(_load(func(items: Dictionary, _f: Dictionary) -> void: (items["spall_liners_3"] as Dictionary)["level"] = 4), "level 2 or 3"))
	assert_true(_has(_load(func(items: Dictionary, _f: Dictionary) -> void: (items["spall_liners"] as Dictionary)["next"] = "spall_liners_3"), "next"),
			"next names an item whose from is another one")
	assert_true(_has(_load(func(items: Dictionary, _f: Dictionary) -> void: (items["spall_liners"] as Dictionary)["next"] = "nothing"), "next"))
	assert_true(_has(_load(func(items: Dictionary, _f: Dictionary) -> void: (items["sandbags"] as Dictionary)["level_price"] = 5), "level_price"))


func test_a_loop_in_components_or_levels_is_refused() -> void:
	var loop_levels := func(items: Dictionary, _f: Dictionary) -> void:
		var a: Dictionary = items["spall_liners"]
		a.erase("price")
		a["from"] = "spall_liners_2"
		a["level"] = 2
		a["level_price"] = 5
		a.erase("next")
		(items["spall_liners_2"] as Dictionary).erase("next")
		(items["spall_liners_2"] as Dictionary)["from"] = "spall_liners"
		(items["spall_liners_2"] as Dictionary)["level"] = 3
	assert_true(_has(_load(loop_levels), "loop"))
	var loop_parts := func(items: Dictionary, _f: Dictionary) -> void:
		(items["assault_kit"] as Dictionary)["components"] = ["sandbags", "tank_hunter_rounds"]
		(items["tank_hunter_rounds"] as Dictionary)["components"] = ["assault_kit", "hot_loads"]
	assert_true(_has(_load(loop_parts), "loop"))


func test_every_stat_an_item_uses_needs_a_cap_and_caps_have_the_right_sign() -> void:
	assert_true(_has(_load(func(_items: Dictionary, f: Dictionary) -> void: (f["caps"] as Dictionary).erase("hp")), "no cap for 'hp'"))
	assert_true(_has(_load(func(_items: Dictionary, f: Dictionary) -> void: f.erase("caps")), "no cap for"))
	assert_true(_has(_load(func(_items: Dictionary, f: Dictionary) -> void: (f["caps"] as Dictionary)["reload"] = 0.2), "negative"))
	assert_true(_has(_load(func(_items: Dictionary, f: Dictionary) -> void: (f["caps"] as Dictionary)["damage_taken"] = -1.5), "negative"))
	assert_true(_has(_load(func(_items: Dictionary, f: Dictionary) -> void: (f["caps"] as Dictionary)["hp"] = -0.3), "positive"))
	assert_true(_has(_load(func(_items: Dictionary, f: Dictionary) -> void: (f["caps"] as Dictionary)["hp"] = "a lot"), "number"))
	assert_true(_has(_load(func(_items: Dictionary, f: Dictionary) -> void: (f["caps"] as Dictionary)["luck"] = 0.3), "unknown stat"))

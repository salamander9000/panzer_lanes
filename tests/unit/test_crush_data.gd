extends GutTest
## ADR 0070 data of the sim half: `mobility.weight_t` on every tank (= the researched `historical.weight_t`, listed in `estimated`), the hull step weight, the live
## `rules/scenery.json crush` block, the `dozer_blade` stat item and the crush stats of [StatMods] (design/specs/destructible_scenery.md "Round 3").

var _live: DataDB
var _rules: SimRules


func before_all() -> void:
	_live = DataDB.new()
	assert_eq(_live.load_dir("res://data"), PackedStringArray())
	_rules = SimRules.from_dicts(_live.rules("sim"), _live.rules("armour"))


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _def(tank: String, items: Array = [], loadout: Dictionary = {}, db: DataDB = null) -> TankDef:
	var d := db if db != null else _live
	return TankDef.compose(d, tank, loadout, _rules, 1.0, {}, null, false, items)


# --- weight ----------------------------------------------------------------------------------------------------

func test_every_tank_has_a_game_weight_equal_to_its_historical_one_and_lists_it_as_estimated() -> void:
	assert_eq(_live.tank_ids().size(), 21)
	for id: String in _live.tank_ids():
		var t := _live.tank(id)
		assert_true((t["mobility"] as Dictionary).has("weight_t"), id)
		assert_eq(float(t["mobility"]["weight_t"]), float(t["historical"]["weight_t"]), id)
		assert_true((t["estimated"] as Array).has("mobility.weight_t"), id)


func test_the_weight_of_a_def_is_the_data_weight() -> void:
	assert_eq(_def("tiger1").weight_t, 57.0)
	assert_eq(_def("stuart").weight_t, 15.2)
	assert_eq(_def("pz4h").weight_t, 25.0)
	assert_eq(_def("tiger1").crush, 0.0)
	assert_eq(_def("tiger1").crush_keep, 0.0)


func test_a_hull_step_may_set_an_absolute_weight_and_falls_back_to_the_family() -> void:
	var db := EconomyTestUtil.hull_db(func(files: Dictionary) -> void:
		var pz2: Dictionary = files["tanks/germany/pz2.json"]
		(pz2["mobility"] as Dictionary)["weight_t"] = 9.5
		((pz2["hulls"] as Array)[1] as Dictionary)["mobility"]["weight_t"] = 11.0   # hull_2 also has speed_mult 0.95
		((pz2["hulls"] as Array)[2] as Dictionary)["mobility"] = {"weight_t": 12.5})
	var rules := SimRules.from_dicts(db.rules("sim"), db.rules("armour"))
	var d1 := TankDef.compose(db, "pz2", {}, rules)
	var d2 := TankDef.compose(db, "pz2", {"hull": "hull_2"}, rules)
	var d3 := TankDef.compose(db, "pz2", {"hull": "hull_3"}, rules)
	assert_eq(d1.weight_t, 9.5, "step 1 = the family")
	assert_eq(d2.weight_t, 11.0, "a step's weight replaces the family's")
	assert_almost_eq(d2.max_fwd_mps, d1.max_fwd_mps * 0.95, 1e-9, "its speed_mult still multiplies")
	assert_eq(d3.weight_t, 12.5, "a step with only weight_t")
	assert_eq(d3.max_fwd_mps, d1.max_fwd_mps)


func test_a_bad_hull_weight_is_rejected() -> void:
	var r := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		var pz2: Dictionary = files["tanks/germany/pz2.json"]
		((pz2["hulls"] as Array)[1] as Dictionary)["mobility"] = {"weight_t": 0})
	var found := false
	for e in (r["errors"] as PackedStringArray):
		found = found or e.contains("hulls[1].mobility.weight_t: must be > 0")
	assert_true(found, str(r["errors"]))


# --- rules -----------------------------------------------------------------------------------------------------

func test_the_live_crush_rules_are_the_contract_numbers() -> void:
	var rules := SceneryRules.from_dict(_live.rules("scenery"))
	assert_eq(rules.min_impact_mps, 2.0)
	var expect := {
		&"fence": [0.0, 0.0, 0.0, 0.97, 0.97], &"tree_small": [0.0, 0.0, 0.0, 0.92, 0.92],
		&"tree_large": [20.0, 180.0, 60.0, 0.35, 0.85], &"wall_low": [20.0, 220.0, 80.0, 0.30, 0.70],
		&"wall_brick": [20.0, 380.0, 120.0, 0.25, 0.65], &"wall_reinforced": [38.0, 400.0, 180.0, 0.20, 0.55],
	}
	assert_eq(rules.crush_classes.size(), expect.size())
	for id: StringName in expect:
		var c := rules.crush_class_of(id)
		assert_eq([c.min_weight_t, c.break_momentum, c.chip_momentum, c.keep_min, c.keep_max], expect[id], String(id))
	for id: StringName in [&"tree_large", &"wall_low", &"wall_brick", &"wall_reinforced"]:
		var cmf := rules.crush_class_of(id).chip_max_frac
		assert_true(cmf > 0.0 and cmf <= 1.0, String(id))
	assert_eq(rules.crush_class_of(&"tree_large").chip_max_frac, 0.5, "trees: a near-break ram takes about half")
	assert_eq(rules.crush_class_of(&"wall_brick").chip_max_frac, 0.6)
	assert_eq(rules.crush_class_of(&"fence").chip_max_frac, 0.0, "a yield class has none")
	assert_true((_live.rules("scenery")["estimated"] as Array).has("crush"))


func test_keep_lerps_over_one_to_two_times_the_break_momentum_and_the_crush_keep_gives_back_loss() -> void:
	var c := SceneryRules.from_dict(_live.rules("scenery")).crush_class_of(&"tree_large")
	assert_almost_eq(c.keep_for(180.0, 0.0), 0.35, 1e-9, "at the break momentum: keep_min")
	assert_almost_eq(c.keep_for(270.0, 0.0), 0.60, 1e-9, "midway")
	assert_almost_eq(c.keep_for(360.0, 0.0), 0.85, 1e-9, "twice: keep_max")
	assert_almost_eq(c.keep_for(900.0, 0.0), 0.85, 1e-9, "more: still keep_max")
	assert_almost_eq(c.keep_for(180.0, 0.5), 1.0 - 0.65 * 0.5, 1e-9, "crush_keep 0.5 halves the loss")
	assert_almost_eq(c.chip_frac(60.0), 0.0, 1e-9, "at the chip momentum: nothing")
	assert_almost_eq(c.chip_frac(120.0), 0.25, 1e-9, "midway: half of chip_max_frac (0.5)")
	assert_almost_eq(c.chip_frac(179.99), 0.5, 1e-3, "just under the break momentum: chip_max_frac")
	var yield_class := SceneryRules.from_dict(_live.rules("scenery")).crush_class_of(&"tree_small")
	assert_almost_eq(yield_class.keep_for(0.0, 0.0), 0.92, 1e-9, "a yield class: the fixed keep")
	assert_almost_eq(yield_class.keep_for(500.0, 0.5), 1.0 - 0.08 * 0.5, 1e-9)


# --- the dozer blade ---------------------------------------------------------------------------------------------

func test_the_dozer_blade_raises_crush_and_crush_keep_and_costs_speed() -> void:
	var item: Dictionary = _live.items()["items"]["dozer_blade"]
	assert_eq(item["kind"], "stat")
	assert_eq(item["price"], 350.0)
	var base := _def("tiger1")
	var d := _def("tiger1", ["dozer_blade"])
	assert_almost_eq(d.crush, 0.5, 1e-9)
	assert_almost_eq(d.crush_keep, 0.5, 1e-9)
	assert_almost_eq(d.max_fwd_mps, base.max_fwd_mps * 0.96, 1e-9)
	assert_almost_eq(d.max_rev_mps, base.max_rev_mps * 0.96, 1e-9)
	assert_eq(d.weight_t, base.weight_t, "the blade does not change the weight")
	assert_eq(base.crush, 0.0)


func test_the_crush_stats_are_summed_and_capped_absolutely() -> void:
	var db := EconomyTestUtil.edited_db(func(files: Dictionary) -> void:
		var items: Dictionary = files["items.json"]["items"]
		items["blade_b"] = {"kind": "stat", "name": "b", "line": "b", "price": 1, "max_stack": 1, "passive": true, "stats": {"crush": {"pct": 0.4}, "crush_keep": {"pct": 0.5}}}
		items["blade_c"] = {"kind": "stat", "name": "c", "line": "c", "price": 1, "max_stack": 1, "passive": true, "stats": {"crush": {"pct": 0.4}, "crush_keep": {"pct": 0.5}}})
	var d := TankDef.compose(db, "tiger1", {}, _rules, 1.0, {}, null, false, ["blade_b", "blade_c", "dozer_blade"])
	assert_almost_eq(d.crush, 1.0, 1e-9, "0.4 + 0.4 + 0.5 = 1.3, capped at caps.crush 1.0")
	assert_almost_eq(d.crush_keep, 0.8, 1e-9, "1.5 capped at caps.crush_keep 0.8")
	assert_true(StatMods.PCT_SUM.has("crush") and StatMods.ABSOLUTE.has("crush_keep"))


func test_the_crush_stats_take_pct_only_and_above_zero() -> void:
	var load_stats := func(stats: Dictionary) -> PackedStringArray:
		var r := EconomyTestUtil.edited_load(func(files: Dictionary) -> void:
			(files["items.json"]["items"] as Dictionary)["blade_x"] = {"kind": "stat", "name": "x", "line": "x", "price": 1, "max_stack": 1, "passive": true, "stats": stats})
		return r["errors"]
	var has := func(errors: PackedStringArray, part: String) -> bool:
		for e in errors:
			if e.contains(part):
				return true
		return false
	assert_true(has.call(load_stats.call({"crush": {"flat": 1.0}}), "crush has no flat bonus"))
	assert_true(has.call(load_stats.call({"crush_keep": {"pct": 0}}), "crush_keep needs a pct above 0"))
	assert_true(has.call(load_stats.call({"crush": {"pct": -0.2}}), "crush needs a pct above 0"))
	assert_eq(load_stats.call({"crush": {"pct": 0.3}}), PackedStringArray())

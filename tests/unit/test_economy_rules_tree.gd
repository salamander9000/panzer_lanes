extends GutTest
## EconomyRules / OwnedFamily keys of the upgrade tree, part A (progression overhaul 1b-1d): optional `tier_unlock_min`,
## `tank_sell_frac`, `free_tank_price`, the derived `tank_xp_on`, the conditional hash of the tree fields of [OwnedFamily].


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _rules(mutate: Callable = Callable()) -> EconomyRules:
	var db := EconomyTestUtil.snapshot_edited_db(func(files: Dictionary) -> void:
		if mutate.is_valid():
			mutate.call(files))
	return EconomyRules.from_db(db, 30)


# --- tier timers -------------------------------------------------------------------------------------------------

func test_the_snapshot_has_timers() -> void:
	var r := _rules()
	assert_true(r.tier_timers)
	assert_eq(r.tier_unlock_ticks, [0, 5400, 12600, 21600, 28800, 36000] as Array[int])


func test_an_absent_tier_unlock_min_means_no_timers() -> void:
	var r := _rules(func(files: Dictionary) -> void: (files["economy.json"] as Dictionary).erase("tier_unlock_min"))
	assert_not_null(r, "from_db no longer needs the key")
	assert_false(r.tier_timers)
	assert_eq(r.tier_unlock_ticks.size(), EconomyRules.TIERS, "one entry per tier, all 0")
	for ticks in r.tier_unlock_ticks:
		assert_eq(ticks, 0)


func test_all_zero_tier_unlock_min_means_no_timers() -> void:
	var r := _rules(func(files: Dictionary) -> void: (files["economy.json"] as Dictionary)["tier_unlock_min"] = [0, 0, 0, 0, 0, 0])
	assert_false(r.tier_timers)


func test_one_non_zero_timer_is_enough_for_timers() -> void:
	var r := _rules(func(files: Dictionary) -> void: (files["economy.json"] as Dictionary)["tier_unlock_min"] = [0, 0, 0, 0, 0, 0.5])
	assert_true(r.tier_timers)
	assert_eq(r.tier_unlock_ticks[5], 900)


# --- sale fraction and free tank price ------------------------------------------------------------------------------------

func test_sell_frac_and_free_tank_price_defaults() -> void:
	var r := _rules()
	assert_eq(r.tank_sell_frac, -1.0, "absent: tanks cannot be sold")
	assert_eq(r.tank_sell_permille, 0)
	assert_eq(r.free_tank_price, 0)


func test_sell_frac_and_free_tank_price_are_read() -> void:
	var r := _rules(func(files: Dictionary) -> void:
		(files["economy.json"] as Dictionary)["tank_sell_frac"] = 0.6
		(files["economy.json"] as Dictionary)["free_tank_price"] = 600)
	assert_eq(r.tank_sell_frac, 0.6)
	assert_eq(r.tank_sell_permille, 600)
	assert_eq(r.free_tank_price, 600)
	var zero := _rules(func(files: Dictionary) -> void: (files["economy.json"] as Dictionary)["tank_sell_frac"] = 0.0)
	assert_eq(zero.tank_sell_frac, 0.0, "0 is a valid fraction (sells for nothing), not 'absent'")
	assert_eq(zero.tank_sell_permille, 0)


# --- tank_xp_on ---------------------------------------------------------------------------------------------------------

func test_tank_xp_is_off_for_data_without_xp_keys() -> void:
	assert_false(_rules().tank_xp_on)


func test_tank_xp_is_on_for_the_valid_fixture_tree_tank() -> void:
	var db := SimTestUtil.new_db()
	# tests/fixtures/data_valid has `test_tree` (hull steps, gun lines and rounds with xp)
	var d := DataDB.new()
	assert_true(d.load_dir("res://tests/fixtures/data_valid").is_empty())
	assert_true(d.has_tank("test_tree"))
	assert_true(EconomyRules._any_tank_xp(d))
	assert_false(EconomyRules._any_tank_xp(db), "the generated data of SimTestUtil has no xp")


# --- OwnedFamily hash --------------------------------------------------------------------------------------------------

func _digest(f: OwnedFamily) -> int:
	var ctx := HashCtx.new()
	f.hash_into(ctx)
	return ctx.digest()


func test_the_tree_fields_are_hashed_only_when_not_default() -> void:
	var base := OwnedFamily.new()
	assert_false(base.has_tree_state())
	var d0 := _digest(base)
	assert_eq(_digest(OwnedFamily.new()), d0)
	var variants: Array[OwnedFamily] = []
	for i in 6:
		variants.append(OwnedFamily.new())
	variants[0].xp = 1.5
	variants[1].fees_paid = 20
	variants[2].hull_step = 1
	variants[3].rounds.append("gun_a/gun_b/tungsten")
	variants[4].gun_ammo["gun_a/gun_b"] = "tungsten"
	variants[5].xp = 1.5
	variants[5].fees_paid = 20
	var seen: Dictionary = {d0: true}
	for f in variants:
		assert_true(f.has_tree_state())
		var d := _digest(f)
		assert_false(seen.has(d), "every non-default value hashes differently")
		seen[d] = true


func test_gun_ammo_hash_does_not_depend_on_insertion_order() -> void:
	var a := OwnedFamily.new()
	a.gun_ammo["x/a"] = "r1"
	a.gun_ammo["y/b"] = "r2"
	var b := OwnedFamily.new()
	b.gun_ammo["y/b"] = "r2"
	b.gun_ammo["x/a"] = "r1"
	assert_eq(_digest(a), _digest(b))

extends GutTest
## ModularPlayground (modular progression playground, Phase A): data checks, modes, cumulative ownership, atomic apply,
## capacity / compatibility / casemate rules, stats, saves and determinism. Rule tests run on the frozen copy
## `tests/fixtures/garage/playground.json` (numbers quoted in the comments are its values); one test checks the live data file.

const FIXTURE := "res://tests/fixtures/garage/playground.json"
const LIVE := "res://data/garage/playground.json"   # live data on purpose: the shipped file must pass the structural checks


func _pg(mode: String = ModularPlayground.MODE_DEMO) -> ModularPlayground:
	var pg := ModularPlayground.from_file(FIXTURE)
	pg.set_mode(mode)
	return pg


func _codes(reasons: Array) -> Array[String]:
	var out: Array[String] = []
	for r: Dictionary in reasons:
		out.append(str(r["code"]))
	return out


# --- data ------------------------------------------------------------------------------------------------------

func test_live_and_fixture_data_pass_the_structural_checks() -> void:
	for path in [LIVE, FIXTURE]:
		var d := ModularPlayground.load_data(path)
		assert_false(d.is_empty(), "%s loads" % path)
		assert_eq(ModularPlayground.validate_data(d), PackedStringArray(), path)


func test_data_has_six_tiers_and_the_monotonic_shape() -> void:
	var pg := _pg()
	assert_eq(pg.tier_count(), 6)
	for slot in ["hull", "turret"]:
		assert_eq(pg.families(slot), ["light", "medium", "heavy"] as Array[String])
	assert_eq(pg.families("gun"), ["light", "medium", "heavy", "autocannon", "howitzer"] as Array[String])
	assert_eq(pg.families("engine"), ["standard"] as Array[String])
	for t in range(1, 6):
		for f in ["light", "medium", "heavy"]:
			assert_gt(pg.part_info("hull", f, t)["capacity"], pg.part_info("hull", f, t - 1)["capacity"], "capacity rises with tier")
			assert_lt(pg.part_info("hull", f, t)["mobility"], pg.part_info("hull", f, t - 1)["mobility"], "mobility falls with tier")
	for t in 6:
		assert_lt(pg.part_info("hull", "light", t)["capacity"], pg.part_info("hull", "medium", t)["capacity"])
		assert_lt(pg.part_info("hull", "medium", t)["capacity"], pg.part_info("hull", "heavy", t)["capacity"])
	var drop := func(f: String) -> int:
		return int(pg.part_info("hull", f, 0)["mobility"]) - int(pg.part_info("hull", f, 5)["mobility"])
	assert_gt(drop.call("heavy"), drop.call("medium"))
	assert_gt(drop.call("medium"), drop.call("light"))
	for slot in ModularPlayground.SLOTS:
		for f in pg.families(slot):
			assert_eq(pg.part_info(slot, f, 0)["price"], 0, "tier 0 of %s/%s is free" % [slot, f])


func _rejects(label: String, mutate: Callable) -> void:
	var d: Dictionary = ModularPlayground.load_data(FIXTURE).duplicate(true)
	mutate.call(d)
	assert_gt(ModularPlayground.validate_data(d).size(), 0, label)


func test_validate_data_reports_broken_files() -> void:
	_rejects("capacity must rise", func(d: Dictionary) -> void: d["slots"]["hull"]["medium"]["tiers"][3]["capacity"] = 1)
	_rejects("casemate cp must stay below the turret's", func(d: Dictionary) -> void: d["casemate"]["families"]["medium"]["tiers"][2]["cp"] = 7)
	_rejects("casemate cp above 0", func(d: Dictionary) -> void: d["casemate"]["families"]["heavy"]["tiers"][0]["cp"] = 0)
	_rejects("tiers must be complete", func(d: Dictionary) -> void: d["slots"]["gun"]["heavy"]["tiers"].pop_back())
	_rejects("the starter must fit", func(d: Dictionary) -> void: d["rules"]["starter_build"]["hull"] = {"family": "light", "tier": 0})
	_rejects("tier 0 is free", func(d: Dictionary) -> void: d["slots"]["turret"]["light"]["tiers"][0]["price"] = 10)
	_rejects("numbers are not negative", func(d: Dictionary) -> void: d["slots"]["engine"]["standard"]["tiers"][1]["cp"] = -1)
	_rejects("prices do not fall with tier", func(d: Dictionary) -> void: d["slots"]["gun"]["light"]["tiers"][3]["price"] = 1)
	_rejects("the budget buys something", func(d: Dictionary) -> void: d["rules"]["demo_budget"] = 10)
	_rejects("heavy mobility falls steepest", func(d: Dictionary) -> void: d["slots"]["hull"]["heavy"]["tiers"][5]["mobility"] = 49)
	_rejects("fractions are not whole numbers", func(d: Dictionary) -> void: d["slots"]["hull"]["light"]["tiers"][2]["hp"] = 110.5)
	_rejects("infinity", func(d: Dictionary) -> void: d["slots"]["hull"]["light"]["tiers"][2]["hp"] = INF)
	_rejects("casemate price", func(d: Dictionary) -> void: d["casemate"]["families"]["medium"]["tiers"][1]["price"] = 50)


func test_validate_data_never_crashes_on_malformed_input() -> void:
	_rejects("empty", func(d: Dictionary) -> void: d.clear())
	_rejects("tiers = [{}, 1]", func(d: Dictionary) -> void: d["tiers"] = [{}, 1])
	_rejects("tiers = [[], 1]", func(d: Dictionary) -> void: d["tiers"] = [[], 1])
	_rejects("tiers = [0, 1.5]", func(d: Dictionary) -> void: d["tiers"] = [0, 1.5])
	_rejects("tiers = [0, \"1\"]", func(d: Dictionary) -> void: d["tiers"] = [0, "1"])
	_rejects("tiers out of order", func(d: Dictionary) -> void: d["tiers"] = [1, 0])
	_rejects("tiers a string", func(d: Dictionary) -> void: d["tiers"] = "0..5")
	_rejects("tiers a dictionary", func(d: Dictionary) -> void: d["tiers"] = {})
	_rejects("tiers too short", func(d: Dictionary) -> void: d["tiers"] = [0])
	_rejects("source", func(d: Dictionary) -> void: d["source"] = 5)
	_rejects("slots an array", func(d: Dictionary) -> void: d["slots"] = [])
	_rejects("slot a string", func(d: Dictionary) -> void: d["slots"]["hull"] = "x")
	_rejects("slot empty", func(d: Dictionary) -> void: d["slots"]["radio"] = {})
	_rejects("unknown slot", func(d: Dictionary) -> void: d["slots"]["wings"] = {"a": {}})
	_rejects("family an array", func(d: Dictionary) -> void: d["slots"]["hull"]["light"] = [])
	_rejects("family tiers a dictionary", func(d: Dictionary) -> void: d["slots"]["hull"]["light"]["tiers"] = {})
	_rejects("tier row a number", func(d: Dictionary) -> void: d["slots"]["hull"]["light"]["tiers"][2] = 5)
	_rejects("tier row an array", func(d: Dictionary) -> void: d["slots"]["gun"]["medium"]["tiers"][1] = [1, 2])
	_rejects("row value a string", func(d: Dictionary) -> void: d["slots"]["gun"]["medium"]["tiers"][1]["cp"] = "5")
	_rejects("row value a dictionary", func(d: Dictionary) -> void: d["slots"]["gun"]["medium"]["tiers"][1]["price"] = {})
	_rejects("row value null", func(d: Dictionary) -> void: d["slots"]["engine"]["standard"]["tiers"][1]["mobility"] = null)
	_rejects("casemate a string", func(d: Dictionary) -> void: d["casemate"] = "x")
	_rejects("casemate families an array", func(d: Dictionary) -> void: d["casemate"]["families"] = [])
	_rejects("casemate allowed a dictionary", func(d: Dictionary) -> void: d["casemate"]["allowed_hulls"] = {})
	_rejects("casemate allowed entries", func(d: Dictionary) -> void: d["casemate"]["allowed_hulls"] = [5, {}])
	_rejects("casemate unknown hull", func(d: Dictionary) -> void: d["casemate"]["allowed_hulls"] = ["tiny"])
	_rejects("casemate family a number", func(d: Dictionary) -> void: d["casemate"]["families"]["medium"] = 3)
	_rejects("rules an array", func(d: Dictionary) -> void: d["rules"] = [])
	_rejects("weights a string", func(d: Dictionary) -> void: d["rules"]["protection_weights"] = "x")
	_rejects("weights not summing to 1", func(d: Dictionary) -> void: d["rules"]["protection_weights"] = {"hull": 0.9, "turret": 0.9})
	_rejects("weights with a dictionary", func(d: Dictionary) -> void: d["rules"]["protection_weights"] = {"hull": {}, "turret": 0.35})
	_rejects("incompatible a dictionary", func(d: Dictionary) -> void: d["rules"]["incompatible"] = {})
	_rejects("incompatible entry a number", func(d: Dictionary) -> void: d["rules"]["incompatible"] = [5])
	_rejects("incompatible entry values", func(d: Dictionary) -> void: d["rules"]["incompatible"] = [{"mount": [], "gun": {}, "text": 1}])
	_rejects("incompatible mount unknown", func(d: Dictionary) -> void: d["rules"]["incompatible"][0]["mount"] = "tiny")
	_rejects("incompatible gun unknown", func(d: Dictionary) -> void: d["rules"]["incompatible"][0]["gun"] = "railgun")
	_rejects("incompatible text empty", func(d: Dictionary) -> void: d["rules"]["incompatible"][0]["text"] = "")
	_rejects("incompatible pair twice", func(d: Dictionary) -> void: d["rules"]["incompatible"].append(d["rules"]["incompatible"][0].duplicate()))
	_rejects("incompatible hint a number", func(d: Dictionary) -> void: d["rules"]["incompatible"][0]["fix_gun"] = 5)
	_rejects("desc a number", func(d: Dictionary) -> void: d["slots"]["gun"]["heavy"]["desc"] = 5)
	_rejects("desc empty", func(d: Dictionary) -> void: d["slots"]["turret"]["light"]["desc"] = "")
	_rejects("a gun family no mount can carry", func(d: Dictionary) -> void:
		for m in ["light", "medium", "heavy", "casemate"]:
			d["rules"]["incompatible"].append({"mount": m, "gun": "medium", "text": "no"}))
	_rejects("a mount that carries no gun", func(d: Dictionary) -> void:
		for g in d["slots"]["gun"]:
			if not (g == "autocannon" or g == "howitzer" or g == "heavy" or g == "medium" or g == "light"):
				continue
			d["rules"]["incompatible"].append({"mount": "casemate", "gun": g, "text": "no"}))
	_rejects("budget a string", func(d: Dictionary) -> void: d["rules"]["demo_budget"] = "3000")
	_rejects("budget a fraction", func(d: Dictionary) -> void: d["rules"]["demo_budget"] = 3000.5)
	_rejects("starter a string", func(d: Dictionary) -> void: d["rules"]["starter_build"] = "x")
	_rejects("starter part an array", func(d: Dictionary) -> void: d["rules"]["starter_build"]["hull"] = [])
	_rejects("starter tier a string", func(d: Dictionary) -> void: d["rules"]["starter_build"]["gun"]["tier"] = "0")
	_rejects("starter missing a slot", func(d: Dictionary) -> void: d["rules"]["starter_build"].erase("radio"))
	_rejects("starter casemate not a bool", func(d: Dictionary) -> void: d["rules"]["starter_build"]["casemate"] = "no")
	_rejects("starter not tier 0", func(d: Dictionary) -> void: d["rules"]["starter_build"]["gun"]["tier"] = 1)


func test_a_playground_without_data_is_inert() -> void:
	var pg := ModularPlayground.new({})
	assert_false(pg.is_loaded())
	assert_eq(pg.tier_count(), 0)
	assert_eq(pg.families("hull"), [] as Array[String])
	assert_eq(pg.gold(), 0)
	assert_eq(pg.equipped(), {"casemate": false})
	assert_eq(pg.pending(), {"casemate": false})
	assert_eq(pg.owned_max_tier("hull", "medium"), -1)
	assert_false(pg.select("hull", "medium", 0))
	pg.set_casemate(true)
	assert_eq(pg.pending(), {"casemate": false}, "nothing to edit")
	assert_true(pg.casemate_hulls().is_empty())
	assert_eq(pg.stats(pg.pending())["cp_used"], 0)
	assert_gt(pg.validate(pg.pending()).size(), 0)
	assert_false(pg.apply()["ok"])
	assert_eq(pg.option_status("hull", "medium", 0)["blocked"], true)
	assert_eq(pg.save_build(), 0)
	assert_true(pg.recall(0))
	pg.revert()
	pg.reset()
	pg.set_mode(ModularPlayground.MODE_DEMO)
	assert_ne(pg.state_hash(), 0, "hashing works without data")
	assert_eq(ModularPlayground.from_file("res://data/garage/does_not_exist.json").is_loaded(), false)


func test_a_malformed_loaded_playground_does_not_crash_the_getters() -> void:
	var pg := ModularPlayground.new({"tiers": "x", "slots": [], "casemate": 3, "rules": "r"})
	assert_eq(pg.tier_count(), 0)
	assert_eq(pg.families("gun"), [] as Array[String])
	assert_true(pg.casemate_hulls().is_empty())
	assert_eq(pg.part_info("hull", "light", 0), {})
	assert_eq(pg.stats(pg.starter_build())["cp_capacity"], 0)
	assert_false(pg.apply()["ok"])


func test_non_integral_numbers_are_not_rounded_into_the_sim() -> void:
	var d: Dictionary = ModularPlayground.load_data(FIXTURE).duplicate(true)
	d["slots"]["hull"]["medium"]["tiers"][0]["hp"] = 120.5
	var pg := ModularPlayground.new(d)
	assert_eq(pg.part_info("hull", "medium", 0)["hp"], 120.5, "kept as given (validate_data rejects it)")
	assert_true(pg.part_info("hull", "medium", 1)["hp"] is int, "whole numbers become ints")


# --- start state --------------------------------------------------------------------------------------------------

func test_starter_build_is_valid_with_a_little_room() -> void:
	var pg := _pg()
	var s := pg.stats(pg.starter_build())
	assert_eq(pg.validate(pg.starter_build()), [])
	assert_eq(s["cp_used"], 11)
	assert_eq(s["cp_capacity"], 14)
	assert_eq(pg.equipped(), pg.starter_build())
	assert_eq(pg.pending(), pg.starter_build())


func test_sandbox_owns_everything_and_costs_nothing() -> void:
	var pg := _pg(ModularPlayground.MODE_SANDBOX)
	assert_eq(pg.owned_max_tier("gun", "heavy"), 5)
	assert_eq(pg.owned_max_tier("hull", "light"), 5)
	assert_true(pg.select("hull", "heavy", 5))
	assert_true(pg.select("gun", "heavy", 4))
	assert_true(pg.select("turret", "heavy", 3))
	assert_eq(pg.purchase_cost(pg.pending())["gold"], 0)
	assert_eq((pg.purchase_cost(pg.pending())["items"] as Array).size(), 0)
	var r := pg.apply()
	assert_true(r["ok"], str(r["reasons"]))
	assert_eq(r["spent"], 0)
	assert_eq(pg.gold(), 0, "gold is not used")
	assert_eq(pg.equipped()["hull"], {"family": "heavy", "tier": 5})
	assert_true(pg.option_status("hull", "heavy", 5)["owned"])


func test_demo_starts_with_the_budget_and_tier_zero_only() -> void:
	var pg := _pg()
	assert_eq(pg.gold(), 3000)
	assert_eq(pg.demo_budget(), 3000)
	assert_eq(pg.owned_max_tier("hull", "heavy"), 0)
	assert_eq(pg.owned_max_tier("engine", "standard"), 0)
	assert_eq(pg.owned_max_tier("hull", "tank"), -1, "unknown family")


# --- ownership and purchases ----------------------------------------------------------------------------------------

func test_buying_a_high_tier_pays_the_cumulative_price_and_grants_the_lower_ones() -> void:
	var pg := _pg()
	pg.select("hull", "medium", 1)   # price 200
	pg.select("gun", "medium", 3)   # 100 + 200 + 320
	var cost := pg.purchase_cost(pg.pending())
	assert_eq(cost["gold"], 200 + 620)
	assert_eq((cost["items"] as Array).size(), 2)
	var item: Dictionary = (cost["items"] as Array)[1]
	assert_eq([item["slot"], item["family"], item["from_tier"], item["tier"], item["price"]], ["gun", "medium", 1, 3, 620])
	var r := pg.apply()
	assert_true(r["ok"], str(r["reasons"]))
	assert_eq(r["spent"], 820)
	assert_eq(pg.gold(), 3000 - 820)
	assert_eq(pg.owned_max_tier("gun", "medium"), 3)
	assert_eq(pg.owned_max_tier("hull", "medium"), 1)
	# lower tiers are kept: re-equipping tier 1 is free and the owned tier 3 stays
	pg.select("gun", "medium", 1)
	assert_eq(pg.purchase_cost(pg.pending())["gold"], 0)
	assert_true(pg.option_status("gun", "medium", 2)["owned"])
	assert_false(pg.option_status("gun", "medium", 4)["owned"])
	assert_eq(pg.option_status("gun", "medium", 4)["buy_cost"], 470, "only tier 4 is missing now")
	var gold_before := pg.gold()
	r = pg.apply()
	assert_true(r["ok"])
	assert_eq(r["spent"], 0)
	assert_eq(pg.gold(), gold_before)
	assert_eq(pg.owned_max_tier("gun", "medium"), 3, "nothing is sold")


func test_a_failed_apply_changes_nothing() -> void:
	var pg := _pg()
	pg.select("hull", "heavy", 5)   # 300 + 550 + 850 + 1200 + 1600 = 4500 > 3000
	var before := pg.state_hash()
	var eq_before := pg.equipped()
	var r := pg.apply()
	assert_false(r["ok"])
	assert_eq(_codes(r["reasons"]), ["no_gold"])
	assert_eq((r["reasons"] as Array)[0]["text"], "Needs 4500 gold, you have 3000")
	assert_eq(r["spent"], 0)
	assert_eq(pg.state_hash(), before, "state is untouched")
	assert_eq(pg.equipped(), eq_before)
	assert_eq(pg.owned_max_tier("hull", "heavy"), 0)
	assert_eq(pg.gold(), 3000)


func test_gold_exactly_enough_is_accepted() -> void:
	var pg := _pg()
	pg.select("hull", "medium", 5)   # 200 + 400 + 650 + 950 + 1300 = 3500
	pg.select("hull", "medium", 4)   # 2200
	assert_eq(pg.purchase_cost(pg.pending())["gold"], 2200)
	assert_true(pg.apply()["ok"])
	assert_eq(pg.gold(), 800)
	pg.select("hull", "medium", 5)   # needs 1300, has 800
	assert_eq(pg.apply()["reasons"][0]["text"], "Needs 1300 gold, you have 800")


# --- capacity, compatibility, casemate ---------------------------------------------------------------------------

func test_over_capacity_single_edit_is_invalid_but_a_two_slot_edit_applies() -> void:
	var pg := _pg(ModularPlayground.MODE_SANDBOX)
	pg.select("gun", "medium", 3)   # 4 + 9 + 2 + 1 = 16 > 14
	var reasons := pg.validate(pg.pending())
	assert_eq(_codes(reasons), ["over_capacity"])
	assert_eq(reasons[0]["text"], "Over capacity: 16 / 14 CP")
	assert_false(pg.apply()["ok"])
	assert_eq(pg.equipped()["gun"], {"family": "medium", "tier": 0}, "failed apply keeps the equipped build")
	assert_false(pg.option_status("gun", "medium", 3)["blocked"], "capacity never blocks an option")
	pg.select("hull", "medium", 1)   # capacity 17
	assert_eq(pg.validate(pg.pending()), [])
	assert_true(pg.apply()["ok"])
	assert_eq(pg.equipped()["gun"], {"family": "medium", "tier": 3})
	assert_eq(pg.stats(pg.equipped())["cp_capacity"], 17)


func test_cp_exactly_at_capacity_is_valid() -> void:
	var pg := _pg(ModularPlayground.MODE_SANDBOX)
	pg.select("gun", "medium", 2)   # 4 + 7 + 2 + 1 = 14 = capacity 14
	var s := pg.stats(pg.pending())
	assert_eq(s["cp_used"], s["cp_capacity"])
	assert_eq(pg.validate(pg.pending()), [])
	pg.select("radio", "standard", 1)   # one more CP
	assert_eq(_codes(pg.validate(pg.pending())), ["over_capacity"])


func test_light_turret_cannot_carry_a_heavy_gun() -> void:
	var pg := _pg(ModularPlayground.MODE_SANDBOX)
	pg.select("hull", "heavy", 5)
	pg.select("turret", "light", 0)
	pg.select("gun", "heavy", 0)
	var reasons := pg.validate(pg.pending())
	assert_eq(_codes(reasons), ["incompatible"])
	assert_eq(reasons[0]["text"], "Light turret cannot carry a heavy gun")
	assert_true(pg.option_status("gun", "heavy", 2)["blocked"])
	assert_true(pg.option_status("turret", "light", 3)["blocked"])
	assert_false(pg.option_status("gun", "medium", 0)["blocked"], "a lighter gun resolves it")
	assert_false(pg.option_status("turret", "medium", 0)["blocked"])
	assert_false(pg.option_status("engine", "standard", 2)["blocked"], "other slots are not blocked by it")
	assert_false(pg.apply()["ok"])
	# a heavy turret may carry a light gun
	pg.select("turret", "heavy", 0)
	pg.select("gun", "light", 0)
	assert_eq(pg.validate(pg.pending()), [])


func test_casemate_needs_a_medium_or_heavy_hull() -> void:
	var pg := _pg(ModularPlayground.MODE_SANDBOX)
	pg.select("hull", "light", 5)
	pg.set_casemate(true)
	var reasons := pg.validate(pg.pending())
	assert_eq(_codes(reasons), ["casemate_hull"])
	assert_eq(reasons[0]["text"], "Casemate needs a medium or heavy hull")
	assert_true(pg.casemate_option_status(true)["blocked"])
	assert_false(pg.casemate_option_status(false)["blocked"])
	assert_true(pg.option_status("hull", "light", 2)["blocked"], "a light hull is blocked while the casemate is on")
	assert_false(pg.option_status("hull", "medium", 2)["blocked"])
	assert_false(pg.apply()["ok"])
	pg.select("hull", "heavy", 0)
	assert_eq(pg.validate(pg.pending()), [], "heavy hull T0 (18 CP) carries it")


func test_casemate_matches_the_hull_and_is_cheaper_than_the_turret() -> void:
	var pg := _pg(ModularPlayground.MODE_SANDBOX)
	for fam in ["medium", "heavy"]:
		for t in 6:
			var c := pg.casemate_info(fam, t)
			var tur := pg.part_info("turret", fam, t)
			assert_gt(c["cp"], 0)
			assert_lt(c["cp"], tur["cp"], "%s tier %d" % [fam, t])
	assert_true(pg.casemate_info("light", 0).is_empty())
	pg.select("hull", "medium", 2)
	pg.set_casemate(true)
	var s := pg.stats(pg.pending())
	var hull := pg.part_info("hull", "medium", 2)
	var cm := pg.casemate_info("medium", 2)   # tier follows the hull
	assert_eq(s["hp"], hull["hp"] + cm["hp"])
	assert_eq(s["vision"], cm["vision"])
	assert_eq(s["turn"], cm["turn"])
	assert_eq(s["cp_used"], cm["cp"] + 4 + 2 + 1)
	pg.select("hull", "heavy", 4)   # the casemate follows the hull's family and tier
	assert_eq(pg.stats(pg.pending())["hp"], pg.part_info("hull", "heavy", 4)["hp"] + pg.casemate_info("heavy", 4)["hp"])


func test_casemate_costs_no_gold_and_keeps_the_owned_turret() -> void:
	var pg := _pg()
	pg.select("turret", "medium", 1)   # 100
	assert_true(pg.apply()["ok"])
	assert_eq(pg.gold(), 2900)
	pg.set_casemate(true)
	assert_eq(pg.purchase_cost(pg.pending())["gold"], 0, "the casemate is free")
	assert_true(pg.apply()["ok"])
	assert_true(pg.equipped()["casemate"])
	assert_eq(pg.gold(), 2900)
	assert_eq(pg.owned_max_tier("turret", "medium"), 1, "the turret stays owned")
	assert_eq(pg.equipped()["turret"], {"family": "medium", "tier": 1})
	pg.set_casemate(false)
	assert_true(pg.apply()["ok"])
	assert_eq(pg.purchase_cost(pg.equipped())["gold"], 0, "the turret comes back for free")
	assert_eq(pg.equipped()["turret"], {"family": "medium", "tier": 1})


func test_an_unowned_turret_is_not_bought_under_a_casemate() -> void:
	var pg := _pg()
	pg.select("turret", "heavy", 3)
	assert_eq(pg.option_status("turret", "heavy", 3)["buy_cost"], 150 + 280 + 430)
	pg.set_casemate(true)
	assert_eq(pg.option_status("turret", "heavy", 3)["buy_cost"], 0, "consistent with purchase_cost: the casemate build buys no turret")
	assert_eq(pg.option_status("gun", "heavy", 3)["buy_cost"], 150 + 280 + 430, "other slots still cost")
	assert_eq(pg.purchase_cost(pg.pending())["gold"], 0)
	var r := pg.apply()
	assert_true(r["ok"], str(r["reasons"]))
	assert_eq(pg.gold(), 3000)
	assert_eq(pg.equipped()["turret"], {"family": "heavy", "tier": 0}, "drops to the owned tier")
	assert_eq(pg.owned_max_tier("turret", "heavy"), 0)


# --- stats -----------------------------------------------------------------------------------------------------------

func test_protection_is_weighted_hull_and_turret() -> void:
	var pg := _pg()
	var s := pg.stats(pg.starter_build())   # medium hull T0 protection 14, medium turret T0 12
	assert_almost_eq(float(s["protection"]), 0.65 * 14.0 + 0.35 * 12.0, 0.0001)
	pg.select("hull", "heavy", 2)
	pg.select("turret", "heavy", 1)
	var h := float(pg.part_info("hull", "heavy", 2)["protection"])
	var t := float(pg.part_info("turret", "heavy", 1)["protection"])
	assert_almost_eq(float(pg.stats(pg.pending())["protection"]), 0.65 * h + 0.35 * t, 0.0001)
	pg.set_casemate(true)   # the casemate stands in for the turret
	var c := float(pg.casemate_info("heavy", 2)["protection"])
	assert_almost_eq(float(pg.stats(pg.pending())["protection"]), 0.65 * h + 0.35 * c, 0.0001)


func test_stats_add_hp_and_mobility() -> void:
	var pg := _pg()
	pg.select("hull", "heavy", 3)
	pg.select("turret", "heavy", 2)
	pg.select("engine", "standard", 4)
	pg.select("gun", "light", 1)
	pg.select("radio", "standard", 5)
	var s := pg.stats(pg.pending())
	assert_eq(s["hp"], pg.part_info("hull", "heavy", 3)["hp"] + pg.part_info("turret", "heavy", 2)["hp"])
	assert_eq(s["mobility"], pg.part_info("hull", "heavy", 3)["mobility"] + pg.part_info("engine", "standard", 4)["mobility"])
	assert_eq(s["vision"], pg.part_info("turret", "heavy", 2)["vision"])
	assert_eq(s["turn"], pg.part_info("turret", "heavy", 2)["turn"])
	assert_eq(s["firepower"], pg.part_info("gun", "light", 1)["firepower"])
	assert_eq(s["utility"], pg.part_info("radio", "standard", 5)["utility"])
	assert_gt(pg.part_info("turret", "light", 0)["turn"], pg.part_info("turret", "heavy", 0)["turn"], "light turrets turn fastest")


func test_compare_gives_from_to_delta() -> void:
	var pg := _pg()
	pg.select("engine", "standard", 2)
	pg.select("radio", "standard", 3)
	var c := pg.compare(pg.equipped(), pg.pending())
	var e0 := pg.part_info("engine", "standard", 0)
	var e2 := pg.part_info("engine", "standard", 2)
	assert_eq(c["mobility"]["from"], 70 + e0["mobility"])
	assert_eq(c["mobility"]["to"], 70 + e2["mobility"])
	assert_eq(c["mobility"]["delta"], e2["mobility"] - e0["mobility"])
	assert_eq(c["utility"]["delta"], pg.part_info("radio", "standard", 3)["utility"])
	assert_eq(c["cp_used"]["delta"], (e2["cp"] - e0["cp"]) + (pg.part_info("radio", "standard", 3)["cp"] - pg.part_info("radio", "standard", 0)["cp"]))
	assert_eq(c["hp"]["delta"], 0)
	for k in ModularPlayground.STAT_KEYS:
		assert_true(c.has(k), k)


# --- saves, reset, modes -------------------------------------------------------------------------------------------------

func test_saved_builds_are_numbered_and_recalled_without_buying() -> void:
	var pg := _pg()
	pg.select("gun", "medium", 2)
	assert_eq(pg.save_build(), 0)
	pg.select("hull", "medium", 1)
	pg.select("gun", "medium", 3)
	pg.save_build("Big gun")
	assert_eq(pg.save_build(), 2)
	var saves := pg.saves()
	assert_eq([saves[0]["name"], saves[1]["name"], saves[2]["name"]], ["Build 1", "Big gun", "Build 2"])
	assert_eq(saves[0]["build"]["gun"], {"family": "medium", "tier": 2}, "the pending build was saved")
	pg.revert()
	assert_eq(pg.pending(), pg.equipped())
	var hash_before := pg.state_hash()
	assert_true(pg.recall(1))
	assert_eq(pg.pending()["gun"], {"family": "medium", "tier": 3})
	assert_eq(pg.equipped()["gun"], {"family": "medium", "tier": 0}, "recall only sets the pending build")
	assert_eq(pg.gold(), 3000)
	assert_eq(pg.owned_max_tier("gun", "medium"), 0)
	assert_ne(pg.state_hash(), hash_before)
	assert_false(pg.recall(9))
	assert_true(pg.delete_save(0))
	assert_eq(pg.saves().size(), 2)
	assert_eq(pg.saves()[0]["name"], "Big gun")
	assert_false(pg.delete_save(5))
	assert_eq(pg.save_build(), 2)
	assert_eq(pg.saves()[2]["name"], "Build 3", "numbers are not reused")
	pg.saves()[0]["build"]["hull"]["tier"] = 5   # copies only
	assert_eq(pg.saves()[0]["build"]["hull"]["tier"], 1)


func test_reset_restores_the_mode_start_but_keeps_saves() -> void:
	var pg := _pg()
	pg.select("hull", "medium", 2)
	pg.save_build()
	assert_true(pg.apply()["ok"])
	assert_lt(pg.gold(), 3000)
	pg.reset()
	assert_eq(pg.gold(), 3000)
	assert_eq(pg.owned_max_tier("hull", "medium"), 0)
	assert_eq(pg.equipped(), pg.starter_build())
	assert_eq(pg.pending(), pg.starter_build())
	assert_eq(pg.saves().size(), 1)


func test_modes_keep_their_own_state_and_share_the_saves() -> void:
	var pg := _pg()
	pg.select("hull", "medium", 1)
	assert_true(pg.apply()["ok"])
	pg.select("gun", "medium", 1)   # pending only
	pg.save_build("shared")
	var gold := pg.gold()
	pg.set_mode(ModularPlayground.MODE_SANDBOX)
	assert_eq(pg.mode(), "sandbox")
	assert_eq(pg.gold(), 0)
	assert_eq(pg.equipped(), pg.starter_build(), "sandbox has its own build")
	assert_eq(pg.owned_max_tier("hull", "medium"), 5)
	pg.select("hull", "heavy", 5)
	assert_true(pg.apply()["ok"])
	assert_eq(pg.saves().size(), 1, "the saves are shared")
	pg.set_mode(ModularPlayground.MODE_DEMO)
	assert_eq(pg.gold(), gold)
	assert_eq(pg.equipped()["hull"], {"family": "medium", "tier": 1})
	assert_eq(pg.pending()["gun"], {"family": "medium", "tier": 1}, "the pending edit survived the round trip")
	assert_eq(pg.owned_max_tier("hull", "heavy"), 0)
	assert_false(pg.set_mode("creative"))
	assert_eq(pg.mode(), "demo")
	pg.reset()   # resets the demo only
	pg.set_mode(ModularPlayground.MODE_SANDBOX)
	assert_eq(pg.equipped()["hull"], {"family": "heavy", "tier": 5})


func test_select_rejects_unknown_parts_and_pending_is_a_copy() -> void:
	var pg := _pg()
	assert_false(pg.select("hull", "super", 0))
	assert_false(pg.select("hull", "medium", 6))
	assert_false(pg.select("wings", "medium", 0))
	assert_eq(pg.pending(), pg.starter_build())
	var p := pg.pending()
	p["hull"]["tier"] = 4
	assert_eq(pg.pending()["hull"]["tier"], 0)
	assert_eq(_codes(pg.validate({"hull": {"family": "medium", "tier": 0}})), ["unknown_part", "unknown_part", "unknown_part", "unknown_part"])


func test_option_status_reports_cost_cp_and_reasons() -> void:
	var pg := _pg()
	var o := pg.option_status("gun", "medium", 3)
	assert_false(o["owned"])
	assert_eq(o["buy_cost"], 620)
	assert_eq(o["cp"], 9)
	assert_false(o["blocked"])
	assert_eq(_codes(o["reasons"]), ["over_capacity"])
	var h := pg.option_status("hull", "heavy", 2)
	assert_eq(h["capacity"], 26)
	assert_eq(h["buy_cost"], 300 + 550)
	assert_eq(h["cp"], 0)
	assert_eq(pg.option_status("hull", "medium", 0)["buy_cost"], 0)
	assert_true(pg.option_status("hull", "medium", 0)["owned"])
	assert_eq(_codes(pg.option_status("hull", "heavy", 5)["reasons"]), ["no_gold"], "unaffordable is a reason, not a block")
	assert_false(pg.option_status("hull", "heavy", 5)["blocked"])


# --- determinism ---------------------------------------------------------------------------------------------------------

func _script(pg: ModularPlayground) -> void:
	pg.select("hull", "medium", 2)
	pg.select("gun", "medium", 3)
	pg.save_build()
	pg.apply()
	pg.set_casemate(true)
	pg.apply()
	pg.set_mode(ModularPlayground.MODE_SANDBOX)
	pg.select("hull", "heavy", 4)
	pg.apply()
	pg.recall(0)


func test_same_command_sequence_gives_the_same_state() -> void:
	var a := _pg()
	var b := _pg()
	_script(a)
	_script(b)
	assert_eq(a.state_hash(), b.state_hash())
	assert_eq(a.equipped(), b.equipped())
	assert_eq(a.gold(), b.gold())
	b.select("radio", "standard", 1)
	assert_ne(a.state_hash(), b.state_hash())


# --- gun families, mounts and compatibility (follow-up 2026-12-14) ------------------------------------------------------------

const GUNS: Array[String] = ["light", "medium", "heavy", "autocannon", "howitzer"]
## mount (turret family or casemate) -> the gun families it carries (experimental table, spec "Gun families").
const ALLOWED: Dictionary = {
	"light": ["light", "medium", "autocannon"],
	"medium": ["light", "medium", "heavy"],
	"heavy": ["light", "medium", "heavy", "howitzer"],
	"casemate": ["light", "medium", "heavy", "howitzer"],
}


## A sandbox playground on a big heavy hull (room for every part) with the given mount and gun family pending.
func _mounted(mount: String, gun: String) -> ModularPlayground:
	var pg := _pg(ModularPlayground.MODE_SANDBOX)
	pg.select("hull", "heavy", 5)
	if mount == "casemate":
		pg.select("turret", "medium", 0)   # a deliberately "wrong" kept turret: the casemate decides, not this
		pg.set_casemate(true)
	else:
		pg.select("turret", mount, 0)
	pg.select("gun", gun, 0)
	return pg


func test_every_mount_and_gun_family_pair_gives_the_expected_result() -> void:
	for mount: String in ALLOWED:
		for gun in GUNS:
			var pg := _mounted(mount, gun)
			var ok: bool = (ALLOWED[mount] as Array).has(gun)
			assert_eq(pg.gun_allowed(mount, gun), ok, "gun_allowed %s / %s" % [mount, gun])
			var codes := _codes(pg.validate(pg.pending()))
			assert_eq(codes, [] if ok else ["incompatible"], "%s mount + %s gun: %s" % [mount, gun, codes])
			assert_eq(ModularPlayground.mount_kind(pg.pending()), mount)


func test_blocking_works_in_both_directions_for_every_pair() -> void:
	for mount: String in ALLOWED:
		for gun in GUNS:
			var pg := _mounted(mount, gun)
			var ok: bool = (ALLOWED[mount] as Array).has(gun)
			# the pending pair is judged from the gun side: every other gun family is blocked iff that mount denies it
			for other in GUNS:
				if other == gun:
					continue
				var o_ok: bool = (ALLOWED[mount] as Array).has(other)
				assert_eq(pg.option_status("gun", other, 1)["blocked"], not o_ok, "gun %s under %s mount" % [other, mount])
			# and from the mount side: every other turret family is blocked iff it denies the pending gun
			if mount != "casemate":
				for other_t in ["light", "medium", "heavy"]:
					if other_t == mount:
						continue
					var t_ok: bool = (ALLOWED[other_t] as Array).has(gun)
					assert_eq(pg.option_status("turret", other_t, 1)["blocked"], not t_ok, "%s turret with a %s gun" % [other_t, gun])
				# the casemate toggle: turning it on is blocked iff the casemate denies the pending gun
				assert_eq(pg.casemate_option_status(true)["blocked"], not (ALLOWED["casemate"] as Array).has(gun), "casemate on with %s" % gun)
			else:
				# casemate on: turning it off hands the mount back to the kept (medium) turret
				assert_eq(pg.casemate_option_status(false)["blocked"], not (ALLOWED["medium"] as Array).has(gun), "casemate off with %s" % gun)
			if not ok:
				assert_true(bool(pg.option_status("hull", "heavy", 4)["blocked"] == false), "a hull option is never blocked by a gun rule")


func test_the_light_turret_is_the_only_autocannon_mount_and_the_howitzer_wants_heavy_or_casemate() -> void:
	var pg := _pg(ModularPlayground.MODE_SANDBOX)
	pg.select("hull", "heavy", 5)
	for t in ["medium", "heavy"]:
		pg.select("turret", t, 0)
		assert_true(pg.option_status("gun", "autocannon", 0)["blocked"], t)
	pg.select("turret", "light", 0)
	assert_false(pg.option_status("gun", "autocannon", 0)["blocked"])
	assert_true(pg.option_status("gun", "howitzer", 0)["blocked"])
	assert_true(pg.option_status("gun", "heavy", 0)["blocked"], "the old rule stays")
	pg.select("turret", "medium", 0)
	assert_false(pg.option_status("gun", "heavy", 0)["blocked"], "the medium turret carries a heavy gun")
	var cm := pg.option_status("gun", "howitzer", 0)
	assert_true(cm["blocked"])
	var heavy_cp := int(pg.part_info("turret", "heavy", 0)["cp"])
	for t in 6:
		assert_lt(pg.part_info("turret", "medium", t)["cp"], pg.part_info("turret", "heavy", t)["cp"], "the medium turret carries a heavy gun for less CP (tier %d)" % t)
	assert_gt(heavy_cp, int(pg.part_info("turret", "medium", 0)["cp"]))


func test_reason_texts_come_from_the_data_with_a_hint_for_the_fix() -> void:
	var pg := _mounted("medium", "autocannon")
	var r := pg.validate(pg.pending())
	assert_eq(r[0]["text"], "Autocannon needs a light turret")
	assert_eq(r[0]["fix_gun"], "Pick a light turret first")
	assert_eq(r[0]["fix_mount"], "Switch the gun first")
	pg = _mounted("light", "howitzer")
	assert_eq(pg.validate(pg.pending())[0]["text"], "Howitzer needs a heavy turret or a casemate")
	pg = _mounted("casemate", "autocannon")
	var cr := pg.validate(pg.pending())
	assert_eq(_codes(cr), ["incompatible"])
	assert_eq((cr[0]["slots"] as Array), ["gun", "casemate"], "a casemate reason does not involve the hull or turret")
	assert_false(pg.option_status("hull", "medium", 3)["blocked"], "the hull stays free to change")
	assert_eq(pg.family_desc("gun", "howitzer"), "Slow arcing shells with splash")
	assert_eq(pg.family_desc("gun", "nothing"), "")


func test_casemate_allows_a_howitzer_but_not_an_autocannon_and_ignores_the_kept_turret() -> void:
	var pg := _pg(ModularPlayground.MODE_SANDBOX)
	pg.select("hull", "medium", 5)
	pg.select("turret", "light", 0)   # kept turret that would forbid the howitzer
	pg.select("gun", "howitzer", 0)
	assert_eq(_codes(pg.validate(pg.pending())), ["incompatible"], "a light turret cannot")
	pg.set_casemate(true)
	assert_eq(pg.validate(pg.pending()), [], "the casemate can")
	assert_true(pg.apply()["ok"])
	pg.select("gun", "autocannon", 0)
	assert_eq(_codes(pg.validate(pg.pending())), ["incompatible"], "the casemate cannot carry an autocannon, although the kept turret is light")
	assert_false(pg.apply()["ok"])
	assert_eq(pg.equipped()["gun"]["family"], "howitzer", "a refused apply changes nothing")
	# the existing guns keep working under a casemate on a medium and a heavy hull
	for hull in ["medium", "heavy"]:
		pg.select("hull", hull, 5)
		for g in ["light", "medium", "heavy"]:
			pg.select("gun", g, 0)
			assert_eq(pg.validate(pg.pending()), [], "%s casemate + %s gun" % [hull, g])


func test_turning_the_casemate_off_is_blocked_when_the_kept_turret_cannot_carry_the_howitzer() -> void:
	var pg := _pg(ModularPlayground.MODE_SANDBOX)
	pg.select("hull", "heavy", 5)
	pg.select("gun", "howitzer", 0)
	pg.select("turret", "heavy", 0)
	pg.set_casemate(true)
	assert_false(pg.casemate_option_status(false)["blocked"], "the kept turret is heavy")
	pg.select("turret", "medium", 0)
	var off := pg.casemate_option_status(false)
	assert_true(off["blocked"])
	assert_eq(off["reasons"][0]["text"], "Howitzer needs a heavy turret or a casemate")
	assert_eq(pg.pending()["casemate"], true, "the status check changed nothing")
	pg.select("gun", "heavy", 0)   # the escape: switch the gun, then the casemate
	assert_false(pg.casemate_option_status(false)["blocked"])
	pg.set_casemate(false)
	assert_eq(pg.validate(pg.pending()), [])


func test_a_hull_change_under_a_casemate_howitzer_ends_in_a_visible_reason_not_a_silent_change() -> void:
	var pg := _pg(ModularPlayground.MODE_SANDBOX)
	pg.select("hull", "medium", 5)
	pg.set_casemate(true)
	pg.select("gun", "howitzer", 0)
	assert_eq(pg.validate(pg.pending()), [])
	assert_true(pg.option_status("hull", "light", 0)["blocked"], "the light hull button is blocked by the casemate")
	pg.select("hull", "light", 0)   # a recalled build or a script can still get there: it must be reported
	var codes := _codes(pg.validate(pg.pending()))
	assert_true(codes.has("casemate_hull"), str(codes))
	assert_eq(pg.pending()["casemate"], true, "the casemate was not switched off silently")
	assert_eq(pg.pending()["gun"]["family"], "howitzer", "the gun was not replaced silently")
	assert_false(pg.apply()["ok"])


func test_every_valid_build_reaches_every_other_by_single_clicks() -> void:
	# states: turret family x gun family x casemate (hull heavy T5 so capacity never matters); a click is an option the UI leaves enabled
	var pg := _pg(ModularPlayground.MODE_SANDBOX)
	pg.select("hull", "heavy", 5)
	var key := func(b: Dictionary) -> String:
		return "%s|%s|%s" % [b["turret"]["family"], b["gun"]["family"], b["casemate"]]
	var valid: Dictionary = {}
	for t in ["light", "medium", "heavy"]:
		for g in GUNS:
			for c in [false, true]:
				pg.select("turret", t, 0)
				pg.select("gun", g, 0)
				pg.set_casemate(c)
				if _codes(pg.rule_reasons(pg.pending())).is_empty():
					valid[key.call(pg.pending())] = pg.pending()
	assert_gt(valid.size(), 10)
	var moves := func(b: Dictionary) -> Array:
		var out: Array = []
		pg.select("turret", str(b["turret"]["family"]), 0)
		pg.select("gun", str(b["gun"]["family"]), 0)
		pg.set_casemate(bool(b["casemate"]))
		if not bool(b["casemate"]):   # the turret buttons are locked under a casemate
			for t in ["light", "medium", "heavy"]:
				if not pg.option_status("turret", t, 0)["blocked"]:
					var n := b.duplicate(true)
					n["turret"] = ModularPlayground.make_part(t, 0)
					out.append(n)
		for g in GUNS:
			if not pg.option_status("gun", g, 0)["blocked"]:
				var n := b.duplicate(true)
				n["gun"] = ModularPlayground.make_part(g, 0)
				out.append(n)
		if not pg.casemate_option_status(not bool(b["casemate"]))["blocked"]:
			var n := b.duplicate(true)
			n["casemate"] = not bool(b["casemate"])
			out.append(n)
		return out
	for start_key: String in valid:
		var seen: Dictionary = {start_key: true}
		var queue: Array = [valid[start_key]]
		while not queue.is_empty():
			var cur: Dictionary = queue.pop_front()
			for n: Dictionary in moves.call(cur):
				var k: String = key.call(n)
				assert_true(valid.has(k), "a click from %s led to the invalid build %s" % [key.call(cur), k])
				if not seen.has(k):
					seen[k] = true
					queue.append(n)
		assert_eq(seen.size(), valid.size(), "from %s every valid build is reachable" % start_key)


# --- ownership and cost of the new families -----------------------------------------------------------------------------------

func test_new_gun_families_are_owned_and_priced_independently() -> void:
	var pg := _pg()
	assert_eq(pg.owned_max_tier("gun", "autocannon"), 0, "T0 is the free starter")
	assert_eq(pg.owned_max_tier("gun", "howitzer"), 0)
	assert_eq(pg.part_info("gun", "autocannon", 0)["price"], 0)
	assert_eq(pg.part_info("gun", "howitzer", 0)["price"], 0)
	pg.select("turret", "light", 0)
	pg.select("gun", "autocannon", 3)   # 90 + 190 + 310
	var cost := pg.purchase_cost(pg.pending())
	assert_eq(cost["gold"], 590)
	assert_eq(pg.option_status("gun", "autocannon", 3)["buy_cost"], 590)
	assert_eq(pg.option_status("gun", "howitzer", 3)["buy_cost"], 160 + 300 + 450, "the howitzer family has its own prices")
	var r := pg.apply()
	assert_true(r["ok"], str(r["reasons"]))
	assert_eq(r["spent"], 590)
	assert_eq(pg.gold(), 3000 - 590)
	assert_eq(pg.owned_max_tier("gun", "autocannon"), 3)
	for other in ["light", "medium", "heavy", "howitzer"]:
		assert_eq(pg.owned_max_tier("gun", other), 0, "%s is not affected" % other)
	assert_eq(pg.owned_max_tier("turret", "light"), 0)
	# lower tier re-equip is free, tier 4 costs only its own price, nothing is sold
	pg.select("gun", "autocannon", 1)
	assert_eq(pg.purchase_cost(pg.pending())["gold"], 0)
	assert_eq(pg.option_status("gun", "autocannon", 4)["buy_cost"], 450)
	assert_true(pg.apply()["ok"])
	assert_eq(pg.gold(), 3000 - 590)
	assert_eq(pg.owned_max_tier("gun", "autocannon"), 3)


func test_buying_a_howitzer_tier_with_a_heavy_turret_and_hull() -> void:
	var pg := _pg()
	pg.select("hull", "heavy", 3)   # 300 + 550 + 850
	pg.select("turret", "heavy", 0)
	pg.select("gun", "howitzer", 3)   # 160 + 300 + 450
	assert_eq(pg.purchase_cost(pg.pending())["gold"], 1700 + 910)
	var r := pg.apply()
	assert_true(r["ok"], str(r["reasons"]))
	assert_eq(pg.gold(), 3000 - 2610)
	assert_eq(pg.owned_max_tier("gun", "howitzer"), 3)
	assert_eq(pg.owned_max_tier("gun", "heavy"), 0)
	assert_eq(pg.stats(pg.equipped())["cp_used"], 6 + 14 + 2 + 1)


func test_no_accidental_purchase_from_selecting_recalling_or_switching() -> void:
	var pg := _pg()
	var gold := pg.gold()
	var snapshot := func() -> Array:
		var o: Array = []
		for slot in ModularPlayground.SLOTS:
			for f in pg.families(slot):
				o.append(pg.owned_max_tier(slot, f))
		return o
	var owned_before: Array = snapshot.call()
	var eq_before := pg.equipped()
	# an incompatible, unaffordable, over-capacity pending build
	pg.select("hull", "light", 0)
	pg.select("turret", "medium", 0)
	pg.select("gun", "autocannon", 5)
	pg.set_casemate(true)
	assert_gt(pg.validate(pg.pending()).size(), 1)
	pg.save_build("bad")
	pg.revert()
	assert_true(pg.recall(0))
	assert_gt(pg.validate(pg.pending()).size(), 1, "the recalled build is invalid and says why")
	var r := pg.apply()
	assert_false(r["ok"])
	assert_eq(r["spent"], 0)
	assert_eq(pg.gold(), gold)
	assert_eq(snapshot.call(), owned_before)
	assert_eq(pg.equipped(), eq_before, "Apply refused atomically")
	# switching gun family never touches the turret or the casemate, and the reverse
	pg.revert()
	pg.select("turret", "heavy", 1)
	var turret_before: Dictionary = pg.pending()["turret"]
	for g in GUNS:
		pg.select("gun", g, 2)
		assert_eq(pg.pending()["turret"], turret_before, "turret unchanged by the %s gun" % g)
		assert_false(pg.pending()["casemate"])
	pg.set_casemate(true)
	pg.select("gun", "autocannon", 0)
	assert_eq(pg.pending()["turret"], turret_before)
	assert_eq(pg.pending()["casemate"], true, "selecting an incompatible gun does not flip the casemate")
	var gun_before: Dictionary = pg.pending()["gun"]
	pg.select("turret", "light", 0)
	pg.set_casemate(false)
	assert_eq(pg.pending()["gun"], gun_before, "turret and casemate edits never swap the gun")
	assert_eq(pg.gold(), gold)
	assert_eq(snapshot.call(), owned_before)


func test_saves_revert_and_reset_work_with_the_new_families() -> void:
	var pg := _pg()
	pg.select("turret", "light", 0)
	pg.select("gun", "autocannon", 2)
	pg.save_build("Burst")
	pg.revert()
	assert_eq(pg.pending()["gun"]["family"], "medium")
	assert_true(pg.recall(0))
	assert_eq(pg.pending()["gun"], {"family": "autocannon", "tier": 2})
	assert_eq(pg.gold(), 3000, "recall buys nothing")
	assert_true(pg.apply()["ok"])
	assert_eq(pg.gold(), 3000 - 90 - 190)
	pg.reset()
	assert_eq(pg.gold(), 3000)
	assert_eq(pg.owned_max_tier("gun", "autocannon"), 0)
	assert_eq(pg.saves().size(), 1, "the saved build survives the reset")
	assert_true(pg.recall(0))
	assert_eq(pg.pending()["gun"], {"family": "autocannon", "tier": 2})
	assert_eq(pg.equipped()["gun"], {"family": "medium", "tier": 0})


func test_new_gun_families_have_sound_data() -> void:
	var pg := _pg(ModularPlayground.MODE_SANDBOX)
	for slot in ["hull", "turret", "gun", "engine", "radio"]:
		for f in pg.families(slot):
			assert_ne(pg.family_desc(slot, f), "", "%s/%s has a desc" % [slot, f])
	for t in 6:
		var a := pg.part_info("gun", "autocannon", t)
		assert_gte(a["cp"], pg.part_info("gun", "light", t)["cp"], "autocannon cp is at least the light gun's")
		assert_lte(a["cp"], pg.part_info("gun", "medium", t)["cp"], "and at most the medium gun's")
		var h := pg.part_info("gun", "howitzer", t)
		assert_lte(absi(int(h["cp"]) - int(pg.part_info("gun", "heavy", t)["cp"])), 2, "howitzer cp is near the heavy gun's")
	# no real-world figures in the data or the descs
	var text := FileAccess.get_file_as_string(FIXTURE).to_lower()
	for bad in [" mm", "mm ", "calibre", "caliber", "rpm", "rounds per"]:
		assert_false(text.contains(bad), "no '%s' in the garage data" % bad)

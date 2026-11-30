extends GutTest
## The model of the tank pickers ([RosterPicker]): every family of the rosters per side and tier, planned ones flagged and not
## selectable, the configurations of built ones listed from the tank file (planned ones greyed), tank files outside the roster
## still offered; and the [LoadoutPanel] built from it.

const FIXTURE := "res://tests/fixtures/data_valid"

var _db: DataDB
var _fx: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	_fx = DataDB.new()
	assert_eq(_fx.load_dir(FIXTURE), PackedStringArray())


func _ids(list: Array[Dictionary]) -> Array:
	var out: Array = []
	for f in list:
		out.append(f["id"])
	return out


# --- the fixture roster: built, planned, outside the roster -------------------------------------------------------------

func test_built_and_planned_families_in_tier_order_with_off_roster_tanks_last() -> void:
	var fam := RosterPicker.families(_fx, "germany")
	assert_eq(_ids(fam), ["test_pz", "test_jagd", "test_family", "test_planned_heavy"], "roster order (tier, then file order)")
	var by_id: Dictionary = {}
	for f in fam:
		by_id[f["id"]] = f
	assert_true(by_id["test_family"]["built"] and by_id["test_family"]["selectable"])
	assert_eq(by_id["test_family"]["tier"], 3)
	assert_eq(by_id["test_family"]["name"], "Test family test_family", "a built family takes its name from the tank file")
	var planned: Dictionary = by_id["test_planned_heavy"]
	assert_false(planned["built"], "planned: true in the roster")
	assert_false(planned["selectable"])
	assert_eq(planned["name"], "Test planned heavy", "a planned family carries its own name")
	assert_eq(planned["tier"], 3)
	assert_true(RosterPicker.family_text(planned).ends_with("(later)"))
	assert_false(RosterPicker.family_text(by_id["test_family"]).contains("later"))


func test_planned_family_lists_its_configurations_not_selectable() -> void:
	var planned := RosterPicker.find(_fx, "test_planned_heavy")
	var configs: Array = planned["configurations"]
	assert_eq(configs.size(), 2)
	assert_eq(configs[0]["id"], "gun_a")
	assert_eq(configs[0]["role"], "heavy")
	for c: Dictionary in configs:
		assert_true(c["planned"], "%s is later" % c["id"])
		assert_false(c["selectable"])
	assert_true(RosterPicker.config_text(_fx, configs[0]).contains("(later)"))


func test_built_family_lists_the_configurations_of_its_tank_file() -> void:
	var fam := RosterPicker.find(_fx, "test_family")
	var ids: Array = []
	var selectable: Dictionary = {}
	for c: Dictionary in fam["configurations"]:
		ids.append(c["id"])
		selectable[c["id"]] = c["selectable"]
	assert_eq(ids, ["base", "heavy_turret", "casemate", "planned_support"], "file order, the planned configuration included")
	assert_true(selectable["base"] and selectable["heavy_turret"] and selectable["casemate"])
	assert_false(selectable["planned_support"], "a planned configuration of a built family is greyed")
	var text := RosterPicker.config_text(_fx, (fam["configurations"] as Array)[0])
	assert_true(text.contains("Base") and text.contains("medium"), text)
	assert_false(text.contains("later"))


func test_tank_without_configurations_has_its_one_stock_configuration() -> void:
	var fam := RosterPicker.find(_fx, "test_pz")
	assert_eq((fam["configurations"] as Array).size(), 1)
	assert_eq(fam["configurations"][0]["id"], "stock")
	assert_true(fam["configurations"][0]["selectable"])


func test_tank_file_outside_the_roster_is_still_offered() -> void:
	var roster: Dictionary = {"tiers": [{"tier": 2, "families": [{"id": "test_pz"}]}]}
	var fam := RosterPicker.families_of(_fx, "germany", roster)
	assert_eq(_ids(fam), ["test_pz", "test_jagd", "test_family"], "off-roster files follow, by tier then id")
	assert_true(fam[0]["in_roster"])
	assert_false(fam[1]["in_roster"])
	assert_true(fam[2]["built"] and fam[2]["selectable"])
	assert_eq(fam[2]["tier"], 3, "the tier of the file")
	assert_eq(_ids(RosterPicker.families_of(_fx, "germany", {})), ["test_jagd", "test_pz", "test_family"], "no roster: just the files")


func test_a_family_listed_twice_or_a_built_entry_without_a_file_is_skipped() -> void:
	var roster: Dictionary = {"tiers": [
		{"tier": 2, "families": [{"id": "test_pz"}, {"id": "ghost"}]},
		{"tier": 3, "families": [{"id": "test_pz"}]},
	]}
	var fam := RosterPicker.families_of(_fx, "germany", roster)
	assert_eq(fam.filter(func(f: Dictionary) -> bool: return f["id"] == "test_pz").size(), 1)
	assert_eq(fam.filter(func(f: Dictionary) -> bool: return f["id"] == "ghost").size(), 0)


func test_families_at_filters_one_tier_of_one_side() -> void:
	assert_eq(_ids(RosterPicker.families_at(_fx, "germany", 2)), ["test_pz", "test_jagd"])
	assert_eq(_ids(RosterPicker.families_at(_fx, "germany", 3)), ["test_family", "test_planned_heavy"])
	assert_eq(RosterPicker.families_at(_fx, "germany", 0).size(), 0)
	assert_eq(_ids(RosterPicker.all_families(_fx)).filter(func(id: String) -> bool: return id == "test_sherman"), ["test_sherman"])
	assert_eq(RosterPicker.all_families(_fx)[0]["side"], "allies", "allies first")


# --- the real rosters ----------------------------------------------------------------------------------------------------

func test_every_roster_family_of_the_data_is_listed_built_or_planned() -> void:
	for side in ["germany", "allies"]:
		var roster: Dictionary = _db.roster(side)
		var listed := RosterPicker.families(_db, side)
		var by_id: Dictionary = {}
		for f in listed:
			by_id[f["id"]] = f
		for t: Dictionary in roster["tiers"]:
			for e: Dictionary in t["families"]:
				var id := str(e["id"])
				assert_true(by_id.has(id), "%s family %s is listed" % [side, id])
				var f: Dictionary = by_id[id]
				assert_eq(f["tier"], int(t["tier"]), "%s tier" % id)
				var planned := e.get("planned") is bool and bool(e["planned"])
				assert_eq(f["built"], not planned, "%s: built = not planned" % id)
				assert_eq(f["selectable"], f["built"])
				if f["built"]:
					assert_true(_db.has_tank(id), "%s has a tank file" % id)
				assert_gt((f["configurations"] as Array).size(), 0, "%s lists its configurations" % id)
				for c: Dictionary in f["configurations"]:
					if planned:
						assert_true(c["planned"] and not c["selectable"], "%s / %s" % [id, c["id"]])


func test_tiers_zero_to_two_are_listed_for_both_sides_and_old_duel_tanks_stay() -> void:
	for side in ["germany", "allies"]:
		for tier in 3:
			assert_gt(RosterPicker.families_at(_db, side, tier).size(), 0, "%s has a family at tier %d" % [side, tier])
	for id in ["pz4h", "tiger1", "pz4g", "m4_75"]:
		assert_false(RosterPicker.find(_db, id).is_empty(), "%s is offered" % id)
		assert_true(RosterPicker.find(_db, id)["built"])
	assert_false(RosterPicker.find(_db, "pz4h")["in_roster"], "pz4h is a Phase 1 file, not in the roster")


func test_every_built_configuration_of_the_data_is_selectable_in_the_sandbox() -> void:
	for f in RosterPicker.all_families(_db):
		if not f["built"]:
			continue
		for c: Dictionary in f["configurations"]:
			if c["selectable"]:
				var seat := SandboxSettings.Seat.new()
				SandboxSettings.set_tank(_db, seat, str(f["id"]))
				assert_true(SandboxSettings.set_configuration(_db, seat, str(c["id"])), "%s / %s" % [f["id"], c["id"]])
				assert_gt(SandboxSettings.guns(_db, seat.tank_id, seat.configuration).size(), 0, "%s / %s has a gun" % [f["id"], c["id"]])
			else:
				var seat2 := SandboxSettings.Seat.new()
				SandboxSettings.set_tank(_db, seat2, str(f["id"]))
				assert_false(SandboxSettings.set_configuration(_db, seat2, str(c["id"])), "%s / %s is planned" % [f["id"], c["id"]])


# --- the panel built from it ---------------------------------------------------------------------------------------------

func test_loadout_panel_greys_planned_families_and_configurations() -> void:
	var seat := SandboxSettings.Seat.new()
	SandboxSettings.set_tank(_fx, seat, "test_family")
	var panel: LoadoutPanel = autofree(LoadoutPanel.new())
	add_child(panel)
	panel.setup(_fx, "T", seat, 300.0, 14, _fx_menu())
	var tank := panel._tank
	var disabled: Dictionary = {}
	for i in tank.item_count:
		disabled[String(tank.get_item_metadata(i))] = tank.is_item_disabled(i)
	assert_true(disabled.has("test_planned_heavy"), "the planned family is listed")
	assert_true(disabled["test_planned_heavy"], "and greyed")
	assert_false(disabled["test_family"])
	assert_false(disabled["test_pz"])
	var cfg := panel._config
	var flags: Dictionary = {}
	for i in cfg.item_count:
		flags[String(cfg.get_item_metadata(i))] = cfg.is_item_disabled(i)
	assert_true(flags["planned_support"], "a planned configuration is greyed")
	assert_false(flags["casemate"])
	assert_eq(tank.get_item_text(tank.selected).contains("test_family") or tank.get_item_text(tank.selected).contains("Test family"), true)


func _fx_menu() -> Dictionary:
	return {"seed_color": [0.6, 0.6, 0.6, 1.0]}

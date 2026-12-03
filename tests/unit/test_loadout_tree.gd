extends GutTest
## The upgrade-tree loadout in the sandbox and the batch (`tu-flip`): the hull step and round selectors of [LoadoutPanel] / [SandboxSettings]
## (lists, refresh on a gun change, the pick reaches the seat loadout and the built tank), the `hull` / `ammo` CLI keys, and the `full` loadout
## (last hull step + the line's upgrade gun + default round) of [TankConfigs.full_loadout] / [DuelBatch.resolve_loadout] / `batch.gd`.

const BATCH: GDScript = preload("res://tools/batch.gd")

var _live: DataDB   # live data on purpose: `full` is checked for every roster tank
var _tree: DataDB   # the snapshot with a full tree on pz2 (EconomyTestUtil.hull_db): 3 hulls, ap_tungsten on its guns


func before_all() -> void:
	_live = EconomyTestUtil.load_db()
	_tree = EconomyTestUtil.hull_db()


func after_all() -> void:
	EconomyTestUtil.cleanup()


func _seat(db: DataDB, tank: String) -> SandboxSettings.Seat:
	var seat := SandboxSettings.Seat.new()
	SandboxSettings.set_tank(db, seat, tank)
	return seat


# --- lists and setters ---------------------------------------------------------------------------------------------

func test_hull_steps_and_rounds_come_from_the_tank_data() -> void:
	var steps := SandboxSettings.hull_steps(_tree, "pz2")
	assert_eq(steps.size(), 3)
	assert_eq(steps[0], {"id": "hull_1", "name": "Early hull", "step": 1})
	assert_eq(steps[2]["id"], "hull_3")
	assert_eq(SandboxSettings.hull_steps(_tree, "stuart").size(), 0, "a tank without hulls has none")
	assert_eq(SandboxSettings.round_ids(_tree, "pz2", "gun_20", "kwk38_l55_20"), PackedStringArray(["ap_tungsten"]))
	assert_eq(SandboxSettings.round_ids(_tree, "pz2", "gun_20", "kwk36_l45_37"), PackedStringArray(["ap_tungsten", "he_big"]))
	assert_eq(SandboxSettings.round_name(_tree, "kwk38_l55_20", "ap_tungsten"), "Tungsten core", "the data name, not the upper-cased id")
	assert_eq(SandboxSettings.round_name(_tree, "kwk36_l45_37", "he_big"), "HE", "no data name: the kind in capitals, not the id")
	assert_eq(SandboxSettings.round_name(_tree, "kwk38_l55_20"), "AP", "the default round of a gun without a name: its kind in capitals")
	var ch := SandboxSettings.choices(_tree, "pz2", "gun_20", "kwk36_l45_37")
	assert_eq((ch["hulls"] as Array).size(), 3)
	assert_eq(ch["rounds"], PackedStringArray(["ap_tungsten", "he_big"]))


func test_hull_and_round_setters_refuse_what_the_tank_does_not_have() -> void:
	var seat := _seat(_tree, "pz2")
	assert_true(SandboxSettings.set_hull(_tree, seat, "hull_2"))
	assert_eq(seat.hull, "hull_2")
	assert_false(SandboxSettings.set_hull(_tree, seat, "hull_9"), "unknown step")
	assert_eq(seat.hull, "hull_2", "unchanged")
	assert_true(SandboxSettings.set_hull(_tree, seat, "hull_1"))
	assert_eq(seat.hull, "", "step 1 is the plain tank")
	assert_true(SandboxSettings.set_ammo(_tree, seat, "ap_tungsten"))
	assert_false(SandboxSettings.set_ammo(_tree, seat, "he_big"), "he_big is a round of the 37 mm entry, not of the fitted 20 mm")
	assert_eq(seat.ammo, "ap_tungsten")
	assert_true(SandboxSettings.set_ammo(_tree, seat, ""))
	assert_eq(seat.ammo, "", "back to the default round")
	assert_false(SandboxSettings.set_hull(_live, _seat(_live, "pz4h"), "hull_2"), "a tank without hulls refuses any step")


func test_changing_the_gun_refreshes_the_round_list_and_drops_the_round() -> void:
	var seat := _seat(_tree, "pz2")
	assert_true(SandboxSettings.set_ammo(_tree, seat, "ap_tungsten"))
	assert_true(SandboxSettings.set_gun(_tree, seat, "kwk36_l45_37"))
	assert_eq(seat.ammo, "", "the round belonged to the old gun")
	assert_eq(SandboxSettings.round_ids(_tree, "pz2", seat.configuration, seat.gun), PackedStringArray(["ap_tungsten", "he_big"]))
	assert_true(SandboxSettings.set_ammo(_tree, seat, "he_big"))
	assert_true(SandboxSettings.set_gun(_tree, seat, "kwk36_l45_37"), "picking the fitted gun again")
	assert_eq(seat.ammo, "he_big", "...keeps its round")
	assert_true(SandboxSettings.set_configuration(_tree, seat, "gun_37"))
	assert_eq(seat.ammo, "", "a configuration change loads the default round")
	seat.hull = "hull_2"
	assert_true(SandboxSettings.set_configuration(_tree, seat, "gun_20"))
	assert_eq(seat.hull, "hull_2", "the hull step stays")


func test_set_loadout_takes_hull_and_ammo_and_checks_them() -> void:
	var seat := _seat(_tree, "pz2")
	var lo := {"configuration": "gun_20", "gun": "kwk38_l55_20", "hull": "hull_3", "ammo": "ap_tungsten"}
	assert_eq(SandboxSettings.set_loadout(_tree, seat, lo), PackedStringArray())
	assert_eq(seat.loadout(), lo, "hull and ammo are in the seat's loadout")
	var bad := SandboxSettings.set_loadout(_tree, seat, {"hull": "nope"})
	assert_false(bad.is_empty())
	assert_eq(seat.hull, "hull_3", "unchanged on a problem")
	assert_false(SandboxSettings.set_loadout(_tree, seat, {"ammo": "he_big"}).is_empty(), "a round the fitted gun cannot load")
	var dup := seat.duplicate_seat()
	assert_eq(dup.loadout(), lo, "duplicate keeps hull and ammo")
	assert_eq(SandboxSettings.set_loadout(_tree, seat, {}), PackedStringArray(), "an empty loadout = the plain tank")
	assert_eq(seat.loadout(), {"configuration": "gun_20", "gun": "kwk38_l55_20"})


func test_the_cli_arg_merges_hull_and_ammo_over_the_default_loadout() -> void:
	var seat := _seat(_live, "pz4g")
	assert_eq(SandboxSettings.set_loadout_arg(_live, seat, {"hull": "hull_3"}), PackedStringArray())
	assert_eq(seat.hull, "hull_3")
	assert_eq(seat.configuration, SandboxSettings.default_loadout(_live, "pz4g").get("configuration", TankConfigs.stock_id(_live.tank("pz4g"))),
		"the default configuration stays")
	assert_eq(SandboxSettings.set_loadout_arg(_live, seat, {"configuration": "long_75", "gun": "kwk40_l48", "ammo": "apcr"}), PackedStringArray())
	assert_eq(seat.ammo, "apcr")
	assert_eq(seat.hull, "", "a configuration / gun arg replaces the whole default loadout")
	assert_eq(SandboxSettings.set_loadout_arg(_live, seat, {"full": true}), PackedStringArray())
	assert_eq(seat.loadout(), {"configuration": "long_75", "gun": "kwk40_l48", "hull": "hull_3"}, "`full` in the duel arg")


# --- the seat reaches the match (the old `--loadout-player hull=` bug: the seat dropped hull and ammo) -------------------

func test_the_picked_hull_and_round_reach_the_built_tank() -> void:
	var s := SandboxSettings.defaults(_tree)
	SandboxSettings.set_tank(_tree, s.player, "pz2")
	var plain_hp := 0
	for step: String in ["", "hull_2"]:
		SandboxSettings.set_hull(_tree, s.player, step)
		SandboxSettings.set_gun(_tree, s.player, "kwk38_l55_20")
		SandboxSettings.set_ammo(_tree, s.player, "ap_tungsten" if step != "" else "")
		var setup := MatchSetup.new()
		setup.map_id = "duel_arena"
		setup.start = "headon"
		s.apply_to_setup(setup)
		assert_eq(Match.check_setup(_tree, setup), PackedStringArray())
		var m := Match.new(_tree, setup, 1)
		var t := m.state.tanks[0]
		if step == "":
			plain_hp = t.max_hp
			assert_eq(t.def.gun.default_ammo, "ap")
		else:
			assert_eq(setup.seats[0]["loadout"]["hull"], "hull_2")
			assert_eq(t.max_hp, 440, "hull step 2's HP, not step 1's")
			assert_gt(t.max_hp, plain_hp)
			assert_eq(t.def.gun.default_ammo, "ap_tungsten", "the round is loaded")
			var mm := EconomyTestUtil.new_match(_tree, [[0, "pz2", s.player.loadout()], [1, "stuart"]])   # a match with an economy: owns steps 1..2
			var fam := mm.state.tanks[0].econ.family("pz2")
			assert_eq(fam.hull_step, 1, "a seat set up on step 2 owns steps 1..2")
			assert_eq(mm.state.tanks[0].def.max_hp, 440)


func test_readout_shows_the_round_name_and_the_hull() -> void:
	var seat := _seat(_tree, "pz2")
	SandboxSettings.set_hull(_tree, seat, "hull_2")
	SandboxSettings.set_ammo(_tree, seat, "ap_tungsten")
	var text := SandboxSettings.tank_readout(_tree, seat)
	assert_true(text.contains("Round: Tungsten core"), text)
	assert_true(text.contains("Hull: step 2 of 3, Bolted plates"), text)
	assert_false(text.contains("AP_TUNGSTEN"), "no upper-cased id")
	assert_true(text.contains("HP 440"), "the readout composes the hull step")
	assert_true(SandboxSettings.round_line(_tree, "kwk38_l55_20", "ap_tungsten").begins_with("Tungsten core: pen 52"))
	var old := _seat(EconomyTestUtil.snapshot_db(), "pz4g")
	assert_true(SandboxSettings.tank_readout(EconomyTestUtil.snapshot_db(), old).contains("Kit: "), "a tank without hulls keeps the kit / engine lines")


# --- the panel -----------------------------------------------------------------------------------------------------------

func _panel(db: DataDB, seat: SandboxSettings.Seat) -> LoadoutPanel:
	var panel: LoadoutPanel = autofree(LoadoutPanel.new())
	add_child(panel)
	panel.setup(db, "T", seat, 400.0, 14, {"seed_color": [0.6, 0.6, 0.6, 1.0]})
	return panel


func _metas(o: OptionButton) -> PackedStringArray:
	var out := PackedStringArray()
	for i in o.item_count:
		out.append(String(o.get_item_metadata(i)))
	return out


func test_panel_lists_hulls_and_rounds_for_a_tree_tank_and_hides_kit_and_engine() -> void:
	var seat := _seat(_tree, "pz2")
	var p := _panel(_tree, seat)
	assert_true(p._hull.visible and p._round.visible)
	assert_false(p._kit.visible or p._engine.visible, "kit / engine are gone for a tree tank")
	assert_eq(_metas(p._hull), PackedStringArray(["hull_1", "hull_2", "hull_3"]))
	assert_eq(p._hull.get_item_text(1), "2. Bolted plates", "the hull option shows the step name")
	assert_eq(_metas(p._round), PackedStringArray(["", "ap_tungsten"]), "the default round + the unlockable one")
	assert_true(p._round.get_item_text(0).begins_with("AP"))
	assert_true(p._round.get_item_text(1).begins_with("Tungsten core"), p._round.get_item_text(1))
	assert_false(p._round.get_item_text(1).contains("AP_TUNGSTEN"))
	# a hull pick reaches the seat
	p._hull.select(2)
	p._hull.item_selected.emit(2)
	assert_eq(seat.hull, "hull_3")
	p._round.select(1)
	p._round.item_selected.emit(1)
	assert_eq(seat.ammo, "ap_tungsten")
	await get_tree().process_frame
	assert_eq(p._hull.selected, 2)
	assert_eq(p._round.selected, 1)
	# changing the gun refreshes the round list
	assert_true(_metas(p._gun).has("kwk36_l45_37"), "gun_20 carries the 20 mm and the 37 mm on one line")
	SandboxSettings.set_gun(_tree, seat, "kwk36_l45_37")
	p.refresh()
	assert_eq(_metas(p._round), PackedStringArray(["", "ap_tungsten", "he_big"]))
	assert_eq(p._round.selected, 0, "the round went back to the default with the gun")


func test_panel_keeps_kit_and_engine_for_a_tank_with_them() -> void:
	var snap := EconomyTestUtil.snapshot_db()
	var seat := _seat(snap, "pz4g")
	var p := _panel(snap, seat)
	assert_true(p._kit.visible and p._engine.visible, "the snapshot family has kits and engines")
	assert_false(p._hull.visible, "no hull steps on snapshot data")
	assert_false(p._round.visible, "no unlockable rounds either")


# --- `full` ----------------------------------------------------------------------------------------------------------------

func test_full_loadout_is_last_hull_upgrade_gun_and_default_round() -> void:
	assert_eq(TankConfigs.full_loadout(_live.tank("pz4g")), {"configuration": "long_75", "gun": "kwk40_l48", "hull": "hull_3"},
		"the upgrade is a configuration with slot upgrade")
	assert_eq(TankConfigs.full_loadout(_live.tank("m10")), {"configuration": "gun_3in", "gun": "qf17", "hull": _last_hull(_live, "m10")},
		"the upgrade is an entry of the stock configuration")
	var pz4h := TankConfigs.full_loadout(_live.tank("pz4h"))
	assert_eq(pz4h.get("gun"), _live.tank("pz4h").get("gun"), "no upgrade: the stock gun")
	assert_false(pz4h.has("hull"), "no hulls: no hull key")
	assert_false(pz4h.has("ammo"), "the default round: no ammo key")


func _last_hull(db: DataDB, tank: String) -> String:
	var steps := TankConfigs.hulls(db.tank(tank))
	return str((steps[steps.size() - 1] as Dictionary)["id"])


func test_full_is_valid_for_every_roster_tank() -> void:
	var n := 0
	for tank_id in _live.tank_ids():
		var lo := DuelBatch.resolve_loadout(_live, tank_id, {"full": true})
		assert_false(lo.has("full"), "%s: the marker is expanded" % tank_id)
		assert_eq(TankDef.check_loadout(_live, tank_id, lo), PackedStringArray(), "%s: full is valid" % tank_id)
		var steps := TankConfigs.hulls(_live.tank(tank_id))
		if not steps.is_empty():
			assert_eq(lo["hull"], _last_hull(_live, tank_id), "%s: the last hull step" % tank_id)
		var def := TankDef.compose(_live, tank_id, lo, SandboxSettings.readout_rules(_live))
		assert_gt(def.max_hp, 0)
		n += 1
	assert_gt(n, 15, "the whole roster was walked")


func test_explicit_keys_win_over_full_and_the_marker_never_names_a_foreign_gun() -> void:
	var lo := DuelBatch.resolve_loadout(_live, "pz4g", {"full": true, "ammo": "apcr"})
	assert_eq(lo, {"configuration": "long_75", "gun": "kwk40_l48", "hull": "hull_3", "ammo": "apcr"})
	assert_eq(TankDef.check_loadout(_live, "pz4g", lo), PackedStringArray())
	var hull1 := DuelBatch.resolve_loadout(_live, "pz4g", {"full": true, "hull": "hull_1"})
	assert_eq(hull1["hull"], "hull_1", "explicit wins")
	var other := DuelBatch.resolve_loadout(_live, "pz4g", {"full": true, "configuration": "short_75"})
	assert_false(other.has("gun") and other["gun"] == "kwk40_l48", "the full gun is dropped for another configuration")
	assert_eq(TankDef.check_loadout(_live, "pz4g", other), PackedStringArray())
	assert_eq(DuelBatch.resolve_loadout(_live, "pz4g", {"gun": "x"}), {"gun": "x"}, "without the marker the loadout is untouched")
	assert_eq(DuelBatch.resolve_loadout(_live, "no_such_tank", {"full": true}), {}, "an unknown tank: no crash, the checks report it")


# --- batch option parsing ---------------------------------------------------------------------------------------------------

func test_batch_parses_hull_ammo_full_and_fresh() -> void:
	var batch: GDScript = BATCH
	assert_eq(batch._loadout_error("hull=hull_2,ammo=apcr"), "")
	assert_eq(batch.parse_loadout("configuration=long_75,gun=kwk40_l48,hull=hull_2,ammo=apcr"),
		{"configuration": "long_75", "gun": "kwk40_l48", "hull": "hull_2", "ammo": "apcr"})
	assert_eq(batch._loadout_error("full"), "")
	assert_eq(batch.parse_loadout("full"), {"full": true})
	assert_eq(batch._loadout_error("full,ammo=apcr"), "")
	assert_eq(batch.parse_loadout("full,ammo=apcr"), {"full": true, "ammo": "apcr"})
	assert_eq(batch._loadout_error("fresh"), "")
	assert_eq(batch.parse_loadout("fresh"), {})
	assert_ne(batch._loadout_error("full,full"), "", "twice")
	assert_ne(batch._loadout_error("fresh,gun=a"), "", "fresh takes no keys")
	assert_ne(batch._loadout_error("gun=a,fresh"), "")
	assert_ne(batch._loadout_error("hull="), "", "an empty id")
	assert_ne(batch._loadout_error("hul=hull_2"), "", "unknown key")
	var parsed: Dictionary = BATCH.parse(["duel", "--a", "pz4g", "--b", "m4_75", "--loadout-a", "full", "--loadout-b", "fresh"])
	assert_false(parsed.has("error"), str(parsed.get("error")))
	var opts: Dictionary = BATCH.duel_options(parsed["opts"])
	assert_eq(opts["loadout_a"], {"full": true})
	assert_eq(opts["loadout_b"], {})


func test_a_full_loadout_reaches_the_batch_match() -> void:
	var o := {"a": "pz4g", "b": "m4_75", "seed": 7, "start": "headon", "level_a": "normal", "level_b": "normal", "max_s": 20, "swap": false,
		"loadout_a": {"full": true}}
	assert_eq(DuelBatch.check(_live, o), PackedStringArray())
	var r := DuelBatch.run_one(_live, o, 0)
	assert_eq(r["loadout_a"]["hull"], "hull_3", "the line records the resolved loadout")
	assert_eq(r["loadout_a"]["configuration"], "long_75")
	assert_eq(r["loadout_b"]["hull"], "", "no loadout: step 1")
	o["loadout_a"] = {"hull": "hull_9"}
	assert_false(DuelBatch.check(_live, o).is_empty(), "an unknown hull is reported")

extends GutTest
## Composition of the upgrade tree (progression overhaul 1b-1d part B; sim/tank/tank_def.gd `compose`, gun_def.gd, tank_configs.gd, core/match.gd `def_key`):
## round id -> kind, the loadout keys `hull` / `ammo`, the hull step layer (replaces the family's values, falls back to the family and never to the
## step before), the reload share, the loaded round, the deployed def, shared defs never mutated.
## Data: `tests/fixtures/data_valid` (`test_tree`: hp 500, front 80 mm / 15 deg, side 30, speed 9 / 3, accel 2, turn 35 / 25 deg/s, traverse 24, reload_mult
## 1.1, three hull steps; `test_gun_a`: reload 4, damage 100, rounds `ap` 95 mm, `ap_tungsten` 130 mm x0.9, `he`), edited per test where it says so.

const FIXTURE := "res://tests/fixtures/data_valid"

var _db: DataDB
var _rules: SimRules


func before_each() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir(FIXTURE), PackedStringArray())
	_rules = SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _def(loadout: Dictionary = {}, db: DataDB = null, deployed: bool = false) -> TankDef:
	var d := db if db != null else _db
	return TankDef.compose(d, "test_tree", loadout, SimRules.from_dicts(d.rules("sim"), d.rules("armour")), 1.0, {}, null, deployed)


## The fixture with a gun file edit (`mutate` gets the dictionary of `guns/test_gun_a.json`) and an optional tank edit.
func _edited(gun_edit: Callable, tank_edit: Callable = Callable()) -> DataDB:
	return EconomyTestUtil.fixture_edited_db(func(files: Dictionary) -> void:
		if gun_edit.is_valid():
			gun_edit.call(files["guns/test_gun_a.json"])
		if tank_edit.is_valid():
			tank_edit.call(files["tanks/allies/test_tree.json"]))


# --- round id -> kind ---------------------------------------------------------------------------------------------

func test_a_round_has_its_id_kind_and_name_from_the_data() -> void:
	var g := _def().gun
	var ap := g.ammo_def("ap")
	assert_eq([ap.id, ap.kind, ap.name], ["ap", "ap", "AP shot"], "data name")
	var tungsten := g.ammo_def("ap_tungsten")
	assert_eq([tungsten.id, tungsten.kind, tungsten.name], ["ap_tungsten", "ap", "Tungsten-core shot"])
	var he := g.ammo_def("he")
	assert_eq([he.kind, he.name], ["he", "HE"], "no name: the kind in capitals")


func test_kind_of_unknown_ids_and_the_apcr_alias() -> void:
	var db := _edited(func(g: Dictionary) -> void:
		(g["ammo"] as Dictionary)["apcr"] = {"pen_mm": 120, "damage_mult": 1.0})
	var g := _def({}, db).gun
	assert_eq(g.kind_of("apcr"), "ap", "apcr is an AP round")
	assert_eq(g.kind_of("ap_tungsten"), "ap")
	assert_eq(g.kind_of("he"), "he")
	assert_eq(g.kind_of("heat"), "heat", "a kind name the gun has no round for is its own kind")
	assert_eq(g.kind_of("smoke"), "smoke", "the smoke shell stays smoke")
	assert_eq(g.kind_of("something_else"), "ap", "any other unknown id: ap")
	assert_eq(g.kind_of(), "ap", "'' = the loaded round")
	assert_eq(g.round_name("something_else"), "AP")
	assert_eq(g.round_name("ap_tungsten"), "Tungsten-core shot")
	assert_eq(g.round_name(), "AP shot")


func test_pen_and_damage_of_a_round_by_id_and_the_loaded_round_when_empty() -> void:
	var g := _def().gun
	assert_eq(g.pen_of("ap"), 95.0)
	assert_eq(g.pen_of("ap_tungsten"), 130.0)
	assert_almost_eq(g.base_damage("ap_tungsten"), 90.0, 1e-9)
	assert_eq(g.pen_of(), 95.0, "'' = default_ammo")
	assert_eq(g.pen_of("nope"), 0.0, "unknown round: 0")


func test_the_deployed_gun_keeps_round_kinds() -> void:
	var db := _deployable()
	var d := _def({}, db, true)
	assert_true(d.gun.deployed)
	assert_eq(d.gun.kind_of("ap_tungsten"), "ap")
	assert_eq(d.gun.round_name("ap_tungsten"), "Tungsten-core shot")


## The fixture with a `deployed` block on `test_gun_a` (no splash: the block's default round is not HE).
func _deployable() -> DataDB:
	return _edited(func(g: Dictionary) -> void:
		g["deployed"] = {"max_range_m": 100, "min_range_m": 20, "max_elevation_deg": 45, "high_arc": false, "damage_mult": 0.5, "reload_mult": 1.5,
				"splash_radius_m": 0, "splash_damage_frac": 0, "dispersion_m_per_100m": 4, "reveal_s": 5})


# --- hull steps -----------------------------------------------------------------------------------------------------

func test_without_a_hull_key_the_tank_is_on_step_one() -> void:
	var d := _def()
	assert_eq(d.max_hp, 500)
	assert_eq(d.plate("front"), Vector2(80.0, deg_to_rad(15.0)))
	assert_eq(d.roof_mm, 12.0)
	assert_eq(d.hull_width_m, 2.9)
	assert_eq(d.loadout["hull"], "")
	assert_eq(d.loadout["ammo"], "")
	var one := _def({"hull": "early"})
	assert_eq(one.max_hp, 500, "step 1 carries no stats: the family's")
	assert_eq(one.plate("front"), d.plate("front"))
	assert_eq(one.loadout["hull"], "early")


func test_a_hull_step_sets_armour_hp_mobility_shape_and_parts_as_the_data_says() -> void:
	var d := _def({"hull": "applique"})
	assert_eq(d.max_hp, 560)
	assert_eq(d.plate("front"), Vector2(90.0, deg_to_rad(15.0)))
	assert_eq(d.plate("side"), Vector2(35.0, 0.0))
	assert_eq(d.plate("rear"), Vector2(20.0, deg_to_rad(10.0)))
	assert_eq(d.roof_mm, 12.0)
	assert_almost_eq(d.max_fwd_mps, 9.0 * 0.97, 1e-9)
	assert_almost_eq(d.max_rev_mps, 3.0 * 0.97, 1e-9, "speed_mult scales both top speeds")
	assert_almost_eq(d.accel_mps2, 2.0 * 0.95, 1e-9)
	assert_almost_eq(d.turn_rad_s, deg_to_rad(35.0), 1e-9, "no turn_mult in the step: the family's")
	assert_almost_eq(d.traverse_rad_s, deg_to_rad(24.0), 1e-9)
	assert_eq(d.hull_width_m, 3.0, "shape.hull.width_m replaced")
	assert_eq(d.hull_length_m, 6.0, "the other shape keys stay the family's")
	assert_eq(d.turret_length_m, 2.5)
	assert_eq(Array(d.model_parts), ["side_plates"])
	assert_eq(d.model_hull, "")
	var late := _def({"hull": "late"})
	assert_eq(late.max_hp, 620)
	assert_eq(late.plate("front"), Vector2(100.0, deg_to_rad(20.0)))
	assert_eq(late.roof_mm, 15.0)
	assert_almost_eq(late.max_fwd_mps, 9.0 * 0.94, 1e-9)
	assert_almost_eq(late.turn_rad_s, deg_to_rad(35.0 * 0.95), 1e-9)
	assert_almost_eq(late.turn_moving_rad_s, deg_to_rad(25.0 * 0.95), 1e-9)
	assert_almost_eq(late.traverse_rad_s, deg_to_rad(24.0 * 0.9), 1e-9)
	assert_eq(late.turret_length_m, 2.7)
	assert_eq(late.barrel_length_m, 3.2, "shape.muzzle.barrel_length_m of the step")
	assert_eq(late.model_hull, "test_late")
	assert_eq(late.model_turret, "", "a null model turret is the base part")
	assert_eq(Array(late.model_parts), ["side_plates", "spaced_armour"])


func test_a_step_falls_back_to_the_family_not_to_the_step_before() -> void:
	var db := _edited(Callable(), func(t: Dictionary) -> void:
		var late: Dictionary = (t["hulls"] as Array)[2]
		for key: String in ["hp", "armour", "mobility", "shape", "model_parts", "model"]:
			late.erase(key))
	var d := _def({"hull": "late"}, db)
	assert_eq(d.max_hp, 500, "step 2 had HP 560: step 3 without hp is the family's 500, not 560")
	assert_eq(d.plate("front"), Vector2(80.0, deg_to_rad(15.0)), "not step 2's 90 mm")
	assert_eq(d.roof_mm, 12.0)
	assert_eq(d.max_fwd_mps, 9.0, "not step 2's speed penalty")
	assert_eq(d.accel_mps2, 2.0)
	assert_eq(d.hull_width_m, 2.9, "not step 2's 3.0 m")
	assert_eq(d.barrel_length_m, 3.0)
	assert_eq(d.model_parts.size(), 0)
	assert_eq(d.model_hull, "")


func test_a_hull_step_works_with_the_configuration_gun_and_kit_layers() -> void:
	var d := _def({"configuration": "gun_heat", "gun": "test_gun_heat", "hull": "applique"})
	assert_eq(d.max_hp, 560)
	assert_eq(d.gun.id, "test_gun_heat")
	assert_eq(d.role, "medium")
	assert_eq(d.ability_e, _def({"configuration": "gun_heat", "gun": "test_gun_heat"}).ability_e, "the hull step does not touch the E ability")


func test_the_hull_step_wins_over_the_gun_shape_override() -> void:
	var db := _edited(func(g: Dictionary) -> void:
		g["shape_override"] = {"hull": {"width_m": 2.5}})
	assert_eq(_def({}, db).hull_width_m, 2.5, "the gun's override alone")
	assert_eq(_def({"hull": "applique"}, db).hull_width_m, 3.0, "order gun -> hull step: the step wins")
	assert_eq(_def({"hull": "early"}, db).hull_width_m, 2.5, "a step without a shape leaves the gun's")


func test_composing_does_not_mutate_the_data_or_leak_between_defs() -> void:
	var before := JSON.stringify(_db.tank("test_tree"))
	var late := _def({"hull": "late", "ammo": "ap_tungsten"})
	var plain := _def()
	var applique := _def({"hull": "applique"})
	assert_eq(JSON.stringify(_db.tank("test_tree")), before, "the db tank is untouched")
	assert_eq(plain.max_hp, 500, "a def composed after a hull def is the plain one")
	assert_eq(plain.gun.default_ammo, "ap")
	assert_eq(applique.max_hp, 560)
	assert_eq(late.max_hp, 620)
	assert_ne(plain.gun, late.gun, "every compose has its own gun object")


# --- the reload share -----------------------------------------------------------------------------------------------

func test_the_family_reload_mult_scales_the_gun_reload() -> void:
	assert_almost_eq(_def().gun.reload_s, 4.0 * 1.1, 1e-9, "test_tree reload_mult 1.1")
	var pz := TankDef.compose(_db, "test_pz", {}, _rules)
	assert_eq(pz.gun.reload_s, float(_db.gun("test_gun_a")["reload_s"]), "a tank without reload_mult: the gun's own")


func test_a_configuration_reload_mult_beats_the_family() -> void:
	var db := _edited(Callable(), func(t: Dictionary) -> void:
		for c: Dictionary in t["configurations"]:
			if c["id"] == "gun_heat":
				c["reload_mult"] = 0.8)
	assert_almost_eq(_def({"configuration": "gun_heat", "gun": "test_gun_heat"}, db).gun.reload_s, 6.0 * 0.8, 1e-9, "the configuration's 0.8, not x1.1")
	assert_almost_eq(_def({}, db).gun.reload_s, 4.0 * 1.1, 1e-9, "the other configuration keeps the family's")


func test_the_reload_share_is_the_magazine_reload_not_the_burst_interval() -> void:
	var db := _edited(func(g: Dictionary) -> void:
		g["magazine"] = {"rounds": 4, "interval_s": 0.5})
	var g := _def({}, db).gun
	assert_eq(g.mag_rounds, 4)
	assert_almost_eq(g.reload_s, 4.0 * 1.1, 1e-9)
	assert_eq(g.mag_interval_s, 0.5, "the interval between two rounds is not scaled")


func test_the_deployed_def_gets_the_same_layers() -> void:
	var db := _deployable()
	var mobile := _def({"hull": "late", "ammo": "ap_tungsten"}, db)
	var dep := _def({"hull": "late", "ammo": "ap_tungsten"}, db, true)
	assert_false(mobile.gun.deployed)
	assert_true(dep.gun.deployed)
	assert_eq(dep.max_hp, 620, "the same hull step")
	assert_eq(dep.plate("front"), mobile.plate("front"))
	assert_eq(dep.max_fwd_mps, mobile.max_fwd_mps)
	assert_almost_eq(dep.gun.reload_s, 4.0 * 1.5 * 1.1, 1e-9, "the block's reload_mult x the tank's share")
	assert_eq(dep.gun.default_ammo, "ap_tungsten", "the loaded round, the deployed gun has it")
	assert_almost_eq(dep.gun.base_damage(), 100.0 * 0.5 * 0.9, 1e-9, "round multiplier on the gun damage (the block's damage_mult is in `damage`)")


# --- ammunition ---------------------------------------------------------------------------------------------------

func test_the_ammo_loadout_key_loads_that_round() -> void:
	var plain := _def().gun
	var tungsten := _def({"ammo": "ap_tungsten"}).gun
	assert_eq(plain.default_ammo, "ap")
	assert_eq(tungsten.default_ammo, "ap_tungsten")
	assert_eq(tungsten.pen_of(), 130.0)
	assert_almost_eq(tungsten.base_damage(), 90.0, 1e-9)
	assert_eq(_def({"ammo": "ap_tungsten"}).loadout["ammo"], "ap_tungsten")
	var rules := _rules.armour
	var d := _def()
	var e_plain := Armour.expected(plain, 0.0, d, "front", 0.0, rules)
	var e_tungsten := Armour.expected(tungsten, 0.0, d, "front", 0.0, rules)
	assert_gt(float(e_tungsten["r"]), float(e_plain["r"]), "more penetration against the same plate")
	var named := Armour.expected(plain, 0.0, d, "front", 0.0, rules, "ap_tungsten")
	assert_eq(named["damage"], e_tungsten["damage"], "expected() takes a round id too")


func test_a_round_the_gun_does_not_have_is_not_loaded() -> void:
	assert_eq(_def({"ammo": "nope"}).gun.default_ammo, "ap", "(setup checks reject it before; compose keeps the gun's own round)")
	var dep := _def({"ammo": "nope"}, _deployable(), true)
	assert_eq(dep.gun.default_ammo, "ap", "the deployed gun without the round keeps its own default")


func test_rounds_with_ids_other_than_a_kind_name_resolve_like_their_kind() -> void:
	var db := EconomyTestUtil.fixture_edited_db(func(files: Dictionary) -> void:
		var a: Dictionary = (files["guns/test_gun_a.json"] as Dictionary)["ammo"]
		a["he_big"] = {"kind": "he", "pen_mm": 60, "damage_mult": 1.0}
		a["hollow"] = {"kind": "heat", "pen_mm": 120, "damage_mult": 1.0}
		(files["rules/armour.json"] as Dictionary)["heat_ricochet_deg"] = 80)
	var g := _def({}, db).gun
	assert_eq(g.kind_of("he_big"), "he")
	assert_eq(g.kind_of("hollow"), "heat")
	var rules := SimRules.from_dicts(db.rules("sim"), db.rules("armour")).armour
	var tank := _def({}, db)
	tank.plates["side"] = Vector2(100.0, 0.0)   # thick enough that no round overmatches it (120 < 3 x 100)
	var gun := tank.gun
	var h := deg_to_rad(75.0)   # between the AP ricochet angle (70) and the HEAT one (80)
	assert_eq(Armour.expected(gun, 0.0, tank, "side", h, rules, "ap_tungsten")["result"], "ricochet", "an AP-kind round with another id bounces")
	assert_eq(Armour.expected(gun, 0.0, tank, "side", h, rules, "he_big")["result"], "partial", "an HE-kind round never bounces, whatever its id (60 < 100 x ...)")
	assert_ne(Armour.expected(gun, 0.0, tank, "side", h, rules, "hollow")["result"], "ricochet", "a HEAT-kind round uses the HEAT angle")
	var steep := deg_to_rad(82.0)
	assert_eq(Armour.expected(gun, 0.0, tank, "side", steep, rules, "hollow")["result"], "ricochet", "...and bounces beyond it")
	assert_ne(Armour.expected(gun, 0.0, tank, "side", steep, rules, "he_big")["result"], "ricochet", "HE still does not")


func test_a_shell_with_a_round_id_resolves_through_its_guns_kind() -> void:
	var m := SimTestUtil.new_match({"gun_mut": func(g: Dictionary) -> void:
		(g["ammo"] as Dictionary)["ap_special"] = {"kind": "ap", "pen_mm": 140, "damage_mult": 1.0}
		(g["ammo"] as Dictionary)["he_big"] = {"kind": "he", "pen_mm": 140, "damage_mult": 1.0}
	})
	m.rules.armour.pen_spread_frac = 0.0
	m.rules.armour.damage_spread_frac = 0.0
	var target := m.state.tanks[1]
	target.def.plates["side"] = Vector2(100.0, 0.0)
	var results := {}
	for round_id: String in ["ap", "ap_special", "he_big"]:
		var shell := ShellState.make(0, Vector2.ZERO, 1.0, Vector2(0, 1), 100.0)
		shell.gun = m.state.tanks[0].def.gun
		shell.ammo = round_id
		var events: Array[SimEvent] = []
		Shells._hit_tank(shell, m.state, m.rules, events, target, "hull", "side", deg_to_rad(80.0), Vector3.ZERO, 10.0)
		results[round_id] = SimTestUtil.of_type(events, &"shell_hit")[0].data["result"]
	assert_eq(results["ap"], "ricochet", "AP at 80 degrees on 100 mm")
	assert_eq(results["ap_special"], "ricochet", "an AP-kind round with another id the same")
	assert_ne(results["he_big"], "ricochet", "an HE-kind round never bounces")


# --- the loadout keys -----------------------------------------------------------------------------------------------

func _problems(tank: String, loadout: Dictionary) -> PackedStringArray:
	return TankDef.check_loadout(_db, tank, loadout)


func test_hull_and_ammo_are_loadout_keys() -> void:
	assert_true(TankConfigs.LOADOUT_KEYS.has("hull"))
	assert_true(TankConfigs.LOADOUT_KEYS.has("ammo"))
	assert_eq(_problems("test_tree", {"hull": "late", "ammo": "ap_tungsten"}), PackedStringArray())
	assert_eq(_problems("test_tree", {"hull": "", "ammo": ""}), PackedStringArray(), "'' = the default hull and round")
	assert_eq(_problems("test_tree", {}), PackedStringArray())


func test_unknown_hull_and_ammo_ids_are_problems() -> void:
	assert_eq(_problems("test_tree", {"hull": "nope"}).size(), 1)
	assert_eq(_problems("test_pz", {"hull": "early"}).size(), 1, "a tank without hulls has none to name")
	assert_eq(_problems("test_tree", {"ammo": "nope"}).size(), 1)
	assert_eq(_problems("test_tree", {"hull": 3}).size(), 1, "an id must be a string")


func test_ammo_must_be_the_default_or_listed_for_the_fitted_gun() -> void:
	assert_eq(_problems("test_tree", {"ammo": "ap"}), PackedStringArray(), "the default round of the stock gun")
	assert_eq(_problems("test_tree", {"ammo": "ap_tungsten"}), PackedStringArray(), "listed on the stock gun entry")
	assert_eq(_problems("test_tree", {"ammo": "he"}).size(), 1, "a round of the file that this entry does not list")
	assert_eq(_problems("test_tree", {"gun": "test_gun_b", "ammo": "ap_tungsten"}).size(), 1, "gun b lists none, and it has no such round")
	assert_eq(_problems("test_tree", {"gun": "test_gun_b", "ammo": "ap"}), PackedStringArray(), "its default round")
	assert_eq(_problems("test_tree", {"configuration": "gun_heat", "gun": "test_gun_heat", "ammo": "heat"}), PackedStringArray())


# --- def_key ---------------------------------------------------------------------------------------------------------

func test_the_def_key_of_a_seat_without_hull_or_ammo_is_the_old_one() -> void:
	var seat := {"tank_id": "t", "loadout": {"configuration": "c", "gun": "g", "kit": "k", "engine": "e"}, "pen_mult": 1.0}
	assert_eq(Match.def_key(seat), "t|c|g|k|e|1.0|", "exactly the key it always had")
	seat["loadout"]["hull"] = ""
	seat["loadout"]["ammo"] = ""
	assert_eq(Match.def_key(seat), "t|c|g|k|e|1.0|", "empty hull / ammo add nothing")
	seat["loadout"]["hull"] = "late"
	assert_eq(Match.def_key(seat), "t|c|g|k|e|1.0||hull=late")
	seat["loadout"]["ammo"] = "ap_tungsten"
	assert_eq(Match.def_key(seat), "t|c|g|k|e|1.0||hull=late|ammo=ap_tungsten")
	var other := {"tank_id": "t", "loadout": {"configuration": "c", "gun": "g", "kit": "k", "engine": "e", "hull": "late", "ammo": "ap_tungsten"}, "pen_mult": 1.0}
	assert_eq(Match.def_key(other), Match.def_key(seat), "two seats with the same hull and round share a def")

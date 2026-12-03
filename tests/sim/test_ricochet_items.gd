extends GutTest
## The ricochet items and the reworked Brace (ADR 0050, progression overhaul section 4 / 5 / 7, "Step 2 ricochet-chance"): the stat layer's `ricochet_own` /
## `ricochet_target` (flat only, absolute caps), the items that use them (`deflector_plates`, `gunsight_optics`, `hardened_steel`, `gun_crew_drill` and their
## level II), Brace = +25 ricochet points for 4 s (`AbilityMods.ricochet_add`), the legacy `partial_damage_mult` path, and the validator.
## Data: the snapshot with the first-guess stat items plus code-built copies of the ricochet items and caps ([method _db]: rule tests do not move with a retune
## of `data/items.json`); Brace is `{duration_s 4, ricochet_add 0.25}` there. Where a test says "live data on purpose" it pins the shipped files.
## Match: lanes_01, tank 0 = `churchill` (heavy, front 152 mm) at its HQ, tank 1 = `stuart` (gun `m6_37`, pen 64, below the front plate: no overmatch), pen / damage spread off.

const TABLE: Dictionary = {"heavy": 0.10, "td_casemate": 0.10, "medium": 0.10, "light": 0.10, "td": 0.10, "support": 0.10}

var _snap_db: DataDB


func before_all() -> void:
	_snap_db = _db()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


# --- data and helpers ---------------------------------------------------------------------------------------------------

## The ricochet items and caps of the first-guess table (copies of `data/items.json`), on top of [method EconomyTestUtil.items_db]; `extra` may edit the files.
func _db(extra: Callable = Callable()) -> DataDB:
	return EconomyTestUtil.items_db(func(files: Dictionary) -> void:
		var f: Dictionary = files["items.json"]
		(f["caps"] as Dictionary)["ricochet_own"] = 0.15
		(f["caps"] as Dictionary)["ricochet_target"] = 0.10
		var items: Dictionary = f["items"]
		var comp := func(id: String, stats: Dictionary) -> void:
			items[id] = {"kind": "stat", "name": id, "line": id, "price": 350, "max_stack": 1, "passive": true, "stats": stats}
		var comb := func(id: String, parts: Array, stats: Dictionary, next: String) -> void:
			items[id] = {"kind": "stat", "name": id, "line": id, "components": parts, "recipe_price": 300, "level": 1, "max_stack": 1, "passive": true,
					"stats": stats, "next": next}
		var lvl := func(id: String, from: String, price: int, stats: Dictionary) -> void:
			items[id] = {"kind": "stat", "name": id, "line": id, "from": from, "level": 2, "level_price": price, "max_stack": 1, "passive": true, "stats": stats}
		comp.call("deflector_plates", {"ricochet_own": {"flat": 0.04}})
		comp.call("gunsight_optics", {"ricochet_target": {"flat": 0.04}})
		comb.call("hardened_steel", ["extra_plating", "deflector_plates"], {"armour": {"pct": 0.10}, "ricochet_own": {"flat": 0.06}}, "hardened_steel_2")
		lvl.call("hardened_steel_2", "hardened_steel", 900, {"armour": {"pct": 0.16}, "ricochet_own": {"flat": 0.10}})
		comb.call("gun_crew_drill", ["ready_rack", "gunsight_optics"], {"reload": {"pct": -0.08}, "ricochet_target": {"flat": 0.06}}, "gun_crew_drill_2")
		lvl.call("gun_crew_drill_2", "gun_crew_drill", 900, {"reload": {"pct": -0.13}, "ricochet_target": {"flat": 0.10}})
		var brace: Dictionary = (files["abilities.json"]["abilities"] as Dictionary)["brace"]
		brace["params"] = {"duration_s": 4, "ricochet_add": 0.25}
		if extra.is_valid():
			extra.call(files))


func _match(db: DataDB = null, table: Dictionary = TABLE, cap: float = 0.45) -> Match:
	var m := EconomyTestUtil.new_match(db if db != null else _snap_db, [[0, "churchill"], [1, "stuart"]], 1)
	m.rules.armour.pen_spread_frac = 0.0
	m.rules.armour.damage_spread_frac = 0.0
	m.rules.armour.ricochet_chance_by_class = table.duplicate()
	m.rules.armour.ricochet_chance_floor_frac = 0.5
	m.rules.armour.ricochet_chance_max = cap
	return m


func _def(tank: String, items: Array, db: DataDB = null, deployed: bool = false) -> TankDef:
	var d := db if db != null else _snap_db
	var rules := SimRules.from_dicts(d.rules("sim"), d.rules("armour"))
	return TankDef.compose(d, tank, {}, rules, 1.0, {}, null, deployed, items)


func _buy(m: Match, id: String, tank: int = 0) -> Array[SimEvent]:
	m.state.tanks[tank].econ.gold = 100000
	return m.step({tank: EconomyTestUtil.shop_cmd("buy_item", "", id, -1)})


func _buy_all(m: Match, ids: Array, tank: int = 0) -> void:
	for id: String in ids:
		assert_eq(EconomyTestUtil.of(_buy(m, id, tank), &"shop_refused").size(), 0, "buying %s" % id)


## One direct hit of tank 1's gun on tank 0 (front, square on); returns the `shell_hit` data.
func _hit(m: Match, h_deg: float = 0.0, face: String = "front") -> Dictionary:
	var target := m.state.tanks[0]
	target.hp = target.def.max_hp
	var s := ShellState.make(1, target.pos, 1.0, Vector2(1, 0), 100.0)
	s.gun = m.state.tanks[1].def.gun
	s.ammo = s.gun.default_ammo
	s.id = 900
	var ev: Array[SimEvent] = []
	Shells._hit_tank(s, m.state, m.rules, ev, target, "hull", face, deg_to_rad(h_deg), Vector3(target.pos.x, 1.0, target.pos.y), 10.0)
	var hits := SimTestUtil.of_type(ev, &"shell_hit")
	assert_eq(hits.size(), 1)
	return hits[0].data


func _chance(m: Match) -> float:
	return float(_hit(m)["ricochet_chance"])


func _brace(m: Match) -> void:
	var c := TankCommand.make()
	c.ability = "Q"
	m.step({0: c})
	assert_true(Abilities.has_status(m.state.tanks[0], "brace"), "braced")


# --- the stat layer ----------------------------------------------------------------------------------------------------

func test_the_ricochet_stats_are_known_and_no_longer_reserved() -> void:
	assert_true(StatMods.STATS.has("ricochet_own"))
	assert_true(StatMods.STATS.has("ricochet_target"))
	assert_true(StatMods.FLAT_ONLY.has("ricochet_own") and StatMods.ABSOLUTE.has("ricochet_target"))


func test_items_set_the_own_points_and_the_optics_and_nothing_else_without_them() -> void:
	var plain := _def("churchill", [])
	assert_eq(plain.ricochet_add, 0.0)
	assert_eq(plain.gun.ricochet_optics, 0.0)
	assert_almost_eq(_def("churchill", ["deflector_plates"]).ricochet_add, 0.04, 1e-9)
	assert_eq(_def("churchill", ["deflector_plates"]).gun.ricochet_optics, 0.0, "own points do not touch the optics")
	assert_almost_eq(_def("churchill", ["gunsight_optics"]).gun.ricochet_optics, 0.04, 1e-9)
	assert_eq(_def("churchill", ["gunsight_optics"]).ricochet_add, 0.0, "optics do not touch the own points")


func test_flat_bonuses_of_both_stats_add_up() -> void:
	assert_almost_eq(_def("churchill", ["deflector_plates", "hardened_steel"]).ricochet_add, 0.10, 1e-9, "0.04 + 0.06")
	assert_almost_eq(_def("churchill", ["gunsight_optics", "gun_crew_drill"]).gun.ricochet_optics, 0.10, 1e-9, "0.04 + 0.06 = exactly the cap 0.10")
	assert_almost_eq(_def("churchill", ["deflector_plates", "hardened_steel_2"]).ricochet_add, 0.14, 1e-9, "0.04 + 0.10, inside the cap 0.15")


func test_the_caps_of_the_two_stats_are_absolute_points() -> void:
	assert_almost_eq(_def("churchill", ["deflector_plates", "hardened_steel", "hardened_steel_2"]).ricochet_add, 0.15, 1e-9, "0.20 asked: at most 15 points")
	assert_almost_eq(_def("churchill", ["gunsight_optics", "gun_crew_drill_2"]).gun.ricochet_optics, 0.10, 1e-9, "0.14 asked: at most 10 points")
	var big := _db(func(files: Dictionary) -> void:
		(files["items.json"]["items"] as Dictionary)["boost"] = {"kind": "stat", "name": "b", "line": "b", "price": 1, "max_stack": 1, "passive": true,
				"stats": {"ricochet_own": {"flat": 5.0}, "ricochet_target": {"flat": 5.0}}})
	var d := _def("churchill", ["boost"], big)
	assert_almost_eq(d.ricochet_add, 0.15, 1e-9, "the cap is not relative to the tank's own value (0): an item still gives the full cap")
	assert_almost_eq(d.gun.ricochet_optics, 0.10, 1e-9)


func test_the_same_items_leave_other_stats_and_other_defs_alone() -> void:
	var base := _def("churchill", [])
	var d := _def("churchill", ["hardened_steel", "gun_crew_drill"])
	assert_almost_eq((d.plates["front"] as Vector2).x, (base.plates["front"] as Vector2).x * 1.10, 0.0001, "armour pct of hardened steel")
	assert_almost_eq(d.gun.reload_s, base.gun.reload_s * 0.92, 0.0001, "reload pct of the drill")
	assert_eq(_def("churchill", []).ricochet_add, 0.0, "a fresh compose has no points")


func test_the_deployed_gun_gets_the_optics_too() -> void:
	# live data on purpose: only the live files have a gun with a `deployed` block (artillery mode, the Brummbaer)
	var live := EconomyTestUtil.load_db()
	var mobile := _def("brummbaer", ["gunsight_optics"], live, false)
	var deployed := _def("brummbaer", ["gunsight_optics"], live, true)
	assert_true(deployed.gun.deployed)
	assert_almost_eq(mobile.gun.ricochet_optics, 0.04, 1e-9)
	assert_almost_eq(deployed.gun.ricochet_optics, 0.04, 1e-9, "the deployed gun has the optics")
	assert_eq(_def("brummbaer", [], live, true).gun.ricochet_optics, 0.0)


# --- in a hit --------------------------------------------------------------------------------------------------------

func test_deflector_plates_raise_the_chance_of_a_hit() -> void:
	var m := _match()
	assert_almost_eq(_chance(m), 0.10, 1e-9, "the table: heavy 10 %")
	_buy_all(m, ["deflector_plates"])
	assert_almost_eq(m.state.tanks[0].def.ricochet_add, 0.04, 1e-9)
	assert_almost_eq(_chance(m), 0.14, 1e-9, "+4 points")
	_buy_all(m, ["hardened_steel"])   # eats the plates and the held parts, 0.06
	assert_almost_eq(_chance(m), 0.16, 1e-9, "+6 points")


func test_the_overall_maximum_still_applies_to_class_items_and_brace() -> void:
	var m := _match(null, {"heavy": 0.30, "medium": 0.30})
	_buy_all(m, ["hardened_steel_2", "deflector_plates"])   # 0.10 + 0.04
	assert_almost_eq(_chance(m), 0.44, 1e-9, "0.30 + 0.14")
	_brace(m)
	assert_almost_eq(_chance(m), 0.45, 1e-9, "0.69 asked: the maximum 0.45 of armour.json")


func test_optics_lower_the_targets_chance_but_never_below_the_half_floor() -> void:
	var m := _match()
	_buy_all(m, ["gunsight_optics"], 1)
	assert_almost_eq(m.state.tanks[1].def.gun.ricochet_optics, 0.04, 1e-9)
	assert_almost_eq(_chance(m), 0.06, 1e-9, "10 - 4 points")
	_buy_all(m, ["gun_crew_drill_2"], 1)   # 0.10 of optics: 0.10 - 0.10 = 0, the floor is half of the own chance
	assert_almost_eq(_chance(m), 0.05, 1e-9, "never below own x 0.5")
	var base := _match()
	assert_almost_eq(_chance(base), 0.10, 1e-9, "a tank without the optics is unchanged")


func test_without_a_class_chance_the_points_are_the_whole_chance() -> void:
	var m := _match(null, {})
	assert_eq(_chance(m), 0.0, "no table and no items: the rule is off")
	_buy_all(m, ["deflector_plates"])
	assert_almost_eq(_chance(m), 0.04, 1e-9, "a class with 0 and the item's 4 points")
	var low := _match(null, {})
	_buy_all(low, ["gunsight_optics"], 1)
	assert_eq(_chance(low), 0.0, "optics alone cannot make a chance")


func test_the_predictions_see_the_items() -> void:
	var m := _match()
	_buy_all(m, ["hardened_steel"])
	_buy_all(m, ["gunsight_optics"], 1)
	var shooter := m.state.tanks[1]
	var pred := Armour.expected_vs_tank(shooter.def.gun, shooter.muzzle(), m.state.tanks[0], m.rules.armour)
	assert_almost_eq(float(pred["ricochet_chance"]), 0.10 + 0.06 - 0.04, 1e-9, "own + items - optics")


func test_same_seed_gives_the_same_bounces_with_items() -> void:
	var runs: Array = []
	for i in 2:
		var m := _match()
		m.rules.armour.pen_spread_frac = 0.1
		_buy_all(m, ["hardened_steel_2", "deflector_plates"])
		_buy_all(m, ["gun_crew_drill"], 1)
		var out := ""
		for k in 40:
			out += str(_hit(m)["result"]).substr(0, 1)
		runs.append([out, m.state.rng.state])
	assert_eq(runs[0], runs[1], "same seed, same bounces and the same rng state")
	assert_true(str(runs[0][0]).contains("r"), "some of 40 hits at ~30 % bounced")
	assert_true(str(runs[0][0]).replace("r", "") != "", "and some did not")


# --- buying ------------------------------------------------------------------------------------------------------------

func test_the_combined_items_consume_their_parts() -> void:
	var m := _match()
	_buy_all(m, ["extra_plating", "deflector_plates"])
	var ev := _buy(m, "hardened_steel")
	var b := EconomyTestUtil.of(ev, &"bought")[0]
	assert_eq([b.data["price"], b.data["consumed"].size()], [300, 2], "the recipe price only, both parts eaten")
	var slots: Array[String] = m.state.tanks[0].econ.slot_item.duplicate()
	assert_true(slots.has("hardened_steel"))
	assert_false(slots.has("extra_plating") or slots.has("deflector_plates"))
	m = _match()
	_buy_all(m, ["ready_rack", "gunsight_optics"], 1)
	ev = _buy(m, "gun_crew_drill", 1)
	b = EconomyTestUtil.of(ev, &"bought")[0]
	assert_eq([b.data["price"], b.data["consumed"].size()], [300, 2])
	slots = m.state.tanks[1].econ.slot_item.duplicate()
	assert_true(slots.has("gun_crew_drill"))
	assert_false(slots.has("ready_rack") or slots.has("gunsight_optics"))


func test_the_level_two_items_cost_900_over_the_level_one_and_replace_it() -> void:
	var r := EconomyRules.from_db(_snap_db, 30)
	assert_eq(r.item("deflector_plates").price, 350)
	assert_eq(r.item("hardened_steel").price, 300 + 350 + 350)
	assert_eq(r.item("hardened_steel_2").price, 900 + 1000)
	assert_eq(r.item("gun_crew_drill_2").price, 900 + 1000)
	assert_eq(r.item("hardened_steel").next_id, "hardened_steel_2")
	var m := _match()
	_buy_all(m, ["hardened_steel", "hardened_steel_2"])
	assert_almost_eq(m.state.tanks[0].def.ricochet_add, 0.10, 1e-9, "level II replaces level I")


# --- Brace ------------------------------------------------------------------------------------------------------------

func test_brace_adds_25_points_for_4_seconds() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	assert_eq(t.mods.ricochet_add, 0.0)
	_brace(m)
	assert_almost_eq(t.mods.ricochet_add, 0.25, 1e-9)
	assert_eq(t.mods.partial_damage_mult, 1.0, "no partial scaling any more")
	assert_almost_eq(_chance(m), 0.35, 1e-9, "10 % + 25 points")
	assert_eq(Abilities.status(t, "brace").end_tick - Abilities.status(t, "brace").start_tick, 120, "4 s at 30 Hz")
	for i in 118:
		m.step({})
	assert_true(Abilities.has_status(t, "brace"), "still on")
	for i in 5:
		m.step({})
	assert_false(Abilities.has_status(t, "brace"), "over after 4 s")
	assert_eq(t.mods.ricochet_add, 0.0)
	assert_almost_eq(_chance(m), 0.10, 1e-9, "back to the class chance")


func test_brace_does_not_stack_with_itself_and_adds_to_items() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	_brace(m)
	t.statuses.append(StatusState.make("brace", 0, 500, 0, "brace"))   # a second status of the same id: strongest-of, not the sum
	t.mods = AbilityMods.compute(t, m.state.ability_rules)
	assert_almost_eq(t.mods.ricochet_add, 0.25, 1e-9)
	_buy_all(m, ["deflector_plates"])
	assert_almost_eq(_chance(m), 0.10 + 0.04 + 0.25, 1e-9, "class + item + Brace")


func test_brace_shows_in_the_prediction_by_25_points() -> void:
	var m := _match()
	var shooter := m.state.tanks[1]
	var plain := Armour.expected_vs_tank(shooter.def.gun, shooter.muzzle(), m.state.tanks[0], m.rules.armour)
	_brace(m)
	var braced := Armour.expected_vs_tank(shooter.def.gun, shooter.muzzle(), m.state.tanks[0], m.rules.armour)
	assert_almost_eq(float(braced["ricochet_chance"]) - float(plain["ricochet_chance"]), 0.25, 1e-9)
	assert_eq(braced["damage"], plain["damage"], "damage numbers unchanged: only the chance moves")


func test_brace_with_optics_and_the_floor() -> void:
	var m := _match()
	_buy_all(m, ["gun_crew_drill_2"], 1)   # optics 0.10
	_brace(m)
	assert_almost_eq(_chance(m), 0.10 + 0.25 - 0.10, 1e-9, "35 points less the optics")
	var low := _match(null, {"heavy": 0.10})
	_buy_all(low, ["gun_crew_drill_2"], 1)
	assert_almost_eq(_chance(low), 0.05, 1e-9, "without Brace the floor holds")


func test_brace_does_not_scale_damage_results() -> void:
	var m := _match(null, {})   # the rule off: a plain hit, braced or not
	var plain := int(_hit(m)["damage"])
	_brace(m)
	assert_eq(int(_hit(m)["damage"]), plain)


func test_the_live_brace_is_25_ricochet_points() -> void:
	# live data on purpose: the shipped Brace
	var live := EconomyTestUtil.load_db()
	var p: Dictionary = live.abilities()["abilities"]["brace"]["params"]
	assert_eq(p, {"duration_s": 4.0, "ricochet_add": 0.25})
	var m := EconomyTestUtil.new_match(live, [[0, "churchill"], [1, "stuart"]], 1)
	_brace(m)
	assert_almost_eq(m.state.tanks[0].mods.ricochet_add, 0.25, 1e-9)


func test_the_legacy_partial_path_still_works_on_old_data() -> void:
	# the snapshot (old data) has `partial_damage_mult` 0.75 and no `ricochet_add`
	var old := EconomyTestUtil.snapshot_db()
	var p: Dictionary = old.abilities()["abilities"]["brace"]["params"]
	assert_true(p.has("partial_damage_mult") and not p.has("ricochet_add"))
	var m := EconomyTestUtil.new_match(old, [[0, "churchill"], [1, "stuart"]], 1)
	_brace(m)
	var mods := m.state.tanks[0].mods
	assert_almost_eq(mods.partial_damage_mult, 0.75, 1e-9, "legacy: partials x0.75")
	assert_eq(mods.ricochet_add, 0.0, "and no ricochet points")
	assert_eq(Abilities.modify_damage(m.state.tanks[0], "partial", 100), 75)
	assert_eq(Abilities.modify_damage(m.state.tanks[0], "pen", 100), 100)
	var both := _db(func(files: Dictionary) -> void:
		((files["abilities.json"]["abilities"] as Dictionary)["brace"]["params"] as Dictionary)["partial_damage_mult"] = 0.5)
	var m2 := _match(both)
	_brace(m2)
	assert_almost_eq(m2.state.tanks[0].mods.partial_damage_mult, 0.5, 1e-9, "both keys: both effects")
	assert_almost_eq(m2.state.tanks[0].mods.ricochet_add, 0.25, 1e-9)


# --- validator -------------------------------------------------------------------------------------------------------

func _load(mutate: Callable) -> PackedStringArray:
	return EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		var f: Dictionary = files["items.json"]
		f["caps"] = EconomyTestUtil.stat_item_caps()
		(f["caps"] as Dictionary)["ricochet_own"] = 0.15
		(f["caps"] as Dictionary)["ricochet_target"] = 0.10
		(f["items"] as Dictionary).merge(EconomyTestUtil.stat_items(), true)
		mutate.call(files))["errors"]


func _has(errors: PackedStringArray, needle: String) -> bool:
	for e in errors:
		if e.contains(needle):
			return true
	return false


func _stats(stats: Dictionary) -> Callable:
	return func(files: Dictionary) -> void: ((files["items.json"]["items"] as Dictionary)["sandbags"] as Dictionary)["stats"] = stats


func test_the_validator_takes_flat_ricochet_stats_and_refuses_pct() -> void:
	assert_eq(_load(_stats({"ricochet_own": {"flat": 0.04}})), PackedStringArray())
	assert_eq(_load(_stats({"ricochet_target": {"flat": 0.04}})), PackedStringArray())
	assert_true(_has(_load(_stats({"ricochet_own": {"pct": 0.1}})), "no pct"))
	assert_true(_has(_load(_stats({"ricochet_target": {"pct": 0.1}})), "no pct"))
	assert_true(_has(_load(_stats({"ricochet_own": {"flat": 0.04, "pct": 0.1}})), "stats.ricochet_own.pct"), "flat with a pct")
	assert_true(_has(_load(_stats({"ricochet_own": {"flat": -0.04}})), "flat above 0"), "a negative flat is a typo, refused")
	assert_true(_has(_load(_stats({"ricochet_target": {"flat": 0.0}})), "flat above 0"), "a zero flat is refused")


func test_the_ricochet_stats_need_a_positive_cap() -> void:
	var no_cap := func(files: Dictionary) -> void:
		_stats({"ricochet_own": {"flat": 0.04}}).call(files)
		(files["items.json"]["caps"] as Dictionary).erase("ricochet_own")
	assert_true(_has(_load(no_cap), "no cap for 'ricochet_own'"))
	var neg := func(files: Dictionary) -> void: (files["items.json"]["caps"] as Dictionary)["ricochet_target"] = -0.1
	assert_true(_has(_load(neg), "positive"))


func test_the_brace_params_take_either_key_and_need_one() -> void:
	var brace := func(params: Dictionary) -> Callable:
		return func(files: Dictionary) -> void: ((files["abilities.json"]["abilities"] as Dictionary)["brace"] as Dictionary)["params"] = params
	assert_eq(_load(brace.call({"duration_s": 4, "ricochet_add": 0.25})), PackedStringArray(), "the new form")
	assert_eq(_load(brace.call({"duration_s": 4, "partial_damage_mult": 0.75})), PackedStringArray(), "the legacy form")
	assert_eq(_load(brace.call({"duration_s": 4, "partial_damage_mult": 0.75, "ricochet_add": 0.25})), PackedStringArray(), "both")
	assert_true(_has(_load(brace.call({"duration_s": 4})), "brace needs ricochet_add"))
	assert_true(_has(_load(brace.call({"ricochet_add": 0.25})), "duration_s"))
	assert_true(_has(_load(brace.call({"duration_s": 4, "ricochet_add": 1.5})), "ricochet_add"), "a fraction")


func test_the_ai_condition_front_threat_is_in_the_validator_table() -> void:
	assert_eq(DataDB.AI_ABILITY_CONDITIONS["front_threat"], {"recent_s": "pos", "front_arc_deg": "pos"})


# --- the shipped data --------------------------------------------------------------------------------------------------

func test_the_shipped_ricochet_items_and_caps() -> void:
	# live data on purpose: the numbers David decided (progression overhaul section 5 / 7)
	var live := EconomyTestUtil.load_db()
	var items: Dictionary = live.items()["items"]
	var caps: Dictionary = live.items()["caps"]
	assert_eq([caps["ricochet_own"], caps["ricochet_target"]], [0.15, 0.1])
	assert_eq(items["deflector_plates"]["stats"], {"ricochet_own": {"flat": 0.04}})
	assert_eq(items["gunsight_optics"]["stats"], {"ricochet_target": {"flat": 0.04}})
	assert_eq(items["hardened_steel"]["stats"], {"armour": {"pct": 0.10}, "ricochet_own": {"flat": 0.06}})
	assert_eq(items["hardened_steel_2"]["stats"], {"armour": {"pct": 0.16}, "ricochet_own": {"flat": 0.10}})
	assert_eq(items["gun_crew_drill"]["stats"], {"reload": {"pct": -0.08}, "ricochet_target": {"flat": 0.06}})
	assert_eq(items["gun_crew_drill_2"]["stats"], {"reload": {"pct": -0.13}, "ricochet_target": {"flat": 0.10}})
	assert_eq(items["hardened_steel"]["components"], ["extra_plating", "deflector_plates"])
	assert_eq(items["gun_crew_drill"]["components"], ["ready_rack", "gunsight_optics"])
	for id: String in ["deflector_plates", "gunsight_optics"]:
		assert_eq(items[id]["price"], 350.0, id)
	for id: String in ["hardened_steel", "gun_crew_drill"]:
		assert_eq([items[id]["recipe_price"], items[id + "_2"]["level_price"]], [300.0, 900.0], id)

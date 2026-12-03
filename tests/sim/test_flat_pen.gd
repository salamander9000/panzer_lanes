extends GutTest
## Flat penetration and the game-scale ranges (ADR 0045): one `pen_mm` per gun and ammo, the same at every distance; the old table is only
## reference data (`pen_mm_table_ref`); gun ranges by class, never past the tank sight (50 m); wave units and structures at the same scale.

const CLASS_RANGE_M: Dictionary = {
	"kwk40_l43": 50.0, "kwk40_l48": 50.0, "m1a1_76": 50.0, "m7_3in": 50.0, "qf6_57": 50.0, "kwk39_l60": 50.0, "kwk36_l56": 50.0,
	"kwk42_l70": 50.0, "pak43_3_l71": 50.0, "qf77_hv": 50.0, "m3_90": 50.0, "qf17": 50.0,
	"m3_75": 45.0, "qf75": 45.0, "m6_37": 45.0, "kwk36_l45_37": 45.0, "qf2_40": 45.0,
	"kwk37_l24": 40.0, "kwk_105_pz4": 40.0, "m4_105": 40.0, "stuh42_105": 40.0, "stuh43_150": 40.0, "qf95_how": 40.0, "qf3in_how": 40.0,
	"kwk38_l55_20": 35.0, "m2hb_twin": 35.0, "kwk38_l55_20_luchs": 35.0, "flak43_37": 35.0,
}

var _db: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.load_db()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _rules() -> SimRules:
	return SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))


## The old table at 25 m (linear between its keys), what the flat value was derived from.
func _table_at_25(table: Dictionary) -> float:
	var keys: Array = table.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return float(a) < float(b))
	var a: float = float(keys[0])
	var b: float = float(keys[1])
	return lerpf(float(table[keys[0]]), float(table[keys[1]]), (25.0 - a) / (b - a))


## Every gun of [param db]: each ammo has one numeric pen_mm > 0 that GunDef serves unchanged; returns how many ammo entries had an old
## table (`pen_mm_table_ref`) and, when [param check_tables], checks them against the flat value (the old table at 25 m, rounded).
func _check_flat_pens(db: DataDB, check_tables: bool) -> int:
	var rules := SimRules.from_dicts(db.rules("sim"), db.rules("armour"))
	var tables := 0
	for id in db.gun_ids():
		var d := db.gun(id)
		var g := GunDef.from_dict(id, d, rules)
		for kind: String in d["ammo"]:
			var src: Dictionary = d["ammo"][kind]
			assert_true(src["pen_mm"] is float or src["pen_mm"] is int, "%s %s: pen_mm is a number" % [id, kind])
			var pen := g.pen_of(kind)
			assert_eq(pen, float(src["pen_mm"]), "%s %s: the data's number" % [id, kind])
			assert_gt(pen, 0.0)
			if src.has("pen_mm_table_ref"):
				tables += 1
				if check_tables:
					assert_almost_eq(pen, _table_at_25(src["pen_mm_table_ref"]), 0.5 + 1e-9, "%s %s: the old table at 25 m, rounded" % [id, kind])
	return tables


# live data on purpose: every shipped gun has one flat pen_mm per ammo that the sim serves as written
func test_every_gun_has_one_flat_pen_per_ammo() -> void:
	assert_gt(_db.gun_ids().size(), 0)
	_check_flat_pens(_db, false)


# retires with the old pen tables (progression overhaul 1): flat pen = the old table at 25 m; the snapshot keeps today's numbers
func test_every_gun_of_the_snapshot_has_its_flat_pen_from_the_old_table_at_25_m() -> void:
	assert_gt(_check_flat_pens(EconomyTestUtil.snapshot_db(), true), 0, "the snapshot's guns carry their old tables")


func test_the_shot_result_does_not_depend_on_the_distance() -> void:
	var m := SimTestUtil.new_match()
	var gun: GunDef = m.defs[0].gun
	var thick := m.defs[1]
	var near := Armour.expected(gun, 5.0, thick, "front", 0.0, m.rules.armour)
	var far := Armour.expected(gun, gun.max_range_m, thick, "front", 0.0, m.rules.armour)
	assert_eq(near["result"], far["result"])
	assert_eq(near["damage"], far["damage"])
	assert_eq(near["r"], far["r"])


func test_armour_exactly_at_the_flat_pen_is_a_full_pen() -> void:
	var m := SimTestUtil.new_match()
	var gun: GunDef = m.defs[0].gun
	var pen := gun.pen_of()
	assert_eq(Armour.resolve(pen, pen, 0.0, 0.0, 100.0, m.rules.armour, "front")["result"], "pen", "armour = pen: r = 1 penetrates")
	assert_ne(Armour.resolve(pen, pen + 0.01, 0.0, 0.0, 100.0, m.rules.armour, "front")["result"], "pen", "a hair more armour: not a full pen")


func test_unit_weapons_have_flat_pen_too() -> void:
	var rules := _rules()
	for id: String in _db.unit_ids():
		var u := UnitDef.from_dict(id, _db.unit(id), rules)
		if u.gun == null:
			continue
		var pen := u.gun.pen_of("ap")
		assert_gt(pen, 0.0, id)
		assert_eq(pen, float(_db.unit(id)["weapon"]["gun"]["ammo"]["ap"]["pen_mm"]), id)


# live data on purpose: the ADR 0045 class range of every shipped gun (a new gun has to be given its class here)
func test_gun_ranges_by_class() -> void:
	var rules := _rules()
	assert_eq(_db.gun_ids().size(), CLASS_RANGE_M.size(), "every gun has a class")
	for id in _db.gun_ids():
		assert_true(CLASS_RANGE_M.has(id), "%s has a class range" % id)
		assert_eq(GunDef.from_dict(id, _db.gun(id), rules).max_range_m, CLASS_RANGE_M[id], id)


func test_no_gun_outranges_the_sight_of_its_tank() -> void:
	var rules := _rules()
	assert_eq(rules.vision_default_m, 50.0, "tanks see 50 m")
	for gun_id in _db.gun_ids():
		assert_lte(GunDef.from_dict(gun_id, _db.gun(gun_id), rules).max_range_m, rules.vision_default_m, "%s <= the default sight" % gun_id)
	for tank_id in _db.tank_ids():
		var def := TankDef.compose(_db, tank_id, {}, rules)
		assert_lte(def.gun.max_range_m, def.vision_m, "%s: stock gun <= sight" % tank_id)


func test_unit_ranges_are_at_the_tank_scale() -> void:
	var rules := _rules()
	for id: String in _db.unit_ids():
		var u := UnitDef.from_dict(id, _db.unit(id), rules)
		assert_lte(u.sight_m, 50.0, "%s sees no farther than a tank" % id)
		assert_gt(u.sight_m, 0.0, id)
		if u.gun != null:
			assert_lte(u.gun.max_range_m, rules.vision_default_m, "%s: weapon <= a tank's sight" % id)
			assert_lte(u.gun.max_range_m, u.sight_m, "%s: weapon <= its own sight" % id)

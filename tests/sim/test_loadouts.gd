extends GutTest
## Loadouts (ADR 0019) and the composition of a tank from its data, gun, kit and engine ([method TankDef.compose]):
## default = the stock gun, gun swap (barrel length), kit armour_add and multipliers, engine multipliers, ADR 0024 shape
## overrides, invalid loadouts rejected by the setup check, the loadout in the state hash.
## Configurations (ADR 0026, 0028): the stock configuration by default, shape / armour_add / mobility / casemate deltas,
## the order configuration -> gun -> kit -> engine, role / E / model fields, the configuration in the state hash.
## Fixture data (tests/fixtures/data_valid): `test_pz` (no `configurations`: the implicit `stock`; stock gun test_gun_a,
## guns b and heat, kits test_skirt side +5 and test_plate front +20, engines a x1.1 / b x1.2), `test_jagd` (casemate,
## no upgrades), `test_sherman`, `test_family` (configurations base, heavy_turret, casemate, planned_support).
##
## Which data (progression overhaul 1.0, see [EconomyTestUtil]): the composition tests run on the fixture; the "real data" tests that pin
## tank, gun, kit, engine or price numbers run on the frozen snapshot `EconomyTestUtil.snapshot_db()` (tuning `data/` must not break them);
## the ones that pin the shipped content on purpose (every configuration composes, the roster lists the built families) run on the
## live `res://data` and assert structure only (`# live data on purpose`). Kit / engine tests carry `# retires with kits / engines
## (progression overhaul 1)` when the whole function is about them; these mixed tests only use a kit or an engine in some lines and stay
## untagged (the step that removes kits / engines edits those lines): the shape-override, hull-inset, invalid-loadout, state-hash,
## shared-def, order and configuration-loadout-error tests.

const FIXTURE := "res://tests/fixtures/data_valid"

var _db: DataDB
var _rules: SimRules
var _tmp: Array[String] = []


func before_each() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir(FIXTURE), PackedStringArray())
	_rules = SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))


func after_each() -> void:
	for d in _tmp:
		_remove(d)
	_tmp.clear()
	SimTestUtil.remove_tmp_root_if_empty()


func _remove(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir + "/" + f)
	for s in DirAccess.get_directories_at(dir):
		_remove(dir + "/" + s)
	DirAccess.remove_absolute(dir)


func _copy(src: String, dst: String) -> void:
	DirAccess.make_dir_recursive_absolute(dst)
	for f in DirAccess.get_files_at(src):
		DirAccess.copy_absolute(src + "/" + f, dst + "/" + f)
	for s in DirAccess.get_directories_at(src):
		_copy(src + "/" + s, dst + "/" + s)


## A DataDB of the fixture where `mutate` changed the file `rel` (a dictionary).
func _db_with(rel: String, mutate: Callable) -> DataDB:
	var dir := SimTestUtil.tmp_path("pl_loadout_%d" % _tmp.size())
	_remove(dir)
	_copy(FIXTURE, dir)
	_tmp.append(dir)
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/" + rel))
	mutate.call(d)
	var f := FileAccess.open(dir + "/" + rel, FileAccess.WRITE)
	f.store_string(JSON.stringify(d, "  ", false))
	f.close()
	var db := DataDB.new()
	assert_eq(db.load_dir(dir), PackedStringArray())
	return db


func _setup(l0: Dictionary, l1: Dictionary = {}) -> MatchSetup:
	var s := MatchSetup.new()
	s.map_id = "test_arena"
	s.start = "headon"
	s.add_seat(0, "test_pz", l0)
	s.add_seat(1, "test_sherman", l1)
	return s


# --- defaults and the gun ------------------------------------------------------------------------------------------

func test_no_loadout_is_the_stock_gun_and_nothing_else() -> void:
	var d := TankDef.compose(_db, "test_pz", {}, _rules)
	assert_eq(d.gun.id, "test_gun_a", "upgrades.guns stock: true")
	assert_eq(d.loadout, {"configuration": "stock", "gun": "test_gun_a", "kit": "", "engine": "", "hull": "", "ammo": ""})
	assert_eq(d.plate("front"), Vector2(80.0, deg_to_rad(15.0)))
	assert_eq(d.plate("side"), Vector2(30.0, 0.0))
	assert_eq(d.roof_mm, 12.0)
	assert_eq(d.max_fwd_mps, 9.0)
	assert_eq(d.accel_mps2, 2.0)
	assert_almost_eq(d.turn_rad_s, deg_to_rad(35.0), 1e-9)
	assert_eq(d.barrel_length_m, 3.0, "the tank's own barrel: test_gun_a has no barrel_length_m")
	var plain := TankDef.compose(_db, "test_jagd", {}, _rules)
	assert_eq(plain.gun.id, "test_gun_a", "a tank without upgrades: its own gun")


func test_the_stock_gun_wins_over_the_tank_gun_key() -> void:
	# B044: the tank's `gun` is the stock gun; if the data disagreed the stock entry is still what a default seat gets
	var m := Match.new(_db, _setup({}), 1)
	assert_eq(m.errors, PackedStringArray())
	assert_eq(m.defs[0].gun.id, "test_gun_a")
	assert_eq(m.defs[1].gun.id, "test_gun_b", "test_sherman has no upgrades: its `gun`")


func test_gun_swap_changes_gun_and_barrel_length() -> void:
	var d := TankDef.compose(_db, "test_pz", {"gun": "test_gun_heat"}, _rules)
	assert_eq(d.gun.id, "test_gun_heat")
	assert_eq(d.gun.default_ammo, "heat")
	assert_true(d.gun.arcing)
	assert_eq(d.barrel_length_m, 1.8, "the gun's barrel_length_m replaces the tank's 3.0")
	assert_almost_eq(d.gun.min_elevation_rad, deg_to_rad(-5.0), 1e-9)
	assert_almost_eq(d.gun.max_elevation_rad, deg_to_rad(40.0), 1e-9)
	var b := TankDef.compose(_db, "test_pz", {"gun": "test_gun_b"}, _rules)
	assert_eq(b.gun.id, "test_gun_b")
	assert_eq(b.barrel_length_m, 3.0)
	assert_almost_eq(b.gun.max_elevation_rad, _rules.default_max_elevation_rad, 1e-12, "no own limits: the rules defaults")
	assert_almost_eq(rad_to_deg(b.gun.min_elevation_rad), -10.0, 1e-9)
	# the muzzle of a tank state follows the composed barrel
	var m := Match.new(_db, _setup({"gun": "test_gun_heat"}), 1)
	var t := m.state.tanks[0]
	assert_almost_eq(t.muzzle().distance_to(t.pivot()), 1.8, 1e-5)


# --- kit and engine ------------------------------------------------------------------------------------------------

# retires with kits (progression overhaul 1)
func test_kit_adds_armour_to_the_whole_tank_and_scales_speed() -> void:
	var plate := TankDef.compose(_db, "test_pz", {"kit": "test_plate"}, _rules)
	assert_eq(plate.plate("front").x, 100.0, "80 + 20 front")
	assert_almost_eq(plate.plate("front").y, deg_to_rad(15.0), 1e-6, "the slope stays")
	assert_eq(plate.plate("side").x, 30.0, "other faces unchanged")
	assert_almost_eq(plate.max_fwd_mps, 9.0 * 0.95, 1e-9)
	assert_almost_eq(plate.max_rev_mps, 3.0 * 0.95, 1e-9)
	assert_almost_eq(plate.accel_mps2, 2.0 * 0.95, 1e-9)
	assert_almost_eq(plate.turn_rad_s, deg_to_rad(35.0), 1e-9, "a kit does not turn the tank slower")
	var skirt := TankDef.compose(_db, "test_pz", {"kit": "test_skirt"}, _rules)
	assert_eq(skirt.plate("side").x, 35.0)
	assert_eq(skirt.plate("front").x, 80.0)
	assert_almost_eq(skirt.max_fwd_mps, 9.0 * 0.97, 1e-9)
	assert_almost_eq(skirt.accel_mps2, 2.0, 1e-9, "test_skirt has no accel_mult: 1")
	assert_eq(skirt.loadout["kit"], "test_skirt")


# retires with kits (progression overhaul 1)
func test_kit_leaves_the_roof_and_the_data_untouched() -> void:
	# ADR 0023: kits add to front or side only (the validator refuses rear / roof)
	var d := TankDef.compose(_db, "test_pz", {"kit": "test_plate"}, _rules)
	assert_eq(d.roof_mm, 12.0)
	assert_eq(_db.tank("test_pz")["armour"]["roof_mm"], 12.0, "composing never changes the data")
	assert_eq(TankDef.compose(_db, "test_pz", {}, _rules).plate("front").x, 80.0)


# retires with engines (progression overhaul 1)
func test_engine_scales_speed_acceleration_and_turning() -> void:
	var a := TankDef.compose(_db, "test_pz", {"engine": "test_engine_a"}, _rules)
	assert_almost_eq(a.max_fwd_mps, 9.0 * 1.1, 1e-9)
	assert_almost_eq(a.max_rev_mps, 3.0 * 1.1, 1e-9)
	assert_almost_eq(a.accel_mps2, 2.0 * 1.2, 1e-9)
	assert_almost_eq(a.turn_rad_s, deg_to_rad(35.0), 1e-9, "turn_mult 1.0")
	var b := TankDef.compose(_db, "test_pz", {"engine": "test_engine_b"}, _rules)
	assert_almost_eq(b.max_fwd_mps, 9.0 * 1.2, 1e-9)
	assert_almost_eq(b.turn_rad_s, deg_to_rad(35.0) * 1.1, 1e-9)
	assert_almost_eq(b.turn_moving_rad_s, deg_to_rad(25.0) * 1.1, 1e-9)
	assert_almost_eq(b.brake_mps2, 6.0, 1e-9, "braking is not an engine matter")


# retires with kits (progression overhaul 1): gun + configuration composition stays, the kit x engine product goes
# retires with engines (progression overhaul 1)
func test_all_three_together_are_deterministic() -> void:
	var l := {"gun": "test_gun_heat", "kit": "test_plate", "engine": "test_engine_b"}
	var a := TankDef.compose(_db, "test_pz", l, _rules)
	var b := TankDef.compose(_db, "test_pz", l, _rules)
	assert_eq(a.max_fwd_mps, b.max_fwd_mps)
	assert_almost_eq(a.max_fwd_mps, 9.0 * 0.95 * 1.2, 1e-9, "kit x engine")
	assert_almost_eq(a.accel_mps2, 2.0 * 0.95 * 1.3, 1e-9)
	assert_eq(a.plate("front"), b.plate("front"))
	assert_eq(a.loadout, {"configuration": "stock", "gun": "test_gun_heat", "kit": "test_plate", "engine": "test_engine_b", "hull": "", "ammo": ""})


# --- ADR 0024: shape overrides ----------------------------------------------------------------------------------------

func test_a_gun_may_override_the_turret_box_and_a_kit_the_hull_box() -> void:
	var db := _db_with("guns/test_gun_heat.json", func(d: Dictionary) -> void:
		d["shape_override"] = {"turret": {"length_m": 3.2, "height_m": 1.1, "box_offset_m": -0.4}})
	var base := TankDef.compose(db, "test_pz", {}, _rules)
	assert_eq(base.turret_length_m, 2.5, "no override with another gun")
	var d := TankDef.compose(db, "test_pz", {"gun": "test_gun_heat"}, _rules)
	assert_eq(d.turret_length_m, 3.2)
	assert_eq(d.turret_height_m, 1.1)
	assert_eq(d.turret_box_offset_m, -0.4)
	assert_eq(d.turret_width_m, 2.2, "keys not overridden keep the tank's value")
	assert_almost_eq(d.turret_top_m(), 1.5 + 1.1, 1e-9, "the turret box top follows")
	var db2 := _db_with("kits/test_plate.json", func(k: Dictionary) -> void: k["shape_override"] = {"hull": {"height_m": 1.8, "length_m": 6.4}})
	var h := TankDef.compose(db2, "test_pz", {"kit": "test_plate"}, _rules)
	assert_eq(h.hull_height_m, 1.8)
	assert_eq(h.hull_length_m, 6.4)
	assert_almost_eq(h.bound_radius_m, maxf(0.5 * Vector2(6.4, 2.9).length(), 0.2 + 0.5 * Vector2(2.5, 2.2).length()), 1e-9, "bound radius recomputed")
	# the hit boxes follow: a tank built from the override has the taller box
	var s := _setup({"kit": "test_plate"})
	var m := Match.new(db2, s, 1)
	assert_eq(m.defs[0].hull_height_m, 1.8)
	# both: the kit's applies after the gun's when they name the same key
	var db3 := _db_with("guns/test_gun_heat.json", func(g: Dictionary) -> void: g["shape_override"] = {"hull": {"height_m": 1.7}})
	var dir3: String = _tmp[_tmp.size() - 1]
	var kit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir3 + "/kits/test_plate.json"))
	kit["shape_override"] = {"hull": {"height_m": 1.9}}
	var f := FileAccess.open(dir3 + "/kits/test_plate.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(kit, "  ", false))
	f.close()
	var db4 := DataDB.new()
	assert_eq(db4.load_dir(dir3), PackedStringArray())
	assert_eq(TankDef.compose(db4, "test_pz", {"gun": "test_gun_heat"}, _rules).hull_height_m, 1.7)
	assert_eq(TankDef.compose(db4, "test_pz", {"gun": "test_gun_heat", "kit": "test_plate"}, _rules).hull_height_m, 1.9)
	assert_not_null(db3)


func test_hull_insets_come_from_the_tank_and_a_kit_or_configuration_may_override_them() -> void:
	assert_eq(TankDef.compose(_db, "test_pz", {}, _rules).hull_front_top_inset_m, 0.0, "no keys: the plain box")
	var db := _db_with("tanks/germany/test_pz.json", func(t: Dictionary) -> void:
		t["shape"]["hull"].merge({"front_inset_from_m": 0.6, "front_top_inset_m": 0.9, "rear_inset_from_m": 1.0, "rear_top_inset_m": 0.3}))
	var d := TankDef.compose(db, "test_pz", {}, _rules)
	assert_eq([d.hull_front_inset_from_m, d.hull_front_top_inset_m, d.hull_rear_inset_from_m, d.hull_rear_top_inset_m], [0.6, 0.9, 1.0, 0.3])
	# a kit's shape_override.hull carries them (B057: a hull variant)
	var db2 := _db_with("kits/test_plate.json", func(k: Dictionary) -> void:
		k["shape_override"] = {"hull": {"front_top_inset_m": 0.5, "front_inset_from_m": 0.4}})
	var k := TankDef.compose(db2, "test_pz", {"kit": "test_plate"}, _rules)
	assert_eq([k.hull_front_inset_from_m, k.hull_front_top_inset_m], [0.4, 0.5])
	assert_eq(TankDef.compose(db2, "test_pz", {}, _rules).hull_front_top_inset_m, 0.0, "without the kit: the tank's own")
	# a configuration's shape.hull too
	var db3 := _db_with("tanks/germany/test_family.json", func(t: Dictionary) -> void:
		for c: Dictionary in t["configurations"]:
			if c.get("id") == "heavy_turret":
				if not (c["shape"] as Dictionary).has("hull"):
					c["shape"]["hull"] = {}
				c["shape"]["hull"].merge({"front_top_inset_m": 0.7, "front_inset_from_m": 0.3}))
	var c := TankDef.compose(db3, "test_family", {"configuration": "heavy_turret"}, _rules)
	assert_eq([c.hull_front_inset_from_m, c.hull_front_top_inset_m], [0.3, 0.7])


func test_a_turret_override_on_a_casemate_is_ignored() -> void:
	var db := _db_with("guns/test_gun_a.json", func(d: Dictionary) -> void: d["shape_override"] = {"turret": {"length_m": 9.0}})
	var d := TankDef.compose(db, "test_jagd", {}, _rules)
	assert_false(d.has_turret)
	assert_eq(d.turret_length_m, 0.0)


# --- invalid loadouts ---------------------------------------------------------------------------------------------------

func test_invalid_loadouts_reject_the_setup_with_a_clear_error() -> void:
	var cases := [
		[{"gun": "nope"}, "gun 'nope' is not in its upgrades.guns"],
		[{"gun": "test_gun_b", "kit": "ghost"}, "kit 'ghost' is not in its upgrades.kits"],
		[{"engine": "test_engine_x"}, "engine 'test_engine_x' is not in its upgrades.engines"],
		[{"turbo": "yes"}, "unknown loadout key 'turbo'"],
		[{"gun": ""}, "loadout gun must be an id string"],
	]
	for c: Array in cases:
		var s := _setup(c[0])
		var errs := Match.check_setup(_db, s)
		assert_false(errs.is_empty(), str(c))
		var found := false
		for e in errs:
			found = found or e.contains(c[1])
		assert_true(found, "%s in %s" % [c[1], errs])
		var m := Match.new(_db, s, 1)
		assert_false(m.errors.is_empty(), "no match with a bad loadout")
		assert_eq(m.state.tanks.size(), 0)
	# a tank without upgrades takes only its own gun, no kit
	assert_eq(Match.check_setup(_db, _setup({}, {"gun": "test_gun_b"})), PackedStringArray(), "its own gun is fine")
	assert_false(Match.check_setup(_db, _setup({}, {"gun": "test_gun_a"})).is_empty())
	assert_false(Match.check_setup(_db, _setup({}, {"kit": "test_skirt"})).is_empty())
	# the shop rules are not the setup's business: an end-of-line gun without owning the earlier ones is fine
	assert_eq(Match.check_setup(_db, _setup({"gun": "test_gun_heat", "kit": "test_skirt", "engine": "test_engine_b"})), PackedStringArray())


func test_a_bad_pen_mult_is_rejected() -> void:
	var s := _setup({})
	s.set_seat_pen_mult(0, 0.0)
	assert_false(Match.check_setup(_db, s).is_empty())


# --- the loadout is part of the match -----------------------------------------------------------------------------------

func test_the_loadout_is_in_the_state_hash_and_the_same_setup_gives_the_same_match() -> void:
	var a := Match.new(_db, _setup({"gun": "test_gun_b"}), 5)
	var b := Match.new(_db, _setup({"gun": "test_gun_b"}), 5)
	var c := Match.new(_db, _setup({"gun": "test_gun_a"}), 5)
	var d := Match.new(_db, _setup({"gun": "test_gun_a", "kit": "test_skirt"}), 5)
	assert_eq(a.state_hash(), b.state_hash())
	assert_ne(a.state_hash(), c.state_hash(), "another gun, another match")
	assert_ne(c.state_hash(), d.state_hash(), "a kit changes the hash")
	for i in 90:
		a.step({0: TankCommand.make(1.0, 0.3, Vector2(0, -40), true)})
		b.step({0: TankCommand.make(1.0, 0.3, Vector2(0, -40), true)})
	assert_eq(a.state_hash(), b.state_hash())


func test_seats_share_a_def_only_when_tank_and_loadout_match() -> void:
	var s := MatchSetup.new()
	s.map_id = "test_arena"
	s.start = "headon"
	s.add_seat(0, "test_pz")
	s.add_seat(1, "test_pz", {"engine": "test_engine_a"})
	var m := Match.new(_db, s, 1)
	assert_ne(m.defs[0], m.defs[1])
	assert_almost_eq(m.defs[1].max_fwd_mps, 9.9, 1e-9)
	assert_eq(m.defs[0].max_fwd_mps, 9.0)
	var mirror := MatchSetup.new()
	mirror.map_id = "test_arena"
	mirror.start = "headon"
	mirror.add_seat(0, "test_pz")
	mirror.add_seat(1, "test_pz")
	var mm := Match.new(_db, mirror, 1)
	assert_eq(mm.defs[0], mm.defs[1], "the same tank and loadout share one def")


func test_pen_mult_scales_the_seats_gun_only() -> void:
	var s := MatchSetup.new()
	s.map_id = "test_arena"
	s.start = "headon"
	s.add_seat(0, "test_pz")
	s.add_seat(1, "test_pz")
	s.set_seat_pen_mult(1, 1.1)
	var m := Match.new(_db, s, 1)
	assert_almost_eq(m.defs[1].gun.pen_of(), 95.0 * 1.1, 1e-9)
	assert_eq(m.defs[0].gun.pen_of(), 95.0, "seat 0 unchanged (the defs are not shared with a different multiplier)")
	assert_eq(m.defs[1].gun.damage, m.defs[0].gun.damage)
	# HEAT scales too
	var h := TankDef.compose(_db, "test_pz", {"gun": "test_gun_heat"}, _rules, 0.9)
	assert_almost_eq(h.gun.pen_of("heat"), 99.0, 1e-9)


# --- the real data -------------------------------------------------------------------------------------------------------

# live data on purpose: the shipped tank files stay consistent (gun = stock gun, the default loadout composes and is valid); no numbers
func test_every_live_tank_gun_is_its_stock_gun_and_composes_by_default() -> void:
	var real := EconomyTestUtil.load_db()
	var rules := SimRules.from_dicts(real.rules("sim"), real.rules("armour"))
	assert_false(real.tank_ids().is_empty())
	for id in real.tank_ids():
		assert_eq(TankDef.stock_gun_id(real.tank(id)), real.tank(id)["gun"], "%s: gun = stock gun" % id)
		assert_eq(TankDef.check_loadout(real, id, {}), PackedStringArray(), "%s: the default loadout is valid" % id)
		var def := TankDef.compose(real, id, {}, rules)
		assert_eq(def.gun.id, real.tank(id)["gun"], "%s composes with its stock gun" % id)
		assert_eq(def.loadout["configuration"], TankConfigs.stock_id(real.tank(id)), "%s: the stock configuration" % id)
		assert_gt(def.max_hp, 0, id)


func test_real_tanks_gun_is_their_stock_gun_and_pz4g_defaults_to_the_l24() -> void:
	var real := EconomyTestUtil.snapshot_db()
	var rules := SimRules.from_dicts(real.rules("sim"), real.rules("armour"))
	for id in real.tank_ids():
		assert_eq(TankDef.stock_gun_id(real.tank(id)), real.tank(id)["gun"], "%s: gun = stock gun" % id)
	assert_eq(real.tank("pz4g")["gun"], "kwk37_l24", "B044")
	var d := TankDef.compose(real, "pz4g", {}, rules)
	assert_eq(d.gun.id, "kwk37_l24")
	assert_eq(d.barrel_length_m, 2.05)
	assert_eq(d.loadout["configuration"], "short_75")
	var l48 := TankDef.compose(real, "pz4g", {"configuration": "long_75", "gun": "kwk40_l48"}, rules)
	assert_eq(l48.barrel_length_m, 4.12)
	assert_eq(l48.plate("front").x, 80.0, "one armour set, blend: front 80")
	var duel: Dictionary = real.view("duel")["default_loadouts"]
	assert_eq(duel["pz4g"], {"configuration": "long_75", "gun": "kwk40_l48"})
	assert_eq(duel["m4_75"], {"configuration": "gun_75"})
	var armour := {"pz4g": [80, 30, 20, 11], "pz4h": [80, 30, 20, 12], "m4_75": [51, 40, 40, 20], "tiger1": [100, 80, 80, 25]}
	for id: String in armour:
		var def := TankDef.compose(real, id, {}, rules)
		assert_eq([def.plate("front").x, def.plate("side").x, def.plate("rear").x, def.roof_mm], armour[id].map(func(v: int) -> float: return float(v)), id)


# retires with kits (progression overhaul 1)
# retires with engines (progression overhaul 1)
func test_real_kits_and_engines_compose_on_their_tanks() -> void:
	var real := EconomyTestUtil.snapshot_db()
	var rules := SimRules.from_dicts(real.rules("sim"), real.rules("armour"))
	assert_eq(TankDef.compose(real, "pz4g", {"kit": "pz4_schuerzen"}, rules).plate("side").x, 40.0, "30 + 10")
	assert_eq(TankDef.compose(real, "m4_75", {"kit": "m4_front_applique"}, rules).plate("front").x, 56.0, "51 + 5")
	assert_almost_eq(TankDef.compose(real, "pz4g", {"engine": "pz4_hl120_tune"}, rules).max_fwd_mps, 10.5 * 1.05, 1e-9)


# --- configurations (ADR 0026, 0028) ------------------------------------------------------------------------------------

func _family_setup(l0: Dictionary, l1: Dictionary = {}) -> MatchSetup:
	var s := MatchSetup.new()
	s.map_id = "test_arena"
	s.start = "headon"
	s.add_seat(0, "test_family", l0)
	s.add_seat(1, "test_family", l1)
	return s


## A DataDB of the fixture where several files changed: `rel` -> mutate callable.
func _db_with_many(muts: Dictionary) -> DataDB:
	var dir := SimTestUtil.tmp_path("pl_loadout_many_%d" % _tmp.size())
	_remove(dir)
	_copy(FIXTURE, dir)
	_tmp.append(dir)
	for rel: String in muts:
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/" + rel))
		(muts[rel] as Callable).call(d)
		var f := FileAccess.open(dir + "/" + rel, FileAccess.WRITE)
		f.store_string(JSON.stringify(d, "  ", false))
		f.close()
	var db := DataDB.new()
	assert_eq(db.load_dir(dir), PackedStringArray())
	return db


func test_no_configuration_is_the_stock_one_and_its_stock_gun() -> void:
	var d := TankDef.compose(_db, "test_family", {}, _rules)
	assert_eq(d.loadout, {"configuration": "base", "gun": "test_gun_a", "kit": "", "engine": "", "hull": "", "ammo": ""})
	assert_eq(d.role, "medium")
	assert_eq(d.ability_e, "test_e_base")
	assert_eq(d.model_hull, "")
	assert_eq(d.model_turret, "")
	assert_eq(d.turret_length_m, 2.5, "no shape override")
	assert_eq(d.hull_height_m, 1.5)
	assert_eq(d.max_fwd_mps, 9.0)
	assert_eq(d.plate("front").x, 80.0)
	assert_true(d.has_turret)
	# the configuration's own stock gun, not the top-level one, when a configuration is named
	var heavy := TankDef.compose(_db, "test_family", {"configuration": "heavy_turret"}, _rules)
	assert_eq(heavy.gun.id, "test_gun_b", "heavy_turret's stock gun")
	assert_eq(TankDef.stock_gun_id(_db.tank("test_family")), "test_gun_a")
	assert_eq(TankConfigs.stock_id(_db.tank("test_family")), "base")
	assert_eq(TankConfigs.stock_id(_db.tank("test_pz")), "stock")


func test_a_tank_without_configurations_has_the_implicit_stock_configuration() -> void:
	var d := TankDef.compose(_db, "test_pz", {}, _rules)
	assert_eq(d.loadout["configuration"], "stock")
	assert_eq(d.role, "medium")
	assert_eq(d.ability_e, "stabilizer", "the tank's top-level abilities.E")
	assert_eq(TankDef.compose(_db, "test_sherman", {}, _rules).ability_e, "", "no abilities: none")
	var list := TankConfigs.list(_db.tank("test_pz"))
	assert_eq(list.size(), 1)
	assert_eq(list[0]["id"], "stock")
	assert_eq(TankConfigs.gun_ids(list[0]), PackedStringArray(["test_gun_a", "test_gun_b", "test_gun_heat"]))
	assert_eq(TankConfigs.list(_db.tank("test_sherman"))[0]["guns"][0]["gun"], "test_gun_b", "no upgrades: just its gun")
	assert_true(TankConfigs.get_config(_db.tank("test_pz"), "base").is_empty())
	assert_eq(TankDef.compose(_db, "test_pz", {"configuration": "stock"}, _rules).loadout["configuration"], "stock")
	# a configuration named "stock" is the same def as no configuration
	var m := Match.new(_db, _setup({"configuration": "stock"}), 1)
	assert_eq(m.errors, PackedStringArray())


func test_configuration_barrel_beats_the_gun_file_barrel() -> void:
	# B105: precedence configuration shape.muzzle.barrel_length_m > gun file barrel_length_m > tank shape.muzzle
	var d := TankDef.compose(_db, "test_family", {"configuration": "heavy_turret", "gun": "test_gun_heat"}, _rules)
	assert_eq(d.barrel_length_m, 3.4, "the configuration's 3.4 beats test_gun_heat's own 1.8")
	var g := TankDef.compose(_db, "test_pz", {"gun": "test_gun_heat"}, _rules)
	assert_eq(g.barrel_length_m, 1.8, "no configuration barrel: the gun file's beats the tank's 3.0")
	# the real data: one gun file (kwk40_l48, 4.12) on three mounts
	var real := EconomyTestUtil.snapshot_db()
	var rules := SimRules.from_dicts(real.rules("sim"), real.rules("armour"))
	assert_eq(TankDef.compose(real, "pz4g", {"configuration": "long_75"}, rules).barrel_length_m, 4.12, "Pz IV: the gun file")
	assert_eq(TankDef.compose(real, "stug3", {"configuration": "long_75"}, rules).barrel_length_m, 3.99, "StuG: its configuration")
	assert_eq(TankDef.compose(real, "jagdpanzer_iv", {}, rules).barrel_length_m, 4.36,
		"Jagdpanzer IV: its configuration (drawing-measured, models-t2)")
	assert_eq(TankDef.compose(real, "brummbaer", {}, rules).barrel_length_m, 2.42, "Brummbär: its configuration, not the gun file's 2.6")
	assert_eq(TankDef.compose(real, "pz2", {}, rules).barrel_length_m, 1.58, "pz2 gun_20 over the shared kwk38_l55_20's 2.2")
	assert_eq(TankDef.compose(real, "luchs", {}, rules).barrel_length_m, 2.2, "luchs keeps the shared gun file's")


func test_configuration_shape_override_changes_the_hit_boxes() -> void:
	var d := TankDef.compose(_db, "test_family", {"configuration": "heavy_turret"}, _rules)
	assert_eq(d.turret_length_m, 3.0)
	assert_eq(d.turret_box_offset_m, -0.2)
	assert_eq(d.turret_width_m, 2.2, "keys not overridden keep the family's value")
	assert_eq(d.hull_height_m, 1.6)
	assert_eq(d.barrel_length_m, 3.4, "shape.muzzle.barrel_length_m: the tank's muzzle; test_gun_b has no barrel of its own")
	assert_almost_eq(d.bound_radius_m, maxf(0.5 * Vector2(6.0, 2.9).length(), 0.2 + 0.2 + 0.5 * Vector2(3.0, 2.2).length()), 1e-9)
	var m := Match.new(_db, _family_setup({"configuration": "heavy_turret"}), 1)
	assert_eq(m.errors, PackedStringArray())
	var t := m.state.tanks[0]
	assert_eq(t.def.turret_length_m, 3.0)
	assert_eq(m.state.tanks[1].def.turret_length_m, 2.5, "the other seat has the base configuration")
	assert_almost_eq(t.turret_obb().half_len, 1.5, 1e-6)
	assert_almost_eq(m.state.tanks[1].turret_obb().half_len, 1.25, 1e-6)
	assert_eq(_db.tank("test_family")["shape"]["turret"]["length_m"], 2.5, "composing never changes the data")


func test_configuration_armour_add_and_mobility_multipliers() -> void:
	var base := TankDef.compose(_db, "test_family", {}, _rules)
	var d := TankDef.compose(_db, "test_family", {"configuration": "heavy_turret"}, _rules)
	assert_eq(d.plate("front").x, 100.0, "80 + 20")
	assert_almost_eq(d.plate("front").y, deg_to_rad(15.0), 1e-6, "the slope stays")
	assert_eq(d.plate("side").x, 30.0)
	assert_eq(d.plate("rear").x, 20.0)
	assert_eq(d.roof_mm, 17.0, "12 + 5")
	assert_almost_eq(d.max_fwd_mps, 9.0 * 0.9, 1e-9)
	assert_almost_eq(d.max_rev_mps, 3.0 * 0.9, 1e-9, "speed_mult covers reverse")
	assert_almost_eq(d.accel_mps2, 2.0 * 0.8, 1e-9)
	assert_almost_eq(d.turn_rad_s, deg_to_rad(35.0) * 0.9, 1e-9)
	assert_almost_eq(d.turn_moving_rad_s, deg_to_rad(25.0) * 0.9, 1e-9, "turn_mult covers both turn rates")
	assert_almost_eq(d.traverse_rad_s, base.traverse_rad_s * 0.5, 1e-9, "traverse_mult")
	assert_eq(d.brake_mps2, 6.0, "braking is not a multiplier")
	assert_eq(base.roof_mm, 12.0)


func test_a_casemate_configuration_drops_the_turret() -> void:
	var d := TankDef.compose(_db, "test_family", {"configuration": "casemate"}, _rules)
	assert_false(d.has_turret)
	assert_true(d.casemate)
	assert_almost_eq(d.gun_arc_rad, deg_to_rad(12.0), 1e-9)
	assert_eq(d.turret_length_m, 0.0)
	assert_eq(d.pivot_offset_m, 0.0, "a casemate gun pivots on the hull centre")
	assert_eq(d.role, "td")
	assert_eq(d.turret_top_m(), d.hull_height_m)
	var m := Match.new(_db, _family_setup({"configuration": "casemate"}), 1)
	assert_null(m.state.tanks[0].turret_obb())
	assert_not_null(m.state.tanks[1].turret_obb())
	assert_true(TankDef.compose(_db, "test_family", {}, _rules).has_turret, "the stock configuration keeps the turret")


func test_configuration_fields_role_ability_and_model() -> void:
	var d := TankDef.compose(_db, "test_family", {"configuration": "heavy_turret"}, _rules)
	assert_eq(d.role, "heavy")
	assert_eq(d.ability_e, "test_e_heavy")
	assert_eq(d.model_hull, "", "model.hull null = the base part")
	assert_eq(d.model_turret, "test_big")
	var c := TankDef.compose(_db, "test_family", {"configuration": "casemate"}, _rules)
	assert_eq(c.role, "td")
	assert_eq(c.ability_e, "test_e_td")
	assert_eq(c.model_turret, "")


func test_order_is_configuration_then_gun_then_kit() -> void:
	var db := _db_with_many({
		"guns/test_gun_heat.json": func(g: Dictionary) -> void:
			g["shape_override"] = {"turret": {"length_m": 3.5, "height_m": 1.2}, "hull": {"height_m": 1.7}},
		"kits/test_skirt.json": func(k: Dictionary) -> void:
			k["shape_override"] = {"turret": {"length_m": 4.0}},
	})
	var cfg_only := TankDef.compose(db, "test_family", {"configuration": "heavy_turret"}, _rules)
	assert_eq(cfg_only.turret_length_m, 3.0, "the configuration's turret length")
	var with_gun := TankDef.compose(db, "test_family", {"configuration": "heavy_turret", "gun": "test_gun_heat"}, _rules)
	assert_eq(with_gun.turret_length_m, 3.5, "the gun's override wins over the configuration's")
	assert_eq(with_gun.turret_height_m, 1.2)
	assert_eq(with_gun.turret_box_offset_m, -0.2, "keys only the configuration set stay")
	assert_eq(with_gun.hull_height_m, 1.7, "the gun's hull key wins over the configuration's 1.6")
	var with_kit := TankDef.compose(db, "test_family", {"configuration": "heavy_turret", "gun": "test_gun_heat", "kit": "test_skirt"}, _rules)
	assert_eq(with_kit.turret_length_m, 4.0, "the kit wins over the gun")
	assert_eq(with_kit.turret_height_m, 1.2)
	# armour: configuration add and kit add stack; speed: configuration x kit x engine
	assert_eq(with_kit.plate("side").x, 35.0, "30 + the kit's 5 (the configuration adds nothing to the side)")
	assert_eq(with_kit.plate("front").x, 100.0)
	var all := TankDef.compose(db, "test_family", {"configuration": "heavy_turret", "kit": "test_skirt", "engine": "test_engine_b"}, _rules)
	assert_almost_eq(all.max_fwd_mps, 9.0 * 0.9 * 0.97 * 1.2, 1e-9, "configuration x kit x engine")
	assert_almost_eq(all.turn_rad_s, deg_to_rad(35.0) * 0.9 * 1.1, 1e-9)
	assert_almost_eq(all.accel_mps2, 2.0 * 0.8 * 1.3, 1e-9)


func test_configuration_loadout_errors() -> void:
	var cases := [
		[{"configuration": "ghost"}, "configuration 'ghost' does not exist"],
		[{"configuration": "planned_support"}, "configuration 'planned_support' is planned"],
		[{"configuration": ""}, "loadout configuration must be an id string"],
		[{"gun": "test_gun_b"}, "gun 'test_gun_b' is not in the guns of configuration 'base'"],
		[{"configuration": "heavy_turret", "gun": "test_gun_a"}, "gun 'test_gun_a' is not in the guns of configuration 'heavy_turret'"],
		[{"configuration": "heavy_turret", "kit": "test_plate"}, "kit 'test_plate' is excluded by configuration 'heavy_turret'"],
		[{"configuration": "casemate", "engine": "test_engine_b"}, "engine 'test_engine_b' is excluded by configuration 'casemate'"],
		[{"kit": "ghost"}, "kit 'ghost' is not in its upgrades.kits"],
		[{"turbo": 1}, "unknown loadout key 'turbo' (only configuration, gun, kit, engine, hull, ammo)"],
	]
	for c: Array in cases:
		var errs := Match.check_setup(_db, _family_setup(c[0]))
		var found := false
		for e in errs:
			found = found or e.contains(c[1])
		assert_true(found, "%s in %s" % [c[1], errs])
		assert_eq(Match.new(_db, _family_setup(c[0]), 1).state.tanks.size(), 0, "no match with %s" % str(c[0]))
	# valid ones
	for ok: Dictionary in [{}, {"configuration": "base"}, {"configuration": "heavy_turret", "gun": "test_gun_heat"},
			{"configuration": "heavy_turret", "kit": "test_skirt", "engine": "test_engine_b"},
			{"configuration": "casemate", "kit": "test_plate", "engine": "test_engine_a"}, {"kit": "test_plate"}]:
		assert_eq(Match.check_setup(_db, _family_setup(ok)), PackedStringArray(), str(ok))
	# the shop rules are not checked: the end of a gun line without owning the first
	assert_eq(Match.check_setup(_db, _family_setup({"configuration": "heavy_turret", "gun": "test_gun_heat"})), PackedStringArray())
	# an unknown / planned configuration does not also report its gun
	var errs := Match.check_setup(_db, _family_setup({"configuration": "ghost", "gun": "test_gun_b"}))
	assert_eq(errs.size(), 1, str(errs))


func test_the_configuration_is_in_the_state_hash_and_defs_are_not_shared_across_configurations() -> void:
	var a := Match.new(_db, _family_setup({"configuration": "heavy_turret"}), 5)
	var b := Match.new(_db, _family_setup({"configuration": "heavy_turret"}), 5)
	var c := Match.new(_db, _family_setup({"configuration": "casemate"}), 5)
	var base := Match.new(_db, _family_setup({}), 5)
	assert_eq(a.state_hash(), b.state_hash(), "the same setup gives the same match")
	assert_ne(a.state_hash(), c.state_hash(), "another configuration, another hash")
	assert_ne(a.state_hash(), base.state_hash())
	# the same gun and loadout otherwise: only the configuration id differs (tank id and hp are equal)
	var s1 := _family_setup({"configuration": "base", "gun": "test_gun_a"}, {"configuration": "casemate", "gun": "test_gun_a"})
	var m := Match.new(_db, s1, 1)
	assert_ne(m.defs[0], m.defs[1], "seats of one tank with different configurations do not share a def")
	assert_eq(m.defs[0].loadout["configuration"], "base")
	assert_eq(m.defs[1].loadout["configuration"], "casemate")
	for i in 60:
		a.step({0: TankCommand.make(1.0, 0.2, Vector2(0, -40), true)})
		b.step({0: TankCommand.make(1.0, 0.2, Vector2(0, -40), true)})
	assert_eq(a.state_hash(), b.state_hash())


# live data on purpose: every shipped configuration composes with each of its guns (structure and relations, no numbers)
func test_every_built_real_configuration_composes_with_each_of_its_guns() -> void:
	var real := EconomyTestUtil.load_db()
	var rules := SimRules.from_dicts(real.rules("sim"), real.rules("armour"))
	var legacy: Dictionary = real.abilities()["legacy_ids"]
	var built := 0
	var casemates := 0
	for tank_id in real.tank_ids():   # every real tank with explicit configurations (the roster grows: nothing is listed by hand)
		var t := real.tank(tank_id)
		if not TankConfigs.has_explicit(t):
			continue
		for c: Dictionary in TankConfigs.list(t):
			if TankConfigs.is_planned(c):
				assert_eq(TankDef.check_loadout(real, tank_id, {"configuration": c["id"]}).size(), 1, "%s/%s planned" % [tank_id, c["id"]])
				continue
			built += 1
			for gun_id in TankConfigs.gun_ids(c):
				var l := {"configuration": c["id"], "gun": gun_id}
				assert_eq(TankDef.check_loadout(real, tank_id, l), PackedStringArray(), str(l))
				var def := TankDef.compose(real, tank_id, l, rules)
				assert_eq(def.gun.id, gun_id)
				assert_eq(def.role, c["role"], str(l))
				if c.has("abilities") and (c["abilities"] as Dictionary).has("E"):
					assert_eq(def.ability_e, legacy.get(c["abilities"]["E"], c["abilities"]["E"]), "E of the configuration (legacy ids mapped): %s" % str(l))
				assert_eq(def.loadout["configuration"], c["id"])
				var casemate: bool = bool(c.get("casemate", (t["turret"] as Dictionary).get("casemate", false)))   # a conversion, or a casemate family (StuG III)
				assert_eq(def.has_turret, not casemate, "a casemate configuration has no turret box: %s" % str(l))
				assert_eq(def.casemate, casemate, str(l))
				if casemate:
					casemates += 1
					assert_gt(def.gun_arc_rad, 0.0, "a casemate has a gun arc: %s" % str(l))
				if c.has("hp"):
					assert_eq(def.max_hp, int(c["hp"]), "a configuration's own hp: %s" % str(l))
				assert_gt(def.max_hp, 0)
				var db_gun: Dictionary = real.gun(gun_id)
				assert_eq(def.gun.is_magazine(), db_gun.has("magazine"), "magazine keys reach the GunDef: %s" % gun_id)
	assert_gte(built, 6, "at least pz4g short_75 / long_75 / howitzer_105 and m4_75 gun_75 / gun_76 / howitzer_105 are built")
	assert_gte(casemates, 1, "the casemate conversions (Jagdpanzer IV, Brummbaer, StuG III) are built")


func test_real_tier_2_configurations_and_b057_boxes() -> void:
	var real := EconomyTestUtil.snapshot_db()
	var rules := SimRules.from_dicts(real.rules("sim"), real.rules("armour"))
	# Sherman: the T23 turret box (B057)
	var t23 := TankDef.compose(real, "m4_75", {"configuration": "gun_76"}, rules)
	assert_eq(t23.gun.id, "m1a1_76")
	assert_eq([t23.turret_length_m, t23.turret_width_m, t23.turret_height_m, t23.turret_box_offset_m], [2.47, 2.06, 0.78, -0.01])
	assert_eq(t23.turret_ring_height_m, 1.92, "the ring does not move")
	assert_eq(t23.model_turret, "t23")
	var h105 := TankDef.compose(real, "m4_75", {"configuration": "howitzer_105"}, rules)
	assert_eq([h105.turret_length_m, h105.turret_width_m, h105.turret_height_m, h105.turret_box_offset_m], [2.21, 2.0, 0.725, 0.06])
	assert_eq(h105.model_turret, "m4_105")
	assert_eq(h105.gun.id, "m4_105")
	var s75 := TankDef.compose(real, "m4_75", {}, rules)
	assert_eq(s75.loadout["configuration"], "gun_75")
	assert_eq([s75.turret_length_m, s75.turret_box_offset_m], [2.05, 0.13])
	assert_eq(s75.barrel_length_m, 2.80, "m3_75 barrel 2.95 -> 2.80 (B057): the muzzle of the model")
	assert_eq(s75.model_turret, "")
	assert_eq(s75.hull_width_m, 2.62)
	var base := TankDef.compose(real, "pz4g", {}, rules)
	assert_eq([base.hull_width_m, base.turret_length_m, base.turret_width_m], [2.88, 2.7, 2.0])
	var howitzer := TankDef.compose(real, "pz4g", {"configuration": "howitzer_105"}, rules)
	assert_eq(howitzer.gun.id, "kwk_105_pz4")
	assert_eq(howitzer.model_turret, "pz4_105")
	assert_eq(howitzer.ability_e, "demolition_shot", "the data says demo_shot; legacy_ids maps it")
	assert_eq(howitzer.barrel_length_m, 2.85)
	var long := TankDef.compose(real, "pz4g", {"configuration": "long_75"}, rules)
	assert_eq(long.gun.id, "kwk40_l48", "long_75's stock (and only) gun is the L/48")
	assert_eq(long.ability_e, "vision_port_shot")
	assert_eq(TankDef.compose(real, "pz4g", {}, rules).ability_e, "quick_lay")
	# the 105 game fit mirrors the m4_105 values
	for key in ["reload_s", "shell_speed_mps", "max_range_m", "damage", "arcing", "gravity_mult", "max_elevation_deg", "min_elevation_deg", "ammo", "dispersion", "default_ammo"]:
		assert_eq(real.gun("kwk_105_pz4")[key], real.gun("m4_105")[key], key)
	# the howitzers fire HE (ADR 0020 amendment), the L/43 stays a data file nobody fits
	for gun_id in ["m4_105", "kwk_105_pz4"]:
		var g := GunDef.from_dict(gun_id, real.gun(gun_id), rules)
		assert_eq(g.default_ammo, "he", gun_id)
		assert_eq(g.pen_of("he"), 50.0, "flat HE pen")
		assert_false(g.ammo.has("heat"), "no HEAT any more")
		assert_eq(g.base_damage("he"), 200.0)
	assert_true(real.has_gun("kwk40_l43"), "unused but valid data (the art spec references it)")
	var long_guns: Array = TankConfigs.get_config(real.tank("pz4g"), "long_75")["guns"]
	assert_eq(long_guns.size(), 1, "long_75: the L/48 only")
	assert_eq(long_guns[0]["gun"], "kwk40_l48")
	# a planned configuration is not usable, and the old gun-only loadouts fail on the other configuration
	assert_false(TankDef.check_loadout(real, "pz4g", {"configuration": "engineer"}).is_empty(), "engineer stays planned")
	assert_false(TankDef.check_loadout(real, "pz4g", {"configuration": "jagdpanzer_iv"}).is_empty(), "the Jagdpanzer IV left the Pz IV family")
	assert_eq(TankDef.check_loadout(real, "jagdpanzer_iv", {"configuration": "long_75"}), PackedStringArray(), "the Jagdpanzer IV is built")
	var jagd := TankDef.compose(real, "jagdpanzer_iv", {"configuration": "long_75"}, rules)
	assert_true(jagd.casemate)
	assert_false(jagd.has_turret)
	assert_eq(jagd.role, "td")
	assert_eq(jagd.gun.id, "kwk40_l48")
	assert_false(TankDef.check_loadout(real, "pz4g", {"gun": "kwk40_l48"}).is_empty(), "the L/48 is in long_75, not in the stock short_75")
	var tiger: Array[String] = []
	for c: Dictionary in TankConfigs.list(real.tank("tiger1")):
		tiger.append(str(c["id"]))
	assert_eq(tiger, ["gun_88", "breakthrough"], "the Tiger family: the stock gun_88 and the planned breakthrough preset")


# retires with kits (progression overhaul 1)
func test_real_kits_widen_the_hulls_and_turret_boxes() -> void:
	var real := EconomyTestUtil.snapshot_db()
	var rules := SimRules.from_dicts(real.rules("sim"), real.rules("armour"))
	# the side kit widens the hull on both
	assert_eq(TankDef.compose(real, "m4_75", {"kit": "m4_side_applique"}, rules).hull_width_m, 2.82)
	assert_eq(TankDef.compose(real, "m4_75", {"configuration": "gun_76", "kit": "m4_side_applique"}, rules).hull_width_m, 2.82)
	assert_eq(real.kit("m4_front_applique")["model"], {"hull": "m4a2"})
	assert_eq(real.kit("m4_front_applique")["model_parts"], ["track_links"])
	# Pz IV: Schuerzen widen the hull and the turret box
	var sk := TankDef.compose(real, "pz4g", {"kit": "pz4_schuerzen"}, rules)
	assert_eq(sk.hull_width_m, 3.33)
	assert_eq([sk.turret_length_m, sk.turret_width_m, sk.turret_box_offset_m], [3.05, 2.55, -0.37])
	assert_eq(sk.turret_height_m, 0.62, "heights unchanged")
	assert_eq(sk.plate("side").x, 40.0)
	assert_eq(TankDef.check_loadout(real, "pz4g", {"configuration": "long_75", "gun": "kwk40_l48", "kit": "pz4_schuerzen"}), PackedStringArray())


# The Sherman 76's HVAP is an ability reading an `apcr` table of the gun, and the short 7.5 cm default round is HEAT. Note: both change
# in the progression overhaul (HVAP becomes a round, kwk37_l24 defaults to HE): re-pin these lines there.
func test_real_hvap_ability_and_the_short_75_pin_todays_ammunition() -> void:
	var real := EconomyTestUtil.snapshot_db()
	var rules := SimRules.from_dicts(real.rules("sim"), real.rules("armour"))
	assert_eq(TankDef.compose(real, "m4_75", {"configuration": "gun_76"}, rules).ability_e, "hvap")
	assert_false(real.gun("m1a1_76")["ammo"]["apcr"].is_empty(), "hvap has its M93 table")
	assert_eq(GunDef.from_dict("kwk37_l24", real.gun("kwk37_l24"), rules).default_ammo, "heat", "the short 75 keeps HEAT")


# retires with gold gun lines (progression overhaul 1): the stock gun inside a configuration is free, the configuration has a gold price
func test_real_long_75_gun_line_and_configuration_prices() -> void:
	var real := EconomyTestUtil.snapshot_db()
	var long_guns: Array = TankConfigs.get_config(real.tank("pz4g"), "long_75")["guns"]
	assert_eq(float(long_guns[0]["price"]), 0.0, "stock inside the configuration")
	assert_eq(float(TankConfigs.get_config(real.tank("pz4g"), "long_75")["price"]), 400.0, "the configuration price is unchanged")


func test_tank_family_split_conversions_compose_with_their_pinned_numbers() -> void:
	# ADR 0026 amendment 2026-12-01: Jagdpanzer IV, Brummbär and M10 are tank families of their own; the numbers are the ones the
	# conversion configurations of pz4g / m4_75 composed to (checked against the old composition when they were split out)
	var real := EconomyTestUtil.snapshot_db()
	var rules := SimRules.from_dicts(real.rules("sim"), real.rules("armour"))
	var jagd := TankDef.compose(real, "jagdpanzer_iv", {}, rules)
	assert_eq(jagd.loadout["configuration"], "long_75", "the one configuration is the stock one")
	assert_eq([jagd.role, jagd.tier, jagd.max_hp, jagd.gun.id, jagd.ability_e, jagd.ability_q], ["td", 2, 600, "kwk40_l48", "smoke_dischargers", "ambush"])
	assert_true(jagd.casemate)
	assert_false(jagd.has_turret)
	assert_almost_eq(rad_to_deg(jagd.gun_arc_rad), 12.0, 1e-9)
	assert_eq(jagd.plates["front"], Vector2(60.0, deg_to_rad(50.0)))
	assert_eq(jagd.max_fwd_mps, 10.5, "the Pz IV G's mobility")
	assert_eq([jagd.model_hull, jagd.model_turret], ["jagdpanzer_iv", "jagdpanzer_iv"])
	var brum := TankDef.compose(real, "brummbaer", {}, rules)
	assert_eq(brum.loadout["configuration"], "howitzer_150")
	assert_eq([brum.role, brum.tier, brum.max_hp, brum.gun.id, brum.ability_e, brum.ability_q], ["heavy", 2, 750, "stuh43_150", "demolition_shot", "brace"])
	assert_true(brum.casemate)
	assert_almost_eq(rad_to_deg(brum.gun_arc_rad), 10.0, 1e-9)
	assert_eq(brum.plates["front"], Vector2(100.0, deg_to_rad(40.0)))
	assert_almost_eq(brum.max_fwd_mps, 10.5 * 0.9, 1e-9, "x0.9 speed baked into the data")
	assert_almost_eq(brum.max_rev_mps, 4.2 * 0.9, 1e-9)
	assert_almost_eq(brum.accel_mps2, 4.5 * 0.85, 1e-9, "x0.85 accel")
	assert_almost_eq(rad_to_deg(brum.turn_rad_s), 55.0 * 0.9, 1e-9, "x0.9 turn")
	var m10 := TankDef.compose(real, "m10", {}, rules)
	assert_eq(m10.loadout["configuration"], "gun_3in")
	assert_eq([m10.role, m10.tier, m10.max_hp, m10.gun.id, m10.ability_e, m10.ability_q], ["td", 2, 600, "m7_3in", "fighting_withdrawal", "ambush"])
	assert_false(m10.casemate, "an open turret, not a casemate")
	assert_true(m10.has_turret)
	assert_eq(m10.plates["front"], Vector2(40.0, deg_to_rad(55.0)))
	assert_almost_eq(m10.max_fwd_mps, 11.5 * 1.1, 1e-9, "x1.1 speed baked into the data")
	assert_almost_eq(rad_to_deg(m10.traverse_rad_s), 20.0, 1e-9, "x0.4 traverse baked into the data")
	assert_eq(m10.hull_width_m, 2.96)
	# prices: the old parent price + the old conversion price
	assert_eq([int(real.tank("jagdpanzer_iv")["price"]), int(real.tank("brummbaer")["price"]), int(real.tank("m10")["price"])], [2200, 2300, 2200])


# retires with kits (progression overhaul 1)
# retires with engines (progression overhaul 1)
func test_tank_family_split_conversions_keep_their_kit_and_engine_lists() -> void:
	# kits / engine: the two Pz IV conversions keep the Pz IV G's list, the M10 has none (the Sherman's did not apply)
	var real := EconomyTestUtil.snapshot_db()
	for id in ["jagdpanzer_iv", "brummbaer"]:
		assert_eq(TankConfigs.family_ids(real.tank(id), "kit"), PackedStringArray(["pz4_front_plates", "pz4_schuerzen"]), id)
		assert_eq(TankConfigs.family_ids(real.tank(id), "engine"), PackedStringArray(["pz4_hl120_tune"]), id)
		assert_eq(Shop.kit_price(real.tank(id), "pz4_front_plates"), 250)
		assert_eq(Shop.kit_price(real.tank(id), "pz4_schuerzen"), 300)
		assert_eq(Shop.engine_price(real.tank(id), "pz4_hl120_tune"), 250)
	assert_true(TankConfigs.family_ids(real.tank("m10"), "kit").is_empty())
	assert_true(TankConfigs.family_ids(real.tank("m10"), "engine").is_empty())
	assert_false(TankDef.check_loadout(real, "m10", {"kit": "m4_front_applique"}).is_empty(), "no Sherman kit on the M10")
	assert_eq(TankDef.check_loadout(real, "jagdpanzer_iv", {"kit": "pz4_schuerzen", "engine": "pz4_hl120_tune"}), PackedStringArray())


func test_parent_families_keep_only_their_own_configurations() -> void:
	var real := EconomyTestUtil.snapshot_db()
	var pz4: Array[String] = []
	for c: Dictionary in TankConfigs.list(real.tank("pz4g")):
		pz4.append(str(c["id"]))
	assert_eq(pz4, ["short_75", "long_75", "howitzer_105", "engineer"], "the conversions are tanks of their own now")
	var sherman: Array[String] = []
	for c: Dictionary in TankConfigs.list(real.tank("m4_75")):
		sherman.append(str(c["id"]))
	assert_eq(sherman, ["gun_75", "gun_76", "howitzer_105", "jumbo", "firefly"], "M10 left, M32 / M36 are planned roster families")
	# the rosters list the three at tier 2 as built families
	for pair: Array in [["germany", "jagdpanzer_iv"], ["germany", "brummbaer"], ["allies", "m10"]]:
		var info := Shop.roster_find(real, pair[0], pair[1])
		assert_eq(int(info["tier"]), 2, "%s is a tier 2 family" % pair[1])
		assert_false((info["entry"] as Dictionary).has("planned"), "built")
	# the planned conversions are planned families, not configurations of a parent
	for pair: Array in [["germany", "bergepanther", 3], ["germany", "jagdtiger", 4], ["allies", "m32", 2],
			["allies", "fv4005", 4]]:
		var info := Shop.roster_find(real, pair[0], pair[1])
		assert_eq(int(info["tier"]), int(pair[2]), "%s tier" % pair[1])
		assert_true(bool((info["entry"] as Dictionary).get("planned", false)), "%s is planned" % pair[1])
		assert_false(real.has_tank(pair[1]))
	for pair: Array in [["germany", "tiger2"], ["allies", "centurion"]]:
		for c: Dictionary in Shop.roster_find(real, pair[0], pair[1])["entry"]["configurations"]:
			assert_false(["bergepanther", "jagdpanther", "jagdtiger", "fv4005"].has(str(c["id"])), "%s/%s moved out" % [pair[1], c["id"]])
	# the tier 3 families are built (2026-12-02); a built family has no planned flag and its tank file
	for pair: Array in [["germany", "panther"], ["germany", "tiger1"], ["germany", "jagdpanther"], ["allies", "comet"], ["allies", "pershing"],
			["allies", "m36"]]:
		var info := Shop.roster_find(real, pair[0], pair[1])
		assert_eq(int(info["tier"]), 3, "%s is a tier 3 family" % pair[1])
		assert_false((info["entry"] as Dictionary).has("planned"), "%s is built" % pair[1])
		assert_true(real.has_tank(pair[1]))


func test_an_old_conversion_configuration_id_gets_the_own_tank_hint() -> void:
	var real := EconomyTestUtil.snapshot_db()
	var p := TankDef.check_loadout(real, "m4_75", {"configuration": "m10"})
	assert_eq(p.size(), 1)
	assert_true(p[0].contains("configuration 'm10' is now its own tank (ADR 0026 amendment): pick tank m10"), p[0])
	assert_true(TankDef.check_loadout(real, "pz4g", {"configuration": "brummbaer"})[0].contains("pick tank brummbaer"))
	assert_true(TankDef.check_loadout(real, "pz4g", {"configuration": "jagdpanzer_iv"})[0].contains("pick tank jagdpanzer_iv"))
	var plain := TankDef.check_loadout(real, "m4_75", {"configuration": "no_such_one"})
	assert_true(plain[0].contains("does not exist"), "an id that is no tank keeps the plain message")
	assert_false(plain[0].contains("own tank"))
	# without the tank list (the pure helper's default) the plain message
	assert_true(TankConfigs.loadout_problems(real.tank("m4_75"), {"configuration": "m10"})[0].contains("does not exist"))


# live data on purpose: the shipped rosters list only built tank files, on the right side and nation (structure and counts, no numbers)
func test_real_rosters_list_families_and_the_allies_have_no_ussr() -> void:
	var real := EconomyTestUtil.load_db()
	var seen_built: Array[String] = []
	for side in ["germany", "allies"]:
		var r := real.roster(side)
		assert_eq((r["tiers"] as Array).size(), 6)
		for tier: Dictionary in r["tiers"]:
			for f: Dictionary in tier["families"]:
				var nation: String = str(f["nation"]) if f.has("nation") else str(real.tank(f["id"])["nation"])
				assert_ne(nation, "ussr", "%s/%s" % [side, f["id"]])
				assert_eq(side == "germany", nation == "germany")
				if not f.get("planned", false):
					seen_built.append(f["id"])
					assert_true(real.has_tank(f["id"]), "a built roster family is a tank file: %s" % f["id"])
					assert_eq(real.tank(f["id"])["side"], side, f["id"])
	for id in ["pz4g", "m4_75"]:
		assert_true(seen_built.has(id), "%s is built" % id)
	assert_eq(seen_built.size(), real.tank_ids().size() - ["pz4h"].size(), "every tank file is a built family except the Phase 1 tank kept as data (pz4h)")
	assert_true(seen_built.has("tiger1"), "tiger1 is the roster family since 2026-12-02")
	assert_true(real.has_tank("pz4h"))


# --- configurations and the crew (roadmap 2.4) ---------------------------------------------------------------------

func test_crew_ranks_and_a_skill_pick_keep_the_configuration_loadout_and_e() -> void:
	var s := MatchSetup.new()
	s.map_id = "test_arena"
	s.start = "headon"
	s.crew_xp = true
	s.add_seat(0, "test_family", {"configuration": "heavy_turret"})
	s.add_seat(1, "test_sherman")
	s.set_seat_crew(0, 2, {"mobility": 1})
	var m := Match.new(_db, s, 1)
	assert_eq(m.errors, PackedStringArray())
	var plain := Match.new(_db, _setup_family("heavy_turret"), 1)
	assert_ne(Match.def_key(s.seats[0]), Match.def_key(_setup_family("base").seats[0]), "the configuration is in the def key")
	var before := m.defs[0]
	assert_eq(before.loadout["configuration"], "heavy_turret")
	assert_eq(before.ability_e, "test_e_heavy", "E of the active configuration")
	assert_gt(before.max_fwd_mps, plain.defs[0].max_fwd_mps, "the crew rank applies on top of the configuration")
	var t := m.state.tanks[0]
	t.crew.offers = ["fast_loader"]
	var cmd := TankCommand.new()
	cmd.crew_pick = "fast_loader"
	m.step({0: cmd})
	assert_ne(m.defs[0], before, "recomposed after the pick")
	assert_eq(m.defs[0].loadout, before.loadout, "same configuration / gun / kit / engine")
	assert_eq(m.defs[0].ability_e, "test_e_heavy")
	assert_eq(m.defs[0].role, before.role)
	assert_almost_eq(m.defs[0].gun.reload_s, before.gun.reload_s * 0.96, 0.0001)


func _setup_family(configuration: String) -> MatchSetup:
	var s := MatchSetup.new()
	s.map_id = "test_arena"
	s.start = "headon"
	s.add_seat(0, "test_family", {"configuration": configuration})
	s.add_seat(1, "test_sherman")
	return s


# --- configuration `armour` and `hp` (full replacement, before armour_add) ------------------------------------------------

const _CONVERSION_ARMOUR := {"front": {"mm": 60.0, "slope_deg": 40.0}, "side": {"mm": 35.0, "slope_deg": 0.0},
	"rear": {"mm": 25.0, "slope_deg": 5.0}, "roof_mm": 8.0}


func _db_with_conversion(extra: Dictionary = {}) -> DataDB:
	return _db_with("tanks/germany/test_family.json", func(d: Dictionary) -> void:
		var c: Dictionary = d["configurations"][1]   # heavy_turret: armour_add front +20 / roof +5
		c["armour"] = _CONVERSION_ARMOUR.duplicate(true)
		c["hp"] = 321
		for k: String in extra:
			c[k] = extra[k])


func test_a_configuration_armour_and_hp_replace_the_tanks() -> void:
	var db := _db_with_conversion()
	var base := TankDef.compose(db, "test_family", {}, _rules)
	assert_eq(base.max_hp, 500, "the stock configuration keeps the tank's hp")
	assert_eq(base.plate("front").x, 80.0)
	var d := TankDef.compose(db, "test_family", {"configuration": "heavy_turret"}, _rules)
	assert_eq(d.max_hp, 321, "hp replaces the tank's")
	assert_eq(d.plate("front").x, 80.0, "60 (the configuration's own plate) + 20 (armour_add on top)")
	assert_almost_eq(d.plate("front").y, deg_to_rad(40.0), 1e-6, "the slope is the configuration's")
	assert_eq(d.plate("side").x, 35.0, "the tank's 30 is replaced, not added to")
	assert_eq(d.plate("rear").x, 25.0)
	assert_almost_eq(d.plate("rear").y, deg_to_rad(5.0), 1e-6)
	assert_eq(d.roof_mm, 13.0, "8 + 5 from armour_add")
	var m := Match.new(db, _family_setup({"configuration": "heavy_turret"}), 1)
	assert_eq(m.errors, PackedStringArray())
	assert_eq(m.state.tanks[0].max_hp, 321)
	assert_eq(m.state.tanks[0].hp, 321)
	assert_eq(m.state.tanks[1].max_hp, 500, "the other seat has the base configuration")
	assert_eq(db.tank("test_family")["armour"]["front"]["mm"], 80, "composing never changes the data")


func test_a_configuration_with_armour_only_keeps_the_hp_and_one_with_hp_only_keeps_the_plates() -> void:
	var only_armour := _db_with("tanks/germany/test_family.json", func(d: Dictionary) -> void:
		d["configurations"][2]["armour"] = _CONVERSION_ARMOUR.duplicate(true))
	var a := TankDef.compose(only_armour, "test_family", {"configuration": "casemate"}, _rules)
	assert_eq(a.max_hp, 500)
	assert_eq(a.plate("front").x, 60.0, "no armour_add on the casemate configuration: exactly the replacement")
	var only_hp := _db_with("tanks/germany/test_family.json", func(d: Dictionary) -> void:
		d["configurations"][2]["hp"] = 650)
	var h := TankDef.compose(only_hp, "test_family", {"configuration": "casemate"}, _rules)
	assert_eq(h.max_hp, 650)
	assert_eq(h.plate("front").x, 80.0)
	assert_almost_eq(h.plate("rear").y, deg_to_rad(10.0), 1e-6)

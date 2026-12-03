class_name EconomyTestUtil
extends RefCounted
## Helpers of the match economy tests (test_economy, test_shop, test_items): matches on the `lanes_01` data, tanks / units
## placed by hand, and a copy of the data dir that a test can edit. Call [method cleanup] in `after_each`.
##
## Which data a test runs on (progression overhaul 1.0; the numbers in `data/` get retuned, a rule test must not notice):
## - **Rule tests** (bounty formula, wave gold split, price checks, passive steps, ...) use the **snapshot**:
##   [method snapshot_db] / [method snapshot_edited_db] / [method snapshot_edited_load]. `tests/fixtures/data_snapshot/` is a frozen
##   copy of `data/` ("kept in step with the schema, not with the tuning", see its README). A rule test that wants other numbers
##   sets them itself through the `mutate` callable, so the number it asserts is visible in the test.
## - **Content tests** that pin the live files on purpose (structure, ids, relations, "every price > 0") use [method load_db] /
##   [method edited_db] / [method edited_load] = LIVE `res://data`, and say why in a `# live data on purpose: <why>` comment.
## - **Retiring tests** (a feature the progression overhaul removes: `kits`, `engines`, `tier timers`, `gold gun lines`) keep running
##   on the snapshot and carry the comment `# retires with <feature> (progression overhaul 1)` directly above the func; the step
##   that removes the feature deletes them with it (grep `retires with`).
##
## lanes_01: 600 x 300 m, lane_main along z = 0 (team 0 walks east), HQ objectives at (-+260, 0), the `hq` start (-245, 0) / (245, 0).
## Heading 0 faces -z (north), 90 faces +x.

## The frozen copy of `data/` (rule tests).
const SNAPSHOT := "res://tests/fixtures/data_snapshot"
## The live data (content tests).
const LIVE := "res://data"

static var _dirs: Array[String] = []
static var _counter: int = 0


static func cleanup() -> void:
	for d in _dirs:
		SimTestUtil._remove_recursive(d)
	_dirs.clear()
	SimTestUtil.remove_tmp_root_if_empty()


## The LIVE `res://data` loaded (content tests that pin live data on purpose only; rule tests use [method snapshot_db]).
static func load_db() -> DataDB:
	return _load_root(LIVE)


## The frozen snapshot [constant SNAPSHOT] loaded: the db of rule tests.
static func snapshot_db() -> DataDB:
	return _load_root(SNAPSHOT)


static func _load_root(root: String) -> DataDB:
	var db := DataDB.new()
	var errors := db.load_dir(root)
	assert(errors.is_empty(), "%s must validate: %s" % [root, str(errors)])
	return db


## A copy of the LIVE `res://data` in user:// that [param mutate] (Callable(files: Dictionary rel path -> parsed JSON)) may edit before
## it is written and loaded; the loaded db has to validate. Content tests only; rule tests use [method snapshot_edited_db].
static func edited_db(mutate: Callable) -> DataDB:
	return _edited_db(mutate, LIVE)


## Like [method edited_db] but of the snapshot [constant SNAPSHOT] (rule tests).
static func snapshot_edited_db(mutate: Callable) -> DataDB:
	return _edited_db(mutate, SNAPSHOT)


## The snapshot edited into a "tree" data set (progression overhaul 1b-1d part A rule tests): no `tier_unlock_min`, `tank_sell_frac`
## 0.6, `free_tank_price` 600, and XP entries on `pz2` (tier 0, price 0): configuration `gun_37` (price 300) costs 50 XP + 100 gold; in
## `gun_20` the gun `kwk36_l45_37` costs 40 XP + 60 gold (price 200, ignored) and `kwk39_l60` 80 XP + 120 gold, requires the 37 mm.
## `stuart` keeps its gold prices (the old path: `twin_50` 250). Start gold 250. [param extra] may edit the files further.
static func tree_db(extra: Callable = Callable()) -> DataDB:
	return snapshot_edited_db(func(files: Dictionary) -> void:
		var eco: Dictionary = files["economy.json"]
		eco.erase("tier_unlock_min")
		eco["tank_sell_frac"] = 0.6
		eco["free_tank_price"] = 600
		var pz2: Dictionary = files["tanks/germany/pz2.json"]
		var cfgs: Array = pz2["configurations"]
		for c: Dictionary in cfgs:
			if c["id"] == "gun_37":
				c["xp"] = 50
				c["fee"] = 100
				c["slot"] = "upgrade"
				c["tag"] = "invented"
			if c["id"] == "gun_20":
				(c["guns"] as Array).append({"gun": "kwk36_l45_37", "price": 200, "xp": 40, "fee": 60, "slot": "option", "tag": "real"})
				(c["guns"] as Array).append({"gun": "kwk39_l60", "price": 300, "xp": 80, "fee": 120, "requires": "kwk36_l45_37"})
		if extra.is_valid():
			extra.call(files))


## [method tree_db] plus the rest of the upgrade tree on `pz2` (progression overhaul 1b-1d part B rule tests): three hull steps `hull_1` (free),
## `hull_2` (30 XP + 50 gold, HP 440, front 45 / 10 deg, speed x0.95) and `hull_3` (60 XP + 90 gold, HP 480, front 55 / 10 deg); a second round
## `ap_tungsten` (kind ap, pen 52, damage x0.9) on the stock gun `kwk38_l55_20` (20 XP + 40 gold) and one (pen 58, damage x0.9) on `kwk36_l45_37`
## (25 XP + 50 gold) plus an HE-kind round `he_big` with another id on it (10 XP + 10 gold). [param extra] may edit the files further.
static func hull_db(extra: Callable = Callable()) -> DataDB:
	return tree_db(func(files: Dictionary) -> void:
		var pz2: Dictionary = files["tanks/germany/pz2.json"]
		var plates := func(front: int) -> Dictionary:
			return {"front": {"mm": front, "slope_deg": 10}, "side": {"mm": 15, "slope_deg": 5}, "rear": {"mm": 15, "slope_deg": 10}, "roof_mm": 10}
		pz2["hulls"] = [
			{"id": "hull_1", "name": "Early hull", "tag": "real"},
			{"id": "hull_2", "name": "Bolted plates", "tag": "real", "xp": 30, "fee": 50, "hp": 440, "armour": plates.call(45),
					"mobility": {"speed_mult": 0.95}},
			{"id": "hull_3", "name": "Extra plates", "tag": "invented", "xp": 60, "fee": 90, "hp": 480, "armour": plates.call(55)},
		]
		for c: Dictionary in pz2["configurations"]:
			if c["id"] != "gun_20":
				continue
			for e: Dictionary in c["guns"]:
				if e["gun"] == "kwk38_l55_20":
					e["ammo"] = [{"id": "ap_tungsten", "xp": 20, "fee": 40}]
				if e["gun"] == "kwk36_l45_37":
					e["ammo"] = [{"id": "ap_tungsten", "xp": 25, "fee": 50}, {"id": "he_big", "xp": 10, "fee": 10}]
		var g20: Dictionary = files["guns/kwk38_l55_20.json"]
		(g20["ammo"] as Dictionary)["ap_tungsten"] = {"kind": "ap", "name": "Tungsten core", "pen_mm": 52, "damage_mult": 0.9, "tag": "real"}
		var g37: Dictionary = files["guns/kwk36_l45_37.json"]
		(g37["ammo"] as Dictionary)["ap_tungsten"] = {"kind": "ap", "name": "Tungsten core", "pen_mm": 58, "damage_mult": 0.9, "tag": "real"}
		(g37["ammo"] as Dictionary)["he_big"] = {"kind": "he", "pen_mm": 45, "damage_mult": 1.0, "tag": "invented"}
		if extra.is_valid():
			extra.call(files))


## The valid fixture `tests/fixtures/data_valid` (`test_tree`, `test_gun_a`: the compose tests of the tree) loaded after [param mutate] edited it.
static func fixture_edited_db(mutate: Callable) -> DataDB:
	return _edited_db(mutate, "res://tests/fixtures/data_valid")


## Like [method edited_db] but returns `{db, errors}` and does not insist that the data validates (validator tests), of the LIVE data.
static func edited_load(mutate: Callable) -> Dictionary:
	return _edited_load(mutate, LIVE)


## Like [method edited_load] but of the snapshot [constant SNAPSHOT]: validator rule tests break one value of the frozen copy.
static func snapshot_edited_load(mutate: Callable) -> Dictionary:
	return _edited_load(mutate, SNAPSHOT)


static func _edited_db(mutate: Callable, root: String) -> DataDB:
	var r := _edited_load(mutate, root)
	assert((r["errors"] as PackedStringArray).is_empty(), "edited data invalid: %s" % str(r["errors"]))
	return r["db"]


static func _edited_load(mutate: Callable, root: String) -> Dictionary:
	_counter += 1
	var dir := SimTestUtil.tmp_path("pl_econ_test_%d" % _counter)
	SimTestUtil._remove_recursive(dir)
	_dirs.append(dir)
	var files: Dictionary = {}
	_collect(root, "", files)
	mutate.call(files)
	for rel: String in files:
		_write(dir + "/" + rel, files[rel])
	var db := DataDB.new()
	return {"db": db, "errors": db.load_dir(dir)}


static func _write(path: String, d: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d, "  ", false))   # keys keep their order (pen tables are ordered)
	f.close()


static func _collect(root: String, rel: String, out: Dictionary) -> void:
	var here := root + ("/" + rel if rel != "" else "")
	for f in DirAccess.get_files_at(here):
		if f.ends_with(".json"):
			out[(rel + "/" if rel != "" else "") + f] = JSON.parse_string(FileAccess.get_file_as_string(here + "/" + f))
	for d in DirAccess.get_directories_at(here):
		_collect(root, (rel + "/" if rel != "" else "") + d, out)


## A match mode match on `lanes_01` (`hq` start): [param seats] = `[[team, tank id, loadout?], ...]`, structures hold their fire (no
## noise from the bunkers), no tanks moved. [param crew_xp] turns crew XP on.
static func new_match(db: DataDB, seats: Array = [[0, "pz2"], [1, "stuart"]], seed: int = 1, crew_xp: bool = false,
		map_id: String = "lanes_01") -> Match:
	var s := MatchSetup.new()
	s.map_id = map_id
	s.start = "hq"
	s.match_rules = true
	s.crew_xp = crew_xp
	for seat: Array in seats:
		s.add_seat(int(seat[0]), str(seat[1]), seat[2] if seat.size() > 2 else {})
	var m := Match.new(db, s, seed)
	assert(m.errors.is_empty(), "match setup: %s" % str(m.errors))
	for u in m.state.units:
		u.reload_left_s = 1.0e9
	m.state.match_rules.fountain_radius_m = 0.0   # tanks stand at their HQ: the HQ fountain (ADR 0042) would heal them in tests of hp / repair kits
	return m


## Adds a tank to a built match (the maps have one `hq` start per team, so team games are made by hand): composes its def like
## [Match] does and gives it its economy. Returns the new tank (its id = the old tank count).
static func add_tank(m: Match, team: int, tank_id: String, pos: Vector2, loadout: Dictionary = {}) -> TankState:
	var id := m.state.tanks.size()
	var seat := {"team": team, "tank_id": tank_id, "loadout": loadout.duplicate(), "pen_mult": 1.0}
	m._seats.append(seat)
	var def := m._compose_seat(seat, {})
	m.defs.append(def)
	var t := TankState.spawn(id, team, def, pos, 0.0)
	m.state.tanks.append(t)
	Economy.setup_tank(m.state, t)
	return t


## A released wave vehicle / structure-free unit of [param def_id] for [param team] at [param pos] (stands where put; the wave brain
## may move it when stepped).
static func add_unit(m: Match, def_id: String, team: int, pos: Vector2) -> UnitState:
	var def: UnitDef = m.state.unit_defs[def_id]
	var u := UnitState.make_vehicle(m.state.next_unit_id, team, def, pos, deg_to_rad(90.0 if team == 0 else 270.0), 0, 0, 0, 0)
	u.released = true
	u.path_s = pos.x + 245.0 if team == 0 else 245.0 - pos.x   # lane 0 runs along z = 0 from x = -245 to 245
	m.state.next_unit_id += 1
	m.state.units.append(u)
	return u


static func run(m: Match, ticks: int, commands: Dictionary = {}) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for i in ticks:
		out.append_array(m.step(commands))
	return out


## One tick with one command on tank [param id].
static func step_cmd(m: Match, id: int, cmd: TankCommand) -> Array[SimEvent]:
	return m.step({id: cmd})


static func shop_cmd(action: String, kind: String = "", id: String = "", slot: int = -1) -> TankCommand:
	var c := TankCommand.new()
	c.shop_action = action
	c.shop_kind = kind
	c.shop_id = id
	c.shop_slot = slot
	return c


static func item_cmd(slot: int) -> TankCommand:
	var c := TankCommand.new()
	c.use_item = slot
	return c


## Sets the match clock to [param minutes] without stepping (for queries; stepping from there would spawn the missed waves).
static func set_minute(m: Match, minutes: float) -> void:
	m.state.tick = int(minutes * 60.0 * float(m.rules.tick_hz))


## Opens every tier now (the unlock times are tested on their own).
static func unlock_all(m: Match) -> void:
	for i in m.state.economy.tier_unlock_ticks.size():
		m.state.economy.tier_unlock_ticks[i] = 0


static func of(events: Array[SimEvent], type: StringName) -> Array[SimEvent]:
	return SimTestUtil.of_type(events, type)

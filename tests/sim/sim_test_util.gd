class_name SimTestUtil
extends RefCounted
## Helpers for the sim tests: builds a small valid data dir in user:// (round numbers, easy to compute by hand),
## optionally mutated per test, and matches on it. Call [method cleanup] in `after_each`.
##
## Test tanks: `t_med` (germany, medium, 600 hp, 10 m/s, accel 5, brake 10, hull 6 x 3, turret 2 x 2 at pivot +0.5,
## traverse 45 deg/s = 1.5 deg/tick, one armour set 100 / 50 / 20 mm front / side / rear, roof 10, all slope 0),
## `t_heavy` (allies, heavy), `t_case` (germany casemate, arc 10 deg, traverse 30 deg/s). Gun `g_test`: reload 3 s,
## 300 m/s (10 m per tick), range 100, damage 100, no dispersion, flat pen 140 mm (ADR 0045: the old table at 20 m).
## Map `m_test`: +-100 m, no obstacles, start `a`: team 0 at (0, 50) heading 0, team 1 at (0, -50) heading 180.
## `ai/difficulty.json` is the fixed test copy `tests/fixtures/data_valid/ai/difficulty.json` (bot tests must not change
## when the live levels in `data/ai/` are retuned; keep the fixture in step with the schema, not with the tuning).

const FIXTURE_RULES := "res://tests/fixtures/data_valid/rules/"
const FIXTURE_ROOT := "res://tests/fixtures/data_valid/"

static var _dirs: Array[String] = []
static var _counter: int = 0


static func cleanup() -> void:
	for d in _dirs:
		_remove_recursive(d)
	_dirs.clear()
	remove_tmp_root_if_empty()


## A scratch path in `user://` for a test file or directory: `user://pl_tests_<process id>/<name>` (the folder is created). `user://`
## is shared by every worktree and every running `tools/test.sh`, so two test runs at the same time must never share a path (B266);
## the process id keeps them apart. [param name] is one path segment, unique within a run (the callers number theirs).
static func tmp_path(name: String) -> String:
	var root := _tmp_root()
	DirAccess.make_dir_recursive_absolute(root)
	return root + "/" + name


## Removes this process's `user://pl_tests_<process id>` folder when nothing is left in it (call after removing the scratch paths).
static func remove_tmp_root_if_empty() -> void:
	var root := _tmp_root()
	if DirAccess.dir_exists_absolute(root) and DirAccess.get_files_at(root).is_empty() and DirAccess.get_directories_at(root).is_empty():
		DirAccess.remove_absolute(root)


static func _tmp_root() -> String:
	return "user://pl_tests_%d" % OS.get_process_id()


static func base_gun() -> Dictionary:
	return {
		"id": "g_test", "source": "estimated", "name": "Test gun", "caliber_mm": 75,
		"reload_s": 3.0, "shell_speed_mps": 300, "max_range_m": 100, "damage": 100,
		"dispersion": {"base_deg": 0, "moving_add_deg": 0, "turret_turn_add_deg": 0, "recovery_s": 1.5},
		"ammo": {"ap": {"pen_mm": 140, "damage_mult": 1.0}},
	}


static func base_tank(id: String, side: String) -> Dictionary:
	return {
		"id": id, "source": "estimated", "name": id, "side": side,
		"nation": "germany" if side == "germany" else "usa", "role": "medium", "tier": 1, "hp": 600,
		"mobility": {
			"max_fwd_mps": 10, "max_rev_mps": 4, "accel_mps2": 5, "brake_mps2": 10,
			"turn_dps": 60, "turn_dps_moving": 30, "mass_class": "medium", "weight_t": 25.0,
		},
		"shape": {
			"hull": {"length_m": 6, "width_m": 3, "height_m": 1.5},
			"turret": {"length_m": 2, "width_m": 2, "height_m": 0.7, "pivot_offset_m": 0.5, "ring_height_m": 1.5},
			"muzzle": {"barrel_length_m": 3, "height_m": 2},
		},
		"turret": {"traverse_dps": 45, "casemate": false},
		"gun": "g_test",
		"armour": {
			"front": {"mm": 100, "slope_deg": 0}, "side": {"mm": 50, "slope_deg": 0},
			"rear": {"mm": 20, "slope_deg": 0}, "roof_mm": 10,
		},
	}


## `rules/scenery.json` of the test data: tree 1 hp (breaks on contact), wall 250, house 600, HE x1.5 on wall / house (the live numbers; `g_test` does 100 per hit), and the
## live crush classes (round 3): the test tanks weigh `t_med` 25 t, `t_heavy` 45 t.
static func base_scenery() -> Dictionary:
	return {
		"id": "scenery", "source": "estimated",
		"tree": {"hp": 1, "he_mult": 1, "tank_contact": true},
		"fence": {"hp": 1, "he_mult": 1, "tank_contact": true},
		"wall": {"hp": 250, "he_mult": 1.5},
		"house": {"hp": 600, "he_mult": 1.5},
		"crush": {
			"min_impact_mps": 2.0, "bot_cruise_frac": 0.6, "bot_forest_open_frac": 0.25,
			"classes": {
				"fence": {"min_weight_t": 0, "break_momentum": 0, "keep": 0.97},
				"tree_small": {"min_weight_t": 0, "break_momentum": 0, "keep": 0.92},
				"tree_large": {"min_weight_t": 20, "break_momentum": 180, "chip_momentum": 60, "chip_max_frac": 0.5, "keep_min": 0.35, "keep_max": 0.85},
				"wall_low": {"min_weight_t": 20, "break_momentum": 220, "chip_momentum": 80, "chip_max_frac": 0.6, "keep_min": 0.30, "keep_max": 0.70},
				"wall_brick": {"min_weight_t": 20, "break_momentum": 380, "chip_momentum": 120, "chip_max_frac": 0.6, "keep_min": 0.25, "keep_max": 0.65},
				"wall_reinforced": {"min_weight_t": 38, "break_momentum": 400, "chip_momentum": 180, "chip_max_frac": 0.6, "keep_min": 0.20, "keep_max": 0.55},
			},
		},
	}


static func base_map() -> Dictionary:
	return {
		"id": "m_test", "source": "estimated", "name": "Test map",
		"bounds": {"min": [-100, -100], "max": [100, 100]},
		"obstacles": [],
		"starts": {"a": [
			{"team": 0, "pos": [0, 50], "heading_deg": 0},
			{"team": 1, "pos": [0, -50], "heading_deg": 180},
		]},
	}


## Builds the data dir. `opts` keys (all optional, Callables take the dictionary and change it):
## `tank_mut` (Callable(id: String, d: Dictionary)), `gun_mut`, `map_mut`, `sim_mut`, `armour_mut`, `ai_mut`,
## `scenery_mut` (the `rules/scenery.json` written for every test dir, [method base_scenery]), `abilities_mut` / `crew_mut` (the fixture copies of `abilities.json` / `crew.json`, [constant FIXTURE_ROOT]), `extra_guns`
## (gun id -> Callable(gun: Dictionary) that edits a copy of `g_test`; written as `guns/<id>.json`, a tank picks one with `tank_mut`
## setting `gun`). `ai/abilities.json` and `ai/builds.json` are the fixture copies too.
static func new_db(opts: Dictionary = {}) -> DataDB:
	_counter += 1
	var dir := tmp_path("pl_sim_test_%d" % _counter)
	_remove_recursive(dir)
	_dirs.append(dir)
	var sim := _read(FIXTURE_RULES + "sim.json")
	var armour := _read(FIXTURE_RULES + "armour.json")
	var gun := base_gun()
	var map := base_map()
	var ai := _read("res://tests/fixtures/data_valid/ai/difficulty.json")
	var tanks := {
		"t_med": base_tank("t_med", "germany"),
		"t_heavy": base_tank("t_heavy", "allies"),
		"t_case": base_tank("t_case", "germany"),
	}
	tanks["t_heavy"]["mobility"]["mass_class"] = "heavy"
	tanks["t_heavy"]["mobility"]["weight_t"] = 45.0
	tanks["t_case"]["turret"] = {"traverse_dps": 30, "casemate": true, "gun_arc_deg": 10}
	(tanks["t_case"]["shape"] as Dictionary).erase("turret")
	if opts.has("sim_mut"):
		(opts["sim_mut"] as Callable).call(sim)
	if opts.has("armour_mut"):
		(opts["armour_mut"] as Callable).call(armour)
	if opts.has("ai_mut"):
		(opts["ai_mut"] as Callable).call(ai)
	var abilities := _read(FIXTURE_ROOT + "abilities.json")
	if opts.has("abilities_mut"):
		(opts["abilities_mut"] as Callable).call(abilities)
	if opts.has("gun_mut"):
		(opts["gun_mut"] as Callable).call(gun)
	if opts.has("map_mut"):
		(opts["map_mut"] as Callable).call(map)
	if opts.has("tank_mut"):
		for id: String in tanks:
			(opts["tank_mut"] as Callable).call(id, tanks[id])
	var longest: float = float(gun["max_range_m"])
	var extra_guns: Dictionary = opts.get("extra_guns", {})
	for gid: String in extra_guns:
		var probe: Dictionary = gun.duplicate(true)
		(extra_guns[gid] as Callable).call(probe)
		longest = maxf(longest, float(probe["max_range_m"]))
	if longest > float(sim["vision"]["default_m"]):   # ADR 0045 / 0016: no gun outranges the sight; a test that wants a longer shell range gets the sight too
		sim["vision"]["default_m"] = longest
	_write(dir + "/rules/sim.json", sim)
	_write(dir + "/rules/armour.json", armour)
	var scenery := base_scenery()
	if opts.has("scenery_mut"):
		(opts["scenery_mut"] as Callable).call(scenery)
	_write(dir + "/rules/scenery.json", scenery)
	_write(dir + "/ai/difficulty.json", ai)
	_write(dir + "/abilities.json", abilities)
	var crew := _read(FIXTURE_ROOT + "crew.json")
	if opts.has("crew_mut"):
		(opts["crew_mut"] as Callable).call(crew)
	_write(dir + "/crew.json", crew)
	_write(dir + "/ai/abilities.json", _read(FIXTURE_ROOT + "ai/abilities.json"))
	_write(dir + "/ai/builds.json", _read(FIXTURE_ROOT + "ai/builds.json"))
	_write(dir + "/guns/g_test.json", gun)
	var extra: Dictionary = opts.get("extra_guns", {})
	for gid: String in extra:
		var g2: Dictionary = gun.duplicate(true)
		g2["id"] = gid
		(extra[gid] as Callable).call(g2)
		_write("%s/guns/%s.json" % [dir, gid], g2)
	_write(dir + "/maps/m_test.json", map)
	for id: String in tanks:
		_write("%s/tanks/%s/%s.json" % [dir, tanks[id]["side"], id], tanks[id])
	var db := DataDB.new()
	var errors := db.load_dir(dir)
	assert(errors.is_empty(), "test data invalid: %s" % str(errors))
	return db


## A match on `m_test` / start `a`. `seats`: array of `[team, tank_id]` (default t_med vs t_med).
static func new_match(opts: Dictionary = {}, seats: Array = [[0, "t_med"], [1, "t_med"]], seed: int = 1) -> Match:
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	for s: Array in seats:
		setup.add_seat(s[0], s[1])
	return Match.new(new_db(opts), setup, seed)


## Puts a tank at a place (heading in degrees; the turret points the same way; previous values follow).
static func place(m: Match, id: int, pos: Vector2, heading_deg: float) -> void:
	var t := m.state.tanks[id]
	t.pos = pos
	t.prev_pos = pos
	t.heading = deg_to_rad(heading_deg)
	t.prev_heading = t.heading
	t.turret_yaw = t.heading
	t.prev_turret_yaw = t.heading
	t.speed = 0.0


## Adds a box obstacle to a map dictionary (for `map_mut`).
static func box(id: String, height: String, center: Vector2, w: float, d: float, heading_deg: float = 0.0,
		height_m: float = 0.0) -> Dictionary:
	var out := {"id": id, "kind": "box", "height": height, "center": [center.x, center.y], "size": [w, d],
		"heading_deg": heading_deg}
	if height_m > 0.0:
		out["height_m"] = height_m
	return out


## Events of one type in an array.
static func of_type(events: Array[SimEvent], type: StringName) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for e in events:
		if e.type == type:
			out.append(e)
	return out


static func _read(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


static func _write(path: String, d: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d, "  "))
	f.close()


static func _remove_recursive(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for file in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir + "/" + file)
	for sub in DirAccess.get_directories_at(dir):
		_remove_recursive(dir + "/" + sub)
	DirAccess.remove_absolute(dir)

class_name DataDB
extends RefCounted
## Loads and validates the game data (`data/` JSON) and hands out read-only dictionaries.
##
## The contract is the "Schemas (Phase 1)" section of `data/README.md`; this class is the only validator
## (`tools/validate_data.gd` just calls it). Pure and deterministic: no nodes, no clock, no RNG, directory
## entries are read in sorted order.
##
## Usage:
## [codeblock]
## var db := DataDB.new()
## var errors: PackedStringArray = db.load_dir("res://data")   # empty = ok
## var tank: Dictionary = db.tank("pz4h")
## [/codeblock]
##
## Loaded dictionaries are raw JSON values (degrees stay degrees; typed defs are built by the sim). They are
## read-only, recursively (nested dictionaries and arrays too): the accessors return the stored object itself,
## not a copy, so mutating it is an engine error. Make a [code]duplicate(true)[/code] if you need to change one.
## An unknown id returns an empty (writable) dictionary; use [code]has_*()[/code] to tell.
## If [method load_dir] returned errors, the contents are only partly trustworthy (files with problems are
## still stored when they could be parsed, so one bad file does not hide the others' errors).
##
## JSON numbers all parse as floats, so "int" in the schemas means a number without a fractional part.

const SIDES: Array[String] = ["germany", "allies"]
const NATIONS: Array[String] = ["germany", "usa", "uk", "ussr"]
const ROLES: Array[String] = ["scout", "medium", "heavy", "td"]
const MASS_CLASSES: Array[String] = ["light", "medium", "heavy"]

# Schema mini-language: a key ending in "?" is optional, a String value is a type, a Dictionary value is a nested
# object. Types: str, bool, arr, strs (array of strings), vec2 (array of two numbers), enum:a|b|c,
# float (any number), pos (> 0), nonneg (>= 0), frac (0..1), int (whole number), int+ (whole number >= 1).
# Keys not listed (`historical`, `refs`, `note`, ...) are allowed and not checked.
const _COMMON_SCHEMA: Dictionary = {
	"id": "str",
	"source": "str",
	"refs?": "arr",
	"estimated?": "arr",
	"note?": "str",
}

const _SIM_SCHEMA: Dictionary = {
	"tick_hz": "int+",
	"collision": {
		"speed_keep_mult": "frac",
		"tank_speed_keep_mult": "frac",
		"mass_push_share": {"light": "nonneg", "medium": "nonneg", "heavy": "nonneg"},
	},
	"reverse_steer_inverted_default": "bool",
	"wreck_lifetime_s": "nonneg",
	"shells": {"low_cover_m": "pos"},
	"movement": {"standing_speed_mps": "pos"},
}

const _ARMOUR_RULES_SCHEMA: Dictionary = {
	"eff_cap_mult": "pos",
	"ricochet_deg": "pos",
	"overmatch_ratio": "pos",
	"ricochet_damage_mult": "frac",
	"partial_r_min": "frac",
	"partial_min_mult": "frac",
	"chip_mult": "frac",
	"he_splash_damage_mult": "frac",
	"he_armour_factor?": "frac",
}

const _PLATE: Dictionary = {"mm": "pos", "slope_deg": "nonneg"}
const _ARMOUR_BLOCK: Dictionary = {"front": _PLATE, "side": _PLATE, "rear": _PLATE, "roof_mm": "nonneg"}
const _BOX: Dictionary = {"length_m": "pos", "width_m": "pos", "height_m": "pos"}

const _TANK_SCHEMA: Dictionary = {
	"name": "str",
	"side": "enum:germany|allies",
	"nation": "enum:germany|usa|uk|ussr",
	"role": "enum:scout|medium|heavy|td",
	"tier": "int+",
	"hp": "int+",
	"mobility": {
		"max_fwd_mps": "pos",
		"max_rev_mps": "pos",
		"accel_mps2": "pos",
		"brake_mps2": "pos",
		"turn_dps": "pos",
		"turn_dps_moving": "pos",
		"mass_class": "enum:light|medium|heavy",
		"reverse_steer_inverted?": "bool",
	},
	"shape": {
		"hull": _BOX,
		# required unless turret.casemate (checked separately)
		"turret?": {
			"length_m": "pos", "width_m": "pos", "height_m": "pos",
			"pivot_offset_m": "float", "ring_height_m": "pos",
		},
		"muzzle": {"barrel_length_m": "pos", "height_m": "pos"},
	},
	"turret": {
		"traverse_dps": "pos",
		"casemate?": "bool",
		"gun_arc_deg?": "pos",   # required when casemate (checked separately)
	},
	"gun": "str",
	"armour": {"hull": _ARMOUR_BLOCK, "turret": _ARMOUR_BLOCK},
	"price?": "int",
}

const _AMMO: Dictionary = {"damage_mult": "pos"}   # + pen_mm (checked separately)

const _GUN_SCHEMA: Dictionary = {
	"name": "str",
	"caliber_mm": "int+",
	"reload_s": "pos",
	"shell_speed_mps": "pos",
	"max_range_m": "pos",
	"damage": "int+",
	"dispersion": {
		"base_deg": "nonneg",
		"moving_add_deg": "nonneg",
		"turret_turn_add_deg": "nonneg",
		"recovery_s": "nonneg",
	},
	"ammo": {
		"ap": _AMMO,
		"apcr?": _AMMO,
		"he?": {"damage_mult": "pos", "splash_radius_m?": "pos"},
	},
	"historical?": {},
}

const _MAP_SCHEMA: Dictionary = {
	"name": "str",
	"bounds": {"min": "vec2", "max": "vec2"},
	"obstacles": "arr",   # elements checked separately
	"starts": {},         # scenario -> seats, checked separately
}

var _errors: PackedStringArray = PackedStringArray()
var _file_count: int = 0
var _rules: Dictionary = {}
var _tanks: Dictionary = {}
var _tank_files: Dictionary = {}   # tank id -> relative file path (duplicate detection)
var _guns: Dictionary = {}
var _maps: Dictionary = {}
var _ai: Dictionary = {}


## Loads and validates everything under [param path] (e.g. "res://data"): `rules/*.json`, `tanks/<side>/*.json`,
## `guns/*.json`, `maps/*.json`, `ai/*.json`. Replaces what was loaded before. Returns the errors, each formatted
## "<file relative to path>: <key path>: <problem>"; an empty array means the data is valid. Missing or empty
## tanks / guns / maps / ai folders are valid; `rules/sim.json` and `rules/armour.json` are required.
func load_dir(path: String) -> PackedStringArray:
	_clear()
	var root := path.trim_suffix("/")
	if not DirAccess.dir_exists_absolute(root):
		_errors.append("%s: data directory not found" % root)
		return _errors
	_load_rules(root)
	_load_guns(root)
	_load_tanks(root)
	_load_maps(root)
	_load_ai(root)
	_check_references()
	return _errors


## Number of JSON files read by the last [method load_dir].
func file_count() -> int:
	return _file_count


## Errors of the last [method load_dir] (same array it returned).
func errors() -> PackedStringArray:
	return _errors


## Tank definition `tanks/<side>/<id>.json` (read-only), or an empty dictionary.
func tank(id: String) -> Dictionary:
	return _tanks.get(id, {})


## Gun definition `guns/<id>.json` (read-only), or an empty dictionary.
func gun(id: String) -> Dictionary:
	return _guns.get(id, {})


## Map definition `maps/<id>.json` (read-only), or an empty dictionary.
func map(id: String) -> Dictionary:
	return _maps.get(id, {})


## Rules file `rules/<name>.json` (read-only; "sim", "armour", ...), or an empty dictionary.
func rules(name: String) -> Dictionary:
	return _rules.get(name, {})


## AI data file `ai/<name>.json` (read-only; only id/source are checked here), or an empty dictionary.
func ai(name: String) -> Dictionary:
	return _ai.get(name, {})


func has_tank(id: String) -> bool:
	return _tanks.has(id)


func has_gun(id: String) -> bool:
	return _guns.has(id)


func has_map(id: String) -> bool:
	return _maps.has(id)


func has_rules(name: String) -> bool:
	return _rules.has(name)


## Tank ids, sorted. With [param side] ("germany" / "allies") only that side's tanks.
func tank_ids(side: String = "") -> PackedStringArray:
	var out := PackedStringArray()
	for id: String in _tanks:
		if side == "" or _tanks[id].get("side", "") == side:
			out.append(id)
	out.sort()
	return out


## Gun ids, sorted.
func gun_ids() -> PackedStringArray:
	return _sorted_keys(_guns)


## Map ids, sorted.
func map_ids() -> PackedStringArray:
	return _sorted_keys(_maps)


## Names of the loaded rules files, sorted.
func rule_names() -> PackedStringArray:
	return _sorted_keys(_rules)


## Names of the loaded ai files, sorted.
func ai_names() -> PackedStringArray:
	return _sorted_keys(_ai)


# --- loading ---------------------------------------------------------------------------------------------------

func _clear() -> void:
	_errors = PackedStringArray()
	_file_count = 0
	_rules = {}
	_tanks = {}
	_tank_files = {}
	_guns = {}
	_maps = {}
	_ai = {}


func _load_rules(root: String) -> void:
	for file in _json_files(root + "/rules"):
		var rel := "rules/" + file
		var d := _read_file(root, rel)
		var name := file.get_basename()
		if d.is_empty():
			continue
		_check_header(d, rel, name)
		match name:
			"sim":
				_check_obj(d, _SIM_SCHEMA, rel, "")
			"armour":
				_check_obj(d, _ARMOUR_RULES_SCHEMA, rel, "")
		_rules[name] = _freeze(d)
	for required in ["sim", "armour"]:
		if not _rules.has(required) and not FileAccess.file_exists("%s/rules/%s.json" % [root, required]):
			_errors.append("rules/%s.json: missing file" % required)


func _load_guns(root: String) -> void:
	for file in _json_files(root + "/guns"):
		var rel := "guns/" + file
		var d := _read_file(root, rel)
		if d.is_empty():
			continue
		var id := file.get_basename()
		_check_header(d, rel, id)
		_check_obj(d, _GUN_SCHEMA, rel, "")
		var ammo: Variant = d.get("ammo")
		if ammo is Dictionary:
			for kind: String in ["ap", "apcr", "he"]:
				var a: Variant = (ammo as Dictionary).get(kind)
				if a is Dictionary:
					_check_pen_table((a as Dictionary).get("pen_mm"), rel, "ammo.%s.pen_mm" % kind)
		_guns[id] = _freeze(d)


func _load_tanks(root: String) -> void:
	var tanks_dir := root + "/tanks"
	for file in _json_files(tanks_dir):
		_errors.append("tanks/%s: tank files belong in tanks/<side>/ (%s)" % [file, "/".join(SIDES)])
	var side_dirs := _sub_dirs(tanks_dir)
	for side in side_dirs:
		if not SIDES.has(side):
			_errors.append("tanks/%s: unknown side folder (expected %s)" % [side, " or ".join(SIDES)])
			continue
		for file in _json_files("%s/%s" % [tanks_dir, side]):
			var rel := "tanks/%s/%s" % [side, file]
			var d := _read_file(root, rel)
			if d.is_empty():
				continue
			var id := file.get_basename()
			_check_header(d, rel, id)
			_check_obj(d, _TANK_SCHEMA, rel, "")
			_check_tank_rules(d, rel, side)
			if _tank_files.has(id):
				_errors.append("%s: id: duplicate tank id '%s' (also %s)" % [rel, id, _tank_files[id]])
				continue
			_tank_files[id] = rel
			_tanks[id] = _freeze(d)


func _load_maps(root: String) -> void:
	for file in _json_files(root + "/maps"):
		var rel := "maps/" + file
		var d := _read_file(root, rel)
		if d.is_empty():
			continue
		var id := file.get_basename()
		_check_header(d, rel, id)
		_check_obj(d, _MAP_SCHEMA, rel, "")
		_check_map(d, rel)
		_maps[id] = _freeze(d)


func _load_ai(root: String) -> void:
	for file in _json_files(root + "/ai"):
		var rel := "ai/" + file
		var d := _read_file(root, rel)
		if d.is_empty():
			continue
		var name := file.get_basename()
		_check_header(d, rel, name)
		_ai[name] = _freeze(d)


## Reads and parses one JSON file; returns the top-level object, or an empty dictionary after recording an error.
func _read_file(root: String, rel: String) -> Dictionary:
	_file_count += 1
	var full := "%s/%s" % [root, rel]
	var f := FileAccess.open(full, FileAccess.READ)
	if f == null:
		_errors.append("%s: cannot open (error %d)" % [rel, FileAccess.get_open_error()])
		return {}
	var text := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		_errors.append("%s: line %d: JSON parse error: %s" % [rel, json.get_error_line(), json.get_error_message()])
		return {}
	var data: Variant = json.data
	if not (data is Dictionary):
		_errors.append("%s: top level must be an object, got %s" % [rel, type_string(typeof(data))])
		return {}
	var d: Dictionary = data
	if d.is_empty():
		_errors.append("%s: empty object" % rel)
	return d


func _check_header(d: Dictionary, rel: String, expected_id: String) -> void:
	_check_obj(d, _COMMON_SCHEMA, rel, "")
	if d.get("id") is String and d["id"] != expected_id:
		_err(rel, "id", "'%s' does not match the file name '%s'" % [d["id"], expected_id])


func _check_references() -> void:
	for id: String in _tanks:
		var gun_id: Variant = _tanks[id].get("gun")
		if gun_id is String and not _guns.has(gun_id):
			_err(_tank_files[id], "gun", "unknown gun id '%s' (no guns/%s.json)" % [gun_id, gun_id])


# --- schema checks ---------------------------------------------------------------------------------------------

func _err(file: String, path: String, problem: String) -> void:
	if path == "":
		_errors.append("%s: %s" % [file, problem])
	else:
		_errors.append("%s: %s: %s" % [file, path, problem])


func _join(path: String, key: String) -> String:
	return key if path == "" else path + "." + key


func _check_obj(d: Dictionary, schema: Dictionary, file: String, path: String) -> void:
	for schema_key: String in schema:
		var optional := schema_key.ends_with("?")
		var key := schema_key.trim_suffix("?")
		var key_path := _join(path, key)
		if not d.has(key):
			if not optional:
				_err(file, key_path, "missing required key")
			continue
		var spec: Variant = schema[schema_key]
		var v: Variant = d[key]
		if spec is Dictionary:
			if v is Dictionary:
				_check_obj(v, spec, file, key_path)
			else:
				_err(file, key_path, "expected an object, got %s" % _describe(v))
		else:
			_check_value(v, str(spec), file, key_path)


func _check_value(v: Variant, spec: String, file: String, path: String) -> void:
	if spec.begins_with("enum:"):
		var options := spec.substr(5).split("|")
		if typeof(v) != TYPE_STRING:
			_err(file, path, "expected a string (%s), got %s" % [", ".join(options), _describe(v)])
		elif not options.has(v):
			_err(file, path, "'%s' is not one of %s" % [v, ", ".join(options)])
		return
	match spec:
		"str":
			if typeof(v) != TYPE_STRING or (v as String) == "":
				_err(file, path, "expected a non-empty string, got %s" % _describe(v))
		"bool":
			if typeof(v) != TYPE_BOOL:
				_err(file, path, "expected true or false, got %s" % _describe(v))
		"arr":
			if typeof(v) != TYPE_ARRAY:
				_err(file, path, "expected an array, got %s" % _describe(v))
		"strs":
			if typeof(v) != TYPE_ARRAY:
				_err(file, path, "expected an array of strings, got %s" % _describe(v))
			else:
				for item: Variant in v:
					if typeof(item) != TYPE_STRING:
						_err(file, path, "expected an array of strings, found %s" % _describe(item))
						break
		"vec2":
			if typeof(v) != TYPE_ARRAY or (v as Array).size() != 2 or not _is_num(v[0]) or not _is_num(v[1]):
				_err(file, path, "expected [x, z] (two numbers), got %s" % _describe(v))
		"float", "pos", "nonneg", "frac", "int", "int+":
			_check_number(v, spec, file, path)
		_:
			_err(file, path, "internal: unknown schema type '%s'" % spec)


func _check_number(v: Variant, spec: String, file: String, path: String) -> void:
	if not _is_num(v):
		var what := "an integer" if spec.begins_with("int") else "a number"
		_err(file, path, "expected %s, got %s" % [what, _describe(v)])
		return
	var x := float(v)
	match spec:
		"int", "int+":
			if x != floorf(x):
				_err(file, path, "expected a whole number, got %s" % str(v))
			elif spec == "int+" and x < 1.0:
				_err(file, path, "must be >= 1, got %s" % str(v))
		"pos":
			if x <= 0.0:
				_err(file, path, "must be > 0, got %s" % str(v))
		"nonneg":
			if x < 0.0:
				_err(file, path, "must be >= 0, got %s" % str(v))
		"frac":
			if x < 0.0 or x > 1.0:
				_err(file, path, "must be between 0 and 1, got %s" % str(v))


func _is_num(v: Variant) -> bool:
	return typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT


func _describe(v: Variant) -> String:
	match typeof(v):
		TYPE_STRING:
			return "string '%s'" % v
		TYPE_FLOAT, TYPE_INT, TYPE_BOOL:
			return "%s %s" % [type_string(typeof(v)), str(v)]
		_:
			return type_string(typeof(v))


## `pen_mm`: object, string keys that are numbers, strictly ascending, first key "0", numeric values > 0.
func _check_pen_table(table: Variant, file: String, path: String) -> void:
	if table == null:
		_err(file, path, "missing required key")
		return
	if not (table is Dictionary):
		_err(file, path, "expected an object (distance in m -> mm), got %s" % _describe(table))
		return
	var t: Dictionary = table
	if t.is_empty():
		_err(file, path, "must have at least the entry \"0\"")
		return
	var prev := -INF
	var first := true
	for key: Variant in t:
		var key_path := "%s[\"%s\"]" % [path, key]
		var k := str(key)
		if first and k != "0":
			_err(file, path, "first key must be \"0\", got \"%s\"" % k)
		first = false
		if not k.is_valid_float():
			_err(file, key_path, "key is not a number (distance in m)")
			continue
		var dist := k.to_float()
		if dist <= prev:
			_err(file, key_path, "keys must be strictly ascending (%s after %s)" % [k, str(prev)])
		prev = dist
		if not _is_num(t[key]):
			_err(file, key_path, "expected a number (mm), got %s" % _describe(t[key]))
		elif float(t[key]) <= 0.0:
			_err(file, key_path, "must be > 0, got %s" % str(t[key]))


func _check_tank_rules(d: Dictionary, rel: String, side_folder: String) -> void:
	if d.get("side") is String and d["side"] != side_folder:
		_err(rel, "side", "'%s' does not match the folder tanks/%s/" % [d["side"], side_folder])
	var nation: Variant = d.get("nation")
	if d.get("side") is String and nation is String:
		var nation_ok: bool = (nation == "germany") == (d["side"] == "germany")
		if SIDES.has(d["side"]) and not nation_ok:
			_err(rel, "nation", "'%s' does not fit side '%s'" % [nation, d["side"]])
	var turret: Variant = d.get("turret")
	var casemate := false
	if turret is Dictionary:
		var flag: Variant = (turret as Dictionary).get("casemate", false)
		casemate = typeof(flag) == TYPE_BOOL and flag
		if casemate and not (turret as Dictionary).has("gun_arc_deg"):
			_err(rel, "turret.gun_arc_deg", "required when turret.casemate is true")
	var shape: Variant = d.get("shape")
	if shape is Dictionary and not casemate and not (shape as Dictionary).has("turret"):
		_err(rel, "shape.turret", "missing required key (only casemate tanks may omit it)")


func _check_map(d: Dictionary, rel: String) -> void:
	var bounds: Variant = d.get("bounds")
	if bounds is Dictionary and _is_vec2(bounds.get("min")) and _is_vec2(bounds.get("max")):
		var lo: Array = bounds["min"]
		var hi: Array = bounds["max"]
		if float(lo[0]) >= float(hi[0]) or float(lo[1]) >= float(hi[1]):
			_err(rel, "bounds", "min must be below max in both x and z")
	var obstacles: Variant = d.get("obstacles")
	if obstacles is Array:
		var seen := {}
		for i in (obstacles as Array).size():
			var path := "obstacles[%d]" % i
			var o: Variant = obstacles[i]
			if not (o is Dictionary):
				_err(rel, path, "expected an object, got %s" % _describe(o))
				continue
			_check_obstacle(o, rel, path, seen)
	var starts: Variant = d.get("starts")
	if starts is Dictionary:
		if (starts as Dictionary).is_empty():
			_err(rel, "starts", "needs at least one scenario (e.g. \"headon\")")
		for scenario: String in starts:
			var path := "starts." + scenario
			var seats: Variant = starts[scenario]
			if not (seats is Array) or (seats as Array).is_empty():
				_err(rel, path, "expected a non-empty array of seats, got %s" % _describe(seats))
				continue
			for i in (seats as Array).size():
				var seat_path := "%s[%d]" % [path, i]
				var seat: Variant = seats[i]
				if not (seat is Dictionary):
					_err(rel, seat_path, "expected an object, got %s" % _describe(seat))
					continue
				_check_obj(seat, {"team": "int", "pos": "vec2", "heading_deg": "float"}, rel, seat_path)
				if _is_num(seat.get("team")) and not [0.0, 1.0].has(float(seat["team"])):
					_err(rel, seat_path + ".team", "must be 0 or 1, got %s" % str(seat["team"]))


func _check_obstacle(o: Dictionary, rel: String, path: String, seen: Dictionary) -> void:
	_check_obj(o, {"id": "str", "kind": "enum:box|poly", "height": "enum:low|high"}, rel, path)
	if o.get("id") is String:
		if seen.has(o["id"]):
			_err(rel, path + ".id", "duplicate obstacle id '%s'" % o["id"])
		seen[o["id"]] = true
		if (o["id"] as String).begins_with("wreck_"):
			_err(rel, path + ".id", "obstacle ids must not start with 'wreck_' (reserved for wrecks)")
	match o.get("kind"):
		"box":
			_check_obj(o, {"center": "vec2", "size": "vec2", "heading_deg?": "float"}, rel, path)
			var size: Variant = o.get("size")
			if _is_vec2(size) and (float(size[0]) <= 0.0 or float(size[1]) <= 0.0):
				_err(rel, path + ".size", "width and depth must be > 0")
		"poly":
			var points: Variant = o.get("points")
			if not (points is Array) or (points as Array).size() < 3:
				_err(rel, path + ".points", "expected an array of at least 3 [x, z] points, got %s" % _describe(points))
				return
			var ok := true
			for i in (points as Array).size():
				if not _is_vec2(points[i]):
					_err(rel, "%s.points[%d]" % [path, i], "expected [x, z] (two numbers), got %s" % _describe(points[i]))
					ok = false
			if ok and not _is_convex(points):
				_err(rel, path + ".points", "polygon must be convex")


func _is_vec2(v: Variant) -> bool:
	return v is Array and (v as Array).size() == 2 and _is_num(v[0]) and _is_num(v[1])


## True when all turns of the closed polygon go the same way (collinear points allowed).
func _is_convex(points: Array) -> bool:
	var sign_seen := 0
	var n := points.size()
	for i in n:
		var a: Array = points[i]
		var b: Array = points[(i + 1) % n]
		var c: Array = points[(i + 2) % n]
		var cross := (float(b[0]) - float(a[0])) * (float(c[1]) - float(b[1])) \
			- (float(b[1]) - float(a[1])) * (float(c[0]) - float(b[0]))
		var s := 1 if cross > 0.0 else (-1 if cross < 0.0 else 0)
		if s != 0:
			if sign_seen != 0 and s != sign_seen:
				return false
			sign_seen = s
	return true


# --- helpers ---------------------------------------------------------------------------------------------------

## `*.json` file names in a directory, sorted; empty when the directory does not exist.
func _json_files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	if not DirAccess.dir_exists_absolute(dir):
		return out
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".json"):
			out.append(file)
	out.sort()
	return out


## Sub-directory names, sorted; empty when the directory does not exist.
func _sub_dirs(dir: String) -> PackedStringArray:
	if not DirAccess.dir_exists_absolute(dir):
		return PackedStringArray()
	var out := DirAccess.get_directories_at(dir)
	out.sort()
	return out


func _sorted_keys(d: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for key: String in d:
		out.append(key)
	out.sort()
	return out


## Makes a parsed JSON value read-only, nested dictionaries and arrays included; returns it.
func _freeze(d: Dictionary) -> Dictionary:
	_freeze_value(d)
	return d


func _freeze_value(v: Variant) -> void:
	if v is Dictionary:
		for key: Variant in v:
			_freeze_value(v[key])
		(v as Dictionary).make_read_only()
	elif v is Array:
		for item: Variant in v:
			_freeze_value(item)
		(v as Array).make_read_only()

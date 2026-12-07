class_name LookPresets
extends RefCounted
## Look presets (view only): a preset `data/view/look_presets/<name>.json` = `{id, source, note, world: {...}}` holds a partial nested copy of
## `data/view/world.json`; [method apply] deep-merges it over the loaded world data before any view code reads it, so a look (cliffs, ground
## textures, light ...) can be switched without editing the base file. Selection: user arg `--look=<name>[+<name2>...]` (after `--`) or the
## environment variable `PL_LOOK` (same syntax; the arg wins), presets applied in order, so a cliff preset and a ground preset combine.
## An unknown or broken preset is an error in the log and is skipped (the base look stays). `today` = `{}` = the current look.
## Never touches the sim; the duel scene, the boot scene and the look tools route their `world` view data through [method apply].

const DIR := "res://data/view/look_presets"
const ENV_VAR := "PL_LOOK"
const ARG := "--look="
const ENV_UNSET := "<read PL_LOOK>"   # default of [param env_value] of [method requested]: read the real environment


## The preset names asked for: `--look=` of [param args] (default: the process's user args), else `PL_LOOK`; `a+b` = both, in order.
static func requested(args: PackedStringArray = PackedStringArray(), env_value: String = ENV_UNSET) -> PackedStringArray:
	var user_args := args if not args.is_empty() else OS.get_cmdline_user_args()
	var spec := ""
	var found := false
	for arg in user_args:
		if arg.begins_with(ARG):
			spec = arg.substr(ARG.length())
			found = true
	if not found:
		spec = OS.get_environment(ENV_VAR) if env_value == ENV_UNSET else env_value
	return split_names(spec)


## `"a+b"` -> `["a", "b"]` (empty parts dropped, whitespace trimmed).
static func split_names(spec: String) -> PackedStringArray:
	var out := PackedStringArray()
	for part in spec.split("+", false):
		var n := part.strip_edges()
		if n != "":
			out.append(n)
	return out


## [param base] with [param over] merged in: dictionaries merge key by key (recursively), every other value (numbers, strings, arrays) is
## replaced. Returns new dictionaries (neither input is changed; the base may be read-only).
static func deep_merge(base: Dictionary, over: Dictionary) -> Dictionary:
	var out := _copy(base)
	for key: Variant in over:
		var v: Variant = over[key]
		if v is Dictionary and out.get(key) is Dictionary:
			out[key] = deep_merge(out[key], v)
		else:
			out[key] = _copy_value(v)
	return out


## The world data with the requested presets ([method requested]) merged over it; [param names] / [param dir] are for tests and tools.
## Unknown presets: `push_error`, base kept.
static func apply(world: Dictionary, names: PackedStringArray = requested(), dir: String = DIR) -> Dictionary:
	if names.is_empty():
		return world
	var out := world
	for n in names:
		var preset := load_preset(n, dir)
		if preset.is_empty():
			continue
		out = deep_merge(out, preset["world"])
		print("look preset: ", n)
	return out


## The parsed preset file [param name] in [param dir]; an empty dictionary (after a `push_error`) when it is missing or not usable.
static func load_preset(name: String, dir: String = DIR) -> Dictionary:
	var problems := check_file("%s/%s.json" % [dir, name], name)
	if not (problems.get("errors", PackedStringArray()) as PackedStringArray).is_empty():
		for e in problems["errors"]:
			push_error("look preset '%s': %s" % [name, e])
		return {}
	return problems["preset"]


## Reads and checks one preset file. Returns `{preset: Dictionary, errors: PackedStringArray}`: errors = unreadable, bad JSON, no `id` equal
## to the file name, no `source` string, no `world` object.
static func check_file(path: String, name: String) -> Dictionary:
	var errors := PackedStringArray()
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"preset": {}, "errors": PackedStringArray(["cannot open %s (unknown preset?)" % path])}
	var json := JSON.new()
	if json.parse(f.get_as_text()) != OK:
		var msg := "%s line %d: JSON parse error: %s" % [path, json.get_error_line(), json.get_error_message()]
		return {"preset": {}, "errors": PackedStringArray([msg])}
	if not (json.data is Dictionary):
		return {"preset": {}, "errors": PackedStringArray(["top level must be an object"])}
	var d: Dictionary = json.data
	if str(d.get("id", "")) != name:
		errors.append("id must be '%s'" % name)
	if not (d.get("source") is String) or str(d["source"]) == "":
		errors.append("missing 'source' string")
	if not (d.get("world") is Dictionary):
		errors.append("missing 'world' object")
	return {"preset": d, "errors": errors}


## Key paths of [param over] that [param base] does not have (`map.cliff.new_key`); a new key under an existing dictionary or a whole new
## top-level dictionary is reported once at its first missing level. Warnings only: a look may add keys the view code reads.
static func unknown_paths(base: Dictionary, over: Dictionary, prefix: String = "") -> PackedStringArray:
	var out := PackedStringArray()
	for key: Variant in over:
		var path := "%s%s" % [prefix, key]
		if not base.has(key):
			out.append(path)
		elif over[key] is Dictionary and base[key] is Dictionary:
			out.append_array(unknown_paths(base[key], over[key], path + "."))
		elif (over[key] is Dictionary) != (base[key] is Dictionary):
			out.append(path + " (object vs value)")
	return out


## Validates every `*.json` in [param dir] against [param world] (the base world data): returns `{errors, warnings}` (PackedStringArrays).
static func validate_dir(dir: String, world: Dictionary) -> Dictionary:
	var errors := PackedStringArray()
	var warnings := PackedStringArray()
	if DirAccess.dir_exists_absolute(dir):
		var files := Array(DirAccess.get_files_at(dir))
		files.sort()
		for file: String in files:
			if not file.ends_with(".json"):
				continue
			var name := file.get_basename()
			var res := check_file("%s/%s" % [dir, file], name)
			for e in res["errors"]:
				errors.append("look_presets/%s: %s" % [file, e])
			if res["errors"].is_empty() and not world.is_empty():
				for p in unknown_paths(world, res["preset"]["world"]):
					warnings.append("look_presets/%s: world.%s is not in world.json (new key)" % [file, p])
	return {"errors": errors, "warnings": warnings}


static func _copy(d: Dictionary) -> Dictionary:
	var out := {}
	for key: Variant in d:
		out[key] = _copy_value(d[key])
	return out


static func _copy_value(v: Variant) -> Variant:
	if v is Dictionary:
		return _copy(v)
	if v is Array:
		var a := []
		for item: Variant in v:
			a.append(_copy_value(item))
		return a
	return v

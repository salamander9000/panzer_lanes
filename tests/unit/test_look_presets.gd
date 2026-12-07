extends GutTest
## Look presets ([LookPresets]): the deep merge over world.json, the selection syntax, the shipped presets and the checks.

const BASE := {
	"light": {"sun_energy": 1.0, "ssao": {"enabled": true, "radius": 2.0}},
	"map": {"cliff": {"tint": [0.5, 0.5, 0.5], "segment_m": 4.0}, "kit": {"enabled": true}},
	"ground": {"color": [0.1, 0.2, 0.3]},
}


func test_merge_recurses_into_dicts_and_replaces_the_rest() -> void:
	var over := {"map": {"cliff": {"tint": [0.9, 0.8], "new_key": 3}}, "light": {"ssao": {"radius": 5.0}}}
	var m := LookPresets.deep_merge(BASE, over)
	assert_eq(m["map"]["cliff"]["tint"], [0.9, 0.8], "an array is replaced, not merged")
	assert_eq(m["map"]["cliff"]["segment_m"], 4.0, "untouched siblings stay")
	assert_eq(m["map"]["cliff"]["new_key"], 3, "a new key is added")
	assert_eq(m["map"]["kit"]["enabled"], true)
	assert_eq(m["light"]["ssao"], {"enabled": true, "radius": 5.0})
	assert_eq(m["light"]["sun_energy"], 1.0)
	assert_eq(m["ground"], BASE["ground"])


func test_merge_does_not_change_the_inputs_and_accepts_read_only_bases() -> void:
	var base := BASE.duplicate(true)
	base["map"].make_read_only()
	var over := {"map": {"cliff": {"segment_m": 8.0}}}
	var m := LookPresets.deep_merge(base, over)
	assert_eq(m["map"]["cliff"]["segment_m"], 8.0)
	assert_eq(base["map"]["cliff"]["segment_m"], 4.0, "the base is untouched")
	assert_eq(over["map"]["cliff"]["segment_m"], 8.0)
	m["map"]["cliff"]["segment_m"] = 1.0
	assert_eq(over["map"]["cliff"]["segment_m"], 8.0, "the result shares nothing with the override")


func test_merge_replaces_a_value_by_a_dict_and_back() -> void:
	assert_eq(LookPresets.deep_merge({"a": 1}, {"a": {"b": 2}}), {"a": {"b": 2}})
	assert_eq(LookPresets.deep_merge({"a": {"b": 2}}, {"a": 1}), {"a": 1})
	assert_eq(LookPresets.deep_merge({"a": 1}, {}), {"a": 1}, "an empty preset (today) changes nothing")


func test_names_come_from_the_arg_or_the_env_in_order() -> void:
	assert_eq(LookPresets.split_names("a+b"), PackedStringArray(["a", "b"]))
	assert_eq(LookPresets.split_names(" a ++b+ "), PackedStringArray(["a", "b"]))
	assert_eq(LookPresets.requested(PackedStringArray(["--autostart", "--look=x+y"]), "env_one"), PackedStringArray(["x", "y"]), "the arg wins over PL_LOOK")
	assert_eq(LookPresets.requested(PackedStringArray(["--autostart"]), "env_one+env_two"), PackedStringArray(["env_one", "env_two"]))
	assert_eq(LookPresets.requested(PackedStringArray(["--autostart"]), ""), PackedStringArray())


func test_apply_in_order_and_unknown_names_keep_the_base() -> void:
	var dir := "user://look_presets_test"
	DirAccess.make_dir_recursive_absolute(dir)
	_write(dir, "one", {"id": "one", "source": "estimated", "world": {"ground": {"color": [1, 0, 0]}, "light": {"sun_energy": 2.0}}})
	_write(dir, "two", {"id": "two", "source": "estimated", "world": {"light": {"sun_energy": 3.0}}})
	var w := LookPresets.apply(BASE, PackedStringArray(["one", "two"]), dir)
	assert_eq(w["light"]["sun_energy"], 3.0, "later presets win")
	assert_eq(w["ground"]["color"], [1.0, 0.0, 0.0])
	assert_eq(w["map"], BASE["map"])
	assert_eq(LookPresets.apply(BASE, PackedStringArray(), dir), BASE.duplicate(true), "no names: the base")
	assert_push_error_count(0)
	var u := LookPresets.apply(BASE, PackedStringArray(["nope", "one"]), dir)
	assert_push_error("nope")
	assert_eq(u["ground"]["color"], [1.0, 0.0, 0.0], "an unknown name is skipped, the others still apply")
	for n in ["one", "two"]:
		DirAccess.remove_absolute("%s/%s.json" % [dir, n])


func test_unknown_paths_and_check_file() -> void:
	var over := {"map": {"cliff": {"segment_m": 1, "brand_new": 2}, "newtop": {"x": 1}}, "extra": 1}
	var unknown := LookPresets.unknown_paths(BASE, over)
	unknown.sort()
	assert_eq(unknown, PackedStringArray(["extra", "map.cliff.brand_new", "map.newtop"]))
	var dir := "user://look_presets_test"
	DirAccess.make_dir_recursive_absolute(dir)
	_write(dir, "bad", {"id": "other", "world": 3})
	var res := LookPresets.check_file(dir + "/bad.json", "bad")
	assert_eq((res["errors"] as PackedStringArray).size(), 3, "wrong id, no source, world not an object")
	DirAccess.remove_absolute(dir + "/bad.json")


func test_shipped_presets_are_valid() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	var res := LookPresets.validate_dir(LookPresets.DIR, db.view("world"))
	assert_eq(res["errors"], PackedStringArray())
	assert_true(FileAccess.file_exists(LookPresets.DIR + "/today.json"))
	var today := LookPresets.apply(db.view("world"), PackedStringArray(["today"]))
	assert_eq(today, LookPresets.deep_merge(db.view("world"), {}), "today = the base look")


func _write(dir: String, name: String, data: Dictionary) -> void:
	var f := FileAccess.open("%s/%s.json" % [dir, name], FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()

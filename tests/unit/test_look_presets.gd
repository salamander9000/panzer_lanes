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
	var no_new_key := LookPresets.unknown_paths(db.view("world"), _json(LookPresets.DIR + "/today.json")["world"])
	assert_eq(no_new_key, PackedStringArray(), "every key a preset sets exists in the base")


func _write(dir: String, name: String, data: Dictionary) -> void:
	var f := FileAccess.open("%s/%s.json" % [dir, name], FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()


# --- the default look = cliffs_a + ground_c (David 2026-12-08), presets re-expressed as diffs of the new base ---
# `world_2026-12-07.json` is world.json before the change, `presets_2026-12-07/` the preset files before it (frozen copies: later
# edits of the live files cannot make these checks pass by drifting along). `cliff_note` (a doc string only) is ignored; every other
# key is compared, the view code reads a subset of them, so equal on all keys implies equal on the ones that matter.

const OLD_WORLD := "res://tests/fixtures/look/world_2026-12-07.json"
const OLD_PRESETS := "res://tests/fixtures/look/presets_2026-12-07"


## What the "game camera" fix round (2026-12-08, B332-B334) changed on top of cliffs_a + ground_c in `world.json`: the mud decals are rounder and softer
## and lighter, the village ground is warmer and a little darker (it read as pale scree beside the cliffs), the foot rocks stand against the wall
## instead of sunk into it (smaller). `today` puts the old values back; the options ignore these keys (`_without_tweaks`).
const TWEAKS := {"map": {"terrain": {"splat": {"decals": {"mud": {"strength": 0.8, "round_m": 3.4, "soft_m": 5.0}}},
	"layers": {"village": {"tint": [1.0, 0.9, 0.76], "brightness": 0.7}}},
	"kit": {"cliff_rocks": {"groups": [{"mode": "foot", "props": ["rock_outcrop_s", "rock_outcrop_s", "rock_outcrop_s", "rock_outcrop_m"],
		"per_100m": 5.0, "scale_min": 1.1, "scale_max": 1.8, "squash": 0.8, "sink_frac": 0.4, "spacing_m": 1.0, "reach_frac": 0.15}]}}}}


func test_new_world_json_is_the_old_one_with_cliffs_a_and_ground_c() -> void:
	var expected := LookPresets.deep_merge(LookPresets.apply(_old_world(), PackedStringArray(["cliffs_a", "ground_c"]), OLD_PRESETS), TWEAKS)
	assert_eq(_plain(_new_world()), _plain(expected), "world.json = old world + cliffs_a + ground_c + the fix-round tweaks")
	assert_ne(_plain(_new_world()), _plain(_old_world()), "and that is a different look from the old one")


func test_today_gives_back_the_old_look() -> void:
	var got := LookPresets.apply(_new_world(), PackedStringArray(["today"]))
	assert_eq(_plain(got), _plain(_old_world()), "today = the old world.json, key for key")


func test_default_presets_are_empty_and_cliffs_a_ground_c_change_nothing() -> void:
	for n in ["cliffs_a", "ground_c"]:
		var preset := LookPresets.load_preset(n)
		assert_eq(preset["world"], {}, "%s is now the default: nothing to merge" % n)
		assert_eq(LookPresets.apply(_new_world(), PackedStringArray([n])), _new_world())


func test_cliff_options_on_the_new_base_equal_the_old_option_with_the_default_ground() -> void:
	for n in ["cliffs_b", "cliffs_c"]:
		var got := LookPresets.apply(_new_world(), PackedStringArray([n]))
		var want := LookPresets.apply(_old_world(), PackedStringArray(["ground_c", n]), OLD_PRESETS)
		assert_eq(_plain(_without_tweaks(got)), _plain(_without_tweaks(want)), "%s on the new base = ground_c + %s on the old base" % [n, n])


func test_ground_options_on_the_new_base_equal_the_old_option_with_the_default_cliffs() -> void:
	for n in ["ground_a", "ground_b"]:
		var got := LookPresets.apply(_new_world(), PackedStringArray([n]))
		var want := LookPresets.apply(_old_world(), PackedStringArray(["cliffs_a", n]), OLD_PRESETS)
		assert_eq(_plain(_without_tweaks(got)), _plain(_without_tweaks(want)), "%s on the new base = cliffs_a + %s on the old base" % [n, n])


func test_cliff_and_ground_options_still_combine_in_any_order() -> void:
	for c in ["cliffs_b", "cliffs_c"]:
		for g in ["ground_a", "ground_b"]:
			var want := LookPresets.apply(_old_world(), PackedStringArray([c, g]), OLD_PRESETS)
			var got := LookPresets.apply(_new_world(), PackedStringArray([c, g]))
			assert_eq(_plain(_without_tweaks(got)), _plain(_without_tweaks(want)), "%s+%s" % [c, g])
			var got_rev := LookPresets.apply(_new_world(), PackedStringArray([g, c]))
			assert_eq(_plain(_without_tweaks(got_rev)), _plain(_without_tweaks(want)), "%s+%s (reverse order): the two options touch disjoint keys" % [g, c])


func test_options_work_after_today_as_well() -> void:
	# the options are complete for their part, so `today+cliffs_b` = the old cliffs_b over the old ground
	var got := LookPresets.apply(_new_world(), PackedStringArray(["today", "cliffs_b"]))
	var want := LookPresets.apply(_old_world(), PackedStringArray(["cliffs_b"]), OLD_PRESETS)
	assert_eq(_plain(_without_tweaks(got)), _plain(_without_tweaks(want)))
	got = LookPresets.apply(_new_world(), PackedStringArray(["today", "ground_b"]))
	want = LookPresets.apply(_old_world(), PackedStringArray(["ground_b"]), OLD_PRESETS)
	# the old ground_b also set the cliff foot scree (dirt), the new one leaves it to the cliff part: compare without it
	assert_eq(_plain(_without_scree(got)), _plain(_without_scree(want)))


## [param world] without the keys of [constant TWEAKS] (the options never set them).
func _without_tweaks(world: Dictionary) -> Dictionary:
	var w := LookPresets.deep_merge(world, {})
	var t := w["map"]["terrain"] as Dictionary
	(t["splat"]["decals"] as Dictionary).erase("mud")
	(t["layers"]["village"] as Dictionary).erase("tint")
	(t["layers"]["village"] as Dictionary).erase("brightness")
	(w["map"]["kit"]["cliff_rocks"] as Dictionary).erase("groups")
	return w


func _without_scree(world: Dictionary) -> Dictionary:
	var w := LookPresets.deep_merge(world, {})
	(w["map"]["terrain"]["splat"] as Dictionary).erase("scree")
	return w


func _old_world() -> Dictionary:
	return _json(OLD_WORLD)


## The live world.json without what the lanes_03 v2 view added (ADR 0062: forest woods, trees at a fixed scale, the forest floor, the lock look): it is
## not part of the cliffs / ground looks these checks are about, so it is cut out like the fix-round tweaks.
func _new_world() -> Dictionary:
	var w := _json("res://data/view/world.json")
	var m := w["map"] as Dictionary
	(m["kit"]["looks"] as Dictionary).erase("forest")
	(m["kit"]["looks"]["tree"] as Dictionary).erase("scale_from")
	(m["kit"]["looks"]["tree"] as Dictionary).erase("scale_max")
	(m["cliff"] as Dictionary).erase("corner_round_m")   # ADR 0062 round 2: the sharp ends of the outcrops are rounded (not a look preset)
	(m["cliff"] as Dictionary).erase("corner_round_min_turn_deg")
	(m["tree"] as Dictionary).erase("fixed")
	(m["terrain"]["splat"] as Dictionary).erase("obstacle_decals")
	(m["objective"] as Dictionary).erase("lock")
	m.erase("scenery")   # ADR 0068: the broken-state dressing of the destructible scenery (not a cliffs / ground look)
	# island-villages round 2 (road hierarchy, fence look, clutter off the roads): not part of the cliffs / ground looks either, put back to the old values
	var old_map := _old_world()["map"] as Dictionary
	var decals := m["terrain"]["splat"]["decals"] as Dictionary
	for look in ["road_main", "street", "path", "yard", "garden", "square", "verge"]:   # `square` = round 3b: the market square paving
		decals.erase(look)
		(m["ground_looks"] as Dictionary).erase(look)
	decals["road"] = old_map["terrain"]["splat"]["decals"]["road"]
	m["terrain"]["splat"]["track"]["decal_looks"] = ["road"]
	(m["terrain"]["splat"]["track"] as Dictionary).erase("kinds")
	(m["terrain"]["road"] as Dictionary).erase("street")
	(m["terrain"]["road"] as Dictionary).erase("square")
	(m["terrain"]["road"] as Dictionary).erase("main")
	(m["terrain"]["road"] as Dictionary).erase("lane")   # lanes: a defined edge (round 3); the splat's own `lane` values (margin, softness) go back too
	var expected_lane: Dictionary = LookPresets.apply(_old_world(), PackedStringArray(["cliffs_a", "ground_c"]), OLD_PRESETS)["map"]["terrain"]["splat"]["lane"]
	m["terrain"]["splat"]["lane"] = expected_lane
	(m["terrain"]["road"] as Dictionary).erase("edge")
	(m["kit"] as Dictionary).erase("dressing")   # view-only map dressing fallbacks (fence tint / thickness below too)
	(m["kit"] as Dictionary).erase("door_minus_z")
	(m["kit"] as Dictionary).erase("village_kit_defaults")
	m["kit"]["looks"]["wall"] = old_map["kit"]["looks"]["wall"]   # low walls no longer pick a fence (alt_share 0, low_alt = low: the validator still wants both keys)
	for key in ["tint", "min_thickness_m", "max_thickness_m"]:
		(m["kit"]["props"]["fence_wood_low"] as Dictionary).erase(key)
	(m["kit"]["looks"] as Dictionary).erase("fence")
	(m["looks"] as Dictionary).erase("fence")
	m["kit"]["clutter"] = old_map["kit"]["clutter"]
	m["objective"]["kinds"]["bunker"]["font_size"] = 22.0   # round 2: the pillbox names are bigger (34) and fully opaque
	m["objective"]["kinds"]["bunker"]["label_alpha"] = 0.8
	w["light"] = _old_world()["light"]   # 2026-12-10 shadow filter fix (B121: PCSS off): the sun / shadow keys are not part of these looks (preset `shadow_today`)
	return w


## [param world] without the `cliff_note` documentation string.
func _plain(world: Dictionary) -> Dictionary:
	var w := LookPresets.deep_merge(world, {})
	(w["map"]["cliff"] as Dictionary).erase("cliff_note")
	return w


func _json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	assert_not_null(f, path)
	var data: Variant = JSON.parse_string(f.get_as_text())
	return data as Dictionary

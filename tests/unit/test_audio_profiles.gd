extends GutTest
## Opt-in audio profiles (sound sets): overlay rules, whole-bank fallback, isolation, calibre routing, the CLI flag, the saved choice
## and the Esc menu's option list. The test profiles only use files that exist in the original bank.

const SETTINGS_PATH := "user://test_audio_profiles_settings.cfg"

var _base: Dictionary


func before_each() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	_base = db.view("audio").duplicate(true)
	_base["profiles"] = {
		"trial": {
			"cues": {"fire_75": {"files": [_base["cues"]["fire_88"]["files"][0]], "volume_db": -9.0, "pitch": 0.8}},
			"engine": {"idle_db": -12.0},
		},
		"ai_like": _ai_like(),
	}
	DirAccess.remove_absolute(SETTINGS_PATH)


func after_all() -> void:
	DirAccess.remove_absolute(SETTINGS_PATH)


## A profile shaped like the coming `ai` one: new cues, a replaced calibre map, an engine swap, with the original files.
func _ai_like() -> Dictionary:
	return {
		"cues": {
			"fire_37": {"files": ["res://assets/audio/gun/fire_20.wav"], "volume_db": -6, "pitch": 1.0},
			"fire_50": {"files": ["res://assets/audio/gun/fire_75.wav"], "volume_db": -5, "pitch": 1.1},
			"fire_128": {"files": ["res://assets/audio/gun/fire_88.wav", "res://assets/audio/gun/fire_88_02.wav"], "volume_db": -3},
			"ricochet": {"files": ["res://assets/audio/impact/ricochet_02.wav"]},
		},
		"fire_by_caliber_mm": {"8": "fire_20", "12": "fire_20", "20": "fire_20", "37": "fire_37", "50": "fire_50", "75": "fire_75",
			"88": "fire_88", "105": "fire_128", "150": "fire_128"},
		"engine": {"idle_file": "res://assets/audio/engine/drive_loop.ogg", "idle_db": -9, "drive_db": -7},
	}


func test_default_and_explicit_original_preserve_the_complete_dictionary() -> void:
	for result: Dictionary in [AudioProfiles.resolve(_base), AudioProfiles.resolve(_base, "original")]:
		assert_eq(result["name"], "original")
		assert_eq(result["warning"], "")
		assert_eq(result["config"], _base)


func test_cue_overlay_changes_only_the_given_fields() -> void:
	var result := AudioProfiles.resolve(_base, "trial")
	assert_eq(result["name"], "trial")
	assert_eq(result["warning"], "")
	var cfg: Dictionary = result["config"]
	assert_eq(cfg["cues"]["fire_75"]["files"], [_base["cues"]["fire_88"]["files"][0]])
	assert_eq(cfg["cues"]["fire_75"]["volume_db"], -9.0)
	assert_eq(cfg["cues"]["fire_75"]["pitch"], 0.8)
	assert_eq(cfg["engine"]["idle_db"], -12.0)
	assert_eq(cfg["cues"]["pen"], _base["cues"]["pen"])
	assert_eq(cfg["engine"]["drive_file"], _base["engine"]["drive_file"])
	assert_eq(cfg["fire_by_caliber_mm"], _base["fire_by_caliber_mm"], "not overlaid: unchanged")


func test_files_only_overlay_keeps_the_base_gain() -> void:
	var cfg: Dictionary = AudioProfiles.resolve(_base, "ai_like")["config"]
	assert_eq(cfg["cues"]["ricochet"]["files"], ["res://assets/audio/impact/ricochet_02.wav"])
	assert_eq(cfg["cues"]["ricochet"]["volume_db"], _base["cues"]["ricochet"]["volume_db"])


func test_new_cues_are_added_with_their_pitch_and_the_ai_like_profile_is_valid() -> void:
	var result := AudioProfiles.resolve(_base, "ai_like")
	assert_eq(result["warning"], "")
	assert_eq(result["name"], "ai_like")
	var cfg: Dictionary = result["config"]
	assert_true(cfg["cues"].has("fire_50") and cfg["cues"].has("fire_128"))
	assert_false(_base["cues"].has("fire_50"), "the base has no such cue")
	assert_eq(cfg["cues"]["fire_50"]["pitch"], 1.1)
	assert_false((cfg["cues"]["fire_128"] as Dictionary).has("pitch"), "pitch is optional on a new cue")
	assert_eq(cfg["engine"]["idle_file"], "res://assets/audio/engine/drive_loop.ogg")
	assert_eq(cfg["engine"]["drive_db"], -7)
	assert_eq(AudioProfiles.validate(_base), PackedStringArray())


func test_hit_cues_still_resolve_with_the_merged_bank() -> void:
	var cfg: Dictionary = AudioProfiles.resolve(_base, "ai_like")["config"]
	for group: String in cfg["own_hit"]:
		for result: String in cfg["own_hit"][group]:
			assert_true(cfg["cues"].has(cfg["own_hit"][group][result]), "own_hit %s.%s" % [group, result])
	for result in ["pen", "partial", "chip", "ricochet", "ground", "wall", "tank_destroyed", "reload_done"]:
		assert_true(cfg["cues"].has(result), result)


func test_calibre_map_of_the_ai_like_profile_routes_by_nearest_key() -> void:
	var by: Dictionary = AudioProfiles.resolve(_base, "ai_like")["config"]["fire_by_caliber_mm"]
	var expect := {13.0: "fire_20", 20.0: "fire_20", 37.0: "fire_37", 40.0: "fire_37", 50.0: "fire_50", 57.0: "fire_50",
		75.0: "fire_75", 76.0: "fire_75", 77.0: "fire_75", 88.0: "fire_88", 90.0: "fire_88", 95.0: "fire_88",
		105.0: "fire_128", 150.0: "fire_128"}
	for mm: float in expect:
		assert_eq(AudioMath.cue_for_caliber(by, mm), expect[mm], "%s mm" % mm)


func test_every_cue_of_the_calibre_map_has_streams_in_duel_audio() -> void:
	var cfg: Dictionary = AudioProfiles.resolve(_base, "ai_like")["config"]
	var audio := DuelAudio.new()
	audio._cfg = cfg
	audio._load_streams()
	for mm: String in cfg["fire_by_caliber_mm"]:
		var cue: String = cfg["fire_by_caliber_mm"][mm]
		assert_gt((audio._streams.get(cue, []) as Array).size(), 0, "cue %s has streams" % cue)
	audio.free()


func test_selection_and_result_mutation_never_change_base_or_profile() -> void:
	var before := _base.duplicate(true)
	var cfg: Dictionary = AudioProfiles.resolve(_base, "ai_like")["config"]
	cfg["cues"]["fire_50"]["files"].clear()
	cfg["cues"]["pen"]["files"].clear()
	cfg["fire_by_caliber_mm"]["8"] = "changed"
	cfg["engine"]["drive_db"] = 20.0
	cfg["profiles"]["ai_like"]["cues"]["fire_50"]["files"].clear()
	assert_eq(_base, before, "all nested data is independent")
	var original: Dictionary = AudioProfiles.resolve(_base)["config"]
	original["cues"]["pen"]["files"].clear()
	assert_eq(_base, before, "the default is an independent copy too")
	assert_eq(AudioProfiles.resolve(_base)["config"], before, "later selection is unaffected")


func _assert_fallback(base: Dictionary, name: String) -> void:
	var result := AudioProfiles.resolve(base, name)
	assert_eq(result["name"], "original")
	assert_eq(result["config"], base, "reject the entire overlay, not just its broken field")
	assert_string_contains(result["warning"], "using original")


func test_unknown_empty_and_absent_profiles_fall_back_with_a_warning() -> void:
	_assert_fallback(_base, "not_a_profile")
	_assert_fallback(_base, "")
	assert_string_contains(AudioProfiles.resolve(_base, "nope")["warning"], "nope")
	_base.erase("profiles")
	_assert_fallback(_base, "trial")
	_base["profiles"] = []
	_assert_fallback(_base, "trial")
	assert_false(AudioProfiles.validate(_base).is_empty())


func test_bad_overlays_fall_back_and_fail_validation() -> void:
	var bad: Array = [
		null, [], {}, {"cues": []}, {"cues": {}}, {"fire_by_caliber_mm": {}},
		{"unit_size_m": 1.0}, {"profiles": {}},
		{"cues": {"fire_75": {}}},
		{"cues": {"fire_75": {"files": []}}},
		{"cues": {"fire_75": {"files": ["user://wrong.wav"]}}},
		{"cues": {"fire_75": {"files": ["res://assets/audio/../wrong.wav"]}}},
		{"cues": {"fire_75": {"files": ["res://assets/audio/gun/fire_75.txt"]}}},
		{"cues": {"fire_75": {"pitch": 0.0}}}, {"cues": {"fire_75": {"pitch": -1.0}}}, {"cues": {"fire_75": {"pitch": INF}}},
		{"cues": {"fire_75": {"pitch": "high"}}},
		{"cues": {"fire_75": {"volume_db": "loud"}}}, {"cues": {"fire_75": {"volume_db": INF}}},
		{"cues": {"fire_75": {"loop": true}}},
		{"cues": {"fire_77": {"files": ["res://assets/audio/gun/fire_75.wav"]}}},   # new cue without volume_db
		{"cues": {"fire_77": {"volume_db": -5}}},   # new cue without files
		{"cues": {"fire_77": {"files": ["res://assets/audio/gun/fire_75.wav"], "volume_db": -5, "pitch": 0}}},
		{"fire_by_caliber_mm": {"75": "no_such_cue"}},
		{"fire_by_caliber_mm": {"big": "fire_75"}},
		{"fire_by_caliber_mm": {"75": 3}},
		{"fire_by_caliber_mm": []},
		{"engine": {"unknown": 1.0}}, {"engine": {"pitch_min": 0.0}}, {"engine": {"pitch_max": 0.1}},
		{"engine": {"drive_full_speed_frac": 0.0}}, {"engine": {"idle_db": INF}}, {"engine": {"idle_file": "res://x/y.ogg"}},
	]
	for overlay: Variant in bad:
		_base["profiles"] = {"trial": overlay}
		_assert_fallback(_base, "trial")
		assert_false(AudioProfiles.validate(_base).is_empty(), str(overlay))


func test_a_calibre_value_may_name_a_cue_the_same_profile_adds() -> void:
	_base["profiles"] = {"p": {
		"cues": {"fire_77": {"files": ["res://assets/audio/gun/fire_75.wav"], "volume_db": -5}},
		"fire_by_caliber_mm": {"75": "fire_77"}}}
	var result := AudioProfiles.resolve(_base, "p")
	assert_eq(result["warning"], "")
	assert_eq(AudioMath.cue_for_caliber(result["config"]["fire_by_caliber_mm"], 75.0), "fire_77")


func test_one_missing_take_rejects_the_whole_profile() -> void:
	_base["profiles"]["trial"]["cues"]["fire_75"]["files"].append("res://assets/audio/missing_trial.wav")
	_assert_fallback(_base, "trial")
	assert_string_contains(AudioProfiles.resolve(_base, "trial")["warning"], "whole profile rejected")
	assert_false(AudioProfiles.validate(_base).is_empty())


func test_missing_engine_resource_also_rejects_cue_changes() -> void:
	_base["profiles"]["trial"]["engine"]["drive_file"] = "res://assets/audio/missing_loop.ogg"
	_assert_fallback(_base, "trial")


func test_a_missing_file_in_a_new_cue_rejects_the_profile() -> void:
	_base["profiles"]["ai_like"]["cues"]["fire_50"]["files"].append("res://assets/audio/gun/not_there.wav")
	_assert_fallback(_base, "ai_like")


func test_profiles_are_independent_overlays_on_the_base() -> void:
	var a: Dictionary = AudioProfiles.resolve(_base, "trial")["config"]
	var b: Dictionary = AudioProfiles.resolve(_base, "ai_like")["config"]
	assert_eq(b["engine"]["idle_db"], -9, "ai_like does not see trial's engine change")
	assert_eq(b["cues"]["fire_75"], _base["cues"]["fire_75"])
	assert_false(a["cues"].has("fire_50"))


func test_validator_checks_optional_profiles_without_requiring_them() -> void:
	assert_eq(AudioProfiles.validate(_base), PackedStringArray())
	_base.erase("profiles")
	assert_eq(AudioProfiles.validate(_base), PackedStringArray())
	_base["profiles"] = {"original": {"engine": {"idle_db": -9.0}}}
	assert_false(AudioProfiles.validate(_base).is_empty())
	_base["profiles"] = {"": {"engine": {"idle_db": -9.0}}}
	assert_false(AudioProfiles.validate(_base).is_empty())


func test_real_data_profiles_are_valid() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	assert_eq(AudioProfiles.validate(db.view("audio")), PackedStringArray())


func test_choices_and_labels_come_from_the_data() -> void:
	var ids: Array[String] = []
	for c in AudioProfiles.choices(_base):
		ids.append(c["id"])
	assert_eq(ids, ["original", "trial", "ai_like"] as Array[String])
	assert_eq(AudioProfiles.label("original"), "Original")
	assert_eq(AudioProfiles.label("ai"), "AI")
	assert_eq(AudioProfiles.label("ai_alt"), "AI Alt")
	_base.erase("profiles")
	assert_eq(AudioProfiles.choices(_base).size(), 1)


func test_pause_menu_lists_original_and_the_profiles_of_the_data() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	db._view["audio"] = _base
	var layer := CanvasLayer.new()
	add_child_autofree(layer)
	var menu := PauseMenu.new()
	layer.add_child(menu)
	menu.setup(db.view("hud")["menu"], db, SandboxSettings.defaults(db))
	assert_eq(menu.audio_profile_ids(), ["original", "trial", "ai_like"] as Array[String])
	watch_signals(menu)
	menu._audio_profile.item_selected.emit(2)
	assert_signal_emitted_with_parameters(menu, "audio_profile_changed", ["ai_like"])
	menu.sync_audio_profile("trial")
	assert_eq(menu._audio_profile.selected, 1)
	menu.sync_audio_profile("gone")
	assert_eq(menu._audio_profile.selected, 0, "an unknown id shows the original")


func test_pause_menu_has_no_sound_option_without_profiles() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	_base.erase("profiles")
	db._view["audio"] = _base
	var layer := CanvasLayer.new()
	add_child_autofree(layer)
	var menu := PauseMenu.new()
	layer.add_child(menu)
	menu.setup(db.view("hud")["menu"], db, SandboxSettings.defaults(db))
	assert_eq(menu.audio_profile_ids(), [] as Array[String])


func test_saved_choice_roundtrip() -> void:
	assert_eq(UserSettings.read_string("audio", "profile", "original", SETTINGS_PATH), "original", "no file: default")
	assert_eq(UserSettings.write_string("audio", "profile", "ai", SETTINGS_PATH), OK)
	assert_eq(UserSettings.read_string("audio", "profile", "original", SETTINGS_PATH), "ai")
	UserSettings.save_view("hp_bars", false, "faction", "frame", SETTINGS_PATH)
	assert_eq(UserSettings.read_string("audio", "profile", "original", SETTINGS_PATH), "ai", "other saves keep it")


func _duel() -> Node:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	duel.user_settings_path = SETTINGS_PATH
	add_child(duel)
	await get_tree().process_frame
	# a real-resource overlay through a private test DB, not through shared data or files
	duel._db._view["audio"] = _base
	return duel


func test_cli_flag_selects_the_profile_and_restart_keeps_it() -> void:
	var duel: Node = await _duel()
	assert_true(duel._parse_args(PackedStringArray(["--autostart", "--audio-profile=trial"])))
	duel._select_audio_profile()
	assert_eq(duel._audio_profile, "trial")
	duel._on_start_requested("pz4h", "m4_75", "headon", "still")
	assert_eq(duel._audio._cfg["cues"]["fire_75"]["volume_db"], -9.0)
	duel._restart()
	assert_eq(duel._audio_profile, "trial")
	assert_eq(duel._audio._cfg["engine"]["idle_db"], -12.0)
	assert_eq(_base["cues"]["fire_75"]["volume_db"], -4.0, "base untouched")
	duel._parse_args(PackedStringArray(["--audio-profile=original"]))
	duel._select_audio_profile()
	duel._restart()
	assert_eq(duel._audio._cfg, _base)
	assert_eq(duel._audio_profile, "original")
	duel._parse_args(PackedStringArray(["--audio-profile"]))
	assert_eq(duel._audio_profile_arg, "")
	assert_eq(duel._cli_problems, PackedStringArray(), "audio selection is never a fatal CLI problem")


func test_no_flag_uses_the_saved_choice_and_the_flag_wins_over_it() -> void:
	UserSettings.write_string("audio", "profile", "ai_like", SETTINGS_PATH)
	var duel: Node = await _duel()
	duel._parse_args(PackedStringArray())
	duel._select_audio_profile()
	assert_eq(duel._audio_profile, "ai_like", "saved choice without a flag")
	duel._parse_args(PackedStringArray(["--audio-profile=trial"]))
	duel._select_audio_profile()
	assert_eq(duel._audio_profile, "trial", "the flag wins for this run")
	assert_eq(UserSettings.read_string("audio", "profile", "", SETTINGS_PATH), "ai_like", "and is not saved")


func test_unknown_flag_value_falls_back_to_the_original_bank() -> void:
	var duel: Node = await _duel()
	duel._parse_args(PackedStringArray(["--audio-profile=nope"]))
	duel._select_audio_profile()
	assert_eq(duel._audio_profile, "original")
	assert_eq(duel._cfg["audio"], _base)


func test_menu_switch_rebuilds_the_running_audio_and_saves() -> void:
	var duel: Node = await _duel()
	duel._parse_args(PackedStringArray(["--autostart"]))
	duel._select_audio_profile()
	duel._on_start_requested("pz4h", "m4_75", "headon", "still")
	assert_eq(duel._audio._cfg["engine"]["idle_db"], _base["engine"]["idle_db"])
	var old: DuelAudio = duel._audio
	duel._on_audio_profile_changed("trial")
	assert_ne(duel._audio, old, "a fresh DuelAudio")
	assert_eq(duel._audio._cfg["engine"]["idle_db"], -12.0)
	assert_eq(duel._audio._engines.size(), duel._match.state.tanks.size(), "engines for the live tanks")
	assert_eq(UserSettings.read_string("audio", "profile", "", SETTINGS_PATH), "trial")
	duel._restart()
	assert_eq(duel._audio._cfg["engine"]["idle_db"], -12.0, "the next match keeps it")
	duel._on_audio_profile_changed("original")
	assert_eq(duel._audio._cfg, _base)


func _count_nodes(n: Node, cls: String) -> int:
	var c := 1 if n.is_class(cls) else 0
	for ch in n.get_children():
		c += _count_nodes(ch, cls)
	return c


func _count_audio_nodes(n: Node) -> int:
	var c := 1 if n is DuelAudio else 0
	for ch in n.get_children():
		c += _count_audio_nodes(ch)
	return c


func test_menu_switch_back_and_forth_leaves_no_extra_players_or_listeners() -> void:
	var duel: Node = await _duel()
	duel._parse_args(PackedStringArray(["--autostart"]))
	duel._select_audio_profile()
	duel._on_start_requested("pz4h", "m4_75", "headon", "still")
	await get_tree().process_frame
	var tanks: int = duel._match.state.tanks.size()
	var players := _count_nodes(duel, "AudioStreamPlayer3D")
	assert_eq(players, tanks * 2, "an idle and a drive loop per tank")
	for profile in ["trial", "original", "ai_like", "original"]:
		duel._on_audio_profile_changed(profile)
		await get_tree().process_frame
		assert_eq(_count_nodes(duel, "AudioStreamPlayer3D"), players, "after switching to %s" % profile)
		assert_eq(_count_audio_nodes(duel), 1)
		assert_eq(_count_nodes(duel, "AudioListener3D"), 1)

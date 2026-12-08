extends GutTest
## AudioMix: the runtime buses and the Master limiter (created once), the slider value helpers (label, clamp + snap), the cue -> bus mapping
## (profile cues included), the saved levels, the `audio.json` `mix` validation, the sound-set defaults and the Settings sliders.

const SETTINGS_PATH := "user://test_audio_mix_settings.cfg"

var _db: DataDB
var _mix: Dictionary
var _base: Dictionary


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())


func before_each() -> void:
	_base = _db.view("audio").duplicate(true)
	_mix = _base["mix"]
	DirAccess.remove_absolute(SETTINGS_PATH)


func after_all() -> void:
	DirAccess.remove_absolute(SETTINGS_PATH)


func _bus_count(name: String) -> int:
	var n := 0
	for i in AudioServer.bus_count:
		if AudioServer.get_bus_name(i) == name:
			n += 1
	return n


func _limiters_on_master() -> int:
	var master := AudioServer.get_bus_index("Master")
	var n := 0
	for i in AudioServer.get_bus_effect_count(master):
		if AudioServer.get_bus_effect(master, i) is AudioEffectHardLimiter:
			n += 1
	return n


# --- buses ---------------------------------------------------------------------------------------------------------------------------

func test_buses_are_created_once_and_send_to_master() -> void:
	AudioMix.setup_buses(_mix)
	AudioMix.setup_buses(_mix)
	for name in ["Guns", "Engines", "Effects"]:
		assert_eq(_bus_count(name), 1, "%s exists exactly once" % name)
		var idx := AudioServer.get_bus_index(name)
		assert_eq(AudioServer.get_bus_send(idx), &"Master", "%s sends to Master" % name)
	assert_eq(_bus_count("Master"), 1)


func test_exactly_one_limiter_on_master_with_the_data_ceiling() -> void:
	AudioMix.setup_buses(_mix)
	AudioMix.setup_buses(_mix)
	assert_eq(_limiters_on_master(), 1, "not duplicated on a second setup")
	assert_almost_eq(AudioMix.limiter().ceiling_db, float(_mix["limiter_ceiling_db"]), 1e-4)
	assert_almost_eq(AudioMix.limiter().ceiling_db, -0.3, 1e-4)
	# a stray duplicate (an earlier broken setup) is removed again
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Master"), AudioEffectHardLimiter.new())
	assert_eq(_limiters_on_master(), 2)
	AudioMix.setup_buses(_mix)
	assert_eq(_limiters_on_master(), 1)


func test_levels_set_the_bus_volumes_and_master_goes_into_the_limiter_gain() -> void:
	AudioMix.setup_buses(_mix)
	AudioMix.apply_levels(_mix, {"guns": 6.0, "engines": -9.0, "effects": 3.0, "master": -2.0})
	assert_almost_eq(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Guns")), 6.0, 1e-4)
	assert_almost_eq(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Engines")), -9.0, 1e-4)
	assert_almost_eq(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Effects")), 3.0, 1e-4)
	assert_almost_eq(AudioMix.limiter().pre_gain_db, -2.0, 1e-4, "master level: before the limiter, so the loudest setting cannot clip")
	AudioMix.apply_levels(_mix, {"guns": 99.0})
	assert_almost_eq(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Guns")), float(_mix["slider_max_db"]), 1e-4, "clamped")
	assert_almost_eq(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Engines")), float(_mix["buses"][2]["default_db"]), 1e-4, "missing id = default")
	AudioMix.apply_levels(_mix, AudioMix.default_levels(_mix))


# --- helpers -------------------------------------------------------------------------------------------------------------------------

func test_label_text_always_shows_the_sign() -> void:
	assert_eq(AudioMix.format_db(6.0), "+6 dB")
	assert_eq(AudioMix.format_db(-3.0), "-3 dB")
	assert_eq(AudioMix.format_db(0.0), "0 dB")
	assert_eq(AudioMix.format_db(-0.0), "0 dB")
	assert_eq(AudioMix.format_db(18.0), "+18 dB")
	assert_eq(AudioMix.format_db(0.5), "+0.5 dB", "a fraction keeps one decimal")
	assert_eq(AudioMix.row_text("Guns", 6.0), "Guns  +6 dB")
	assert_eq(AudioMix.row_text("Engines", 0.0), "Engines  0 dB")


func test_clamp_and_snap_to_the_data_range() -> void:
	assert_eq(AudioMix.snap_db(_mix, 100.0), 18.0, "above the max")
	assert_eq(AudioMix.snap_db(_mix, -100.0), -24.0, "below the min")
	assert_eq(AudioMix.snap_db(_mix, 3.4), 3.0, "to the step")
	assert_eq(AudioMix.snap_db(_mix, 3.6), 4.0)
	assert_eq(AudioMix.snap_db(_mix, 0.0), 0.0)
	assert_eq(AudioMix.snap_db(_mix, 18.0), 18.0, "the exact end stays")
	var odd := {"slider_min_db": -10.0, "slider_max_db": 9.0, "slider_step_db": 4.0}
	assert_eq(AudioMix.snap_db(odd, 7.0), 6.0, "steps count from the min (-10, -6, -2, 2, 6)")
	assert_eq(AudioMix.snap_db(odd, 9.0), 6.0, "the last step inside the range, never above the max")


func test_cue_to_bus_mapping_including_profile_cues() -> void:
	for cue in ["fire_20", "fire_37", "fire_75", "fire_88"]:
		assert_eq(AudioMix.cue_bus_id(_mix, cue), "guns", cue)
	for cue in ["pen", "partial", "chip", "ricochet", "ground", "wall", "tank_destroyed", "reload_done",
			"hit_taken_pen", "hit_taken_bounce", "hit_confirm_pen", "hit_confirm"]:
		assert_eq(AudioMix.cue_bus_id(_mix, cue), "effects", cue)
	assert_eq(AudioMix.cue_bus(_mix, "fire_75"), "Guns")
	assert_eq(AudioMix.cue_bus(_mix, "pen"), "Effects")
	assert_eq(AudioMix.engine_bus(_mix), "Engines")
	assert_eq(AudioMix.cue_bus({}, "fire_75"), "Master", "no mix data: everything on Master")
	assert_eq(AudioMix.engine_bus({}), "Master")
	for profile in AudioProfiles.names(_base):
		var cfg: Dictionary = AudioProfiles.resolve(_base, profile)["config"]
		assert_eq(cfg["mix"], _mix, "a profile cannot change the mix")
		for cue: String in cfg["cues"]:
			assert_eq(AudioMix.cue_bus_id(cfg["mix"], cue), "guns" if cue.begins_with("fire_") else "effects", "%s: %s" % [profile, cue])
		for mm: String in cfg["fire_by_caliber_mm"]:
			assert_eq(AudioMix.cue_bus_id(cfg["mix"], cfg["fire_by_caliber_mm"][mm]), "guns", "%s %s mm" % [profile, mm])
	var ai: Dictionary = AudioProfiles.resolve(_base, "ai")["config"]
	assert_eq(AudioMix.cue_bus_id(ai["mix"], "fire_50"), "guns", "a cue only the profile adds")
	assert_eq(AudioMix.cue_bus_id(ai["mix"], "fire_128"), "guns")


func test_preview_cue_by_bus() -> void:
	assert_eq(AudioMix.preview_cue(_mix, "guns"), AudioMix.PREVIEW_FIRE)
	assert_eq(AudioMix.preview_cue(_mix, "master"), AudioMix.PREVIEW_FIRE)
	assert_eq(AudioMix.preview_cue(_mix, "effects"), "pen")
	assert_eq(AudioMix.preview_cue(_mix, "engines"), "", "the engines preview the drive loop")
	assert_gt(float(_mix["preview_engine_s"]), 0.0)


func test_saved_levels_roundtrip_keep_other_keys_and_clamp() -> void:
	assert_eq(AudioMix.load_levels(_mix, SETTINGS_PATH), AudioMix.default_levels(_mix), "no file: the defaults")
	UserSettings.write_string("audio", "profile", "ai", SETTINGS_PATH)
	assert_eq(UserSettings.write_float("audio", AudioMix.level_key("guns"), 6.0, SETTINGS_PATH), OK)
	UserSettings.write_float("audio", AudioMix.level_key("engines"), -99.0, SETTINGS_PATH)
	UserSettings.write_float("audio", AudioMix.level_key("effects"), 2.4, SETTINGS_PATH)
	var levels := AudioMix.load_levels(_mix, SETTINGS_PATH)
	assert_eq(levels["guns"], 6.0)
	assert_eq(levels["engines"], -24.0, "clamped to the range")
	assert_eq(levels["effects"], 2.0, "snapped to the step")
	assert_eq(levels["master"], 0.0, "unsaved: the default")
	assert_eq(UserSettings.read_string("audio", "profile", "", SETTINGS_PATH), "ai", "the float writes kept the other key")
	UserSettings.save_view("hp_bars", false, "faction", "frame", SETTINGS_PATH)
	assert_eq(UserSettings.read_float("audio", "guns_db", 0.0, SETTINGS_PATH), 6.0, "other saves keep the levels")


func test_user_settings_float_roundtrip() -> void:
	assert_eq(UserSettings.read_float("audio", "x_db", 1.5, SETTINGS_PATH), 1.5, "no file: default")
	assert_eq(UserSettings.write_float("audio", "x_db", -7.5, SETTINGS_PATH), OK)
	assert_eq(UserSettings.read_float("audio", "x_db", 0.0, SETTINGS_PATH), -7.5)
	assert_eq(UserSettings.read_float("audio", "missing_db", 2.0, SETTINGS_PATH), 2.0, "missing key: default")
	UserSettings.write_string("audio", "text_db", "loud", SETTINGS_PATH)
	assert_eq(UserSettings.read_float("audio", "text_db", 3.0, SETTINGS_PATH), 3.0, "not a number: default")
	UserSettings.write_bool("view", "hp_bars", false, SETTINGS_PATH)
	assert_eq(UserSettings.read_float("audio", "x_db", 0.0, SETTINGS_PATH), -7.5, "other writes keep it")


# --- data and validation -------------------------------------------------------------------------------------------------------------

func test_the_real_mix_data_is_valid_and_has_the_agreed_values() -> void:
	assert_eq(AudioMix.validate(_mix, _base["cues"].keys()), PackedStringArray())
	assert_eq(AudioProfiles.validate(_base), PackedStringArray())
	assert_almost_eq(float(_mix["limiter_ceiling_db"]), -0.3, 1e-6)
	var ids: Array = []
	for b: Dictionary in _mix["buses"]:
		ids.append(b["id"])
	assert_eq(ids, ["master", "guns", "engines", "effects", "voice"])


func test_validation_rejects_bad_mix_sections() -> void:
	var cues: Array = _base["cues"].keys()
	var edits: Array[Callable] = [
		func(m: Dictionary) -> void: m.erase("slider_min_db"),
		func(m: Dictionary) -> void: m["slider_min_db"] = 18,
		func(m: Dictionary) -> void: m["slider_max_db"] = -30,
		func(m: Dictionary) -> void: m["slider_step_db"] = 0,
		func(m: Dictionary) -> void: m["slider_step_db"] = -1,
		func(m: Dictionary) -> void: m["limiter_ceiling_db"] = 3,
		func(m: Dictionary) -> void: m["preview_engine_s"] = 0,
		func(m: Dictionary) -> void: m["buses"][1]["default_db"] = 40,
		func(m: Dictionary) -> void: m["buses"][1]["default_db"] = "loud",
		func(m: Dictionary) -> void: m["buses"][2]["id"] = "guns",
		func(m: Dictionary) -> void: m["buses"][2]["bus"] = "Guns",
		func(m: Dictionary) -> void: m["buses"].remove_at(0),
		func(m: Dictionary) -> void: m["buses"][0]["bus"] = "Other",
		func(m: Dictionary) -> void: m["buses"][1]["bus"] = "Master",
		func(m: Dictionary) -> void: m["buses"][1].erase("label"),
		func(m: Dictionary) -> void: m["buses"] = [],
		func(m: Dictionary) -> void: m["default_cue_bus"] = "nope",
		func(m: Dictionary) -> void: m["engine_bus"] = "master",
		func(m: Dictionary) -> void: m["cue_bus_by_prefix"] = {"fire_": "nope"},
		func(m: Dictionary) -> void: m["preview_cue_by_bus"] = {"effects": "no_such_cue"},
		func(m: Dictionary) -> void: m["preview_cue_by_bus"] = {"nope": "pen"},
	]
	for i in edits.size():
		var m: Dictionary = _mix.duplicate(true)
		edits[i].call(m)
		assert_false(AudioMix.validate(m, cues).is_empty(), "edit %d must be rejected" % i)
	assert_false(AudioMix.validate([], cues).is_empty(), "not an object")


func test_the_audio_profile_validator_checks_mix_and_the_engine_load_keys() -> void:
	_base["mix"]["slider_step_db"] = 0
	assert_false(AudioProfiles.validate(_base).is_empty())
	_base = _db.view("audio").duplicate(true)
	_base["engine"].erase("turn_load")
	assert_false(AudioProfiles.validate(_base).is_empty(), "the base needs turn_load")
	_base = _db.view("audio").duplicate(true)
	_base["engine"]["command_load"] = 1.5
	assert_false(AudioProfiles.validate(_base).is_empty())
	_base = _db.view("audio").duplicate(true)
	_base["engine"]["load_smooth_s"] = -1
	assert_false(AudioProfiles.validate(_base).is_empty())
	_base = _db.view("audio").duplicate(true)
	_base["mix"].erase("buses")
	assert_false(AudioProfiles.validate(_base).is_empty())
	_base = _db.view("audio").duplicate(true)
	_base.erase("mix")
	assert_eq(AudioProfiles.validate(_base), PackedStringArray(), "mix is optional (no sliders then)")


func test_a_profile_can_overlay_the_engine_load_keys_but_only_validly() -> void:
	_base["profiles"] = {"p": {"engine": {"turn_load": 0.3}}}
	var r := AudioProfiles.resolve(_base, "p")
	assert_eq(r["warning"], "")
	assert_eq(r["config"]["engine"]["turn_load"], 0.3)
	_base["profiles"] = {"p": {"engine": {"turn_load": 2.0}}}
	assert_eq(AudioProfiles.resolve(_base, "p")["name"], "original")
	assert_false(AudioProfiles.validate(_base).is_empty())
	_base["profiles"] = {"p": {"mix": {"limiter_ceiling_db": -6}}}
	assert_eq(AudioProfiles.resolve(_base, "p")["name"], "original", "mix cannot be overlaid")


# --- the sound sets' new defaults and files ------------------------------------------------------------------------------------------

func test_ai_profiles_have_the_rebalanced_levels() -> void:
	for name in ["ai", "ai_alt"]:
		var result := AudioProfiles.resolve(_base, name)
		assert_eq(result["warning"], "")
		var cfg: Dictionary = result["config"]
		for cue in ["fire_37", "fire_50", "fire_75", "fire_88", "fire_128"]:
			assert_eq(float(cfg["cues"][cue]["volume_db"]), 5.0, "%s %s" % [name, cue])
	var original: Dictionary = AudioProfiles.resolve(_base, "original")["config"]
	assert_eq(float(original["cues"]["fire_75"]["volume_db"]), -4.0, "the original set is untouched")
	assert_eq(float(original["engine"]["idle_db"]), -8.0)


func test_ai_engine_levels_and_the_ai_alt_pair() -> void:
	var ai: Dictionary = AudioProfiles.resolve(_base, "ai")
	assert_eq(ai["name"], "ai")
	assert_eq(float(ai["config"]["engine"]["idle_db"]), -14.0)
	assert_eq(float(ai["config"]["engine"]["drive_db"]), -15.0)
	assert_eq(ai["config"]["engine"]["idle_file"], "res://assets/audio/ai/engine/idle_loop.ogg")
	assert_eq(ai["config"]["engine"]["drive_file"], "res://assets/audio/ai/engine/drive_loop.ogg")
	var alt: Dictionary = AudioProfiles.resolve(_base, "ai_alt")
	assert_eq(alt["name"], "ai_alt")
	assert_eq(float(alt["config"]["engine"]["idle_db"]), -14.0)
	assert_eq(float(alt["config"]["engine"]["drive_db"]), -16.0)
	assert_eq(alt["config"]["engine"]["idle_file"], "res://assets/audio/ai/engine/idle_loop.ogg", "ai_alt: the AI idle (MOSS 6100)")
	assert_eq(alt["config"]["engine"]["drive_file"], "res://assets/audio/ai/engine/drive_loop_alt.ogg", "and the alt drive (SA3M 6702)")
	assert_false(FileAccess.file_exists("res://assets/audio/ai/engine/idle_loop_alt.ogg"), "the 6301 idle is dropped")


func test_every_file_of_every_profile_exists() -> void:
	for name in AudioProfiles.names(_base):
		var cfg: Dictionary = AudioProfiles.resolve(_base, name)["config"]
		assert_eq(AudioProfiles.resolve(_base, name)["name"], name, "%s resolves (whole bank, no fallback)" % name)
		var paths: Array = [cfg["engine"]["idle_file"], cfg["engine"]["drive_file"]]
		for cue: String in cfg["cues"]:
			paths.append_array(cfg["cues"][cue]["files"])
		for path: String in paths:
			assert_true(ResourceLoader.exists(path), "%s: %s" % [name, path])


# --- the Settings sliders ------------------------------------------------------------------------------------------------------------

func _menu(audio: Dictionary = _base) -> PauseMenu:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	db._view["audio"] = audio
	var layer := CanvasLayer.new()
	add_child_autofree(layer)
	var menu := PauseMenu.new()
	layer.add_child(menu)
	menu.setup(db.view("hud")["menu"], db, SandboxSettings.defaults(db))
	return menu


func test_settings_page_has_a_slider_row_per_bus_with_data_range() -> void:
	var menu := _menu()
	assert_eq(menu.audio_level_ids(), ["master", "guns", "engines", "effects", "voice"] as Array[String])
	var slider: HSlider = menu._level_sliders["guns"]
	assert_eq(slider.min_value, -24.0)
	assert_eq(slider.max_value, 18.0)
	assert_eq(slider.step, 1.0)
	assert_eq((menu._level_labels["guns"] as Label).text, "Guns  0 dB")
	assert_eq((menu._level_labels["effects"] as Label).text, "Impacts & explosions  0 dB")
	for id: String in menu._level_sliders:
		assert_eq(menu._level_sliders[id].get_parent().get_parent(), menu._settings_page, "%s is on the Settings page, one row each" % id)


func test_the_sound_section_is_built_without_profiles_when_mix_exists() -> void:
	_base.erase("profiles")
	var menu := _menu()
	assert_eq(menu.audio_profile_ids(), [] as Array[String])
	assert_eq(menu.audio_level_ids().size(), 5)
	_base.erase("mix")
	var bare := _menu()
	assert_eq(bare.audio_level_ids(), [] as Array[String], "no mix data: no sliders")


func test_a_slider_change_is_live_updates_the_label_and_previews_on_a_keyboard_step() -> void:
	var menu := _menu()
	watch_signals(menu)
	var slider: HSlider = menu._level_sliders["guns"]
	slider.value = 6.0
	assert_signal_emitted_with_parameters(menu, "audio_level_changed", ["guns", 6.0])
	assert_eq((menu._level_labels["guns"] as Label).text, "Guns  +6 dB")
	assert_signal_emitted_with_parameters(menu, "audio_level_preview_requested", ["guns"])
	slider.value = -3.0
	assert_eq((menu._level_labels["guns"] as Label).text, "Guns  -3 dB")


func test_a_drag_previews_only_on_release() -> void:
	var menu := _menu()
	watch_signals(menu)
	var slider: HSlider = menu._level_sliders["engines"]
	slider.drag_started.emit()
	slider.value = 4.0
	slider.value = 5.0
	assert_signal_emit_count(menu, "audio_level_changed", 2)
	assert_signal_not_emitted(menu, "audio_level_preview_requested", "no preview while the mouse holds the slider")
	slider.drag_ended.emit(true)
	assert_signal_emit_count(menu, "audio_level_preview_requested", 1)
	assert_signal_emitted_with_parameters(menu, "audio_level_preview_requested", ["engines"])


func test_reset_levels_restores_every_default_and_syncing_does_not_emit() -> void:
	var menu := _menu()
	menu.sync_audio_levels({"master": 2.0, "guns": 6.0, "engines": -9.0, "effects": 3.0})
	assert_eq((menu._level_sliders["engines"] as HSlider).value, -9.0)
	assert_eq((menu._level_labels["engines"] as Label).text, "Engines  -9 dB")
	watch_signals(menu)
	menu.sync_audio_levels({"guns": 1.0})
	assert_signal_not_emitted(menu, "audio_level_changed", "a sync is silent")
	assert_eq((menu._level_sliders["effects"] as HSlider).value, 3.0, "an id missing from the dict keeps its slider")
	var reset: Button = null
	for b in menu._settings_page.find_children("*", "Button", true, false):
		if (b as Button).text == "Reset levels":
			reset = b
	assert_not_null(reset)
	reset.pressed.emit()
	for id: String in menu._level_sliders:
		assert_eq((menu._level_sliders[id] as HSlider).value, 0.0, id)
	assert_signal_emit_count(menu, "audio_level_changed", 5, "every bus reports its default (the duel saves each)")
	assert_signal_not_emitted(menu, "audio_level_preview_requested", "a reset is silent")


func test_the_settings_page_still_fits_at_1080p() -> void:
	var menu := _menu()
	menu.sync(0, 0, false, 1, "still")
	menu.visible = true
	menu.open_settings()
	await get_tree().process_frame
	await get_tree().process_frame
	var vp := menu.get_viewport_rect().size
	var band := vp.y - float(HudFrame.layout()["pause"]["safe_px"]) - float(HudFrame.layout()["pause"]["safe_bottom_px"])
	var need := menu._settings_page.get_combined_minimum_size().y
	gut.p("settings page needs %d px of a %d px band (viewport %s)" % [need, band, vp])
	assert_lte(menu.size.y, vp.y - 2.0 * float(HudFrame.layout()["pause"]["safe_px"]) + 2.0, "inside the safe frame (the rest scrolls)")
	assert_gt(menu._level_sliders["guns"].size.x, 60.0, "the slider has a usable width")


# --- DuelAudio on the buses ------------------------------------------------------------------------------------------------------------

func _duel() -> Node:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	duel.user_settings_path = SETTINGS_PATH
	add_child(duel)
	await get_tree().process_frame
	return duel


func _all_players(n: Node, out: Array) -> void:
	if n is AudioStreamPlayer3D or n is AudioStreamPlayer:
		out.append(n)
	for c in n.get_children():
		_all_players(c, out)


func test_duel_audio_routes_its_players_to_the_mix_buses_and_applies_saved_levels() -> void:
	UserSettings.write_float("audio", "guns_db", 7.0, SETTINGS_PATH)
	UserSettings.write_float("audio", "engines_db", -50.0, SETTINGS_PATH)
	var duel: Node = await _duel()
	duel._parse_args(PackedStringArray(["--autostart"]))
	duel._select_audio_profile()
	duel._on_start_requested("pz4h", "m4_75", "headon", "still")
	var engines := [] as Array
	for id: int in duel._audio._engines:
		engines.append(duel._audio._engines[id]["idle"])
		engines.append(duel._audio._engines[id]["drive"])
	assert_gt(engines.size(), 0)
	for p: AudioStreamPlayer3D in engines:
		assert_eq(p.bus, &"Engines")
	duel._audio._play("fire_75", Vector2.ZERO)
	duel._audio._play("pen", Vector2.ZERO)
	duel._audio._play_flat("hit_taken_pen")
	var players := [] as Array
	_all_players(duel._audio, players)
	var seen := {}
	for p in players:
		seen[String(p.bus)] = true
	assert_true(seen.has("Guns") and seen.has("Effects") and seen.has("Engines"), "buses used: %s" % str(seen.keys()))
	assert_almost_eq(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Guns")), 7.0, 1e-4, "the saved level is applied at the duel start")
	assert_almost_eq(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Engines")), -24.0, 1e-4, "clamped to the range")
	# a slider change applies live and is saved; a sound-set switch keeps it
	duel._on_audio_level_changed("effects", -6.0)
	assert_almost_eq(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Effects")), -6.0, 1e-4)
	assert_eq(UserSettings.read_float("audio", "effects_db", 0.0, SETTINGS_PATH), -6.0)
	duel._on_audio_profile_changed("ai")
	assert_almost_eq(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Effects")), -6.0, 1e-4, "kept after the audio is rebuilt")
	duel._audio.preview("effects")   # must not crash; plays flat even while paused
	duel._audio.preview("engines")
	duel._audio.preview("guns")
	AudioMix.apply_levels(duel._cfg["audio"]["mix"], AudioMix.default_levels(duel._cfg["audio"]["mix"]))

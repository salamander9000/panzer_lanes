extends GutTest
## CrewVoiceBanks: which voice sets are offered (with and without a local-only dir, temp-dir fixtures with a tiny tone clip of our own),
## the local dir override, the set / language / take choice, loading clips from absolute paths (Ogg and WAV, by content), and the
## `view/crew_voice.json` validation.

const Util := preload("res://tests/unit/crew_voice_util.gd")
const ROOT := "user://crew_voice_test_banks"

var _cfg: Dictionary
var _res: String
var _local: String


func before_each() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	_cfg = db.view("crew_voice").duplicate(true)
	Util.wipe(ROOT)
	_res = ROOT.path_join("res")
	_local = ROOT.path_join("local")
	DirAccess.make_dir_recursive_absolute(_res)
	DirAccess.make_dir_recursive_absolute(_local)


func after_each() -> void:
	Util.wipe(ROOT)
	OS.unset_environment(CrewVoiceBanks.ENV_LOCAL_DIR)


func _ids(sets: Array[Dictionary]) -> Array[String]:
	return CrewVoiceBanks.set_ids(sets)


# --- discovery -----------------------------------------------------------------------------------------------------------------------

func test_with_no_banks_anywhere_only_off_is_offered() -> void:
	var sets := CrewVoiceBanks.discover(_cfg, _local + "/missing", _res + "/missing")
	assert_eq(_ids(sets), ["off"] as Array[String], "no local dir, no res dir: the game still runs, only Off")


func test_a_local_set_is_listed_only_when_its_bank_is_there() -> void:
	Util.make_bank(_local, "ref_wt_en", "en", {"spotted": 2, "kill": 1})
	var sets := CrewVoiceBanks.discover(_cfg, _local, _res)
	assert_eq(_ids(sets), ["off", "ref_wt"] as Array[String])
	var wt := CrewVoiceBanks.set_by_id(sets, "ref_wt")
	assert_eq(wt["languages"], ["en"])
	assert_eq(wt["banks"].size(), 1)
	assert_eq(wt["banks"][0]["clip_count"], 3)
	assert_eq((wt["banks"][0]["callouts"]["spotted"] as Array).size(), 2)
	assert_true(String(wt["banks"][0]["callouts"]["spotted"][0]).begins_with(_local), "absolute paths under the local dir")


func test_order_follows_the_data_and_both_languages_of_a_set_are_kept() -> void:
	Util.make_bank(_local, "ref_wt_en", "en", {"spotted": 1})
	Util.make_bank(_local, "ref_wt_de", "de", {"spotted": 1})
	Util.make_bank(_local, "ref_ro2", "de", {"spotted": 1})
	Util.make_bank(_res, "ours_ic_en", "en", {"spotted": 1})
	var sets := CrewVoiceBanks.discover(_cfg, _local, _res)
	assert_eq(_ids(sets), ["off", "ours_ic", "ref_ro2", "ref_wt"] as Array[String], "the order of voice_sets, unavailable ones dropped")
	assert_eq(CrewVoiceBanks.set_by_id(sets, "ref_wt")["languages"], ["de", "en"], "bank order of the data")


func test_an_unreadable_manifest_or_a_bank_without_clips_is_not_there() -> void:
	Util.make_bank(_local, "ref_wt_en", "en", {"spotted": 1}, ["spotted"])   # the manifest names a clip that is not on disk
	assert_eq(_ids(CrewVoiceBanks.discover(_cfg, _local, _res)), ["off"] as Array[String], "no existing clip: no set")
	DirAccess.make_dir_recursive_absolute(_local.path_join("ref_wt_de"))   # a folder without manifest
	DirAccess.make_dir_recursive_absolute(_local.path_join("ref_ro2"))
	var bad := FileAccess.open(_local.path_join("ref_ro2").path_join("manifest.json"), FileAccess.WRITE)
	bad.store_string("{ not json")
	bad.close()
	assert_eq(_ids(CrewVoiceBanks.discover(_cfg, _local, _res)), ["off"] as Array[String])


func test_a_manifest_with_missing_files_keeps_the_existing_ones_only() -> void:
	Util.make_bank(_local, "ref_wt_en", "en", {"spotted": 2, "kill": 1}, ["kill"])
	var bank := CrewVoiceBanks.read_bank(_local, "ref_wt_en")
	assert_eq(bank["clip_count"], 2)
	assert_false((bank["callouts"] as Dictionary).has("kill"), "a callout without any existing clip is dropped")


func test_manifest_paths_must_be_flat_and_callouts_known() -> void:
	var dir := Util.make_bank(_local, "ref_wt_en", "en", {"spotted": 1})
	var m := FileAccess.open(dir.path_join("manifest.json"), FileAccess.WRITE)
	m.store_string(JSON.stringify({"language": "en", "callouts": {"spotted": ["../ref_wt_en/spotted_01.ogg", "spotted_01.ogg"], "dance": ["spotted_01.ogg"]}}))
	m.close()
	var bank := CrewVoiceBanks.read_bank(_local, "ref_wt_en")
	assert_eq((bank["callouts"] as Dictionary).keys(), ["spotted"], "an unknown callout is ignored")
	assert_eq((bank["callouts"]["spotted"] as Array).size(), 1, "a path with .. is ignored")
	assert_eq(CrewVoiceBanks.read_bank(_local, "../local"), {}, "a bank id cannot climb out")
	assert_eq(CrewVoiceBanks.read_bank("", "ref_wt_en"), {})


func test_the_local_dir_comes_from_the_environment_else_the_data() -> void:
	OS.unset_environment(CrewVoiceBanks.ENV_LOCAL_DIR)
	assert_eq(CrewVoiceBanks.local_dir(_cfg), String(_cfg["local_dir_default"]))
	OS.set_environment(CrewVoiceBanks.ENV_LOCAL_DIR, _local)
	assert_eq(CrewVoiceBanks.local_dir(_cfg), _local)
	Util.make_bank(_local, "ref_wt_de", "de", {"kill": 1})
	assert_eq(_ids(CrewVoiceBanks.discover(_cfg, "", _res)), ["off", "ref_wt"] as Array[String], "no override argument: the environment is used")


# --- the choices --------------------------------------------------------------------------------------------------------------------

func test_resolve_set_prefers_the_request_then_the_default_then_off() -> void:
	Util.make_bank(_res, "ours_ic_en", "en", {"spotted": 1})
	var sets := CrewVoiceBanks.discover(_cfg, _local, _res)
	assert_eq(CrewVoiceBanks.resolve_set(sets, "off", "ours_ic"), "off")
	assert_eq(CrewVoiceBanks.resolve_set(sets, "ours_ic", "ours_ic"), "ours_ic")
	assert_eq(CrewVoiceBanks.resolve_set(sets, "ref_wt", "ours_ic"), "ours_ic", "saved set not on this machine: the default")
	assert_eq(CrewVoiceBanks.resolve_set(sets, "", "ours_ic"), "ours_ic")
	assert_eq(CrewVoiceBanks.resolve_set(sets, "nonsense", "ours_ic"), "ours_ic")
	var none := CrewVoiceBanks.discover(_cfg, _local + "/x", _res + "/x")
	assert_eq(CrewVoiceBanks.resolve_set(none, "ref_wt", "ours_ic"), "off", "neither there: off")


func test_language_follows_the_nation_and_falls_back_to_any_the_set_has() -> void:
	var by_nation: Dictionary = _cfg["language_by_nation"]
	var de_en := {"languages": ["de", "en"]}
	assert_eq(CrewVoiceBanks.choose_language(de_en, "germany", by_nation), "de")
	assert_eq(CrewVoiceBanks.choose_language(de_en, "usa", by_nation), "en")
	assert_eq(CrewVoiceBanks.choose_language(de_en, "uk", by_nation), "en")
	assert_eq(CrewVoiceBanks.choose_language(de_en, "ussr", by_nation), "en", "Russian wanted, not there: the next preference")
	var de_ru := {"languages": ["de", "ru"]}
	assert_eq(CrewVoiceBanks.choose_language(de_ru, "ussr", by_nation), "ru")
	assert_eq(CrewVoiceBanks.choose_language(de_ru, "usa", by_nation), "de", "English wanted, not there: any language the set has")
	assert_eq(CrewVoiceBanks.choose_language({"languages": ["en"]}, "germany", by_nation), "en", "a German tank on an English-only set")
	assert_eq(CrewVoiceBanks.choose_language({"languages": []}, "germany", by_nation), "", "off has no language")
	assert_eq(CrewVoiceBanks.choose_language(de_en, "mars", by_nation), "de", "an unknown nation: the first language")


func test_bank_for_language() -> void:
	Util.make_bank(_local, "ref_wt_en", "en", {"spotted": 1})
	Util.make_bank(_local, "ref_wt_de", "de", {"spotted": 1})
	var wt := CrewVoiceBanks.set_by_id(CrewVoiceBanks.discover(_cfg, _local, _res), "ref_wt")
	assert_eq(CrewVoiceBanks.bank_for_language(wt, "en")["bank_id"], "ref_wt_en")
	assert_eq(CrewVoiceBanks.bank_for_language(wt, "ru"), {})


func test_take_choice_never_repeats_the_last_and_is_seeded() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	assert_eq(CrewVoiceBanks.choose_take(0, -1, rng), -1)
	assert_eq(CrewVoiceBanks.choose_take(1, 0, rng), 0, "one clip: it repeats, nothing else to play")
	var seen := {}
	var last := 1
	for i in 200:
		var t := CrewVoiceBanks.choose_take(3, last, rng)
		assert_ne(t, last, "never the take just played")
		assert_between(t, 0, 2)
		seen[t] = true
		last = t
	assert_eq(seen.size(), 3, "all takes get used")
	var a := RandomNumberGenerator.new()
	var b := RandomNumberGenerator.new()
	a.seed = 99
	b.seed = 99
	for i in 20:
		assert_eq(CrewVoiceBanks.choose_take(4, i % 4, a), CrewVoiceBanks.choose_take(4, i % 4, b), "same seed, same takes")


# --- loading clips ---------------------------------------------------------------------------------------------------------------------

func test_a_clip_loads_from_an_absolute_path_by_its_content() -> void:
	var dir := Util.make_bank(_local, "ref_wt_en", "en", {"spotted": 1})
	var path := ProjectSettings.globalize_path(dir.path_join("spotted_01.ogg"))   # a real absolute path, like the local reference banks
	assert_true(path.is_absolute_path() and not path.begins_with("user://"))
	var stream := CrewVoiceBanks.load_stream(path)
	assert_true(stream is AudioStreamOggVorbis, "Ogg Vorbis from disk, not through res:// import")
	assert_between(stream.get_length(), 0.1, 0.3)
	var odd := FileAccess.open(dir.path_join("renamed.dat"), FileAccess.WRITE)   # the extension does not matter
	odd.store_buffer(Util.tone())
	odd.close()
	assert_true(CrewVoiceBanks.load_stream(dir.path_join("renamed.dat")) is AudioStreamOggVorbis)


func test_a_wav_loads_from_bytes() -> void:
	var path := ROOT.path_join("a.wav")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(Util.wav16(11025, 22050))
	f.close()
	var stream := CrewVoiceBanks.load_stream(path)
	assert_true(stream is AudioStreamWAV)
	assert_almost_eq(stream.get_length(), 0.5, 0.01)
	assert_eq((stream as AudioStreamWAV).mix_rate, 22050)


func test_bad_files_give_no_stream() -> void:
	assert_null(CrewVoiceBanks.load_stream(ROOT + "/nothing.ogg"), "missing")
	var path := ROOT.path_join("junk.ogg")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("this is not audio at all, just text")
	f.close()
	assert_null(CrewVoiceBanks.load_stream(path), "not audio (whatever the extension says)")
	assert_null(CrewVoiceBanks.stream_from_bytes(PackedByteArray()), "empty")


# --- data validation -----------------------------------------------------------------------------------------------------------------

func _mix() -> Dictionary:
	var db := DataDB.new()
	db.load_dir("res://data")
	return (db.view("audio") as Dictionary).get("mix", {})


func test_the_shipped_crew_voice_data_is_valid() -> void:
	assert_eq(CrewVoiceBanks.validate(_cfg, _mix()), PackedStringArray())


func test_the_shipped_sets_are_the_ones_of_the_brief() -> void:
	assert_eq(_cfg["default_set"], "ours_ic")
	var ids: Array[String] = []
	for s: Dictionary in _cfg["voice_sets"]:
		ids.append(String(s["id"]))
	assert_eq(ids, ["off", "ours_ic", "ours_radio", "ref_ro2", "ref_wt"] as Array[String])
	assert_eq(_cfg["language_by_nation"]["ussr"], ["ru", "en"])
	assert_eq(int(_cfg["cap"]["max_concurrent"]), 1)
	assert_eq(CrewVoiceBanks.CALLOUT_IDS.size(), (_cfg["callouts"] as Dictionary).size())


func test_validation_rejects_broken_data() -> void:
	var breakers: Array[Callable] = [
		func(c: Dictionary) -> void: c["callouts"].erase("kill"),
		func(c: Dictionary) -> void: c["callouts"]["dance"] = {"cooldown_s": 1, "priority": 1, "chance": 1},
		func(c: Dictionary) -> void: c["callouts"]["kill"]["chance"] = 1.5,
		func(c: Dictionary) -> void: c["callouts"]["kill"]["cooldown_s"] = -1,
		func(c: Dictionary) -> void: c["callouts"]["kill"].erase("priority"),
		func(c: Dictionary) -> void: c["cap"]["max_concurrent"] = 0,
		func(c: Dictionary) -> void: c["cap"]["min_gap_s"] = -0.5,
		func(c: Dictionary) -> void: c["cap"]["interrupt_min_priority_delta"] = 0,
		func(c: Dictionary) -> void: c["default_set"] = "nope",
		func(c: Dictionary) -> void: c["bus"] = "master",
		func(c: Dictionary) -> void: c["bus"] = "ghost",
		func(c: Dictionary) -> void: c["voice_sets"].remove_at(0),
		func(c: Dictionary) -> void: c["voice_sets"][1]["id"] = "off",
		func(c: Dictionary) -> void: c["voice_sets"][1]["where"] = "cloud",
		func(c: Dictionary) -> void: c["voice_sets"][3]["banks"] = ["ours_ic_de"],   # a local set with a repo bank id
		func(c: Dictionary) -> void: c["voice_sets"][1]["banks"] = ["ref_wt_en"],   # a repo set with a reference bank id
		func(c: Dictionary) -> void: c["voice_sets"][2]["banks"] = ["ours_ic_de"],   # a bank in two sets
		func(c: Dictionary) -> void: c["voice_sets"][0]["banks"] = ["ours_ic_de"],
		func(c: Dictionary) -> void: c["voice_sets"][1]["volume_db"] = "loud",
		func(c: Dictionary) -> void: c["language_by_nation"]["mars"] = ["en"],
		func(c: Dictionary) -> void: c["language_by_nation"]["usa"] = [],
		func(c: Dictionary) -> void: c["language_by_nation"]["usa"] = ["English"],
		func(c: Dictionary) -> void: c["res_dir"] = "res://elsewhere",
		func(c: Dictionary) -> void: c["local_dir_default"] = "res://assets/audio/voice",
		func(c: Dictionary) -> void: c["hit_results"]["taken"]["pen"] = "dance",
		func(c: Dictionary) -> void: c["hit_results"]["dealt"]["crit"] = "kill",
		func(c: Dictionary) -> void: c["miss_reasons"] = ["moon"],
		func(c: Dictionary) -> void: c["hp_thresholds"][0]["below_frac"] = 1.5,
		func(c: Dictionary) -> void: c["hp_thresholds"][0]["callout"] = "dance",
		func(c: Dictionary) -> void: c["drive"]["reverse_throttle"] = 0.5,
		func(c: Dictionary) -> void: c["drive"].erase("halt_min_speed_mps"),
	]
	var mix := _mix()
	for i in breakers.size():
		var broken: Dictionary = _cfg.duplicate(true)
		breakers[i].call(broken)
		assert_false(CrewVoiceBanks.validate(broken, mix).is_empty(), "breaker %d is rejected" % i)


func test_the_voice_bus_is_a_slider_bus_with_a_preview() -> void:
	var mix := _mix()
	var ids: Array[String] = []
	for b: Dictionary in mix["buses"]:
		ids.append(String(b["id"]))
	assert_true("voice" in ids, "the Voice bus has its Settings slider")
	assert_eq(AudioMix.bus_name(mix, "voice"), "Voice")
	assert_eq(AudioMix.preview_cue(mix, "voice"), AudioMix.PREVIEW_VOICE)
	assert_eq(AudioMix.validate(mix, []), PackedStringArray())
	assert_eq(AudioMix.cue_bus(mix, "fire_75"), "Guns", "voice lines do not change the routing of the cues")

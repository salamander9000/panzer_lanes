extends GutTest
## CrewVoice (the node), the Esc menu option, the saved choice and the duel wiring: lines are chosen per set / nation language, played flat on
## the Voice bus, capped, silent when off or dead; a machine without the local-only banks still works. Banks are temp-dir fixtures made of a
## tiny tone of our own, never real reference audio.

const Util := preload("res://tests/unit/crew_voice_util.gd")
const ROOT := "user://crew_voice_test_node"
const SETTINGS_PATH := "user://test_crew_voice_settings.cfg"
const ALL := {"spotted": 2, "target": 1, "fire": 2, "loaded": 2, "hit_dealt": 2, "miss": 1, "ricochet": 2, "hit_taken": 2,
	"engine_hit": 1, "on_fire": 1, "bailout": 1, "reloading": 1, "kill": 2, "move_out": 1, "halt": 1, "reverse": 1}

var _db: DataDB
var _cfg: Dictionary
var _res: String
var _local: String
var _sets: Array[Dictionary]


func before_each() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	_cfg = _db.view("crew_voice").duplicate(true)
	for id: String in _cfg["callouts"]:   # certain lines, so a test is about the rules, not the dice
		_cfg["callouts"][id]["chance"] = 1.0
	Util.wipe(ROOT)
	DirAccess.remove_absolute(SETTINGS_PATH)
	_res = ROOT.path_join("res")
	_local = ROOT.path_join("local")
	Util.make_bank(_res, "ours_ic_de", "de", ALL)
	Util.make_bank(_res, "ours_ic_en", "en", ALL)
	var no_kill := ALL.duplicate()
	no_kill.erase("kill")
	Util.make_bank(_local, "ref_wt_en", "en", no_kill)
	_cfg["res_dir"] = _res                                    # hermetic: whatever banks this machine has, the tests see only the fixtures
	OS.set_environment(CrewVoiceBanks.ENV_LOCAL_DIR, _local)
	_sets = CrewVoiceBanks.discover(_cfg)


func after_each() -> void:
	OS.unset_environment(CrewVoiceBanks.ENV_LOCAL_DIR)
	Util.wipe(ROOT)
	DirAccess.remove_absolute(SETTINGS_PATH)


func _match() -> Match:
	return Match.new(_db, MatchSeats.make_setup(_db, "lanes_01", 5, ["germany", "allies"]), 1, false)


## A crew voice for tank 0 of [param m] on [param set_id]; tick 100 so cooldowns have room.
func _voice(m: Match, set_id: String, mix: Dictionary = {}) -> CrewVoice:
	var v := CrewVoice.new()
	add_child_autofree(v)
	v.setup(m, _db, _cfg, _sets, set_id, mix, 0, 11)
	m.state.tick = 100
	return v


func _enemy(m: Match) -> int:
	for t in m.state.tanks:
		if t.team != m.state.tanks[0].team:
			return t.id
	return -1


func _ev(type: StringName, data: Dictionary) -> SimEvent:
	return SimEvent.new(1, type, data)


func _step(v: CrewVoice, m: Match, events: Array[SimEvent], seen: Array[int] = [] as Array[int], ticks: int = 60) -> void:
	m.state.tick += ticks
	v.on_step(events, seen)


# --- the node -------------------------------------------------------------------------------------------------------------------------

func test_the_first_step_is_move_out_in_the_language_of_the_tank() -> void:
	var m := _match()
	assert_eq(_db.tank(m.state.tanks[0].tank_id)["nation"], "germany", "the test tank is German")
	var v := _voice(m, "ours_ic")
	watch_signals(v)
	_step(v, m, [] as Array[SimEvent])
	assert_eq(v.lines_played(), 1)
	assert_eq(v.history[0]["callout"], "move_out")
	assert_eq(v.history[0]["bank"], "ours_ic_de")
	assert_eq(v.history[0]["set"], "ours_ic")
	assert_true(String(v.history[0]["file"]).begins_with(_res.path_join("ours_ic_de")))
	assert_signal_emitted_with_parameters(v, "line_played", ["move_out", "ours_ic", "ours_ic_de", v.history[0]["file"]])


func test_the_nation_picks_the_bank_and_a_set_without_the_language_falls_back() -> void:
	var m := _match()
	m.state.tanks[0].tank_id = "m4_75"
	var v := _voice(m, "ours_ic")
	_step(v, m, [] as Array[SimEvent])
	assert_eq(v.history[0]["bank"], "ours_ic_en", "a US tank talks English")
	var m2 := _match()
	var v2 := _voice(m2, "ref_wt")   # English only here
	_step(v2, m2, [] as Array[SimEvent])
	assert_eq(v2.history[0]["bank"], "ref_wt_en", "a German tank on an English-only set: any language the set has")


func test_own_events_play_their_lines_and_others_do_not() -> void:
	var m := _match()
	var v := _voice(m, "ours_ic")
	_step(v, m, [] as Array[SimEvent])   # move_out out of the way
	_step(v, m, [_ev(&"shot_fired", {"tank": _enemy(m)})] as Array[SimEvent])
	assert_eq(v.lines_played(), 1, "an enemy's shot is not ours")
	_step(v, m, [_ev(&"shot_fired", {"tank": 0})] as Array[SimEvent])
	assert_eq(v.history.back()["callout"], "fire")
	var hits: Array[SimEvent] = [_ev(&"shell_hit", {"owner": 0, "target": _enemy(m), "result": "pen", "unit": -1})]
	_step(v, m, hits)
	assert_eq(v.history.back()["callout"], "hit_dealt")


func test_two_callouts_in_one_step_play_the_more_important_one() -> void:
	var m := _match()
	var v := _voice(m, "ours_ic")
	_step(v, m, [] as Array[SimEvent])
	var events: Array[SimEvent] = [_ev(&"shell_hit", {"owner": 0, "target": _enemy(m), "result": "pen", "unit": -1}),
		_ev(&"tank_destroyed", {"tank": _enemy(m), "by": 0, "point": [0.0, 0.0]})]
	_step(v, m, events)
	assert_eq(v.lines_played(), 2, "move_out and one line of this step")
	assert_eq(v.history.back()["callout"], "kill", "the kill, not the hit before it")
	assert_gt(v.logic().suppressed.get("busy", 0) + v.logic().suppressed.get("gap", 0), 0, "the hit was held back by the cap")


func test_a_new_enemy_in_sight_is_spotted() -> void:
	var m := _match()
	var v := _voice(m, "ours_ic")
	_step(v, m, [] as Array[SimEvent])
	_step(v, m, [] as Array[SimEvent], [] as Array[int])
	assert_eq(v.lines_played(), 1)
	_step(v, m, [] as Array[SimEvent], [_enemy(m)] as Array[int])
	assert_eq(v.history.back()["callout"], "spotted")


func test_a_callout_the_bank_has_no_clip_for_is_silent_and_not_in_cooldown() -> void:
	var m := _match()
	var v := _voice(m, "ref_wt")   # this bank has no `kill`
	_step(v, m, [] as Array[SimEvent])
	var kill: Array[SimEvent] = [_ev(&"tank_destroyed", {"tank": _enemy(m), "by": 0, "point": [0.0, 0.0]})]
	_step(v, m, kill)
	assert_eq(v.lines_played(), 1, "nothing said, and no other language filled in")
	assert_eq(v.logic().suppressed.size(), 0, "not even counted as a cap decision")


func test_off_is_silent_and_an_unknown_set_is_off() -> void:
	var m := _match()
	var v := _voice(m, "off")
	_step(v, m, [_ev(&"shot_fired", {"tank": 0})] as Array[SimEvent])
	assert_eq(v.lines_played(), 0)
	v.set_voice_set("ref_ro2")   # not on this machine
	assert_eq(v.voice_set(), "off")
	v.set_voice_set("ours_ic")
	assert_eq(v.voice_set(), "ours_ic")
	_step(v, m, [_ev(&"shot_fired", {"tank": 0})] as Array[SimEvent])
	assert_eq(v.lines_played(), 1, "live switch on")


func test_a_dead_own_tank_only_calls_the_bailout() -> void:
	var m := _match()
	var v := _voice(m, "ours_ic")
	_step(v, m, [] as Array[SimEvent])
	var own := m.state.tanks[0]
	own.alive = false
	own.hp = 0
	_step(v, m, [_ev(&"shell_hit", {"owner": _enemy(m), "target": 0, "result": "pen", "unit": -1}),
		_ev(&"tank_destroyed", {"tank": 0, "by": _enemy(m), "point": [0.0, 0.0]})] as Array[SimEvent])
	assert_eq(v.history.back()["callout"], "bailout", "the death line is heard")
	var n := v.lines_played()
	_step(v, m, [_ev(&"shell_hit", {"owner": _enemy(m), "target": 0, "result": "pen", "unit": -1})] as Array[SimEvent], [] as Array[int], 600)
	_step(v, m, [] as Array[SimEvent], [_enemy(m)] as Array[int], 600)
	assert_eq(v.lines_played(), n, "dead: nothing more")
	own.alive = true
	own.hp = own.max_hp
	_step(v, m, [] as Array[SimEvent], [] as Array[int], 600)
	assert_eq(v.history.back()["callout"], "move_out", "respawned")


func test_a_bailout_cuts_a_playing_line_and_a_line_ends_by_itself() -> void:
	var m := _match()
	var v := _voice(m, "ours_ic")
	_step(v, m, [] as Array[SimEvent])   # move_out (30) is playing
	assert_eq(v.logic().playing_callouts(), ["move_out"] as Array[String])
	var players := v.get_children().filter(func(n: Node) -> bool: return n is AudioStreamPlayer)
	assert_eq(players.size(), 1)
	assert_true((players[0] as AudioStreamPlayer).playing)
	var first: AudioStreamPlayer = players[0]
	_step(v, m, [_ev(&"tank_destroyed", {"tank": 0, "by": _enemy(m), "point": [0.0, 0.0]})] as Array[SimEvent], [] as Array[int], 1)
	assert_eq(v.logic().playing_callouts(), ["bailout"] as Array[String], "the 100 cut the 30")
	await get_tree().process_frame
	assert_false(is_instance_valid(first) and first.playing, "the cut line stopped")


func test_the_player_is_flat_on_the_voice_bus_with_the_set_volume() -> void:
	var mix: Dictionary = (_db.view("audio") as Dictionary)["mix"]
	AudioMix.setup_buses(mix)
	_sets[1]["volume_db"] = -4.0   # ours_ic
	var m := _match()
	var v := _voice(m, "ours_ic", mix)
	_step(v, m, [] as Array[SimEvent])
	var p: AudioStreamPlayer = v.get_children().filter(func(n: Node) -> bool: return n is AudioStreamPlayer)[0]
	assert_eq(p.get_class(), "AudioStreamPlayer", "flat, not positional")
	assert_eq(p.bus, &"Voice")
	assert_eq(p.volume_db, -4.0)
	assert_true(p.stream is AudioStreamOggVorbis, "loaded from the bank's file")


func test_takes_do_not_repeat_and_the_same_seed_gives_the_same_lines() -> void:
	var runs: Array = []
	for run in 2:
		var m := _match()
		var v := _voice(m, "ours_ic")
		_step(v, m, [] as Array[SimEvent])
		var files: Array = []
		for i in 6:
			_step(v, m, [_ev(&"shot_fired", {"tank": 0})] as Array[SimEvent], [] as Array[int], 600)
			files.append(v.history.back()["file"])
		runs.append(files)
		for i in range(1, files.size()):
			assert_ne(files[i], files[i - 1], "fire has two takes: never the same twice in a row")
	assert_eq(runs[0], runs[1], "view RNG with the same seed")


func test_the_preview_plays_a_line_of_the_set_and_off_has_none() -> void:
	var m := _match()
	var v := _voice(m, "ours_ic")
	assert_true(v.preview())
	v.set_voice_set("off")
	assert_false(v.preview())
	assert_eq(v.lines_played(), 0, "a preview is not a crew line (no cap, no cooldown)")


func test_switching_the_set_cuts_the_playing_line_and_restarts_the_cooldowns() -> void:
	var m := _match()
	var v := _voice(m, "ours_ic")
	_step(v, m, [] as Array[SimEvent])
	v.set_voice_set("ours_ic")
	assert_eq(v.logic().playing_callouts().size(), 0)
	_step(v, m, [_ev(&"shot_fired", {"tank": 0})] as Array[SimEvent], [] as Array[int], 1)
	assert_eq(v.history.back()["callout"], "fire", "no gap and no cooldown after a switch")


# --- the Esc menu, the saved choice, the duel ----------------------------------------------------------------------------------------

func _menu() -> PauseMenu:
	_db._view["crew_voice"] = _cfg
	var layer := CanvasLayer.new()
	add_child_autofree(layer)
	var menu := PauseMenu.new()
	layer.add_child(menu)
	menu.setup(_db.view("hud")["menu"], _db, SandboxSettings.defaults(_db))
	return menu


func test_the_menu_lists_the_sets_found_or_no_option_at_all() -> void:
	var menu := _menu()
	assert_eq(menu.crew_voice_ids(), ["off", "ours_ic", "ref_wt"] as Array[String], "the fixture banks")
	Util.wipe(ROOT)
	var empty := _menu()
	assert_eq(empty.crew_voice_ids(), [] as Array[String], "no voice set on this machine: no option at all")


func test_the_menu_option_emits_and_syncs() -> void:
	var menu := _menu()
	assert_eq(menu.crew_voice_ids(), ["off", "ours_ic", "ref_wt"] as Array[String])
	assert_eq(menu._crew_voice.get_item_text(2), "Crew voices: Reference: War Thunder (local only)")
	watch_signals(menu)
	menu._crew_voice.item_selected.emit(1)
	assert_signal_emitted_with_parameters(menu, "crew_voice_changed", ["ours_ic"])
	menu.sync_crew_voice("ref_wt")
	assert_eq(menu._crew_voice.selected, 2)
	menu.sync_crew_voice("gone")
	assert_eq(menu._crew_voice.selected, 0, "an unknown id shows Off")


func test_the_voice_slider_is_one_of_the_menu_sliders() -> void:
	var menu := _menu()
	assert_true("voice" in menu.audio_level_ids())


func test_saved_choice_roundtrip() -> void:
	assert_eq(UserSettings.read_string("audio", "crew_voice", "ours_ic", SETTINGS_PATH), "ours_ic", "no file: the default")
	assert_eq(UserSettings.write_string("audio", "crew_voice", "off", SETTINGS_PATH), OK)
	assert_eq(UserSettings.read_string("audio", "crew_voice", "ours_ic", SETTINGS_PATH), "off")
	UserSettings.write_string("audio", "profile", "ai", SETTINGS_PATH)
	assert_eq(UserSettings.read_string("audio", "crew_voice", "ours_ic", SETTINGS_PATH), "off", "independent of the sound set")
	assert_eq(UserSettings.read_string("audio", "profile", "original", SETTINGS_PATH), "ai")


func _duel() -> Node:
	var duel: Node = autofree(load("res://game/duel/duel.tscn").instantiate())
	duel.user_settings_path = SETTINGS_PATH
	add_child(duel)
	await get_tree().process_frame
	duel._db._view["crew_voice"] = _cfg
	return duel


func test_the_flag_wins_over_the_saved_set_and_is_not_saved() -> void:
	UserSettings.write_string("audio", "crew_voice", "ref_wt", SETTINGS_PATH)
	var duel: Node = await _duel()
	duel._parse_args(PackedStringArray())
	duel._select_crew_voice()
	assert_eq(duel._crew_voice_id, "ref_wt", "the saved choice")
	duel._parse_args(PackedStringArray(["--crew-voice=off"]))
	duel._select_crew_voice()
	assert_eq(duel._crew_voice_id, "off", "the flag wins for this run")
	assert_eq(UserSettings.read_string("audio", "crew_voice", "", SETTINGS_PATH), "ref_wt", "and is not saved")
	assert_eq(duel._cli_problems, PackedStringArray(), "never a fatal command line problem")


func test_a_saved_set_that_is_not_here_falls_back_to_the_default_and_then_off() -> void:
	UserSettings.write_string("audio", "crew_voice", "ref_ro2", SETTINGS_PATH)
	var duel: Node = await _duel()
	duel._parse_args(PackedStringArray())
	duel._select_crew_voice()
	assert_eq(duel._crew_voice_id, "ours_ic", "ref_ro2 is not on this machine: the default set")
	duel._parse_args(PackedStringArray(["--crew-voice=nonsense"]))
	duel._select_crew_voice()
	assert_eq(duel._crew_voice_id, "ours_ic")


func test_a_machine_without_any_bank_runs_with_off() -> void:
	var duel: Node = await _duel()
	duel._voice_sets = CrewVoiceBanks.discover(_cfg, _local + "/gone", _res + "/gone")
	assert_eq(CrewVoiceBanks.set_ids(duel._voice_sets), ["off"] as Array[String])
	duel._crew_voice_id = CrewVoiceBanks.resolve_set(duel._voice_sets, "ours_ic", "ours_ic")
	assert_eq(duel._crew_voice_id, "off")
	duel._on_start_requested("pz4h", "m4_75", "headon", "still")
	assert_eq(duel._crew_voice.voice_set(), "off")
	duel._step_once()
	assert_eq(duel._crew_voice.lines_played(), 0, "silent, no error")


func test_the_duel_makes_the_voice_node_feeds_it_and_the_menu_switches_it_live() -> void:
	var duel: Node = await _duel()
	duel._parse_args(PackedStringArray())
	duel._crew_voice_arg_given = true
	duel._crew_voice_arg = "ours_ic"
	duel._select_crew_voice()
	duel._on_start_requested("pz4h", "m4_75", "headon", "still")
	var v: CrewVoice = duel._crew_voice
	assert_not_null(v)
	assert_eq(v.voice_set(), "ours_ic")
	assert_eq(v.get_parent(), duel._world_root, "dies with the match")
	duel._step_once()
	assert_eq(v.history[0]["callout"], "move_out", "fed from the step")
	duel._on_crew_voice_changed("off")
	assert_eq(v.voice_set(), "off")
	assert_eq(UserSettings.read_string("audio", "crew_voice", "", SETTINGS_PATH), "off", "saved")
	duel._on_crew_voice_changed("ref_wt")
	assert_eq(v.voice_set(), "ref_wt")
	duel._restart()
	assert_not_same(duel._crew_voice, v, "a new match, a new crew")
	assert_eq(duel._crew_voice.voice_set(), "ref_wt", "the choice survives a restart")

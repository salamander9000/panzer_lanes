extends GutTest
## AudioMath: cue choice by calibre, engine crossfade and pitch.

var _engine: Dictionary = {"idle_db": -8.0, "drive_db": -8.0, "silent_db": -60.0, "drive_full_speed_frac": 0.35,
	"pitch_min": 0.85, "pitch_max": 1.5, "turn_load": 0.45, "command_load": 0.4, "load_smooth_s": 0.15}
const _DT: float = 1.0 / 30.0


func test_cue_for_caliber_picks_the_nearest_key() -> void:
	var m := {"75": "fire_75", "88": "fire_88"}
	assert_eq(AudioMath.cue_for_caliber(m, 75.0), "fire_75")
	assert_eq(AudioMath.cue_for_caliber(m, 88.0), "fire_88")
	assert_eq(AudioMath.cue_for_caliber(m, 50.0), "fire_75")
	assert_eq(AudioMath.cue_for_caliber(m, 120.0), "fire_88")
	assert_eq(AudioMath.cue_for_caliber(m, 81.0), "fire_75", "81 is nearer 75 (6) than 88 (7)")
	assert_eq(AudioMath.cue_for_caliber({}, 75.0), "")


func test_real_guns_map_to_the_right_cue() -> void:
	var db := DataDB.new()
	db.load_dir("res://data")
	var by: Dictionary = db.view("audio")["fire_by_caliber_mm"]
	assert_eq(AudioMath.cue_for_caliber(by, float(db.gun("kwk40_l48")["caliber_mm"])), "fire_75")
	assert_eq(AudioMath.cue_for_caliber(by, float(db.gun("m3_75")["caliber_mm"])), "fire_75")
	assert_eq(AudioMath.cue_for_caliber(by, float(db.gun("kwk36_l56")["caliber_mm"])), "fire_88")


const _OLD_MAP: Dictionary = {"75": "fire_75", "88": "fire_88"}   # before the small-gun cues (feedback-1204)


## The cue a gun of [param mm] must play: <= 20 mm automatic guns -> fire_20 (the 8 mm MG of a halftrack keeps fire_75 as before),
## 37-40 mm -> fire_37, 50-81 mm -> fire_75, 88 mm and up -> fire_88.
func _expected_cue(mm: float) -> String:
	if mm < 10.0:
		return "fire_75"
	if mm <= 20.0:
		return "fire_20"
	if mm <= 40.0:
		return "fire_37"
	if mm <= 77.0:
		return "fire_75"
	return "fire_88"


func test_every_gun_file_maps_by_calibre_class() -> void:
	var db := DataDB.new()
	db.load_dir("res://data")
	var by: Dictionary = db.view("audio")["fire_by_caliber_mm"]
	var seen := {}
	for id in db.gun_ids():
		var mm := float(db.gun(id)["caliber_mm"])
		var cue := AudioMath.cue_for_caliber(by, mm)
		assert_eq(cue, _expected_cue(mm), "gun %s (%s mm)" % [id, mm])
		seen[cue] = true
		if mm >= 50.0:
			assert_eq(cue, AudioMath.cue_for_caliber(_OLD_MAP, mm), "gun %s (%s mm) keeps today's cue" % [id, mm])
	assert_true(seen.has("fire_20") and seen.has("fire_37") and seen.has("fire_75") and seen.has("fire_88"), "all four classes occur: %s" % str(seen.keys()))


func test_named_small_guns() -> void:
	var db := DataDB.new()
	db.load_dir("res://data")
	var by: Dictionary = db.view("audio")["fire_by_caliber_mm"]
	for id: String in ["m2hb_twin", "kwk38_l55_20", "kwk38_l55_20_luchs"]:
		assert_eq(AudioMath.cue_for_caliber(by, float(db.gun(id)["caliber_mm"])), "fire_20", id)
	for id: String in ["kwk36_l45_37", "m6_37", "flak43_37", "qf2_40"]:
		assert_eq(AudioMath.cue_for_caliber(by, float(db.gun(id)["caliber_mm"])), "fire_37", id)
	for id: String in ["kwk39_l60", "qf6_57", "kwk40_l48", "m1a1_76", "qf17", "qf77_hv"]:
		assert_eq(AudioMath.cue_for_caliber(by, float(db.gun(id)["caliber_mm"])), "fire_75", id)
	for id: String in ["kwk36_l56", "m3_90", "qf95_how", "m4_105", "stuh43_150"]:
		assert_eq(AudioMath.cue_for_caliber(by, float(db.gun(id)["caliber_mm"])), "fire_88", id)


func test_every_wave_and_structure_weapon_maps_by_calibre_class() -> void:
	var db := DataDB.new()
	db.load_dir("res://data")
	var by: Dictionary = db.view("audio")["fire_by_caliber_mm"]
	var armed := 0
	for id in db.unit_ids():
		var w: Variant = db.unit(id).get("weapon")
		if not (w is Dictionary):
			continue
		armed += 1
		var mm := float(((w as Dictionary)["gun"] as Dictionary)["caliber_mm"])
		assert_eq(AudioMath.cue_for_caliber(by, mm), _expected_cue(mm), "unit %s (%s mm)" % [id, mm])
		if mm >= 50.0:
			assert_eq(AudioMath.cue_for_caliber(by, mm), AudioMath.cue_for_caliber(_OLD_MAP, mm), "unit %s keeps today's cue" % id)
	assert_gt(armed, 0)


func test_caliber_class_borders() -> void:
	var db := DataDB.new()
	db.load_dir("res://data")
	var by: Dictionary = db.view("audio")["fire_by_caliber_mm"]
	assert_eq(AudioMath.cue_for_caliber(by, 12.7), "fire_20")
	assert_eq(AudioMath.cue_for_caliber(by, 28.5), "fire_20", "tie between the 20 and 37 keys: the lower key wins")
	assert_eq(AudioMath.cue_for_caliber(by, 28.6), "fire_37")
	assert_eq(AudioMath.cue_for_caliber(by, 43.5), "fire_37", "tie between 37 and 50: the lower key wins")
	assert_eq(AudioMath.cue_for_caliber(by, 43.6), "fire_75")
	assert_eq(AudioMath.cue_for_caliber(by, 81.5), "fire_75", "tie between 75 and 88 as before")
	assert_eq(AudioMath.cue_for_caliber(by, 81.6), "fire_88")


func test_small_gun_cues_have_files_and_a_cut_tail() -> void:
	var db := DataDB.new()
	db.load_dir("res://data")
	var cues: Dictionary = db.view("audio")["cues"]
	for cue: String in ["fire_20", "fire_37"]:
		var files: Array = cues[cue]["files"]
		assert_eq(files.size(), 1)
		assert_true(ResourceLoader.exists(files[0]), "%s: %s exists" % [cue, files[0]])
		var st := load(files[0]) as AudioStreamWAV
		assert_not_null(st)
		assert_lt(st.get_length(), 1.3, "%s: short tail so a magazine does not pile up voices" % cue)
		assert_gt(float(cues[cue]["volume_db"]), -20.0)
	assert_true(float(cues["fire_20"]["volume_db"]) <= -6.0, "fire_20 leaves headroom for 0.13 s magazine fire")
	assert_almost_eq(float(cues["fire_37"].get("pitch", 1.0)), 0.9, 1e-6)


func test_standing_engine_is_all_idle() -> void:
	var m := AudioMath.engine_mix(0.0, _engine)
	assert_almost_eq(float(m["idle_db"]), -8.0, 1e-4)
	assert_eq(m["drive_db"], -60.0, "drive silent")
	assert_eq(m["pitch"], 0.85)


func test_full_load_is_all_drive_at_top_pitch() -> void:
	var m := AudioMath.engine_mix(1.0, _engine)
	assert_eq(m["idle_db"], -60.0, "idle silent once past the crossfade")
	assert_almost_eq(float(m["drive_db"]), -8.0, 1e-4)
	assert_almost_eq(float(m["pitch"]), 1.5, 1e-6)


func test_crossfade_midpoint_is_equal_power() -> void:
	var m := AudioMath.engine_mix(0.175, _engine)   # half of 0.35
	assert_almost_eq(float(m["idle_db"]), float(m["drive_db"]), 1e-4, "equal at the midpoint")
	assert_almost_eq(float(m["idle_db"]), -8.0 - 3.01, 0.02, "-3 dB each")


func test_offset_and_floor() -> void:
	var m := AudioMath.engine_mix(0.0, _engine, -10.0)
	assert_almost_eq(float(m["idle_db"]), -18.0, 1e-4)
	assert_eq(AudioMath.engine_mix(0.0, _engine, -80.0)["idle_db"], -60.0, "never below the silent floor")
	assert_eq(AudioMath.engine_mix(5.0, _engine)["pitch"], 1.5, "a load above 1 is clamped")


## engine_load(speed, max_fwd, max_rev, heading, prev_heading, turn_rad_s, throttle, steer, tick_dt, engine)
func _load(speed: float, heading: float = 0.0, prev_heading: float = 0.0, throttle: float = 0.0, steer: float = 0.0) -> float:
	return AudioMath.engine_load(speed, 10.0, 5.0, heading, prev_heading, 1.0, throttle, steer, _DT, _engine)


func test_standing_still_is_idle_load_zero() -> void:
	assert_eq(_load(0.0), 0.0)
	assert_eq(AudioMath.engine_mix(_load(0.0), _engine)["drive_db"], -60.0)


func test_forward_speed_is_the_load() -> void:
	assert_almost_eq(_load(3.5), 0.35, 1e-6)
	assert_eq(_load(10.0), 1.0)


func test_reverse_uses_the_reverse_top_speed() -> void:
	assert_almost_eq(_load(-2.5), 0.5, 1e-6, "2.5 of max_rev 5, not of max_fwd 10")
	assert_almost_eq(_load(2.5), 0.25, 1e-6, "forward at the same speed is less")
	assert_eq(_load(-9.0), 1.0, "clamped")


func test_a_full_rate_pivot_gives_drive_not_idle() -> void:
	var load_frac := _load(0.0, 1.0 * _DT, 0.0)   # turn_rad_s 1.0: a full-rate turn on the spot
	assert_almost_eq(load_frac, 0.45, 1e-6, "turn_load")
	assert_gt(load_frac, float(_engine["drive_full_speed_frac"]), "past the crossfade: the drive loop is fully in")
	var m := AudioMath.engine_mix(load_frac, _engine)
	assert_gt(float(m["drive_db"]), float(m["idle_db"]), "drive above idle")
	assert_almost_eq(float(m["pitch"]), 0.85 + 0.65 * 0.45, 1e-5, "pitch about 1.14")
	assert_almost_eq(_load(0.0, -1.0 * _DT, 0.0), 0.45, 1e-6, "either direction")


func test_a_half_rate_pivot_is_half_the_turn_load_and_a_faster_yaw_clamps() -> void:
	assert_almost_eq(_load(0.0, 0.5 * _DT, 0.0), 0.225, 1e-6)
	assert_almost_eq(_load(0.0, 3.0 * _DT, 0.0), 0.45, 1e-6, "yaw above the tank's rate counts as full")


func test_yaw_wraps_across_pi() -> void:
	var step := 1.0 * _DT
	assert_almost_eq(_load(0.0, -PI + step * 0.5, PI - step * 0.5), 0.45, 1e-5, "a full-rate step across +-PI is not a 2 PI jump")
	assert_almost_eq(_load(0.0, PI - step * 0.5, -PI + step * 0.5), 0.45, 1e-5, "and the other way")
	assert_almost_eq(_load(0.0, PI, -PI), 0.0, 1e-5, "the same heading either side of the wrap")


func test_held_keys_rev_the_engine() -> void:
	assert_almost_eq(_load(0.0, 0.0, 0.0, 1.0, 0.0), 0.4, 1e-6, "full throttle against a wall")
	assert_almost_eq(_load(0.0, 0.0, 0.0, 0.0, -1.0), 0.4, 1e-6, "steer alone")
	assert_almost_eq(_load(0.0, 0.0, 0.0, 0.25, 0.5), 0.2, 1e-6, "the larger of throttle and steer")
	assert_almost_eq(_load(6.0, 0.0, 0.0, 1.0, 0.0), 0.6, 1e-6, "speed wins when it is the larger")


func test_smoothing_is_exponential_and_frame_rate_independent() -> void:
	assert_almost_eq(AudioMath.smooth_load(0.0, 1.0, 0.15, 0.15), 1.0 - exp(-1.0), 1e-6, "one time constant: 63 %")
	assert_eq(AudioMath.smooth_load(0.3, 0.3, 0.1, 0.15), 0.3, "at the target stays")
	assert_eq(AudioMath.smooth_load(0.2, 0.9, 0.1, 0.0), 0.9, "no time constant: jump")
	assert_eq(AudioMath.smooth_load(0.2, 0.9, 0.0, 0.15), 0.2, "no time passed: no step")
	var one := AudioMath.smooth_load(0.0, 1.0, 0.1, 0.15)
	var two := AudioMath.smooth_load(AudioMath.smooth_load(0.0, 1.0, 0.05, 0.15), 1.0, 0.05, 0.15)
	assert_almost_eq(one, two, 1e-6, "two half steps = one full step")
	assert_lt(AudioMath.smooth_load(1.0, 0.0, 0.016, 0.15), 1.0, "falling too")


func test_real_engine_data_has_the_load_keys() -> void:
	var db := DataDB.new()
	db.load_dir("res://data")
	var eng: Dictionary = db.view("audio")["engine"]
	assert_almost_eq(float(eng["turn_load"]), 0.45, 1e-6)
	assert_almost_eq(float(eng["command_load"]), 0.4, 1e-6)
	assert_almost_eq(float(eng["load_smooth_s"]), 0.15, 1e-6)
	assert_gt(float(eng["turn_load"]), float(eng["drive_full_speed_frac"]), "a full-rate pivot is past the crossfade")

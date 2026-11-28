extends GutTest
## AudioMath: cue choice by calibre, engine crossfade and pitch.

var _engine: Dictionary = {"idle_db": -8.0, "drive_db": -8.0, "silent_db": -60.0, "drive_full_speed_frac": 0.35,
	"pitch_min": 0.85, "pitch_max": 1.5}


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


func test_standing_engine_is_all_idle() -> void:
	var m := AudioMath.engine_mix(0.0, 10.0, _engine)
	assert_almost_eq(float(m["idle_db"]), -8.0, 1e-4)
	assert_eq(m["drive_db"], -60.0, "drive silent")
	assert_eq(m["pitch"], 0.85)


func test_full_speed_is_all_drive_at_top_pitch() -> void:
	var m := AudioMath.engine_mix(10.0, 10.0, _engine)
	assert_eq(m["idle_db"], -60.0, "idle silent once past the crossfade")
	assert_almost_eq(float(m["drive_db"]), -8.0, 1e-4)
	assert_almost_eq(float(m["pitch"]), 1.5, 1e-6)


func test_crossfade_midpoint_is_equal_power_and_reverse_counts() -> void:
	var m := AudioMath.engine_mix(1.75, 10.0, _engine)   # half of 0.35
	assert_almost_eq(float(m["idle_db"]), float(m["drive_db"]), 1e-4, "equal at the midpoint")
	assert_almost_eq(float(m["idle_db"]), -8.0 - 3.01, 0.02, "-3 dB each")
	var rev := AudioMath.engine_mix(-1.75, 10.0, _engine)
	assert_eq(rev["pitch"], m["pitch"], "reversing sounds like driving")


func test_offset_and_floor() -> void:
	var m := AudioMath.engine_mix(0.0, 10.0, _engine, -10.0)
	assert_almost_eq(float(m["idle_db"]), -18.0, 1e-4)
	assert_eq(AudioMath.engine_mix(0.0, 10.0, _engine, -80.0)["idle_db"], -60.0, "never below the silent floor")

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

extends GutTest
## PerfOverlay's pure numbers (task perf-60fps).


func test_average_fps() -> void:
	assert_almost_eq(PerfOverlay.average_fps(PackedFloat32Array([16.0, 16.0, 16.0, 16.0])), 62.5, 0.01)
	assert_eq(PerfOverlay.average_fps(PackedFloat32Array()), 0.0)


func test_one_percent_low_is_the_mean_of_the_slowest_slice() -> void:
	var f := PackedFloat32Array()
	for i in 99:
		f.append(10.0)
	f.append(100.0)
	assert_almost_eq(PerfOverlay.low_fps(f, 1.0), 10.0, 0.001, "1 % of 100 frames = the one 100 ms frame = 10 fps")
	assert_almost_eq(PerfOverlay.low_fps(f, 2.0), 1000.0 * 2.0 / 110.0, 0.001, "slowest 2 frames: 100 and 10 ms")


func test_low_fps_edges() -> void:
	assert_eq(PerfOverlay.low_fps(PackedFloat32Array(), 1.0), 0.0)
	assert_almost_eq(PerfOverlay.low_fps(PackedFloat32Array([20.0]), 1.0), 50.0, 0.001, "at least one frame")


func test_text() -> void:
	var f := PackedFloat32Array([16.6, 16.6, 33.2])
	assert_eq(PerfOverlay.text_for(f, 4.14, 1.0), "45 fps  1% low 30  sim 4.1 ms")
	assert_eq(PerfOverlay.text_for(PackedFloat32Array(), 0.0), "-- fps")



func _overlay() -> PerfOverlay:
	var o: PerfOverlay = autofree(PerfOverlay.new())
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	o.setup(db.view("perf")["overlay"])
	o.set_on(true)
	return o


func test_a_pause_is_not_recorded_as_a_frame() -> void:
	var o := _overlay()
	var t := 1_000_000
	for i in 10:
		o.note_frame_at(t, 1.0)
		t += 16_000
	assert_eq(o.frames_ms().size(), 9, "the first call only starts the clock")
	t += 30_000_000   # a 30 s pause
	o.note_frame_at(t, 1.0)
	assert_eq(o.frames_ms().size(), 9, "the frame after the pause is ignored")
	t += 16_000
	o.note_frame_at(t, 1.0)
	assert_eq(o.frames_ms().size(), 1, "the next frame counts again (the ones before the pause are older than the window)")
	assert_almost_eq(PerfOverlay.low_fps(o.frames_ms(), 1.0), 62.5, 0.01, "no 30 s frame in the 1 % low")


func test_frames_older_than_the_window_are_dropped() -> void:
	var o := _overlay()
	var t := 7_200_000_000   # two hours into the session: times are relative, no precision loss
	for i in 400:   # 400 frames of 20 ms = 8 s > window_s
		o.note_frame_at(t, 1.0)
		t += 20_000
	var window_s := float(o._cfg["window_s"])
	assert_almost_eq(float(o.frames_ms().size()) * 0.02, window_s, 0.05, "about window_s of frames kept")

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


extends GutTest
## CameraMath: ultrawide fov clamp, look-ahead, smoothing, ground ray, zoom.

const V_FOV := 40.0
const MAX_H := 67.0


func test_h_fov_round_trip() -> void:
	var h := CameraMath.h_fov_deg(40.0, 16.0 / 9.0)
	assert_between(h, 65.5, 66.5, "40 deg vertical at 16:9 is ~65.8 deg horizontal")
	assert_almost_eq(CameraMath.v_fov_deg(h, 16.0 / 9.0), 40.0, 1e-6)


func test_16_9_keeps_height() -> void:
	var r := CameraMath.fit(V_FOV, 16.0 / 9.0, MAX_H)
	assert_true(r["keep_height"])
	assert_eq(r["fov_deg"], V_FOV)


func test_ultrawide_holds_horizontal_view() -> void:
	var r := CameraMath.fit(V_FOV, 3440.0 / 1440.0, MAX_H)
	assert_false(r["keep_height"], "21:9 would show more than 67 deg: width is kept")
	assert_eq(r["fov_deg"], MAX_H)
	assert_lt(r["v_fov_deg"], V_FOV, "a little less vertically")
	assert_almost_eq(CameraMath.h_fov_deg(r["v_fov_deg"], 3440.0 / 1440.0), MAX_H, 1e-6)


func test_narrower_than_16_9_keeps_height() -> void:
	assert_true(CameraMath.fit(V_FOV, 4.0 / 3.0, MAX_H)["keep_height"])
	assert_true(CameraMath.fit(V_FOV, 1.0, MAX_H)["keep_height"])


func test_exactly_at_the_maximum_keeps_height() -> void:
	var aspect := 2.0
	var exact := CameraMath.h_fov_deg(V_FOV, aspect)
	assert_true(CameraMath.fit(V_FOV, aspect, exact)["keep_height"])
	assert_false(CameraMath.fit(V_FOV, aspect, exact - 0.01)["keep_height"])


func test_bad_aspect_counts_as_16_9() -> void:
	assert_true(CameraMath.fit(V_FOV, 0.0, MAX_H)["keep_height"])
	assert_true(CameraMath.fit(V_FOV, -3.0, MAX_H)["keep_height"])


func test_lookahead_fraction_and_clamp() -> void:
	assert_eq(CameraMath.lookahead(Vector2(10, 10), Vector2(30, 10), 0.25, 25.0), Vector2(5, 0))
	var far := CameraMath.lookahead(Vector2.ZERO, Vector2(400, 0), 0.25, 25.0)
	assert_almost_eq(far.length(), 25.0, 1e-5, "clamped to the max")
	assert_eq(CameraMath.lookahead(Vector2(3, 3), Vector2(3, 3), 0.25, 25.0), Vector2.ZERO, "cursor on the tank")


func test_smooth_damp_converges_without_overshoot() -> void:
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var target := Vector2(10, 0)
	var dt := 1.0 / 60.0
	for i in 240:
		var r := CameraMath.smooth_damp(pos, target, vel, 0.15, dt)
		pos = r[0]
		vel = r[1]
		assert_lte(pos.x, 10.0 + 1e-6, "no overshoot")
	assert_almost_eq(pos.x, 10.0, 1e-3, "arrived after 4 s")
	assert_almost_eq(vel.length(), 0.0, 1e-3)


func test_smooth_damp_is_roughly_smooth_time_long() -> void:
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	for i in 15:   # 0.25 s at 60 fps, smooth time 0.14
		var r := CameraMath.smooth_damp(pos, Vector2(1, 0), vel, 0.14, 1.0 / 60.0)
		pos = r[0]
		vel = r[1]
	assert_gt(pos.x, 0.8, "most of the way after ~2 smooth times")
	assert_lt(pos.x, 1.0)


func test_smooth_damp_zero_time_snaps() -> void:
	var r := CameraMath.smooth_damp(Vector2(1, 2), Vector2(5, 6), Vector2(3, 3), 0.0, 0.016)
	assert_eq(r[0], Vector2(5, 6))
	assert_eq(r[1], Vector2.ZERO)


func test_smooth_damp_frame_rate_independent_enough() -> void:
	var a := Vector2.ZERO
	var av := Vector2.ZERO
	for i in 30:
		var r := CameraMath.smooth_damp(a, Vector2(1, 0), av, 0.2, 1.0 / 60.0)
		a = r[0]
		av = r[1]
	var b := Vector2.ZERO
	var bv := Vector2.ZERO
	for i in 15:
		var r := CameraMath.smooth_damp(b, Vector2(1, 0), bv, 0.2, 1.0 / 30.0)
		b = r[0]
		bv = r[1]
	assert_almost_eq(a.x, b.x, 0.02, "same time, different frame rate: nearly the same")


func test_zoom_steps_clamp() -> void:
	assert_almost_eq(CameraMath.step_zoom(1.0, 1, 0.05, 0.8, 1.3), 1.05, 1e-9)
	assert_eq(CameraMath.step_zoom(1.28, 3, 0.05, 0.8, 1.3), 1.3)
	assert_eq(CameraMath.step_zoom(0.82, -5, 0.05, 0.8, 1.3), 0.8)


func test_ground_hit() -> void:
	var hit := CameraMath.ground_hit(Vector3(0, 10, 0), Vector3(0, -1, -1).normalized())
	assert_almost_eq(hit.x, 0.0, 1e-6)
	assert_almost_eq(hit.y, -10.0, 1e-6, "north is -z")
	assert_eq(CameraMath.ground_hit(Vector3(0, 10, 0), Vector3(0, 1, -1).normalized()), Vector2.INF, "points up")
	assert_eq(CameraMath.ground_hit(Vector3(0, 10, 0), Vector3(1, 0, 0)), Vector2.INF, "along the ground")


func test_follow_position_is_south_and_up() -> void:
	var p := CameraMath.follow_position(Vector3(5, 0, 5), 55.0, 40.0)
	assert_almost_eq(p.x, 5.0, 1e-5)
	assert_almost_eq(p.y, 40.0 * sin(deg_to_rad(55.0)), 1e-5)
	assert_almost_eq(p.z, 5.0 + 40.0 * cos(deg_to_rad(55.0)), 1e-5)
	# looking from there at the focus, the ground point under the view centre is the focus
	var dir := (Vector3(5, 0, 5) - p).normalized()
	var hit := CameraMath.ground_hit(p, dir)
	assert_almost_eq(hit.x, 5.0, 1e-6)
	assert_almost_eq(hit.y, 5.0, 1e-6)


func test_third_person_geometry() -> void:
	var aim := CameraMath.third_person_aim(Vector2(10, 10), PI / 2.0, 50.0)   # east
	assert_almost_eq(aim.x, 60.0, 1e-5)
	assert_almost_eq(aim.y, 10.0, 1e-5)
	var cam := CameraMath.third_person_position(Vector2(0, 0), 0.0, 8.0, 3.0)   # facing north: camera south
	assert_almost_eq(cam.x, 0.0, 1e-6)
	assert_almost_eq(cam.y, 3.0, 1e-6)
	assert_almost_eq(cam.z, 8.0, 1e-6)

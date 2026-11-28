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


func test_lookahead_comes_from_the_screen_offset() -> void:
	assert_eq(CameraMath.lookahead_offset(Vector2(0.5, -1.0), 14.0, 9.0), Vector2(7.0, -9.0), "x east, up = north")
	assert_eq(CameraMath.lookahead_offset(Vector2.ZERO, 14.0, 9.0), Vector2.ZERO, "cursor at the centre")
	assert_eq(CameraMath.lookahead_offset(Vector2(3.0, -5.0), 14.0, 9.0), Vector2(14.0, -9.0), "beyond the screen is clamped")


func _inside(tank: Vector2, offset: Vector2, dist: float, aspect: float) -> Vector2:
	return CameraMath.ground_ndc(tank, 1.0, tank + offset, 1.0, 55.0, dist, 40.0, 67.0, aspect)


func test_ground_ndc_centre_and_direction() -> void:
	assert_eq(_inside(Vector2(5, 5), Vector2.ZERO, 44.0, 16.0 / 9.0), Vector2.ZERO, "the focus is the screen centre")
	var n := _inside(Vector2(0, 0), Vector2(0, -10), 44.0, 16.0 / 9.0)   # camera looks 10 m north of the tank
	assert_gt(n.y, 0.0, "the tank is below the centre (south of the view centre)")
	assert_almost_eq(n.x, 0.0, 1e-9)
	var e := _inside(Vector2(0, 0), Vector2(10, 0), 44.0, 16.0 / 9.0)
	assert_lt(e.x, 0.0, "camera looks east: the tank is left of the centre")


func test_limit_offset_keeps_the_tank_on_screen_for_any_cursor() -> void:
	var margin := 0.12
	for aspect in [16.0 / 9.0, 3440.0 / 1440.0, 4.0 / 3.0]:
		for dist in [44.0 / 1.3, 44.0, 44.0 / 0.8]:
			for ndc in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(0, 1), Vector2(1, 0)]:
				for x_m in [14.0, 24.0, 60.0]:   # also absurd look-aheads: the limit must still hold
					var wanted := CameraMath.lookahead_offset(ndc, x_m, x_m * 0.7)
					var got := CameraMath.limit_offset(Vector2(3, 4), wanted, 1.0, 55.0, dist, 40.0, 67.0, aspect, margin)
					var n := _inside(Vector2(3, 4), got, dist, aspect)
					assert_lte(absf(n.x), 1.0 - margin + 1e-4, "x on screen %s %s %s" % [aspect, dist, ndc])
					assert_lte(absf(n.y), 1.0 - margin + 1e-4, "y on screen %s %s %s" % [aspect, dist, ndc])
					assert_eq(got.normalized().dot(wanted.normalized()) > 0.999 or got == Vector2.ZERO, true, "same direction")


func test_limit_offset_leaves_small_offsets_alone() -> void:
	var small := Vector2(2.0, -2.0)
	assert_eq(CameraMath.limit_offset(Vector2.ZERO, small, 1.0, 55.0, 44.0, 40.0, 67.0, 16.0 / 9.0, 0.12), small)


func test_default_lookahead_data_is_inside_the_margin_even_with_rmb() -> void:
	var db := DataDB.new()
	db.load_dir("res://data")
	var f: Dictionary = db.view("camera")["follow"]
	for prefix in ["", "precise_"]:
		var wanted := CameraMath.lookahead_offset(Vector2(1, 1), float(f[prefix + "lookahead_x_m"]), float(f[prefix + "lookahead_z_m"]))
		var got := CameraMath.limit_offset(Vector2.ZERO, wanted, float(f["focus_height_m"]), float(f["pitch_deg"]),
			float(f["distance_m"]) / float(f["zoom_max"]), float(f["fov_deg"]), float(f["max_h_fov_deg"]), 16.0 / 9.0, float(f["safe_margin"]))
		assert_lte(got.distance_to(wanted), wanted.length() * 0.35, "%slook-ahead is mostly usable, not mostly clipped" % prefix)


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

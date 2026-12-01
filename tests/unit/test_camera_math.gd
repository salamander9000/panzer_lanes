extends GutTest
## CameraMath: the camera fits one world rectangle on every screen (ADR 0016), zoom keys, look-ahead, smoothing, ground ray.

const V_FOV := 40.0
const PITCH := 55.0
const FOCUS_H := 1.0
const ASPECTS: Array[float] = [3440.0 / 1440.0, 16.0 / 9.0, 16.0 / 10.0, 4.0 / 3.0]


func test_h_fov_follows_the_aspect() -> void:
	var h := CameraMath.h_fov_deg(40.0, 16.0 / 9.0)
	assert_between(h, 65.5, 66.5, "40 deg vertical at 16:9 is ~65.8 deg horizontal")
	assert_gt(CameraMath.h_fov_deg(40.0, 3440.0 / 1440.0), h, "no clamp: an ultrawide sees a wider angle")
	assert_almost_eq(CameraMath.h_fov_deg(40.0, 0.0), h, 1e-9, "a bad aspect counts as 16:9")


# --- fit one world rectangle ---------------------------------------------------------------------------------

var _follow: Dictionary = {}


func _f() -> Dictionary:
	if _follow.is_empty():
		var db := DataDB.new()
		db.load_dir("res://data")
		_follow = db.view("camera")["follow"]
	return _follow


func _rect_at(u: float) -> Vector2:
	var f := _f()
	var r: Dictionary = f["zoom_rects_m"]
	return CameraMath.zoom_rect(u, float(f["zoom_default"]), Vector2(r["close"][0], r["close"][1]),
		Vector2(r["default"][0], r["default"][1]), Vector2(r["far"][0], r["far"][1]))


## Largest |ndc| over the four ground corners of [param rect] centred under the focus at distance [param d].
func _corner_extent(rect: Vector2, d: float, aspect: float) -> Vector2:
	var worst := Vector2.ZERO
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var n := CameraMath.ground_ndc(Vector2(sx * rect.x * 0.5, sz * rect.y * 0.5), 0.0, Vector2.ZERO, FOCUS_H, PITCH,
				d, V_FOV, aspect)
			worst = Vector2(maxf(worst.x, absf(n.x)), maxf(worst.y, absf(n.y)))
	return worst


func test_the_same_world_rectangle_fits_every_screen_at_every_zoom() -> void:
	var screens: Array[Vector2] = [Vector2(3440, 1440), Vector2(2560, 1440), Vector2(1920, 1080), Vector2(1920, 1200)]
	for u in [0.0, 0.25, float(_f()["zoom_default"]), 0.75, 1.0]:
		var rect := _rect_at(u)
		for sc in screens:
			var aspect := sc.x / sc.y
			var d := CameraMath.fit_distance(rect, FOCUS_H, PITCH, V_FOV, aspect)
			var ext := _corner_extent(rect, d, aspect)
			var label := "u %s screen %s" % [u, sc]
			assert_lte(maxf(ext.x, ext.y), 1.0 + 1e-6, "every corner inside the screen, " + label)
			assert_gte(maxf(ext.x, ext.y), 1.0 - 1e-6, "tight on at least one axis (fit, not fill), " + label)
			var nearer := _corner_extent(rect, d * 0.98, aspect)
			assert_gt(maxf(nearer.x, nearer.y), 1.0, "any closer and a corner is cut off, " + label)
		assert_eq(_rect_at(u), rect, "the rectangle depends on the zoom only, never on the screen")


func test_16_9_is_tight_on_both_axes_and_wider_or_taller_screens_only_add_terrain() -> void:
	var rect := _rect_at(float(_f()["zoom_default"]))
	var d169 := CameraMath.fit_distance(rect, FOCUS_H, PITCH, V_FOV, 16.0 / 9.0)
	var ext := _corner_extent(rect, d169, 16.0 / 9.0)
	assert_gt(ext.x, 0.985, "16:9: the default rectangle also fills the width")
	assert_gt(ext.y, 0.985, "and the height")
	var dwide := CameraMath.fit_distance(rect, FOCUS_H, PITCH, V_FOV, 3440.0 / 1440.0)
	assert_almost_eq(dwide, d169, d169 * 0.01, "ultrawide: same camera distance (the depth binds), so the same height, plus the sides")
	assert_gt(CameraMath.fit_distance(rect, FOCUS_H, PITCH, V_FOV, 4.0 / 3.0), d169, "4:3 is bound by the width: farther")
	assert_gt(CameraMath.fit_distance(rect, FOCUS_H, PITCH, V_FOV, 16.0 / 10.0), d169)


func test_zoom_rect_keys_and_log_interpolation() -> void:
	var f := _f()
	var mid := float(f["zoom_default"])
	var close := _rect_at(0.0)
	var def := _rect_at(mid)
	var far := _rect_at(1.0)
	assert_eq(close, Vector2(f["zoom_rects_m"]["close"][0], f["zoom_rects_m"]["close"][1]))
	assert_eq(def, Vector2(f["zoom_rects_m"]["default"][0], f["zoom_rects_m"]["default"][1]))
	assert_gte(far.x, 200.0, "far is at least 200 m across, east-west")
	assert_gte(far.y, 200.0, "and north-south: the whole 200 m sight circle fits")
	var half := _rect_at(mid * 0.5)
	assert_almost_eq(half.x, sqrt(close.x * def.x), 1e-4, "geometric middle (float32 Vector2)")
	var last := _rect_at(0.0)
	for i in range(1, 21):
		var r := _rect_at(float(i) / 20.0)
		assert_gt(r.x, last.x, "monotone: zooming out always shows more")
		assert_gt(r.y, last.y)
		last = r
	assert_eq(_rect_at(-3.0), close, "clamped")
	assert_eq(_rect_at(9.0), far)
	assert_almost_eq(CameraMath.zoom_keyed(0.0, 0.5, 0.8, 1.0, 0.1), 0.8, 1e-9)
	assert_almost_eq(CameraMath.zoom_keyed(0.5, 0.5, 0.8, 1.0, 0.1), 1.0, 1e-9)
	assert_almost_eq(CameraMath.zoom_keyed(1.0, 0.5, 0.8, 1.0, 0.1), 0.1, 1e-9)
	assert_almost_eq(CameraMath.zoom_keyed(0.75, 0.5, 0.8, 1.0, 0.1), 0.55, 1e-9)


## Pixels (of a screen of [param screen]) along the east-west direction of a [param length] m hull at the screen centre.
func _hull_px(rect: Vector2, screen: Vector2, length: float) -> float:
	var aspect := screen.x / screen.y
	var d := CameraMath.fit_distance(rect, FOCUS_H, PITCH, V_FOV, aspect)
	var a := CameraMath.ground_ndc(Vector2(-length * 0.5, 0.0), 0.0, Vector2.ZERO, FOCUS_H, PITCH, d, V_FOV, aspect)
	var b := CameraMath.ground_ndc(Vector2(length * 0.5, 0.0), 0.0, Vector2.ZERO, FOCUS_H, PITCH, d, V_FOV, aspect)
	return (b.x - a.x) * 0.5 * screen.x


func test_tanks_are_readable_at_the_default_and_close_zoom() -> void:
	var def := _rect_at(float(_f()["zoom_default"]))
	assert_between(_hull_px(def, Vector2(2560, 1440), 6.0), 80.0, 120.0, "default, 1440p: a 6 m hull is 80-120 px")
	assert_between(_hull_px(def, Vector2(3440, 1440), 6.0), 80.0, 120.0, "default, ultrawide 1440p")
	assert_between(_hull_px(_rect_at(0.0), Vector2(2560, 1440), 6.0), 250.0, 300.0, "close, 1440p: ~265 px (David 2026-12-01)")
	for sc: Vector2 in [Vector2(1920, 1080), Vector2(1920, 1200), Vector2(1440, 1080)]:
		assert_gte(_hull_px(def, sc, 6.0), 50.0, "default zoom stays readable (>= 50 px at 1080p-class) on %s" % sc)


func test_look_ahead_keeps_the_tank_on_screen_at_every_zoom_and_aspect() -> void:
	var f := _f()
	var margin := float(f["safe_margin"])
	for aspect in ASPECTS:
		for u in [0.0, 0.3, 0.5, 0.8, 1.0]:
			var d := CameraMath.fit_distance(_rect_at(u), FOCUS_H, PITCH, V_FOV, aspect)
			var scale := CameraMath.zoom_keyed(u, float(f["zoom_default"]), float(f["lookahead_scale"]["close"]),
				float(f["lookahead_scale"]["default"]), float(f["lookahead_scale"]["far"]))
			for prefix in ["", "precise_"]:
				for ndc in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
					var wanted := CameraMath.lookahead_offset(ndc, float(f[prefix + "lookahead_x_m"]) * scale,
						float(f[prefix + "lookahead_z_m"]) * scale)
					var got := CameraMath.limit_offset(Vector2(7, -3), wanted, FOCUS_H, PITCH, d, V_FOV, aspect, margin)
					var n := _inside(Vector2(7, -3), got, d, aspect)
					assert_lte(absf(n.x), 1.0 - margin + 1e-4, "x inside the safe margin %s %s %s %s" % [aspect, u, prefix, ndc])
					assert_lte(absf(n.y), 1.0 - margin + 1e-4, "y inside the safe margin %s %s %s %s" % [aspect, u, prefix, ndc])


func test_look_ahead_shrinks_when_zoomed_out() -> void:
	var f := _f()
	var s: Dictionary = f["lookahead_scale"]
	var mid := float(f["zoom_default"])
	var near := CameraMath.zoom_keyed(mid, mid, float(s["close"]), float(s["default"]), float(s["far"]))
	var far := CameraMath.zoom_keyed(1.0, mid, float(s["close"]), float(s["default"]), float(s["far"]))
	assert_lt(far, near * 0.5, "far out the own tank stays near the centre")
	var d := CameraMath.fit_distance(_rect_at(1.0), FOCUS_H, PITCH, V_FOV, 16.0 / 9.0)
	var d0 := CameraMath.fit_distance(_rect_at(mid), FOCUS_H, PITCH, V_FOV, 16.0 / 9.0)
	var offset_far := CameraMath.limit_offset(Vector2.ZERO, CameraMath.lookahead_offset(Vector2(1, 0), float(f["lookahead_x_m"]) * far,
		float(f["lookahead_z_m"]) * far), FOCUS_H, PITCH, d, V_FOV, 16.0 / 9.0, float(f["safe_margin"]))
	var offset_mid := CameraMath.limit_offset(Vector2.ZERO, CameraMath.lookahead_offset(Vector2(1, 0), float(f["lookahead_x_m"]) * near,
		float(f["lookahead_z_m"]) * near), FOCUS_H, PITCH, d0, V_FOV, 16.0 / 9.0, float(f["safe_margin"]))
	assert_lt(offset_far.length(), offset_mid.length())


## Ground distance from the tank to the screen edge in a direction, with the cursor at the screen edge that way.
func _reach(dir: Vector2, aspect: float) -> float:
	var f := _f()
	var u := float(f["zoom_default"])
	var d := CameraMath.fit_distance(_rect_at(u), FOCUS_H, PITCH, V_FOV, aspect)
	var wanted := CameraMath.lookahead_offset(dir, float(f["lookahead_x_m"]), float(f["lookahead_z_m"]))
	var off := CameraMath.limit_offset(Vector2.ZERO, wanted, FOCUS_H, PITCH, d, V_FOV, aspect, float(f["safe_margin"]))
	var k := 0.0
	while k < 400.0:   # walk from the tank along dir until the point leaves the screen
		var n := CameraMath.ground_ndc(dir * k, 0.0, off, FOCUS_H, PITCH, d, V_FOV, aspect)
		if n == Vector2.INF or absf(n.x) > 1.0 or absf(n.y) > 1.0:
			break
		k += 0.1
	return k


func test_default_zoom_with_full_look_ahead_sees_the_sight_range_on_16_9() -> void:
	assert_gte(_reach(Vector2.RIGHT, 16.0 / 9.0), 98.0, "east: ~100 m from the own tank")
	assert_gte(_reach(Vector2.LEFT, 16.0 / 9.0), 98.0, "west")
	assert_gte(_reach(Vector2.UP, 16.0 / 9.0), 98.0, "north (the safe margin allows ~115 m)")
	assert_gte(_reach(Vector2.DOWN, 16.0 / 9.0), 65.0, "south is shorter (the near ground is compressed less)")
	assert_gte(_reach(Vector2.RIGHT, 3440.0 / 1440.0), _reach(Vector2.RIGHT, 16.0 / 9.0), "ultrawide: never less")


func test_far_zoom_shows_the_whole_sight_circle_around_the_tank() -> void:
	var f := _f()
	for aspect in ASPECTS:
		var d := CameraMath.fit_distance(_rect_at(1.0), FOCUS_H, PITCH, V_FOV, aspect)
		for k in 16:
			var a := TAU * float(k) / 16.0
			var p := Vector2(sin(a), -cos(a)) * 100.0   # a point on the 100 m sight circle
			var n := CameraMath.ground_ndc(p, 0.0, Vector2.ZERO, FOCUS_H, PITCH, d, V_FOV, aspect)
			assert_lt(maxf(absf(n.x), absf(n.y)), 1.0, "sight circle inside the screen at far zoom, aspect %s angle %d" % [aspect, k * 22])


func test_lookahead_comes_from_the_screen_offset() -> void:
	assert_eq(CameraMath.lookahead_offset(Vector2(0.5, -1.0), 14.0, 9.0), Vector2(7.0, -9.0), "x east, up = north")
	assert_eq(CameraMath.lookahead_offset(Vector2.ZERO, 14.0, 9.0), Vector2.ZERO, "cursor at the centre")
	assert_eq(CameraMath.lookahead_offset(Vector2(3.0, -5.0), 14.0, 9.0), Vector2(14.0, -9.0), "beyond the screen is clamped")


func _inside(tank: Vector2, offset: Vector2, dist: float, aspect: float) -> Vector2:
	return CameraMath.ground_ndc(tank, 1.0, tank + offset, 1.0, 55.0, dist, 40.0, aspect)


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
		for dist in [34.0, 44.0, 55.0, 130.0, 300.0]:
			for ndc in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(0, 1), Vector2(1, 0)]:
				for x_m in [14.0, 24.0, 60.0]:   # also absurd look-aheads: the limit must still hold
					var wanted := CameraMath.lookahead_offset(ndc, x_m, x_m * 0.7)
					var got := CameraMath.limit_offset(Vector2(3, 4), wanted, 1.0, 55.0, dist, 40.0, aspect, margin)
					var n := _inside(Vector2(3, 4), got, dist, aspect)
					assert_lte(absf(n.x), 1.0 - margin + 1e-4, "x on screen %s %s %s" % [aspect, dist, ndc])
					assert_lte(absf(n.y), 1.0 - margin + 1e-4, "y on screen %s %s %s" % [aspect, dist, ndc])
					assert_eq(got.normalized().dot(wanted.normalized()) > 0.999 or got == Vector2.ZERO, true, "same direction")


func test_limit_offset_leaves_small_offsets_alone() -> void:
	var small := Vector2(2.0, -2.0)
	assert_eq(CameraMath.limit_offset(Vector2.ZERO, small, 1.0, 55.0, 44.0, 40.0, 16.0 / 9.0, 0.12), small)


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


func test_zoom_steps_clamp_and_wheel_in_goes_close() -> void:
	assert_almost_eq(CameraMath.step_zoom(0.5, 1, 0.1), 0.4, 1e-9, "wheel in = towards the close rectangle (0)")
	assert_almost_eq(CameraMath.step_zoom(0.5, -1, 0.1), 0.6, 1e-9)
	assert_eq(CameraMath.step_zoom(0.05, 3, 0.1), 0.0)
	assert_eq(CameraMath.step_zoom(0.95, -3, 0.1), 1.0)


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

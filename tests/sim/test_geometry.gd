extends GutTest
## Shapes: Obb, ConvexPoly winding, segment sweeps, SAT, heading conventions.


func test_heading_direction_and_clockwise() -> void:
	assert_true(SimMath.dir(0.0).is_equal_approx(Vector2(0, -1)), "0 = north = -z")
	assert_true(SimMath.dir(PI / 2.0).is_equal_approx(Vector2(1, 0)), "90 deg = east = +x")
	assert_true(SimMath.dir(PI).is_equal_approx(Vector2(0, 1)), "180 deg = south")
	assert_true(SimMath.right(0.0).is_equal_approx(Vector2(1, 0)), "right of north = east")
	assert_almost_eq(SimMath.heading_of(Vector2(1, 0)), PI / 2.0, 1e-9)
	assert_almost_eq(SimMath.angle_diff(deg_to_rad(170), deg_to_rad(-170)), deg_to_rad(20), 1e-9, "shortest way across +-180")


func test_obb_corners_and_poly() -> void:
	var b := Obb.make(Vector2(10, 5), 0.0, 6.0, 2.0)   # length 6 along north, width 2
	var poly := b.to_poly()
	assert_eq(poly.points.size(), 4)
	assert_true(poly.min_pt.is_equal_approx(Vector2(9, 2)))
	assert_true(poly.max_pt.is_equal_approx(Vector2(11, 8)))
	assert_true(poly.centroid.is_equal_approx(Vector2(10, 5)))


func test_poly_winding_is_normalised() -> void:
	var cw := PackedVector2Array([Vector2(0, 0), Vector2(0, 2), Vector2(2, 2), Vector2(2, 0)])
	var ccw := PackedVector2Array([Vector2(0, 0), Vector2(2, 0), Vector2(2, 2), Vector2(0, 2)])
	var a := ConvexPoly.from_points(cw)
	var b := ConvexPoly.from_points(ccw)
	assert_eq(a.points, b.points, "same order whatever the input winding")
	# outward normals: point from the centroid outwards
	for i in a.points.size():
		var mid := (a.points[i] + a.points[(i + 1) % 4]) * 0.5
		assert_gt((mid - a.centroid).dot(a.normals[i]), 0.0, "normal %d points outwards" % i)


func test_sweep_entry_t_and_edge() -> void:
	var poly := ConvexPoly.from_points(PackedVector2Array([Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]))
	var r := Sweep.segment_vs_poly(Vector2(-5, 0), Vector2(5, 0), poly)
	assert_true(r["hit"])
	assert_almost_eq(float(r["t_in"]), 0.4, 1e-9)
	assert_almost_eq(float(r["t_out"]), 0.6, 1e-9)
	assert_true(poly.normals[r["edge"]].is_equal_approx(Vector2(-1, 0)), "entered through the west edge")


func test_sweep_miss_start_inside_and_short() -> void:
	var poly := ConvexPoly.from_points(PackedVector2Array([Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]))
	assert_false(Sweep.segment_vs_poly(Vector2(-5, 3), Vector2(5, 3), poly)["hit"], "passes beside")
	assert_false(Sweep.segment_vs_poly(Vector2(-5, 0), Vector2(-2, 0), poly)["hit"], "stops short")
	var r := Sweep.segment_vs_poly(Vector2(0, 0), Vector2(5, 0), poly)
	assert_true(r["hit"])
	assert_eq(r["edge"], -1, "starts inside")
	assert_eq(r["t_in"], 0.0)
	assert_almost_eq(float(r["t_out"]), 0.2, 1e-9)
	assert_false(Sweep.segment_vs_poly(Vector2(-5, 1.5), Vector2(5, 1.5), poly)["hit"], "parallel outside")


func test_sweep_segment_entry_matches_segment_vs_poly() -> void:
	var poly := ConvexPoly.from_points(PackedVector2Array([Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]))
	var segs := [[Vector2(-5, 0), Vector2(5, 0)], [Vector2(-5, 3), Vector2(5, 3)], [Vector2(-5, 0), Vector2(-2, 0)],
			[Vector2(0, 0), Vector2(5, 0)], [Vector2(-5, 1.5), Vector2(5, 1.5)], [Vector2(-5, 1), Vector2(5, 1)],
			[Vector2(-3, -3), Vector2(3, 3)], [Vector2(-5, 0), Vector2(-1, 0)]]
	for sg: Array in segs:
		var r := Sweep.segment_vs_poly(sg[0], sg[1], poly)
		var t := Sweep.segment_entry(sg[0], sg[1], poly)
		if r["hit"]:
			assert_eq(t, float(r["t_in"]), "same entry for %s" % str(sg))
		else:
			assert_eq(t, -1.0, "miss for %s" % str(sg))


func test_rect_exit() -> void:
	var lo := Vector2(-10, -10)
	var hi := Vector2(10, 10)
	assert_eq(Sweep.rect_exit(Vector2(0, 0), Vector2(5, 5), lo, hi), -1.0, "stays inside")
	assert_almost_eq(Sweep.rect_exit(Vector2(5, 0), Vector2(15, 0), lo, hi), 0.5, 1e-9)
	assert_eq(Sweep.rect_exit(Vector2(11, 0), Vector2(15, 0), lo, hi), 0.0, "already outside")


func test_sat_overlap_normal_and_depth() -> void:
	var a := Obb.make(Vector2(0, 0), 0.0, 4.0, 2.0).to_poly()          # x -1..1, z -2..2
	var b := Obb.make(Vector2(1.5, 0), 0.0, 4.0, 2.0).to_poly()        # x 0.5..2.5
	var r := Collision.sat(a, b)
	assert_true(r["hit"])
	assert_almost_eq(float(r["depth"]), 0.5, 1e-9)
	assert_true((r["normal"] as Vector2).is_equal_approx(Vector2(-1, 0)), "points from b towards a")
	var far := Obb.make(Vector2(5, 0), 0.0, 4.0, 2.0).to_poly()
	assert_false(Collision.sat(a, far)["hit"])
	var touching := Obb.make(Vector2(2, 0), 0.0, 4.0, 2.0).to_poly()   # x 1..3, only touches
	assert_false(Collision.sat(a, touching)["hit"], "touching is not overlapping")


func test_sat_rotated_box_vs_poly() -> void:
	var a := Obb.make(Vector2(0, 0), deg_to_rad(45), 4.0, 2.0).to_poly()
	var tri := ConvexPoly.from_points(PackedVector2Array([Vector2(1, -3), Vector2(4, -3), Vector2(2, 0.5)]))
	var r := Collision.sat(a, tri)
	assert_true(r["hit"])
	var moved := Obb.make(Vector2(0, 0) + (r["normal"] as Vector2) * (float(r["depth"]) + 0.001), deg_to_rad(45), 4.0, 2.0).to_poly()
	assert_false(Collision.sat(moved, tri)["hit"], "pushing out along the normal by the depth separates them")

extends GutTest
## Rounded sharp corners of the cliff mesh (`map.cliff.corner_round_m`, ADR 0062 round 2): the flat end of a rock outcrop (a 90 degree corner) is a fillet, not a
## sliced face. Inward only: the mesh never leaves the footprint.

var _db: DataDB
var _cfg: Dictionary


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	_cfg = (_db.view("world")["map"]["cliff"] as Dictionary).duplicate(true)


## A 15 x 8 m outcrop with a flat west end (two 90 degree corners) and a round east end (a half circle of 5 points), like `rock_street_*`.
func _outcrop() -> ObstacleDef:
	var pts := PackedVector2Array([Vector2(0, -4), Vector2(0, 4), Vector2(11, 4)])
	for k in range(1, 6):
		var a := PI * 0.5 - PI * float(k) / 6.0
		pts.append(Vector2(11.0 + 4.0 * cos(a), 4.0 * sin(a)))
	pts.append(Vector2(11, -4))
	var ob := ObstacleDef.new()
	ob.id = "rock_street_t"
	ob.look = "rock"
	ob.terrain = &"cliff"
	ob.high = true
	ob.height_m = 4.5
	ob.poly = ConvexPoly.from_points(pts)
	return ob


func _edge_of(ob: ObstacleDef, a: Vector2, b: Vector2) -> int:
	for e in ob.poly.points.size():
		var p := ob.poly.points[e]
		var q := ob.poly.points[(e + 1) % ob.poly.points.size()]
		if (p.distance_to(a) < 0.01 and q.distance_to(b) < 0.01) or (p.distance_to(b) < 0.01 and q.distance_to(a) < 0.01):
			return e
	return -1


func test_a_right_angle_corner_has_a_tangent_of_the_radius_and_a_gentle_one_none() -> void:
	var ob := _outcrop()
	var flat := _edge_of(ob, Vector2(0, -4), Vector2(0, 4))
	assert_gte(flat, 0)
	var r := float(_cfg["corner_round_m"])
	var start := CliffMesh.corner_tangent(ob.poly, flat, true, _cfg)
	var end := CliffMesh.corner_tangent(ob.poly, flat, false, _cfg)
	assert_gt(start, 0.0)
	assert_gt(end, 0.0)
	assert_lte(start, 0.45 * 8.0 + 1e-4, "at most 0.45 of the edge")
	assert_almost_eq(start, minf(r, 0.45 * 8.0), 0.01, "a 90 degree turn: tangent length = the radius")
	var round_end := _edge_of(ob, ob.poly.points[4], ob.poly.points[5])
	assert_eq(CliffMesh.corner_tangent(ob.poly, round_end, true, _cfg), 0.0, "the corners of the half circle turn 30 degrees: left alone")
	var off := _cfg.duplicate()
	off["corner_round_m"] = 0.0
	assert_eq(CliffMesh.corner_tangent(ob.poly, flat, true, off), 0.0, "off")
	assert_eq(CliffMesh.corner_round(ob.poly, flat, 0.0, 8.0, off), 0.0)


func test_the_fillet_curve_grows_towards_the_corner() -> void:
	var ob := _outcrop()
	var flat := _edge_of(ob, Vector2(0, -4), Vector2(0, 4))
	var len := 8.0
	var t := CliffMesh.corner_tangent(ob.poly, flat, true, _cfg)
	var prev := INF
	for d in [0.001, 0.25 * t, 0.5 * t, 0.75 * t, t]:
		var e := CliffMesh.corner_round(ob.poly, flat, d, len, _cfg)
		if d > 0.01:
			assert_lt(e, prev, "the further from the corner the less")
			prev = e
	assert_eq(CliffMesh.corner_round(ob.poly, flat, t, len, _cfg), 0.0, "none at the tangent point")
	assert_eq(CliffMesh.corner_round(ob.poly, flat, len * 0.5, len, _cfg), 0.0, "none in the middle of the edge")
	var r := t   # 90 degrees: R = T
	assert_almost_eq(CliffMesh.corner_round(ob.poly, flat, 0.0, len, _cfg), r / cos(PI * 0.25) - r, 0.01, "the corner vertex: the bisector offset")


func test_columns_are_ascending_finer_at_a_rounded_corner_and_unchanged_without() -> void:
	var ob := _outcrop()
	var flat := _edge_of(ob, Vector2(0, -4), Vector2(0, 4))
	var ts := CliffMesh.column_ts(ob.poly, flat, _cfg)
	assert_eq(ts[0], 0.0)
	assert_eq(ts[ts.size() - 1], 1.0)
	for i in range(1, ts.size()):
		assert_gt(ts[i], ts[i - 1], "strictly ascending")
	var t0 := CliffMesh.corner_tangent(ob.poly, flat, true, _cfg)
	var near := 0
	for x in ts:
		if x * 8.0 <= t0 + 1e-4:
			near += 1
	assert_eq(near, 5, "the corner itself and four columns over the rounded part")
	var off := _cfg.duplicate()
	off["corner_round_m"] = 0.0
	var plain := CliffMesh.column_ts(ob.poly, flat, off)
	assert_eq(plain.size(), maxi(int(ceil(8.0 / float(_cfg["segment_m"]))), 1) + 1, "the old uniform columns without the key")


func test_the_rounded_mesh_stays_inside_the_footprint_and_pulls_the_corner_in() -> void:
	var ob := _outcrop()
	var one: Array[ObstacleDef] = [ob]
	var rounded := CliffMesh.build(one, _cfg).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var off := _cfg.duplicate()
	off["corner_round_m"] = 0.0
	var plain := CliffMesh.build(one, off).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var worst := -INF
	for v in rounded:
		for e in ob.poly.points.size():
			worst = maxf(worst, (Vector2(v.x, v.z) - ob.poly.points[e]).dot(ob.poly.normals[e]))
	assert_lt(worst, 0.001, "no vertex outside the footprint")
	# the corner (0, 4): the nearest vertex of the foot ring is further from it with the rounding (higher up the wall leans in anyway)
	var corner := Vector2(0, 4)
	var near_rounded := INF
	var near_plain := INF
	for v in rounded:
		if v.y < 1.0:
			near_rounded = minf(near_rounded, Vector2(v.x, v.z).distance_to(corner))
	for v in plain:
		if v.y < 1.0:
			near_plain = minf(near_plain, Vector2(v.x, v.z).distance_to(corner))
	assert_gt(near_rounded, near_plain + 0.6, "the flat end's corner is rounded off")

extends GutTest
## The cliff look study (B308): per-island visual height, rim erosion and rounding, terraces, the dressing groups (foot rocks, rim bushes,
## clumps) and the look presets cliffs_a / b / c. The plain look (no keys) must stay as it was.

var _db: DataDB
var _map: MapDef
var _cliffs: Array[ObstacleDef] = []


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	_map = MapDef.from_dict("lanes_03", _db.map("lanes_03"), SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	for ob in _map.obstacles:
		if ob.terrain == &"cliff":
			_cliffs.append(ob)


## A large island of the map (the biggest `isl_*` footprint): the tests that look at one piece in detail need a piece big enough to have terraces, a rim,
## dressing and a dome whatever the map generator names its islands (lanes_03 v2 renamed them).
func _large_island() -> ObstacleDef:
	var best: ObstacleDef = null
	var best_area := 0.0
	for ob in _cliffs:
		var a := KitPlan.polygon_area(ob.poly)
		if ob.id.begins_with("isl_") and a > best_area:
			best = ob
			best_area = a
	return best


## The world data with [param preset] on top of the default look (cliffs_a + ground_c since 2026-12-08); "" = the plain look from before (preset `today`).
func _world(preset: String) -> Dictionary:
	return LookPresets.apply(_db.view("world"), PackedStringArray([preset if preset != "" else "today"]))


func _mesh_arrays(ob: ObstacleDef, cfg: Dictionary) -> Array:
	var one: Array[ObstacleDef] = [ob]
	return CliffMesh.build(one, cfg).surface_get_arrays(0)


func _items(world: Dictionary, ob: ObstacleDef) -> Array[KitPlan.Item]:
	var kit: Dictionary = world["map"]["kit"]
	var props: Dictionary = {}
	for id: String in kit["props"]:
		props[id] = KitProp.load_prop(String(kit["dir"]), id)
	return KitPlan.cliff_dressing(ob, kit, world["map"]["cliff"], props)


func test_plain_look_has_no_height_tiers_or_erosion() -> void:
	var cfg: Dictionary = _world("")["map"]["cliff"]
	for ob in _cliffs:
		assert_eq(CliffMesh.visual_height(ob, cfg), ob.height_m, ob.id)
		assert_eq(CliffMesh.tier_tops(ob, cfg), PackedFloat32Array([ob.height_m]), ob.id)
		assert_eq(CliffMesh.rim_drop(ob, cfg, CliffMesh._noise_for(ob), ob.poly.points[0], 0.0), 0.0, ob.id)


func test_visual_height_varies_by_island_within_the_preset_range_and_is_deterministic() -> void:
	var cfg: Dictionary = _world("cliffs_a")["map"]["cliff"]
	var lo := INF
	var hi := -INF
	for ob in _cliffs:
		var k := CliffMesh.visual_height(ob, cfg) / ob.height_m
		assert_between(k, float(cfg["height_k_min"]) - 1.0e-4, float(cfg["height_k_max"]) + 1.0e-4, ob.id)
		assert_eq(CliffMesh.visual_height(ob, cfg), CliffMesh.visual_height(ob, cfg), "deterministic")
		lo = minf(lo, k)
		hi = maxf(hi, k)
	assert_gt(hi - lo, 0.3, "the islands differ in height")


func test_mix01_is_in_range_and_neighbouring_keys_are_not_neighbours() -> void:
	var prev := CliffMesh.mix01("isl_w_n_1_vh")
	var jumps := 0
	for i in range(2, 12):
		var v := CliffMesh.mix01("isl_w_n_%d_vh" % i)
		assert_between(v, 0.0, 1.0)
		if absf(v - prev) > 0.1:
			jumps += 1
		prev = v
	assert_gt(jumps, 6, "the hash scrambles neighbouring ids")


func test_rim_drop_fades_out_with_depth_and_is_capped() -> void:
	var cfg: Dictionary = _world("cliffs_a")["map"]["cliff"]
	var ob := _cliffs[6]
	var noise := CliffMesh._noise_for(ob)
	var fall := float(cfg["rim_fall_m"])
	var cap := float(cfg["rim_notch_m"]) + float(cfg["rim_erode_m"])
	var any := false
	for i in 200:
		var xz := ob.poly.centroid + Vector2(float(i) * 0.37, float(i) * 0.21)
		assert_eq(CliffMesh.rim_drop(ob, cfg, noise, xz, fall), 0.0, "no drop at the fall depth")
		assert_eq(CliffMesh.rim_drop(ob, cfg, noise, xz, fall + 5.0), 0.0, "no drop deeper in")
		var d := CliffMesh.rim_drop(ob, cfg, noise, xz, 0.0)
		assert_between(d, 0.0, cap + 1.0e-4)
		any = any or d > 0.1
	assert_true(any, "the rim has notches somewhere")


func test_terrace_tiers_ascend_and_differ_between_islands() -> void:
	var cfg: Dictionary = _world("cliffs_b")["map"]["cliff"]
	var counts := {}
	for ob in _cliffs:
		var tops := CliffMesh.tier_tops(ob, cfg)
		assert_between(tops.size(), 2, 3, ob.id)
		assert_almost_eq(tops[tops.size() - 1], CliffMesh.visual_height(ob, cfg), 1.0e-4, "the last tier = the visual height")
		for t in range(1, tops.size()):
			assert_gt(tops[t], tops[t - 1], "ascending")
		assert_gt(tops[0], 1.0, "the lowest tier is a real wall")
		counts[tops.size()] = true
	assert_eq(counts.size(), 2, "both 2 and 3 tiers occur")


func test_every_preset_mesh_stays_inside_the_footprint() -> void:
	for preset in ["cliffs_a", "cliffs_b", "cliffs_c"]:
		var cfg: Dictionary = _world(preset)["map"]["cliff"]
		for ob in _cliffs:
			var worst := -INF
			for v in _mesh_arrays(ob, cfg)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
				for e in ob.poly.points.size():
					worst = maxf(worst, (Vector2(v.x, v.z) - ob.poly.points[e]).dot(ob.poly.normals[e]))
			# a corner whose noise inset is 0 stands ON the outline at the foot (inset-only noise): that is the hit box edge, not outside (1 mm: float32 verts)
			assert_lt(worst, 0.001, "%s %s: no vertex outside" % [preset, ob.id])


func test_terraces_make_horizontal_shelves_between_the_foot_and_the_top() -> void:
	var plain: Dictionary = _world("")["map"]["cliff"]
	var terraced: Dictionary = _world("cliffs_b")["map"]["cliff"]
	var ob := _large_island()   # an island big enough for terraces, whatever the map names them
	assert_eq(_shelf_triangles(ob, plain), 0, "a plain wall has no mid-height flat faces")
	assert_gt(_shelf_triangles(ob, terraced), 20, "the terraced island has shelves")


func _shelf_triangles(ob: ObstacleDef, cfg: Dictionary) -> int:
	var arrays := _mesh_arrays(ob, cfg)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var h := CliffMesh.visual_height(ob, cfg)
	var count := 0
	for t in idx.size() / 3:
		var a := v[idx[t * 3]]
		var b := v[idx[t * 3 + 1]]
		var c := v[idx[t * 3 + 2]]
		var n := (c - a).cross(b - a).normalized()
		var y := (a.y + b.y + c.y) / 3.0
		if n.y > 0.97 and y > 2.0 and y < h - 3.0:
			count += 1
	return count


func test_rounded_rim_has_shoulder_rows_and_fewer_steep_normals_at_the_top() -> void:
	var rounded: Dictionary = _world("cliffs_a")["map"]["cliff"]
	var knife: Dictionary = (rounded as Dictionary).duplicate()
	knife["rim_round_m"] = 0.0
	var ob := _large_island()
	var a := _mesh_arrays(ob, rounded)
	var b := _mesh_arrays(ob, knife)
	assert_gt((a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), (b[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), "the shoulder adds rows")
	assert_lt(_steep_near_top(a, ob, rounded) * 2, _steep_near_top(b, ob, knife), "the shoulder leans the normals at the rim up (no knife edge)")


## Vertices within 0.4 m of the cliff's own top whose normal points (nearly) sideways.
func _steep_near_top(arrays: Array, ob: ObstacleDef, cfg: Dictionary) -> int:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var nrm: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var noise := CliffMesh._noise_for(ob)
	var steep := 0
	for i in verts.size():
		var p := Vector2(verts[i].x, verts[i].z)
		if verts[i].y > CliffMesh.top_y(ob, cfg, p, noise) - 0.4 and nrm[i].y < 0.1:
			steep += 1
	return steep


func test_plain_look_dressing_is_empty() -> void:
	var world := _world("")
	for ob in _cliffs:
		assert_eq(_items(world, ob).size(), 0, ob.id)


func test_dressing_groups_are_deterministic_inside_the_footprint_and_per_mode() -> void:
	var world := _world("cliffs_c")
	var cfg: Dictionary = world["map"]["cliff"]
	var ob := _large_island()
	var a := _items(world, ob)
	var b := _items(world, ob)
	assert_gt(a.size(), 2, "foot rocks, rim trees and clumps (a large island of lanes_03 v2 gets about 4)")
	assert_eq(a.size(), b.size())
	var trees := 0
	var rocks := 0
	for i in a.size():
		assert_eq(a[i].xf, b[i].xf, "same bytes")
		var p := Vector2(a[i].xf.origin.x, a[i].xf.origin.z)
		assert_eq(a[i].role, "rock")
		if a[i].prop.begins_with("tree_"):
			trees += 1
			assert_gt(CliffMesh._depth(ob.poly, p), 0.0, "bushes stand inside the footprint")
			assert_gt(a[i].xf.origin.y, 0.0, "on the top")
		else:
			rocks += 1
			assert_lt(a[i].xf.origin.y, 0.0, "a foot rock is sunk into the ground")
	assert_gt(trees, 0)
	assert_gt(rocks, 0)
	assert_gt(float(cfg["rim_round_m"]), 0.0)


func test_foot_rocks_hug_the_outline_and_none_are_too_close_to_each_other() -> void:
	var world := _world("cliffs_a")
	for ob in _cliffs:
		var items := _items(world, ob)
		for i in items.size():
			var p := Vector2(items[i].xf.origin.x, items[i].xf.origin.z)
			assert_lt(absf(CliffMesh._depth(ob.poly, p)), items[i].radius + 0.5, "%s: within a rock's reach of the outline" % ob.id)
			for j in range(i + 1, items.size()):
				var q := Vector2(items[j].xf.origin.x, items[j].xf.origin.z)
				assert_gt(p.distance_to(q), 0.5, "no two rocks on top of each other")


func test_top_shape_domes_the_middle_and_differs_between_islands() -> void:
	var cfg: Dictionary = _world("cliffs_a")["map"]["cliff"]
	var plain: Dictionary = _world("")["map"]["cliff"]
	var peaks := {}
	for ob in _cliffs:
		assert_eq(CliffMesh.top_shape(ob, plain, ob.poly.centroid), 0.0, "no shape in the plain look")
		var mid := CliffMesh.top_shape(ob, cfg, ob.poly.centroid)
		var far := ob.poly.points[0]   # the rim = the corner farthest from the centre (the dome is 0 only there: a nearer corner of an elongated piece is on the dome's slope)
		for pt in ob.poly.points:
			if pt.distance_to(ob.poly.centroid) > far.distance_to(ob.poly.centroid):
				far = pt
		var rim := CliffMesh.top_shape(ob, cfg, far)
		assert_between(mid, 0.2, 2.0, ob.id)
		assert_between(rim, -0.9, 0.9, ob.id)   # the tilt may lift or lower the rim, the dome is 0 there
		peaks[snappedf(mid, 0.05)] = true
	assert_gt(peaks.size(), 8, "every island has its own dome height")


func test_one_sided_shelves_pinch_out_on_the_far_side() -> void:
	var cfg: Dictionary = _world("cliffs_b")["map"]["cliff"]
	var ob := _large_island()
	var noise := CliffMesh._noise_for(ob)
	var widest := 0.0
	var narrowest := INF
	for i in ob.poly.points.size():
		var w := CliffMesh._shelf_w(ob.poly.points[i], 0, cfg, noise, ob)
		widest = maxf(widest, w)
		narrowest = minf(narrowest, w)
		assert_lte(w, float(cfg["terrace_shelf_m"]) * (1.0 + float(cfg["terrace_shelf_var"])) + 1.0e-4, "never wider than the key allows")
	assert_gt(widest, 3.0, "a wide shelf on one side")
	assert_lt(narrowest, 0.01, "and none on the other")


func test_welded_corner_normals_are_equal_across_polygon_corners() -> void:
	var cfg: Dictionary = _world("cliffs_a")["map"]["cliff"]
	var ob := _large_island()
	var verts: PackedVector3Array = _mesh_arrays(ob, cfg)[Mesh.ARRAY_VERTEX]
	var nrm: PackedVector3Array = _mesh_arrays(ob, cfg)[Mesh.ARRAY_NORMAL]
	var by_pos := {}
	var equal := 0
	var total := 0
	for i in verts.size():
		var key := Vector3(snappedf(verts[i].x, 0.001), snappedf(verts[i].y, 0.001), snappedf(verts[i].z, 0.001))
		if by_pos.has(key):
			total += 1
			if (nrm[i] - nrm[by_pos[key]]).length() < 0.01:
				equal += 1
		else:
			by_pos[key] = i
	assert_gt(total, 20, "there are doubled corner vertices")
	assert_gt(float(equal) / float(total), 0.7, "most of them share one normal (no brightness step at the corner)")


func test_local_cap_keeps_every_preset_top_wider_than_nothing() -> void:
	var cfg: Dictionary = _world("cliffs_b")["map"]["cliff"]
	for ob in _cliffs:
		var top_pts := 0
		var verts: PackedVector3Array = _mesh_arrays(ob, cfg)[Mesh.ARRAY_VERTEX]
		var h := -INF   # the top of THIS mesh (the top surface is uneven by up to ~1 m around the nominal height, and a small rock can lie wholly below it)
		for v in verts:
			h = maxf(h, v.y)
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for v in verts:
			if v.y > h - 1.0:
				top_pts += 1
				lo = Vector2(minf(lo.x, v.x), minf(lo.y, v.z))
				hi = Vector2(maxf(hi.x, v.x), maxf(hi.y, v.z))
		assert_gt(top_pts, 10, ob.id)
		# a rock under 6.7 m across (pocket and cover rocks, inner diameter x 0.45 < 3 m) cannot have a 3 m plateau: it must keep 45 % of its inner diameter
		var want := minf(3.0, 0.45 * 2.0 * CliffMesh._inner_radius(ob.poly))
		assert_gt(minf(hi.x - lo.x, hi.y - lo.y), want, "%s: the top plateau is not a sliver" % ob.id)

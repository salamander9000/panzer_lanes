extends GutTest
## The terrain of a map: the splat rasterised from the map data ([TerrainSplat]), the cliff mesh ([CliffMesh]) and the terrain view
## nodes. Pure functions: the weights at sample points, determinism (same input -> same bytes), "inward only" for the cliff.

var _db: DataDB
var _cfg: Dictionary
var _terrain: Dictionary


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	# the numbers of these tests (soft edges, scree width, cliff heights) are those of the look before 2026-12-08: preset `today`
	_cfg = LookPresets.apply(_db.view("world"), PackedStringArray(["today"]))
	_terrain = _cfg["map"]["terrain"]
	# round 3 gave the wave lanes a narrow margin (defined edge); these tests are about the earlier wide margin of the same lane code
	_terrain["splat"]["lane"]["margin_m"] = 4.5
	_terrain["splat"]["lane"]["margin_strength"] = 0.5


func _rules() -> SimRules:
	return SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))


func _map(id: String) -> MapDef:
	return MapDef.from_dict(id, _db.map(id), _rules())


## A 200 x 100 m test map: a field 40 x 40 at (-50, 0), a 12 m wide lane along z = 30, a water box 20 x 60 at (50, -20) with a ford
## decal 20 x 20 at (50, 20), a cliff 30 x 20 at (0, -35).
func _test_map() -> MapDef:
	var d := {
		"bounds": {"min": [-100, -50], "max": [100, 50]},
		"obstacles": [
			{"id": "river", "kind": "box", "terrain": "water", "look": "river", "center": [50, -20], "size": [20, 60], "heading_deg": 0},
			{"id": "ridge", "kind": "box", "terrain": "cliff", "height": "high", "height_m": 12, "look": "rock", "center": [0, -35], "size": [30, 20],
				"heading_deg": 0},
		],
		"ground": [
			{"id": "field", "look": "field", "kind": "box", "center": [-50, 0], "size": [40, 40], "heading_deg": 0},
			{"id": "ford", "look": "ford", "kind": "box", "center": [50, 20], "size": [20, 20], "heading_deg": 0},
		],
		"lanes": [{"id": "l", "name": "Lane", "points": [[-90, 30], [90, 30]], "width_m": 12}],
		"starts": {},
	}
	return MapDef.from_dict("test", d, _rules())


func _sum_of_ground(s: TerrainSplat, p: Vector2) -> float:
	var sum := 0.0
	for layer in TerrainSplat.LAYERS:
		sum += s.weight_at(layer, p)
	return sum


# --- splat ---------------------------------------------------------------------------------------------------

func test_resolution_follows_px_per_m_but_is_capped_by_max_px() -> void:
	var cfg := {"px_per_m": 2.0, "max_px": 640}
	assert_eq(TerrainSplat.resolution(Vector2(180, 120), cfg), Vector2i(360, 240), "a small map: 2 px / m")
	var big := TerrainSplat.resolution(Vector2(900, 600), cfg)
	assert_eq(big.x, 640, "a big map: at most max_px on the long side")
	assert_lt(abs(float(big.y) / float(big.x) - 600.0 / 900.0), 0.01, "the aspect ratio stays")


func test_decal_polygon_paints_its_layer_inside_and_nothing_outside() -> void:
	var s := TerrainSplat.rasterise(_test_map(), _terrain)
	assert_almost_eq(s.weight_at("field", Vector2(-50, 0)), 1.0, 0.01, "the middle of the field decal")
	assert_almost_eq(s.weight_at("grass", Vector2(-50, 0)), 0.0, 0.01, "no grass under it")
	assert_almost_eq(s.weight_at("field", Vector2(-50, -10)), 1.0, 0.01, "inside, away from the border")
	assert_almost_eq(s.weight_at("field", Vector2(-50 + 40, 0)), 0.0, 0.01, "well outside")
	assert_almost_eq(s.weight_at("grass", Vector2(-50 + 40, 0)), 1.0, 0.01, "grass is the rest")


func test_decal_border_is_soft_and_half_at_the_exact_edge() -> void:
	var s := TerrainSplat.rasterise(_test_map(), _terrain)
	var soft := float(_terrain["splat"]["edge_soft_m"])
	var edge_x := -50.0 + 20.0   # the east border of the 40 m wide field
	var at_edge := s.weight_at("field", Vector2(edge_x, 0))
	assert_between(at_edge, 0.35, 0.65, "half way at the polygon border (%f)" % at_edge)
	assert_gt(s.weight_at("field", Vector2(edge_x - soft * 0.8, 0)), 0.8, "mostly field just inside")
	assert_lt(s.weight_at("field", Vector2(edge_x + soft * 0.8, 0)), 0.2, "mostly grass just outside")
	assert_gt(s.weight_at("field", Vector2(edge_x - 0.5, 0)), s.weight_at("field", Vector2(edge_x + 0.5, 0)), "falls off outwards")


func test_lane_strip_is_road_with_a_dirt_margin() -> void:
	var s := TerrainSplat.rasterise(_test_map(), _terrain)
	var lane: Dictionary = _terrain["splat"]["lane"]
	var half := 6.0 * float(lane["road_frac"])   # the road is road_frac of the 12 m lane
	var soft := float(lane["soft_m"])
	var margin := float(lane["margin_m"])
	assert_almost_eq(s.weight_at("road", Vector2(0, 30)), 1.0, 0.01, "the centre line")
	assert_almost_eq(s.weight_at("road", Vector2(0, 30 + maxf(half - soft, 0.0))), 1.0, 0.02, "full road inside the soft edge")
	assert_almost_eq(s.weight_at("road", Vector2(0, 30 - 1)), 1.0, 0.01, "both sides")
	var on_edge := Vector2(0, 30 + half + 2.0)   # 2 m outside the road edge: mostly margin
	assert_lt(s.weight_at("road", on_edge), 0.25, "off the road")
	assert_gt(s.weight_at("dirt", on_edge), 0.2, "a dirt margin beside it")
	assert_almost_eq(s.weight_at("grass", Vector2(0, 30 + half + maxf(margin, soft) + 4)), 1.0, 0.01, "grass further out")
	assert_lt(s.weight_at("road", Vector2(0, 30 + half + 3.0)), s.weight_at("road", Vector2(0, 30 + half - 1.0)), "road thins out at its edge")
	assert_lt(half, 6.0, "the road is narrower than the lane it follows")


func test_water_depth_banks_and_cliff_scree() -> void:
	var s := TerrainSplat.rasterise(_test_map(), _terrain)
	var shore_v := float(_terrain["splat"]["water"]["shore_m"]) / float(_terrain["splat"]["water"]["deep_m"])
	assert_almost_eq(s.weight_at("water", Vector2(50, -20)), 1.0, 0.01, "deep in the middle of the river")
	assert_almost_eq(s.weight_at("water", Vector2(50 + 10, -20)), shore_v, 0.06, "the border of the river is the shore")
	assert_eq(s.weight_at("water", Vector2(50 + 14, -20)), 0.0, "dry land beyond")
	assert_almost_eq(s.weight_at("mud", Vector2(50 + 10 + 2, -20)), 0.8, 0.2, "a muddy bank at the water")
	assert_almost_eq(s.weight_at("mud", Vector2(50 + 10 + 30, -20)), 0.0, 0.01, "not further out")
	assert_almost_eq(s.weight_at("rock", Vector2(0, -35)), 1.0, 0.01, "rock under the cliff")
	assert_gt(s.weight_at("rock", Vector2(0, -35 - 10 - 2)), 0.4, "scree at the foot")
	assert_almost_eq(s.weight_at("rock", Vector2(0, -35 + 10 + 15)), 0.0, 0.01, "grass again further out")


func test_ford_is_shallow_water_capped_below_the_river() -> void:
	var s := TerrainSplat.rasterise(_test_map(), _terrain)
	var cap: float = _terrain["splat"]["decals"]["ford"]["water_depth"]
	var ford_w := s.weight_at("water", Vector2(50, 20))
	assert_almost_eq(ford_w, cap, 0.02, "a ford is shallow: the depth stays at its cap")
	assert_lt(ford_w, s.weight_at("water", Vector2(50, -20)), "shallower than the river")
	assert_gt(ford_w, 0.2, "but water")


func test_ground_weights_never_sum_above_one() -> void:
	var s := TerrainSplat.rasterise(_test_map(), _terrain)
	var worst := 0.0
	for x in range(-95, 96, 5):
		for z in range(-45, 46, 5):
			var sum := 0.0
			for layer in TerrainSplat.LAYERS:
				if layer != "grass":
					sum += s.weight_at(layer, Vector2(x, z))
			worst = maxf(worst, sum)
	assert_lte(worst, 1.0 + 0.02, "the seven painted layers are a partition of at most 1 (grass is the rest)")


func test_same_input_gives_identical_bytes() -> void:
	var s1 := TerrainSplat.rasterise(_test_map(), _terrain)
	var s2 := TerrainSplat.rasterise(_test_map(), _terrain)
	assert_eq(s1.a, s2.a, "picture A is identical")
	assert_eq(s1.b, s2.b, "picture B is identical")
	assert_eq(s1.size, s2.size)
	var img := s1.image_a()
	assert_eq(img.get_size(), Vector2i(s1.size.x, s1.size.y))
	assert_eq(img.get_format(), Image.FORMAT_RGBA8)


func test_every_shipped_map_rasterises_and_the_arena_is_plain_grass() -> void:
	for id in ["duel_arena", "skirmish_01", "lanes_01", "lanes_02", "lanes_03", "front_01"]:
		var map := _map(id)
		var s := TerrainSplat.rasterise(map, _terrain)
		assert_eq(s.a.size(), s.size.x * s.size.y * 4, id)
		assert_lte(maxi(s.size.x, s.size.y), int(_terrain["splat"]["max_px"]), id)
	var arena := TerrainSplat.rasterise(_map("duel_arena"), _terrain)
	assert_almost_eq(arena.weight_at("grass", Vector2.ZERO), 1.0, 0.001, "no data to paint: grass (the shader adds the dirt patches)")
	var front := TerrainSplat.rasterise(_map("front_01"), _terrain)
	assert_gt(front.weight_at("road", Vector2(0, 0)), 0.9, "the bridge / centre lane is road")
	assert_gt(front.weight_at("water", Vector2(0, -100)), 0.9, "the river")
	assert_almost_eq(front.weight_at("water", Vector2(0, 0)), 0.0, 0.01, "no water under the bridge")
	assert_gt(front.weight_at("water", Vector2(0, -200)), 0.2, "the ford")
	assert_gt(front.weight_at("forest", Vector2(-317, 258)), 0.9, "woods floor")


func test_terrain_view_builds_one_mesh_and_a_material() -> void:
	var tv: TerrainView = autofree(TerrainView.new())
	add_child(tv)
	var map := _map("skirmish_01")
	tv.build(map, _cfg)
	assert_eq(tv.get_child_count(), 1, "one mesh for the whole ground")
	var mi := tv.get_node("Terrain") as MeshInstance3D
	assert_eq(mi.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "the ground only receives shadows")
	var margin := float(_cfg["ground"]["outer_margin_m"])
	assert_almost_eq((mi.mesh as PlaneMesh).size.x, 180.0 + 2.0 * margin, 0.01, "covers the bounds and the margin")
	assert_not_null(tv.material.get_shader_parameter("splat_a"))
	assert_eq(tv.material.get_shader_parameter("layer_b").size(), 8)
	assert_gte(tv.build_ms, 0.0)


# --- cliffs --------------------------------------------------------------------------------------------------

func _cliffs(map: MapDef) -> Array[ObstacleDef]:
	var out: Array[ObstacleDef] = []
	for ob in map.obstacles:
		if ob.terrain == &"cliff":
			out.append(ob)
	return out


## Signed distance of [param p] outside the convex polygon (positive = outside).
func _outside(poly: ConvexPoly, p: Vector2) -> float:
	var d := -INF
	for e in poly.points.size():
		d = maxf(d, (p - poly.points[e]).dot(poly.normals[e]))
	return d


func test_cliff_mesh_never_leaves_the_footprint() -> void:
	var cfg: Dictionary = _cfg["map"]["cliff"]
	for id in ["lanes_01", "lanes_02", "lanes_03", "front_01"]:
		var cliffs := _cliffs(_map(id))
		assert_gt(cliffs.size(), 0, id)
		for ob in cliffs:
			var one: Array[ObstacleDef] = [ob]
			var mesh := CliffMesh.build(one, cfg)
			var v: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			assert_gt(v.size(), 20, ob.id)
			var worst := -INF
			var top := 0.0
			var low := INF
			for p in v:
				worst = maxf(worst, _outside(ob.poly, Vector2(p.x, p.z)))
				top = maxf(top, p.y)
				low = minf(low, p.y)
			assert_lte(worst, 0.0005, "%s: what you see is what blocks (nothing outside the polygon)" % ob.id)
			assert_almost_eq(low, 0.0, 1e-4, "%s stands on the ground" % ob.id)
			assert_between(top, ob.height_m - float(cfg["top_bump_m"]), ob.height_m + float(cfg["top_bump_m"]) + 0.01, "%s: the top is about its height" % ob.id)


func test_cliff_mesh_is_deterministic_and_seeded_by_the_id() -> void:
	var cfg: Dictionary = _cfg["map"]["cliff"]
	var map := _map("lanes_02")
	var cliffs := _cliffs(map)
	var m1 := CliffMesh.build(cliffs, cfg)
	var m2 := CliffMesh.build(cliffs, cfg)
	assert_eq(m1.surface_get_arrays(0)[Mesh.ARRAY_VERTEX], m2.surface_get_arrays(0)[Mesh.ARRAY_VERTEX], "same map -> same vertices")
	assert_eq(m1.surface_get_arrays(0)[Mesh.ARRAY_INDEX], m2.surface_get_arrays(0)[Mesh.ARRAY_INDEX])
	var other := ObstacleDef.new()   # the same shape under another id wears differently
	other.id = "other_ridge"
	other.poly = cliffs[0].poly
	other.height_m = cliffs[0].height_m
	var a: Array[ObstacleDef] = [cliffs[0]]
	var b: Array[ObstacleDef] = [other]
	assert_ne(CliffMesh.build(a, cfg).surface_get_arrays(0)[Mesh.ARRAY_VERTEX], CliffMesh.build(b, cfg).surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
	assert_null(CliffMesh.build([] as Array[ObstacleDef], cfg), "no cliffs, no mesh")


func test_cliff_sides_face_outwards_and_the_top_faces_up() -> void:
	var cfg: Dictionary = _cfg["map"]["cliff"]
	var ob := _cliffs(_map("lanes_01"))[0]
	var one: Array[ObstacleDef] = [ob]
	var arrays := CliffMesh.build(one, cfg).surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var up := 0
	var out_ok := 0
	var sides := 0
	for t in idx.size() / 3:
		var a := v[idx[t * 3]]
		var b := v[idx[t * 3 + 1]]
		var c := v[idx[t * 3 + 2]]
		var fn := (c - a).cross(b - a)   # Godot front face = clockwise: this is the front normal
		if fn.length() < 1e-6:
			continue
		fn = fn.normalized()
		if fn.y > 0.5:
			up += 1
		elif absf(fn.y) < 0.5:
			sides += 1
			var centre := (a + b + c) / 3.0
			var away := Vector2(centre.x, centre.z) - ob.poly.centroid
			if away.dot(Vector2(fn.x, fn.z)) > 0.0:
				out_ok += 1
	assert_gt(up, 10, "a top")
	assert_gt(sides, 40, "sides")
	assert_gte(float(out_ok) / float(sides), 0.85, "the side faces look away from the middle of the cliff")
	for k in n.size():
		assert_almost_eq(n[k].length(), 1.0, 0.01, "unit vertex normal %d" % k)


func test_cliff_inset_is_inward_only_and_capped() -> void:
	var cfg: Dictionary = _cfg["map"]["cliff"]
	var ob := _cliffs(_map("lanes_01"))[0]
	var noise := CliffMesh._noise_for(ob)
	var cap := minf(float(cfg["inset_max_m"]), float(cfg["inset_inner_frac"]) * CliffMesh._inner_radius(ob.poly))
	for i in 50:
		var p := ob.poly.points[i % ob.poly.points.size()].lerp(ob.poly.centroid, float(i) * 0.002)
		var d := CliffMesh.inset_at(p, float(i) * 0.25, ob, cfg, noise)
		assert_gte(d, 0.0, "never outwards")
		assert_lte(d, cap + 1e-5, "never more than the cap")


func test_cliff_faces_have_relief_not_a_straight_wall() -> void:
	var cfg: Dictionary = _cfg["map"]["cliff"]
	var ob := _cliffs(_map("lanes_02"))[0]
	var noise := CliffMesh._noise_for(ob)
	var lo := INF
	var hi := -INF
	var top_lo := INF
	var top_hi := -INF
	for i in 80:   # points along the long edge at the top and over the height at one spot
		var p := ob.poly.points[0].lerp(ob.poly.points[1], float(i) / 79.0)
		var top := CliffMesh.inset_at(p, ob.height_m, ob, cfg, noise)
		top_lo = minf(top_lo, top)
		top_hi = maxf(top_hi, top)
		var d := CliffMesh.inset_at(ob.poly.points[0].lerp(ob.poly.points[1], 0.5), ob.height_m * float(i) / 79.0, ob, cfg, noise)
		lo = minf(lo, d)
		hi = maxf(hi, d)
	assert_gt(hi - lo, 0.5, "the face steps in and out with height (batter + ledges): %.2f m" % (hi - lo))
	assert_gt(top_hi - top_lo, 0.4, "the top edge wanders along the wall: %.2f m" % (top_hi - top_lo))
	assert_gt(hi, lo + 0.1)


func test_map_view_draws_the_cliffs_of_a_map_as_one_mesh() -> void:
	var wv: WorldView = autofree(WorldView.new())
	add_child(wv)
	var map := _map("lanes_02")
	wv.build(map, _cfg)
	var cliffs := wv.map_view.get_node("Cliffs") as MeshInstance3D
	assert_not_null(cliffs)
	assert_true(cliffs.material_override is ShaderMaterial, "the rock shader")
	assert_eq(cliffs.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "cliffs cast shadows")
	for ob in _cliffs(map):
		assert_null(wv.map_view.get_node_or_null(NodePath(ob.id)), "no prism for %s" % ob.id)

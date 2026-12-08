extends GutTest
## The view of the lanes_03 v2 woods (ADR 0062, design/specs/art_style.md "Forest blocks and trees at real size"): where the trees of a `forest`
## obstacle stand ([ForestPlan]: deterministic, inside the part, apart, one wood across a shared edge), the kit items and the greybox of it, lone trees at
## a fixed kit scale, the forest floor of the splat and the validator of the new keys.

const CFG := {"props": ["tree_oak", "tree_poplar", "tree_pine"], "spacing_m": 6.0, "jitter_m": 1.6, "edge_spacing_m": 3.4, "edge_inset_m": 1.2,
	"canopy_reach_m": {"tree_oak": 2.4, "tree_poplar": 1.5, "tree_pine": 2.1}, "edge_reach_frac": 1.0, "edge_band_m": 3.4, "min_gap_m": 1.8, "scale_min": 0.8, "scale_max": 1.0}

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())


func _part(id: String, x0: float, z0: float, x1: float, z1: float, look: String = "forest") -> ObstacleDef:
	var ob := ObstacleDef.new()
	ob.id = id
	ob.look = look
	ob.high = true
	ob.height_m = 10.0
	ob.poly = ConvexPoly.from_points(PackedVector2Array([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)]))
	return ob


func _obs(list: Array) -> Array[ObstacleDef]:
	var out: Array[ObstacleDef] = []
	for o in list:
		out.append(o)
	return out


## Signed depth of [param p] inside [param poly] (m) from its nearest edge (negative = outside).
func _depth(poly: ConvexPoly, p: Vector2) -> float:
	var d := INF
	for e in poly.points.size():
		d = minf(d, -(p - poly.points[e]).dot(poly.normals[e]))
	return d


# --- placement ---

func test_the_wall_row_stands_a_canopy_inside_the_edge_so_the_canopy_ends_at_the_hit_box() -> void:
	assert_almost_eq(ForestPlan.wall_depth(CFG, 0.0, 1.0), 2.4 * 1.0, 1e-4, "an oak at full scale: its 2.4 m canopy half-width")
	assert_almost_eq(ForestPlan.wall_depth(CFG, 0.5, 0.0), 1.5 * 0.8, 1e-4, "a poplar at the smallest scale")
	assert_almost_eq(ForestPlan.wall_depth(CFG, 0.9, 1.0), 2.1, 1e-4, "a pine")
	var plain: Dictionary = CFG.duplicate()
	plain.erase("canopy_reach_m")
	assert_eq(ForestPlan.wall_depth(plain, 0.0, 0.5), float(CFG["edge_inset_m"]), "without the reach table: edge_inset_m")
	var part := _part("forest_a", 0, 0, 60, 40)
	var by_species: Dictionary = {}
	for t in ForestPlan.plan("m1", _obs([part]), CFG):
		if t.wall:
			var d := _depth(part.poly, t.pos)
			var want := ForestPlan.wall_depth(CFG, t.pick, t.size)
			assert_between(d, want - 0.26, want + 0.26, "a wall tree's canopy edge lies on the polygon edge (+-0.25 m)")
			by_species[int(t.pick * 3.0) % 3] = true
	assert_eq(by_species.size(), 3, "all three species stand in the wall row")


# --- placement ---------------------------------------------------------------------------------------------------

func test_forest_plan_is_deterministic_and_seeded_by_the_map() -> void:
	var parts := _obs([_part("forest_a", 0, 0, 40, 30)])
	var a := ForestPlan.plan("m1", parts, CFG)
	var b := ForestPlan.plan("m1", parts, CFG)
	assert_gt(a.size(), 20)
	assert_eq(a.size(), b.size())
	for i in a.size():
		assert_eq(a[i].pos, b[i].pos)
		assert_eq(a[i].yaw, b[i].yaw)
		assert_eq(a[i].pick, b[i].pick)
	var other := ForestPlan.plan("m2", parts, CFG)
	var same := 0
	for i in mini(a.size(), other.size()):
		if a[i].pos == other[i].pos:
			same += 1
	assert_lt(same, a.size() / 4, "another map id jitters the lattice differently")


func test_trees_stand_inside_their_part_and_the_wall_row_reads_as_a_wall() -> void:
	var part := _part("forest_a", 10, -20, 70, 25)
	var trees := ForestPlan.plan("m1", _obs([part]), CFG)
	var walls := 0
	var inner := 0
	for t in trees:
		var d := _depth(part.poly, t.pos)
		assert_gte(d, 1.5 * 0.8 - 0.25 - 1e-4, "a tree stands at least a poplar's canopy inside the polygon")
		if t.wall:
			walls += 1
			assert_lte(d, 2.4 + 0.25 + 1e-4, "the wall row hugs the edge: no deeper than an oak's canopy half-width")
		else:
			inner += 1
			assert_gte(d, float(CFG["edge_band_m"]) - 1e-4, "the lattice keeps out of the band the wall row owns")
		assert_eq(t.source, "forest_a")
	# 2 x (60 + 45) m of edge at 3.4 m: about 62 wall trees
	assert_between(walls, 50, 75, "a wall row all round (one tree per ~3.4 m)")
	# the inner 55 x 40 m at one tree per 36 m2 (jitter and gaps thin it a little)
	assert_between(inner, 45, 70, "the lattice: one tree per spacing^2")


func test_trees_keep_their_gap_and_the_variation_is_in_range() -> void:
	var trees := ForestPlan.plan("m1", _obs([_part("forest_a", 0, 0, 60, 40)]), CFG)
	var gap := float(CFG["min_gap_m"])
	for i in trees.size():
		assert_between(trees[i].pick, 0.0, 1.0)
		assert_between(ForestPlan.scale_of(trees[i], CFG), 0.8, 1.0)
		for j in range(i + 1, trees.size()):
			assert_gte(trees[i].pos.distance_to(trees[j].pos), gap - 1e-4, "no two trees closer than min_gap_m")


func test_parts_that_share_an_edge_are_one_wood() -> void:
	var left := _part("forest_a", 0, 0, 30, 30)
	var right := _part("forest_b", 30, 0, 60, 30)
	var whole := _part("forest_ab", 0, 0, 60, 30)
	var halves := ForestPlan.plan("m1", _obs([left, right]), CFG)
	var one := ForestPlan.plan("m1", _obs([whole]), CFG)
	var gap := float(CFG["min_gap_m"])
	var across := 0
	for t in halves:
		if absf(t.pos.x - 30.0) < 5.0 and t.pos.y > 5.0 and t.pos.y < 25.0:
			across += 1
			assert_false(t.wall, "no wall row along the shared edge")
	assert_gt(across, 4, "trees stand right up to the shared edge (no 2.6 m band and no wall row there)")
	for i in halves.size():
		for j in range(i + 1, halves.size()):
			assert_gte(halves[i].pos.distance_to(halves[j].pos), gap - 1e-4, "the gap holds across the shared edge")
	# the lattice trees away from the edges are the same as in the undivided block
	var lattice_one: Dictionary = {}
	for t in one:
		if not t.wall and _depth(whole.poly, t.pos) > 4.0:
			lattice_one[t.pos] = true
	var matched := 0
	for t in halves:
		if not t.wall and _depth(whole.poly, t.pos) > 4.0 and lattice_one.has(t.pos):
			matched += 1
	assert_eq(matched, lattice_one.size(), "the lattice is global: the split does not move a tree")
	assert_between(float(halves.size()) / float(one.size()), 0.9, 1.15, "about the same number of trees")


func test_a_part_that_only_touches_at_a_corner_keeps_its_own_wall() -> void:
	var a := _part("forest_a", 0, 0, 20, 20)
	var b := _part("forest_b", 20, 20, 40, 40)
	var trees := ForestPlan.plan("m1", _obs([a, b]), CFG)
	var walls_a := 0
	for t in trees:
		if t.source == "forest_a" and t.wall:
			walls_a += 1
	assert_gt(walls_a, 15, "a corner contact is no shared edge: wall row on every side")


func test_only_forest_obstacles_get_trees() -> void:
	var trees := ForestPlan.plan("m1", _obs([_part("rock", 0, 0, 30, 30, "rock"), _part("tree_1", 50, 0, 52, 2, "tree")]), CFG)
	assert_eq(trees.size(), 0)
	assert_eq(ForestPlan.plan("m1", _obs([]), CFG).size(), 0)


func test_a_part_too_small_for_a_wall_still_gets_a_tree() -> void:
	var tiny := _part("forest_t", 0, 0, 2.2, 2.2)
	var trees := ForestPlan.plan("m1", _obs([tiny]), CFG)
	assert_eq(trees.size(), 1, "never bare: one tree at the centre")
	assert_gte(_depth(tiny.poly, trees[0].pos), 0.0)
	var bare := _part("forest_b", 100.3, 100.3, 101.2, 101.2)   # between lattice points: the centroid fallback
	var alone := ForestPlan.plan("m1", _obs([bare]), CFG)
	assert_eq(alone.size(), 1)
	assert_eq(alone[0].pos, bare.poly.centroid)
	for t in trees:
		assert_gte(_depth(tiny.poly, t.pos), 0.0)


# --- the kit and the greybox ---------------------------------------------------------------------------------------

func test_kit_forest_items_are_trees_of_the_list_at_a_scale_in_range() -> void:
	var map := MapDef.from_dict("t", {"bounds": {"min": [-5, -5], "max": [100, 100]}, "team_size": 1, "lanes": [], "ground": [], "objectives": [], "starts": {},
		"obstacles": [{"id": "forest_a", "kind": "poly", "height": "high", "height_m": 10, "look": "forest",
			"points": [[0, 0], [40, 0], [40, 30], [0, 30]]}]}, SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	var props: Dictionary = {}
	for id: String in CFG["props"]:
		props[id] = KitProp.load_prop("res://assets/models/world/", id)
		assert_not_null(props[id], id)
	var items := KitPlan.forest_items(map, CFG, props)
	assert_eq(items.size(), ForestPlan.plan("t", map.obstacles, CFG).size())
	var seen: Dictionary = {}
	for it in items:
		assert_eq(it.role, "forest")
		assert_eq(it.source, "forest_a")
		assert_true((CFG["props"] as Array).has(it.prop))
		seen[it.prop] = true
		var s := it.xf.basis.get_scale()
		assert_between(s.x, 0.8 - 1e-4, 1.0 + 1e-4)
		assert_almost_eq(s.x, s.y, 1e-4)
		assert_eq(it.xf.origin.y, 0.0)
		assert_gte((props[it.prop] as KitProp).height * s.y, 0.0)
		assert_lte((props[it.prop] as KitProp).height * s.y, 10.0 + 1e-4, "never taller than the obstacle (10 m)")
	assert_eq(seen.size(), 3, "all three species show up in a wood")
	# and the same plan again
	var again := KitPlan.forest_items(map, CFG, props)
	for i in items.size():
		assert_eq(items[i].xf, again[i].xf)


func test_world_kit_draws_a_forest_without_prisms() -> void:
	var world: Dictionary = _db.view("world")
	var map := MapDef.from_dict("t", {"bounds": {"min": [-5, -5], "max": [100, 100]}, "team_size": 1, "lanes": [], "ground": [], "objectives": [], "starts": {},
		"obstacles": [{"id": "forest_a", "kind": "poly", "height": "high", "height_m": 10, "look": "forest", "points": [[0, 0], [40, 0], [40, 30], [0, 30]]},
			{"id": "forest_b", "kind": "poly", "height": "high", "height_m": 10, "look": "forest", "points": [[40, 0], [70, 0], [70, 30], [40, 30]]}]},
		SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	var mv: MapView = autofree(MapView.new())
	add_child(mv)
	mv.build(map, world["map"])
	assert_not_null(mv.kit)
	assert_gt(mv.kit.items.size(), 60)
	assert_true(mv.kit.covered.has("forest_a") and mv.kit.covered.has("forest_b"))
	assert_null(mv.get_node_or_null("Solid"), "no prism for a forest part")
	assert_null(mv.get_node_or_null("ForestCanopies"), "no greybox cones while the kit draws the wood")
	assert_gt(mv.kit.multimesh_count, 0)
	assert_lt(mv.kit.multimesh_count, 30, "instanced: a few MultiMeshes, not a node per tree")
	assert_eq(mv.kit.instance_count, mv.kit.items.size() * 2, "a trunk and a canopy per tree")


func test_greybox_forest_when_the_kit_is_off() -> void:
	var world: Dictionary = _db.view("world").duplicate(true)
	world["map"]["kit"]["enabled"] = false
	var map := MapDef.from_dict("t", {"bounds": {"min": [-5, -5], "max": [100, 100]}, "team_size": 1, "lanes": [], "ground": [], "objectives": [], "starts": {},
		"obstacles": [{"id": "forest_a", "kind": "poly", "height": "high", "height_m": 10, "look": "forest", "points": [[0, 0], [40, 0], [40, 30], [0, 30]]},
			{"id": "tree_1", "kind": "box", "height": "high", "height_m": 10, "look": "tree", "center": [60, 60], "size": [2, 2], "heading_deg": 0}]},
		SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	var mv: MapView = autofree(MapView.new())
	add_child(mv)
	mv.build(map, world["map"])
	assert_null(mv.kit)
	var canopies := mv.get_node("ForestCanopies") as MultiMeshInstance3D
	assert_eq(canopies.multimesh.instance_count, ForestPlan.plan("t", map.obstacles, world["map"]["kit"]["looks"]["forest"]).size())
	assert_eq((mv.get_node("Canopies") as MultiMeshInstance3D).multimesh.instance_count, 1, "the lone tree is one cone (its real size is checked by eye: the headless renderer does not keep instance transforms)")


# --- lone trees at a fixed kit scale -------------------------------------------------------------------------------

func test_lone_tree_scale_is_fixed_not_fitted_to_the_box() -> void:
	var kit: Dictionary = _db.view("world")["map"]["kit"]
	var rule: Dictionary = kit["looks"]["tree"]
	assert_eq(rule["scale_from"], "fixed")
	var prop := KitProp.load_prop(kit["dir"], "tree_oak")
	for size in [2.0, 4.0]:
		var ob := _part("tree_x1", 0, 0, size, size, "tree")
		var xf := KitPlan.scatter_xf(ob, prop, kit)
		var s := xf.basis.get_scale()
		assert_between(s.x, float(rule["scale_min"]) - 1e-4, float(rule["scale_max"]) + 1e-4, "box %s" % size)
		assert_almost_eq(s.x, s.y, 1e-4)
		assert_almost_eq(xf.origin.x, size * 0.5, 1e-4)
		assert_almost_eq(xf.origin.z, size * 0.5, 1e-4)
		assert_lte(prop.height * s.y, ob.height_m + 1e-4, "never above its hit obstacle")
	var small := KitPlan.scatter_xf(_part("tree_x1", 0, 0, 2, 2, "tree"), prop, kit).basis.get_scale().x
	var big := KitPlan.scatter_xf(_part("tree_x1", 0, 0, 4, 4, "tree"), prop, kit).basis.get_scale().x
	assert_eq(small, big, "the same id gives the same scale whatever the box")
	var fitted: Dictionary = kit.duplicate(true)
	fitted["looks"]["tree"].erase("scale_from")
	var shrunk := KitPlan.scatter_xf(_part("tree_x1", 0, 0, 2, 2, "tree"), prop, fitted).basis.get_scale().x
	assert_lt(shrunk, small * 0.7, "without the switch a 2 m box shrinks the tree to its footprint")


# --- the forest floor of the splat --------------------------------------------------------------------------------

func test_splat_paints_the_forest_floor_under_forest_parts_without_a_seam() -> void:
	var world: Dictionary = _db.view("world")
	var map := MapDef.from_dict("t", {"bounds": {"min": [0, 0], "max": [120, 60]}, "team_size": 1, "lanes": [], "ground": [], "objectives": [], "starts": {},
		"obstacles": [{"id": "forest_a", "kind": "poly", "height": "high", "height_m": 10, "look": "forest", "points": [[20, 10], [50, 10], [50, 50], [20, 50]]},
			{"id": "forest_b", "kind": "poly", "height": "high", "height_m": 10, "look": "forest", "points": [[50, 10], [80, 10], [80, 50], [50, 50]]}]},
		SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	var splat := TerrainSplat.rasterise(map, world["map"]["terrain"])
	assert_gt(splat.weight_at("forest", Vector2(35, 30)), 0.95, "inside a part")
	assert_gt(splat.weight_at("forest", Vector2(50, 30)), 0.95, "on the shared edge: no seam of grass between the parts")
	assert_gt(splat.weight_at("forest", Vector2(80.5, 30)), 0.45, "the floor reaches a little past the outer edge (the canopy overhangs it)")
	assert_lt(splat.weight_at("forest", Vector2(100, 30)), 0.02, "none far away")
	var plain: Dictionary = world["map"]["terrain"].duplicate(true)
	(plain["splat"] as Dictionary).erase("obstacle_decals")
	assert_lt(TerrainSplat.rasterise(map, plain).weight_at("forest", Vector2(35, 30)), 0.02, "without the config no floor")
	var g := TerrainSplat.grown(map.obstacles[0].poly, 1.0)
	assert_almost_eq(g.min_pt.x, 19.0, 1e-3)
	assert_almost_eq(g.max_pt.y, 51.0, 1e-3)
	assert_eq(TerrainSplat.grown(map.obstacles[0].poly, 0.0), map.obstacles[0].poly)


# --- the validator ------------------------------------------------------------------------------------------------

## The validator's errors for the live data with `view/world.json` edited by [param edit].
func _errors_of(edit: Callable) -> PackedStringArray:
	return EconomyTestUtil.edited_load(func(files: Dictionary) -> void: edit.call(files["view/world.json"]))["errors"]


func test_validator_rejects_bad_forest_and_fixed_tree_keys() -> void:
	var good := _errors_of(func(_w: Dictionary) -> void: pass)
	assert_false(_has(good, "forest") or _has(good, "map.tree") or _has(good, "obstacle_decals"), "the shipped view keys are valid: %s" % [good])
	var gap := _errors_of(func(w: Dictionary) -> void: w["map"]["kit"]["looks"]["forest"]["min_gap_m"] = 3.0)
	assert_true(_has(gap, "min_gap_m"), "a gap above 2 m would escape the view's gap check")
	var jitter := _errors_of(func(w: Dictionary) -> void: w["map"]["kit"]["looks"]["forest"]["jitter_m"] = 3.0)
	assert_true(_has(jitter, "jitter_m"))
	var scale := _errors_of(func(w: Dictionary) -> void: w["map"]["kit"]["looks"]["forest"]["scale_min"] = 1.5)
	assert_true(_has(scale, "scale_max"))
	var fixed := _errors_of(func(w: Dictionary) -> void: w["map"]["tree"].erase("fixed"))
	assert_true(_has(fixed, "map.tree.fixed"))
	var prop := _errors_of(func(w: Dictionary) -> void: w["map"]["kit"]["looks"]["forest"]["props"] = ["tree_nope"])
	assert_true(_has(prop, "tree_nope"))
	var decal := _errors_of(func(w: Dictionary) -> void: w["map"]["terrain"]["splat"]["obstacle_decals"]["forest"]["layer"] = "grass")
	assert_true(_has(decal, "obstacle_decals.forest.layer"))
	var look := _errors_of(func(w: Dictionary) -> void: w["map"]["terrain"]["splat"]["obstacle_decals"]["nonsense"] = {"layer": "forest", "strength": 1.0})
	assert_true(_has(look, "obstacle_decals.nonsense"))


func _has(errors: PackedStringArray, needle: String) -> bool:
	for e in errors:
		if e.contains(needle):
			return true
	return false

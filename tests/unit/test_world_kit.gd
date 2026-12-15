extends GutTest
## The world kit on the maps ([KitPlan], [KitProp], [WorldKitView]): deterministic selection by look / aspect / id hash, props that fit
## their obstacle exactly ("what you see is what blocks"), tiles in whole segments, dressing only on free ground, instancing and the
## fair-view material split. Needs the glbs of assets/models/world imported.

const MAPS: Array[String] = ["duel_arena", "skirmish_01", "lanes_01", "lanes_02", "lanes_03", "front_01"]
const TOL := 0.02

var _db: DataDB
var _cfg: Dictionary
var _props: Dictionary = {}


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	_cfg = _db.view("world")["map"]
	for id: String in _cfg["kit"]["props"]:
		_props[id] = KitProp.load_prop(_cfg["kit"]["dir"], id)
		assert_not_null(_props[id], id)


func _map(id: String) -> MapDef:
	return MapDef.from_dict(id, _db.map(id), SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))


func _plan(id: String) -> Array[KitPlan.Item]:
	return KitPlan.plan(_map(id), _cfg, _props, KitPlan.overrides(_db.map(id)))


## Signed distance of [param p] outside the convex polygon (> 0 = outside).
func _out(poly: ConvexPoly, p: Vector2) -> float:
	var d := -INF
	for e in poly.points.size():
		d = maxf(d, (p - poly.points[e]).dot(poly.normals[e]))
	return d


## The eight corners of every live part's local box, in the world, for the item.
func _corners(it: KitPlan.Item) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var prop: KitProp = _props[it.prop]
	for part in prop.parts:
		if not bool(part["visible"]):
			continue
		var b: AABB = (part["mesh"] as Mesh).get_aabb()
		var xf := it.xf * (part["xform"] as Transform3D)
		for i in 8:
			out.append(xf * b.get_endpoint(i))
	return out


# --- selection ---------------------------------------------------------------------------------------------------

func test_plan_is_deterministic() -> void:
	for id in MAPS:
		var a := _plan(id)
		var b := _plan(id)
		assert_eq(a.size(), b.size(), id)
		for i in a.size():
			assert_eq(a[i].prop, b[i].prop, "%s item %d" % [id, i])
			assert_eq(a[i].xf, b[i].xf, "%s item %d" % [id, i])
			assert_eq(a[i].source, b[i].source)


func test_every_kit_look_of_the_maps_is_drawn_by_the_kit() -> void:
	for id in ["skirmish_01", "lanes_01", "lanes_02", "lanes_03", "front_01"]:
		var map := _map(id)
		var drawn: Dictionary = {}
		for it in _plan(id):
			drawn[it.source] = true
		for ob in map.obstacles:
			if ob.terrain == &"cliff" or not (_cfg["kit"]["looks"] as Dictionary).has(ob.look):
				continue
			assert_true(drawn.has(ob.id), "%s: %s (%s) has a kit prop" % [id, ob.id, ob.look])


func test_house_variants_follow_the_box_aspect_and_barns_the_shed_rule() -> void:
	var rule: Dictionary = _cfg["kit"]["looks"]["house"]
	var ruins := 0
	var houses := 0
	for id in ["skirmish_01", "lanes_01", "lanes_02", "lanes_03", "front_01"]:
		var map := _map(id)
		var picked: Dictionary = {}
		for it in _plan(id):
			picked[it.source] = it.prop
		for ob in map.obstacles:
			if ob.look == "house":
				houses += 1
				var p: String = picked[ob.id]
				if p == "house_ruin":
					ruins += 1
					continue
				var e := KitPlan.box_extents(ob.poly)
				var a := maxf(e.x, e.y) / minf(e.x, e.y)
				var best := INF
				var miss := INF
				for v: String in rule["variants"]:
					var fp: Vector2 = (_props[v] as KitProp).footprint
					var m := absf(log(a / (maxf(fp.x, fp.y) / minf(fp.x, fp.y))))
					best = minf(best, m)
					if v == p:
						miss = m
				assert_true((rule["variants"] as Array).has(p), "%s %s: %s" % [id, ob.id, p])
				assert_lte(miss, best + float(rule["slack"]) + 1e-6, "%s %s: %s is a near-best aspect for %.2f" % [id, ob.id, p, a])
			elif ob.look == "barn":
				var e2 := KitPlan.box_extents(ob.poly)
				var narrow := maxf(e2.x, e2.y) / minf(e2.x, e2.y) > float(_cfg["kit"]["looks"]["barn"]["narrow_aspect"])
				assert_eq(picked[ob.id], "barn_shed" if narrow else "barn", "%s %s" % [id, ob.id])
			elif ob.look == "wall":
				if ob.high:
					assert_eq(picked[ob.id], "wall_stone_high", ob.id)
				else:
					assert_true(["wall_stone_low", "fence_wood_low"].has(picked[ob.id]), ob.id)
			elif ob.look == "tree":
				assert_true(["tree_oak", "tree_poplar", "tree_pine"].has(picked[ob.id]), ob.id)
	assert_gt(houses, 20)
	assert_between(float(ruins) / float(houses), 0.03, 0.35, "about ruin_share of the houses are ruins (%d / %d)" % [ruins, houses])


func test_prop_override_forces_a_variant() -> void:
	var map := _map("skirmish_01")
	var base := KitPlan.plan(map, _cfg, _props, {})
	var forced := KitPlan.plan(map, _cfg, _props, {"house_w3": "house_c"})
	var was := ""
	var now := ""
	for it in base:
		if it.source == "house_w3":
			was = it.prop
	for it in forced:
		if it.source == "house_w3":
			now = it.prop
	assert_eq(now, "house_c")
	assert_eq(KitPlan.overrides({"obstacles": [{"id": "a", "prop": "barn"}, {"id": "b"}]}).props, {"a": "barn"})
	assert_true(was != "" and base.size() == forced.size())


# --- fitting -----------------------------------------------------------------------------------------------------

func test_blocking_props_never_leave_their_obstacle() -> void:
	for id in MAPS:
		var map := _map(id)
		var by_id: Dictionary = {}
		for ob in map.obstacles:
			by_id[ob.id] = ob
		var checked := 0
		for it in _plan(id):
			if it.role not in ["stretch", "tile", "scatter"]:
				continue
			var ob: ObstacleDef = by_id[it.source]
			var tree := it.role == "scatter"
			var circ := 0.0
			for q in ob.poly.points:
				circ = maxf(circ, q.distance_to(ob.poly.centroid))
			for c in _corners(it):
				if tree:   # a tree has its own size (ADR 0062: `looks.tree.scale_from` fixed): the canopy stays inside its own box round the trunk
					var reach := (_props[it.prop] as KitProp).canopy_radius_m * it.xf.basis.get_scale().x * 1.45 + TOL
					assert_lte(Vector2(c.x, c.z).distance_to(ob.poly.centroid), reach, "%s %s radius" % [id, it.source])
				else:
					# a fence yields to a hull (no collider of its own weight) and is drawn at least `min_thickness_m` thick so it reads at the play camera: it may overhang its thin box
					var slack := maxf(float(_cfg["kit"]["props"][it.prop].get("min_thickness_m", 0.0)) - minf(ob.poly.points[0].distance_to(ob.poly.points[1]), ob.poly.points[1].distance_to(ob.poly.points[2])), 0.0) * 0.5
					assert_lte(_out(ob.poly, Vector2(c.x, c.z)), TOL + slack, "%s %s (%s) inside its box" % [id, it.source, it.prop])
				assert_lte(c.y, ob.height_m + TOL, "%s %s (%s) below height_m" % [id, it.source, it.prop])
				assert_gte(c.y, -TOL, "%s %s above the ground" % [id, it.source])
			checked += 1
		assert_gt(checked, 10 if id != "duel_arena" else -1, id)


func test_trees_are_drawn_at_the_kits_own_scale_and_never_above_their_obstacle() -> void:
	var rule: Dictionary = _cfg["kit"]["looks"]["tree"]
	assert_eq(rule["scale_from"], "fixed", "ADR 0062: a lone tree is a real tree whatever its box (the hit box is the trunk)")
	for id in ["front_01", "lanes_03", "lanes_02"]:
		var map := _map(id)
		var by_id: Dictionary = {}
		for ob in map.obstacles:
			by_id[ob.id] = ob
		var n := 0
		for it in _plan(id):
			if it.role != "scatter":
				continue
			var ob: ObstacleDef = by_id[it.source]
			var prop: KitProp = _props[it.prop]
			var s := it.xf.basis.get_scale().x
			if ob.tree_prop != "":   # round 3: the generator's own prop and scale (sim height_m = 10 x scale): sim and view draw the same tree
				assert_eq(it.prop, ob.tree_prop, "%s prop" % it.source)
				assert_almost_eq(s, ob.tree_scale, 1e-4, "%s scale is the data's" % it.source)
				assert_almost_eq(prop.height * s, ob.height_m, 0.05, "%s drawn as tall as the sim box" % it.source)
			else:
				assert_between(s, float(rule["scale_min"]) - 1e-4, float(rule["scale_max"]) + 1e-4, "%s scale" % it.source)
			assert_lte(prop.height * s, ob.height_m + TOL, "%s not above the obstacle" % it.source)
			assert_almost_eq(it.xf.origin.x, ob.poly.centroid.x, 0.01)
			assert_almost_eq(it.xf.origin.z, ob.poly.centroid.y, 0.01)
			n += 1
		assert_gt(n, 5, id)


func test_tiles_are_whole_segments_that_add_up_to_the_obstacle() -> void:
	var map := _map("front_01")
	var checked := 0
	for ob in map.obstacles:
		if ob.look != "hedge" and ob.look != "wall" and ob.look != "bridge_rail":
			continue
		var segs: Array[KitPlan.Item] = []
		for it in _plan("front_01"):
			if it.source == ob.id:
				segs.append(it)
		var prop: KitProp = _props[segs[0].prop]
		var e := KitPlan.box_extents(ob.poly)
		var length := maxf(e.x, e.y)
		assert_eq(segs.size(), maxi(int(round(length / prop.segment_m)), 1), "%s: n = round(length / segment)" % ob.id)
		var sum := 0.0
		for it in segs:
			assert_eq(it.role, "tile")
			assert_eq(it.prop, segs[0].prop, "one prop along a run")
			sum += prop.footprint.x * it.xf.basis.x.length()
			assert_almost_eq(it.xf.basis.y.length() * prop.height, ob.height_m, 1e-3, "%s height" % ob.id)
		assert_almost_eq(sum, length, 1e-3, "%s: the segments add up to the length" % ob.id)
		checked += 1
	assert_gt(checked, 30)


func test_stretch_scales_each_axis_to_the_box() -> void:
	var map := _map("lanes_01")
	var hq: ObstacleDef = null
	for ob in map.obstacles:
		if ob.id == "hq_w":
			hq = ob
	for it in _plan("lanes_01"):
		if it.source == "hq_w":
			var prop: KitProp = _props["hq"]
			assert_almost_eq(prop.footprint.x * it.xf.basis.x.length(), 12.0, 1e-3, "x scaled to the 12 m box")
			assert_almost_eq(prop.footprint.y * it.xf.basis.z.length(), 12.0, 1e-3, "z scaled to the 12 m box")
			assert_almost_eq(prop.height * it.xf.basis.y.length(), hq.height_m, 1e-3, "y scaled to height_m")
			assert_almost_eq(it.xf.origin.x, hq.poly.centroid.x, 1e-3)
			assert_gt(it.xf.basis.determinant(), 0.0, "a proper rotation, not mirrored")


func test_bridge_deck_covers_the_decal_and_rails() -> void:
	var found := 0
	for it in _plan("front_01"):
		if it.role == "deck":
			var prop: KitProp = _props[it.prop]
			assert_almost_eq(prop.footprint.x * it.xf.basis.x.length(), 28.0, 1e-3)
			assert_almost_eq(prop.footprint.y * it.xf.basis.z.length(), 16.0 + float(_cfg["kit"]["deck"]["extra_width_m"]), 1e-3)
			assert_lt(prop.height * it.xf.basis.y.length(), 0.5, "flat: a tank does not sink")
			found += 1
	assert_eq(found, 1)


# --- dressing ----------------------------------------------------------------------------------------------------

func test_clutter_stays_on_free_ground() -> void:
	var total := 0
	for id in ["skirmish_01", "lanes_01", "lanes_02", "lanes_03", "front_01"]:
		var map := _map(id)
		var free := KitPlan.free_space(map, _cfg["kit"])
		for it in _plan(id):
			if it.role != "clutter":
				continue
			total += 1
			var p := Vector2(it.xf.origin.x, it.xf.origin.z)
			assert_true(free.clear(p, it.radius), "%s: %s at %s is on free ground" % [id, it.prop, p])
			for ob in map.obstacles:
				assert_gt(_out(ob.poly, p), it.radius, "%s %s outside %s" % [id, it.prop, ob.id])
			for lane in map.lanes:
				assert_gt(Free_lane(lane, p), lane.width_m * 0.5 + it.radius, "%s %s off lane %s" % [id, it.prop, lane.id])
			for o in map.objectives:
				assert_gt(o.pos.distance_to(p), o.radius_m + it.radius, "%s %s outside ring %s" % [id, it.prop, o.id])
			for w in map.water:
				assert_gt(_out(w.poly, p), it.radius, "%s %s off the water" % [id, it.prop])
	assert_gt(total, 20, "sparse but there")


func Free_lane(lane: LaneDef, p: Vector2) -> float:
	return KitPlan.Free._lane_dist(lane.points, p)


func test_clutter_is_sparse() -> void:
	for id in ["lanes_01", "front_01"]:
		var n := 0
		for it in _plan(id):
			if it.role == "clutter":
				n += 1
		var map := _map(id)
		var area := (map.bounds_max.x - map.bounds_min.x) * (map.bounds_max.y - map.bounds_min.y)
		assert_lt(float(n) / (area / 10000.0), 3.0, "%s: at most 3 pieces per hectare (%d)" % [id, n])


func test_cliff_rocks_sit_inside_the_cliff_footprint_and_not_far_above() -> void:
	var rocks := 0
	# the top rocks only: the default look's `groups` dress the foot on purpose (outside the footprint; tests/unit/test_cliff_look.gd)
	var cfg: Dictionary = (_cfg as Dictionary).duplicate(true)
	cfg["kit"]["cliff_rocks"]["groups"] = []
	for id in ["lanes_01", "lanes_02", "lanes_03", "front_01"]:
		var map := _map(id)
		var by_id: Dictionary = {}
		for ob in map.obstacles:
			by_id[ob.id] = ob
		for it in KitPlan.plan(map, cfg, _props, KitPlan.overrides(_db.map(id))):
			if it.role != "rock":
				continue
			rocks += 1
			var ob: ObstacleDef = by_id[it.source]
			assert_eq(ob.terrain, &"cliff")
			for c in _corners(it):
				assert_lte(_out(ob.poly, Vector2(c.x, c.z)), -minf(float(_cfg["cliff"]["inset_max_m"]), float(_cfg["cliff"]["inset_inner_frac"]) * CliffMesh._inner_radius(ob.poly)) + TOL, "%s %s inside the cliff, clear of its worn edge" % [id, it.source])
				# the island's visual height (the default look varies it per island) plus the top's bump, dome and tilt
				var top: float = CliffMesh.visual_height(ob, _cfg["cliff"]) + float(_cfg["cliff"]["top_bump_m"]) + float(_cfg["cliff"].get("top_dome_m", 0.0)) \
						+ float(_cfg["cliff"].get("top_tilt_m", 0.0))
				assert_lte(c.y, top + float(_cfg["kit"]["cliff_rocks"]["max_above_m"]) + TOL, "%s rock height" % id)
	assert_gt(rocks, 10)


# --- drawing -----------------------------------------------------------------------------------------------------

func test_kit_view_instances_by_prop_part_and_cell() -> void:
	var map := _map("front_01")
	var wv: WorldView = autofree(WorldView.new())
	add_child(wv)
	wv.build(map, _db.view("world"))
	var kit := wv.map_view.kit
	assert_gt(kit.multimesh_count, 10)
	assert_lt(kit.multimesh_count, 300)
	var counted := 0
	for ch in kit.get_children():
		var m := ch as MultiMeshInstance3D
		if m == null:
			continue
		counted += m.multimesh.instance_count
		assert_eq(m.get_class(), "MultiMeshInstance3D")
	assert_eq(counted, kit.instance_count)
	assert_eq(kit.structures.size(), 2 + 6, "2 HQs and 6 depots are individual nodes")
	var shadows_ok := true
	for ch in kit.get_children():
		var m := ch as MultiMeshInstance3D
		if m == null:
			continue
		var clutter := m.name.contains("crate_stack") or m.name.contains("telegraph") or m.name.contains("fuel_drums") or m.name.contains("hay_bales") or m.name.contains("cart_wreck") or m.name.contains("bridge_deck")
		if clutter != (m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF):
			shadows_ok = false
		if clutter and not m.name.contains("deck"):
			assert_gt(m.visibility_range_end, 0.0, "%s ends at a distance" % m.name)
	assert_true(shadows_ok, "shadows on for buildings, walls, trees, rocks; off for clutter and the deck")


func test_maps_without_obstacle_looks_have_no_kit_items() -> void:
	assert_eq(_plan("duel_arena").size(), 0, "the arena keeps its plain prisms")

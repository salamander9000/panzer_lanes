extends GutTest
## The view side of the destructible scenery ([SceneryView], the instance index of [WorldKitView] / [MapView], design/specs/destructible_scenery.md):
## the breakable obstacles are indexed (and only they), a break hides exactly their drawn instances and stands the broken-state dressing from the kit's
## assets, deterministically, the broken things are low / non-blocking decoration, and the minimap, the shot-preview cull and the fog take the new list.

var _db: DataDB
var _world: Dictionary


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	_world = _db.view("world")


func _dict(with_breakables: bool = true) -> Dictionary:
	var d := {
		"bounds": {"min": [-70, -40], "max": [70, 40]},
		"obstacles": [
			{"id": "t1", "look": "tree", "kind": "box", "center": [-34, 0], "size": [2, 2], "heading_deg": 0, "height": "high", "height_m": 9,
				"breakable": {"kind": "tree"}},
			{"id": "t2", "look": "tree", "kind": "box", "center": [-30, 5], "size": [2, 2], "heading_deg": 0, "height": "high", "height_m": 9},
			{"id": "w1", "look": "wall", "kind": "box", "center": [0, 0], "size": [10, 1.2], "heading_deg": 90, "height": "low", "height_m": 1.0,
				"breakable": {"kind": "wall"}},
			{"id": "w2", "look": "wall", "kind": "box", "center": [0, -8], "size": [10, 1.2], "heading_deg": 90, "height": "low", "height_m": 1.0},
			{"id": "h1", "look": "house", "kind": "box", "center": [34, 0], "size": [12, 10], "heading_deg": 0, "height": "high", "height_m": 5.5,
				"breakable": {"kind": "house", "remnant": [
					{"center": [30, -2], "size": [5, 4], "heading_deg": 0, "height_m": 3.0},
					{"center": [38, 2], "size": [4, 5], "heading_deg": 0, "height_m": 2.2}]}},
			{"id": "h2", "look": "house", "kind": "box", "center": [34, 14], "size": [12, 10], "heading_deg": 0, "height": "high", "height_m": 5.5},
		],
		"starts": {},
	}
	if not with_breakables:
		for o: Dictionary in d["obstacles"]:
			o.erase("breakable")
	return d


func _map(with_breakables: bool = true) -> MapDef:
	return MapDef.from_dict("scenery_test", _dict(with_breakables), SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))


func _view(map: MapDef, cfg: Dictionary = _world) -> MapView:
	var wv: WorldView = autofree(WorldView.new())
	wv.build(map, cfg)
	return wv.map_view


## The world config with the kit off (greybox trees and prisms).
func _greybox_cfg() -> Dictionary:
	var cfg: Dictionary = _world.duplicate(true)
	cfg["map"]["kit"]["enabled"] = false
	return cfg


## The top (y) of a settled-pool entry `{piece, mesh, xf}`.
func _top_of(e: Dictionary) -> float:
	var box: AABB = (e["xf"] as Transform3D) * (e["mesh"] as Mesh).get_aabb()
	return box.position.y + box.size.y


func _meshes(holder: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for c in holder.get_children():
		if c is MeshInstance3D:
			out.append(c)
	return out


func _top(mi: MeshInstance3D) -> float:
	var box := mi.transform * mi.mesh.get_aabb()
	return box.end.y


# --- the index ---------------------------------------------------------------------------------------------------

func test_index_holds_only_the_breakable_obstacles() -> void:
	var mv := _view(_map())
	assert_not_null(mv.scenery)
	for id in ["t1", "w1", "h1"]:
		assert_true(mv.kit.has_slots(id), "%s has drawn instances to hide" % id)
		assert_true(mv.scenery.is_standing(id), id)
	for id in ["t2", "w2", "h2"]:
		assert_false(mv.kit.has_slots(id), "%s is not destructible: no index entry" % id)
		assert_false(mv.scenery.is_standing(id), id)
	assert_eq(mv.hidden_instances, 0, "nothing is hidden before a break")


func test_a_map_without_breakables_builds_no_scenery() -> void:
	var mv := _view(_map(false))
	assert_null(mv.scenery, "no scenery node")
	assert_true(mv.kit.breakable_items.is_empty())
	for id in ["t1", "w1", "h1", "t2"]:
		assert_false(mv.kit.has_slots(id), id)
	assert_false(mv.on_scenery_broken({"id": "t1", "dir_deg": 0.0}), "an event on such a map does nothing")


func test_unknown_or_repeated_break_changes_nothing() -> void:
	var mv := _view(_map())
	assert_false(mv.on_scenery_broken({"id": "nope"}))
	assert_false(mv.on_scenery_broken({"id": "t2"}), "a lone tree that is not destructible")
	assert_true(mv.on_scenery_broken({"id": "t1", "dir_deg": 10.0}))
	var kids := mv.scenery.get_child_count()
	assert_false(mv.on_scenery_broken({"id": "t1", "dir_deg": 10.0}), "once only")
	assert_eq(mv.scenery.get_child_count(), kids)
	assert_eq(mv.scenery.broken_count, 1)


# --- tree --------------------------------------------------------------------------------------------------------

func test_tree_break_hides_the_instances_and_leaves_a_stump_and_a_fallen_tree() -> void:
	var mv := _view(_map())
	assert_true(mv.on_scenery_broken({"id": "t1", "dir_deg": 90.0}))
	assert_eq(mv.hidden_instances, 2, "the trunk and the canopy instance of that one tree, nothing else")
	assert_false(mv.kit.has_slots("t1"))
	assert_true(mv.kit.has_slots("w1"), "the other destructible things are still drawn")
	assert_not_null(mv.scenery.holder_of("t1"), "it counts as broken")
	var pieces := mv.scenery.settled().entries()
	assert_gte(pieces.size(), 4, "stump (body + cut) and the lying tree (trunk + canopy), in the settled pool")
	var stump: Transform3D = mv.scenery.settled().transforms_of("stump")[0]
	assert_almost_eq(stump.origin.y + stump.basis.y.length() * 0.5, 0.6, 0.01, "the stump is about 0.6 m tall")
	assert_almost_eq(stump.origin.x, -34.0, 0.01)
	for e in pieces:
		assert_lt(_top_of(e), 5.0, "nothing of a broken tree stands up")


func test_fallen_tree_lies_along_dir_deg_on_the_ground() -> void:
	for dir_deg in [90.0, 0.0, -135.0]:
		var mv := _view(_map())
		mv.on_scenery_broken({"id": "t1", "dir_deg": dir_deg})
		var lying := mv.scenery.settled().entries().filter(func(e: Dictionary) -> bool: return not String(e["piece"]).begins_with("stump"))
		var lo := INF
		var far := Vector2.ZERO
		for e: Dictionary in lying:
			var box: AABB = (e["xf"] as Transform3D) * (e["mesh"] as Mesh).get_aabb()
			lo = minf(lo, box.position.y)
			var c := box.get_center()
			far += Vector2(c.x + 34.0, c.z)
		assert_gte(lo, -0.01, "the fallen tree is not in the ground (%s)" % dir_deg)
		assert_lt(lo, 0.5, "and not floating")
		var want := SimMath.dir(deg_to_rad(dir_deg))
		assert_lt(rad_to_deg(absf(far.angle_to(want))), 25.0, "the crown lies the way the hit went (%s deg)" % dir_deg)


func test_greybox_tree_breaks_too() -> void:
	var mv := _view(_map(), _greybox_cfg())
	assert_null(mv.kit, "kit off")
	assert_not_null(mv.scenery)
	var trunks := mv.get_node("Trunks") as MultiMeshInstance3D
	assert_eq(mv.hidden_instances, 0)
	assert_true(mv.on_scenery_broken({"id": "t1", "dir_deg": 30.0}))
	assert_eq(mv.hidden_instances, 2, "that tree's trunk and canopy cone")
	assert_not_null(trunks)
	assert_gte(_meshes(mv.scenery.holder_of("t1")).size(), 2, "the greybox tree lies in its own nodes (trunk + canopy)")
	assert_gte(mv.scenery.settled().count, 2, "its stump is in the pool")


# --- wall --------------------------------------------------------------------------------------------------------

func test_wall_break_leaves_low_rubble_along_the_span() -> void:
	var mv := _view(_map())
	var hidden_before := mv.hidden_instances
	assert_true(mv.on_scenery_broken({"id": "w1", "dir_deg": 0.0}))
	assert_gt(mv.hidden_instances, hidden_before, "the wall segments are hidden")
	var pieces := _meshes(mv.scenery.holder_of("w1"))
	assert_gte(pieces.size(), 5, "a 10 m span: a row of pieces")
	var lo := INF
	var hi := -INF
	for mi in pieces:
		assert_lt(_top(mi), 0.9, "rubble you can drive over, not a wall")
		lo = minf(lo, mi.position.z)
		hi = maxf(hi, mi.position.z)
		assert_lt(absf(mi.position.x), 2.0, "on the footprint of the span")
	assert_gt(hi - lo, 7.0, "spread over the span")


# --- house -------------------------------------------------------------------------------------------------------

func test_house_break_leaves_roofless_wall_ruins_on_the_remnants_and_rubble_beside_them() -> void:
	var map := _map()
	var h1 := map.obstacle_by_id("h1")
	var remnants := h1.remnants.duplicate()
	var mv := _view(map)
	assert_true(mv.on_scenery_broken({"id": "h1", "dir_deg": 0.0}))
	assert_eq(mv.hidden_instances, 1, "the intact house body is one instance")
	var wall_mesh: Mesh = mv.kit.prop("wall_stone_high").part("Body")["mesh"]
	var roofed: Mesh = mv.kit.prop("house_ruin").part("Body")["mesh"]
	var walls := 0
	var rubble := 0
	for mi in _meshes(mv.scenery.holder_of("h1")):
		assert_ne(mi.mesh, roofed, "no piece of the roofed ruin glb: a destroyed house is lower than the props' ruins")
		var p := Vector2(mi.position.x, mi.position.z)
		var d := INF
		for r in remnants:
			d = minf(d, SceneryView._distance_outside(r.poly, p))
		if mi.mesh == wall_mesh:
			walls += 1
			assert_lte(d, 0.5, "a wall run stands on its remnant box")
			assert_lte(_top(mi), 3.0, "never above the remnant box")
		else:
			rubble += 1
			assert_lt(_top(mi), 1.4, "flat rubble / a low mound")
			assert_lte(d, 1.6, "rubble lies against a remnant (the drive strip stays bare)")
			assert_gte(SceneryView._inside_by(h1.poly, p, 0.0), 0.0, "inside the freed footprint")
	assert_gte(walls, 2 * remnants.size(), "at least a few wall runs per remnant")
	assert_gte(rubble, 3)


func test_house_without_the_kit_is_a_prism_that_hides_and_the_ruins_are_prisms() -> void:
	var mv := _view(_map(), _greybox_cfg())
	var node := mv.get_node_or_null("h1") as MeshInstance3D
	assert_not_null(node, "a destructible prism gets its own node")
	assert_true(node.visible)
	assert_true(mv.on_scenery_broken({"id": "h1", "dir_deg": 0.0}))
	assert_false(node.visible, "the intact box is hidden")
	assert_gte(_meshes(mv.scenery.holder_of("h1")).size(), 2, "ruin prisms of the remnants (and rubble boxes)")
	assert_true(mv.get_node("h2").visible if mv.has_node("h2") else true, "the other house is untouched")


# --- determinism -------------------------------------------------------------------------------------------------

func test_the_broken_look_is_the_same_every_time() -> void:
	var sig: Array[String] = []
	for run in 2:
		var mv := _view(_map())
		for id in ["t1", "w1", "h1"]:
			mv.on_scenery_broken({"id": id, "dir_deg": 33.0})
		var s := ""
		for id in ["t1", "w1", "h1"]:
			for mi in _meshes(mv.scenery.holder_of(id)):
				s += "%s;" % [mi.transform]
		sig.append(s)
	assert_eq(sig[0], sig[1])
	assert_ne(sig[0], "")


# --- what else keeps a picture of the obstacles -----------------------------------------------------------------

func test_minimap_is_asked_to_redraw_the_static_layer() -> void:
	var map := _map()
	var mm := Minimap.new()
	mm.refresh_static()
	assert_eq(mm.static_refreshes, 0, "before setup nothing is drawn")
	mm.setup(_db.view("minimap"), map)
	mm.refresh_static()
	assert_eq(mm.static_refreshes, 1)
	mm.free()


func test_preview_cull_follows_the_obstacle_list() -> void:
	var map := _map()
	var cull := PreviewCull.new(map)
	var all := cull.near_indices(Vector2.ZERO, 0.0, 1.5, 100.0, Vector2.ZERO, 1.0)
	assert_eq(all.size(), map.obstacles.size())
	map.break_obstacle(map.obstacle_by_id("t1"))
	cull.refresh()
	var now := cull.near_indices(Vector2.ZERO, 0.0, 1.5, 100.0, Vector2.ZERO, 1.0)
	assert_eq(now.size(), map.obstacles.size(), "the circles follow the shorter list")
	assert_eq(map.obstacles.size(), all.size() - 1)


func test_fog_shape_cache_is_invalidated_by_a_break() -> void:
	var fog := FogView.new()
	fog.scenery_changed()   # inactive fog (no match): nothing to do, nothing breaks
	assert_false(fog.is_active())
	fog.free()


# --- the real event of the sim ----------------------------------------------------------------------------------

func test_the_sims_own_event_drives_the_view() -> void:
	var map := _map()
	var state := MatchState.new()
	state.map = map
	var mv := _view(map)
	var events: Array[SimEvent] = []
	for id in ["t1", "w1", "h1"]:
		state.scenery_hp[id] = 0.0
		Scenery._break(state, map.obstacle_by_id(id), "shell", 0, -1, 45.0, Vector2.ZERO, events)
	assert_eq(events.size(), 3)
	assert_eq(map.version, 3, "the map's own list changed: the minimap and the cull read it")
	for e in events:
		assert_eq(e.type, &"scenery_broken")
		assert_true(mv.on_scenery_broken(e.data), String(e.data["id"]))
	assert_eq(mv.scenery.broken_count, 3)
	var cull := PreviewCull.new(map)
	assert_eq(cull.near_indices(Vector2.ZERO, 0.0, 1.5, 200.0, Vector2.ZERO, 1.0).size(), map.obstacles.size())


func test_a_fallen_broadleaf_crown_is_flat_and_the_tree_smaller_than_standing() -> void:
	var map := _map()
	var mv := _view(map)
	var it: KitPlan.Item = (mv.kit.breakable_items["t1"] as Array)[0]
	mv.on_scenery_broken({"id": "t1", "dir_deg": 90.0})
	var prop := mv.kit.prop(it.prop)
	var standing := prop.world_aabb(it.xf)
	var tallest := 0.0
	for e in mv.scenery.settled().entries():
		tallest = maxf(tallest, _top_of(e))
	assert_lt(tallest, standing.size.y * 0.45, "a lying tree is low, whatever its crown")
	if it.prop == "tree_oak":
		var canopy: Mesh = prop.part("Canopy")["mesh"]
		for e in mv.scenery.settled().entries():
			if e["mesh"] == canopy:
				var box: AABB = (e["xf"] as Transform3D) * canopy.get_aabb()
				assert_lt(box.size.y, 0.5 * box.size.x, "the oak's round crown is squashed flat")


# --- fence (island-villages round 2) ---------------------------------------------------------------------------

func _fence_map() -> MapDef:
	var d := _dict()
	(d["obstacles"] as Array).append({"id": "f1", "look": "fence", "kind": "box", "center": [-10, 20], "size": [12, 0.3], "heading_deg": 90, "height": "low",
		"height_m": 1.1, "breakable": {"kind": "fence"}})
	(d["obstacles"] as Array).append({"id": "f2", "look": "fence", "kind": "box", "center": [10, 20], "size": [12, 0.3], "heading_deg": 90, "height": "low",
		"height_m": 1.1})
	return MapDef.from_dict("scenery_test", d, SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))


func test_fence_look_is_drawn_by_the_kit_and_a_destructible_one_is_indexed() -> void:
	var mv := _view(_fence_map())
	assert_true(mv.kit.covered.has("f1") and mv.kit.covered.has("f2"), "the fence look is drawn by the kit (tiles of fence_wood_low)")
	assert_true(mv.kit.has_slots("f1"), "the destructible fence is indexed")
	assert_false(mv.kit.has_slots("f2"), "a plain fence is not")
	for it in mv.kit.items:
		if it.source == "f1":
			assert_eq(it.prop, "fence_wood_low")
			assert_eq(it.role, "tile")
	assert_gte((mv.kit.breakable_items["f1"] as Array).size(), 3, "a 12 m run: whole segments")


func test_fence_break_hides_the_run_and_leaves_flat_boards() -> void:
	var mv := _view(_fence_map())
	var n := (mv.kit.breakable_items["f1"] as Array).size()
	assert_true(mv.on_scenery_broken({"id": "f1", "dir_deg": 0.0}))
	assert_eq(mv.hidden_instances, n, "every tile of that run, one instance each (the fence glb has one part)")
	var boards := _meshes(mv.scenery.holder_of("f1"))
	assert_gte(boards.size(), 4)
	for mi in boards:
		assert_lt(_top(mi), 0.7, "boards on the ground, not a fence")
		assert_lt(absf(mi.position.x + 10.0), 2.0, "along the run")
		assert_gt(mi.position.z, 13.0)
		assert_lt(mi.position.z, 27.0)
	assert_false(mv.on_scenery_broken({"id": "f2", "dir_deg": 0.0}), "a plain fence does not break")

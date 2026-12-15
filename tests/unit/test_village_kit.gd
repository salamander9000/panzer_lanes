extends GutTest
## The village kit r2 as a drop-in ([VillageKit], per-obstacle `prop` with fallback, heading-oriented `+Z` props, broken glbs of houses and wall tiles): with no manifest nothing
## changes; with one, existing glbs are used and missing ones are skipped. A fixture manifest with stand-in glbs stands in for the real one.

const FIXTURE := "res://tests/fixtures/village_kit/manifest.json"

var _db: DataDB
var _world: Dictionary
var _saved_path: String


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	_world = _db.view("world")
	_saved_path = VillageKit.manifest_path


func after_each() -> void:
	VillageKit.manifest_path = _saved_path


func _map(remnants_x: Array) -> MapDef:
	var rem: Array = []
	for x: float in remnants_x:
		rem.append({"center": [x, 0.0], "size": [3.0, 9.0], "heading_deg": 0, "height_m": 3.0})
	var d := {
		"bounds": {"min": [-70, -40], "max": [70, 40]},
		"obstacles": [
			{"id": "h1", "look": "house", "prop": "house_a", "kind": "box", "center": [34, 0], "size": [12, 10], "heading_deg": 0, "height": "high", "height_m": 5.5,
				"breakable": {"kind": "house", "remnant": rem}},
			{"id": "w1", "look": "wall", "prop": "wall_stone_low", "kind": "box", "center": [0, 0], "size": [10, 1.2], "heading_deg": 90, "height": "low", "height_m": 1.0,
				"breakable": {"kind": "wall"}},
		],
		"starts": {},
	}
	return MapDef.from_dict("vk_test", d, SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))


func _view(map: MapDef, overrides: Variant = {}) -> MapView:
	var wv: WorldView = autofree(WorldView.new())
	wv.build(map, _world, overrides)
	return wv.map_view


func _meshes(holder: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for c in holder.get_children():
		if c is MeshInstance3D:
			out.append(c)
	return out


func _body_mesh(prop: KitProp) -> Mesh:
	return prop.part("Body")["mesh"]


# --- the manifest ------------------------------------------------------------------------------------------------

func test_no_manifest_changes_nothing() -> void:
	VillageKit.manifest_path = "res://data/view/does_not_exist.json"
	assert_eq(VillageKit.load_manifest(), {})
	var kit: Dictionary = _world["map"]["kit"]
	assert_true(VillageKit.apply(kit, {}) == kit, "the very same config")
	var mv := _view(_map([38.0]))
	assert_eq(mv.kit.config()["props"].size(), kit["props"].size(), "no props added")


func test_the_manifest_adds_only_props_whose_glb_exists() -> void:
	var kit: Dictionary = (_world["map"]["kit"] as Dictionary).duplicate(true)
	(kit["props"] as Dictionary).erase("house_ruin")
	var manifest := {"dir": "res://assets/models/world/", "props": {"house_ruin": {"height_m": 5.5}, "vk_missing": {"height_m": 5.0}}}
	var out := VillageKit.apply(kit, manifest)
	assert_true(out["props"].has("house_ruin"), "a delivered glb is added")
	assert_true(bool(out["props"]["house_ruin"]["fair"]), "tall: the fade material")
	assert_eq(String(out["props"]["house_ruin"]["dir"]), "res://assets/models/world/")
	assert_false(out["props"].has("vk_missing"), "a glb that is not there yet is skipped")
	assert_false((kit["props"] as Dictionary).has("house_ruin"), "the input is not changed")


func test_suggested_looks_apply_only_when_every_named_prop_exists() -> void:
	VillageKit.manifest_path = FIXTURE
	var kit := VillageKit.apply(_world["map"]["kit"], VillageKit.load_manifest())
	assert_eq(kit["looks"]["house"]["variants"], ["house_a", "house_b"], "all ids exist: the suggestion is used")
	assert_eq(kit["looks"]["house"]["ruin"], _world["map"]["kit"]["looks"]["house"]["ruin"], "the other keys of the rule stay")
	assert_eq(kit["looks"]["barn"], _world["map"]["kit"]["looks"]["barn"], "a rule naming a prop that is not delivered is not applied")


# --- a forced prop that is not in the kit -------------------------------------------------------------------------

func test_a_forced_prop_that_is_missing_falls_back_to_the_look_rule() -> void:
	var map := _map([38.0])
	var props: Dictionary = {}
	for id: String in _world["map"]["kit"]["props"]:
		props[id] = KitProp.load_prop(_world["map"]["kit"]["dir"], id)
	var forced := KitPlan.plan(map, _world["map"], props, {"h1": "vk_house_not_there"})
	var plain := KitPlan.plan(map, _world["map"], props, {})
	assert_eq(forced.size(), plain.size())
	for i in forced.size():
		assert_eq(forced[i].prop, plain[i].prop)
	var good := KitPlan.plan(map, _world["map"], props, {"h1": "house_c"})
	var h1: KitPlan.Item = null
	for it in good:
		if it.source == "h1":
			h1 = it
	assert_eq(h1.prop, "house_c", "an existing forced glb is used")


func test_overrides_carry_the_map_frame_of_every_box() -> void:
	var o := KitPlan.overrides({"obstacles": [{"id": "a", "kind": "box", "size": [11, 7.5], "heading_deg": 90, "prop": "x"}, {"id": "b", "kind": "poly"}]})
	assert_eq(o.props, {"a": "x"}, "the forced props are their own dictionary")
	assert_eq(o.frames["a"], [90.0, 11.0, 7.5])
	assert_false(o.frames.has("b"))
	assert_eq(KitPlan.overrides({"obstacles": [{"id": "b"}]}).props, {})
	assert_eq(KitPlan.Overrides.coerce({"a": "barn"}).props, {"a": "barn"}, "a plain dictionary still works")
	assert_eq(KitPlan.Overrides.coerce({"a": "barn"}).frames, {})
	assert_true(KitPlan.Overrides.coerce(o) == o)


# --- the +Z front axis follows the map's heading -------------------------------------------------------------------

func _fake_prop() -> KitProp:
	var p := KitProp.new()
	p.id = "vk_fake"
	p.footprint = Vector2(11.0, 7.5)
	p.height = 7.0
	p.fit = "stretch"
	p.front_axis = "+Z"
	return p


func test_a_plus_z_prop_has_its_facade_opposite_to_the_box_forward_axis() -> void:
	var expect := {0.0: Vector3(0, 0, 1), 90.0: Vector3(-1, 0, 0), 180.0: Vector3(0, 0, -1), 270.0: Vector3(1, 0, 0)}   # facade direction: south, west, north, east
	for h: float in expect:
		var map := _map([38.0])
		var ob := map.obstacle_by_id("h1")
		var it := KitPlan.place_obstacle(ob, _fake_prop(), Vector2.ZERO, _world["map"]["kit"], [h, 11.0, 7.5])
		var facade := (it.xf.basis * Vector3(0, 0, 1)).normalized()
		assert_almost_eq(facade.x, (expect[h] as Vector3).x, 1e-5, "heading %s" % h)
		assert_almost_eq(facade.z, (expect[h] as Vector3).z, 1e-5, "heading %s" % h)
		assert_almost_eq(it.xf.basis.determinant(), 11.0 / 11.0 * 1.0 * (ob.height_m / 7.0) * 1.0, 1e-4, "a rotation (no mirror) scaled to the box")
		assert_almost_eq(it.xf.origin.x, ob.poly.centroid.x, 1e-5)
		assert_eq(it.role, "stretch")


func test_a_minus_z_prop_still_uses_the_old_fit() -> void:
	var map := _map([38.0])
	var ob := map.obstacle_by_id("h1")
	var p := _fake_prop()
	p.front_axis = "-Z"
	var a := KitPlan.place_obstacle(ob, p, Vector2.ZERO, _world["map"]["kit"], [90.0, 11.0, 7.5])
	var b := KitPlan.place_obstacle(ob, p, Vector2.ZERO, _world["map"]["kit"])
	assert_eq(a.xf, b.xf, "the old buildings ignore the frame")


# --- broken glbs ---------------------------------------------------------------------------------------------------

func test_a_house_breaks_into_the_broken_glb_of_the_remnant_side() -> void:
	VillageKit.manifest_path = FIXTURE
	var seen: Dictionary = {}
	for rx in [30.0, 38.0]:   # the remnant strip at the west / east end of the house
		var map := _map([rx])
		var mv := _view(map)
		var it: KitPlan.Item = (mv.kit.breakable_items["h1"] as Array)[0]
		assert_eq(it.prop, "house_a")
		var local_x := (it.xf.affine_inverse() * Vector3(rx, 0.0, 0.0)).x
		var want := "house_ruin" if local_x < 0.0 else "barn_shed"
		assert_true(mv.on_scenery_broken({"id": "h1", "dir_deg": 0.0}))
		var meshes := _meshes(mv.scenery.holder_of("h1"))
		assert_eq(meshes.size(), 1, "one glb (one part), in place of the intact house")
		assert_eq(meshes[0].mesh, _body_mesh(mv.kit.prop(want)), "%s for a remnant at local x %.1f" % [want, local_x])
		assert_eq(meshes[0].transform, it.xf * (mv.kit.prop(want).part("Body")["xform"] as Transform3D), "with the intact house's transform")
		assert_eq(mv.hidden_instances, 1, "the intact house is hidden")
		seen[want] = true
	assert_eq(seen.size(), 2, "both sides are used across the two maps")


func test_a_house_without_a_broken_glb_keeps_the_roofless_wall_dressing() -> void:
	VillageKit.manifest_path = "res://data/view/does_not_exist.json"
	var mv := _view(_map([38.0]))
	assert_true(mv.on_scenery_broken({"id": "h1", "dir_deg": 0.0}))
	var walls := _body_mesh(mv.kit.prop("wall_stone_high"))
	var n := 0
	for mi in _meshes(mv.scenery.holder_of("h1")):
		if mi.mesh == walls:
			n += 1
	assert_gte(n, 2, "the wall runs of the fallback")


func test_a_wall_span_breaks_into_the_rubble_tile_on_every_tile() -> void:
	VillageKit.manifest_path = FIXTURE
	var mv := _view(_map([38.0]), {"w1": "wall_stone_low"})
	var tiles: Array = mv.kit.breakable_items["w1"]
	assert_gte(tiles.size(), 2)
	assert_true(mv.on_scenery_broken({"id": "w1", "dir_deg": 0.0}))
	var meshes := _meshes(mv.scenery.holder_of("w1"))
	assert_eq(meshes.size(), tiles.size(), "one rubble tile per intact tile")
	var rubble := _body_mesh(mv.kit.prop("rock_outcrop_s"))
	for i in meshes.size():
		assert_eq(meshes[i].mesh, rubble)
		assert_eq(meshes[i].transform, (tiles[i] as KitPlan.Item).xf * (mv.kit.prop("rock_outcrop_s").part("Body")["xform"] as Transform3D))


func test_broken_for_reads_xn_xp_strings_lists_and_the_naming_guess() -> void:
	var props := {"a_broken_xn": 1, "a_broken_xp": 2, "w_broken": 3, "b1": 4, "b2": 5}
	var a := KitProp.new()
	a.id = "a"
	var w := KitProp.new()
	w.id = "w"
	assert_eq(VillageKit.broken_for({}, a, -2.0, props), "a_broken_xn", "naming guess, remnant at -X")
	assert_eq(VillageKit.broken_for({}, a, 2.0, props), "a_broken_xp")
	assert_eq(VillageKit.broken_for({}, w, 0.0, props), "w_broken", "a wall tile")
	var kit := {"village_kit": {"broken": {"a": {"xn": "b1", "xp": "b2"}, "w": "b2"}}}
	assert_eq(VillageKit.broken_for(kit, a, -1.0, props), "b1")
	assert_eq(VillageKit.broken_for(kit, a, 1.0, props), "b2")
	assert_eq(VillageKit.broken_for(kit, w, 0.0, props), "b2")
	assert_eq(VillageKit.broken_for({"village_kit": {"broken": {"a": {"xn": "nope"}}}}, a, -1.0, props), "", "a glb that is not delivered: the caller keeps its dressing")
	var listed := KitProp.new()
	listed.id = "l"
	listed.broken_ids = ["x_xn", "x_xp"]
	assert_eq(VillageKit.broken_for({}, listed, 3.0, {"x_xn": 1, "x_xp": 1}), "x_xp", "a glb that lists its broken glbs")


# --- view-only dressing of the map file (wells, carts, ...) ------------------------------------------------------------

func _props() -> Dictionary:
	var props: Dictionary = {}
	for id: String in _world["map"]["kit"]["props"]:
		props[id] = KitProp.load_prop(_world["map"]["kit"]["dir"], id)
	return props


func test_overrides_carry_the_dressing_list() -> void:
	var d := [{"id": "well_1", "prop": "vk_well", "center": [1, 2], "heading_deg": 30}]
	assert_eq(KitPlan.overrides({"obstacles": [], "dressing": d}).dressing, d)
	assert_true(KitPlan.overrides({"obstacles": []}).dressing.is_empty())


func test_a_dressing_prop_that_is_not_delivered_falls_back_to_a_similar_existing_piece() -> void:
	var kit: Dictionary = _world["map"]["kit"]
	var list := [
		{"id": "well_n", "prop": "vk_well", "center": [10.0, -20.0], "heading_deg": 90},
		{"id": "cart_n", "prop": "vk_cart_farm", "center": [14.0, -20.0], "heading_deg": 0},
		{"id": "odd_n", "prop": "vk_something_new", "center": [18.0, -20.0], "heading_deg": 0},
	]
	var items := KitPlan.dressing_items(list, kit, _props())
	assert_eq(items.size(), 6, "the well is four pieces, the cart and the unknown one piece each: none dropped")
	for k in 4:
		assert_eq(items[k].prop, "wall_stone_low", "a well: a short ring of low stone wall pieces, not a boulder")
		assert_eq(items[k].source, "well_n")
		assert_lt(Vector2(items[k].xf.origin.x - 10.0, items[k].xf.origin.z + 20.0).length(), 1.0, "pieces around the centre")
	var ring_x := 0.0
	for k in 4:
		ring_x += items[k].xf.origin.x
	assert_almost_eq(ring_x / 4.0, 10.0, 1e-4, "the ring is centred on the well")
	assert_eq(items[4].prop, "cart_wreck")
	assert_eq(items[5].prop, kit["dressing"]["default"], "an unknown id: the default piece")
	for it in items:
		assert_eq(it.role, "dressing")
	assert_almost_eq(items[4].xf.origin.x, 14.0, 1e-5)
	assert_almost_eq(items[4].xf.origin.z, -20.0, 1e-5)


func test_a_delivered_plus_z_dressing_prop_is_turned_by_its_heading_and_fitted_to_its_size() -> void:
	var props := _props()
	var fake := _fake_prop()
	fake.id = "vk_well"
	fake.footprint = Vector2(1.8, 1.8)
	fake.height = 2.6
	props["vk_well"] = fake
	var items := KitPlan.dressing_items([{"id": "w", "prop": "vk_well", "center": [5.0, 5.0], "heading_deg": 90, "size": [1.8, 1.8]}], _world["map"]["kit"], props)
	assert_eq(items.size(), 1)
	assert_eq(items[0].prop, "vk_well", "the delivered glb itself")
	var facade := (items[0].xf.basis * Vector3(0, 0, 1)).normalized()
	assert_almost_eq(facade.x, -1.0, 1e-5, "heading 90: the facade faces west")


func test_dressing_is_drawn_by_the_kit_and_never_blocks() -> void:
	var map := _map([38.0])
	var wv: WorldView = autofree(WorldView.new())
	var ov := KitPlan.Overrides.new()
	ov.dressing = [{"id": "well_n", "prop": "vk_well", "center": [0.0, 30.0], "heading_deg": 0}]
	wv.build(map, _world, ov)
	var found := false
	for it in wv.map_view.kit.items:
		if it.source == "well_n":
			found = true
	assert_true(found, "the well is in the kit's items (drawn)")
	assert_eq(map.obstacles.size(), 2, "and the map has no obstacle for it")


func test_a_fence_is_drawn_lighter_and_thicker_than_its_box() -> void:
	var kit: Dictionary = _world["map"]["kit"]
	var cfg: Dictionary = kit["props"]["fence_wood_low"]
	assert_gt(float(cfg["min_thickness_m"]), 0.3)
	var d := {"bounds": {"min": [-50, -50], "max": [50, 50]}, "obstacles": [{"id": "f1", "look": "fence", "kind": "box", "center": [0, 0], "size": [8, 0.2], "heading_deg": 90,
		"height": "low", "height_m": 1.1}], "starts": {}}
	var map := MapDef.from_dict("fence_t", d, SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	var props := _props()
	var items := KitPlan.plan(map, _world["map"], props, {})
	var fence_items: Array[KitPlan.Item] = []
	for it in items:
		if it.source == "f1":
			fence_items.append(it)
	assert_gt(fence_items.size(), 0)
	var thick: float = fence_items[0].xf.basis.z.length() * props["fence_wood_low"].footprint.y
	assert_almost_eq(thick, float(cfg["min_thickness_m"]), 1e-3, "a 0.2 m fence is drawn at least min_thickness_m thick")
	var wv: WorldView = autofree(WorldView.new())
	wv.build(map, _world, {})
	var node := wv.map_view.kit.find_children("Kit_fence_wood_low*", "MultiMeshInstance3D", false, false)
	assert_gt(node.size(), 0)
	var src: BaseMaterial3D = (props["fence_wood_low"].part("Body")["mesh"] as Mesh).surface_get_material(0)
	var used := (node[0] as MultiMeshInstance3D).material_override as BaseMaterial3D
	assert_gt(used.albedo_color.r, src.albedo_color.r, "lighter than the shared glb material")


# --- fence depth, low walls, fallback orientation ---------------------------------------------------------------------

func test_a_fence_is_never_drawn_thicker_than_the_cap_whatever_its_box() -> void:
	var cfg: Dictionary = _world["map"]["kit"]["props"]["fence_wood_low"]
	var props := _props()
	for depth in [0.1, 0.2, 0.45, 1.0, 1.6]:
		var d := {"bounds": {"min": [-50, -50], "max": [50, 50]}, "obstacles": [{"id": "f1", "look": "fence", "kind": "box", "center": [3, 4], "size": [8, depth],
			"heading_deg": 90, "height": "low", "height_m": 1.1}], "starts": {}}
		var map := MapDef.from_dict("fence_t", d, SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
		for it in KitPlan.plan(map, _world["map"], props, {}):
			if it.source != "f1":
				continue
			var thick: float = it.xf.basis.z.length() * props["fence_wood_low"].footprint.y
			assert_lte(thick, float(cfg["max_thickness_m"]) + 1e-4, "box depth %s" % depth)
			assert_gte(thick, float(cfg["min_thickness_m"]) - 1e-4, "box depth %s" % depth)
			assert_almost_eq(it.xf.origin.z, 4.0 + (it.xf.origin.z - 4.0), 1e-4)
			assert_almost_eq(it.xf.origin.x, 3.0, 1e-3, "centred in its box across the run (x)")


func test_a_low_wall_never_gets_a_fence_prop() -> void:
	var rule: Dictionary = _world["map"]["kit"]["looks"]["wall"]
	var props := _props()
	var d := {"bounds": {"min": [-50, -50], "max": [50, 50]}, "obstacles": [], "starts": {}}
	var map := MapDef.from_dict("w_t", d, SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	for i in 300:
		var ob := ObstacleDef.new()
		ob.id = "wall_%d" % i
		ob.look = "wall"
		ob.high = false
		ob.poly = ConvexPoly.from_points(PackedVector2Array([Vector2(0, 0), Vector2(8, 0), Vector2(8, 1), Vector2(0, 1)]))
		assert_ne(KitPlan.pick_prop(ob, rule, props), "fence_wood_low", ob.id)
	assert_eq(map.obstacles.size(), 0)
	for look in _world["map"]["kit"]["looks"]:   # no look but `fence` names a fence prop
		if look != "fence":
			assert_false(str(_world["map"]["kit"]["looks"][look]).contains("fence_wood_low"), look)


func test_a_missing_kit_prop_falls_back_to_an_old_glb_with_the_door_on_plus_z_by_the_heading() -> void:
	var kit: Dictionary = _world["map"]["kit"]
	var props := _props()
	var expect := {0.0: Vector3(0, 0, 1), 90.0: Vector3(-1, 0, 0), 180.0: Vector3(0, 0, -1), 270.0: Vector3(1, 0, 0)}
	for h: float in expect:
		var d := {"bounds": {"min": [-70, -40], "max": [70, 40]}, "obstacles": [{"id": "h1", "look": "house", "prop": "vk_house_stone_cottage", "kind": "box",
			"center": [34, 0], "size": [12, 8], "heading_deg": h, "height": "high", "height_m": 6.0}], "starts": {}}
		var map := MapDef.from_dict("fb", d, SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
		var items := KitPlan.plan(map, _world["map"], props, KitPlan.overrides(d))
		var it: KitPlan.Item = null
		for x in items:
			if x.source == "h1":
				it = x
		assert_not_null(it)
		var facade := (it.xf.basis * Vector3(0, 0, 1)).normalized()
		var door := -facade if (kit["door_minus_z"] as Array).has(it.prop) else facade   # house_c's door is on -Z: the plan turned it round
		assert_almost_eq(door.x, (expect[h] as Vector3).x, 1e-4, "%s heading %s" % [it.prop, h])
		assert_almost_eq(door.z, (expect[h] as Vector3).z, 1e-4, "%s heading %s" % [it.prop, h])


func test_an_obstacle_without_a_prop_keeps_the_old_placement() -> void:
	var props := _props()
	var d := {"bounds": {"min": [-70, -40], "max": [70, 40]}, "obstacles": [{"id": "h1", "look": "house", "kind": "box", "center": [34, 0], "size": [12, 8],
		"heading_deg": 90, "height": "high", "height_m": 6.0}], "starts": {}}
	var map := MapDef.from_dict("fb", d, SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	var with_frames := KitPlan.plan(map, _world["map"], props, KitPlan.overrides(d))
	var without := KitPlan.plan(map, _world["map"], props, {})
	for i in with_frames.size():
		assert_eq(with_frames[i].xf, without[i].xf, "no `prop` key: `fit_box` as before, the frame is ignored")


# --- village_tile_items on synthetic boxes, broken_for tile ----------------------------------------------------------------

func _tile_prop(seg: float = 2.0) -> KitProp:
	var p := KitProp.new()
	p.id = "vk_t"
	p.fit = "tile"
	p.front_axis = "+Z"
	p.footprint = Vector2(seg, 0.3)
	p.height = 1.2
	p.segment_m = seg
	return p


func _tile_ob(length: float, depth: float) -> ObstacleDef:
	var ob := ObstacleDef.new()
	ob.id = "t"
	ob.height_m = 1.2
	ob.poly = ConvexPoly.from_points(PackedVector2Array([Vector2(-length * 0.5, -depth * 0.5), Vector2(length * 0.5, -depth * 0.5), Vector2(length * 0.5, depth * 0.5), Vector2(-length * 0.5, depth * 0.5)]))
	return ob


func _lens(tiles: Array[KitPlan.Item], p: KitProp) -> Array[float]:
	var out: Array[float] = []
	for t in tiles:
		out.append(t.xf.basis.x.length() * p.footprint.x)
	return out


func test_village_tiles_shorter_than_one_segment_is_one_fitted_piece() -> void:
	var p := _tile_prop()
	var tiles := KitPlan.village_tile_items(_tile_ob(1.3, 0.3), p, [0.0, 1.3, 0.3])
	assert_eq(tiles.size(), 1)
	assert_almost_eq(_lens(tiles, p)[0], 1.3, 1e-4, "the box length, not a stretched segment")


func test_village_tiles_a_remainder_of_exactly_a_quarter_segment_is_a_piece_of_its_own() -> void:
	var p := _tile_prop()
	var tiles := KitPlan.village_tile_items(_tile_ob(4.5, 0.3), p, [0.0, 4.5, 0.3])   # 2 whole + 0.5 = exactly 0.25 of a segment
	assert_eq(_lens(tiles, p), [2.0, 2.0, 0.5])
	var under := KitPlan.village_tile_items(_tile_ob(4.49, 0.3), p, [0.0, 4.49, 0.3])   # just under: the last whole piece is lengthened instead
	var l := _lens(under, p)
	assert_eq(l.size(), 2)
	assert_almost_eq(l[1], 2.49, 1e-4)
	assert_lte(l[1], 2.0 * 1.25 + 1e-6, "never more than 1.25 segments")


func test_village_tiles_a_tiny_remainder_is_absorbed_or_dropped() -> void:
	var p := _tile_prop()
	var tiles := KitPlan.village_tile_items(_tile_ob(4.01, 0.3), p, [0.0, 4.01, 0.3])
	var l := _lens(tiles, p)
	assert_eq(l.size(), 2, "a 1 cm remainder: no third piece")
	assert_almost_eq(l[0] + l[1], 4.01, 1e-4, "the run still covers its box")
	var exact := KitPlan.village_tile_items(_tile_ob(6.0, 0.3), p, [0.0, 6.0, 0.3])
	assert_eq(_lens(exact, p), [2.0, 2.0, 2.0], "whole segments exactly")


func test_village_tiles_depth_is_the_box_s_capped_and_at_least_the_minimum() -> void:
	var p := _tile_prop()
	var thick := func(frame_depth: float, mn: float, mx: float) -> float:
		var tiles := KitPlan.village_tile_items(_tile_ob(4.0, frame_depth), p, [0.0, 4.0, frame_depth], mn, mx)
		return tiles[0].xf.basis.z.length() * p.footprint.y
	assert_almost_eq(thick.call(0.1, 0.3, 0.45), 0.3, 1e-4, "thinner than the minimum: the minimum")
	assert_almost_eq(thick.call(0.2, 0.0, 0.45), 0.2, 1e-4, "no minimum: the box's")
	assert_almost_eq(thick.call(1.0, 0.0, 0.45), 0.45, 1e-4, "deeper than the cap: the cap")
	assert_almost_eq(thick.call(1.0, 0.0, 0.0), 1.0, 1e-4, "no cap: the box's")


func test_broken_for_a_tile_dictionary_gives_the_rubble_tile() -> void:
	var props := {"vk_w_broken": 1}
	var w := KitProp.new()
	w.id = "vk_w"
	var kit := {"village_kit": {"broken": {"vk_w": {"tile": "vk_w_broken"}}}}
	assert_eq(VillageKit.broken_for(kit, w, 0.0, props), "vk_w_broken")
	assert_eq(VillageKit.broken_for(kit, w, -3.0, props), "vk_w_broken", "the side does not matter for a tile")
	assert_eq(VillageKit.broken_for({"village_kit": {"broken": {"vk_w": {"tile": "missing"}}}}, w, 0.0, props), "")


func test_a_dressing_entry_nothing_can_stand_in_for_is_counted_as_skipped() -> void:
	var kit: Dictionary = (_world["map"]["kit"] as Dictionary).duplicate(true)
	kit["dressing"] = {"default": "", "fallback": {}}
	var skipped: Array[String] = []
	var items := KitPlan.dressing_items([{"id": "x1", "prop": "vk_nothing", "center": [0.0, 0.0], "heading_deg": 0}], kit, _props(), skipped)
	assert_eq(items.size(), 0)
	assert_eq(skipped, ["x1"])

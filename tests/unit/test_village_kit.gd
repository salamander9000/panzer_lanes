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


func _view(map: MapDef, overrides: Dictionary = {}) -> MapView:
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
	assert_eq(o["a"], "x")
	assert_eq(o["@frames"]["a"], [90.0, 11.0, 7.5])
	assert_false((o["@frames"] as Dictionary).has("b"))
	assert_eq(KitPlan.overrides({"obstacles": [{"id": "b"}]}), {})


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

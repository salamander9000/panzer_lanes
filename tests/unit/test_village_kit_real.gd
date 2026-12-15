extends GutTest
## The REAL village kit (glbs `assets/models/world/village`, manifest `data/view/village_kit.json`) wired into the view on the real lanes_03: every village obstacle and dressing
## entry is drawn from its kit glb (no fallback), the facade follows `heading_deg`, a broken house swaps to the broken glb of the sim remnant's side and the art's remnant box lies
## on the sim's remnant, walls and fences tile whole segments with a capped depth, and a broken wall draws its rubble tile.

var _db: DataDB
var _world: Dictionary
var _raw: Dictionary
var _map: MapDef
var _mv: MapView
var _wv: WorldView


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	_world = _db.view("world")
	_raw = _db.map("lanes_03")
	_map = MapDef.from_dict("lanes_03", _raw, SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	var wv: WorldView = WorldView.new()
	wv.build(_map, _world, KitPlan.overrides(_raw))
	_mv = wv.map_view
	add_child(wv)
	_wv = wv


func after_all() -> void:
	_wv.free()


func _raw_of(id: String) -> Dictionary:
	for o: Dictionary in _raw["obstacles"]:
		if o["id"] == id:
			return o
	return {}


func test_the_manifest_loads_and_every_asset_has_its_glb() -> void:
	var m := VillageKit.normalise(VillageKit.load_manifest())
	assert_gt((m["props"] as Dictionary).size(), 20, "the real manifest has the whole kit")
	var kit := _mv.kit.config()
	for id: String in m["props"]:
		assert_true(kit["props"].has(id), "%s joins the kit" % id)
		assert_not_null(_mv.kit.prop(id), "%s loads" % id)


func test_every_village_obstacle_and_dressing_entry_is_drawn_from_the_kit_no_fallback() -> void:
	assert_eq(_mv.kit.village_fallback, 0, "kit: village props drawn %d, fallback %d" % [_mv.kit.village_drawn, _mv.kit.village_fallback])
	var want := 0
	for o: Dictionary in _raw["obstacles"]:
		if String(o.get("prop", "")).begins_with("vk_"):
			want += 1
	want += (_raw["dressing"] as Array).size()
	assert_gt(want, 40)
	assert_eq(_mv.kit.village_drawn, want, "all of them")
	for it in _mv.kit.items:
		if it.source.begins_with("vil_"):
			assert_false(it.fallback, it.source)


func test_a_house_facade_looks_the_way_the_heading_says() -> void:
	var n := 0
	for it in _mv.kit.items:
		if it.role != "stretch" or not it.prop.begins_with("vk_"):
			continue
		var o := _raw_of(it.source)
		var h := deg_to_rad(float(o["heading_deg"]))
		var want := -SimMath.dir(h)   # the facade (+Z) is opposite to the box forward axis
		var facade := (it.xf.basis * Vector3(0, 0, 1)).normalized()
		assert_almost_eq(facade.x, want.x, 1e-4, it.source)
		assert_almost_eq(facade.z, want.y, 1e-4, it.source)
		var ext := Vector2((it.xf.basis.x).length() * _mv.kit.prop(it.prop).footprint.x, (it.xf.basis.z).length() * _mv.kit.prop(it.prop).footprint.y)
		assert_almost_eq(ext.x, float(o["size"][0]), 0.02, "%s width" % it.source)
		assert_almost_eq(ext.y, float(o["size"][1]), 0.02, "%s depth" % it.source)
		n += 1
	assert_gt(n, 15)


func test_the_art_remnant_box_lies_on_the_sims_remnant_within_20_cm() -> void:
	var table: Dictionary = _mv.kit.config()["village_kit"]["remnant_box"]
	var checked := 0
	for ob in _map.obstacles:
		if ob.breakable_kind != &"house" or ob.remnants.is_empty() or not _mv.kit.breakable_items.has(ob.id):
			continue
		var it: KitPlan.Item = (_mv.kit.breakable_items[ob.id] as Array)[0]
		if not table.has(it.prop):
			continue
		var rem := ob.remnants[0]
		var side_x := (it.xf.affine_inverse() * Vector3(rem.poly.centroid.x, 0.0, rem.poly.centroid.y)).x
		var side := "xn" if side_x < 0.0 else "xp"
		var box: Dictionary = table[it.prop][side]
		var c: Array = box["center"]
		var world := it.xf * Vector3(float(c[0]), 0.0, float(c[1]))
		assert_lt(Vector2(world.x, world.z).distance_to(rem.poly.centroid), 0.2, "%s remnant (%s) %s" % [ob.id, side, it.prop])
		var broken := VillageKit.broken_for(_mv.kit.config(), _mv.kit.prop(it.prop), side_x, _mv.kit.loaded_props())
		assert_eq(broken, "%s_broken_%s" % [it.prop, side], ob.id)
		checked += 1
	assert_gt(checked, 15, "every breakable house / barn of the villages")


func test_walls_and_fences_tile_whole_segments_with_a_capped_depth() -> void:
	var seen_fence := 0
	var seen_wall := 0
	for ob in _map.obstacles:
		var o := _raw_of(ob.id)
		var prop_id := String(o.get("prop", ""))
		if prop_id not in ["vk_fence_rail", "vk_fence_paling", "vk_wall_stone_high"]:
			continue
		var prop := _mv.kit.prop(prop_id)
		var tiles: Array = []
		for it in _mv.kit.items:
			if it.source == ob.id:
				tiles.append(it)
		assert_gt(tiles.size(), 0, ob.id)
		var length := 0.0
		for i in tiles.size():
			var xf: Transform3D = (tiles[i] as KitPlan.Item).xf
			var l := xf.basis.x.length() * prop.footprint.x
			length += l
			if i < tiles.size() - 1:
				assert_almost_eq(l, prop.segment_m, 1e-3, "%s: a whole segment, not stretched" % ob.id)
			assert_lte(l, prop.segment_m * 1.25 + 1e-3, "%s: the last piece is at most 1.25 segments" % ob.id)
			var thick := xf.basis.z.length() * prop.footprint.y
			if prop_id.contains("fence"):
				assert_lte(thick, 0.45 + 1e-4, "%s: a fence is never deeper than 0.45 m" % ob.id)
			assert_almost_eq(xf.basis.y.length() * prop.height, float(o["height_m"]), 1e-3, "%s height from the box" % ob.id)
		assert_almost_eq(length, float(o["size"][0]), 1e-3, "%s covers the box" % ob.id)
		if prop_id.contains("fence"):
			seen_fence += 1
		else:
			seen_wall += 1
	assert_gt(seen_fence, 5)
	assert_gt(seen_wall, 0)


func test_breaking_everything_swaps_houses_and_walls_for_the_kits_broken_glbs() -> void:
	var wv: WorldView = WorldView.new()
	wv.build(_map, _world, KitPlan.overrides(_raw))
	add_child_autofree(wv)
	var mv := wv.map_view
	var houses := 0
	var walls := 0
	for ob in _map.obstacles.duplicate():
		if ob.breakable_kind == &"":
			continue
		assert_true(mv.on_scenery_broken({"id": ob.id, "dir_deg": 0.0}), ob.id)
		var holder := mv.scenery.holder_of(ob.id)
		var glbs := 0
		for c in holder.get_children():
			if c is MeshInstance3D:
				glbs += 1
		if ob.breakable_kind == &"house":
			assert_eq(glbs, 1, "%s: one broken glb in place of the house" % ob.id)
			houses += 1
		elif ob.breakable_kind == &"wall" and String(_raw_of(ob.id).get("prop", "")).begins_with("vk_"):
			assert_eq(glbs, (mv.kit.breakable_items[ob.id] as Array).size(), "%s: a broken tile per tile" % ob.id)
			walls += 1
	assert_gt(houses, 15)
	assert_gt(walls, 0)

extends GutTest
## DataDB checks of destructible scenery (data/README.md "Destructible scenery"; `breakable` of a map obstacle, `rules/scenery.json`). Bad data is built by copying
## the valid fixture (tests/fixtures/data_valid, a +-50 m map) into user:// and editing the map; the fixture has no scenery.json, the helper writes one.

const MAP := "maps/test_arena.json"
const RULES := "rules/scenery.json"

var _tmp_dirs: Array[String] = []


func after_each() -> void:
	for dir in _tmp_dirs:
		_remove_recursive(dir)
	_tmp_dirs.clear()
	SimTestUtil.remove_tmp_root_if_empty()


func _valid_rules() -> Dictionary:
	return SimTestUtil.base_scenery()


func _house() -> Dictionary:
	var o := SimTestUtil.box("house_b", "high", Vector2(0, 0), 12.0, 10.0, 0.0, 6.0)
	o["look"] = "house"
	o["breakable"] = {"kind": "house", "remnant": [{"center": [-4, -3], "size": [4, 4], "heading_deg": 0, "height_m": 3}]}
	return o


## Loads a copy of the fixture with the scenery rules (unless [param rules] is null) and [param extra] obstacles appended to the map.
func _load(extra: Array, rules: Variant = null, ground: Array = []) -> PackedStringArray:
	var dir := SimTestUtil.tmp_path("pl_test_scenery_%d" % _tmp_dirs.size())
	_remove_recursive(dir)
	_copy_recursive("res://tests/fixtures/data_valid", dir)
	_tmp_dirs.append(dir)
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/" + MAP))
	for o: Dictionary in extra:
		map["obstacles"].append(o)
	if not ground.is_empty():
		if not map.has("ground"):
			map["ground"] = []
		for g: Dictionary in ground:
			map["ground"].append(g)
	_write(dir + "/" + MAP, map)
	if rules != null:
		_write(dir + "/" + RULES, rules)
	return DataDB.new().load_dir(dir)


func _has(errors: PackedStringArray, part: String) -> bool:
	for e in errors:
		if e.contains(part):
			return true
	return false


func _expect(errors: PackedStringArray, part: String) -> void:
	assert_true(_has(errors, part), "expected an error containing '%s' in %s" % [part, errors])


func _copy_recursive(src: String, dst: String) -> void:
	DirAccess.make_dir_recursive_absolute(dst)
	for file in DirAccess.get_files_at(src):
		DirAccess.copy_absolute(src + "/" + file, dst + "/" + file)
	for sub in DirAccess.get_directories_at(src):
		_copy_recursive(src + "/" + sub, dst + "/" + sub)


func _remove_recursive(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for file in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir + "/" + file)
	for sub in DirAccess.get_directories_at(dir):
		_remove_recursive(dir + "/" + sub)
	DirAccess.remove_absolute(dir)


func _write(path: String, d: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d, "  "))
	f.close()


func _tree() -> Dictionary:
	var o := SimTestUtil.box("tree_b", "high", Vector2(20, 20), 2.0, 2.0, 0.0, 10.0)
	o["look"] = "tree"
	o["breakable"] = {"kind": "tree"}
	return o


func _wall() -> Dictionary:
	var o := SimTestUtil.box("wall_b", "high", Vector2(-20, 20), 9.0, 1.6, 0.0, 2.5)
	o["look"] = "wall"
	o["breakable"] = {"kind": "wall"}
	return o


# --- valid ----------------------------------------------------------------------------------------------------

func test_a_tree_a_wall_and_a_house_with_remnants_are_valid() -> void:
	assert_eq(_load([_tree(), _wall(), _house()], _valid_rules()), PackedStringArray())


func test_a_remnant_exactly_on_the_footprint_border_is_valid_and_the_real_scenery_rules_load() -> void:
	var h := _house()
	h["breakable"]["remnant"] = [{"center": [-4, -3], "size": [4, 4], "height_m": 6}]   # corner on the border, as tall as the house
	assert_eq(_load([h], _valid_rules()), PackedStringArray())
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	var rules := SceneryRules.from_dict(db.rules("scenery"))
	assert_true(rules.tank_contact_of(&"tree"))
	assert_false(rules.tank_contact_of(&"wall"))
	assert_gt(rules.hp_of(&"house"), rules.hp_of(&"wall"))


# --- breakable on the wrong obstacle ---------------------------------------------------------------------------

func test_a_bad_kind_is_rejected() -> void:
	var t := _tree()
	t["breakable"]["kind"] = "bush"
	_expect(_load([t], _valid_rules()), "breakable.kind: 'bush' is not one of tree, wall, house")
	var t2 := _tree()
	t2["breakable"] = {}
	_expect(_load([t2], _valid_rules()), "breakable.kind: missing required key")


func test_forests_ruins_rocks_cliffs_and_water_cannot_be_breakable() -> void:
	for look in ["forest", "ruin", "rock", "hedge", "bunker"]:
		var o := SimTestUtil.box("x_" + look, "high", Vector2(20, -20), 4.0, 4.0, 0.0, 6.0)
		o["look"] = look
		o["breakable"] = {"kind": "house", "remnant": [{"center": [20, -20], "size": [1, 1], "height_m": 1}]}
		_expect(_load([o], _valid_rules()), "a breakable house needs look house or barn, got '%s'" % look)
	var forest := {"id": "f1", "kind": "poly", "height": "high", "height_m": 10, "look": "forest",
			"points": [[0, 30], [10, 30], [10, 40]], "breakable": {"kind": "tree"}}
	var errors := _load([forest], _valid_rules())
	_expect(errors, "a breakable obstacle must be a box")
	_expect(errors, "a breakable tree needs look tree, got 'forest'")
	var cliff := SimTestUtil.box("c1", "high", Vector2(20, -20), 4.0, 4.0, 0.0, 12.0)
	cliff["terrain"] = "cliff"
	cliff["look"] = "wall"
	cliff["breakable"] = {"kind": "wall"}
	_expect(_load([cliff], _valid_rules()), "only a plain obstacle (no terrain key) can be breakable")


func test_the_kind_must_fit_the_look_and_the_obstacle_must_be_high() -> void:
	var t := _tree()
	t["look"] = "wall"
	_expect(_load([t], _valid_rules()), "a breakable tree needs look tree, got 'wall'")
	var w := _wall()
	w["height"] = "low"
	_expect(_load([w], _valid_rules()), "must have height \"high\"")
	var b := _house()
	b["look"] = "barn"
	assert_eq(_load([b], _valid_rules()), PackedStringArray(), "a barn may be a house")


# --- fence ----------------------------------------------------------------------------------------------------

func _fence() -> Dictionary:
	var o := SimTestUtil.box("fence_b", "low", Vector2(0, -30), 8.0, 0.4, 0.0, 1.2)
	o["look"] = "fence"
	o["breakable"] = {"kind": "fence"}
	return o


func test_a_low_fence_with_look_fence_is_valid_and_the_new_looks_are_known() -> void:
	assert_eq(_load([_fence()], _valid_rules()), PackedStringArray())
	var plain := _fence()
	plain.erase("breakable")
	assert_eq(_load([plain], _valid_rules()), PackedStringArray(), "look fence alone is fine")
	for look in ["road_main", "street", "path", "yard", "garden", "road"]:
		var g := {"id": "g_" + look, "kind": "box", "center": [0, 20], "size": [4, 4], "look": look}
		assert_eq(_load([], _valid_rules(), [g]), PackedStringArray(), "ground look %s" % look)
	var bad := {"id": "g_x", "kind": "box", "center": [0, 20], "size": [4, 4], "look": "tarmac"}
	_expect(_load([], _valid_rules(), [bad]), "tarmac")
	var live := DataDB.new()
	assert_eq(live.load_dir("res://data"), PackedStringArray(), "the live data has the view entries of every ground look")


func test_a_fence_must_be_low_look_fence_and_a_wall_must_not_be() -> void:
	var high := _fence()
	high["height"] = "high"
	_expect(_load([high], _valid_rules()), "a breakable fence must have height \"low\"")
	var wrong := _fence()
	wrong["look"] = "hedge"
	_expect(_load([wrong], _valid_rules()), "a breakable fence needs look fence, got 'hedge'")
	var stray := _fence()
	stray["breakable"]["remnant"] = [{"center": [0, -30], "size": [1, 1], "height_m": 1}]
	_expect(_load([stray], _valid_rules()), "only a house has remnant boxes")
	var low_wall := _wall()
	low_wall["height"] = "low"
	_expect(_load([low_wall], _valid_rules()), "must have height \"high\"")
	var r := _valid_rules()
	r.erase("fence")
	_expect(_load([], r), "rules/scenery.json: fence: missing required key")


# --- remnants ---------------------------------------------------------------------------------------------------

func test_a_remnant_outside_the_footprint_is_rejected() -> void:
	var h := _house()
	h["breakable"]["remnant"] = [{"center": [-5, -3], "size": [4, 4], "height_m": 3}]   # x -7..-3: 1 m outside (the house is x +-6)
	_expect(_load([h], _valid_rules()), "the remnant box lies outside the house footprint")
	var rotated := _house()
	rotated["breakable"]["remnant"] = [{"center": [0, 0], "size": [8, 8], "heading_deg": 45, "height_m": 3}]   # its corners reach 5.7 m: past z +-5
	_expect(_load([rotated], _valid_rules()), "the remnant box lies outside the house footprint")


func test_a_remnant_taller_than_the_house_or_a_missing_or_stray_remnant_is_rejected() -> void:
	var tall := _house()
	tall["breakable"]["remnant"][0]["height_m"] = 6.5
	_expect(_load([tall], _valid_rules()), "remnant[0].height_m: a remnant is not taller than its house (6.0 m)")
	var none := _house()
	none["breakable"].erase("remnant")
	_expect(_load([none], _valid_rules()), "a breakable house needs at least one remnant box")
	var empty := _house()
	empty["breakable"]["remnant"] = []
	_expect(_load([empty], _valid_rules()), "a breakable house needs at least one remnant box")
	var stray := _wall()
	stray["breakable"]["remnant"] = [{"center": [-20, 20], "size": [1, 1], "height_m": 1}]
	_expect(_load([stray], _valid_rules()), "only a house has remnant boxes")
	var bad := _house()
	bad["breakable"]["remnant"][0].erase("size")
	_expect(_load([bad], _valid_rules()), "remnant[0].size: missing required key")


func test_a_remnant_id_may_not_collide_with_an_obstacle() -> void:
	var clash := SimTestUtil.box("house_b_remnant_0", "low", Vector2(30, 30), 2.0, 2.0)
	_expect(_load([_house(), clash], _valid_rules()), "duplicate obstacle id 'house_b_remnant_0'")


# --- rules ---------------------------------------------------------------------------------------------------------

func test_a_breakable_map_needs_the_scenery_rules() -> void:
	_expect(_load([_tree()]), "a breakable obstacle needs rules/scenery.json")


func test_scenery_rules_are_checked() -> void:
	var r := _valid_rules()
	r["wall"]["hp"] = 0
	_expect(_load([], r), "rules/scenery.json: wall.hp: must be > 0")
	r = _valid_rules()
	r.erase("house")
	_expect(_load([], r), "rules/scenery.json: house: missing required key")
	r = _valid_rules()
	r["wall"]["tank_contact"] = true
	_expect(_load([], r), "wall.tank_contact: only a tree or a fence breaks on tank contact")
	r = _valid_rules()
	r["tree"]["he_mult"] = "big"
	_expect(_load([], r), "tree.he_mult: expected a number")
	r = _valid_rules()
	r.erase("source")
	_expect(_load([], r), "source: missing required key")


# --- obstacle `prop` ids of the village kit ----------------------------------------------------------------------

## Loads a copy of the live data (it has the world kit) with obstacle 0 of lanes_01 forced to `prop` [param prop]; [param manifest] (a village kit manifest) is written
## to view/village_kit.json when not null, the contract id list is removed when [param drop_ids].
func _load_with_prop(prop: String, manifest: Variant = null, drop_ids: bool = false) -> PackedStringArray:
	var dir := SimTestUtil.tmp_path("pl_test_prop_%d" % _tmp_dirs.size())
	_remove_recursive(dir)
	_copy_recursive("res://data", dir)
	_tmp_dirs.append(dir)
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/maps/lanes_01.json"))
	map["obstacles"][0]["prop"] = prop
	_write(dir + "/maps/lanes_01.json", map)
	if manifest != null:
		_write(dir + "/view/village_kit.json", manifest)
	if drop_ids:   # neither the contract list nor the (real) manifest
		DirAccess.remove_absolute(dir + "/view/village_kit_ids.json")
		DirAccess.remove_absolute(dir + "/view/village_kit.json")
	return DataDB.new().load_dir(dir)


func test_every_contract_kit_id_is_accepted_without_a_manifest() -> void:
	var ids: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/view/village_kit_ids.json"))
	assert_eq((ids["props"] as Array).size(), 30, "the 14 building / wall ids, the 7 decorative ones and the 9 vt_ town kit ids")
	for id: String in ids["props"]:
		assert_eq(_load_with_prop(id), PackedStringArray(), id)


func test_an_unknown_prop_is_still_rejected_and_the_known_world_kit_prop_is_fine() -> void:
	_expect(_load_with_prop("vk_not_in_the_contract"), "unknown world-kit prop 'vk_not_in_the_contract'")
	assert_eq(_load_with_prop("house_a"), PackedStringArray(), "a world.json kit prop")
	_expect(_load_with_prop("vk_house_halftimber", null, true), "unknown world-kit prop 'vk_house_halftimber'")


func test_the_manifests_props_are_accepted_and_its_shape_is_checked() -> void:
	assert_eq(_load_with_prop("vk_extra_prop", {"props": {"vk_extra_prop": {"height_m": 3.0}}}), PackedStringArray(), "a manifest prop (no id / source needed)")
	_expect(_load_with_prop("vk_extra_prop"), "unknown world-kit prop 'vk_extra_prop'")
	_expect(_load_with_prop("house_a", {"props": {"vk_x": 5}}), "props.vk_x: expected an object")
	_expect(_load_with_prop("house_a", {"props": [1]}), "props: expected an object")


# --- map `dressing` (view-only decorative props) -----------------------------------------------------------------

func _dressing_map(entries: Array, prop_world: bool = true) -> PackedStringArray:
	var dir := SimTestUtil.tmp_path("pl_test_dressing_%d" % _tmp_dirs.size())
	_remove_recursive(dir)
	_copy_recursive("res://data", dir)
	_tmp_dirs.append(dir)
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/maps/lanes_01.json"))
	map["dressing"] = entries
	_write(dir + "/maps/lanes_01.json", map)
	return DataDB.new().load_dir(dir)


func _dress(id: String, prop: String, center: Array = [10, 10]) -> Dictionary:
	return {"id": id, "prop": prop, "center": center, "heading_deg": 30, "size": [2, 1]}


func test_dressing_with_known_props_is_valid_and_the_decorative_contract_ids_are_listed() -> void:
	var ids: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/view/village_kit_ids.json"))
	for id in ["vk_gateposts_stone", "vk_gate_wood", "vk_well", "vk_trough", "vk_woodpile", "vk_cart_farm", "vk_laundry_line"]:
		assert_true((ids["props"] as Array).has(id), id)
	assert_eq(_dressing_map([_dress("d1", "vk_well"), _dress("d2", "vk_cart_farm", [-20, 5]), {"id": "d3", "prop": "house_a", "center": [0, 0]}]), PackedStringArray())
	assert_eq(_dressing_map([]), PackedStringArray(), "an empty list is fine")


func test_dressing_is_checked_for_unique_ids_bounds_prop_and_shape() -> void:
	_expect(_dressing_map([_dress("d1", "vk_well"), _dress("d1", "vk_trough")]), "dressing[1].id: duplicate dressing id 'd1'")
	_expect(_dressing_map([_dress("d1", "vk_well", [9999, 0])]), "dressing[0].center: dressing lies outside the map bounds")
	_expect(_dressing_map([_dress("d1", "vk_no_such_prop")]), "dressing[0].prop: unknown world-kit prop 'vk_no_such_prop'")
	_expect(_dressing_map([{"id": "d1", "prop": "vk_well"}]), "dressing[0].center: missing required key")
	var flat := _dress("d1", "vk_well")
	flat["size"] = [0, 1]
	_expect(_dressing_map([flat]), "dressing[0].size: width and depth must be > 0")
	_expect(_dressing_map([5]), "dressing[0]: expected an object")


func test_dressing_is_invisible_to_the_sim() -> void:
	var db := SimTestUtil.new_db({"map_mut": func(m: Dictionary) -> void:
		m["dressing"] = [{"id": "d1", "prop": "vk_well", "center": [5, 5]}]})
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.add_seat(0, "t_med")
	setup.add_seat(1, "t_med")
	var with_dressing := Match.new(db, setup, 1)
	var plain := Match.new(SimTestUtil.new_db(), setup, 1)
	assert_eq(with_dressing.state.map.obstacles.size(), 0, "no collider")
	assert_eq(with_dressing.state_hash(), plain.state_hash(), "not hashed")


# --- fence tank_contact, the view keys of round 2 -------------------------------------------------------------------

func test_a_fence_must_break_on_contact_and_absent_means_true() -> void:
	var r := _valid_rules()
	r["fence"]["tank_contact"] = false
	_expect(_load([], r), "fence.tank_contact: a fence always breaks on hull contact")
	var absent := _valid_rules()
	absent["fence"].erase("tank_contact")
	absent["tree"].erase("tank_contact")
	assert_eq(_load([], absent), PackedStringArray())
	assert_true(SceneryRules.from_dict(absent).tank_contact_of(&"fence"), "an absent key is true for a fence")
	assert_false(SceneryRules.from_dict(absent).tank_contact_of(&"tree"), "and false for a tree as before")


## Loads a copy of the live data after [param mutate] changed its view/world.json `map` part; returns the errors.
func _load_world(mutate: Callable) -> PackedStringArray:
	var dir := SimTestUtil.tmp_path("pl_test_world_%d" % _tmp_dirs.size())
	_remove_recursive(dir)
	_copy_recursive("res://data", dir)
	_tmp_dirs.append(dir)
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/view/world.json"))
	mutate.call(world["map"])
	_write(dir + "/view/world.json", world)
	return DataDB.new().load_dir(dir)


func test_the_live_world_json_round_2_keys_validate() -> void:
	assert_eq(_load_world(func(_m: Dictionary) -> void: pass), PackedStringArray())


func test_world_scenery_fence_and_kit_dressing_keys_are_checked() -> void:
	_expect(_load_world(func(m: Dictionary) -> void: m["scenery"]["fence"]["prop"] = "no_such_prop"), "map.scenery.fence.prop: unknown kit prop 'no_such_prop'")
	_expect(_load_world(func(m: Dictionary) -> void: m["scenery"]["fence"]["width_min"] = 2.0), "map.scenery.fence.width_min: must not be above width_max")
	_expect(_load_world(func(m: Dictionary) -> void: m["scenery"]["fence"].erase("spacing_m")), "map.scenery.fence.spacing_m: missing required key")
	_expect(_load_world(func(m: Dictionary) -> void: m["kit"]["dressing"]["default"] = "nope"), "map.kit.dressing.default: unknown kit prop 'nope'")
	_expect(_load_world(func(m: Dictionary) -> void: m["kit"]["dressing"]["fallback"]["vk_gate_wood"]["prop"] = "nope"), "map.kit.dressing.fallback.vk_gate_wood.prop: unknown kit prop")
	_expect(_load_world(func(m: Dictionary) -> void: m["kit"]["dressing"]["fallback"]["vk_gate_wood"]["scale"] = 0), "map.kit.dressing.fallback.vk_gate_wood.scale: must be > 0")
	_expect(_load_world(func(m: Dictionary) -> void: m["kit"]["dressing"]["fallback"]["vk_well"]["pieces"][0]["prop"] = "nope"), "vk_well.pieces[0].prop: unknown kit prop 'nope'")
	_expect(_load_world(func(m: Dictionary) -> void: m["kit"]["dressing"]["fallback"]["vk_well"]["pieces"][0]["scale"] = [0.5, 0.0, 0.5]), "vk_well.pieces[0].scale: every factor must be > 0")
	_expect(_load_world(func(m: Dictionary) -> void: m["kit"]["dressing"]["fallback"]["vk_well"]["pieces"] = []), "vk_well.pieces: needs a non-empty list")
	_expect(_load_world(func(m: Dictionary) -> void: m["kit"]["door_minus_z"] = ["not_a_prop"]), "map.kit.door_minus_z: unknown kit prop 'not_a_prop'")
	assert_eq(_load_world(func(m: Dictionary) -> void: m["kit"].erase("village_kit_defaults")), PackedStringArray(), "optional")
	_expect(_load_world(func(m: Dictionary) -> void: m["kit"]["village_kit_defaults"]["tall_height_m"] = 0), "map.kit.village_kit_defaults.tall_height_m: must be > 0")
	_expect(_load_world(func(m: Dictionary) -> void: m["kit"]["village_kit_defaults"]["fair_tall"] = "yes"), "village_kit_defaults.fair_tall: expected true or false")
	_expect(_load_world(func(m: Dictionary) -> void: m["kit"]["village_kit_defaults"] = 5), "map.kit.village_kit_defaults: expected an object")


func test_world_clutter_yard_props_thickness_decal_and_road_keys_are_checked() -> void:
	_expect(_load_world(func(m: Dictionary) -> void: m["kit"]["clutter"]["yard_band_m"] = [3.0, 0.8]), "map.kit.clutter.yard_band_m")
	_expect(_load_world(func(m: Dictionary) -> void: m["kit"]["clutter"]["yard_max"] = -1), "map.kit.clutter.yard_max")
	_expect(_load_world(func(m: Dictionary) -> void: m["kit"]["clutter"]["avoid_decals"]["tarmac"] = 2.0), "avoid_decals.tarmac: unknown ground look")
	_expect(_load_world(func(m: Dictionary) -> void: m["kit"]["clutter"]["avoid_decals"]["road"] = -1.0), "avoid_decals.road: must be >= 0")
	_expect(_load_world(func(m: Dictionary) -> void: m["kit"]["clutter"]["props"]["yard"] = ["nope"]), "map.kit.clutter.props.yard: unknown kit prop 'nope'")
	_expect(_load_world(func(m: Dictionary) -> void: m["kit"]["props"]["fence_wood_low"]["tint"] = [1.0, -1.0, 1.0]), "tint: colour multipliers must be >= 0")
	_expect(_load_world(func(m: Dictionary) -> void: m["kit"]["props"]["fence_wood_low"]["min_thickness_m"] = 9.0), "min_thickness_m: must not be above max_thickness_m")
	_expect(_load_world(func(m: Dictionary) -> void: m["terrain"]["splat"]["decals"]["street"]["verge"]["layer"] = "grass"), "decals.street.verge.layer: must be a painted ground layer")
	_expect(_load_world(func(m: Dictionary) -> void: m["terrain"]["splat"]["decals"]["yard"].erase("strength2")), "decals.yard.strength2: missing required key")
	_expect(_load_world(func(m: Dictionary) -> void: m["terrain"]["splat"]["decals"]["yard"]["layer2"] = "grass"), "decals.yard.layer2: must be a painted ground layer")
	_expect(_load_world(func(m: Dictionary) -> void: m["terrain"]["road"]["edge"]["amp_m"] = -1.0), "map.terrain.road.edge.amp_m: must be >= 0")
	_expect(_load_world(func(m: Dictionary) -> void: m["terrain"]["road"]["street"]["kerb_dark"] = 2.0), "map.terrain.road.street.kerb_dark: must be between 0 and 1")


func test_a_dressing_fallback_may_be_pieces_only_or_prop_and_scale_only() -> void:
	assert_eq(_load_world(func(m: Dictionary) -> void:
		var well: Dictionary = m["kit"]["dressing"]["fallback"]["vk_well"]
		well.erase("prop")
		well.erase("scale")), PackedStringArray(), "pieces alone: no dummy prop / scale needed")
	assert_eq(_load_world(func(m: Dictionary) -> void:
		m["kit"]["dressing"]["fallback"]["vk_well"] = {"prop": "rock_outcrop_s", "scale": 0.6}), PackedStringArray(), "the one-piece form")
	_expect(_load_world(func(m: Dictionary) -> void: m["kit"]["dressing"]["fallback"]["vk_well"] = {"prop": "rock_outcrop_s"}), "vk_well.scale: missing required key")


# --- round 2 hierarchy keys and the real village kit manifest -------------------------------------------------------

func _load_manifest(mutate: Callable) -> PackedStringArray:
	var dir := SimTestUtil.tmp_path("pl_test_manifest_%d" % _tmp_dirs.size())
	_remove_recursive(dir)
	_copy_recursive("res://data", dir)
	_tmp_dirs.append(dir)
	var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/view/village_kit.json"))
	mutate.call(m)
	_write(dir + "/view/village_kit.json", m)
	return DataDB.new().load_dir(dir)


func _asset(m: Dictionary, id: String) -> Dictionary:
	for a: Dictionary in m["assets"]:
		if a["id"] == id:
			return a
	return {}


func test_the_real_village_kit_manifest_validates_and_its_ids_are_accepted_as_props() -> void:
	assert_eq(_load_manifest(func(_m: Dictionary) -> void: pass), PackedStringArray())
	var ids: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/view/village_kit.json"))
	assert_gt((ids["assets"] as Array).size(), 20)
	assert_eq(_load_with_prop("vk_well", {"assets": [{"id": "vk_only_in_the_manifest"}]}), PackedStringArray(), "a contract id")
	assert_eq(_load_with_prop("vk_only_in_the_manifest", {"assets": [{"id": "vk_only_in_the_manifest"}]}), PackedStringArray(), "an assets[].id")


func test_manifest_asset_entries_are_checked_lightly() -> void:
	_expect(_load_manifest(func(m: Dictionary) -> void: m["assets"][1]["id"] = m["assets"][0]["id"]), "assets[1].id: duplicate asset id")
	_expect(_load_manifest(func(m: Dictionary) -> void: _asset(m, "vk_house_halftimber")["fit"] = "squash"), "fit: 'squash' is not one of")
	_expect(_load_manifest(func(m: Dictionary) -> void: _asset(m, "vk_house_halftimber")["blocks"] = "some"), "blocks: 'some' is not one of")
	_expect(_load_manifest(func(m: Dictionary) -> void: _asset(m, "vk_house_halftimber")["footprint_m"] = [0, 8]), "footprint_m: both sides must be > 0")
	_expect(_load_manifest(func(m: Dictionary) -> void: _asset(m, "vk_wall_brick_high")["segment_m"] = null), "a tile asset needs its segment length")
	_expect(_load_manifest(func(m: Dictionary) -> void: _asset(m, "vk_wall_brick_high")["segment_m"] = -2), "segment_m: null or a number > 0")
	_expect(_load_manifest(func(m: Dictionary) -> void: _asset(m, "vk_house_halftimber")["breakable"] = "castle"), ".breakable: null or one of house, wall, fence, tree")
	_expect(_load_manifest(func(m: Dictionary) -> void: _asset(m, "vk_house_halftimber")["broken"] = {"xn": "a"}), ".broken: an id, {xn, xp} or {tile}")
	_expect(_load_manifest(func(m: Dictionary) -> void: _asset(m, "vk_house_halftimber").erase("remnant_box")), "a breakable house needs a remnant_box")
	_expect(_load_manifest(func(m: Dictionary) -> void: _asset(m, "vk_wall_brick_high")["broken"] = null), "a breakable wall needs {tile}")
	_expect(_load_manifest(func(m: Dictionary) -> void: _asset(m, "vk_house_halftimber")["remnant_box"]["xn"]["center"] = [-9.0, 0.0]), "remnant_box.xn: the remnant box lies outside the footprint")
	_expect(_load_manifest(func(m: Dictionary) -> void: _asset(m, "vk_house_halftimber")["remnant_box"]["xn"]["size"] = [0, 7]), "remnant_box.xn.size: both sides must be > 0")
	_expect(_load_manifest(func(m: Dictionary) -> void: _asset(m, "vk_house_halftimber")["remnant_box"]["xq"] = {}), "remnant_box.xq: only xn and xp")
	_expect(_load_manifest(func(m: Dictionary) -> void: _asset(m, "vk_house_halftimber")["kit_props_entry"]["range_m"] = -1), "kit_props_entry.range_m: must be >= 0")
	_expect(_load_manifest(func(m: Dictionary) -> void: m["assets"] = {}), "assets: expected a list")
	assert_eq(_load_manifest(func(m: Dictionary) -> void: _asset(m, "vk_house_halftimber")["broken"] = {"xn": "a", "xp": "b"}), PackedStringArray())


func test_world_road_main_street_additions_track_kinds_and_thin_tile_keys_are_checked() -> void:
	_expect(_load_world(func(m: Dictionary) -> void: m["terrain"]["road"]["main"]["edge_share"] = 2.0), "map.terrain.road.main.edge_share: must be between 0 and 1")
	_expect(_load_world(func(m: Dictionary) -> void: m["terrain"]["road"]["main"].erase("verge_dark")), "map.terrain.road.main.verge_dark: missing required key")
	_expect(_load_world(func(m: Dictionary) -> void: m["terrain"]["road"]["main"]["tint"] = [0.4, 0.3]), "map.terrain.road.main.tint")
	_expect(_load_world(func(m: Dictionary) -> void: m["terrain"]["road"]["street"]["cobble_scale_m"] = 0), "map.terrain.road.street.cobble_scale_m: must be > 0")
	_expect(_load_world(func(m: Dictionary) -> void: m["terrain"]["road"]["street"]["tint_mix"] = -0.1), "road.street.tint_mix: must be between 0 and 1")
	_expect(_load_world(func(m: Dictionary) -> void: m["terrain"]["splat"]["track"]["kinds"]["road_main"] = 300), "track.kinds.road_main: expected a whole number 0..255")
	_expect(_load_world(func(m: Dictionary) -> void: m["terrain"]["splat"]["track"]["kinds"]["tarmac"] = 5), "track.kinds.tarmac: unknown ground look")
	_expect(_load_world(func(m: Dictionary) -> void: m["terrain"]["splat"]["track"]["decal_looks"] = ["tarmac"]), "track.decal_looks: unknown ground look 'tarmac'")
	_expect(_load_world(func(m: Dictionary) -> void: m["kit"]["village_kit_defaults"]["thin_tile_depth_m"] = 0), "village_kit_defaults.thin_tile_depth_m: must be > 0")
	_expect(_load_world(func(m: Dictionary) -> void: m["kit"]["village_kit_defaults"]["thin_tile_max_thickness_m"] = "x"), "village_kit_defaults.thin_tile_max_thickness_m: expected a number")
	assert_eq(_load_world(func(m: Dictionary) -> void:
		m["terrain"]["road"].erase("main")
		m["terrain"]["splat"].erase("track")
		m["kit"]["village_kit_defaults"].erase("thin_tile_depth_m")), PackedStringArray(), "all optional (frozen fixtures lack them)")


func test_street_tint_and_cobble_go_together_and_track_kinds_are_ordered_and_distinct() -> void:
	_expect(_load_world(func(m: Dictionary) -> void: m["terrain"]["road"]["street"].erase("cobble")), "map.terrain.road.street: tint, tint_mix, cobble and cobble_scale_m go together")
	_expect(_load_world(func(m: Dictionary) -> void:
		for k: String in ["tint_mix", "cobble", "cobble_scale_m"]:
			m["terrain"]["road"]["street"].erase(k)), "go together (have tint)")
	assert_eq(_load_world(func(m: Dictionary) -> void:
		for k: String in ["tint", "tint_mix", "cobble", "cobble_scale_m"]:
			m["terrain"]["road"]["street"].erase(k)), PackedStringArray(), "none of the four is fine (frozen fixtures)")
	_expect(_load_world(func(m: Dictionary) -> void: m["terrain"]["splat"]["track"]["kinds"]["street"] = 200), "kinds.street: must be below road_main")
	_expect(_load_world(func(m: Dictionary) -> void: m["terrain"]["splat"]["track"]["kinds"]["street"] = 180), "kind byte 180 is already used")
	_expect(_load_world(func(m: Dictionary) -> void: m["terrain"]["splat"]["track"]["kinds"]["street"] = 0), "must lie between the road decal (0) and the lane (255)")
	_expect(_load_world(func(m: Dictionary) -> void: m["terrain"]["splat"]["track"]["kinds"]["road_main"] = 255), "kinds.road_main: must lie between the road decal (0) and the lane (255)")


# --- round 3: crush classes, tree fields, outlines (ADR 0070) ---------------------------------------------------------------

func _crush_tree(crush: String = "tree_large") -> Dictionary:
	var o := SimTestUtil.box("tree_c", "high", Vector2(20, 20), 0.9, 0.9, 0.0, 9.0)
	o["look"] = "tree"
	o["breakable"] = {"kind": "tree", "crush": crush, "canopy_m": 5.5, "prop": "tree_oak", "scale": 0.92, "yaw_deg": 137.0, "group": "forest_w_12"}
	return o


func test_a_round_3_tree_with_every_new_field_and_the_crush_classes_are_valid_and_parsed() -> void:
	var small := _crush_tree("tree_small")
	small["id"] = "tree_s"
	small["breakable"].erase("canopy_m")
	assert_eq(_load([_crush_tree(), small], _valid_rules()), PackedStringArray())
	var rules := SceneryRules.from_dict(_valid_rules())
	assert_eq(rules.min_impact_mps, 2.0)
	assert_eq(rules.crush_classes.size(), 6)
	var large := rules.crush_class_of(&"tree_large")
	assert_eq([large.min_weight_t, large.break_momentum, large.chip_momentum, large.keep_min, large.keep_max], [20.0, 180.0, 60.0, 0.35, 0.85])
	assert_false(large.yields())
	assert_true(rules.crush_class_of(&"tree_small").yields())
	assert_null(rules.crush_class_of(&"nope"))
	var map := SimTestUtil.base_map()
	map["obstacles"] = [_crush_tree()]
	var m := MapDef.from_dict("m", map, SimRules.from_dicts(SimTestUtil.new_db().rules("sim"), SimTestUtil.new_db().rules("armour")))
	var t := m.obstacles[0]
	assert_eq([t.crush_class, t.canopy_m, t.tree_prop, t.tree_scale, t.tree_yaw_deg, t.group, t.hp_mult], [&"tree_large", 5.5, "tree_oak", 0.92, 137.0, "forest_w_12", 1.0])
	assert_almost_eq(t.poly.max_pt.x - t.poly.min_pt.x, 0.9, 1e-5, "poly = the trunk box")
	assert_almost_eq(t.sight().max_pt.x - t.sight().min_pt.x, 5.5, 1e-5, "sight = the canopy square")
	assert_almost_eq(t.sight().max_pt.y - t.sight().min_pt.y, 5.5, 1e-5)
	assert_almost_eq(t.sight().centroid.distance_to(t.poly.centroid), 0.0, 1e-5)


func test_crush_on_walls_fences_and_hp_mult_are_valid_and_a_tree_without_crush_still_is() -> void:
	var w := _wall()
	w["breakable"]["crush"] = "wall_brick"
	w["breakable"]["hp_mult"] = 3.0
	var f := _fence()
	f["breakable"]["crush"] = "fence"
	var h := _house()
	h["breakable"]["hp_mult"] = 2.5
	assert_eq(_load([_tree(), w, f, h], _valid_rules()), PackedStringArray())


func test_a_crush_class_must_exist_and_fit_the_kind() -> void:
	_expect(_load([_crush_tree("tree_giant")], _valid_rules()), "unknown crush class 'tree_giant'")
	_expect(_load([_crush_tree("wall_low")], _valid_rules()), "a tree uses a class named tree_*, got 'wall_low'")
	var w := _wall()
	w["breakable"]["crush"] = "tree_small"
	_expect(_load([w], _valid_rules()), "a wall uses a class named wall_*, got 'tree_small'")
	var f := _fence()
	f["breakable"]["crush"] = "wall_low"
	_expect(_load([f], _valid_rules()), "a fence uses a class named fence")
	var h := _house()
	h["breakable"]["crush"] = "wall_low"
	_expect(_load([h], _valid_rules()), "a house has no crush class (houses and barns are solid to rams)")
	var r := _valid_rules()
	r.erase("crush")
	_expect(_load([_crush_tree()], r), "needs the `crush` block of rules/scenery.json")


func test_the_tree_only_keys_the_canopy_and_unknown_keys_are_checked() -> void:
	var w := _wall()
	w["breakable"]["canopy_m"] = 4.0
	_expect(_load([w], _valid_rules()), "breakable.canopy_m: only a tree has canopy_m")
	var t := _crush_tree()
	t["breakable"]["canopy_m"] = 0.5
	_expect(_load([t], _valid_rules()), "the canopy square (0.5 m) must not be smaller than the trunk box (0.9 m)")
	t = _crush_tree()
	t["breakable"]["scale"] = 0
	_expect(_load([t], _valid_rules()), "breakable.scale: must be > 0")
	t = _crush_tree()
	t["breakable"]["hp_mult"] = 0
	_expect(_load([t], _valid_rules()), "breakable.hp_mult: must be > 0")
	t = _crush_tree()
	t["breakable"]["colour"] = "red"
	_expect(_load([t], _valid_rules()), "breakable.colour: unknown key")
	t = _crush_tree()
	t["breakable"]["yaw_deg"] = "north"
	_expect(_load([t], _valid_rules()), "breakable.yaw_deg: expected a number")


func test_the_crush_classes_of_the_rules_are_checked() -> void:
	var r := _valid_rules()
	r["crush"]["classes"]["tree_large"]["chip_momentum"] = 200
	_expect(_load([], r), "tree_large.chip_momentum: must be below break_momentum (180.0)")
	r = _valid_rules()
	r["crush"]["classes"]["tree_large"]["keep_min"] = 0.9
	_expect(_load([], r), "tree_large.keep_min: must not be above keep_max (0.85)")
	r = _valid_rules()
	(r["crush"]["classes"]["tree_small"] as Dictionary).erase("keep")
	_expect(_load([], r), "tree_small.keep: a class that yields to any hull (break_momentum 0) needs keep")
	r = _valid_rules()
	r["crush"]["classes"]["tree_small"]["chip_momentum"] = 5
	_expect(_load([], r), "tree_small.chip_momentum: a class that yields to any hull (break_momentum 0) has only keep")
	r = _valid_rules()
	r["crush"]["classes"]["tree_large"]["keep"] = 0.5
	_expect(_load([], r), "tree_large.keep: only a class that yields to any hull")
	r = _valid_rules()
	(r["crush"]["classes"]["wall_low"] as Dictionary).erase("keep_max")
	_expect(_load([], r), "wall_low.keep_max: missing required key")
	r = _valid_rules()
	(r["crush"]["classes"]["wall_low"] as Dictionary).erase("chip_max_frac")
	_expect(_load([], r), "wall_low.chip_max_frac: missing required key")
	r = _valid_rules()
	r["crush"]["classes"]["wall_low"]["chip_max_frac"] = 1.5
	_expect(_load([], r), "wall_low.chip_max_frac: must be in (0, 1]")
	r = _valid_rules()
	r["crush"]["classes"]["tree_small"]["chip_max_frac"] = 0.5
	_expect(_load([], r), "tree_small.chip_max_frac: a class that yields to any hull (break_momentum 0) has only keep")
	r = _valid_rules()
	r["crush"]["classes"]["wall_low"]["keep_min"] = 0
	_expect(_load([], r), "wall_low.keep_min: must be in (0, 1]")
	r = _valid_rules()
	r["crush"]["classes"]["bush"] = {"min_weight_t": 0, "break_momentum": 0, "keep": 1.0}
	_expect(_load([], r), "crush.classes.bush: a class id is `fence` or starts with `tree_` / `wall_`")
	r = _valid_rules()
	r["crush"]["classes"]["wall_low"]["weight"] = 3
	_expect(_load([], r), "wall_low.weight: unknown key")
	r = _valid_rules()
	r["crush"]["min_impact_mps"] = 0
	_expect(_load([], r), "crush.min_impact_mps: must be > 0")
	r = _valid_rules()
	r["crush"].erase("classes")
	_expect(_load([], r), "crush.classes: missing required key")


func test_tree_groups_and_backdrop_forests_are_accepted_and_checked() -> void:
	var dir := SimTestUtil.tmp_path("pl_test_outlines_%d" % _tmp_dirs.size())
	_remove_recursive(dir)
	_copy_recursive("res://tests/fixtures/data_valid", dir)
	_tmp_dirs.append(dir)
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/" + MAP))
	map["tree_groups"] = [{"id": "forest_a", "points": [[0, 0], [10, 0], [10, 10], [0, 10]]}]
	map["backdrop_forests"] = [{"id": "edge_n", "points": [[-100, 99], [100, 99], [100, 130], [-100, 130]]}]
	_write(dir + "/" + MAP, map)
	assert_eq(DataDB.new().load_dir(dir), PackedStringArray())
	var db := DataDB.new()
	db.load_dir(dir)
	var parsed := MapDef.from_dict("test_arena", db.map("test_arena"), SimRules.from_dicts(db.rules("sim"), db.rules("armour")))
	assert_eq(parsed.tree_groups.size(), 1)
	assert_eq(parsed.tree_groups[0]["id"], "forest_a")
	assert_eq((parsed.tree_groups[0]["points"] as PackedVector2Array).size(), 4)
	map["tree_groups"] = [{"id": "a", "points": [[0, 0], [10, 0]]}, {"id": "a", "points": [[0, 0], [1, 0], [1, 1]]}, {"id": "c", "points": [[0, 0], [1], [2, 2]]}]
	map["backdrop_forests"] = [{"id": "b"}]
	_write(dir + "/" + MAP, map)
	var errors := DataDB.new().load_dir(dir)
	_expect(errors, "tree_groups[0].points: needs at least 3 points")
	_expect(errors, "tree_groups[1].id: duplicate id 'a'")
	_expect(errors, "tree_groups[2].points[1]: expected [x, z]")
	_expect(errors, "backdrop_forests[0].points: missing required key")

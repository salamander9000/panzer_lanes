extends GutTest
## The baked splat ([TerrainSplatBake]): every shipped map has a fresh bake (the key = map file + splat config + BAKE_VERSION), a bake loads to
## exactly what [method TerrainSplat.rasterise] gives (bytes and query answers), and a stale or missing bake falls back to the runtime build.

const TMP := "user://splat_bake_test/x.res"

var _db: DataDB
var _cfg: Dictionary
var _splat_cfg: Dictionary


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	_cfg = _db.view("world")
	_splat_cfg = _cfg["map"]["terrain"]["splat"]


func after_all() -> void:
	DirAccess.remove_absolute(TMP)


func _map(id: String) -> MapDef:
	return MapDef.from_dict(id, _db.map(id), SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))


func test_every_shipped_bake_is_fresh() -> void:
	for id in _db.map_ids():
		var res := TerrainSplatBake.load_for(id, _splat_cfg)
		assert_eq(res.state, "fresh", "the splat bake of %s is %s (map, map.terrain.splat or TerrainSplat.BAKE_VERSION changed): run tools/bake_splat.sh" % [id, res.state])
		if res.splat != null:
			assert_eq(res.splat.a.size(), res.splat.size.x * res.splat.size.y * 4, id)


func test_baked_splat_equals_a_fresh_rasterise() -> void:
	# the smallest maps: a field of decals + a cliff (skirmish_01), lanes + road decals + picture C (lanes_01, ~0.3 s). A rasteriser change
	# without a BAKE_VERSION bump fails here instead of showing a stale ground in the game.
	for id in ["skirmish_01", "lanes_01"]:
		var fresh := TerrainSplat.rasterise(_map(id), _cfg["map"]["terrain"])
		var res := TerrainSplatBake.load_for(id, _splat_cfg)
		assert_eq(res.state, "fresh", id)
		var baked := res.splat
		assert_not_null(baked, id)
		if baked == null:
			continue
		assert_eq(baked.size, fresh.size, "%s size" % id)
		assert_eq(baked.origin, fresh.origin)
		assert_eq(baked.extent, fresh.extent)
		assert_true(baked.a == fresh.a, "%s picture A: the same bytes as a fresh rasterise (bake stale? bump TerrainSplat.BAKE_VERSION and run tools/bake_splat.sh)" % id)
		assert_true(baked.b == fresh.b, "%s picture B" % id)
		assert_true(baked.c == fresh.c, "%s picture C" % id)
		assert_gt(fresh.c.size(), 0, "%s has picture C (the default look has tracks on)" % id)
		var step := Vector2(fresh.extent.x, fresh.extent.y) / 23.0
		for ix in range(0, 24):
			for iz in range(0, 24):
				var p := fresh.origin + Vector2(float(ix) * step.x, float(iz) * step.y)
				for layer in TerrainSplat.LAYERS:
					assert_eq(baked.weight_at(layer, p), fresh.weight_at(layer, p))
				assert_eq(baked.weight_at(TerrainSplat.WATER, p), fresh.weight_at(TerrainSplat.WATER, p))
				assert_eq(baked.lateral_at(p), fresh.lateral_at(p))
				assert_eq(baked.away_at(p), fresh.away_at(p))
		var outside := fresh.origin - Vector2(50.0, 50.0)
		assert_eq(baked.weight_at("road", outside), fresh.weight_at("road", outside), "outside the map: the edge pixel")


func test_save_and_load_roundtrip_is_lossless_and_key_checked() -> void:
	var map := _map("skirmish_01")
	var fresh := TerrainSplat.rasterise(map, _cfg["map"]["terrain"])
	assert_eq(TerrainSplatBake.save(fresh, "skirmish_01", _splat_cfg, TMP), OK)
	var res := TerrainSplatBake.load_for("skirmish_01", _splat_cfg, TMP)
	assert_eq(res.state, "fresh")
	assert_true(res.splat.a == fresh.a and res.splat.b == fresh.b and res.splat.c == fresh.c, "lossless")
	var other := _splat_cfg.duplicate(true)
	other["edge_soft_m"] = float(other["edge_soft_m"]) + 0.5
	assert_ne(TerrainSplatBake.key_for("skirmish_01", other), TerrainSplatBake.key_for("skirmish_01", _splat_cfg), "the splat config is part of the key")
	assert_eq(TerrainSplatBake.load_for("skirmish_01", other, TMP).state, "stale", "another config: stale, nothing loaded")
	assert_null(TerrainSplatBake.load_for("skirmish_01", other, TMP).splat)
	assert_ne(TerrainSplatBake.key_for("lanes_01", _splat_cfg), TerrainSplatBake.key_for("skirmish_01", _splat_cfg), "the map file is part of the key")
	assert_eq(TerrainSplatBake.key_for("skirmish_01", _splat_cfg), TerrainSplatBake.key_for("skirmish_01", _splat_cfg.duplicate(true)), "stable")
	assert_eq(TerrainSplatBake.load_for("skirmish_01", _splat_cfg, "user://splat_bake_test/nope.res").state, "missing")
	assert_eq(TerrainSplatBake.key_for("no_such_map", _splat_cfg), "", "a map without a data file has no key")
	assert_eq(TerrainSplatBake.load_for("no_such_map", _splat_cfg).state, "unkeyed")


func test_terrain_view_uses_a_fresh_bake() -> void:
	var tv: TerrainView = autofree(TerrainView.new())
	add_child(tv)
	tv.build(_map("skirmish_01"), _cfg)
	assert_eq(tv.splat_source, "baked")
	assert_not_null(tv.material.get_shader_parameter("splat_c"), "picture C comes with the bake")


func test_terrain_view_falls_back_to_the_runtime_build_when_the_bake_is_stale() -> void:
	var cfg := LookPresets.deep_merge(_cfg, {"map": {"terrain": {"splat": {"lane": {"soft_m": 2.5}}}}})   # a study look: another splat
	var tv: TerrainView = autofree(TerrainView.new())
	add_child(tv)
	var map := _map("lanes_01")
	tv.build(map, cfg)
	assert_eq(tv.splat_source, "runtime", "a stale bake is not used")
	var want := TerrainSplat.rasterise(map, cfg["map"]["terrain"])
	assert_true(tv.splat.a == want.a and tv.splat.b == want.b and tv.splat.c == want.c, "the runtime splat of the changed config")
	var shipped := TerrainSplat.rasterise(map, _cfg["map"]["terrain"])
	assert_false(tv.splat.a == shipped.a, "and it is not the bake's")


func test_terrain_view_without_a_map_file_rasterises_silently() -> void:
	var d: Dictionary = _db.map("skirmish_01").duplicate(true)
	var map := MapDef.from_dict("not_shipped", d, SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	var tv: TerrainView = autofree(TerrainView.new())
	add_child(tv)
	tv.build(map, _cfg)
	assert_eq(tv.splat_source, "runtime")
	assert_gt(tv.splat.a.size(), 0)

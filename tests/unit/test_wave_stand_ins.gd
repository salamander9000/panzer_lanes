extends GutTest
## ADR 0063 wave unit stand-ins (view only): every slot a wave composition uses has a model entry; the `scale` / `tint` keys of `models.json` `units`
## parse and do what they say (scaled glb root, tinted body materials, normal and super paint, the team marker untouched); the fire cue of each new unit
## (`audio.json` `fire_by_caliber_mm`, `fire_by_unit`); the blast of an HE shell with splash (`effects.json` `splash`).

var _db: DataDB
var _models: Dictionary
var _tank_cfg: Dictionary


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	_models = _db.view("models")
	_tank_cfg = _db.view("world")["tank"]


## Slot names of every composition (the top-level one and each wave profile's).
func _used_slots() -> Dictionary:
	var rules := _db.rules("match")
	var out: Dictionary = {}
	var lists: Array = [rules["composition"]]
	for p: String in rules.get("wave_profiles", {}):
		if (rules["wave_profiles"][p] as Dictionary).has("composition"):
			lists.append(rules["wave_profiles"][p]["composition"])
	for list: Array in lists:
		for e: Dictionary in list:
			out[str(e["slot"])] = true
	for key: String in ["wave_growth"]:
		if (rules.get(key) is Dictionary) and (rules[key] as Dictionary).has("slot"):
			out[str(rules[key]["slot"])] = true
	return out


func _view(def_id: String, super_wave: bool = false) -> UnitView:
	var rules := SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))
	var def := UnitDef.from_dict(def_id, _db.unit(def_id), rules)
	var u := UnitState.make_vehicle(1, 0, def, Vector2.ZERO, 0.0, 0, 0, 0)
	u.super_wave = super_wave
	var v: UnitView = autofree(UnitView.new())
	add_child(v)
	v.setup(u, _models, _tank_cfg, true)
	return v


func _body_materials(v: UnitView) -> Array[Material]:
	var out: Array[Material] = []
	for n in v.hull_root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == v._marker or mi.name == &"TrackL" or mi.name == &"TrackR":
			continue
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s)
			if m is ShaderMaterial and (m as ShaderMaterial).get_shader_parameter("albedo_tint") != null:
				out.append(m)
	return out


func test_every_unit_of_a_slot_a_composition_uses_has_a_model_entry() -> void:
	var slots := _used_slots()
	assert_gt(slots.size(), 5, "fast, armoured car, autocannon, AT, light and heavy siege")
	var units: Dictionary = _models["units"]
	for side: String in _db.rules("match")["sides"]:
		for slot: String in slots:
			var id: String = _db.rules("match")["sides"][side][slot]
			assert_true(units.has(id), "%s (%s %s) has a models.json units entry" % [id, side, slot])


func test_unit_entries_parse() -> void:
	for id: String in _models["units"]:
		var e: Dictionary = _models["units"][id]
		assert_not_null(load(String(e["scene"])), "%s: the glb loads" % id)
		if e.has("scale"):
			assert_gt(float(e["scale"]), 0.3, "%s: scale" % id)
			assert_lt(float(e["scale"]), 2.0, "%s: scale" % id)
		if e.has("tint"):
			assert_eq((e["tint"] as Array).size(), 4, "%s: tint is r, g, b, a" % id)
			for c in e["tint"]:
				assert_between(float(c), 0.0, 1.5, "%s: tint channel" % id)


func test_scale_shrinks_the_model_and_an_old_entry_stays_as_before() -> void:
	var small := _view("kubelwagen")
	assert_true(small.has_model)
	var root := small.hull_root.get_child(0) as Node3D
	assert_almost_eq(root.scale.x, float(_models["units"]["kubelwagen"]["scale"]), 0.0001)
	assert_eq(root.position, Vector3.ZERO, "the glb root stays on the ground")
	var old := _view("sdkfz222")
	assert_eq((old.hull_root.get_child(0) as Node3D).scale, Vector3.ONE, "no scale key = unchanged")


func test_stand_in_hitbox_matches_its_scaled_model() -> void:
	# the glb's body length scaled by the entry stays within 25 % of the data/units hitbox length (a stand-in, not a measured fit)
	var lengths := {"sdkfz222": 4.72, "m8_greyhound": 4.95}   # measured body lengths of the glbs (m, with the gun)
	for pair: Array in [["kubelwagen", "sdkfz222"], ["willys_jeep", "m8_greyhound"]]:
		var shape: Dictionary = _db.unit(pair[0])["shape"]
		var drawn: float = float(lengths[pair[1]]) * float(_models["units"][pair[0]]["scale"])
		assert_almost_eq(drawn, float(shape["length_m"]), float(shape["length_m"]) * 0.25, "%s: %.2f m drawn" % [pair[0], drawn])


func test_a_tint_multiplies_the_body_paint_but_not_the_team_marker() -> void:
	var tint := ViewUtil.color(_models["units"]["sdkfz251_9"]["tint"])
	var base := _body_materials(_view("sdkfz251_22"))
	var tinted := _body_materials(_view("sdkfz251_9"))
	assert_gt(tinted.size(), 0)
	assert_eq(tinted.size(), base.size(), "the same glb: the same body surfaces")
	for i in tinted.size():
		var a: Color = (base[i] as ShaderMaterial).get_shader_parameter("albedo_tint")
		var b: Color = (tinted[i] as ShaderMaterial).get_shader_parameter("albedo_tint")
		assert_eq(b, a * tint, "surface %d: albedo_tint x tint" % i)
		assert_ne(tinted[i], base[i])
	var v := _view("sdkfz251_9")
	var plain := _view("sdkfz251_22")
	assert_eq(v._marker.get_active_material(0).resource_name, plain._marker.get_active_material(0).resource_name)
	var mc: Color = ((v._marker.get_active_material(0)) as ShaderMaterial).get_shader_parameter("albedo_tint") \
			if v._marker.get_active_material(0) is ShaderMaterial else (v._marker.get_active_material(0) as StandardMaterial3D).albedo_color
	var pc: Color = ((plain._marker.get_active_material(0)) as ShaderMaterial).get_shader_parameter("albedo_tint") \
			if plain._marker.get_active_material(0) is ShaderMaterial else (plain._marker.get_active_material(0) as StandardMaterial3D).albedo_color
	assert_eq(mc, pc, "the team marker colour is not tinted")


func test_a_tinted_stand_in_still_wears_the_super_paint() -> void:
	var tint := ViewUtil.color(_models["units"]["m3_75_hmc"]["tint"])
	var sup := _body_materials(_view("m3_75_hmc", true))
	var normal := _body_materials(_view("m3_75_hmc", false))
	assert_gt(sup.size(), 0)
	var super_surfaces := 0
	for i in sup.size():
		if sup[i].resource_name.ends_with("_super_body"):
			super_surfaces += 1
			var t: Color = (sup[i] as ShaderMaterial).get_shader_parameter("albedo_tint")
			var base_src := load(str(_models["super_paint"][sup[i].resource_name.replace("_super_body", "_body")])) as ShaderMaterial
			assert_not_null(base_src)
			assert_eq(t, (base_src.get_shader_parameter("albedo_tint") as Color) * tint, "the super paint, tinted")
		assert_false(normal[i].resource_name.ends_with("_super_body"), "the normal unit keeps the normal paint")
	assert_gt(super_surfaces, 0, "the body wears the super paint under the tint")


func test_tinted_copies_are_shared_between_units() -> void:
	var a := _body_materials(_view("m15a1"))
	var b := _body_materials(_view("m15a1"))
	assert_gt(a.size(), 0)
	for i in a.size():
		assert_same(a[i], b[i], "one tinted copy per (material, tint)")


func test_wreck_and_track_scroll_work_for_a_scaled_and_tinted_unit() -> void:
	var v := _view("m15a1")
	assert_true(v.has_model)
	assert_gt(v._track_mats.size(), 0, "half-track tracks are still scrolled")
	var def := v.hull_root.get_child(0) as Node3D
	assert_almost_eq(def.scale.x, float(_models["units"]["m15a1"]["scale"]), 0.0001)
	v._set_dead()
	assert_false(v._body.visible, "the body hides")
	assert_true(v._wreck.visible, "the wreck mesh shows")


func test_fire_cues_of_the_new_wave_units() -> void:
	var audio: Dictionary = _db.view("audio")
	var by_cal: Dictionary = audio["fire_by_caliber_mm"]
	var expect := {"sdkfz251_17": "fire_20", "m15a1": "fire_37", "sdkfz251_9": "fire_75", "m3_75_hmc": "fire_75", "kubelwagen": "fire_75",
			"willys_jeep": "fire_20"}
	for id: String in expect:
		var cal := float(_db.unit(id)["weapon"]["gun"]["caliber_mm"])
		assert_eq(AudioMath.cue_for_caliber(by_cal, cal), expect[id], "%s (%d mm)" % [id, int(cal)])
	var by_unit: Dictionary = audio["fire_by_unit"]
	for id: String in by_unit:
		assert_true(_db.unit_ids().has(id), "%s is a unit" % id)
		assert_true((audio["cues"] as Dictionary).has(by_unit[id]), "%s: a known cue" % id)
	assert_true(by_unit.has("maultier_pzw42") and by_unit.has("cckw_rocket"), "both rocket trucks have their cue")


func test_blast_radius_follows_the_sim_rule() -> void:
	var rules := SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))
	var siege := UnitDef.from_dict("m3_75_hmc", _db.unit("m3_75_hmc"), rules)
	assert_eq(FxView._blast_radius(siege.gun, "he"), 5.0, "HE of a gun with splash")
	assert_eq(FxView._blast_radius(siege.gun, ""), 5.0, "the loaded (default) round is HE")
	var cannon := UnitDef.from_dict("m15a1", _db.unit("m15a1"), rules)
	assert_eq(FxView._blast_radius(cannon.gun, ""), 0.0, "an autocannon has no blast")
	assert_eq(FxView._blast_radius(null, ""), 0.0, "no gun")
	var fx: Dictionary = _db.view("effects")["splash"]
	for key: String in ["flash_radius_frac", "flash_duration_s", "count_per_m", "dirt_count_per_m", "lifetime_s", "size_m", "speed_per_m_mps",
			"color", "dirt_color", "spread_deg", "gravity_mps2", "dirt_lifetime_s", "max_blasts"]:
		assert_true(fx.has(key), "effects.json splash.%s" % key)

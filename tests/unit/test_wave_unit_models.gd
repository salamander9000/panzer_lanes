extends GutTest
## ADR 0063 wave unit models (view only): every slot a wave composition uses has a model entry; each of the 8 new units draws its own glb (node
## contract, super paint of the units_de2 / units_us2 atlases, drawn size vs the hitbox); the generic `scale` / `tint` keys of `models.json` `units`
## still work (driven with an injected test entry, no real unit uses them); the fire cue of each new unit (`audio.json` `fire_by_caliber_mm`,
## `fire_by_unit`); the blast of an HE shell with splash (`effects.json` `splash`).

const NEW_UNITS: Array[String] = ["kubelwagen", "willys_jeep", "sdkfz251_17", "m15a1", "sdkfz251_9", "m3_75_hmc", "maultier_pzw42", "cckw_rocket"]
## The units whose model has a Turret node (the cars: the whole top turns); the others swivel their Gun.
const TURRETED: Array[String] = ["kubelwagen", "willys_jeep"]
## The injected test entry: draws the Sd.Kfz. 251/22's glb with a scale and a tint.
const TEST_ID := "sdkfz251_22"
const TEST_SCALE := 0.8
const TEST_TINT := [0.72, 0.62, 0.55, 1.0]

var _db: DataDB
var _models: Dictionary
var _tank_cfg: Dictionary
## `_models` deep-copied, with a `scale` / `tint` added to the [constant TEST_ID] entry (the real one has neither).
var _test_models: Dictionary


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	_models = _db.view("models")
	_tank_cfg = _db.view("world")["tank"]
	_test_models = _models.duplicate(true)
	_test_models["units"][TEST_ID]["scale"] = TEST_SCALE
	_test_models["units"][TEST_ID]["tint"] = TEST_TINT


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


func _view(def_id: String, super_wave: bool = false, models: Dictionary = {}) -> UnitView:
	var rules := SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))
	var def := UnitDef.from_dict(def_id, _db.unit(def_id), rules)
	var u := UnitState.make_vehicle(1, 0, def, Vector2.ZERO, 0.0, 0, 0, 0)
	u.super_wave = super_wave
	var v: UnitView = autofree(UnitView.new())
	add_child(v)
	v.setup(u, models if not models.is_empty() else _models, _tank_cfg, true)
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


## The vehicle's own mesh (the Body node, not the team marker, the hidden wreck or the swivelling Turret / Gun / Tracks / Wheels children) in the
## hull frame, as one AABB.
func _body_aabb(v: UnitView) -> AABB:
	var body := v._body as MeshInstance3D
	var to_hull := v.hull_root.global_transform.affine_inverse() * body.global_transform
	return to_hull * body.get_aabb()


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


# ---- the 8 ADR 0063 units draw their own glb ----

func test_each_new_unit_draws_its_own_glb() -> void:
	for id in NEW_UNITS:
		var e: Dictionary = _models["units"][id]
		assert_true(String(e["scene"]).ends_with("/%s.glb" % id), "%s: draws its own glb (%s)" % [id, e["scene"]])
		assert_false(e.has("scale"), "%s: no scale" % id)
		assert_false(e.has("tint"), "%s: no tint" % id)
		var v := _view(id)
		assert_true(v.has_model, "%s: has a model" % id)
		assert_not_null(v._body, "%s: Body" % id)
		assert_eq(String((v._body.get_meta("extras", {}) as Dictionary).get("unit_id", "")), id, "%s: Body extras unit_id" % id)
		assert_not_null(v._marker, "%s: TeamMarker" % id)
		assert_not_null(v._wreck, "%s: Wreck" % id)
		assert_false(v._wreck.visible, "%s: the Wreck starts hidden" % id)
		assert_not_null(v._muzzle, "%s: Muzzle" % id)
		assert_not_null(v._gun, "%s: Gun" % id)
		if TURRETED.has(id):
			assert_not_null(v._turret, "%s: Turret" % id)
		assert_eq((v.hull_root.get_child(0) as Node3D).scale, Vector3.ONE, "%s: drawn at its own size" % id)


func test_a_new_unit_wears_the_super_paint_of_its_own_atlas_and_a_normal_one_does_not() -> void:
	for id in NEW_UNITS:
		var sup := _view(id, true)
		var normal := _view(id, false)
		var super_surfaces := 0
		for m in _body_materials(sup):
			if m.resource_name.ends_with("_super_body"):
				super_surfaces += 1
				var src := m.resource_name.replace("_super_body", "_body")
				assert_true((_models["super_paint"] as Dictionary).has(src), "%s: %s maps to the super material" % [id, src])
		assert_gt(super_surfaces, 0, "%s: a super unit wears a _super_body material" % id)
		for m in _body_materials(normal):
			assert_false(m.resource_name.ends_with("_super_body"), "%s: the normal unit keeps the normal paint" % id)
		var a := sup._marker.get_active_material(0)
		var b := normal._marker.get_active_material(0)
		assert_eq(a.resource_name, b.resource_name, "%s: the team marker keeps its material" % id)
		assert_false(a.resource_name.ends_with("_super_body"), "%s: the team marker is not super-painted" % id)
		var ca: Color = (a as ShaderMaterial).get_shader_parameter("albedo_tint") if a is ShaderMaterial else (a as StandardMaterial3D).albedo_color
		var cb: Color = (b as ShaderMaterial).get_shader_parameter("albedo_tint") if b is ShaderMaterial else (b as StandardMaterial3D).albedo_color
		assert_eq(ca, cb, "%s: the team marker colour is unchanged" % id)


func test_the_drawn_body_is_the_size_of_the_hitbox() -> void:
	# a sanity check that the glb and data/units/<id>.json `shape` are the same vehicle: the live Body mesh within 30 % in length and width
	for id in NEW_UNITS:
		var shape: Dictionary = _db.unit(id)["shape"]
		var box := _body_aabb(_view(id))
		var want_l := float(shape["length_m"])
		var want_w := float(shape["width_m"])
		assert_almost_eq(box.size.z, want_l, want_l * 0.3, "%s: body length %.2f m vs hitbox %.2f m" % [id, box.size.z, want_l])
		assert_almost_eq(box.size.x, want_w, want_w * 0.3, "%s: body width %.2f m vs hitbox %.2f m" % [id, box.size.x, want_w])


# ---- the generic `scale` / `tint` keys (an injected test entry; no real unit uses them now) ----

func test_scale_shrinks_the_model_and_an_entry_without_it_stays_as_before() -> void:
	var small := _view(TEST_ID, false, _test_models)
	assert_true(small.has_model)
	var root := small.hull_root.get_child(0) as Node3D
	assert_almost_eq(root.scale.x, TEST_SCALE, 0.0001)
	assert_eq(root.position, Vector3.ZERO, "the glb root stays on the ground")
	var plain := _view(TEST_ID)
	assert_eq((plain.hull_root.get_child(0) as Node3D).scale, Vector3.ONE, "no scale key = unchanged")
	assert_almost_eq(_body_aabb(small).size.z, _body_aabb(plain).size.z * TEST_SCALE, 0.001, "the drawn body is scaled")
	assert_almost_eq(small._link_pitch_m, plain._link_pitch_m * TEST_SCALE, 0.0001, "the track links shrink with the model")


func test_a_tint_multiplies_the_body_paint_but_not_the_team_marker() -> void:
	var tint := ViewUtil.color(TEST_TINT)
	var base := _body_materials(_view(TEST_ID))
	var tinted := _body_materials(_view(TEST_ID, false, _test_models))
	assert_gt(tinted.size(), 0)
	assert_eq(tinted.size(), base.size(), "the same glb: the same body surfaces")
	for i in tinted.size():
		var a: Color = (base[i] as ShaderMaterial).get_shader_parameter("albedo_tint")
		var b: Color = (tinted[i] as ShaderMaterial).get_shader_parameter("albedo_tint")
		assert_eq(b, a * tint, "surface %d: albedo_tint x tint" % i)
		assert_ne(tinted[i], base[i])
	var v := _view(TEST_ID, false, _test_models)
	var plain := _view(TEST_ID)
	assert_eq(v._marker.get_active_material(0).resource_name, plain._marker.get_active_material(0).resource_name)
	var mc: Color = ((v._marker.get_active_material(0)) as ShaderMaterial).get_shader_parameter("albedo_tint") \
			if v._marker.get_active_material(0) is ShaderMaterial else (v._marker.get_active_material(0) as StandardMaterial3D).albedo_color
	var pc: Color = ((plain._marker.get_active_material(0)) as ShaderMaterial).get_shader_parameter("albedo_tint") \
			if plain._marker.get_active_material(0) is ShaderMaterial else (plain._marker.get_active_material(0) as StandardMaterial3D).albedo_color
	assert_eq(mc, pc, "the team marker colour is not tinted")


func test_a_tinted_unit_still_wears_the_super_paint() -> void:
	var tint := ViewUtil.color(TEST_TINT)
	var sup := _body_materials(_view(TEST_ID, true, _test_models))
	var normal := _body_materials(_view(TEST_ID, false, _test_models))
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
	var a := _body_materials(_view(TEST_ID, false, _test_models))
	var b := _body_materials(_view(TEST_ID, false, _test_models))
	assert_gt(a.size(), 0)
	for i in a.size():
		assert_same(a[i], b[i], "one tinted copy per (material, tint)")


func test_wreck_and_track_scroll_work_for_a_scaled_and_tinted_unit() -> void:
	var v := _view(TEST_ID, false, _test_models)
	assert_true(v.has_model)
	assert_gt(v._track_mats.size(), 0, "half-track tracks are still scrolled")
	assert_almost_eq((v.hull_root.get_child(0) as Node3D).scale.x, TEST_SCALE, 0.0001)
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

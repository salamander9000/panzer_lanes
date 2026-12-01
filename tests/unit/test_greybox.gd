extends GutTest
## The greybox tank ([TankView], [GreyboxMesh]): it is the sim's hit box picture (hull prism of `hull_profile()`, turret box at its
## ring height, no turret box on a casemate), a configuration of a modelled family with another shape and no model part of its
## own is drawn as the greybox, and the ALT card shows magazine and casemate lines.

const FIXTURE := "res://tests/fixtures/data_valid"

var _db: DataDB
var _fx: DataDB
var _rules: SimRules


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	_fx = DataDB.new()
	assert_eq(_fx.load_dir(FIXTURE), PackedStringArray())
	_rules = SimRules.from_dicts(_fx.rules("sim"), _fx.rules("armour"))


func _view(db: DataDB, tank_id: String, loadout: Dictionary, with_models: bool = false) -> Array:
	var rules := SimRules.from_dicts(db.rules("sim"), db.rules("armour"))
	var def := TankDef.compose(db, tank_id, loadout, rules)
	var cfg := TankConfigs.get_config(db.tank(tank_id), str(def.loadout["configuration"]))
	var v: TankView = autofree(TankView.new())
	add_child(v)
	v.setup(def, _db.view("world")["tank"], def.side, true, 75.0, _db.view("models") if with_models else {}, cfg)
	return [v, def]


func _boxes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for c in n.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh is BoxMesh:
			out.append(c)
	return out


# --- the prism -------------------------------------------------------------------------------------------------------

func test_prism_of_a_plain_box_has_the_hull_dimensions_and_no_front_surface_split() -> void:
	var profile := PackedVector2Array([Vector2(-3, 0), Vector2(3, 0), Vector2(3, 2), Vector2(-3, 2)])
	var m := GreyboxMesh.prism(profile, -1.0, 1.0)
	var bb := m.get_aabb()
	assert_eq(bb.size, Vector3(2.0, 2.0, 6.0), "width x height x length")
	assert_eq(bb.position, Vector3(-1.0, 0.0, -3.0), "front = -z")
	assert_eq(m.get_surface_count(), 2, "body and the one front face")


func test_prism_follows_the_sloped_front_of_the_hull_profile() -> void:
	var def := TankDef.compose(_db, "pz4g", {}, SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	var profile := def.hull_profile()
	var m := GreyboxMesh.prism(profile, -def.hull_width_m * 0.5, def.hull_width_m * 0.5)
	var bb := m.get_aabb()
	assert_almost_eq(bb.size.x, def.hull_width_m, 1e-4)
	assert_almost_eq(bb.size.y, def.hull_height_m, 1e-4)
	assert_almost_eq(bb.size.z, def.hull_length_m, 1e-4)
	# every vertex of the front surface lies on the profile's front end: z = -u of a profile point
	var verts: PackedVector3Array = m.surface_get_arrays(1)[Mesh.ARRAY_VERTEX]
	assert_gt(verts.size(), 0)
	for v in verts:
		var on_profile := false
		for p in profile:
			if absf(v.y - p.y) < 1e-4 and absf(-v.z - p.x) < 1e-4:
				on_profile = true
		assert_true(on_profile, "front vertex %s is a profile point" % v)
	var top_front := 0.0
	for p in profile:
		if absf(p.y - def.hull_height_m) < 1e-4:
			top_front = maxf(top_front, p.x)
	assert_almost_eq(top_front, def.hull_length_m * 0.5 - def.hull_front_top_inset_m, 1e-4, "the top front corner leans back by the inset")


func test_prism_triangles_face_outward() -> void:
	var profile := PackedVector2Array([Vector2(-2, 0), Vector2(2, 0), Vector2(1, 1.5), Vector2(-2, 1.5)])   # a leaning front
	var m := GreyboxMesh.prism(profile, -1.0, 1.0)
	var centre := Vector3(0.0, 0.75, 0.0)
	for s in m.get_surface_count():
		var verts: PackedVector3Array = m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		for i in range(0, verts.size(), 3):
			var n := (verts[i + 1] - verts[i]).cross(verts[i + 2] - verts[i])
			var mid := (verts[i] + verts[i + 1] + verts[i + 2]) / 3.0
			# Godot front faces are clockwise: the geometric normal points inwards
			assert_lt(n.dot(mid - centre), 0.0, "triangle %d of surface %d winds clockwise from outside" % [i / 3, s])


func test_clip_below_cuts_the_profile_at_the_track_height() -> void:
	var profile := PackedVector2Array([Vector2(-2, 0), Vector2(2, 0), Vector2(1, 2), Vector2(-2, 2)])
	var strip := GreyboxMesh.clip_below(profile, 1.0)
	var top := 0.0
	for p in strip:
		top = maxf(top, p.y)
	assert_almost_eq(top, 1.0, 1e-6)
	assert_eq(strip.size(), 4)
	assert_true(strip.has(Vector2(1.5, 1.0)), "the leaning front is cut where it crosses y = 1: %s" % [strip])


# --- the greybox tank -------------------------------------------------------------------------------------------------

func test_turreted_greybox_has_the_turret_box_at_the_ring_height() -> void:
	var r := _view(_fx, "test_family", {"configuration": "heavy_turret"})
	var v: TankView = r[0]
	var def: TankDef = r[1]
	var boxes := _boxes(v.turret_root)
	assert_eq(boxes.size(), 1, "one turret box")
	var tur := boxes[0]
	assert_eq((tur.mesh as BoxMesh).size, Vector3(def.turret_width_m, def.turret_height_m, def.turret_length_m), "turret box from the composed def (shape override applied)")
	assert_almost_eq(tur.position.y, def.turret_ring_height_m + def.turret_height_m * 0.5, 1e-6, "spans ring height .. + height")
	assert_almost_eq(tur.position.z, -def.turret_box_offset_m, 1e-6)
	assert_eq(def.turret_length_m, 3.0, "the configuration's turret length reached the view")


func test_casemate_greybox_has_no_turret_box_and_the_barrel_at_the_muzzle_height() -> void:
	var r := _view(_fx, "test_family", {"configuration": "casemate"})
	var v: TankView = r[0]
	var def: TankDef = r[1]
	assert_true(def.casemate)
	assert_eq(_boxes(v.turret_root).size(), 0, "a casemate has no turret box")
	var barrels := 0
	for c in v.turret_root.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh is CylinderMesh:
			barrels += 1
			assert_almost_eq((c as MeshInstance3D).position.y, def.muzzle_height_m, 1e-6, "the barrel at the muzzle height")
			assert_almost_eq(((c as MeshInstance3D).mesh as CylinderMesh).height, def.barrel_length_m, 1e-6)
	assert_eq(barrels, 1)
	var hull_mesh: MeshInstance3D = null
	for c in v.hull_root.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh is ArrayMesh and hull_mesh == null:
			hull_mesh = c
	assert_almost_eq(hull_mesh.mesh.get_aabb().size.y, def.hull_height_m, 1e-4, "the hull box is the superstructure height")


func test_greybox_hull_follows_the_composed_loadout() -> void:
	var base: TankDef = _view(_fx, "test_family", {})[1]
	var heavy := _view(_fx, "test_family", {"configuration": "heavy_turret"})
	var hull_mesh: MeshInstance3D = null
	for c in (heavy[0] as TankView).hull_root.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh is ArrayMesh and hull_mesh == null:
			hull_mesh = c
	assert_almost_eq(hull_mesh.mesh.get_aabb().size.y, 1.6, 1e-4, "the configuration's hull height")
	assert_almost_eq(base.hull_height_m, 1.5, 1e-6, "the base is lower")


# --- the rule: which configurations of a modelled family draw the greybox -------------------------------------------

func test_config_rule_casemate_or_hull_shape_without_a_hull_part_is_greybox() -> void:
	assert_false(TankView.config_needs_greybox({}), "no configuration data: the base model")
	assert_false(TankView.config_needs_greybox({"id": "long_75", "role": "medium"}), "a gun change keeps the model")
	assert_true(TankView.config_needs_greybox({"casemate": true, "gun_arc_deg": 12}), "a casemate has no turret on the base model")
	assert_false(TankView.config_needs_greybox({"casemate": false}))
	assert_true(TankView.config_needs_greybox({"shape": {"hull": {"height_m": 1.6}}}), "a hull shape override")
	assert_false(TankView.config_needs_greybox({"shape": {"hull": {}}}), "an empty block changes nothing")
	assert_false(TankView.config_needs_greybox({"shape": {"muzzle": {"barrel_length_m": 4.0}}}), "a barrel length only: the gun part swap handles it")


func test_config_rule_own_model_parts_keep_the_model() -> void:
	assert_false(TankView.config_needs_greybox({"casemate": true, "model": {"hull": "jagd"}}), "a hull variant of its own")
	assert_false(TankView.config_needs_greybox({"shape": {"hull": {"height_m": 1.6}}, "model": {"hull": "low"}}))
	assert_true(TankView.config_needs_greybox({"shape": {"turret": {"length_m": 3.0}}}), "a turret shape change without a turret part")
	assert_false(TankView.config_needs_greybox({"shape": {"turret": {"length_m": 3.0}}, "model": {"turret": "big"}}), "the 10.5 cm turret variants")
	assert_true(TankView.config_needs_greybox({"shape": {"turret": {"length_m": 3.0}}, "model": {"hull": "x"}}), "a hull part does not cover the turret")
	assert_true(TankView.config_needs_greybox({"casemate": true, "model": {"turret": "t"}}), "a turret part does not cover a casemate hull")
	assert_true(TankView.config_needs_greybox({"casemate": true, "model": {"hull": null, "turret": null}}), "null parts are none")


func test_a_modelled_tank_with_a_greybox_configuration_has_no_model() -> void:
	var models := {"models": {"test_family": {"scene": "res://does/not/matter.glb"}}}
	var def := TankDef.compose(_fx, "test_family", {"configuration": "casemate"}, _rules)
	var cfg := TankConfigs.get_config(_fx.tank("test_family"), "casemate")
	var v: TankView = autofree(TankView.new())
	add_child(v)
	v.setup(def, _db.view("world")["tank"], def.side, true, 75.0, models, cfg)
	assert_false(v.has_model(), "the casemate shows the greybox, the glb is not even loaded")
	assert_eq(_boxes(v.turret_root).size(), 0)


func test_real_conversions_are_their_own_tanks_drawing_the_parents_glb_parts() -> void:
	# ADR 0026 amendment 2026-12-01: the Jagdpanzer IV, Brummbär and M10 are tank families of their own. models.json lists them with the
	# glb of the tank they are built on (the variants glb follows the scene), their configuration's `model.hull` / `model.turret`
	# select the parts: no note about a missing Hull_ / Turret_ / Gun_ part, with and without a kit
	var models: Dictionary = _db.view("models")["models"]
	var cases: Array = [["jagdpanzer_iv", "pz4g", ["", "pz4_front_plates", "pz4_schuerzen"]],
		["brummbaer", "pz4g", ["", "pz4_front_plates", "pz4_schuerzen"]], ["m10", "m4_75", [""]]]
	for case: Array in cases:
		var id: String = case[0]
		assert_true(models.has(id), "%s has a models.json entry" % id)
		assert_eq(models[id]["scene"], "res://assets/models/tanks/%s.glb" % case[1], "%s draws the %s glb" % [id, case[1]])
		assert_eq(VariantAssembly.variants_path(models[id]["scene"]), "res://assets/models/tanks/%s_variants.glb" % case[1])
		for kit: String in case[2]:
			var loadout := {"kit": kit} if kit != "" else {}
			var r := _view(_db, id, loadout, true)
			var view := r[0] as TankView
			assert_true(view.has_model(), "%s %s draws the model branch" % [id, kit])
			var report: Dictionary = view.assembly()
			assert_eq(report["notes"], [], "%s %s assembles with no missing part" % [id, kit])
			assert_true(report["gun_exact"] and report["turret_exact"], "%s %s: its own gun and turret parts" % [id, kit])
			assert_eq(report["hull"], id, "%s: Hull_%s" % [id, id])
			assert_eq(report["turret"], id)
	for pair: Array in [["pz4g", "jagdpanzer_iv"], ["pz4g", "brummbaer"], ["m4_75", "m10"]]:
		assert_true(TankConfigs.get_config(_db.tank(pair[0]), pair[1]).is_empty(), "%s left %s" % [pair[1], pair[0]])
		assert_false((models[pair[0]] as Dictionary).has("configurations"), "the plate overrides moved to the new entries")
	var base := _view(_db, "pz4g", {}, true)
	assert_true((base[0] as TankView).has_model(), "the base Pz IV keeps its model")
	assert_eq((base[0] as TankView).assembly()["hull"], "base")


# --- the ALT card lines -------------------------------------------------------------------------------------------------

func test_card_magazine_and_casemate_data() -> void:
	var g := GunDef.new()
	assert_eq(StatCards.magazine_of(g), {}, "a one-shot gun has no magazine line")
	g.mag_rounds = 8
	g.mag_interval_s = 0.4
	g.reload_s = 3.0
	assert_eq(StatCards.magazine_of(g), {"rounds": 8, "interval_s": 0.4, "reload_s": 3.0})


func test_card_rows_show_magazine_and_casemate_lines_only_when_there_are_some() -> void:
	var layer: StatCardsLayer = autofree(StatCardsLayer.new())
	add_child(layer)
	var hud: Dictionary = _db.view("hud")
	layer.setup(hud, _db)
	var card := {"own": false, "enemy": true, "title": "T", "hp": 10, "max_hp": 10, "loadout_line": "", "armour": [],
		"gun_name": "G", "pen_mm": 20.0, "distance_m": 50.0, "damage": 7, "magazine": {}, "casemate_arc_deg": -1.0}
	var plain: Array = layer.rows(card)
	card["magazine"] = {"rounds": 8, "interval_s": 0.4, "reload_s": 3.0}
	card["casemate_arc_deg"] = 10.0
	var rich: Array = layer.rows(card)
	assert_eq(rich.size(), plain.size() + 2)
	var mag_text: String = rich[rich.size() - 2][0]["text"]
	assert_true(mag_text.contains("8") and mag_text.contains("7") and mag_text.contains("0.4") and mag_text.contains("3"), mag_text)
	var case_text: String = rich[rich.size() - 1][0]["text"]
	assert_true(case_text.contains("±10"), case_text)

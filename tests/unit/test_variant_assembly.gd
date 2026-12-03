extends GutTest
## The loadout parts of a tank model ([VariantAssembly], [TankView]): the drawn muzzle is the sim's muzzle for every
## built loadout, kits and turrets are swapped in, the base combination is untouched, a view can be set up again, the
## ambush shimmer.

# Largest error (m) between the drawn muzzle and the sim's; the pz4g turret ring sits 6.65 cm off the hull axis in the
# model (not in the sim, B067), which is allowed on top for the poses where it shows up.
const TOL_M: float = 0.03

var _db: DataDB
var _rules: SimRules
var _max_err: float = 0.0
var _combos: int = 0


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	_rules = SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))


## [param db] = another data set (the frozen snapshot of a rule test), null = the live data of this file.
func _def(tank_id: String, loadout: Dictionary, db: DataDB = null) -> TankDef:
	return TankDef.compose(db if db != null else _db, tank_id, loadout, _rules)


## A TankView for [param def] in the tree, placed at [param pos] with the hull heading [param heading] and the turret
## [param rel_yaw] off the hull axis; returns [view, state].
func _view_of(def: TankDef, pos: Vector2 = Vector2.ZERO, heading: float = 0.0, rel_yaw: float = 0.0) -> Array:
	var t := TankState.spawn(0, 0, def, pos, heading)
	t.turret_yaw = heading + rel_yaw
	t.prev_turret_yaw = t.turret_yaw
	var v: TankView = autofree(TankView.new())
	add_child(v)
	v.setup(def, _db.view("world")["tank"], def.side, true, 75.0, _db.view("models"))
	v.update(t, 1.0, 0.0)
	return [v, t]


func _muzzle_error(v: TankView, t: TankState) -> Vector3:
	return v.muzzle_world() - ViewUtil.v3(t.muzzle(), t.def.muzzle_height_m)


# --- paths and parts ---------------------------------------------------------------------------------------------

func test_variants_path_sits_next_to_the_scene() -> void:
	assert_eq(VariantAssembly.variants_path("res://assets/models/tanks/pz4g.glb"), "res://assets/models/tanks/pz4g_variants.glb")


func test_parts_are_read_once_with_their_extras() -> void:
	var path := VariantAssembly.variants_path(String(_db.view("models")["models"]["m4_75"]["scene"]))
	var parts := VariantAssembly.load_parts(path)
	assert_true(parts.has("Gun_m1a1_76") and parts.has("Turret_t23") and parts.has("Hull_m4a2") and parts.has("Kit_side_plates"))
	assert_eq((parts["Turret_t23"]["extras"] as Dictionary)["slot"], "turret")
	assert_true(parts["Gun_m1a1_76"].has("muzzle"), "a gun carries its Muzzle_ node")
	assert_same(VariantAssembly.load_parts(path), parts, "cached")
	assert_eq(VariantAssembly.load_parts("res://assets/models/tanks/none_variants.glb"), {}, "a missing scene: no parts")


# --- a gun posed for a turret variant (Gun_<gun>_<turret variant>) ----------------------------------------------

## A synthetic base model (Hull > Turret > Gun > Muzzle) and parts: `Gun_g` for the base turret, `Gun_g_cas` posed for
## the turret `cas`, the turrets themselves.
func _synthetic_root() -> Node3D:
	var root := Node3D.new()
	root.name = "syn"
	var hull := MeshInstance3D.new()
	hull.name = "Hull"
	root.add_child(hull)
	var tur := MeshInstance3D.new()
	tur.name = "Turret"
	hull.add_child(tur)
	var gun := MeshInstance3D.new()
	gun.name = "Gun"
	tur.add_child(gun)
	var mz := Node3D.new()
	mz.name = "Muzzle"
	gun.add_child(mz)
	return root


func _synthetic_parts() -> Dictionary:
	return {
		"Turret_base": {"extras": {"slot": "turret", "variant": "base", "base": true}, "mesh": BoxMesh.new(), "transform": Transform3D.IDENTITY},
		"Turret_cas": {"extras": {"slot": "turret", "variant": "cas"}, "mesh": BoxMesh.new(), "transform": Transform3D(Basis.IDENTITY, Vector3(0.0, 1.0, 0.5))},
		"Gun_g": {"extras": {"slot": "gun", "variant": "g", "turret": "base"}, "mesh": SphereMesh.new(),
			"transform": Transform3D(Basis.IDENTITY, Vector3(0.0, 0.1, 0.0)), "muzzle": Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -3.0))},
		"Gun_g_cas": {"extras": {"slot": "gun", "variant": "g", "turret": "cas"}, "mesh": CylinderMesh.new(),
			"transform": Transform3D(Basis.IDENTITY, Vector3(0.2, 0.3, -0.4)), "muzzle": Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -4.5))},
	}


func _assemble_syn(parts: Dictionary, turret: String) -> Array:
	var root := _synthetic_root()
	var rep := VariantAssembly.assemble(root, parts, {"gun": "g", "turret": turret, "kit_parts": [], "barrel_length_m": 3.0, "muzzle_height_m": 1.0})
	return [root, rep]


func test_gun_posed_for_the_turret_variant_is_taken_first() -> void:
	var parts := _synthetic_parts()
	var r := _assemble_syn(parts, "cas")
	var root: Node3D = autofree(r[0])
	var gun := root.find_child("Gun", true, false) as MeshInstance3D
	var mz := root.find_child("Muzzle", true, false) as Node3D
	assert_same(gun.mesh, parts["Gun_g_cas"]["mesh"])
	assert_eq(gun.transform, parts["Gun_g_cas"]["transform"])
	assert_eq(mz.transform, parts["Gun_g_cas"]["muzzle"])
	assert_eq(r[1]["turret"], "cas")
	assert_true(r[1]["gun_exact"])


func test_base_turret_takes_the_plain_gun_part() -> void:
	var parts := _synthetic_parts()
	for turret in ["", "base"]:
		var root: Node3D = autofree(_assemble_syn(parts, turret)[0])
		var gun := root.find_child("Gun", true, false) as MeshInstance3D
		assert_same(gun.mesh, parts["Gun_g"]["mesh"], "turret '%s'" % turret)
		assert_eq(gun.transform, parts["Gun_g"]["transform"])
		assert_eq((root.find_child("Muzzle", true, false) as Node3D).transform, parts["Gun_g"]["muzzle"])


func test_without_a_gun_posed_for_the_turret_the_plain_gun_is_the_fallback() -> void:
	var parts := _synthetic_parts()
	parts.erase("Gun_g_cas")
	var r := _assemble_syn(parts, "cas")
	var root: Node3D = autofree(r[0])
	var gun := root.find_child("Gun", true, false) as MeshInstance3D
	assert_same(gun.mesh, parts["Gun_g"]["mesh"], "Gun_<gun id> as before")
	assert_eq((root.find_child("Muzzle", true, false) as Node3D).transform, parts["Gun_g"]["muzzle"])
	assert_true(r[1]["gun_exact"])
	assert_eq(VariantAssembly._gun_part(parts, "g", "cas"), "Gun_g")
	assert_eq(VariantAssembly._gun_part(parts, "x", "cas"), "", "no part at all: the closest-barrel path")


## The importer renames a second `Muzzle_<gun id>` to `Muzzle_<gun id>2`: the muzzle is found by its extras variant, else
## as the only `Muzzle_*` child.
func test_muzzle_is_found_by_name_or_as_the_only_muzzle_child() -> void:
	var gun: MeshInstance3D = autofree(MeshInstance3D.new())
	var other := Node3D.new()
	other.name = "Sight"
	gun.add_child(other)
	assert_null(VariantAssembly.find_muzzle(gun, "g"), "no muzzle child")
	var renamed := Node3D.new()
	renamed.name = "Muzzle_g2"
	renamed.position = Vector3(0.0, 0.0, -4.0)
	gun.add_child(renamed)
	assert_same(VariantAssembly.find_muzzle(gun, "g"), renamed, "the only Muzzle_* child")
	var exact := Node3D.new()
	exact.name = "Muzzle_g"
	gun.add_child(exact)
	assert_same(VariantAssembly.find_muzzle(gun, "g"), exact, "the exact name wins")
	assert_null(VariantAssembly.find_muzzle(gun, "x"), "two Muzzle_* children and no exact one: ambiguous")


## A kit part a hull / turret variant lists in `no_kit_parts` is skipped without a note; other parts are added as usual.
func test_no_kit_parts_variant_adds_nothing_and_logs_nothing() -> void:
	var parts := _synthetic_parts()
	parts["Hull_cas"] = {"extras": {"slot": "hull", "variant": "cas", "no_kit_parts": ["front"]}, "mesh": BoxMesh.new(), "transform": Transform3D.IDENTITY}
	parts["Turret_cas"]["extras"]["no_kit_parts"] = ["skirt_t"]
	parts["Kit_skirt_cas"] = {"extras": {"slot": "kit", "variant": "skirt", "attach": "Hull", "for": "cas"}, "mesh": BoxMesh.new(), "transform": Transform3D.IDENTITY}
	var spec := {"gun": "g", "hull": "cas", "turret": "cas", "kit_parts": ["front", "skirt_t", "skirt"], "barrel_length_m": 3.0, "muzzle_height_m": 1.0}
	var root: Node3D = autofree(_synthetic_root())
	var rep := VariantAssembly.assemble(root, parts, spec)
	assert_eq((rep["notes"] as Array).size(), 0, "front (hull) and skirt_t (turret) are none by design")
	assert_eq((rep["kits"] as Array).size(), 1, "only the skirt has a model")
	assert_eq(String((rep["kits"][0] as Node).name), "Kit_skirt_cas")
	# the same parts on a variant that does not list them: missing models are noted
	var spec2 := spec.duplicate()
	spec2["hull"] = ""
	spec2["turret"] = ""
	var root2: Node3D = autofree(_synthetic_root())
	var rep2 := VariantAssembly.assemble(root2, parts, spec2)
	assert_eq((rep2["notes"] as Array).size(), 3, "front, skirt_t and skirt have no Kit_ on the base variants")
	assert_eq((rep2["kits"] as Array).size(), 0)


func test_no_kit_parts_of_the_base_variant_count() -> void:
	var parts := _synthetic_parts()
	parts["Hull_b"] = {"extras": {"slot": "hull", "variant": "b", "base": true, "no_kit_parts": ["plates"]}, "mesh": BoxMesh.new(), "transform": Transform3D.IDENTITY}
	var root: Node3D = autofree(_synthetic_root())
	var rep := VariantAssembly.assemble(root, parts, {"gun": "g", "kit_parts": ["plates"], "barrel_length_m": 3.0, "muzzle_height_m": 1.0})
	assert_eq(rep["hull"], "b")
	assert_eq((rep["notes"] as Array).size(), 0, "the base hull lists the part")
	assert_true(VariantAssembly.no_kit_part(parts["Hull_b"], "plates"))
	assert_false(VariantAssembly.no_kit_part(parts["Hull_b"], "other"))
	assert_false(VariantAssembly.no_kit_part({}, "plates"), "a missing part lists nothing")


# --- the muzzle ------------------------------------------------------------------------------------------------

## Every built family x configuration x gun x kit: the drawn Muzzle node is where the sim starts the shell (turret
## straight ahead, then 90 degrees off on a turned hull). The forward / height error is within 3 cm; the sideways one
## may additionally show the model's own ring offset (pz4g).
## Walks every built loadout of [param db] and checks the muzzle; returns the labels of the loadouts drawn with a fallback part (the count
## of loadouts walked is `_combos`).
func _check_every_muzzle(db: DataDB) -> Array[String]:
	_max_err = 0.0
	_combos = 0
	var fallbacks: Array[String] = []
	for tank_id in ["pz4g", "jagdpanzer_iv", "brummbaer", "m4_75", "m10"]:
		var fam: Dictionary = db.tank(tank_id)
		var kits: Array[String] = [""]
		for k in TankConfigs.family_ids(fam, "kit"):
			kits.append(k)
		for cfg: Dictionary in TankConfigs.list(fam):
			if TankConfigs.is_planned(cfg):
				continue
			if TankView.config_needs_greybox(cfg):   # casemate / other hull without a model part of its own: the greybox, no glb
				continue
			for gun in TankConfigs.gun_ids(cfg):
				for kit in kits:
					var lo := {"configuration": str(cfg["id"]), "gun": gun}
					if kit != "":
						lo["kit"] = kit
					var def := _def(tank_id, lo, db)
					var label := "%s %s" % [tank_id, JSON.stringify(lo)]
					var r := _view_of(def)
					var v: TankView = r[0]
					assert_true(v.has_model(), label)
					var e := _muzzle_error(v, r[1])
					var ring_x := absf(v._mdl_turret.position.x)
					assert_lt(absf(e.z), TOL_M, "%s: forward error %.3f" % [label, e.z])
					assert_lt(absf(e.y), TOL_M, "%s: height error %.3f" % [label, e.y])
					assert_lt(absf(e.x), TOL_M + ring_x, "%s: sideways error %.3f (ring offset %.3f)" % [label, e.x, ring_x])
					# turned hull, turret across it: the same, rotated (a casemate's gun stays on the hull axis: its mount
					# yaws about its own pivot while the sim swings the muzzle about the hull centre, ADR 0037)
					var r2 := _view_of(def, Vector2(7.0, -11.0), 0.7, 0.0 if def.casemate else PI * 0.5)
					var e2 := _muzzle_error(r2[0], r2[1])
					assert_lt(Vector2(e2.x, e2.z).length(), TOL_M + ring_x * 1.01 + 0.005, "%s turned: error %s" % [label, str(e2)])
					assert_lt(absf(e2.y), TOL_M, "%s turned: height" % label)
					_max_err = maxf(_max_err, maxf(absf(e.z), maxf(absf(e.y), absf(absf(e.x) - ring_x))))
					_combos += 1
					if not (v.assembly()["gun_exact"] and v.assembly()["turret_exact"]):
						fallbacks.append(label)
	gut.p("muzzle: %d loadouts, largest error beyond the ring offset %.1f mm; parts missing (fallback, muzzle on the sim point): %s" % [
		_combos, _max_err * 1000.0, str(fallbacks)])
	return fallbacks


## How many loadouts [method _check_every_muzzle] has to walk on [param db], counted from the tank files: the built (not planned, not
## greybox) configurations x guns x (kits + none).
func _expected_muzzle_loadouts(db: DataDB) -> int:
	var n := 0
	for tank_id in ["pz4g", "jagdpanzer_iv", "brummbaer", "m4_75", "m10"]:
		var fam: Dictionary = db.tank(tank_id)
		var kits := 1 + TankConfigs.family_ids(fam, "kit").size()
		for cfg: Dictionary in TankConfigs.list(fam):
			if not TankConfigs.is_planned(cfg) and not TankView.config_needs_greybox(cfg):
				n += TankConfigs.gun_ids(cfg).size() * kits
	return n


# live data on purpose: every loadout of the shipped tank files has its drawn muzzle on the sim muzzle (the count is the files' own)
func test_drawn_muzzle_is_the_sim_muzzle_for_every_loadout() -> void:
	var fallbacks := _check_every_muzzle(_db)
	var expected := _expected_muzzle_loadouts(_db)
	assert_gt(expected, 0)
	assert_eq(_combos, expected, "every built configuration x gun x kit of the files")
	assert_lt(fallbacks.size(), _combos, "most loadouts have their own gun / turret model")


# retires with kits (progression overhaul 1): the kit loop and the pinned counts
func test_drawn_muzzle_is_the_sim_muzzle_for_every_loadout_on_the_snapshot() -> void:
	var db := EconomyTestUtil.snapshot_db()
	var fallbacks := _check_every_muzzle(db)
	assert_eq(_combos, 25, "pz4g 3 configurations (L/24, L/48, 105), Jagdpanzer IV, Brummbaer, m4_75 3 (75, 76, 105), each with no kit and 2 kits; the M10 has no kits")
	assert_eq(fallbacks.size(), 3, "only the pz4g howitzer has no gun / turret model (x3 kits)")


func test_a_gun_without_a_model_keeps_the_nearest_barrel_and_the_sim_muzzle() -> void:
	var def := _def("pz4g", {"configuration": "howitzer_105"})
	assert_eq(def.model_turret, "pz4_105", "the data asks for a turret that has no model")
	var r := _view_of(def)
	var v: TankView = r[0]
	var a := v.assembly()
	assert_false(a["gun_exact"])
	assert_false(a["turret_exact"])
	assert_eq(a["turret"], "base", "the base turret is drawn")
	assert_eq((a["notes"] as Array).size(), 2, "noted, not an error")
	assert_lt(_muzzle_error(v, r[1]).length(), 0.1, "flash and tracer start on the sim's muzzle")
	# the L/24 is the longest barrel not past the 2.85 m of the 105
	assert_eq(VariantAssembly._closest_gun(VariantAssembly.load_parts("res://assets/models/tanks/pz4g_variants.glb"), "base", def.barrel_length_m),
		"Gun_kwk37_l24")


# --- what gets swapped ---------------------------------------------------------------------------------------

# retires with kits (progression overhaul 1): the kit loadout key; the live equivalent is the hull step test below
func test_pz4g_skirts_add_a_hull_and_a_turret_piece_and_the_short_gun_is_drawn() -> void:
	var r := _view_of(_def("pz4g", {"configuration": "short_75", "kit": "pz4_schuerzen"}, EconomyTestUtil.snapshot_db()))
	var v: TankView = r[0]
	var kits: Array = v.assembly()["kits"]
	assert_eq(kits.size(), 2)
	var by_name: Dictionary = {}
	for k: Node in kits:
		by_name[String(k.name)] = k
	assert_eq((by_name["Kit_schuerzen_hull"] as Node).get_parent().name, &"Hull")
	assert_eq((by_name["Kit_schuerzen_turret"] as Node).get_parent().name, &"Turret")
	assert_true(v._meshes.has(by_name["Kit_schuerzen_hull"]), "kit meshes take part in outline, wreck tint, shimmer")
	var short_barrel := -(v._mdl_gun.transform * v._mdl_muzzle.position).z
	assert_almost_eq(short_barrel, 2.05, 0.01, "kwk37_l24: 2.05 m from the ring")


# retires with kits (progression overhaul 1): the kit loadout key; the live equivalent is the hull step test below
func test_sherman_t23_and_front_kit_swap_the_turret_and_the_hull() -> void:
	var snap := EconomyTestUtil.snapshot_db()
	var t23: TankView = _view_of(_def("m4_75", {"configuration": "gun_76"}))[0]
	assert_eq(t23.assembly()["turret"], "t23")
	assert_eq(t23.assembly()["hull"], "m4a1")
	var tur_mesh: Mesh = (t23._mdl_turret as MeshInstance3D).mesh
	var parts := VariantAssembly.load_parts("res://assets/models/tanks/m4_75_variants.glb")
	assert_same(tur_mesh, parts["Turret_t23"]["mesh"])
	var front: TankView = _view_of(_def("m4_75", {"configuration": "gun_76", "kit": "m4_front_applique"}, snap))[0]
	assert_eq(front.assembly()["hull"], "m4a2", "the kit selects its hull variant (def.model_hull)")
	var hull := front.body.find_child("Hull", true, false) as MeshInstance3D
	assert_same(hull.mesh, parts["Hull_m4a2"]["mesh"])
	assert_eq((front.assembly()["kits"] as Array).size(), 1, "track_links for the m4a2 hull")
	var side: TankView = _view_of(_def("m4_75", {"kit": "m4_side_applique"}, snap))[0]
	assert_eq(String((side.assembly()["kits"][0] as Node).name), "Kit_side_plates", "the plates for the m4a1 hull")
	var both: TankView = _view_of(_def("m4_75", {"kit": "m4_front_applique"}, snap))[0]
	assert_eq(String((both.assembly()["kits"][0] as Node).name), "Kit_track_links_m4a2")


func test_the_base_combination_is_the_base_model() -> void:
	# pz4g: the duel's L/48 is the base gun; m4_75: the M3 in the M34A1 turret on the M4A1 hull
	for pair: Array in [["pz4g", {"configuration": "long_75", "gun": "kwk40_l48"}, 4.12], ["m4_75", {}, 2.80]]:
		var v: TankView = _view_of(_def(pair[0], pair[1]))[0]
		assert_true((v.assembly()["kits"] as Array).is_empty())
		var base := (load(String(_db.view("models")["models"][pair[0]]["scene"])) as PackedScene).instantiate() as Node3D
		var bg := base.find_child("Gun", true, false) as MeshInstance3D
		var bm := base.find_child("Muzzle", true, false) as Node3D
		assert_true(v._mdl_gun.transform.is_equal_approx(bg.transform), pair[0])
		assert_true(v._mdl_muzzle.transform.is_equal_approx(bm.transform), pair[0])
		assert_eq((v._mdl_gun as MeshInstance3D).mesh.get_aabb(), bg.mesh.get_aabb(), "same barrel as the base glb")
		assert_eq((v._mdl_turret as MeshInstance3D).mesh.get_aabb(), (base.find_child("Turret", true, false) as MeshInstance3D).mesh.get_aabb())
		assert_almost_eq(-(v._mdl_gun.transform * v._mdl_muzzle.position).z, float(pair[2]), 0.01)
		base.free()


func test_sherman_is_listed_with_the_other_tank_models() -> void:
	var models: Dictionary = _db.view("models")["models"]
	assert_eq(models.keys(), ["pz4g", "jagdpanzer_iv", "brummbaer", "m4_75", "m10", "pz2", "stuart", "pz3", "matilda2", "stug3", "crusader", "m24", "churchill", "luchs", "tiger1", "m36", "panther", "jagdpanther", "pershing", "comet"])
	assert_true(TankView.model_listed(_db.view("models"), "m4_75"))


# --- def: what the kit adds ----------------------------------------------------------------------------------

# retires with kits (progression overhaul 1)
func test_def_carries_the_kit_model_parts_and_hull() -> void:
	var snap := EconomyTestUtil.snapshot_db()
	var d := _def("m4_75", {"configuration": "gun_76", "kit": "m4_front_applique"}, snap)
	assert_eq(d.model_hull, "m4a2")
	assert_eq(d.model_turret, "t23", "the configuration's turret stays")
	assert_eq(d.model_parts, PackedStringArray(["track_links"]))
	var sk := _def("pz4g", {"kit": "pz4_schuerzen"}, snap)
	assert_eq(sk.model_parts, PackedStringArray(["schuerzen_hull", "schuerzen_turret"]))
	assert_eq(sk.model_hull, "")
	var none := _def("pz4g", {})
	assert_true(none.model_parts.is_empty())


# live data on purpose: the hull steps the old kits became (structure: which hull variant and parts, not numbers)
func test_hull_steps_swap_the_hull_and_add_the_parts_of_the_old_kits() -> void:
	var step1 := _def("m4_75", {})
	assert_eq(step1.model_hull, "")
	assert_true(step1.model_parts.is_empty())
	var step2 := _def("m4_75", {"hull": "hull_2"})
	assert_eq(step2.model_parts, PackedStringArray(["side_plates"]), "the side plates, on the base hull")
	var v2: TankView = _view_of(step2)[0]
	assert_eq(String((v2.assembly()["kits"][0] as Node).name), "Kit_side_plates")
	var step3 := _def("m4_75", {"hull": "hull_3"})
	assert_eq(step3.model_hull, "m4a2", "the late hull has its own part")
	assert_eq(step3.model_parts, PackedStringArray(["side_plates", "track_links"]), "a step is absolute: it repeats the plates of step 2")
	var v3: TankView = _view_of(step3)[0]
	assert_eq(v3.assembly()["hull"], "m4a2")
	var kit_names: Array[String] = []
	for k: Node in v3.assembly()["kits"]:
		kit_names.append(String(k.name))
	kit_names.sort()
	assert_eq(kit_names, ["Kit_side_plates_m4a2", "Kit_track_links_m4a2"])
	var sk := _def("pz4g", {"hull": "hull_3"})
	assert_true(sk.model_parts.has("schuerzen_hull") and sk.model_parts.has("schuerzen_turret"), "the skirts of the last step")
	assert_true(_def("pz4g", {}).model_parts.is_empty())


# --- setup again, shimmer, wreck ------------------------------------------------------------------------------

func test_setup_can_run_again_on_a_view_with_another_loadout() -> void:
	var def_a := _def("pz4g", {"configuration": "short_75"})
	var t := TankState.spawn(0, 0, def_a, Vector2.ZERO, 0.0)
	var v: TankView = autofree(TankView.new())
	add_child(v)
	v.setup(def_a, _db.view("world")["tank"], def_a.side, true, 75.0, _db.view("models"))
	v.update(t, 1.0, 0.0)
	var def_b := _def("m4_75", {"configuration": "gun_76", "hull": "hull_2"})
	var t2 := TankState.spawn(0, 1, def_b, Vector2(5.0, 5.0), 0.3)
	v.setup(def_b, _db.view("world")["tank"], def_b.side, false, 76.2, _db.view("models"))
	v.update(t2, 1.0, 0.0)
	await get_tree().process_frame
	assert_eq(v.get_child_count(), 1, "one hull frame, the old one is gone")
	assert_true(v.has_model())
	assert_eq(v.assembly()["turret"], "t23")
	assert_lt(_muzzle_error(v, t2).length(), 0.03)
	var def_c := _def("pz4h", {})   # a greybox tank on the same view
	v.setup(def_c, _db.view("world")["tank"], def_c.side, true, 75.0, _db.view("models"))
	assert_false(v.has_model())
	assert_eq(v.muzzle_world(), Vector3.INF)
	await get_tree().process_frame   # the replaced frames are freed


func test_shimmer_overlays_the_model_pulses_and_hands_the_outline_back() -> void:
	var r := _view_of(_def("pz4g", {"configuration": "short_75", "hull": "hull_3"}))
	var v: TankView = r[0]
	var t: TankState = r[1]
	var outline := ModelOutline.make_material(Color.BLACK)
	v.set_outline(outline)
	assert_same((v._meshes[0] as MeshInstance3D).material_overlay, outline)
	v.set_shimmer(true)
	assert_true(v.is_shimmering())
	var m0 := (v._meshes[0] as MeshInstance3D).material_overlay
	assert_true(m0 is ShaderMaterial, "the shimmer is the overlay while it runs")
	for mi in v._meshes:
		assert_same(mi.material_overlay, m0, "every mesh, kit parts too")
	var cfg: Dictionary = _db.view("models")["shimmer"]
	var lo := 1.0
	var hi := 0.0
	for i in 40:
		v.update(t, 1.0, 0.05)
		var tr := (v._meshes[0] as MeshInstance3D).transparency
		lo = minf(lo, tr)
		hi = maxf(hi, tr)
		assert_between(tr, float(cfg["transparency_min"]) - 1e-5, float(cfg["transparency_max"]) + 1e-5)
	assert_gt(hi - lo, 0.05, "it pulses")
	v.set_shimmer(false)
	assert_false(v.is_shimmering())
	assert_eq((v._meshes[0] as MeshInstance3D).transparency, 0.0)
	assert_same((v._meshes[0] as MeshInstance3D).material_overlay, outline, "the outline is back")


func test_shimmer_also_covers_a_greybox_and_ends_with_the_wreck() -> void:
	var def := _def("pz4h", {})
	var t := TankState.spawn(0, 0, def, Vector2.ZERO, 0.0)
	var v: TankView = autofree(TankView.new())
	add_child(v)
	v.setup(def, _db.view("world")["tank"], def.side, true, 75.0, _db.view("models"))
	v.set_shimmer(true)
	var targets := v._shimmer_targets()
	assert_gt(targets.size(), 4, "tracks, body, nose, turret, barrel")
	assert_true(targets[0].material_overlay is ShaderMaterial)
	assert_false(targets.has(v._marker), "not the ground plate")
	t.alive = false
	v.update(t, 1.0, 0.1)
	assert_false(v.is_shimmering(), "a dead tank stops shimmering")
	assert_null(targets[0].material_overlay)


func test_wreck_tints_the_kit_parts_and_turret_swap_too() -> void:
	var r := _view_of(_def("m4_75", {"configuration": "gun_76", "hull": "hull_2"}))   # hull_2: the side plates
	var v: TankView = r[0]
	var t: TankState = r[1]
	t.alive = false
	v.update(t, 1.0, 0.1)
	var tint := ViewUtil.color(_db.view("models")["wreck"]["tint"])
	for m in v._mats:
		assert_eq((m as ShaderMaterial).get_shader_parameter("albedo_tint"), tint)
	var kit_mesh := (v.assembly()["kits"][0] as MeshInstance3D)
	assert_eq((kit_mesh.get_surface_override_material(0) as ShaderMaterial).get_shader_parameter("albedo_tint"), tint, "kit plates are tinted")

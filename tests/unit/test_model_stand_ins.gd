extends GutTest
## Model stand-ins (progression overhaul, "no new models"): the view draws every hull step and every gun of every tank of the live data
## without an error and with a barrel and a muzzle, using the model's nearest barrel where a gun or hull has no part of its own
## ([VariantAssembly]); a gun without a part has its muzzle on the sim's point.

# live data on purpose: the shipped tank files (every tank x built configuration x gun x hull step) are what the game draws; the counts are
# derived from the files.

# Largest drawn-muzzle error (m) allowed for a gun that has no part of its own (the muzzle then sits on the sim's point).
const TOL_M: float = 0.03

var _db: DataDB
var _rules: SimRules


func before_all() -> void:
	_db = DataDB.new()
	assert_eq(_db.load_dir("res://data"), PackedStringArray())
	_rules = SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))


## Every `[tank id, configuration dict, gun id, hull id]` of the live data ("" = a tank without hull steps).
func _combos() -> Array:
	var out: Array = []
	for tank_id in _db.tank_ids():
		var fam: Dictionary = _db.tank(tank_id)
		var hull_ids: Array[String] = [""]
		if not TankConfigs.hulls(fam).is_empty():
			hull_ids.clear()
			for h: Dictionary in TankConfigs.hulls(fam):
				hull_ids.append(str(h["id"]))
		for cfg: Dictionary in TankConfigs.list(fam):
			if TankConfigs.is_planned(cfg):
				continue
			for gun in TankConfigs.gun_ids(cfg):
				for hull in hull_ids:
					out.append([tank_id, cfg, gun, hull])
	return out


func _view_of(def: TankDef, cfg: Dictionary) -> TankView:
	var t := TankState.spawn(0, 0, def, Vector2.ZERO, 0.0)
	var v: TankView = autofree(TankView.new())
	add_child(v)
	v.setup(def, _db.view("world")["tank"], def.side, true, float(_db.gun(def.gun.id)["caliber_mm"]), _db.view("models"), cfg)
	v.update(t, 1.0, 0.0)
	return v


func test_every_hull_step_and_gun_of_every_tank_draws_with_a_barrel_and_a_muzzle() -> void:
	var combos := _combos()
	assert_gt(combos.size(), 100, "21 tanks x configurations x guns x hull steps")
	var drawn := 0
	var greybox := 0
	var stand_in_guns := 0
	var stand_in_hulls := 0
	var worst_stand_in_err := 0.0
	var worst_exact_err := 0.0
	var worst_exact := ""
	var model_off: Array[String] = []
	for combo: Array in combos:
		var tank_id: String = combo[0]
		var cfg: Dictionary = combo[1]
		var lo := {"configuration": str(cfg["id"]), "gun": str(combo[2])}
		if str(combo[3]) != "":
			lo["hull"] = str(combo[3])
		var label := "%s %s" % [tank_id, JSON.stringify(lo)]
		assert_eq(TankDef.check_loadout(_db, tank_id, lo), PackedStringArray(), label)
		var def := TankDef.compose(_db, tank_id, lo, _rules)
		assert_eq(def.gun.id, str(combo[2]), label)
		var v := _view_of(def, cfg)
		var expect_model := TankView.model_listed(_db.view("models"), tank_id) and not TankView.config_needs_greybox(cfg)
		assert_eq(v.has_model(), expect_model, "%s: model or greybox as the rules say" % label)
		if not v.has_model():
			greybox += 1
			var barrels := 0
			for c in v.turret_root.get_children():
				if c is MeshInstance3D and (c as MeshInstance3D).mesh is CylinderMesh:
					barrels += 1
					assert_almost_eq(((c as MeshInstance3D).mesh as CylinderMesh).height, def.barrel_length_m, 1.0e-5, "%s: greybox barrel" % label)
			assert_eq(barrels, 1, "%s: the greybox has its barrel" % label)
			continue
		drawn += 1
		assert_not_null(v._mdl_gun, label)
		assert_not_null((v._mdl_gun as MeshInstance3D).mesh, "%s: a barrel mesh" % label)
		assert_ne(v.muzzle_world(), Vector3.INF, "%s: a muzzle" % label)
		var a := v.assembly()
		assert_true(a.has("gun_exact") and a.has("turret_exact"), "%s: assembled" % label)
		var e := v.muzzle_world() - ViewUtil.v3(TankState.spawn(0, 0, def, Vector2.ZERO, 0.0).muzzle(), def.muzzle_height_m)
		var ring_x := absf(v._mdl_turret.position.x)   # a model's ring / mount sits off the hull axis (pz2, stug3, jagdpanzer IV ...): sideways only
		var err := maxf(absf(e.z), absf(e.y))
		if not a["gun_exact"]:
			stand_in_guns += 1
			worst_stand_in_err = maxf(worst_stand_in_err, err)
			assert_lt(absf(e.z), TOL_M, "%s: no gun part, the muzzle sits on the sim's point (forward %.3f)" % [label, e.z])
			assert_lt(absf(e.y), TOL_M, "%s: ... (height %.3f)" % [label, e.y])
			assert_lt(absf(e.x), TOL_M + ring_x, "%s: ... (sideways %.3f, ring offset %.3f)" % [label, e.x, ring_x])
		else:
			if err > worst_exact_err:
				worst_exact_err = err
				worst_exact = label
			if err > TOL_M:
				model_off.append("%s (%.0f mm)" % [label, err * 1000.0])
		var hull_part := str(def.model_hull)
		if hull_part != "" and a["hull"] != hull_part:
			stand_in_hulls += 1   # asked for a hull part the file does not have: the base hull is drawn (noted, not an error)
	gut.p("stand-ins: %d loadouts, %d drawn from a glb (%d with the nearest barrel, %d on a hull variant that is missing), %d greybox; largest muzzle error: stand-in guns %.1f mm, guns with a part %.1f mm (%s)" % [
		combos.size(), drawn, stand_in_guns, stand_in_hulls, greybox, worst_stand_in_err * 1000.0, worst_exact_err * 1000.0, worst_exact])
	if not model_off.is_empty():
		gut.p("guns with a part whose drawn muzzle is more than %d mm off the sim's (data and model disagree): %s" % [int(TOL_M * 1000.0), str(model_off)])
	assert_gt(drawn, 0)


## The M36B1 hull steps use the Sherman hull part that is already in the same variants file.
func test_m36_hull_steps_two_and_three_draw_the_sherman_hull() -> void:
	var fam: Dictionary = _db.tank("m36")
	var cfg := TankConfigs.get_config(fam, "gun_90")
	var m10 := _view_of(TankDef.compose(_db, "m36", {"hull": "hull_1"}, _rules), cfg)
	assert_eq(m10.assembly()["hull"], "m36", "step 1: the M10-based hull part")
	var parts := VariantAssembly.load_parts("res://assets/models/tanks/m4_75_variants.glb")
	assert_true(parts.has("Hull_m4a1"), "the Sherman hull part is in the same file")
	for step in ["hull_2", "hull_3"]:
		var def := TankDef.compose(_db, "m36", {"hull": step}, _rules)
		assert_eq(def.model_hull, "m4a1", step)
		var v := _view_of(def, cfg)
		assert_eq(v.assembly()["hull"], "m4a1", step)
		assert_true((v.assembly()["notes"] as Array).filter(func(n: Variant) -> bool: return str(n).contains("Hull_")).is_empty(), "%s: no missing hull part" % step)

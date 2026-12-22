extends GutTest
## Seams of the modular garage (game/garage/garage_fit.gd, design/specs/modular_garage.md): in every combination of the data a turret sits on its hull,
## a gun meets its turret / casemate, a mantlet does not overhang a small turret (B383), and the shared resources of the models are never edited. The
## combinations come from `data/view/garage_playground.json` and `data/garage/playground.json` (tests/unit/garage_seam_combos.gd), so new entries are covered.

const C = preload("res://tests/unit/garage_seam_combos.gd")
const T = preload("res://tests/unit/garage_tiers.gd")

## What counts as touching, metres.
const TOL: float = 0.02
## The farthest an independent (whole-mesh) distance is measured, metres.
const WHOLE_CAP_M: float = 0.1
## The muzzle must be at least this far in front of the turret's front at its own height, metres (the data's shortest guns on the largest mounts sit near it)...
const MUZZLE_MIN_M: float = 0.05
## ... and these combinations (short guns on big turrets / superstructures) are listed when they stay under this, metres.
const MUZZLE_COMFORT_M: float = 0.3
## A floored mantlet may still be this much too wide, metres.
const FLOORED_OVER_MAX_M: float = 0.12
## Margins of the synthetic tests: "within the contact distance" and "just beyond it" as multiples of [constant GarageFit.CONTACT_M].
const WITHIN_CONTACT: float = 0.9
const BEYOND_CONTACT: float = 3.0
## No gun's rear end may lie deeper than this behind the turret's front, metres (deeper than GarageFit.MAX_BURIAL_M is recorded and listed).
const BURIAL_HARD_MAX_M: float = 1.8
## Half width of the synthetic turret of `_gun_on`, metres.
const TURRET_HALF_M: float = 0.5
## The farthest gap the synthetic tests measure, metres.
const CAP_SYN_M: float = 0.5
## Yaw of the turned gun mount, degrees (the brief: at least 5).
const YAW_DEG: float = 8.0

var _art: GarageArt
var _rules: Array


func before_each() -> void:
	_art = GarageArt.new()
	_rules = C.incompatible()
	GarageFit.enabled = true


func after_each() -> void:
	GarageFit.enabled = true


func _mid_hull(faction: String) -> Dictionary:
	return {"family": "medium", "tier": 3 if faction == "axis" else 2}


## The min z of the cut of [param mesh_node] (placed in [param frame]) with the plane y = [param y]; INF when the plane misses it.
func _front_z_at(mesh_node: MeshInstance3D, frame: Node, y: float) -> float:
	var faces := GarageFit.faces_in(mesh_node, frame)
	var z := INF
	for i in range(faces.size() / 3):
		for e in 3:
			var p := faces[i * 3 + e]
			var q := faces[i * 3 + (e + 1) % 3]
			if (p.y - y) * (q.y - y) > 0.0 or p.y == q.y:
				continue
			z = minf(z, lerpf(p.z, q.z, (y - p.y) / (q.y - p.y)))
	return z


## Checks of a built pair that do not use the functions the fit itself measures with ([method GarageFit.turret_gap] / [method GarageFit.gun_gap]): the
## whole gun mesh is within 2 cm of the turret / casemate, the muzzle is well in front of the turret's front at its own height, the gun points forward,
## nothing was capped and no gun is buried deeper than allowed. Returns the muzzle's margin (INF when the plane at its height misses the turret).
func _check_pair(tank: Node3D, label: String) -> float:
	var upper := C.upper_of(tank)
	var gun := C.node(tank, "Gun") as MeshInstance3D
	var whole := GarageFit.min_distance(gun, upper, tank, WHOLE_CAP_M, TOL)   # stops as soon as it is within 2 cm
	assert_lte(whole, TOL, "whole gun mesh within 2 cm of the turret / casemate: %s (%.1f cm)" % [label, whole * 100.0])
	var muz := GarageFit.relative_transform(C.node(tank, "Muzzle"), tank).origin
	var origin := GarageFit.relative_transform(gun, tank).origin
	assert_lt(muz.z, origin.z - 0.3, "gun points forward: " + label)
	var front := _front_z_at(upper, tank, muz.y)
	var margin := INF
	if not is_inf(front):
		margin = front - muz.z
		assert_gte(margin, MUZZLE_MIN_M, "muzzle at least %.2f m in front of the turret's front: %s (%.2f m)" % [MUZZLE_MIN_M, label, margin])
		if margin < MUZZLE_COMFORT_M:
			gut.p("short muzzle: %s (%.2f m in front)" % [label, margin])
	var fit: Dictionary = tank.get_meta("garage_fit")
	assert_eq(fit["capped"], [], "nothing capped: " + label)
	# a gun whose own rear reaches far behind its pivot (Priest, Wespe, the Sherman 90 mm) ends up buried in a big turret: recorded, listed, bounded
	if "gun_buried" in (fit["fallbacks"] as Array):
		gut.p("buried gun: %s (%.2f m behind the front)" % [label, float(fit["burial"])])
	assert_lte(float(fit["burial"]), BURIAL_HARD_MAX_M, "no gun buried deeper than %.1f m: %s" % [BURIAL_HARD_MAX_M, label])
	return margin


# --- coverage of the enumeration --------------------------------------------------------------------------------------

## Every hull / turret / gun entry of the view data (every tier T0-T5, both factions) and every casemate is in the enumeration the tests below
## cross, so a new tier is covered without a test change: T4 hulls on the older turrets, T4 turrets with the older guns, T4 guns on the older turrets.
func test_the_enumeration_lists_every_entry_of_the_data() -> void:
	var n := 0
	for f: String in C.FACTIONS:
		var fac: Dictionary = _art.view()["factions"][f]
		for slot: String in C.SLOT_FAMILIES:
			var keys := {}
			for p in C.parts(_art, f, slot):
				keys[p["key"]] = true
			var rows: Array = [fac["starter"][slot]]
			for fam: String in C.SLOT_FAMILIES[slot]:
				rows.append_array(fac[slot][fam])
			for r: Variant in rows:
				if r is Dictionary:
					assert_true(keys.has("%s|%s" % [(r as Dictionary)["model"], (r as Dictionary).get("part", "")]), "%s %s %s is enumerated" % [f, slot, str(r)])
					n += 1
		var cms := {}
		for c in C.casemates(_art, f):
			cms[c["key"]] = true
		for fam: String in ["medium", "heavy"]:
			for tier in range(1, T.MAX_TIER + 1):
				var ce := _art.casemate_entry(f, fam, tier)
				var h := _art.entry(f, "hull", fam, tier)
				var key := ("wedge:%s|%s" % [h["model"], h["part"]]) if bool(ce.get("proxy", false)) else ("real:" + str(ce["art_id"]))
				assert_true(cms.has(key), "%s casemate %s T%d is enumerated (%s)" % [f, fam, tier, key])
				n += 1
	assert_gt(n, 100)


# --- turret on hull ---------------------------------------------------------------------------------------------------

func test_every_turret_sits_on_every_hull() -> void:
	var n := 0
	for f: String in C.FACTIONS:
		var hulls := C.parts(_art, f, "hull")
		for t in C.parts(_art, f, "turret"):
			for h in hulls:
				var tank := _art.build(f, C.build_dict(h, t, {"family": "light", "tier": 0}))
				var label := "%s hull=%s turret=%s" % [f, h["art_id"], t["art_id"]]
				if tank == null:
					fail_test("no tank for " + label)
					continue
				var gap := GarageFit.turret_gap(C.node(tank, "Hull") as MeshInstance3D, C.upper_of(tank), tank, 0.1)
				assert_lte(gap, TOL, "turret within 2 cm of the hull: %s (%.1f cm)" % [label, gap * 100.0])
				var fit: Dictionary = tank.get_meta("garage_fit")
				assert_gte(float(fit["drop"]), 0.0, "a turret is never raised: " + label)
				assert_lte(float(fit["drop"]), GarageFit.MAX_DROP_M, label)
				assert_eq(fit["capped"], [], "nothing capped: " + label)
				tank.free()
				n += 1
	assert_gt(n, 100)


func test_every_casemate_sits_on_its_hull_and_meets_every_allowed_gun() -> void:
	var n := 0
	var synthetic := GarageArt.new(T.placeholder_view(_art.view()))
	var wedges := 0
	for f: String in C.FACTIONS:
		var guns := C.parts(_art, f, "gun")
		# the data's casemates, and when none of them is a wedge any more, the wedges of a synthetic placeholder tier
		var cases: Array[Dictionary] = []
		for c in C.casemates(_art, f):
			cases.append({"art": _art, "c": c})
		if C.wedge_casemate(_art, f).is_empty():
			for c in C.casemates(synthetic, f):
				if not bool(c["real"]):
					cases.append({"art": synthetic, "c": c})
		for case in cases:
			var c: Dictionary = case["c"]
			wedges += 0 if bool(c["real"]) else 1
			for g in guns:
				if not C.casemate_gun_ok(_rules, g):
					continue
				var hl := {"family": c["family"], "tier": c["tier"]}
				var tank := (case["art"] as GarageArt).build(f, C.build_dict(hl, {"family": "light", "tier": 0}, g, true))
				var label := "%s %s gun=%s" % [f, c["art_id"], g["art_id"]]
				if tank == null:
					fail_test("no tank for " + label)
					continue
				var hull := C.node(tank, "Hull") as MeshInstance3D
				var upper := C.upper_of(tank)
				var gun := C.node(tank, "Gun") as MeshInstance3D
				assert_eq(bool(c["real"]), C.node(tank, "Casemate") == null, "real art has no wedge: " + label)
				var up_gap := GarageFit.turret_gap(hull, upper, tank, 0.1)
				assert_lte(up_gap, TOL, "casemate / superstructure within 2 cm of the hull: %s (%.1f cm)" % [label, up_gap * 100.0])
				var gun_gap := GarageFit.gun_gap(upper, gun, tank, 0.1)
				assert_lte(gun_gap, TOL, "gun within 2 cm of the casemate: %s (%.1f cm)" % [label, gun_gap * 100.0])
				_check_pair(tank, label)
				tank.free()
				n += 1
	assert_gt(n, 100)
	assert_gte(wedges, C.FACTIONS.size() * 2, "the wedge proxy is seated on a medium and a heavy hull of both factions")


# --- gun on turret ----------------------------------------------------------------------------------------------------

func test_every_compatible_gun_meets_every_turret() -> void:
	var n := 0
	for f: String in C.FACTIONS:
		var guns := C.parts(_art, f, "gun")
		for t in C.parts(_art, f, "turret"):
			for g in guns:
				if not C.turret_gun_ok(_rules, t, g):
					continue
				var tank := _art.build(f, C.build_dict(_mid_hull(f), t, g))
				var label := "%s turret=%s gun=%s" % [f, t["art_id"], g["art_id"]]
				if tank == null:
					fail_test("no tank for " + label)
					continue
				var gap := GarageFit.gun_gap(C.upper_of(tank), C.node(tank, "Gun") as MeshInstance3D, tank, 0.1)
				assert_lte(gap, TOL, "gun within 2 cm of the turret: %s (%.1f cm)" % [label, gap * 100.0])
				_check_pair(tank, label)
				var fit: Dictionary = tank.get_meta("garage_fit")
				assert_gte(float(fit["slide"]), 0.0, "a gun only slides back: " + label)
				assert_lte(float(fit["slide"]), GarageFit.MAX_SLIDE_M, label)
				tank.free()
				n += 1
	assert_gt(n, 150)


func test_the_free_mix_models_are_seated_too() -> void:
	var n := 0
	for f: String in GarageScene.FACTIONS:
		var ids: Array[String] = []
		for role: String in GarageScene.ROLES:
			ids.append(str((GarageScene.FACTIONS[f] as Dictionary)[role]))
		for h in ids:
			for t in ids:
				for g in ids:
					var tank := GarageBuilder.build(h, t, g)
					var label := "free mix %s/%s/%s" % [h, t, g]
					if tank == null:
						fail_test("no tank for " + label)
						continue
					var up := C.upper_of(tank)
					assert_lte(GarageFit.turret_gap(C.node(tank, "Hull") as MeshInstance3D, up, tank, 0.1), TOL, "turret on hull: " + label)
					assert_lte(GarageFit.gun_gap(up, C.node(tank, "Gun") as MeshInstance3D, tank, 0.1), TOL, "gun on turret: " + label)
					_check_pair(tank, label)
					assert_true(tank.has_meta("garage_fit"), label)
					tank.free()
					n += 1
	assert_eq(n, 54)


# --- B383: mantlets ---------------------------------------------------------------------------------------------------

## The overhang of the wider side of a mantlet measured on [param tank] (INF when it has no measurable mantlet).
func _over(tank: Node3D) -> float:
	var m := GarageFit.mantlet_measure(C.upper_of(tank), C.node(tank, "Gun") as MeshInstance3D)
	if str(m["state"]) != "measured":
		return INF
	return maxf(float(m["wing_pos"]) - float(m["avail_pos"]), float(m["wing_neg"]) - float(m["avail_neg"]))


## A narrowed gun in [param tank] against the same gun in [param plain] (built with the fit off): a new mesh whose only differences are wing vertices
## moved inwards (nothing in y or z, nothing in front of the mantlet zone), the same materials, no scaling, the same seat.
func _check_narrowed_copy(plain: Node3D, tank: Node3D, label: String) -> void:
	var src := (C.node(plain, "Gun") as MeshInstance3D).mesh
	var out := (C.node(tank, "Gun") as MeshInstance3D).mesh
	assert_ne(out, src, "a narrowed gun is a new mesh: " + label)
	assert_eq(out.get_surface_count(), src.get_surface_count(), label)
	var m := GarageFit.mantlet_measure(C.upper_of(plain), C.node(plain, "Gun") as MeshInstance3D)
	var zone: float = m["z_zone"]
	for s in src.get_surface_count():
		var a: PackedVector3Array = src.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		var b: PackedVector3Array = out.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		assert_eq(b.size(), a.size(), label)
		var bad := 0
		for i in a.size():
			if not is_equal_approx(a[i].y, b[i].y) or not is_equal_approx(a[i].z, b[i].z):
				bad += 1   # nothing moves in y or z: the length is the same
			elif a[i].z < zone and not a[i].is_equal_approx(b[i]):
				bad += 1   # the barrel (in front of the mantlet zone) is untouched
			elif absf(b[i].x - float(m["axis"])) > absf(a[i].x - float(m["axis"])) + 0.0001:
				bad += 1   # wings only get narrower
		assert_eq(bad, 0, "only the wings move, only inwards: " + label)
	assert_eq(out.surface_get_material(0), src.surface_get_material(0), "surface material kept: " + label)
	assert_eq((C.node(tank, "Gun") as Node3D).scale, Vector3.ONE, "no scaling: " + label)
	var seat_src := GarageFit.gun_seat(C.node(plain, "Gun") as MeshInstance3D, plain)
	var seat_out := GarageFit.gun_seat(C.node(tank, "Gun") as MeshInstance3D, tank)
	assert_eq((seat_out["verts"] as PackedVector3Array).size(), (seat_src["verts"] as PackedVector3Array).size(), "same seat after narrowing: " + label)


func test_no_compatible_mantlet_overhangs_its_turret_and_narrowing_keeps_the_rest() -> void:
	# measured on the original gun (fit off): which pairs overhang; then on the fitted tank (its narrowed gun carries the wings of its source, so the
	# measurement cannot silently turn into "no mantlet")
	var needed := 0
	var narrowed := 0
	var floored := 0
	for f: String in C.FACTIONS:
		var guns := C.parts(_art, f, "gun")
		for t in C.parts(_art, f, "turret"):
			for g in guns:
				if not C.turret_gun_ok(_rules, t, g):
					continue
				var label := "%s turret=%s gun=%s" % [f, t["art_id"], g["art_id"]]
				GarageFit.enabled = false
				var plain := _art.build(f, C.build_dict(_mid_hull(f), t, g))
				GarageFit.enabled = true
				var tank := _art.build(f, C.build_dict(_mid_hull(f), t, g))
				if plain == null or tank == null:
					fail_test("no tank for " + label)
					continue
				var before := _over(plain)
				var after := _over(tank)
				var fit: Dictionary = tank.get_meta("garage_fit")
				if float(fit["mantlet_k"]) < 1.0:
					narrowed += 1
					assert_false(is_inf(before), "a narrowed mantlet was measurable on the original: " + label)
					assert_false(is_inf(after), "and is still measurable after narrowing: " + label)
					_check_narrowed_copy(plain, tank, label)
				if not is_inf(before) and before > GarageFit.MANTLET_TOLERANCE_M:
					needed += 1
					assert_lt(float(fit["mantlet_k"]), 1.0, "an overhanging mantlet is narrowed: %s (%.1f cm over)" % [label, before * 100.0])
					if bool(fit["mantlet_floored"]):
						floored += 1
						assert_lte(after, FLOORED_OVER_MAX_M, "a floored mantlet is at most 12 cm too wide: %s (%.1f cm)" % [label, after * 100.0])
					else:
						assert_lte(after, GarageFit.MANTLET_TOLERANCE_M + 0.005, "mantlet within the turret's width: %s (%.1f cm over)" % [label, after * 100.0])
				plain.free()
				tank.free()
	gut.p("overhanging mantlets: %d, narrowed builds: %d, floored: %d" % [needed, narrowed, floored])
	assert_gt(needed, 8, "the data has overhanging mantlets (otherwise this test proves nothing)")
	assert_gte(narrowed, needed)


func test_b383_pz3_gun_on_the_pz2_turret_is_narrowed_to_the_turret() -> void:
	var tank := _art.build("axis", C.build_dict({"family": "light", "tier": 0}, {"family": "light", "tier": 0}, {"family": "light", "tier": 2}))
	var fit: Dictionary = tank.get_meta("garage_fit")
	assert_lt(float(fit["mantlet_k"]), 1.0, "the Pz III mantlet (1.28 m) is wider than the Pz II turret")
	assert_gte(float(fit["mantlet_k"]), GarageFit.MANTLET_K_MIN)
	assert_false(bool(fit["mantlet_floored"]))
	tank.free()


func test_a_tiny_turret_on_a_heavy_hull_stays_tiny() -> void:
	var tank := _art.build("axis", C.build_dict({"family": "heavy", "tier": 3}, {"family": "light", "tier": 0}, {"family": "light", "tier": 0}))
	var hull := C.node(tank, "Hull") as MeshInstance3D
	var turret := C.node(tank, "Turret") as MeshInstance3D
	var tiger := (load(GarageBuilder.scene_path("tiger1")) as PackedScene).instantiate()
	var pz2 := (load(GarageBuilder.scene_path("pz2")) as PackedScene).instantiate()
	# nothing is resized: the meshes are the sources' own and the turret is as small as a Pz II's
	assert_eq(turret.mesh, (pz2.find_child("Turret", true, false) as MeshInstance3D).mesh)
	assert_eq(hull.mesh, (tiger.find_child("Hull", true, false) as MeshInstance3D).mesh)
	assert_eq(turret.scale, Vector3.ONE)
	assert_lt(turret.get_aabb().size.x, 0.6 * hull.get_aabb().size.x, "still a tiny turret on a big hull")
	var pz2_gun := (pz2.find_child("Gun", true, false) as MeshInstance3D).mesh
	assert_eq((C.node(tank, "Gun") as MeshInstance3D).mesh, pz2_gun, "a gun that fits keeps its own mesh")
	for n: Node in [tank, tiger, pz2]:
		n.free()


# --- shared resources -------------------------------------------------------------------------------------------------

func test_building_never_edits_the_shared_meshes_or_materials() -> void:
	# the Pz III gun on the Pz II turret is narrowed: the glb's own gun mesh must be untouched afterwards
	var src_root := (load(GarageBuilder.scene_path("pz3")) as PackedScene).instantiate()
	var src_gun := (src_root.find_child("Gun", true, false) as MeshInstance3D).mesh
	var before: PackedVector3Array = src_gun.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var material := src_gun.surface_get_material(0)
	var tank := _art.build("axis", C.build_dict({"family": "light", "tier": 0}, {"family": "light", "tier": 0}, {"family": "light", "tier": 2}))
	assert_lt(float((tank.get_meta("garage_fit") as Dictionary)["mantlet_k"]), 1.0, "this build narrows the mantlet")
	var fresh_root := (load(GarageBuilder.scene_path("pz3")) as PackedScene).instantiate()
	var fresh := (fresh_root.find_child("Gun", true, false) as MeshInstance3D).mesh
	assert_same(fresh, src_gun, "the glb's mesh is the shared resource")
	assert_eq(fresh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX], before, "vertices of the shared mesh unchanged")
	assert_same(fresh.surface_get_material(0), material, "material of the shared mesh unchanged")
	var built := (C.node(tank, "Gun") as MeshInstance3D).mesh
	assert_ne(built, src_gun)
	assert_same(built.surface_get_material(0), material, "the narrowed copy shares the surface material (nothing is duplicated)")
	for n: Node in [src_root, fresh_root, tank]:
		n.free()


func test_hull_and_turret_meshes_are_the_sources_own_after_seating() -> void:
	# seating moves nodes only: hull and turret meshes are the loaded resources
	var tank := _art.build("allies", C.build_dict({"family": "heavy", "tier": 3}, {"family": "medium", "tier": 3}, {"family": "medium", "tier": 2}))
	var pershing := (load(GarageBuilder.scene_path("pershing")) as PackedScene).instantiate()
	var comet := (load(GarageBuilder.scene_path("comet")) as PackedScene).instantiate()
	assert_same((C.node(tank, "Hull") as MeshInstance3D).mesh, (pershing.find_child("Hull", true, false) as MeshInstance3D).mesh)
	assert_same((C.node(tank, "Turret") as MeshInstance3D).mesh, (comet.find_child("Turret", true, false) as MeshInstance3D).mesh)
	for n: Node in [tank, pershing, comet]:
		n.free()


func test_the_allied_olive_still_paints_a_narrowed_gun_on_a_duplicate() -> void:
	# comet gun (a UK model: olive) on the Stuart turret is narrowed (k at its floor); the paint must still land on a duplicated material
	var tank := _art.build("allies", C.build_dict({"family": "light", "tier": 0}, {"family": "light", "tier": 0}, {"family": "medium", "tier": 2}))
	assert_lt(float((tank.get_meta("garage_fit") as Dictionary)["mantlet_k"]), 1.0, "narrowed")
	var gun := C.node(tank, "Gun") as MeshInstance3D
	assert_eq(gun.get_meta("garage_source"), "comet")
	var shared := gun.mesh.surface_get_material(0) as ShaderMaterial
	var painted := gun.get_surface_override_material(0) as ShaderMaterial
	if ResourceLoader.exists("res://assets/textures/tanks/comet/comet_albedo_olive.png"):
		assert_not_null(painted, "an olive override sits on the narrowed gun")
		assert_ne(painted, shared, "a duplicate, not the shared material")
		assert_eq((shared.get_shader_parameter("albedo_map") as Texture2D).resource_path, "res://assets/textures/tanks/comet/comet_albedo.png", "the shared material keeps its own atlas")
	tank.free()


# --- the record and the switch ----------------------------------------------------------------------------------------

func test_every_builder_stores_the_fit_record() -> void:
	var keys := ["enabled", "drop", "slide", "mantlet_k", "mantlet_floored", "fallbacks", "capped"]
	var tanks: Array[Node3D] = [
		GarageBuilder.build("tiger1", "pz2", "pz2"),
		GarageBuilder.build_casemate("pz4h", "pz4h"),
		_art.build("axis", C.build_dict({"family": "medium", "tier": 2}, {"family": "medium", "tier": 2}, {"family": "medium", "tier": 2})),
		_art.build("allies", C.build_dict({"family": "medium", "tier": 2}, {"family": "light", "tier": 0}, {"family": "medium", "tier": 1}, true)),
		_art.build("axis", C.build_dict({"family": "medium", "tier": 2}, {"family": "light", "tier": 0}, {"family": "medium", "tier": 1}, true)),
	]
	for tank in tanks:
		assert_not_null(tank)
		var fit: Dictionary = tank.get_meta("garage_fit")
		for k: String in keys:
			assert_true(fit.has(k), "garage_fit.%s" % k)
		assert_true(bool(fit["enabled"]))
		for n in ["Tank", "Hull", "Turret", "Gun", "Muzzle"]:
			if n == "Turret" and tank.has_meta("casemate") and C.node(tank, "Casemate") != null:
				continue
			assert_true(tank.name == &"Tank" if n == "Tank" else C.node(tank, n) != null, "node " + n)
		tank.free()


func test_the_switch_turns_the_whole_fit_off() -> void:
	GarageFit.enabled = false
	var off := _art.build("axis", C.build_dict({"family": "light", "tier": 0}, {"family": "light", "tier": 0}, {"family": "medium", "tier": 2}))
	var fit: Dictionary = off.get_meta("garage_fit")
	assert_false(bool(fit["enabled"]))
	assert_eq(float(fit["slide"]), 0.0)
	assert_eq(float(fit["drop"]), 0.0)
	# the plain pivot mounting: the Pz IV gun (the shared mesh) on the Pz II turret's own gun mount
	var pz2 := (load(GarageBuilder.scene_path("pz2")) as PackedScene).instantiate()
	var pz4g := (load(GarageBuilder.scene_path("pz4g")) as PackedScene).instantiate()
	assert_eq(C.node(off, "Gun").transform, pz2.find_child("Gun", true, false).transform)
	assert_same((C.node(off, "Gun") as MeshInstance3D).mesh, (pz4g.find_child("Gun", true, false) as MeshInstance3D).mesh)
	pz2.free()
	pz4g.free()
	off.free()
	GarageFit.enabled = true
	var on := _art.build("axis", C.build_dict({"family": "light", "tier": 0}, {"family": "light", "tier": 0}, {"family": "medium", "tier": 2}))
	assert_true(bool((on.get_meta("garage_fit") as Dictionary)["enabled"]))
	assert_gt(float((on.get_meta("garage_fit") as Dictionary)["slide"]), 0.05, "the Pz IV gun slides ~9 cm onto the Pz II turret")
	on.free()


func test_the_fit_is_deterministic() -> void:
	var a := _art.build("allies", C.build_dict({"family": "heavy", "tier": 2}, {"family": "light", "tier": 0}, {"family": "medium", "tier": 2}))
	var b := _art.build("allies", C.build_dict({"family": "heavy", "tier": 2}, {"family": "light", "tier": 0}, {"family": "medium", "tier": 2}))
	assert_eq(a.get_meta("garage_fit"), b.get_meta("garage_fit"))
	assert_eq(C.node(a, "Gun").transform, C.node(b, "Gun").transform)
	assert_eq(C.node(a, "Turret").transform, C.node(b, "Turret").transform)
	a.free()
	b.free()


# --- the algorithms on simple shapes ----------------------------------------------------------------------------------

## A box mesh as MeshInstance3D from [param lo] to [param hi]; [param open_front] leaves the -Z face out (a hollow shell).
func _box(lo: Vector3, hi: Vector3, open_front: bool = false) -> MeshInstance3D:
	var c := [Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(lo.x, hi.y, lo.z),
		Vector3(lo.x, lo.y, hi.z), Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z)]
	var quads := [[4, 5, 6, 7], [1, 0, 3, 2], [0, 4, 7, 3], [5, 1, 2, 6], [3, 7, 6, 2], [0, 1, 5, 4]]
	if open_front:
		quads.remove_at(1)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q: Array in quads:
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(c[q[i]])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	return mi


## A gun: a barrel box (half width 0.1, z -[param barrel_len] .. 0) and, when [param half] is wider than the barrel, a mantlet of two wing blocks
## (z [param rear] - 0.4 .. [param rear]), to +[param half] and to -[param half_neg] (default: the same).
func _gun(half: float, rear: float = 0.0, half_neg: float = -1.0, barrel_len: float = 3.0) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	var mat := StandardMaterial3D.new()
	var neg := half if half_neg < 0.0 else half_neg
	var boxes: Array[MeshInstance3D] = [_box(Vector3(-0.1, -0.1, -barrel_len), Vector3(0.1, 0.1, 0.0))]
	if neg > 0.11:
		boxes.append(_box(Vector3(-neg, -0.2, rear - 0.4), Vector3(-0.1, 0.2, rear)))
	if half > 0.11:
		boxes.append(_box(Vector3(0.1, -0.2, rear - 0.4), Vector3(half, 0.2, rear)))
	for i in boxes.size():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, boxes[i].mesh.surface_get_arrays(0))
		mesh.surface_set_material(i, mat)
		boxes[i].free()
	var gun := MeshInstance3D.new()
	gun.name = "Gun"
	gun.mesh = mesh
	return gun


func _stack(hull_top: float, turret_bottom: float) -> Array[MeshInstance3D]:
	var hull := _box(Vector3(-1.5, 0.0, -2.5), Vector3(1.5, hull_top, 2.5))
	var turret := _box(Vector3(-0.75, turret_bottom, -0.75), Vector3(0.75, turret_bottom + 0.6, 0.75))
	hull.add_child(turret)
	add_child_autofree(hull)
	return [hull, turret]


func test_seat_turret_lowers_a_floating_turret_onto_the_hull() -> void:
	var s := _stack(1.0, 1.2)   # 20 cm above the deck
	var rec := GarageFit.seat_turret(s[0], s[1])
	assert_eq(rec["state"], "dropped")
	assert_almost_eq(float(rec["moved"]), 0.2 + GarageFit.OVERLAP_M, 0.002)
	assert_almost_eq(s[1].position.y, -(0.2 + GarageFit.OVERLAP_M), 0.002, "a little inside the deck, not above it")
	assert_lte(GarageFit.turret_gap(s[0], s[1], s[0], CAP_SYN_M), GarageFit.CONTACT_M)
	assert_eq(s[1].position.x, 0.0, "only along the hull's -Y")


func test_seat_turret_never_raises_and_leaves_touching_or_sunk_turrets() -> void:
	var sunk := _stack(1.0, 0.8)   # 20 cm into the hull (a deliberately sunk ring)
	assert_eq(GarageFit.seat_turret(sunk[0], sunk[1])["state"], "contact")
	assert_eq(sunk[1].position.y, 0.0, "not moved (its own position is the mesh's, node at the origin)")
	var exact := _stack(1.0, 1.0)   # exactly on the deck
	assert_eq(GarageFit.seat_turret(exact[0], exact[1])["moved"], 0.0)
	var near := _stack(1.0, 1.0 + GarageFit.CONTACT_M * WITHIN_CONTACT)   # within the contact distance
	assert_eq(GarageFit.seat_turret(near[0], near[1])["state"], "contact")
	var over := _stack(1.0, 1.0 + GarageFit.CONTACT_M * BEYOND_CONTACT)   # just beyond it: seated
	assert_eq(GarageFit.seat_turret(over[0], over[1])["state"], "dropped")
	assert_lte(GarageFit.turret_gap(over[0], over[1], over[0], CAP_SYN_M), GarageFit.CONTACT_M)


func test_seat_turret_caps_a_huge_drop_and_records_nothing_when_it_misses_the_hull() -> void:
	var far := _stack(1.0, 3.5)   # 2.5 m up
	var rec := GarageFit.seat_turret(far[0], far[1])
	assert_eq(rec["state"], "capped")
	assert_eq(float(rec["moved"]), GarageFit.MAX_DROP_M)
	var beside := _stack(1.0, 1.2)
	beside[1].position.x = 5.0   # not above the hull at all
	var miss := GarageFit.seat_turret(beside[0], beside[1])
	assert_eq(miss["state"], "no_hit")
	assert_eq(float(miss["moved"]), 0.0)


func _gun_on(turret_front: float, gun_z: float, half: float = 0.1, open_front: bool = false) -> Array[MeshInstance3D]:
	var turret := _box(Vector3(-TURRET_HALF_M, -0.4, turret_front), Vector3(TURRET_HALF_M, 0.4, turret_front + 2.0), open_front)
	var gun := _gun(half)
	gun.position = Vector3(0.0, 0.0, gun_z)
	turret.add_child(gun)
	var muz := Node3D.new()
	muz.name = "Muzzle"
	muz.position = Vector3(0.0, 0.0, -3.0)
	gun.add_child(muz)
	add_child_autofree(turret)
	return [turret, gun]


func test_seat_gun_slides_a_floating_gun_back_to_the_turret_face() -> void:
	var s := _gun_on(-1.0, -1.3)   # the gun's back is 30 cm in front of the face (z -1)
	var muzzle_before := GarageFit.relative_transform(s[1].get_node("Muzzle"), s[0]).origin.z
	var rec := GarageFit.seat_gun(s[0], s[1])
	assert_eq(rec["state"], "slid")
	assert_almost_eq(float(rec["moved"]), 0.3 + GarageFit.OVERLAP_M, 0.002)
	assert_almost_eq(s[1].position.z, -1.3 + 0.3 + GarageFit.OVERLAP_M, 0.002)
	assert_almost_eq(GarageFit.relative_transform(s[1].get_node("Muzzle"), s[0]).origin.z, muzzle_before + float(rec["moved"]), 0.002, "the muzzle moves with the gun")
	assert_eq(s[1].position.x, 0.0)
	assert_eq(s[1].position.y, 0.0)
	assert_lte(GarageFit.gun_gap(s[0], s[1], s[0], CAP_SYN_M), GarageFit.CONTACT_M)


func test_seat_gun_leaves_a_gun_that_touches_or_sits_in_the_turret() -> void:
	var touch := _gun_on(-1.0, -1.0)   # mantlet back exactly on the face
	assert_eq(GarageFit.seat_gun(touch[0], touch[1])["moved"], 0.0)
	var in_face := _gun_on(-1.0, -0.6)   # 40 cm into the turret
	var rec := GarageFit.seat_gun(in_face[0], in_face[1])
	assert_eq(rec["moved"], 0.0)
	assert_eq(rec["state"], "inside", "the back of the mantlet is behind the face")
	# a mantlet wholly inside a long closed shell (z -1 .. 3), the barrel inside too: it is not pulled out of the back
	var shell := _box(Vector3(-0.5, -0.4, -1.0), Vector3(0.5, 0.4, 3.0))
	var deep := _gun(0.1)
	deep.position = Vector3(0.0, 0.0, 2.5)
	shell.add_child(deep)
	add_child_autofree(shell)
	var deep_rec := GarageFit.seat_gun(shell, deep)
	assert_eq(deep_rec["moved"], 0.0)
	assert_eq(deep_rec["state"], "inside")
	assert_almost_eq(float(deep_rec["depth"]), 3.5, 0.05, "its rear end is 3.5 m behind the front of the shell")
	assert_eq(deep.position.z, 2.5)
	assert_eq(GarageFit.gun_gap(shell, deep, shell, CAP_SYN_M), 0.0, "a seat sunk into the turret reads as touching")


func test_seat_gun_in_a_hollow_open_front_turret_takes_the_nearest_wall_and_caps() -> void:
	# an open-fronted shell 2 m deep: the only wall the rays find is the back wall, 2.3 m behind the gun; the move is capped and recorded
	var s := _gun_on(-1.0, -1.3, 0.1, true)
	var rec := GarageFit.seat_gun(s[0], s[1])
	assert_eq(rec["state"], "capped")
	assert_eq(float(rec["moved"]), GarageFit.MAX_SLIDE_M)
	assert_almost_eq(s[1].position.z, -1.3 + GarageFit.MAX_SLIDE_M, 0.001)


func test_fit_tank_runs_all_three_and_records_them() -> void:
	GarageFit.clear_caches()
	var s := _stack(1.0, 1.2)
	var gun := _gun(0.6)
	gun.position = Vector3(0.0, 1.5, -1.05)   # the mantlet's back 30 cm in front of the turret's face (z -0.75); mantlet +-0.6 inside the turret's +-0.75
	s[1].add_child(gun)
	var rec := GarageFit.fit_tank(s[0], s[1], gun)
	assert_true(bool(rec["enabled"]))
	assert_almost_eq(float(rec["drop"]), 0.21, 0.002)
	assert_almost_eq(float(rec["slide"]), 0.31, 0.002)
	assert_eq(float(rec["mantlet_k"]), 1.0)
	assert_eq(rec["capped"], [])
	assert_lte(GarageFit.turret_gap(s[0], s[1], s[0], CAP_SYN_M), GarageFit.CONTACT_M)
	assert_lte(GarageFit.gun_gap(s[1], gun, s[1], CAP_SYN_M), GarageFit.CONTACT_M)


func test_fit_mantlet_narrows_only_the_wings_to_the_turret_width() -> void:
	var s := _gun_on(-1.0, -0.6, 0.6)   # mantlet +-0.6 on a turret that is TURRET_HALF_M wide, mantlet back inside the face
	var src: Mesh = s[1].mesh
	var rec := GarageFit.fit_mantlet(s[0], s[1])
	assert_eq(rec["state"], "narrowed")
	assert_almost_eq(float(rec["overhang"]), 0.1, 0.01)
	assert_almost_eq(float(rec["k"]), (TURRET_HALF_M - 0.1) / (0.6 - 0.1), 0.02, "k = (turret half - barrel radius) / (wing half - barrel radius)")
	assert_false(bool(rec["floored"]))
	var m := GarageFit.mantlet_measure(s[0], s[1])
	assert_lte(float(m["wing_pos"]), float(m["avail_pos"]) + 0.01, "the wings now end at the turret's side")
	assert_ne(s[1].mesh, src)
	# the barrel and the length are untouched
	var verts: PackedVector3Array = s[1].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var before: PackedVector3Array = src.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert_eq(verts, before, "surface 0 is the barrel box: identical")
	assert_eq(s[1].mesh.get_aabb().position.z, src.get_aabb().position.z)
	assert_eq(s[1].mesh.get_aabb().size.z, src.get_aabb().size.z)
	assert_same(s[1].mesh.surface_get_material(0), src.surface_get_material(0))
	assert_eq(s[1].scale, Vector3.ONE)


func test_fit_mantlet_leaves_a_mantlet_that_fits_and_floors_k() -> void:
	var fits := _gun_on(-1.0, -0.6, TURRET_HALF_M)   # exactly the turret's width
	var src: Mesh = fits[1].mesh
	var rec := GarageFit.fit_mantlet(fits[0], fits[1])
	assert_eq(rec["state"], "fits")
	assert_eq(float(rec["k"]), 1.0)
	assert_same(fits[1].mesh, src, "untouched: still the same mesh")
	# a tiny turret (+-0.25) and a huge mantlet (+-1.0): k is floored, the floor is recorded
	var turret := _box(Vector3(-0.25, -0.4, -1.0), Vector3(0.25, 0.4, 1.0))
	var gun := _gun(1.0)
	gun.position = Vector3(0.0, 0.0, -0.6)
	turret.add_child(gun)
	add_child_autofree(turret)
	var floor_rec := GarageFit.fit_mantlet(turret, gun)
	assert_eq(float(floor_rec["k"]), GarageFit.MANTLET_K_MIN)
	assert_true(bool(floor_rec["floored"]))


func test_fit_mantlet_ignores_a_gun_without_wings_and_a_disabled_fit() -> void:
	var s := _gun_on(-1.0, -1.3, 0.1)   # only a barrel
	assert_eq(GarageFit.fit_mantlet(s[0], s[1])["state"], "no_mantlet")
	var wide := _gun_on(-1.0, -0.6, 0.9)
	GarageFit.enabled = false
	var src: Mesh = wide[1].mesh
	assert_eq(GarageFit.fit_mantlet(wide[0], wide[1])["state"], "off")
	assert_same(wide[1].mesh, src)
	assert_eq(GarageFit.seat_gun(wide[0], wide[1])["state"], "off")


func test_min_distance_and_gap_along_on_boxes() -> void:
	var a := _box(Vector3(0, 0, 0), Vector3(1, 1, 1))
	var b := _box(Vector3(2, 0, 0), Vector3(3, 1, 1))
	var root := Node3D.new()
	add_child_autofree(root)
	root.add_child(a)
	root.add_child(b)
	assert_almost_eq(GarageFit.min_distance(a, b, root, 5.0), 1.0, 0.001, "1 m apart")
	b.position.x = -1.5   # now overlapping a (x 0.5 .. 1.5)
	assert_eq(GarageFit.min_distance(a, b, root, 5.0), 0.0, "crossing meshes read 0")
	b.position.x = 10.0
	assert_eq(GarageFit.min_distance(a, b, root, 2.0), 2.0, "farther than the cap reads the cap")
	var faces := GarageFit.faces_in(a, root)
	assert_eq(faces.size(), 36)
	assert_almost_eq(GarageFit.gap_along(PackedVector3Array([Vector3(0.5, 3.0, 0.5)]), Vector3.DOWN, faces), 2.0, 0.001)
	assert_eq(GarageFit.gap_along(PackedVector3Array([Vector3(5.0, 3.0, 0.5)]), Vector3.DOWN, faces), INF, "a ray that misses")
	assert_eq(GarageFit.gap_along(PackedVector3Array([Vector3(0.5, 3.0, 0.5)]), Vector3.UP, faces), INF, "behind the origin: no hit")


# --- mounts that are not the identity ---------------------------------------------------------------------------------

## A turret (+-TURRET_HALF_M wide, front at z -1) with [param gun] mounted at [param xf]; the muzzle child sits at the barrel's front.
func _turret_with(gun: MeshInstance3D, xf: Transform3D) -> MeshInstance3D:
	var turret := _box(Vector3(-TURRET_HALF_M, -0.4, -1.0), Vector3(TURRET_HALF_M, 0.4, 1.0))
	gun.transform = xf
	turret.add_child(gun)
	add_child_autofree(turret)
	return turret


## The widest |x| in the turret's frame of the gun's wing vertices (those more than 0.2 from the barrel's axis in the gun's own frame).
func _wing_reach(gun: MeshInstance3D, side: float) -> float:
	var reach := 0.0
	for s in gun.mesh.get_surface_count():
		for p: Vector3 in gun.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			if absf(p.x) > 0.2 and signf(p.x) == side:
				reach = maxf(reach, (gun.transform * p).x * signf((gun.transform * Vector3(side, 0.0, 0.0)).x))
	return reach


func test_a_yawed_gun_mount_is_narrowed_in_its_own_frame() -> void:
	var gun := _gun(0.7, -0.2)   # wings +-0.7 on a +-0.5 turret, yawed by YAW_DEG
	var turret := _turret_with(gun, Transform3D(Basis(Vector3.UP, deg_to_rad(YAW_DEG)), Vector3(0.0, 0.0, -0.6)))
	var rec := GarageFit.fit_mantlet(turret, gun)
	assert_eq(rec["state"], "narrowed")
	assert_lt(float(rec["k"]), 1.0)
	# in the turret's frame the wing tips now end at the turret's sides (a little slack: the face is not square to a yawed gun)
	var xr := 0.0
	for s in gun.mesh.get_surface_count():
		for p: Vector3 in gun.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			if absf(p.x) > 0.2:
				xr = maxf(xr, absf((gun.transform * p).x))
	assert_lte(xr, TURRET_HALF_M + 0.08, "the yawed mantlet no longer overhangs the turret (%.2f m reach)" % xr)
	var again := GarageFit.mantlet_measure(turret, gun)
	assert_eq(again["state"], "measured")
	assert_lte(float(again["wing_pos"]) - float(again["avail_pos"]), GarageFit.MANTLET_TOLERANCE_M + 0.005)
	assert_lte(float(again["wing_neg"]) - float(again["avail_neg"]), GarageFit.MANTLET_TOLERANCE_M + 0.005)


func test_a_mirrored_and_scaled_gun_mount_narrows_the_right_side() -> void:
	# the gun's -x wing is wide (0.8), its +x wing fits (0.3); the mount mirrors x and scales by 1.25: the wide wing is on the turret's +x side
	var gun := _gun(0.3, -0.2, 0.8)
	var turret := _turret_with(gun, Transform3D(Basis.from_scale(Vector3(-1.25, 1.25, 1.25)), Vector3(0.0, 0.0, -0.6)))
	var before_reach := _wing_reach(gun, -1.0)
	assert_gt(before_reach, TURRET_HALF_M, "the wide wing overhangs on the turret's +x side before the fit")
	var rec := GarageFit.fit_mantlet(turret, gun)
	assert_eq(rec["state"], "narrowed")
	assert_eq(float(rec["k_pos"]), 1.0, "the gun's +x wing (the turret's -x side) fits")
	assert_lt(float(rec["k_neg"]), 1.0, "the gun's -x wing is narrowed")
	assert_lte(_wing_reach(gun, -1.0), (TURRET_HALF_M + GarageFit.MANTLET_TOLERANCE_M) * 1.0 + 0.05, "the mirrored wide wing now ends at the turret's side")
	assert_lte(_wing_reach(gun, 1.0), TURRET_HALF_M, "the other side was never over")


func test_a_gun_turned_around_gets_no_narrowing_and_a_record() -> void:
	var gun := _gun(0.7, -0.2)
	var turret := _turret_with(gun, Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, 0.6)))
	var src := gun.mesh
	var rec := GarageFit.fit_mantlet(turret, gun)
	assert_eq(rec["state"], "rotated")
	assert_same(gun.mesh, src, "nothing narrowed")
	var hull := _box(Vector3(-1.5, -2.0, -2.5), Vector3(1.5, -0.4, 2.5))
	turret.add_child(hull)   # only a MeshInstance3D to pass: the record is what is tested
	var full := GarageFit.fit_tank(hull, turret, gun)
	assert_true("mantlet_rotated" in (full["fallbacks"] as Array), str(full))


func test_a_strongly_narrowed_mantlet_still_seats_by_its_wings() -> void:
	# wings +-0.4 on a +-0.2 turret: narrowed to the floor they stand only 0.15 out of the barrel, which a fresh classification would no longer call wings.
	# The mantlet's rear (gun z -0.2) floats 30 cm in front of the face (z -1); the barrel goes on 0.2 behind it, so only 10 cm from the face.
	# The seat is the mantlet: 0.3 + the overlap, not the barrel's 0.1.
	var turret := _box(Vector3(-0.2, -0.4, -1.0), Vector3(0.2, 0.4, 1.0))
	var gun := _gun(0.4, -0.2)
	gun.position = Vector3(0.0, 0.0, -1.1)
	turret.add_child(gun)
	add_child_autofree(turret)
	var rec := GarageFit.fit_mantlet(turret, gun)
	assert_eq(rec["state"], "narrowed")
	assert_true(bool(rec["floored"]))
	var seat := GarageFit.gun_seat(gun, turret)
	var rear := -INF
	for p: Vector3 in seat["verts"]:
		rear = maxf(rear, p.z)
	assert_almost_eq(rear, -1.3, 0.001, "the seat is still the mantlet (rear at -1.3), not the barrel (rear at -1.1)")
	var slid := GarageFit.seat_gun(turret, gun)
	assert_eq(slid["state"], "slid")
	assert_almost_eq(float(slid["moved"]), 0.3 + GarageFit.OVERLAP_M, 0.002, "by the mantlet's rear (30 cm + 1 cm), not by the barrel's end")


func test_a_gun_shorter_than_the_mantlet_zone_seats_by_its_rear_half() -> void:
	var s := _gun_on(-1.0, -1.3)
	var short_gun := _gun(0.1, 0.0, -1.0, 0.8)   # a 0.8 m gun, shorter than the 0.9 m zone
	s[0].add_child(short_gun)
	short_gun.position = Vector3(0.0, 0.0, -1.3)
	s[1].free()
	var rec := GarageFit.seat_gun(s[0], short_gun)
	assert_eq(rec["state"], "slid", "a short gun still has a seat")
	assert_almost_eq(float(rec["moved"]), 0.3 + GarageFit.OVERLAP_M, 0.002)
	assert_gt((GarageFit.gun_seat(short_gun, s[0])["verts"] as PackedVector3Array).size(), 0)


# --- the cache and the grid -------------------------------------------------------------------------------------------

## A casemate build on a hull whose casemate is still the wedge proxy in the data (the placeholder tiers); when every casemate has real art,
## the heavy casemate of the top tier is forced to the wedge in a copy of the view (this test is about the memo of a wedge, not about the data).
func _wedge_build() -> Dictionary:
	var w := C.wedge_casemate(_art, "axis")
	if w.is_empty():
		var view: Dictionary = _art.view().duplicate(true)
		view["factions"]["axis"]["casemate"]["heavy"][T.MAX_TIER] = {"proxy": true}
		_art = GarageArt.new(view)
		w = {"family": "heavy", "tier": T.MAX_TIER}
	return C.build_dict(w, {"family": "light", "tier": 0}, {"family": "light", "tier": 1}, true)


func test_the_same_combination_is_fitted_once() -> void:
	GarageFit.clear_caches()
	var build := C.build_dict({"family": "medium", "tier": 3}, {"family": "light", "tier": 0}, {"family": "light", "tier": 2})
	var a := _art.build("axis", build)
	var memo_after_first := GarageFit._memo.size()
	assert_gt(memo_after_first, 0, "the fit was remembered")
	var b := _art.build("axis", build)
	assert_eq(GarageFit._memo.size(), memo_after_first, "the same combination adds no entry")
	assert_eq(a.get_meta("garage_fit"), b.get_meta("garage_fit"))
	assert_same((C.node(a, "Gun") as MeshInstance3D).mesh, (C.node(b, "Gun") as MeshInstance3D).mesh, "the narrowed gun mesh is shared, not rebuilt")
	assert_eq(C.node(a, "Gun").transform, C.node(b, "Gun").transform)
	assert_eq(C.node(a, "Turret").transform, C.node(b, "Turret").transform)
	assert_not_same(a.get_meta("garage_fit"), b.get_meta("garage_fit"), "each tank has its own record")
	# a wedge is a new mesh every build but the same size: it is remembered too
	var wedge := _wedge_build()
	var w1 := _art.build("axis", wedge)
	var memo_n := GarageFit._memo.size()
	var w2 := _art.build("axis", wedge)
	assert_eq(GarageFit._memo.size(), memo_n, "the wedge fit is remembered across builds")
	assert_eq(C.node(w1, "Casemate").position, C.node(w2, "Casemate").position)
	assert_eq(C.node(w1, "Gun").position, C.node(w2, "Gun").position)
	for n: Node in [a, b, w1, w2]:
		n.free()


func test_grid_nearest_matches_brute_force_on_random_triangles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261214
	var faces := PackedVector3Array()
	for i in 60:
		var c := Vector3(rng.randf_range(-2.0, 2.0), rng.randf_range(-2.0, 2.0), rng.randf_range(-2.0, 2.0))
		for k in 3:
			faces.append(c + Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.5, 0.5), rng.randf_range(-0.5, 0.5)))
	var grid := GarageFit.Grid.new(faces, 0.2)
	var limit := 1.5
	for n in 300:
		var p := Vector3(rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0))
		var brute := limit
		for i in range(faces.size() / 3):
			brute = minf(brute, GarageFit.point_triangle_distance(p, faces[i * 3], faces[i * 3 + 1], faces[i * 3 + 2]))
		assert_almost_eq(grid.nearest(p, limit), brute, 0.0001, "point %d %s" % [n, p])
	# and a point on a triangle, and a segment through one
	var t := PackedVector3Array([Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 1, 0)])
	assert_almost_eq(GarageFit.point_triangle_distance(Vector3(0.2, 0.2, 0.0), t[0], t[1], t[2]), 0.0, 0.00001)
	assert_almost_eq(GarageFit.point_triangle_distance(Vector3(0.2, 0.2, 0.7), t[0], t[1], t[2]), 0.7, 0.00001)
	assert_almost_eq(GarageFit.point_triangle_distance(Vector3(2.0, 0.0, 0.0), t[0], t[1], t[2]), 1.0, 0.00001, "beyond a corner")
	var g2 := GarageFit.Grid.new(t, 0.2)
	assert_true(g2.segment_hits(Vector3(0.2, 0.2, -1.0), Vector3(0.2, 0.2, 1.0)))
	assert_false(g2.segment_hits(Vector3(2.0, 2.0, -1.0), Vector3(2.0, 2.0, 1.0)))

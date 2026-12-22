extends GutTest
## The T5 guns on the small turrets where mixed builds showed gaps although the seam test passed (it only needs the meshes to meet somewhere):
## the Allied medium T5 gun on both Stuart turrets, the Axis autocannon T5 on both Panzer II turrets and both Kestrel guns on the Stuart turret. Measured on the actual triangles with
## tests/unit/garage_mount_measure.gd (GarageFit on, the real build path): the gun's mounting geometry enters the turret, and nothing is seen
## through the joint from the side (the Kestrel guns: except the accepted slit at the rim of the mount). The openings above / below the joint are an accepted state and may not grow ([constant ACCEPTED_CM]).

const M = preload("res://tests/unit/garage_mount_measure.gd")
const C = preload("res://tests/unit/garage_seam_combos.gd")

## A seated mount goes at least this far into the turret along the gun axis. GarageFit leaves 1 cm when it only slides a gun into contact; the
## faulty guns reached 1.0 cm (the wedge) and -0.3 / 4.5 cm (the slit) on these turrets; the fixed ones reach over 20 cm.
const MIN_PENETRATION_M: float = 0.05
## The longest see-through run allowed in the joint: the fit's own overlap (1 cm, 2.5 grid cells). The faults were 2 cm and 8-10 cm.
const MAX_SLIT_M: float = GarageFit.OVERLAP_M
## A measured opening may exceed its accepted value by this (length, height; the area by this much on every row), centimetres.
const OPENING_TOLERANCE_CM: float = 1.0
## The openings above / below (and, where one is accepted, inside: "mount") the joint of the builds of [constant M.CASES], in their order: `[length cm, height cm, area cm2]`. The area is
## what catches a notch growing in a zone whose longest run is elsewhere (open sky behind a lifting eye). Accepted S4, not a target.
const ACCEPTED_CM: Array[Dictionary] = [
	{"above": [43.6, 13.6, 313.9], "below": [6.0, 6.0, 34.6]},   # stuart + medium: accepted S4 by the critic 2026-12-22, not a target
	{"above": [35.2, 13.6, 232.3], "below": [6.0, 6.0, 34.6]},   # gx_stuart_patrol + medium: accepted S4 by the critic 2026-12-22, not a target
	{"above": [39.6, 8.0, 147.2], "below": [43.6, 10.4, 267.7]},   # pz2 + autocannon: accepted S4 by the critic 2026-12-22, not a target
	{"above": [39.6, 7.6, 144.6], "below": [43.6, 9.2, 249.3]},   # pz2 f_37 + autocannon: accepted S4 by the critic 2026-12-22, not a target
	# the Kestrel guns: a slit at the rim of the mount (|y| > 20 cm, contact between), accepted S4 by the critic 2026-12-22, not a target
	{"above": [21.2, 3.2, 44.2], "below": [12.8, 2.0, 16.0], "mount": [2.8, 4.8, 11.7]},   # stuart + Kestrel long gun
	{"above": [0.0, 0.0, 0.0], "below": [0.0, 0.0, 0.0], "mount": [2.8, 5.2, 9.1]},   # stuart + Kestrel autocannon
]
## A turret narrower than this is "small" for the printed survey.
const SMALL_TURRET_M: float = 1.8

var _art: GarageArt


func before_each() -> void:
	_art = GarageArt.new()
	GarageFit.enabled = true


## Why the measure [param r] is not a sound mount; "" when it is. [param max_slit]: the longest see-through run allowed in the joint.
func _fault(r: Dictionary, max_slit: float = MAX_SLIT_M) -> String:
	var out: Array[String] = []
	if float(r["depth"]) < MIN_PENETRATION_M:
		out.append("enters only %.1f cm" % (float(r["depth"]) * 100.0))
	if float((r["mount"] as Dictionary)["length"]) > max_slit + 1e-6:
		out.append("see-through in the joint: " + M.zone_text(r["mount"]))
	return "; ".join(out)


func _line(r: Dictionary) -> String:
	return "enters %.1f cm (%.0f cm2 at >= 5 cm), joint %s, above %s, below %s" % [float(r["depth"]) * 100.0, float(r["area_cm2"]),
		M.zone_text(r["mount"]), M.zone_text(r["above"]), M.zone_text(r["below"])]


## The longest see-through run allowed in the joint of build [param i]: [constant MAX_SLIT_M], or its accepted slit.
func _max_slit(i: int) -> float:
	if not ACCEPTED_CM[i].has("mount"):
		return MAX_SLIT_M
	return (float((ACCEPTED_CM[i]["mount"] as Array)[0]) + OPENING_TOLERANCE_CM) / 100.0


## Which openings of [param r] (build [param i] of [constant M.CASES]) grew past the accepted ones; "" when none.
func _grown(r: Dictionary, i: int) -> String:
	var out: Array[String] = []
	for zone: String in ACCEPTED_CM[i]:
		var z: Dictionary = r[zone]
		var was: Array = ACCEPTED_CM[i][zone]
		var now := [float(z["length"]) * 100.0, float(z["height"]) * 100.0, float(z["area"]) * 10000.0]
		var slack := [OPENING_TOLERANCE_CM, OPENING_TOLERANCE_CM, OPENING_TOLERANCE_CM * float(was[1])]
		for k in 3:
			if float(now[k]) > float(was[k]) + float(slack[k]) + 0.05:
				out.append("%s the joint: %s %.1f, accepted %.1f" % ["inside" if zone == "mount" else zone, ["length cm", "height cm", "area cm2"][k], now[k], was[k]])
	return "; ".join(out)


func test_the_guns_are_seated_and_the_joint_is_closed() -> void:
	for i in M.CASES.size():
		var c: Array = M.CASES[i]
		var tank := M.build_case(_art, c)
		assert_not_null(tank, M.case_name(c))
		if tank == null:
			continue
		var r := M.measure(tank)
		gut.p("%s: %s; area above %.1f below %.1f cm2" % [M.case_name(c), _line(r), float(r["above"]["area"]) * 10000.0,
			float(r["below"]["area"]) * 10000.0])
		assert_eq(_fault(r, _max_slit(i)), "", M.case_name(c))
		# accepted S4 by the critic 2026-12-22, not a target
		assert_eq(_grown(r, i), "", "openings around the joint: " + M.case_name(c))
		tank.free()


func test_a_gun_moved_out_of_its_turret_fails() -> void:
	for i in M.CASES.size():
		var c: Array = M.CASES[i]
		var tank := M.build_case(_art, c)
		var depth := float(M.measure(tank)["depth"])
		# past the deepest point of the mount, and never less than 10 cm: nothing of the gun is inside the turret any more
		var r := M.measure(tank, maxf(0.10, depth + 0.05))
		gut.p("%s moved out: %s" % [M.case_name(c), _line(r)])
		assert_lt(float(r["depth"]), 0.0, "detached: " + M.case_name(c))
		assert_gt(float((r["mount"] as Dictionary)["length"]), _max_slit(i), "seen through: " + M.case_name(c))
		assert_ne(_fault(r, _max_slit(i)), "", M.case_name(c))
		assert_ne(_grown(r, i), "", "the guard on the openings sees it: " + M.case_name(c))
		tank.free()


# --- the measure itself -----------------------------------------------------------------------------------------------

## Triangles of the box [param lo] .. [param hi]; its front face (-Z) is moved back by [param slope] at the top (a sloped turret front).
func _box(lo: Vector3, hi: Vector3, slope: float = 0.0) -> PackedVector3Array:
	var c := [Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, hi.y, lo.z + slope), Vector3(lo.x, hi.y, lo.z + slope),
		Vector3(lo.x, lo.y, hi.z), Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z)]
	var out := PackedVector3Array()
	for q: Array in [[4, 5, 6, 7], [1, 0, 3, 2], [0, 4, 7, 3], [5, 1, 2, 6], [3, 7, 6, 2], [0, 1, 5, 4]]:
		for i: int in [0, 1, 2, 0, 2, 3]:
			out.append(c[q[i]])
	return out


## A turret with its front at z = 0, [param slope] further back at the top.
func _turret(slope: float = 0.0) -> PackedVector3Array:
	return _box(Vector3(-0.6, -0.3, 0.0), Vector3(0.6, 0.3, 1.0), slope)


## A barrel and a shield of half height 0.2 whose back face is at [param back].
func _gun(back: float) -> PackedVector3Array:
	var out := _box(Vector3(-0.3, -0.2, back - 0.15), Vector3(0.3, 0.2, back))
	out.append_array(_box(Vector3(-0.05, -0.05, back - 2.0), Vector3(0.05, 0.05, back - 0.15)))
	return out


func _synthetic(turret: PackedVector3Array, gun: PackedVector3Array) -> Dictionary:
	var out := M.penetration(turret, gun)
	out.merge(M.slit(turret, gun))
	return out


func test_a_box_sunk_into_a_box_is_clean() -> void:
	var r := _synthetic(_turret(), _gun(0.1))
	assert_almost_eq(float(r["depth"]), 0.1, 0.001)
	assert_eq(float((r["mount"] as Dictionary)["length"]), 0.0)
	assert_eq(_fault(r), "")


func test_a_two_centimetre_slit_fails() -> void:
	var r := _synthetic(_turret(), _gun(-0.02))
	assert_almost_eq(float(r["depth"]), -0.02, 0.001)
	assert_almost_eq(float((r["mount"] as Dictionary)["length"]), 0.02, M.CELL_M)
	assert_almost_eq(float((r["mount"] as Dictionary)["height"]), 0.4, 0.02, "over the whole shield")
	assert_ne(_fault(r), "")


## The old wedge: the gun touches the turret's sloped front at the bottom only; the gap grows to 10 cm at the top.
func test_a_wedge_behind_a_touching_gun_fails() -> void:
	var r := _synthetic(_turret(0.15), _gun(0.035))   # 1 cm in at the bottom of the shield, 9 cm out at the top
	assert_between(float(r["depth"]), 0.0, MIN_PENETRATION_M, "touching, not seated")
	assert_between(float((r["mount"] as Dictionary)["length"]), 0.08, 0.10)
	assert_string_contains(_fault(r), "see-through in the joint")


## Deep enough on one spike, open beside it: the slit is what fails.
func test_a_deep_gun_with_a_gap_in_the_side_view_fails_on_the_slit_alone() -> void:
	var turret := _box(Vector3(-0.6, -0.3, 0.0), Vector3(0.6, -0.1, 1.0))   # the lower front reaches forward,
	turret.append_array(_box(Vector3(-0.6, -0.1, 0.15), Vector3(0.6, 0.3, 1.0)))   # the upper one is 15 cm back
	var r := _synthetic(turret, _gun(0.07))
	assert_gt(float(r["depth"]), MIN_PENETRATION_M)
	assert_almost_eq(float((r["mount"] as Dictionary)["length"]), 0.08, M.CELL_M)
	assert_ne(_fault(r), "")


func test_an_opening_above_the_joint_is_reported_apart_from_it() -> void:
	var gun := _box(Vector3(-0.3, -0.25, -0.3), Vector3(0.3, 0.25, -0.15))   # a shield 15 cm ahead of the turret
	gun.append_array(_box(Vector3(-0.05, -0.08, -0.15), Vector3(0.05, 0.08, 0.1)))   # on a neck that goes in
	var r := _synthetic(_turret(), gun)
	assert_eq(float((r["mount"] as Dictionary)["length"]), 0.0)
	assert_almost_eq(float((r["above"] as Dictionary)["length"]), 0.15, M.CELL_M)
	assert_almost_eq(float((r["below"] as Dictionary)["length"]), 0.15, M.CELL_M)
	assert_almost_eq(float((r["above"] as Dictionary)["height"]), 0.17, 0.01)


func test_a_hole_inside_the_gun_is_not_a_gap_to_the_turret() -> void:
	var gun := _gun(0.1)
	gun.append_array(_box(Vector3(-0.3, -0.2, -0.45), Vector3(0.3, 0.2, -0.4)))   # a sleeve rib 15 cm ahead of the shield
	var r := _synthetic(_turret(), gun)
	assert_eq(float((r["mount"] as Dictionary)["length"]), 0.0)
	assert_eq(_fault(r), "")


# --- survey (printed only) --------------------------------------------------------------------------------------------

## Every T5 gun on every compatible small turret of its faction, printed for the modellers; nothing about these pairs is asserted.
func test_survey_of_the_t5_guns_on_small_turrets() -> void:
	var rules := C.incompatible()
	var n := 0
	for f: String in C.FACTIONS:
		var short := "ax" if f == "axis" else "al"
		var guns := {"light": ["light", ""], "medium": ["medium", ""], "heavy": ["heavy", ""],
			"autocannon": ["light", "Gun_gx_ac_%s5" % short], "howitzer": ["heavy", "Gun_gx_how_%s5" % short]}
		for t in C.parts(_art, f, "turret"):
			var parts: PackedStringArray = str(t["key"]).split("|")
			var turret_model := str(parts[0])
			if turret_model.ends_with("5"):
				continue   # the T5 guns on their own tier's turrets are the seam test's
			for fam: String in guns:
				if not C.turret_gun_ok(rules, t, {"families": [fam]}):
					continue
				var gun_model := "gx_%s_%s5" % [short, guns[fam][0]]
				var tank := GarageBuilder.build_parts({"model": _art.entry(f, "hull", "light", 0)["model"]},
					{"model": turret_model, "part": parts[1]}, {"model": gun_model, "part": guns[fam][1]})
				assert_not_null(tank, "%s %s %s" % [f, t["art_id"], fam])
				if tank == null:
					continue
				var width := (C.node(tank, "Turret") as MeshInstance3D).get_aabb().size.x
				if width < SMALL_TURRET_M:
					var r := M.measure(tank)
					gut.p("survey %s %s turret + %s T5 gun: %s%s" % [f, t["art_id"], fam, _line(r), "" if _fault(r) == "" else "  <-- " + _fault(r)])
					n += 1
				tank.free()
	assert_gt(n, 0)

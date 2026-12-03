extends GutTest
## Faces (slab entry, corner ties), effective armour and the damage curve boundaries, pen table.

var _rules: ArmourRules


func before_each() -> void:
	_rules = ArmourRules.from_dict(JSON.parse_string(
		FileAccess.get_file_as_string("res://tests/fixtures/data_valid/rules/armour.json")))
	# the curve tests below look at the curve alone; the face multipliers have their own tests at the end
	for face: String in ["front", "side", "rear", "roof"]:
		_rules.face_damage_mult[face] = 1.0


func after_each() -> void:
	SimTestUtil.cleanup()


# Box: centre origin, heading 0 (length axis north-south, front = north), 6 long (z -3..3), 3 wide (x -1.5..1.5).
func _box(heading_deg: float = 0.0) -> Obb:
	return Obb.make(Vector2.ZERO, deg_to_rad(heading_deg), 6.0, 3.0)


# --- faces ---------------------------------------------------------------------------------------------------

func test_square_on_front_rear_and_both_sides() -> void:
	var cases := [
		["front", Vector2(0, -10), Vector2(0, 0), Vector2(0, -3)],
		["rear", Vector2(0, 10), Vector2(0, 0), Vector2(0, 3)],
		["side", Vector2(10, 0), Vector2(0, 0), Vector2(1.5, 0)],
		["side", Vector2(-10, 0), Vector2(0, 0), Vector2(-1.5, 0)],
	]
	for c: Array in cases:
		var r := Armour.face_hit(_box(), c[1], c[2])
		assert_true(r["hit"], c[0])
		assert_eq(r["face"], c[0])
		assert_almost_eq(float(r["h"]), 0.0, 1e-9, "square on: h = 0 (%s)" % c[0])
		assert_true((r["point"] as Vector2).is_equal_approx(c[3]), "entry point %s" % c[0])
		assert_false(r["inside"])


func test_faces_follow_the_box_heading() -> void:
	# heading 90: the front points east
	var r := Armour.face_hit(_box(90.0), Vector2(10, 0), Vector2(0, 0))
	assert_eq(r["face"], "front")
	r = Armour.face_hit(_box(90.0), Vector2(0, -10), Vector2(0, 0))
	assert_eq(r["face"], "side")
	r = Armour.face_hit(_box(180.0), Vector2(0, -10), Vector2(0, 0))
	assert_eq(r["face"], "rear", "turned round, the north end is the rear")


func test_oblique_hit_angle() -> void:
	# dir (1, 1)/sqrt2 into the west side (x = -1.5): 45 degrees
	var r := Armour.face_hit(_box(), Vector2(-6.5, -5), Vector2(3.5, 5))
	assert_true(r["hit"])
	assert_eq(r["face"], "side")
	assert_almost_eq(rad_to_deg(float(r["h"])), 45.0, 1e-6)


func test_miss_and_short_segment() -> void:
	assert_false(Armour.face_hit(_box(), Vector2(5, -10), Vector2(5, 10))["hit"], "passes beside")
	assert_false(Armour.face_hit(_box(), Vector2(0, -10), Vector2(0, -5))["hit"], "stops short")


func test_corner_tie_takes_the_face_most_square_to_the_shell() -> void:
	# all pass exactly through the front-right corner (1.5, -3)
	var r := Armour.face_hit(_box(), Vector2(7.5, -6), Vector2(-4.5, 0))        # dir (-2, 1): mostly sideways
	assert_eq(r["face"], "side", "side normal is the more opposite one")
	r = Armour.face_hit(_box(), Vector2(4.5, -9), Vector2(-1.5, 3))              # dir (-1, 2): mostly from the front
	assert_eq(r["face"], "front")
	assert_almost_eq(rad_to_deg(float(r["h"])), rad_to_deg(atan(0.5)), 1e-4)


func test_corner_tie_exactly_45_prefers_front_then_side_over_rear() -> void:
	# a true 45 degree line through the front-right corner (1.5, -3): from (4.5, -6) heading (-1, 1)
	var r := Armour.face_hit(_box(), Vector2(4.5, -6), Vector2(-4.5, 3))
	assert_eq(r["face"], "front", "exact tie front / side -> front")
	assert_almost_eq(rad_to_deg(float(r["h"])), 45.0, 1e-6)
	# rear-right corner (1.5, 3), coming from (4.5, 6) heading (-1, -1)
	r = Armour.face_hit(_box(), Vector2(4.5, 6), Vector2(-4.5, -3))
	assert_eq(r["face"], "side", "exact tie side / rear -> side")


func test_start_inside_uses_most_opposite_normal_and_start_point() -> void:
	var r := Armour.face_hit(_box(), Vector2(0, 0), Vector2(0, -10))
	assert_true(r["hit"])
	assert_true(r["inside"])
	assert_eq(r["t"], 0.0)
	assert_true((r["point"] as Vector2).is_equal_approx(Vector2(0, 0)), "point = segment start")
	assert_eq(r["face"], "rear", "flying north from the middle: the face most opposite is the rear")
	r = Armour.face_hit(_box(), Vector2(0, 0), Vector2(10, 0))
	assert_eq(r["face"], "side")


func test_corner_tie_on_a_rotated_box() -> void:
	# box turned 30 degrees; aim exactly at its front-right corner along a 45 degree line (equal slab entries)
	var box := Obb.make(Vector2(5, -3), deg_to_rad(30), 6.0, 3.0)
	var corner := box.corners()[0]   # front-right
	# approach so that the shell moves against both the front normal and the right normal equally
	var from := corner + (box.forward + box.right).normalized() * 8.0
	var r := Armour.face_hit(box, from, corner + (corner - from).normalized() * 2.0)
	assert_true(r["hit"])
	assert_eq(r["face"], "front", "exact 45 degree corner tie on a rotated box: front before side")
	assert_almost_eq(rad_to_deg(float(r["h"])), 45.0, 1e-3)
	assert_true((r["point"] as Vector2).distance_to(corner) < 1e-3)
	# leaning towards the side normal: side wins
	var from2 := corner + (box.forward * 0.3 + box.right).normalized() * 8.0
	r = Armour.face_hit(box, from2, corner + (corner - from2).normalized() * 2.0)
	assert_eq(r["face"], "side")
	assert_gt(rad_to_deg(float(r["h"])), 0.0)


func test_expected_vs_tank_aims_at_the_hull() -> void:
	var m := SimTestUtil.new_match()
	SimTestUtil.place(m, 0, Vector2(0, 40), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, 0), 180.0)
	var gun: GunDef = m.defs[0].gun
	var shooter := m.state.tanks[0]
	var target := m.state.tanks[1]
	var e := Armour.expected_vs_tank(gun, shooter.pivot(), target, m.rules.armour)
	assert_true(e["hit"])
	assert_eq(e["part"], "hull", "ADR 0015: the hull is the main target, even through the middle of the turret")
	assert_eq(e["face"], "front")
	assert_almost_eq(float(e["h"]), 0.0, 1e-6)
	assert_almost_eq(float(e["distance"]), 39.5 - 3.0, 1e-3, "pivot z 39.5 to the hull front z = 3")
	assert_eq(e["result"], "pen")
	var h := Armour.expected_vs_tank(gun, Vector2(1.2, 40), target, m.rules.armour, "ap", Vector2(1.2, 0))
	assert_eq(h["part"], "hull")
	assert_eq(h["face"], "front")
	var d := Armour.expected(gun, float(h["distance"]), target.def, "front", float(h["h"]), m.rules.armour)
	assert_eq(h["damage"], d["damage"], "same numbers as the per-face query")
	# from behind
	var rear := Armour.expected_vs_tank(gun, Vector2(0, -40), target, m.rules.armour)
	assert_eq(rear["face"], "rear")
	assert_false(Armour.expected_vs_tank(gun, Vector2(30, 40), target, m.rules.armour, "ap", Vector2(30, 0))["hit"], "a miss")
	assert_eq(e["damage"], 80, "100 x the front face multiplier 0.8")
	assert_eq(e["turret_share"], 0.0, "no sim rules given: no share")


func test_expected_vs_tank_reports_the_turret_share_when_given_the_sim_rules() -> void:
	var m := SimTestUtil.new_match({"gun_mut": func(g: Dictionary) -> void: g["dispersion"]["base_deg"] = 3.0})
	SimTestUtil.place(m, 0, Vector2(0, 80), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, 0), 180.0)
	var gun: GunDef = m.defs[0].gun
	var e := Armour.expected_vs_tank(gun, m.state.tanks[0].pivot(), m.state.tanks[1], m.rules.armour, "ap",
			Vector2.INF, m.rules)
	assert_gt(float(e["turret_share"]), 0.0)
	assert_lt(float(e["turret_share"]), 0.5)


func test_expected_per_face_for_the_hud_outline() -> void:
	var m := SimTestUtil.new_match()
	SimTestUtil.place(m, 0, Vector2(0, 40), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, 0), 180.0)
	var gun: GunDef = m.defs[0].gun
	var f := Armour.expected_per_face(gun, m.state.tanks[0].pos, m.state.tanks[1], m.rules.armour)
	assert_eq(f["hull"]["front"]["visible"], true, "the target shows its front to the shooter")
	assert_eq(f["hull"]["rear"]["visible"], false)
	assert_almost_eq(float(f["hull"]["front"]["h"]), 0.0, 1e-6)
	assert_almost_eq(float(f["hull"]["side"]["h"]), PI / 2.0, 1e-6, "side seen edge on")
	assert_eq(f["hull"]["front"]["result"], "pen", "100 mm front, pen ~ 130 at 40 m")
	assert_true(f.has("turret"))
	var c := SimTestUtil.new_match({}, [[0, "t_med"], [1, "t_case"]])
	SimTestUtil.place(c, 1, Vector2(0, 0), 180.0)
	SimTestUtil.place(c, 0, Vector2(0, 40), 0.0)
	var cf := Armour.expected_per_face(c.defs[0].gun, c.state.tanks[0].pos, c.state.tanks[1], c.rules.armour)
	assert_false(cf.has("turret"), "casemate: hull only")


# --- effective armour and the damage curve ---------------------------------------------------------------------

func test_effective_armour_45_degrees_on_vertical_plate() -> void:
	var r := Armour.resolve(1000.0, 100.0, 0.0, deg_to_rad(45), 100.0, _rules, "front")
	assert_almost_eq(float(r["effective_mm"]), 100.0 * sqrt(2.0), 1e-6)
	assert_almost_eq(rad_to_deg(float(r["theta"])), 45.0, 1e-6)


func test_slope_and_angle_combine() -> void:
	var r := Armour.resolve(1000.0, 100.0, deg_to_rad(60), 0.0, 100.0, _rules, "front")
	assert_almost_eq(float(r["effective_mm"]), 200.0, 1e-6, "60 deg slope square on: x2")
	r = Armour.resolve(1000.0, 100.0, deg_to_rad(45), deg_to_rad(45), 100.0, _rules, "front")
	assert_almost_eq(float(r["effective_mm"]), 200.0, 1e-6, "cos45 * cos45 = 0.5")
	assert_almost_eq(rad_to_deg(float(r["theta"])), 60.0, 1e-6)


func test_effective_armour_cap_and_grazing() -> void:
	var r := Armour.resolve(1000.0, 100.0, 0.0, deg_to_rad(89), 100.0, _rules, "front")
	assert_almost_eq(float(r["effective_mm"]), 400.0, 1e-9, "capped at eff_cap_mult * mm")
	r = Armour.resolve(1000.0, 100.0, 0.0, PI / 2.0, 100.0, _rules, "front")
	assert_almost_eq(float(r["effective_mm"]), 400.0, 1e-9, "h = 90: no division by zero")
	r = Armour.resolve(100.0, 100.0, 0.0, deg_to_rad(80), 100.0, _rules, "front")
	assert_almost_eq(float(r["effective_mm"]), 400.0, 1e-9, "100 / cos 80 = 576 -> cap")


func test_curve_pen_boundary() -> void:
	var r := Armour.resolve(100.0, 100.0, 0.0, 0.0, 1000.0, _rules, "front")
	assert_eq(r["result"], "pen", "r = 1 exactly")
	assert_eq(r["damage"], 1000)
	r = Armour.resolve(99.99, 100.0, 0.0, 0.0, 1000.0, _rules, "front")
	assert_eq(r["result"], "partial", "just below r = 1")
	assert_between(int(r["damage"]), 999, 1000)


func test_damage_curve_values_by_penetration_ratio() -> void:
	# ADR 0032: base 1000, armour 100 mm square on, so r = pen / 100; face multipliers are 1 here
	var cases := [[100.0, 1.0, "pen"], [95.0, 0.95, "partial"], [90.0, 0.9, "partial"], [85.0, 0.8, "partial"],
		[80.0, 0.7, "partial"], [75.0, 0.55, "partial"], [70.0, 0.4, "partial"], [69.0, 0.1, "chip"], [10.0, 0.1, "chip"]]
	for c: Array in cases:
		var r := Armour.resolve(float(c[0]), 100.0, 0.0, 0.0, 1000.0, _rules, "front")
		assert_eq(r["result"], c[2], "r = %s" % c[0])
		assert_eq(r["damage"], roundi(1000.0 * float(c[1])), "r = %s: mult %s" % [c[0], c[1]])
	# the multiplier itself, before the face multiplier
	for pair: Array in [[1.0, 1.0], [0.95, 0.95], [0.9, 0.9], [0.85, 0.8], [0.8, 0.7], [0.75, 0.55], [0.7, 0.4]]:
		assert_almost_eq(_rules.curve_mult(float(pair[0])), float(pair[1]), 1e-9, "curve at r %s" % pair[0])
	assert_eq(_rules.curve_mult(0.69), -1.0, "below the last point there is no curve value (a chip)")
	assert_eq(_rules.curve_mult(1.5), 1.0, "above 1 the curve is 1")
	assert_almost_eq(_rules.curve_r_min(), 0.7, 1e-12)


func test_curve_break_points_are_exact() -> void:
	# at a break point the value is the point's; one hair below the last point it is a chip
	assert_eq(Armour.resolve(70.0, 100.0, 0.0, 0.0, 1000.0, _rules, "front")["damage"], 400, "r = 0.7 exactly: 40 %")
	var chip := Armour.resolve(69.999, 100.0, 0.0, 0.0, 1000.0, _rules, "front")
	assert_eq(chip["result"], "chip", "just below 0.7")
	assert_eq(chip["damage"], 100, "chip_mult 0.10")
	assert_almost_eq(float(Armour.resolve(80.0, 100.0, 0.0, 0.0, 1000.0, _rules, "front")["r"]), 0.8, 1e-12)
	# continuous: just under a break point is within a hair of its value
	assert_between(int(Armour.resolve(89.999, 100.0, 0.0, 0.0, 1000.0, _rules, "front")["damage"]), 899, 900)
	assert_between(int(Armour.resolve(79.999, 100.0, 0.0, 0.0, 1000.0, _rules, "front")["damage"]), 699, 700)


func test_the_damage_curve_is_data() -> void:
	var rules := ArmourRules.from_dict(JSON.parse_string(
		FileAccess.get_file_as_string("res://tests/fixtures/data_valid/rules/armour.json")))
	for face: String in ["front", "side", "rear", "roof"]:
		rules.face_damage_mult[face] = 1.0
	rules.damage_curve.assign([[1.0, 1.0], [0.5, 0.2]])
	var r := Armour.resolve(75.0, 100.0, 0.0, 0.0, 1000.0, rules, "front")
	assert_eq(r["damage"], 600, "a two-point curve is the straight line 0.2 .. 1: 0.6 at r 0.75")
	assert_eq(Armour.resolve(49.0, 100.0, 0.0, 0.0, 1000.0, rules, "front")["result"], "chip")


func test_curve_ricochet_angle_and_overmatch() -> void:
	# vertical 100 mm plate; pen 200 < overmatch 3 x 100
	var r := Armour.resolve(200.0, 100.0, 0.0, deg_to_rad(69.9), 1000.0, _rules, "front")
	assert_ne(r["result"], "ricochet", "below the ricochet angle")
	r = Armour.resolve(200.0, 100.0, 0.0, deg_to_rad(70.1), 1000.0, _rules, "front")
	assert_eq(r["result"], "ricochet", "above the ricochet angle")
	assert_eq(r["damage"], 0, "ricochet_damage_mult 0")
	r = Armour.resolve(299.9, 100.0, 0.0, deg_to_rad(75), 1000.0, _rules, "front")
	assert_eq(r["result"], "ricochet", "pen just below overmatch_ratio x mm")
	r = Armour.resolve(300.0, 100.0, 0.0, deg_to_rad(75), 1000.0, _rules, "front")
	assert_ne(r["result"], "ricochet", "pen = overmatch_ratio x mm overmatches")
	assert_eq(r["result"], "partial", "300 / 386 = 0.78")


func test_ricochet_uses_slope_in_theta() -> void:
	# h = 0 but a 75 deg slope: theta = 75 > 70
	var r := Armour.resolve(100.0, 100.0, deg_to_rad(75), 0.0, 1000.0, _rules, "front")
	assert_eq(r["result"], "ricochet")


# --- flat gun pen and the HUD query (ADR 0045) --------------------------------------------------------------

func test_pen_is_one_flat_number() -> void:
	var m := SimTestUtil.new_match()
	var gun: GunDef = m.defs[0].gun
	assert_eq(gun.pen_of(), 140.0)
	assert_eq(gun.pen_of("he"), 0.0, "ammo the gun does not have")
	gun.pen_mult = 1.1
	assert_almost_eq(gun.pen_of(), 154.0, 1e-9, "the balance knob still scales it")


func test_expected_matches_resolve() -> void:
	var m := SimTestUtil.new_match()
	var gun: GunDef = m.defs[0].gun
	gun.pen_mult = 100.0 / 140.0   # (flat pen, ADR 0045: the knob picks the pen, the distance does not matter)
	var e := Armour.expected(gun, 100.0, m.defs[1], "front", 0.0, m.rules.armour)
	assert_eq(e["result"], "pen", "pen 100 vs 100 mm, square on")
	assert_eq(Armour.expected(gun, 5.0, m.defs[1], "front", 0.0, m.rules.armour)["result"], "pen", "the same at 5 m")
	gun.pen_mult = 50.0 / 140.0
	var e2 := Armour.expected(gun, 200.0, m.defs[1], "front", 0.0, m.rules.armour)
	assert_eq(e2["result"], "chip", "pen 50 vs 100 mm: r = 0.5, below the last curve point 0.7")
	gun.pen_mult = 100.0 / 140.0
	var e2c := Armour.expected(gun, 100.0, m.defs[1], "front", deg_to_rad(20), m.rules.armour)
	assert_eq(e2c["result"], "partial", "pen 100 vs 100 / cos 20 = 106 mm: r = 0.94")
	gun.pen_mult = 50.0 / 140.0
	var e2b := Armour.expected(gun, 200.0, m.defs[1], "front", deg_to_rad(30), m.rules.armour)
	assert_eq(e2b["result"], "chip", "pen 50 vs 100 / cos 30 = 115 mm: r = 0.43")
	gun.pen_mult = 1.0
	var e3 := Armour.expected(gun, 0.0, m.defs[1], "rear", deg_to_rad(60), m.rules.armour)
	assert_eq(e3["result"], "pen", "rear 20 mm")


# --- 3D box entry: sides and roof (ADR 0020) -------------------------------------------------------------------
# Box: footprint of _box() (z -3..3, x -1.5..1.5), heights 0 .. 2.

func test_box_hit_sides_keep_the_horizontal_rules() -> void:
	var cases := [
		["front", Vector3(0, 1, -10), Vector3(0, 1, 0), Vector3(0, 1, -3)],
		["rear", Vector3(0, 1, 10), Vector3(0, 1, 0), Vector3(0, 1, 3)],
		["side", Vector3(10, 1, 0), Vector3(0, 1, 0), Vector3(1.5, 1, 0)],
	]
	for c: Array in cases:
		var r := Armour.box_hit(_box(), 0.0, 2.0, c[1], c[2])
		assert_true(r["hit"], c[0])
		assert_eq(r["face"], c[0])
		assert_almost_eq(float(r["h"]), 0.0, 1e-9)
		assert_true((r["point"] as Vector3).is_equal_approx(c[3]), "entry point %s" % c[0])
	# a descending shot at the front still reports the horizontal angle (0), not the pitch
	var d := Armour.box_hit(_box(), 0.0, 2.0, Vector3(0, 1.5, -10), Vector3(0, 0.9, -2))
	assert_eq(d["face"], "front")
	assert_almost_eq(float(d["h"]), 0.0, 1e-9)


func test_box_hit_roof_when_the_segment_comes_down_through_the_top() -> void:
	# 45 degrees down onto the middle of the roof: enters at z = -1 (height 2), 45 deg from the vertical
	var r := Armour.box_hit(_box(), 0.0, 2.0, Vector3(0, 4, -3), Vector3(0, 0, 1))
	assert_true(r["hit"])
	assert_eq(r["face"], "roof")
	assert_almost_eq(rad_to_deg(float(r["h"])), 45.0, 1e-6, "angle from the vertical")
	assert_lt((r["point"] as Vector3).distance_to(Vector3(0, 2, -1)), 1e-4, "entry on the roof plane (to within the height tolerance)")
	# straight down: square on the roof
	r = Armour.box_hit(_box(), 0.0, 2.0, Vector3(0, 5, 0), Vector3(0, -1, 0))
	assert_eq(r["face"], "roof")
	assert_almost_eq(float(r["h"]), 0.0, 1e-9)
	# nearly flat, just coming down onto the roof edge: roof, close to 90 degrees from the vertical
	r = Armour.box_hit(_box(), 0.0, 2.0, Vector3(0, 2.1, -10), Vector3(0, 1.9, 10))
	assert_eq(r["face"], "roof")
	assert_gt(rad_to_deg(float(r["h"])), 89.0)


func test_box_hit_roof_edge_and_corner_ties() -> void:
	# exactly through the front top edge (z = -3, height 2) at 45 degrees down: front and roof tie, equally opposite
	# normals -> the order front, side, rear, roof gives the front
	var r := Armour.box_hit(_box(), 0.0, 2.0, Vector3(0, 5, -6), Vector3(0, 2, -3))
	assert_eq(r["face"], "front", "equal dots: front before roof")
	# steeper than 45: the roof normal is more opposite
	r = Armour.box_hit(_box(), 0.0, 2.0, Vector3(0, 5, -4), Vector3(0, 2, -3))
	assert_eq(r["face"], "roof")
	# flatter than 45: the front
	r = Armour.box_hit(_box(), 0.0, 2.0, Vector3(0, 3, -9), Vector3(0, 2, -3))
	assert_eq(r["face"], "front")
	# exactly at the box top height and flat: inside the closed box, a side hit
	r = Armour.box_hit(_box(), 0.0, 2.0, Vector3(0, 2, -10), Vector3(0, 2, 0))
	assert_true(r["hit"], "a flat segment exactly at the top height is inside the closed box")
	assert_eq(r["face"], "front")
	r = Armour.box_hit(_box(), 0.0, 2.0, Vector3(0, 2.0001, -10), Vector3(0, 2.0001, 0))
	assert_false(r["hit"], "just above the top: passes over")


func test_box_hit_misses_inside_start_and_rising() -> void:
	assert_false(Armour.box_hit(_box(), 0.0, 2.0, Vector3(5, 1, -10), Vector3(5, 1, 10))["hit"])
	assert_false(Armour.box_hit(_box(), 0.0, 2.0, Vector3(0, 1, -10), Vector3(0, 1, -5))["hit"], "stops short")
	var r := Armour.box_hit(_box(), 0.0, 2.0, Vector3(0, 1, 0), Vector3(0, 1, -10))
	assert_true(r["inside"])
	assert_eq(r["face"], "rear", "starts inside, flying north: the most opposite normal")
	# a segment rising into the underside of the box never reports the roof
	r = Armour.box_hit(_box(), 1.0, 2.0, Vector3(0, 0, 0.0), Vector3(0, 3, 0.5))
	assert_true(r["hit"])
	assert_ne(r["face"], "roof")


# --- face damage multiplier (ADR 0006 amendment) ----------------------------------------------------------------

func test_face_damage_mult_scales_the_damage_after_the_curve() -> void:
	var real := ArmourRules.from_dict(JSON.parse_string(
		FileAccess.get_file_as_string("res://tests/fixtures/data_valid/rules/armour.json")))
	var cases := {"front": 0.8, "side": 1.15, "rear": 1.15, "roof": 1.15}
	for face: String in cases:
		assert_almost_eq(real.face_mult(face, 0.0), float(cases[face]), 1e-12)
		var r := Armour.resolve(1000.0, 100.0, 0.0, 0.0, 100.0, real, face)
		assert_eq(r["result"], "pen")
		assert_eq(r["damage"], roundi(100.0 * float(cases[face])), "pen on the %s face" % face)
		assert_almost_eq(float(r["face_mult"]), float(cases[face]), 1e-12, "the multiplier is in the result")
	# after the partial curve: r = 0.8 -> curve value 0.7 of 1000, times 1.15 on the side
	var side := Armour.resolve(80.0, 100.0, 0.0, 0.0, 1000.0, real, "side")
	assert_eq(side["result"], "partial")
	assert_eq(side["damage"], roundi(1000.0 * 0.7 * 1.15))
	var front := Armour.resolve(80.0, 100.0, 0.0, 0.0, 1000.0, real, "front")
	assert_eq(front["damage"], roundi(1000.0 * 0.7 * 0.8))
	# a ricochet stays 0 whatever the face
	var ric := Armour.resolve(100.0, 100.0, 0.0, deg_to_rad(80), 1000.0, real, "side")
	assert_eq(ric["result"], "ricochet")
	assert_eq(ric["damage"], 0)
	# expected() (bots, HUD) includes it: one armour model
	var m := SimTestUtil.new_match()
	var gun: GunDef = m.defs[0].gun
	var e_front := Armour.expected(gun, 0.0, m.defs[1], "front", 0.0, m.rules.armour)
	var e_side := Armour.expected(gun, 0.0, m.defs[1], "side", 0.0, m.rules.armour)
	assert_eq(e_front["damage"], 80)
	assert_eq(e_side["damage"], 115)


func test_live_data_face_multipliers_are_davids_numbers() -> void:
	# ADR 0052 (David 2026-12-03): front 100 %, side 120 %, rear 150 %, roof 115 %; the other tests use the fixture's numbers
	var live := ArmourRules.from_dict(JSON.parse_string(
		FileAccess.get_file_as_string("res://data/rules/armour.json")))
	var cases := {"front": 1.0, "side": 1.2, "rear": 1.5, "roof": 1.15}
	for face: String in cases:
		assert_almost_eq(live.face_mult(face, 0.0), float(cases[face]), 1e-12, "%s square on" % face)
		var r := Armour.resolve(1000.0, 100.0, 0.0, 0.0, 100.0, live, face)
		assert_eq(r["damage"], roundi(100.0 * float(cases[face])), "pen on the %s face" % face)
	# a glancing side / rear hit counts as front (exactly at the border too)
	for face: String in ["side", "rear"]:
		assert_almost_eq(live.face_mult(face, live.face_bonus_max_angle_rad - 0.001), float(cases[face]), 1e-12)
		assert_almost_eq(live.face_mult(face, live.face_bonus_max_angle_rad), 1.0, 1e-12, "%s at the border: front" % face)
		assert_almost_eq(live.face_mult(face, deg_to_rad(80.0)), 1.0, 1e-12, "%s glancing: front" % face)


func test_side_and_rear_bonus_only_below_the_face_bonus_angle() -> void:
	var real := ArmourRules.from_dict(JSON.parse_string(
		FileAccess.get_file_as_string("res://tests/fixtures/data_valid/rules/armour.json")))
	assert_almost_eq(real.face_bonus_max_angle_rad, deg_to_rad(45.0), 1e-12)
	for face: String in ["side", "rear"]:
		assert_almost_eq(real.face_mult(face, deg_to_rad(44.99)), 1.15, 1e-12, "%s just below 45: the bonus" % face)
		assert_almost_eq(real.face_mult(face, deg_to_rad(45.0)), 0.8, 1e-12, "%s at exactly 45: counts like front" % face)
		assert_almost_eq(real.face_mult(face, deg_to_rad(80.0)), 0.8, 1e-12, "%s glancing: front multiplier" % face)
		assert_almost_eq(real.face_mult(face, 0.0), 1.15, 1e-12, "%s square on" % face)
	assert_almost_eq(real.face_mult("front", 0.0), 0.8, 1e-12)
	assert_almost_eq(real.face_mult("front", deg_to_rad(60.0)), 0.8, 1e-12, "front is always the front multiplier")
	for h in [0.0, 45.0, 85.0, 90.0]:
		assert_almost_eq(real.face_mult("roof", deg_to_rad(h)), 1.15, 1e-12, "the roof keeps its bonus at %s deg" % h)
	# through resolve: a side pen at 30 deg gets 1.15, at 60 deg 0.8 (pen 1000 vs 100 mm: always a pen)
	var square := Armour.resolve(1000.0, 100.0, 0.0, deg_to_rad(30), 100.0, real, "side")
	assert_eq(square["result"], "pen")
	assert_eq(square["damage"], 115)
	var glancing := Armour.resolve(1000.0, 100.0, 0.0, deg_to_rad(60), 100.0, real, "side")
	assert_eq(glancing["result"], "pen")
	assert_eq(glancing["damage"], 80)
	assert_eq(Armour.resolve(1000.0, 100.0, 0.0, deg_to_rad(60), 100.0, real, "rear")["damage"], 80)
	# the roof: a steep arc (h from the vertical, here 85 deg for a shallow shot) still pays 1.15
	assert_eq(Armour.resolve(1000.0, 10.0, 0.0, deg_to_rad(40), 100.0, real, "roof")["damage"], 115)


func test_expected_and_per_face_use_the_angle_rule() -> void:
	var m := SimTestUtil.new_match()
	var gun: GunDef = m.defs[0].gun
	var square := Armour.expected(gun, 0.0, m.defs[1], "side", deg_to_rad(20), m.rules.armour)
	var glancing := Armour.expected(gun, 0.0, m.defs[1], "side", deg_to_rad(50), m.rules.armour)
	assert_eq(square["damage"], 115)
	assert_eq(glancing["damage"], 80, "the HUD / bot number follows the sim rule")
	assert_almost_eq(float(glancing["face_mult"]), 0.8, 1e-12)
	# the same numbers through the sim's own hit: expected() == resolve() with the same inputs
	var plate := m.defs[1].plate("side")
	var direct := Armour.resolve(gun.pen_of(), plate.x, plate.y, deg_to_rad(50), gun.base_damage(), m.rules.armour, "side")
	assert_eq(glancing["damage"], direct["damage"])


# --- HE (ADR 0032) -------------------------------------------------------------------------------------------------

func _he_rules() -> ArmourRules:
	var rules := ArmourRules.from_dict(JSON.parse_string(
		FileAccess.get_file_as_string("res://tests/fixtures/data_valid/rules/armour.json")))
	for face: String in ["front", "side", "rear", "roof"]:
		rules.face_damage_mult[face] = 1.0
	return rules


func test_he_pens_thin_plate_for_full_damage() -> void:
	var rules := _he_rules()
	var r := Armour.resolve(50.0, 30.0, 0.0, 0.0, 200.0, rules, "side", "he")
	assert_eq(r["result"], "pen", "HE pen 50 vs a 30 mm side")
	assert_eq(r["damage"], 200)
	r = Armour.resolve(50.0, 50.0, 0.0, 0.0, 200.0, rules, "side", "he")
	assert_eq(r["result"], "pen", "r = 1 exactly")
	assert_eq(r["damage"], 200)


func test_he_uses_the_curve_above_the_floor() -> void:
	var rules := _he_rules()
	# 100 mm square on, base 1000: r 0.85 -> curve 0.8
	var r := Armour.resolve(85.0, 100.0, 0.0, 0.0, 1000.0, rules, "front", "he")
	assert_eq(r["result"], "partial")
	assert_eq(r["damage"], 800)
	assert_eq(Armour.resolve(95.0, 100.0, 0.0, 0.0, 1000.0, rules, "front", "he")["damage"], 950)
	assert_eq(Armour.resolve(70.0, 100.0, 0.0, 0.0, 1000.0, rules, "front", "he")["damage"], 400, "r = 0.7: the curve's 0.4")
	# the effective armour counts: 60 mm at 60 deg = 120 mm eff, pen 90 -> r 0.75 -> 0.55
	r = Armour.resolve(90.0, 60.0, 0.0, deg_to_rad(60), 1000.0, rules, "front", "he")
	assert_almost_eq(float(r["effective_mm"]), 120.0, 1e-9)
	assert_eq(r["damage"], 550)


func test_he_floor_below_the_last_curve_point() -> void:
	var rules := _he_rules()
	assert_almost_eq(rules.he_min_mult, 0.30, 1e-12)
	# r = 0.69: the curve has ended; HE does the floor, never the chip (0.10)
	var r := Armour.resolve(69.0, 100.0, 0.0, 0.0, 1000.0, rules, "front", "he")
	assert_eq(r["result"], "partial", "HE never chips")
	assert_eq(r["damage"], 300)
	r = Armour.resolve(1.0, 300.0, 0.0, 0.0, 1000.0, rules, "front", "he")
	assert_eq(r["result"], "partial")
	assert_eq(r["damage"], 300, "a hopeless r is still 30 %")
	# AP at the same r is a chip
	assert_eq(Armour.resolve(69.0, 100.0, 0.0, 0.0, 1000.0, rules, "front", "ap")["result"], "chip")
	# the floor is data: a floor below the curve's own value at r 0.7 does not lower the curve
	rules.he_min_mult = 0.5
	assert_eq(Armour.resolve(70.0, 100.0, 0.0, 0.0, 1000.0, rules, "front", "he")["damage"], 500, "max(curve 0.4, floor 0.5)")
	assert_eq(Armour.resolve(95.0, 100.0, 0.0, 0.0, 1000.0, rules, "front", "he")["damage"], 950)


func test_he_never_ricochets() -> void:
	var rules := _he_rules()
	var ap := Armour.resolve(50.0, 100.0, 0.0, deg_to_rad(80), 200.0, rules, "side", "ap")
	assert_eq(ap["result"], "ricochet", "the same grazing shot as AP bounces")
	var he := Armour.resolve(50.0, 100.0, 0.0, deg_to_rad(80), 200.0, rules, "side", "he")
	assert_ne(he["result"], "ricochet", "HE bursts on impact")
	assert_eq(he["result"], "partial", "not a chip either")
	# the eff cap (4 x mm) bounds the armour term: 100 mm at 80 deg = 400, r = 0.125 -> the 30 % floor
	assert_almost_eq(float(he["effective_mm"]), 400.0, 1e-9)
	assert_eq(he["damage"], 60)
	# a steep angle with a pen above the plate: a plain pen
	var steep := Armour.resolve(500.0, 100.0, 0.0, deg_to_rad(85), 200.0, rules, "side", "he")
	assert_eq(steep["result"], "pen")


func test_he_face_multiplier_comes_after_the_curve() -> void:
	var real := ArmourRules.from_dict(JSON.parse_string(
		FileAccess.get_file_as_string("res://tests/fixtures/data_valid/rules/armour.json")))
	var r := Armour.resolve(85.0, 100.0, 0.0, 0.0, 1000.0, real, "side", "he")
	assert_eq(r["damage"], roundi(1000.0 * 0.8 * 1.15), "square on the side: bonus")
	r = Armour.resolve(50.0, 100.0, 0.0, deg_to_rad(60), 1000.0, real, "side", "he")
	# 100 mm at 60 deg = 200 mm eff, r = 0.25: the floor 0.3; the glancing side counts as front (0.8)
	assert_eq(r["damage"], roundi(1000.0 * 0.3 * 0.8))


func test_expected_for_an_he_gun_gives_the_resolve_number() -> void:
	var m := SimTestUtil.new_match()
	var gun: GunDef = m.defs[0].gun
	var he := GunDef.AmmoDef.new()
	he.pen = 50.0
	he.damage_mult = 1.0
	gun.ammo["he"] = he
	gun.default_ammo = "he"
	var thick := m.defs[1]
	var plate := thick.plate("front")
	var e := Armour.expected(gun, 40.0, thick, "front", 0.0, m.rules.armour)
	var direct := Armour.resolve(50.0, plate.x, plate.y, 0.0, gun.base_damage("he"), m.rules.armour, "front", "he")
	assert_eq(e["damage"], direct["damage"])
	assert_eq(e["result"], direct["result"])
	assert_eq(Armour.expected(gun, 40.0, thick, "front", 0.0, m.rules.armour, "he")["damage"], direct["damage"])


# --- HEAT ----------------------------------------------------------------------------------------------------------

func test_heat_ricochet_uses_its_own_angle() -> void:
	var rules := ArmourRules.from_dict(JSON.parse_string(
		FileAccess.get_file_as_string("res://tests/fixtures/data_valid/rules/armour.json")))
	rules.heat_ricochet_rad = deg_to_rad(60.0)
	var ap := Armour.resolve(100.0, 100.0, 0.0, deg_to_rad(65), 100.0, rules, "front", "ap")
	assert_ne(ap["result"], "ricochet", "AP ricochets only above 70")
	var heat := Armour.resolve(100.0, 100.0, 0.0, deg_to_rad(65), 100.0, rules, "front", "heat")
	assert_eq(heat["result"], "ricochet", "HEAT above its own 60")
	var over := Armour.resolve(300.0, 100.0, 0.0, deg_to_rad(65), 100.0, rules, "front", "heat")
	assert_ne(over["result"], "ricochet", "overmatch as for AP")

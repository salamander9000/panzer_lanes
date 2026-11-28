extends GutTest
## Faces (slab entry, corner ties), effective armour and the damage curve boundaries, pen table.

var _rules: ArmourRules


func before_each() -> void:
	_rules = ArmourRules.from_dict(JSON.parse_string(
		FileAccess.get_file_as_string("res://tests/fixtures/data_valid/rules/armour.json")))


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


func test_expected_vs_tank_aims_at_the_hull_unless_hull_down() -> void:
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
	var d := Armour.expected(gun, float(h["distance"]), target.def, "hull", "front", float(h["h"]), m.rules.armour)
	assert_eq(h["damage"], d["damage"], "same numbers as the per-face query")
	# hull-down: the shooter aims at the turret, so the turret plates count
	var t := Armour.expected_vs_tank(gun, shooter.pivot(), target, m.rules.armour, "ap", Vector2.INF, true)
	assert_eq(t["part"], "turret")
	assert_eq(t["face"], "front")
	assert_almost_eq(float(t["distance"]), 39.5 - 1.5, 1e-3, "pivot z 39.5 to the turret front z = 1.5")
	# from behind
	var rear := Armour.expected_vs_tank(gun, Vector2(0, -40), target, m.rules.armour)
	assert_eq(rear["face"], "rear")
	assert_false(Armour.expected_vs_tank(gun, Vector2(30, 40), target, m.rules.armour, "ap", Vector2(30, 0))["hit"], "a miss")
	assert_eq(e["damage"], 100)
	assert_eq(e["turret_share"], 0.0, "no sim rules given: no share")


func test_expected_vs_tank_reports_the_turret_share_when_given_the_sim_rules() -> void:
	var m := SimTestUtil.new_match({"gun_mut": func(g: Dictionary) -> void: g["dispersion"]["base_deg"] = 3.0})
	SimTestUtil.place(m, 0, Vector2(0, 80), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, 0), 180.0)
	var gun: GunDef = m.defs[0].gun
	var e := Armour.expected_vs_tank(gun, m.state.tanks[0].pivot(), m.state.tanks[1], m.rules.armour, "ap",
			Vector2.INF, false, m.rules)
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
	var r := Armour.resolve(1000.0, 100.0, 0.0, deg_to_rad(45), 100.0, _rules)
	assert_almost_eq(float(r["effective_mm"]), 100.0 * sqrt(2.0), 1e-6)
	assert_almost_eq(rad_to_deg(float(r["theta"])), 45.0, 1e-6)


func test_slope_and_angle_combine() -> void:
	var r := Armour.resolve(1000.0, 100.0, deg_to_rad(60), 0.0, 100.0, _rules)
	assert_almost_eq(float(r["effective_mm"]), 200.0, 1e-6, "60 deg slope square on: x2")
	r = Armour.resolve(1000.0, 100.0, deg_to_rad(45), deg_to_rad(45), 100.0, _rules)
	assert_almost_eq(float(r["effective_mm"]), 200.0, 1e-6, "cos45 * cos45 = 0.5")
	assert_almost_eq(rad_to_deg(float(r["theta"])), 60.0, 1e-6)


func test_effective_armour_cap_and_grazing() -> void:
	var r := Armour.resolve(1000.0, 100.0, 0.0, deg_to_rad(89), 100.0, _rules)
	assert_almost_eq(float(r["effective_mm"]), 400.0, 1e-9, "capped at eff_cap_mult * mm")
	r = Armour.resolve(1000.0, 100.0, 0.0, PI / 2.0, 100.0, _rules)
	assert_almost_eq(float(r["effective_mm"]), 400.0, 1e-9, "h = 90: no division by zero")
	r = Armour.resolve(100.0, 100.0, 0.0, deg_to_rad(80), 100.0, _rules)
	assert_almost_eq(float(r["effective_mm"]), 400.0, 1e-9, "100 / cos 80 = 576 -> cap")


func test_curve_pen_boundary() -> void:
	var r := Armour.resolve(100.0, 100.0, 0.0, 0.0, 1000.0, _rules)
	assert_eq(r["result"], "pen", "r = 1 exactly")
	assert_eq(r["damage"], 1000)
	r = Armour.resolve(99.99, 100.0, 0.0, 0.0, 1000.0, _rules)
	assert_eq(r["result"], "partial", "just below r = 1")
	assert_between(int(r["damage"]), 990, 1000)


func test_curve_partial_chip_boundary_and_lerp() -> void:
	var r := Armour.resolve(60.0, 100.0, 0.0, 0.0, 1000.0, _rules)
	assert_eq(r["result"], "partial", "r = 0.6 exactly")
	assert_eq(r["damage"], 250, "lowest partial = partial_min_mult")
	r = Armour.resolve(59.99, 100.0, 0.0, 0.0, 1000.0, _rules)
	assert_eq(r["result"], "chip", "just below r = 0.6")
	assert_eq(r["damage"], 50, "chip_mult 0.05")
	r = Armour.resolve(80.0, 100.0, 0.0, 0.0, 1000.0, _rules)
	assert_eq(r["damage"], 625, "r = 0.8: halfway 0.25..1")
	assert_almost_eq(float(r["r"]), 0.8, 1e-12)


func test_curve_ricochet_angle_and_overmatch() -> void:
	# vertical 100 mm plate; pen 200 < overmatch 3 x 100
	var r := Armour.resolve(200.0, 100.0, 0.0, deg_to_rad(69.9), 1000.0, _rules)
	assert_ne(r["result"], "ricochet", "below the ricochet angle")
	r = Armour.resolve(200.0, 100.0, 0.0, deg_to_rad(70.1), 1000.0, _rules)
	assert_eq(r["result"], "ricochet", "above the ricochet angle")
	assert_eq(r["damage"], 0, "ricochet_damage_mult 0")
	r = Armour.resolve(299.9, 100.0, 0.0, deg_to_rad(75), 1000.0, _rules)
	assert_eq(r["result"], "ricochet", "pen just below overmatch_ratio x mm")
	r = Armour.resolve(300.0, 100.0, 0.0, deg_to_rad(75), 1000.0, _rules)
	assert_ne(r["result"], "ricochet", "pen = overmatch_ratio x mm overmatches")
	assert_eq(r["result"], "partial", "300 / 386 = 0.78")


func test_ricochet_uses_slope_in_theta() -> void:
	# h = 0 but a 75 deg slope: theta = 75 > 70
	var r := Armour.resolve(100.0, 100.0, deg_to_rad(75), 0.0, 1000.0, _rules)
	assert_eq(r["result"], "ricochet")


# --- gun pen table and the HUD query -------------------------------------------------------------------------

func test_pen_at_is_piecewise_linear_and_clamped() -> void:
	var m := SimTestUtil.new_match()
	var gun: GunDef = m.defs[0].gun
	assert_eq(gun.pen_at(0.0), 150.0)
	assert_eq(gun.pen_at(100.0), 100.0)
	assert_almost_eq(gun.pen_at(50.0), 125.0, 1e-9)
	assert_almost_eq(gun.pen_at(150.0), 75.0, 1e-9)
	assert_eq(gun.pen_at(-5.0), 150.0, "clamped below")
	assert_eq(gun.pen_at(1000.0), 50.0, "clamped above")
	assert_eq(gun.pen_at(10.0, "he"), 0.0, "ammo the gun does not have")


func test_expected_matches_resolve() -> void:
	var m := SimTestUtil.new_match()
	var gun: GunDef = m.defs[0].gun
	var e := Armour.expected(gun, 100.0, m.defs[1], "hull", "front", 0.0, m.rules.armour)
	assert_eq(e["result"], "pen", "pen 100 vs 100 mm at 100 m, square on")
	var e2 := Armour.expected(gun, 200.0, m.defs[1], "hull", "front", 0.0, m.rules.armour)
	assert_eq(e2["result"], "chip", "pen 50 vs 100 mm: r = 0.5")
	var e3 := Armour.expected(gun, 0.0, m.defs[1], "hull", "rear", deg_to_rad(60), m.rules.armour)
	assert_eq(e3["result"], "pen", "rear 20 mm")

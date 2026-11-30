extends GutTest
## The sloped hull hit volume (sandbox feedback 2026-11-30, design/specs/tank_combat.md "Sandbox feedback"): the hull box with a
## front / rear end that leans back from a height (`shape.hull.front_inset_from_m` / `front_top_inset_m` / `rear_*`).
## `Armour.box_hit` with the extra parameters, `Shells.tank_hit`, `TankDef.hull_profile`, and the real m4_75 / pz4g / pz4h values.
## Test tank `t_med` (sim_test_util): hull 6 x 3 x 1.5 m, turret 2 x 2 from 1.5 to 2.2 m, pivot 0.5 ahead; here with the front
## leaning from 0.5 m (1.0 m back at the top: 1 m back per metre of height) and the rear from 0.9 m (0.6 m back at the top).

const HULL_H: float = 1.5
const FRONT_FROM: float = 0.5
const FRONT_TOP: float = 1.0
const REAR_FROM: float = 0.9
const REAR_TOP: float = 0.6


func after_each() -> void:
	SimTestUtil.cleanup()


func _tank_with(insets: bool) -> TankState:
	var opts := {"tank_mut": func(id: String, d: Dictionary) -> void:
		if id == "t_med" and insets:
			d["shape"]["hull"].merge({"front_inset_from_m": FRONT_FROM, "front_top_inset_m": FRONT_TOP,
				"rear_inset_from_m": REAR_FROM, "rear_top_inset_m": REAR_TOP})}
	var m := SimTestUtil.new_match(opts)
	SimTestUtil.place(m, 1, Vector2.ZERO, 0.0)
	return m.state.tanks[1]


## Point on the hull axis `u` metres ahead of the hull centre (negative = behind), `x` to the right, at height `y`.
func _pt(tank: TankState, u: float, y: float, v: float = 0.0) -> Vector3:
	var o := tank.hull_obb()
	var p := tank.pos + o.forward * u + o.right * v
	return Vector3(p.x, y, p.y)


func _u_of(tank: TankState, p: Vector3) -> float:
	var o := tank.hull_obb()
	return (Vector2(p.x, p.z) - tank.pos).dot(o.forward)


# --- TankDef: fields and the profile ------------------------------------------------------------------------------

func test_def_carries_the_insets_and_defaults_to_the_plain_box() -> void:
	var plain := _tank_with(false).def
	assert_eq([plain.hull_front_inset_from_m, plain.hull_front_top_inset_m, plain.hull_rear_inset_from_m,
		plain.hull_rear_top_inset_m], [0.0, 0.0, 0.0, 0.0])
	var d := _tank_with(true).def
	assert_eq([d.hull_front_inset_from_m, d.hull_front_top_inset_m, d.hull_rear_inset_from_m, d.hull_rear_top_inset_m],
		[FRONT_FROM, FRONT_TOP, REAR_FROM, REAR_TOP])


func test_hull_profile_is_the_side_polygon_counter_clockwise() -> void:
	var plain := _tank_with(false).def.hull_profile()
	assert_eq(plain, PackedVector2Array([Vector2(-3, 0), Vector2(3, 0), Vector2(3, 1.5), Vector2(-3, 1.5)]), "rectangle")
	var p := _tank_with(true).def.hull_profile()
	assert_eq(p.size(), 6)
	var expected := PackedVector2Array([Vector2(-3, 0), Vector2(3, 0), Vector2(3, FRONT_FROM), Vector2(3 - FRONT_TOP, HULL_H),
		Vector2(-3 + REAR_TOP, HULL_H), Vector2(-3, REAR_FROM)])
	for i in 6:
		assert_almost_eq(p[i].x, expected[i].x, 1e-6, "u of point %d" % i)
		assert_almost_eq(p[i].y, expected[i].y, 1e-6, "y of point %d" % i)
	# counter-clockwise: positive area (shoelace)
	var area := 0.0
	for i in p.size():
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		area += a.x * b.y - b.x * a.y
	assert_gt(area, 0.0)
	assert_almost_eq(0.5 * area, 6.0 * HULL_H - 0.5 * FRONT_TOP * (HULL_H - FRONT_FROM) - 0.5 * REAR_TOP * (HULL_H - REAR_FROM), 1e-5,
		"area = the rectangle minus the two wedges")
	# only a front: no rear break points
	var d := _tank_with(false).def
	d.hull_front_inset_from_m = 0.0
	d.hull_front_top_inset_m = 0.4
	assert_eq(d.hull_profile(), PackedVector2Array([Vector2(-3, 0), Vector2(3, 0), Vector2(2.6, 1.5), Vector2(-3, 1.5)]),
			"a lean from the ground has no break point")
	# a `from` at or above the hull height or a zero top inset = a vertical end
	d.hull_front_inset_from_m = 1.5
	assert_eq(d.hull_profile().size(), 4)
	d.hull_front_inset_from_m = 0.5
	d.hull_front_top_inset_m = 0.0
	assert_eq(d.hull_profile().size(), 4)


# --- hits through the sloped front --------------------------------------------------------------------------------

## A flat shell at height [param y] flying at the tank's front along the hull axis (from far ahead to far behind).
func _front_hit(tank: TankState, y: float) -> Dictionary:
	return Shells.tank_hit(tank, _pt(tank, 20.0, y), _pt(tank, -20.0, y))


func test_flat_shell_enters_the_slanted_plane_above_the_break_and_the_vertical_end_below() -> void:
	var tank := _tank_with(true)
	var plain := _tank_with(false)
	# below the break height: the vertical front end, as before
	for y in [0.2, 0.5]:
		var h := _front_hit(tank, y)
		assert_eq(h["part"], "hull")
		assert_eq(h["face"], "front")
		assert_almost_eq(_u_of(tank, h["point"]), 3.0, 1e-4, "y %.1f: the vertical end" % y)
		assert_almost_eq(_u_of(plain, _front_hit(plain, y)["point"]), 3.0, 1e-4)
	# above it the front leans back 1 m per metre of height
	for y in [0.9, 1.2, 1.4, HULL_H]:
		var h := _front_hit(tank, y)
		assert_eq(h["part"], "hull", "y %.2f" % y)
		assert_eq(h["face"], "front")
		assert_almost_eq(_u_of(tank, h["point"]), 3.0 - (y - FRONT_FROM), 1e-4, "y %.2f: on the slanted plane" % y)
		assert_almost_eq(float(h["h"]), 0.0, 1e-6, "a square shot: horizontal angle 0")
		assert_almost_eq(_u_of(plain, _front_hit(plain, y)["point"]), 3.0, 1e-4, "the plain box enters at the vertical end")


func test_a_shell_just_above_the_hull_top_still_goes_to_the_turret_or_over() -> void:
	var tank := _tank_with(true)
	var plain := _tank_with(false)
	# the turret box spans 1.5 .. 2.2 m, u -0.5 .. 1.5 (pivot +0.5, length 2): a shot there hits the turret as before
	for y in [HULL_H + 0.01, 1.8, 2.19]:
		var h := _front_hit(tank, y)
		assert_eq(h["part"], "turret", "y %.2f" % y)
		assert_eq(h["face"], _plain_face(plain, y))
		assert_almost_eq(_u_of(tank, h["point"]), _u_of(plain, _front_hit(plain, y)["point"]), 1e-4, "the turret box is not sloped")
	assert_true(_front_hit(tank, 2.25).is_empty(), "above the turret: passes over")


func _plain_face(plain: TankState, y: float) -> String:
	return _front_hit(plain, y)["face"]


func test_a_flat_shot_across_the_cut_corner_misses_the_sloped_hull() -> void:
	# along the width at height 1.4 and 0.1 m inside the old front end: that point is air now (the front at 1.4 m is 2.1 m ahead)
	var tank := _tank_with(true)
	var plain := _tank_with(false)
	var a := _pt(tank, 2.9, 1.4, -10.0)
	var b := _pt(tank, 2.9, 1.4, 10.0)
	assert_true(Shells.tank_hit(tank, a, b).is_empty(), "over the glacis")
	assert_eq(Shells.tank_hit(plain, a, b)["face"], "side", "the old full box was hit there")
	# below the break the corner is still solid
	var c := _pt(tank, 2.9, 0.4, -10.0)
	var d := _pt(tank, 2.9, 0.4, 10.0)
	assert_eq(Shells.tank_hit(tank, c, d)["face"], "side")
	# the same line 0.1 m behind the slanted plane hits the side
	assert_eq(Shells.tank_hit(tank, _pt(tank, 2.0, 1.4, -10.0), _pt(tank, 2.0, 1.4, 10.0))["face"], "side")


func test_a_descending_shell_onto_the_slant_is_a_front_hit_not_a_roof_hit() -> void:
	var tank := _tank_with(true)
	var plain := _tank_with(false)
	# 45 degrees down toward the tank from 0.5 m ahead of the front end: u 3.5 y 3.0 -> u 1.0 y 0.4
	var a := _pt(tank, 3.5, 3.0)
	var b := _pt(tank, 1.0, 0.4)
	var h := Shells.tank_hit(tank, a, b)
	assert_eq(h["part"], "hull")
	assert_eq(h["face"], "front", "the slanted plane is the front")
	assert_almost_eq(float(h["h"]), 0.0, 1e-5, "angle against the horizontal normal: the shell flies along the axis")
	# t = 3.0 / 5.1 along; plane: u + (y - 0.5) = 3  ->  entry u 2.03, y 1.47
	var p: Vector3 = h["point"]
	assert_almost_eq(p.y, 1.47, 0.01)
	assert_almost_eq(_u_of(tank, p) + (p.y - FRONT_FROM), 3.0, 1e-4, "the entry lies on the plane")
	var old := Shells.tank_hit(plain, a, b)
	assert_eq(old["face"], "roof", "the plain box takes the same shell through its top")
	# a steep shell through the roof proper (behind the slant) is still a roof hit
	var r := Shells.tank_hit(tank, _pt(tank, 0.2, 3.0), _pt(tank, 0.2, 0.0))
	assert_eq(r["face"], "roof")
	assert_almost_eq(float(r["h"]), 0.0, 1e-6, "straight down: angle from the vertical 0")


func test_the_horizontal_angle_is_measured_against_the_faces_horizontal_normal() -> void:
	var tank := _tank_with(true)
	var o := tank.hull_obb()
	var y := 1.2   # on the slanted part: the plane there is at u = 3 - 0.7 = 2.3
	var dir2 := o.forward * -cos(deg_to_rad(30.0)) + o.right * sin(deg_to_rad(30.0))
	var dir := Vector3(dir2.x, 0.0, dir2.y)
	var target := _pt(tank, 2.3, y)
	var h := Shells.tank_hit(tank, target - dir * 10.0, target + dir * 10.0)
	assert_eq(h["face"], "front")
	assert_almost_eq(rad_to_deg(float(h["h"])), 30.0, 1e-3, "the plate slope is not part of h (it comes from the armour data)")
	assert_almost_eq(_u_of(tank, h["point"]), 2.3, 1e-4)


func test_tie_between_the_slant_and_the_side_goes_to_the_most_opposite_normal() -> void:
	# a shot entering exactly along the line where the slanted front meets the side (x = the half width): ties as before
	var tank := _tank_with(true)
	var h := Shells.tank_hit(tank, _pt(tank, 20.0, 1.2, 1.5), _pt(tank, -20.0, 1.2, 1.5))
	assert_true(not h.is_empty(), "the closed prism includes its edge")
	assert_eq(h["face"], "front", "the front normal is the most opposite to a shot along the axis")


func test_rear_slant() -> void:
	var tank := _tank_with(true)
	var plain := _tank_with(false)
	for y in [0.3, 0.9]:
		var h := Shells.tank_hit(tank, _pt(tank, -20.0, y), _pt(tank, 20.0, y))
		assert_eq(h["face"], "rear")
		assert_almost_eq(_u_of(tank, h["point"]), -3.0, 1e-4, "y %.1f: below the rear break the end is vertical" % y)
	for y in [1.2, 1.5]:
		var h := Shells.tank_hit(tank, _pt(tank, -20.0, y), _pt(tank, 20.0, y))
		assert_eq(h["part"], "hull")
		assert_eq(h["face"], "rear")
		assert_almost_eq(_u_of(tank, h["point"]), -3.0 + (y - REAR_FROM) * REAR_TOP / (HULL_H - REAR_FROM), 1e-4, "y %.1f" % y)
		assert_almost_eq(_u_of(plain, Shells.tank_hit(plain, _pt(plain, -20.0, y), _pt(plain, 20.0, y))["point"]), -3.0, 1e-4)
	# descending onto the rear slant (a hit there counts as rear, like the front): u -3.4 y 2.2 -> u -1.6 y 0.4
	var d := Shells.tank_hit(tank, _pt(tank, -3.4, 2.2), _pt(tank, -1.6, 0.4))
	assert_eq(d["face"], "rear")
	assert_eq(Shells.tank_hit(plain, _pt(plain, -3.4, 2.2), _pt(plain, -1.6, 0.4))["face"], "roof", "the plain box: its roof")


func test_a_shell_flying_away_that_comes_down_onto_the_slant_is_a_roof_hit() -> void:
	var tank := _tank_with(true)
	var plain := _tank_with(false)
	# front: u 2.0 -> 2.4 (away from the front end, du > 0) while dropping 3.0 -> 0.3: it is above the plane's top edge (u 2.0 at
	# y 1.5), comes down in the air ahead of the slant and enters it from above: not a front hit (h would be 180 deg), a roof entry
	var a := _pt(tank, 2.0, 3.0)
	var b := _pt(tank, 2.4, 0.3)
	var h := Shells.tank_hit(tank, a, b)
	assert_eq(h["part"], "hull")
	assert_eq(h["face"], "roof")
	var dir := (b - a).normalized()
	assert_almost_eq(float(h["h"]), acos(-dir.y), 1e-5, "h from the vertical, like a plain box top")
	assert_lt(rad_to_deg(float(h["h"])), 20.0)
	var p: Vector3 = h["point"]
	assert_almost_eq(_u_of(tank, p) + (p.y - FRONT_FROM), 3.0, 1e-4, "the entry lies on the slanted plane")
	assert_lt(p.y, HULL_H)
	# the same shell against the plain box is a roof hit too (parity of the classification)
	assert_eq(Shells.tank_hit(plain, a, b)["face"], "roof")
	# sideways across the slant (du = 0) coming down: also a roof entry
	var side := Shells.tank_hit(tank, _pt(tank, 2.3, 2.0, -10.0), _pt(tank, 2.3, 0.5, 10.0))
	assert_eq(side["face"], "roof")
	# rear mirror: u -2.6 -> -3.0 (flying toward the rear end, du < 0) dropping 3.0 -> 0.3
	var ra := _pt(tank, -2.6, 3.0)
	var rb := _pt(tank, -3.0, 0.3)
	var r := Shells.tank_hit(tank, ra, rb)
	assert_eq(r["part"], "hull")
	assert_eq(r["face"], "roof")
	assert_almost_eq(float(r["h"]), acos(-(rb - ra).normalized().y), 1e-5)
	var rp: Vector3 = r["point"]
	assert_almost_eq(-_u_of(tank, rp) + (rp.y - REAR_FROM) * REAR_TOP / (HULL_H - REAR_FROM), 3.0, 1e-4, "on the rear plane")
	# and flying INTO the ends keeps front / rear (the opposing case), also while descending
	assert_eq(Shells.tank_hit(tank, _pt(tank, 3.5, 3.0), _pt(tank, 1.0, 0.4))["face"], "front")
	assert_eq(Shells.tank_hit(tank, _pt(tank, -3.4, 2.2), _pt(tank, -1.6, 0.4))["face"], "rear")


func test_edge_where_the_slant_meets_the_roof_is_a_tie_that_the_opposing_normal_wins() -> void:
	var tank := _tank_with(true)
	# through the top-front edge (u 2.0, y 1.5), flying toward the rear and down: the front normal is the most opposite
	var h := Shells.tank_hit(tank, _pt(tank, 4.0, 2.5), _pt(tank, 0.0, 0.5))
	assert_eq(h["part"], "hull")
	assert_eq(h["face"], "front", "slant and roof tie: the horizontal front normal opposes the shell more than UP does")
	assert_almost_eq(_u_of(tank, h["point"]), 2.0, 1e-4)
	assert_almost_eq((h["point"] as Vector3).y, HULL_H, 1e-4)
	# straight down through the edge: both candidates are roof entries
	assert_eq(Shells.tank_hit(tank, _pt(tank, 2.0, 3.0), _pt(tank, 2.0, 0.2))["face"], "roof")
	# through the top-rear edge (u -2.4, y 1.5), flying forward and down
	var r := Shells.tank_hit(tank, _pt(tank, -4.4, 2.5), _pt(tank, -0.4, 0.5))
	assert_eq(r["face"], "rear")
	var rp: Vector3 = r["point"]
	assert_almost_eq(_u_of(tank, rp), -2.4, 1e-4)
	assert_almost_eq(rp.y, HULL_H, 1e-4)


func test_a_shell_exactly_at_the_height_where_the_lean_starts() -> void:
	var tank := _tank_with(true)
	var plain := _tank_with(false)
	for y in [FRONT_FROM - 1.0e-4, FRONT_FROM, FRONT_FROM + 1.0e-4]:
		var h := _front_hit(tank, y)
		assert_eq(h["face"], "front", "y %.5f" % y)
		assert_eq(h["part"], "hull")
		assert_almost_eq(_u_of(tank, h["point"]), 3.0 - maxf(y - FRONT_FROM, 0.0), 2e-4, "continuous across the break: y %.5f" % y)
		assert_almost_eq(_u_of(tank, h["point"]), _u_of(plain, _front_hit(plain, y)["point"]), 2e-4)
	for y in [REAR_FROM - 1.0e-4, REAR_FROM, REAR_FROM + 1.0e-4]:
		var h := Shells.tank_hit(tank, _pt(tank, -20.0, y), _pt(tank, 20.0, y))
		assert_eq(h["face"], "rear")
		assert_almost_eq(_u_of(tank, h["point"]), -3.0, 2e-4, "rear break, y %.5f" % y)


# --- Armour.box_hit parity and a brute-force reference --------------------------------------------------------------

func test_zero_insets_are_bit_identical_to_the_old_box_hit() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261130
	var obb := Obb.make(Vector2(1.0, -2.0), 0.7, 6.0, 3.0)
	for i in 400:
		var a := Vector3(rng.randf_range(-12, 12), rng.randf_range(-0.5, 3.0), rng.randf_range(-12, 12))
		var b := Vector3(rng.randf_range(-12, 12), rng.randf_range(-0.5, 3.0), rng.randf_range(-12, 12))
		var old := Armour.box_hit(obb, 0.0, 1.5, a, b)
		# a top inset of 0 with any `from` is a vertical end
		assert_eq(Armour.box_hit(obb, 0.0, 1.5, a, b, 0.0, 0.0, 0.0, 0.0), old)
		assert_eq(Armour.box_hit(obb, 0.0, 1.5, a, b, 0.7, 0.0, 1.1, 0.0), old)
		# a `from` at the top: also vertical
		assert_eq(Armour.box_hit(obb, 0.0, 1.5, a, b, 1.5, 0.8, 1.6, 0.8), old)


func _inside(obb: Obb, p: Vector3) -> bool:
	var rel := Vector2(p.x, p.z) - obb.center
	var u := rel.dot(obb.forward)
	var v := rel.dot(obb.right)
	if absf(v) > obb.half_wid or p.y < 0.0 or p.y > HULL_H:
		return false
	var front := obb.half_len - maxf(0.0, p.y - FRONT_FROM) * FRONT_TOP / (HULL_H - FRONT_FROM)
	var rear := obb.half_len - maxf(0.0, p.y - REAR_FROM) * REAR_TOP / (HULL_H - REAR_FROM)
	return u <= front and -u <= rear


func test_box_hit_matches_a_brute_force_walk_along_the_segment() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	var obb := Obb.make(Vector2(0.5, 0.25), -0.4, 6.0, 3.0)
	var steps := 6000
	var hits := 0
	var bad := 0
	var worst := 0.0
	for i in 1200:
		var a := Vector3(rng.randf_range(-11, 11), rng.randf_range(-0.5, 3.2), rng.randf_range(-11, 11))
		var b := Vector3(rng.randf_range(-11, 11), rng.randf_range(-0.5, 3.2), rng.randf_range(-11, 11))
		var r := Armour.box_hit(obb, 0.0, HULL_H, a, b, FRONT_FROM, FRONT_TOP, REAR_FROM, REAR_TOP)
		var t_ref := -1.0
		for s in range(steps + 1):
			var t := float(s) / float(steps)
			if _inside(obb, a.lerp(b, t)):
				t_ref = t
				break
		if t_ref < 0.0:
			if r["hit"]:
				bad += 1   # grazing sliver the walk stepped over: checked below by the entry point
				assert_true(_inside(obb, r["point"] + (b - a).normalized() * 0.02) or _inside(obb, r["point"] - (b - a).normalized() * 0.02),
						"a hit the walk missed is a graze: entry %s" % str(r["point"]))
			continue
		assert_true(r["hit"], "segment %d enters the prism at t %.4f" % [i, t_ref])
		if not r["hit"]:
			continue
		hits += 1
		var seg_len := a.distance_to(b)
		var err := absf(float(r["t"]) - t_ref) * seg_len
		worst = maxf(worst, err)
		assert_lt(err, 2.0 * seg_len / steps + 1e-4, "segment %d entry distance" % i)
		# the entry point lies on the boundary and the face matches the plane it lies on
		var p: Vector3 = r["point"]
		var rel := Vector2(p.x, p.z) - obb.center
		var u := rel.dot(obb.forward)
		var du_dir := (Vector2(b.x - a.x, b.z - a.z)).dot(obb.forward)
		var g_front := u + maxf(0.0, p.y - FRONT_FROM) * FRONT_TOP / (HULL_H - FRONT_FROM) - 3.0
		var g_rear := -u + maxf(0.0, p.y - REAR_FROM) * REAR_TOP / (HULL_H - REAR_FROM) - 3.0
		if not r["inside"] and absf(g_front) < 1e-4 and absf(g_rear) > 1e-3 and absf(absf(rel.dot(obb.right)) - 1.5) > 1e-3 \
				and absf(p.y - HULL_H) > 1e-3:
			# flying into the front end: front; flying away / across it (coming down onto the slant): a roof entry
			assert_eq(r["face"], "front" if du_dir < 0.0 else "roof", "segment %d entered through the front end" % i)
		if not r["inside"] and absf(g_rear) < 1e-4 and absf(g_front) > 1e-3 and absf(absf(rel.dot(obb.right)) - 1.5) > 1e-3 \
				and absf(p.y - HULL_H) > 1e-3:
			assert_eq(r["face"], "rear" if du_dir > 0.0 else "roof", "segment %d entered through the rear end" % i)
	gut.p("sloped box fuzz: %d segments, %d entered, %d grazes, worst entry error %.4f m" % [1200, hits, bad, worst])
	assert_gt(hits, 100, "the fuzz hits the prism")


func test_segment_starting_inside_a_sloped_box_is_inside() -> void:
	var tank := _tank_with(true)
	var h := Shells.tank_hit(tank, _pt(tank, 0.0, 0.7), _pt(tank, -20.0, 0.7))
	assert_eq(h["part"], "hull")
	assert_true(Armour.box_hit(tank.hull_obb(), 0.0, HULL_H, _pt(tank, 0.0, 0.7), _pt(tank, -20.0, 0.7), FRONT_FROM, FRONT_TOP,
			REAR_FROM, REAR_TOP)["inside"])
	# a point in the cut-away wedge is not inside: the segment from there entering nothing at all
	var wedge := _pt(tank, 2.9, 1.4)
	assert_true(Shells.tank_hit(tank, wedge, _pt(tank, 2.95, 1.4)).is_empty())


# --- the real tanks -----------------------------------------------------------------------------------------------

func test_real_tank_data_has_measured_fronts_and_tiger_stays_plain() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	var rules := SimRules.from_dicts(db.rules("sim"), db.rules("armour"))
	for id: String in ["m4_75", "pz4g", "pz4h"]:
		var d := TankDef.compose(db, id, {}, rules)
		assert_gt(d.hull_front_top_inset_m, 0.4, "%s has a sloped front" % id)
		assert_lt(d.hull_front_inset_from_m, d.hull_height_m)
		assert_gt(d.hull_front_inset_from_m, 0.5, "%s: the lean starts above the tracks" % id)
		assert_eq(d.hull_rear_top_inset_m, 0.0, "%s: the rear stays vertical" % id)
		assert_lt(d.hull_front_top_inset_m, d.hull_length_m * 0.5, "%s: the front stays in front of the centre" % id)
		assert_eq(d.hull_profile().size(), 5, "%s: rear bottom, front bottom, front break, front top, rear top" % id)
	var t := TankDef.compose(db, "tiger1", {}, rules)
	assert_eq(t.hull_front_top_inset_m, 0.0)
	assert_eq(t.hull_profile().size(), 4)
	# the Schuerzen kit changes the width only: the measured front stays
	var sk := TankDef.compose(db, "pz4g", {"kit": "pz4_schuerzen"}, rules)
	assert_eq(sk.hull_front_top_inset_m, TankDef.compose(db, "pz4g", {}, rules).hull_front_top_inset_m)


func test_real_m4_glacis_is_hit_on_the_slant_and_a_descending_shell_is_a_front_hit() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	var setup := MatchSetup.new()
	setup.map_id = "duel_arena"
	setup.start = "headon"
	setup.add_seat(0, "pz4g", {"configuration": "long_75", "gun": "kwk40_l48"})
	setup.add_seat(1, "m4_75")
	var m := Match.new(db, setup, 1, false)
	assert_eq(m.errors, PackedStringArray())
	var tank := m.state.tanks[1]
	tank.pos = Vector2.ZERO
	tank.heading = 0.0
	var d := tank.def
	var hl := 0.5 * d.hull_length_m
	# flat shell at the roof height 1.9 m: enters on the glacis plane far behind the vertical front end
	var y := 1.9
	var expect_u := hl - (y - d.hull_front_inset_from_m) * d.hull_front_top_inset_m / (d.hull_height_m - d.hull_front_inset_from_m)
	var h := _front_hit(tank, y)
	assert_eq(h["part"], "hull")
	assert_eq(h["face"], "front")
	assert_almost_eq(_u_of(tank, h["point"]), expect_u, 1e-4)
	assert_lt(expect_u, hl - 1.4, "the glacis is far back from the old front end")
	# at the aimed height of a flat shell at hull-centre height the entry is within 0.1 m of the old front end
	var mid := _front_hit(tank, 0.5 * d.hull_height_m)
	assert_lt(hl - _u_of(tank, mid["point"]), 0.2)
	# a 10 degree descent onto the glacis top from 25 m: the old box called this a roof hit (grazing, ricochet); now the glacis
	var a := _pt(tank, 25.0, 1.9 + 25.0 * tan(deg_to_rad(10.0)) - 0.4)
	var b := _pt(tank, 0.0, 1.9 - 0.4)
	var arc := Shells.tank_hit(tank, a, b)
	assert_eq(arc["face"], "front")
	d.hull_front_top_inset_m = 0.0
	assert_eq(Shells.tank_hit(tank, a, b)["face"], "roof", "with the insets off: the old box roof hit")

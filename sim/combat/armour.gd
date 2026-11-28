class_name Armour
extends RefCounted
## Faces, effective armour and the damage curve (design/specs/tank_combat.md "Face and angle", "Damage"). The one
## armour model: the shell hit path, the HUD armour outline and the bots all call these functions.
##
## Strings used in results: faces `front` / `side` / `rear`, parts `hull` / `turret`, results `pen` / `partial` /
## `chip` / `ricochet`.

## Entry points closer than this (metres of segment length; 0.1 mm, positions are 32-bit) count as a corner tie.
const TIE_DIST_EPS: float = 1.0e-4
## Dot products closer than this are equal (tie rule on corners).
const TIE_DOT_EPS: float = 1.0e-9
## `cos(h) * cos(slope)` at or below this counts as grazing: effective armour = the cap.
const COS_EPS: float = 1.0e-6


## Which face of [param obb] the segment `a -> b` enters. Returns `{hit: false}` or
## `{hit: true, t, face, point, h, normal, inside}`: `t` in 0..1 along the segment, `h` the angle between the
## reversed shell direction and the face's outward normal (0..PI/2), `inside` when the segment starts inside the box
## (then `t = 0`, `point = a`).
##
## The face is the side whose slab gives the later entry (slab method); an exact corner tie (within
## [constant TIE_DIST_EPS]) takes the face whose normal is most opposite to the shell direction, then front, side,
## rear. Starting inside: the same "most opposite normal" rule over all four sides. The `front` / `rear` sides are
## the length axis (`obb.forward`), `side` the width axis.
static func face_hit(obb: Obb, a: Vector2, b: Vector2) -> Dictionary:
	# Vector2 components are 32-bit; do the arithmetic on them in 64-bit floats so ties are decided by geometry.
	var dx := float(b.x) - float(a.x)
	var dy := float(b.y) - float(a.y)
	var seg_len := sqrt(dx * dx + dy * dy)
	if seg_len < 1.0e-12:
		return {"hit": false}
	var ux := dx / seg_len
	var uy := dy / seg_len
	var rx := float(a.x) - float(obb.center.x)
	var ry := float(a.y) - float(obb.center.y)
	var au := rx * obb.forward.x + ry * obb.forward.y
	var av := rx * obb.right.x + ry * obb.right.y
	var du := dx * obb.forward.x + dy * obb.forward.y
	var dv := dx * obb.right.x + dy * obb.right.y
	var su := _slab(au, du, obb.half_len)
	var sv := _slab(av, dv, obb.half_wid)
	var t_near := maxf(su.x, sv.x)
	var t_far := minf(su.y, sv.y)
	if t_near > t_far or t_far < 0.0 or t_near > 1.0:
		return {"hit": false}
	var face := ""
	var normal := Vector2.ZERO
	var t := 0.0
	var inside := t_near < 0.0
	if inside:
		# most opposite normal over the four sides, ties: front, side, rear
		var best := -2.0
		for cand: Array in [["front", obb.forward], ["side", obb.right], ["side", -obb.right], ["rear", -obb.forward]]:
			var n: Vector2 = cand[1]
			var dot := -(ux * n.x + uy * n.y)
			if dot > best + TIE_DOT_EPS:
				best = dot
				face = cand[0]
				normal = n
	else:
		t = t_near
		var n_u := -obb.forward if du > 0.0 else obb.forward
		var u_face := "rear" if du > 0.0 else "front"
		var n_v := -obb.right if dv > 0.0 else obb.right
		var use_u := su.x > sv.x
		if absf(su.x - sv.x) * seg_len <= TIE_DIST_EPS:
			var dot_u := -(ux * n_u.x + uy * n_u.y)
			var dot_v := -(ux * n_v.x + uy * n_v.y)
			if dot_u > dot_v + TIE_DOT_EPS:
				use_u = true
			elif dot_v > dot_u + TIE_DOT_EPS:
				use_u = false
			else:
				use_u = u_face == "front"
		if use_u:
			face = u_face
			normal = n_u
		else:
			face = "side"
			normal = n_v
	var h := acos(clampf(-(ux * normal.x + uy * normal.y), -1.0, 1.0))
	return {"hit": true, "t": t, "face": face, "point": a + (b - a) * t, "h": h, "normal": normal, "inside": inside}


## Slab of one box axis: `Vector2(t_near, t_far)` of the line `a + d t` inside `[-half, half]` (infinite when the
## line is parallel and inside, empty = (INF, -INF) when parallel and outside).
static func _slab(a: float, d: float, half: float) -> Vector2:
	if absf(d) < 1.0e-12:
		if absf(a) > half:
			return Vector2(INF, -INF)
		return Vector2(-INF, INF)
	var t1 := (-half - a) / d
	var t2 := (half - a) / d
	return Vector2(minf(t1, t2), maxf(t1, t2))


## The damage curve for one hit. [param pen] = penetration at the hit distance (mm), [param face_mm] and
## [param slope_rad] the plate, [param h_rad] the horizontal impact angle, [param base_damage] gun damage x ammo
## multiplier. Returns `{result, effective_mm, theta, r, damage}`; `damage` is an int (rounded).
##
## `eff = mm / (cos h * cos slope)` capped at `eff_cap_mult * mm`; `theta = acos(cos h * cos slope)`;
## ricochet when `theta > ricochet_deg` and `pen < overmatch_ratio * mm` (nominal mm); else `r = pen / eff`:
## `r >= 1` pen, `partial_r_min <= r < 1` partial (damage x lerp(partial_min_mult, 1, ...)), below that chip.
static func resolve(pen: float, face_mm: float, slope_rad: float, h_rad: float, base_damage: float,
		rules: ArmourRules) -> Dictionary:
	var cos_total := cos(h_rad) * cos(slope_rad)
	var eff := face_mm * rules.eff_cap_mult
	if cos_total > COS_EPS:
		eff = minf(face_mm / cos_total, eff)
	var theta := acos(clampf(cos_total, 0.0, 1.0))
	var r := pen / eff
	var result := "pen"
	var mult := 1.0
	if theta > rules.ricochet_rad and pen < rules.overmatch_ratio * face_mm:
		result = "ricochet"
		mult = rules.ricochet_damage_mult
	elif r >= 1.0:
		result = "pen"
	elif r >= rules.partial_r_min:
		result = "partial"
		mult = lerpf(rules.partial_min_mult, 1.0, (r - rules.partial_r_min) / (1.0 - rules.partial_r_min))
	else:
		result = "chip"
		mult = rules.chip_mult
	return {"result": result, "effective_mm": eff, "theta": theta, "r": r, "damage": roundi(base_damage * mult)}


## What a shot of [param gun] would do at [param distance_m] to [param part] / [param face] of [param tank] with
## horizontal impact angle [param h_rad]; same dictionary as [method resolve]. For the HUD and bots.
static func expected(gun: GunDef, distance_m: float, tank: TankDef, part: String, face: String, h_rad: float,
		rules: ArmourRules, ammo: String = "ap") -> Dictionary:
	var plate := tank.plate(part, face)
	return resolve(gun.pen_at(distance_m, ammo), plate.x, plate.y, h_rad, gun.base_damage(ammo), rules)

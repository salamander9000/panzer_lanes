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
const TIE_DOT_EPS: float = 1.0e-6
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


## What a shot of [param gun] fired from [param shooter_pos] (pass [method TankState.muzzle]: the shell starts there, so the
## distance, the pen and `hit_chance` match the sim; the pivot or a planned position is an approximation) would do to
## [param target] right now under the hull-target rule (ADR 0015): the shell is aimed at the hull, so the part is the
## hull; with [param hull_down] (the hull is hidden from the shooter by a low obstacle, which the caller works out,
## e.g. [method ShellAim.hull_down]) the shooter aims at the turret centre, so the part is the turret (casemates: always
## the hull). The line goes from [param shooter_pos] to [param aim_at] (default: the hull centre `target.pos`, or the
## turret pivot when hull-down); face and angle come from [method face_hit] on that part's box. Returns `{hit: false}`
## when the line misses, else `{hit: true, part, face, h, distance, point, turret_share, hit_chance, result, effective_mm, theta,
## r, damage}` (`distance` = flight distance to the entry point; `turret_share` = [method ShellAim.turret_share] with the
## gun's base dispersion, the share of standing shots that stray up into the turret instead; informational, not
## folded into `damage`; 0 unless [param sim_rules] is given; `hit_chance` = [method ShellAim.hit_chance], the share of
## standing shots that land on a part that can be hit at all, wider vertical spread when hull-down (ADR 0018), the number
## the bots multiply the damage with; 1 unless [param sim_rules] is given). For the HUD and bots; ignores obstacles.
static func expected_vs_tank(gun: GunDef, shooter_pos: Vector2, target: TankState, rules: ArmourRules,
		ammo: String = "ap", aim_at: Vector2 = Vector2.INF, hull_down: bool = false,
		sim_rules: SimRules = null) -> Dictionary:
	var part := "turret" if hull_down and target.def.has_turret else "hull"
	var obb := target.turret_obb() if part == "turret" else target.hull_obb()
	var to := aim_at
	if aim_at == Vector2.INF:
		to = target.pivot() if part == "turret" else target.pos
	var fh := face_hit(obb, shooter_pos, to)
	if not fh["hit"]:
		return {"hit": false}
	var distance := shooter_pos.distance_to(fh["point"])
	var out := expected(gun, distance, target.def, part, fh["face"], fh["h"], rules, ammo)
	out["hit"] = true
	out["part"] = part
	out["face"] = fh["face"]
	out["h"] = fh["h"]
	out["distance"] = distance
	out["point"] = fh["point"]
	out["turret_share"] = 0.0
	out["hit_chance"] = 1.0
	if sim_rules != null:
		out["hit_chance"] = ShellAim.hit_chance(target.def, shooter_pos.distance_to(target.pos), gun.base_disp_rad,
				hull_down, sim_rules)
		out["turret_share"] = ShellAim.turret_share(target.def, shooter_pos.distance_to(target.pos), gun.base_disp_rad,
				hull_down, sim_rules)
	return out


## For the HUD armour outline: what the gun would do to every face of [param target] as seen from
## [param shooter_pos]. Returns `{part: {face: {visible, h, result, effective_mm, theta, r, damage}}}` for part
## `hull` and, unless the target is a casemate, `turret`; faces are `front` / `side` / `rear`. Both parts are listed so the
## HUD can show the turret too, although under ADR 0015 the hull is the main target (a shot hits the turret only when it
## strays up or the target is hull-down, see [method expected_vs_tank]). `side` is the side facing the shooter;
## a face with `visible` false points away from the shooter (h is then 90 deg and the numbers are for a grazing
## shot). Distance = shooter to the part's centre.
static func expected_per_face(gun: GunDef, shooter_pos: Vector2, target: TankState, rules: ArmourRules,
		ammo: String = "ap") -> Dictionary:
	var out: Dictionary = {}
	var parts: Array[String] = ["hull"]
	if target.def.has_turret:
		parts.append("turret")
	for part in parts:
		var obb: Obb = target.hull_obb() if part == "hull" else target.turret_obb()
		var to_shooter := (shooter_pos - obb.center).normalized()
		var distance := shooter_pos.distance_to(obb.center)
		var side_normal := obb.right if to_shooter.dot(obb.right) >= 0.0 else -obb.right
		var normals := {"front": obb.forward, "side": side_normal, "rear": -obb.forward}
		out[part] = {}
		for face: String in ["front", "side", "rear"]:
			var dot := to_shooter.dot(normals[face])
			var h := acos(clampf(dot, 0.0, 1.0))
			var e := expected(gun, distance, target.def, part, face, h, rules, ammo)
			e["visible"] = dot > 0.0
			e["h"] = h
			out[part][face] = e
	return out

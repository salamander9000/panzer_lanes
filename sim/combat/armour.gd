class_name Armour
extends RefCounted
## Faces, effective armour and the damage curve (design/specs/tank_combat.md "Face and angle", "Damage"). The one
## armour model: the shell hit path, the HUD armour outline and the bots all call these functions.
##
## One armour set per tank (ADR 0023): the face's plate is the same for the hull box and the turret box; the part
## (`hull` / `turret`) only says which box was hit.
##
## Strings used in results: faces `front` / `side` / `rear` / `roof`, parts `hull` / `turret`, results `pen` / `partial` /
## `chip` / `ricochet`.

## Entry points closer than this (metres of segment length; 0.1 mm, positions are 32-bit) count as a corner tie.
const TIE_DIST_EPS: float = 1.0e-4
## Heights (m) are compared with this tolerance (10 micrometres): world points are 32-bit `Vector3`s, good to about
## 2e-7 m at 2 m, so a shell flying exactly at a box top or an obstacle height decides the same way every time.
const HEIGHT_EPS: float = 1.0e-5
## Direction components, segment lengths and slab / plane slopes below this count as zero (a segment parallel to a box axis or
## plane). Shared by the slab tests, the slanted-end planes and their entry-candidate test.
const PARALLEL_EPS: float = 1.0e-12
## A sloped hull end whose lean starts within this height (m) of the top is a vertical end (see [method end_leans]).
const LEAN_EPS: float = 1.0e-9
## Dot products closer than this are equal (tie rule on corners).
const TIE_DOT_EPS: float = 1.0e-6
## `cos(h) * cos(slope)` at or below this counts as grazing: effective armour = the cap.
const COS_EPS: float = 1.0e-6
## Faces of a box hit, in the order ties are broken (front, side, rear, roof).
const FACE_NAMES: Array[String] = ["front", "side", "rear", "roof"]
const FACE_FRONT: int = 0
const FACE_SIDE: int = 1
const FACE_REAR: int = 2
const FACE_ROOF: int = 3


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
	if seg_len < PARALLEL_EPS:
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


## Which face of a box the 3D segment `a -> b` enters (ADR 0020). The box is [param obb] (the horizontal footprint) from the
## height [param y_lo] to [param y_hi]; points are `Vector3(x, height, z)`; the box is closed (a segment exactly at
## `y_hi` is inside it; heights are compared to within [constant HEIGHT_EPS]). Returns `{hit: false}` or `{hit: true, t, face, point: Vector3, h, normal: Vector3, inside}`:
## `face` is `front` / `side` / `rear` for a side entered (`h` = the **horizontal** angle between the reversed shell
## direction and the face normal, 0..PI/2, as [method face_hit]) or `roof` when the segment enters from above (a
## descending segment through the top; `h` = the angle between the reversed direction and the vertical normal, so a
## flat shot is near PI/2). A segment rising into the underside enters through the best horizontal face instead.
## Starting inside (`inside`, `t = 0`): the face whose normal is most opposite to the shell direction.
##
## Ties (candidate faces whose entry distances differ by at most [constant TIE_DIST_EPS], e.g. a corner or an edge of
## the top) go to the face whose normal is most opposite to the shell's 3D direction, then front, side, rear, roof.
##
## **Sloped ends** (the four optional parameters, all metres; see `TankDef.hull_front_top_inset_m`): the front end of the
## volume leans back from the height [param front_from] (absolute height, like [param y_lo]) up to [param y_hi], where it
## sits [param front_top] behind the vertical front end of [param obb]; below `front_from` it is vertical. The rear end the
## same with [param rear_from] / [param rear_top]. The volume is the convex prism of the box cut by those half-spaces. A
## segment entering through a slanted plane whose end it is flying into (its horizontal direction opposes the end's
## horizontal normal) gets the face `front` (rear plane: `rear`) and `h` against that *horizontal* normal, exactly as through
## the vertical end. A segment that comes down onto the slant while flying away from or across that end enters it like the top
## of a plain box: face `roof`, `h` from the vertical. An end with `front_top` / `rear_top` <= 0 (the default) or
## `from >= y_hi` is the plain vertical one: with all four at 0 the result is bit-identical to the old plain box.
static func box_hit(obb: Obb, y_lo: float, y_hi: float, a: Vector3, b: Vector3, front_from: float = 0.0,
		front_top: float = 0.0, rear_from: float = 0.0, rear_top: float = 0.0) -> Dictionary:
	var dx := float(b.x) - float(a.x)
	var dy := float(b.y) - float(a.y)
	var dz := float(b.z) - float(a.z)
	var seg_len := sqrt(dx * dx + dy * dy + dz * dz)
	if seg_len < PARALLEL_EPS:
		return {"hit": false}
	var hlen := sqrt(dx * dx + dz * dz)
	var ux := dx / seg_len
	var uy := dy / seg_len
	var uz := dz / seg_len
	var rx := float(a.x) - float(obb.center.x)
	var rz := float(a.z) - float(obb.center.y)
	var au := rx * obb.forward.x + rz * obb.forward.y
	var av := rx * obb.right.x + rz * obb.right.y
	var du := dx * obb.forward.x + dz * obb.forward.y
	var dv := dx * obb.right.x + dz * obb.right.y
	var su := _slab(au, du, obb.half_len)
	var sv := _slab(av, dv, obb.half_wid)
	var sy := _slab(float(a.y) - 0.5 * (y_lo + y_hi), dy, 0.5 * (y_hi - y_lo) + HEIGHT_EPS)
	var t_near := maxf(maxf(su.x, sv.x), sy.x)
	var t_far := minf(minf(su.y, sv.y), sy.y)
	# slanted ends: half-spaces `sign * u + k * (y - from) - half_len <= 0` (sign +1 front, -1 rear)
	var front_k := _lean(front_from, front_top, y_hi)
	var rear_k := _lean(rear_from, rear_top, y_hi)
	var front_slab := Vector2(-INF, INF)
	var rear_slab := Vector2(-INF, INF)
	var front_dg := 0.0
	var rear_dg := 0.0
	if front_k > 0.0:
		front_dg = du + front_k * dy
		front_slab = _plane_slab(au + front_k * (float(a.y) - front_from) - obb.half_len, front_dg)
		t_near = maxf(t_near, front_slab.x)
		t_far = minf(t_far, front_slab.y)
	if rear_k > 0.0:
		rear_dg = -du + rear_k * dy
		rear_slab = _plane_slab(-au + rear_k * (float(a.y) - rear_from) - obb.half_len, rear_dg)
		t_near = maxf(t_near, rear_slab.x)
		t_far = minf(t_far, rear_slab.y)
	if t_near > t_far or t_far < 0.0 or t_near > 1.0:
		return {"hit": false}
	var inside := t_near < 0.0
	var t := 0.0 if inside else t_near
	# candidate faces as parallel typed arrays (entry t, face index into FACE_NAMES = the tie order, outward-ish normal)
	var c_t := PackedFloat64Array()
	var c_face := PackedInt32Array()
	var c_n := PackedVector3Array()
	if inside:
		c_t = PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0])
		c_face = PackedInt32Array([FACE_FRONT, FACE_SIDE, FACE_SIDE, FACE_REAR, FACE_ROOF])
		c_n = PackedVector3Array([Vector3(obb.forward.x, 0.0, obb.forward.y), Vector3(obb.right.x, 0.0, obb.right.y),
			Vector3(-obb.right.x, 0.0, -obb.right.y), Vector3(-obb.forward.x, 0.0, -obb.forward.y), Vector3.UP])
	else:
		if absf(du) >= PARALLEL_EPS:
			c_t.append(su.x)
			c_face.append(FACE_REAR if du > 0.0 else FACE_FRONT)
			c_n.append(Vector3(-obb.forward.x, 0.0, -obb.forward.y) if du > 0.0 else Vector3(obb.forward.x, 0.0, obb.forward.y))
		if absf(dv) >= PARALLEL_EPS:
			c_t.append(sv.x)
			c_face.append(FACE_SIDE)
			c_n.append(Vector3(-obb.right.x, 0.0, -obb.right.y) if dv > 0.0 else Vector3(obb.right.x, 0.0, obb.right.y))
		if dy < -PARALLEL_EPS:
			c_t.append(sy.x)
			c_face.append(FACE_ROOF)
			c_n.append(Vector3.UP)
		# A slanted end is the `front` / `rear` face only when the shell's horizontal direction opposes that end's horizontal
		# normal (du < 0 for the front, du > 0 for the rear); a shell moving away or sideways that comes down onto the slant
		# enters it like the top of a plain box: `roof`, normal UP, h from the vertical.
		if front_k > 0.0 and front_dg < -PARALLEL_EPS:
			c_t.append(front_slab.x)
			if du < -PARALLEL_EPS:
				c_face.append(FACE_FRONT)
				c_n.append(Vector3(obb.forward.x, 0.0, obb.forward.y))
			else:
				c_face.append(FACE_ROOF)
				c_n.append(Vector3.UP)
		if rear_k > 0.0 and rear_dg < -PARALLEL_EPS:
			c_t.append(rear_slab.x)
			if du > PARALLEL_EPS:
				c_face.append(FACE_REAR)
				c_n.append(Vector3(-obb.forward.x, 0.0, -obb.forward.y))
			else:
				c_face.append(FACE_ROOF)
				c_n.append(Vector3.UP)
	var face_i := FACE_SIDE
	var normal := Vector3.ZERO
	if not c_t.is_empty():
		var best_t := -INF
		for t_c in c_t:
			best_t = maxf(best_t, t_c)
		var best_dot := -INF
		for i in c_t.size():
			if (best_t - c_t[i]) * seg_len > TIE_DIST_EPS:
				continue
			var n := c_n[i]
			var dot := -(ux * n.x + uy * n.y + uz * n.z)
			if dot > best_dot + TIE_DOT_EPS or (absf(dot - best_dot) <= TIE_DOT_EPS and c_face[i] < face_i):
				best_dot = dot
				face_i = c_face[i]
				normal = n
	var face: String = FACE_NAMES[face_i]
	var h := PI * 0.5
	if face == "roof":
		h = acos(clampf(-uy, 0.0, 1.0))
	elif hlen > PARALLEL_EPS:
		var hx := dx / hlen
		var hz := dz / hlen
		h = acos(clampf(-(hx * normal.x + hz * normal.z), -1.0, 1.0))
	var point := Vector3(float(a.x) + dx * t, float(a.y) + dy * t, float(a.z) + dz * t)
	return {"hit": true, "t": t, "face": face, "point": point, "h": h, "normal": normal, "inside": inside}


## Lean of a sloped end: metres of horizontal setback per metre of height (`top_inset / (y_hi - from)`), 0 when the end is
## vertical (no inset, or it would start at or above the top).
static func _lean(from: float, top_inset: float, y_hi: float) -> float:
	if not end_leans(from, top_inset, y_hi):
		return 0.0
	return top_inset / (y_hi - from)


## True when a sloped hull end leans: a top inset above 0 and a lean start [param from_m] below the top [param y_hi]
## (by more than [constant LEAN_EPS]); otherwise the end is vertical. The one test of [method box_hit] and
## `TankDef.hull_profile`.
static func end_leans(from_m: float, top_inset_m: float, y_hi: float) -> bool:
	return top_inset_m > 0.0 and y_hi - from_m > LEAN_EPS


## The `t` interval where `g_a + dg * t <= 0` (same convention as [method _slab]: `(t_near, t_far)`, empty = (INF, -INF)).
static func _plane_slab(g_a: float, dg: float) -> Vector2:
	if absf(dg) < PARALLEL_EPS:
		return Vector2(-INF, INF) if g_a <= 0.0 else Vector2(INF, -INF)
	var t0 := -g_a / dg
	return Vector2(-INF, t0) if dg > 0.0 else Vector2(t0, INF)


## Slab of one box axis: `Vector2(t_near, t_far)` of the line `a + d t` inside `[-half, half]` (infinite when the
## line is parallel and inside, empty = (INF, -INF) when parallel and outside).
static func _slab(a: float, d: float, half: float) -> Vector2:
	if absf(d) < PARALLEL_EPS:
		if absf(a) > half:
			return Vector2(INF, -INF)
		return Vector2(-INF, INF)
	var t1 := (-half - a) / d
	var t2 := (half - a) / d
	return Vector2(minf(t1, t2), maxf(t1, t2))


## The damage curve for one hit. [param pen] = penetration at the hit distance (mm), [param face_mm] and
## [param slope_rad] the plate, [param h_rad] the impact angle (horizontal for a side face, from the vertical for the
## roof), [param base_damage] gun damage x ammo multiplier, [param face] the face hit (`front` / `side` / `rear` /
## `roof`), [param ammo_kind] the **kind** of the round (`ap` / `he` / `heat`, [method GunDef.kind_of]: never a round id; `heat` uses
## `heat_ricochet_deg`, `he` has its own rule below). Returns
## `{result, effective_mm, theta, r, damage, face_mult}`; `damage` is an int (rounded), `face_mult` the multiplier
## applied last ([method ArmourRules.face_mult]: the `side` / `rear` bonus only for a square hit, ADR 0006 amendment).
##
## `eff = mm / (cos h * cos slope)` capped at `eff_cap_mult * mm`; `theta = acos(cos h * cos slope)`; `r = pen / eff`.
## AP / HEAT (ADR 0032): ricochet when `theta > ricochet_deg` and `pen < overmatch_ratio * mm` (nominal mm); else `r >= 1`
## pen (x1); a `damage_curve` value (piecewise linear in `r`) is a partial; below the last curve point a chip
## (`chip_mult`).
## HE (ammo_kind `he`): it bursts on impact, so it never ricochets and never chips; `r >= 1` is a pen (x1), else a
## partial with mult `max(curve(r), he_min_mult)`. The damage is `roundi(base_damage * result mult * face mult)`.
static func resolve(pen: float, face_mm: float, slope_rad: float, h_rad: float, base_damage: float,
		rules: ArmourRules, face: String, ammo_kind: String = "ap") -> Dictionary:
	var cos_total := cos(h_rad) * cos(slope_rad)
	var eff := face_mm * rules.eff_cap_mult
	if cos_total > COS_EPS:
		eff = minf(face_mm / cos_total, eff)
	var theta := acos(clampf(cos_total, 0.0, 1.0))
	var r := pen / eff
	var result := "pen"
	var mult := 1.0
	if ammo_kind == "he":
		if r < 1.0:
			result = "partial"
			mult = maxf(rules.curve_mult(r), rules.he_min_mult)
	else:
		var ricochet_rad := rules.heat_ricochet_rad if ammo_kind == "heat" else rules.ricochet_rad
		if theta > ricochet_rad and pen < rules.overmatch_ratio * face_mm:
			result = "ricochet"
			mult = rules.ricochet_damage_mult
		elif r >= 1.0:
			result = "pen"
		else:
			mult = rules.curve_mult(r)
			if mult < 0.0:
				result = "chip"
				mult = rules.chip_mult
			else:
				result = "partial"
	var fm := rules.face_mult(face, h_rad)
	return {"result": result, "effective_mm": eff, "theta": theta, "r": r,
		"damage": roundi(base_damage * mult * fm), "face_mult": fm}


## The **ricochet chance** (ADR 0050, progression overhaul section 4) from its parts, a fraction; pure, no rng. [param own] = the target's own chance
## ([method own_ricochet]), [param effective_mm] / [param pen] the overmatch ratio of the hit (`min(1, effective_mm / pen)`, 1 when `pen <= 0`),
## [param optics] the attacker's points removed ([member GunDef.ricochet_optics]):
## `clamp(max(own * min(1, eff / pen) - optics, own * floor_frac), 0, max)` with the floor and the cap from [param rules]. 0 when `own <= 0`.
static func ricochet_chance(own: float, effective_mm: float, pen: float, optics: float, rules: ArmourRules) -> float:
	if own <= 0.0:
		return 0.0
	var overmatch := 1.0 if pen <= 0.0 else minf(1.0, effective_mm / pen)
	var chance := maxf(own * overmatch - optics, own * rules.ricochet_chance_floor_frac)
	return clampf(chance, 0.0, rules.ricochet_chance_max)


## The own ricochet chance of [param def]: its class chance ([method ArmourRules.class_chance] of its role and `casemate`) + the item points
## ([member TankDef.ricochet_add]) + [param extra] (running statuses: [member AbilityMods.ricochet_add], Brace). 0 when the rules have no class table
## and nothing is added (the feature is off); the sum may be below 0 only if a caller passes a negative extra.
static func own_ricochet(def: TankDef, rules: ArmourRules, extra: float = 0.0) -> float:
	return rules.class_chance(def.role, def.casemate) + def.ricochet_add + extra


## The chance that the hit described by [param res] (a [method resolve] result, **before** any ricochet draw) bounces: 0 for an `he` round, for a
## result that is already a geometric `ricochet`, and for a hit that does not count as a front hit ([method ArmourRules.counts_as_front] of
## [param face] and [param h_rad]: square side / rear and the roof); else [method ricochet_chance] with `res.effective_mm`, the drawn / nominal
## [param pen], [param own] and [param optics]. [param ammo_kind] is the round **kind**.
static func hit_ricochet_chance(res: Dictionary, pen: float, face: String, h_rad: float, ammo_kind: String, own: float,
		optics: float, rules: ArmourRules) -> float:
	if ammo_kind == "he" or str(res["result"]) == "ricochet" or not rules.counts_as_front(face, h_rad):
		return 0.0
	return ricochet_chance(own, float(res["effective_mm"]), pen, optics, rules)


## What a shot of [param gun] would do at [param distance_m] to [param face] of [param tank] (one armour set for hull and
## turret, ADR 0023) with impact angle [param h_rad]; same dictionary as [method resolve], face multiplier included. [param distance_m] is
## unused (penetration is flat, ADR 0045), kept for the callers.
## [param ammo] is a **round id** of the gun, "" = the loaded round (`default_ammo`); the armour rule gets its kind. For the HUD and bots. The `damage`
## includes the target's stat item `damage_taken` ([member TankDef.damage_taken_mult]).
## The dictionary gains `ricochet_chance` (the chance that this shot bounces off the tank's front, [method hit_ricochet_chance] with the round's nominal pen,
## `gun.ricochet_optics` and [method own_ricochet] of [param tank] + [param own_extra] (running statuses such as Brace; [method expected_vs_tank] passes
## the target's); 0 for a square side / rear / roof, HE and a geometric `ricochet`). `damage` stays the damage **if the shot does not bounce**.
static func expected(gun: GunDef, _distance_m: float, tank: TankDef, face: String, h_rad: float,
		rules: ArmourRules, ammo: String = "", own_extra: float = 0.0) -> Dictionary:
	var round_id := gun.default_ammo if ammo == "" else ammo
	var plate := tank.plate(face)
	var pen := gun.pen_of(round_id)
	var kind := gun.kind_of(round_id)
	var res := resolve(pen, plate.x, plate.y, h_rad, gun.base_damage(round_id), rules, face, kind)
	if tank.damage_taken_mult != 1.0:   # stat item `damage_taken`: what the target takes (Brace and the other statuses are not applied here)
		res["damage"] = roundi(float(res["damage"]) * tank.damage_taken_mult)
	res["ricochet_chance"] = hit_ricochet_chance(res, pen, face, h_rad, kind, own_ricochet(tank, rules, own_extra), gun.ricochet_optics, rules)
	return res


## What a shot of [param gun] fired from [param shooter_pos] (pass [method TankState.muzzle]: the shell starts there, so the
## distance, the pen and `hit_chance` match the sim; the pivot or a planned position is an approximation) would do to
## [param target] right now under the hull-target rule (ADR 0015): the shell is aimed at the hull, so the part is the
## hull. The line goes from [param shooter_pos] to [param aim_at] (default: the hull centre `target.pos`); face and angle
## come from [method face_hit] on the hull's box. Returns `{hit: false}`
## when the line misses, else `{hit: true, part, face, h, distance, point, turret_share, hit_chance, result, effective_mm, theta,
## r, damage, ricochet_chance}` (`ricochet_chance`: see [method expected], with the target's Brace points `target.mods.ricochet_add`; `distance` = flight distance to the entry point; `turret_share` = [method ShellAim.turret_share] with the
## gun's base dispersion, the share of standing shots that stray up into the turret instead; informational, not
## folded into `damage`; 0 unless [param sim_rules] is given; `hit_chance` = [method ShellAim.hit_chance], the share of
## standing shots that land on a part that can be hit at all, the number the bots multiply the damage with; 1 unless
## [param sim_rules] is given). For the HUD and bots; ignores obstacles.
static func expected_vs_tank(gun: GunDef, shooter_pos: Vector2, target: TankState, rules: ArmourRules,
		ammo: String = "", aim_at: Vector2 = Vector2.INF, sim_rules: SimRules = null) -> Dictionary:
	var to := aim_at
	if aim_at == Vector2.INF:
		to = target.pos
	var fh := face_hit(target.hull_obb(), shooter_pos, to)
	if not fh["hit"]:
		return {"hit": false}
	var distance := shooter_pos.distance_to(fh["point"])
	var out := expected(gun, distance, target.def, fh["face"], fh["h"], rules, ammo, target.mods.ricochet_add)
	out["hit"] = true
	out["part"] = "hull"
	out["face"] = fh["face"]
	out["h"] = fh["h"]
	out["distance"] = distance
	out["point"] = fh["point"]
	out["turret_share"] = 0.0
	out["hit_chance"] = 1.0
	if sim_rules != null:
		out["hit_chance"] = ShellAim.hit_chance(target.def, shooter_pos.distance_to(target.pos), gun.base_disp_rad,
				sim_rules)
		out["turret_share"] = ShellAim.turret_share(target.def, shooter_pos.distance_to(target.pos), gun.base_disp_rad,
				sim_rules)
	return out


## For the HUD armour outline: what the gun would do to every face of [param target] as seen from
## [param shooter_pos]. Returns `{part: {face: {visible, h, result, effective_mm, theta, r, damage, ricochet_chance}}}` for part
## `hull` and, unless the target is a casemate, `turret`; faces are `front` / `side` / `rear`; each entry also has `ricochet_chance` (see [method expected]: a face turned away
## (`visible` false) or seen square shows 0, a front or glancing face the chance, Brace included). Both parts are listed so the
## HUD can show the turret too, although under ADR 0015 the hull is the main target (a shot hits the turret only when it
## strays up or arcs in, see [method expected_vs_tank]). `side` is the side facing the shooter;
## a face with `visible` false points away from the shooter (h is then 90 deg and the numbers are for a grazing
## shot). Distance = shooter to the part's centre.
static func expected_per_face(gun: GunDef, shooter_pos: Vector2, target: TankState, rules: ArmourRules,
		ammo: String = "") -> Dictionary:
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
			var e := expected(gun, distance, target.def, face, h, rules, ammo, target.mods.ricochet_add)
			e["visible"] = dot > 0.0
			if dot <= 0.0:   # a face turned away cannot be hit: no chance (its h of 90 deg would count as glancing)
				e["ricochet_chance"] = 0.0
			e["h"] = h
			out[part][face] = e
	return out

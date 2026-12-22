extends RefCounted
## Measures of how a gun sits on a turret, on the actual triangles (tests/unit/test_garage_gun_mounts.gd and tools/garage_gun_mounts.gd).
## Everything is in the gun's own frame (z = gun axis, front = -Z; x = left-right; y = up), metres. No class_name: use `preload`.
##
## [method penetration]: rays along the gun axis. Per ray `gun rear-most hit - turret front-most hit`; the largest is how far the gun's mounting
## geometry enters the turret (negative = it ends in front of the turret).
## [method slit]: rays across the tank (x). An empty cell of the side silhouette is see-through when the nearest material in front of it in its row
## is gun and the next material behind it is turret (both within [constant REACH_M]); the longest horizontal run of a row is its slit. Rows inside the height
## of the gun's mounting geometry ([method mount_band]) are the joint itself; see-through rows above / below it are openings around the joint.
## A gap hidden from the side by a turret cheek does not show here; [method penetration] is what catches it.

## Grid cell of the side silhouette and of the axial rays.
const CELL_M: float = 0.004
## How far in front of / behind a see-through cell the bounding material may be: more than this is open space (a muzzle brake), not a mount gap.
const REACH_M: float = 0.45
## The side silhouette covers this much ahead of and behind the gun's pivot, and this much around it in height.
const AHEAD_M: float = 1.6
const BEHIND_M: float = 1.2
const HALF_HEIGHT_M: float = 0.7
const HALF_WIDTH_M: float = 0.8
## How much of the gun's rear end counts as its mounting geometry ([method mount_band]).
const PLUG_M: float = 0.05


## Triangles (3 points each) of [param mi] in the frame of [param gun].
static func faces_in_gun_frame(mi: MeshInstance3D, gun: MeshInstance3D, tank: Node) -> PackedVector3Array:
	var to_gun := GarageFit.relative_transform(gun, tank).affine_inverse()
	return to_gun * GarageFit.faces_in(mi, tank)


## Orthographic depth raster of [param faces] seen along axis [param w] onto axes [param u] / [param v] (0 = x, 1 = y, 2 = z): per cell centre
## the smallest (or with [param take_max] the largest) w coordinate hit, INF where no triangle is hit.
static func raster(faces: PackedVector3Array, u: int, v: int, w: int, lo: Vector2, nu: int, nv: int, take_max: bool) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(nu * nv)
	out.fill(INF)
	for t in range(faces.size() / 3):
		var a := faces[t * 3]
		var b := faces[t * 3 + 1]
		var c := faces[t * 3 + 2]
		var p := Vector2(a[u], a[v])
		var q := Vector2(b[u], b[v])
		var r := Vector2(c[u], c[v])
		var area := (q - p).cross(r - p)
		if absf(area) < 1e-10:
			continue   # seen edge on: the neighbouring faces cover it
		var mn := p.min(q).min(r)
		var mx := p.max(q).max(r)
		var i0 := maxi(0, ceili((mn.x - lo.x) / CELL_M - 0.5))
		var i1 := mini(nu - 1, floori((mx.x - lo.x) / CELL_M - 0.5))
		var j0 := maxi(0, ceili((mn.y - lo.y) / CELL_M - 0.5))
		var j1 := mini(nv - 1, floori((mx.y - lo.y) / CELL_M - 0.5))
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var s := lo + Vector2(float(i) + 0.5, float(j) + 0.5) * CELL_M
				var wq := (s - p).cross(r - p) / area
				var wr := (q - p).cross(s - p) / area
				var wp := 1.0 - wq - wr
				if wp < -1e-6 or wq < -1e-6 or wr < -1e-6:
					continue
				var d := a[w] * wp + b[w] * wq + c[w] * wr
				var k := j * nu + i
				if is_inf(out[k]) or (d > out[k] if take_max else d < out[k]):
					out[k] = d
	return out


## `{depth: largest penetration along the axis (-INF when no ray hits both), area_cm2: cross-section that enters at least [param min_depth]}`.
static func penetration(turret: PackedVector3Array, gun: PackedVector3Array, min_depth: float = 0.05) -> Dictionary:
	var lo := Vector2(-HALF_WIDTH_M, -HALF_HEIGHT_M)
	var nu := roundi(2.0 * HALF_WIDTH_M / CELL_M)
	var nv := roundi(2.0 * HALF_HEIGHT_M / CELL_M)
	var front := raster(turret, 0, 1, 2, lo, nu, nv, false)
	var rear := raster(gun, 0, 1, 2, lo, nu, nv, true)
	var depth := -INF
	var cells := 0
	for k in nu * nv:
		if is_inf(front[k]) or is_inf(rear[k]):
			continue
		var d := rear[k] - front[k]
		depth = maxf(depth, d)
		if d >= min_depth:
			cells += 1
	return {"depth": depth, "area_cm2": float(cells) * CELL_M * CELL_M * 10000.0}


## The height (`[low, high]`, y) of the gun's mounting geometry: what its rear-most [constant PLUG_M] spans (the neck / cradle / mantlet back that
## goes into the turret). Taken from the gun alone, so a gun moved away from its turret keeps the same band.
static func mount_band(gun: PackedVector3Array) -> Vector2:
	var rear := -INF
	for p in gun:
		rear = maxf(rear, p.z)
	var band := Vector2(INF, -INF)
	for p in gun:
		if p.z >= rear - PLUG_M:
			band = Vector2(minf(band.x, p.y), maxf(band.y, p.y))
	return band


## The see-through air behind the gun in the side view. `rows` = `[y, longest see-through run]` of every row that has one (bottom to top);
## `mount` / `above` / `below` summarise the rows inside [method mount_band] and outside it: `{length: longest run, height: rows with a run of
## at least [param min_run], area: those rows' longest runs x the cell (m2), from, to: the lowest and highest such row}`.
static func slit(turret: PackedVector3Array, gun: PackedVector3Array, min_run: float = 0.01) -> Dictionary:
	var lo := Vector2(-AHEAD_M, -HALF_HEIGHT_M)
	var nu := roundi((AHEAD_M + BEHIND_M) / CELL_M)
	var nv := roundi(2.0 * HALF_HEIGHT_M / CELL_M)
	var t := raster(turret, 2, 1, 0, lo, nu, nv, false)
	var g := raster(gun, 2, 1, 0, lo, nu, nv, false)
	var reach := roundi(REACH_M / CELL_M)
	var rows: Array[Vector2] = []
	for j in nv:
		var turret_behind := PackedInt32Array()   # per cell: index of the next turret cell at or behind it
		turret_behind.resize(nu)
		var next := 1 << 30
		for i in range(nu - 1, -1, -1):
			if not is_inf(t[j * nu + i]):
				next = i
			turret_behind[i] = next
		var last_gun := -(1 << 30)   # the nearest material in front, when it is gun
		var run := 0
		var longest := 0
		for i in nu:
			var k := j * nu + i
			if not is_inf(t[k]):
				longest = maxi(longest, run)   # a run counts only when it ends on the turret: one ending on gun is a hole in the gun itself
				run = 0
				last_gun = i if not is_inf(g[k]) else -(1 << 30)
			elif not is_inf(g[k]):
				last_gun = i
				run = 0
			elif i - last_gun <= reach and turret_behind[i] - i <= reach:
				run += 1
		if longest > 0:
			rows.append(Vector2(lo.y + (float(j) + 0.5) * CELL_M, float(longest) * CELL_M))
	var band := mount_band(gun)
	return {"rows": rows, "band": band, "mount": _zone(rows, band.x, band.y, min_run), "above": _zone(rows, band.y, INF, min_run),
		"below": _zone(rows, -INF, band.x, min_run)}


static func _zone(rows: Array[Vector2], y_lo: float, y_hi: float, min_run: float) -> Dictionary:
	var out := {"length": 0.0, "height": 0.0, "area": 0.0, "from": 0.0, "to": 0.0}
	var first := true
	for r in rows:
		if r.x < y_lo or r.x > y_hi:
			continue
		out["length"] = maxf(float(out["length"]), r.y)
		if r.y < min_run - 1e-6:
			continue
		out["height"] = float(out["height"]) + CELL_M
		out["area"] = float(out["area"]) + r.y * CELL_M
		if first:
			out["from"] = r.x
			first = false
		out["to"] = r.x
	return out


## One line for a zone of [method slit], centimetres.
static func zone_text(z: Dictionary) -> String:
	if float(z["height"]) <= 0.0:
		return "%.1f cm" % (float(z["length"]) * 100.0)
	return "%.1f cm long x %.1f cm high (y %+.0f..%+.0f cm)" % [float(z["length"]) * 100.0, float(z["height"]) * 100.0, float(z["from"]) * 100.0, float(z["to"]) * 100.0]


## `{depth, area_cm2, mount, above, below, rows, band}` of a built [param tank] (its Turret and Gun), the gun moved [param forward] metres out.
static func measure(tank: Node3D, forward: float = 0.0) -> Dictionary:
	var gun := tank.find_child("Gun", true, false) as MeshInstance3D
	var turret := tank.find_child("Turret", true, false) as MeshInstance3D
	var t := faces_in_gun_frame(turret, gun, tank)
	var g := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -forward)) * faces_in_gun_frame(gun, gun, tank)
	var out := penetration(t, g)
	out.merge(slit(t, g))
	return out


## The assemblies with a reported gap (the first four) and the Kestrel's two guns on the Stuart turret: `[faction, turret model, turret part, gun model, gun part, gun family]`.
const CASES: Array[Array] = [
	["allies", "stuart", "", "gx_al_medium5", "", "medium"],
	["allies", "gx_stuart_patrol", "", "gx_al_medium5", "", "medium"],
	["axis", "pz2", "", "gx_ax_light5", "Gun_gx_ac_ax5", "autocannon"],
	["axis", "pz2", "Turret_f_37", "gx_ax_light5", "Gun_gx_ac_ax5", "autocannon"],
	["allies", "stuart", "", "gx_al_light5", "", "light"],
	["allies", "stuart", "", "gx_al_light5", "Gun_gx_ac_al5", "autocannon"],
]


static func case_name(c: Array) -> String:
	return "%s%s + %s%s" % [c[1], (":" + str(c[2])) if c[2] != "" else "", c[3], (":" + str(c[4])) if c[4] != "" else ""]


## The built tank of a [constant CASES] row through the view's entries ([method GarageArt.build], light hull T0); null when the view has no
## such turret (light, T0 / T1) or T5 gun. A row whose family is "-" (tools/garage_gun_mounts.gd `--extra`: any models and parts) is put
## together through [method GarageBuilder.build_parts].
static func build_case(art: GarageArt, c: Array) -> Node3D:
	var faction := str(c[0])
	if str(c[5]) == "-":
		var hull := art.entry(faction, "hull", "light", 0)
		return GarageBuilder.build_parts({"model": hull["model"]}, {"model": c[1], "part": c[2]}, {"model": c[3], "part": c[4]})
	var turret_tier := -1
	for tier in 2:
		var e := art.entry(faction, "turret", "light", tier)
		if e.get("model") == c[1] and e.get("part") == c[2]:
			turret_tier = tier
	var gun := art.entry(faction, "gun", str(c[5]), 5)
	if turret_tier < 0 or gun.get("model") != c[3] or gun.get("part") != c[4]:
		return null
	return art.build(faction, {"hull": {"family": "light", "tier": 0}, "turret": {"family": "light", "tier": turret_tier},
		"gun": {"family": c[5], "tier": 5}, "casemate": false})

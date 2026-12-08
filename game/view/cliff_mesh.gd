class_name CliffMesh
extends RefCounted
## The mesh of the `terrain: cliff` obstacles (`world.json` `map.cliff`): built at load from the polygon of each cliff, all in one mesh.
## Subdivided vertical sides, an uneven top, and **inward-only** noise: every vertex moves from the footprint edge towards the inside
## (never outside), so what you see is what blocks (the sim's polygon is the cliff's outline, only worn down a little). The noise is
## FastNoiseLite seeded by the obstacle id ([method MapMath.hash01]), never a runtime random number: same map -> same bytes.
##
## Per cliff: for every polygon edge a grid of `segment_m` x `row_m` quads (own vertices per edge, so the corners stay hard and the
## edge keeps smooth normals), a top made of rings shrinking from the (inset) outline to the centroid, vertex colour (r = g = b) = a
## per-cliff brightness variation. Triangles front face = clockwise like the rest of Godot. Pure; no nodes.


## One mesh with every obstacle of [param cliffs] (convex polygons with `height_m`); null when the list is empty. [param cfg] = `map.cliff`.
static func build(cliffs: Array[ObstacleDef], cfg: Dictionary) -> ArrayMesh:
	if cliffs.is_empty():
		return null
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for ob in cliffs:
		_add_cliff(ob, cfg, verts, normals, colors, uvs, indices)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A stable 0..1 number from a string with a proper avalanche (MapMath.hash01 is linear in the last characters: neighbouring ids / keys give
## neighbouring numbers). For the look-study choices (height, tiers, seeds, prop placement).
static func mix01(text: String) -> float:
	var x := text.hash() & 0xFFFFFFFF
	x = ((x >> 16) ^ x) * 0x45d9f3b & 0xFFFFFFFF
	x = ((x >> 16) ^ x) * 0x45d9f3b & 0xFFFFFFFF
	x = (x >> 16) ^ x
	return float(x & 0xFFFFF) / 1048576.0


## The look keys below default to "off" (today's look) when a `map.cliff` block does not have them.
static func _f(cfg: Dictionary, key: String, default: float) -> float:
	return float(cfg.get(key, default))


## How far the surface point at ground position [param p] (x, z) and height [param y] of the cliff [param ob] is moved inwards, in
## metres: 0 .. `inset_max_m` (less at the foot, at most `inset_inner_frac` of the polygon's inner radius). [param noise] is the cliff's own noise.
static func inset_at(p: Vector2, y: float, ob: ObstacleDef, cfg: Dictionary, noise: FastNoiseLite) -> float:
	return _inset_core(p, y, y, ob.height_m, ob, cfg, noise)


## [method inset_at] for a wall that starts at the height 0 of its own tier: [param y] = world height (noise, strata), [param y_loc] =
## height above the foot of this tier, [param h_tier] = the tier's height (the batter grows with y_loc / h_tier).
static func _inset_core(p: Vector2, y: float, y_loc: float, h_tier: float, ob: ObstacleDef, cfg: Dictionary, noise: FastNoiseLite) -> float:
	var h := maxf(h_tier, 0.001)
	var cap := minf(float(cfg["inset_max_m"]), float(cfg["inset_inner_frac"]) * _inner_radius(ob.poly))
	var ns := float(cfg["noise_scale_m"])
	var hi := _f(cfg, "noise_hi_mult", 2.3)   # the second octave: at the default 2.3 its wavelength (~2.6 m) is about the column spacing (aliasing = a sawtooth outline)
	var wh := _f(cfg, "noise_hi_weight", 0.45)
	var n := (1.0 - wh) * noise.get_noise_3d(p.x / ns, y / ns, p.y / ns) + wh * noise.get_noise_3d(p.x * hi / ns, y * hi / ns, p.y * hi / ns)
	var foot := float(cfg["foot_inset_frac"])
	var k := foot + (1.0 - foot) * clampf(y_loc / h, 0.0, 1.0)   # the batter: the wall leans inwards towards the top
	# strata: a sawtooth in height (phase wandering along the wall) steps the face inwards, then back out: ledges
	var saw := fposmod(y / float(cfg["ledge_h_m"]) + 0.5 * noise.get_noise_3d(p.x / ns * 0.5, 0.0, p.y / ns * 0.5), 1.0)
	var ledge := float(cfg["ledge_frac"])
	var fade := _f(cfg, "rim_ledge_fade_m", 0.0)
	if fade > 0.0:   # the sawtooth of the strata wraps from 1 to 0 at one height: fade it out under the rim so the outline gets no teeth
		ledge *= smoothstep(0.0, 1.0, (h - y_loc) / fade)
	var v := k * (0.15 + 0.85 * clampf(0.5 + 0.7 * n, 0.0, 1.0)) + ledge * saw * k
	var out := cap * clampf(v, 0.0, 1.0)
	var wob := _f(cfg, "rim_wobble_m", 0.0)
	if wob > 0.0:   # a slow in-and-out of the whole outline (wavelength ~ rim_wobble_scale_m), strongest at the top
		var ws := maxf(_f(cfg, "rim_wobble_scale_m", 12.0), 0.1)
		out += wob * k * k * (0.5 + 0.5 * noise.get_noise_2d(p.x / ws + 57.0, p.y / ws))
	return out


## The visual height of the cliff [param ob]: its `height_m` times a per-island factor between `height_k_min` and `height_k_max`
## (by id hash; 1 = as the sim). Visual only: the sim keeps `height_m`.
static func visual_height(ob: ObstacleDef, cfg: Dictionary) -> float:
	var k0 := _f(cfg, "height_k_min", 1.0)
	var k1 := _f(cfg, "height_k_max", 1.0)
	return ob.height_m * (k0 + (k1 - k0) * mix01(ob.id + "_vh"))


## The heights of the tops of the tiers of [param ob] (ascending, the last = [method visual_height]); one entry = a plain cliff. The count is
## `terrace_tiers_min` .. `terrace_tiers_max` by id hash; the lower tiers are the taller ones.
static func tier_tops(ob: ObstacleDef, cfg: Dictionary) -> PackedFloat32Array:
	var h := visual_height(ob, cfg)
	var tmin := maxi(int(_f(cfg, "terrace_tiers_min", 1.0)), 1)
	var tmax := maxi(int(_f(cfg, "terrace_tiers_max", 1.0)), tmin)
	var n := clampi(tmin + int(mix01(ob.id + "_tiers") * float(tmax - tmin + 1)), tmin, tmax)
	var tops := PackedFloat32Array()
	if n <= 1:
		tops.append(h)
		return tops
	var w := PackedFloat32Array()
	var sum := 0.0
	for t in n:
		var x := (1.0 + 0.7 * mix01("%s_tier%d" % [ob.id, t])) * (1.0 + 0.35 * float(n - 1 - t))
		w.append(x)
		sum += x
	var acc := 0.0
	for t in n:
		acc += w[t]
		tops.append(h * acc / sum)
	tops[n - 1] = h
	return tops


## Height of the top of the cliff [param ob] at the ground point [param p] (the uneven top: visual height + up to `top_bump_m`, minus the rim erosion).
static func top_y(ob: ObstacleDef, cfg: Dictionary, p: Vector2, noise: FastNoiseLite) -> float:
	return visual_height(ob, cfg) + float(cfg["top_bump_m"]) * top_noise(noise, p) - rim_drop(ob, cfg, noise, p, _depth(ob.poly, p)) + top_shape(ob, cfg, p)


## The dome / tilt of the whole top at [param xz] (m): `top_dome_m` (the middle higher than the rim, 0.5-1.5x by island) plus a `top_tilt_m`
## slope towards a side picked by the island's hash. 0 when both keys are 0.
static func top_shape(ob: ObstacleDef, cfg: Dictionary, xz: Vector2) -> float:
	var dome := _f(cfg, "top_dome_m", 0.0)
	var tilt := _f(cfg, "top_tilt_m", 0.0)
	if dome == 0.0 and tilt == 0.0:
		return 0.0
	var r := 0.0
	for pt in ob.poly.points:
		r = maxf(r, pt.distance_to(ob.poly.centroid))
	var d := (xz - ob.poly.centroid) / maxf(r, 0.001)
	var amp := 0.5 + mix01(ob.id + "_dome")
	var a := mix01(ob.id + "_tilt") * TAU
	return amp * (dome * (1.0 - clampf(d.length_squared(), 0.0, 1.0)) + tilt * d.dot(Vector2(cos(a), sin(a))))


## The top's unevenness at [param p], -1..1: knobbly (3 m) plus a slow swell (11 m).
static func top_noise(noise: FastNoiseLite, p: Vector2) -> float:
	return 0.6 * noise.get_noise_2d(p.x * 0.31 + 11.0, p.y * 0.31) + 0.4 * noise.get_noise_2d(p.x * 0.09 + 3.0, p.y * 0.09)


## How far the top is lowered at the ground point [param xz] that lies [param depth] m inside the outline (`rim_notch_m` notches ~7 m wide and
## `rim_erode_m` low eroded sections ~28 m wide, fading out over `rim_fall_m` from the outline); 0 when both are off.
static func rim_drop(ob: ObstacleDef, cfg: Dictionary, noise: FastNoiseLite, xz: Vector2, depth: float) -> float:
	var notch := _f(cfg, "rim_notch_m", 0.0)
	var erode := _f(cfg, "rim_erode_m", 0.0)
	if notch <= 0.0 and erode <= 0.0:
		return 0.0
	var w := clampf(1.0 - depth / maxf(_f(cfg, "rim_fall_m", 7.0), 0.1), 0.0, 1.0)
	if w <= 0.0:
		return 0.0
	var ns := maxf(_f(cfg, "rim_notch_scale_m", 7.0), 0.1)
	var es := maxf(_f(cfg, "rim_erode_scale_m", 28.0), 0.1)
	var a := smoothstep(-0.1, 0.65, noise.get_noise_2d(xz.x / ns + 41.0, xz.y / ns))
	var b := smoothstep(0.15, 0.6, noise.get_noise_2d(xz.x / es + 97.0, xz.y / es))
	return w * (notch * a + erode * b)


## The final inset of the top outline (m) at the point [param p] of the polygon edge [param edge] (moved along -normal): where the rim of
## the cliff stands, for props placed along it.
static func rim_inset_at(ob: ObstacleDef, cfg: Dictionary, noise: FastNoiseLite, p: Vector2, edge: int, t: float = 0.5) -> float:
	var tops := tier_tops(ob, cfg)
	var nt := tops.size()
	var h_tier := tops[nt - 1] - (tops[nt - 2] if nt > 1 else 0.0)
	var rho := _f(cfg, "rim_round_m", 0.0)
	return _clip_inset(ob.poly, edge, p, column_dir(ob.poly, cfg, edge, t), _total_inset(p, tops[nt - 1], h_tier, h_tier, nt - 1, 1.3 * rho, ob, cfg, noise, tops), cfg)


static func _noise_for(ob: ObstacleDef) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = int(MapMath.hash01(ob.id) * 100000.0) + 7
	n.frequency = 1.0
	return n


static func _inner_radius(poly: ConvexPoly) -> float:
	var r := INF
	for e in poly.points.size():
		r = minf(r, absf((poly.centroid - poly.points[e]).dot(poly.normals[e])))
	return r


## Distance (m) of [param p] inside the convex [param poly], counted from the nearest edge (negative outside).
static func _depth(poly: ConvexPoly, p: Vector2) -> float:
	var d := INF
	for e in poly.points.size():
		d = minf(d, -(p - poly.points[e]).dot(poly.normals[e]))
	return d


## The width of the shelf above tier [param u] at [param p] (m): `terrace_shelf_m` +- `terrace_shelf_var` of it by noise; with
## `terrace_one_sided` it only runs along one side of the island (a direction by hash, per tier) and pinches out to 0 towards the others.
static func _shelf_w(p: Vector2, u: int, cfg: Dictionary, noise: FastNoiseLite, ob: ObstacleDef) -> float:
	var ns := float(cfg["noise_scale_m"])
	var v := clampf(0.5 + 0.7 * noise.get_noise_3d(p.x / ns * 0.7, 17.0 * float(u + 1), p.y / ns * 0.7), 0.0, 1.0)
	var sv := _f(cfg, "terrace_shelf_var", 0.5)
	var w := _f(cfg, "terrace_shelf_m", 0.0) * (1.0 - sv + 2.0 * sv * v)
	if _f(cfg, "terrace_one_sided", 0.0) > 0.0:
		var to := p - ob.poly.centroid
		var a := mix01("%s_side%d" % [ob.id, u]) * TAU
		var cs := to.normalized().dot(Vector2(cos(a), sin(a))) if to.length() > 0.001 else 0.0
		w *= smoothstep(-0.1, 0.55, cs)
	return w


## The whole inset of a vertex in tier [param tier]: the wall's own inset (scaled by `terrace_wall_k` when there are tiers), on top of what the
## tiers below ended with (their top inset plus the shelf: a tier never starts further out than the one under it ended, so a shelf
## is never negative and pinches out to a plain taller wall), plus [param extra] of the rounded rim, never more than 0.75 of the polygon's inner
## radius (inward only, never through the island). [param tops] = [method tier_tops] (needed for tier > 0).
static func _total_inset(p: Vector2, y: float, y_loc: float, h_tier: float, tier: int, extra: float, ob: ObstacleDef, cfg: Dictionary,
		noise: FastNoiseLite, tops: PackedFloat32Array = PackedFloat32Array()) -> float:
	var d := _inset_core(p, y, y_loc, h_tier, ob, cfg, noise)
	var wk := 1.0
	if tier > 0 or _f(cfg, "terrace_tiers_max", 1.0) > 1.0:
		wk = _f(cfg, "terrace_wall_k", 1.0)
	d *= wk
	for u in tier:
		var hu := tops[u] - (tops[u - 1] if u > 0 else 0.0)
		d += _inset_core(p, tops[u], hu, hu, ob, cfg, noise) * wk + _shelf_w(p, u, cfg, noise, ob)
	return _soft_cap(d + extra, _inner_radius(ob.poly))


## [param d] limited to 0.75 of the inner radius [param inner]: unchanged up to 0.4 of it, then eased in (no kink, so a stack of shelves does
## not flatten into a hard line along the outline).
static func _soft_cap(d: float, inner: float) -> float:
	var k0 := 0.4 * inner
	var top := 0.75 * inner
	if d <= k0:
		return d
	return k0 + (top - k0) * (1.0 - exp(-(d - k0) / (top - k0)))


## The inward direction of the column at [param t] (0..1) along polygon edge [param edge]: with `inset_dir_smooth` the bisectors of the two corners
## blended along the edge (a smooth offset curve), else the plain -normal (an inward offset of the polygon by more than a few metres then folds
## into a sawtooth with one tooth per polygon edge).
static func column_dir(poly: ConvexPoly, cfg: Dictionary, edge: int, t: float) -> Vector2:
	var n := poly.points.size()
	if _f(cfg, "inset_dir_smooth", 0.0) <= 0.0:
		return -poly.normals[edge]
	var a := _corner_dir(poly, edge)
	var b := _corner_dir(poly, (edge + 1) % n)
	var d := a.lerp(b, t)
	return d.normalized() if d.length() > 0.0001 else -poly.normals[edge]


static func _corner_dir(poly: ConvexPoly, i: int) -> Vector2:
	var n := poly.points.size()
	var d := -(poly.normals[(i + n - 1) % n] + poly.normals[i])
	return d.normalized() if d.length() > 0.0001 else -poly.normals[i]


## [param d] shortened so that the point p + dir * d stays inside the polygon: a point near a sharp corner moved straight inwards from its edge
## could leave through the neighbouring edges (checked against the 3 edges on each side).
static func _clip_inset(poly: ConvexPoly, edge: int, p: Vector2, dir: Vector2, d: float, cfg: Dictionary = {}, thick: float = -1.0) -> float:
	var n := poly.points.size()
	if _f(cfg, "inset_local_cap", 0.0) > 0.0:
		# the inset stays within 0.375 of the local thickness of the island, so the two sides of a narrow end (a tip) never cross
		# each other and the top never folds into a spike
		if thick < 0.0:
			thick = local_thickness(poly, p, dir)
		return _soft_cap(d, 0.5 * thick)
	for k in range(-3, 4):
		if k == 0:
			continue
		var e := posmod(edge + k, n)
		var dn := dir.dot(poly.normals[e])
		if dn > 0.0001:
			var room := -(p - poly.points[e]).dot(poly.normals[e]) / dn   # distance along dir to that edge's line
			d = minf(d, maxf(room * 0.97, 0.0))
	return d


## The local thickness (m) of the convex polygon [param poly] at its edge point [param p] looking along [param dir]: the smallest of the chords
## along dir and along dir turned by +-30 degrees (each times the cosine of the turn): large on a long straight side, small near a tip.
static func local_thickness(poly: ConvexPoly, p: Vector2, dir: Vector2) -> float:
	var best := INF
	for deg in [0.0, 30.0, -30.0]:
		var ang := deg_to_rad(deg)
		var rd := dir.rotated(ang)
		var chord := INF
		for e in poly.points.size():
			var dn := rd.dot(poly.normals[e])
			if dn > 0.0001:
				chord = minf(chord, -(p - poly.points[e]).dot(poly.normals[e]) / dn)
		if chord < INF:
			best = minf(best, chord * cos(ang))
	return maxf(best, 0.0) if best < INF else 1.0e6


static func _add_cliff(ob: ObstacleDef, cfg: Dictionary, verts: PackedVector3Array, normals: PackedVector3Array,
		colors: PackedColorArray, uvs: PackedVector2Array, indices: PackedInt32Array) -> void:
	var poly := ob.poly
	var n := poly.points.size()
	var noise := _noise_for(ob)
	var tops := tier_tops(ob, cfg)
	var nt := tops.size()
	var h := tops[nt - 1]
	var bump := float(cfg["top_bump_m"])
	var tier_bump := _f(cfg, "terrace_bump_m", 0.0)
	var rho := _f(cfg, "rim_round_m", 0.0)
	var tint := 1.0 + (MapMath.hash01(ob.id + "_tint") - 0.5) * 2.0 * float(cfg["tint_var"])
	var col := Color(tint, tint, tint, 1.0)
	var seed01 := mix01(ob.id + "_look")   # per-island look seed (hue, texture offset): uv.y
	# the rows of the walls: tier t = rows from tops[t-1] to tops[t]; a shelf between two tiers; the top tier ends in the shoulder
	var strips: Array[Dictionary] = []
	for t in nt:
		var y0 := tops[t - 1] if t > 0 else 0.0
		var y1 := tops[t]
		var nr := maxi(int(ceil((y1 - y0) / float(cfg["row_m"]))), 1)
		var rows: Array[Dictionary] = []
		for r in nr + 1:
			rows.append({"nom": y0 + (y1 - y0) * float(r) / float(nr), "loc": (y1 - y0) * float(r) / float(nr), "hh": y1 - y0, "tier": t,
				"top": r == nr and t == nt - 1, "bump": tier_bump if (r == nr and t < nt - 1) or (r == 0 and t > 0) else 0.0, "extra": 0.0, "ang": 0.0})
		if t == nt - 1 and rho > 0.0:
			for ang in _SHOULDER_ANGLES:
				rows.append({"nom": y1, "loc": y1 - y0, "hh": y1 - y0, "tier": t, "top": true, "bump": 0.0, "extra": 1.3 * rho * (1.0 - cos(ang)),
					"ang": ang})
		strips.append({"rows": rows, "shelf": false, "tier": t})
		if t < nt - 1:
			var lo: Dictionary = (rows[rows.size() - 1] as Dictionary).duplicate()
			var hi := {"nom": y1, "loc": 0.0, "hh": tops[t + 1] - y1, "tier": t + 1, "top": false, "bump": tier_bump, "extra": 0.0, "ang": 0.0}
			var shelf_rows: Array[Dictionary] = [lo, hi]
			strips.append({"rows": shelf_rows, "shelf": true, "tier": t})
	# the inward direction at each corner: the bisector of the two edge normals (a corner moves along it, an edge point along its normal)
	var corner_dir := PackedVector2Array()
	for i in n:
		var d := -(poly.normals[(i + n - 1) % n] + poly.normals[i])
		corner_dir.append(d.normalized() if d.length() > 0.0001 else -poly.normals[i])
	var ring := PackedVector3Array()   # the top outline (one point per grid column, corners once), for the top surface
	var rim_idx := PackedInt32Array()   # the wall vertex of each ring point (rounded rim: the normals are shared)
	var firsts: Array[PackedInt32Array] = []   # per edge: the first / last column vertex of every row of every strip (corner welding)
	var lasts: Array[PackedInt32Array] = []
	var rim_end := PackedInt32Array()   # the last column of each edge (the corner again), blended too
	for i in n:
		var a := poly.points[i]
		var b := poly.points[(i + 1) % n]
		var elen := a.distance_to(b)
		var ts := column_ts(poly, i, cfg)   # the column positions along the edge, 0..1 (finer at a rounded corner)
		var cols := ts.size() - 1
		var pts: Array[Vector2] = []
		var dirs: Array[Vector2] = []
		var drops := PackedFloat32Array()   # the rim erosion minus the dome of each column (at the final top position)
		var tys := PackedFloat32Array()   # the height of the top of the wall of each column, before the shoulder
		var thicks := PackedFloat32Array()   # the local thickness of the island at each column (inset_local_cap)
		var rounds := PackedFloat32Array()   # the extra inset of the rounded corners at each column
		for c in cols + 1:
			var p := a.lerp(b, ts[c])
			var dir := column_dir(poly, cfg, i, ts[c])
			if c == 0:
				dir = corner_dir[i]
			elif c == cols:
				dir = corner_dir[(i + 1) % n]
			pts.append(p)
			dirs.append(dir)
			var h_top := h - (tops[nt - 2] if nt > 1 else 0.0)
			var thick := local_thickness(poly, p, dir) if _f(cfg, "inset_local_cap", 0.0) > 0.0 else -1.0
			thicks.append(thick)
			var rnd := corner_round(poly, i, ts[c] * elen, elen, cfg)   # the rounded corner: extra inset on the columns near a sharp corner
			rounds.append(rnd)
			var q_top := p + dir * _clip_inset(poly, i, p, dir, _total_inset(p, h, h_top, h_top, nt - 1, 1.3 * rho + rnd, ob, cfg, noise, tops), cfg, thick)
			drops.append(rim_drop(ob, cfg, noise, q_top, _depth(poly, q_top)) - top_shape(ob, cfg, q_top))
			tys.append(h + bump * top_noise(noise, p) - drops[c])
		var outward := Vector3(poly.normals[i].x, 0.0, poly.normals[i].y)
		var f_i := PackedInt32Array()
		var l_i := PackedInt32Array()
		for st in strips:
			var rows: Array = st["rows"]
			var base := verts.size()
			var nrow := rows.size()
			for r in nrow:
				f_i.append(base + r * (cols + 1))
				l_i.append(base + r * (cols + 1) + cols)
			var tier_n := int(st["tier"])
			for r in nrow:
				var rd: Dictionary = rows[r]
				for c in cols + 1:
					var p := pts[c]
					var q := p + dirs[c] * _clip_inset(poly, i, p, dirs[c], _total_inset(p, float(rd["nom"]), float(rd["loc"]), float(rd["hh"]),
						int(rd["tier"]), float(rd["extra"]) + rounds[c], ob, cfg, noise, tops), cfg, thicks[c])
					var yy: float
					var top_here: float
					if int(rd["tier"]) == nt - 1:   # the top tier: eroded rim, uneven top, rounded shoulder
						var weight := float(rd["loc"]) / maxf(float(rd["hh"]), 0.001)
						top_here = tys[c]
						if bool(rd["top"]):
							yy = tys[c] - rho * (1.0 - sin(float(rd["ang"])))
						else:
							yy = float(rd["nom"]) - (drops[c] + rho) * weight
					else:
						yy = float(rd["nom"]) + float(rd["bump"]) * top_noise(noise, p)
						top_here = tops[tier_n] + tier_bump * top_noise(noise, p)
					verts.append(Vector3(q.x, yy, q.y))
					normals.append(Vector3.ZERO)
					colors.append(col)
					uvs.append(Vector2(0.0 if bool(st["shelf"]) else maxf(top_here - yy, 0.0), seed01))
					if r == nrow - 1 and not bool(st["shelf"]) and tier_n == nt - 1:
						if c < cols:
							ring.append(Vector3(q.x, yy, q.y))
							rim_idx.append(verts.size() - 1)
						else:
							rim_end.append(verts.size() - 1)
			var facing := Vector3.UP if bool(st["shelf"]) else outward
			for r in nrow - 1:
				for c in cols:
					var v00 := base + r * (cols + 1) + c
					_quad(verts, normals, indices, v00, v00 + 1, v00 + cols + 2, v00 + cols + 1, facing)
			for k in range(base, verts.size()):
				normals[k] = normals[k].normalized() if normals[k].length() > 0.0 else Vector3.UP
		firsts.append(f_i)
		lasts.append(l_i)
	var smooth_cos := cos(deg_to_rad(_f(cfg, "corner_smooth_deg", 0.0)))
	if _f(cfg, "corner_smooth_deg", 0.0) > 0.0:   # the polygon corners are separate vertices: weld the normals where the wall bends only a little
		for i in n:
			var j := (i + 1) % n
			if poly.normals[i].dot(poly.normals[j]) < smooth_cos and corner_round(poly, i, elen_of(poly, i), elen_of(poly, i), cfg) <= 0.0:
				continue
			for k in lasts[i].size():
				var nn := (normals[lasts[i][k]] + normals[firsts[j][k]]).normalized()
				normals[lasts[i][k]] = nn
				normals[firsts[j][k]] = nn
	var top_base := verts.size()
	_add_top(ob, cfg, ring, verts, normals, colors, uvs, indices, col, noise, seed01)
	if rho > 0.0:   # a rounded rim: the top outline and the last wall row share one normal (no knife edge in the light)
		for j in rim_idx.size():
			var nn := (normals[rim_idx[j]] + Vector3.UP).normalized()
			normals[rim_idx[j]] = nn
			normals[top_base + j] = nn
		for k in rim_end:
			normals[k] = (normals[k] + Vector3.UP).normalized()


static func elen_of(poly: ConvexPoly, edge: int) -> float:
	return poly.points[edge].distance_to(poly.points[(edge + 1) % poly.points.size()])


## The columns along polygon edge [param edge] as fractions 0..1: every `segment_m` (as ever), and at a sharp corner (`corner_round_m` > 0, a turn of more than
## `corner_round_min_turn_deg`) five columns over the rounded part so the round has a shape.
static func column_ts(poly: ConvexPoly, edge: int, cfg: Dictionary) -> PackedFloat32Array:
	var len := elen_of(poly, edge)
	var uni := maxi(int(ceil(len / float(cfg["segment_m"]))), 1)
	var t0 := corner_tangent(poly, edge, true, cfg)
	var t1 := corner_tangent(poly, edge, false, cfg)
	var out := PackedFloat32Array()
	out.append(0.0)
	if t0 > 0.0:
		for k in range(1, 5):
			out.append(t0 * float(k) / 4.0 / len)
	for c in range(1, uni):
		var f := float(c) / float(uni)
		if (t0 > 0.0 and f * len < t0 + 0.4) or (t1 > 0.0 and (1.0 - f) * len < t1 + 0.4):
			continue
		out.append(f)
	if t1 > 0.0:
		for k in range(4, 0, -1):
			out.append(1.0 - t1 * float(k) / 4.0 / len)
	out.append(1.0)
	return out


## The tangent length (m) of the rounding of the corner at the start ([param start]) or the end of polygon edge [param edge]: `corner_round_m` x tan(turn / 2),
## at most 0.45 of the edge; 0 when the corner turns less than `corner_round_min_turn_deg` or the key is 0.
static func corner_tangent(poly: ConvexPoly, edge: int, start: bool, cfg: Dictionary) -> float:
	var rf := _f(cfg, "corner_round_m", 0.0)
	if rf <= 0.0:
		return 0.0
	var n := poly.points.size()
	var next := (edge + 1) % n
	var turn := acos(clampf(poly.normals[(edge + n - 1) % n if start else edge].dot(poly.normals[edge if start else next]), -1.0, 1.0))
	if turn < deg_to_rad(_f(cfg, "corner_round_min_turn_deg", 40.0)) or turn > deg_to_rad(170.0):
		return 0.0
	return minf(rf * tan(turn * 0.5), 0.45 * elen_of(poly, edge))


## The extra inset (m) of the column [param s] m along polygon edge [param edge] (of length [param len]) from the rounding of its two corners: the fillet curve
## `R - sqrt(R^2 - (T - d)^2)` d m from a corner (tangent length T, radius R = T / tan(turn / 2)); at the corner vertex itself (d = 0) the bisector offset
## `R / cos(turn / 2) - R`. Inward only. 0 without `corner_round_m`.
static func corner_round(poly: ConvexPoly, edge: int, s: float, len: float, cfg: Dictionary) -> float:
	var best := 0.0
	for start in [true, false]:
		var t := corner_tangent(poly, edge, start, cfg)
		if t <= 0.0:
			continue
		var n := poly.points.size()
		var turn := acos(clampf(poly.normals[(edge + n - 1) % n if start else edge].dot(poly.normals[edge if start else (edge + 1) % n]), -1.0, 1.0))
		var r := t / tan(turn * 0.5)
		var d := s if start else len - s
		if d <= 1.0e-4:
			best = maxf(best, r / cos(turn * 0.5) - r)
		elif d < t:
			best = maxf(best, r - sqrt(maxf(r * r - (t - d) * (t - d), 0.0)))
	return best


const _SHOULDER_ANGLES: Array[float] = [0.5236, 1.0472, 1.5708]


## The top: rings shrinking from the outline [param ring] to the centroid (inside a convex polygon, so never outside), heights = the
## uneven top. Own vertices (the side/top edge stays hard).
static func _add_top(ob: ObstacleDef, cfg: Dictionary, ring: PackedVector3Array, verts: PackedVector3Array, normals: PackedVector3Array,
		colors: PackedColorArray, uvs: PackedVector2Array, indices: PackedInt32Array, col: Color, noise: FastNoiseLite, seed01: float) -> void:
	var rings := maxi(int(cfg["top_rings"]), 1)
	var m := ring.size()
	var c := ob.poly.centroid
	var h := visual_height(ob, cfg)
	var bump := float(cfg["top_bump_m"])
	var base := verts.size()
	for r in rings:   # ring 0 = the outline, ring rings = the centre point (one vertex)
		var k := float(r) / float(rings)
		for i in m:
			var xz := Vector2(ring[i].x, ring[i].z).lerp(c, k)
			var y := ring[i].y if r == 0 else h + bump * top_noise(noise, xz) - rim_drop(ob, cfg, noise, xz, _depth(ob.poly, xz)) + top_shape(ob, cfg, xz)
			verts.append(Vector3(xz.x, y, xz.y))
			normals.append(Vector3.ZERO)
			colors.append(col)
			uvs.append(Vector2(0.0, seed01))
	var centre := verts.size()
	verts.append(Vector3(c.x, h + bump * top_noise(noise, c) - rim_drop(ob, cfg, noise, c, _depth(ob.poly, c)) + top_shape(ob, cfg, c), c.y))
	normals.append(Vector3.ZERO)
	colors.append(col)
	uvs.append(Vector2(0.0, seed01))
	for r in rings - 1:
		for i in m:
			var j := (i + 1) % m
			_quad(verts, normals, indices, base + r * m + i, base + r * m + j, base + (r + 1) * m + j, base + (r + 1) * m + i, Vector3.UP)
	for i in m:   # the last ring to the centre
		var j := (i + 1) % m
		_tri(verts, normals, indices, base + (rings - 1) * m + i, base + (rings - 1) * m + j, centre, Vector3.UP)
	for k in range(base, verts.size()):
		normals[k] = normals[k].normalized() if normals[k].length() > 0.0 else Vector3.UP


static func _quad(verts: PackedVector3Array, normals: PackedVector3Array, indices: PackedInt32Array, a: int, b: int, c: int, d: int,
		facing: Vector3) -> void:
	_tri(verts, normals, indices, a, b, c, facing)
	_tri(verts, normals, indices, a, c, d, facing)


## One triangle, wound so that its front face (clockwise, Godot) looks towards [param facing]; adds its area-weighted normal to the vertices.
static func _tri(verts: PackedVector3Array, normals: PackedVector3Array, indices: PackedInt32Array, a: int, b: int, c: int,
		facing: Vector3) -> void:
	var n := (verts[c] - verts[a]).cross(verts[b] - verts[a])   # the front-face normal of the order a, b, c
	if n.dot(facing) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	if n.length_squared() < 1.0e-12:
		return   # a collapsed triangle
	indices.append(a)
	indices.append(b)
	indices.append(c)
	normals[a] += n
	normals[b] += n
	normals[c] += n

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
	var indices := PackedInt32Array()
	for ob in cliffs:
		_add_cliff(ob, cfg, verts, normals, colors, indices)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## How far the surface point at ground position [param p] (x, z) and height [param y] of the cliff [param ob] is moved inwards, in
## metres: 0 .. `inset_max_m` (less at the foot, at most `inset_inner_frac` of the polygon's inner radius). [param noise] is the cliff's own noise.
static func inset_at(p: Vector2, y: float, ob: ObstacleDef, cfg: Dictionary, noise: FastNoiseLite) -> float:
	var h := maxf(ob.height_m, 0.001)
	var cap := minf(float(cfg["inset_max_m"]), float(cfg["inset_inner_frac"]) * _inner_radius(ob.poly))
	var ns := float(cfg["noise_scale_m"])
	var n := 0.55 * noise.get_noise_3d(p.x / ns, y / ns, p.y / ns) + 0.45 * noise.get_noise_3d(p.x * 2.3 / ns, y * 2.3 / ns, p.y * 2.3 / ns)
	var foot := float(cfg["foot_inset_frac"])
	var k := foot + (1.0 - foot) * clampf(y / h, 0.0, 1.0)   # the batter: the wall leans inwards towards the top
	# strata: a sawtooth in height (phase wandering along the wall) steps the face inwards, then back out: ledges
	var saw := fposmod(y / float(cfg["ledge_h_m"]) + 0.5 * noise.get_noise_3d(p.x / ns * 0.5, 0.0, p.y / ns * 0.5), 1.0)
	var v := k * (0.15 + 0.85 * clampf(0.5 + 0.7 * n, 0.0, 1.0)) + float(cfg["ledge_frac"]) * saw * k
	return cap * clampf(v, 0.0, 1.0)


## Height of the top of the cliff [param ob] at the ground point [param p] (the uneven top: `height_m` + up to `top_bump_m`).
static func top_y(ob: ObstacleDef, cfg: Dictionary, p: Vector2, noise: FastNoiseLite) -> float:
	return ob.height_m + float(cfg["top_bump_m"]) * top_noise(noise, p)


## The top's unevenness at [param p], -1..1: knobbly (3 m) plus a slow swell (11 m).
static func top_noise(noise: FastNoiseLite, p: Vector2) -> float:
	return 0.6 * noise.get_noise_2d(p.x * 0.31 + 11.0, p.y * 0.31) + 0.4 * noise.get_noise_2d(p.x * 0.09 + 3.0, p.y * 0.09)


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


static func _add_cliff(ob: ObstacleDef, cfg: Dictionary, verts: PackedVector3Array, normals: PackedVector3Array,
		colors: PackedColorArray, indices: PackedInt32Array) -> void:
	var poly := ob.poly
	var n := poly.points.size()
	var noise := _noise_for(ob)
	var h := ob.height_m
	var rows := maxi(int(ceil(h / float(cfg["row_m"]))), 1)
	var bump := float(cfg["top_bump_m"])
	var tint := 1.0 + (MapMath.hash01(ob.id + "_tint") - 0.5) * 2.0 * float(cfg["tint_var"])
	var col := Color(tint, tint, tint, 1.0)
	# the inward direction at each corner: the bisector of the two edge normals (a corner moves along it, an edge point along its normal)
	var corner_dir := PackedVector2Array()
	for i in n:
		var d := -(poly.normals[(i + n - 1) % n] + poly.normals[i])
		corner_dir.append(d.normalized() if d.length() > 0.0001 else -poly.normals[i])
	var ring := PackedVector3Array()   # the top outline (one point per grid column, corners once), for the top surface
	for i in n:
		var a := poly.points[i]
		var b := poly.points[(i + 1) % n]
		var cols := maxi(int(ceil(a.distance_to(b) / float(cfg["segment_m"]))), 1)
		var base := verts.size()
		for r in rows + 1:
			var y := h * float(r) / float(rows)
			for c in cols + 1:
				var t := float(c) / float(cols)
				var p := a.lerp(b, t)
				var dir := -poly.normals[i]
				if c == 0:
					dir = corner_dir[i]
				elif c == cols:
					dir = corner_dir[(i + 1) % n]
				var q := p + dir * inset_at(p, y, ob, cfg, noise)
				var yy := y
				if r == rows:
					yy = h + bump * top_noise(noise, p)
				verts.append(Vector3(q.x, yy, q.y))
				normals.append(Vector3.ZERO)
				colors.append(col)
				if r == rows and c < cols:
					ring.append(Vector3(q.x, yy, q.y))
		var outward := Vector3(poly.normals[i].x, 0.0, poly.normals[i].y)
		for r in rows:
			for c in cols:
				var v00 := base + r * (cols + 1) + c
				_quad(verts, normals, indices, v00, v00 + 1, v00 + cols + 2, v00 + cols + 1, outward)
		for k in range(base, verts.size()):
			normals[k] = normals[k].normalized() if normals[k].length() > 0.0 else Vector3.UP
	_add_top(ob, cfg, ring, verts, normals, colors, indices, col, noise)


## The top: rings shrinking from the outline [param ring] to the centroid (inside a convex polygon, so never outside), heights = the
## uneven top. Own vertices (the side/top edge stays hard).
static func _add_top(ob: ObstacleDef, cfg: Dictionary, ring: PackedVector3Array, verts: PackedVector3Array, normals: PackedVector3Array,
		colors: PackedColorArray, indices: PackedInt32Array, col: Color, noise: FastNoiseLite) -> void:
	var rings := maxi(int(cfg["top_rings"]), 1)
	var m := ring.size()
	var c := ob.poly.centroid
	var h := ob.height_m
	var bump := float(cfg["top_bump_m"])
	var base := verts.size()
	for r in rings:   # ring 0 = the outline, ring rings = the centre point (one vertex)
		var k := float(r) / float(rings)
		for i in m:
			var xz := Vector2(ring[i].x, ring[i].z).lerp(c, k)
			var y := ring[i].y if r == 0 else h + bump * top_noise(noise, xz)
			verts.append(Vector3(xz.x, y, xz.y))
			normals.append(Vector3.ZERO)
			colors.append(col)
	var centre := verts.size()
	verts.append(Vector3(c.x, h + bump * top_noise(noise, c), c.y))
	normals.append(Vector3.ZERO)
	colors.append(col)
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

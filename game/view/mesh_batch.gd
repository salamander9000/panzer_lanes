class_name MeshBatch
extends RefCounted
## Collects triangles with vertex colours (many prisms, strips and rings) and commits them as ONE mesh, so a map with hundreds of
## static pieces is a handful of draw calls. Coordinates are 3D (x, y up, z = the sim's z). Flat pieces face up whatever the
## winding of the input; walls face outward (the polygon is a [ConvexPoly], positive winding).

var _verts: PackedVector3Array = PackedVector3Array()
var _normals: PackedVector3Array = PackedVector3Array()
var _colors: PackedColorArray = PackedColorArray()


## Number of triangles collected.
func triangle_count() -> int:
	return _verts.size() / 3


## One triangle with a given [param normal] and [param color] (as is, no winding fix).
func add_triangle(a: Vector3, b: Vector3, c: Vector3, normal: Vector3, color: Color) -> void:
	for v: Vector3 in [a, b, c]:
		_verts.append(v)
		_normals.append(normal)
		_colors.append(color)


## A triangle lying flat at height [param y] facing up (corners swapped when given counter-clockwise from above).
func add_flat_triangle(a: Vector2, b: Vector2, c: Vector2, y: float, color: Color) -> void:
	var area2 := (b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y)   # > 0: clockwise seen from above (front face in Godot)
	if area2 < 0.0:
		var t := b
		b = c
		c = t
	add_triangle(Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(c.x, y, c.y), Vector3.UP, color)


## A flat convex polygon (fan) at height [param y].
func add_flat_polygon(pts: PackedVector2Array, y: float, color: Color) -> void:
	for i in range(1, pts.size() - 1):
		add_flat_triangle(pts[0], pts[i], pts[i + 1], y, color)


## A flat band between two polylines of equal length (the lane outline): quads between consecutive pairs.
func add_flat_strip(left: PackedVector2Array, right: PackedVector2Array, y: float, color: Color) -> void:
	for i in range(mini(left.size(), right.size()) - 1):
		add_flat_triangle(left[i], left[i + 1], right[i + 1], y, color)
		add_flat_triangle(left[i], right[i + 1], right[i], y, color)


## A flat ring (annulus) around [param centre] from [param r_in] to [param r_out] made of [param segments] quads; r_in 0 = a disc.
func add_flat_ring(centre: Vector2, r_in: float, r_out: float, y: float, color: Color, segments: int = 48) -> void:
	for i in segments:
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		if r_in <= 0.0:
			add_flat_triangle(centre, centre + d0 * r_out, centre + d1 * r_out, y, color)
		else:
			add_flat_triangle(centre + d0 * r_in, centre + d0 * r_out, centre + d1 * r_out, y, color)
			add_flat_triangle(centre + d0 * r_in, centre + d1 * r_out, centre + d1 * r_in, y, color)


## A part of a flat ring from angle [param a0] to [param a1] (radians, 0 = +x towards +z, any order, at most a full turn), r_in..r_out.
func add_flat_arc(centre: Vector2, r_in: float, r_out: float, y: float, a0: float, a1: float, color: Color, segments: int = 48) -> void:
	var span := clampf(a1 - a0, 0.0, TAU)
	if span <= 0.0:
		return
	var n := maxi(int(ceil(float(segments) * span / TAU)), 1)
	for i in n:
		var b0 := a0 + span * float(i) / float(n)
		var b1 := a0 + span * float(i + 1) / float(n)
		var d0 := Vector2(cos(b0), sin(b0))
		var d1 := Vector2(cos(b1), sin(b1))
		add_flat_triangle(centre + d0 * r_in, centre + d0 * r_out, centre + d1 * r_out, y, color)
		add_flat_triangle(centre + d0 * r_in, centre + d1 * r_out, centre + d1 * r_in, y, color)


## Prism over the convex [param poly] from [param y0] up to [param y1]: walls in [param wall_color], flat top in [param roof_color].
## No bottom face (nobody looks from below).
func add_prism(poly: ConvexPoly, y0: float, y1: float, wall_color: Color, roof_color: Color) -> void:
	var pts := poly.points
	var n := pts.size()
	for i in range(1, n - 1):
		add_triangle(Vector3(pts[0].x, y1, pts[0].y), Vector3(pts[i].x, y1, pts[i].y), Vector3(pts[i + 1].x, y1, pts[i + 1].y),
			Vector3.UP, roof_color)
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var nrm := poly.normals[i]
		var normal := Vector3(nrm.x, 0.0, nrm.y)
		var a0 := Vector3(a.x, y0, a.y)
		var a1 := Vector3(a.x, y1, a.y)
		var b0 := Vector3(b.x, y0, b.y)
		var b1 := Vector3(b.x, y1, b.y)
		add_triangle(a0, a1, b1, normal, wall_color)
		add_triangle(a0, b1, b0, normal, wall_color)


## The collected triangles as one [ArrayMesh] (null when empty).
func build() -> ArrayMesh:
	if _verts.is_empty():
		return null
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

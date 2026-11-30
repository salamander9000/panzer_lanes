class_name GreyboxMesh
extends RefCounted
## Mesh helpers of the greybox tank ([TankView]): the hull as a prism of the sim's hull hit volume. No rules; the profile
## comes from [method TankDef.hull_profile] (ADR 0030), so what is drawn is the hit box.


## The convex side profile [param profile] (`Vector2(u, y)`, u forward, y up, counter-clockwise, see
## [method TankDef.hull_profile]) extruded across the lateral range [param x0]..[param x1] (m, + = the tank's right) as an
## [ArrayMesh]. Hull frame: front = -Z, so a profile point `(u, y)` becomes `(x, y, -u)`. Surface 0 is the body (bottom, top,
## rear, side caps), surface 1 the **front** end (every rising edge of the profile: the vertical front and a leaning glacis),
## or absent when the profile has none. Flat normals, outward-facing triangles.
static func prism(profile: PackedVector2Array, x0: float, x1: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var front := SurfaceTool.new()
	front.begin(Mesh.PRIMITIVE_TRIANGLES)
	var front_faces := 0
	var n := profile.size()
	if n < 3:
		return mesh
	# side caps: fans over the convex polygon
	for side in [-1.0, 1.0]:
		var x := x1 if side > 0.0 else x0
		for i in range(1, n - 1):
			_tri(body, _p(profile[0], x), _p(profile[i], x), _p(profile[i + 1], x), Vector3(side, 0.0, 0.0))
	# one quad per edge
	for i in n:
		var a := profile[i]
		var b := profile[(i + 1) % n]
		var d := b - a
		if d.length_squared() <= 1e-12:
			continue
		var nrm2 := Vector2(d.y, -d.x).normalized()   # outward for a counter-clockwise polygon
		var nrm := Vector3(0.0, nrm2.y, -nrm2.x)
		var st := front if d.y > 1e-9 else body
		if d.y > 1e-9:
			front_faces += 1
		_tri(st, _p(a, x0), _p(a, x1), _p(b, x1), nrm)
		_tri(st, _p(a, x0), _p(b, x1), _p(b, x0), nrm)
	body.commit(mesh)
	if front_faces > 0:
		front.commit(mesh)
	return mesh


## [param profile] cut at height [param max_y] (the part below it; Sutherland-Hodgman against one half plane, the polygon is
## convex). Used for the track strips along the lower hull.
static func clip_below(profile: PackedVector2Array, max_y: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := profile.size()
	for i in n:
		var a := profile[i]
		var b := profile[(i + 1) % n]
		var a_in := a.y <= max_y
		var b_in := b.y <= max_y
		if a_in:
			out.append(a)
		if a_in != b_in:
			var k := (max_y - a.y) / (b.y - a.y)
			out.append(a + (b - a) * k)
	return out


static func _p(uy: Vector2, x: float) -> Vector3:
	return Vector3(x, uy.y, -uy.x)


## One triangle, wound so that its geometric normal points the way of [param outward] (Godot: clockwise = front face).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
	var geo := (b - a).cross(c - a)
	var pts: Array[Vector3] = [a, b, c]
	if geo.dot(outward) > 0.0:   # counter-clockwise seen from outside: flip it to clockwise
		pts = [a, c, b]
	for p in pts:
		st.set_normal(outward)
		st.add_vertex(p)

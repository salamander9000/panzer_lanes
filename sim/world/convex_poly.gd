class_name ConvexPoly
extends RefCounted
## Convex polygon with outward edge normals. The winding is normalised (positive shoelace area, first point the
## lowest by x then z), so equal shapes given in any winding or start point end up identical.

var points: PackedVector2Array = PackedVector2Array()
## `normals[i]` is the unit outward normal of the edge `points[i] -> points[(i + 1) % n]`.
var normals: PackedVector2Array = PackedVector2Array()
var centroid: Vector2 = Vector2.ZERO
## Axis-aligned bounds.
var min_pt: Vector2 = Vector2.ZERO
var max_pt: Vector2 = Vector2.ZERO


## Builds the polygon from at least 3 points of a convex shape, in any winding.
static func from_points(pts: PackedVector2Array) -> ConvexPoly:
	var p := ConvexPoly.new()
	var n := pts.size()
	var area2 := 0.0
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		area2 += a.x * b.y - b.x * a.y
	# positive winding, starting at the lowest (x, then z) point, so equal shapes give identical arrays
	var first := 0
	for i in n:
		if pts[i].x < pts[first].x or (pts[i].x == pts[first].x and pts[i].y < pts[first].y):
			first = i
	var ordered := PackedVector2Array()
	for i in n:
		ordered.append(pts[(first + i) % n] if area2 >= 0.0 else pts[(first - i + n) % n])
	p.points = ordered
	var sum := Vector2.ZERO
	p.min_pt = ordered[0]
	p.max_pt = ordered[0]
	for i in n:
		var a := ordered[i]
		var b := ordered[(i + 1) % n]
		var e := b - a
		var len := e.length()
		p.normals.append(Vector2(e.y, -e.x) / len if len > 0.0 else Vector2.ZERO)
		sum += a
		p.min_pt = Vector2(minf(p.min_pt.x, a.x), minf(p.min_pt.y, a.y))
		p.max_pt = Vector2(maxf(p.max_pt.x, a.x), maxf(p.max_pt.y, a.y))
	p.centroid = sum / float(n)
	return p

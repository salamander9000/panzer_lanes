class_name Sweep
extends RefCounted
## Segment queries for shells: segment vs convex polygon, segment leaving a rectangle.

const PARALLEL_EPS: float = 1.0e-12


## Clips the segment `a -> b` against [param poly] (Cyrus-Beck). Returns `{hit: bool, t_in, t_out, edge}`:
## `t_in` / `t_out` in 0..1 along the segment where it enters / leaves (`t_out` = 1 when it ends inside),
## `edge` the entered edge index (-1 = the segment starts inside).
static func segment_vs_poly(a: Vector2, b: Vector2, poly: ConvexPoly) -> Dictionary:
	# Vector2 math is 32-bit; the arithmetic below runs on the components as 64-bit floats. Inputs themselves are
	# 32-bit values, so entry points are only good to about 1e-5 m at 100 m distances.
	var ax := float(a.x)
	var ay := float(a.y)
	var dx := float(b.x) - ax
	var dy := float(b.y) - ay
	var t_in := 0.0
	var t_out := 1.0
	var edge := -1
	for i in poly.points.size():
		var n := poly.normals[i]
		var p := poly.points[i]
		var s := n.x * (ax - p.x) + n.y * (ay - p.y)   # > 0: a is outside this edge's half-plane
		var denom := n.x * dx + n.y * dy
		if absf(denom) < PARALLEL_EPS:
			if s > 0.0:
				return {"hit": false}
			continue
		var t := -s / denom
		if denom < 0.0:
			if t > t_in:
				t_in = t
				edge = i
		elif t < t_out:
			t_out = t
		if t_in > t_out:
			return {"hit": false}
	return {"hit": true, "t_in": t_in, "t_out": t_out, "edge": edge}


## Where the segment `a -> b` leaves the rectangle: t in 0..1, 0 when [param a] is already outside, -1 when the
## segment stays inside.
static func rect_exit(a: Vector2, b: Vector2, rect_min: Vector2, rect_max: Vector2) -> float:
	if a.x < rect_min.x or a.x > rect_max.x or a.y < rect_min.y or a.y > rect_max.y:
		return 0.0
	var d := b - a
	var t_exit := INF
	if d.x > 0.0:
		t_exit = minf(t_exit, (rect_max.x - a.x) / d.x)
	elif d.x < 0.0:
		t_exit = minf(t_exit, (rect_min.x - a.x) / d.x)
	if d.y > 0.0:
		t_exit = minf(t_exit, (rect_max.y - a.y) / d.y)
	elif d.y < 0.0:
		t_exit = minf(t_exit, (rect_min.y - a.y) / d.y)
	return t_exit if t_exit < 1.0 else -1.0


## Distance from point [param p] to the segment `a -> b`.
static func point_segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var d := b - a
	var len2 := d.length_squared()
	if len2 <= 0.0:
		return p.distance_to(a)
	var t := clampf((p - a).dot(d) / len2, 0.0, 1.0)
	return p.distance_to(a + d * t)


## Distance from point [param p] to the convex polygon [param poly]: 0 when the point is inside or on its border, else the distance to the
## nearest edge (splash distance to a hull or a structure footprint).
static func point_poly_distance(p: Vector2, poly: ConvexPoly) -> float:
	var inside := true
	var n := poly.points.size()
	var best := INF
	for i in n:
		var a := poly.points[i]
		if poly.normals[i].dot(p - a) > 0.0:
			inside = false
		best = minf(best, point_segment_distance(p, a, poly.points[(i + 1) % n]))
	return 0.0 if inside else best

class_name BotLos
extends RefCounted
## Geometry queries for the bots: line of sight and shot lines against high obstacles / wrecks, low cover as the sim
## applies it (ADR 0014), polygon helpers. Pure, stateless.


## True when the segment `a -> b` crosses any of [param polys] (high obstacles) or a wreck hull.
static func segment_blocked(a: Vector2, b: Vector2, polys: Array[ConvexPoly], wrecks: Array[WreckState]) -> bool:
	var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y))
	var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y))
	for p in polys:
		if _box_miss(p, lo, hi):
			continue
		if Sweep.segment_vs_poly(a, b, p)["hit"]:
			return true
	for w in wrecks:
		var p := w.poly
		if _box_miss(p, lo, hi):
			continue
		if Sweep.segment_vs_poly(a, b, p)["hit"]:
			return true
	return false


## True when a hull hit at [param entry] by a shell flying from [param from] would be stopped by a low obstacle: the
## path crossed a polygon of [param lows] and left it at most [param cover_m] of flight before the entry point (the
## sim's `shells.low_cover_m` rule). Turret hits are never blocked, so do not call this for them.
static func low_cover_blocks(from: Vector2, entry: Vector2, lows: Array[ConvexPoly], cover_m: float) -> bool:
	var len := from.distance_to(entry)
	if len < 1.0e-6:
		return false
	var lo := Vector2(minf(from.x, entry.x), minf(from.y, entry.y))
	var hi := Vector2(maxf(from.x, entry.x), maxf(from.y, entry.y))
	for p in lows:
		if _box_miss(p, lo, hi):
			continue
		var r := Sweep.segment_vs_poly(from, entry, p)
		if r["hit"] and len - float(r["t_out"]) * len <= cover_m:
			return true
	return false


static func _box_miss(p: ConvexPoly, lo: Vector2, hi: Vector2) -> bool:
	return p.max_pt.x < lo.x or p.min_pt.x > hi.x or p.max_pt.y < lo.y or p.min_pt.y > hi.y


## True when [param pt] lies inside (or on the edge of) the convex polygon.
static func contains(poly: ConvexPoly, pt: Vector2) -> bool:
	for i in poly.points.size():
		if poly.normals[i].dot(pt - poly.points[i]) > 0.0:
			return false
	return true


## The convex polygon grown outwards by [param d] metres (mitred corners).
static func inflate(poly: ConvexPoly, d: float) -> ConvexPoly:
	var n := poly.points.size()
	var pts := PackedVector2Array()
	for i in n:
		var n1 := poly.normals[(i - 1 + n) % n]
		var n2 := poly.normals[i]
		var denom := 1.0 + n1.dot(n2)
		pts.append(poly.points[i] + (n1 + n2) * (d / maxf(denom, 0.2)))
	return ConvexPoly.from_points(pts)

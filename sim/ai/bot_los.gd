class_name BotLos
extends RefCounted
## Geometry queries for the bots: line of sight and shot lines against high obstacles / wrecks, low cover as the sim
## applies it (ADR 0014), polygon helpers. Pure, stateless.


## True when the segment `a -> b` crosses any of [param polys] (high obstacles) or a wreck hull ([method Vision.segment_blocked]).
static func segment_blocked(a: Vector2, b: Vector2, polys: Array[ConvexPoly], wrecks: Array[WreckState]) -> bool:
	return Vision.segment_blocked(a, b, polys, wrecks)


## True when a hull hit at [param entry] by a shell flying from [param from] would be stopped by a low obstacle: the
## path crossed a polygon of [param lows] and left it at most [param cover_m] of flight before the entry point (the
## sim's `shells.low_cover_m` rule, implemented by [method Shells.low_cover_blocks]). Turret hits are never blocked, so
## do not call this for them.
static func low_cover_blocks(from: Vector2, entry: Vector2, lows: Array[ConvexPoly], cover_m: float) -> bool:
	return Shells.low_cover_blocks(from, entry, lows, cover_m)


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


## True when the straight line `a -> b` crosses any of [param lows] (a flat shot along it would meet the wall).
static func low_line_crossed(a: Vector2, b: Vector2, lows: Array[ConvexPoly]) -> bool:
	return Vision.segment_blocked(a, b, lows, [] as Array[WreckState])

class_name LanePath
extends RefCounted
## A lane polyline walked from one end, with cumulative lengths: where a unit is after walking `s` metres. Team 0 walks a
## [LaneDef] from its first point, team 1 from its last. Pure; built once per match (not state).

var points: PackedVector2Array = PackedVector2Array()
## Distance from the start to each point (`cum[0] == 0`).
var cum: PackedFloat64Array = PackedFloat64Array()
var length: float = 0.0


## The path of [param lane], reversed when [param reversed].
static func from_lane(lane: LaneDef, reversed: bool) -> LanePath:
	var p := LanePath.new()
	var pts := lane.points
	var n := pts.size()
	for i in n:
		p.points.append(pts[n - 1 - i] if reversed else pts[i])
	p.cum.append(0.0)
	for i in range(1, n):
		p.length += p.points[i].distance_to(p.points[i - 1])
		p.cum.append(p.length)
	return p


## The point after walking [param s] metres (clamped to the path).
func pos_at(s: float) -> Vector2:
	var i := _segment(s)
	if i < 0:
		return points[points.size() - 1]
	var seg_len := cum[i + 1] - cum[i]
	if seg_len <= 0.0:
		return points[i]
	return points[i].lerp(points[i + 1], clampf((s - cum[i]) / seg_len, 0.0, 1.0))


## The point after walking [param s] metres, [param offset] metres to the right of the walking direction (negative = left).
func pos_offset(s: float, offset: float) -> Vector2:
	# [method dir_at] and [method pos_at] on one segment lookup (the same operations as calling them)
	var i := _segment(s)
	var j := points.size() - 2 if i < 0 else i
	var d := (points[j + 1] - points[j]).normalized()
	var at: Vector2
	if i < 0:
		at = points[points.size() - 1]
	else:
		var seg_len := cum[i + 1] - cum[i]
		at = points[i] if seg_len <= 0.0 else points[i].lerp(points[i + 1], clampf((s - cum[i]) / seg_len, 0.0, 1.0))
	return at + Vector2(-d.y, d.x) * offset


## Lateral offset (m) of fan-out column [param slot]: 0, then +spacing, -spacing, +2 spacing, ...
@warning_ignore("integer_division")
static func slot_offset(slot: int, spacing_m: float) -> float:
	return float((slot + 1) / 2) * spacing_m * (1.0 if slot % 2 == 1 else -1.0)


## Distance (m) from [param p] to the nearest point of the path polyline.
func distance_to(p: Vector2) -> float:
	if points.size() == 1:
		return points[0].distance_to(p)
	var best := INF
	for i in range(points.size() - 1):
		var a := points[i]
		var ab := points[i + 1] - a
		var len2 := ab.length_squared()
		var t := 0.0 if len2 <= 0.0 else clampf((p - a).dot(ab) / len2, 0.0, 1.0)
		best = minf(best, (a + ab * t).distance_to(p))
	return best


## Unit direction of the path at [param s] (the last segment's past the end).
func dir_at(s: float) -> Vector2:
	var i := _segment(s)
	if i < 0:
		i = points.size() - 2
	return (points[i + 1] - points[i]).normalized()


## Index of the segment holding [param s] (first segment for s <= 0), -1 past the end.
func _segment(s: float) -> int:
	if s >= length:
		return -1
	for i in range(points.size() - 1):
		if s < cum[i + 1]:
			return i
	return -1

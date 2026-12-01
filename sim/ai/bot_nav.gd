class_name BotNav
extends RefCounted
## Obstacle knowledge for steering: the map's obstacles grown by a few margins, detours around the first blocking
## obstacle (no full pathfinding), probe rays and bounds. Static map data only; built once per bot.

var bounds_min: Vector2 = Vector2.ZERO
var bounds_max: Vector2 = Vector2.ZERO
var _probe: Array[ConvexPoly] = []
## Boxes of `_probe` (min x, min z, max x, max z per polygon): the cheap reject of [method probe3].
var _probe_bounds: PackedFloat64Array = PackedFloat64Array()
var _check: Array[ConvexPoly] = []
## Boxes of `_check` (min x, min z, max x, max z per polygon), the cheap reject of [method point_free].
var _check_bounds: PackedFloat64Array = PackedFloat64Array()
var _corner: Array[ConvexPoly] = []
var _last_corner: Vector2 = Vector2.INF
## Match brain hook (empty = off): moving things the probe rays steer round, circles `soft_pos` / `soft_r` (allied tanks, own wave vehicles).
var soft_pos: PackedVector2Array = PackedVector2Array()
var soft_r: PackedFloat32Array = PackedFloat32Array()


func _init(map: MapDef, p: BotProfile) -> void:
	var inset := Vector2(p.bounds_inset_m, p.bounds_inset_m)
	bounds_min = map.bounds_min + inset
	bounds_max = map.bounds_max - inset
	var blockers: Array[ObstacleDef] = map.obstacles.duplicate()
	blockers.append_array(map.water)   # tanks cannot cross water either
	for ob in blockers:
		_probe.append(BotLos.inflate(ob.poly, p.probe_margin_m))
		var inflated := _probe[_probe.size() - 1]
		_probe_bounds.append(inflated.min_pt.x)
		_probe_bounds.append(inflated.min_pt.y)
		_probe_bounds.append(inflated.max_pt.x)
		_probe_bounds.append(inflated.max_pt.y)
		var checked := BotLos.inflate(ob.poly, p.path_check_m)
		_check.append(checked)
		_check_bounds.append(checked.min_pt.x)
		_check_bounds.append(checked.min_pt.y)
		_check_bounds.append(checked.max_pt.x)
		_check_bounds.append(checked.max_pt.y)
		_corner.append(BotLos.inflate(ob.poly, p.path_clearance_m))


## [param p] moved inside the inset bounds.
func clamp_to_bounds(p: Vector2) -> Vector2:
	return Vector2(clampf(p.x, bounds_min.x, bounds_max.x), clampf(p.y, bounds_min.y, bounds_max.y))


## True when [param p] is inside the inset bounds and outside every (path-check) obstacle margin.
func point_free(p: Vector2) -> bool:
	if p.x < bounds_min.x or p.x > bounds_max.x or p.y < bounds_min.y or p.y > bounds_max.y:
		return false
	for i in _check.size():
		var o := i * 4   # a point clearly outside the polygon's box is not inside it (1 mm for float rounding)
		if p.x < _check_bounds[o] - 0.001 or p.x > _check_bounds[o + 2] + 0.001 or p.y < _check_bounds[o + 1] - 0.001 \
				or p.y > _check_bounds[o + 3] + 0.001:
			continue
		if BotLos.contains(_check[i], p):
			return false
	return true


## Index of the first obstacle the segment crosses (by entry), -1 if none. A segment that starts inside an obstacle's
## margin does not count that obstacle (the tank is already next to it; the probes handle that).
func first_block(a: Vector2, b: Vector2) -> int:
	var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y))
	var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y))
	var best := -1
	var best_t := INF
	for i in _check.size():
		var poly := _check[i]
		if poly.max_pt.x < lo.x or poly.min_pt.x > hi.x or poly.max_pt.y < lo.y or poly.min_pt.y > hi.y:
			continue
		var r := Sweep.segment_vs_poly(a, b, poly)
		if r["hit"] and int(r["edge"]) >= 0 and float(r["t_in"]) < best_t:
			best_t = r["t_in"]
			best = i
	return best


## The point to drive to now to reach [param to] from [param from]: `to` itself when the straight line is clear, else
## a corner of the first blocking obstacle's margin: the cheapest one whose approach is clear, preferring a corner from
## which the way on to `to` is clear too (else the bot reaches the near corner, finds the obstacle still in the way and
## circles there forever).
func detour(from: Vector2, to: Vector2) -> Vector2:
	to = clamp_to_bounds(to)
	var bi := first_block(from, to)
	if bi < 0:
		return to
	var best := to
	var best_cost := INF
	var best_rank := -1   # 2: both legs clear, 1: the approach is clear, 0: neither
	for c in _corner[bi].points:
		if c.x < bounds_min.x or c.x > bounds_max.x or c.y < bounds_min.y or c.y > bounds_max.y:
			continue
		var cost := from.distance_to(c) + c.distance_to(to)
		if c.distance_squared_to(_last_corner) < 1.0:
			cost *= 0.85
		var rank := 0
		if first_block(from, c) < 0:
			rank = 2 if first_block(c, to) < 0 else 1
		if rank > best_rank or (rank == best_rank and cost < best_cost):
			best = c
			best_cost = cost
			best_rank = rank
	if best_cost < INF:
		_last_corner = best
	return best


## Clear fraction (0..1) of a probe ray of [param length] from [param from] along [param dir]: where it first meets an
## obstacle margin or the inset bounds (when it starts inside them).
func probe(from: Vector2, dir: Vector2, length: float) -> float:
	return _probe_ray(from, from + dir * length, _probe)


## Three [method probe] rays of the same [param length] from [param from] (the centre one and the two whiskers) as a `PackedFloat64Array` of
## (centre, left, right): each value is exactly what [method probe] gives; the obstacles near none of the three rays are rejected once.
func probe3(from: Vector2, dir_c: Vector2, dir_l: Vector2, dir_r: Vector2, length: float) -> PackedFloat64Array:
	var bc := from + dir_c * length
	var bl := from + dir_l * length
	var br := from + dir_r * length
	var lo_x := minf(from.x, minf(bc.x, minf(bl.x, br.x)))
	var lo_y := minf(from.y, minf(bc.y, minf(bl.y, br.y)))
	var hi_x := maxf(from.x, maxf(bc.x, maxf(bl.x, br.x)))
	var hi_y := maxf(from.y, maxf(bc.y, maxf(bl.y, br.y)))
	var near: Array[ConvexPoly] = []
	for i in _probe.size():
		var o := i * 4   # a polygon outside the box of all three rays is outside the box of each
		if _probe_bounds[o + 2] < lo_x or _probe_bounds[o] > hi_x or _probe_bounds[o + 3] < lo_y or _probe_bounds[o + 1] > hi_y:
			continue
		near.append(_probe[i])
	return PackedFloat64Array([_probe_ray(from, bc, near), _probe_ray(from, bl, near), _probe_ray(from, br, near)])


func _probe_ray(from: Vector2, b: Vector2, polys: Array[ConvexPoly]) -> float:
	var lo := Vector2(minf(from.x, b.x), minf(from.y, b.y))
	var hi := Vector2(maxf(from.x, b.x), maxf(from.y, b.y))
	var best := 1.0
	for i in soft_pos.size():
		best = minf(best, _ray_circle(from, b - from, soft_pos[i], soft_r[i]))
	for poly in polys:
		if poly.max_pt.x < lo.x or poly.min_pt.x > hi.x or poly.max_pt.y < lo.y or poly.min_pt.y > hi.y:
			continue
		var r := Sweep.segment_vs_poly(from, b, poly)
		if r["hit"]:
			best = minf(best, float(r["t_in"]))
	if from.x >= bounds_min.x and from.x <= bounds_max.x and from.y >= bounds_min.y and from.y <= bounds_max.y:
		var te := Sweep.rect_exit(from, b, bounds_min, bounds_max)
		if te >= 0.0:
			best = minf(best, te)
	return best


## Fraction (0..1, 1 = clear) of the segment `from -> from + d` before it enters the circle (`c`, `r`); 1 when it misses or starts inside
## (a tank already touching an ally is the stuck detector's business, the probe must not freeze it).
static func _ray_circle(from: Vector2, d: Vector2, c: Vector2, r: float) -> float:
	var f := from - c
	var a := d.dot(d)
	if a <= 0.0:
		return 1.0
	var bq := 2.0 * f.dot(d)
	var cq := f.dot(f) - r * r
	if cq <= 0.0:
		return 1.0
	var disc := bq * bq - 4.0 * a * cq
	if disc < 0.0:
		return 1.0
	var t := (-bq - sqrt(disc)) / (2.0 * a)
	return t if t >= 0.0 and t <= 1.0 else 1.0

class_name BotNav
extends RefCounted
## Obstacle knowledge for steering: the map's obstacles grown by a few margins, detours around the first blocking
## obstacle (no full pathfinding), probe rays and bounds. Map data only; built once per bot and kept in step with destructible scenery by [method refresh].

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
## The obstacle (or water) each entry of `_probe` / `_check` / `_corner` was made from, same index.
var _src: Array[ObstacleDef] = []
## The map and the [member MapDef.version] this snapshot follows ([method refresh]); the profile margins for new entries.
var _map: MapDef = null
var _version: int = 0
var _probe_margin: float = 0.0
var _check_margin: float = 0.0
var _corner_margin: float = 0.0
## Match brain hook (empty = off): moving things the probe rays steer round, circles `soft_pos` / `soft_r` (allied tanks, own wave vehicles).
var soft_pos: PackedVector2Array = PackedVector2Array()
var soft_r: PackedFloat32Array = PackedFloat32Array()


func _init(map: MapDef, p: BotProfile) -> void:
	var inset := Vector2(p.bounds_inset_m, p.bounds_inset_m)
	bounds_min = map.bounds_min + inset
	bounds_max = map.bounds_max - inset
	_map = map
	_version = map.version
	_probe_margin = p.probe_margin_m
	_check_margin = p.path_check_m
	_corner_margin = p.path_clearance_m
	for ob in map.obstacles:
		if not is_flimsy(ob):
			_add(ob)
	for ob in map.water:   # tanks cannot cross water either
		_add(ob)


## True for an obstacle bots drive through like a player does: a lone tree that breaks on tank contact (destructible scenery). It is no blocker for the
## steering, no cover and no wall of a drive line.
static func is_flimsy(ob: ObstacleDef) -> bool:
	return ob.contact_break


## Makes the snapshot follow [member MapDef.version]: every break since the last call is replayed from [member MapDef.break_log] (the broken obstacle's
## entry goes, a house's ruin remnants come); cheap and deterministic, a no-op while nothing was broken. Returns true when something changed. Call it
## once per bot tick before the nav is read.
func refresh() -> bool:
	if _map == null or _version == _map.version:
		return false
	for k in range(_version, _map.version):
		var entry: Dictionary = _map.break_log[k]
		var at := _src.find(entry["removed"] as ObstacleDef)
		if at >= 0:
			_probe.remove_at(at)
			_check.remove_at(at)
			_corner.remove_at(at)
			_src.remove_at(at)
			for _k in 4:
				_probe_bounds.remove_at(at * 4)
				_check_bounds.remove_at(at * 4)
		var slot := at   # the remnants take the broken obstacle's place in the list, as in a nav built from the map afterwards
		for added: ObstacleDef in entry["added"]:
			if not is_flimsy(added):
				_add(added, slot)
				if slot >= 0:
					slot += 1
	_version = _map.version
	return true


## Adds the entries of [param ob] at the end, or at index [param at] (>= 0).
func _add(ob: ObstacleDef, at: int = -1) -> void:
	var i := _src.size() if at < 0 else at
	_src.insert(i, ob)
	var inflated := BotLos.inflate(ob.poly, _probe_margin)
	_probe.insert(i, inflated)
	var checked := BotLos.inflate(ob.poly, _check_margin)
	_check.insert(i, checked)
	_corner.insert(i, BotLos.inflate(ob.poly, _corner_margin))
	var k := i * 4
	for v: float in [inflated.min_pt.x, inflated.min_pt.y, inflated.max_pt.x, inflated.max_pt.y]:
		_probe_bounds.insert(k, v)
		k += 1
	k = i * 4
	for v: float in [checked.min_pt.x, checked.min_pt.y, checked.max_pt.x, checked.max_pt.y]:
		_check_bounds.insert(k, v)
		k += 1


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

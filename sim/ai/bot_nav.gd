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
## What the bot's own tank breaks at cruising speed (ADR 0070): its weight, forward top speed and crush stat, and the share of the top speed a bot is assumed to arrive with
## (`rules/scenery.json crush.bot_cruise_frac`). [member _cruise_frac] 0 = nothing that needs momentum is passable (a nav made without a tank).
var _weight_t: float = 0.0
var _cruise_speed: float = 0.0
var _crush: float = 0.0
var _cruise_frac: float = 0.0
## Forest groups (`MapDef.tree_groups`): group id -> the entries of its outline in [member _src] (convex pieces, synthetic obstacles, `terrain` `&"group"`), group id -> standing
## trees left and trees in all. The outline is a steering obstacle **for every bot** (whatever its tank could crush) while at least [member _open_frac] of the group's trees stand.
var _group_pieces: Dictionary = {}
var _group_alive: Dictionary = {}
var _group_total: Dictionary = {}
var _open_frac: float = 0.0
## Memo of [method forest_at] (the last point asked).
var _forest_p: Vector2 = Vector2.INF
var _forest_id: String = ""
## How many entries of [member MapDef.tree_break_log] the snapshot has followed.
var _trees_seen: int = 0
var _probe_margin: float = 0.0
var _check_margin: float = 0.0
var _corner_margin: float = 0.0
## Match brain hook (empty = off): moving things the probe rays steer round, circles `soft_pos` / `soft_r` (allied tanks, own wave vehicles).
var soft_pos: PackedVector2Array = PackedVector2Array()
var soft_r: PackedFloat32Array = PackedFloat32Array()


## [param def] (the bot's own tank) and [param cruise_frac] (`rules/scenery.json crush.bot_cruise_frac`) say which crushable obstacles are passable: those the tank breaks
## when it arrives at that share of its top speed. Without a [param def] only the obstacles that yield to any hull are.
## [param open_frac] (`crush.bot_forest_open_frac`): a forest group stops being an obstacle when fewer than this share of its trees stand.
func _init(map: MapDef, p: BotProfile, def: TankDef = null, cruise_frac: float = 0.0, open_frac: float = 0.0) -> void:
	var inset := Vector2(p.bounds_inset_m, p.bounds_inset_m)
	bounds_min = map.bounds_min + inset
	bounds_max = map.bounds_max - inset
	_map = map
	_version = map.version
	_trees_seen = map.tree_break_log.size()
	_probe_margin = p.probe_margin_m
	_check_margin = p.path_check_m
	_corner_margin = p.path_clearance_m
	_open_frac = open_frac
	_cruise_frac = cruise_frac
	_take_def(def)
	_build()


## The tank the nav plans for changed (a crew pick, a tier-up or hull step, a stat item: [member TankDef.weight_t], the top speed and `crush` decide what it breaks at cruise):
## the passable / solid decision of every entry is made again. Does nothing when those numbers are the same; otherwise the entry lists are rebuilt from the map's standing
## obstacles in map order (the same lists a nav made for that def from the start would have; O(obstacles), once per def change). [param cruise_frac] < 0 keeps the one given at construction.
func set_def(def: TankDef, cruise_frac: float = -1.0) -> void:
	var before := [_weight_t, _cruise_speed, _crush, _cruise_frac]
	if cruise_frac >= 0.0:
		_cruise_frac = cruise_frac
	_take_def(def)
	if [_weight_t, _cruise_speed, _crush, _cruise_frac] != before:
		_build()


func _take_def(def: TankDef) -> void:
	if def != null:
		_weight_t = def.weight_t
		_cruise_speed = def.max_fwd_mps * _cruise_frac
		_crush = def.crush


## (Re)builds every entry list from the map's current state (standing obstacles, water, the forest outlines).
func _build() -> void:
	var map := _map
	_probe = []
	_probe_bounds = PackedFloat64Array()
	_check = []
	_check_bounds = PackedFloat64Array()
	_corner = []
	_src = []
	_group_pieces = {}
	_group_alive = {}
	_group_total = {}
	_forest_p = Vector2.INF
	_forest_id = ""
	_version = map.version
	_trees_seen = map.tree_break_log.size()
	var outlined: Dictionary = {}
	for g: Dictionary in map.tree_groups:
		outlined[g["id"]] = true
	for ob in map.obstacles:
		if ob.crush_class != &"" and ob.breakable_kind == &"tree" and ob.group != "" and outlined.has(ob.group):
			# a tree of a forest group: the group's outline stands for it (never thousands of entries)
			_group_total[ob.group] = int(_group_total.get(ob.group, 0)) + 1
			if not ob.broken:
				_group_alive[ob.group] = int(_group_alive.get(ob.group, 0)) + 1
			continue
		if not ob.broken and not is_passable(ob):
			_add(ob)
	for ob in map.water:   # tanks cannot cross water either
		_add(ob)
	for g: Dictionary in map.tree_groups:
		if _group_is_solid(str(g["id"])):
			_add_group(str(g["id"]), g["points"])


## True while the forest group [param group_id] counts as a wall for the steering: at least `open_frac` of its trees stand (and one at least).
func _group_is_solid(group_id: String) -> bool:
	var alive := int(_group_alive.get(group_id, 0))
	return alive > 0 and float(alive) >= _open_frac * float(int(_group_total.get(group_id, 0)))


## True for an obstacle bots drive through like a player does: one that yields to any hull (a tree or fence that breaks on contact), or a crushable one this bot's tank breaks
## at cruising speed (weight at least the class minimum and `weight x cruise speed x (1 + crush)` at least its `break_momentum`). It is no blocker for the steering, no
## cover and no wall of a drive line. Everything else (houses, rocks, a large tree for a light tank) is solid.
func is_passable(ob: ObstacleDef) -> bool:
	if ob.contact_break:
		return true
	var rule := ob.crush_rule
	if rule == null or _cruise_frac <= 0.0:
		return false
	return _weight_t >= rule.min_weight_t and _weight_t * _cruise_speed * (1.0 + _crush) >= rule.break_momentum


## True for an obstacle that breaks on any hull contact with no momentum rule (the old "flimsy" test; the nav itself asks [method is_passable]).
static func is_flimsy(ob: ObstacleDef) -> bool:
	return ob.contact_break


## The id of the forest group whose outline holds [param p] ("" = none): a bot in a forest ignores that forest's outline (see [method detour], [method probe3]).
func forest_at(p: Vector2) -> String:
	if p == _forest_p:   # (first_block asks again and again from the same point)
		return _forest_id
	_forest_p = p
	_forest_id = ""
	for id: String in _group_pieces:
		for piece: ObstacleDef in _group_pieces[id]:
			var poly := piece.poly
			if p.x >= poly.min_pt.x and p.x <= poly.max_pt.x and p.y >= poly.min_pt.y and p.y <= poly.max_pt.y and BotLos.contains(poly, p):
				_forest_id = id
				return id
	return ""


## Makes the snapshot follow the map ([member MapDef.version] and [member MapDef.tree_break_log]). Trees: a crush tree that broke leaves the entries (a lone one) or
## counts its group down (the outline goes with its last standing tree), O(local). Other breaks are replayed from [member MapDef.break_log] (the broken obstacle's entry goes,
## a house's ruin remnants come); cheap and deterministic. Returns true when the obstacle list changed (a version bump: callers keep copies of it); tree breaks do not
## count. Call it once per bot tick before the nav is read.
func refresh() -> bool:
	if _map == null:
		return false
	for k in range(_trees_seen, _map.tree_break_log.size()):
		_follow_tree(_map.tree_break_log[k])
	_trees_seen = _map.tree_break_log.size()
	if _version == _map.version:
		return false
	for k in range(_version, _map.version):
		var entry: Dictionary = _map.break_log[k]
		var at := _src.find(entry["removed"] as ObstacleDef)
		if at >= 0:
			_remove_at(at)
		var slot := at   # the remnants take the broken obstacle's place in the list, as in a nav built from the map afterwards
		for added: ObstacleDef in entry["added"]:
			if not is_passable(added):
				_add(added, slot)
				if slot >= 0:
					slot += 1
	_version = _map.version
	return true


func _follow_tree(tree: ObstacleDef) -> void:
	if tree.group != "" and _group_alive.has(tree.group):
		_group_alive[tree.group] = int(_group_alive[tree.group]) - 1
		if not _group_is_solid(tree.group) and _group_pieces.has(tree.group):
			for piece: ObstacleDef in _group_pieces[tree.group]:
				var i := _src.find(piece)
				if i >= 0:
					_remove_at(i)
			_group_pieces.erase(tree.group)
			_forest_p = Vector2.INF
		return
	var at := _src.find(tree)
	if at >= 0:
		_remove_at(at)


func _remove_at(at: int) -> void:
	_probe.remove_at(at)
	_check.remove_at(at)
	_corner.remove_at(at)
	_src.remove_at(at)
	for _k in 4:
		_probe_bounds.remove_at(at * 4)
		_check_bounds.remove_at(at * 4)


## Adds the outline [param points] of forest group [param group_id] as convex pieces (a concave outline is split; synthetic obstacles `group:<id>:<n>`).
func _add_group(group_id: String, points: PackedVector2Array) -> void:
	var pieces: Array = Geometry2D.decompose_polygon_in_convex(points)
	if pieces.is_empty() and points.size() >= 3:
		var hull := Geometry2D.convex_hull(points)   # (closed: the last point repeats the first)
		if hull.size() > 1 and hull[0] == hull[hull.size() - 1]:
			hull.remove_at(hull.size() - 1)
		pieces = [hull]
	var made: Array[ObstacleDef] = []
	for piece: PackedVector2Array in pieces:
		if piece.size() < 3:
			continue
		var o := ObstacleDef.new()
		o.id = "group:%s:%d" % [group_id, made.size()]
		o.poly = ConvexPoly.from_points(piece)
		o.high = true
		o.terrain = &"group"
		o.group = group_id
		_add(o)
		made.append(o)
	_group_pieces[group_id] = made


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
	var inside := forest_at(a) if not _group_pieces.is_empty() else ""
	for i in _check.size():
		var poly := _check[i]
		if poly.max_pt.x < lo.x or poly.min_pt.x > hi.x or poly.max_pt.y < lo.y or poly.min_pt.y > hi.y:
			continue
		if inside != "" and _src[i].terrain == &"group" and _src[i].group == inside:
			continue   # a bot inside a forest does not see its own forest's outline as a wall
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
	var forest := forest_at(from) if not _group_pieces.is_empty() else ""
	if forest != "":   # inside a forest (pushed or chasing): make for the nearest edge of it, then steer as usual
		return _forest_exit(from, forest)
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
	var inside := forest_at(from) if not _group_pieces.is_empty() else ""
	return _probe_ray(from, from + dir * length, _probe if inside == "" else _probe_without(inside))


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
	var inside := forest_at(from) if not _group_pieces.is_empty() else ""
	for i in _probe.size():
		var o := i * 4   # a polygon outside the box of all three rays is outside the box of each
		if _probe_bounds[o + 2] < lo_x or _probe_bounds[o] > hi_x or _probe_bounds[o + 3] < lo_y or _probe_bounds[o + 1] > hi_y:
			continue
		if inside != "" and _src[i].terrain == &"group" and _src[i].group == inside:
			continue   # (in a forest: its own outline is not a wall)
		near.append(_probe[i])
	return PackedFloat64Array([_probe_ray(from, bc, near), _probe_ray(from, bl, near), _probe_ray(from, br, near)])


## The probe polygons without the outline pieces of forest [param group_id] (a bot standing in it).
func _probe_without(group_id: String) -> Array[ConvexPoly]:
	var out: Array[ConvexPoly] = []
	for i in _probe.size():
		if not (_src[i].terrain == &"group" and _src[i].group == group_id):
			out.append(_probe[i])
	return out


## Where a bot standing inside forest [param group_id] steers to get out: the nearest point of the forest's outline, pushed out by the corner margin.
func _forest_exit(from: Vector2, group_id: String) -> Vector2:
	var outline := PackedVector2Array()
	for g: Dictionary in _map.tree_groups:
		if g["id"] == group_id:
			outline = g["points"]
	var best := from
	var best_d := INF
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var ab := b - a
		var t := clampf((from - a).dot(ab) / maxf(ab.length_squared(), 1.0e-9), 0.0, 1.0)
		var q := a + ab * t
		var d := from.distance_to(q)
		if d < best_d:
			best_d = d
			best = q
	if best_d == INF or best_d < 1.0e-6:
		return clamp_to_bounds(from)
	return clamp_to_bounds(best + (best - from) / best_d * _corner_margin)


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

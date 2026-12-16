class_name FogShapeCache
extends RefCounted
## What [FogView] keeps between mask updates, and which viewer shapes it recomputes this time (view only; the shapes themselves are the sim's,
## [VisionShape]). One sight polygon costs 1-2 ms to cast, a 5v5 match has 10-20 viewers (tanks, wave units, structures) and most of them move all
## the time, so recomputing all of them on every mask update is what made the fog cost 10-30 ms. Instead each viewer keeps the shape it was
## last computed at; a viewer that moved since is drawn **shifted** by its movement (the circle is exact, the shadows behind obstacles are off by
## at most the distance it moved since), and only the [code]shape_budget[/code] viewers that drifted the farthest are recomputed per update (the
## player's own tank always is, a new viewer and a changed range first). Standing still costs nothing.
##
## [codeblock]
## var keys := cache.select(viewers, 3, 0.5)     # which to recompute now
## for k in keys: cache.store(k, shape, viewer_of[k])
## polygon_node[k].position = cache.shift_of(k, viewer_of[k].pos)
## [/codeblock]

## A sight viewer as the cache needs it: [member key] identifies it between updates (tank id, or [constant UNIT_KEY] + unit id), [member pos] is the
## centre of its sight circle, [member pivot] the point it looks from, [member range_m] the circle's radius, [member own] the player's tank.
class Viewer:
	extends RefCounted
	var key: int = 0
	var pos: Vector2 = Vector2.ZERO
	var pivot: Vector2 = Vector2.ZERO
	var range_m: float = 0.0
	var own: bool = false

	static func make(p_key: int, p_pos: Vector2, p_pivot: Vector2, p_range: float, p_own: bool = false) -> Viewer:
		var v := Viewer.new()
		v.key = p_key
		v.pos = p_pos
		v.pivot = p_pivot
		v.range_m = p_range
		v.own = p_own
		return v


## One cached shape and the viewer state it was computed at.
class Entry:
	extends RefCounted
	var shape: PackedVector2Array = PackedVector2Array()
	var pos: Vector2 = Vector2.ZERO
	var pivot: Vector2 = Vector2.ZERO
	var range_m: float = 0.0
	## Set by [method invalidate]: the picture the shape was cast in changed (smoke), so it is due whatever it moved.
	var dirty: bool = false
	## The sight polygons this shape lights (obstacles whose nudged corner lies inside it), made by [method lit_of] when the shape was stored and kept until it is cast again: the lit set of
	## a viewer only changes when its shape does, so a mask update costs the lit test of the viewers that were recast, not of all.
	var lit: Array[ConvexPoly] = []
	var lit_valid: bool = false


## Key offset of wave units and structures (tank ids are below it).
const UNIT_KEY: int = 1000000
## A viewer that moved less than this (m, hull centre or pivot) since its shape was computed is not "moved" for the own tank (the old signature step).
const OWN_EPS_M: float = 0.05
## Slack (m) on the sight circle in [method lit_blockers] (rounding of the polygon's own points).
const CIRCLE_SLACK_M: float = 0.05

## key -> [Entry].
var entries: Dictionary = {}
## Counts every change of a lit set (a shape stored, a viewer dropped, a lit set made): the fog redraws its lit blockers when it moved.
var lit_version: int = 0
## Lit tests run ([method lit_of]) so far (a test hook: a tree break far from a viewer must not make its lit set again).
var lit_tests: int = 0


## Which of [param viewers] to recompute now, most urgent first: the own tank when it moved at all, viewers without a shape or with another range,
## then the ones that drifted at least [param min_move_m] (or are dirty), the farthest first, at most [param budget] of these (the own tank
## does not count against it).
func select(viewers: Array[Viewer], budget: int, min_move_m: float, view_rect: Rect2 = Rect2()) -> Array[int]:
	var forced: Array[int] = []
	var fresh: Array[int] = []
	var drifted: Array[Viewer] = []
	var drift_of: Dictionary = {}
	for v in viewers:
		var e: Entry = entries.get(v.key)
		if e != null and not v.own and view_rect.has_area() and not sees_rect(v, view_rect):
			continue   # off screen: its last shape (drawn moved along with it) is as good as any until the camera comes near; it is cast again first when it is on screen
		if e == null or not is_equal_approx(e.range_m, v.range_m):
			if v.own:
				forced.append(v.key)
			else:
				fresh.append(v.key)
			continue
		var d := drift(e, v)
		if v.own:
			if d > OWN_EPS_M or e.dirty:
				forced.append(v.key)
		elif e.dirty:
			drift_of[v.key] = 1.0e9 + float(v.key)
			drifted.append(v)
		elif d >= min_move_m:
			drift_of[v.key] = d
			drifted.append(v)
	drifted.sort_custom(func(a: Viewer, b: Viewer) -> bool:
		return float(drift_of[a.key]) > float(drift_of[b.key]) or (float(drift_of[a.key]) == float(drift_of[b.key]) and a.key < b.key))
	var out: Array[int] = forced
	var left := maxi(budget, 0)
	for k in fresh:
		if left <= 0:
			break
		out.append(k)
		left -= 1
	for v in drifted:
		if left <= 0:
			break
		out.append(v.key)
		left -= 1
	return out


## True while [method select] would still hand out a shape (a dirty entry, a viewer without a shape or with another range, one drifted at least
## [param min_move_m] or the own tank moved): [FogView] keeps updating then even when nothing moved, since [method select] casts at most the budget at a time.
func pending(viewers: Array[Viewer], min_move_m: float, view_rect: Rect2 = Rect2()) -> bool:
	return not select(viewers, 1, min_move_m, view_rect).is_empty()


## True when the sight circle of [param v] reaches the world rectangle [param rect] (its box test: a viewer off screen casts nothing that is seen).
static func sees_rect(v: Viewer, rect: Rect2) -> bool:
	return rect.intersects(Rect2(v.pos - Vector2(v.range_m, v.range_m), Vector2(v.range_m, v.range_m) * 2.0))


## How far (m) [param v] is from where [param e] was computed: the larger of its centre's and its pivot's movement.
static func drift(e: Entry, v: Viewer) -> float:
	return maxf(e.pos.distance_to(v.pos), e.pivot.distance_to(v.pivot))


## Keeps [param shape] as the shape of [param v] at its present state.
func store(shape: PackedVector2Array, v: Viewer) -> void:
	var e: Entry = entries.get(v.key)
	if e == null:
		e = Entry.new()
		entries[v.key] = e
	e.lit_valid = false
	e.lit = []
	lit_version += 1
	e.shape = shape
	e.pos = v.pos
	e.pivot = v.pivot
	e.range_m = v.range_m
	e.dirty = false


## The cached shape of [param key] ([code]PackedVector2Array()[/code] when none).
func shape_of(key: int) -> PackedVector2Array:
	var e: Entry = entries.get(key)
	return e.shape if e != null else PackedVector2Array()


## Where the cached shape of [param key] is drawn now: the viewer's centre [param pos] minus where the shape was computed.
func shift_of(key: int, pos: Vector2) -> Vector2:
	var e: Entry = entries.get(key)
	return pos - e.pos if e != null else Vector2.ZERO


## The cached shape of [param key] moved to the viewer's centre [param pos] (world coordinates, for the lit-blocker test).
func world_shape(key: int, pos: Vector2) -> PackedVector2Array:
	var e: Entry = entries.get(key)
	if e == null:
		return PackedVector2Array()
	var s := pos - e.pos
	return e.shape if s == Vector2.ZERO else Transform2D(0.0, s) * e.shape


## Forgets the viewers that are not in [param live] (dead tanks, destroyed units); returns the keys dropped.
func prune(live: Array[int]) -> Array[int]:
	var gone: Array[int] = []
	for k: int in entries.keys():
		if not live.has(k):
			gone.append(k)
			entries.erase(k)
			lit_version += 1
	return gone


## Every cached shape is due again (the smoke changed): [method select] hands them out as the budget allows.
func invalidate() -> void:
	for k: int in entries:
		(entries[k] as Entry).dirty = true


## An obstacle at [param p] (reaching [param reach_m] from its centre) stopped blocking sight: only the shapes whose sight circle (the viewer's [member Entry.pos], radius its
## `range_m`) covers it are due again. Returns how many were marked (a break far from every viewer costs nothing and recasts nothing).
func invalidate_near(p: Vector2, reach_m: float) -> int:
	var n := 0
	for k: int in entries:
		var e: Entry = entries[k]
		var r := e.range_m + reach_m + CIRCLE_SLACK_M
		if not e.dirty and e.pos.distance_squared_to(p) <= r * r:
			e.dirty = true
			n += 1
	return n


## The lit set of viewer [param key] (see [member Entry.lit]): from [param polys] (the sight polygons near its sight circle) those with a corner, nudged [param nudge_m] outward, inside its
## cached shape and its sight circle; cached until the shape is stored again. The shape is taken where it was cast (a viewer that has moved since keeps the lit set of its shape, exactly as
## it keeps its shadows). Empty for a viewer without a shape.
func lit_of(key: int, polys: Array[ConvexPoly], nudge_m: float = 0.3) -> Array[ConvexPoly]:
	var e: Entry = entries.get(key)
	if e == null:
		return []
	if e.lit_valid:
		return e.lit
	lit_tests += 1
	var out: Array[ConvexPoly] = []
	if e.shape.size() >= 3:
		var r2 := (e.range_m + CIRCLE_SLACK_M) * (e.range_m + CIRCLE_SLACK_M)
		for poly in polys:
			if e.pos.distance_squared_to(poly.centroid) > (e.range_m + 40.0) * (e.range_m + 40.0):
				continue
			for v in poly.points:
				var dir := v - poly.centroid
				var p := v + (dir.normalized() * nudge_m if dir.length() > 0.0 else Vector2.ZERO)
				if e.pos.distance_squared_to(p) <= r2 and Geometry2D.is_point_in_polygon(p, e.shape):
					out.append(poly)
					break
	e.lit = out
	e.lit_valid = true
	lit_version += 1
	return out


## True when viewer [param key] has a lit set made for its present shape.
func lit_known(key: int) -> bool:
	var e: Entry = entries.get(key)
	return e != null and e.lit_valid


## Where the shape of viewer [param key] was cast (`Vector2.INF` when there is none).
func pos_of(key: int) -> Vector2:
	var e: Entry = entries.get(key)
	return e.pos if e != null else Vector2.INF


## The union of the lit sets of [param viewers] (each polygon once, in the order of the viewers).
func lit_union(viewers: Array[Viewer]) -> Array[ConvexPoly]:
	var out: Array[ConvexPoly] = []
	var seen: Dictionary = {}
	for v in viewers:
		var e: Entry = entries.get(v.key)
		if e == null or not e.lit_valid:
			continue
		for poly in e.lit:
			if not seen.has(poly):
				seen[poly] = true
				out.append(poly)
	return out


## The `high` obstacles the cached shapes light, as [method VisionShape.lit_blockers] answers for the same shapes ([param nudge_m] as there),
## but a blocker corner is only tested against the shapes whose sight circle (centre = the viewer's [member Viewer.pos], radius its range) it is
## in: a shape lies inside its circle, so the polygon test cannot say yes outside it. [param polys] = [method Vision.high_polys].
func lit_blockers(polys: Array[ConvexPoly], viewers: Array[Viewer], nudge_m: float = 0.3) -> Array[ConvexPoly]:
	var out: Array[ConvexPoly] = []
	var centres := PackedVector2Array()
	var radii := PackedFloat32Array()
	var shapes: Array[PackedVector2Array] = []
	for v in viewers:
		var s := world_shape(v.key, v.pos)
		if s.size() >= 3:
			shapes.append(s)
			centres.append(v.pos)
			radii.append(v.range_m + CIRCLE_SLACK_M)
	if shapes.is_empty():
		return out
	for poly in polys:
		var lit := false
		for v in poly.points:
			var dir := v - poly.centroid
			var p := v + (dir.normalized() * nudge_m if dir.length() > 0.0 else Vector2.ZERO)
			for i in shapes.size():
				if centres[i].distance_squared_to(p) <= radii[i] * radii[i] and Geometry2D.is_point_in_polygon(p, shapes[i]):
					lit = true
					break
			if lit:
				break
		if lit:
			out.append(poly)
	return out

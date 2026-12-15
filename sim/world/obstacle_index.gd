class_name ObstacleIndex
extends RefCounted
## Uniform grid over the obstacles of a map (design/specs/destructible_scenery.md "Round 3: spatial index"): what tank collision, wave vehicles, shells, sight and the
## bots ask ("which obstacles are near this box / along this segment") without scanning every obstacle (lanes_03 has thousands of trees). Pure, deterministic.
##
## **Two layers**: the **collision layer** holds every obstacle by the box of [member ObstacleDef.poly] (the trunk of a tree, what hulls hit); the **sight layer** holds the
## `high` ones by the box of [method ObstacleDef.sight] (the canopy of a tree, what shells and sight lines meet). A query returns the obstacles whose box overlaps the query
## box, **in map order** (each one's [method order_of] key, so the pushes of the collision phase and the first-hit tie of a shell are exactly those of a scan of the list),
## each once. Cells are [constant CELL_M] metres, integer keys (the cells hold order keys, not objects: PackedInt32Array). [method add] / [method remove] cost one entry per cell the box
## touches: a tree that breaks leaves its cells in O(local) and no cache of the map is rebuilt.
##
## The index does not look at [member ObstacleDef.broken]: [MapDef] removes a broken obstacle from it, and (re)builds it only from standing ones. The order keys are the
## index's own ([method order_of]), so a second map that holds some of the same obstacles (the HUD's cut-down preview map) does not disturb this one.

## Side (m) of a cell: a spatial index size, not a game number (a bit more than a hull length, so a tank spans 2 x 2 cells at most).
const CELL_M: float = 8.0
## Gap between the order keys of consecutive obstacles in the map list: a house's remnants take the keys right after it (`key + 1 ..`), so `remnants <= ORDER_STRIDE - 1`
## (the validator allows 32).
const ORDER_STRIDE: int = 64

var _coll: Dictionary = {}
var _sight: Dictionary = {}
## Order key -> obstacle (what the sorted keys of a query are turned back into), and obstacle -> order key. The keys belong to **this index**: a [MapDef] that holds some of another
## map's obstacles (the HUD's cut-down preview map) has its own keys for them.
var _by_order: Dictionary = {}
var _order_of: Dictionary = {}


## Key of the cell ([param cx], [param cy]).
static func cell_key(cx: int, cy: int) -> int:
	return (cx + 4096) * 8192 + (cy + 4096)


## Adds [param ob] with the order key [param order] to both layers (the sight layer only when it is `high`).
func add(ob: ObstacleDef, order: int) -> void:
	_by_order[order] = ob
	_order_of[ob] = order
	_put(_coll, order, ob.poly)
	if ob.high:
		_put(_sight, order, ob.sight())


## Removes [param ob] from both layers (a broken one); nothing happens when it is not in the index.
func remove(ob: ObstacleDef) -> void:
	if not _order_of.has(ob):
		return
	var order: int = _order_of[ob]
	_order_of.erase(ob)
	_by_order.erase(order)
	_take(_coll, order, ob.poly)
	if ob.high:
		_take(_sight, order, ob.sight())


## The order key of [param ob] in this index (map order: a smaller key comes first in the list); -1 when it is not in the index.
func order_of(ob: ObstacleDef) -> int:
	return _order_of.get(ob, -1)


## The obstacles whose collision box (trunk box for a tree) overlaps the box `lo .. hi` (touching counts), in map order.
func near(lo_x: float, lo_y: float, hi_x: float, hi_y: float) -> Array[ObstacleDef]:
	return _query(_coll, false, lo_x, lo_y, hi_x, hi_y)


## The `high` obstacles whose sight box (canopy for a tree) overlaps the box `lo .. hi` (touching counts), in map order: what can stop a shell or a sight line inside it.
func sight_near(lo_x: float, lo_y: float, hi_x: float, hi_y: float) -> Array[ObstacleDef]:
	return _query(_sight, true, lo_x, lo_y, hi_x, hi_y)


## The same polygons as [method sight_near], for the sight tests that take polygons.
func sight_polys_near(lo_x: float, lo_y: float, hi_x: float, hi_y: float) -> Array[ConvexPoly]:
	var out: Array[ConvexPoly] = []
	for ob in _query(_sight, true, lo_x, lo_y, hi_x, hi_y):
		out.append(ob.sight())
	return out


## Number of obstacles in the index (for tests).
func size() -> int:
	return _by_order.size()


func _put(layer: Dictionary, order: int, p: ConvexPoly) -> void:
	for cx in range(floori(p.min_pt.x / CELL_M), floori(p.max_pt.x / CELL_M) + 1):
		for cy in range(floori(p.min_pt.y / CELL_M), floori(p.max_pt.y / CELL_M) + 1):
			var key := cell_key(cx, cy)
			var cell: PackedInt32Array = layer.get(key, PackedInt32Array())
			cell.append(order)
			layer[key] = cell


func _take(layer: Dictionary, order: int, p: ConvexPoly) -> void:
	for cx in range(floori(p.min_pt.x / CELL_M), floori(p.max_pt.x / CELL_M) + 1):
		for cy in range(floori(p.min_pt.y / CELL_M), floori(p.max_pt.y / CELL_M) + 1):
			var key := cell_key(cx, cy)
			if not layer.has(key):
				continue
			var cell: PackedInt32Array = layer[key]
			var at := cell.find(order)
			if at >= 0:
				cell.remove_at(at)
			if cell.is_empty():
				layer.erase(key)
			else:
				layer[key] = cell


func _query(layer: Dictionary, sight: bool, lo_x: float, lo_y: float, hi_x: float, hi_y: float) -> Array[ObstacleDef]:
	var keys := PackedInt32Array()
	for cx in range(floori(lo_x / CELL_M), floori(hi_x / CELL_M) + 1):
		for cy in range(floori(lo_y / CELL_M), floori(hi_y / CELL_M) + 1):
			var key := cell_key(cx, cy)
			if layer.has(key):
				keys.append_array(layer[key])
	var out: Array[ObstacleDef] = []
	if keys.is_empty():
		return out
	keys.sort()   # map order; an obstacle in several cells shows up several times in a row
	var last := -1
	for k in keys:
		if k == last:
			continue
		last = k
		var ob: ObstacleDef = _by_order[k]
		var p := ob.sight() if sight else ob.poly
		if p.max_pt.x < lo_x or p.min_pt.x > hi_x or p.max_pt.y < lo_y or p.min_pt.y > hi_y:
			continue
		out.append(ob)
	return out

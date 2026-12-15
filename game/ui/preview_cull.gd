class_name PreviewCull
extends RefCounted
## Broad phase for the HUD's shot preview ([ShotPreview], [SpreadPreview]): on a big map every flown tick of every ray of the fan
## would test all obstacles (178 on `front_01`, 33 rays x ~15 ticks each, a resample every 50 ms: ~8 ms a frame in GDScript). A
## preview only needs the obstacles near its rays, so [method view_for] hands the sim the same view with a [MapDef] that keeps just
## those (same order, same objects) and the view's tanks, units and structure index, and the result is identical to the full map's. View only: the sim is not changed or consulted
## beyond reading obstacle footprints.
##
## An obstacle is kept when its bounding circle may touch (a) the wedge the rays fly in (from the muzzle along the turret yaw, `cone_rad`
## to either side, up to the gun's range) or (b) the line from the muzzle to the aim point, `margin_m` wide. The wave units of the view get
## the same corridor test with their own bounding circle ([method units_for]): every ray's every tick otherwise tests all of them (a
## late match has dozens); a structure is kept with its obstacle.

## Beyond this half angle (rad) the wedge test is not worth it (and `tan` blows up): everything is kept.
const MAX_CONE_RAD: float = 1.2
## Slack (m) on the wedge's length and width (ends of a flight, polygon rounding).
const SLACK_M: float = 1.0

## Side (m) of the cells of the spatial grid ([method near_obstacles]); an index size, not a game number.
const CELL_M: float = 24.0

var _map: MapDef = null
var _obs: Array[ObstacleDef] = []       # the obstacles in the order of `map.obstacles` (a mirror that follows the break log)
var _centres: PackedVector2Array = PackedVector2Array()
var _radii: PackedFloat32Array = PackedFloat32Array()
var _grid: Dictionary = {}              # Vector2i cell -> Array[ObstacleDef] whose bounding circle's box touches it
var _order: Dictionary = {}             # ObstacleDef -> its place in the list (a float: a house's remnants sit between their neighbours)
var _log_seen: int = 0
## Full rebuilds so far (a test hook: a tree break must follow the log, not rebuild).
var rebuilds: int = 0


## Prepares the bounding circles of the obstacles of [param map] (once per match).
func _init(map: MapDef) -> void:
	_map = map
	_rebuild()


## The box a shell can meet [param ob] in: its collision polygon and, for a tree, the canopy square that stops shells and sight (`ObstacleDef.sight()`), whichever is larger.
static func _box_of(ob: ObstacleDef) -> Array[Vector2]:
	var lo := ob.poly.min_pt
	var hi := ob.poly.max_pt
	var sp := ob.sight()
	if sp != ob.poly:
		lo = lo.min(sp.min_pt)
		hi = hi.max(sp.max_pt)
	return [lo, hi]


func _rebuild() -> void:
	rebuilds += 1
	_obs.assign(_map.obstacles)
	_centres.clear()
	_radii.clear()
	_grid.clear()
	_order.clear()
	for i in _obs.size():
		var ob := _obs[i]
		var box := _box_of(ob)
		var lo := box[0]
		var hi := box[1]
		_centres.append((lo + hi) * 0.5)
		_radii.append((hi - lo).length() * 0.5)
		_order[ob] = float(i)
		_grid_add(ob)
	_log_seen = _map.break_log.size()


## Reads the obstacles of the map again: the breaks since the last call are replayed from [member MapDef.break_log] (the broken obstacle leaves, a house's remnants
## take its place), O(local) per break; a list that does not match the log (an obstacle added by hand, a log that was not kept) is read in full.
func refresh() -> void:
	var log := _map.break_log
	if log.size() < _log_seen:
		_rebuild()
		return
	for k in range(_log_seen, log.size()):
		var removed: ObstacleDef = log[k]["removed"]
		var at := _obs.find(removed)
		if at < 0:
			_rebuild()
			return
		var key: float = _order.get(removed, float(at))
		_obs.remove_at(at)
		_centres.remove_at(at)
		_radii.remove_at(at)
		_order.erase(removed)
		_grid_remove(removed)
		var added: Array = log[k]["added"]
		for j in added.size():
			var ob: ObstacleDef = added[j]
			var box := _box_of(ob)
			var lo := box[0]
			var hi := box[1]
			_obs.insert(at + j, ob)
			_centres.insert(at + j, (lo + hi) * 0.5)
			_radii.insert(at + j, (hi - lo).length() * 0.5)
			_order[ob] = key + float(j + 1) / float(added.size() + 1) * 0.9
			_grid_add(ob)
	_log_seen = log.size()
	if _obs.size() != _map.obstacles.size():
		_rebuild()


func _cells_of(ob: ObstacleDef) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var box := _box_of(ob)
	var lo := box[0]
	var hi := box[1]
	var c := (lo + hi) * 0.5
	var r := (hi - lo).length() * 0.5 + SLACK_M
	for cx in range(int(floor((c.x - r) / CELL_M)), int(floor((c.x + r) / CELL_M)) + 1):
		for cz in range(int(floor((c.y - r) / CELL_M)), int(floor((c.y + r) / CELL_M)) + 1):
			out.append(Vector2i(cx, cz))
	return out


func _grid_add(ob: ObstacleDef) -> void:
	for cell in _cells_of(ob):
		if not _grid.has(cell):
			_grid[cell] = [] as Array[ObstacleDef]
		(_grid[cell] as Array[ObstacleDef]).append(ob)


func _grid_remove(ob: ObstacleDef) -> void:
	for cell in _cells_of(ob):
		var list: Array = _grid.get(cell, [])
		list.erase(ob)
		if list.is_empty():
			_grid.erase(cell)


## True when a circle ([param centre], [param r], slack included) may touch the wedge or the aim line of [method near_indices].
static func _touches(centre: Vector2, r: float, muzzle: Vector2, d: Vector2, tan_k: float, inv_cos: float, reach: float,
		seg: Vector2, seg_len2: float, margin_m: float) -> bool:
	var v := centre - muzzle
	var along := v.dot(d)
	if along >= -r and along <= reach + r and absf(v.cross(d)) <= r * inv_cos + maxf(along + r, 0.0) * tan_k:
		return true
	var t := clampf(v.dot(seg) / seg_len2, 0.0, 1.0) if seg_len2 > 1.0e-9 else 0.0
	return (v - seg * t).length() <= r + margin_m


## The wave units of [param units] (sorted by id, as the view's are) that matter for the same rays as [method near_indices]: a vehicle whose
## bounding circle (`bound_radius_m` + slack) may touch the corridor; a structure when its obstacle is in [param kept_obstacles]
## (`{obstacle id: true}`), because the shell meets a structure through its obstacle. A unit left out cannot be touched by any ray of
## the fan, so the answer of the sim on the cut list equals the one on the whole list. Order kept.
func units_for(units: Array[UnitState], muzzle: Vector2, yaw: float, cone_rad: float, range_m: float, aim_point: Vector2,
		margin_m: float, kept_obstacles: Dictionary) -> Array[UnitState]:
	var out: Array[UnitState] = []
	if cone_rad >= MAX_CONE_RAD:
		out.assign(units)
		return out
	var d := SimMath.dir(yaw)
	var tan_k := tan(maxf(cone_rad, 0.0))
	var inv_cos := 1.0 / cos(maxf(cone_rad, 0.0))
	var reach := range_m + SLACK_M
	var seg := aim_point - muzzle
	var seg_len2 := seg.length_squared()
	for u in units:
		if u.is_structure():
			if kept_obstacles.has(u.objective_id):
				out.append(u)
		elif _touches(u.pos, u.def.bound_radius_m + SLACK_M, muzzle, d, tan_k, inv_cos, reach, seg, seg_len2, margin_m):
			out.append(u)
	return out


## The indices into `map.obstacles` that matter for rays from [param muzzle] along [param yaw] (SimMath heading, +-[param cone_rad])
## up to [param range_m], and for a look from the muzzle at [param aim_point] with the tolerance [param margin_m].
func near_indices(muzzle: Vector2, yaw: float, cone_rad: float, range_m: float, aim_point: Vector2, margin_m: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var n := _centres.size()
	if cone_rad >= MAX_CONE_RAD:
		for i in n:
			if not _obs[i].broken:
				out.append(i)
		return out
	var d := SimMath.dir(yaw)
	var tan_k := tan(maxf(cone_rad, 0.0))
	var inv_cos := 1.0 / cos(maxf(cone_rad, 0.0))
	var reach := range_m + SLACK_M
	var seg := aim_point - muzzle
	var seg_len2 := seg.length_squared()
	for i in n:
		if not _obs[i].broken and _touches(_centres[i], _radii[i] + SLACK_M, muzzle, d, tan_k, inv_cos, reach, seg, seg_len2, margin_m):
			out.append(i)
	return out


## The obstacles [method near_indices] keeps, in the same order, found through a spatial grid: only the cells of the wedge's and the aim line's bounding box are read, so the
## cost follows what is near the rays, not the number of obstacles (a forest of thousands of trees costs what the trees near the rays cost).
func near_obstacles(muzzle: Vector2, yaw: float, cone_rad: float, range_m: float, aim_point: Vector2, margin_m: float) -> Array[ObstacleDef]:
	var out: Array[ObstacleDef] = []
	if cone_rad >= MAX_CONE_RAD:
		for ob in _obs:
			if not ob.broken:
				out.append(ob)
		return out
	var d := SimMath.dir(yaw)
	var tan_k := tan(maxf(cone_rad, 0.0))
	var inv_cos := 1.0 / cos(maxf(cone_rad, 0.0))
	var reach := range_m + SLACK_M
	var seg := aim_point - muzzle
	var seg_len2 := seg.length_squared()
	var side := Vector2(-d.y, d.x) * (reach * tan_k + reach * (inv_cos - 1.0) + SLACK_M)
	var far := muzzle + d * reach
	var lo := muzzle.min(far + side).min(far - side).min(aim_point)
	var hi := muzzle.max(far + side).max(far - side).max(aim_point)
	var pad := margin_m + SLACK_M + 1.0
	var seen: Dictionary = {}
	var hits: Array[Array] = []
	for cx in range(int(floor((lo.x - pad) / CELL_M)), int(floor((hi.x + pad) / CELL_M)) + 1):
		for cz in range(int(floor((lo.y - pad) / CELL_M)), int(floor((hi.y + pad) / CELL_M)) + 1):
			var list: Variant = _grid.get(Vector2i(cx, cz))
			if list == null:
				continue
			for ob: ObstacleDef in list:
				if seen.has(ob):
					continue
				seen[ob] = true
				if ob.broken:
					continue   # a crush tree that was flattened stays in the list, flagged
				var box := _box_of(ob)
				var a := box[0]
				var b := box[1]
				if _touches((a + b) * 0.5, (b - a).length() * 0.5 + SLACK_M, muzzle, d, tan_k, inv_cos, reach, seg, seg_len2, margin_m):
					hits.append([_order[ob], ob])
	hits.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	for h in hits:
		out.append(h[1])
	return out


## [param view] (a [method ShotPreview.view_state]) with its map cut down to [method near_indices]. Tanks, wave units and the structure
## index are the view's (without them a pillbox reads as a house that blocks the line and a wave vehicle is not there at all).
func view_for(view: MatchState, muzzle: Vector2, yaw: float, cone_rad: float, range_m: float, aim_point: Vector2,
		margin_m: float) -> MatchState:
	var cut := MapDef.new()
	cut.id = _map.id
	cut.bounds_min = _map.bounds_min
	cut.bounds_max = _map.bounds_max
	var kept: Dictionary = {}
	for ob in near_obstacles(muzzle, yaw, cone_rad, range_m, aim_point, margin_m):
		cut.obstacles.append(ob)
		kept[ob.id] = true
	var v := MatchState.new()
	v.tick = view.tick
	v.map = cut
	v.tanks = view.tanks
	v.units = units_for(view.units, muzzle, yaw, cone_rad, range_m, aim_point, margin_m, kept)   # the visible wave vehicles and structures near the corridor
	v.copy_structure_index(view)   # a structure's obstacle is a structure (hit by a shell, passed by a friendly one), not a house
	return v

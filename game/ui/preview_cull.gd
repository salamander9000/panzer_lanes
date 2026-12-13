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

var _map: MapDef = null
var _centres: PackedVector2Array = PackedVector2Array()
var _radii: PackedFloat32Array = PackedFloat32Array()


## Prepares the bounding circles of the obstacles of [param map] (once per match).
func _init(map: MapDef) -> void:
	_map = map
	for ob in map.obstacles:
		var lo := ob.poly.min_pt
		var hi := ob.poly.max_pt
		_centres.append((lo + hi) * 0.5)
		_radii.append((hi - lo).length() * 0.5)


## Reads the obstacles of the map again (one broke or was replaced: the indices of the old list no longer match).
func refresh() -> void:
	_centres.clear()
	_radii.clear()
	for ob in _map.obstacles:
		var lo := ob.poly.min_pt
		var hi := ob.poly.max_pt
		_centres.append((lo + hi) * 0.5)
		_radii.append((hi - lo).length() * 0.5)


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
			out.append(i)
		return out
	var d := SimMath.dir(yaw)
	var tan_k := tan(maxf(cone_rad, 0.0))
	var inv_cos := 1.0 / cos(maxf(cone_rad, 0.0))
	var reach := range_m + SLACK_M
	var seg := aim_point - muzzle
	var seg_len2 := seg.length_squared()
	for i in n:
		if _touches(_centres[i], _radii[i] + SLACK_M, muzzle, d, tan_k, inv_cos, reach, seg, seg_len2, margin_m):
			out.append(i)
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
	for i in near_indices(muzzle, yaw, cone_rad, range_m, aim_point, margin_m):
		cut.obstacles.append(_map.obstacles[i])
		kept[_map.obstacles[i].id] = true
	var v := MatchState.new()
	v.tick = view.tick
	v.map = cut
	v.tanks = view.tanks
	v.units = units_for(view.units, muzzle, yaw, cone_rad, range_m, aim_point, margin_m, kept)   # the visible wave vehicles and structures near the corridor
	v.copy_structure_index(view)   # a structure's obstacle is a structure (hit by a shell, passed by a friendly one), not a house
	return v

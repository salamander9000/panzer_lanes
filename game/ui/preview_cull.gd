class_name PreviewCull
extends RefCounted
## Broad phase for the HUD's shot preview ([ShotPreview], [SpreadPreview]): on a big map every flown tick of every ray of the fan
## would test all obstacles (178 on `front_01`, 33 rays x ~15 ticks each, a resample every 50 ms: ~8 ms a frame in GDScript). A
## preview only needs the obstacles near its rays, so [method view_for] hands the sim the same view with a [MapDef] that keeps just
## those (same order, same objects), and the result is identical to the full map's. View only: the sim is not changed or consulted
## beyond reading obstacle footprints.
##
## An obstacle is kept when its bounding circle may touch (a) the wedge the rays fly in (from the muzzle along the turret yaw, `cone_rad`
## to either side, up to the gun's range) or (b) the line from the muzzle to the aim point, `margin_m` wide (the hull-down test of
## [method ShellAim.hull_down] looks along that line at the intended target, which stands within `aim_snap_m` of the aim point).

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
		var r := _radii[i] + SLACK_M
		var v := _centres[i] - muzzle
		var along := v.dot(d)
		if along >= -r and along <= reach + r and absf(v.cross(d)) <= r * inv_cos + maxf(along + r, 0.0) * tan_k:
			out.append(i)
			continue
		var t := clampf(v.dot(seg) / seg_len2, 0.0, 1.0) if seg_len2 > 1.0e-9 else 0.0
		if (v - seg * t).length() <= r + margin_m:
			out.append(i)
	return out


## [param view] (a [method ShotPreview.view_state]) with its map cut down to [method near_indices]. Tanks and wrecks are the view's.
func view_for(view: MatchState, muzzle: Vector2, yaw: float, cone_rad: float, range_m: float, aim_point: Vector2,
		margin_m: float) -> MatchState:
	var cut := MapDef.new()
	cut.id = _map.id
	cut.bounds_min = _map.bounds_min
	cut.bounds_max = _map.bounds_max
	for i in near_indices(muzzle, yaw, cone_rad, range_m, aim_point, margin_m):
		cut.obstacles.append(_map.obstacles[i])
	var v := MatchState.new()
	v.tick = view.tick
	v.map = cut
	v.wrecks = view.wrecks
	v.tanks = view.tanks
	return v

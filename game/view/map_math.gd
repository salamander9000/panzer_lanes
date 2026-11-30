class_name MapMath
extends RefCounted
## Pure geometry for the map views (no nodes, no rules): lane strips, the minimap transform, the camera focus clamp, fitting a
## structure model to an obstacle footprint, the map choices of `data/view/duel.json`. Every function is static and
## deterministic; the nodes that draw (MapView, Minimap, CameraRig) only call them.


## Offset outline of the polyline [param points] at [param half_w] either side: `[left, right]`, one point per input point,
## joints mitred (the miter length is capped at [param miter_limit] x half_w so a sharp corner does not spike). "Left" is the
## side counter-clockwise from the walking direction in the (x, z) plane. Fewer than 2 points give two empty arrays.
static func strip_outline(points: PackedVector2Array, half_w: float, miter_limit: float = 2.0) -> Array[PackedVector2Array]:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var n := points.size()
	if n < 2:
		return [left, right]
	for i in n:
		var d_in := Vector2.ZERO if i == 0 else (points[i] - points[i - 1]).normalized()
		var d_out := Vector2.ZERO if i == n - 1 else (points[i + 1] - points[i]).normalized()
		var nrm_in := Vector2(d_in.y, -d_in.x) if i > 0 else Vector2(d_out.y, -d_out.x)
		var nrm_out := Vector2(d_out.y, -d_out.x) if i < n - 1 else nrm_in
		var m := nrm_in + nrm_out
		var off: Vector2
		if m.length() < 0.0001:   # a full reversal: no mitre, use the incoming normal
			off = nrm_in * half_w
		else:
			m = m.normalized()
			var cos_half := maxf(m.dot(nrm_in), 0.0001)
			off = m * minf(half_w / cos_half, half_w * miter_limit)
		left.append(points[i] + off)
		right.append(points[i] - off)
	return [left, right]


## Total length of the polyline.
static func polyline_length(points: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(1, points.size()):
		total += points[i - 1].distance_to(points[i])
	return total


## Point at [param dist] m along the polyline and the unit direction of the segment there: `{pos, dir}` (clamped to the ends).
static func along(points: PackedVector2Array, dist: float) -> Dictionary:
	if points.size() < 2:
		return {"pos": points[0] if points.size() == 1 else Vector2.ZERO, "dir": Vector2.RIGHT}
	var left := maxf(dist, 0.0)
	for i in range(1, points.size()):
		var seg := points[i] - points[i - 1]
		var l := seg.length()
		if left <= l or i == points.size() - 1:
			var t := clampf(left / maxf(l, 0.0001), 0.0, 1.0)
			return {"pos": points[i - 1] + seg * t, "dir": seg.normalized()}
		left -= l
	return {"pos": points[points.size() - 1], "dir": Vector2.RIGHT}


## Y rotation (rad) of a flat text lying on the ground that reads along the world direction [param dir] (x, z), never
## upside down (a westward lane reads left to right as well): `Label3D` rotated -90 deg about x, then this about y.
static func flat_text_yaw(dir: Vector2) -> float:
	var a := atan2(-dir.y, dir.x)   # yaw about +y that turns local +x onto dir
	if absf(a) > PI * 0.5:
		a = wrapf(a + PI, -PI, PI)
	return a


## Centre and mean radius of a convex shape: `{centre, radius}` (mean distance of the corners from the centroid).
static func footprint_circle(poly: ConvexPoly) -> Dictionary:
	var c := poly.centroid
	var r := 0.0
	for p in poly.points:
		r += p.distance_to(c)
	return {"centre": c, "radius": r / maxf(float(poly.points.size()), 1.0)}


## A stable 0..1 number from a string id (tree size and tint variation; the view's own, never the sim's rng).
static func hash01(text: String) -> float:
	return float(absi(text.hash()) % 10007) / 10007.0


## Fits a structure model to a rectangular obstacle footprint. [param corners] = the four corners (any winding),
## [param model_footprint] = the model's placement footprint (x = width across, z = depth along its forward -Z, metres),
## [param face_toward] = a world point the structure should face (the map centre). Returns `{heading, scale}`: the sim heading
## (rad) the model's front points along and the uniform scale (geometric mean of the two axis ratios). The four orientations
## (front along +/-u or +/-v) are ranked by how well the model's aspect matches the footprint; among the near-best ones (within
## [param aspect_slack] in log ratio) the one facing [param face_toward] wins, so a square bunker turns to the enemy and a
## long sandbag wall keeps its long side along the footprint's long side.
static func structure_fit(corners: PackedVector2Array, model_footprint: Vector2, face_toward: Vector2,
		aspect_slack: float) -> Dictionary:
	var centre := Vector2.ZERO
	for p in corners:
		centre += p
	centre /= float(corners.size())
	var u := corners[1] - corners[0]
	var v := corners[2] - corners[1]
	var lu := u.length()
	var lv := v.length()
	var un := u / maxf(lu, 0.0001)
	var vn := v / maxf(lv, 0.0001)
	var to_target := (face_toward - centre).normalized()
	var model_aspect := log(model_footprint.x / model_footprint.y)
	var options: Array[Dictionary] = []
	for f: Vector2 in [un, -un, vn, -vn]:
		var along_u := absf(f.dot(un)) > 0.5   # front along u: the model's width runs across, along v
		var ext_w := lv if along_u else lu
		var ext_d := lu if along_u else lv
		options.append({"f": f, "miss": absf(log(ext_w / ext_d) - model_aspect), "w": ext_w, "d": ext_d})
	var best_miss := INF
	for o in options:
		best_miss = minf(best_miss, float(o["miss"]))
	var pick: Dictionary = {}
	var pick_dot := -INF
	for o in options:
		if float(o["miss"]) <= best_miss + aspect_slack:
			var d := (o["f"] as Vector2).dot(to_target)
			if d > pick_dot + 0.0001:
				pick_dot = d
				pick = o
	var f: Vector2 = pick["f"]
	var sx: float = float(pick["w"]) / model_footprint.x
	var sz: float = float(pick["d"]) / model_footprint.y
	return {"heading": atan2(f.x, -f.y), "scale": sqrt(sx * sz)}


## Clamps the camera focus [param focus] to the map bounds grown by [param margin] metres; a negative margin = no limit.
static func clamp_focus(focus: Vector2, bounds_min: Vector2, bounds_max: Vector2, margin: float) -> Vector2:
	if margin < 0.0:
		return focus
	return Vector2(clampf(focus.x, bounds_min.x - margin, bounds_max.x + margin),
		clampf(focus.y, bounds_min.y - margin, bounds_max.y + margin))


## Size (px) of a minimap showing the bounds [param bounds_size] (m) inside a box whose longer side is [param max_px].
static func minimap_size(bounds_size: Vector2, max_px: float) -> Vector2:
	var k := max_px / maxf(maxf(bounds_size.x, bounds_size.y), 0.0001)
	return Vector2(bounds_size.x * k, bounds_size.y * k)


## World point (x, z) -> minimap pixel for a minimap of [param size_px] showing [param bounds_min] .. [param bounds_max]
## (north up: the map's smallest z is the top).
static func world_to_minimap(p: Vector2, bounds_min: Vector2, bounds_max: Vector2, size_px: Vector2) -> Vector2:
	var span := bounds_max - bounds_min
	return Vector2((p.x - bounds_min.x) / maxf(span.x, 0.0001) * size_px.x, (p.y - bounds_min.y) / maxf(span.y, 0.0001) * size_px.y)


## The map choices of `duel.json` `maps` (each `{id, label, default_start, camera_margin_m?}`) as typed dictionaries
## `{id, label, default_start, camera_margin_m}` (margin -1 = no camera limit); entries without an id are dropped.
## An empty / missing list gives one entry for [param fallback_id] with [param fallback_start].
static func map_choices(duel_cfg: Dictionary, fallback_id: String, fallback_start: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Variant in duel_cfg.get("maps", []):
		if not (e is Dictionary) or not (e as Dictionary).has("id"):
			continue
		var d: Dictionary = e
		out.append({
			"id": String(d["id"]),
			"label": String(d.get("label", d["id"])),
			"default_start": String(d.get("default_start", fallback_start)),
			"camera_margin_m": float(d["camera_margin_m"]) if d.get("camera_margin_m") != null else -1.0,
		})
	if out.is_empty():
		out.append({"id": fallback_id, "label": fallback_id, "default_start": fallback_start, "camera_margin_m": -1.0})
	return out


## The choice with [param id] in [param choices]; `{}` when absent.
static func choice_of(choices: Array[Dictionary], id: String) -> Dictionary:
	for c in choices:
		if c["id"] == id:
			return c
	return {}


## True when the raw map data [param map_dict] (`data/maps/<id>.json`) can run in match mode: it has lanes, an HQ for each team and a depot
## (`Match.check_setup` is the real check; this only decides what the start panel offers).
static func supports_match(map_dict: Dictionary) -> bool:
	if (map_dict.get("lanes", []) as Array).is_empty():
		return false
	var hq_teams: Dictionary = {}
	var depots := 0
	for o: Variant in map_dict.get("objectives", []):
		if not (o is Dictionary):
			continue
		match str((o as Dictionary).get("kind", "")):
			"hq":
				hq_teams[(o as Dictionary).get("team")] = true
			"depot":
				depots += 1
	return hq_teams.size() >= 2 and depots > 0

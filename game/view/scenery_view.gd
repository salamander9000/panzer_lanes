class_name SceneryView
extends Node3D
## The broken-state dressing of the destructible scenery (design/specs/destructible_scenery.md, ADR 0064). The intact obstacle is drawn like any other
## (kit MultiMesh instances, greybox tree, prism); when the sim reports `scenery_broken` the [MapView] hides those drawn parts and this node stands the
## broken look there, built from the existing assets only: a tree becomes a stump (a short cut cylinder) and the same tree glb lying along the way the hit
## came, a wall span a row of low stones (`rock_outcrop_s`, squashed flat, jittered along the span), a house or barn the `house_ruin` glb fitted to
## every remnant box of the sim plus flat rubble on the freed ground. All of it is non-blocking decoration (the sim holds the colliders: the remnants of
## a house are real obstacles). No runtime random numbers: every variation is a hash of the obstacle id ([method MapMath.hash01]) and the event's
## `dir_deg`, so the same break looks the same on every machine. Sizes and props: `world.json` `map.scenery`. Rules: none.

## Obstacles broken (and dressed) so far.
var broken_count: int = 0

var _map: MapDef = null
var _cfg: Dictionary = {}              # world.json `map`
var _scn: Dictionary = {}              # world.json `map.scenery`
var _kit: WorldKitView = null          # null: the kit is off (boxes and prisms stand in for the glbs)
var _defs: Dictionary = {}             # destructible obstacle id -> its ObstacleDef (taken at build: the sim drops it from the map on a break)
var _holders: Dictionary = {}          # obstacle id -> the Node3D that holds its dressing
var _hide: Callable = Callable()       # (id: String) -> bool, hides the intact drawing
var _prop_mat: Material = null
var _stump_mesh: CylinderMesh = null
var _stump_mat: StandardMaterial3D = null
var _cut_mesh: CylinderMesh = null
var _cut_mat: StandardMaterial3D = null
var _box_mat: StandardMaterial3D = null


## [param map] = the match's [MapDef], [param cfg] = `world.json` `map`, [param kit] = the [WorldKitView] (null when the kit is off),
## [param breakables] = the destructible obstacles as built, [param hide_fn] = `(obstacle id) -> bool`, hides what was drawn for one.
func setup(map: MapDef, cfg: Dictionary, kit: WorldKitView, breakables: Array[ObstacleDef], hide_fn: Callable) -> void:
	_map = map
	_cfg = cfg
	_scn = cfg["scenery"]
	_kit = kit
	_hide = hide_fn
	for ob in breakables:
		_defs[ob.id] = ob


## True when [param obstacle_id] is a destructible obstacle that has not been broken yet.
func is_standing(obstacle_id: String) -> bool:
	return _defs.has(obstacle_id) and not _holders.has(obstacle_id)


## The node holding the dressing of the broken obstacle [param obstacle_id]; null while it stands.
func holder_of(obstacle_id: String) -> Node3D:
	return _holders.get(obstacle_id)


## Applies one `scenery_broken` event ([param d] = its data: `id`, `dir_deg`, ...): hides the intact drawing and dresses the break. False for an
## unknown or already broken id (nothing changes).
func break_obstacle(d: Dictionary) -> bool:
	var id := String(d.get("id", ""))
	if not is_standing(id):
		return false
	var ob: ObstacleDef = _defs[id]
	if _hide.is_valid():
		_hide.call(id)
	var holder := Node3D.new()
	holder.name = "Broken_" + id
	add_child(holder)
	_holders[id] = holder
	broken_count += 1
	match ob.breakable_kind:
		&"tree":
			_dress_tree(ob, float(d.get("dir_deg", 0.0)), holder)
		&"wall":
			_dress_wall(ob, holder)
		&"fence":
			_dress_fence(ob, holder)
		&"house":
			_dress_house(ob, holder)
	return true


# --- tree ----------------------------------------------------------------------------------------------------------

func _dress_tree(ob: ObstacleDef, dir_deg: float, holder: Node3D) -> void:
	var t: Dictionary = _scn["tree"]
	var fc := MapMath.footprint_circle(ob.poly)
	var foot: Vector2 = fc["centre"]
	var item: KitPlan.Item = null
	if _kit != null and _kit.breakable_items.has(ob.id):
		item = (_kit.breakable_items[ob.id] as Array)[0]
		foot = Vector2(item.xf.origin.x, item.xf.origin.z)
	var k := item.xf.basis.get_scale().x if item != null else float(t["greybox_scale"])
	_add_stump(holder, foot, k, t)
	var fall := dir_deg + (_unit(ob.id + "_fall") - 0.5) * 2.0 * float(t["yaw_jitter_deg"])
	var along := SimMath.dir(deg_to_rad(fall))
	var up_axis := Vector3(along.x, 0.0, along.y)            # the tree's own up axis now points where it fell
	var side := up_axis.cross(Vector3.UP).normalized()
	var lie := Basis(side, up_axis, side.cross(up_axis))
	var spin := _unit(ob.id + "_spin") * TAU        # about the trunk, so the lopsided canopies do not all lie alike
	var s := k * lerpf(float(t["scale_min"]), float(t["scale_max"]), _unit(ob.id + "_fallsize"))
	var basis := (lie * Basis(Vector3.UP, spin)).scaled(Vector3(s, s, s))
	var origin := Vector3(foot.x, 0.0, foot.y) + up_axis * float(t["foot_offset_m"])
	if item != null and _kit.prop(item.prop) != null:
		var kp := _kit.prop(item.prop)
		var xf := Transform3D(basis, origin)
		# A round crown seen from above reads as a standing tree: it is squashed flat (in the world, about the ground) and every part is lowered
		# onto the ground by its own lowest point, so the trunk and the crown both lie.
		var post: Dictionary = {}
		var squash := float((t["crown_squash"] as Dictionary).get(item.prop, 1.0))
		for part in kp.parts:
			if not bool(part["visible"]):
				continue
			var flat := Transform3D(Basis.from_scale(Vector3(1.0, squash if String(part["name"]) == "Canopy" else 1.0, 1.0)), Vector3.ZERO)
			var low := ((flat * xf * (part["xform"] as Transform3D)) * (part["mesh"] as Mesh).get_aabb()).position.y
			flat.origin.y = float(t["ground_gap_m"]) - low
			post[part["name"]] = flat
		_kit.spawn_prop(item.prop, xf, holder, post)
	else:
		_add_greybox_fallen_tree(holder, Transform3D(basis, origin), s, ob)


## The cut stump: a short cylinder of the trunk's colour with a pale top.
func _add_stump(holder: Node3D, foot: Vector2, k: float, t: Dictionary) -> void:
	if _stump_mesh == null:
		var tree: Dictionary = _cfg["tree"]
		var segs := int(tree["trunk_segments"]) + int(t["stump_extra_segments"])
		_stump_mesh = CylinderMesh.new()
		_stump_mesh.top_radius = 1.0
		_stump_mesh.bottom_radius = float(t["stump_flare"])
		_stump_mesh.height = 1.0
		_stump_mesh.radial_segments = segs
		_stump_mesh.rings = 1
		_stump_mat = ViewUtil.lit(ViewUtil.color(tree["trunk_color"]))
		_cut_mesh = CylinderMesh.new()
		_cut_mesh.top_radius = 1.0
		_cut_mesh.bottom_radius = 1.0
		_cut_mesh.height = 1.0
		_cut_mesh.radial_segments = segs
		_cut_mesh.rings = 1
		_cut_mat = ViewUtil.lit(ViewUtil.color(t["cut_color"]))
	var r := float((_cfg["tree"]["fixed"] as Dictionary)["trunk_radius_m"]) * k * float(t["stump_radius_frac"])
	var h := float(t["stump_height_m"])
	var body := MeshInstance3D.new()
	body.mesh = _stump_mesh
	body.material_override = _stump_mat
	body.scale = Vector3(r, h, r)
	body.position = Vector3(foot.x, h * 0.5, foot.y)
	holder.add_child(body)
	var cut := MeshInstance3D.new()
	cut.mesh = _cut_mesh
	cut.material_override = _cut_mat
	cut.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cut.scale = Vector3(r * float(t["cut_radius_frac"]), float(t["cut_thickness_m"]), r * float(t["cut_radius_frac"]))
	cut.position = Vector3(foot.x, h + float(t["cut_lift_m"]), foot.y)
	holder.add_child(cut)


## Kit off: the fallen greybox tree is a cylinder trunk and a cone canopy lying along the way it fell.
func _add_greybox_fallen_tree(holder: Node3D, xf: Transform3D, s: float, ob: ObstacleDef) -> void:
	var tree: Dictionary = _cfg["tree"]
	var f: Dictionary = tree["fixed"]
	var total := float(f["height_m"]) * s
	var trunk_len := total * float(tree["trunk_frac"])
	var trunk_r := float(f["trunk_radius_m"]) * s
	var canopy_r := float(f["canopy_radius_m"]) * s
	var lift := maxf(trunk_r, canopy_r * float(_scn["tree"]["greybox_canopy_lift_frac"]))
	var trunk := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = trunk_r
	tm.bottom_radius = trunk_r
	tm.height = trunk_len
	tm.radial_segments = int(tree["trunk_segments"])
	trunk.mesh = tm
	trunk.material_override = _stump_mat if _stump_mat != null else ViewUtil.lit(ViewUtil.color(tree["trunk_color"]))
	trunk.transform = Transform3D(xf.basis.orthonormalized(), xf.origin + Vector3(0.0, lift, 0.0)) * Transform3D(Basis.IDENTITY, Vector3(0.0, trunk_len * 0.5, 0.0))
	holder.add_child(trunk)
	var canopy := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = canopy_r
	cm.height = total - trunk_len * 0.5
	cm.radial_segments = int(tree["canopy_segments"])
	canopy.mesh = cm
	var cols: Array = tree["canopy_colors"]
	canopy.material_override = ViewUtil.lit(ViewUtil.color(cols[int(_unit(ob.id) * 1000.0) % cols.size()]))
	canopy.transform = Transform3D(xf.basis.orthonormalized(), xf.origin + Vector3(0.0, lift, 0.0)) * Transform3D(Basis.IDENTITY, Vector3(0.0, trunk_len * 0.5 + cm.height * 0.5, 0.0))
	holder.add_child(canopy)


# --- wall ----------------------------------------------------------------------------------------------------------

## The village kit's rubble tile (`<wall id>_broken`, or the manifest's `broken`) on every tile of the span, with the intact tile's transform; false when the span has
## no such glb (then the rubble band below).
func _dress_wall_glb(ob: ObstacleDef, holder: Node3D) -> bool:
	if _kit == null or not _kit.breakable_items.has(ob.id):
		return false
	var tiles: Array = _kit.breakable_items[ob.id]
	var ids: Array[String] = []
	for it: KitPlan.Item in tiles:
		var prop := _kit.prop(it.prop)
		var id := VillageKit.broken_for(_kit.config(), prop, 0.0, _kit.loaded_props()) if prop != null else ""
		if id == "":
			return false
		ids.append(id)
	for i in tiles.size():
		_kit.spawn_prop(ids[i], (tiles[i] as KitPlan.Item).xf, holder)
	return not tiles.is_empty()


## A band of low rubble along the span: flat boulders and broken-off slabs of the wall's own stone, jittered along and across it, a few dm high, so it reads
## as drivable. Slabs lie roughly along the span, boulders any way.
func _dress_wall(ob: ObstacleDef, holder: Node3D) -> void:
	if _dress_wall_glb(ob, holder):
		return
	var w: Dictionary = _scn["wall"]
	var c := ob.poly.points
	var u := c[1] - c[0]
	var v := c[2] - c[1]
	var along: Vector2 = u.normalized() if u.length() >= v.length() else v.normalized()
	var length := maxf(u.length(), v.length())
	var thick := minf(u.length(), v.length())
	var across := Vector2(-along.y, along.x)
	var n := maxi(int(ceil(length / float(w["spacing_m"]))), 2)
	var span_yaw := atan2(-along.y, along.x)   # the yaw that lays a model's +X along the span
	for i in n:
		var key := "%s_stone%d" % [ob.id, i]
		var t := (float(i) + _unit(key + "a")) / float(n)
		var off := (_unit(key + "o") - 0.5) * 2.0 * (thick * 0.5 + float(w["lateral_m"]))
		var p := ob.poly.centroid + along * (t - 0.5) * length + across * off
		var slab := _unit(key + "s") < float(w["slab_share"])
		_add_stone(holder, String(w["slab_prop"]) if slab else String(w["prop"]), p, key, float(w["height_m"]), float(w["width_min"]),
			float(w["width_max"]), float(w["sink_frac"]), float(w["tilt_deg"]), span_yaw if slab else NAN)


## One flat stone / rubble piece of prop [param prop_id] at [param p]: hashed yaw (around [param yaw_base] +- 0.7 rad when that is not NAN) and size,
## squashed to about [param height_m] tall, leaning up to [param tilt_deg].
func _add_stone(holder: Node3D, prop_id: String, p: Vector2, key: String, height_m: float, w_min: float, w_max: float, sink_frac: float,
		tilt_deg: float, yaw_base: float = NAN) -> void:
	var prop: KitProp = _kit.prop(prop_id) if _kit != null else null
	var st: Dictionary = _scn["stone"]
	var fb: Array = st["fallback_footprint_m"]
	var nominal_h := prop.height if prop != null else float(st["fallback_height_m"])
	var nominal_w := prop.footprint if prop != null else Vector2(float(fb[0]), float(fb[1]))
	var sxz := lerpf(w_min, w_max, _unit(key + "w"))
	var sy := height_m * lerpf(float(st["height_var_min"]), float(st["height_var_max"]), _unit(key + "h")) / nominal_h
	var yaw := _unit(key + "y") * TAU if is_nan(yaw_base) else yaw_base + (_unit(key + "y") - 0.5) * float(st["slab_yaw_spread_rad"])
	var lean := Basis(Vector3.RIGHT, deg_to_rad((_unit(key + "tx") - 0.5) * 2.0 * tilt_deg)) \
		* Basis(Vector3.FORWARD, deg_to_rad((_unit(key + "tz") - 0.5) * 2.0 * tilt_deg))
	var basis := Basis(Vector3.UP, yaw) * lean * Basis.from_scale(Vector3(sxz, sy, sxz))
	var origin := Vector3(p.x, -sink_frac * height_m, p.y)
	if prop != null:
		_kit.spawn_prop(prop_id, Transform3D(basis, origin), holder)
		return
	if _box_mat == null:   # kit off: a grey slab
		_box_mat = ViewUtil.lit(ViewUtil.color(_cfg["looks"]["wall"]["wall"]))
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(nominal_w.x * float(st["fallback_box_frac"]), nominal_h, nominal_w.y * float(st["fallback_box_frac"]))
	mi.mesh = bm
	mi.material_override = _box_mat
	mi.transform = Transform3D(basis, origin + Vector3(0.0, nominal_h * sy * 0.5, 0.0))
	holder.add_child(mi)


## A fence run that yielded (a hull drove through it): broken boards and posts lying flat along the run, the fence's own kit piece scaled low and leaning.
func _dress_fence(ob: ObstacleDef, holder: Node3D) -> void:
	var f: Dictionary = _scn["fence"]
	var c := ob.poly.points
	var u := c[1] - c[0]
	var v := c[2] - c[1]
	var along: Vector2 = u.normalized() if u.length() >= v.length() else v.normalized()
	var length := maxf(u.length(), v.length())
	var thick := minf(u.length(), v.length())
	var across := Vector2(-along.y, along.x)
	var n := maxi(int(ceil(length / float(f["spacing_m"]))), 1)
	var span_yaw := atan2(-along.y, along.x)
	for i in n:
		var key := "%s_board%d" % [ob.id, i]
		var t := (float(i) + _unit(key + "a")) / float(n)
		var off := (_unit(key + "o") - 0.5) * 2.0 * (thick * 0.5 + float(f["lateral_m"]))
		var p := ob.poly.centroid + along * (t - 0.5) * length + across * off
		_add_stone(holder, String(f["prop"]), p, key, float(f["height_m"]), float(f["width_min"]), float(f["width_max"]), float(f["sink_frac"]),
			float(f["tilt_deg"]), span_yaw)


# --- house / barn ----------------------------------------------------------------------------------------------------

## The village kit's broken glb of this house (manifest `broken.xn` / `broken.xp`, the side where the remnant stands in the house's own frame) drawn with the intact
## house's transform; false when the house is not a kit house or the kit has no broken glb for it (the dressing below then applies).
func _dress_house_glb(ob: ObstacleDef, holder: Node3D) -> bool:
	if _kit == null or not _kit.breakable_items.has(ob.id):
		return false
	var it: KitPlan.Item = (_kit.breakable_items[ob.id] as Array)[0]
	var prop := _kit.prop(it.prop)
	if prop == null or ob.remnants.is_empty():
		return false
	var rx := 0.0
	for rem in ob.remnants:
		rx += (it.xf.affine_inverse() * Vector3(rem.poly.centroid.x, 0.0, rem.poly.centroid.y)).x
	var id := VillageKit.broken_for(_kit.config(), prop, rx / float(ob.remnants.size()), _kit.loaded_props())
	if id == "":
		return false
	_kit.spawn_prop(id, it.xf, holder)
	return true


## Each remnant box of the sim becomes a roofless wall ruin (jittered runs of the high stone wall along most of its edges, broken tops, a boulder mound
## inside: lower than the props' own ruins) and a little rubble lies against it. The rest of the footprint stays bare: that is the drive strip.
func _dress_house(ob: ObstacleDef, holder: Node3D) -> void:
	if _dress_house_glb(ob, holder):
		return
	var h: Dictionary = _scn["house"]
	var wall: KitProp = _kit.prop(String(h["ruin_wall_prop"])) if _kit != null else null
	for rem in ob.remnants:
		if wall != null:
			_dress_remnant(rem, wall, h, holder)
		else:
			_add_remnant_prism(holder, rem)
	for ri in ob.remnants.size():
		var rem := ob.remnants[ri]
		var perimeter := 0.0
		for e in rem.poly.points.size():
			perimeter += rem.poly.points[e].distance_to(rem.poly.points[(e + 1) % rem.poly.points.size()])
		var want := clampi(int(round(perimeter / float(h["per_remnant_m"]))), int(h["rubble_min"]), int(h["rubble_max"]))
		var reach := float(h["rubble_reach_m"])
		for k in want:
			for a in int(h["attempts"]):
				var key := "%s_rubble%d_%d_%d" % [ob.id, ri, k, a]
				var p := Vector2(lerpf(rem.poly.min_pt.x - reach, rem.poly.max_pt.x + reach, _unit(key + "x")),
					lerpf(rem.poly.min_pt.y - reach, rem.poly.max_pt.y + reach, _unit(key + "z")))
				if _inside_by(ob.poly, p, float(h["edge_margin_m"])) < 0.0:
					continue
				var d := _distance_outside(rem.poly, p)
				if d < float(h["remnant_margin_m"]) or d > reach:
					continue
				var in_other := false
				for other in ob.remnants:
					if other != rem and _inside_by(other.poly, p, -float(h["remnant_margin_m"])) > 0.0:
						in_other = true
						break
				if in_other:
					continue
				var slab := _unit(key + "s") < float(h["slab_share"])
				_add_stone(holder, String(h["slab_prop"]) if slab else String(h["rubble_prop"]), p, key, float(h["height_m"]), float(h["width_min"]),
					float(h["width_max"]), float(h["sink_frac"]), float(h["tilt_deg"]))
				break


## One remnant box as a ruin: wall runs on most edges (inset by half a wall), each cut into segments of hashed height, the last one of a run leaning
## down, plus a few boulders heaped inside so the box reads as the solid cover it is.
func _dress_remnant(rem: ObstacleDef, wall: KitProp, h: Dictionary, holder: Node3D) -> void:
	var pts := rem.poly.points
	var n := pts.size()
	var top := rem.height_m * float(h["ruin_height_frac"])
	var thick := float(h["ruin_wall_thick_m"])
	var wall_id := String(h["ruin_wall_prop"])
	var longest := 0
	for e in n:
		if pts[e].distance_to(pts[(e + 1) % n]) > pts[longest].distance_to(pts[(longest + 1) % n]):
			longest = e
	for e in n:
		var key := "%s_edge%d" % [rem.id, e]
		if e != longest and _unit(key) > float(h["ruin_edge_keep"]):
			continue
		var a := pts[e]
		var b := pts[(e + 1) % n]
		var dir := (b - a).normalized()
		var len := a.distance_to(b)
		var inward := -rem.poly.normals[e]
		var segs := maxi(int(round(len / float(h["ruin_segment_m"]))), 1)
		var seg_len := len / float(segs)
		for s in segs:
			var skey := "%s_seg%d" % [key, s]
			var last := s == segs - 1
			if not last and s > 0 and _unit(skey + "d") < float(h["ruin_seg_drop"]):
				continue   # a gap in the run
			var frac := lerpf(float(h["ruin_height_min_frac"]), 1.0, _unit(skey + "h"))
			var p := a + dir * (float(s) + 0.5) * seg_len + inward * thick * 0.5
			var yaw := atan2(-dir.y, dir.x)
			var lean := Basis.IDENTITY
			if last:
				lean = Basis(Vector3.FORWARD, deg_to_rad(float(h["ruin_end_tilt_deg"]) * (1.0 if _unit(skey + "t") < 0.5 else -1.0)))
			var basis := Basis(Vector3.UP, yaw) * lean * Basis.from_scale(Vector3(seg_len / wall.footprint.x, top * frac / wall.height, thick / wall.footprint.y))
			_kit.spawn_prop(wall_id, Transform3D(basis, Vector3(p.x, 0.0, p.y)), holder)
	var area := KitPlan.polygon_area(rem.poly)
	var mounds := clampi(int(round(area / float(h["ruin_mound_m2"]))), 2, int(h["ruin_mound_max"]))
	for k in mounds:
		for at in int(h["attempts"]):
			var key := "%s_mound%d_%d" % [rem.id, k, at]
			var p := Vector2(lerpf(rem.poly.min_pt.x, rem.poly.max_pt.x, _unit(key + "x")), lerpf(rem.poly.min_pt.y, rem.poly.max_pt.y, _unit(key + "z")))
			if _inside_by(rem.poly, p, thick) < 0.0:
				continue
			_add_stone(holder, String(h["rubble_prop"]), p, key, float(h["ruin_mound_height_m"]), float(h["ruin_mound_w_min"]),
				float(h["ruin_mound_w_max"]), float(h["sink_frac"]), float(h["tilt_deg"]))
			break


func _add_remnant_prism(holder: Node3D, rem: ObstacleDef) -> void:
	var look: Dictionary = (_cfg["looks"] as Dictionary).get("ruin", (_cfg["looks"] as Dictionary)["house"])
	var mi := MeshInstance3D.new()
	mi.mesh = WorldView.extrude(rem.poly, rem.height_m, ViewUtil.color(look["wall"]), ViewUtil.color(look["roof"]))
	if _prop_mat == null:
		_prop_mat = FairView.prop_material()
	mi.material_override = _prop_mat
	holder.add_child(mi)


## Distance (m) from [param p] to the convex [param poly]: 0 inside, else to the nearest edge segment.
static func _distance_outside(poly: ConvexPoly, p: Vector2) -> float:
	if _inside_by(poly, p, 0.0) >= 0.0:
		return 0.0
	var best := INF
	var n := poly.points.size()
	for e in n:
		var a := poly.points[e]
		var b := poly.points[(e + 1) % n]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1.0e-9), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


## How far [param p] is inside [param poly] beyond [param need] metres (negative = outside that inset).
static func _inside_by(poly: ConvexPoly, p: Vector2, need: float) -> float:
	var d := INF
	for e in poly.points.size():
		d = minf(d, -(p - poly.points[e]).dot(poly.normals[e]))
	return d - need


## A number in [0, 1) from [param key]: the string hash, mixed (the plain [method MapMath.hash01] gives nearly equal numbers for keys that differ in the last
## letter or digit, which lines the stones up). Same key, same number, on every machine.
static func _unit(key: String) -> float:
	var h := key.hash() & 0xFFFFFFFF
	h = ((h >> 16) ^ h) * 0x45d9f3b & 0xFFFFFFFF
	h = ((h >> 16) ^ h) * 0x45d9f3b & 0xFFFFFFFF
	h = (h >> 16) ^ h
	return float(h & 0xFFFFFF) / 16777216.0

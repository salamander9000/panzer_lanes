class_name GarageFit
extends RefCounted
## Seats the parts of a modular garage tank on each other (view code, design/specs/modular_garage.md): the turret on the hull, the gun on the
## turret / casemate, so mixed models do not float apart. Every part comes from another model and each mesh reaches a different distance from its
## own pivot, so mounting at the pivots alone leaves gaps. The measure is the **actual triangles** (not pivots or bounding boxes):
## - [method seat_turret] lowers a turret whose underside does not touch the hull along the hull's -Y by the smallest ray gap (never raises, never moves
##   a turret that already touches or sinks into the hull);
## - [method seat_gun] slides a gun whose mantlet (else its rear end) does not touch its turret / casemate back along its own +Z (the front is -Z) by the
##   smallest ray gap;
## - [method fit_mantlet] (bug B383) narrows only the mantlet *wings* of a gun whose mantlet overhangs the turret's sides, on a duplicated mesh (the
##   barrel's length and radius, its muzzle and every other part are untouched; no uniform scaling anywhere).
## [method fit_tank] runs all three and returns the record the builders store as the root meta `garage_fit`. Pure geometry: no rules, no data numbers,
## nothing is written to shared resources (a narrowed gun is a new mesh with the same surface materials). [member enabled] switches the whole fit
## off (the render helper `tools/garage_side_views.gd` draws "before" images with it).

## False = every helper does nothing (builders then keep the plain pivot mounting).
static var enabled: bool = true

## A pair counts as touching when its meshes are this close (or cross each other), metres.
const CONTACT_M: float = 0.012
## The contact probe looks this much farther than [constant CONTACT_M] (a distance just above it must still read as "not touching").
const CONTACT_PROBE_M: float = 0.001
## A seated part ends this deep inside its neighbour, so the seam has no sliver of light.
const OVERLAP_M: float = 0.01
## The most a turret is ever lowered, metres (a bigger need is recorded as capped).
const MAX_DROP_M: float = 0.3
## The most a gun is ever slid back, metres (a bigger need is recorded as capped).
const MAX_SLIDE_M: float = 0.8
## A seat sunk deeper than this behind the turret's / casemate's front surface is recorded as `gun_buried` (it stays where it is), metres.
const MAX_BURIAL_M: float = 1.0
## A mantlet wing sticking out of the turret's side by more than this is narrowed, metres.
const MANTLET_TOLERANCE_M: float = 0.04
## The narrowest factor of a mantlet wing (x' = axis + sign * (r + (|dx| - r) * k)).
const MANTLET_K_MIN: float = 0.5
## A factor this close to [constant MANTLET_K_MIN] counts as floored.
const K_FLOOR_EPSILON: float = 0.0001
## A gun mount whose +Z leans more than this from its parent's +Z (a gun turned around) gets no narrowing (`mantlet_rotated`), degrees.
const MANTLET_MAX_TURN_DEG: float = 60.0

## How deep a turret's underside is: the ring that has to sit on the hull, metres.
const UNDERSIDE_M: float = 0.15

## A ray direction counts as not vertical below this |y|; a mount axis shorter than this, or a basis with a smaller determinant, is degenerate.
const _NOT_VERTICAL: float = 0.9
const _MIN_AXIS_LENGTH: float = 0.0001
const _MIN_DETERMINANT: float = 0.0000001
## Grid cell of the triangle queries, metres.
const _CELL_M: float = 0.2
## The rear part of a gun (metres from its back plane) that can hold a mantlet; a gun shorter than twice this uses its rear half.
const _MANTLET_ZONE_M: float = 0.9
## A mantlet wing stands at least this far out of the barrel's radius (a collar or a recoil sleeve does not), metres ...
const _WING_MIN_M: float = 0.18
## ... and has at least this many vertices (a block, not a bracket).
const _WING_MIN_VERTS: int = 24
## The height the mantlet shares with the turret: the wing vertices between these two quantiles of their heights, clipped to the turret's own height.
const _WING_Y_LOW_Q: float = 0.1
const _WING_Y_HIGH_Q: float = 0.9
## Where behind the turret's front the width is read for the mantlet: the wings' rear plane, but at least this deep and at most this deep (metres);
## when that cut holds no gun axis, the next of these steps further back is tried.
const _FACE_MIN_M: float = 0.1
const _FACE_MAX_M: float = 0.4
const _SLICE_STEPS_M: Array[float] = [0.0, 0.1, 0.2, 0.4]
## Caches: meshes of files (`_cache`), narrowed mantlets, whole-tank fits; the oldest entry goes when one is full.
const _CACHE_MAX: int = 200
const _NARROWED_MAX: int = 64
const _MEMO_MAX: int = 512

## mesh instance id -> {mesh, faces (local triangles, 3 per face), verts (local, unique per surface), gun?}; only meshes of files (a
## `resource_path`): the data of a generated mesh (a wedge, a narrowed gun) lives in that mesh's own meta `garage_fit_data` and dies with it.
static var _cache: Dictionary = {}
## "gun mesh key|axis|radius|k_pos|k_neg" -> the narrowed ArrayMesh
static var _narrowed_cache: Dictionary = {}
## whole-tank key -> {rec, upper_delta, gun_delta, gun_mesh}
static var _memo: Dictionary = {}


## A uniform grid over triangles (3 consecutive points each), for nearest point and segment queries.
class Grid extends RefCounted:
	var faces: PackedVector3Array
	var cell: float
	var cells: Dictionary = {}

	func _init(f: PackedVector3Array, c: float) -> void:
		faces = f
		cell = c
		for i in range(f.size() / 3):
			var a := f[i * 3]
			var b := f[i * 3 + 1]
			var d := f[i * 3 + 2]
			var lo := _ci(a.min(b).min(d))
			var hi := _ci(a.max(b).max(d))
			for x in range(lo.x, hi.x + 1):
				for y in range(lo.y, hi.y + 1):
					for z in range(lo.z, hi.z + 1):
						var key := Vector3i(x, y, z)
						if not cells.has(key):
							cells[key] = []
						(cells[key] as Array).append(i)

	func _ci(p: Vector3) -> Vector3i:
		return Vector3i(floori(p.x / cell), floori(p.y / cell), floori(p.z / cell))

	## The distance from [param p] to the nearest triangle when it is below [param limit], else [param limit].
	func nearest(p: Vector3, limit: float) -> float:
		var c := _ci(p)
		var best := limit
		var kmax := int(ceil(limit / cell)) + 1
		var k := 0
		while k <= kmax and float(k - 1) * cell < best:
			for dx in range(-k, k + 1):
				for dy in range(-k, k + 1):
					var edge := absi(dx) == k or absi(dy) == k
					var step := 1 if edge or k == 0 else 2 * k
					var dz := -k
					while dz <= k:
						var key := Vector3i(c.x + dx, c.y + dy, c.z + dz)
						if cells.has(key):
							for i: int in (cells[key] as Array):
								best = minf(best, GarageFit.point_triangle_distance(p, faces[i * 3], faces[i * 3 + 1], faces[i * 3 + 2]))
						dz += step
			k += 1
		return best

	## True when the segment [param p]-[param q] crosses a triangle.
	func segment_hits(p: Vector3, q: Vector3) -> bool:
		var lo := _ci(p.min(q))
		var hi := _ci(p.max(q))
		for x in range(lo.x, hi.x + 1):
			for y in range(lo.y, hi.y + 1):
				for z in range(lo.z, hi.z + 1):
					var key := Vector3i(x, y, z)
					if not cells.has(key):
						continue
					for i: int in (cells[key] as Array):
						if Geometry3D.segment_intersects_triangle(p, q, faces[i * 3], faces[i * 3 + 1], faces[i * 3 + 2]) != null:
							return true
		return false


## Forgets every cache (file meshes, narrowed mantlets, whole-tank fits): for tests and timings.
static func clear_caches() -> void:
	_cache.clear()
	_narrowed_cache.clear()
	_memo.clear()


# --- geometry access --------------------------------------------------------------------------------------------------

## The transform of [param node] in the frame of its ancestor [param frame] (the identity when it is the frame itself).
static func relative_transform(node: Node3D, frame: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != frame:
		t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


static func _data(mesh: Mesh) -> Dictionary:
	var own := mesh.resource_path == ""
	if own and mesh.has_meta("garage_fit_data"):
		return mesh.get_meta("garage_fit_data")
	var id := mesh.get_instance_id()
	if not own and _cache.has(id):
		return _cache[id]
	var verts := PackedVector3Array()
	for s in mesh.get_surface_count():
		var v: Variant = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		if v is PackedVector3Array:
			verts.append_array(v)
	var d := {"mesh": mesh if not own else null, "faces": mesh.get_faces(), "verts": verts}
	if own:
		mesh.set_meta("garage_fit_data", d)
	else:
		if _cache.size() >= _CACHE_MAX:
			_cache.erase(_cache.keys()[0])
		_cache[id] = d
	return d


## What identifies [param mesh] across builds: the file path of a loaded mesh, the meta `garage_fit_key` of a generated one that sets it (a wedge of a given
## size); "" for any other generated mesh (instance ids are reused, so they never key a memo).
static func _mesh_key(mesh: Mesh) -> String:
	if mesh.has_meta("garage_fit_key"):
		return str(mesh.get_meta("garage_fit_key"))
	return mesh.resource_path


## The triangles of [param mi] (3 consecutive points each) in the frame of its ancestor [param frame].
static func faces_in(mi: MeshInstance3D, frame: Node) -> PackedVector3Array:
	if mi.mesh == null:
		return PackedVector3Array()
	return relative_transform(mi, frame) * (_data(mi.mesh)["faces"] as PackedVector3Array)


## The vertices of [param mi] in the frame of its ancestor [param frame].
static func verts_in(mi: MeshInstance3D, frame: Node) -> PackedVector3Array:
	if mi.mesh == null:
		return PackedVector3Array()
	return relative_transform(mi, frame) * (_data(mi.mesh)["verts"] as PackedVector3Array)


static func _bounds(pts: PackedVector3Array) -> Array[Vector3]:
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for p in pts:
		lo = lo.min(p)
		hi = hi.max(p)
	return [lo, hi]


static func _faces_within(faces: PackedVector3Array, lo: Vector3, hi: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(faces.size() / 3):
		var a := faces[i * 3]
		var b := faces[i * 3 + 1]
		var c := faces[i * 3 + 2]
		var flo := a.min(b).min(c)
		var fhi := a.max(b).max(c)
		if flo.x <= hi.x and fhi.x >= lo.x and flo.y <= hi.y and fhi.y >= lo.y and flo.z <= hi.z and fhi.z >= lo.z:
			out.append(a)
			out.append(b)
			out.append(c)
	return out


static func _verts_within(pts: PackedVector3Array, lo: Vector3, hi: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in pts:
		if p.x >= lo.x and p.x <= hi.x and p.y >= lo.y and p.y <= hi.y and p.z >= lo.z and p.z <= hi.z:
			out.append(p)
	return out


## The distance from [param p] to the triangle [param a] [param b] [param c] (closest point on the triangle, Ericson).
static func point_triangle_distance(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return p.distance_to(a)
	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return p.distance_to(b)
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		return p.distance_to(a + ab * (d1 / (d1 - d3)))
	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return p.distance_to(c)
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		return p.distance_to(a + ac * (d2 / (d2 - d6)))
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		return p.distance_to(b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6))))
	var denom := 1.0 / (va + vb + vc)
	return p.distance_to(a + ab * (vb * denom) + ac * (vc * denom))


# --- distance and ray gap ---------------------------------------------------------------------------------------------

## The closest distance between the triangles of [param a] and [param b], both placed in the common ancestor [param frame]: the smaller of the
## vertex-to-triangle distances both ways (so two edges that pass each other closer than any vertex is are not measured), 0 when an edge of one crosses a
## triangle of the other. A mesh wholly inside a closed one has no crossing and reads its distance to the wall. [param cap] is returned when they are farther apart (so a test that
## only wants "within 2 cm" passes a small cap and stays fast); a distance at or below [param stop_below] ends the search early.
static func min_distance(a: MeshInstance3D, b: MeshInstance3D, frame: Node, cap: float = 2.0, stop_below: float = 0.0) -> float:
	if a.mesh == null or b.mesh == null:
		return cap
	return _distance(verts_in(a, frame), faces_in(a, frame), verts_in(b, frame), faces_in(b, frame), cap, stop_below)


static func _distance(va: PackedVector3Array, fa_all: PackedVector3Array, vb: PackedVector3Array, fb_all: PackedVector3Array,
		cap: float, stop_below: float) -> float:
	if va.is_empty() or vb.is_empty():
		return cap
	var ba := _bounds(va)
	var bb := _bounds(vb)
	var bfa := _bounds(fa_all)   # a part's triangles may reach beyond its own vertex set (a seat is a slice of a mesh)
	var bfb := _bounds(fb_all)
	var pad := Vector3(cap, cap, cap)
	var lo_a: Vector3 = (ba[0] as Vector3).min(bfa[0]) - pad
	var hi_a: Vector3 = (ba[1] as Vector3).max(bfa[1]) + pad
	var lo_b: Vector3 = (bb[0] as Vector3).min(bfb[0]) - pad
	var hi_b: Vector3 = (bb[1] as Vector3).max(bfb[1]) + pad
	if lo_a.x > hi_b.x or lo_b.x > hi_a.x or lo_a.y > hi_b.y or lo_b.y > hi_a.y or lo_a.z > hi_b.z or lo_b.z > hi_a.z:
		return cap
	var fa := _faces_within(fa_all, lo_b, hi_b)
	var fb := _faces_within(fb_all, lo_a, hi_a)
	if fa.is_empty() and fb.is_empty():
		return cap
	var gb := Grid.new(fb, _CELL_M)
	var best := cap
	for p in _verts_within(va, lo_b, hi_b):
		best = gb.nearest(p, best)
		if best <= stop_below:
			return best
	var ga := Grid.new(fa, _CELL_M)   # built only when the first direction did not already end the search
	for p in _verts_within(vb, lo_a, hi_a):
		best = ga.nearest(p, best)
		if best <= stop_below:
			return best
	for i in range(fa.size() / 3):
		for e in 3:
			if gb.segment_hits(fa[i * 3 + e], fa[i * 3 + (e + 1) % 3]):
				return 0.0
	for i in range(fb.size() / 3):
		for e in 3:
			if ga.segment_hits(fb[i * 3 + e], fb[i * 3 + (e + 1) % 3]):
				return 0.0
	return best


## The smallest distance a ray from any of [param origins] along [param dir] travels before it hits a triangle of [param faces] (3 consecutive
## points each; all in one frame); [constant @GDScript.INF] when no ray hits or the smallest is above [param max_gap]. With [param farthest] the largest
## of the rays' nearest hits instead (how far the deepest origin is from the surface in front of it).
static func gap_along(origins: PackedVector3Array, dir: Vector3, faces: PackedVector3Array, max_gap: float = INF, farthest: bool = false) -> float:
	if origins.is_empty() or faces.is_empty():
		return INF
	var d := dir.normalized()
	var ref := Vector3.UP if absf(d.y) < _NOT_VERTICAL else Vector3.RIGHT   # any axis not parallel to the ray
	var u := d.cross(ref).normalized()
	var v := d.cross(u)
	var olo := Vector2(INF, INF)
	var ohi := Vector2(-INF, -INF)
	for o in origins:
		var uv := Vector2(o.dot(u), o.dot(v))
		olo = olo.min(uv)
		ohi = ohi.max(uv)
	var cells := {}
	for i in range(faces.size() / 3):
		var a := faces[i * 3]
		var b := faces[i * 3 + 1]
		var c := faces[i * 3 + 2]
		var ua := Vector2(a.dot(u), a.dot(v))
		var ub := Vector2(b.dot(u), b.dot(v))
		var uc := Vector2(c.dot(u), c.dot(v))
		var lo := ua.min(ub).min(uc)
		var hi := ua.max(ub).max(uc)
		if lo.x > ohi.x or hi.x < olo.x or lo.y > ohi.y or hi.y < olo.y:
			continue
		for x in range(floori(lo.x / _CELL_M), floori(hi.x / _CELL_M) + 1):
			for y in range(floori(lo.y / _CELL_M), floori(hi.y / _CELL_M) + 1):
				var key := Vector2i(x, y)
				if not cells.has(key):
					cells[key] = []
				(cells[key] as Array).append(i)
	var best := INF
	var deepest := -INF
	for o in origins:
		var key2 := Vector2i(floori(o.dot(u) / _CELL_M), floori(o.dot(v) / _CELL_M))
		if not cells.has(key2):
			continue
		var nearest := INF
		for i: int in (cells[key2] as Array):
			var hit: Variant = Geometry3D.ray_intersects_triangle(o, d, faces[i * 3], faces[i * 3 + 1], faces[i * 3 + 2])
			if hit != null:
				nearest = minf(nearest, ((hit as Vector3) - o).dot(d))
		if not is_inf(nearest):
			best = minf(best, nearest)
			deepest = maxf(deepest, nearest)
	var result := deepest if farthest else best
	if is_inf(best) or result > max_gap:
		return INF
	return result


# --- the parts that must touch ----------------------------------------------------------------------------------------

## A turret's underside: its vertices (and the triangles that touch them) within [constant UNDERSIDE_M] of its lowest point along [param down], in
## [param frame]: `{verts, faces}`. That ring is what has to sit on the hull; a high bulge touching a fender does not count.
static func underside(turret: MeshInstance3D, frame: Node, down: Vector3) -> Dictionary:
	var verts := verts_in(turret, frame)
	var faces := faces_in(turret, frame)
	var ext := _span(verts, down).y - UNDERSIDE_M
	var kv := PackedVector3Array()
	for p in verts:
		if p.dot(down) >= ext:
			kv.append(p)
	var kf := PackedVector3Array()
	for i in range(faces.size() / 3):
		if faces[i * 3].dot(down) >= ext or faces[i * 3 + 1].dot(down) >= ext or faces[i * 3 + 2].dot(down) >= ext:
			kf.append(faces[i * 3])
			kf.append(faces[i * 3 + 1])
			kf.append(faces[i * 3 + 2])
	return {"verts": kv, "faces": kf}


## A gun's seat: the mantlet wings (the vertices of the rear zone that stand well out of the barrel's radius, and the triangles on them), else the whole rear
## zone of the gun ([method _gun_metrics]), in [param frame]: `{verts, faces}`. A narrowed copy seats like its source (same wings, pulled in). That is what has to meet the turret face; a barrel that pokes through a hole does not count.
static func gun_seat(gun: MeshInstance3D, frame: Node) -> Dictionary:
	if gun.mesh == null:
		return {"verts": PackedVector3Array(), "faces": PackedVector3Array()}
	var m := _gun_metrics(gun.mesh)
	var xf := relative_transform(gun, frame)
	var wing: bool = not (m["wing_verts"] as PackedVector3Array).is_empty()
	return {"verts": xf * (m["wing_seat_verts"] if wing else m["zone_verts"]), "faces": xf * (m["wing_faces"] if wing else m["zone_faces"])}


## The gap between [param turret]'s underside and [param hull] (both placed in [param frame]): the closest distance, 0 when the ring sinks into the hull,
## [param cap] when farther (see [method min_distance]).
static func turret_gap(hull: MeshInstance3D, turret: MeshInstance3D, frame: Node, cap: float = 2.0, stop_below: float = 0.0) -> float:
	if hull.mesh == null or turret.mesh == null:
		return cap
	var down := (relative_transform(hull, frame).basis * Vector3.DOWN).normalized()
	var part := underside(turret, frame, down)
	return _distance(part["verts"], part["faces"], verts_in(hull, frame), faces_in(hull, frame), cap, stop_below)


## The gap between [param gun]'s seat (see [method gun_seat]) and [param target] (a turret, casemate or wedge; both placed in [param frame]); 0 when the
## seat is sunk into the target (a ray forward from it hits the target).
static func gun_gap(target: MeshInstance3D, gun: MeshInstance3D, frame: Node, cap: float = 2.0, stop_below: float = 0.0) -> float:
	if target.mesh == null or gun.mesh == null:
		return cap
	var part := gun_seat(gun, frame)
	var tf := faces_in(target, frame)
	if not is_inf(gap_along(part["verts"], -relative_transform(gun, frame).basis.z, tf)):
		return 0.0
	return _distance(part["verts"], part["faces"], verts_in(target, frame), tf, cap, stop_below)


# --- seating ----------------------------------------------------------------------------------------------------------

## Lowers [param turret] (a child of [param hull], or of the same frame) along the hull's -Y until its underside just sinks into the hull, when it does
## not touch it ([method turret_gap]). Rays go down from the underside's vertices onto the hull's triangles and up from the hull's vertices onto the
## underside's; the smallest gap plus [constant OVERLAP_M] (it ends that far inside the hull) is the drop, at most [constant MAX_DROP_M]. A turret that
## touches or sinks into the hull stays; it is never raised.
## Returns `{moved: metres, state: "off" | "contact" | "dropped" | "capped" | "no_hit"}`.
static func seat_turret(hull: MeshInstance3D, turret: MeshInstance3D) -> Dictionary:
	if not enabled or hull.mesh == null or turret.mesh == null:
		return {"moved": 0.0, "state": "off"}
	var frame := turret.get_parent()
	if turret_gap(hull, turret, frame, CONTACT_M + CONTACT_PROBE_M, CONTACT_M) <= CONTACT_M:
		return {"moved": 0.0, "state": "contact"}
	var down := (relative_transform(hull, frame).basis * Vector3.DOWN).normalized()
	var part := underside(turret, frame, down)
	var gap := minf(gap_along(part["verts"], down, faces_in(hull, frame)), gap_along(verts_in(hull, frame), -down, part["faces"]))
	return _move(turret, down, gap, MAX_DROP_M, "dropped")


## Slides [param gun] (a child of [param target]'s frame) back along its own +Z until its seat ([method gun_seat]) just reaches [param target] (a turret,
## casemate or wedge mesh), when the two do not touch: the smallest ray gap (both ways, so the nearest wall of a hollow or open-fronted turret wins)
## plus [constant OVERLAP_M], at most [constant MAX_SLIDE_M]. When no ray hits it falls back to the bounding boxes (`state` "fallback_box") and, when even
## those do not face each other, leaves the gun (`state` "no_hit"). The gun's `Muzzle` child moves with it.
## A gun whose seat lies behind a surface of the target (a ray forward from some of it hits the target) is sunk into it and stays (`state` "inside",
## `depth`: how far its rearmost point is behind that surface; deeper than [constant MAX_BURIAL_M] [method fit_tank] records `gun_buried`).
## A gun shorter than twice the mantlet zone has its rear half as seat; a mesh without vertices has none (`state` "no_hit").
## Returns `{moved: metres, state: "off" | "contact" | "inside" | "slid" | "capped" | "fallback_box" | "no_hit", depth?: metres}`.
static func seat_gun(target: MeshInstance3D, gun: MeshInstance3D) -> Dictionary:
	if not enabled or target.mesh == null or gun.mesh == null:
		return {"moved": 0.0, "state": "off"}
	var frame := gun.get_parent()
	var back := gun.transform.basis.z.normalized()
	var part := gun_seat(gun, frame)
	var tv := verts_in(target, frame)
	var tf := faces_in(target, frame)
	var depth := gap_along(part["verts"], -back, tf, INF, true)
	if not is_inf(depth):
		return {"moved": 0.0, "state": "inside", "depth": depth}
	if _distance(part["verts"], part["faces"], tv, tf, CONTACT_M + CONTACT_PROBE_M, CONTACT_M) <= CONTACT_M:
		return {"moved": 0.0, "state": "contact"}
	var gap := minf(gap_along(part["verts"], back, tf), gap_along(tv, -back, part["faces"]))
	if not is_inf(gap):
		return _move(gun, back, gap, MAX_SLIDE_M, "slid")
	# no ray hits: slide until the seat's back plane meets the target's front plane, when their boxes overlap sideways
	var gv: PackedVector3Array = part["verts"]
	if gv.is_empty():
		return {"moved": 0.0, "state": "no_hit"}
	var side := back.cross(Vector3.UP).normalized()
	var up := back.cross(side).normalized()
	var gs := _span(gv, side)
	var gu := _span(gv, up)
	var ts := _span(tv, side)
	var tu := _span(tv, up)
	if gs.y < ts.x or ts.y < gs.x or gu.y < tu.x or tu.y < gu.x:
		return {"moved": 0.0, "state": "no_hit"}
	var box_gap := _span(tv, back).x - _span(gv, back).y
	if box_gap <= CONTACT_M:
		return {"moved": 0.0, "state": "no_hit"}
	var rec := _move(gun, back, box_gap, MAX_SLIDE_M, "slid")
	if rec["state"] == "slid":
		rec["state"] = "fallback_box"
	return rec


## Min and max of [param pts] projected on [param axis] as a Vector2 (x = min, y = max).
static func _span(pts: PackedVector3Array, axis: Vector3) -> Vector2:
	var lo := INF
	var hi := -INF
	for p in pts:
		var t := p.dot(axis)
		lo = minf(lo, t)
		hi = maxf(hi, t)
	return Vector2(lo, hi)


## Moves [param node] along [param dir] (in its parent's frame) by [param gap] plus the overlap (so it ends [constant OVERLAP_M] inside its neighbour),
## at most [param limit]; [param state] is what a move that fits the limit reports, "capped" what one that does not.
static func _move(node: Node3D, dir: Vector3, gap: float, limit: float, state: String) -> Dictionary:
	if is_inf(gap):
		return {"moved": 0.0, "state": "no_hit"}
	var dist := gap + OVERLAP_M
	if dist > limit:
		dist = limit
		state = "capped"
	node.transform.origin += dir * dist
	return {"moved": dist, "state": state}


# --- mantlet (B383) ---------------------------------------------------------------------------------------------------

## What a gun mesh looks like, in its own frame (cached per mesh): `{axis, radius, z_zone, wing_verts (the outer points), wing_faces, wing_seat_verts (all
## points of the wing faces), zone_verts, zone_faces}`. The zone is
## the rear [constant _MANTLET_ZONE_M] of the gun (z at or above `z_zone`; the gun's front is -Z; a gun shorter than twice that uses its rear half). The
## barrel's axis (x) and radius are the median ring (the vertices at one z, 1 cm bins) in front of the zone, so a muzzle brake or a collar does not decide.
## A wing vertex is a zone vertex that stands more than [constant _WING_MIN_M] out of the barrel's radius (at least [constant _WING_MIN_VERTS] of them,
## else the gun has no wings and the whole zone is its seat). A narrowed copy carries the metrics of its source mapped through the narrowing, so its
## seat is the same part of the gun (meta `garage_fit_metrics`).
static func _gun_metrics(mesh: Mesh) -> Dictionary:
	if mesh.has_meta("garage_fit_metrics"):
		return mesh.get_meta("garage_fit_metrics")
	var d := _data(mesh)
	if d.has("gun"):
		return d["gun"]
	var verts: PackedVector3Array = d["verts"]
	var faces: PackedVector3Array = d["faces"]
	var m := {"axis": 0.0, "radius": 0.0, "z_zone": 0.0, "wing_verts": PackedVector3Array(), "wing_faces": PackedVector3Array(),
		"wing_seat_verts": PackedVector3Array(), "zone_verts": PackedVector3Array(), "zone_faces": PackedVector3Array()}
	d["gun"] = m
	if verts.is_empty():
		return m
	var zr := _span(verts, Vector3.BACK)
	var zone := maxf(zr.y - _MANTLET_ZONE_M, zr.x + 0.5 * (zr.y - zr.x))
	var rings := {}
	for p in verts:
		if p.z >= zone:
			continue
		var key := roundi(p.z * 100.0)
		if not rings.has(key):
			rings[key] = Vector2(p.x, p.x)
		else:
			rings[key] = Vector2(minf(p.x, (rings[key] as Vector2).x), maxf(p.x, (rings[key] as Vector2).y))
	if rings.is_empty():
		return m
	var radii: Array[float] = []
	var centres: Array[float] = []
	for key: int in rings:
		var ring: Vector2 = rings[key]
		radii.append((ring.y - ring.x) * 0.5)
		centres.append((ring.x + ring.y) * 0.5)
	radii.sort()
	centres.sort()
	var axis: float = centres[centres.size() / 2]
	var r: float = radii[radii.size() / 2]
	m["axis"] = axis
	m["radius"] = r
	m["z_zone"] = zone
	var edge := r + _WING_MIN_M
	var wv := PackedVector3Array()
	var zv := PackedVector3Array()
	for p in verts:
		if p.z >= zone:
			zv.append(p)
			if absf(p.x - axis) > edge:
				wv.append(p)
	var wf := PackedVector3Array()
	var zf := PackedVector3Array()
	for i in range(faces.size() / 3):
		var a := faces[i * 3]
		var b := faces[i * 3 + 1]
		var c := faces[i * 3 + 2]
		if a.z < zone or b.z < zone or c.z < zone:
			continue
		zf.append_array([a, b, c])
		if absf(a.x - axis) > edge or absf(b.x - axis) > edge or absf(c.x - axis) > edge:
			wf.append_array([a, b, c])
	if wv.size() < _WING_MIN_VERTS:   # a sight or a bracket on the side is no mantlet
		wv = PackedVector3Array()
		wf = PackedVector3Array()
	var seen := {}
	var ws := PackedVector3Array()
	for p in wf:   # the mantlet's own points, inner ones too: tips beyond a narrow turret cannot be what meets it
		if not seen.has(p):
			seen[p] = true
			ws.append(p)
	m["wing_seat_verts"] = ws
	m["wing_verts"] = wv
	m["zone_verts"] = zv
	m["wing_faces"] = wf
	m["zone_faces"] = zf
	return m


## True when the gun mount [param gun_xf] does not turn the gun around (its +Z leans at most [constant MANTLET_MAX_TURN_DEG] from its parent's +Z) and is
## invertible. A yawed, tilted, mirrored or scaled mount passes: the mantlet is measured in the gun's own frame.
static func _mount_usable(gun_xf: Transform3D) -> bool:
	var z := gun_xf.basis.z
	if z.length() < _MIN_AXIS_LENGTH or absf(gun_xf.basis.determinant()) < _MIN_DETERMINANT:
		return false
	return rad_to_deg(z.normalized().angle_to(Vector3.BACK)) <= MANTLET_MAX_TURN_DEG


## Narrows the mantlet wings of [param gun] (a child of [param turret]'s frame) when they stick out of the turret's sides (bug B383). Measured and
## narrowed in the gun's own frame (so a yawed, mirrored or scaled mount works; a gun turned around gets `state` "rotated" and stays): the barrel axis
## `a` and radius `r` come from [method _gun_metrics]; every vertex of the rear zone with `|x - a| > r` is moved to `a + sign * (r + (|x - a| - r) * k)`,
## with its own `k` per side so that the wing tip meets the turret's side at the mantlet's height and depth (the turret mesh sliced at the wings, which
## also works for a hollow turret), `k` at least [constant MANTLET_K_MIN]. The barrel, its length and the muzzle are untouched; only the wing vertices
## move (their normals are kept as they were). The gun gets a new mesh (the shared one is never edited; the surface materials are kept).
## Returns `{k: smallest factor used (1 = untouched), k_pos, k_neg, floored: bool, overhang: metres before, state: "off" | "fits" | "no_mantlet" |
## "no_slice" | "rotated" | "narrowed"}`.
static func fit_mantlet(turret: MeshInstance3D, gun: MeshInstance3D) -> Dictionary:
	var rec := {"k": 1.0, "k_pos": 1.0, "k_neg": 1.0, "floored": false, "state": "off", "overhang": 0.0}
	if not enabled or gun.mesh == null or turret.mesh == null:
		return rec
	var m := mantlet_measure(turret, gun)
	rec["state"] = str(m["state"])
	if rec["state"] != "measured":
		return rec
	var over_pos: float = m["wing_pos"] - m["avail_pos"]
	var over_neg: float = m["wing_neg"] - m["avail_neg"]
	rec["overhang"] = maxf(over_pos, over_neg)
	rec["state"] = "fits"
	if over_pos <= MANTLET_TOLERANCE_M and over_neg <= MANTLET_TOLERANCE_M:
		return rec
	var r: float = m["radius"]
	var k_pos := _k_for(m["wing_pos"], m["avail_pos"], r, over_pos > MANTLET_TOLERANCE_M)
	var k_neg := _k_for(m["wing_neg"], m["avail_neg"], r, over_neg > MANTLET_TOLERANCE_M)
	rec["k_pos"] = k_pos
	rec["k_neg"] = k_neg
	rec["k"] = minf(k_pos, k_neg)
	rec["floored"] = (over_pos > MANTLET_TOLERANCE_M and k_pos <= MANTLET_K_MIN + K_FLOOR_EPSILON) \
		or (over_neg > MANTLET_TOLERANCE_M and k_neg <= MANTLET_K_MIN + K_FLOOR_EPSILON)
	rec["state"] = "narrowed"
	gun.mesh = _narrowed_mesh(gun.mesh, m["axis"], r, k_pos, k_neg, m["z_zone"])
	return rec


static func _k_for(wing: float, avail: float, r: float, needed: bool) -> float:
	if not needed:
		return 1.0
	if avail <= r or wing <= r + K_FLOOR_EPSILON:
		return MANTLET_K_MIN
	return clampf((avail - r) / (wing - r), MANTLET_K_MIN, 1.0)


## What [method fit_mantlet] measures, without changing anything: `{state: "measured" | "no_mantlet" | "no_slice" | "rotated", axis (barrel axis x in the
## gun's own frame), radius (barrel radius), wing_pos / wing_neg (how far the mantlet wings reach from the axis to each side), avail_pos / avail_neg (how
## far the turret's side is from the axis at the wings' height and depth, same sides; the turret is cut in the gun's frame, so all of these are in the
## gun's own units), z_zone (the gun-frame z behind which a vertex can be mantlet)}`. The overhang of a side is `wing - avail`.
static func mantlet_measure(turret: MeshInstance3D, gun: MeshInstance3D) -> Dictionary:
	var out := {"state": "no_mantlet", "axis": 0.0, "radius": 0.0, "wing_pos": 0.0, "wing_neg": 0.0, "avail_pos": INF, "avail_neg": INF, "z_zone": 0.0}
	if gun.mesh == null or turret.mesh == null:
		return out
	var frame := gun.get_parent()
	var m := _gun_metrics(gun.mesh)
	var wing_verts: PackedVector3Array = m["wing_verts"]
	if wing_verts.is_empty():
		return out
	if not _mount_usable(gun.transform):
		out["state"] = "rotated"
		return out
	var axis: float = m["axis"]
	out["axis"] = axis
	out["radius"] = m["radius"]
	out["z_zone"] = m["z_zone"]
	var wing_pos := 0.0
	var wing_neg := 0.0
	var ys: Array[float] = []
	for p in wing_verts:
		wing_pos = maxf(wing_pos, p.x - axis)
		wing_neg = maxf(wing_neg, axis - p.x)
		ys.append(p.y)
	out["wing_pos"] = wing_pos
	out["wing_neg"] = wing_neg
	ys.sort()
	var wing_rear := _span(wing_verts, Vector3.BACK).y
	# the turret in the gun's own frame: the gun's x is the mantlet's width whatever the mount does
	var to_gun := gun.transform.affine_inverse()
	var tfaces := to_gun * faces_in(turret, frame)
	var tb := _bounds(to_gun * verts_in(turret, frame))
	var y_lo := maxf(ys[int(ys.size() * _WING_Y_LOW_Q)], (tb[0] as Vector3).y)
	var y_hi := minf(ys[int(ys.size() * _WING_Y_HIGH_Q)], (tb[1] as Vector3).y)
	if y_lo >= y_hi:
		out["state"] = "no_slice"
		return out
	# the turret's face at that height: its front-most point there, and the width a little behind it (the shoulders the mantlet rests on)
	var z_face := INF
	var y_mid := (y_lo + y_hi) * 0.5
	for i in range(tfaces.size() / 3):
		for e in 3:
			var p := tfaces[i * 3 + e]
			var q := tfaces[i * 3 + (e + 1) % 3]
			if (p.y - y_mid) * (q.y - y_mid) > 0.0 or p.y == q.y:
				continue
			z_face = minf(z_face, lerpf(p.z, q.z, (y_mid - p.y) / (q.y - p.y)))
	if is_inf(z_face):
		out["state"] = "no_slice"
		return out
	var z0 := clampf(wing_rear, z_face + _FACE_MIN_M, z_face + _FACE_MAX_M)
	for dz in _SLICE_STEPS_M:
		var ext := _slice_x(tfaces, z0 + dz, y_lo, y_hi)
		if ext.x > axis or ext.y < axis:   # empty, or a cut that does not even hold the gun's axis (a gun port)
			continue
		out["avail_pos"] = ext.y - axis
		out["avail_neg"] = axis - ext.x
		out["state"] = "measured"
		return out
	out["state"] = "no_slice"
	return out


## The x extent (x = min, y = max; min > max when empty) of the cut of [param faces] with the plane z = [param z], for the part of the cut with y in
## [[param y_lo], [param y_hi]] (each triangle's cut segment is clipped to that band).
static func _slice_x(faces: PackedVector3Array, z: float, y_lo: float, y_hi: float) -> Vector2:
	var lo := INF
	var hi := -INF
	for i in range(faces.size() / 3):
		var pts: Array[Vector3] = []
		for e in 3:
			var p := faces[i * 3 + e]
			var q := faces[i * 3 + (e + 1) % 3]
			if (p.z - z) * (q.z - z) > 0.0 or p.z == q.z:
				continue
			pts.append(p.lerp(q, (z - p.z) / (q.z - p.z)))
		if pts.size() < 2:
			continue
		var a := pts[0]
		var b := pts[1]
		var t0 := 0.0
		var t1 := 1.0
		if a.y == b.y:
			if a.y < y_lo or a.y > y_hi:
				continue
		else:
			var ta := (y_lo - a.y) / (b.y - a.y)
			var tb := (y_hi - a.y) / (b.y - a.y)
			t0 = maxf(0.0, minf(ta, tb))
			t1 = minf(1.0, maxf(ta, tb))
			if t0 > t1:
				continue
		var x0 := lerpf(a.x, b.x, t0)
		var x1 := lerpf(a.x, b.x, t1)
		lo = minf(lo, minf(x0, x1))
		hi = maxf(hi, maxf(x0, x1))
	return Vector2(lo, hi)


## [param p] with its mantlet wing pulled in: a point of the rear zone farther than [param r] from the axis gets `axis + sign * (r + (|dx| - r) * k)`.
static func _warp(p: Vector3, axis: float, r: float, k_pos: float, k_neg: float, z_zone: float) -> Vector3:
	var dx := p.x - axis
	if p.z >= z_zone and absf(dx) > r:
		p.x = axis + signf(dx) * (r + (absf(dx) - r) * (k_pos if dx > 0.0 else k_neg))
	return p


## A copy of [param src] with the mantlet wings pulled in (see [method fit_mantlet]); surface materials and names kept, normals and tangents as they
## were (only the wing vertices move). The copy carries its source's metrics mapped the same way, and is remembered per (source, parameters).
static func _narrowed_mesh(src: Mesh, axis: float, r: float, k_pos: float, k_neg: float, z_zone: float) -> ArrayMesh:
	var src_key := _mesh_key(src)
	var key := "%s|%.5f|%.5f|%.5f|%.5f|%.5f" % [src_key, axis, r, k_pos, k_neg, z_zone]
	if src_key != "" and _narrowed_cache.has(key):
		return _narrowed_cache[key]
	var out := ArrayMesh.new()
	out.resource_name = src.resource_name
	for s in src.get_surface_count():
		var arrays := src.surface_get_arrays(s)
		var vs := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		for i in vs.size():
			vs[i] = _warp(vs[i], axis, r, k_pos, k_neg, z_zone)
		arrays[Mesh.ARRAY_VERTEX] = vs
		out.add_surface_from_arrays(src.surface_get_primitive_type(s), arrays)
		out.surface_set_material(s, src.surface_get_material(s))
		out.surface_set_name(s, src.surface_get_name(s))
	var m := _gun_metrics(src)
	var warped := m.duplicate()
	for k: String in ["wing_verts", "wing_faces", "wing_seat_verts", "zone_verts", "zone_faces"]:
		var pts := (m[k] as PackedVector3Array).duplicate()
		for i in pts.size():
			pts[i] = _warp(pts[i], axis, r, k_pos, k_neg, z_zone)
		warped[k] = pts
	out.set_meta("garage_fit_metrics", warped)
	if src_key != "":
		if _narrowed_cache.size() >= _NARROWED_MAX:
			_narrowed_cache.erase(_narrowed_cache.keys()[0])
		_narrowed_cache[key] = out
	return out


# --- the whole tank ---------------------------------------------------------------------------------------------------

## Seats a tank: [param upper] (turret or casemate wedge / superstructure) on [param hull], narrows the mantlet of [param gun], seats the gun on
## [param upper]. A gun that is a sibling of [param upper] (the wedge) follows it when it is lowered. Returns the record the builders store as the root
## meta `garage_fit`: `{enabled, drop (m), slide (m), mantlet_k (1 = untouched), mantlet_floored, fallbacks: [names], capped: [names], burial (m: how far behind the turret's front the gun's rear end is, 0 when it is not sunk in)}`; the fallbacks name
## what the fit could not do (`mantlet_no_slice`, `mantlet_rotated`, `gun_no_hit`, `turret_no_hit`, `gun_buried`, ...).
## The result is remembered per (hull, upper, gun mesh, mounts, wedge size), so building the same combination again costs next to nothing.
static func fit_tank(hull: MeshInstance3D, upper: MeshInstance3D, gun: MeshInstance3D) -> Dictionary:
	var rec := {"enabled": enabled, "drop": 0.0, "slide": 0.0, "mantlet_k": 1.0, "mantlet_floored": false, "fallbacks": [], "capped": [], "burial": 0.0}
	if not enabled:
		return rec
	var key := _memo_key(hull, upper, gun)
	if key != "" and _memo.has(key):
		var hit: Dictionary = _memo[key]
		upper.transform.origin += hit["upper_delta"]
		gun.transform.origin += hit["gun_delta"]
		if hit["gun_mesh"] != null:
			gun.mesh = hit["gun_mesh"]
		return (hit["rec"] as Dictionary).duplicate(true)
	var upper0 := upper.transform.origin
	var gun0 := gun.transform.origin
	var mesh0 := gun.mesh
	var t := seat_turret(hull, upper)
	rec["drop"] = t["moved"]
	_note(rec, "turret", t)
	if gun.get_parent() == upper.get_parent():
		gun.transform.origin += upper.transform.origin - upper0
	var m := fit_mantlet(upper, gun)
	rec["mantlet_k"] = m["k"]
	rec["mantlet_floored"] = m["floored"]
	if m["state"] == "no_slice":
		(rec["fallbacks"] as Array).append("mantlet_no_slice")
	elif m["state"] == "rotated":
		(rec["fallbacks"] as Array).append("mantlet_rotated")
	var g := seat_gun(upper, gun)
	rec["slide"] = g["moved"]
	_note(rec, "gun", g)
	if str(g["state"]) == "inside":
		rec["burial"] = g["depth"]
		if float(g["depth"]) > MAX_BURIAL_M:
			(rec["fallbacks"] as Array).append("gun_buried")
	if key != "":
		if _memo.size() >= _MEMO_MAX:
			_memo.erase(_memo.keys()[0])
		_memo[key] = {"rec": rec.duplicate(true), "upper_delta": upper.transform.origin - upper0, "gun_delta": gun.transform.origin - gun0,
			"gun_mesh": gun.mesh if gun.mesh != mesh0 else null}
	return rec


## The key of a whole-tank fit, "" when a mesh cannot be told from another across builds (see [method _mesh_key]).
static func _memo_key(hull: MeshInstance3D, upper: MeshInstance3D, gun: MeshInstance3D) -> String:
	if hull.mesh == null or upper.mesh == null or gun.mesh == null:
		return ""
	var keys := [_mesh_key(hull.mesh), _mesh_key(upper.mesh), _mesh_key(gun.mesh)]
	if "" in keys:
		return ""
	return "%s|%s|%s|%s|%s" % ["|".join(keys), hull.transform, upper.transform, gun.transform, gun.get_parent() == upper]


static func _note(rec: Dictionary, what: String, r: Dictionary) -> void:
	match str(r["state"]):
		"capped":
			(rec["capped"] as Array).append(what)
		"fallback_box", "no_hit":
			(rec["fallbacks"] as Array).append("%s_%s" % [what, r["state"]])

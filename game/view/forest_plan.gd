class_name ForestPlan
extends RefCounted
## Where the trees of the `forest` obstacles stand (ADR 0062, design/specs/art_style.md "Forest blocks"). A forest block is a few convex `high` polygons
## that share edges (`forest_w_12_a`, ...); each part is drawn as dense woods: a **wall row** of trees along every edge that borders open ground, and a
## jittered lattice inside. Pure and deterministic: every number comes from hashes of the lattice cell and the map id ([method CliffMesh.mix01]), never
## from a runtime random generator, so the same map and data give the same trees on every machine.
##
## The lattice is **global** (cell = `spacing_m` in world x / z, the same for every part of the map), so two parts that share an edge are one wood: a
## point belongs to whichever part contains it and no tree stands twice. An edge that another forest part lies against (open edge, see [method _open])
## gets no wall row and no band: the wood runs on through it. Trees stand at least about `edge_inset_m` inside the polygon (the wall row, +- 0.25 m) or `edge_band_m`
## (the lattice, so the wall row reads as a wall), and at least `min_gap_m` apart.
##
## Config = `world.json` `map.kit.looks.forest`: `spacing_m`, `jitter_m`, `edge_spacing_m`, `edge_inset_m`, `edge_band_m`, `min_gap_m`, `scale_min`,
## `scale_max` (plus `props` for the kit and `rule` "forest").

## One tree: [member pos] on the ground, [member yaw] (rad), [member size] 0..1 (scale = lerp(scale_min, scale_max, size)), [member pick] 0..1 (which
## prop of the list), [member wall] true for a tree of the wall row, [member source] the obstacle id.
class Spot:
	extends RefCounted
	var pos: Vector2 = Vector2.ZERO
	var yaw: float = 0.0
	var size: float = 0.0
	var pick: float = 0.0
	var wall: bool = false
	var source: String = ""

## The wall row stands `edge_inset_m` +- half of this (m) inside the edge.
const WALL_DEPTH_VAR_M: float = 0.5
## How far outside an edge a probe point is taken to decide whether another forest part lies against it (m).
const PROBE_M: float = 0.6


## The trees of every `forest` obstacle of [param obstacles] (file order, each part's wall row first, then its lattice). [param map_id] seeds the hashes.
static func plan(map_id: String, obstacles: Array[ObstacleDef], cfg: Dictionary) -> Array[Spot]:
	var parts: Array[ObstacleDef] = []
	for ob in obstacles:
		if ob.look == "forest":
			parts.append(ob)
	var out: Array[Spot] = []
	var taken: Dictionary = {}
	for i in parts.size():
		out.append_array(plan_part(map_id, parts, i, cfg, taken))
	return out


## The trees of part [param index] of [param parts] (all the forest obstacles of the map: its neighbours are looked up there). [param taken] = the
## trees placed so far in 2 m cells ("x|z" -> Array[Vector2]; shared by the parts of a map so the gap holds across a shared edge).
static func plan_part(map_id: String, parts: Array[ObstacleDef], index: int, cfg: Dictionary, taken: Dictionary = {}) -> Array[Spot]:
	var ob := parts[index]
	var poly := ob.poly
	var near := _neighbours(parts, index)
	var out: Array[Spot] = []
	var gap := float(cfg["min_gap_m"])
	# 1. the wall row: along every edge, the stretches that border open ground
	var step := float(cfg["edge_spacing_m"])
	var jitter := float(cfg["jitter_m"])
	var n := poly.points.size()
	for e in n:
		var a := poly.points[e]
		var b := poly.points[(e + 1) % n]
		var len := a.distance_to(b)
		var dir := (b - a) / maxf(len, 0.0001)
		var inward := -poly.normals[e]
		var count := maxi(int(round(len / step)), 1)
		for k in count:
			var key := "%s_%s_w%d_%d" % [map_id, ob.id, e, k]
			var along := (float(k) + 0.5 + (CliffMesh.mix01(key + "a") - 0.5) * 0.6) * len / float(count)
			var depth := wall_depth(cfg, CliffMesh.mix01(key + "p"), CliffMesh.mix01(key + "s")) + (CliffMesh.mix01(key + "d") - 0.5) * WALL_DEPTH_VAR_M
			var p := a + dir * along + inward * depth
			if _open(near, a + dir * along - inward * PROBE_M):
				continue   # another part lies against this stretch of the edge
			if _depth_ok(poly, near, p, depth - 0.5 * WALL_DEPTH_VAR_M - 0.05) and _free(taken, p, gap):
				_add(out, taken, p, key, ob.id, true)
	# 2. the lattice
	var spacing := float(cfg["spacing_m"])
	var band := float(cfg["edge_band_m"])
	var x0 := int(floor(poly.min_pt.x / spacing))
	var x1 := int(ceil(poly.max_pt.x / spacing))
	var z0 := int(floor(poly.min_pt.y / spacing))
	var z1 := int(ceil(poly.max_pt.y / spacing))
	for cx in range(x0, x1 + 1):
		for cz in range(z0, z1 + 1):
			var key := "%s_f%d_%d" % [map_id, cx, cz]
			var p := Vector2((float(cx) + 0.5 + (CliffMesh.mix01(key + "x") - 0.5) * 2.0 * jitter / spacing) * spacing,
				(float(cz) + 0.5 + (CliffMesh.mix01(key + "z") - 0.5) * 2.0 * jitter / spacing) * spacing)
			if not _contains(poly, p) or not _depth_ok(poly, near, p, band) or not _free(taken, p, gap):
				continue
			_add(out, taken, p, key, ob.id, false)
	if out.is_empty():   # a small part (a triangle of a few m2 between blocks): one tree at its centre, so it is never bare
		_add(out, taken, poly.centroid, "%s_%s_c" % [map_id, ob.id], ob.id, false)
	return out


## How far inside the edge a wall tree of species draw [param pick] and size draw [param size] stands (m): its canopy half-width (`canopy_reach_m.<prop>` x the
## tree's scale x `edge_reach_frac`) so the canopy ends at the polygon edge and the trunk stands inside it, where the hit box is. Without `canopy_reach_m`
## (older data) `edge_inset_m`.
static func wall_depth(cfg: Dictionary, pick: float, size: float) -> float:
	var reach: Variant = cfg.get("canopy_reach_m")
	if not (reach is Dictionary):
		return float(cfg["edge_inset_m"])
	var list: Array = cfg["props"]
	var id := String(list[int(pick * float(list.size())) % list.size()])
	var k := lerpf(float(cfg["scale_min"]), float(cfg["scale_max"]), size)
	return float((reach as Dictionary).get(id, cfg["edge_inset_m"])) * k * float(cfg.get("edge_reach_frac", 1.0))


## The scale of [param t] by [param cfg] `scale_min` / `scale_max`.
static func scale_of(t: Spot, cfg: Dictionary) -> float:
	return lerpf(float(cfg["scale_min"]), float(cfg["scale_max"]), t.size)


static func _add(out: Array[Spot], taken: Dictionary, p: Vector2, key: String, source: String, wall: bool) -> void:
	var t := Spot.new()
	t.pos = p
	t.yaw = CliffMesh.mix01(key + "y") * TAU
	t.size = CliffMesh.mix01(key + "s")
	t.pick = CliffMesh.mix01(key + "p")
	t.wall = wall
	t.source = source
	out.append(t)
	var cell := _cell(p)
	if not taken.has(cell):
		taken[cell] = []
	(taken[cell] as Array).append(p)


static func _cell(p: Vector2) -> String:
	return "%d|%d" % [int(floor(p.x / 2.0)), int(floor(p.y / 2.0))]


## True when no tree of [param taken] stands within [param gap] m of [param p] (the cells are 2 m, so the gap may be up to 2 m).
static func _free(taken: Dictionary, p: Vector2, gap: float) -> bool:
	var cx := int(floor(p.x / 2.0))
	var cz := int(floor(p.y / 2.0))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var list: Variant = taken.get("%d|%d" % [cx + dx, cz + dz])
			if list == null:
				continue
			for q: Vector2 in list:
				if q.distance_to(p) < gap:
					return false
	return true


static func _contains(poly: ConvexPoly, p: Vector2) -> bool:
	for e in poly.points.size():
		if (p - poly.points[e]).dot(poly.normals[e]) > 0.0:
			return false
	return true


## True when [param p] is at least [param need] m inside every edge of [param poly] that borders open ground at that place (an edge another forest
## part lies against does not count: the wood runs on through it).
static func _depth_ok(poly: ConvexPoly, near: Array[ObstacleDef], p: Vector2, need: float) -> bool:
	for e in poly.points.size():
		var d := -(p - poly.points[e]).dot(poly.normals[e])
		if d < need and not _open(near, p + poly.normals[e] * (d + PROBE_M)):
			return false
	return true


## True when [param q] lies inside one of the neighbouring forest parts.
static func _open(near: Array[ObstacleDef], q: Vector2) -> bool:
	for o in near:
		if _contains(o.poly, q):
			return true
	return false


## The other forest parts whose box touches the box of part [param index] (grown by the probe distance).
static func _neighbours(parts: Array[ObstacleDef], index: int) -> Array[ObstacleDef]:
	var out: Array[ObstacleDef] = []
	var me := parts[index].poly
	var m := Vector2(PROBE_M + 0.5, PROBE_M + 0.5)
	for i in parts.size():
		if i == index:
			continue
		var o := parts[i].poly
		if o.min_pt.x > me.max_pt.x + m.x or o.max_pt.x < me.min_pt.x - m.x or o.min_pt.y > me.max_pt.y + m.y or o.max_pt.y < me.min_pt.y - m.y:
			continue
		out.append(parts[i])
	return out

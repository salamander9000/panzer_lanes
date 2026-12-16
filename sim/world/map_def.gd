class_name MapDef
extends RefCounted
## Typed map built once from a `data/maps/<id>.json` dictionary (degrees -> radians).

var id: String = ""
var bounds_min: Vector2 = Vector2.ZERO
var bounds_max: Vector2 = Vector2.ZERO
## Obstacles and cliffs (`terrain` obstacle / cliff), in file order: block tanks, and shells / sight by height.
var obstacles: Array[ObstacleDef] = []
## Forest outlines `{id: String, points: PackedVector2Array}` in file order (`tree_groups` of the map, ADR 0070): the bots' steering hint only, never a collider, sight or shell blocker.
## `backdrop_forests` of the file is view-only and not read here.
var tree_groups: Array[Dictionary] = []
## Water (`terrain` water), in file order: blocks tank movement only (never shells, sight or cover).
var water: Array[ObstacleDef] = []
## View-only ground decals (roads, fords, fields), in file order; never collide.
var ground: Array[ObstacleDef] = []
var lanes: Array[LaneDef] = []
var objectives: Array[ObjectiveDef] = []
## Scenario name -> Array of `{"team": int, "pos": Vector2, "heading": float (rad)}` in file order.
var starts: Dictionary = {}
## Seats per team the map is made for (`team_size`, default 5): the shop's caps table is chosen by it.
var team_size: int = 5
## Counter of the changes made to [member obstacles] by [method break_obstacle] (0 on a map nothing was broken on). The caches below and the bots' nav
## snapshots ([BotNav]) are made again when it changes; anything that keeps a copy of the obstacles reads it (destructible scenery,
## design/specs/destructible_scenery.md).
var version: int = 0
## One entry per break, `{removed: ObstacleDef, added: Array[ObstacleDef]}` in the order they happened (`break_log.size() == version`): what a cached copy of the
## obstacles ([BotNav]) replays to follow the map without rebuilding everything.
var break_log: Array[Dictionary] = []
## The crush trees broken so far, in the order they broke ([method break_tree]; `tree_break_log.size()` is the counter). A crush tree **stays in** [member obstacles]
## (indices and [member version] do not move) with [member ObstacleDef.broken] set; a view or cache that follows the trees replays this list from the last size it saw.
var tree_break_log: Array[ObstacleDef] = []
## Lazy caches of [method obstacle_bounds], [method water_bounds] and [method high_polys] (valid while [member version] and the list size are the
## ones they were made at: a break bumps the version, the cached size catches a test that adds an obstacle).
var _obstacle_bounds: PackedFloat64Array = PackedFloat64Array()
var _obstacle_bounds_n: int = -1
var _obstacle_bounds_v: int = -1
var _water_bounds: PackedFloat64Array = PackedFloat64Array()
var _water_bounds_n: int = -1
var _high_polys: Array[ConvexPoly] = []
var _high_polys_n: int = -1
var _high_polys_v: int = -1
var _high_obstacles: Array[ObstacleDef] = []
var _high_bounds: PackedFloat64Array = PackedFloat64Array()
var _high_obstacles_n: int = -1
var _high_obstacles_v: int = -1
var _high_trees: int = 0
## How many times a cache of **all** the obstacles was built (bounds, high lists, spatial index, id map): a tree break must not raise it (tests read it).
var cache_builds: int = 0
var _index: ObstacleIndex = null
var _index_n: int = -1
var _index_v: int = -1
var _id_map: Dictionary = {}
var _id_map_n: int = -1
var _id_map_v: int = -1
var _repair_objectives: Array[ObjectiveDef] = []
var _repair_objectives_n: int = -1


## [param rules] gives the default heights of obstacles without `height_m`.
static func from_dict(map_id: String, d: Dictionary, rules: SimRules) -> MapDef:
	var m := MapDef.new()
	m.id = map_id
	var lo: Array = d["bounds"]["min"]
	var hi: Array = d["bounds"]["max"]
	m.bounds_min = Vector2(float(lo[0]), float(lo[1]))
	m.bounds_max = Vector2(float(hi[0]), float(hi[1]))
	m.team_size = int(d.get("team_size", 5))
	for o: Dictionary in d["obstacles"]:
		var ob := _shape_from(o)
		ob.terrain = StringName(o.get("terrain", "obstacle"))
		ob.look = str(o.get("look", ""))
		if ob.terrain == &"water":
			ob.high = false
			ob.height_m = 0.0
			m.water.append(ob)
			continue
		ob.high = o["height"] == "high"
		ob.height_m = float(o["height_m"]) if o.has("height_m") \
				else (rules.obstacle_height_high_m if ob.high else rules.obstacle_height_low_m)
		if o.has("breakable"):
			MapDef._read_breakable(ob, o["breakable"])
		m.obstacles.append(ob)
	for tg: Dictionary in d.get("tree_groups", []):
		var outline := PackedVector2Array()
		for p: Array in tg["points"]:
			outline.append(Vector2(float(p[0]), float(p[1])))
		m.tree_groups.append({"id": str(tg["id"]), "points": outline})
	for g: Dictionary in d.get("ground", []):
		var gd := _shape_from(g)
		gd.terrain = &"ground"
		gd.look = str(g["look"])
		m.ground.append(gd)
	for l: Dictionary in d.get("lanes", []):
		var lane := LaneDef.new()
		lane.id = l["id"]
		lane.name = l["name"]
		lane.width_m = float(l["width_m"])
		for p: Array in l["points"]:
			lane.points.append(Vector2(float(p[0]), float(p[1])))
		m.lanes.append(lane)
	for e: Dictionary in d.get("objectives", []):
		var obj := ObjectiveDef.new()
		obj.id = e["id"]
		obj.kind = StringName(e["kind"])
		obj.team = -1 if e["team"] == null else int(e["team"])
		var pos: Array = e["pos"]
		obj.pos = Vector2(float(pos[0]), float(pos[1]))
		obj.radius_m = float(e["radius_m"])
		obj.label = e["label"]
		obj.heal_frac_s = float(e.get("heal_frac_s", 0.0))
		for g: Variant in e.get("gates", []):
			obj.gates.append(str(g))
		m.objectives.append(obj)
	var names: Array = (d["starts"] as Dictionary).keys()
	names.sort()
	for scenario: String in names:
		var seats: Array = []
		for s: Dictionary in d["starts"][scenario]:
			var pos: Array = s["pos"]
			seats.append({
				"team": int(s["team"]),
				"pos": Vector2(float(pos[0]), float(pos[1])),
				"heading": deg_to_rad(float(s["heading_deg"])),
			})
		m.starts[scenario] = seats
	return m


## Axis-aligned bounds of [member obstacles] as a flat array `[min_x, min_z, max_x, max_z]` per obstacle (collision's cheap reject; cached).
func obstacle_bounds() -> PackedFloat64Array:
	if _obstacle_bounds_n != obstacles.size() or _obstacle_bounds_v != version:
		cache_builds += 1
		_obstacle_bounds = MapDef._bounds_of(obstacles)
		_obstacle_bounds_n = obstacles.size()
		_obstacle_bounds_v = version
	return _obstacle_bounds


## The same for [member water].
func water_bounds() -> PackedFloat64Array:
	if _water_bounds_n != water.size():
		_water_bounds = MapDef._bounds_of(water)
		_water_bounds_n = water.size()
	return _water_bounds


## The polygons of the `high` obstacles in map order (what blocks sight; cached, read-only for callers).
func high_polys() -> Array[ConvexPoly]:
	_sync_high()
	if _high_polys_n != obstacles.size() or _high_polys_v != version:
		cache_builds += 1
		var out: Array[ConvexPoly] = []
		for ob in _high_obstacles:
			out.append(ob.sight())
		_high_polys = out
		_high_polys_n = obstacles.size()
		_high_polys_v = version
	return _high_polys


## The `high` obstacles in map order (what stops shells and sight; cached, read-only for callers) and their boxes, laid out like
## [method obstacle_bounds].
func high_obstacles() -> Array[ObstacleDef]:
	_sync_high()
	return _high_obstacles


func high_bounds() -> PackedFloat64Array:
	_sync_high()
	return _high_bounds


func _sync_high() -> void:
	if _high_obstacles_n == obstacles.size() and _high_obstacles_v == version and _high_trees == tree_break_log.size():
		return
	cache_builds += 1
	var list: Array[ObstacleDef] = []
	for ob in obstacles:
		if ob.high and not ob.broken:
			list.append(ob)
	_high_obstacles = list
	_high_bounds = MapDef._bounds_of(list, true)
	_high_obstacles_n = obstacles.size()
	_high_obstacles_v = version
	_high_trees = tree_break_log.size()
	_high_polys_n = -1   # (the polygon list is made from this one)


## Breaks the destructible obstacle [param ob] (design/specs/destructible_scenery.md): a wall or fence (or a tree without a crush class) leaves [member obstacles]; a house is
## replaced, at its place in the list, by its [member ObstacleDef.remnants] (never breakable again). Bumps [member version] (the obstacle caches and the bots' nav snapshots follow;
## the spatial index is updated in place, not rebuilt). Returns the obstacles that now stand where it was (the remnants, empty for a tree or wall); an obstacle that is not in the list
## is left alone (empty, no version change). A **crush tree** goes through [method break_tree] instead. Only [Scenery] calls it, on the match's own map.
func break_obstacle(ob: ObstacleDef) -> Array[ObstacleDef]:
	var at := obstacles.find(ob)
	var out: Array[ObstacleDef] = []
	if at < 0:
		return out
	var synced := _index != null and _index_n == obstacles.size() and _index_v == version
	var ids_synced := _id_map_n == obstacles.size() and _id_map_v == version
	obstacles.remove_at(at)
	for r in ob.remnants:
		obstacles.insert(at + out.size(), r)
		out.append(r)
	version += 1
	break_log.append({"removed": ob, "added": out})
	if ids_synced:   # the id map follows in place (no walk over every obstacle for a wall or a house)
		_id_map.erase(ob.id)
		for r in out:
			_id_map[r.id] = r
		_id_map_n = obstacles.size()
		_id_map_v = version
	if synced:   # the index follows in place: the remnants take the keys right after their house's
		var key := _index.order_of(ob)
		_index.remove(ob)
		for i in out.size():
			_index.add(out[i], key + 1 + i)
		_index_n = obstacles.size()
		_index_v = version
	return out


## Breaks the crush tree [param tree]: it stays in [member obstacles] with [member ObstacleDef.broken] set, leaves the spatial index (collision, sight and shells no longer see
## it) and is appended to [member tree_break_log]. **[member version] and every list cache stay as they are** (O(local) per tree). A tree already broken is left alone.
func break_tree(tree: ObstacleDef) -> void:
	if tree.broken:
		return
	var high_synced := _high_obstacles_n == obstacles.size() and _high_obstacles_v == version and _high_trees == tree_break_log.size()
	var polys_synced := high_synced and _high_polys_n == obstacles.size() and _high_polys_v == version
	tree.broken = true
	tree_break_log.append(tree)
	_id_map.erase(tree.id)   # (the id map is made again by size / version: a stale entry for a broken tree is dropped here)
	if _index != null:
		_index.remove(tree)
	if high_synced:   # the lists of the high obstacles follow in place (a native find and a few memmoves, no walk over the obstacles)
		var at := _high_obstacles.find(tree)
		if at >= 0:
			_high_obstacles.remove_at(at)
			for _k in 4:
				_high_bounds.remove_at(at * 4)
			if polys_synced:
				_high_polys.remove_at(at)
		_high_trees = tree_break_log.size()


## The spatial index of the obstacles ([ObstacleIndex]; built on first use from the standing ones in list order, kept in step with every break). Read-only for callers.
func obstacle_index() -> ObstacleIndex:
	if _index == null or _index_n != obstacles.size() or _index_v != version:
		cache_builds += 1
		var idx := ObstacleIndex.new()
		for i in obstacles.size():
			if not obstacles[i].broken:
				idx.add(obstacles[i], i * ObstacleIndex.ORDER_STRIDE)
		_index = idx
		_index_n = obstacles.size()
		_index_v = version
	return _index


## The standing obstacles whose collision box (the trunk box of a tree) overlaps the box `lo .. hi`, in map order ([method ObstacleIndex.near]).
func obstacles_near(lo: Vector2, hi: Vector2) -> Array[ObstacleDef]:
	return obstacle_index().near(lo.x, lo.y, hi.x, hi.y)


## The standing `high` obstacles whose sight box (the canopy square of a tree) overlaps the box `lo .. hi`, in map order: what can stop a shell or a sight line there.
func sight_blockers_near(lo: Vector2, hi: Vector2) -> Array[ObstacleDef]:
	return obstacle_index().sight_near(lo.x, lo.y, hi.x, hi.y)


## The sight polygons of [method sight_blockers_near].
func sight_polys_near(lo: Vector2, hi: Vector2) -> Array[ConvexPoly]:
	return obstacle_index().sight_polys_near(lo.x, lo.y, hi.x, hi.y)


## The sight polygons that can matter for the segment `a -> b` (the standing `high` obstacles whose sight box meets the segment's box), in map order.
func sight_polys_along(a: Vector2, b: Vector2) -> Array[ConvexPoly]:
	return obstacle_index().sight_polys_near(minf(a.x, b.x), minf(a.y, b.y), maxf(a.x, b.x), maxf(a.y, b.y))


## The obstacle with [param obstacle_id] (null when there is none, or it was broken away; cached by id).
func obstacle_by_id(obstacle_id: String) -> ObstacleDef:
	if _id_map_n != obstacles.size() or _id_map_v != version:
		cache_builds += 1
		_id_map = {}
		for ob in obstacles:
			if not ob.broken:
				_id_map[ob.id] = ob
		_id_map_n = obstacles.size()
		_id_map_v = version
	return _id_map.get(obstacle_id)


## The neutral `repair` objectives (repair yards, `team` -1) in file order (cached, read-only for callers). A team-owned `repair`
## objective is that team's heal point (ADR 0055, [method Depots.fountain_centre]) and is not a yard.
func repair_objectives() -> Array[ObjectiveDef]:
	if _repair_objectives_n != objectives.size():
		_repair_objectives = []
		for obj in objectives_of_kind(&"repair"):
			if obj.team < 0:
				_repair_objectives.append(obj)
		_repair_objectives_n = objectives.size()
	return _repair_objectives


static func _bounds_of(list: Array[ObstacleDef], sight: bool = false) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for ob in list:
		var p := ob.sight() if sight else ob.poly
		out.append(p.min_pt.x)
		out.append(p.min_pt.y)
		out.append(p.max_pt.x)
		out.append(p.max_pt.y)
	return out


## Scenario names, sorted.
func start_names() -> PackedStringArray:
	var out := PackedStringArray()
	for k: String in starts:
		out.append(k)
	out.sort()
	return out


## The objectives of [param kind] (`hq`, `repair`, ...), in file order.
func objectives_of_kind(kind: StringName) -> Array[ObjectiveDef]:
	var out: Array[ObjectiveDef] = []
	for o in objectives:
		if o.kind == kind:
			out.append(o)
	return out


## The `breakable` object of a map obstacle ([param b], validated by DataDB): its kind and, for a house, the remnant boxes as ruin obstacles.
static func _read_breakable(ob: ObstacleDef, b: Dictionary) -> void:
	ob.breakable_kind = StringName(b["kind"])
	ob.crush_class = StringName(b.get("crush", ""))
	ob.hp_mult = float(b.get("hp_mult", 1.0))
	if ob.breakable_kind == &"tree":
		ob.tree_prop = str(b.get("prop", ""))
		ob.tree_scale = float(b.get("scale", 1.0))
		ob.tree_yaw_deg = float(b.get("yaw_deg", 0.0))
		ob.group = str(b.get("group", ""))
		ob.canopy_m = float(b.get("canopy_m", 0.0))
		if ob.canopy_m > 0.0:   # the trunk box is `poly` (hulls); sight and shells meet the axis-aligned canopy square on the same centre
			ob.sight_poly = Obb.make(ob.poly.centroid, 0.0, ob.canopy_m, ob.canopy_m).to_poly()
	var i := 0
	for r: Dictionary in b.get("remnant", []):
		var rem := _shape_from({"id": "%s_remnant_%d" % [ob.id, i], "kind": "box", "center": r["center"], "size": r["size"],
				"heading_deg": r.get("heading_deg", 0.0)})
		rem.terrain = &"obstacle"
		rem.look = "ruin"
		rem.high = true
		rem.height_m = float(r["height_m"])
		ob.remnants.append(rem)
		i += 1


## An [ObstacleDef] with id and polygon from a `box` / `poly` entry of the file (no height or terrain yet).
static func _shape_from(o: Dictionary) -> ObstacleDef:
	var ob := ObstacleDef.new()
	ob.id = o["id"]
	if o["kind"] == "box":
		var c: Array = o["center"]
		var size: Array = o["size"]
		var heading := deg_to_rad(float(o.get("heading_deg", 0.0)))
		# size = [w across (right axis), d along (forward axis)]
		ob.poly = Obb.make(Vector2(float(c[0]), float(c[1])), heading, float(size[1]), float(size[0])).to_poly()
	else:
		var pts := PackedVector2Array()
		for p: Array in o["points"]:
			pts.append(Vector2(float(p[0]), float(p[1])))
		ob.poly = ConvexPoly.from_points(pts)
	return ob

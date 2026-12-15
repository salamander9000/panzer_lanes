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
var _contact_trees: Array[ObstacleDef] = []
var _contact_trees_n: int = -1
var _contact_trees_v: int = -1
var _tree_grid: Dictionary = {}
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
	if _high_polys_n != obstacles.size() or _high_polys_v != version:
		var out: Array[ConvexPoly] = []
		for ob in obstacles:
			if ob.high:
				out.append(ob.poly)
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
	if _high_obstacles_n == obstacles.size() and _high_obstacles_v == version:
		return
	var list: Array[ObstacleDef] = []
	for ob in obstacles:
		if ob.high:
			list.append(ob)
	_high_obstacles = list
	_high_bounds = MapDef._bounds_of(list)
	_high_obstacles_n = obstacles.size()
	_high_obstacles_v = version


## Breaks the destructible obstacle [param ob] (design/specs/destructible_scenery.md): a tree or a wall leaves [member obstacles]; a house is replaced, at
## its place in the list, by its [member ObstacleDef.remnants] (never breakable again). Bumps [member version] (every obstacle cache and nav snapshot
## follows). Returns the obstacles that now stand where it was (the remnants, empty for a tree or wall); an obstacle that is not in the list is left alone
## (empty, no version change). Only [Scenery] calls it, on the match's own map.
func break_obstacle(ob: ObstacleDef) -> Array[ObstacleDef]:
	var at := obstacles.find(ob)
	var out: Array[ObstacleDef] = []
	if at < 0:
		return out
	obstacles.remove_at(at)
	for r in ob.remnants:
		obstacles.insert(at + out.size(), r)
		out.append(r)
	version += 1
	break_log.append({"removed": ob, "added": out})
	return out


## Side (m) of the cells of [method contact_tree_grid]: a spatial index size, not a game number (a few hull lengths).
const TREE_CELL_M: float = 8.0


## The standing obstacles that break on contact (`contact_break`, the lone trees), in map order (cached by size and [member version]; read-only for callers).
func contact_trees() -> Array[ObstacleDef]:
	_sync_trees()
	return _contact_trees


## The same trees in a grid of [constant TREE_CELL_M] cells: `cell key (see [method tree_cell_key]) -> Array[ObstacleDef]` (a tree is in every cell its box touches,
## in map order). A mover looks up the few cells under its own box instead of testing every tree. Cached like [method contact_trees]; read-only for callers.
func contact_tree_grid() -> Dictionary:
	_sync_trees()
	return _tree_grid


## Key of grid cell ([param cx], [param cy]) in [method contact_tree_grid].
static func tree_cell_key(cx: int, cy: int) -> int:
	return (cx + 4096) * 8192 + (cy + 4096)


func _sync_trees() -> void:
	if _contact_trees_n == obstacles.size() and _contact_trees_v == version:
		return
	var out: Array[ObstacleDef] = []
	var grid: Dictionary = {}
	for ob in obstacles:
		if not ob.contact_break:
			continue
		out.append(ob)
		var p := ob.poly
		for cx in range(floori(p.min_pt.x / TREE_CELL_M), floori(p.max_pt.x / TREE_CELL_M) + 1):
			for cy in range(floori(p.min_pt.y / TREE_CELL_M), floori(p.max_pt.y / TREE_CELL_M) + 1):
				var key := MapDef.tree_cell_key(cx, cy)
				if not grid.has(key):
					grid[key] = [] as Array[ObstacleDef]
				(grid[key] as Array[ObstacleDef]).append(ob)
	_contact_trees = out
	_tree_grid = grid
	_contact_trees_n = obstacles.size()
	_contact_trees_v = version


## The obstacle with [param obstacle_id] (null when there is none, or it was broken away).
func obstacle_by_id(obstacle_id: String) -> ObstacleDef:
	for ob in obstacles:
		if ob.id == obstacle_id:
			return ob
	return null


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


static func _bounds_of(list: Array[ObstacleDef]) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for ob in list:
		out.append(ob.poly.min_pt.x)
		out.append(ob.poly.min_pt.y)
		out.append(ob.poly.max_pt.x)
		out.append(ob.poly.max_pt.y)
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

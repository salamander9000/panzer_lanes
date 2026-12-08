class_name MapDef
extends RefCounted
## Typed map built once from a `data/maps/<id>.json` dictionary (degrees -> radians).

var id: String = ""
var bounds_min: Vector2 = Vector2.ZERO
var bounds_max: Vector2 = Vector2.ZERO
## Obstacles and cliffs (`terrain` obstacle / cliff), in file order: block tanks, and shells / sight by height.
var obstacles: Array[ObstacleDef] = []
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
## Lazy caches of [method obstacle_bounds], [method water_bounds] and [method high_polys] (the lists never change after the map is built; the cached
## size catches a test that adds one).
var _obstacle_bounds: PackedFloat64Array = PackedFloat64Array()
var _obstacle_bounds_n: int = -1
var _water_bounds: PackedFloat64Array = PackedFloat64Array()
var _water_bounds_n: int = -1
var _high_polys: Array[ConvexPoly] = []
var _high_polys_n: int = -1
var _high_obstacles: Array[ObstacleDef] = []
var _high_bounds: PackedFloat64Array = PackedFloat64Array()
var _high_obstacles_n: int = -1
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
		m.obstacles.append(ob)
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
	if _obstacle_bounds_n != obstacles.size():
		_obstacle_bounds = MapDef._bounds_of(obstacles)
		_obstacle_bounds_n = obstacles.size()
	return _obstacle_bounds


## The same for [member water].
func water_bounds() -> PackedFloat64Array:
	if _water_bounds_n != water.size():
		_water_bounds = MapDef._bounds_of(water)
		_water_bounds_n = water.size()
	return _water_bounds


## The polygons of the `high` obstacles in map order (what blocks sight; cached, read-only for callers).
func high_polys() -> Array[ConvexPoly]:
	if _high_polys_n != obstacles.size():
		var out: Array[ConvexPoly] = []
		for ob in obstacles:
			if ob.high:
				out.append(ob.poly)
		_high_polys = out
		_high_polys_n = obstacles.size()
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
	if _high_obstacles_n == obstacles.size():
		return
	var list: Array[ObstacleDef] = []
	for ob in obstacles:
		if ob.high:
			list.append(ob)
	_high_obstacles = list
	_high_bounds = MapDef._bounds_of(list)
	_high_obstacles_n = obstacles.size()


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

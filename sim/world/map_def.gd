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

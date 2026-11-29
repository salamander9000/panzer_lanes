class_name MapDef
extends RefCounted
## Typed map built once from a `data/maps/<id>.json` dictionary (degrees -> radians).

var id: String = ""
var bounds_min: Vector2 = Vector2.ZERO
var bounds_max: Vector2 = Vector2.ZERO
var obstacles: Array[ObstacleDef] = []
## Scenario name -> Array of `{"team": int, "pos": Vector2, "heading": float (rad)}` in file order.
var starts: Dictionary = {}


## [param rules] gives the default heights of obstacles without `height_m`.
static func from_dict(map_id: String, d: Dictionary, rules: SimRules) -> MapDef:
	var m := MapDef.new()
	m.id = map_id
	var lo: Array = d["bounds"]["min"]
	var hi: Array = d["bounds"]["max"]
	m.bounds_min = Vector2(float(lo[0]), float(lo[1]))
	m.bounds_max = Vector2(float(hi[0]), float(hi[1]))
	for o: Dictionary in d["obstacles"]:
		var ob := ObstacleDef.new()
		ob.id = o["id"]
		ob.high = o["height"] == "high"
		ob.height_m = float(o["height_m"]) if o.has("height_m") \
				else (rules.obstacle_height_high_m if ob.high else rules.obstacle_height_low_m)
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
		m.obstacles.append(ob)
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

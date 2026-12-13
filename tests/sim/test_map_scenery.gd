extends GutTest
## The destructible scenery data of lanes_03 (ADR 0064, design/specs/destructible_scenery.md "Map data"; generator: tools/maps/lanes_03.py +
## lanes_03_villages.py) read straight from data/maps/lanes_03.json: every lone tree is a breakable tree, forests stay solid, a breakable wall is one
## span of at least 6.2 m, a breakable house keeps its remnant inside the footprint and a straight drive strip of at least 6.2 m across it, and the two
## villages exist (4-7 buildings, entrances, ruins) and differ. The other maps carry no `breakable` key.

const PASS_GAP_M := 6.2
const EPS := 0.06

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	var errors := _db.load_dir("res://data")
	assert_eq(errors, PackedStringArray(), "res://data must validate")


func _obstacles() -> Array:
	return _db.map("lanes_03")["obstacles"]


func test_every_lone_tree_is_breakable_and_forest_blocks_are_solid() -> void:
	var trees := 0
	for o: Dictionary in _obstacles():
		var look := str(o.get("look", ""))
		if look == "tree":
			trees += 1
			assert_eq(str(o["kind"]), "box", "%s: a lone tree is a box" % o["id"])
			assert_true(o.has("breakable"), "%s: every lone tree is breakable" % o["id"])
			if o.has("breakable"):
				assert_eq(str((o["breakable"] as Dictionary)["kind"]), "tree", "%s: breakable kind tree" % o["id"])
		elif look == "forest":
			assert_false(o.has("breakable"), "%s: a forest block stays solid" % o["id"])
	assert_gt(trees, 50, "the map has lone trees")


func test_only_trees_walls_and_houses_are_breakable_with_the_right_look() -> void:
	for o: Dictionary in _obstacles():
		if not o.has("breakable"):
			continue
		var kind := str((o["breakable"] as Dictionary)["kind"])
		var look := str(o.get("look", ""))
		match kind:
			"tree":
				assert_eq(look, "tree", "%s: a breakable tree has look tree" % o["id"])
			"wall":
				assert_eq(look, "wall", "%s: a breakable wall has look wall" % o["id"])
			"house":
				assert_true(look == "house" or look == "barn", "%s: a breakable house is a house or barn" % o["id"])
			_:
				fail_test("%s: unknown breakable kind %s" % [o["id"], kind])
		assert_eq(str(o["kind"]), "box", "%s: a breakable obstacle is a box" % o["id"])


func test_breakable_walls_are_single_spans_of_at_least_6_2_m() -> void:
	var n := 0
	for o: Dictionary in _obstacles():
		if str(o.get("look", "")) == "wall":
			var size: Array = o["size"]
			var longest := maxf(float(size[0]), float(size[1]))
			if o.has("breakable"):
				n += 1
				assert_gte(longest, PASS_GAP_M, "%s: a broken span is a real opening (>= 6.2 m), got %.1f" % [o["id"], longest])
			else:
				assert_lt(longest, PASS_GAP_M, "%s: a wall of 6.2 m or more is breakable" % o["id"])
			if str(o["id"]).begins_with("vil_"):
				assert_gte(longest, 6.5 - 0.01, "%s: village wall span 6.5-8 m" % o["id"])
				assert_lte(longest, 8.0 + 0.01, "%s: village wall span 6.5-8 m" % o["id"])
	assert_gt(n, 10, "walls are breakable")


func test_breakable_houses_keep_the_remnant_inside_and_a_drive_strip_of_6_2_m() -> void:
	var n := 0
	for o: Dictionary in _obstacles():
		if not o.has("breakable") or str((o["breakable"] as Dictionary)["kind"]) != "house":
			continue
		n += 1
		var br: Dictionary = o["breakable"]
		var rem: Array = br["remnant"]
		assert_gte(rem.size(), 1, "%s: a remnant" % o["id"])
		var w := float(o["size"][0])
		var d := float(o["size"][1])
		var c := Vector2(float(o["center"][0]), float(o["center"][1]))
		var h := deg_to_rad(float(o.get("heading_deg", 0.0)))
		var right := Vector2(cos(h), sin(h))
		var fwd := Vector2(sin(h), -cos(h))
		var u_lo := INF
		var u_hi := -INF
		var v_lo := INF
		var v_hi := -INF
		for r: Dictionary in rem:
			assert_lte(float(r["height_m"]), float(o["height_m"]), "%s: the remnant is not higher than the house" % o["id"])
			var rc := Vector2(float(r["center"][0]), float(r["center"][1]))
			var rh := deg_to_rad(float(r.get("heading_deg", 0.0)))
			var rr := Vector2(cos(rh), sin(rh))
			var rf := Vector2(sin(rh), -cos(rh))
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					var p: Vector2 = rc + rr * float(sx) * float(r["size"][0]) / 2.0 + rf * float(sy) * float(r["size"][1]) / 2.0
					var local := Vector2((p - c).dot(right), (p - c).dot(fwd))
					assert_lte(absf(local.x), w / 2.0 + EPS, "%s: remnant inside the footprint (width axis)" % o["id"])
					assert_lte(absf(local.y), d / 2.0 + EPS, "%s: remnant inside the footprint (depth axis)" % o["id"])
					u_lo = minf(u_lo, local.x)
					u_hi = maxf(u_hi, local.x)
					v_lo = minf(v_lo, local.y)
					v_hi = maxf(v_hi, local.y)
		# one remnant wall: it spans the whole depth (gable) or the whole width (long wall); the free width across the other axis is the strip
		var gable := v_hi - v_lo >= d - 0.5
		var long_wall := u_hi - u_lo >= w - 0.5
		assert_true(gable or long_wall, "%s: the remnant is a wall that spans the footprint along one axis" % o["id"])
		if gable:
			var free := maxf(u_lo - (-w / 2.0), w / 2.0 - u_hi)
			assert_gte(free, PASS_GAP_M, "%s: straight strip across the footprint >= 6.2 m (got %.2f)" % [o["id"], free])
		if long_wall:
			var free := maxf(v_lo - (-d / 2.0), d / 2.0 - v_hi)
			assert_gte(free, PASS_GAP_M, "%s: straight strip across the footprint >= 6.2 m (got %.2f)" % [o["id"], free])
	assert_gt(n, 8, "village houses and farm houses are breakable")


func _village_ids(tag: String) -> Array[String]:
	var out: Array[String] = []
	for o: Dictionary in _obstacles():
		if str(o["id"]).begins_with("vil_%s_" % tag):
			out.append(str(o["id"]))
	return out


func test_two_villages_with_4_to_7_buildings_walls_and_ruins() -> void:
	var centres := {}
	for tag in ["n", "s"]:
		var buildings := 0
		var walls := 0
		var ruins := 0
		var sum := Vector2.ZERO
		for o: Dictionary in _obstacles():
			if not str(o["id"]).begins_with("vil_%s_" % tag):
				continue
			var look := str(o.get("look", ""))
			if look == "house" or look == "barn":
				buildings += 1
				sum += Vector2(float(o["center"][0]), float(o["center"][1]))
			elif look == "wall":
				walls += 1
			elif look == "ruin":
				ruins += 1
				assert_false(o.has("breakable"), "%s: a ruin is indestructible" % o["id"])
		assert_between(buildings, 4, 7, "village %s has 4-7 buildings" % tag)
		assert_gte(walls, 4, "village %s has yard wall spans" % tag)
		assert_between(ruins, 1, 3, "village %s has 1-3 ruins" % tag)
		centres[tag] = sum / float(maxi(1, buildings))
	assert_lt((centres["n"] as Vector2).y, -100.0, "the north village stands between the north lane and the north flank track")
	assert_gt((centres["s"] as Vector2).y, 100.0, "the south village stands on the other side")
	assert_lt(absf((centres["n"] as Vector2).x), 80.0, "the villages stand in the middle of the map")
	# per-side detail: the south village is not the point mirror of the north one
	var north: Array[String] = _village_ids("n")
	var south: Array[String] = _village_ids("s")
	var mirrored := 0
	var by_id := {}
	for o: Dictionary in _obstacles():
		by_id[str(o["id"])] = o
	for id in north:
		var o: Dictionary = by_id[id]
		if o["kind"] != "box":
			continue
		var twin_id := id.replace("vil_n_", "vil_s_")
		if by_id.has(twin_id):
			var t: Dictionary = by_id[twin_id]
			if absf(float(t["center"][0]) + float(o["center"][0])) < 0.3 and absf(float(t["center"][1]) + float(o["center"][1])) < 0.3:
				mirrored += 1
	assert_lt(mirrored, north.size() / 2, "the two villages are laid out differently (%d of %d north pieces have a mirror twin)" % [mirrored, north.size()])
	assert_gt(south.size(), 0)


func test_other_maps_have_no_breakable_scenery() -> void:
	for id in _db.map_ids():
		if id == "lanes_03":
			continue
		for o: Dictionary in _db.map(id)["obstacles"]:
			assert_false(o.has("breakable"), "%s / %s: only lanes_03 uses breakable (ADR 0064)" % [id, o["id"]])


func _poly_of(o: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	if str(o["kind"]) == "box":
		var c := Vector2(float(o["center"][0]), float(o["center"][1]))
		var h := deg_to_rad(float(o.get("heading_deg", 0.0)))
		var right := Vector2(cos(h), sin(h))
		var fwd := Vector2(sin(h), -cos(h))
		var hw := float(o["size"][0]) / 2.0
		var hd := float(o["size"][1]) / 2.0
		for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			out.append(c + right * (s as Vector2).x * hw + fwd * (s as Vector2).y * hd)
	else:
		for p: Array in o["points"]:
			out.append(Vector2(float(p[0]), float(p[1])))
	return out


func _gap(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var best := INF
	for pair in [[a, b], [b, a]]:
		for v: Vector2 in pair[0]:
			var other: PackedVector2Array = pair[1]
			for i in other.size():
				var e0 := other[i]
				var e1 := other[(i + 1) % other.size()]
				var ab := e1 - e0
				var u := clampf((v - e0).dot(ab) / ab.length_squared(), 0.0, 1.0)
				best = minf(best, (e0 + ab * u).distance_to(v))
	return best


## Playtest round 2: inside a village a gap between two solid pieces is either closed (< 1 m: a wall abuts its house) or at least 7 m (a hull passes);
## lone trees break on contact and are left out. Generator: lanes_03_villages.gap_violations.
func test_village_gaps_are_closed_or_at_least_7_m() -> void:
	var items: Array[Dictionary] = []
	for o: Dictionary in _obstacles():
		if str(o.get("look", "")) == "tree" and str(o["kind"]) == "box":
			continue
		items.append(o)
	var checked := 0
	for a in items:
		if not str(a["id"]).begins_with("vil_"):
			continue
		var pa := _poly_of(a)
		for b in items:
			if a == b or str(b["id"]) < str(a["id"]) and str(b["id"]).begins_with("vil_"):
				continue
			var pb := _poly_of(b)
			var g := _gap(pa, pb)
			if g < 7.0:
				checked += 1
				assert_true(g < 1.0 or g >= 7.0, "%s / %s: gap %.2f m is neither closed (< 1 m) nor passable (>= 7 m)" % [a["id"], b["id"], g])
	assert_gt(checked, 0, "some village pieces abut (walls at houses)")

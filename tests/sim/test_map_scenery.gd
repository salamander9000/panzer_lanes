extends GutTest
## The destructible scenery data of lanes_03 (ADR 0064, design/specs/destructible_scenery.md "Map data"; generator: tools/maps/lanes_03.py +
## lanes_03_villages.py) read straight from data/maps/lanes_03.json: every lone tree is a breakable tree, forests stay solid, a breakable wall is one
## span of at least 6.2 m, a breakable house keeps its remnant inside the footprint and a straight drive strip of at least 6.2 m across it, and the two
## villages exist (8-16 buildings, streets, fences, hedges) and differ. The other maps carry no `breakable` key.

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
	var village_trees := 0
	for o: Dictionary in _obstacles():
		var look := str(o.get("look", ""))
		if look == "tree":
			trees += 1
			if str(o["id"]).begins_with("vil_"):
				village_trees += 1
			assert_eq(str(o["kind"]), "box", "%s: a lone tree is a box" % o["id"])
			assert_true(o.has("breakable"), "%s: every lone tree is breakable" % o["id"])
			if o.has("breakable"):
				assert_eq(str((o["breakable"] as Dictionary)["kind"]), "tree", "%s: breakable kind tree" % o["id"])
		elif look == "forest":
			assert_false(o.has("breakable"), "%s: a forest block stays solid" % o["id"])
	# round 2: the open centre keeps few lone trees; the orchards of the two villages are a good part of them
	assert_gt(trees, 15, "the map has lone trees")
	assert_gte(village_trees, 8, "the villages have orchard / garden trees")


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
			"fence":
				assert_eq(look, "fence", "%s: a breakable fence has look fence" % o["id"])
				assert_eq(str(o.get("height", "")), "low", "%s: a fence is low (it yields on contact, shells pass)" % o["id"])
			_:
				fail_test("%s: unknown breakable kind %s" % [o["id"], kind])
		assert_eq(str(o["kind"]), "box", "%s: a breakable obstacle is a box" % o["id"])


func test_breakable_walls_are_single_spans_of_at_least_6_2_m() -> void:
	var n := 0
	var village_walls := 0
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
				village_walls += 1
				assert_gte(longest, 6.5 - 0.01, "%s: village wall span 6.5-8 m" % o["id"])
				assert_lte(longest, 8.0 + 0.01, "%s: village wall span 6.5-8 m" % o["id"])
	assert_gt(n, 3, "walls are breakable")
	assert_gte(village_walls, 8, "both villages have breakable wall spans of 6.5-8 m")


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


func test_two_villages_with_buildings_fences_and_different_layouts() -> void:
	var centres := {}
	for tag in ["n", "s"]:
		var buildings := 0
		var walls := 0
		var fences := 0
		var hedges := 0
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
			elif look == "fence":
				fences += 1
				assert_eq(str(o["height"]), "low", "%s: a fence run is low" % o["id"])
				assert_eq(str(o.get("breakable", {}).get("kind", "")), "fence", "%s: a fence yields on contact" % o["id"])
			elif look == "hedge":
				hedges += 1
				assert_false(o.has("breakable"), "%s: a hedge stays solid" % o["id"])
			assert_ne(look, "ruin", "%s: no ruin boxes dressed up as churches or chapels (David 2026-12-14)" % o["id"])
		assert_between(buildings, 7, 16, "village %s has 7-16 buildings (houses, barns, sheds)" % tag)
		centres[tag] = sum / float(maxi(1, buildings))
		assert_gte(walls, 4, "village %s has at least 4 breakable high wall spans (court / garden walls)" % tag)
		if tag == "n":
			assert_gte(fences, 2, "the street village has fence runs closing the frontage gaps")
			assert_gte(buildings, 10, "the street village has terraces on both sides of the main street")
		else:
			assert_gte(hedges, 6, "the bocage hamlet is wrapped in hedge runs (courts, orchard, field)")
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


## Round 2 (2026-12-14): the village has surfaced streets (`street` decals) running from the lane side to the flank side as continuous overlapping
## segments, footpaths (`path`) to the doors, yards; every breakable house has its door (the box heading + 180 deg, kit contract: the facade is local +Z)
## toward a street or a yard.
func test_villages_have_continuous_streets_paths_and_doors_to_the_street() -> void:
	var ground: Array = _db.map("lanes_03")["ground"]
	var dressing: Array = _db.map("lanes_03").get("dressing", [])
	for tag in ["n", "s"]:
		var wells := 0
		for d: Dictionary in dressing:
			if str(d["id"]).begins_with("vil_%s_" % tag) and str(d["prop"]) == "vk_well":
				wells += 1
		assert_gte(wells, 1, "village %s has its well in the map's dressing (view-only kit prop)" % tag)
		var street: Array[Vector2] = []
		var paths := 0
		var yards: Array[Vector2] = []
		for g: Dictionary in ground:
			if not str(g["id"]).begins_with("vil_%s_" % tag):
				continue
			var c := Vector2(float(g["center"][0]), float(g["center"][1]))
			match str(g["look"]):
				"street":
					street.append(c)
				"path":
					paths += 1
					yards.append(c)
				"yard", "garden":
					yards.append(c)
		assert_gt(street.size(), 30, "village %s: surfaced streets (many overlapping segments)" % tag)
		assert_gte(paths, 5, "village %s: footpaths to the doors" % tag)
		var zs := street.map(func(v: Vector2) -> float: return v.y)
		assert_gte(float(zs.max()) - float(zs.min()), 55.0, "village %s: the streets run from the lane side to the flank side" % tag)
		# continuity: every street segment has a neighbour within 5 m (the sampling step is 3 m, boxes overlap 1.2 m)
		var lonely := 0
		for i in street.size():
			var near := false
			for j in street.size():
				if i != j and street[i].distance_to(street[j]) < 5.0:
					near = true
					break
			if not near:
				lonely += 1
		assert_lte(lonely, 1, "village %s: no isolated street pieces" % tag)
		# doors: toward a street or yard centre rather than away from it
		var houses := 0
		var facing := 0
		for o: Dictionary in _obstacles():
			if not str(o["id"]).begins_with("vil_%s_" % tag) or str(o.get("breakable", {}).get("kind", "")) != "house":
				continue
			houses += 1
			var h := deg_to_rad(float(o.get("heading_deg", 0.0)) + 180.0)
			var door := Vector2(sin(h), -cos(h))
			var c := Vector2(float(o["center"][0]), float(o["center"][1]))
			var d := float(o["size"][1]) / 2.0 + 3.0
			var front := c + door * d
			var back := c - door * d
			var df := INF
			var db := INF
			for p: Vector2 in street + yards:
				df = minf(df, front.distance_to(p))
				db = minf(db, back.distance_to(p))
			if df < db:
				facing += 1
		assert_gte(float(facing) / float(maxi(1, houses)), 0.85, "village %s: doors face the street or the yard (%d of %d)" % [tag, facing, houses])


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
## lone trees and fences yield to a hull and are left out. Generator: lanes_03_villages.gap_violations.
func test_village_gaps_are_closed_or_at_least_7_m() -> void:
	var items: Array[Dictionary] = []
	for o: Dictionary in _obstacles():
		if str(o.get("look", "")) == "tree" and str(o["kind"]) == "box":
			continue
		if str(o.get("breakable", {}).get("kind", "")) == "fence":
			continue   # fences yield to a hull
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

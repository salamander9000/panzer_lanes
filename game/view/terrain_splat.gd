class_name TerrainSplat
extends RefCounted
## The splat map of a map's terrain, rasterised from the map data at load (no hand painting): which ground layer lies where. Pure and
## deterministic (no nodes, no rng): the same map + config give identical bytes. View only; the sim never reads it.
##
## Two RGBA8 pictures cover the map bounds: **A** = field, dirt, mud, road; **B** = forest, village, rock and **water** (alpha).
## The 8th layer, grass, is the rest (1 - the seven weights). The ground layers are painted "over" each other (a layer with coverage c
## scales the others by 1 - c and adds c), so the seven weights always sum to <= 1. Water is a separate channel and holds the water
## depth 0..1 (0 = dry land, ~0.1 = the shore at the edge of the water obstacle, 1 = deep): the terrain shader draws water from it.
## What is painted, in order (`world.json` `map.terrain.splat`):
##  1. the `ground` decals by look (`decals`: layer, strength; a `water_depth` marks a ford: shallow water),
##  1c. (`obstacle_decals`) the obstacles of a look paint a layer under themselves, grown by `grow_m`: the forest floor under a `forest` part,
##  2. a muddy bank around every `terrain: water` obstacle (`bank`) and scree at the foot of every `terrain: cliff` (`scree`),
##  3. each lane (`lanes[].points`, `width_m` x `road_frac`) as road with a soft dirt margin (`lane`: `soft_m` = the road's own edge softness),
##  4. the water depth (`water`).
## With `splat.track.enabled` a third picture **C** says where the road runs (look study "sharp roads", [method image_c]): per pixel the
## distance from the road's centre line in metres (R = 255 - 254 x d / `max_lat_m`, 0 = no road near), the unit vector pointing away from the
## centre line (G, B = 128 + 127 x), and A = 255 on a lane / 0 on a `track.decal_looks` decal (a street). Lanes: the nearest segment of the
## lane polyline; decals: the lateral axis of the box (its short edge) from its centroid; where two overlap the nearer centre line wins. The terrain
## shader cuts wheel ruts, a worn centre and ragged edges from it. Off (the default): no picture, no cost.
## **Decal options** (`decals.<look>`, round 2 of island-villages): `merge` = a group name: every decal of the group is painted as ONE coverage (the maximum of the
## boxes' coverages), so boxes of a chained road overlap at bends and junctions without a seam or a blob (plain "over" painting adds up the soft rims twice);
## `verge` = `{layer, strength, width_m}`: a shoulder of another layer under the decal, fading out over `width_m` outside it (a dirt margin along a road, a kerb of a
## street); `layer2` / `strength2`: a second layer painted over the first with its own strength (a yard = packed ground + a little mud). `track.kinds` gives the
## picture-C kind byte of a look (255 = wide road: second rut pair; 0 = single rut pair, the default).
## Every edge is soft (`edge_soft_m`); the shader distorts the borders with noise so they stop looking like polygons.

## Version of the rasteriser, part of the staleness key of a baked splat ([TerrainSplatBake]). **Bump it whenever the output of
## [method rasterise] changes for the same map and config** (a painting rule, a constant, the pixel layout): every shipped bake is then stale
## until `tools/bake_splat.sh` is run (the test `test_every_shipped_bake_is_fresh` says so). `test_baked_splat_equals_a_fresh_rasterise`
## compares a bake of a small map with a fresh run and catches a change that forgot the bump.
const BAKE_VERSION: int = 4

## The picture-C kind byte of a wave lane (`track.kinds` gives the other roads'): the shader tells the road tiers apart by it.
const LANE_KIND: int = 255

## Layer ids in shader order (index 0 = grass, the remainder). Splat channel k of the seven painted ones is `LAYERS[k + 1]`.
const LAYERS: PackedStringArray = ["grass", "field", "dirt", "mud", "road", "forest", "village", "rock"]
## The pseudo layer name of the water channel in [method weight_at].
const WATER: String = "water"

## Size of the pictures in pixels.
var size: Vector2i = Vector2i.ZERO
## World position (x, z) of the picture's top-left corner (the map's `bounds.min`).
var origin: Vector2 = Vector2.ZERO
## World size (x, z) the picture covers (the map's bounds).
var extent: Vector2 = Vector2.ONE
## RGBA8 bytes of picture A (field, dirt, mud, road), row by row from `origin`.
var a: PackedByteArray = PackedByteArray()
## RGBA8 bytes of picture B (forest, village, rock, water).
var b: PackedByteArray = PackedByteArray()
## RGBA8 bytes of picture C (road centre-line distance and direction), empty unless `splat.track.enabled`.
var c: PackedByteArray = PackedByteArray()

var _euclid: bool = false   # fill / fringe borders measured as the true distance (round corners) instead of the max over the edges
var _rr: float = 0.0        # corner rounding radius (m) of the polygon being painted
var _track_on: bool = false
var _track_reach: float = 3.0
var _track_fillet: float = 0.0
var _track_max: float = 10.0   # metres that byte 254 of the lateral distance stands for
var _kind_rank: Dictionary = {}   # kind byte -> rank (round 3b): main road 1 < street 2 < market square 3 < lane 9; a street / the square wins over a lower rank wherever both bands reach a pixel, the rest nearest-wins as before
var _cover: PackedFloat32Array = PackedFloat32Array()   # the merged coverage of the decal group being painted (see _paint_group)
var _cover_lo: PackedInt32Array = PackedInt32Array()     # per row: the first / last pixel column a cover write may have touched
var _cover_hi: PackedInt32Array = PackedInt32Array()
var _ppx: float = 1.0   # pixels per metre along x / z
var _ppz: float = 1.0


## Pixel size of the splat for a map of [param map_size] metres: `px_per_m`, but at most `max_px` on the longer side.
static func resolution(map_size: Vector2, splat_cfg: Dictionary) -> Vector2i:
	var ppm := minf(float(splat_cfg["px_per_m"]), float(splat_cfg["max_px"]) / maxf(maxf(map_size.x, map_size.y), 0.001))
	return Vector2i(maxi(int(ceil(map_size.x * ppm)), 2), maxi(int(ceil(map_size.y * ppm)), 2))


## Rasterises [param map] with [param terrain_cfg] (= `world.json` `map.terrain`, only `splat` is read).
static func rasterise(map: MapDef, terrain_cfg: Dictionary) -> TerrainSplat:
	var cfg: Dictionary = terrain_cfg["splat"]
	var s := TerrainSplat.new()
	s.origin = map.bounds_min
	s.extent = map.bounds_max - map.bounds_min
	s.size = resolution(s.extent, cfg)
	s._ppx = float(s.size.x) / s.extent.x
	s._ppz = float(s.size.y) / s.extent.y
	s.a.resize(s.size.x * s.size.y * 4)
	s.b.resize(s.size.x * s.size.y * 4)
	s._euclid = bool(cfg.get("euclid", false))
	var track: Dictionary = cfg.get("track", {})
	s._track_on = bool(track.get("enabled", false))
	if s._track_on:
		s._track_max = float(track["max_lat_m"])
		var kinds_cfg: Dictionary = track.get("kinds", {})
		for look: String in ["road_main", "street", "square"]:   # the rank of a kind: main road < street < market square (a lane is never overridden)
			if kinds_cfg.has(look):
				s._kind_rank[int(kinds_cfg[look])] = ["road_main", "street", "square"].find(look) + 1
		s._kind_rank[LANE_KIND] = 9
		s._track_reach = float(track["reach_m"])
		s._track_fillet = float(track.get("fillet_m", 0.0))
		s.c.resize(s.size.x * s.size.y * 4)
		# R = 0: no road near; G, B = 128: the zero direction, so that the texture filter fades a road's direction out to nothing at the edge of the data (a plain 0 there is the
		# direction (-1, -1), and the pixels between "no data" and a centre line got a wild rut bump: thin white lines at the ends of a road)
		s.c.fill(0)
		var neutral := 0x00808000   # little endian bytes R 0, G 128, B 128, A 0
		for i in s.size.x * s.size.y:
			s.c.encode_u32(i * 4, neutral)
	var soft := float(cfg["edge_soft_m"])
	var decals: Dictionary = cfg["decals"]
	var look_order: Array = decals.keys()
	var ground: Array[ObstacleDef] = map.ground.duplicate()
	ground.sort_custom(func(p: ObstacleDef, q: ObstacleDef) -> bool: return look_order.find(p.look) < look_order.find(q.look))
	var group_key := ""
	var group: Array[ObstacleDef] = []
	# a merge group is painted when its run of decals ends, so the looks of one group must sit next to each other in the `decals` table (sort_custom is not stable: only
	# the order BETWEEN looks is the table's, decals of one look may come in any order, which does not matter: they paint the same layer)
	var seen_groups: Dictionary = {}
	var last_group := ""
	for look: String in look_order:
		var key_t := String((decals[look] as Dictionary).get("merge", ""))
		if key_t != "" and key_t != last_group:
			assert(not seen_groups.has(key_t), "TerrainSplat: the looks of merge group '%s' are not next to each other in map.terrain.splat.decals" % key_t)
			seen_groups[key_t] = true
		last_group = key_t
	for g in ground:   # 1. the decals, looks in the order of the `decals` table
		if not decals.has(g.look):
			continue
		var d: Dictionary = decals[g.look]
		var key := String(d.get("merge", ""))
		if key != group_key or key == "":
			s._paint_group(group, decals, soft)   # a merged group ends where the next decal is of another group
			group = []
			group_key = key
		if key != "":
			group.append(g)
			continue
		s._paint_decal(g.poly, d, soft)
	s._paint_group(group, decals, soft)
	if s._track_on:   # 1b. the centre lines of the road decals
		s._track_decals(ground, decals, track)
	var odecals: Dictionary = cfg.get("obstacle_decals", {})   # 1c. obstacle looks that paint a layer under themselves (a forest part: the forest floor)
	if not odecals.is_empty():
		for ob in map.obstacles:
			if odecals.has(ob.look):
				var od: Dictionary = odecals[ob.look]
				s._fill_poly(grown(ob.poly, float(od.get("grow_m", 0.0))), LAYERS.find(String(od["layer"])) - 1, float(od["strength"]),
					float(od.get("soft_m", soft)), float(od.get("round_m", 0.0)))
	var bank: Dictionary = cfg["bank"]   # 2.
	var scree: Dictionary = cfg["scree"]
	for w in map.water:
		s._fringe_poly(w.poly, LAYERS.find(String(bank["layer"])) - 1, float(bank["strength"]), float(bank["width_m"]))
	for ob in map.obstacles:
		if ob.terrain == &"cliff":
			s._fringe_poly(ob.poly, LAYERS.find(String(scree["layer"])) - 1, float(scree["strength"]), float(scree["width_m"]))
	s._paint_lanes(map, cfg["lane"], soft)   # 3.
	var water: Dictionary = cfg["water"]   # 4.
	for w in map.water:
		s._water_poly(w.poly, 1.0, float(water["deep_m"]), float(water["shore_m"]))
	for g in ground:
		if decals.has(g.look) and (decals[g.look] as Dictionary).has("water_depth"):
			s._water_poly(g.poly, float(decals[g.look]["water_depth"]), float(water["deep_m"]), float(water["shore_m"]))
	return s


## One decal on its own: the shoulder (`verge`) first, then its layer, then `layer2` over it.
func _paint_decal(poly: ConvexPoly, d: Dictionary, soft: float) -> void:
	var d_soft := float(d.get("soft_m", -1.0))   # per look: its own softness (< 0 = edge_soft_m) and corner rounding
	var verge: Dictionary = d.get("verge", {})
	if not verge.is_empty():
		_fringe_poly(poly, LAYERS.find(String(verge["layer"])) - 1, float(verge["strength"]), float(verge["width_m"]))
	_fill_poly(poly, LAYERS.find(String(d["layer"])) - 1, float(d["strength"]), d_soft if d_soft >= 0.0 else soft, float(d.get("round_m", 0.0)))
	if d.has("layer2"):
		_fill_poly(poly, LAYERS.find(String(d["layer2"])) - 1, float(d["strength2"]), d_soft if d_soft >= 0.0 else soft, float(d.get("round_m", 0.0)))


## The decals of one `merge` group painted as one: the shoulders first (one coverage, the maximum of the boxes'), then the layer (one coverage). Boxes of a
## chained road overlap at its bends: with "over" painting the soft rims of two boxes would add up there (a blob, a seam); with the maximum they do not.
## Every decal of a group paints the layer of its first decal (the strength and softness are the decal's own).
func _paint_group(group: Array[ObstacleDef], decals: Dictionary, soft: float) -> void:
	if group.is_empty():
		return
	var first: Dictionary = decals[group[0].look]
	var verge: Dictionary = {}   # the shoulder layer of the group: the first decal that has one
	for g in group:
		if (decals[g.look] as Dictionary).has("verge"):
			verge = decals[g.look]["verge"]
			break
	if not verge.is_empty():
		_cover_begin()
		for g in group:
			var dv: Dictionary = decals[g.look]
			if dv.has("verge"):
				_scan_poly(g.poly, Kind.COVER_FRINGE, 0, float((dv["verge"] as Dictionary)["strength"]), float((dv["verge"] as Dictionary)["width_m"]), 0.0, 1.0)
		_cover_commit(LAYERS.find(String(verge["layer"])) - 1)
	_cover_begin()
	for g in group:
		var d: Dictionary = decals[g.look]
		var d_soft := float(d.get("soft_m", -1.0))
		_rr = float(d.get("round_m", 0.0))
		var sf := d_soft if d_soft >= 0.0 else soft
		_scan_poly(g.poly, Kind.COVER, 0, float(d["strength"]), sf, maxf(sf, _rr), 1.0)
		_rr = 0.0
	_cover_commit(LAYERS.find(String(first["layer"])) - 1)
	if first.has("layer2"):   # a second layer over the first, again as one coverage (a street: road + a grey packed-gravel mix)
		_cover_begin()
		for g in group:
			var d2: Dictionary = decals[g.look]
			if d2.has("layer2"):
				var d_soft2 := float(d2.get("soft_m", -1.0))
				_rr = float(d2.get("round_m", 0.0))
				var sf2 := d_soft2 if d_soft2 >= 0.0 else soft
				_scan_poly(g.poly, Kind.COVER, 0, float(d2["strength2"]), sf2, maxf(sf2, _rr), 1.0)
				_rr = 0.0
		_cover_commit(LAYERS.find(String(first["layer2"])) - 1)


func _cover_begin() -> void:
	if _cover.size() != size.x * size.y:
		_cover.resize(size.x * size.y)
		_cover.fill(0.0)
		_cover_lo.resize(size.y)
		_cover_hi.resize(size.y)
	_cover_lo.fill(size.x)
	_cover_hi.fill(-1)


## Paints the merged coverage as layer [param ch] "over" the ground and clears the buffer.
func _cover_commit(ch: int) -> void:
	for iz in size.y:
		var hi := _cover_hi[iz]
		var row := iz * size.x
		for ix in range(_cover_lo[iz], hi + 1):
			var v := _cover[row + ix]
			if v > 0.0:
				_paint((row + ix) * 4, ch, v)
				_cover[row + ix] = 0.0


## `_cover[i]` = the larger of it and [param v].
func _cover_max(i: int, v: float) -> void:
	if v > _cover[i]:
		_cover[i] = v


## [param poly] grown by [param g] m on every side (the offset of a convex polygon: every corner moves along its bisector, at most 1 / 0.35 of
## [param g]). Parts of a forest block that share an edge are grown so their soft rims overlap: no seam of bare grass inside the wood.
static func grown(poly: ConvexPoly, g: float) -> ConvexPoly:
	if g <= 0.0:
		return poly
	var n := poly.points.size()
	var pts := PackedVector2Array()
	for i in n:
		var n_prev := poly.normals[(i - 1 + n) % n]
		var n_next := poly.normals[i]
		pts.append(poly.points[i] + (n_prev + n_next) * (g / maxf(1.0 + n_prev.dot(n_next), 0.35)))
	return ConvexPoly.from_points(pts)


## This splat as a [TerrainSplatBake] (the key is set by [method TerrainSplatBake.save]).
func to_bake() -> TerrainSplatBake:
	var bk := TerrainSplatBake.new()
	bk.size = size
	bk.origin = origin
	bk.extent = extent
	bk.a = a
	bk.b = b
	bk.c = c
	bk.track_on = _track_on
	bk.track_max = _track_max
	return bk


## The splat stored in [param bake] (the same bytes and the same query answers as the rasterised one; the rasterising-only parameters stay at
## their defaults).
static func from_bake(bake: TerrainSplatBake) -> TerrainSplat:
	var s := TerrainSplat.new()
	s.size = bake.size
	s.origin = bake.origin
	s.extent = bake.extent
	s.a = bake.a
	s.b = bake.b
	s.c = bake.c
	s._track_on = bake.track_on
	s._track_max = bake.track_max
	s._ppx = float(s.size.x) / s.extent.x
	s._ppz = float(s.size.y) / s.extent.y
	return s


## The weight 0..1 of [param layer] (one of [constant LAYERS], or [constant WATER]) at the world point [param p] (the pixel it falls
## in; outside the map the nearest edge pixel). Grass is what the seven painted layers leave.
func weight_at(layer: String, p: Vector2) -> float:
	var ix := clampi(int(floor((p.x - origin.x) * _ppx)), 0, size.x - 1)
	var iz := clampi(int(floor((p.y - origin.y) * _ppz)), 0, size.y - 1)
	var i4 := (iz * size.x + ix) * 4
	if layer == WATER:
		return float(b[i4 + 3]) / 255.0
	if layer == "grass":
		var sum := 0
		for k in 4:
			sum += a[i4 + k]
		for k in 3:
			sum += b[i4 + k]
		return maxf(1.0 - float(sum) / 255.0, 0.0)
	var ch := LAYERS.find(layer) - 1
	if ch < 0:
		return 0.0
	return float(a[i4 + ch] if ch < 4 else b[i4 + ch - 4]) / 255.0


## The distance in metres of the world point [param p] from the road's centre line (picture C; INF = no road near or tracks off).
func lateral_at(p: Vector2) -> float:
	if not _track_on:
		return INF
	var ix := clampi(int(floor((p.x - origin.x) * _ppx)), 0, size.x - 1)
	var iz := clampi(int(floor((p.y - origin.y) * _ppz)), 0, size.y - 1)
	var r := c[(iz * size.x + ix) * 4]
	return INF if r == 0 else float(255 - r) / 254.0 * _track_max


## The unit vector pointing away from the road's centre line at [param p] (picture C; zero where there is none).
func away_at(p: Vector2) -> Vector2:
	if not _track_on:
		return Vector2.ZERO
	var ix := clampi(int(floor((p.x - origin.x) * _ppx)), 0, size.x - 1)
	var iz := clampi(int(floor((p.y - origin.y) * _ppz)), 0, size.y - 1)
	var i4 := (iz * size.x + ix) * 4
	return Vector2(float(c[i4 + 1]) - 128.0, float(c[i4 + 2]) - 128.0) / 127.0


## Picture A as an RGBA8 [Image] (no mipmaps).
func image_a() -> Image:
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, a)


## Picture B as an RGBA8 [Image] (no mipmaps).
func image_b() -> Image:
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, b)


## Picture C (road centre-line distance and direction) as an RGBA8 [Image] (no mipmaps); null when tracks are off.
func image_c() -> Image:
	if not _track_on:
		return null
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, c)


# --- painting ------------------------------------------------------------------------------------------------------

## Pixel index range of the world rectangle [param lo] .. [param hi] clipped to the picture: `[ix0, iz0, ix1, iz1]` (inclusive).
func _range(lo: Vector2, hi: Vector2) -> PackedInt32Array:
	return PackedInt32Array([
		maxi(int(floor((lo.x - origin.x) * _ppx - 0.5)), 0), maxi(int(floor((lo.y - origin.y) * _ppz - 0.5)), 0),
		mini(int(ceil((hi.x - origin.x) * _ppx - 0.5)), size.x - 1), mini(int(ceil((hi.y - origin.y) * _ppz - 0.5)), size.y - 1)])


## Paints ground layer [param ch] (0..6) with coverage [param cov] 0..1 "over" the pixel at byte index [param i4].
func _paint(i4: int, ch: int, cov: float) -> void:
	_paint2(i4, ch, cov, -1, 0.0)


## Two paints in one go: [param ch2] with [param cov2] first, then [param ch] with [param cov] over it (ch2 < 0: only the second). The
## seven ground bytes are scaled by `1 - cov` (all four of A and the first three of B, the water byte stays), as 4 packed bytes at a
## time, then the painted layers get their share.
func _paint2(i4: int, ch: int, cov: float, ch2: int, cov2: float) -> void:
	if cov <= 0.0 and cov2 <= 0.0:
		return
	if cov >= 0.999:
		a.encode_u32(i4, (255 << (8 * ch)) if ch < 4 else 0)
		b.encode_u32(i4, (b.decode_u32(i4) & 0xFF000000) | ((255 << (8 * (ch - 4))) if ch >= 4 else 0))
		return
	var keep := (1.0 - cov) * (1.0 - cov2)
	var k8 := int(keep * 256.0)
	var va := a.decode_u32(i4)
	var vb := b.decode_u32(i4)
	va = (((va & 0x00FF00FF) * k8 >> 8) & 0x00FF00FF) | ((((va >> 8) & 0x00FF00FF) * k8) & 0xFF00FF00)
	vb = (vb & 0xFF000000) | (((vb & 0x00FF00FF) * k8 >> 8) & 0x00FF00FF) | ((((vb >> 8) & 0x00FF00FF) * k8) & 0x0000FF00)
	var add := int(cov * 255.0 + 0.5)
	var share := (1.0 - cov)
	if ch2 >= 0:   # the first paint survives in proportion to what the second left
		var add2 := int(cov2 * share * 255.0 + 0.5)
		if ch2 < 4:
			va += add2 << (8 * ch2)
		else:
			vb += add2 << (8 * (ch2 - 4))
	if ch < 4:
		va += add << (8 * ch)
	else:
		vb += add << (8 * (ch - 4))
	a.encode_u32(i4, va)
	b.encode_u32(i4, vb)


## What [method _scan_poly] paints under a polygon.
enum Kind { FILL, FRINGE, WATER, COVER, COVER_FRINGE }


## Layer [param ch] under the convex [param poly], soft over [param soft] m either side of the border, scaled by [param strength].
func _fill_poly(poly: ConvexPoly, ch: int, strength: float, soft: float, round_m: float = 0.0) -> void:
	_rr = round_m
	_scan_poly(poly, Kind.FILL, ch, strength, soft, maxf(soft, round_m), 1.0)
	_rr = 0.0


## Layer [param ch] inside [param poly] and fading out over [param width] m outside it (banks of water, scree of a cliff).
func _fringe_poly(poly: ConvexPoly, ch: int, strength: float, width: float) -> void:
	_scan_poly(poly, Kind.FRINGE, ch, strength, width, 0.0, 1.0)


## Water depth under the convex [param poly]: 0 at [param shore] m outside the border, rising to 1 at [param deep] m further in,
## capped at [param cap]; the larger of the old and the new value stays.
func _water_poly(poly: ConvexPoly, cap: float, deep: float, shore: float) -> void:
	_scan_poly(poly, Kind.WATER, 0, cap, shore, maxf(deep - shore, 0.0), deep)


## Scans the pixels of [param poly] grown by [param reach] m. Where a pixel lies deeper than [param core_in] m inside, its value is
## constant ([param strength] / the water cap): those spans are filled without measuring the distance to the border (a row's span comes
## from the edge half-planes), only the soft rim is measured per pixel. [param deep] is the water ramp length (kind WATER only).
func _scan_poly(poly: ConvexPoly, kind: int, ch: int, strength: float, reach: float, core_in: float, deep: float) -> void:
	var r := _range(poly.min_pt - Vector2(reach, reach), poly.max_pt + Vector2(reach, reach))
	var n := poly.points.size()
	var px := PackedFloat32Array()
	var pz := PackedFloat32Array()
	var nx := PackedFloat32Array()
	var nz := PackedFloat32Array()
	var edge_c := PackedFloat32Array()   # n . p of each edge: the half-plane test is x * nx + z * nz - edge_c
	for e in n:
		px.append(poly.points[e].x)
		pz.append(poly.points[e].y)
		nx.append(poly.normals[e].x)
		nz.append(poly.normals[e].y)
		edge_c.append(poly.points[e].x * poly.normals[e].x + poly.points[e].y * poly.normals[e].y)
	var mask_a := (255 << (8 * ch)) if (kind != Kind.WATER and ch < 4) else 0
	var mask_b := (255 << (8 * (ch - 4))) if (kind != Kind.WATER and ch >= 4) else 0
	var water_cap := int(minf(strength, 1.0) * 255.0 + 0.5)
	var full := strength >= 0.999
	for iz in range(r[1], r[3] + 1):
		var z := origin.y + (float(iz) + 0.5) / _ppz
		# the core span of this row: every edge at least core_in deep (out_d <= -core_in)
		var lo := -INF
		var hi := INF
		for e in n:
			var c := -core_in + edge_c[e] - z * nz[e]   # x * nx <= c
			if nx[e] > 1.0e-6:
				hi = minf(hi, c / nx[e])
			elif nx[e] < -1.0e-6:
				lo = maxf(lo, c / nx[e])
			elif c < 0.0:
				lo = INF
				hi = -INF
		var c0 := r[2] + 1
		var c1 := r[2]
		if lo <= hi:
			c0 = clampi(int(ceil((lo - origin.x) * _ppx - 0.5)), r[0], r[2] + 1) if lo > -INF else r[0]
			c1 = clampi(int(floor((hi - origin.x) * _ppx - 0.5)), r[0] - 1, r[2]) if hi < INF else r[2]
		var row := iz * size.x
		if kind >= Kind.COVER:   # a merged group: the maximum into the coverage buffer, the row's touched range noted
			_cover_lo[iz] = mini(_cover_lo[iz], r[0])
			_cover_hi[iz] = maxi(_cover_hi[iz], r[2])
			for ix in range(c0, c1 + 1):
				_cover_max(row + ix, strength)
			for ix in range(r[0], mini(c0, r[2] + 1)):
				_edge_pixel(row + ix, origin.x + (float(ix) + 0.5) / _ppx, z, n, px, pz, nx, nz, kind, ch, strength, reach, deep)
			for ix in range(maxi(c1 + 1, c0), r[2] + 1):
				_edge_pixel(row + ix, origin.x + (float(ix) + 0.5) / _ppx, z, n, px, pz, nx, nz, kind, ch, strength, reach, deep)
			continue
		for ix in range(r[0], c0):
			_edge_pixel(row + ix, origin.x + (float(ix) + 0.5) / _ppx, z, n, px, pz, nx, nz, kind, ch, strength, reach, deep)
		if c1 >= c0:
			if kind == Kind.WATER:
				for ix in range(c0, c1 + 1):
					var i := (row + ix) * 4 + 3
					if b[i] < water_cap:
						b[i] = water_cap
			elif full:
				for ix in range(c0, c1 + 1):
					var i4 := (row + ix) * 4
					a.encode_u32(i4, mask_a)
					b.encode_u32(i4, (b.decode_u32(i4) & 0xFF000000) | mask_b)
			else:
				for ix in range(c0, c1 + 1):
					_paint((row + ix) * 4, ch, strength)
		for ix in range(maxi(c1 + 1, c0), r[2] + 1):
			_edge_pixel(row + ix, origin.x + (float(ix) + 0.5) / _ppx, z, n, px, pz, nx, nz, kind, ch, strength, reach, deep)


## One pixel near the border of a polygon: the signed distance to the border, then what the kind paints there.
func _edge_pixel(i: int, x: float, z: float, n: int, px: PackedFloat32Array, pz: PackedFloat32Array, nx: PackedFloat32Array,
		nz: PackedFloat32Array, kind: int, ch: int, strength: float, reach: float, deep: float) -> void:
	var out_d := -INF   # signed distance to the border, positive outside (a lower bound near corners)
	if (_euclid or _rr > 0.0) and kind != Kind.WATER:   # the true distance to the polygon shrunk by _rr, minus _rr: round outer corners
		var pos2 := 0.0
		for e in n:
			var t := (x - px[e]) * nx[e] + (z - pz[e]) * nz[e] + _rr
			out_d = maxf(out_d, t)
			if t > 0.0:
				pos2 += t * t
		out_d = (sqrt(pos2) if out_d > 0.0 else out_d) - _rr
	else:
		for e in n:
			out_d = maxf(out_d, (x - px[e]) * nx[e] + (z - pz[e]) * nz[e])
	if out_d >= reach:
		return
	match kind:
		Kind.FILL:
			_paint(i * 4, ch, smoothstep(reach, -reach, out_d) * strength)
		Kind.FRINGE:
			_paint(i * 4, ch, smoothstep(reach, 0.0, out_d) * strength if out_d > 0.0 else strength)
		Kind.COVER:
			_cover_max(i, smoothstep(reach, -reach, out_d) * strength)
		Kind.COVER_FRINGE:
			_cover_max(i, smoothstep(reach, 0.0, out_d) * strength if out_d > 0.0 else strength)
		_:
			var j := i * 4 + 3
			b[j] = maxi(b[j], int(minf(clampf((reach - out_d) / deep, 0.0, 1.0), strength) * 255.0 + 0.5))


## Every lane as road with a soft dirt margin. One pass over the pixels near any lane: the distance to the nearest lane edge first
## (so two lanes meeting at an HQ do not paint over each other's road), then the margin and the road per pixel.
func _paint_lanes(map: MapDef, lane_cfg: Dictionary, soft: float) -> void:
	if map.lanes.is_empty():
		return
	var margin := float(lane_cfg["margin_m"])
	var road_frac := float(lane_cfg["road_frac"])   # the road is this share of the lane width, the margin and the soft edge are outside it
	soft = float(lane_cfg["soft_m"])
	var edge := PackedFloat32Array()   # distance to the nearest lane's road edge (negative on the road)
	edge.resize(size.x * size.y)
	edge.fill(1.0e9)
	var touched := PackedInt32Array()
	var reach := maxf(margin, soft)
	for lane in map.lanes:
		var half := lane.width_m * 0.5 * road_frac
		var big_r := half + reach
		for k in range(1, lane.points.size()):
			var p0 := lane.points[k - 1]
			var p1 := lane.points[k]
			var r := _range(Vector2(minf(p0.x, p1.x), minf(p0.y, p1.y)) - Vector2(big_r, big_r),
				Vector2(maxf(p0.x, p1.x), maxf(p0.y, p1.y)) + Vector2(big_r, big_r))
			var vx := p1.x - p0.x
			var vz := p1.y - p0.y
			var l2 := maxf(vx * vx + vz * vz, 1.0e-9)
			for iz in range(r[1], r[3] + 1):
				var z := origin.y + (float(iz) + 0.5) / _ppz
				var span := _capsule_row(p0, p1, big_r, z)   # x range of the stadium around the segment on this row
				if span.x > span.y:
					continue
				var ix0 := maxi(int(floor((span.x - origin.x) * _ppx - 0.5)), r[0])
				var ix1 := mini(int(ceil((span.y - origin.x) * _ppx - 0.5)), r[2])
				for ix in range(ix0, ix1 + 1):
					var x := origin.x + (float(ix) + 0.5) / _ppx
					var t := clampf(((x - p0.x) * vx + (z - p0.y) * vz) / l2, 0.0, 1.0)
					var dx := x - (p0.x + t * vx)
					var dz := z - (p0.y + t * vz)
					var dist := sqrt(dx * dx + dz * dz)
					var e := dist - half
					if e >= reach:
						continue
					var i := iz * size.x + ix
					if edge[i] > 1.0e8:
						touched.append(i)
					if e < edge[i]:
						edge[i] = e
	if _track_on:   # the rut centre lines: the lane's polyline with its corners rounded
		for lane in map.lanes:
			_track_path(fillet(lane.points, _track_fillet), lane.width_m * 0.5 * road_frac + _track_reach, LANE_KIND)
	var margin_ch := LAYERS.find(String(lane_cfg["margin_layer"])) - 1
	var road_ch := LAYERS.find(String(lane_cfg["road_layer"])) - 1
	var margin_k := float(lane_cfg["margin_strength"])
	var road_k := float(lane_cfg["road_strength"])
	for i in touched:
		var e := edge[i]
		_paint2(i * 4, road_ch, smoothstep(soft, -soft, e) * road_k, margin_ch, smoothstep(margin, 0.0, e) * margin_k)


## Writes picture C at byte index [param i4] when the point is nearer to a centre line than what is there: [param lat] = the distance (m),
## ([param ox], [param oz]) / [param len] the direction away from the centre line, [param kind] 255 lane / 0 decal.
func _track_pixel(i4: int, lat: float, ox: float, oz: float, len: float, kind: int) -> void:
	var r := 255 - mini(int(lat / _track_max * 254.0 + 0.5), 254)   # 1 (far) .. 255 (on the line)
	if c[i4] > 0:
		var rc := int(_kind_rank.get(int(c[i4 + 3]), 0))
		var rn := int(_kind_rank.get(kind, 0))
		if rc >= 2 and rc < 9 and rn < rc:
			return   # a street / the square is not overpainted by a main road or a plain road
		if not (rn >= 2 and rn > rc) and r <= c[i4]:
			return
	c[i4] = r
	var inv := 1.0 / maxf(len, 1.0e-6)
	c[i4 + 1] = clampi(int(round(128.0 + ox * inv * 127.0)), 1, 255) if len > 1.0e-6 else 128
	c[i4 + 2] = clampi(int(round(128.0 + oz * inv * 127.0)), 1, 255) if len > 1.0e-6 else 128
	c[i4 + 3] = kind


## Road decals into picture C. A chain of decals named `<stem>_<n>` (`track.chain_decals`) is one road: its centres in order of n form a polyline
## (split where it turns by more than 100 degrees, a U-turn, and stretched half a box at both ends), whose corners are rounded by
## `track.fillet_m` like a lane's, so the ruts curve through the bends. Any other road decal is a single box ([method _track_poly]).
func _track_decals(ground: Array[ObstacleDef], decals: Dictionary, track: Dictionary) -> void:
	var looks: Array = track["decal_looks"]
	var chains: Dictionary = {}
	var singles: Array[ObstacleDef] = []
	var kind_of: Dictionary = {}   # decal id -> the kind byte of its look (`track.kinds`, default 0)
	for g in ground:
		if not looks.has(g.look):
			continue
		var parts := String(g.id).rsplit("_", true, 1)
		kind_of[g.id] = int((track.get("kinds", {}) as Dictionary).get(g.look, 0))
		if bool(track.get("chain_decals", false)) and parts.size() == 2 and parts[1].is_valid_int():
			if not chains.has(parts[0]):
				chains[parts[0]] = []
			(chains[parts[0]] as Array).append([int(parts[1]), g])
		else:
			singles.append(g)
	for stem in chains.keys():   # a dictionary keeps its insertion order: deterministic
		var items: Array = chains[stem]
		items.sort_custom(func(p: Array, q: Array) -> bool: return int(p[0]) < int(q[0]))
		if items.size() < 2:
			singles.append(items[0][1])
			continue
		var pts := PackedVector2Array()
		for it in items:
			pts.append((it[1] as ObstacleDef).poly.centroid)
		var kind_k: int = kind_of[(items[0][1] as ObstacleDef).id]
		var first: ConvexPoly = (items[0][1] as ObstacleDef).poly
		var last: ConvexPoly = (items[items.size() - 1][1] as ObstacleDef).poly
		var half_w := _short_edge(first) * 0.5
		var piece := PackedVector2Array([pts[0]])
		for k in range(1, pts.size()):
			if k >= 2 and (pts[k - 1] - pts[k - 2]).normalized().dot((pts[k] - pts[k - 1]).normalized()) < -0.17:   # turns by more than 100 degrees
				_track_path(fillet(_stretch(piece, _long_edge(first) * 0.5, _long_edge(last) * 0.5), _track_fillet), half_w + _track_reach, kind_k)
				piece = PackedVector2Array([pts[k - 1]])
			piece.append(pts[k])
		_track_path(fillet(_stretch(piece, _long_edge(first) * 0.5, _long_edge(last) * 0.5), _track_fillet), half_w + _track_reach, kind_k)
	for g in singles:
		_track_poly(g.poly, _track_reach, kind_of[g.id])


static func _short_edge(poly: ConvexPoly) -> float:
	var m := INF
	for e in poly.points.size():
		m = minf(m, (poly.points[(e + 1) % poly.points.size()] - poly.points[e]).length())
	return m


static func _long_edge(poly: ConvexPoly) -> float:
	var m := 0.0
	for e in poly.points.size():
		m = maxf(m, (poly.points[(e + 1) % poly.points.size()] - poly.points[e]).length())
	return m


## [param pts] with its first point moved [param a] m back along the first segment and its last [param b] m on along the last one.
static func _stretch(pts: PackedVector2Array, a: float, b: float) -> PackedVector2Array:
	var out := pts.duplicate()
	var n := out.size()
	if n >= 2:
		out[0] = pts[0] + (pts[0] - pts[1]).normalized() * a
		out[n - 1] = pts[n - 1] + (pts[n - 1] - pts[n - 2]).normalized() * b
	return out


## [param points] with every inner corner replaced by a circular arc of [param radius] m (tangent lengths are limited to 45 % of the shorter
## neighbouring segment, so a tight corner gets a smaller radius; nearly straight ones stay). radius <= 0: unchanged.
static func fillet(points: PackedVector2Array, radius: float) -> PackedVector2Array:
	if radius <= 0.0 or points.size() < 3:
		return points
	var out := PackedVector2Array([points[0]])
	for k in range(1, points.size() - 1):
		var pv := points[k]
		var to_a := points[k - 1] - pv
		var to_b := points[k + 1] - pv
		var la := to_a.length()
		var lb := to_b.length()
		if la < 1.0e-6 or lb < 1.0e-6:
			continue
		var u1 := to_a / la
		var u2 := to_b / lb
		var phi := acos(clampf(u1.dot(u2), -1.0, 1.0))   # the angle between the segments (PI = straight)
		if phi > PI - 0.05 or phi < 0.05:
			out.append(pv)
			continue
		var t := tan(phi * 0.5)
		var d := minf(radius / t, 0.45 * minf(la, lb))
		var r := d * t
		var ctr := pv + (u1 + u2).normalized() * (r / sin(phi * 0.5))
		var t1 := pv + u1 * d
		var t2 := pv + u2 * d
		var a1 := (t1 - ctr).angle()
		var sweep := wrapf((t2 - ctr).angle() - a1, -PI, PI)
		var steps := maxi(int(ceil(absf(sweep) / 0.26)), 2)
		for i in range(steps + 1):
			out.append(ctr + Vector2.from_angle(a1 + sweep * float(i) / float(steps)) * r)
	out.append(points[points.size() - 1])
	return out


## A centre line into picture C: every pixel within [param big_r] m of the polyline, nearer than what is there ([method _track_pixel]).
func _track_path(pts: PackedVector2Array, big_r: float, kind: int) -> void:
	for k in range(1, pts.size()):
		var p0 := pts[k - 1]
		var p1 := pts[k]
		var r := _range(Vector2(minf(p0.x, p1.x), minf(p0.y, p1.y)) - Vector2(big_r, big_r),
			Vector2(maxf(p0.x, p1.x), maxf(p0.y, p1.y)) + Vector2(big_r, big_r))
		var vx := p1.x - p0.x
		var vz := p1.y - p0.y
		var l2 := maxf(vx * vx + vz * vz, 1.0e-9)
		for iz in range(r[1], r[3] + 1):
			var z := origin.y + (float(iz) + 0.5) / _ppz
			var span := _capsule_row(p0, p1, big_r, z)
			if span.x > span.y:
				continue
			var ix0 := maxi(int(floor((span.x - origin.x) * _ppx - 0.5)), r[0])
			var ix1 := mini(int(ceil((span.y - origin.x) * _ppx - 0.5)), r[2])
			for ix in range(ix0, ix1 + 1):
				var x := origin.x + (float(ix) + 0.5) / _ppx
				var t := clampf(((x - p0.x) * vx + (z - p0.y) * vz) / l2, 0.0, 1.0)
				var dx := x - (p0.x + t * vx)
				var dz := z - (p0.y + t * vz)
				var dist := sqrt(dx * dx + dz * dz)
				if dist < big_r:
					_track_pixel((iz * size.x + ix) * 4, dist, dx, dz, dist, kind)


## The centre line of a road decal (a convex polygon, normally a box) into picture C: lateral axis = the direction of its shortest edge, centre =
## its centroid, painted over the polygon grown by [param reach] m (the row spans come from the edge half-planes, like [method _scan_poly]).
func _track_poly(poly: ConvexPoly, reach: float, kind: int = 0) -> void:
	var n := poly.points.size()
	var short_len := INF
	var lat_axis := Vector2.RIGHT
	for e in n:
		var d := poly.points[(e + 1) % n] - poly.points[e]
		if d.length() < short_len:
			short_len = d.length()
			lat_axis = d.normalized()
	var r := _range(poly.min_pt - Vector2(reach, reach), poly.max_pt + Vector2(reach, reach))
	for iz in range(r[1], r[3] + 1):
		var z := origin.y + (float(iz) + 0.5) / _ppz
		var lo := -INF
		var hi := INF
		for e in n:
			var nrm := poly.normals[e]
			var cc := reach + poly.points[e].x * nrm.x + poly.points[e].y * nrm.y - z * nrm.y   # x * nx <= cc
			if nrm.x > 1.0e-6:
				hi = minf(hi, cc / nrm.x)
			elif nrm.x < -1.0e-6:
				lo = maxf(lo, cc / nrm.x)
			elif cc < 0.0:
				lo = INF
				hi = -INF
		if lo > hi:
			continue
		var ix0 := maxi(int(ceil((lo - origin.x) * _ppx - 0.5)), r[0]) if lo > -INF else r[0]
		var ix1 := mini(int(floor((hi - origin.x) * _ppx - 0.5)), r[2]) if hi < INF else r[2]
		for ix in range(ix0, ix1 + 1):
			var x := origin.x + (float(ix) + 0.5) / _ppx
			var lat := (x - poly.centroid.x) * lat_axis.x + (z - poly.centroid.y) * lat_axis.y
			var away := lat_axis if lat >= 0.0 else -lat_axis
			_track_pixel((iz * size.x + ix) * 4, absf(lat), away.x, away.y, 1.0, kind)


## The x range `(min, max)` of the points within [param rad] of the segment [param p0]-[param p1] on the row z; min > max = none.
static func _capsule_row(p0: Vector2, p1: Vector2, rad: float, z: float) -> Vector2:
	var lo := INF
	var hi := -INF
	for p: Vector2 in [p0, p1]:   # the two end discs
		var dz := absf(z - p.y)
		if dz <= rad:
			var w := sqrt(rad * rad - dz * dz)
			lo = minf(lo, p.x - w)
			hi = maxf(hi, p.x + w)
	var d := p1 - p0   # the rectangle between the two parallel sides: where the row crosses its four edges
	var len := d.length()
	if len > 1.0e-6:
		var nrm := Vector2(-d.y, d.x) / len * rad
		var q := [p0 + nrm, p1 + nrm, p1 - nrm, p0 - nrm]
		for k in 4:
			var a: Vector2 = q[k]
			var c: Vector2 = q[(k + 1) % 4]
			if (a.y - z) * (c.y - z) <= 0.0 and a.y != c.y:
				var x := a.x + (c.x - a.x) * (z - a.y) / (c.y - a.y)
				lo = minf(lo, x)
				hi = maxf(hi, x)
	return Vector2(lo, hi)

class_name KitPlan
extends RefCounted
## Where every prop of the world kit stands on a map (`world.json` `map.kit`, contract: assets/source/world/README.md). Pure and deterministic:
## the variant of a prop is chosen by the box aspect and a hash of the obstacle id ([method MapMath.hash01]), every random-looking number
## (yaw, scatter spots, clutter) comes from hashes of ids, never from a runtime random generator. Same map + data -> same list.
##
## What you see is what blocks: a `stretch` prop is scaled in x / z / y independently to the obstacle's box (rotated with it) and to its
## `height_m`; a `tile` prop (wall, hedge, rail) repeats whole segments along the long side, each scaled to fit exactly; a tree is scaled
## to <= 1 (never above the obstacle, canopy inside the circle round the box). The props' own meshes lie inside their nominal footprint
## and height (the modellers' contract), so the drawn thing never leaves the obstacle. Dressing (rocks on cliffs, road-side clutter) sits
## only where nothing blocks, no lane, no objective ring and no water is.

## One placed prop: [member prop] is a kit id, [member xf] its world transform (scale included), [member source] the obstacle / ground /
## cliff id it belongs to (`clutter` for the road-side props) and [member role] how it was fitted: `stretch`, `tile`, `scatter`, `deck`,
## `rock` or `clutter`.
class Item:
	extends RefCounted
	var prop: String = ""
	var xf: Transform3D = Transform3D.IDENTITY
	var source: String = ""
	var role: String = ""
	## The nominal footprint circle radius (m, after scaling) of dressing, for the spacing checks.
	var radius: float = 0.0
	## True when the map asked for a village kit prop (a forced `prop` / a dressing entry) that is not in the kit and this item is today's stand-in for it.
	var fallback: bool = false


## A remainder of a village wall / fence span shorter than this share of a segment lengthens the last whole piece (so a piece is at most 1.25 segments); a longer one is a
## shorter piece of its own.
const TILE_EXTEND_REMAINDER_FRAC: float = 0.25
## A remainder under this length (m) is dropped (nothing to draw).
const TILE_MIN_PIECE_M: float = 0.02
## Tolerance (m) when counting whole segments.
const TILE_EPS_M: float = 1.0e-6

## What the view takes from the raw map file besides the obstacles ([method overrides]): the forced kit props, the boxes' frames and the dressing list. Three separate
## things, not one dictionary that shares its keys with obstacle ids. A plain `{obstacle id: prop id}` dictionary is accepted wherever one is expected ([method coerce]).
class Overrides:
	extends RefCounted
	## Obstacle id -> forced kit prop id (`prop` of the map file).
	var props: Dictionary = {}
	## Obstacle id -> `[heading_deg, width, depth]` of every `box` obstacle ([method KitPlan.heading_xf]).
	var frames: Dictionary = {}
	## The map's top-level `dressing` list ([method KitPlan.dressing_items]).
	var dressing: Array = []
	## Obstacle id -> `{prop: String, scale: float, yaw_deg: float, canopy_m: float, crush: String}` of every tree obstacle that carries the round-3 draw data
	## (`breakable.prop` / `scale` / `yaw_deg`, written by the generator so sim and view agree tree for tree; a missing key is a missing entry, the old hashes apply).
	var trees: Dictionary = {}
	## The map's top-level `backdrop_forests` (view-only forest polygons outside the bounds) as `forest` [ObstacleDef]s, drawn with the [ForestPlan] fill; never in the sim.
	var backdrop: Array[ObstacleDef] = []

	## [param v] as an [Overrides]: itself, or a legacy `{obstacle id: prop id}` dictionary (no frames, no dressing).
	static func coerce(v: Variant) -> Overrides:
		if v is Overrides:
			return v
		var o := Overrides.new()
		if v is Dictionary:
			o.props = v
		return o


## Everything the map can contain: [param map_cfg] = `world.json` `map`; [param props] = id -> [KitProp]; [param overrides] = obstacle id
## -> forced prop id (`prop` key of the map file). Returns the items in a stable order (obstacles in file order, then the deck, the cliff
## rocks, the clutter). A `stretch` / `scatter` item per obstacle, `tile` items per segment; an obstacle the kit cannot draw (a look
## without a rule, a polygon with other than 4 points) is not in the list and stays a prism.
static func plan(map: MapDef, map_cfg: Dictionary, props: Dictionary, overrides_in: Variant = {}, stats: Dictionary = {}) -> Array[Item]:
	var overrides := Overrides.coerce(overrides_in)
	var out: Array[Item] = []
	var kit: Dictionary = map_cfg["kit"]
	var centre := (map.bounds_min + map.bounds_max) * 0.5
	var looks: Dictionary = kit["looks"]
	var frames: Dictionary = overrides.frames
	for ob in map.obstacles:
		if ob.terrain == &"cliff" or ob.look == "forest":   # forest parts get their trees below
			continue
		var rule: Dictionary = looks.get(ob.look, {})
		var prop_id := String(overrides.props.get(ob.id, ""))
		var tree_data: Dictionary = overrides.trees.get(ob.id, {})
		if tree_data.is_empty() and ob.tree_prop != "":   # the sim's own copy of the generator's draw data (ObstacleDef), when the raw map was not handed in
			tree_data = tree_data_of(ob)
		if prop_id == "" and tree_data.has("prop") and props.has(String(tree_data["prop"])):
			prop_id = String(tree_data["prop"])   # round 3: the tree the generator picked
		var forced_missing := false
		if prop_id != "" and not props.has(prop_id):
			prop_id = ""   # the forced kit glb is not there (not delivered yet): today's props by the look rule
			forced_missing = true
		if prop_id == "" and not rule.is_empty():
			prop_id = pick_prop(ob, rule, props)
		if prop_id == "" or not props.has(prop_id):
			continue
		if (props[prop_id] as KitProp).fit == "tile":
			var pcfg: Dictionary = (kit["props"] as Dictionary).get(prop_id, {})
			var tiles: Array[Item]
			if (props[prop_id] as KitProp).is_village() and (frames.get(ob.id, []) as Array).size() == 3:   # the village kit: whole segments along the box's own axis
				tiles = village_tile_items(ob, props[prop_id], frames[ob.id], float(pcfg.get("min_thickness_m", 0.0)), float(pcfg.get("max_thickness_m", 0.0)))
			else:
				tiles = tile_items(ob, props[prop_id], centre, float(pcfg.get("min_thickness_m", 0.0)), float(pcfg.get("max_thickness_m", 0.0)))
			for t in tiles:
				t.fallback = forced_missing
			out.append_array(tiles)
			continue
		var it := place_obstacle(ob, props[prop_id], centre, kit, (frames.get(ob.id, []) as Array), forced_missing)
		if it != null:
			it.fallback = forced_missing
			if it.role == "scatter" and tree_data.has("scale"):
				it.xf = tree_data_xf(ob, tree_data)
			out.append(it)
	if looks.has("forest"):
		out.append_array(forest_items(map, looks["forest"], props, overrides.backdrop))
	var deck: Dictionary = kit["deck"]
	for g in map.ground:
		if g.look == String(deck["look"]) and props.has(String(deck["prop"])) and g.poly.points.size() == 4:
			out.append(place_deck(g, props[String(deck["prop"])], deck))
	if bool((kit["cliff_rocks"] as Dictionary)["enabled"]):
		for ob in map.obstacles:
			if ob.terrain == &"cliff":
				out.append_array(cliff_rocks(ob, kit, map_cfg["cliff"], props))
				out.append_array(cliff_dressing(ob, kit, map_cfg["cliff"], props))
	if bool((kit["clutter"] as Dictionary)["enabled"]):
		out.append_array(clutter(map, kit, props))
	var skipped: Array[String] = []
	out.append_array(dressing_items(overrides.dressing, kit, props, skipped))
	stats["skipped"] = skipped   # dressing entries nothing could stand in for (neither the glb, nor a fallback, nor the default piece)
	return out


## The [Overrides] of the raw map data (`data/maps/<id>.json`): `props` = obstacle id -> prop id of the optional view-only `prop` key (forces a kit variant; a glb that is not
## in the kit falls back to the look's rule, placed by the heading with the door on +Z), `frames` = id -> `[heading_deg, width, depth]` of every `box` obstacle (a prop that declares
## its front axis, `front_axis` `+Z`, the village kit, is turned by the map's heading, not by [method fit_box]), `dressing` = the map's view-only `dressing` list. The duel hands
## the object to [method WorldKitView.build] as it is.
static func overrides(map_dict: Dictionary) -> Overrides:
	var out := Overrides.new()
	for o: Variant in map_dict.get("obstacles", []):
		if o is Dictionary and (o as Dictionary).get("prop") is String:
			out.props[o["id"]] = o["prop"]
		if o is Dictionary and (o as Dictionary).get("kind") == "box" and (o as Dictionary).get("size") is Array and (o as Dictionary).has("id"):
			var sz: Array = o["size"]
			out.frames[o["id"]] = [float(o.get("heading_deg", 0.0)), float(sz[0]), float(sz[1])]
	if map_dict.get("dressing") is Array:
		out.dressing = map_dict["dressing"]
	for o: Variant in map_dict.get("obstacles", []):
		if o is Dictionary and (o as Dictionary).get("breakable") is Dictionary and (o as Dictionary).has("id"):
			var b: Dictionary = o["breakable"]
			if String(b.get("kind", "")) == "tree" and b.has("scale"):
				out.trees[o["id"]] = {"prop": String(b.get("prop", "")), "scale": float(b["scale"]), "yaw_deg": float(b.get("yaw_deg", 0.0)),
					"canopy_m": float(b.get("canopy_m", 0.0)), "crush": String(b.get("crush", ""))}
	for bf: Variant in map_dict.get("backdrop_forests", []):
		if bf is Dictionary and (bf as Dictionary).get("points") is Array and (bf as Dictionary).has("id"):
			var ob := MapDef._shape_from({"id": String(bf["id"]), "kind": "poly", "points": bf["points"]})
			ob.look = "forest"
			ob.high = true
			ob.height_m = 10.0
			out.backdrop.append(ob)
	return out


## The draw data of the tree obstacle [param ob] as the sim read it from the map (`prop`, `scale`, `yaw_deg`, `canopy_m`, `crush`).
static func tree_data_of(ob: ObstacleDef) -> Dictionary:
	return {"prop": ob.tree_prop, "scale": ob.tree_scale, "yaw_deg": ob.tree_yaw_deg, "canopy_m": ob.canopy_m, "crush": String(ob.crush_class)}


## The transform of the tree obstacle [param ob] drawn from its map data [param data] (`scale`, `yaw_deg`): at the trunk box's centre, turned about +Y by `yaw_deg`.
static func tree_data_xf(ob: ObstacleDef, data: Dictionary) -> Transform3D:
	var c: Vector2 = MapMath.footprint_circle(ob.poly)["centre"]
	var k := float(data["scale"])
	return Transform3D(Basis(Vector3.UP, deg_to_rad(float(data.get("yaw_deg", 0.0)))).scaled(Vector3(k, k, k)), Vector3(c.x, 0.0, c.y))


# --- choosing the prop ---------------------------------------------------------------------------------------------

## The prop id the look rule [param rule] picks for [param ob]; "" = none (the obstacle stays a prism).
static func pick_prop(ob: ObstacleDef, rule: Dictionary, props: Dictionary) -> String:
	match String(rule["rule"]):
		"stretch", "tile":
			return String(rule["prop"])
		"house":
			if MapMath.hash01(ob.id + "_ruin") < float(rule["ruin_share"]):
				return String(rule["ruin"])
			var ext := box_extents(ob.poly)
			var a := maxf(ext.x, ext.y) / maxf(minf(ext.x, ext.y), 0.001)
			var best := INF
			var misses: Array[float] = []
			var ids: Array = rule["variants"]
			for id: String in ids:
				var fp: Vector2 = (props[id] as KitProp).footprint
				var miss := absf(log(a / (maxf(fp.x, fp.y) / minf(fp.x, fp.y))))
				misses.append(miss)
				best = minf(best, miss)
			var near: Array[String] = []
			for i in ids.size():
				if misses[i] <= best + float(rule["slack"]):
					near.append(ids[i])
			return near[int(MapMath.hash01(ob.id + "_variant") * float(near.size())) % near.size()]
		"barn":
			var e := box_extents(ob.poly)
			var asp := maxf(e.x, e.y) / maxf(minf(e.x, e.y), 0.001)
			return String(rule["narrow"]) if asp > float(rule["narrow_aspect"]) else String(rule["prop"])
		"wall":
			if ob.high:
				return String(rule["high"])
			# a low wall stays a wall: a fence prop is only ever drawn for the look `fence` (an optional `low_alt` + `alt_share` of an old rule is still honoured)
			return String(rule["low_alt"]) if rule.has("low_alt") and MapMath.hash01(ob.id + "_fence") < float(rule.get("alt_share", 0.0)) else String(rule["low"])
		"tree":
			var list: Array = rule["props"]
			return String(list[int(MapMath.hash01(ob.id + "_tree") * float(list.size())) % list.size()])
	return ""


## Side lengths `(a, b)` of the rectangle [param poly] (its first two edges); (0, 0) for fewer than 4 points.
static func box_extents(poly: ConvexPoly) -> Vector2:
	if poly.points.size() < 4:
		return Vector2.ZERO
	return Vector2(poly.points[0].distance_to(poly.points[1]), poly.points[1].distance_to(poly.points[2]))


# --- fitting -------------------------------------------------------------------------------------------------------

## The prop [param prop] on obstacle [param ob] by its fit rule; null when the obstacle is not a 4-point box (it stays a prism). [param frame] = `[heading_deg, width, depth]`
## of the map file box; with it a `+Z` prop is oriented by the heading, and so is an old glb when [param door_front] (it stands in for a kit prop that is not delivered
## yet: its door goes on +Z like the kit's, `kit.door_minus_z` lists the glbs whose door is on -Z).
static func place_obstacle(ob: ObstacleDef, prop: KitProp, centre: Vector2, kit: Dictionary, frame: Array = [], door_front: bool = false) -> Item:
	var it := Item.new()
	it.prop = prop.id
	it.source = ob.id
	match prop.fit:
		"stretch":
			if ob.poly.points.size() != 4:
				return null
			it.role = "stretch"
			if (prop.is_village() or door_front) and frame.size() == 3:   # the village kit: facade on local +Z, the map's own heading orients it (see [method heading_xf])
				it.xf = heading_xf(ob.poly.centroid, float(frame[0]), float(frame[1]), float(frame[2]), prop, ob.height_m)
				if door_front and (kit.get("door_minus_z", []) as Array).has(prop.id):   # an old glb standing in for a kit prop (door_front): its door is on -Z, turn it round
					it.xf.basis = it.xf.basis * Basis(Vector3.UP, PI)
				return it
			var fit := fit_box(ob.poly, prop.footprint, centre, float(kit["orient_slack"]))
			it.xf = stretch_xf(fit["centre"], fit["xdir"], fit["front"], float(fit["ext_x"]) / prop.footprint.x,
				ob.height_m / prop.height, float(fit["ext_z"]) / prop.footprint.y)
		"tile":
			return null   # tiles come from [method tile_items]
		_:
			it.role = "scatter"
			it.xf = scatter_xf(ob, prop, kit)
	return it


## The transform of a prop whose facade is on local +Z on a box of the map file: model +X along the box's right axis (`size[0]`, [param width]), model -Z along the
## box's forward axis `SimMath.dir(heading)` (`size[1]`, [param depth]), so the facade (+Z) faces the opposite way: south at heading 0, west at 90, north at 180, east
## at 270 (-90). Scaled per axis to the box and to [param height].
static func heading_xf(centre: Vector2, heading_deg: float, width: float, depth: float, prop: KitProp, height: float) -> Transform3D:
	var h := deg_to_rad(heading_deg)
	return stretch_xf(centre, SimMath.right(h), SimMath.dir(h), width / prop.footprint.x, height / prop.height, depth / prop.footprint.y)


## The view-only `dressing` of the map file (`[{id, prop, center: [x, z], heading_deg, size?: [w, d]}]`: wells, carts, troughs, woodpiles, a washing line): never a collider, no
## obstacle. The prop is the kit glb `prop` when it is loaded (the village kit); otherwise `kit.dressing.fallback.<prop>` = `{prop, scale}` or `{pieces: [{prop, offset,
## yaw_deg, scale}]}` (existing pieces of a similar role: a well becomes a short ring of low stone wall pieces), else `kit.dressing.default`. A prop with `front_axis` `+Z` is turned by the heading (and fitted to `size` when given), any other
## one is rotated by the heading and scaled uniformly (`fit_frac`: its footprint fills `size`).
static func dressing_items(list: Array, kit: Dictionary, props: Dictionary, skipped: Array[String] = []) -> Array[Item]:
	var out: Array[Item] = []
	var cfg: Dictionary = kit.get("dressing", {})
	for e: Variant in list:
		if not (e is Dictionary) or not (e as Dictionary).has("center"):
			continue
		var d: Dictionary = e
		var prop_id := String(d.get("prop", ""))
		var c: Array = d["center"]
		var centre := Vector2(float(c[0]), float(c[1]))
		var heading := float(d.get("heading_deg", 0.0))
		if props.has(prop_id):
			var prop: KitProp = props[prop_id]
			var it := Item.new()
			it.prop = prop_id
			it.source = String(d.get("id", "dressing"))
			it.role = "dressing"
			it.radius = 0.5 * prop.footprint.length()
			if prop.is_village():
				var sz: Array = d.get("size", [prop.footprint.x, prop.footprint.y])
				it.xf = heading_xf(centre, heading, float(sz[0]), float(sz[1]), prop, prop.height * float(sz[0]) / prop.footprint.x)
			else:
				it.xf = Transform3D(Basis(Vector3.UP, -deg_to_rad(heading)), Vector3(centre.x, 0.0, centre.y))
			out.append(it)
			continue
		# not delivered: the fallback of the table, one scaled piece or `pieces` (a small built structure from several existing ones), else the default piece
		var fb: Dictionary = (cfg.get("fallback", {}) as Dictionary).get(prop_id, {"prop": cfg.get("default", ""), "scale": 1.0})
		var pieces: Array = fb["pieces"] if fb.has("pieces") else [{"prop": fb.get("prop", ""), "offset": [0.0, 0.0], "yaw_deg": 0.0, "scale": [fb.get("scale", 1.0), fb.get("scale", 1.0), fb.get("scale", 1.0)]}]
		var rot := Basis(Vector3.UP, -deg_to_rad(heading))
		var placed := 0
		for piece: Dictionary in pieces:
			var pid := String(piece["prop"])
			if pid == "" or not props.has(pid):
				continue
			placed += 1
			var off: Array = piece["offset"]
			var sc: Array = piece["scale"]
			var it2 := Item.new()
			it2.prop = pid
			it2.source = String(d.get("id", "dressing"))
			it2.role = "dressing"
			it2.fallback = true
			it2.radius = 0.5 * (props[pid] as KitProp).footprint.length() * float(sc[0])
			var at := rot * Vector3(float(off[0]), 0.0, float(off[1]))
			it2.xf = Transform3D(rot * Basis(Vector3.UP, -deg_to_rad(float(piece["yaw_deg"]))) * Basis.from_scale(Vector3(float(sc[0]), float(sc[1]), float(sc[2]))),
				Vector3(centre.x + at.x, 0.0, centre.y + at.z))
			out.append(it2)
		if placed == 0:
			skipped.append(String(d.get("id", prop_id)))   # nothing to draw for it: counted, not silently dropped
	return out


## The tiles of a village kit wall / fence on the box of the map file ([param frame] = `[heading_deg, width, depth]`): whole `segment_m` pieces along the box's right axis; only
## the last piece is fitted: a remainder under [constant TILE_EXTEND_REMAINDER_FRAC] of a segment lengthens it (at most 1.25 segments), a bigger one is a shorter piece of its own. The depth is the box's, capped
## to `max_thickness_m` (a fence is never plank-like) and at least `min_thickness_m`; the height is the box's `height_m`; the run stays centred in its box.
static func village_tile_items(ob: ObstacleDef, prop: KitProp, frame: Array, min_thickness_m: float = 0.0, max_thickness_m: float = 0.0) -> Array[Item]:
	var out: Array[Item] = []
	var h := deg_to_rad(float(frame[0]))
	var right := SimMath.right(h)
	var forward := SimMath.dir(h)
	var length := float(frame[1])
	var thick := maxf(float(frame[2]), min_thickness_m)
	if max_thickness_m > 0.0:
		thick = minf(thick, max_thickness_m)
	var seg := prop.segment_m if prop.segment_m > 0.0 else prop.footprint.x
	var lens: Array[float] = []
	var n_full := int(floor(length / seg + TILE_EPS_M))
	for i in n_full:
		lens.append(seg)
	var rem := length - float(n_full) * seg
	if n_full == 0:
		lens.append(length)
	elif rem < TILE_EXTEND_REMAINDER_FRAC * seg:
		lens[n_full - 1] += rem
	elif rem > TILE_MIN_PIECE_M:
		lens.append(rem)
	var at := -length * 0.5
	for l in lens:
		var it := Item.new()
		it.prop = prop.id
		it.source = ob.id
		it.role = "tile"
		var c := ob.poly.centroid + right * (at + l * 0.5)
		it.xf = stretch_xf(c, right, forward, l / prop.footprint.x, ob.height_m / prop.height, thick / prop.footprint.y)
		out.append(it)
		at += l
	return out


## `[Item]` of the segments of a tile prop on [param ob]: whole segments along the long side, each scaled to fit exactly.
static func tile_items(ob: ObstacleDef, prop: KitProp, centre: Vector2, min_thickness_m: float = 0.0, max_thickness_m: float = 0.0) -> Array[Item]:
	var out: Array[Item] = []
	if ob.poly.points.size() != 4:
		return out
	var c := ob.poly.points
	var u := c[1] - c[0]
	var v := c[2] - c[1]
	var along: Vector2 = u.normalized() if u.length() >= v.length() else v.normalized()
	var length := maxf(u.length(), v.length())
	var thick := maxf(minf(u.length(), v.length()), min_thickness_m)   # a thin fence is drawn at least this thick (`kit.props.<id>.min_thickness_m`): readable at the play camera
	if max_thickness_m > 0.0:
		thick = minf(thick, max_thickness_m)   # and never thicker than `max_thickness_m` whatever the box depth (no plank-like posts); the run stays centred in its box
	var front := Vector2(along.y, -along.x)   # model -Z for X = along
	if front.dot(centre - ob.poly.centroid) < 0.0:
		along = -along
	var n := maxi(int(round(length / prop.segment_m)), 1)
	var seg := length / float(n)
	var sx := seg / prop.footprint.x
	var sz := thick / prop.footprint.y
	var sy := ob.height_m / prop.height
	for i in n:
		var p := ob.poly.centroid + along * (-length * 0.5 + (float(i) + 0.5) * seg)
		var it := Item.new()
		it.prop = prop.id
		it.source = ob.id
		it.role = "tile"
		it.xf = Transform3D(Basis(Vector3(along.x, 0.0, along.y) * sx, Vector3(0.0, sy, 0.0), Vector3(-along.y, 0.0, along.x) * sz),
			Vector3(p.x, 0.0, p.y))
		out.append(it)
	return out


## Orientation and extents of a 4-point box for a model of footprint [param fp]: `{centre, front, xdir, ext_x, ext_z}` where `front` is the
## world direction the model's -Z looks along (chosen like [method MapMath.structure_fit]: nearest aspect, facing [param face_toward]),
## `xdir` the model's +X, `ext_x` / `ext_z` the box's lengths along them.
static func fit_box(poly: ConvexPoly, fp: Vector2, face_toward: Vector2, slack: float) -> Dictionary:
	var fit := MapMath.structure_fit(poly.points, fp, face_toward, slack)
	var f := SimMath.dir(float(fit["heading"]))
	var xdir := Vector2(-f.y, f.x)
	var lo_x := INF
	var hi_x := -INF
	var lo_z := INF
	var hi_z := -INF
	for p in poly.points:
		lo_x = minf(lo_x, p.dot(xdir))
		hi_x = maxf(hi_x, p.dot(xdir))
		lo_z = minf(lo_z, p.dot(f))
		hi_z = maxf(hi_z, p.dot(f))
	return {"centre": poly.centroid, "front": f, "xdir": xdir, "ext_x": hi_x - lo_x, "ext_z": hi_z - lo_z}


## The transform that puts a model on [param centre] with its +X along [param xdir], its -Z along [param front] and the given axis scales.
static func stretch_xf(centre: Vector2, xdir: Vector2, front: Vector2, sx: float, sy: float, sz: float, y0: float = 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3(xdir.x, 0.0, xdir.y) * sx, Vector3(0.0, sy, 0.0), Vector3(-front.x, 0.0, -front.y) * sz),
		Vector3(centre.x, y0, centre.y))


## The kit trees of every `forest` obstacle of [param map] ([ForestPlan] decides where): [param rule] = `kit.looks.forest` (`props` = the
## prop ids a tree is picked from by its hash). Role `forest`, source = the part's obstacle id; a prop the kit does not have is skipped.
static func forest_items(map: MapDef, rule: Dictionary, props: Dictionary, backdrop: Array[ObstacleDef] = []) -> Array[Item]:
	var out: Array[Item] = []
	var list: Array = rule["props"]
	var parts: Array[ObstacleDef] = map.obstacles
	if not backdrop.is_empty():   # view-only forest outside the bounds (`backdrop_forests`): the same fill, never in the sim
		parts = map.obstacles.duplicate()
		parts.append_array(backdrop)
	for t in ForestPlan.plan(map.id, parts, rule):
		var prop: KitProp = props.get(String(list[int(t.pick * float(list.size())) % list.size()]))
		if prop == null:
			continue
		var s := ForestPlan.scale_of(t, rule)
		var it := Item.new()
		it.prop = prop.id
		it.source = t.source
		it.role = "forest"
		it.radius = prop.canopy_radius_m * s
		it.xf = Transform3D(Basis(Vector3.UP, t.yaw).scaled(Vector3(s, s, s)), Vector3(t.pos.x, 0.0, t.pos.y))
		out.append(it)
	return out


## A `scatter` prop (a tree) on the obstacle: at the centre, a seeded yaw. With `kit.looks.tree.scale_from` `fixed` the scale is the kit's own
## (`scale_min` .. `scale_max` by hash: a tree is drawn at its real size, whatever the box: the 2 x 2 m hit box of a lone tree is the trunk,
## the canopy overhangs); without it uniform scale <= 1 so it never stands above the obstacle and its canopy stays inside the circle round the box.
static func scatter_xf(ob: ObstacleDef, prop: KitProp, kit: Dictionary) -> Transform3D:
	var fc := MapMath.footprint_circle(ob.poly)
	var tree_rule: Dictionary = kit["looks"].get("tree", {})
	if String(tree_rule.get("scale_from", "obstacle")) == "fixed":
		var k := lerpf(float(tree_rule["scale_min"]), float(tree_rule.get("scale_max", 1.0)), MapMath.hash01(ob.id + "_size"))
		var c0: Vector2 = fc["centre"]
		return Transform3D(Basis(Vector3.UP, MapMath.hash01(ob.id + "_yaw") * TAU).scaled(Vector3(k, k, k)), Vector3(c0.x, 0.0, c0.y))
	var circ := 0.0
	for p in ob.poly.points:
		circ = maxf(circ, p.distance_to(ob.poly.centroid))
	var s := minf(1.0, ob.height_m / prop.height)
	var reach := maxf(prop.canopy_radius_m, 0.5 * prop.footprint.length())
	if reach > 0.0 and circ > 0.0:
		s = minf(s, circ / reach)
	var lo := float((kit["looks"].get("tree", {}) as Dictionary).get("scale_min", 1.0))
	s *= lerpf(lo, 1.0, MapMath.hash01(ob.id + "_size"))
	var yaw := MapMath.hash01(ob.id + "_yaw") * TAU
	var c: Vector2 = fc["centre"]
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)), Vector3(c.x, 0.0, c.y))


## The bridge deck stretched to the `bridge` decal [param g] (long side along X) plus [param deck]`.extra_width_m` across (the rails).
static func place_deck(g: ObstacleDef, prop: KitProp, deck: Dictionary) -> Item:
	var c := g.poly.points
	var u := c[1] - c[0]
	var v := c[2] - c[1]
	var long_dir: Vector2 = u.normalized() if u.length() >= v.length() else v.normalized()
	if long_dir.x < 0.0 or (is_zero_approx(long_dir.x) and long_dir.y < 0.0):
		long_dir = -long_dir
	var length := maxf(u.length(), v.length())
	var width := minf(u.length(), v.length()) + float(deck["extra_width_m"])
	var it := Item.new()
	it.prop = prop.id
	it.source = g.id
	it.role = "deck"
	var front := Vector2(long_dir.y, -long_dir.x)   # model -Z for X = long_dir
	it.xf = stretch_xf(g.poly.centroid, long_dir, front, length / prop.footprint.x, float(deck["y_scale"]), width / prop.footprint.y)
	return it


# --- dressing: rocks on the cliffs ---------------------------------------------------------------------------------

## A few rock outcrops standing on top of the cliff [param ob], sunk into it, inside its footprint (the footprint of the rock plus the
## cliff's inward noise from the edge). Seeded by the cliff id.
static func cliff_rocks(ob: ObstacleDef, kit: Dictionary, cliff_cfg: Dictionary, props: Dictionary) -> Array[Item]:
	var out: Array[Item] = []
	var cfg: Dictionary = kit["cliff_rocks"]
	var area := polygon_area(ob.poly)
	var want := clampi(int(round(area / float(cfg["area_per_rock_m2"]))), int(cfg["min"]), int(cfg["max"]))
	var list: Array = cfg["props"]
	var noise := CliffMesh._noise_for(ob)
	var margin := minf(float(cliff_cfg["inset_max_m"]), float(cliff_cfg["inset_inner_frac"]) * CliffMesh._inner_radius(ob.poly)) + float(cfg["edge_margin_m"])   # the worn edge of this cliff
	var sink := float(cfg["sink_frac"])
	for k in want:
		var pick := int(MapMath.hash01("%s_rock%d" % [ob.id, k]) * float(list.size())) % list.size()
		for t in list.size():   # the picked variant, else the next smaller / larger that fits
			var prop: KitProp = props.get(String(list[(pick + t) % list.size()]))
			if prop == null:
				continue
			var s := minf(1.0, float(cfg["max_above_m"]) / ((1.0 - sink) * prop.height))
			if s < float(cfg["scale_min"]):
				continue
			var reach := 0.5 * prop.footprint.length() * s
			var found := false
			for a in int(cfg["attempts"]):
				var key := "%s_rock%d_%d_%d" % [ob.id, k, t, a]
				var p := Vector2(lerpf(ob.poly.min_pt.x, ob.poly.max_pt.x, MapMath.hash01(key + "x")),
					lerpf(ob.poly.min_pt.y, ob.poly.max_pt.y, MapMath.hash01(key + "z")))
				if _inside_by(ob.poly, p, reach + margin) < 0.0 or _crowded(out, p, reach, float(cfg["spacing_m"])):
					continue
				var yaw := MapMath.hash01(key + "y") * TAU
				var top := CliffMesh.top_y(ob, cliff_cfg, p, noise)
				var it := Item.new()
				it.prop = prop.id
				it.source = ob.id
				it.role = "rock"
				it.radius = reach
				it.xf = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)), Vector3(p.x, top - sink * prop.height * s, p.y))
				out.append(it)
				found = true
				break
			if found:
				break
	return out


## Look-study dressing of the cliff [param ob]: `kit.cliff_rocks.groups` (absent / empty = none), each group `{mode, props, ...}`:
## `foot` = small rocks hugging the wall at the foot, sunk (`per_100m` of the outline), `rim` = props standing a little inside the rim of the top
## (`per_100m`, `inward_m`), `clump` = clusters on the top (`per_1000m2`, `clump_min` .. `clump_max` members within `clump_r_m`). Common keys:
## `scale_min` / `scale_max` (by hash), `squash` (height factor: a flat bush from a tree), `sink_frac`, `spacing_m`, `reach_frac` (foot: how far
## inside the polygon edge the centre sits, as a share of the prop's reach). Seeded by the cliff id; props never leave the footprint.
static func cliff_dressing(ob: ObstacleDef, kit: Dictionary, cliff_cfg: Dictionary, props: Dictionary) -> Array[Item]:
	var out: Array[Item] = []
	var groups: Array = (kit["cliff_rocks"] as Dictionary).get("groups", [])
	if groups.is_empty():
		return out
	var noise := CliffMesh._noise_for(ob)
	var poly := ob.poly
	var n := poly.points.size()
	var perim := 0.0
	for e in n:
		perim += poly.points[e].distance_to(poly.points[(e + 1) % n])
	var cap := minf(float(cliff_cfg["inset_max_m"]), float(cliff_cfg["inset_inner_frac"]) * CliffMesh._inner_radius(poly))
	for gi in groups.size():
		var g: Dictionary = groups[gi]
		var list: Array = g["props"]
		var mode := String(g["mode"])
		var sink := float(g.get("sink_frac", 0.3))
		var squash := float(g.get("squash", 1.0))
		var spacing := float(g.get("spacing_m", 1.0))
		var count := 0
		if mode == "clump":
			count = int(round(polygon_area(poly) / 1000.0 * float(g["per_1000m2"])))
		else:
			count = int(round(perim / 100.0 * float(g["per_100m"])))
		for k in count:
			var key := "%s_g%d_%d" % [ob.id, gi, k]
			var members := 1
			var centre := Vector2.ZERO
			var clump_r := float(g.get("clump_r_m", 0.0))
			var dir_in := Vector2.ZERO
			var inset := 0.0
			if mode == "clump":
				members = int(g["clump_min"]) + int(CliffMesh.mix01(key + "n") * float(int(g["clump_max"]) - int(g["clump_min"]) + 1))
				centre = Vector2(lerpf(poly.min_pt.x, poly.max_pt.x, CliffMesh.mix01(key + "x")), lerpf(poly.min_pt.y, poly.max_pt.y, CliffMesh.mix01(key + "z")))
			else:
				var at := CliffMesh.mix01(key + "e") * perim
				var e := 0
				while e < n - 1 and at > poly.points[e].distance_to(poly.points[(e + 1) % n]):
					at -= poly.points[e].distance_to(poly.points[(e + 1) % n])
					e += 1
				var t := clampf(at / maxf(poly.points[e].distance_to(poly.points[(e + 1) % n]), 0.001), 0.08, 0.92)
				centre = poly.points[e].lerp(poly.points[(e + 1) % n], t)
				dir_in = CliffMesh.column_dir(poly, cliff_cfg, e, t)
				if mode == "rim":
					inset = CliffMesh.rim_inset_at(ob, cliff_cfg, noise, centre, e, t) + float(g.get("inward_m", 1.0))
			for m in members:
				var mkey := "%s_%d" % [key, m]
				var prop: KitProp = props.get(String(list[int(CliffMesh.mix01(mkey + "p") * float(list.size())) % list.size()]))
				if prop == null:
					continue
				var s := lerpf(float(g["scale_min"]), float(g["scale_max"]), CliffMesh.mix01(mkey + "s"))
				var reach := 0.5 * prop.footprint.length() * s
				var p := centre
				if mode == "clump":
					var a := CliffMesh.mix01(mkey + "a") * TAU
					var r := clump_r * sqrt(CliffMesh.mix01(mkey + "r"))
					p = centre + Vector2(cos(a), sin(a)) * r
					if _inside_by(poly, p, reach + cap + float(g.get("edge_margin_m", 0.5))) < 0.0:
						continue
				elif mode == "rim":
					p = centre + dir_in * (inset + reach * float(g.get("reach_frac", 0.3)))
					if _inside_by(poly, p, reach * 0.5) < 0.0:
						continue
				else:
					p = centre + dir_in * (reach * float(g.get("reach_frac", 0.8)))
				if _crowded(out, p, reach, spacing):
					continue
				var ground := 0.0 if mode == "foot" else CliffMesh.top_y(ob, cliff_cfg, p, noise)
				var it := Item.new()
				it.prop = prop.id
				it.source = ob.id
				it.role = "rock"
				it.radius = reach
				var yaw := CliffMesh.mix01(mkey + "y") * TAU
				it.xf = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s * squash, s)), Vector3(p.x, ground - sink * prop.height * s * squash, p.y))
				out.append(it)
	return out


## Distance (m) the point [param p] lies inside the convex [param poly] counted from the nearest edge, minus [param need]: >= 0 when it is
## at least [param need] m inside.
static func _inside_by(poly: ConvexPoly, p: Vector2, need: float) -> float:
	var d := INF
	for e in poly.points.size():
		d = minf(d, -(p - poly.points[e]).dot(poly.normals[e]))
	return d - need


static func _crowded(items: Array[Item], p: Vector2, r: float, spacing: float) -> bool:
	for it in items:
		if Vector2(it.xf.origin.x, it.xf.origin.z).distance_to(p) < r + it.radius + spacing:
			return true
	return false


## Area of a convex polygon (m2).
static func polygon_area(poly: ConvexPoly) -> float:
	var a := 0.0
	var n := poly.points.size()
	for i in n:
		var p := poly.points[i]
		var q := poly.points[(i + 1) % n]
		a += p.x * q.y - q.x * p.y
	return absf(a) * 0.5


# --- dressing: road-side clutter -----------------------------------------------------------------------------------

## Where nothing may stand: obstacles, cliffs, water, the ford and the bridge decals, objective rings, lane strips, the start seats and the
## map edge, each with a margin from `kit.clutter.margins`.
class Free:
	extends RefCounted
	var map: MapDef
	var m: Dictionary
	var decals: Array[ObstacleDef] = []
	## Road-like ground decals ([member decal_margins] has their look): no clutter on them or in their verge. `[poly, margin_m]` pairs.
	var avoid: Array = []

	## True when a circle of [param r] metres at [param p] touches none of them.
	func clear(p: Vector2, r: float) -> bool:
		var edge := float(m["edge_m"]) + r
		if p.x < map.bounds_min.x + edge or p.x > map.bounds_max.x - edge or p.y < map.bounds_min.y + edge or p.y > map.bounds_max.y - edge:
			return false
		var om := float(m["obstacle_m"]) + r
		for ob in map.obstacles:
			if _out(ob.poly, p) < om:
				return false
		for w in map.water:
			if _out(w.poly, p) < om:
				return false
		for g in decals:
			if _out(g.poly, p) < om:
				return false
		for a: Array in avoid:
			if _out(a[0], p) < float(a[1]) + r:
				return false
		for o in map.objectives:
			if o.pos.distance_to(p) < o.radius_m + float(m["ring_m"]) + r:
				return false
		for lane in map.lanes:
			if _lane_dist(lane.points, p) < lane.width_m * 0.5 + float(m["lane_m"]) + r:
				return false
		for scenario: String in map.starts:
			for seat: Dictionary in map.starts[scenario]:
				if (seat["pos"] as Vector2).distance_to(p) < float(m["start_m"]) + r:
					return false
		return true

	## Lower bound of the distance from [param p] to the convex polygon (negative inside).
	static func _out(poly: ConvexPoly, p: Vector2) -> float:
		var d := -INF
		for e in poly.points.size():
			d = maxf(d, (p - poly.points[e]).dot(poly.normals[e]))
		return d

	static func _lane_dist(pts: PackedVector2Array, p: Vector2) -> float:
		var best := INF
		for i in range(1, pts.size()):
			var a := pts[i - 1]
			var seg := pts[i] - a
			var t := clampf((p - a).dot(seg) / maxf(seg.length_squared(), 1.0e-9), 0.0, 1.0)
			best = minf(best, p.distance_to(a + seg * t))
		return best


## A [Free] for [param map] with the margins of [param kit]`.clutter`.
static func free_space(map: MapDef, kit: Dictionary) -> Free:
	var f := Free.new()
	f.map = map
	f.m = (kit["clutter"] as Dictionary)["margins"]
	for g in map.ground:   # fords and the bridge deck are no place for a crate
		if g.look == "ford" or g.look == "bridge":
			f.decals.append(g)
	var avoid_looks: Dictionary = (kit["clutter"] as Dictionary).get("avoid_decals", {})   # B378 / B379: nothing on a road, street or path or in its verge
	for g in map.ground:
		if avoid_looks.has(g.look):
			f.avoid.append([g.poly, float(avoid_looks[g.look])])
	return f


## The road-side clutter of the map: poles along the lanes, crates / hay / drums / a cart near depots, villages and some buildings.
## Sparse, seeded by the map id, only on free ground ([Free]).
static func clutter(map: MapDef, kit: Dictionary, props: Dictionary) -> Array[Item]:
	var out: Array[Item] = []
	var cfg: Dictionary = kit["clutter"]
	var free := free_space(map, kit)
	var spacing := float(cfg["spacing_m"])
	var pole_id := String(cfg["pole"])
	if props.has(pole_id):
		var pole: KitProp = props[pole_id]
		var pr := 0.5 * pole.footprint.length()
		for lane in map.lanes:
			var total := MapMath.polyline_length(lane.points)
			for i in int(total / float(cfg["pole_spacing_m"])):
				var key := "%s_%s_pole%d" % [map.id, lane.id, i]
				if MapMath.hash01(key + "c") > float(cfg["pole_chance"]):
					continue
				var at := MapMath.along(lane.points, (float(i) + 0.5) * float(cfg["pole_spacing_m"]))
				var dir: Vector2 = at["dir"]
				var side := 1.0 if MapMath.hash01(key + "s") < 0.5 else -1.0
				var p: Vector2 = (at["pos"] as Vector2) + Vector2(dir.y, -dir.x) * side * (lane.width_m * 0.5 + float(cfg["pole_offset_m"]))
				if free.clear(p, pr) and not _crowded(out, p, pr, spacing):
					out.append(_clutter_item(pole, p, atan2(-dir.y, dir.x), pr))
	for anchor: Dictionary in _anchors(map, cfg):
		var ids: Array = cfg["props"][anchor["kind"]]
		for k in int(anchor["count"]):
			for a in int(cfg["attempts"]):
				var key := "%s_%s_%d_%d" % [map.id, anchor["id"], k, a]
				var prop: KitProp = props.get(String(ids[int(MapMath.hash01(key + "p") * float(ids.size())) % ids.size()]))
				if prop == null:
					continue
				var ang := MapMath.hash01(key + "a") * TAU
				var rad: float = lerpf(float(anchor["r_in"]), float(anchor["r_out"]), MapMath.hash01(key + "r"))
				var p: Vector2 = (anchor["pos"] as Vector2) + Vector2.from_angle(ang) * rad
				var r := 0.5 * prop.footprint.length()
				if anchor.has("poly"):
					p = _point_in(anchor["poly"], key)
				if anchor.has("band"):   # yard life stands along the edge of its court (inside it), not in the middle
					var depth := -Free._out(anchor["poly"], p)
					var band: Array = anchor["band"]
					if depth < float(band[0]) + r or depth > float(band[1]) + r:
						continue
				if free.clear(p, r) and not _crowded(out, p, r, spacing):
					out.append(_clutter_item(prop, p, MapMath.hash01(key + "y") * TAU, r))
					break
	return out


static func _clutter_item(prop: KitProp, p: Vector2, yaw: float, r: float) -> Item:
	var it := Item.new()
	it.prop = prop.id
	it.source = "clutter"
	it.role = "clutter"
	it.radius = r
	it.xf = Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, 0.0, p.y))
	return it


## A seeded point inside the box of [param poly].
static func _point_in(poly: ConvexPoly, key: String) -> Vector2:
	return Vector2(lerpf(poly.min_pt.x, poly.max_pt.x, MapMath.hash01(key + "px")), lerpf(poly.min_pt.y, poly.max_pt.y, MapMath.hash01(key + "pz")))


## The places clutter hangs around: `{id, kind, pos, r_in, r_out, count, poly?}`.
static func _anchors(map: MapDef, cfg: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var kinds: Array = cfg["objective_kinds"]
	for o in map.objectives:
		if kinds.has(String(o.kind)):
			out.append({"id": o.id, "kind": "depot", "pos": o.pos, "r_in": o.radius_m + float(cfg["margins"]["ring_m"]) + 1.0,
				"r_out": o.radius_m + float(cfg["margins"]["ring_m"]) + 1.0 + float(cfg["depot_spread_m"]), "count": int(cfg["depot_count"])})
	for g in map.ground:
		if g.look == "village":
			var n := int(round(polygon_area(g.poly) / 1000.0 * float(cfg["village_per_1000m2"])))
			out.append({"id": g.id, "kind": "village", "pos": g.poly.centroid, "r_in": 0.0, "r_out": 0.0, "count": n, "poly": g.poly})
	for g in map.ground:
		if g.look == "yard":
			var n := clampi(int(round(polygon_area(g.poly) / 100.0 * float(cfg.get("yard_per_100m2", 0.0)))), 0, int(cfg.get("yard_max", 0)))
			if n > 0:
				out.append({"id": g.id, "kind": "yard", "pos": g.poly.centroid, "r_in": 0.0, "r_out": 0.0, "count": n, "poly": g.poly,
					"band": cfg["yard_band_m"]})
	for ob in map.obstacles:
		if (ob.look == "house" or ob.look == "barn") and MapMath.hash01(map.id + ob.id + "_clutter") < float(cfg["house_chance"]):
			var circ := 0.0
			for p in ob.poly.points:
				circ = maxf(circ, p.distance_to(ob.poly.centroid))
			out.append({"id": ob.id, "kind": "house", "pos": ob.poly.centroid, "r_in": circ + 1.5, "r_out": circ + 1.5 + float(cfg["house_spread_m"]), "count": 1})
	return out

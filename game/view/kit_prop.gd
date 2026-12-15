class_name KitProp
extends RefCounted
## What the view needs to know about one prop of the world kit (`assets/models/world/<id>.glb`, contract: assets/source/world/README.md):
## the nominal footprint / height / fit rule read from the glb root extras (never hard-coded) and its mesh parts (`Body`, `Trunk`,
## `Canopy`, `TeamMarker`, hidden `Wreck`) with their transform relative to the prop origin (centre of the footprint on the ground,
## front = -Z, X = width). Loaded once per id ([method load_prop]) and cached.

## The prop id (= the glb name).
var id: String = ""
## Nominal footprint (x width, z depth) in metres.
var footprint: Vector2 = Vector2.ONE
## Nominal height in metres.
var height: float = 1.0
## `stretch`, `tile` or `scatter`.
var fit: String = "scatter"
## `high`, `low` or `none`.
var blocks: String = "none"
## Tile props: length along X that one piece covers.
var segment_m: float = 0.0
## True for a village kit prop: it declares its facade on local `+Z` (`front_axis`), so the map's `heading_deg` orients it ([method KitPlan.heading_xf]) and its walls / fences
## tile whole segments. The old kit's glbs say `-Z`.
func is_village() -> bool:
	return front_axis == "+Z"


## The side of the glb the main facade (door) is on: `-Z` (the default and what the old kit's extras say, whatever the model really shows: the 78e0f7f
## buildings have it on +Z, see design/specs/art_style.md) or `+Z` (`front_axis` of the village kit glbs: the map's heading orients them, [method KitPlan.heading_xf]).
var front_axis: String = "-Z"
## The broken-state glb ids the glb names in its extras (`broken`: an id, or an array of ids); the manifest's entry wins ([VillageKit]).
var broken_ids: Array[String] = []
## Trees: radius of the canopy from the centre (it may overhang the box, inside the circumscribed circle).
var canopy_radius_m: float = 0.0
## Parts: `{name: String, mesh: Mesh, xform: Transform3D, visible: bool}`; a part of the glb that is hidden on import (Wreck) has `visible` false.
var parts: Array[Dictionary] = []
## The PackedScene (structures instance it whole).
var scene: PackedScene = null
## A building with animation nodes (`roof*` / `beam*` parts next to `Body`, the town kit and the breakable village houses) is drawn **intact as one merged mesh** (all its parts of one
## material baked into a single surface): its MultiMesh batch costs one group per cell, as a one-part building did, and the separate parts are only spawned when a break animation
## plays ([method WorldKitView.spawn_prop] uses [member parts]). Empty for every other prop (then [method static_parts] is [member parts]).
var _static_parts: Array[Dictionary] = []

static var _cache: Dictionary = {}


## The prop [param id] from [param dir] (`res://.../`); null when the file is missing or has no extras. Cached.
static func load_prop(dir: String, id: String) -> KitProp:
	var path := dir + id + ".glb"
	if _cache.has(path):
		return _cache[path]
	var out: KitProp = null
	if ResourceLoader.exists(path):
		out = _read(path, id)
	_cache[path] = out
	return out


## Forgets the cache (tests that re-import).
static func clear_cache() -> void:
	_cache.clear()


static func _read(path: String, id: String) -> KitProp:
	var ps := load(path) as PackedScene
	if ps == null:
		return null
	var root := ps.instantiate() as Node3D
	var holder: Node = _extras_node(root)
	if holder == null:
		root.free()
		return null
	var ex: Dictionary = holder.get_meta("extras")
	var p := KitProp.new()
	p.id = id
	p.scene = ps
	var fp: Array = ex["footprint_m"]
	p.footprint = Vector2(float(fp[0]), float(fp[1]))
	p.height = float(ex["height_m"])
	p.fit = String(ex.get("fit", "scatter"))
	p.blocks = String(ex.get("blocks", "none"))
	p.segment_m = float(ex.get("segment_m", 0.0))
	p.canopy_radius_m = float(ex.get("canopy_radius_m", 0.0))
	p.front_axis = String(ex.get("front_axis", "-Z"))
	var br: Variant = ex.get("broken", [])
	if br is String:
		p.broken_ids.append(br)
	elif br is Array:
		for b: Variant in br:
			p.broken_ids.append(String(b))
	_collect(root, holder, p)
	p._static_parts = _merge_anim_parts(p)
	root.free()
	return p


## The one merged part of a building with animation nodes (see [member _static_parts]); `[]` when the prop has none, its parts do not share one material or it is one part already.
static func _merge_anim_parts(p: KitProp) -> Array[Dictionary]:
	var vis: Array[Dictionary] = []
	var anim := false
	for d in p.parts:
		if bool(d["visible"]):
			vis.append(d)
			var n := String(d["name"]).to_lower()
			anim = anim or n.begins_with("roof") or n.begins_with("beam")
	if not anim or vis.size() < 2:
		return []
	var mat: Material = null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for d in vis:
		var mesh: Mesh = d["mesh"]
		for s in mesh.get_surface_count():
			var m := mesh.surface_get_material(s)
			if mat == null:
				mat = m
			elif m != mat:
				return []
			st.append_from(mesh, s, d["xform"])
	st.set_material(mat)
	var merged := st.commit()
	if merged == null or merged.get_surface_count() == 0:
		return []
	return [{"name": "Body", "mesh": merged, "xform": Transform3D.IDENTITY, "visible": true}]


## The parts the **static** (intact) draw uses: one merged mesh for a building with animation nodes, else [member parts].
func static_parts() -> Array[Dictionary]:
	return _static_parts if not _static_parts.is_empty() else parts


## The static part named [param part_name] (`{}` when none).
func static_part(part_name: String) -> Dictionary:
	for d in static_parts():
		if d["name"] == part_name:
			return d
	return {}


static func _extras_node(n: Node) -> Node:
	if n.has_meta("extras"):
		return n
	for c in n.get_children():
		var f := _extras_node(c)
		if f != null:
			return f
	return null


static func _collect(n: Node, holder: Node, p: KitProp) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mi := n as MeshInstance3D
		var xf := Transform3D.IDENTITY
		var cur: Node = mi
		while cur != null and cur != holder:
			xf = (cur as Node3D).transform * xf
			cur = cur.get_parent()
		p.parts.append({"name": String(mi.name), "mesh": mi.mesh, "xform": xf, "visible": mi.visible})
	for c in n.get_children():
		_collect(c, holder, p)


## The part named [param part_name], `{}` when the prop has none.
func part(part_name: String) -> Dictionary:
	for d in parts:
		if d["name"] == part_name:
			return d
	return {}


## World-space box of the live parts under [param xf] (`Wreck` and other hidden parts left out; [param skip] names more parts to leave out).
func world_aabb(xf: Transform3D, skip: PackedStringArray = PackedStringArray()) -> AABB:
	var box := AABB()
	var first := true
	for d in parts:
		if not bool(d["visible"]) or skip.has(d["name"]):
			continue
		var b := (xf * (d["xform"] as Transform3D)) * (d["mesh"] as Mesh).get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box

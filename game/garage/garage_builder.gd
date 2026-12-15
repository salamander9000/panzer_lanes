class_name GarageBuilder
extends RefCounted
## Builds one mixed tank for the modular garage (visual demo, design/specs/modular_garage.md): the hull and tracks of one
## base model, the turret mesh of another, the gun mesh of a third. Reads only the base `assets/models/tanks/<id>.glb`
## scenes (nodes `Hull` > `Turret` > `Gun` > `Muzzle`, `TrackL`, `TrackR`, `WheelsL`, `WheelsR`; contract:
## design/specs/art_style.md). Pure view code: no rules, no data numbers.
##
## Mounting (all at the parts' real scale; no part is resized, the one exception is a mantlet that overhangs a small turret, below):
## - the **turret** is put at the *hull* model's own `Turret` node transform (local to its `Hull`);
## - the **gun** (with its `Muzzle`) is put at the *turret* model's own `Gun` node transform (local to its `Turret`).
## A tiny Pz II turret on a Tiger hull therefore sits on the Tiger's ring and looks tiny.
## Then [GarageFit] closes the seams the pivots leave (each mesh reaches a different distance from its own pivot): a turret that floats over the hull is
## lowered onto it, a gun whose mantlet does not touch the turret slides back until it does, and mantlet wings that overhang the turret's sides are
## narrowed on a duplicated gun mesh (bug B383). It never raises, never enlarges and never scales a part; what it did is the root meta `garage_fit`
## (`{enabled, drop, slide, mantlet_k, mantlet_floored, fallbacks, capped}`).

const MODEL_DIR: String = "res://assets/models/tanks/"


## The base model scene path of tank [param id].
static func scene_path(id: String) -> String:
	return MODEL_DIR + id + ".glb"


## True when the base model of [param id] has the nodes the garage needs (Hull, Turret, Gun, and the Gun under the Turret).
static func has_parts(id: String) -> bool:
	var ps := load(scene_path(id)) as PackedScene
	if ps == null:
		return false
	var root := ps.instantiate()
	var ok := root.find_child("Hull", true, false) is MeshInstance3D \
		and root.find_child("Turret", true, false) is MeshInstance3D \
		and root.find_child("Gun", true, false) is MeshInstance3D
	root.free()
	return ok


## A fresh mixed tank (root `Node3D` named "Tank", front = -Z, origin = hull centre on the ground) with the hull and tracks of
## [param hull_id], the turret of [param turret_id], the gun of [param gun_id] (tank ids, e.g. "tiger1"). Each assembled node
## carries the meta `garage_source` (the tank id it came from); the root has `hull_id`, `turret_id`, `gun_id`. Null when a model
## is missing or lacks a node.
static func build(hull_id: String, turret_id: String, gun_id: String) -> Node3D:
	var root := _instance(hull_id)
	var hull := root.find_child("Hull", true, false) as MeshInstance3D if root != null else null
	var hull_turret := root.find_child("Turret", true, false) as MeshInstance3D if root != null else null
	if hull == null or hull_turret == null:
		if root != null:
			root.free()
		push_error("GarageBuilder: model %s has no Hull / Turret" % hull_id)
		return null
	var turret_src := _instance(turret_id)
	var gun_src := _instance(gun_id)
	var turret := turret_src.find_child("Turret", true, false) as MeshInstance3D if turret_src != null else null
	var turret_gun := turret_src.find_child("Gun", true, false) as Node3D if turret_src != null else null
	var gun := gun_src.find_child("Gun", true, false) as MeshInstance3D if gun_src != null else null
	if turret == null or turret_gun == null or gun == null:
		for n: Node in [root, turret_src, gun_src]:
			if n != null:
				n.free()
		push_error("GarageBuilder: model %s / %s lacks Turret / Gun" % [turret_id, gun_id])
		return null
	# mount points, read before anything moves
	var turret_mount := hull_turret.transform   # in the hull's frame
	var gun_mount := turret_gun.transform       # in the turret's frame
	# the hull's own turret (and its gun) goes, the chosen turret takes its place
	hull_turret.get_parent().remove_child(hull_turret)
	hull_turret.free()
	turret.get_parent().remove_child(turret)
	turret_gun.get_parent().remove_child(turret_gun)
	turret_gun.free()
	turret.owner = null   # the importer's scene root; the moved nodes belong to the new tree
	gun.owner = null
	turret.transform = turret_mount
	hull.add_child(turret)
	# the chosen gun (it brings its Muzzle) on the turret's gun mount
	gun.get_parent().remove_child(gun)
	gun.transform = gun_mount
	turret.add_child(gun)
	turret_src.free()
	gun_src.free()
	root.name = "Tank"
	root.set_meta("hull_id", hull_id)
	root.set_meta("turret_id", turret_id)
	root.set_meta("gun_id", gun_id)
	_tag(hull, hull_id)
	_tag(turret, turret_id)
	_tag(gun, gun_id)
	root.set_meta("garage_fit", GarageFit.fit_tank(hull, turret, gun))
	return root


## A casemate **proxy** (no casemate model exists; the modular playground's stand-in): the hull and tracks of [param hull_id] with its
## turret removed, a low sloped-front wedge (a node named `Casemate`, in the removed turret's own material and footprint, [param look] scales it:
## `width_scale`, `length_scale`, `height_scale` of the turret's size, `front_slope` = the sloped front's share of the length, `gun_inset_m`) on the turret ring, and the gun of [param gun_id]
## (with its `Muzzle`) poking out of the box's front. The root is named "Tank" and has the meta `hull_id`, `gun_id` and `casemate` = true.
## Null when a model is missing or lacks a node.
static func build_casemate(hull_id: String, gun_id: String, look: Dictionary = {}) -> Node3D:
	var root := _instance(hull_id)
	var hull := root.find_child("Hull", true, false) as MeshInstance3D if root != null else null
	var hull_turret := root.find_child("Turret", true, false) as MeshInstance3D if root != null else null
	var hull_gun := root.find_child("Gun", true, false) as Node3D if root != null else null
	var gun_src := _instance(gun_id)
	var gun := gun_src.find_child("Gun", true, false) as MeshInstance3D if gun_src != null else null
	if hull == null or hull_turret == null or hull_gun == null or gun == null:
		for n: Node in [root, gun_src]:
			if n != null:
				n.free()
		push_error("GarageBuilder: model %s / %s lacks Hull / Turret / Gun" % [hull_id, gun_id])
		return null
	var mount := hull_turret.transform
	var box_aabb := hull_turret.get_aabb()
	var material: Material = null
	if hull_turret.mesh != null and hull_turret.mesh.get_surface_count() > 0:
		material = hull_turret.mesh.surface_get_material(0)
	hull_turret.get_parent().remove_child(hull_turret)
	hull_turret.free()   # takes its gun with it
	var size := Vector3(box_aabb.size.x * float(look.get("width_scale", 1.0)),
		box_aabb.size.y * float(look.get("height_scale", 0.6)), box_aabb.size.z * float(look.get("length_scale", 0.9)))
	var centre := mount * (box_aabb.position + Vector3(box_aabb.size.x * 0.5, 0.0, box_aabb.size.z * 0.5))
	var box := MeshInstance3D.new()
	box.name = "Casemate"
	var slope_m := size.z * float(look.get("front_slope", 0.3))
	box.mesh = _wedge_mesh(size, slope_m)
	box.material_override = _flat_like(material)
	box.position = Vector3(centre.x, centre.y, centre.z)
	hull.add_child(box)
	gun.get_parent().remove_child(gun)
	gun.owner = null
	gun.position = Vector3(centre.x, centre.y + size.y * 0.5, centre.z - size.z * 0.5 + slope_m * 0.5 + float(look.get("gun_inset_m", 0.3)))
	gun.rotation = Vector3.ZERO
	hull.add_child(gun)
	gun_src.free()
	root.name = "Tank"
	root.set_meta("hull_id", hull_id)
	root.set_meta("gun_id", gun_id)
	root.set_meta("casemate", true)
	_tag(hull, hull_id)
	box.set_meta("garage_source", hull_id)
	_tag(gun, gun_id)
	root.set_meta("garage_fit", GarageFit.fit_tank(hull, box, gun))
	return root


## Like [method build], but every slot is a spec `{model: tank id, part?: node name in <model>_variants.glb, art_id?, own_transform?}`
## (the art layer, [GarageArt]). `part` empty = the base model's own mesh; a part is the mesh of the variants glb's top-level node
## (`Hull_<v>`, `Turret_<v>`, `Gun_<id>`; a gun brings its `Muzzle_*` child as `Muzzle`). Mounting is as in [method build]: the turret
## sits at the hull model's own `Turret` node transform (the turret spec's `own_transform` true: at the turret part's own transform in
## the variants glb, for a matched casemate hull + superstructure pair), the gun at the gun mount of the turret: the transform of the gun
## part posed for the turret variant (extras `turret`), else the base turret's `Gun` node. The hull spec may name a variant hull part
## (its mesh replaces the hull's; tracks stay). Nodes carry the metas `garage_source` (model id) and `garage_art_id`; the root has
## `hull_id`, `turret_id`, `gun_id` (model ids) and `garage_fit` ([GarageFit]: the turret / superstructure seated on the hull, the gun on it, a mantlet
## wider than the turret narrowed). Null when a model / part is missing.
static func build_parts(hull_spec: Dictionary, turret_spec: Dictionary, gun_spec: Dictionary) -> Node3D:
	var junk: Array[Node] = []
	var root := _instance(str(hull_spec.get("model", "")))
	var hull := root.find_child("Hull", true, false) as MeshInstance3D if root != null else null
	var hull_turret := root.find_child("Turret", true, false) as MeshInstance3D if root != null else null
	var turret := _take_turret(turret_spec, junk)
	var gun := _take_gun(gun_spec, junk)
	if hull != null and str(hull_spec.get("part", "")) != "":
		var hp := _part(str(hull_spec["model"]), str(hull_spec["part"]), "hull")
		if hp.is_empty():
			hull = null
		else:
			hull.mesh = hp["mesh"]
	if hull == null or hull_turret == null or turret.is_empty() or gun == null:
		var trash: Array = junk.duplicate()
		trash.append_array([root, gun, turret.get("node")])
		_free_loose(trash)
		push_error("GarageBuilder: cannot build %s / %s / %s" % [hull_spec, turret_spec, gun_spec])
		return null
	var turret_node := turret["node"] as MeshInstance3D
	var turret_xf: Transform3D = turret["own"] if bool(turret_spec.get("own_transform", false)) else hull_turret.transform
	hull_turret.get_parent().remove_child(hull_turret)
	hull_turret.free()
	turret_node.transform = turret_xf
	hull.add_child(turret_node)
	gun.transform = turret["mount"]
	turret_node.add_child(gun)
	for n: Node in junk:
		n.free()
	root.name = "Tank"
	root.set_meta("hull_id", str(hull_spec["model"]))
	root.set_meta("turret_id", str(turret_spec["model"]))
	root.set_meta("gun_id", str(gun_spec["model"]))
	_tag_spec(hull, hull_spec)
	_tag_spec(turret_node, turret_spec)
	_tag_spec(gun, gun_spec)
	root.set_meta("garage_fit", GarageFit.fit_tank(hull, turret_node, gun))
	return root


## Like [method build_casemate] with spec dictionaries (see [method build_parts]; [param hull_spec] may name a variant hull part, [param gun_spec]
## a variant gun). [param look] may also carry `flat_color` (an HTML colour string): the wedge's flat colour instead of the hull turret's
## average (the unified Allied olive). The wedge is seated on the hull and the gun on the wedge ([GarageFit], root meta `garage_fit`).
static func build_casemate_parts(hull_spec: Dictionary, gun_spec: Dictionary, look: Dictionary = {}) -> Node3D:
	var junk: Array[Node] = []
	var root := _instance(str(hull_spec.get("model", "")))
	var hull := root.find_child("Hull", true, false) as MeshInstance3D if root != null else null
	var hull_turret := root.find_child("Turret", true, false) as MeshInstance3D if root != null else null
	var gun := _take_gun(gun_spec, junk)
	if hull == null or hull_turret == null or gun == null:
		var trash: Array = junk.duplicate()
		trash.append_array([root, gun])
		_free_loose(trash)
		push_error("GarageBuilder: cannot build a casemate on %s with %s" % [hull_spec, gun_spec])
		return null
	var mount := hull_turret.transform
	var box_aabb := hull_turret.get_aabb()
	var material: Material = null
	if hull_turret.mesh != null and hull_turret.mesh.get_surface_count() > 0:
		material = hull_turret.mesh.surface_get_material(0)
	hull_turret.get_parent().remove_child(hull_turret)
	hull_turret.free()   # takes its gun with it
	var size := Vector3(box_aabb.size.x * float(look.get("width_scale", 1.0)),
		box_aabb.size.y * float(look.get("height_scale", 0.6)), box_aabb.size.z * float(look.get("length_scale", 0.9)))
	var centre := mount * (box_aabb.position + Vector3(box_aabb.size.x * 0.5, 0.0, box_aabb.size.z * 0.5))
	var box := MeshInstance3D.new()
	box.name = "Casemate"
	var slope_m := size.z * float(look.get("front_slope", 0.3))
	box.mesh = _wedge_mesh(size, slope_m)
	var flat := _flat_like(material)
	if str(look.get("flat_color", "")) != "":
		flat.albedo_color = Color.html(str(look["flat_color"]))
	box.material_override = flat
	box.position = Vector3(centre.x, centre.y, centre.z)
	hull.add_child(box)
	gun.position = Vector3(centre.x, centre.y + size.y * 0.5, centre.z - size.z * 0.5 + slope_m * 0.5 + float(look.get("gun_inset_m", 0.3)))
	gun.rotation = Vector3.ZERO
	hull.add_child(gun)
	for n: Node in junk:
		n.free()
	root.name = "Tank"
	root.set_meta("hull_id", str(hull_spec["model"]))
	root.set_meta("gun_id", str(gun_spec["model"]))
	root.set_meta("casemate", true)
	_tag_spec(hull, hull_spec)
	box.set_meta("garage_source", str(hull_spec["model"]))
	box.set_meta("garage_art_id", str(hull_spec.get("art_id", hull_spec["model"])))
	_tag_spec(gun, gun_spec)
	root.set_meta("garage_fit", GarageFit.fit_tank(hull, box, gun))
	return root


## The top-level mesh node [param part_name] of the variants glb of [param model] with the expected extras `slot` ([param slot]):
## `{mesh, transform, extras, muzzle?}` ([method VariantAssembly.load_parts]); `{}` when missing or of another slot.
static func part_of(model: String, part_name: String, slot: String) -> Dictionary:
	return _part(model, part_name, slot)


static func _part(model: String, part_name: String, slot: String) -> Dictionary:
	var parts := VariantAssembly.load_parts(VariantAssembly.variants_path(scene_path(model)))
	if not parts.has(part_name):
		push_error("GarageBuilder: %s has no part %s" % [model, part_name])
		return {}
	var p: Dictionary = parts[part_name]
	if str((p["extras"] as Dictionary).get("slot", "")) != slot:
		push_error("GarageBuilder: %s of %s is not a %s part" % [part_name, model, slot])
		return {}
	return p


## A detached `Turret` mesh node for [param spec] and where things go: `{node, own, mount}` (`own`: its own transform, in the hull's frame,
## `mount`: the gun mount in its frame); `{}` when missing. Scene instances that remain are appended to [param junk] (free them).
static func _take_turret(spec: Dictionary, junk: Array[Node]) -> Dictionary:
	var model := str(spec.get("model", ""))
	var part := str(spec.get("part", ""))
	var src := _instance(model)
	if src == null:
		return {}
	junk.append(src)
	var base_turret := src.find_child("Turret", true, false) as MeshInstance3D
	var base_gun := src.find_child("Gun", true, false) as Node3D
	if base_turret == null or base_gun == null:
		return {}
	if part == "":
		var out := {"own": base_turret.transform, "mount": base_gun.transform}
		base_turret.get_parent().remove_child(base_turret)
		base_gun.get_parent().remove_child(base_gun)
		base_gun.free()
		base_turret.owner = null
		out["node"] = base_turret
		return out
	var p := _part(model, part, "turret")
	if p.is_empty():
		return {}
	var node := MeshInstance3D.new()
	node.name = "Turret"
	node.mesh = p["mesh"]
	var mount := base_gun.transform   # no gun posed for this turret variant: the base turret's mount
	var variant := str((p["extras"] as Dictionary).get("variant", ""))
	var parts := VariantAssembly.load_parts(VariantAssembly.variants_path(scene_path(model)))
	var names: Array = parts.keys()
	names.sort()
	var found := false
	for n: String in names:
		var ex: Dictionary = (parts[n] as Dictionary)["extras"]
		if str(ex.get("slot", "")) != "gun" or str(ex.get("turret", "base")) != variant:
			continue
		if not found or bool(ex.get("base", false)):
			mount = (parts[n] as Dictionary)["transform"]
			found = true
	return {"node": node, "own": p["transform"], "mount": mount}


## A detached `Gun` mesh node for [param spec] with its `Muzzle` child; null when missing. Remaining scene instances go to [param junk].
static func _take_gun(spec: Dictionary, junk: Array[Node]) -> MeshInstance3D:
	var model := str(spec.get("model", ""))
	var part := str(spec.get("part", ""))
	if part == "":
		var src := _instance(model)
		if src == null:
			return null
		junk.append(src)
		var gun := src.find_child("Gun", true, false) as MeshInstance3D
		if gun == null:
			return null
		gun.get_parent().remove_child(gun)
		gun.owner = null
		return gun
	var p := _part(model, part, "gun")
	if p.is_empty():
		return null
	var node := MeshInstance3D.new()
	node.name = "Gun"
	node.mesh = p["mesh"]
	var mz := Node3D.new()
	mz.name = "Muzzle"
	if p.has("muzzle"):
		mz.transform = p["muzzle"]
	node.add_child(mz)
	return node


static func _free_loose(nodes: Array) -> void:
	for n: Variant in nodes:
		if n != null and is_instance_valid(n) and (n as Node).get_parent() == null:
			(n as Node).free()


## [method _tag] plus the spec's `art_id` (the metas `garage_source` = model id, `garage_art_id`), on the hull's tracks and wheels too.
static func _tag_spec(node: Node, spec: Dictionary) -> void:
	var model := str(spec.get("model", ""))
	var art := str(spec.get("art_id", model))
	node.set_meta("garage_source", model)
	node.set_meta("garage_art_id", art)
	if node.name == &"Hull":
		for c: Node in node.get_children():
			if c.name != &"Turret":
				c.set_meta("garage_source", model)
				c.set_meta("garage_art_id", art)


## A box of [param size] (centred on x / z, standing on y = 0) whose front (-Z) top edge is pulled back by [param slope_m]: a casemate-like wedge. Flat shaded.
static func _wedge_mesh(size: Vector3, slope_m: float) -> ArrayMesh:
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var sl := clampf(slope_m, 0.0, size.z * 0.9)
	var b := [Vector3(-hx, 0.0, -hz), Vector3(hx, 0.0, -hz), Vector3(hx, 0.0, hz), Vector3(-hx, 0.0, hz)]   # bottom: front-left, front-right, back-right, back-left
	var t := [Vector3(-hx, size.y, -hz + sl), Vector3(hx, size.y, -hz + sl), Vector3(hx, size.y, hz), Vector3(-hx, size.y, hz)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quads := [[0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7], [4, 5, 6, 7]]   # indices 0-3 bottom, 4-7 top
	var all: Array = b + t
	for q: Array in quads:
		var v: Array = [all[q[0]], all[q[1]], all[q[2]], all[q[3]]]
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(v[i])
	st.generate_normals()
	var mesh := st.commit()
	mesh.set_meta("garage_fit_key", "wedge:%.4f:%.4f:%.4f:%.4f" % [size.x, size.y, size.z, sl])   # the same wedge seats the same way ([GarageFit] memo)
	return mesh


## A plain [StandardMaterial3D] in the average colour of [param src]'s albedo atlas (the tanks' baked-texture shader, `albedo_map`; a primitive has no
## matching UVs). A neutral olive grey when [param src] has no readable texture.
static func _flat_like(src: Material) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.roughness = 0.9
	m.albedo_color = Color(0.45, 0.45, 0.40)
	var tex: Texture2D = null
	if src is ShaderMaterial:
		tex = (src as ShaderMaterial).get_shader_parameter("albedo_map") as Texture2D
	elif src is BaseMaterial3D:
		tex = (src as BaseMaterial3D).albedo_texture
	if tex != null:
		var img := tex.get_image()
		if img != null:
			if img.is_compressed():
				img.decompress()
			img.resize(1, 1, Image.INTERPOLATE_LANCZOS)
			m.albedo_color = img.get_pixel(0, 0)
	return m


static func _instance(id: String) -> Node3D:
	var ps := load(scene_path(id)) as PackedScene
	if ps == null:
		return null
	return ps.instantiate() as Node3D


## Marks [param node] as coming from tank [param id]; the hull's tracks and wheels too (they ride along).
static func _tag(node: Node, id: String) -> void:
	node.set_meta("garage_source", id)
	if node.name == &"Hull":
		for c: Node in node.get_children():
			if c.name != &"Turret":
				c.set_meta("garage_source", id)

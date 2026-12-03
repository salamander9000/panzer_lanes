class_name AimOutline
extends RefCounted
## The red contour of the aimed target (ADR 0048): the one enemy the aim line / reticle is on gets a red outline of its silhouette,
## a tank, a wave unit or a structure (bunker, pillbox, HQ). View only; the HUD says which target ([signal Hud.aimed_target_changed]
## -> [method set_target]).
##
## **How:** an inverted hull. Each mesh of the target gets one child [MeshInstance3D] (`AimOutlineShell`, no shadow) whose mesh is a
## copy of the model's with SMOOTHED normals ([method smoothed_normals]: the normals at one position averaged, angle-weighted), drawn
## by `aim_outline.gdshader` (back faces only, grown in clip space along the projected normal by `width_px` screen pixels). A plain
## material `grow` would use the model's own split normals and crack open at every hard edge of the low-poly meshes; the smoothed
## copy is one closed shell. The shell mesh is built once per source mesh (cached, a few ms the first time), so changing the
## target is node adds and frees only and nothing happens per frame. The shell follows its parent (turret yaw, hull pitch, wheel
## spin, visibility by the sight rules, a wreck), and works on any material (baked tank shader, greybox, unit and structure
## materials) because it does not touch them. While a tank or unit is aimed its flat team plate on the ground is hidden (the contour is red like an
## enemy's plate and the two ran into one block), and comes back when the target changes. Only one target at a time. Colour and width: `data/view/models.json` `aim_outline`.

const SHELL_NAME := "AimOutlineShell"

## Shell meshes by source mesh (smoothing is deterministic, so the cache is shared by every instance of a model).
static var _shell_cache: Dictionary = {}

var _tanks: Array[TankView] = []
var _units: UnitViews = null
var _map_view: MapView = null
var _match: Match = null
var _mat: ShaderMaterial = null
var _kind: String = ""
var _id: int = -1
var _root: Node = null            # the node the shells hang on (hull frame / structure node), to notice a rebuilt tank view
var _shells: Array[MeshInstance3D] = []
var _plate_view: Object = null    # the target's view whose ground plate is hidden while it is aimed (TankView / UnitView)


## [param cfg] = `models.json` `aim_outline`; [param p_match] resolves a structure's unit id to its obstacle; [param tank_views] by tank
## id; [param units] / [param map_view] are null outside a match.
func setup(cfg: Dictionary, p_match: Match, tank_views: Array[TankView], units: UnitViews, map_view: MapView) -> void:
	clear()
	_match = p_match
	_tanks = tank_views
	_units = units
	_map_view = map_view
	_mat = make_material(cfg)


## The shared outline material from `aim_outline` ([param cfg]: `color`, `width_px` at `ref_height_px`, `depth_bias`): the stencil mask pass (render priority -1, so
## every part's mask is down before any outline is drawn) with the outline pass as its `next_pass` (priority 1).
static func make_material(cfg: Dictionary) -> ShaderMaterial:
	var ring := ShaderMaterial.new()
	ring.shader = load("res://game/view/aim_outline.gdshader") as Shader
	ring.set_shader_parameter("outline_color", ViewUtil.color(cfg["color"]))
	ring.set_shader_parameter("width_px", float(cfg["width_px"]))
	ring.set_shader_parameter("ref_height_px", float(cfg["ref_height_px"]))
	ring.set_shader_parameter("depth_bias", float(cfg["depth_bias"]))
	ring.render_priority = 1
	var mask := ShaderMaterial.new()
	mask.shader = load("res://game/view/aim_outline_mask.gdshader") as Shader
	mask.render_priority = -1
	mask.next_pass = ring
	return mask


## Outlines the target [param kind] (`tank` / `unit` / `structure`; a structure's [param id] is its unit id) and clears the previous
## one. `""` (or an id with no view) leaves nothing outlined. The same target again does nothing.
func set_target(kind: String, id: int) -> void:
	if kind == _kind and id == _id and kind != "" and _is_current():
		return
	clear()
	if kind == "":
		return
	_kind = kind
	_id = id
	_apply()


## Removes the outline; no target.
func clear() -> void:
	for s in _shells:
		if is_instance_valid(s):
			s.free()   # a leaf node nothing else holds: freed (and gone from its parent) at once
	_shells.clear()
	if _plate_view != null and is_instance_valid(_plate_view):
		_plate_view.set_marker_hidden(false)   # the plate is back under a target that is no longer aimed
	_plate_view = null
	_kind = ""
	_id = -1
	_root = null


## Builds the shells again for the current target: after its [TankView] was set up again (respawn, shop; the old shells went with the old
## hull frame, a wreck left standing is cleaned), harmless otherwise.
func refresh() -> void:
	var kind := _kind
	var id := _id
	clear()
	if kind != "":
		_kind = kind
		_id = id
		_apply()


## The current target's kind (`""` = none) and id.
func target_kind() -> String:
	return _kind


func target_id() -> int:
	return _id


## The shells now on the target (empty without one).
func shells() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for s in _shells:
		if is_instance_valid(s):
			out.append(s)
	return out


func _is_current() -> bool:
	if _shells.is_empty() or _root == null or not is_instance_valid(_root):
		return false
	return _root == _root_of(_kind, _id)


func _apply() -> void:
	_root = _root_of(_kind, _id)
	if _root == null:
		return
	# the red ground plate of an enemy would run into the contour (same hue, uneven band): hidden while it is aimed
	_plate_view = _plate_owner(_kind, _id)
	if _plate_view != null:
		_plate_view.set_marker_hidden(true)
	for mi in _meshes_of(_kind, _id):
		if mi.mesh == null:
			continue
		var shell := MeshInstance3D.new()
		shell.name = SHELL_NAME
		shell.mesh = shell_mesh(mi.mesh)
		shell.material_override = _mat
		shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.add_child(shell)
		_shells.append(shell)


func _plate_owner(kind: String, id: int) -> Object:
	match kind:
		"tank":
			return _tanks[id] if id >= 0 and id < _tanks.size() else null
		"unit":
			return _units.view_of(id) if _units != null else null
	return null   # a structure's team marker is part of the building


func _root_of(kind: String, id: int) -> Node:
	match kind:
		"tank":
			return _tanks[id].hull_root if id >= 0 and id < _tanks.size() else null
		"unit":
			var uv := _units.view_of(id) if _units != null else null
			return uv.hull_root if uv != null else null
		"structure":
			var n := _structure_node(id)
			return n
	return null


func _structure_node(unit_id: int) -> Node3D:
	if _map_view == null or _match == null:
		return null
	var u := _match.state.unit(unit_id)
	return _map_view.structure_node(u.objective_id) if u != null else null


func _meshes_of(kind: String, id: int) -> Array[MeshInstance3D]:
	match kind:
		"tank":
			return _tanks[id].outline_meshes()
		"unit":
			var uv := _units.view_of(id) if _units != null else null
			return uv.outline_meshes() if uv != null else ([] as Array[MeshInstance3D])
		"structure":
			return collect_meshes(_structure_node(id), "TeamMarker")
	return []


## Every [MeshInstance3D] under [param root] (itself included) that is not one of the outline shells, not under a
## hidden `Wreck` (it would light up when the wreck shows) and not named [param skip_name] (the flat team plate of a vehicle or structure).
static func collect_meshes(root: Node, skip_name: String = "") -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if root != null:
		_collect(root, skip_name, out)
	return out


static func _collect(n: Node, skip_name: String, out: Array[MeshInstance3D]) -> void:
	if n.name == SHELL_NAME or n.name == "Wreck" or (skip_name != "" and n.name == skip_name):
		return
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_collect(c, skip_name, out)


# --- smoothed shell meshes (pure) -------------------------------------------------------------------------------------

## The shell mesh of [param src]: its triangle surfaces with the normals of [method smoothed_normals] and nothing else (no UVs,
## colours or materials). Cached per source mesh.
static func shell_mesh(src: Mesh) -> ArrayMesh:
	if _shell_cache.has(src):
		return _shell_cache[src]
	var out := ArrayMesh.new()
	# the normals are averaged over the whole mesh, across its surfaces, so two surfaces that meet do not open up either
	var surfaces: Array = []
	var all_verts := PackedVector3Array()
	var all_norms := PackedVector3Array()
	var all_idx := PackedInt32Array()
	for s in src.get_surface_count():
		if src is ArrayMesh and (src as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue   # (a primitive mesh is always triangles)
		var arrays := src.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if verts.is_empty():
			continue
		var idx := PackedInt32Array()
		var raw: Variant = arrays[Mesh.ARRAY_INDEX]
		if raw is PackedInt32Array and not (raw as PackedInt32Array).is_empty():
			idx = raw
		else:
			idx.resize(verts.size())
			for i in verts.size():
				idx[i] = i
		var base := all_verts.size()
		all_verts.append_array(verts)
		if base == 0:
			all_idx.append_array(idx)
		else:
			for i in idx:
				all_idx.append(i + base)
		surfaces.append([base, verts.size(), idx.size()])
		var nrm: Variant = arrays[Mesh.ARRAY_NORMAL]
		if nrm is PackedVector3Array and (nrm as PackedVector3Array).size() == verts.size():
			all_norms.append_array(nrm)
		else:
			all_norms.resize(all_verts.size())
	var smooth := smoothed_normals(all_verts, all_idx, all_norms)
	var idx_at := 0
	for sf: Array in surfaces:
		var base: int = sf[0]
		var count: int = sf[1]
		var idx_count: int = sf[2]
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = all_verts.slice(base, base + count)
		arrays[Mesh.ARRAY_NORMAL] = smooth.slice(base, base + count)
		var idx := all_idx.slice(idx_at, idx_at + idx_count)
		if base != 0:
			for i in idx.size():
				idx[i] -= base
		idx_at += idx_count
		arrays[Mesh.ARRAY_INDEX] = idx
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_shell_cache[src] = out
	return out


## Per-vertex normals where every vertex at (nearly) the same position gets the same normal: the sum of the unit face normals of all
## the triangles touching that position, each weighted by the triangle's angle at that corner. [param verts] / [param indices]
## describe triangles (indices empty = the vertices in order). [param fallback] (the model's own normals, optional) is used where the
## sum cancels out (a thin double-sided sheet). Positions are matched within 0.1 mm.
static func smoothed_normals(verts: PackedVector3Array, indices: PackedInt32Array = PackedInt32Array(),
		fallback: PackedVector3Array = PackedVector3Array()) -> PackedVector3Array:
	var tri_idx := indices
	if tri_idx.is_empty():
		tri_idx.resize(verts.size() - verts.size() % 3)
		for i in tri_idx.size():
			tri_idx[i] = i
	var group_of: Dictionary = {}   # position key -> group index
	var group := PackedInt32Array()
	group.resize(verts.size())
	var groups := 0
	for i in verts.size():
		var k := _key(verts[i])
		var g: int = group_of.get(k, -1)
		if g < 0:
			g = groups
			groups += 1
			group_of[k] = g
		group[i] = g
	var sums := PackedVector3Array()
	sums.resize(groups)
	for t in range(0, tri_idx.size() - 2, 3):
		var ia := tri_idx[t]
		var ib := tri_idx[t + 1]
		var ic := tri_idx[t + 2]
		var a := verts[ia]
		var b := verts[ib]
		var c := verts[ic]
		var face := (c - a).cross(b - a)   # Godot's front faces wind clockwise
		if face.length_squared() < 1.0e-18:
			continue
		face = face.normalized()
		sums[group[ia]] += face * (b - a).angle_to(c - a)
		sums[group[ib]] += face * (c - b).angle_to(a - b)
		sums[group[ic]] += face * (a - c).angle_to(b - c)
	var out := PackedVector3Array()
	out.resize(verts.size())
	for i in verts.size():
		var sum := sums[group[i]]
		if sum.length_squared() > 1.0e-12:
			out[i] = sum.normalized()
		elif i < fallback.size() and fallback[i] != Vector3.ZERO:
			out[i] = fallback[i]
		else:
			out[i] = Vector3.UP
	return out


## Position as one integer key (0.1 mm grid, 21 bits per axis).
static func _key(v: Vector3) -> int:
	var x := int(roundf(v.x * 10000.0)) & 0x1FFFFF
	var y := int(roundf(v.y * 10000.0)) & 0x1FFFFF
	var z := int(roundf(v.z * 10000.0)) & 0x1FFFFF
	return (x << 42) | (y << 21) | z

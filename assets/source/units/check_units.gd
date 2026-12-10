extends SceneTree
## Headless wave-unit import contract (art dimensions, not gameplay rules).
## Run Godot --import first, then:
## godot --headless --path . --script res://assets/source/units/check_units.gd
## Exit 0: all eight passed; exit 1: missing assets or contract failures.
## Body bounds exclude Gun, Wreck and TeamMarker. Live triangles exclude Wreck
## regardless of visibility; the 3–8k target is advisory, not a hard limit.
## Extras are read from imported metadata AND raw GLB JSON (importers vary).

const ASSET_IDS: Array[String] = [
	"sdkfz222", "sdkfz251_1", "sdkfz251_22", "opel_blitz",
	"m8_greyhound", "m3_halftrack", "t48_gmc", "gmc_cckw",
	# ADR 0063 wave roles (task wave-models): fast cars, autocannon / light-siege half-tracks, heavy-siege launchers
	"kubelwagen", "sdkfz251_17", "sdkfz251_9", "maultier_pzw42",
	"willys_jeep", "m15a1", "m3_75_hmc", "cckw_rocket",
]
const TURRETED_IDS: Array[String] = ["sdkfz222", "m8_greyhound", "kubelwagen", "willys_jeep"]
const HALFTRACK_IDS: Array[String] = ["sdkfz251_1", "sdkfz251_22", "m3_halftrack", "t48_gmc", "sdkfz251_17", "sdkfz251_9", "m15a1", "m3_75_hmc", "maultier_pzw42"]
## Not listed in TURRETED / HALFTRACK / TRUCK (cckw_rocket): a wheeled gun carrier, Body > Gun > Muzzle, no tracks.
const TRUCK_IDS: Array[String] = ["opel_blitz", "gmc_cckw"]
const ART_TOLERANCE_M: float = 0.05
const ROUNDING_EPSILON_M: float = 0.000001
const TARGET_MIN_TRIANGLES: int = 3000
const TARGET_MAX_TRIANGLES: int = 8000
const GLB_MAGIC: int = 0x46546c67
const JSON_CHUNK: int = 0x4e4f534a
const CONTRACT_KEYS: Array[String] = ["footprint_m", "units", "origin", "front_axis"]

var _failures: int = 0
var _warnings: int = 0


func _initialize() -> void:
	for asset_id: String in ASSET_IDS:
		_check_asset(asset_id)
	print("UNITS: %d assets checked, %d failures, %d warnings" % [
		ASSET_IDS.size(), _failures, _warnings,
	])
	quit(1 if _failures > 0 else 0)


func _check_asset(asset_id: String) -> void:
	var path: String = "res://assets/models/units/%s.glb" % asset_id
	if not FileAccess.file_exists(path):
		_fail(asset_id, "missing " + path)
		return
	var document: Dictionary = _read_glb(path)
	if document.is_empty():
		_fail(asset_id, "invalid GLB v2 JSON chunk: " + path)
		return
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		_fail(asset_id, "cannot load PackedScene; run Godot --headless --path . --import")
		return
	var instance: Node = packed.instantiate()
	if not instance is Node3D:
		_fail(asset_id, "PackedScene root must be Node3D")
		if instance != null:
			instance.free()
		return
	var unit: Node3D = instance as Node3D
	var body: Node3D = _required(unit, "Body", asset_id)
	var marker: Node3D = _required(unit, "TeamMarker", asset_id)
	var wreck: Node3D = _required(unit, "Wreck", asset_id)
	if not unit.transform.is_equal_approx(Transform3D.IDENTITY):
		_fail(asset_id, "scene root transform must be identity (metres, ground origin)")
	if body != null:
		if body == unit or body.get_parent() != unit:
			_fail(asset_id, "Body must be a direct child of the scene root")
		if not body.visible:
			_fail(asset_id, "Body must import visible")
	for sibling: Node3D in [marker, wreck]:
		if sibling != null and sibling.get_parent() != unit and sibling.get_parent() != body:
			_fail(asset_id, "%s must be a child of root or Body" % sibling.name)
	if marker != null and not _visible_below(unit, marker):
		_fail(asset_id, "TeamMarker must import visible in the live hierarchy")
	if wreck != null:
		if wreck.visible:
			_fail(asset_id, "Wreck must import hidden; configure the unit post-import hook")
		if _triangles(wreck) == 0:
			_fail(asset_id, "Wreck has no mesh triangles")
	var extras: Dictionary = _contract_extras(document, unit, body)
	var footprint: Vector2 = _footprint(extras.get("footprint_m"))
	var footprint_valid: bool = footprint.is_finite() and footprint.x > 0.0 and footprint.y > 0.0
	if not footprint_valid:
		_fail(asset_id, "root or Body needs positive finite footprint_m [width, depth]")
	if extras.get("units", "") != "metres":
		_fail(asset_id, "root or Body needs units = \"metres\"")
	if extras.get("origin", "") != "footprint_center_ground":
		_fail(asset_id, "root or Body needs origin = \"footprint_center_ground\"")
	if extras.get("front_axis", "") != "-Z":
		_fail(asset_id, "root or Body needs front_axis = \"-Z\" (Godot coordinates)")
	var bounds: Array[AABB] = []
	if body != null:
		_collect_bounds(unit, body, bounds, true)
		if bounds.is_empty():
			_fail(asset_id, "Body has no live mesh geometry")
		else:
			_check_bounds(asset_id, _merged(bounds), footprint if footprint_valid else Vector2.ZERO)
	_check_armament(asset_id, unit, body)
	_check_wheels(asset_id, unit, body)
	if asset_id in HALFTRACK_IDS:
		for track_name: String in ["TrackL", "TrackR"]:
			var track: Node3D = _required(unit, track_name, asset_id)
			if track != null:
				if track.get_parent() != body:
					_fail(asset_id, track_name + " must be a direct child of Body")
				_check_track(asset_id, track)
	var live_triangles: int = _triangles(unit, true)
	var wreck_triangles: int = _triangles(wreck)
	if live_triangles == 0:
		_fail(asset_id, "live model has no mesh triangles")
	elif live_triangles < TARGET_MIN_TRIANGLES or live_triangles > TARGET_MAX_TRIANGLES:
		_warnings += 1
		print("WARN %s: %d live triangles outside advisory 3000–8000 target" % [asset_id, live_triangles])
	print("UNIT %s: footprint=%s Body_bounds=%s triangles_live=%d wreck=%d total=%d Wreck_hidden=%s" % [
		asset_id, footprint, str(_merged(bounds)) if not bounds.is_empty() else "missing",
		live_triangles, wreck_triangles, _triangles(unit), wreck != null and not wreck.visible,
	])
	unit.free()


func _check_bounds(asset_id: String, bounds: AABB, footprint: Vector2) -> void:
	if not bounds.position.is_finite() or not bounds.size.is_finite():
		_fail(asset_id, "Body bounds contain non-finite coordinates")
		return
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0 or bounds.size.z <= 0.0:
		_fail(asset_id, "Body must have positive 3D dimensions")
	if absf(bounds.position.y) > ART_TOLERANCE_M + ROUNDING_EPSILON_M:
		_fail(asset_id, "Body base y=%.4f m; expected ground y=0 (5 cm tolerance)" % bounds.position.y)
	var centre: Vector3 = bounds.get_center()
	if absf(centre.x) > ART_TOLERANCE_M + ROUNDING_EPSILON_M or absf(centre.z) > ART_TOLERANCE_M + ROUNDING_EPSILON_M:
		_fail(asset_id, "Body footprint not centred: x/z=(%.4f, %.4f) m" % [centre.x, centre.z])
	if footprint != Vector2.ZERO:
		var half: Vector2 = footprint * 0.5 + Vector2.ONE * (ART_TOLERANCE_M + ROUNDING_EPSILON_M)
		if bounds.position.x < -half.x or bounds.end.x > half.x or bounds.position.z < -half.y or bounds.end.z > half.y:
			_fail(asset_id, "Body bounds %s exceed centred footprint %s (5 cm tolerance)" % [bounds, footprint])


func _check_armament(asset_id: String, unit: Node3D, body: Node3D) -> void:
	if asset_id in TRUCK_IDS:
		for forbidden: String in ["Turret", "Gun", "Muzzle"]:
			if _find_live(unit, forbidden) != null:
				_fail(asset_id, "truck must not contain a live " + forbidden)
		return
	var gun: Node3D = _required(unit, "Gun", asset_id)
	var muzzle: Node3D = _required(unit, "Muzzle", asset_id)
	var expected_parent: Node3D = body
	if asset_id in TURRETED_IDS:
		var turret: Node3D = _required(unit, "Turret", asset_id)
		if turret != null and turret.get_parent() != body:
			_fail(asset_id, "Turret must be a direct child of Body")
		expected_parent = turret
	elif _find_live(unit, "Turret") != null:
		_fail(asset_id, "halftrack uses Body > Gun, not a Turret hierarchy")
	if gun != null and (expected_parent == null or gun.get_parent() != expected_parent):
		_fail(asset_id, "Gun must be directly under %s" % ("Turret" if asset_id in TURRETED_IDS else "Body"))
	if muzzle == null or gun == null:
		return
	if muzzle.get_parent() != gun:
		_fail(asset_id, "Muzzle must be a direct child of Gun")
		return
	if muzzle is VisualInstance3D or muzzle.get_child_count() != 0:
		_fail(asset_id, "Muzzle must be an empty leaf Node3D")
	var local: Vector3 = muzzle.position
	var gun_position: Vector3 = _relative_transform(unit, gun).origin
	var muzzle_position: Vector3 = _relative_transform(unit, muzzle).origin
	if not local.is_finite() or not muzzle_position.is_finite():
		_fail(asset_id, "Gun/Muzzle coordinates must be finite")
		return
	if local.z >= 0.0 or muzzle_position.z >= gun_position.z or absf(local.x) > ART_TOLERANCE_M:
		_fail(asset_id, "Muzzle must project forward of Gun along -Z (local=%s)" % local)
	var live_bounds: Array[AABB] = []
	_collect_bounds(unit, unit, live_bounds, false)
	if muzzle_position.y <= 0.0 or (not live_bounds.is_empty() and muzzle_position.y > _merged(live_bounds).end.y + ART_TOLERANCE_M):
		_fail(asset_id, "Muzzle height %.4f m must be above ground and within live model height" % muzzle_position.y)


func _check_wheels(asset_id: String, unit: Node3D, body: Node3D) -> void:
	# Grouped WheelsL/R or separately named WheelL_0 / Wheel_R_0 etc.
	for side: String in ["L", "R"]:
		var grouped: Node = _find_live(unit, "Wheels" + side)
		if grouped != null:
			if grouped.get_parent() != body or not grouped is Node3D or _triangles(grouped) == 0:
				_fail(asset_id, "Wheels%s must be a mesh-bearing Node3D directly under Body" % side)
			continue
		var wheels: Array[Node] = []
		_collect_wheels(unit, side, wheels)
		if wheels.is_empty():
			_fail(asset_id, "missing Wheels%s or per-wheel nodes for side %s" % [side, side])
		for wheel: Node in wheels:
			if wheel.get_parent() != body or not wheel is Node3D or _triangles(wheel) == 0:
				_fail(asset_id, "%s must be a mesh-bearing Node3D directly under Body" % wheel.name)


func _collect_wheels(node: Node, side: String, result: Array[Node]) -> void:
	if node.name == &"Wreck":
		return
	var label: String = String(node.name).to_lower().replace("_", "").replace("-", "")
	var pattern: RegEx = RegEx.new()
	var side_pattern: String = "(left|l)" if side == "L" else "(right|r)"
	pattern.compile("^wheel(s)?([0-9]+)?(front|rear|middle|[fmr])?%s[0-9]*$" % side_pattern)
	if pattern.search(label) != null:
		result.append(node)
	for child: Node in node.get_children():
		_collect_wheels(child, side, result)


func _check_track(asset_id: String, track: Node3D) -> void:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(track, meshes)
	if meshes.is_empty():
		_fail(asset_id, "%s has no track mesh" % track.name)
	for mesh_node: MeshInstance3D in meshes:
		var mesh: Mesh = mesh_node.mesh
		for surface: int in mesh.get_surface_count():
			var label: String = "%s/%s surface %d" % [track.name, mesh_node.name, surface]
			var material: Material = mesh_node.get_active_material(surface)
			if material == null:
				_fail(asset_id, label + " has no track material")
			elif not ("track" in (material.resource_name + " " + material.resource_path).to_lower()):
				_fail(asset_id, label + " material must identify itself as a track UV-scroll material")
			var arrays: Array = mesh.surface_get_arrays(surface)
			var vertices: Variant = arrays[Mesh.ARRAY_VERTEX]
			var uvs: Variant = arrays[Mesh.ARRAY_TEX_UV]
			if not vertices is PackedVector3Array or not uvs is PackedVector2Array or uvs.size() != vertices.size() or uvs.size() < 3:
				_fail(asset_id, label + " needs a UV coordinate for every vertex")
				continue
			var valid: bool = true
			for uv: Vector2 in uvs:
				if not uv.is_finite():
					valid = false
					break
			if not valid or not _has_uv_area(mesh, surface, arrays, uvs):
				_fail(asset_id, label + " has non-finite or collapsed UVs; track scroll cannot work")


func _has_uv_area(mesh: Mesh, surface: int, arrays: Array, uvs: PackedVector2Array) -> bool:
	var indices: Variant = arrays[Mesh.ARRAY_INDEX]
	var indexed: bool = indices is PackedInt32Array and indices.size() > 0
	var count: int = indices.size() if indexed else uvs.size()
	var primitive: int = _primitive_type(mesh, surface)
	if primitive != Mesh.PRIMITIVE_TRIANGLES and primitive != Mesh.PRIMITIVE_TRIANGLE_STRIP:
		return false
	var step: int = 3 if primitive == Mesh.PRIMITIVE_TRIANGLES else 1
	for offset: int in range(0, count - 2, step):
		var a: int = int(indices[offset]) if indexed else offset
		var b: int = int(indices[offset + 1]) if indexed else offset + 1
		var c: int = int(indices[offset + 2]) if indexed else offset + 2
		if mini(a, mini(b, c)) < 0 or maxi(a, maxi(b, c)) >= uvs.size():
			return false
		if absf((uvs[b] - uvs[a]).cross(uvs[c] - uvs[a])) > 0.000001:
			return true
	return false


func _collect_meshes(node: Node, meshes: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		meshes.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		_collect_meshes(child, meshes)


func _collect_bounds(root_node: Node3D, node: Node, bounds: Array[AABB], body_only: bool) -> void:
	if node.name == &"Wreck" or node.name == &"TeamMarker" or (body_only and node.name == &"Gun"):
		return
	if node is MeshInstance3D:
		var mesh_node: MeshInstance3D = node as MeshInstance3D
		if mesh_node.mesh != null:
			bounds.append(_relative_transform(root_node, mesh_node) * mesh_node.mesh.get_aabb())
	for child: Node in node.get_children():
		_collect_bounds(root_node, child, bounds, body_only)


func _merged(bounds: Array[AABB]) -> AABB:
	var result: AABB = bounds[0]
	for index: int in range(1, bounds.size()):
		result = result.merge(bounds[index])
	return result


func _relative_transform(root_node: Node3D, node: Node3D) -> Transform3D:
	var result: Transform3D = Transform3D.IDENTITY
	var cursor: Node = node
	while cursor != null and cursor != root_node:
		if cursor is Node3D:
			result = (cursor as Node3D).transform * result
		cursor = cursor.get_parent()
	return result


func _visible_below(root_node: Node, node: Node) -> bool:
	var cursor: Node = node
	while cursor != null:
		if cursor is Node3D and not (cursor as Node3D).visible:
			return false
		if cursor == root_node:
			return true
		cursor = cursor.get_parent()
	return false


func _triangles(node: Node, exclude_wreck: bool = false) -> int:
	if node == null or (exclude_wreck and node.name == &"Wreck"):
		return 0
	var total: int = 0
	if node is MeshInstance3D:
		var mesh: Mesh = (node as MeshInstance3D).mesh
		if mesh != null:
			for surface: int in mesh.get_surface_count():
				var arrays: Array = mesh.surface_get_arrays(surface)
				var indices: Variant = arrays[Mesh.ARRAY_INDEX]
				var vertices: Variant = arrays[Mesh.ARRAY_VERTEX]
				var count: int = indices.size() if indices != null and indices.size() > 0 else (vertices.size() if vertices != null else 0)
				match _primitive_type(mesh, surface):
					Mesh.PRIMITIVE_TRIANGLES:
						total += count / 3
					Mesh.PRIMITIVE_TRIANGLE_STRIP:
						total += maxi(0, count - 2)
	for child: Node in node.get_children():
		total += _triangles(child, exclude_wreck)
	return total


func _primitive_type(mesh: Mesh, surface: int) -> int:
	if mesh is ArrayMesh:
		return (mesh as ArrayMesh).surface_get_primitive_type(surface)
	if mesh is PrimitiveMesh:
		return Mesh.PRIMITIVE_TRIANGLES
	return -1


func _find_live(root_node: Node, node_name: String) -> Node:
	var found: Node = root_node if root_node.name == StringName(node_name) else root_node.find_child(node_name, true, false)
	while found != null:
		var cursor: Node = found
		var in_wreck: bool = false
		while cursor != null:
			if cursor.name == &"Wreck":
				in_wreck = true
				break
			cursor = cursor.get_parent()
		if not in_wreck:
			return found
		# find_child can find a wreck copy first; inspect all matches in that case.
		for candidate: Node in root_node.find_children(node_name, "", true, false):
			if not _has_ancestor_named(candidate, "Wreck"):
				return candidate
		return null
	return null


func _has_ancestor_named(node: Node, node_name: String) -> bool:
	var cursor: Node = node
	while cursor != null:
		if cursor.name == StringName(node_name):
			return true
		cursor = cursor.get_parent()
	return false


func _required(root_node: Node, node_name: String, asset_id: String) -> Node3D:
	var matches: Array[Node] = root_node.find_children(node_name, "", true, false)
	if root_node.name == StringName(node_name):
		matches.append(root_node)
	var live_matches: Array[Node] = []
	for candidate: Node in matches:
		if node_name == "Wreck" or not _has_ancestor_named(candidate, "Wreck"):
			live_matches.append(candidate)
	if live_matches.size() != 1 or not live_matches[0] is Node3D:
		_fail(asset_id, "expected exactly one Node3D named %s outside Wreck (found %d)" % [node_name, live_matches.size()])
		return null
	# Keep lookup consistent with the runtime find_child contract.
	return (root_node.find_child(node_name, true, false) if node_name == "Wreck" else _find_live(root_node, node_name)) as Node3D


func _contract_extras(document: Dictionary, root_node: Node3D, body: Node3D) -> Dictionary:
	var result: Dictionary = {}
	var nodes: Array = _array(document.get("nodes"))
	var scenes: Array = _array(document.get("scenes"))
	var scene_index: int = int(document.get("scene", 0))
	if scene_index >= 0 and scene_index < scenes.size() and scenes[scene_index] is Dictionary:
		var scene: Dictionary = scenes[scene_index]
		_merge_extras(result, scene.get("extras"))
		for node_index: Variant in _array(scene.get("nodes")):
			if _is_number(node_index) and int(node_index) >= 0 and int(node_index) < nodes.size():
				var raw_root: Variant = nodes[int(node_index)]
				if raw_root is Dictionary:
					_merge_extras(result, raw_root.get("extras"))
	for raw_node: Variant in nodes:
		if raw_node is Dictionary and raw_node.get("name", "") == "Body":
			_merge_extras(result, raw_node.get("extras"))
	_metadata_extras(result, root_node)
	if body != null:
		_metadata_extras(result, body)
	return result


func _metadata_extras(result: Dictionary, node: Node) -> void:
	for key: String in ["extras", "gltf_extras"]:
		_merge_extras(result, node.get_meta(key, {}))
	for key: String in CONTRACT_KEYS:
		if node.has_meta(key):
			result[key] = node.get_meta(key)


func _merge_extras(result: Dictionary, value: Variant) -> void:
	if value is Dictionary:
		result.merge(value, true)


func _array(value: Variant) -> Array:
	return value if value is Array else []


func _footprint(value: Variant) -> Vector2:
	if value is Array and value.size() == 2 and _is_number(value[0]) and _is_number(value[1]):
		return Vector2(float(value[0]), float(value[1]))
	if value is Dictionary:
		var width: Variant = value.get("width", value.get("width_m"))
		var depth: Variant = value.get("depth", value.get("depth_m"))
		if _is_number(width) and _is_number(depth):
			return Vector2(float(width), float(depth))
	return Vector2.ZERO


func _is_number(value: Variant) -> bool:
	return value is float or value is int


func _read_glb(path: String) -> Dictionary:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 20:
		return {}
	if file.get_32() != GLB_MAGIC or file.get_32() != 2:
		return {}
	var declared_length: int = file.get_32()
	if declared_length != file.get_length():
		return {}
	while file.get_position() + 8 <= declared_length:
		var chunk_length: int = file.get_32()
		var chunk_type: int = file.get_32()
		if file.get_position() + chunk_length > declared_length:
			return {}
		if chunk_type == JSON_CHUNK:
			var parsed: Variant = JSON.parse_string(file.get_buffer(chunk_length).get_string_from_utf8())
			return parsed if parsed is Dictionary else {}
		file.seek(file.get_position() + chunk_length)
	return {}


func _fail(asset_id: String, message: String) -> void:
	_failures += 1
	printerr("FAIL %s: %s" % [asset_id, message])

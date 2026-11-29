extends SceneTree
## Headless import-contract check (run --import first):
## godot --headless --path /absolute/project --script res://assets/source/structures/check_structures.gd
## Checks all four structures; exits 1 on failure. Reads raw GLB JSON when import
## drops extras. Root or Body extras: footprint_m = [width, depth] (metres), or
## {"width": ..., "depth": ...}; front_axis = "-Z" documents Godot forward.
## Geometry checks use Body only, excluding Gun and Wreck: ground-level base and
## centred X/Z bounds (5 cm art tolerance). Triangle totals include hidden Wreck.
## The asset-local post-import script must hide Wreck by default. A future caller
## explicitly selects live XOR wreck; raw glTF extras alone do not hide nodes.

const ASSET_IDS: Array[String] = [
	"at_gun_bunker", "pillbox", "sandbag_wall", "tank_traps",
]
const ART_TOLERANCE_M: float = 0.05
const GLB_MAGIC: int = 0x46546c67
const JSON_CHUNK: int = 0x4e4f534a

var _failures: int = 0


func _initialize() -> void:
	for asset_id: String in ASSET_IDS:
		_check_asset(asset_id)
	print("STRUCTURES: %d assets checked, %d failures" % [ASSET_IDS.size(), _failures])
	quit(1 if _failures > 0 else 0)


func _check_asset(asset_id: String) -> void:
	var path: String = "res://assets/models/structures/%s.glb" % asset_id
	if not FileAccess.file_exists(path):
		_fail(asset_id, "missing " + path)
		return
	var document: Dictionary = _read_glb(path)
	if document.is_empty():
		_fail(asset_id, "invalid GLB v2 JSON chunk")
		return
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		_fail(asset_id, "cannot load PackedScene (run Godot --import first)")
		return
	var instance: Node = packed.instantiate()
	if not instance is Node3D:
		_fail(asset_id, "scene does not instantiate as Node3D")
		if instance != null:
			instance.free()
		return
	var structure: Node3D = instance as Node3D
	var body: Node3D = _find(structure, "Body") as Node3D
	var marker: Node3D = _find(structure, "TeamMarker") as Node3D
	var wreck: Node3D = _find(structure, "Wreck") as Node3D
	for required: String in ["Body", "TeamMarker", "Wreck"]:
		var matches: Array[Node] = _named_nodes(structure, required)
		if matches.size() != 1 or not matches[0] is Node3D:
			_fail(asset_id, "expected exactly one Node3D named " + required)
	if not structure.transform.is_equal_approx(Transform3D.IDENTITY):
		_fail(asset_id, "scene root transform must be identity (metres, ground origin)")
	var extras: Dictionary = _contract_extras(document, structure, body)
	var footprint: Vector2 = _footprint(extras.get("footprint_m"))
	if not is_finite(footprint.x) or not is_finite(footprint.y) or footprint.x <= 0.0 or footprint.y <= 0.0:
		_fail(asset_id, "root or Body needs positive footprint_m [width, depth] in metres")
	var front: String = str(extras.get("front_axis", extras.get("front", "")))
	if front.to_upper() != "-Z":
		_fail(asset_id, "root or Body needs front_axis = \"-Z\" (Godot coordinates)")
	if body != null:
		_check_body(asset_id, structure, body, footprint)
	if asset_id == "at_gun_bunker":
		var gun: Node3D = _find(structure, "Gun") as Node3D
		var muzzle: Node3D = _find(structure, "Muzzle") as Node3D
		if gun == null or muzzle == null:
			_fail(asset_id, "bunker needs Gun and Muzzle Node3D nodes")
		elif not gun.is_ancestor_of(muzzle):
			_fail(asset_id, "Muzzle must descend from Gun")
		elif muzzle is VisualInstance3D or muzzle.get_child_count() != 0:
			_fail(asset_id, "Muzzle must be an empty leaf Node3D")
		else:
			var muzzle_position: Vector3 = _relative_transform(structure, muzzle).origin
			if muzzle_position.z >= 0.0 or muzzle_position.y <= 0.0:
				_fail(asset_id, "bunker muzzle must be above ground and face forward (-Z)")
	var visibility: String = "missing"
	if wreck != null:
		visibility = "hidden" if not wreck.visible else "VISIBLE; caller must hide before use"
		if wreck.visible:
			_fail(asset_id, "Wreck must import hidden (preserve import_structures.gd in .glb.import)")
	print("STRUCTURE %s: footprint=%s front=%s triangles=%d body=%d wreck=%d Wreck=%s marker=%s" % [
		asset_id, footprint, front, _triangles(structure),
		_triangles(body), _triangles(wreck), visibility, marker != null,
	])
	structure.free()


func _check_body(asset_id: String, root_node: Node3D, body: Node3D, footprint: Vector2) -> void:
	var bounds: Array[AABB] = []
	_body_bounds(root_node, body, bounds)
	if bounds.is_empty():
		_fail(asset_id, "Body has no mesh geometry")
		return
	var combined: AABB = bounds[0]
	for index: int in range(1, bounds.size()):
		combined = combined.merge(bounds[index])
	var centre: Vector3 = combined.get_center()
	if absf(combined.position.y) > ART_TOLERANCE_M:
		_fail(asset_id, "Body base y=%.4f m, expected ground y=0" % combined.position.y)
	if absf(centre.x) > ART_TOLERANCE_M or absf(centre.z) > ART_TOLERANCE_M:
		_fail(asset_id, "Body footprint not centred: x/z=(%.4f, %.4f) m" % [centre.x, centre.z])
	if footprint.x > 0.0 and footprint.y > 0.0:
		if combined.size.x > footprint.x + ART_TOLERANCE_M or combined.size.z > footprint.y + ART_TOLERANCE_M:
			_fail(asset_id, "Body bounds %s exceed declared footprint %s" % [combined.size, footprint])
	print("  %s Body bounds: %s" % [asset_id, combined])


func _body_bounds(root_node: Node3D, node: Node, bounds: Array[AABB]) -> void:
	if node.name == &"Gun" or node.name == &"Wreck":
		return
	if node is MeshInstance3D:
		var mesh_node: MeshInstance3D = node as MeshInstance3D
		if mesh_node.mesh != null:
			bounds.append(_relative_transform(root_node, mesh_node) * mesh_node.mesh.get_aabb())
	for child: Node in node.get_children():
		_body_bounds(root_node, child, bounds)


func _relative_transform(root_node: Node3D, node: Node3D) -> Transform3D:
	var result: Transform3D = Transform3D.IDENTITY
	var cursor: Node = node
	while cursor != null and cursor != root_node:
		if cursor is Node3D:
			result = (cursor as Node3D).transform * result
		cursor = cursor.get_parent()
	return result


func _triangles(node: Node) -> int:
	if node == null:
		return 0
	var total: int = 0
	if node is MeshInstance3D:
		var mesh: Mesh = (node as MeshInstance3D).mesh
		if mesh != null:
			for surface: int in mesh.get_surface_count():
				var arrays: Array = mesh.surface_get_arrays(surface)
				var indices: Variant = arrays[Mesh.ARRAY_INDEX]
				var vertices: Variant = arrays[Mesh.ARRAY_VERTEX]
				var count: int = indices.size() if indices != null and indices.size() > 0 else vertices.size()
				match mesh.surface_get_primitive_type(surface):
					Mesh.PRIMITIVE_TRIANGLES:
						total += count / 3
					Mesh.PRIMITIVE_TRIANGLE_STRIP:
						total += maxi(0, count - 2)
	for child: Node in node.get_children():
		total += _triangles(child)
	return total


func _find(root_node: Node, node_name: String) -> Node:
	if root_node.name == StringName(node_name):
		return root_node
	return root_node.find_child(node_name, true, false)


func _named_nodes(root_node: Node, node_name: String) -> Array[Node]:
	var matches: Array[Node] = []
	if root_node.name == StringName(node_name):
		matches.append(root_node)
	for child: Node in root_node.get_children():
		matches.append_array(_named_nodes(child, node_name))
	return matches


func _contract_extras(document: Dictionary, root_node: Node3D, body: Node3D) -> Dictionary:
	var result: Dictionary = {}
	var nodes: Array = document.get("nodes", [])
	var scenes: Array = document.get("scenes", [])
	var scene_index: int = int(document.get("scene", 0))
	if scene_index >= 0 and scene_index < scenes.size():
		var scene: Dictionary = scenes[scene_index]
		result.merge(scene.get("extras", {}), true)
		for node_index: Variant in scene.get("nodes", []):
			if int(node_index) >= 0 and int(node_index) < nodes.size():
				var raw_root: Dictionary = nodes[int(node_index)]
				result.merge(raw_root.get("extras", {}), true)
	for raw_node: Dictionary in nodes:
		if raw_node.get("name", "") == "Body":
			result.merge(raw_node.get("extras", {}), true)
	result.merge(root_node.get_meta("extras", {}), true)
	if body != null:
		result.merge(body.get_meta("extras", {}), true)
	return result


func _footprint(value: Variant) -> Vector2:
	if value is Array and value.size() == 2:
		if _is_number(value[0]) and _is_number(value[1]):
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

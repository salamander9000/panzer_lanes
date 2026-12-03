extends SceneTree
## Headless check of the world buildings kit (run `godot --headless --path . --import` first):
##   godot --headless --path . --script res://assets/source/world/buildings/check_buildings.gd [-- <id> ...]
## For every building glb of assets/source/world/buildings/specs/buildings.json (or the ids given):
## - nodes: exactly one Body; hq / depot also TeamMarker and Wreck, supply / repair / observation TeamMarker; Wreck
##   hidden on import (import_buildings.gd);
## - glb root extras (raw GLB JSON): prop_id = id, fit = stretch, footprint_m / height_m = the spec, blocks = high, tris;
## - bounds: every mesh (live and wreck) inside the nominal footprint box and between the ground and height_m (2 cm);
## - triangles: Body + TeamMarker = extras.tris, within the spec budget;
## - materials: every surface of Body / Wreck is the shared world_buildings.tres instance, TeamMarker
##   world_buildings_team.tres (so every instance of every building shares one material);
## - UVs inside 0..1 (one atlas). Exit 1 on any failure.

const SPEC := "res://assets/source/world/buildings/specs/buildings.json"
const MAT := "res://assets/textures/world/buildings/world_buildings.tres"
const TEAM_MAT := "res://assets/textures/world/buildings/world_buildings_team.tres"
const TOL := 0.02
const BUDGET := {"hq": 4000, "depot": 3000}
const BUDGET_DEFAULT := 3500
const GLB_MAGIC := 0x46546c67
const JSON_CHUNK := 0x4e4f534a

var _failures := 0


func _initialize() -> void:
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SPEC))
	var ids: Array = []
	var args := OS.get_cmdline_user_args()
	for id: String in spec["props"].keys():
		if id.begins_with("_"):
			continue
		if args.is_empty() or args.has(id):
			ids.append(id)
	for id: String in ids:
		_check(id, spec["props"][id])
	print("BUILDINGS: %d checked, %d failures" % [ids.size(), _failures])
	quit(1 if _failures > 0 else 0)


func _fail(id: String, msg: String) -> void:
	_failures += 1
	printerr("FAIL %s: %s" % [id, msg])


func _check(id: String, p: Dictionary) -> void:
	var path := "res://assets/models/world/%s.glb" % id
	if not FileAccess.file_exists(path):
		_fail(id, "missing " + path)
		return
	var extras := _root_extras(path, id)
	var fp: Array = p["footprint_m"]
	var h := float(p["height_m"])
	if extras.get("prop_id", "") != id:
		_fail(id, "extras.prop_id %s" % extras.get("prop_id"))
	if extras.get("fit", "") != "stretch" or extras.get("blocks", "") != "high":
		_fail(id, "extras fit / blocks %s / %s" % [extras.get("fit"), extras.get("blocks")])
	var efp: Array = extras.get("footprint_m", [])
	if efp.size() != 2 or absf(float(efp[0]) - float(fp[0])) > 1e-4 or absf(float(efp[1]) - float(fp[1])) > 1e-4 \
			or absf(float(extras.get("height_m", -1.0)) - h) > 1e-4:
		_fail(id, "extras footprint / height %s %s vs spec %s %s" % [efp, extras.get("height_m"), fp, h])
	var packed := load(path) as PackedScene
	if packed == null:
		_fail(id, "cannot load (run godot --import)")
		return
	var root := packed.instantiate() as Node3D
	var want: Array[String] = ["Body"]
	if id in ["hq", "depot"]:
		want = ["Body", "TeamMarker", "Wreck"]
	elif id in ["supply", "repair", "observation"]:
		want = ["Body", "TeamMarker"]
	for n: String in ["Body", "TeamMarker", "Wreck"]:
		var found := root.find_children(n, "", true, false)
		if n in want and found.size() != 1:
			_fail(id, "expected exactly one %s, found %d" % [n, found.size()])
		elif not n in want and found.size() > 0:
			_fail(id, "unexpected node %s" % n)
	var wreck := root.find_child("Wreck", true, false) as Node3D
	if wreck != null and wreck.visible:
		_fail(id, "Wreck visible after import (import_buildings.gd missing in the .glb.import?)")
	var live_tris := 0
	var report := []
	for n: String in ["Body", "TeamMarker", "Wreck"]:
		var node := root.find_child(n, true, false) as Node3D
		if node == null:
			continue
		var r := _mesh_stats(id, root, node, MAT if n != "TeamMarker" else TEAM_MAT)
		var bb: AABB = r["aabb"]
		if bb.position.x < -float(fp[0]) / 2 - TOL or bb.end.x > float(fp[0]) / 2 + TOL \
				or bb.position.z < -float(fp[1]) / 2 - TOL or bb.end.z > float(fp[1]) / 2 + TOL \
				or bb.position.y < -TOL or bb.end.y > h + TOL:
			_fail(id, "%s bounds %s outside the footprint box %s x %s h %s" % [n, bb, fp[0], fp[1], h])
		if n != "Wreck":
			live_tris += int(r["tris"])
		report.append("%s=%d" % [n, r["tris"]])
		if n == "Body":
			report.append("fill x %.2f z %.2f y %.2f" % [bb.size.x / float(fp[0]), bb.size.z / float(fp[1]), bb.end.y / h])
	if live_tris != int(extras.get("tris", -1)):
		_fail(id, "live triangles %d != extras.tris %s" % [live_tris, extras.get("tris")])
	if live_tris > int(BUDGET.get(id, BUDGET_DEFAULT)):
		_fail(id, "live triangles %d over budget %d" % [live_tris, BUDGET.get(id, BUDGET_DEFAULT)])
	print("BUILDING %s %sx%s h%s live=%d %s wreck_hidden=%s" % [id, fp[0], fp[1], h, live_tris, " ".join(report),
			wreck == null or not wreck.visible])
	root.free()


func _mesh_stats(id: String, root: Node3D, node: Node3D, mat_path: String) -> Dictionary:
	var tris := 0
	var aabb := AABB()
	var first := true
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		stack.append_array(cur.get_children())
		if not cur is MeshInstance3D:
			continue
		var mi := cur as MeshInstance3D
		var xf := _rel(root, mi)
		var box := xf * mi.mesh.get_aabb()
		aabb = box if first else aabb.merge(box)
		first = false
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var vtx: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			tris += (idx.size() if idx.size() > 0 else vtx.size()) / 3
			var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
			for t in uv:
				if t.x < -0.0001 or t.x > 1.0001 or t.y < -0.0001 or t.y > 1.0001:
					_fail(id, "%s UV outside 0..1: %s" % [cur.name, t])
					break
			var mat := mi.get_active_material(s)
			if mat == null or mat.resource_path != mat_path:
				_fail(id, "%s surface %d material %s, want %s" % [cur.name, s,
						mat.resource_path if mat != null else "null", mat_path])
	return {"tris": tris, "aabb": aabb}


func _rel(root: Node3D, node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != root:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


func _root_extras(path: String, id: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_32() != GLB_MAGIC:
		_fail(id, "not a GLB")
		return {}
	f.get_32()
	f.get_32()
	var clen := f.get_32()
	if f.get_32() != JSON_CHUNK:
		_fail(id, "no JSON chunk")
		return {}
	var doc: Dictionary = JSON.parse_string(f.get_buffer(clen).get_string_from_utf8())
	for n: Dictionary in doc.get("nodes", []):
		if n.get("name", "") == id:
			return n.get("extras", {})
	_fail(id, "no root node named %s" % id)
	return {}

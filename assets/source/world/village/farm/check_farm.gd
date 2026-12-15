extends SceneTree
## Headless check of the village farm part (run `godot --headless --path . --import` first):
##   godot --headless --path . --script res://assets/source/world/village/farm/check_farm.gd [-- <id> ...]
## For every farm glb of assets/source/world/village/farm/specs/farm.json (intact + _broken_xn / _broken_xp):
## - nodes: exactly one MeshInstance3D named Body; intact breakable barns also roof_* / beam_* animation nodes (with
##   extras anim / hinge_axis, root extras anim_nodes), nothing else with a mesh; triangles counted over all nodes;
## - glb root extras (raw GLB JSON): prop_id = glb id, fit = stretch, footprint_m / height_m = the spec,
##   front_axis +Z, kit village_r2, tris; intact breakables carry broken {xn, xp} and remnant_box; broken glbs
##   broken_of, remnant_side, remnant_box (center / size / height_m as in the contract);
## - bounds: the mesh inside the nominal footprint box and between the ground and height_m (2 cm);
## - triangles = extras.tris, intact <= 4000, broken <= 3000;
## - materials: every surface is the shared world_village_farm.tres instance (one material for the part);
## - UVs inside 0..1 (one atlas). Exit 1 on any failure.

const SPEC := "res://assets/source/world/village/farm/specs/farm.json"
const MAT := "res://assets/textures/world/village/farm/world_village_farm.tres"
const DIR := "res://assets/models/world/village/"
const TOL := 0.02
const GLB_MAGIC := 0x46546c67
const JSON_CHUNK := 0x4e4f534a

var _failures := 0


func _initialize() -> void:
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SPEC))
	var args := OS.get_cmdline_user_args()
	var n := 0
	for id: String in spec["props"].keys():
		if id.begins_with("_"):
			continue
		if not args.is_empty() and not args.has(id):
			continue
		var p: Dictionary = spec["props"][id]
		_check(id, id, p, "")
		n += 1
		if p.has("breakable"):
			for side: String in ["xn", "xp"]:
				_check(id + "_broken_" + side, id, p, side)
				n += 1
	print("FARM: %d glbs checked, %d failures" % [n, _failures])
	quit(1 if _failures > 0 else 0)


func _fail(id: String, msg: String) -> void:
	_failures += 1
	printerr("FAIL %s: %s" % [id, msg])


func _remnant(p: Dictionary, side: String) -> Dictionary:
	var fx := float(p["footprint_m"][0])
	var fz := float(p["footprint_m"][1])
	var rd := float(p["breakable"]["rd"])
	var cx := -fx / 2.0 + 0.15 + rd / 2.0
	if side == "xp":
		cx = -cx
	return {"center": [cx, 0.0], "size": [rd, fz - 0.3], "height_m": float(p["breakable"]["rh"])}


func _same_box(a: Variant, b: Dictionary) -> bool:
	if not a is Dictionary:
		return false
	var d: Dictionary = a
	for k: String in ["center", "size"]:
		var x: Array = d.get(k, [])
		var y: Array = b[k]
		if x.size() != 2 or absf(float(x[0]) - float(y[0])) > 1e-3 or absf(float(x[1]) - float(y[1])) > 1e-3:
			return false
	return absf(float(d.get("height_m", -1.0)) - float(b["height_m"])) < 1e-3


func _check(gid: String, pid: String, p: Dictionary, side: String) -> void:
	var path := DIR + gid + ".glb"
	if not FileAccess.file_exists(path):
		_fail(gid, "missing " + path)
		return
	var ex := _root_extras(path, gid)
	var fp: Array = p["footprint_m"]
	var h := float(p["height_m"])
	if ex.get("prop_id", "") != gid or ex.get("fit", "") != "stretch" or ex.get("front_axis", "") != "+Z" \
			or ex.get("kit", "") != "village_r2":
		_fail(gid, "extras prop_id / fit / front_axis / kit: %s" % ex)
	var efp: Array = ex.get("footprint_m", [])
	if efp.size() != 2 or absf(float(efp[0]) - float(fp[0])) > 1e-4 or absf(float(efp[1]) - float(fp[1])) > 1e-4 \
			or absf(float(ex.get("height_m", -1.0)) - h) > 1e-4:
		_fail(gid, "extras footprint / height %s %s vs spec %s %s" % [efp, ex.get("height_m"), fp, h])
	if p.has("breakable"):
		if side == "":
			var br: Dictionary = ex.get("broken", {})
			if br.get("xn", "") != pid + "_broken_xn" or br.get("xp", "") != pid + "_broken_xp":
				_fail(gid, "extras.broken %s" % br)
			var rb: Dictionary = ex.get("remnant_box", {})
			if not _same_box(rb.get("xn"), _remnant(p, "xn")) or not _same_box(rb.get("xp"), _remnant(p, "xp")):
				_fail(gid, "extras.remnant_box %s" % rb)
		else:
			if ex.get("broken_of", "") != pid or ex.get("remnant_side", "") != side \
					or not _same_box(ex.get("remnant_box"), _remnant(p, side)):
				_fail(gid, "broken extras %s" % ex)
	var packed := load(path) as PackedScene
	if packed == null:
		_fail(gid, "cannot load (run godot --import)")
		return
	var root := packed.instantiate() as Node3D
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	var bodies := 0
	for node: Node in meshes:
		var nm := String(node.name)
		if nm == "Body":
			bodies += 1
		elif (nm.begins_with("roof") or nm.begins_with("beam")) and side == "" and p.has("breakable"):
			var ne: Dictionary = node.get_meta("extras", {})
			if not ne.has("anim") or not ne.has("hinge_axis"):
				_fail(gid, "node %s without anim extras: %s" % [nm, ne])
		else:
			_fail(gid, "unexpected mesh node %s" % nm)
	if bodies != 1:
		_fail(gid, "expected one MeshInstance3D Body, found %s" % [meshes.map(func(x: Node) -> String: return x.name)])
	if side == "" and p.has("breakable") and (ex.get("anim_nodes", []) as Array).is_empty():
		_fail(gid, "extras.anim_nodes empty")
	var tris := 0
	var aabb := AABB()
	var first := true
	for node: Node in meshes:
		var mi := node as MeshInstance3D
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
					_fail(gid, "UV outside 0..1: %s" % t)
					break
			var mat := mi.get_active_material(s)
			if mat == null or mat.resource_path != MAT:
				_fail(gid, "surface %d material %s, want %s" % [s, mat.resource_path if mat != null else "null", MAT])
	if aabb.position.x < -float(fp[0]) / 2 - TOL or aabb.end.x > float(fp[0]) / 2 + TOL \
			or aabb.position.z < -float(fp[1]) / 2 - TOL or aabb.end.z > float(fp[1]) / 2 + TOL \
			or aabb.position.y < -TOL or aabb.end.y > h + TOL:
		_fail(gid, "bounds %s outside the footprint box %s x %s h %s" % [aabb, fp[0], fp[1], h])
	if tris != int(ex.get("tris", -1)):
		_fail(gid, "triangles %d != extras.tris %s" % [tris, ex.get("tris")])
	var budget := 4000 if side == "" else 3000
	if tris > budget:
		_fail(gid, "triangles %d over budget %d" % [tris, budget])
	print("FARM %s %sx%s h%s tris=%d bounds x [%.2f, %.2f] z [%.2f, %.2f] y [%.2f, %.2f]" % [gid, fp[0], fp[1], h, tris,
			aabb.position.x, aabb.end.x, aabb.position.z, aabb.end.z, aabb.position.y, aabb.end.y])
	root.free()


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

extends SceneTree
## Headless check of the village houses (kit r2, part village_houses). Run `godot --headless --path . --import` first:
##   godot --headless --path . --script res://assets/source/world/village/houses/check_houses.gd [-- <id> ...]
## For every house of assets/source/world/village/houses/specs/houses.json (or the ids given) and its two broken glbs:
## - nodes: exactly one Body (no TeamMarker / Wreck); intact houses also roof_* / beam_* animation nodes (extras anim /
##   hinge_axis, root extras anim_nodes); triangles counted over all nodes;
## - glb root extras (raw GLB JSON): prop_id, fit stretch, footprint_m / height_m = the spec, front_axis +Z, kit
##   village_r2, tris; intact: broken {xn, xp}; broken: broken_of, remnant_side, remnant_box (centre, size, height = rh);
## - bounds: every mesh inside the nominal footprint box and between the ground and height_m (2 cm); broken: under rh,
##   and outside the remnant box under 0.35 m (sampled per vertex);
## - triangles = extras.tris, within 4000 (intact) / 3000 (broken);
## - materials: every surface is the shared world_village_houses.tres instance; UVs inside 0..1 (one atlas).
## Exit 1 on any failure.

const SPEC := "res://assets/source/world/village/houses/specs/houses.json"
const DIR := "res://assets/models/world/village/"
const MAT := "res://assets/textures/world/village/houses/world_village_houses.tres"
const TOL := 0.02
const DEBRIS_MAX := 0.35
const BUDGET_INTACT := 4000
const BUDGET_BROKEN := 3000
const GLB_MAGIC := 0x46546c67
const JSON_CHUNK := 0x4e4f534a

var _failures := 0
var _checked := 0


func _initialize() -> void:
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SPEC))
	var args := OS.get_cmdline_user_args()
	for id: String in spec["props"].keys():
		if id.begins_with("_") or (not args.is_empty() and not args.has(id)):
			continue
		var p: Dictionary = spec["props"][id]
		_check(id, p, "")
		_check(id + "_broken_xn", p, "xn")
		_check(id + "_broken_xp", p, "xp")
	print("HOUSES: %d glbs checked, %d failures" % [_checked, _failures])
	quit(1 if _failures > 0 else 0)


func _fail(id: String, msg: String) -> void:
	_failures += 1
	printerr("FAIL %s: %s" % [id, msg])


func _check(id: String, p: Dictionary, side: String) -> void:
	_checked += 1
	var path := DIR + id + ".glb"
	if not FileAccess.file_exists(path):
		_fail(id, "missing " + path)
		return
	var ex := _root_extras(path, id)
	var fp: Array = p["footprint_m"]
	var fx := float(fp[0])
	var fz := float(fp[1])
	var h := float(p["height_m"])
	var rd := float(p["rd"])
	var rh := float(p["rh"])
	if ex.get("prop_id", "") != id or ex.get("fit", "") != "stretch" or ex.get("front_axis", "") != "+Z" \
			or ex.get("kit", "") != "village_r2" or ex.get("origin", "") != "footprint_center_ground":
		_fail(id, "extras prop_id / fit / front_axis / kit / origin: %s" % ex)
	var efp: Array = ex.get("footprint_m", [])
	if efp.size() != 2 or absf(float(efp[0]) - fx) > 1e-4 or absf(float(efp[1]) - fz) > 1e-4 \
			or absf(float(ex.get("height_m", -1.0)) - h) > 1e-4:
		_fail(id, "extras footprint / height %s %s vs spec %s %s" % [efp, ex.get("height_m"), fp, h])
	var rx0 := -fx / 2.0 + 0.15
	var rx1 := rx0 + rd
	if side == "":
		var br: Dictionary = ex.get("broken", {})
		if br.get("xn", "") != id + "_broken_xn" or br.get("xp", "") != id + "_broken_xp":
			_fail(id, "extras.broken %s" % br)
	else:
		var rb: Dictionary = ex.get("remnant_box", {})
		var c: Array = rb.get("center", [99, 99])
		var sz: Array = rb.get("size", [0, 0])
		var want_cx := (rx0 + rx1) / 2.0 * (-1.0 if side == "xp" else 1.0)
		if ex.get("remnant_side", "") != side or absf(float(c[0]) - want_cx) > 1e-3 or absf(float(c[1])) > 1e-3 \
				or absf(float(sz[0]) - rd) > 1e-3 or absf(float(sz[1]) - (fz - 0.3)) > 1e-3 \
				or absf(float(rb.get("height_m", -1)) - rh) > 1e-3:
			_fail(id, "extras remnant_box / side %s %s" % [rb, ex.get("remnant_side")])
		if side == "xp":
			var t := rx0
			rx0 = -rx1
			rx1 = -t
	var packed := load(path) as PackedScene
	if packed == null:
		_fail(id, "cannot load (run godot --import)")
		return
	var root := packed.instantiate() as Node3D
	for n: String in ["TeamMarker", "Wreck"]:
		if root.find_child(n, true, false) != null:
			_fail(id, "unexpected node " + n)
	var bodies := root.find_children("Body", "", true, false)
	if bodies.size() != 1:
		_fail(id, "expected exactly one Body, found %d" % bodies.size())
		root.free()
		return
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var nm := String(node.name)
		if nm == "Body":
			continue
		if (nm.begins_with("roof") or nm.begins_with("beam")) and side == "":
			var ne: Dictionary = node.get_meta("extras", {})
			if not ne.has("anim") or not ne.has("hinge_axis"):
				_fail(id, "node %s without anim extras: %s" % [nm, ne])
		else:
			_fail(id, "unexpected mesh node %s" % nm)
	if side == "" and (ex.get("anim_nodes", []) as Array).is_empty():
		_fail(id, "extras.anim_nodes empty")
	var tris := 0
	var aabb := AABB()
	var first := true
	var z_out := 0.0
	var stack: Array[Node] = [root]  # Body and its roof_* / beam_* siblings: triangles counted over all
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
			if side != "":
				for v in vtx:
					var w := xf * v
					if w.x < rx0 - TOL or w.x > rx1 + TOL:
						z_out = maxf(z_out, w.y)
			var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
			for t in uv:
				if t.x < -0.0001 or t.x > 1.0001 or t.y < -0.0001 or t.y > 1.0001:
					_fail(id, "UV outside 0..1: %s" % t)
					break
			var mat := mi.get_active_material(s)
			if mat == null or mat.resource_path != MAT:
				_fail(id, "surface %d material %s, want %s" % [s, mat.resource_path if mat != null else "null", MAT])
	var top := h if side == "" else rh
	if aabb.position.x < -fx / 2 - TOL or aabb.end.x > fx / 2 + TOL or aabb.position.z < -fz / 2 - TOL \
			or aabb.end.z > fz / 2 + TOL or aabb.position.y < -TOL or aabb.end.y > top + TOL:
		_fail(id, "bounds %s outside the box %s x %s h %s" % [aabb, fx, fz, top])
	if side != "" and z_out > DEBRIS_MAX + TOL:
		_fail(id, "debris outside the remnant box up to %.2f m (> %.2f)" % [z_out, DEBRIS_MAX])
	if tris != int(ex.get("tris", -1)):
		_fail(id, "triangles %d != extras.tris %s" % [tris, ex.get("tris")])
	var budget := BUDGET_INTACT if side == "" else BUDGET_BROKEN
	if tris > budget:
		_fail(id, "triangles %d over budget %d" % [tris, budget])
	print("HOUSE %s %sx%s h%s tris=%d fill x %.2f z %.2f y %.2f%s" % [id, fx, fz, h, tris, aabb.size.x / fx,
			aabb.size.z / fz, aabb.end.y / h, ("" if side == "" else " outside-remnant max y %.2f" % z_out)])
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

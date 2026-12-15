extends SceneTree
## Headless check of the town kit (vt_*, parts church / buildings / props). Run `godot --headless --path . --import` first:
##   godot --headless --path . --script res://assets/source/world/town/check_town.gd [-- <id> ...]
## For every prop of assets/source/world/town/specs/{church,buildings,props}.json (or the ids given) and the broken glbs:
## - nodes: exactly one Body; intact breakable buildings also roof_* / beam_* mesh nodes, each with extras
##   {anim: roof|beam, hinge_axis}; broken glbs and decor only Body; no TeamMarker / Wreck;
## - glb root extras (raw GLB JSON): prop_id, footprint_m / height_m = the spec, front_axis +Z, kit town, tris; intact
##   breakable: broken {xn, xp}, anim_nodes; broken: broken_of, remnant_side, remnant_box (centre, size, height = rh);
## - bounds: every mesh inside the nominal footprint box (or the spec's check_box) and between the ground and height_m
##   (2 cm); broken: under rh, and outside the remnant box under 0.35 m (sampled per vertex);
## - triangles = extras.tris, within the spec budget;
## - materials: every surface is the part's shared world_town_<part>.tres; UVs inside 0..1 (one atlas).
## Exit 1 on any failure.

const PARTS := ["church", "buildings", "props"]
const SPEC_DIR := "res://assets/source/world/town/specs/"
const DIR := "res://assets/models/world/town/"
const TEX := "res://assets/textures/world/town/"
const TOL := 0.02
const DEBRIS_MAX := 0.35
const GLB_MAGIC := 0x46546c67
const JSON_CHUNK := 0x4e4f534a

var _failures := 0
var _checked := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for part: String in PARTS:
		var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SPEC_DIR + part + ".json"))
		var mat := TEX + part + "/world_town_" + part + ".tres"
		for id: String in spec["props"].keys():
			if id.begins_with("_") or (not args.is_empty() and not args.has(id)):
				continue
			var p: Dictionary = spec["props"][id]
			var brk := p.has("rd") or p.has("rd_xn")
			_check(id, p, "", mat, brk)
			if brk:
				_check(id + "_broken_xn", p, "xn", mat, brk)
				_check(id + "_broken_xp", p, "xp", mat, brk)
	print("TOWN: %d glbs checked, %d failures" % [_checked, _failures])
	quit(1 if _failures > 0 else 0)


func _fail(id: String, msg: String) -> void:
	_failures += 1
	printerr("FAIL %s: %s" % [id, msg])


func _rdh(p: Dictionary, side: String) -> Vector2:
	var rd := float(p.get("rd_" + side, p.get("rd", 0.0)))
	var rh := float(p.get("rh_" + side, p.get("rh", 0.0)))
	return Vector2(rd, rh)


func _check(id: String, p: Dictionary, side: String, mat_path: String, brk: bool) -> void:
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
	if ex.get("prop_id", "") != id or ex.get("front_axis", "") != "+Z" or ex.get("kit", "") != "town":
		_fail(id, "extras prop_id / front_axis / kit: %s" % ex)
	var efp: Array = ex.get("footprint_m", [])
	if efp.size() != 2 or absf(float(efp[0]) - fx) > 1e-4 or absf(float(efp[1]) - fz) > 1e-4 \
			or absf(float(ex.get("height_m", -1.0)) - h) > 1e-4:
		_fail(id, "extras footprint / height %s %s vs spec %s %s" % [efp, ex.get("height_m"), fp, h])
	# check box in Godot axes: Blender x -> x, Blender y -> -z
	var cb: Array = p.get("check_box", [-fx / 2.0, fx / 2.0, -fz / 2.0, fz / 2.0])
	var bx0 := float(cb[0])
	var bx1 := float(cb[1])
	var bz0 := -float(cb[3])
	var bz1 := -float(cb[2])
	var rx0 := 0.0
	var rx1 := 0.0
	var rh := 0.0
	if side == "" and brk:
		var br: Dictionary = ex.get("broken", {})
		if br.get("xn", "") != id + "_broken_xn" or br.get("xp", "") != id + "_broken_xp":
			_fail(id, "extras.broken %s" % br)
		if (ex.get("anim_nodes", []) as Array).is_empty():
			_fail(id, "extras.anim_nodes empty")
	elif side != "":
		var r := _rdh(p, side)
		rh = r.y
		rx0 = -fx / 2.0 + 0.15
		rx1 = rx0 + r.x
		if side == "xp":
			var t := rx0
			rx0 = -rx1
			rx1 = -t
		var rb: Dictionary = ex.get("remnant_box", {})
		var c: Array = rb.get("center", [99, 99])
		var sz: Array = rb.get("size", [0, 0])
		if ex.get("remnant_side", "") != side or absf(float(c[0]) - (rx0 + rx1) / 2.0) > 1e-3 or absf(float(c[1])) > 1e-3 \
				or absf(float(sz[0]) - r.x) > 1e-3 or absf(float(sz[1]) - (fz - 0.3)) > 1e-3 \
				or absf(float(rb.get("height_m", -1)) - rh) > 1e-3 or ex.get("broken_of", "") != p.get("_id", id.split("_broken_")[0]):
			_fail(id, "extras remnant_box / side / broken_of %s %s" % [rb, ex.get("remnant_side")])
	var packed := load(path) as PackedScene
	if packed == null:
		_fail(id, "cannot load (run godot --import)")
		return
	var root := packed.instantiate() as Node3D
	for n: String in ["TeamMarker", "Wreck"]:
		if root.find_child(n, true, false) != null:
			_fail(id, "unexpected node " + n)
	var meshes: Array[MeshInstance3D] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		stack.append_array(cur.get_children())
		if cur is MeshInstance3D:
			meshes.append(cur as MeshInstance3D)
	var bodies := 0
	var anim := 0
	for mi in meshes:
		var nm := String(mi.name)
		if nm == "Body":
			bodies += 1
		elif nm.begins_with("roof") or nm.begins_with("beam"):
			anim += 1
			if side != "" or not brk:
				_fail(id, "animation node %s on a broken / decor glb" % nm)
			var ne: Dictionary = mi.get_meta("extras", {})
			if not ne.has("anim") or not ne.has("hinge_axis"):
				_fail(id, "node %s without anim extras: %s" % [nm, ne])
		else:
			_fail(id, "unexpected mesh node " + nm)
	if bodies != 1:
		_fail(id, "expected exactly one Body, found %d" % bodies)
	var tris := 0
	var aabb := AABB()
	var first := true
	var z_out := 0.0
	for mi in meshes:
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
			if mat == null or mat.resource_path != mat_path:
				_fail(id, "%s surface %d material %s, want %s" % [mi.name, s, mat.resource_path if mat != null else "null", mat_path])
	var top := h if side == "" else rh
	if aabb.position.x < bx0 - TOL or aabb.end.x > bx1 + TOL or aabb.position.z < bz0 - TOL \
			or aabb.end.z > bz1 + TOL or aabb.position.y < -TOL or aabb.end.y > top + TOL:
		_fail(id, "bounds %s outside the box x [%s, %s] z [%s, %s] h %s" % [aabb, bx0, bx1, bz0, bz1, top])
	if side != "" and z_out > DEBRIS_MAX + TOL:
		_fail(id, "debris outside the remnant box up to %.2f m (> %.2f)" % [z_out, DEBRIS_MAX])
	if tris != int(ex.get("tris", -1)):
		_fail(id, "triangles %d != extras.tris %s" % [tris, ex.get("tris")])
	var bud: Array = p.get("budget", [4000, 3000])
	var budget := int(bud[0]) if side == "" else int(bud[1])
	if tris > budget:
		_fail(id, "triangles %d over budget %d" % [tris, budget])
	print("TOWN %s %sx%s h%s tris=%d nodes=%d (anim %d) fill x %.2f z %.2f y %.2f%s" % [id, fx, fz, h, tris, meshes.size(), anim,
			aabb.size.x / fx, aabb.size.z / fz, aabb.end.y / h, ("" if side == "" else " outside-remnant max y %.2f" % z_out)])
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

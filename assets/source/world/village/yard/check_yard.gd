extends SceneTree
## Headless contract check of the village kit r2 yard props (run `godot --headless --path . --import` first):
##   godot --headless --path . --script res://assets/source/world/village/yard/check_yard.gd [-- prop_id ...]
## (adapted from assets/source/world/nature/check_nature.gd). For every prop of specs/yard.json: glb exists and loads;
## root extras (raw GLB JSON) match the spec and the village kit contract (prop_id, fit, footprint_m, height_m, blocks,
## tris, front_axis +Z, origin, kit village_r2, part yard, segment_m for tiles, broken / broken_of); one MeshInstance3D
## Body; every vertex inside the nominal footprint box (2 cm) and between the ground and height_m (broken tiles: under
## rubble_max_m); triangle count equals the extras; every surface uses the shared world_village_yard.tres material and
## has atlas UVs inside 0..1; no triangle wound against its normals; tile props: the vertex rings at x = -segment/2 and
## +segment/2 match (positions and smooth normals; faces of half pieces leaning along X may match mirrored). Also the three atlas textures: VRAM compressed with mipmaps.
## Exit 1 on any failure.

const SPEC_PATH := "res://assets/source/world/village/yard/specs/yard.json"
const MODEL_DIR := "res://assets/models/world/village/"
const TEX_DIR := "res://assets/textures/world/village/yard/"
const MAT_BODY := TEX_DIR + "world_village_yard.tres"
const MAT_CANOPY := MAT_BODY
const TOL := 0.02
const GLB_MAGIC := 0x46546c67
const JSON_CHUNK := 0x4e4f534a

var _failures := 0


func _initialize() -> void:
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SPEC_PATH))
	var props: Dictionary = spec["props"]
	var only: PackedStringArray = OS.get_cmdline_user_args()
	var ids: Array[String] = []
	for k: String in props.keys():
		if k.begins_with("_"):
			continue
		if only.is_empty() or only.has(k):
			ids.append(k)
	var total := 0
	for pid: String in ids:
		total += _check_prop(pid, props[pid])
	_check_textures()
	print("YARD: %d props checked, %d triangles in all, %d failures" % [ids.size(), total, _failures])
	quit(1 if _failures > 0 else 0)


func _check_prop(pid: String, sp: Dictionary) -> int:
	var path := MODEL_DIR + pid + ".glb"
	if not FileAccess.file_exists(path):
		_fail(pid, "missing " + path)
		return 0
	var doc := _read_glb(path)
	var extras := {}
	for n: Dictionary in doc.get("nodes", []):
		if n.get("name", "") == pid:
			extras = n.get("extras", {})
	_check_extras(pid, sp, extras)
	var packed := load(path) as PackedScene
	if packed == null:
		_fail(pid, "cannot load (run --import)")
		return 0
	var scene := packed.instantiate() as Node3D
	var is_tree: bool = sp.has("canopy_radius_m")
	var wanted: Array[String] = []
	wanted.assign(["Trunk", "Canopy"] if is_tree else ["Body"])
	var meshes: Array[MeshInstance3D] = []
	_collect(scene, meshes)
	for node_name: String in wanted:
		var hits := meshes.filter(func(m: MeshInstance3D) -> bool: return m.name == node_name)
		if hits.size() != 1:
			_fail(pid, "expected exactly one MeshInstance3D named %s, found %d" % [node_name, hits.size()])
	for m: MeshInstance3D in meshes:
		if not wanted.has(String(m.name)):
			_fail(pid, "unexpected mesh node " + m.name)
	var fp: Array = sp["footprint_m"]
	var hx: float = float(fp[0]) / 2.0
	var hz: float = float(fp[1]) / 2.0
	var h: float = float(sp.get("rubble_max_m", sp["height_m"]))
	var ymin: float = -float(sp.get("below_ground_m", 0.0))
	var tris := 0
	var wind_pos := 0
	var wind_neg := 0
	var all_box := AABB()
	var first := true
	for m: MeshInstance3D in meshes:
		var xf := _rel(scene, m)
		var expected_mat := MAT_CANOPY if m.name == &"Canopy" else MAT_BODY
		for s in m.mesh.get_surface_count():
			var mat := m.get_active_material(s)
			if mat == null or mat.resource_path != expected_mat:
				_fail(pid, "%s surface %d material %s, expected %s" % [m.name, s, mat.resource_path if mat else "null", expected_mat])
			var arr := m.mesh.surface_get_arrays(s)
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			tris += (idx.size() if idx.size() > 0 else verts.size()) / 3
			var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
			if uvs.size() != verts.size():
				_fail(pid, "%s surface %d has no atlas UVs" % [m.name, s])
			else:
				for uv: Vector2 in uvs:
					if uv.x < -0.001 or uv.x > 1.001 or uv.y < -0.001 or uv.y > 1.001:
						_fail(pid, "%s UV %s outside 0..1" % [m.name, uv])
						break
			for t in range(0, idx.size(), 3):
				var a := verts[idx[t]]
				var fn := (verts[idx[t + 1]] - a).cross(verts[idx[t + 2]] - a)
				if fn.length() < 1e-9:
					continue
				var vn := nrm[idx[t]] + nrm[idx[t + 1]] + nrm[idx[t + 2]]
				if fn.dot(vn) > 0.0:
					wind_pos += 1
				else:
					wind_neg += 1
			var rmax := 0.0
			for v: Vector3 in verts:
				var p := xf * v
				if first:
					all_box = AABB(p, Vector3.ZERO)
					first = false
				else:
					all_box = all_box.expand(p)
				rmax = maxf(rmax, Vector2(p.x, p.z).length())
			if m.name == &"Canopy":
				var r: float = float(sp["canopy_radius_m"])
				if rmax > r + TOL:
					_fail(pid, "canopy radius %.3f > %.2f" % [rmax, r])
				print("  %s canopy radius %.3f (limit %.2f)" % [pid, rmax, r])
	var lo := all_box.position
	var hi := all_box.end
	var canopy_free_box := _box_without_canopy(scene, meshes)
	var blo := canopy_free_box.position
	var bhi := canopy_free_box.end
	if blo.x < -hx - TOL or bhi.x > hx + TOL or blo.z < -hz - TOL or bhi.z > hz + TOL:
		_fail(pid, "mesh x %.3f..%.3f z %.3f..%.3f outside footprint %s" % [blo.x, bhi.x, blo.z, bhi.z, fp])
	if lo.y < ymin - TOL or hi.y > h + TOL:
		_fail(pid, "mesh y %.3f..%.3f outside %.2f..%.2f" % [lo.y, hi.y, ymin, h])
	if int(extras.get("tris", -1)) != tris:
		_fail(pid, "extras tris %s != mesh %d" % [extras.get("tris"), tris])
	# winding vs shading normal: Godot culls back faces, so one triangle wound against its normals is a hole
	var flipped := mini(wind_pos, wind_neg)
	if flipped > 0:
		_fail(pid, "%d of %d triangles wound against their normals (holes with back-face culling)" % [flipped, wind_pos + wind_neg])
	var seam := ""
	if sp["fit"] == "tile":
		seam = _check_seam(pid, scene, meshes, float(sp["segment_m"]))
	print("PROP %-18s fit %-7s blocks %-4s footprint %s h %.2f | x %.3f..%.3f z %.3f..%.3f y %.3f..%.3f | tris %d %s" % [
		pid, sp["fit"], sp["blocks"], fp, h, lo.x, hi.x, lo.z, hi.z, lo.y, hi.y, tris, seam + (" | winding ok" if flipped == 0 else "")])
	scene.free()
	return tris


func _box_without_canopy(scene: Node3D, meshes: Array[MeshInstance3D]) -> AABB:
	var box := AABB()
	var first := true
	for m: MeshInstance3D in meshes:
		if m.name == &"Canopy":
			continue
		var b := _rel(scene, m) * m.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


func _check_extras(pid: String, sp: Dictionary, ex: Dictionary) -> void:
	if ex.is_empty():
		_fail(pid, "no root extras on node " + pid)
		return
	if ex.get("prop_id", "") != pid:
		_fail(pid, "extras prop_id %s" % ex.get("prop_id"))
	if not ["stretch", "tile", "scatter"].has(ex.get("fit", "")) or ex.get("fit") != sp["fit"]:
		_fail(pid, "extras fit %s (spec %s)" % [ex.get("fit"), sp["fit"]])
	if not ["high", "low", "none"].has(ex.get("blocks", "")) or ex.get("blocks") != sp["blocks"]:
		_fail(pid, "extras blocks %s (spec %s)" % [ex.get("blocks"), sp["blocks"]])
	var fp: Variant = ex.get("footprint_m")
	if not (fp is Array and fp.size() == 2 and is_equal_approx(float(fp[0]), float(sp["footprint_m"][0])) \
			and is_equal_approx(float(fp[1]), float(sp["footprint_m"][1]))):
		_fail(pid, "extras footprint_m %s (spec %s)" % [fp, sp["footprint_m"]])
	if not is_equal_approx(float(ex.get("height_m", -1.0)), float(sp["height_m"])):
		_fail(pid, "extras height_m %s" % ex.get("height_m"))
	if not (ex.get("tris") is float or ex.get("tris") is int):
		_fail(pid, "extras tris missing")
	if sp["fit"] == "tile" and not is_equal_approx(float(ex.get("segment_m", -1.0)), float(sp["segment_m"])):
		_fail(pid, "extras segment_m %s" % ex.get("segment_m"))
	for kv: Array in [["front_axis", "+Z"], ["origin", "footprint_center_ground"], ["kit", "village_r2"], ["part", "yard"]]:
		if ex.get(kv[0], "") != kv[1]:
			_fail(pid, "extras %s %s (want %s)" % [kv[0], ex.get(kv[0]), kv[1]])
	for k: String in ["broken", "broken_of"]:
		if sp.has(k) and ex.get(k, "") != sp[k]:
			_fail(pid, "extras %s %s (spec %s)" % [k, ex.get(k), sp[k]])
		if sp.has(k) and not FileAccess.file_exists(MODEL_DIR + String(sp[k]) + ".glb"):
			_fail(pid, "%s glb missing: %s" % [k, sp[k]])


func _check_seam(pid: String, scene: Node3D, meshes: Array[MeshInstance3D], seg: float) -> String:
	var ends: Array[Dictionary] = [{}, {}]
	for m: MeshInstance3D in meshes:
		var xf := _rel(scene, m)
		for s in m.mesh.get_surface_count():
			var arr := m.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for i in verts.size():
				var p := xf * verts[i]
				for e in 2:
					var ex: float = -seg / 2.0 if e == 0 else seg / 2.0
					if absf(p.x - ex) < 0.002:
						var key := "%d,%d" % [roundi(p.y * 500.0), roundi(p.z * 500.0)]
						if not ends[e].has(key):
							ends[e][key] = []
						if absf(norms[i].x) < 0.9:
							ends[e][key].append(norms[i])
	var missing := 0
	var bad_n := 0
	for key: String in ends[0].keys():
		if not ends[1].has(key):
			missing += 1
			continue
		for n0: Vector3 in ends[0][key]:
			var best := -2.0
			for n1: Vector3 in ends[1][key]:
				best = maxf(best, n0.dot(n1))
				# half pieces mirrored at the joint (half piers / posts / pier stubs): a face that only touches the
				# joint at a point or edge and leans along X has the mirrored normal as its twin (it faces away)
				if absf(n0.x) > 0.15:
					best = maxf(best, n0.dot(Vector3(-n1.x, n1.y, n1.z)))
			if not ends[1][key].is_empty() and best < 0.99:
				bad_n += 1
	for key: String in ends[1].keys():
		if not ends[0].has(key):
			missing += 1
	if missing > 0:
		_fail(pid, "tile seam: %d end vertices without a twin at the other end" % missing)
	if bad_n > 0:
		_fail(pid, "tile seam: %d end normals differ from the other end" % bad_n)
	return "| seam %d/%d end points matched, normals ok=%s" % [ends[0].size() - missing, ends[0].size(), bad_n == 0]


func _check_textures() -> void:
	var vram := 0
	for kind: String in ["albedo", "normal", "orm"]:
		var p := TEX_DIR + "world_village_yard_%s.png" % kind
		var tex := load(p) as Texture2D
		if tex == null:
			_fail("atlas", "cannot load " + p)
			continue
		var img := tex.get_image()
		if img == null or not img.is_compressed() or not img.has_mipmaps():
			_fail("atlas", "%s not VRAM compressed with mipmaps" % p)
			continue
		vram += img.get_data_size()
		print("  atlas %s %dx%d format %d mipmaps %s %.2f MB" % [kind, img.get_width(), img.get_height(), img.get_format(),
			img.has_mipmaps(), img.get_data_size() / 1048576.0])
	for p: String in [MAT_BODY]:
		if load(p) == null:
			_fail("atlas", "cannot load " + p)
	print("  atlas VRAM %.2f MB" % (vram / 1048576.0))


func _collect(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_collect(c, out)


func _rel(root: Node3D, node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var c: Node = node
	while c != null and c != root:
		if c is Node3D:
			t = (c as Node3D).transform * t
		c = c.get_parent()
	return t


func _read_glb(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_32() != GLB_MAGIC:
		return {}
	f.get_32()
	var length := f.get_32()
	while f.get_position() + 8 <= length:
		var clen := f.get_32()
		var ctype := f.get_32()
		if ctype == JSON_CHUNK:
			var parsed: Variant = JSON.parse_string(f.get_buffer(clen).get_string_from_utf8())
			return parsed if parsed is Dictionary else {}
		f.seek(f.get_position() + clen)
	return {}


func _fail(pid: String, msg: String) -> void:
	_failures += 1
	printerr("FAIL %s: %s" % [pid, msg])

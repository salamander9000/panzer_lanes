extends SceneTree
## Hit boxes vs the model, as numbers (B067). Prints, headless, for pz4g and m4_75 in every configuration with and
## without each kit: the composed hull and turret boxes (hull frame, -Z forward: centre x / z, extents, y range) and
## the pivot; then the measured extents of the pz4g glb (Hull, Turret, Gun subtrees, Muzzle, Turret origin, tracks,
## whole model, top-level nodes) and what the view does with the configuration / kit model keys. Nothing is changed.
## Run: godot --headless --path . --script res://tools/hitbox_compare.gd

const MODEL_PATHS: Array[String] = [
	"res://assets/models/tanks/pz4g.glb",
	"res://assets/models/tanks/pz4g_variants.glb",
	"res://assets/models/tanks/m4_75.glb",   # not in models.json yet (the view draws the greybox); numbers for when it is
]

# tank id -> [configuration, gun] pairs (the guns each configuration offers)
const SETUPS: Dictionary = {
	"pz4g": [["short_75", "kwk37_l24"], ["long_75", "kwk40_l43"], ["long_75", "kwk40_l48"], ["howitzer_105", "kwk_105_pz4"]],
	"m4_75": [["gun_75", "m3_75"], ["gun_76", "m1a1_76"], ["howitzer_105", "m4_105"]],
}
const KITS: Dictionary = {
	"pz4g": ["", "pz4_front_plates", "pz4_schuerzen"],
	"m4_75": ["", "m4_front_applique", "m4_side_applique"],
}


func _init() -> void:
	var db := DataDB.new()
	var errors := db.load_dir("res://data")
	if not errors.is_empty():
		printerr("data problems: ", errors)
		quit(1)
		return
	var rules := SimRules.from_dicts(db.rules("sim"), db.rules("armour"))
	print("== sim boxes (hull frame, -Z forward; centre x,z; size w x l; y range) ==")
	for tank_id: String in SETUPS:
		for cg: Array in SETUPS[tank_id]:
			for kit: String in KITS[tank_id]:
				_print_sim(db, rules, tank_id, {"configuration": cg[0], "gun": cg[1], "kit": kit})
	print("")
	for path in MODEL_PATHS:
		_print_model(path)
	quit(0)


func _print_sim(db: DataDB, rules: SimRules, tank_id: String, loadout: Dictionary) -> void:
	var def := TankDef.compose(db, tank_id, loadout, rules)
	var t := TankState.spawn(0, 0, def, Vector2.ZERO, 0.0)   # heading 0 = north = -Z: sim y is world z
	var h := t.hull_obb()
	var line := "%s %s/%s kit=%s: hull c(%.2f,%.2f) %.2f x %.2f y0..%.2f" % [tank_id, loadout["configuration"], loadout["gun"],
		loadout["kit"] if loadout["kit"] != "" else "-", h.center.x, h.center.y, 2.0 * h.half_wid, 2.0 * h.half_len, def.hull_height_m]
	var tb := t.turret_obb()
	if tb != null:
		line += " | turret c(%.2f,%.2f) %.2f x %.2f y%.2f..%.2f | pivot z %.2f (offset %.2f, box_offset %.2f)" % [tb.center.x, tb.center.y,
			2.0 * tb.half_wid, 2.0 * tb.half_len, def.turret_ring_height_m, def.turret_top_m(), t.pivot().y, def.pivot_offset_m,
			def.turret_box_offset_m]
	line += " | muzzle z %.2f y%.2f | model hull='%s' turret='%s'" % [t.muzzle().y, def.muzzle_height_m, def.model_hull, def.model_turret]
	print(line)


func _print_model(path: String) -> void:
	var ps := load(path) as PackedScene
	if ps == null:
		print("cannot load ", path)
		return
	var root := ps.instantiate() as Node3D
	print("== model %s ==" % path)
	var tops: PackedStringArray = []
	for c in root.get_children():
		tops.append("%s%s" % [c.name, "" if not (c is Node3D) or (c as Node3D).visible else " (hidden)"])
	print("root '%s' children: %s" % [root.name, ", ".join(tops)])
	var nodes: Dictionary = {}
	for n in ["Hull", "Turret", "Gun", "Muzzle", "TrackL", "TrackR"]:
		nodes[n] = root.find_child(n, true, false)
	print("whole  : ", _fmt(_aabb(root, [])))
	if nodes["Hull"] != null:
		print("Hull   : ", _fmt(_aabb(nodes["Hull"], [nodes["Turret"], nodes["Gun"]])), "  (without Turret / Gun)")
	if nodes["Hull"] != null:
		_print_profile("Hull", nodes["Hull"], [nodes["Turret"], nodes["Gun"]])
	if nodes["Turret"] != null:
		_print_profile("Turret", nodes["Turret"], [nodes["Gun"]])
	if nodes["Turret"] != null:
		print("Turret : ", _fmt(_aabb(nodes["Turret"], [nodes["Gun"]])), "  (without Gun) origin ", _p(nodes["Turret"]))
	if nodes["Gun"] != null:
		print("Gun    : ", _fmt(_aabb(nodes["Gun"], [])), "  origin ", _p(nodes["Gun"]))
	if nodes["Muzzle"] != null:
		print("Muzzle : ", _p(nodes["Muzzle"]))
	for n in ["TrackL", "TrackR"]:
		if nodes[n] != null:
			print("%s: %s" % [n, _fmt(_aabb(nodes[n], []))])
	var wheels := root.find_child("WheelsL", true, false)
	print("WheelsL: ", "present" if wheels != null else "none")
	print("all Node3D names: ", ", ".join(_names(root)))
	root.free()
	print("")


## Transform of [param n] in the model root's frame (the scene is not in the tree, so no global_transform).
func _xf(n: Node3D) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p is Node3D:
		t = (p as Node3D).transform * t
		p = p.get_parent()
	return t


## Vertex extents per height band (0.1 m steps), so thin protrusions (antenna, cupola) show up as a band with few vertices.
func _print_profile(label: String, n: Node, skip: Array) -> void:
	var bands: Dictionary = {}   # band index -> [count, min, max]
	_profile(n, skip, bands)
	var keys := bands.keys()
	keys.sort()
	print("%s profile (height band: vertices, x range, z range):" % label)
	for k: int in keys:
		var b: Array = bands[k]
		var mn: Vector3 = b[1]
		var mx: Vector3 = b[2]
		print("  y %.1f..%.1f: %5d  x %.2f..%.2f  z %.2f..%.2f" % [k * 0.1, k * 0.1 + 0.1, b[0], mn.x, mx.x, mn.z, mx.z])


func _profile(n: Node, skip: Array, bands: Dictionary) -> void:
	if n in skip:
		return
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mi := n as MeshInstance3D
		var xf := _xf(mi)
		for sf in mi.mesh.get_surface_count():
			for v: Vector3 in mi.mesh.surface_get_arrays(sf)[Mesh.ARRAY_VERTEX]:
				var w := xf * v
				var k := int(floor(w.y * 10.0 + 0.0001))
				if not bands.has(k):
					bands[k] = [0, w, w]
				var b: Array = bands[k]
				b[0] += 1
				b[1] = (b[1] as Vector3).min(w)
				b[2] = (b[2] as Vector3).max(w)
	for c in n.get_children():
		_profile(c, skip, bands)


func _p(n: Node3D) -> String:
	var g := _xf(n).origin
	return "(%.3f, %.3f, %.3f)" % [g.x, g.y, g.z]


func _names(n: Node) -> PackedStringArray:
	var out := PackedStringArray()
	for c in n.get_children():
		var vis := "" if not (c is Node3D) or (c as Node3D).visible else "(hidden)"
		out.append(str(c.name) + vis)
		out.append_array(_names(c))
	return out


## World-space AABB of every MeshInstance3D under [param n] (not entering [param skip] nodes; hidden meshes still count).
func _aabb(n: Node, skip: Array) -> AABB:
	var acc: Array[AABB] = []
	_collect(n, skip, acc)
	var box := AABB()
	for i in acc.size():
		box = acc[i] if i == 0 else box.merge(acc[i])
	return box


func _collect(n: Node, skip: Array, acc: Array[AABB]) -> void:
	if n in skip:
		return
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mi := n as MeshInstance3D
		acc.append(_xf(mi) * mi.mesh.get_aabb())
	for c in n.get_children():
		_collect(c, skip, acc)


func _fmt(a: AABB) -> String:
	var e := a.end
	return "x %.2f..%.2f (w %.2f) | y %.2f..%.2f (h %.2f) | z %.2f..%.2f (l %.2f, centre %.2f)" % [a.position.x, e.x, a.size.x,
		a.position.y, e.y, a.size.y, a.position.z, e.z, a.size.z, a.position.z + a.size.z * 0.5]

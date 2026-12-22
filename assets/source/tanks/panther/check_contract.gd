extends SceneTree
## Node contract of the base glb, loaded at runtime (no import, no project files touched).
## godot --headless --path . --script res://<this file> -- <abs path to glb>

func _init() -> void:
	var path: String = OS.get_cmdline_user_args()[0]
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(path, st) != OK:
		print("FAIL cannot load ", path)
		quit(1)
		return
	var scene: Node = doc.generate_scene(st)
	root.add_child(scene)
	var bad := 0
	var want := {"Turret": ["Hull", Vector3(0, 1.88, 0.35)], "Gun": ["Turret", Vector3(0, 0.428, -1.145)],
		"Muzzle": ["Gun", Vector3(0, 0, -4.414)], "TrackL": ["Hull", Vector3.ZERO], "TrackR": ["Hull", Vector3.ZERO],
		"WheelsL": ["Hull", Vector3.ZERO], "WheelsR": ["Hull", Vector3.ZERO]}
	var tris := 0
	for n: String in ["Hull"] + want.keys():
		var node := scene.find_child(n, true, false) as Node3D
		if node == null:
			print("FAIL missing ", n)
			bad += 1
			continue
		if want.has(n):
			var ok: bool = str(node.get_parent().name) == want[n][0] and node.position.distance_to(want[n][1]) < 0.002
			print("%s %s parent %s pos %s" % ["ok  " if ok else "FAIL", n, node.get_parent().name, node.position])
			bad += 0 if ok else 1
		var mi := node as MeshInstance3D
		if mi == null and node is ImporterMeshInstance3D:
			print("     importer mesh ", n)
		if mi != null:
			for s in mi.mesh.get_surface_count():
				var a: Array = mi.mesh.surface_get_arrays(s)
				var t: int = (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
				tris += t
				var mat := mi.mesh.surface_get_material(s)
				var baked := mat.resource_name.ends_with("_body")  # the baked glb names its own body material; before the bake it is the shared palette
				var want_mat := "tank_track" if n.begins_with("Track") else mat.resource_name if baked else "tank_palette"
				var col := a[Mesh.ARRAY_COLOR] as PackedColorArray
				var al := 0.0
				for c in col:
					al += c.a
				var ok2: bool = mat.resource_name == want_mat and col.size() > 0
				print("%s %s surface %d: %d tris, material %s, mean weathering alpha %.2f" % ["ok  " if ok2 else "FAIL", n, s, t, mat.resource_name, al / maxf(1.0, col.size())])
				bad += 0 if ok2 else 1
	var tur := scene.find_child("Turret", true, false) as Node3D
	var muz := scene.find_child("Muzzle", true, false) as Node3D
	var g := scene.find_child("Gun", true, false) as Node3D
	tur.rotation.y = PI / 2.0
	g.rotation.x = deg_to_rad(10.0)
	var p: Vector3 = (tur.transform * g.transform * muz.transform).origin
	var turned: bool = p.x < -4.0 and p.y > 2.9
	print("%s turret +90 deg, gun +10 deg: muzzle at %s (left of the hull and up)" % ["ok  " if turned else "FAIL", p])
	bad += 0 if turned else 1
	print("extras ", (scene.find_child("Hull", true, false) as Node).get_meta("extras", {}))
	print("CONTRACT %s, %d triangles" % ["ok" if bad == 0 else "%d FAILURES" % bad, tris])
	quit(1 if bad else 0)

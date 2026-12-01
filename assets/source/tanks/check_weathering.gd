extends SceneTree
## Weathering mask check (paint.weathering, build_tank.weather_mask), headless:
##   godot --headless --path . --import
##   godot --headless --path . --script res://assets/source/tanks/check_weathering.gd -- <glb res path or tank id> ...
## Loads each imported glb (a bare id means res://assets/models/tanks/<id>.glb) and prints, per mesh, whether the
## vertex colours (ARRAY_COLOR) arrive with their alpha, and the alpha min / mean / max (alpha = 1 - dust/mud mask;
## 1.0 everywhere = no weathering). Exit code 1 if a mesh has no vertex colours.

var failures := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var path: String = a if a.begins_with("res://") else "res://assets/models/tanks/%s.glb" % a
		var scene: PackedScene = load(path)
		if scene == null:
			push_error("cannot load " + path)
			failures += 1
			continue
		var root := scene.instantiate()
		print("WEATHER ", path)
		_walk(root)
		root.free()
	quit(1 if failures else 0)


func _walk(n: Node) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mesh: Mesh = (n as MeshInstance3D).mesh
		var lo := 1.0
		var hi := 0.0
		var sum := 0.0
		var count := 0
		for s in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s)
			var cols = arr[Mesh.ARRAY_COLOR]
			if cols == null or (cols as PackedColorArray).is_empty():
				continue
			for c in (cols as PackedColorArray):
				lo = minf(lo, c.a)
				hi = maxf(hi, c.a)
				sum += c.a
				count += 1
		if count == 0:
			print("  %-24s NO vertex colours" % n.name)
			failures += 1
		else:
			print("  %-24s verts %6d  alpha min %.3f mean %.3f max %.3f" % [n.name, count, lo, sum / count, hi])
	for c in n.get_children():
		_walk(c)

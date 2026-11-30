@tool
extends EditorScenePostImport
## glTF scene import may insert an extra identity Node3D above the named asset root.
## Retain the Godot root (PackedScene owner), hoist the three live/wreck siblings.
func _post_import(scene: Node) -> Object:
	var body := scene.find_child("Body", true, false)
	if body != null and body.get_parent() != scene:
		var wrapper := body.get_parent() as Node3D
		if wrapper != null and wrapper.get_parent() == scene and wrapper.transform.is_equal_approx(Transform3D.IDENTITY):
			for key: StringName in wrapper.get_meta_list():
				scene.set_meta(key, wrapper.get_meta(key))
			for child: Node in wrapper.get_children():
				# The importer assigns owners before this hook. While reparenting
				# there is a moment with no parent; restore the owner only afterwards.
				child.owner = null
				child.reparent(scene, false)
				child.owner = scene
			wrapper.free()
	var wreck := scene.find_child("Wreck", true, false) as Node3D
	if wreck != null:
		wreck.visible = false
		wreck.set_meta("default_visible", false)
	scene.set_meta("wreck_policy", "live_default_import_script")
	return scene

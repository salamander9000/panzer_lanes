@tool
extends EditorScenePostImport
## glTF has no portable default visibility. This import policy is mandatory.
## Keep Wreck a sibling of Body, so hiding Body cannot also hide its replacement.
func _post_import(scene: Node) -> Object:
	var wreck := scene.find_child("Wreck", true, false) as Node3D
	if wreck != null:
		wreck.visible = false
		wreck.set_meta("default_visible", false)
	scene.set_meta("wreck_policy", "live_default_import_script")
	return scene

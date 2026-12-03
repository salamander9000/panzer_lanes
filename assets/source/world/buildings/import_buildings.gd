@tool
extends EditorScenePostImport
## Import policy of the world buildings kit (assets/models/world/<building>.glb, set in every .glb.import):
## glTF has no portable default visibility, so the collapsed `Wreck` (HQ, depot) is hidden here. Wreck stays a sibling
## of Body / TeamMarker, so hiding Body never hides its replacement: live = Body + TeamMarker visible, destroyed =
## Body + TeamMarker hidden and Wreck visible (the caller selects, live XOR wreck). Same rule as
## assets/source/structures/import_structures.gd.
func _post_import(scene: Node) -> Object:
	var wreck := scene.find_child("Wreck", true, false) as Node3D
	if wreck != null:
		wreck.visible = false
		wreck.set_meta("default_visible", false)
	scene.set_meta("wreck_policy", "live_default_import_script")
	return scene

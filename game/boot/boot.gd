extends Node3D
## Boot scene: proves the project runs (camera, light, ground, title). No rules here. The light comes from the same data as
## the duel (`data/view/world.json` `light`).


func _ready() -> void:
	var camera: Camera3D = $Camera
	camera.position = Vector3(0.0, 14.0, 18.0)
	camera.look_at(Vector3.ZERO, Vector3.UP)
	var world: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/view/world.json"))
	if world is Dictionary:
		world = LookPresets.apply(world)   # `--look=` / `PL_LOOK`
	if world is Dictionary and (world as Dictionary).has("light"):
		WorldLight.apply($Sun, ($WorldEnvironment as WorldEnvironment).environment, world["light"])
	else:
		push_error("boot: data/view/world.json has no light")

extends Node3D
## Boot scene: proves the project runs (camera, light, ground, title). No rules here.


func _ready() -> void:
	var camera: Camera3D = $Camera
	camera.position = Vector3(0.0, 14.0, 18.0)
	camera.look_at(Vector3.ZERO, Vector3.UP)

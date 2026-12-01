extends Node
## Autoload (project.godot): creates the shared [HudSkin] before the main scene's script members are built, because the HUD
## classes read `ThemeDB.fallback_font` when they are instantiated. Nothing else lives here.


func _init() -> void:
	HudSkin.shared()

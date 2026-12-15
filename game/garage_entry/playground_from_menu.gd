class_name PlaygroundFromMenu
extends "res://game/garage/playground.gd"
## The modular garage playground opened from the start panel ("Modular garage" button): the same screen plus a way back.
## A "Main menu" button and Esc return to the start panel (the project's main scene, [code]duel.tscn[/code] without arguments)
## instead of quitting; Esc in the save-name field still only leaves the field. The standalone playground scene keeps Esc = quit.

## The way back was taken ([method back_to_menu]), emitted before the scene changes.
signal menu_requested

## Off in tests: [method back_to_menu] then only emits [signal menu_requested].
var switch_scene: bool = true

var _back_button: Button = null


func _ready() -> void:
	super()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_back_button()
	_relabel_hint(self)


## Returns to the start panel.
func back_to_menu() -> void:
	menu_requested.emit()
	if switch_scene and is_inside_tree():
		get_tree().change_scene_to_file(String(ProjectSettings.get_setting("application/run/main_scene")))


## The "Main menu" button (null before [method _ready]).
func back_button() -> Button:
	return _back_button


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and k.physical_keycode == KEY_ESCAPE:
			var edit: Variant = get("_name_edit")
			if not (edit is LineEdit and (edit as LineEdit).has_focus()):
				var vp := get_viewport()
				if vp != null:
					vp.set_input_as_handled()   # before leaving: once the scene changes this node has no viewport
				back_to_menu()
				return
	super(event)


## Top-left of the middle column, one row below the faction buttons: clear of the side panels, the buttons and the caption.
func _build_back_button() -> void:
	var layer := CanvasLayer.new()
	layer.name = "BackUi"
	layer.layer = 50
	add_child(layer)
	_back_button = Button.new()
	_back_button.name = "BackButton"
	_back_button.text = "◀ Main menu"
	_back_button.focus_mode = Control.FOCUS_NONE
	_back_button.tooltip_text = "Back to the start menu (Esc)"
	_back_button.add_theme_font_size_override("font_size", 18)
	_back_button.position = Vector2(EDGE + LEFT_W + 16.0 + 6.0, EDGE + 44.0 + 12.0)
	_back_button.custom_minimum_size = Vector2(150.0, 38.0)
	_back_button.pressed.connect(back_to_menu)
	layer.add_child(_back_button)


## Esc now goes to the menu: the hint line says so.
func _relabel_hint(node: Node) -> void:
	if node is Label and (node as Label).text.contains("Esc quit"):
		(node as Label).text = (node as Label).text.replace("Esc quit", "Esc menu")
	for c in node.get_children():
		_relabel_hint(c)

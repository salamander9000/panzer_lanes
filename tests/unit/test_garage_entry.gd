extends GutTest
## Garage entry from the start menu (design/specs/controls_camera.md "Modular garage entry"): the start panel's button, the
## playground scene with a way back, Esc = back (not quit), Esc in the name field only leaves the field.

const ENTRY_SCENE: String = "res://game/garage_entry/playground_from_menu.tscn"

var _menu_requests: int = 0


func _count_menu() -> void:
	_menu_requests += 1


func _esc() -> InputEventKey:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.physical_keycode = KEY_ESCAPE
	ev.keycode = KEY_ESCAPE
	return ev


func _entry() -> PlaygroundFromMenu:
	var g := (load(ENTRY_SCENE) as PackedScene).instantiate() as PlaygroundFromMenu
	g.switch_scene = false
	add_child_autofree(g)
	_menu_requests = 0
	g.menu_requested.connect(_count_menu)
	return g


func test_start_panel_has_a_modular_garage_button_that_targets_the_entry_scene() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	var panel: StartPanel = autofree(StartPanel.new())
	panel.switch_scene_on_garage = false
	panel.setup(db, PackedStringArray(["hq"]), "pz4g", "m4_75", "hq", "none", db.view("hud")["menu"], null, {},
			MapMath.map_choices(db.view("duel"), "lanes_01", "hq"), "lanes_01", "duel")
	add_child(panel)
	assert_not_null(panel.garage_button)
	assert_eq(panel.garage_button.text, "Modular garage")
	assert_eq(StartPanel.GARAGE_ENTRY_SCENE, ENTRY_SCENE)
	assert_true(ResourceLoader.exists(StartPanel.GARAGE_ENTRY_SCENE))
	assert_true(load(StartPanel.GARAGE_ENTRY_SCENE) is PackedScene)
	watch_signals(panel)
	panel.garage_button.pressed.emit()
	assert_signal_emitted(panel, "garage_requested")
	assert_eq(Input.mouse_mode, Input.MOUSE_MODE_VISIBLE)


func test_entry_script_extends_the_playground_script() -> void:
	var base: Script = load("res://game/garage/playground.gd")
	var s: Script = (load("res://game/garage_entry/playground_from_menu.gd") as Script).get_base_script()
	assert_eq(s, base)
	var g := _entry()
	assert_true(g is ModularPlaygroundScene)


func test_entry_scene_has_a_back_button_over_the_playground_ui() -> void:
	var g := _entry()
	var b := g.back_button()
	assert_not_null(b)
	assert_true(b.text.contains("Main menu"))
	assert_gt((b.get_parent() as CanvasLayer).layer, 1)
	b.pressed.emit()
	assert_eq(_menu_requests, 1)


func test_esc_goes_back_to_the_menu() -> void:
	var g := _entry()
	g._unhandled_input(_esc())
	assert_eq(_menu_requests, 1)


func test_esc_in_the_name_field_does_not_go_back() -> void:
	var g := _entry()
	g.name_edit().grab_focus()
	assert_true(g.name_edit().has_focus())
	g._unhandled_input(_esc())
	assert_eq(_menu_requests, 0)
	assert_false(g.name_edit().has_focus(), "the parent only leaves the field")


func test_esc_echo_and_release_do_nothing() -> void:
	var g := _entry()
	var ev := _esc()
	ev.echo = true
	g._unhandled_input(ev)
	var up := _esc()
	up.pressed = false
	g._unhandled_input(up)
	assert_eq(_menu_requests, 0)


func test_the_hint_says_esc_menu() -> void:
	var g := _entry()
	var found: Array[String] = []
	_collect_labels(g, found)
	assert_true(found.any(func(t: String) -> bool: return t.contains("Esc menu")))
	assert_false(found.any(func(t: String) -> bool: return t.contains("Esc quit")))


func _collect_labels(node: Node, out: Array[String]) -> void:
	if node is Label:
		out.append((node as Label).text)
	for c in node.get_children():
		_collect_labels(c, out)

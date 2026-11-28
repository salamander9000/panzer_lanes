class_name PauseMenu
extends PanelContainer
## Esc menu of the duel: Resume, Restart, control scheme, camera, reverse steering, opponent (still target or a bot
## level; changing it restarts the duel), back to the start panel, quit. Emits signals; the duel applies them.

signal resume_requested
signal restart_requested
signal scheme_changed(index: int)
signal camera_changed(index: int)
signal reverse_inverted_changed(on: bool)
signal opponent_changed(opponent: String)
signal back_requested
signal quit_requested

var _scheme: OptionButton = OptionButton.new()
var _camera: OptionButton = OptionButton.new()
var _reverse: CheckButton = CheckButton.new()
var _opponent: OptionButton = OptionButton.new()
var _seed_label: Label = Label.new()


## [param menu_cfg] = `hud.json` `menu` (theme).
func setup(menu_cfg: Dictionary) -> void:
	theme = UiTheme.build(menu_cfg)
	add_theme_stylebox_override("panel", UiTheme.box(menu_cfg, ViewUtil.color(menu_cfg["panel_bg"])))
	set_anchors_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.custom_minimum_size = Vector2(380, 0)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	add_child(margin)
	margin.add_child(box)
	var title := Label.new()
	title.text = "PAUSED"
	title.add_theme_font_size_override("font_size", 28)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	box.add_child(_button("Resume", func() -> void: resume_requested.emit()))
	box.add_child(_button("Restart duel (R)", func() -> void: restart_requested.emit()))
	_scheme.add_item("Controls A: W/S drive, A/D turn")
	_scheme.add_item("Controls B: screen-relative WASD")
	_scheme.item_selected.connect(func(i: int) -> void: scheme_changed.emit(i))
	box.add_child(_scheme)
	_camera.add_item("Camera: follow (north-up)")
	_camera.add_item("Camera: third person")
	_camera.item_selected.connect(func(i: int) -> void: camera_changed.emit(i))
	box.add_child(_camera)
	_reverse.text = "Reverse steering inverted (restarts the duel)"
	_reverse.toggled.connect(func(on: bool) -> void: reverse_inverted_changed.emit(on))
	box.add_child(_reverse)
	Opponent.fill(_opponent, Opponent.STILL)
	for i in Opponent.IDS.size():
		_opponent.set_item_text(i, "Opponent: %s (restarts the duel)" % Opponent.LABELS[i])
	_opponent.item_selected.connect(func(i: int) -> void: opponent_changed.emit(Opponent.IDS[i]))
	box.add_child(_opponent)
	box.add_child(_button("Back to start panel", func() -> void: back_requested.emit()))
	box.add_child(_button("Quit", func() -> void: quit_requested.emit()))
	_seed_label.add_theme_font_size_override("font_size", int(menu_cfg["seed_font_size"]))
	_seed_label.add_theme_color_override("font_color", ViewUtil.color(menu_cfg["seed_color"]))
	_seed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_seed_label)


## Shows the current settings in the controls (without emitting their signals), the opponent id and the match seed.
func sync(scheme_index: int, camera_index: int, reverse_inverted: bool, match_seed: int, opponent: String) -> void:
	_seed_label.text = "match seed %d" % match_seed
	_opponent.select(maxi(Opponent.index_of(opponent), 0))
	_scheme.select(scheme_index)
	_camera.select(camera_index)
	_reverse.set_pressed_no_signal(reverse_inverted)


func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 36)
	b.pressed.connect(on_press)
	return b

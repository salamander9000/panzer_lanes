class_name PauseMenu
extends PanelContainer
## Esc menu of the duel: Resume, Restart, control scheme, camera, reverse steering, opponent (still target or a bot
## level; changing it restarts), back to the start panel, quit. With sandbox settings ([method setup]) the tank
## sandbox ([SandboxPanel]) sits to the right and "Apply" restarts with the chosen loadouts, crews and switches.
## Emits signals; the duel applies them. The HUD theme and width are the exception: they act on the shared [HudSkin] directly
## (live, no restart) and are saved ([UserSettings]).

signal resume_requested
signal restart_requested
signal scheme_changed(index: int)
signal camera_changed(index: int)
signal reverse_inverted_changed(on: bool)
## The spread preview mode picked (a [SpreadPreview] mode text; view only, no restart).
signal spread_preview_changed(mode: String)
## The info plates mode picked (an [InfoPlates] mode; view only, no restart).
signal info_plates_changed(mode: String)
## The threat cue switched (view only).
signal threat_cue_changed(on: bool)
signal opponent_changed(opponent: String)
## "Apply": restart with the (already updated) sandbox settings.
signal apply_requested
signal back_requested
signal quit_requested

var _scheme: OptionButton = OptionButton.new()
var _camera: OptionButton = OptionButton.new()
var _reverse: CheckButton = CheckButton.new()
var _spread: OptionButton = OptionButton.new()
var _spread_modes: Array[String] = []   # the mode text of each entry of _spread
var _plates: OptionButton = OptionButton.new()
var _threat: CheckButton = CheckButton.new()
var _opponent: OptionButton = OptionButton.new()
var _hud_theme: OptionButton = OptionButton.new()
var _hud_theme_ids: Array[String] = []
var _hud_width: OptionButton = OptionButton.new()
var _hud_width_ids: Array[String] = []
var _seed_label: Label = Label.new()
var _sandbox: SandboxPanel = null


## [param menu_cfg] = `hud.json` `menu` (theme). With [param db] and [param settings] the sandbox section is added (the
## settings are edited in place; [signal apply_requested] tells the duel to use them).
func setup(menu_cfg: Dictionary, db: DataDB = null, settings: SandboxSettings = null) -> void:
	theme = UiTheme.build(menu_cfg)
	add_theme_stylebox_override("panel", UiTheme.panel_box(menu_cfg))
	set_anchors_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.custom_minimum_size = Vector2(380, 0)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	margin.add_child(row)
	row.add_child(box)
	if db != null and settings != null:
		var side_box := VBoxContainer.new()
		side_box.add_theme_constant_override("separation", 8)
		_sandbox = SandboxPanel.new()
		_sandbox.setup(db, settings, float(menu_cfg["column_w_px"]), int(menu_cfg["font_px"]), menu_cfg)
		side_box.add_child(_sandbox)
		side_box.add_child(_button("Apply loadouts and restart", func() -> void: apply_requested.emit()))
		row.add_child(VSeparator.new())
		row.add_child(side_box)
	var title := Label.new()
	title.text = "PAUSED"
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_font_override("font", HudSkin.shared().font("label"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	box.add_child(_button("Resume", func() -> void: resume_requested.emit()))
	box.add_child(_button("Restart (R)", func() -> void: restart_requested.emit()))
	_section(box, "Controls and camera")
	_scheme.add_item("Controls A: W/S drive, A/D turn")
	_scheme.add_item("Controls B: screen-relative WASD")
	_scheme.item_selected.connect(func(i: int) -> void: scheme_changed.emit(i))
	box.add_child(_scheme)
	_camera.add_item("Camera: follow (north-up)")
	_camera.add_item("Camera: third person")
	_camera.item_selected.connect(func(i: int) -> void: camera_changed.emit(i))
	box.add_child(_camera)
	_reverse.text = "Reverse steering inverted (restarts)"
	_reverse.toggled.connect(func(on: bool) -> void: reverse_inverted_changed.emit(on))
	box.add_child(_reverse)
	_section(box, "Aim and readability")
	_spread.item_selected.connect(func(i: int) -> void: spread_preview_changed.emit(_spread_modes[i]))
	box.add_child(_spread)
	for m in InfoPlates.MODES:
		_plates.add_item("Info plates: %s" % m)
	_plates.item_selected.connect(func(i: int) -> void: info_plates_changed.emit(InfoPlates.MODES[i]))
	box.add_child(_plates)
	_threat.text = "Threat cue on the own tank"
	_threat.toggled.connect(func(on: bool) -> void: threat_cue_changed.emit(on))
	box.add_child(_threat)
	_section(box, "Opponent")
	Opponent.fill(_opponent, Opponent.STILL)
	for i in Opponent.IDS.size():
		_opponent.set_item_text(i, "Opponent: %s (restarts)" % Opponent.LABELS[i])
	_opponent.item_selected.connect(func(i: int) -> void: opponent_changed.emit(Opponent.IDS[i]))
	box.add_child(_opponent)
	_section(box, "HUD")
	_fill_hud_options()
	box.add_child(_hud_theme)
	box.add_child(_hud_width)
	_section(box, "")
	box.add_child(_button("Back to start panel", func() -> void: back_requested.emit()))
	box.add_child(_button("Quit", func() -> void: quit_requested.emit()))
	for line: String in menu_cfg["help_lines"]:   # the keys the old bottom-left controls line used to show
		var help := Label.new()
		help.text = line
		help.add_theme_font_size_override("font_size", int(menu_cfg["seed_font_size"]))
		help.modulate = Color(1, 1, 1, 0.7)
		help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		help.custom_minimum_size = Vector2(380, 0)
		box.add_child(help)
	_seed_label.add_theme_font_size_override("font_size", int(menu_cfg["seed_font_size"]))
	_seed_label.add_theme_color_override("font_color", ViewUtil.color(menu_cfg["seed_color"]))
	_seed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_seed_label)


## Fills the spread preview choice from `hud.json` `spread_preview.presets` (entries `{mode, label}`).
func set_spread_presets(presets: Array) -> void:
	_spread.clear()
	_spread_modes.clear()
	for p: Dictionary in presets:
		_spread.add_item("Spread preview: %s" % str(p["label"]))
		_spread_modes.append(str(p["mode"]))


## Shows the spread preview [param mode] in its choice (no signal); a mode that is not one of the presets selects none.
func sync_spread(mode: String) -> void:
	_spread.select(_spread_modes.find(mode))


## Shows the info plates mode and the threat cue switch in their controls (no signal).
func sync_readability(plates_mode: String, threat_cue_on: bool) -> void:
	_plates.select(maxi(InfoPlates.MODES.find(plates_mode), 0))
	_threat.set_pressed_no_signal(threat_cue_on)


## Shows the current settings in the controls (without emitting their signals), the opponent id and the match seed.
func sync(scheme_index: int, camera_index: int, reverse_inverted: bool, match_seed: int, opponent: String) -> void:
	_seed_label.text = "match seed %d" % match_seed
	_opponent.select(maxi(Opponent.index_of(opponent), 0))
	_scheme.select(scheme_index)
	_camera.select(camera_index)
	_reverse.set_pressed_no_signal(reverse_inverted)
	_hud_theme.select(maxi(_hud_theme_ids.find(HudSkin.shared().choice), 0))
	_hud_width.select(maxi(_hud_width_ids.find(HudSkin.shared().width), 0))
	if _sandbox != null:
		_sandbox.refresh()


## The two HUD skin choices (theme, width); picking one switches the shared skin live and saves it.
func _fill_hud_options() -> void:
	var skin := HudSkin.shared()
	for c: Dictionary in skin.choices():
		_hud_theme.add_item("HUD theme: %s" % c["label"])
		_hud_theme_ids.append(str(c["id"]))
	for c: Dictionary in skin.width_choices():
		_hud_width.add_item("HUD width: %s" % c["label"])
		_hud_width_ids.append(str(c["id"]))
	_hud_theme.select(maxi(_hud_theme_ids.find(skin.choice), 0))
	_hud_width.select(maxi(_hud_width_ids.find(skin.width), 0))
	_hud_theme.item_selected.connect(func(i: int) -> void: _set_hud(_hud_theme_ids[i], skin.width))
	_hud_width.item_selected.connect(func(i: int) -> void: _set_hud(skin.choice, _hud_width_ids[i]))


func _set_hud(theme_choice: String, width_choice: String) -> void:
	var skin := HudSkin.shared()
	skin.set_choice(theme_choice)
	skin.set_width(width_choice)
	var us := UserSettings.new()
	us.theme = skin.choice
	us.width = skin.width
	us.save_to()


## A small dim section heading (label font) with a little air above; an empty [param title] is just the air.
func _section(box: VBoxContainer, title: String) -> void:
	var l := Label.new()
	l.text = title.to_upper()
	l.add_theme_font_override("font", HudSkin.shared().font("label"))
	l.add_theme_font_size_override("font_size", 13)
	l.modulate = Color(1, 1, 1, 0.65)
	l.custom_minimum_size = Vector2(0, 22)
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	box.add_child(l)


func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 36)
	b.pressed.connect(on_press)
	return b

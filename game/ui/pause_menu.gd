class_name PauseMenu
extends PanelContainer
## Esc menu of the duel, two pages. **Main:** Resume, Restart, Settings, opponent (still target or a bot level; changing it restarts), back to
## the start panel, quit, the key help and the seed; with sandbox settings ([method setup]) the tank sandbox ([SandboxPanel]) sits to the right and
## "Apply" restarts with the chosen loadouts, crews and switches. **Settings** (the button; Back or Esc returns, [method close_settings]): control
## scheme, camera, reverse steering, the display switches (HP bars, threat cue, armour outline, hit log (debug), aim leash), the sound section (the sound set, only when `audio.json` has profiles, the crew voices, only when a voice set has clips on this machine, and a volume slider per bus of `audio.json` `mix` with "Reset levels") and the HUD theme / width.
## Emits signals; the duel applies them. The HUD theme and width are the exception: they act on the shared [HudSkin] directly
## (live, no restart) and are saved ([UserSettings]); the view switches are signals the duel applies and saves.

signal resume_requested
signal restart_requested
signal scheme_changed(index: int)
signal camera_changed(index: int)
signal reverse_inverted_changed(on: bool)
## The HP bars over the tanks switched (view only, no restart; ADR 0048). Saved by the duel ([UserSettings]).
signal hp_bars_changed(on: bool)
## The threat arrowheads round the own tank switched (view only, default off). Saved by the duel.
signal threat_cue_changed(on: bool)
## The coloured armour outline on the own hull switched (view only, default off). Saved by the duel.
signal armour_outline_changed(on: bool)
## The hit log (debug) switch changed (view only, default off; the Alt panel shows the log only when on). Saved by the duel.
signal hit_log_changed(on: bool)
## The aim leash switch changed (ADR 0048; the duel applies and stores it).
signal aim_leash_changed(on: bool)
signal opponent_changed(opponent: String)
## The sound set (an `audio.json` profile id or "original") picked on the Settings page; the duel applies it live and saves it.
signal audio_profile_changed(profile: String)
## The crew voice set (an id of `crew_voice.json` `voice_sets` that is on this machine, or "off") picked on the Settings page; the duel applies it live and saves it.
signal crew_voice_changed(set_id: String)
## A volume slider of the Sound section moved (live): bus id of `audio.json` `mix.buses` and its level in dB. The duel applies it ([AudioMix]) and saves it.
signal audio_level_changed(id: String, db: float)
## A volume slider was released (or changed by keyboard): the duel plays a short preview through that bus, also while paused.
signal audio_level_preview_requested(id: String)
## "Apply": restart with the (already updated) sandbox settings.
signal apply_requested
signal back_requested
signal quit_requested

var _scheme: OptionButton = OptionButton.new()
var _camera: OptionButton = OptionButton.new()
var _reverse: CheckButton = CheckButton.new()
var _hp_bars: CheckButton = CheckButton.new()
var _threat: CheckButton = CheckButton.new()
var _outline: CheckButton = CheckButton.new()
var _leash: CheckButton = CheckButton.new()
var _hit_log: CheckButton = CheckButton.new()
var _settings_page: VBoxContainer = VBoxContainer.new()   # the Settings page (hidden while the main page shows)
var _opponent: OptionButton = OptionButton.new()
var _hud_theme: OptionButton = OptionButton.new()
var _hud_theme_ids: Array[String] = []
var _hud_width: OptionButton = OptionButton.new()
var _hud_width_ids: Array[String] = []
var _audio_profile: OptionButton = OptionButton.new()
var _audio_profile_ids: Array[String] = []
var _crew_voice: OptionButton = OptionButton.new()
var _crew_voice_ids: Array[String] = []
var _voice_sets: Array[Dictionary] = []   # the crew voice sets found on this machine ([method CrewVoiceBanks.discover]; "off" first; empty without data)
var _audio_choices: Array[Dictionary] = []   # {id, label} of the sound sets, from `audio.json` (empty without data)
var _mix: Dictionary = {}                    # `audio.json` `mix` (empty without data: no sliders)
var _level_sliders: Dictionary = {}          # bus id -> HSlider
var _level_labels: Dictionary = {}           # bus id -> Label ("Guns  +6 dB")
var _resetting_levels: bool = false
var _level_dragging: Dictionary = {}         # bus id -> true while the mouse holds the slider
var _seed_label: Label = Label.new()
var _help: Array[Label] = []   # the wrapped key-help lines at the foot (their height is measured, see [method _measure_help])
var _row: HBoxContainer = HBoxContainer.new()   # the columns: the menu and the sandbox
var _footer: VBoxContainer = VBoxContainer.new()   # under both columns, full width: the key help and the seed
var _sandbox: SandboxPanel = null
var _dim: ColorRect = ColorRect.new()          # dims everything under the menu (a sibling just before it in the UI layer)
var _scroll: ScrollContainer = ScrollContainer.new()
var _content: MarginContainer = MarginContainer.new()
var _safe: Dictionary = {}


## [param menu_cfg] = `hud.json` `menu` (theme). With [param db] and [param settings] the sandbox section is added (the
## settings are edited in place; [signal apply_requested] tells the duel to use them).
func setup(menu_cfg: Dictionary, db: DataDB = null, settings: SandboxSettings = null) -> void:
	theme = UiTheme.build(menu_cfg)
	add_theme_stylebox_override("panel", UiTheme.panel_box(menu_cfg))
	set_anchors_preset(Control.PRESET_TOP_LEFT)   # placed by [method _fit] in the band between the top strip and the tank cluster
	PanelDecorOverlay.new().attach(self)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.custom_minimum_size = Vector2(380, 0)
	_safe = HudFrame.layout()["pause"]
	_dim.color = ViewUtil.color(menu_cfg["dim_color"])
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.visible = false
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(_scroll)
	var margin := _content
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	for side in ["top", "bottom"]:   # the skin's panel already pads the frame: just enough air here so the scroll never cuts a line
		margin.add_theme_constant_override("margin_" + side, 8)
	_scroll.add_child(margin)
	var row := _row
	row.add_theme_constant_override("separation", 22)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	margin.add_child(root)
	root.add_child(row)
	root.add_child(_footer)
	_footer.add_theme_constant_override("separation", 2)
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
	box.add_child(_button("Settings", open_settings))
	_section(box, "Opponent")
	Opponent.fill(_opponent, Opponent.STILL)
	for i in Opponent.IDS.size():
		_opponent.set_item_text(i, "Opponent: %s (restarts)" % Opponent.LABELS[i])
	_opponent.item_selected.connect(func(i: int) -> void: opponent_changed.emit(Opponent.IDS[i]))
	box.add_child(_opponent)
	_section(box, "")
	box.add_child(_button("Back to start panel", func() -> void: back_requested.emit()))
	box.add_child(_button("Quit", func() -> void: quit_requested.emit()))
	if db != null and db.has_view("audio"):
		_audio_choices = AudioProfiles.choices(db.view("audio"))
		_mix = (db.view("audio") as Dictionary).get("mix", {})
	if db != null and db.has_view("crew_voice"):
		_voice_sets = CrewVoiceBanks.discover(db.view("crew_voice"))
	_build_settings_page(root)
	for line: String in menu_cfg["help_lines"]:   # the keys the old bottom-left controls line used to show
		var help := Label.new()
		help.text = keep_items_whole(line)
		help.add_theme_font_size_override("font_size", int(menu_cfg["seed_font_size"]))
		help.modulate = Color(1, 1, 1, 0.7)
		help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		help.custom_minimum_size = Vector2(380, 0)
		_footer.add_child(help)
		_help.append(help)
	_measure_help()
	_seed_label.add_theme_font_size_override("font_size", int(menu_cfg["seed_font_size"]))
	_seed_label.add_theme_color_override("font_color", ViewUtil.color(menu_cfg["seed_color"]))
	_seed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_footer.add_child(_seed_label)


## The Settings page (a sibling of the main columns in [param root]): controls and camera, the display switches, the HUD skin, and Back.
func _build_settings_page(root: VBoxContainer) -> void:
	var page := _settings_page
	page.add_theme_constant_override("separation", 2)
	page.custom_minimum_size = Vector2(380, 0)
	page.visible = false
	root.add_child(page)
	var title := Label.new()
	title.text = "SETTINGS"
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_font_override("font", HudSkin.shared().font("label"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(title)
	_section(page, "Controls and camera")
	_scheme.add_item("Controls A: W/S drive, A/D turn")
	_scheme.add_item("Controls B: screen-relative WASD")
	_scheme.item_selected.connect(func(i: int) -> void: scheme_changed.emit(i))
	page.add_child(_scheme)
	_camera.add_item("Camera: follow (north-up)")
	_camera.add_item("Camera: third person")
	_camera.item_selected.connect(func(i: int) -> void: camera_changed.emit(i))
	page.add_child(_camera)
	_reverse.text = "Reverse steering inverted (restarts)"
	_reverse.toggled.connect(func(on: bool) -> void: reverse_inverted_changed.emit(on))
	page.add_child(_reverse)
	_section(page, "Aim and readability")
	_hp_bars.text = "HP bars over tanks"
	_hp_bars.toggled.connect(func(on: bool) -> void: hp_bars_changed.emit(on))
	page.add_child(_hp_bars)
	_threat.text = "Threat cue on the own tank"
	_threat.toggled.connect(func(on: bool) -> void: threat_cue_changed.emit(on))
	page.add_child(_threat)
	_outline.text = "Armour outline on the own tank"
	_outline.toggled.connect(func(on: bool) -> void: armour_outline_changed.emit(on))
	page.add_child(_outline)
	_hit_log.text = "Hit log (debug)"
	_hit_log.toggled.connect(func(on: bool) -> void: hit_log_changed.emit(on))
	page.add_child(_hit_log)
	_leash.text = "Aim leash: the cursor stays within the gun's range"
	_leash.toggled.connect(func(on: bool) -> void: aim_leash_changed.emit(on))
	page.add_child(_leash)
	if _audio_choices.size() > 1 or _voice_sets.size() > 1 or not _mix.is_empty():   # the sound set needs a profile besides the original bank; the sliders need `mix`
		_section(page, "Sound")
		if _audio_choices.size() > 1:
			_fill_audio_options()
			page.add_child(_audio_profile)
		if _voice_sets.size() > 1:   # a voice set besides "Off" has clips on this machine
			_fill_crew_voice_options()
			page.add_child(_crew_voice)
		if not _mix.is_empty():
			_build_level_rows(page)
	_section(page, "HUD")
	_fill_hud_options()
	page.add_child(_hud_theme)
	page.add_child(_hud_width)
	_section(page, "")
	page.add_child(_button("Back", close_settings))


## Shows the Settings page instead of the main page.
func open_settings() -> void:
	_show_page(true)


## Back to the main page (the Back button and Esc on the Settings page).
func close_settings() -> void:
	_show_page(false)


## True while the Settings page is up (Esc then goes back to the main page instead of resuming).
func is_settings_open() -> bool:
	return _settings_page.visible


func _show_page(settings_on: bool) -> void:
	_settings_page.visible = settings_on
	_row.visible = not settings_on
	_footer.visible = not settings_on
	_fit_deferred()


func _enter_tree() -> void:
	# the dimmer is a sibling right before the menu: over the HUD, the plates and the minimap, under the menu itself
	if _dim.get_parent() == null and get_parent() != null:
		get_parent().add_child.call_deferred(_dim)
		get_parent().move_child.call_deferred(_dim, get_index())
		_on_visibility.call_deferred()
	if not visibility_changed.is_connected(_on_visibility):
		visibility_changed.connect(_on_visibility)
	HudSkin.shared().changed.connect(_fit_deferred, CONNECT_REFERENCE_COUNTED)
	get_viewport().size_changed.connect(_fit_deferred, CONNECT_REFERENCE_COUNTED)


func _exit_tree() -> void:
	if HudSkin.shared().changed.is_connected(_fit_deferred):
		HudSkin.shared().changed.disconnect(_fit_deferred)
	if get_viewport() != null and get_viewport().size_changed.is_connected(_fit_deferred):
		get_viewport().size_changed.disconnect(_fit_deferred)
	if is_instance_valid(_dim):
		_dim.queue_free()


func _on_visibility() -> void:
	_dim.visible = visible
	if not visible and _settings_page.visible:
		_show_page(false)   # the menu opens on the main page every time
	if visible:
		_fit_deferred()


func _fit_deferred() -> void:
	_fit.call_deferred()


## Gives every wrapped key-help line the height its text needs at the width of the columns (the footer spans both). A wrapping label reports a one-line minimum height until
## it is laid out, so the panel's size (and the scroll area cut from it) came out too small and the last lines overlapped the seed line and
## were clipped; measuring the wrapped text up front makes the minimum size right at once. Same font size as before.
func _measure_help() -> void:
	for help in _help:
		var font := help.get_theme_font("font")
		var fs := help.get_theme_font_size("font_size")
		var w := maxf(help.custom_minimum_size.x, _row.get_combined_minimum_size().x)   # it fills the width of the columns above it
		var h := font.get_multiline_string_size(help.text, HORIZONTAL_ALIGNMENT_CENTER, w, fs, -1,
				TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE).y
		help.custom_minimum_size = Vector2(help.custom_minimum_size.x, ceilf(h) + 2.0)


## A key-help line that can only wrap at its `|` separators: the spaces inside each item become no-break spaces, so "Q / E abilities" or
## "Esc this menu" never splits and leaves an orphan word on a line of its own.
static func keep_items_whole(line: String) -> String:
	var items := PackedStringArray()
	for item in line.split("|"):
		items.append(item.strip_edges().replace(" ", "\u00a0"))
	return "  |  ".join(items)


## The widest the panel may be: the centred 16:9 band of a canvas of [param canvas] px ([param aspect] x its height, never wider than the canvas) minus
## [param side_safe] px on both sides. The same in both HUD widths: on an ultrawide the menu does not stretch across the screen edges.
static func width_cap(canvas: Vector2, aspect: float, side_safe: float) -> float:
	return HudFrame.rect_for(canvas, HudFrame.MODE_FRAME, aspect).size.x - 2.0 * side_safe


## Places the panel in the band between the top strip (`pause.safe_px`) and the tank cluster (`pause.safe_bottom_px` above the frame bottom):
## at most the band's height and the 16:9 band's width ([method width_cap]; the same in both HUD widths) minus `pause.side_safe_px` on both sides, centred in the band on whole pixels; what does
## not fit scrolls. It never covers the cluster.
func _fit() -> void:
	if not is_inside_tree() or _safe.is_empty():
		return
	var vp := get_viewport_rect().size
	_measure_help()   # a skin switch changes the font: the wrapped lines are measured again
	var need := _content.get_combined_minimum_size()
	var chrome := get_theme_stylebox("panel").get_minimum_size()   # the frame's own margins add to the scroll area
	var band := vp.y - float(_safe["safe_px"]) - float(_safe["safe_bottom_px"])
	var cap := Vector2(width_cap(vp, HudFrame.aspect_of(HudFrame.layout()), float(_safe["side_safe_px"])), band) - chrome
	_scroll.custom_minimum_size = Vector2(minf(need.x, cap.x), minf(need.y, cap.y))
	var s := UiPixels.scale_of(self)
	var total := _scroll.custom_minimum_size + chrome   # the panel's size: the scroll area and the frame's margins
	size = Vector2.ZERO   # shrink to the content
	position = Vector2(UiPixels.snap((vp.x - total.x) * 0.5, s), UiPixels.snap(float(_safe["safe_px"]) + (band - total.y) * 0.5, s))


## The match's range preset for the loadout readouts (ranges and sights, ADR 0045).
func set_range_preset(preset: String) -> void:
	if _sandbox != null:
		_sandbox.set_range_preset(preset)


## Shows the HP bars, threat cue, armour outline and hit log (debug) switches in their controls (no signal).
func sync_readability(hp_bars_on: bool, threat_cue_on: bool, armour_outline_on: bool, hit_log_on: bool = false) -> void:
	_hit_log.set_pressed_no_signal(hit_log_on)
	_hp_bars.set_pressed_no_signal(hp_bars_on)
	_threat.set_pressed_no_signal(threat_cue_on)
	_outline.set_pressed_no_signal(armour_outline_on)


## Shows the aim leash switch in its control (no signal).
func sync_aim_leash(on: bool) -> void:
	_leash.set_pressed_no_signal(on)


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


## The sound set list: "original" and the profiles of `audio.json`, in file order.
func _fill_audio_options() -> void:
	for c in _audio_choices:
		_audio_profile.add_item("Sound set: %s" % c["label"])
		_audio_profile_ids.append(str(c["id"]))
	_audio_profile.item_selected.connect(func(i: int) -> void: audio_profile_changed.emit(_audio_profile_ids[i]))


## Shows the active sound set in its control (no signal); an unknown id shows the first entry (original).
func sync_audio_profile(profile: String) -> void:
	if _audio_profile_ids.is_empty():   # no profiles in the data: the control is not built
		return
	_audio_profile.select(maxi(_audio_profile_ids.find(profile), 0))


## The crew voice list: "Off" and the voice sets that have clips on this machine, in data order.
func _fill_crew_voice_options() -> void:
	for vs in _voice_sets:
		_crew_voice.add_item("Crew voices: %s" % vs["label"])
		_crew_voice_ids.append(str(vs["id"]))
	_crew_voice.item_selected.connect(func(i: int) -> void: crew_voice_changed.emit(_crew_voice_ids[i]))


## Shows the active crew voice set in its control (no signal); an id that is not offered shows the first entry (off).
func sync_crew_voice(set_id: String) -> void:
	if _crew_voice_ids.is_empty():
		return
	_crew_voice.select(maxi(_crew_voice_ids.find(set_id), 0))


## The crew voice set ids the Settings page offers, in order (empty when no voice set but "off" exists on this machine).
func crew_voice_ids() -> Array[String]:
	return _crew_voice_ids


## The sound set ids the Settings page offers, in order (empty when `audio.json` has no profile).
func audio_profile_ids() -> Array[String]:
	return _audio_profile_ids


## One compact row per bus of `mix.buses` (label with the level, slider) and a "Reset levels" button. A change is live ([signal audio_level_changed]);
## releasing the mouse or a keyboard step asks for a preview ([signal audio_level_preview_requested]).
func _build_level_rows(page: VBoxContainer) -> void:
	var lo := float(_mix["slider_min_db"])
	var hi := float(_mix["slider_max_db"])
	var step := float(_mix["slider_step_db"])
	for entry: Dictionary in _mix["buses"]:
		var id := String(entry["id"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var label := Label.new()
		label.custom_minimum_size = Vector2(190, 0)
		label.text = AudioMix.row_text(String(entry["label"]), float(entry["default_db"]))
		row.add_child(label)
		var slider := HSlider.new()
		slider.min_value = lo
		slider.max_value = hi
		slider.step = step
		slider.value = float(entry["default_db"])
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.custom_minimum_size = Vector2(140, 0)
		slider.scrollable = false   # the mouse wheel scrolls the page, it does not change a level
		slider.value_changed.connect(func(v: float) -> void: _on_level_slider(id, v))
		slider.drag_started.connect(func() -> void: _level_dragging[id] = true)
		slider.drag_ended.connect(func(_changed: bool) -> void:
			_level_dragging[id] = false
			audio_level_preview_requested.emit(id))
		row.add_child(slider)
		page.add_child(row)
		_level_sliders[id] = slider
		_level_labels[id] = label
	page.add_child(_button("Reset levels", reset_audio_levels))


func _on_level_slider(id: String, db: float) -> void:
	_show_level(id, db)
	audio_level_changed.emit(id, db)
	if not _level_dragging.get(id, false) and not _resetting_levels:   # a keyboard step (a drag previews on release)
		audio_level_preview_requested.emit(id)


func _show_level(id: String, db: float) -> void:
	for entry: Dictionary in _mix["buses"]:
		if String(entry["id"]) == id:
			(_level_labels[id] as Label).text = AudioMix.row_text(String(entry["label"]), db)


## "Reset levels": every slider back to its `default_db` (each change is emitted, so the duel applies and saves it).
func reset_audio_levels() -> void:
	_resetting_levels = true   # no preview burst: four sounds at once are no use
	for entry: Dictionary in _mix.get("buses", []):
		var slider: HSlider = _level_sliders[String(entry["id"])]
		var db := float(entry["default_db"])
		if not is_equal_approx(slider.value, db):
			slider.value = db   # value_changed -> audio_level_changed
		else:
			audio_level_changed.emit(String(entry["id"]), db)
	_resetting_levels = false


## Shows the volume levels (`{bus id: dB}`) in their sliders and labels (no signal); an id missing from [param levels] keeps its slider.
func sync_audio_levels(levels: Dictionary) -> void:
	for id: String in _level_sliders:
		if levels.has(id):
			(_level_sliders[id] as HSlider).set_value_no_signal(float(levels[id]))
			_show_level(id, float(levels[id]))


## The bus ids of the volume sliders in order (empty without `audio.json` `mix`).
func audio_level_ids() -> Array[String]:
	var out: Array[String] = []
	for id: String in _level_sliders:
		out.append(id)
	return out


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
	var us := UserSettings.load_from(skin.choice, skin.width)   # keeps the saved view switches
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
	l.custom_minimum_size = Vector2(0, 16)
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	box.add_child(l)


func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 30)
	b.pressed.connect(on_press)
	return b

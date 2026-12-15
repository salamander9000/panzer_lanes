class_name GarageScene
extends Node3D
## Modular garage: a visual toy (design/specs/modular_garage.md), not a game feature. Mix the hull, turret and gun of the
## existing tank models freely and look at the result on a turntable. No sim, no data changes, no rules: the names, roles and
## tiers shown come read-only from `data/tanks/`, the models from `assets/models/tanks/<id>.glb` ([GarageBuilder]).
##
## Launch: `tools/play.sh res://game/garage/garage.tscn` (`--windowed` for a window).
## Keys: 1 / 2 / 3 hull, Q / W / E turret, A / S / D gun (light / medium / heavy), F faction, R reset, Space auto-rotate,
## Esc quit; left mouse drag rotates (sideways) and tilts (up / down), wheel zooms.
## Screenshot helpers (user args after `--`): `--garage=<hull>,<turret>,<gun>` (each a role `light|medium|heavy` or a tank id such
## as `pershing`; an id also sets the faction), `--garage-faction=axis|allies`, `--garage-yaw=<deg>`, `--garage-spin=off`.

## Slot names, in row order.
const SLOTS: Array[String] = ["hull", "turret", "gun"]
## Roles, in button order (the `role` field of the tank data).
const ROLES: Array[String] = ["light", "medium", "heavy"]
## Faction -> {role -> tank id}: the pairing by role and tier the brief fixes (the same role is the same option on both sides).
const FACTIONS: Dictionary = {
	"axis": {"side": "germany", "title": "Axis", "light": "pz2", "medium": "pz4h", "heavy": "tiger1"},
	"allies": {"side": "allies", "title": "Allies", "light": "stuart", "medium": "m4_75", "heavy": "pershing"},
}
const DEFAULT_FACTION: String = "axis"
const DEFAULT_SELECTION: Dictionary = {"hull": "heavy", "turret": "light", "gun": "light"}
## Keys per slot, one per role (physical keycodes).
const SLOT_KEYS: Dictionary = {
	"hull": [KEY_1, KEY_2, KEY_3],
	"turret": [KEY_Q, KEY_W, KEY_E],
	"gun": [KEY_A, KEY_S, KEY_D],
}
const SLOT_TITLES: Dictionary = {"hull": "HULL", "turret": "TURRET", "gun": "GUN"}

const TARGET: Vector3 = Vector3(0.0, 1.3, 0.0)
const DISTANCE_MIN: float = 8.0
const DISTANCE_MAX: float = 26.0
const PITCH_MIN_DEG: float = 6.0
const PITCH_MAX_DEG: float = 70.0
const SPIN_DEG_PER_S: float = 14.0
const DRAG_DEG_PER_PX: float = 0.3

const COL_TEXT: Color = Color(0.95, 0.95, 0.92)
const COL_DIM: Color = Color(0.66, 0.68, 0.70)
const COL_ACCENT: Color = Color(0.98, 0.72, 0.18)
const COL_PANEL: Color = Color(0.08, 0.09, 0.11, 0.9)
const COL_BUTTON: Color = Color(0.17, 0.19, 0.22)
const COL_BUTTON_HOVER: Color = Color(0.25, 0.28, 0.32)

var _faction: String = DEFAULT_FACTION
var _selection: Dictionary = DEFAULT_SELECTION.duplicate()
var _auto_rotate: bool = true
var _yaw_deg: float = 150.0
var _pitch_deg: float = 24.0
var _distance: float = 12.5
var _dragging: bool = false

var _db: DataDB = DataDB.new()
var _pivot: Node3D
var _camera: Camera3D
var _model: Node3D
var _faction_buttons: Dictionary = {}   # faction id -> Button
var _option_buttons: Dictionary = {}    # slot -> {role -> Button}
var _option_labels: Dictionary = {}     # "<slot>/<role>" -> [main Label, sub Label]
var _option_groups: Dictionary = {}     # slot -> ButtonGroup
var _spin_button: Button
var _readout: Label
var _panel: PanelContainer
var _building: bool = false


func _ready() -> void:
	_db.load_dir("res://data")
	_build_world()
	_build_ui()
	_apply_user_args()
	_rebuild()


func _process(delta: float) -> void:
	if _dragging and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_dragging = false   # released over the panel, where this node never sees the event
	if _auto_rotate and not _dragging:
		_yaw_deg = fposmod(_yaw_deg + SPIN_DEG_PER_S * delta, 360.0)
	_pivot.rotation_degrees.y = _yaw_deg
	_place_camera()


# --- public API -------------------------------------------------------------------------------------------------------------

## The current faction id (`axis` or `allies`).
func faction() -> String:
	return _faction


## Switches to [param id] (`axis` / `allies`); every slot keeps its role and takes that role's tank of the new faction.
func set_faction(id: String) -> void:
	if not FACTIONS.has(id) or id == _faction:
		return
	_faction = id
	_rebuild()


## The role (`light` / `medium` / `heavy`) selected in [param slot] (`hull` / `turret` / `gun`).
func role_of(slot: String) -> String:
	return str(_selection[slot])


## Selects [param role] for [param slot]; the other slots stay as they are.
func select(slot: String, role: String) -> void:
	if not _selection.has(slot) or role not in ROLES or _selection[slot] == role:
		return
	_selection[slot] = role
	_rebuild()


## The tank id each slot is built from now: `{hull, turret, gun}`.
func part_ids() -> Dictionary:
	var ids: Dictionary = {}
	for slot in SLOTS:
		ids[slot] = tank_id(_faction, str(_selection[slot]))
	return ids


## Back to Axis, Tiger I hull + Pz II turret + Pz II gun.
func reset() -> void:
	_faction = DEFAULT_FACTION
	_selection = DEFAULT_SELECTION.duplicate()
	_rebuild()


## The assembled tank node (see [method GarageBuilder.build]).
func tank_model() -> Node3D:
	return _model


## The one-line description of the current mix, e.g. "Tiger I hull · Panzer II Ausf. F turret · Panzer II Ausf. F gun".
func readout_text() -> String:
	var ids := part_ids()
	var parts: PackedStringArray = []
	for slot in SLOTS:
		parts.append("%s %s" % [tank_name(str(ids[slot])), slot])
	return " · ".join(parts)


## The shared label of the role option, from the Axis tank's role and tier: "Light · Tier 0".
func option_label(role: String) -> String:
	var d := _db.tank(tank_id("axis", role))
	return "%s · Tier %d" % [str(d.get("role", role)).capitalize(), int(d.get("tier", 0))]


## Display name of tank [param id] from the data (the id itself when it is unknown).
func tank_name(id: String) -> String:
	return str(_db.tank(id).get("name", id))


## The tank id of [param role] in [param faction_id].
static func tank_id(faction_id: String, role: String) -> String:
	return str((FACTIONS[faction_id] as Dictionary)[role])


## Turns the turntable on or off.
func set_auto_rotate(on: bool) -> void:
	_auto_rotate = on
	if _spin_button != null:
		_spin_button.set_pressed_no_signal(on)


## True while the turntable turns.
func auto_rotate() -> bool:
	return _auto_rotate


# --- world ------------------------------------------------------------------------------------------------------------------

func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.40, 0.42, 0.45)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.82, 0.88)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.40, 0.42, 0.45)
	env.fog_density = 0.012
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.name = "KeyLight"
	key.rotation_degrees = Vector3(-48.0, -38.0, 0.0)
	key.light_color = Color(1.0, 0.96, 0.9)
	key.light_energy = 1.5
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 40.0
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.name = "FillLight"
	fill.rotation_degrees = Vector3(-25.0, 140.0, 0.0)
	fill.light_color = Color(0.7, 0.8, 1.0)
	fill.light_energy = 0.55
	add_child(fill)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.name = "Floor"
	var plane := PlaneMesh.new()
	plane.size = Vector2(120.0, 120.0)
	floor_mesh.mesh = plane
	floor_mesh.material_override = _flat_material(Color(0.40, 0.41, 0.42), 0.92)
	add_child(floor_mesh)
	var pad := MeshInstance3D.new()
	pad.name = "Pad"
	var disc := CylinderMesh.new()
	disc.top_radius = 6.0
	disc.bottom_radius = 6.0
	disc.height = 0.08
	disc.radial_segments = 64
	disc.rings = 1
	pad.mesh = disc
	pad.position.y = -0.04 + 0.002
	pad.material_override = _flat_material(Color(0.31, 0.32, 0.33), 0.8)
	add_child(pad)
	_pivot = Node3D.new()
	_pivot.name = "Turntable"
	add_child(_pivot)
	_camera = Camera3D.new()
	_camera.name = "Camera"
	_camera.fov = 38.0
	_camera.far = 200.0
	add_child(_camera)
	_camera.make_current()
	_place_camera()


static func _flat_material(color: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m


func _place_camera() -> void:
	var pitch := deg_to_rad(_pitch_deg)
	var offset := Vector3(0.0, sin(pitch), cos(pitch)) * _distance
	# the camera looks along -Z with its right on +X: slide both it and its aim point left so the tank sits in the free part
	# of the screen, right of the panel
	var shift := Vector3(-_panel_shift_m(), 0.0, 0.0)
	_camera.position = TARGET + offset + shift
	_camera.look_at(TARGET + shift, Vector3.UP)


## Metres (at the target's distance) the view is moved so the target is centred between the panel's right edge and the screen's.
func _panel_shift_m() -> float:
	if _panel == null:
		return 0.0
	var size := get_viewport().get_visible_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		return 0.0
	var visible_w := 2.0 * _distance * tan(deg_to_rad(_camera.fov) * 0.5) * size.x / size.y
	return _panel.get_global_rect().end.x / (2.0 * size.x) * visible_w


## Rebuilds the tank from the current faction and selection and refreshes the buttons and the readout.
func _rebuild() -> void:
	if _building:
		return
	_building = true
	if _model != null:
		_pivot.remove_child(_model)
		_model.free()
		_model = null
	var ids := part_ids()
	_model = GarageBuilder.build(str(ids["hull"]), str(ids["turret"]), str(ids["gun"]))
	if _model != null:
		_pivot.add_child(_model)
	_refresh_ui()
	_building = false


# --- UI ---------------------------------------------------------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Ui"
	add_child(layer)
	var theme := Theme.new()
	theme.default_font_size = 22
	layer.add_child(_ui_root(theme))


func _ui_root(theme: Theme) -> Control:
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = theme
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	root.add_child(margin)
	var panel := PanelContainer.new()
	panel.name = "Panel"
	_panel = panel
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_PANEL
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(20.0)
	sb.border_color = Color(0.3, 0.33, 0.38)
	sb.set_border_width_all(2)
	panel.add_theme_stylebox_override("panel", sb)
	margin.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)
	var title := Label.new()
	title.text = "Modular Garage (visual demo)"
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", COL_ACCENT)
	col.add_child(title)
	var sub := Label.new()
	sub.text = "Any hull, any turret, any gun. No rules, just looks."
	sub.add_theme_font_size_override("font_size", 17)
	sub.add_theme_color_override("font_color", COL_DIM)
	col.add_child(sub)
	# faction
	var frow := HBoxContainer.new()
	frow.add_theme_constant_override("separation", 10)
	col.add_child(_row_label("FACTION  (F)"))
	col.add_child(frow)
	var fgroup := ButtonGroup.new()
	for fid in FACTIONS:
		var b := _toggle_button(fgroup, Vector2(0.0, 52.0))
		b.text = str((FACTIONS[fid] as Dictionary)["title"])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(set_faction.bind(fid))
		frow.add_child(b)
		_faction_buttons[fid] = b
	# slots
	for slot in SLOTS:
		var keys: Array = SLOT_KEYS[slot]
		var key_names: PackedStringArray = []
		for k: int in keys:
			key_names.append(OS.get_keycode_string(k as Key))
		var key_text := " / ".join(key_names)
		col.add_child(_row_label("%s  (%s)" % [SLOT_TITLES[slot], key_text]))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		col.add_child(row)
		var group := ButtonGroup.new()
		_option_groups[slot] = group
		_option_buttons[slot] = {}
		for role in ROLES:
			var b := _toggle_button(group, Vector2(206.0, 100.0))
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.pressed.connect(select.bind(slot, role))
			var inner := VBoxContainer.new()
			inner.set_anchors_preset(Control.PRESET_FULL_RECT)
			inner.alignment = BoxContainer.ALIGNMENT_CENTER
			inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
			inner.offset_left = 4.0
			inner.offset_right = -4.0
			inner.add_theme_constant_override("separation", 0)
			b.add_child(inner)
			var main := Label.new()
			main.text = option_label(role)
			main.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			main.mouse_filter = Control.MOUSE_FILTER_IGNORE
			inner.add_child(main)
			var from := Label.new()
			from.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			from.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			from.add_theme_font_size_override("font_size", 14)
			from.custom_minimum_size = Vector2(0.0, 36.0)   # two lines always, so the panel never changes size
			from.vertical_alignment = VERTICAL_ALIGNMENT_TOP
			from.mouse_filter = Control.MOUSE_FILTER_IGNORE
			inner.add_child(from)
			(_option_buttons[slot] as Dictionary)[role] = b
			_option_labels["%s/%s" % [slot, role]] = [main, from]
			row.add_child(b)
	# controls
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 10)
	col.add_child(crow)
	var reset_b := _plain_button("Reset  (R)")
	reset_b.pressed.connect(reset)
	crow.add_child(reset_b)
	_spin_button = _plain_button("Auto-rotate  (Space)")
	_spin_button.toggle_mode = true
	_spin_button.button_pressed = _auto_rotate
	_spin_button.toggled.connect(func(on: bool) -> void: _auto_rotate = on)
	crow.add_child(_spin_button)
	var sep := HSeparator.new()
	col.add_child(sep)
	_readout = Label.new()
	_readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_readout.custom_minimum_size = Vector2(660.0, 70.0)
	_readout.add_theme_font_size_override("font_size", 24)
	col.add_child(_readout)
	var hint := Label.new()
	hint.text = "1-3 hull · Q W E turret · A S D gun · F faction · R reset · Space spin · drag rotate · wheel zoom · Esc quit"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(660.0, 0.0)
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", COL_DIM)
	col.add_child(hint)
	return root


func _row_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", COL_DIM)
	return l


func _plain_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0.0, 52.0)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(b)
	return b


func _toggle_button(group: ButtonGroup, min_size: Vector2) -> Button:
	var b := _plain_button("")
	b.toggle_mode = true
	b.button_group = group
	b.custom_minimum_size = min_size
	return b


func _style_button(b: Button) -> void:
	b.add_theme_stylebox_override("normal", _box(COL_BUTTON, Color(0.30, 0.33, 0.38)))
	b.add_theme_stylebox_override("hover", _box(COL_BUTTON_HOVER, Color(0.5, 0.54, 0.6)))
	b.add_theme_stylebox_override("pressed", _box(Color(0.62, 0.43, 0.06), COL_ACCENT))
	b.add_theme_stylebox_override("hover_pressed", _box(Color(0.70, 0.49, 0.08), COL_ACCENT))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for c in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, COL_TEXT)


static func _box(fill: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	return sb


## Syncs the buttons (selected highlight, per-faction "from <tank>" lines) and the readout with the state.
func _refresh_ui() -> void:
	if _readout == null:
		return
	for fid in _faction_buttons:
		(_faction_buttons[fid] as Button).set_pressed_no_signal(fid == _faction)
	for slot in SLOTS:
		for role in ROLES:
			var b := (_option_buttons[slot] as Dictionary)[role] as Button
			b.set_pressed_no_signal(_selection[slot] == role)
			var labels: Array = _option_labels["%s/%s" % [slot, role]]
			(labels[0] as Label).text = option_label(role)
			(labels[1] as Label).text = "from " + tank_name(tank_id(_faction, role))
			var selected: bool = _selection[slot] == role
			(labels[0] as Label).add_theme_color_override("font_color", Color.WHITE if selected else COL_TEXT)
			(labels[1] as Label).add_theme_color_override("font_color", Color(1.0, 0.92, 0.7) if selected else COL_DIM)
	_spin_button.set_pressed_no_signal(_auto_rotate)
	_readout.text = readout_text()


# --- input ------------------------------------------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo:
			_on_key(k.physical_keycode)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_distance = clampf(_distance * 0.92, DISTANCE_MIN, DISTANCE_MAX)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_distance = clampf(_distance / 0.92, DISTANCE_MIN, DISTANCE_MAX)
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_yaw_deg = fposmod(_yaw_deg + mm.relative.x * DRAG_DEG_PER_PX, 360.0)
		_pitch_deg = clampf(_pitch_deg + mm.relative.y * DRAG_DEG_PER_PX, PITCH_MIN_DEG, PITCH_MAX_DEG)


func _on_key(code: Key) -> void:
	for slot in SLOTS:
		var keys: Array = SLOT_KEYS[slot]
		var i := keys.find(code)
		if i >= 0:
			select(slot, ROLES[i])
			return
	match code:
		KEY_F:
			set_faction("allies" if _faction == "axis" else "axis")
		KEY_R:
			reset()
		KEY_SPACE:
			set_auto_rotate(not _auto_rotate)
		KEY_ESCAPE:
			get_tree().quit()


# --- screenshot helpers -----------------------------------------------------------------------------------------------------

func _apply_user_args() -> void:
	var tokens: PackedStringArray = []
	var faction_arg := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--garage-faction="):
			faction_arg = a.get_slice("=", 1).to_lower()
		elif a.begins_with("--garage-yaw="):
			_yaw_deg = a.get_slice("=", 1).to_float()
		elif a.begins_with("--garage-spin="):
			_auto_rotate = a.get_slice("=", 1).to_lower() not in ["off", "0", "false"]
		elif a.begins_with("--garage="):
			tokens = a.get_slice("=", 1).split(",")
	if faction_arg in FACTIONS:
		_faction = faction_arg
	for i in mini(tokens.size(), SLOTS.size()):
		var t := tokens[i].strip_edges().to_lower()
		if t in ROLES:
			_selection[SLOTS[i]] = t
			continue
		for fid in FACTIONS:   # a tank id: its role, and its faction
			for role in ROLES:
				if tank_id(fid, role) == t:
					_selection[SLOTS[i]] = role
					if i == 0 and faction_arg == "":
						_faction = fid

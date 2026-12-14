class_name ModularPlaygroundScene
extends Node3D
## The modular progression playground garage (Phase A): a live, standalone loadout screen on a turntable. Five slots (hull, turret, gun,
## engine, radio) with family and tier buttons, a casemate toggle, the pending build as a big rotating model, equipped -> pending stats,
## capacity bar, validation reasons, purchase summary, Apply / Revert / Reset and saved builds. **All rules come from [ModularPlayground]**
## (`sim/garage/modular_playground.gd`, data `data/garage/playground.json`); this scene only renders and forwards calls. The model of each
## family and tier is a visual stand-in from `data/view/garage_playground.json` (the UI says when it is not that tier's own model).
##
## Launch: `tools/play.sh res://game/garage/playground.tscn` (`--windowed` for a window). Keys: F faction, Space spin, Enter apply,
## Backspace revert, Esc quit; left mouse drag rotates (sideways) and tilts (up / down), wheel zooms.
## Screenshot helpers (user args after `--`): `--pg-faction=axis|allies`, `--pg-mode=sandbox|demo`, `--pg-build=hull:heavy:3,turret:light:2,
## gun:medium:1,engine:standard:2,radio:standard:0,casemate:0` (sets the pending build, any subset), `--pg-apply` (applies it after setting),
## `--pg-spin=off`, `--pg-yaw=<deg>`.

const VIEW_PATH: String = "res://data/view/garage_playground.json"
const OLD_GARAGE_SCENE: String = "res://game/garage/garage.tscn"
## Slots in display order (the sim's order).
const SLOTS: Array[String] = ["hull", "turret", "gun", "engine", "radio"]
const SLOT_TITLES: Dictionary = {"hull": "HULL", "turret": "TURRET", "gun": "GUN", "engine": "ENGINE", "radio": "RADIO"}
## Slots that have a 3D part on the model (engine and radio have none).
const VISUAL_SLOTS: Array[String] = ["hull", "turret", "gun"]
## Stats shown in the comparison table (CP is the bar).
const STAT_ROWS: Array[String] = ["hp", "protection", "mobility", "vision", "turn", "firepower", "utility"]
const STAT_NAMES: Dictionary = {"hp": "HP", "protection": "Protection", "mobility": "Mobility", "vision": "Vision", "turn": "Turn",
	"firepower": "Firepower", "utility": "Utility"}

const TARGET: Vector3 = Vector3(0.0, 1.3, 0.0)
## Pitch (deg) the framing is computed for, the margin on the fitted distance, and the share of the screen height the model may use.
const FIT_PITCH_DEG: float = 24.0
const FIT_MARGIN: float = 1.06
const FIT_HEIGHT_SHARE: float = 0.78
const DISTANCE_MIN: float = 8.0
const ZOOM_MIN: float = 0.55
const ZOOM_MAX: float = 1.5
const PITCH_MIN_DEG: float = 6.0
const PITCH_MAX_DEG: float = 70.0
const SPIN_DEG_PER_S: float = 14.0
const DRAG_DEG_PER_PX: float = 0.3

const LEFT_W: float = 510.0
const RIGHT_W: float = 540.0
const EDGE: int = 18
const FONT: int = 20
## Family buttons that fit on the slot's title row; a slot with more wraps them into rows of this many under the title.
const INLINE_FAMILIES: int = 3

const COL_TEXT: Color = Color(0.95, 0.95, 0.92)
const COL_DIM: Color = Color(0.66, 0.68, 0.70)
const COL_ACCENT: Color = Color(0.98, 0.72, 0.18)
const COL_PANEL: Color = Color(0.07, 0.08, 0.10, 0.88)
const COL_BUTTON: Color = Color(0.17, 0.19, 0.22)
const COL_BUTTON_HOVER: Color = Color(0.25, 0.28, 0.32)
const COL_GOOD: Color = Color(0.45, 0.85, 0.45)
const COL_BAD: Color = Color(1.0, 0.42, 0.38)
const COL_WARN: Color = Color(1.0, 0.68, 0.30)
const COL_GOLD: Color = Color(1.0, 0.86, 0.35)

var _pg: ModularPlayground = ModularPlayground.from_file()
var _view: Dictionary = {}
var _art: GarageArt
var _faction: String = "axis"
var _auto_rotate: bool = true
var _yaw_deg: float = 150.0
var _pitch_deg: float = 24.0
var _zoom: float = 1.0
var _dragging: bool = false
var _model_key: String = ""
## Bounding radius (m, around the rotation axis) and height of the assembled model; set by [method _measure_model].
var _fit_radius: float = 4.6
var _fit_height: float = 3.0
var _ready_done: bool = false

var _pivot: Node3D
var _camera: Camera3D
var _model: Node3D
var _left_panel: PanelContainer
var _right_panel: PanelContainer

# UI widgets
var _slot_ui: Dictionary = {}              # slot -> {family_buttons, tier_buttons, info, desc, cost, note}
## The option the mouse rests on `{slot, family, tier}` (empty: none); the slot's cost line then describes it instead of the pending part.
var _hover: Dictionary = {}
var _casemate_button: Button
var _mode_buttons: Dictionary = {}         # mode -> Button
var _faction_buttons: Dictionary = {}      # faction -> Button
var _spin_button: Button
var _gold_label: Label
var _cp_label: Label
var _cp_bar: ProgressBar
var _cp_eq_bar: ProgressBar
var _stat_cells: Dictionary = {}           # stat -> [equipped Label, pending Label, delta Label]
var _check_label: Label
var _purchase_label: Label
var _apply_button: Button
var _apply_note: Label
var _revert_button: Button
var _reset_button: Button
var _name_edit: LineEdit
var _save_button: Button
var _saves_box: VBoxContainer
var _save_rows: Array[HBoxContainer] = []
var _caption: Label
var _old_button: Button


func _ready() -> void:
	_view = _load_view()
	_art = GarageArt.new(_view)
	_build_world()
	_build_ui()
	_apply_user_args()
	_ready_done = true
	_refresh()


func _process(delta: float) -> void:
	if _dragging and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_dragging = false
	if _auto_rotate and not _dragging:
		_yaw_deg = fposmod(_yaw_deg + SPIN_DEG_PER_S * delta, 360.0)
	_pivot.rotation_degrees.y = _yaw_deg
	_place_camera()


# --- public API (what the buttons call; tests use it too) -------------------------------------------------------------------

## The rules object the scene drives.
func playground() -> ModularPlayground:
	return _pg


## The cosmetic faction id (`axis` / `allies`).
func faction() -> String:
	return _faction


## Switches the faction (models only: the build and the sim are untouched).
func set_faction(id: String) -> void:
	if not (_view.get("factions", {}) as Dictionary).has(id) or id == _faction:
		return
	_faction = id
	_refresh()


## Pending := the option (slot, family, tier). Returns false for an option the data does not have.
func select_option(slot: String, family: String, tier: int) -> bool:
	var ok := _pg.select(slot, family, tier)
	_refresh()
	return ok


## Turns the casemate of the pending build on or off.
func set_casemate(on: bool) -> void:
	_pg.set_casemate(on)
	_refresh()


## Sandbox or demo mode.
func set_mode(mode: String) -> void:
	_pg.set_mode(mode)
	_refresh()


## Apply the pending build (the sim decides; returns its result `{ok, reasons, spent, bought}`).
func apply() -> Dictionary:
	var res := _pg.apply()
	_refresh()
	return res


## Pending := equipped.
func revert() -> void:
	_pg.revert()
	_refresh()


## Resets the current mode (the saves stay).
func reset_mode() -> void:
	_pg.reset()
	_refresh()


## Saves the pending build; the name comes from [param name] (empty: numbered by the sim).
func save_build(name: String = "") -> void:
	_pg.save_build(name.strip_edges())
	_refresh()


## Recalls saved build [param index] into the pending build.
func recall(index: int) -> void:
	_pg.recall(index)
	_refresh()


## Deletes saved build [param index].
func delete_save(index: int) -> void:
	_pg.delete_save(index)
	_refresh()


## Turntable on / off.
func set_auto_rotate(on: bool) -> void:
	_auto_rotate = on
	_refresh()


## True while the turntable turns.
func auto_rotate() -> bool:
	return _auto_rotate


## The assembled pending model (see [GarageBuilder]).
func tank_model() -> Node3D:
	return _model


## The art ids of the shown model (`{hull, turret, gun, casemate}`, the audit ids of the art proposals, see [GarageArt]); empty without a model.
func art_ids() -> Dictionary:
	return (_model.get_meta("art_ids", {}) as Dictionary) if _model != null else {}


## The tank model ids the pending build is shown with: `{hull, turret, gun, casemate}` (`turret` is "" with the casemate on).
func model_ids() -> Dictionary:
	return _model_ids(_pg.pending())


## The family button of [param slot] (null for the engine and radio, which have one family).
func family_button(slot: String, family: String) -> Button:
	return (_slot_ui[slot]["family_buttons"] as Dictionary).get(family) as Button


## The tier button T[param tier] of [param slot] (it shows the pending family).
func tier_button(slot: String, tier: int) -> Button:
	return (_slot_ui[slot]["tier_buttons"] as Array)[tier] as Button


## The visible line under [param slot] with the part's CP and model (and the stand-in note).
func slot_info(slot: String) -> String:
	return (_slot_ui[slot]["info"] as Label).text


## The identity text of the pending family of [param slot] ("Rapid bursts, low damage per hit"); from the data's `desc`.
func slot_desc(slot: String) -> String:
	return (_slot_ui[slot]["desc"] as Label).text


## The visible cost line under [param slot]: what the pending part (or the hovered option, see [method hover_option]) costs in gold, its CP
## change and whether it is affordable and fits the capacity.
func slot_cost(slot: String) -> String:
	return (_slot_ui[slot]["cost"] as Label).text


## Pretends the mouse rests on the option (slot, family, tier): the slot's cost line describes it (what the buttons do on mouse over).
func hover_option(slot: String, family: String, tier: int) -> void:
	_hover = {"slot": slot, "family": family, "tier": tier}
	_refresh_cost(slot)


## The mouse left the options: the cost lines describe the pending parts again.
func clear_hover() -> void:
	var slot := str(_hover.get("slot", ""))
	_hover = {}
	if slot != "":
		_refresh_cost(slot)


## The visible reason / note line under [param slot] (validation reasons, blocked options).
func slot_note(slot: String) -> String:
	return (_slot_ui[slot]["note"] as Label).text


## The casemate toggle.
func casemate_button() -> Button:
	return _casemate_button


## The Apply button.
func apply_button() -> Button:
	return _apply_button


## The line under the Apply button (why it is disabled).
func apply_note() -> String:
	return _apply_note.text


## The purchase summary text.
func purchase_text() -> String:
	return _purchase_label.text


## The validation text of the pending build.
func check_text() -> String:
	return _check_label.text


## The CP line ("14 / 16 CP ...").
func cp_text() -> String:
	return _cp_label.text


## The three texts of a stat row of the comparison: `[equipped, pending, change]`.
func stat_row(key: String) -> Array[String]:
	var cells: Array = _stat_cells[key]
	return [(cells[0] as Label).text, (cells[1] as Label).text, (cells[2] as Label).text]


## The bounding radius (m, around the rotation axis) the camera frames the assembled model with.
func fit_radius() -> float:
	return _fit_radius


## The model caption (stand-in lines under the model).
func caption_text() -> String:
	return _caption.text


## Number of saved-build rows shown.
func saves_rows() -> int:
	return _pg.saves().size()


## The Recall / Delete buttons of saved-build row [param index]: `[recall, delete]`.
func save_row_buttons(index: int) -> Array[Button]:
	var row := _save_rows[index]
	return [row.get_child(1) as Button, row.get_child(2) as Button]


## The save-name field.
func name_edit() -> LineEdit:
	return _name_edit


## The Save build button.
func save_button() -> Button:
	return _save_button


# --- view data ----------------------------------------------------------------------------------------------------------------

static func _load_view() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(VIEW_PATH))
	if parsed is Dictionary:
		return parsed
	push_error("playground: %s missing or not an object" % VIEW_PATH)
	return {}


## The visual entry of (slot, family, tier) in the current faction ([method GarageArt.entry]: `{model, part, art_id, stand_in, label, name}`);
## empty for engine / radio. Tier 0 is the shared starter.
func _visual(slot: String, family: String, tier: int) -> Dictionary:
	return _art.entry(_faction, slot, family, tier)


func _model_ids(pend: Dictionary) -> Dictionary:
	var out := {"hull": "", "turret": "", "gun": "", "casemate": bool(pend.get("casemate", false))}
	for slot in VISUAL_SLOTS:
		if slot == "turret" and bool(out["casemate"]):
			continue
		var p: Dictionary = pend[slot]
		out[slot] = str(_visual(slot, str(p["family"]), int(p["tier"])).get("model", ""))
	if bool(out["casemate"]):   # a real casemate model replaces the hull too (the StuG III, the Jagdpanzer IV)
		var hull: Dictionary = pend["hull"]
		var ce := _art.casemate_entry(_faction, str(hull["family"]), int(hull["tier"]))
		if not ce.is_empty() and not bool(ce.get("proxy", false)):
			out["hull"] = str((ce["hull"] as Dictionary)["model"])
	return out


# --- world --------------------------------------------------------------------------------------------------------------------

func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.34, 0.36, 0.40)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.82, 0.88)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.34, 0.36, 0.40)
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
	plane.size = Vector2(160.0, 160.0)
	floor_mesh.mesh = plane
	floor_mesh.material_override = _flat_material(Color(0.36, 0.37, 0.39), 0.92)
	add_child(floor_mesh)
	var pad := MeshInstance3D.new()
	pad.name = "Pad"
	var disc := CylinderMesh.new()
	disc.top_radius = 6.2
	disc.bottom_radius = 6.2
	disc.height = 0.08
	disc.radial_segments = 64
	disc.rings = 1
	pad.mesh = disc
	pad.position.y = -0.04 + 0.002
	pad.material_override = _flat_material(Color(0.27, 0.28, 0.30), 0.8)
	add_child(pad)
	_pivot = Node3D.new()
	_pivot.name = "Turntable"
	add_child(_pivot)
	_camera = Camera3D.new()
	_camera.name = "Camera"
	_camera.fov = 38.0
	_camera.far = 250.0
	add_child(_camera)
	_camera.make_current()
	_place_camera()


static func _flat_material(color: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m


## The camera looks at the model's pivot from the fitted distance, slid sideways so the pivot sits in the middle of the free space between the panels.
func _place_camera() -> void:
	var size := get_viewport().get_visible_rect().size
	var free_l := 0.0
	var free_r := size.x
	if _left_panel != null and _right_panel != null and size.x > 0.0:
		free_l = _left_panel.get_global_rect().end.x
		free_r = _right_panel.get_global_rect().position.x
		if free_r - free_l < 100.0:   # layout not done yet
			free_l = 0.0
			free_r = size.x
	var aspect := (free_r - free_l) / maxf(size.y, 1.0)
	var tan_half := tan(deg_to_rad(_camera.fov) * 0.5)
	# the whole assembly (gun included) must stay inside the free width at every turntable angle: a point at radius r and angle th from the view
	# axis is r*sin(th) to the side and r*cos(th) nearer the camera, so the distance d needs r*sin(th) <= t*(d - r*cos(th))
	var t_free := tan_half * maxf(aspect, 0.2)
	var fit := 0.0
	for i in 37:
		var th := PI * float(i) / 36.0
		fit = maxf(fit, _fit_radius * (sin(th) / t_free + cos(th)))
	var phi := deg_to_rad(FIT_PITCH_DEG)
	fit = maxf(fit, (2.0 * _fit_radius * sin(phi) + _fit_height * cos(phi)) / (2.0 * tan_half * FIT_HEIGHT_SHARE))
	fit *= FIT_MARGIN
	var dist := maxf(fit, DISTANCE_MIN) * _zoom
	var pitch := deg_to_rad(_pitch_deg)
	var visible_w := 2.0 * dist * tan_half * size.x / maxf(size.y, 1.0)
	var shift := Vector3(-((free_l + free_r) * 0.5 - size.x * 0.5) / maxf(size.x, 1.0) * visible_w, 0.0, 0.0)
	_camera.position = TARGET + Vector3(0.0, sin(pitch), cos(pitch)) * dist + shift
	_camera.look_at(TARGET + shift, Vector3.UP)


# --- model --------------------------------------------------------------------------------------------------------------------

func _rebuild_model(pend: Dictionary) -> void:
	var key := "%s|%s" % [_faction, [pend["hull"], pend["turret"], pend["gun"], pend["casemate"]]]
	if key == _model_key and _model != null:
		return
	_model_key = key
	if _model != null:
		_pivot.remove_child(_model)
		_model.free()
		_model = null
	_model = _art.build(_faction, pend)
	if _model != null:
		_pivot.add_child(_model)
		_measure_model()


## Centres the model's footprint on the rotation axis and measures its bounding radius and height (all mesh boxes, gun included).
func _measure_model() -> void:
	var pts: Array[Vector3] = []
	_collect_corners(_model, Transform3D.IDENTITY, pts)
	if pts.is_empty():
		return
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var top := 0.0
	for p in pts:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.z))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.z))
		top = maxf(top, p.y)
	var c := (lo + hi) * 0.5
	var r := 0.0
	for p in pts:
		r = maxf(r, Vector2(p.x - c.x, p.z - c.y).length())
	_model.position = Vector3(-c.x, 0.0, -c.y)
	_fit_radius = r
	_fit_height = top


## Appends the 8 corners of every mesh box under [param node] (in the frame of [param xf], the node's parent transform).
static func _collect_corners(node: Node, xf: Transform3D, out: Array[Vector3]) -> void:
	for child in node.get_children():
		var n3 := child as Node3D
		if n3 == null:
			continue
		var t := xf * n3.transform
		var mi := n3 as MeshInstance3D
		if mi != null and mi.mesh != null:
			var box := mi.get_aabb()
			for i in 8:
				out.append(t * box.get_endpoint(i))
		_collect_corners(n3, t, out)


# --- UI construction ----------------------------------------------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Ui"
	add_child(layer)
	var theme := Theme.new()
	theme.default_font_size = FONT
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = theme
	layer.add_child(root)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, EDGE)
	root.add_child(margin)
	var columns := HBoxContainer.new()
	columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.add_theme_constant_override("separation", 16)
	margin.add_child(columns)
	_left_panel = _panel(LEFT_W)
	_left_panel.name = "LeftPanel"
	columns.add_child(_left_panel)
	_build_left(_scroll_in(_left_panel))
	var middle := VBoxContainer.new()
	middle.name = "Middle"
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(middle)
	_build_middle(middle)
	_right_panel = _panel(RIGHT_W)
	_right_panel.name = "RightPanel"
	columns.add_child(_right_panel)
	_build_right(_scroll_in(_right_panel))


func _panel(width: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(width, 0.0)
	p.size_flags_vertical = Control.SIZE_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_PANEL
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	sb.border_color = Color(0.3, 0.33, 0.38)
	sb.set_border_width_all(2)
	p.add_theme_stylebox_override("panel", sb)
	return p


## A vertical scroll area filling [param panel]; returns the VBox inside it.
func _scroll_in(panel: PanelContainer) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	panel.add_child(sc)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_right", 8)
	pad.add_child(box)
	sc.add_child(pad)
	return box


func _build_left(col: VBoxContainer) -> void:
	col.add_child(_label("Modular Playground", 28, COL_ACCENT))
	for slot in SLOTS:
		_build_slot(col, slot)
		if slot == "turret":
			_casemate_button = _plain_button("Casemate (matches hull tier, no turret price)")
			_casemate_button.toggle_mode = true
			_casemate_button.custom_minimum_size = Vector2(0.0, 40.0)
			_casemate_button.add_theme_font_size_override("font_size", 18)
			_casemate_button.toggled.connect(func(on: bool) -> void: set_casemate(on))
			col.add_child(_casemate_button)
		_info_labels(col, slot)
		col.add_child(HSeparator.new())


func _build_slot(col: VBoxContainer, slot: String) -> void:
	var ui: Dictionary = {"family_buttons": {}, "tier_buttons": []}
	_slot_ui[slot] = ui
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	col.add_child(head)
	var title := _label(str(SLOT_TITLES[slot]), 22, COL_ACCENT)
	title.custom_minimum_size = Vector2(96.0, 0.0)
	head.add_child(title)
	var fams := _pg.families(slot)
	if fams.size() > 1:
		# up to three families share the title row; more (the five gun families) wrap into rows of three under the title
		var holder: Container = head
		if fams.size() > INLINE_FAMILIES:
			var grid := GridContainer.new()
			grid.columns = INLINE_FAMILIES
			grid.add_theme_constant_override("h_separation", 6)
			grid.add_theme_constant_override("v_separation", 4)
			col.add_child(grid)
			holder = grid
		for f in fams:
			var b := _plain_button(f.capitalize())
			b.custom_minimum_size = Vector2(0.0, 40.0)
			b.pressed.connect(_on_family.bind(slot, f))
			b.mouse_entered.connect(_on_hover.bind(slot, f, -1))
			b.mouse_exited.connect(clear_hover)
			holder.add_child(b)
			(ui["family_buttons"] as Dictionary)[f] = b
	else:
		var only := _label("%s (one family)" % str(fams[0]).capitalize(), 18, COL_DIM)
		head.add_child(only)
	var tiers := HBoxContainer.new()
	tiers.add_theme_constant_override("separation", 4)
	col.add_child(tiers)
	for t in _pg.tier_count():
		var b := _plain_button("T%d" % t)
		b.custom_minimum_size = Vector2(0.0, 50.0)
		b.add_theme_font_size_override("font_size", 16)
		b.pressed.connect(_on_tier.bind(slot, t))
		b.mouse_entered.connect(_on_hover.bind(slot, "", t))
		b.mouse_exited.connect(clear_hover)
		tiers.add_child(b)
		(ui["tier_buttons"] as Array).append(b)


func _info_labels(col: VBoxContainer, slot: String) -> void:
	var ui: Dictionary = _slot_ui[slot]
	var info := _label("", 15, COL_DIM)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(info)
	ui["info"] = info
	var desc := _label("", 16, COL_TEXT)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(desc)
	ui["desc"] = desc
	var cost := _label("", 15, COL_GOLD)
	cost.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(cost)
	ui["cost"] = cost
	var note := _label("", 17, COL_BAD)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.visible = false
	col.add_child(note)
	ui["note"] = note


func _build_middle(mid: VBoxContainer) -> void:
	var bar := HBoxContainer.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 10)
	mid.add_child(bar)
	var group := ButtonGroup.new()
	for fid in (_view.get("factions", {}) as Dictionary):
		var b := _plain_button(str((_view["factions"][fid] as Dictionary).get("title", fid)))
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.custom_minimum_size = Vector2(110.0, 44.0)
		b.toggle_mode = true
		b.button_group = group
		b.pressed.connect(set_faction.bind(fid))
		bar.add_child(b)
		_faction_buttons[fid] = b
	_spin_button = _plain_button("Spin (Space)")
	_spin_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_spin_button.custom_minimum_size = Vector2(140.0, 44.0)
	_spin_button.toggle_mode = true
	_spin_button.button_pressed = _auto_rotate
	_spin_button.toggled.connect(func(on: bool) -> void:
		_auto_rotate = on
		_refresh())
	bar.add_child(_spin_button)
	_old_button = _plain_button("Free mix (old demo)")
	_old_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_old_button.custom_minimum_size = Vector2(0.0, 44.0)
	_old_button.pressed.connect(open_old_garage)
	bar.add_child(_old_button)
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_child(spacer)
	var cap_panel := PanelContainer.new()
	cap_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.08, 0.10, 0.7)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(10.0)
	cap_panel.add_theme_stylebox_override("panel", sb)
	mid.add_child(cap_panel)
	var cap_box := VBoxContainer.new()
	cap_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap_box.add_theme_constant_override("separation", 6)
	cap_panel.add_child(cap_box)
	_caption = _label("", 17, COL_TEXT)
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap_box.add_child(_caption)
	var hint := _label("F faction · Space spin · Enter apply · Backspace revert · drag rotate · wheel zoom · Esc quit", 15, COL_DIM)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(520.0, 0.0)
	cap_box.add_child(hint)


func _build_right(col: VBoxContainer) -> void:
	# mode and gold
	col.add_child(_label("MODE", 18, COL_DIM))
	var mrow := HBoxContainer.new()
	mrow.add_theme_constant_override("separation", 8)
	col.add_child(mrow)
	var mgroup := ButtonGroup.new()
	for m: String in [ModularPlayground.MODE_SANDBOX, ModularPlayground.MODE_DEMO]:
		var b := _plain_button("Sandbox (free)" if m == ModularPlayground.MODE_SANDBOX else "Demo budget")
		b.toggle_mode = true
		b.button_group = mgroup
		b.custom_minimum_size = Vector2(0.0, 44.0)
		b.pressed.connect(set_mode.bind(m))
		mrow.add_child(b)
		_mode_buttons[m] = b
	_gold_label = _label("", 26, COL_GOLD)
	col.add_child(_gold_label)
	# capacity
	col.add_child(HSeparator.new())
	col.add_child(_label("CAPACITY (CP)", 18, COL_DIM))
	_cp_label = _label("", FONT, COL_TEXT)
	col.add_child(_cp_label)
	_cp_bar = _progress(26.0)
	col.add_child(_cp_bar)
	_cp_eq_bar = _progress(10.0)
	col.add_child(_cp_eq_bar)
	# stats
	col.add_child(HSeparator.new())
	col.add_child(_label("STATS", 18, COL_DIM))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 2)
	col.add_child(grid)
	for h in ["", "Equipped", "Pending", "Change"]:
		var hl := _label(h, 15, COL_DIM)
		hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(hl)
	for k in STAT_ROWS:
		grid.add_child(_label(str(STAT_NAMES[k]), 19, COL_TEXT))
		var cells: Array = []
		for i in 3:
			var l := _label("", 19, COL_TEXT)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_child(l)
			cells.append(l)
		_stat_cells[k] = cells
	# validation and purchase
	col.add_child(HSeparator.new())
	col.add_child(_label("BUILD CHECK", 18, COL_DIM))
	_check_label = _wrapped("", FONT)
	col.add_child(_check_label)
	col.add_child(_label("PURCHASE", 18, COL_DIM))
	_purchase_label = _wrapped("", FONT)
	col.add_child(_purchase_label)
	# apply
	_apply_button = _plain_button("Apply (free)")
	_apply_button.custom_minimum_size = Vector2(0.0, 58.0)
	_apply_button.add_theme_font_size_override("font_size", 24)
	_apply_button.pressed.connect(func() -> void: apply())
	col.add_child(_apply_button)
	_apply_note = _wrapped("", 17)
	_apply_note.add_theme_color_override("font_color", COL_BAD)
	col.add_child(_apply_note)
	var rrow := HBoxContainer.new()
	rrow.add_theme_constant_override("separation", 8)
	col.add_child(rrow)
	_revert_button = _plain_button("Revert (Backspace)")
	_revert_button.pressed.connect(revert)
	rrow.add_child(_revert_button)
	_reset_button = _plain_button("Reset mode")
	_reset_button.pressed.connect(reset_mode)
	rrow.add_child(_reset_button)
	# saves
	col.add_child(HSeparator.new())
	col.add_child(_label("SAVED BUILDS", 18, COL_DIM))
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 8)
	col.add_child(srow)
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Name (optional)"
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.custom_minimum_size = Vector2(0.0, 44.0)
	_name_edit.text_submitted.connect(func(_t: String) -> void: _on_save_pressed())   # Enter in the field saves
	srow.add_child(_name_edit)
	_save_button = _plain_button("Save build")
	_save_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	_save_button.pressed.connect(_on_save_pressed)
	srow.add_child(_save_button)
	_saves_box = VBoxContainer.new()
	_saves_box.add_theme_constant_override("separation", 4)
	col.add_child(_saves_box)


func _progress(height: float) -> ProgressBar:
	var p := ProgressBar.new()
	p.show_percentage = false
	p.custom_minimum_size = Vector2(0.0, height)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.14, 0.15, 0.18)
	bg.set_corner_radius_all(4)
	p.add_theme_stylebox_override("background", bg)
	return p


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _wrapped(text: String, size: int) -> Label:
	var l := _label(text, size, COL_TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(10.0, 0.0)
	return l


func _plain_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0.0, 46.0)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(b, COL_BUTTON, Color(0.30, 0.33, 0.38), COL_TEXT, 2)
	return b


## Styles [param b] (normal / hover / pressed / disabled all from the same look) with the given fill, border and font colour.
func _style_button(b: Button, fill: Color, border: Color, font: Color, border_w: int) -> void:
	var hover := fill.lerp(Color.WHITE, 0.10)
	b.add_theme_stylebox_override("normal", _box(fill, border, border_w))
	b.add_theme_stylebox_override("hover", _box(hover, border.lerp(Color.WHITE, 0.25), border_w))
	b.add_theme_stylebox_override("pressed", _box(fill.lerp(Color.BLACK, 0.15), border, border_w))
	b.add_theme_stylebox_override("hover_pressed", _box(hover, border, border_w))
	b.add_theme_stylebox_override("disabled", _box(fill, border, border_w))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for c in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(c, font)


## The look of a toggle button ([param on]: accent fill).
func _style_toggle(b: Button, on: bool) -> void:
	if on:
		_style_button(b, Color(0.62, 0.43, 0.06), COL_ACCENT, Color.WHITE, 3)
	else:
		_style_button(b, COL_BUTTON, Color(0.30, 0.33, 0.38), COL_TEXT, 2)


static func _box(fill: Color, border: Color, border_w: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(7)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	return sb


# --- UI behaviour -------------------------------------------------------------------------------------------------------------

func _on_family(slot: String, family: String) -> void:
	select_option(slot, family, _pg.tier_for_family(slot, family, int((_pg.pending()[slot] as Dictionary)["tier"])))


## A tier button selects that tier of the shown family; the family the sim says it belongs to ([method ModularPlayground.family_for_tier]:
## the starter family at T0).
func _on_tier(slot: String, tier: int) -> void:
	select_option(slot, _pg.family_for_tier(slot, str((_pg.pending()[slot] as Dictionary)["family"]), tier), tier)


## Mouse over a family button ([param tier] -1: the pending tier) or a tier button ([param family] "": the pending family).
func _on_hover(slot: String, family: String, tier: int) -> void:
	hover_option(slot, family, tier)


func _on_save_pressed() -> void:
	save_build(_name_edit.text)
	_name_edit.text = ""
	_name_edit.release_focus()


## Opens the old free-mix garage scene (visual demo).
func open_old_garage() -> void:
	get_tree().change_scene_to_file(OLD_GARAGE_SCENE)


# --- refresh ------------------------------------------------------------------------------------------------------------------

func _refresh() -> void:
	if not _ready_done:
		return
	var pend := _pg.pending()
	var eq := _pg.equipped()
	var reasons := _pg.validate(pend)
	for m: String in _mode_buttons:
		(_mode_buttons[m] as Button).set_pressed_no_signal(m == _pg.mode())
		_style_toggle(_mode_buttons[m] as Button, m == _pg.mode())
	for f: String in _faction_buttons:
		(_faction_buttons[f] as Button).set_pressed_no_signal(f == _faction)
		_style_toggle(_faction_buttons[f] as Button, f == _faction)
	_spin_button.set_pressed_no_signal(_auto_rotate)
	_style_toggle(_spin_button, _auto_rotate)
	var demo := _pg.mode() == ModularPlayground.MODE_DEMO
	_gold_label.text = "Gold: %d" % _pg.gold() if demo else "Gold: not used (everything is free)"
	for slot in SLOTS:
		_refresh_slot(slot, pend, eq, reasons)
	_refresh_casemate(pend)
	_refresh_stats(pend, eq)
	_refresh_check(pend, eq, reasons)
	_refresh_apply(pend, eq, reasons)
	_refresh_saves()
	_rebuild_model(pend)
	_caption.text = _caption_lines(pend)


func _part_is(build: Dictionary, slot: String, family: String, tier: int) -> bool:
	var p: Dictionary = build[slot]
	return str(p["family"]) == family and int(p["tier"]) == tier


## The reasons of [param reasons] that concern [param slot] (the no-gold reason is the right panel's).
func _slot_reasons(slot: String, reasons: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for r in reasons:
		if str(r["code"]) == "no_gold":
			continue
		var involved: Array = r["slots"]
		if slot == str(r["slot"]) or involved.has(slot) or (slot == "turret" and involved.has("casemate")):
			out.append(_reason_text(r, slot))
	return out


func _refresh_slot(slot: String, pend: Dictionary, eq: Dictionary, reasons: Array[Dictionary]) -> void:
	var ui: Dictionary = _slot_ui[slot]
	var part: Dictionary = pend[slot]
	var fam := str(part["family"])
	var tier := int(part["tier"])
	var locked := slot == "turret" and bool(pend["casemate"])
	var demo := _pg.mode() == ModularPlayground.MODE_DEMO
	# family buttons
	var notes: Array[String] = []
	var blocked_by: Dictionary = {}   # reason text -> names of the blocked families (one note per text)
	for f: String in (ui["family_buttons"] as Dictionary):
		var b := (ui["family_buttons"] as Dictionary)[f] as Button
		var ftier := _pg.tier_for_family(slot, f, tier)   # what a click selects (T1 for a family without T0 while T0 is pending)
		var st := _pg.option_status(slot, f, ftier)
		var is_pending := f == fam
		var is_eq := str((eq[slot] as Dictionary)["family"]) == f
		var blocked := bool(st["blocked"]) and not is_pending
		var border := COL_GOOD if is_eq else Color(0.30, 0.33, 0.38)
		var fill := COL_BUTTON
		var font := COL_TEXT
		if is_pending:
			fill = Color(0.62, 0.43, 0.06)
		elif blocked:
			fill = Color(0.10, 0.10, 0.11)
			font = Color(0.45, 0.46, 0.48)
			border = Color(0.2, 0.2, 0.22)
			var why := _block_text(slot, st)
			if not blocked_by.has(why):
				blocked_by[why] = []
			(blocked_by[why] as Array).append(f.capitalize())
		_style_button(b, fill, border, font, 3 if is_eq else 2)
		b.disabled = blocked or locked
		b.tooltip_text = ("Blocked: " + _block_text(slot, st) if blocked else _option_line(slot, f, ftier, pend, eq)) + "\n" + _pg.family_desc(slot, f)
	# tier buttons; the family of each is the sim's call (T0 = the starter family, whatever family is shown)
	for t in _pg.tier_count():
		var b := tier_button(slot, t)
		var tfam := _pg.family_for_tier(slot, fam, t)
		var st := _pg.option_status(slot, tfam, t)
		var is_pending := _part_is(pend, slot, tfam, t)
		var is_eq := _part_is(eq, slot, tfam, t)
		var owned := bool(st["owned"])
		var buy := int(st["buy_cost"])
		var blocked := bool(st["blocked"]) and not is_pending
		var sub := ""
		var fill := COL_BUTTON
		var border := Color(0.30, 0.33, 0.38)
		var font := COL_TEXT
		var bw := 2
		if blocked:
			sub = "blocked"
			fill = Color(0.10, 0.10, 0.11)
			border = Color(0.2, 0.2, 0.22)
			font = Color(0.45, 0.46, 0.48)
		elif is_pending:
			sub = "equipped" if is_eq else ("pending" if owned else "buy %dg" % buy)
			fill = Color(0.62, 0.43, 0.06)
			border = COL_GOOD if is_eq else COL_ACCENT
			bw = 3
			font = Color.WHITE
		elif is_eq:
			sub = "equipped"
			border = COL_GOOD
			bw = 3
		elif owned:
			sub = "owned" if demo else "free"
			font = COL_DIM if not demo else COL_TEXT
		else:
			sub = "%dg" % buy
			fill = Color(0.13, 0.16, 0.24)
			border = Color(0.38, 0.48, 0.70)
			font = COL_GOLD if buy <= _pg.gold() else COL_WARN
		if is_pending and bool(st["blocked"]):
			border = COL_BAD   # the pending part is part of a rule violation
		_style_button(b, fill, border, font, bw)
		var head := "Starter" if t == 0 else "T%d" % t
		b.text = "%s\n%s" % [head, sub]
		b.disabled = blocked or locked
		var tip := "%s T%d" % [_pg.family_name(slot, tfam), t]
		if slot == "hull":
			tip += " · provides %d CP" % int(st["capacity"])
		else:
			tip += " · %d CP" % int(st["cp"])
		if blocked:
			tip += "\nBlocked: " + _block_text(slot, st)
		elif not owned:
			tip += "\nBuy cost: %d gold (cumulative from your highest owned tier)" % buy
		elif is_eq:
			tip += "\nEquipped"
		if tfam != fam:   # the T0 button of a family without a T0
			tip += "\n" + _pg.missing_part_text(slot, fam)
		b.tooltip_text = tip + "\n" + _option_line(slot, tfam, t, pend, eq)
	# info line
	var info := _slot_info(slot, pend, eq)
	(ui["info"] as Label).text = info
	# note line
	var rs := _slot_reasons(slot, reasons)
	var note := ui["note"] as Label
	if locked:
		var lines: Array[String] = ["Casemate replaces the turret (your turret choice is kept)."]
		lines.append_array(rs)
		var off := _pg.casemate_option_status(false)
		if bool(off["blocked"]):
			lines.append("Casemate cannot be turned off: " + _block_text("casemate", off))
		note.text = " · ".join(lines)
		note.add_theme_color_override("font_color", COL_BAD if not rs.is_empty() else COL_WARN)
	elif not rs.is_empty():
		note.text = " · ".join(rs)
		note.add_theme_color_override("font_color", COL_BAD)
	else:
		for why: String in blocked_by:   # "Light, Medium: Howitzer needs ... (hint)": which families, one line per reason
			notes.append("%s: %s" % [", ".join(blocked_by[why] as Array), why])
		if slot == "turret" and bool(_pg.casemate_option_status(true)["blocked"]):
			notes.append("Casemate: " + _block_text("casemate", _pg.casemate_option_status(true)))
		note.text = " · ".join(notes)
		note.add_theme_color_override("font_color", COL_WARN)
	note.visible = not note.text.is_empty()
	_refresh_cost(slot)


## The first hard reason of an option status that concerns [param slot], as text, with the hint what to change first.
func _block_text(slot: String, status: Dictionary) -> String:
	for r: Dictionary in status["reasons"]:
		if bool(r["hard"]) and ((r["slots"] as Array).has(slot) or str(r["slot"]) == slot):
			return _reason_text(r, slot)
	return "not available"


## The text of a reason followed by its fix hint in brackets. [param slot] is the slot the viewer would change: the data's `fix_gun` for the
## gun, `fix_mount` for the turret / casemate. The build check and the Apply note pass the reason's own slot (`r.slot`, "gun" for an
## incompatibility), so they show the fix of the part the reason names; reasons without hints (capacity, gold, casemate hull) show none.
static func _reason_text(r: Dictionary, slot: String) -> String:
	var hint := str(r.get("fix_gun" if slot == "gun" else "fix_mount", ""))
	return "%s (%s)" % [str(r["text"]), hint] if hint != "" else str(r["text"])


## The cost line of the option (slot, family, tier) judged as "the pending build with this part swapped in": equipped / gold (owned, free,
## affordable or not), CP of the part and its change against the equipped part, whether the whole build still fits the capacity, and a block with its reason.
func _option_line(slot: String, family: String, tier: int, pend: Dictionary, eq: Dictionary, with_name: bool = true) -> String:
	var st := _pg.option_status(slot, family, tier)
	var parts: Array[String] = []
	if not _pg.has_part(slot, family, tier):   # no T0 outside the starter family: never shown as free or buyable
		return "%s T%d · BLOCKED: %s" % [_pg.family_name(slot, family), tier, _block_text(slot, st)]
	if with_name:
		parts.append("%s T%d" % [_pg.family_name(slot, family), tier])
	var demo := _pg.mode() == ModularPlayground.MODE_DEMO
	var buy := int(st["buy_cost"])
	if _part_is(eq, slot, family, tier):
		parts.append("equipped")
	elif not demo:
		parts.append("free (sandbox)")
	elif bool(st["owned"]):
		parts.append("owned, free to equip")
	elif buy <= _pg.gold():
		parts.append("buy %d gold, affordable (%d left)" % [buy, _pg.gold() - buy])
	else:
		parts.append("buy %d gold: NOT ENOUGH (have %d)" % [buy, _pg.gold()])
	var old := _pg.part_info(slot, str((eq[slot] as Dictionary)["family"]), int((eq[slot] as Dictionary)["tier"]))
	if slot == "hull":
		parts.append("provides %d CP (%+d)" % [int(st["capacity"]), int(st["capacity"]) - int(old.get("capacity", 0))])
	else:
		parts.append("%d CP (%+d)" % [int(st["cp"]), int(st["cp"]) - int(old.get("cp", 0))])
	var cand := pend.duplicate(true)
	cand[slot] = ModularPlayground.make_part(family, tier)
	var stats := _pg.stats(cand)
	if int(stats["cp_used"]) > int(stats["cp_capacity"]):
		parts.append("build %d/%d CP: OVER capacity" % [int(stats["cp_used"]), int(stats["cp_capacity"])])
	else:
		parts.append("build %d/%d CP fits" % [int(stats["cp_used"]), int(stats["cp_capacity"])])
	if bool(st["blocked"]) and not _part_is(pend, slot, family, tier):
		parts.append("BLOCKED: " + _block_text(slot, st))
	return " · ".join(parts)


## The desc and cost lines of [param slot]: of the hovered option when the mouse rests on one of this slot, else of the pending part.
func _refresh_cost(slot: String) -> void:
	if not _ready_done or not _slot_ui.has(slot):
		return
	var ui: Dictionary = _slot_ui[slot]
	var pend := _pg.pending()
	var eq := _pg.equipped()
	var desc := ui["desc"] as Label
	var cost := ui["cost"] as Label
	if slot == "turret" and bool(pend["casemate"]):
		var hull: Dictionary = pend["hull"]
		desc.text = "Replaces the turret; its family and tier follow the hull."
		var cm_cp := int(_pg.casemate_info(str(hull["family"]), int(hull["tier"])).get("cp", 0))
		var old_cp := 0   # the equipped mount: its casemate or its turret
		if bool(eq["casemate"]):
			old_cp = int(_pg.casemate_info(str((eq["hull"] as Dictionary)["family"]), int((eq["hull"] as Dictionary)["tier"])).get("cp", 0))
		else:
			old_cp = int(_pg.part_info("turret", str((eq["turret"] as Dictionary)["family"]), int((eq["turret"] as Dictionary)["tier"])).get("cp", 0))
		var st := _pg.stats(pend)
		var over := int(st["cp_used"]) > int(st["cp_capacity"])
		cost.text = "Casemate %s T%d · no gold · %d CP (%+d) · build %d/%d CP%s" % [str(hull["family"]), int(hull["tier"]), cm_cp, cm_cp - old_cp,
			int(st["cp_used"]), int(st["cp_capacity"]), ": OVER capacity" if over else " fits"]
		var cm_status := _pg.casemate_option_status(true)
		if bool(cm_status["blocked"]):
			cost.text += " · BLOCKED: " + _block_text("casemate", cm_status)
		cost.add_theme_color_override("font_color", COL_BAD if over or bool(cm_status["blocked"]) else COL_GOLD)
		return
	var fam := str((pend[slot] as Dictionary)["family"])
	var tier := int((pend[slot] as Dictionary)["tier"])
	if not _hover.is_empty() and str(_hover["slot"]) == slot:
		if str(_hover["family"]) != "":
			fam = str(_hover["family"])
			tier = _pg.tier_for_family(slot, fam, tier)   # a family button selects T1 when the pending tier is T0 and it has no T0
		if int(_hover["tier"]) >= 0:
			tier = int(_hover["tier"])
			if tier == 0:
				fam = _pg.family_for_tier(slot, fam, 0)   # the T0 button is the shared starter
	var hovering := not _hover.is_empty() and str(_hover["slot"]) == slot
	desc.text = _pg.family_desc(slot, fam)
	cost.text = _option_line(slot, fam, tier, pend, eq, hovering and not _part_is(pend, slot, fam, tier))
	var bad := cost.text.contains("NOT ENOUGH") or cost.text.contains("OVER capacity") or cost.text.contains("BLOCKED")
	cost.add_theme_color_override("font_color", COL_BAD if bad else COL_GOLD)


func _slot_info(slot: String, pend: Dictionary, eq: Dictionary) -> String:
	var part: Dictionary = pend[slot]
	var fam := str(part["family"])
	var tier := int(part["tier"])
	var parts: Array[String] = []
	if slot == "turret" and bool(pend["casemate"]):
		var hull: Dictionary = pend["hull"]
		var row := _pg.casemate_info(str(hull["family"]), int(hull["tier"]))
		parts.append("Casemate %s T%d" % [str(hull["family"]), int(hull["tier"])])
		parts.append("%d CP" % int(row.get("cp", 0)))
		var ce := _art.casemate_entry(_faction, str(hull["family"]), int(hull["tier"]))
		if ce.is_empty() or bool(ce.get("proxy", false)):
			parts.append(str((_view.get("casemate", {}) as Dictionary).get("label", "casemate proxy")))
		else:
			parts.append("%s model" % str(ce["name"]))
		return " · ".join(parts)
	var row := _pg.part_info(slot, fam, tier)
	parts.append("%s T%d" % [_pg.family_name(slot, fam), tier])
	if row.is_empty():   # a recalled old build: this part has no T0
		parts.append("does not exist (%s)" % _pg.missing_part_text(slot, fam))
		return " · ".join(parts)
	if slot == "hull":
		parts.append("provides %d CP" % int(row.get("capacity", 0)))
	else:
		parts.append("%d CP" % int(row.get("cp", 0)))
	if slot in VISUAL_SLOTS:
		var v := _visual(slot, fam, tier)
		parts.append("%s model%s" % [str(v.get("name", "?")), GarageArt.mark(v)])
	else:
		parts.append(str(_view.get("no_visual", "no visual part")))
	return " · ".join(parts)


func _refresh_casemate(pend: Dictionary) -> void:
	var on := bool(pend["casemate"])
	_casemate_button.set_pressed_no_signal(on)
	var st := _pg.casemate_option_status(not on)   # what the click would do
	var blocked := bool(st["blocked"])
	_casemate_button.disabled = blocked
	if blocked and on:
		_style_button(_casemate_button, Color(0.30, 0.22, 0.06), COL_BAD, Color(0.75, 0.70, 0.60), 3)
		_casemate_button.tooltip_text = "Casemate cannot be turned off: " + _block_text("casemate", st)
	elif blocked:
		_style_button(_casemate_button, Color(0.10, 0.10, 0.11), Color(0.2, 0.2, 0.22), Color(0.45, 0.46, 0.48), 2)
		_casemate_button.tooltip_text = "Casemate: " + _block_text("casemate", st)
	elif on:
		_style_button(_casemate_button, Color(0.62, 0.43, 0.06), COL_ACCENT, Color.WHITE, 3)
		_casemate_button.tooltip_text = "Casemate on: it replaces the turret (family and tier follow the hull)"
	else:
		_style_button(_casemate_button, COL_BUTTON, Color(0.30, 0.33, 0.38), COL_TEXT, 2)
		_casemate_button.tooltip_text = "Replace the turret with a casemate (family and tier follow the hull, no turret price)"
	_casemate_button.text = ("[x] " if on else "[ ] ") + "Casemate (matches hull tier, no turret price)"


func _refresh_stats(pend: Dictionary, eq: Dictionary) -> void:
	var cmp := _pg.compare(eq, pend)
	var used := int((cmp["cp_used"] as Dictionary)["to"])
	var cap := int((cmp["cp_capacity"] as Dictionary)["to"])
	var eq_used := int((cmp["cp_used"] as Dictionary)["from"])
	var eq_cap := int((cmp["cp_capacity"] as Dictionary)["from"])
	var over := used > cap
	_cp_label.text = "Pending %d / %d CP%s   (equipped %d / %d)" % [used, cap, "  OVER" if over else "", eq_used, eq_cap]
	_cp_label.add_theme_color_override("font_color", COL_BAD if over else COL_TEXT)
	_set_bar(_cp_bar, used, cap, COL_BAD if over else COL_ACCENT)
	_set_bar(_cp_eq_bar, eq_used, eq_cap, Color(0.5, 0.58, 0.68) if eq_used <= eq_cap else COL_BAD)
	for k in STAT_ROWS:
		var d: Dictionary = cmp[k]
		var cells: Array = _stat_cells[k]
		(cells[0] as Label).text = _fmt(k, d["from"])
		(cells[1] as Label).text = _fmt(k, d["to"])
		var delta: float = float(d["delta"])
		var dl := cells[2] as Label
		if absf(delta) < 0.0001:
			dl.text = "-"
			dl.add_theme_color_override("font_color", COL_DIM)
		else:
			dl.text = ("%+.1f" % delta) if k == "protection" else ("%+d" % int(delta))
			dl.add_theme_color_override("font_color", COL_GOOD if delta > 0.0 else COL_BAD)


func _set_bar(bar: ProgressBar, value: int, max_value: int, color: Color) -> void:
	bar.max_value = maxi(max_value, 1)
	bar.value = mini(value, max_value)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("fill", fill)


static func _fmt(key: String, v: Variant) -> String:
	return ("%.1f" % float(v)) if key == "protection" else str(int(v))


func _refresh_check(pend: Dictionary, eq: Dictionary, reasons: Array[Dictionary]) -> void:
	var lines: Array[String] = []
	for r in reasons:
		lines.append("- " + _reason_text(r, str(r["slot"])))
	if reasons.is_empty():
		_check_label.text = "OK: the pending build is valid" + (" (no changes)" if pend == eq else "")
		_check_label.add_theme_color_override("font_color", COL_GOOD)
	else:
		_check_label.text = "\n".join(lines)
		_check_label.add_theme_color_override("font_color", COL_BAD)
	# purchase summary
	var cost := _pg.purchase_cost(pend)
	var out: Array[String] = []
	if _pg.mode() == ModularPlayground.MODE_SANDBOX:
		out.append("Sandbox: everything is free, nothing to buy.")
	else:
		for it: Dictionary in cost["items"]:
			var from_t := int(it["from_tier"])
			var to_t := int(it["tier"])
			var tiers_text := "T%d" % to_t if from_t == to_t else "T%d-T%d" % [from_t, to_t]
			out.append("%s %s: %d gold" % [_pg.family_name(str(it["slot"]), str(it["family"])), tiers_text, int(it["price"])])
		if bool(pend["casemate"]):
			out.append("Casemate: no price")
		if (cost["items"] as Array).is_empty():
			out.append("Nothing to buy: every part is owned.")
		else:
			out.append("Total: %d gold (you have %d)" % [int(cost["gold"]), _pg.gold()])
	_purchase_label.text = "\n".join(out)
	_purchase_label.add_theme_color_override("font_color", COL_GOLD if int(cost["gold"]) > 0 else COL_TEXT)


func _refresh_apply(pend: Dictionary, eq: Dictionary, reasons: Array[Dictionary]) -> void:
	var cost := int(_pg.purchase_cost(pend)["gold"])
	var same := pend == eq
	var text := "Apply (free)" if cost == 0 else "Apply & buy: %d gold" % cost
	var note := ""
	if not reasons.is_empty():
		var rs: Array[String] = []
		for r in reasons:
			rs.append(_reason_text(r, str(r["slot"])))
		note = "Cannot apply: " + "; ".join(rs)
	elif same:
		text = "Apply (no changes)"
		note = "Nothing to apply: the pending build is the equipped build."
	_apply_button.text = text
	_apply_button.disabled = not note.is_empty()
	_apply_note.text = note
	_apply_note.visible = not note.is_empty()
	_apply_button.tooltip_text = note if not note.is_empty() else ("Equip the pending build" + (" and buy the missing parts for %d gold" % cost if cost > 0 else " (nothing to pay)"))
	if _apply_button.disabled:
		_style_button(_apply_button, Color(0.13, 0.13, 0.15), Color(0.25, 0.25, 0.28), Color(0.5, 0.5, 0.52), 2)
	else:
		_style_button(_apply_button, Color(0.16, 0.42, 0.20), COL_GOOD, Color.WHITE, 3)
	_revert_button.disabled = same
	_revert_button.modulate = Color(1, 1, 1, 0.5) if same else Color.WHITE


func _refresh_saves() -> void:
	var list := _pg.saves()
	while _save_rows.size() < list.size():
		_save_rows.append(_make_save_row(_save_rows.size()))
	for i in _save_rows.size():
		var row := _save_rows[i]
		row.visible = i < list.size()
		if i < list.size():
			var sv: Dictionary = list[i]
			((row.get_child(0) as VBoxContainer).get_child(0) as Label).text = str(sv["name"])
			((row.get_child(0) as VBoxContainer).get_child(1) as Label).text = _build_summary(sv["build"])


## One reusable saved-build row (name + summary, Recall, Delete) for list index [param index].
func _make_save_row(index: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var txt := VBoxContainer.new()
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt.add_theme_constant_override("separation", 0)
	var nm := _label("", 19, COL_TEXT)
	nm.clip_text = true
	txt.add_child(nm)
	var sm := _label("", 14, COL_DIM)
	sm.clip_text = true
	txt.add_child(sm)
	row.add_child(txt)
	var rb := _plain_button("Recall")
	rb.size_flags_horizontal = Control.SIZE_SHRINK_END
	rb.pressed.connect(func() -> void: recall(index))
	var db := _plain_button("Delete")
	db.size_flags_horizontal = Control.SIZE_SHRINK_END
	db.pressed.connect(func() -> void: delete_save(index))
	row.add_child(rb)
	row.add_child(db)
	_saves_box.add_child(row)
	return row


## "H heavy 3 · T medium 1 · G medium 1 · E 2 · R 0" (+ " · casemate").
func _build_summary(b: Dictionary) -> String:
	var parts: Array[String] = []
	for slot in SLOTS:
		var p: Dictionary = b[slot]
		var letter: String = str(SLOT_TITLES[slot]).substr(0, 1)
		if slot in ["engine", "radio"]:
			parts.append("%s T%d" % [letter, int(p["tier"])])
		else:
			parts.append("%s %s T%d" % [letter, str(p["family"]), int(p["tier"])])
	if bool(b.get("casemate", false)):
		parts.append("casemate")
	return " · ".join(parts)


func _caption_lines(pend: Dictionary) -> String:
	var lines: Array[String] = []
	var hull_p: Dictionary = pend["hull"]
	var ce := {}
	if bool(pend["casemate"]):
		ce = _art.casemate_entry(_faction, str(hull_p["family"]), int(hull_p["tier"]))
		if ce.is_empty():
			ce = {"proxy": true}
	var real_casemate := not ce.is_empty() and not bool(ce.get("proxy", false))
	for slot in VISUAL_SLOTS:
		var p: Dictionary = pend[slot]
		if slot == "turret" and not ce.is_empty():
			if real_casemate:
				lines.append("Casemate · %s model  (hull %s T%d)" % [str(ce["name"]), str(hull_p["family"]), int(hull_p["tier"])])
			else:
				lines.append(str((_view.get("casemate", {}) as Dictionary).get("label", "Casemate: proxy")) + "  (hull %s T%d)" % [
					str(hull_p["family"]), int(hull_p["tier"])])
			continue
		var v := _visual(slot, str(p["family"]), int(p["tier"]))
		if slot == "hull" and real_casemate:
			v = {"name": str(ce["name"]) + " hull", "stand_in": false}
		var tier_text := "Starter" if int(p["tier"]) == 0 else "T%d %s" % [int(p["tier"]), str(p["family"])]
		lines.append("%s · %s: %s model%s" % [str(SLOT_TITLES[slot]).capitalize(), tier_text,
			str(v.get("name", "?")), GarageArt.mark(v)])
	lines.append("Engine / Radio: " + str(_view.get("no_visual", "no visual part")))
	return "\n".join(lines)


# --- input --------------------------------------------------------------------------------------------------------------------

## A click anywhere outside the name field takes the keyboard back from it (the buttons never take focus themselves).
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and _name_edit != null and _name_edit.has_focus():
		if not _name_edit.get_global_rect().has_point((event as InputEventMouseButton).position):
			_name_edit.release_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo:
			_on_key(k.physical_keycode)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			if mb.pressed:
				get_viewport().gui_release_focus()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom = clampf(_zoom * 0.92, ZOOM_MIN, ZOOM_MAX)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = clampf(_zoom / 0.92, ZOOM_MIN, ZOOM_MAX)
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_yaw_deg = fposmod(_yaw_deg + mm.relative.x * DRAG_DEG_PER_PX, 360.0)
		_pitch_deg = clampf(_pitch_deg + mm.relative.y * DRAG_DEG_PER_PX, PITCH_MIN_DEG, PITCH_MAX_DEG)


func _on_key(code: Key) -> void:
	if _name_edit != null and _name_edit.has_focus():   # typing a name: no shortcut fires, Esc only leaves the field
		if code == KEY_ESCAPE:
			_name_edit.release_focus()
		return
	match code:
		KEY_F:
			set_faction("allies" if _faction == "axis" else "axis")
		KEY_SPACE:
			set_auto_rotate(not _auto_rotate)
		KEY_ENTER, KEY_KP_ENTER:
			if not _apply_button.disabled:
				apply()
		KEY_BACKSPACE:
			revert()
		KEY_ESCAPE:
			get_tree().quit()


# --- screenshot helpers -------------------------------------------------------------------------------------------------------

func _apply_user_args() -> void:
	var build_arg := ""
	var do_apply := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pg-faction="):
			var f := a.get_slice("=", 1).to_lower()
			if (_view.get("factions", {}) as Dictionary).has(f):
				_faction = f
		elif a.begins_with("--pg-mode="):
			_pg.set_mode(a.get_slice("=", 1).to_lower())
		elif a.begins_with("--pg-build="):
			build_arg = a.get_slice("=", 1)
		elif a == "--pg-apply":
			do_apply = true
		elif a.begins_with("--pg-spin="):
			_auto_rotate = a.get_slice("=", 1).to_lower() not in ["off", "0", "false"]
		elif a.begins_with("--pg-yaw="):
			_yaw_deg = a.get_slice("=", 1).to_float()
	for tok in build_arg.split(",", false):
		var bits := tok.strip_edges().split(":")
		if bits[0] == "casemate":
			_pg.set_casemate(bits.size() > 1 and bits[1] not in ["0", "off", "false"])
		elif bits.size() == 3:
			_pg.select(bits[0], bits[1], int(bits[2]))
	if do_apply:
		_pg.apply()

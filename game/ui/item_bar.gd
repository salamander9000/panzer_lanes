class_name ItemBar
extends Control
## INERT since step 2b part 1: the item slots are part of the [TankCluster] now (the [Hud] owns it and emits `item_slot_clicked`). This
## control stays only so `duel.gd` still compiles until part 2 deletes it, with its layout helpers (tests). It draws nothing.
## The inventory bar of match mode (`hud.json` `item_bar`): one square per slot (4), right of the E ability icon at the bottom. Each shows
## its key (`controls.json` `item_keys`), the item's name, a stack count, a cooldown shade with the seconds left, a ring that empties while
## a repair kit heals, "passive" for binoculars and "ON" while their sight bonus is active. A click on a slot asks to use it
## ([signal slot_clicked]); the key does the same through the duel. It reads the sim ([Shop.inventory]) and decides nothing: the sim
## refuses an empty slot, a full-HP repair, a cooldown (the HUD toasts the reason).

## A slot was clicked (0-based).
signal slot_clicked(slot: int)

var _cfg: Dictionary = {}
var _hud_cfg: Dictionary = {}
var _keys: Array = ["1", "2", "3", "4"]
var _match: Match = null
var _own_id: int = 0
var _font: Font = ThemeDB.fallback_font
var _acc: float = 0.0


## [param hud_cfg] = `hud.json`; [param key_labels] = `controls.json` `item_keys` (the key shown on each slot).
func setup(hud_cfg: Dictionary, key_labels: Array) -> void:
	_hud_cfg = hud_cfg
	_cfg = hud_cfg["item_bar"]
	_keys = key_labels
	mouse_filter = Control.MOUSE_FILTER_STOP   # a click on a slot is not a shot
	visible = false


func bind(p_match: Match, own_id: int) -> void:
	_match = p_match
	_own_id = own_id
	var own := p_match.state.tanks[own_id]
	var n := own.econ.slot_item.size() if own.econ != null else 0
	visible = false   # inert: the cluster draws the slots (see the class comment)
	var s := float(_cfg["slot_px"])
	var w := s * n + float(_cfg["gap_px"]) * maxf(n - 1, 0.0)
	set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = float(_cfg["dx_px"])
	offset_right = float(_cfg["dx_px"]) + w
	offset_top = -(float(_cfg["bottom_px"]) + s)
	offset_bottom = -float(_cfg["bottom_px"])
	queue_redraw()


func unbind() -> void:
	_match = null
	visible = false


# --- pure helpers (tests) ------------------------------------------------------------------------------------------

## The rectangle of slot [param index] in the bar's own coordinates (`slot_px` squares, `gap_px` apart).
static func slot_rect(index: int, cfg: Dictionary) -> Rect2:
	var s := float(cfg["slot_px"])
	return Rect2(float(index) * (s + float(cfg["gap_px"])), 0.0, s, s)


## The slot under [param pos] (the bar's coordinates) of [param count] slots, -1 over a gap or outside.
static func slot_at(pos: Vector2, count: int, cfg: Dictionary) -> int:
	for i in count:
		if slot_rect(i, cfg).has_point(pos):
			return i
	return -1


## The fraction of a cooldown that is still to run (1 just after the use, 0 when ready); 0 for a zero total.
static func cooldown_left_frac(left_s: float, total_s: float) -> float:
	return clampf(left_s / total_s, 0.0, 1.0) if total_s > 0.0 else 0.0


func _gui_input(event: InputEvent) -> void:
	if _match == null:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var n := _match.state.tanks[_own_id].econ.slot_item.size()
		var i := slot_at((event as InputEventMouseButton).position, n, _cfg)
		if i >= 0:
			slot_clicked.emit(i)
			accept_event()


func _process(delta: float) -> void:
	_acc += delta
	if visible and _acc >= 0.1:   # 10 Hz, not every frame (replaced by [TankCluster] in step 2b)
		_acc = 0.0
		queue_redraw()


func _col(key: String, alpha_mult: float = 1.0) -> Color:
	var c := ViewUtil.color(_cfg[key])
	c.a *= alpha_mult
	return c


func _text(pos: Vector2, text: String, size_px: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT,
		width: float = -1.0) -> void:
	HudText.draw(self, _font, _hud_cfg, pos, text, size_px, color, align, width)


func _draw() -> void:
	if _match == null:
		return
	var state := _match.state
	var own := state.tanks[_own_id]
	if own.econ == null:
		return
	for entry in Shop.inventory(state, own):
		_draw_slot(state, own, entry)


func _draw_slot(state: MatchState, own: TankState, entry: Dictionary) -> void:
	var i := int(entry["slot"])
	var r := slot_rect(i, _cfg)
	var empty := str(entry["item"]) == ""
	var a := float(_cfg["empty_alpha"]) if empty else 1.0
	draw_rect(r, _col("bg"))
	var border := _col("border", a)
	var centre := r.get_center()
	var hz := float(state.economy.tick_hz)
	if not empty:
		var it := state.economy.item(str(entry["item"]))
		var left := float(entry["cooldown_left_s"])
		var total := float(it.cooldown_ticks) / hz if it != null else 0.0
		if bool(entry["active"]):
			border = _col("active_color")
		elif not bool(entry["passive"]) and left <= 0.0:
			border = _col("ready_color")
		draw_rect(r, border, false, float(_cfg["border_px"]))
		_text(Vector2(r.position.x + 3.0, r.position.y + r.size.y * 0.55), str(entry["name"]), int(_cfg["name_size"]),
			_col("text_color"), HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 6.0)
		if int(entry["count"]) > 1:
			_text(Vector2(r.end.x - 24.0, r.end.y - 5.0), "x%d" % int(entry["count"]), int(_cfg["count_size"]), _col("text_color"),
				HORIZONTAL_ALIGNMENT_RIGHT, 20.0)
		if bool(entry["passive"]):
			_text(Vector2(r.position.x + 3.0, r.end.y - 5.0), str(_cfg["on_text"] if bool(entry["active"]) else _cfg["passive_text"]),
				int(_cfg["tag_size"]), _col("active_color") if bool(entry["active"]) else _col("key_color"),
				HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 6.0)
		elif own.econ.repair_active() and own.econ.repair_item == str(entry["item"]):
			var span := float(maxi(own.econ.repair_end_tick - own.econ.repair_start_tick, 1))
			var frac := clampf(float(own.econ.repair_end_tick - state.tick) / span, 0.0, 1.0)
			draw_arc(centre, r.size.x * 0.5 - float(_cfg["ring_px"]) * 0.5, -PI * 0.5, -PI * 0.5 + TAU * frac,
				int(_cfg["ring_segments"]), _col("active_color"), float(_cfg["ring_px"]), true)
		elif left > 0.0:
			var f := cooldown_left_frac(left, total)
			draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * f)), _col("cooldown_shade"))
			_text(Vector2(r.position.x, centre.y - 4.0), "%d" % int(ceil(left)), int(_cfg["time_size"]), _col("cooldown_color"),
				HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	else:
		draw_rect(r, border, false, float(_cfg["border_px"]))
	_text(Vector2(r.position.x + 4.0, r.position.y + float(_cfg["key_size"])), str(_keys[i]) if i < _keys.size() else "",
		int(_cfg["key_size"]), _col("key_color", a))

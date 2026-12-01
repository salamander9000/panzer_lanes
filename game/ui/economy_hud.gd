class_name EconomyHud
extends Control
## The gold side of the match HUD (`hud.json` `economy`): the gold counter top left with the bounty on your tank and the tank line
## (name, tier, role), "+N" popups for gold (wave gold floats up from where the unit died, bounty / assist / depot gold is a short line
## under the counter), the "B: Shop" hint while your living tank is inside the shop radius, the "Tier N unlocked" banner, and the toasts of
## the sim's refusals (`shop_refused`, `item_refused`, `item_ended`). Reads the sim state and events only ([Economy], [Shop]); the numbers
## and texts are `hud.json` data, the popup merging and tier detection are [ShopModel]'s pure helpers. A click-through full-rect control.

## A short message for the player (the duel passes it to [method Hud.show_toast]).
signal toast_requested(text: String)

var _db: DataDB = null
var _hud_cfg: Dictionary = {}
var _cfg: Dictionary = {}
var _shop_key: String = "B"
var _match: Match = null
var _own_id: int = 0
var _cam: CameraRig = null
var _font: Font = ThemeDB.fallback_font
var _world: Array[Dictionary] = []   # popups at world positions (wave gold)
var _lines: Array[Dictionary] = []   # popups under the counter (bounty, assist, depot)
var _tiers: Array[bool] = []         # which tiers were unlocked at the last step
var _notice: String = ""
var _notice_left: float = 0.0


## [param hud_cfg] = `hud.json`; [param shop_key] = `controls.json` `shop_key` (shown in the hint).
func setup(db: DataDB, hud_cfg: Dictionary, shop_key: String) -> void:
	_db = db
	_hud_cfg = hud_cfg
	_cfg = hud_cfg["economy"]
	_shop_key = shop_key
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false


## Binds to a new match; shown only when the own tank has an economy (match mode).
func bind(p_match: Match, own_id: int, cam: CameraRig) -> void:
	_match = p_match
	_own_id = own_id
	_cam = cam
	_world.clear()
	_lines.clear()
	_notice = ""
	_notice_left = 0.0
	_tiers = _tier_flags()
	visible = p_match.state.tanks[own_id].econ != null
	queue_redraw()


func unbind() -> void:
	_match = null
	visible = false


## The unlocked flag of every tier now (`Economy.tier_unlocked`); empty without an economy.
func _tier_flags() -> Array[bool]:
	var out: Array[bool] = []
	var r := _match.state.economy
	if r == null:
		return out
	for tier in r.tier_unlock_ticks.size():
		out.append(Economy.tier_unlocked(_match.state, tier))
	return out


## Popups, toasts and the tier notice from this step's events.
func on_step(events: Array[SimEvent]) -> void:
	if _match == null or not visible:
		return
	var texts: Dictionary = _cfg["texts"]
	var popup: Dictionary = _cfg["popup"]
	for e in events:
		if int(e.data.get("tank", -2)) != _own_id and e.type != &"gold":
			continue
		match e.type:
			&"gold":
				if int(e.data["tank"]) == _own_id:
					var at := Vector2(float(e.data["pos"][0]), float(e.data["pos"][1])) if e.data.has("pos") else Vector2.ZERO
					var reason := str(e.data["reason"])
					ShopModel.add_popup(_world if ShopModel.is_world(reason, popup) else _lines, reason, int(e.data["amount"]), at,
						e.tick, popup)
			&"shop_refused":
				_toast(str((texts["shop_refused"] as Dictionary).get(str(e.data["reason"]), "")))
			&"item_refused":
				_toast(str((texts["item_refused"] as Dictionary).get(str(e.data["reason"]), "")))
			&"item_ended":
				_toast(str((texts["item_ended"] as Dictionary).get(str(e.data["reason"]), "")))
	var now := _tier_flags()
	for tier in ShopModel.newly_unlocked(_tiers, now):
		_notice = str((_cfg["tier_notice"] as Dictionary)["text"]) % tier
		_notice_left = float((_cfg["tier_notice"] as Dictionary)["duration_s"])
	_tiers = now


func _toast(text: String) -> void:
	if text != "":
		toast_requested.emit(text)


func _process(delta: float) -> void:
	if not visible:
		return
	var popup: Dictionary = _cfg["popup"]
	ShopModel.age_popups(_world, delta, popup)
	ShopModel.age_popups(_lines, delta, popup)
	_notice_left = maxf(_notice_left - delta, 0.0)
	queue_redraw()


func _text(pos: Vector2, text: String, font_size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT,
		width: float = -1.0) -> void:
	HudText.draw(self, _font, _hud_cfg, pos, text, font_size, color, align, width)


func _draw() -> void:
	if _match == null:
		return
	var state := _match.state
	var own := state.tanks[_own_id]
	if own.econ == null:
		return
	var g: Dictionary = _cfg["gold"]
	var x := float(g["left_px"])
	var y := float(g["top_px"]) + float(g["font_size"])
	_text(Vector2(x, y), str(g["text"]) % own.econ.gold, int(g["font_size"]), ViewUtil.color(g["color"]))
	y += float(g["bounty_size"]) + float(g["line_gap_px"])
	_text(Vector2(x, y), str(g["bounty_text"]) % Economy.bounty_of(state, own), int(g["bounty_size"]), ViewUtil.color(g["bounty_color"]))
	y += float(g["tank_size"]) + float(g["line_gap_px"])
	_text(Vector2(x, y), tank_line(_db, own, str(g["tank_text"])), int(g["tank_size"]), ViewUtil.color(g["tank_color"]))
	_draw_popups()
	if own.alive and Shop.in_range(state, own):
		var h: Dictionary = _cfg["shop_hint"]
		HudText.centered(self, _font, _hud_cfg, size.x * 0.5, size.y * float(h["y_frac"]), str(h["text"]) % _shop_key,
			int(h["font_size"]), ViewUtil.color(h["color"]))
	if _notice_left > 0.0:
		var n: Dictionary = _cfg["tier_notice"]
		var col := ViewUtil.color(n["color"])
		col.a *= clampf(_notice_left, 0.0, 1.0)
		HudText.centered(self, _font, _hud_cfg, size.x * 0.5, size.y * float(n["y_frac"]), _notice, int(n["font_size"]), col)


## "Pz III  T1  medium": the name of the family, its tier and the role of the active configuration (from the composed def).
static func tank_line(db: DataDB, t: TankState, format: String) -> String:
	var name := str(db.tank(t.tank_id).get("name", t.tank_id)) if db != null and db.has_tank(t.tank_id) else t.tank_id
	return format % [name, t.def.tier, t.def.role]


func _draw_popups() -> void:
	var c: Dictionary = _cfg["popup"]
	for p in _world:
		var k := float(p["age"]) / float(c["world_s"])
		var s := _cam.screen_of(ViewUtil.v3(p["pos"], float(c["world_above_m"])))
		if s == Vector2.INF:
			continue
		var col := ViewUtil.color(c["colors"].get(str(p["reason"]), c["world_color"]))
		col.a = clampf(2.0 * (1.0 - k), 0.0, 1.0)
		var text := ShopModel.popup_text(p, c)
		var tw := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, int(c["world_size"])).x
		_text(s + Vector2(-tw * 0.5, -float(c["world_rise_px"]) * k), text, int(c["world_size"]), col)
	var g: Dictionary = _cfg["gold"]
	var y := float(c["lines_top_px"]) + float(c["line_size"])
	var shown := 0
	for i in range(_lines.size() - 1, -1, -1):   # newest first
		if shown >= int(c["line_max"]):
			break
		var p := _lines[i]
		var k := float(p["age"]) / float(c["line_s"])
		var col := ViewUtil.color(c["colors"].get(str(p["reason"]), c["world_color"]))
		col.a = clampf(2.0 * (1.0 - k), 0.0, 1.0)
		_text(Vector2(float(g["left_px"]), y - float(c["line_rise_px"]) * k), ShopModel.popup_text(p, c), int(c["line_size"]), col)
		y += float(c["line_step_px"])
		shown += 1

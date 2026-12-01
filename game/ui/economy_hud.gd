class_name EconomyHud
extends HudPart
## The gold side of the match HUD: ONE small panel at the top left of the HUD frame (gold counter with a coin, the newest gain as a short
## line to its right, the bounty on your tank, the tank line: name, tier, role), "+N" popups for wave gold floating up from where the
## unit died, the "B: Shop" hint while your living tank is inside the shop radius, and the toasts of the sim's refusals (`shop_refused`,
## `item_refused`, `item_ended`) and of a tier unlocking ([signal toast_requested]; step 2b sends them to the [MessageSlot]). Reads the sim
## state and events only ([Economy], [Shop]); the texts and popup rules are `hud.json` `economy`, sizes and place `hud_layout.json`
## `economy`. Redraws when gold, bounty or the shown gain changed, and every frame only while a world popup floats.

## A short message for the player (the duel passes it to [method Hud.show_toast]).
signal toast_requested(text: String)

var _db: DataDB = null
var _hud_cfg: Dictionary = {}
var _cfg: Dictionary = {}
var _lcfg: Dictionary = {}
var _shop_key: String = "B"
var _match: Match = null
var _own_id: int = 0
var _cam: CameraRig = null
var _world: Array[Dictionary] = []   # popups at world positions (wave gold)
var _lines: Array[Dictionary] = []   # popups next to the counter (bounty, assist, depot)
var _tiers: Array[bool] = []         # which tiers were unlocked at the last step
var _panel: Rect2 = Rect2()
var _gold: int = 0
var _bounty_text: String = ""
var _tank_text: String = ""
var _gain_text: String = ""
var _gain_alpha: int = 0
var _hint_on: bool = false


## [param hud_cfg] = `hud.json`; [param shop_key] = `controls.json` `shop_key` (shown in the hint).
func setup(db: DataDB, hud_cfg: Dictionary, shop_key: String, layout: Dictionary = {}, p_skin: HudSkin = null) -> void:
	setup_part(layout, p_skin)
	_db = db
	_hud_cfg = hud_cfg
	_cfg = hud_cfg["economy"]
	_lcfg = layout_data["economy"]
	_shop_key = shop_key
	visible = false


## Binds to a new match; shown only when the own tank has an economy (match mode).
func bind(p_match: Match, own_id: int, cam: CameraRig) -> void:
	_match = p_match
	_own_id = own_id
	_cam = cam
	_world.clear()
	_lines.clear()
	_tiers = _tier_flags()
	visible = p_match.state.tanks[own_id].econ != null
	_relayout_all()
	_poll()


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
		_toast(str((_cfg["tier_notice"] as Dictionary)["text"]) % tier)
	_tiers = now


func _toast(text: String) -> void:
	if text != "":
		toast_requested.emit(text)


## The panel rectangle in canvas px.
func panel_rect() -> Rect2:
	return _panel


func _relayout() -> void:
	if _lcfg.is_empty():
		return
	var m := float(layout_data["frame"]["margin_px"])
	_panel = Rect2(frame.position + Vector2(m, m), Vector2(float(_lcfg["panel_w_px"]), float(_lcfg["panel_h_px"])))


func _advance(delta: float) -> void:
	var popup: Dictionary = _cfg["popup"]
	ShopModel.age_popups(_world, delta, popup)
	ShopModel.age_popups(_lines, delta, popup)


func _animating() -> bool:
	return visible and not _world.is_empty()


func _poll() -> void:
	if _match == null:
		return
	var state := _match.state
	var own := state.tanks[_own_id]
	if own.econ == null:
		return
	_gold = own.econ.gold
	_bounty_text = (str(_cfg["gold"]["bounty_text"]) % Economy.bounty_of(state, own)).to_upper()
	_tank_text = tank_line(_db, own, str(_cfg["gold"]["tank_text"]), _cfg["gold"]["strip_prefixes"])
	_hint_on = own.alive and Shop.in_range(state, own)
	var c: Dictionary = _cfg["popup"]
	_gain_text = ""
	_gain_alpha = 0
	if not _lines.is_empty():
		var p := _lines[_lines.size() - 1]
		_gain_text = ShopModel.popup_text(p, c)
		_gain_alpha = roundi(clampf(2.0 * (1.0 - float(p["age"]) / float(c["line_s"])), 0.0, 1.0) * 5.0)


func _signature() -> int:
	return hash([_gold, _bounty_text, _tank_text, _gain_text, _gain_alpha, _hint_on])


func _draw_static(c: CanvasItem) -> void:
	if _panel.size.x > 0.0 and _match != null:
		box(c, "panel", _panel)


func _draw() -> void:
	if _match == null or _panel.size.x <= 0.0:
		return
	var pad := float(_lcfg["pad_px"])
	var gs := int(_lcfg["gold_size"])
	var ls := int(_lcfg["label_size"])
	var x := _panel.position.x + pad
	var y := _panel.position.y + pad + float(gs) * 0.82
	var gold := skin.color("gold")
	var coin := Vector2(x + float(gs) * 0.4, y - float(gs) * 0.34)
	draw_arc(coin, float(gs) * 0.36, 0.0, TAU, 24, gold, 2.5, true)
	draw_arc(coin, float(gs) * 0.18, 0.0, TAU, 16, gold, 2.0, true)
	var nx := x + float(gs) * 0.95
	var num := str(_gold)
	put(self, "numbers", Vector2(nx, y), num, gs, gold)
	if _gain_text != "":
		put(self, "numbers", Vector2(nx + text_w("numbers", num, gs) + 12.0, y - 4.0), _gain_text, int(_lcfg["gain_size"]),
				faded(gold, float(_gain_alpha) / 5.0))
	put(self, "label", Vector2(x, y + float(ls) + 10.0), _bounty_text, ls, skin.color("text_dim"))
	put(self, "numbers", Vector2(x, y + float(ls) * 2.0 + 16.0), _tank_text, int(_lcfg["tank_size"]), faded(skin.color("text"), 0.85),
			HORIZONTAL_ALIGNMENT_LEFT, _panel.size.x - pad * 2.0)
	_draw_world_popups()
	if _hint_on:
		var h: Dictionary = _cfg["shop_hint"]
		var text := (str(h["text"]) % _shop_key).to_upper()
		var fs := int(_lcfg["hint_size"])
		var w := text_w("accent", text, fs) + 32.0
		var r := Rect2(frame.position.x + (frame.size.x - w) * 0.5, frame.end.y - float(_lcfg["hint_from_bottom_px"]), w, float(fs) + 12.0)
		box(self, "slip", r)
		put(self, "accent", Vector2(r.position.x, r.position.y + 6.0 + float(fs) * 0.82), text, fs, skin.color("slip_text"),
				HORIZONTAL_ALIGNMENT_CENTER, w)


## "Pz III  T1  medium": the name of the family, its tier and the role of the active configuration (from the composed def).
static func tank_line(db: DataDB, t: TankState, format: String, strip_prefixes: Array = []) -> String:
	var name := str(db.tank(t.tank_id).get("name", t.tank_id)) if db != null and db.has_tank(t.tank_id) else t.tank_id
	for prefix: String in strip_prefixes:   # "Light Tank M5A1 Stuart" -> "M5A1 Stuart"
		if name.begins_with(prefix):
			name = name.substr(prefix.length())
			break
	return format % [name, t.def.tier, t.def.role]


func _draw_world_popups() -> void:
	var c: Dictionary = _cfg["popup"]
	for p in _world:
		var k := float(p["age"]) / float(c["world_s"])
		var sp := _cam.screen_of(ViewUtil.v3(p["pos"], float(c["world_above_m"])))
		if sp == Vector2.INF:
			continue
		var col := skin.color("gold")
		col.a = clampf(2.0 * (1.0 - k), 0.0, 1.0)
		var text := ShopModel.popup_text(p, c)
		var tw := text_w("numbers", text, int(c["world_size"]))
		put_halo(self, "numbers", sp + Vector2(-tw * 0.5, -float(c["world_rise_px"]) * k), text, int(c["world_size"]), col)

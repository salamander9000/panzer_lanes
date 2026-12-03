class_name EconomyHud
extends HudPart
## The gold side of the match HUD that is not the cluster's (ADR 0048: the gold counter, its gain line and the bounty moved into the
## [TankCluster]; the top-left panel is gone): "+N" popups for wave gold floating up from where the unit died, the "B: Shop" hint while
## your living tank is inside the shop radius, and the toasts of the sim's refusals (`shop_refused`, `item_refused`, `item_ended`) and of
## a tier unlocking ([signal toast_requested]; step 2b sends them to the [MessageSlot]). Reads the sim state and events only ([Economy],
## [Shop]); the texts and popup rules are `hud.json` `economy`, the hint's place `hud_layout.json` `economy`. Redraws when the hint
## shows or hides, and every frame only while a world popup floats.

## A short message for the player (the duel passes it to [method Hud.show_toast]).
signal toast_requested(text: String)

var _cfg: Dictionary = {}
var _lcfg: Dictionary = {}
var _shop_key: String = "B"
var _match: Match = null
var _own_id: int = 0
var _cam: CameraRig = null
var _world: Array[Dictionary] = []   # popups at world positions (wave gold); the other gold lines are the cluster's
var _tiers: Array[bool] = []         # which tiers were unlocked at the last step
var _hint_on: bool = false


## [param hud_cfg] = `hud.json`; [param shop_key] = `controls.json` `shop_key` (shown in the hint).
func setup(_db: DataDB, hud_cfg: Dictionary, shop_key: String, layout: Dictionary = {}, p_skin: HudSkin = null) -> void:
	setup_part(layout, p_skin)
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


## World popups, toasts and the tier notice from this step's events.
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
					if ShopModel.is_world(reason, popup):
						ShopModel.add_popup(_world, reason, int(e.data["amount"]), at, e.tick, popup)
			&"shop_refused":
				_toast(str((texts["shop_refused"] as Dictionary).get(str(e.data["reason"]), "")))
			&"item_refused":
				_toast(str((texts["item_refused"] as Dictionary).get(str(e.data["reason"]), "")))
			&"item_ended":
				_toast(str((texts["item_ended"] as Dictionary).get(str(e.data["reason"]), "")))
	if not _match.state.economy.tier_timers:
		return   # no tier timers (ADR 0050): every tier is open from the start, nothing to announce
	var now := _tier_flags()
	for tier in ShopModel.newly_unlocked(_tiers, now):
		_toast(str((_cfg["tier_notice"] as Dictionary)["text"]) % tier)
	_tiers = now


func _toast(text: String) -> void:
	if text != "":
		toast_requested.emit(text)


func _advance(delta: float) -> void:
	var popup: Dictionary = _cfg["popup"]
	ShopModel.age_popups(_world, delta, popup)


func _animating() -> bool:
	return visible and not _world.is_empty()


func _poll() -> void:
	if _match == null:
		return
	var state := _match.state
	var own := state.tanks[_own_id]
	if own.econ == null:
		return
	_hint_on = own.alive and Shop.in_range(state, own)


func _signature() -> int:
	return hash([_hint_on])


func _draw() -> void:
	if _match == null:
		return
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

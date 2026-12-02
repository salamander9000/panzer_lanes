class_name CrewMenu
extends HudPart
## The crew menu (ADR 0048): the player's crew level-up picks wait until he takes them. **C** opens this small panel just above the
## tank cluster; it shows the open offer (2-3 skills: key number, name, crew member, rank -> next rank, one line from `crew.json`) and
## the picks still waiting. A click on an entry or its number key (`controls.json` `abilities.pick_keys`, handled by the duel while
## [method is_open]) sends [signal pick_requested]; the duel turns it into [method PlayerController.queue_pick] -> `TankCommand.crew_pick`.
## After a pick the menu stays open while another offer follows and closes itself when nothing is pending. C or Esc closes it too.
## The panel owns no rules: the offer and the pending count come from the sim ([AbilityInfo.offer_cards], [AbilityInfo.pending_picks]).
## While open the duel frees the OS cursor and a click on the panel does not fire the gun. Sizes, colours, texts: `hud.json` `crew_menu`.

## An entry was clicked (0-based index into the open offer).
signal pick_requested(index: int)
## The menu closed by itself (nothing left to pick, or the tank's match ended); [method close] does not send it.
signal closed

var _cfg: Dictionary = {}
var _pick_keys: Array = ["1", "2", "3"]
var _close_key: String = "C"
var _match: Match = null
var _own_id: int = 0
var _open: bool = false
var _cards: Array[Dictionary] = []
var _pending: int = 0
var _level: int = 1
var _anchor: Rect2 = Rect2()
var _lay: Dictionary = {}


## [param hud_cfg] = `hud.json` (`crew_menu`); [param pick_keys] = `controls.json` `abilities.pick_keys`; [param close_key] = the key
## that opens / closes the menu (`controls.json` `crew_menu_key`), shown in the hint.
func setup(hud_cfg: Dictionary, pick_keys: Array, close_key: String, layout: Dictionary = {}, p_skin: HudSkin = null) -> void:
	setup_part(layout, p_skin)
	_cfg = hud_cfg["crew_menu"]
	_pick_keys = pick_keys
	_close_key = close_key
	mouse_filter = Control.MOUSE_FILTER_STOP   # only inside the panel ([method _has_point])
	visible = false


func bind(p_match: Match, own_id: int) -> void:
	_match = p_match
	_own_id = own_id
	_open = false
	_cards.clear()
	_pending = 0
	_lay = {}


func unbind() -> void:
	_match = null
	_open = false
	_cards.clear()
	_lay = {}


## True while the menu is shown (the duel frees the mouse and routes the number keys to it).
func is_open() -> bool:
	return _open


## Opens the menu when the own tank has a pick waiting; false (and nothing happens) otherwise.
func open() -> bool:
	if _match == null:
		return false
	_read()
	if _pending <= 0:
		return false
	_open = true
	_refresh_layout()
	invalidate()
	return true


## Closes the menu (no [signal closed]).
func close() -> void:
	if _open:
		_open = false
		invalidate()


## Opens a closed menu (when a pick waits), closes an open one; returns the new [method is_open].
func toggle() -> bool:
	if _open:
		close()
		return false
	return open()


## Picks waiting for the own tank: the open offer plus the queued level-ups (cached at the last poll, see [method sync]).
func pending() -> int:
	return _pending


## Reads the sim now and closes the menu when nothing is left to pick (sends [signal closed]); called at `refresh_hz` and by the duel.
func sync() -> void:
	if _match == null or not _open:
		return
	_read()
	if _pending <= 0:
		_open = false
		invalidate()
		closed.emit()
	else:
		_refresh_layout()


## Keeps the menu above [param rect] (the tank cluster's panel, canvas px).
func place_above(rect: Rect2) -> void:
	if rect != _anchor:
		_anchor = rect
		if _open:
			_refresh_layout()


## The entry under [param point] (control-local), -1 outside the entries.
func entry_at(point: Vector2) -> int:
	if _lay.is_empty():
		return -1
	var rows: Array[Rect2] = _lay["rows"]
	for i in rows.size():
		if rows[i].has_point(point):
			return i
	return -1


## The menu's geometry for [param count] entries above [param anchor] on a screen of [param view]: `{panel: Rect2, rows: Array[Rect2],
## title_y, hint_y}` (pure; `crew_menu` of `hud.json` as [param cfg]). The panel is centred on the anchor, [code]gap_px[/code] above it,
## and kept on the screen.
static func compute_layout(cfg: Dictionary, count: int, anchor: Rect2, view: Vector2) -> Dictionary:
	var w := float(cfg["width_px"])
	var pad := float(cfg["pad_px"])
	var head := float(cfg["header_px"])
	var row_h := float(cfg["row_px"])
	var gap := float(cfg["row_gap_px"])
	var foot := float(cfg["footer_px"])
	var h := pad + head + float(count) * row_h + float(maxi(count - 1, 0)) * gap + foot + pad
	var a := anchor if anchor.size != Vector2.ZERO else Rect2(view.x * 0.5, view.y - 120.0, 0.0, 0.0)
	var x := clampf(a.get_center().x - w * 0.5, 0.0, maxf(view.x - w, 0.0))
	var y := maxf(a.position.y - float(cfg["gap_px"]) - h, 0.0)
	var rows: Array[Rect2] = []
	for i in count:
		rows.append(Rect2(x + pad, y + pad + head + float(i) * (row_h + gap), w - pad * 2.0, row_h))
	return {"panel": Rect2(x, y, w, h), "rows": rows, "title_y": y + pad + head * 0.7, "hint_y": y + h - pad - foot * 0.25}


# --- internals -----------------------------------------------------------------------------------------------------------------

func _read() -> void:
	var own := _match.state.tanks[_own_id]
	_cards = AbilityInfo.offer_cards(_match.state, own)
	_pending = AbilityInfo.pending_picks(own)
	_level = own.crew.level - own.crew.pending_levels   # the level the open offer was earned at


func _refresh_layout() -> void:
	_lay = compute_layout(_cfg, _cards.size(), _anchor, size)


func _has_point(point: Vector2) -> bool:
	return _open and not _lay.is_empty() and (_lay["panel"] as Rect2).has_point(point)


func _gui_input(event: InputEvent) -> void:
	if not _open or not (event is InputEventMouseButton) or not (event as InputEventMouseButton).pressed:
		return
	if (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var i := entry_at((event as InputEventMouseButton).position)
		if i >= 0:
			pick_requested.emit(i)
	accept_event()   # a click on the panel never reaches the game (no shot)


func _poll() -> void:
	sync()


func _animating() -> bool:
	return _open   # the hover highlight follows the mouse


func _signature() -> int:
	return hash([_open, _pending, _level, _cards])


func _draw() -> void:
	if not _open or _match == null or _lay.is_empty() or _cards.is_empty():
		return
	var panel: Rect2 = _lay["panel"]
	box(self, "panel", panel)
	var pad := float(_cfg["pad_px"])
	var texts: Dictionary = _cfg["texts"]
	var title := str(texts["title_format"]) % _level
	var ts := int(_cfg["title_size"])
	put(self, "label", Vector2(panel.position.x + pad, _lay["title_y"]), title.to_upper(), ts, skin.color("text"))
	if _pending > 1:
		put(self, "label", Vector2(panel.end.x - pad - 160.0, _lay["title_y"]), (str(texts["more_format"]) % (_pending - 1)).to_upper(), ts,
				skin.color("warning"), HORIZONTAL_ALIGNMENT_RIGHT, 160.0)
	var mouse := get_local_mouse_position()
	var rows: Array[Rect2] = _lay["rows"]
	var ks := int(_cfg["key_size"])
	var ns := int(_cfg["name_size"])
	var rs := int(_cfg["rank_size"])
	var ls := int(_cfg["line_size"])
	for i in rows.size():
		var r := rows[i]
		var card := _cards[i]
		box(self, "panel" if r.has_point(mouse) else "panel_dark", r)
		var kb := Rect2(r.position.x + pad, r.position.y + (r.size.y - float(ks) * 1.5) * 0.5, float(ks) * 1.5, float(ks) * 1.5)
		box(self, "key_badge", kb)
		put(self, "numbers", Vector2(kb.position.x, kb.position.y + kb.size.y * 0.5 + float(ks) * 0.35), str(_pick_keys[i]) if i < _pick_keys.size() else "",
				ks, skin.color("badge_text"), HORIZONTAL_ALIGNMENT_CENTER, kb.size.x)
		var tx := kb.end.x + pad
		var tw := r.end.x - tx - pad
		var rank := int(card["rank"])
		var name_y := r.position.y + pad * 0.5 + float(ns) + 2.0
		put(self, "body", Vector2(tx, name_y), "%s  (%s)" % [str(card["name"]), str(card["member"]).capitalize()], ns, skin.color("text"),
				HORIZONTAL_ALIGNMENT_LEFT, tw - 150.0)
		put(self, "label", Vector2(r.end.x - pad - 150.0, name_y), str(texts["rank_format"]) % [rank, rank + 1, int(card["max_rank"])], rs,
				skin.color("gold"), HORIZONTAL_ALIGNMENT_RIGHT, 150.0)
		draw_multiline_string(skin.font("body"), Vector2(tx, name_y + float(ls) + 5.0), str(card["line"]), HORIZONTAL_ALIGNMENT_LEFT, tw, ls, 2,
				skin.color("text_dim"))
	put(self, "label", Vector2(panel.position.x + pad, _lay["hint_y"]), str(texts["hint_format"]) % _close_key, int(_cfg["hint_size"]),
			skin.color("text_dim"))

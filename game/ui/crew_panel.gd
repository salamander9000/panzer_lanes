class_name CrewPanel
extends Control
## The level-up pick panel: while the own tank has an open offer ([member CrewState.offers]) it shows 2-3 cards (key, skill name,
## crew member, rank, one line from `data/crew.json`) and a time bar for the timeout (the sim takes the first card then). Keys 1-3
## are handled by the duel, a click on a card emits [signal card_picked]; a click outside the cards passes through to the game
## (the panel only takes the mouse over its cards). The sim does the picking ([TankCommand.crew_pick]). Sizes: `hud.json` `crew_panel`.

## A card was clicked (0-based).
signal card_picked(index: int)

var _cfg: Dictionary = {}
var _hud_cfg: Dictionary = {}
var _match: Match = null
var _own_id: int = 0
var _font: Font = ThemeDB.fallback_font
var _cards: Array[Dictionary] = []
var _acc: float = 0.0
var _was_open: bool = false


func setup(hud_cfg: Dictionary) -> void:
	_hud_cfg = hud_cfg
	_cfg = hud_cfg["crew_panel"]
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false


func bind(match: Match, own_id: int) -> void:
	_match = match
	_own_id = own_id
	_cards.clear()


func unbind() -> void:
	_match = null
	_cards.clear()
	visible = false


## The card rectangles for [param count] cards on a screen of [param view_size] (pure layout from `crew_panel`): centred, the
## top at `y_frac` of the height.
static func card_rects(count: int, view_size: Vector2, cfg: Dictionary) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var w := float(cfg["card_w_px"])
	var h := float(cfg["card_h_px"])
	var gap := float(cfg["gap_px"])
	var total := w * float(count) + gap * float(maxi(count - 1, 0))
	var x := (view_size.x - total) * 0.5
	var y := view_size.y * float(cfg["y_frac"])
	for i in count:
		out.append(Rect2(x + (w + gap) * float(i), y, w, h))
	return out


## True while the panel is open (an offer is open for the living own tank).
func is_open() -> bool:
	return not _cards.is_empty()


## Number of the card at [param point] (control-local), or -1.
func card_at(point: Vector2) -> int:
	var rects := card_rects(_cards.size(), size, _cfg)
	for i in rects.size():
		if rects[i].has_point(point):
			return i
	return -1


func _has_point(point: Vector2) -> bool:
	return card_at(point) >= 0


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var i := card_at((event as InputEventMouseButton).position)
		if i >= 0:
			card_picked.emit(i)
			accept_event()


func _process(delta: float) -> void:
	if _match == null:
		return
	_acc += delta
	if _acc >= 0.1:   # the offer is read at 10 Hz, not every frame
		_acc = 0.0
		var own := _match.state.tanks[_own_id]
		_cards = AbilityInfo.offer_cards(_match.state, own) if own.alive else ([] as Array[Dictionary])
	if not _cards.is_empty() or _was_open:   # redraw while open (the timer bar runs), and once more when it closed
		_was_open = not _cards.is_empty()
		queue_redraw()


func _draw() -> void:
	if _match == null or _cards.is_empty():
		return
	var own := _match.state.tanks[_own_id]
	var rects := card_rects(_cards.size(), size, _cfg)
	var pad := float(_cfg["pad_px"])
	var mouse := get_local_mouse_position()
	var title := str(_cfg["title_format"]) % own.crew.level
	HudText.centered(self, _font, _hud_cfg, size.x * 0.5, rects[0].position.y - 16.0, title, int(_cfg["title_font_size"]),
			ViewUtil.color(_cfg["title_color"]))
	for i in rects.size():
		var rc := rects[i]
		var card := _cards[i]
		draw_style_box(HudSkin.shared().panel("panel" if rc.has_point(mouse) else "panel_dark"), rc)
		var kfs := int(_cfg["key_font_size"])
		HudText.draw(self, _font, _hud_cfg, rc.position + Vector2(pad, pad + float(kfs)), str(i + 1), kfs, ViewUtil.color(_cfg["border"]))
		var nfs := int(_cfg["name_font_size"])
		var nx := rc.position.x + pad + float(kfs) + 8.0
		HudText.draw(self, _font, _hud_cfg, Vector2(nx, rc.position.y + pad + float(nfs)), str(card["name"]), nfs, Color.WHITE)
		var mfs := int(_cfg["member_font_size"])
		var rank_text := str(_cfg["rank_format"]) % [int(card["rank"]) + 1, int(card["max_rank"])]
		HudText.draw(self, _font, _hud_cfg, Vector2(nx, rc.position.y + pad + float(nfs) + float(mfs) + 6.0),
				"%s  -  %s" % [str(card["member"]).capitalize(), rank_text], mfs, ViewUtil.color(_cfg["member_color"]))
		var lfs := int(_cfg["line_font_size"])
		draw_multiline_string(_font, rc.position + Vector2(pad, pad + float(nfs) + float(mfs) + float(lfs) + 22.0), str(card["line"]),
				HORIZONTAL_ALIGNMENT_LEFT, rc.size.x - pad * 2.0, lfs, 3, ViewUtil.color(_cfg["line_color"]))
	# the time bar and the hint under the cards
	var last := rects[rects.size() - 1]
	var total_w := last.end.x - rects[0].position.x
	var by := rects[0].end.y + 10.0
	var th := float(_cfg["timer_height_px"])
	draw_rect(Rect2(rects[0].position.x, by, total_w, th), ViewUtil.color(_cfg["timer_bg"]))
	draw_rect(Rect2(rects[0].position.x, by, total_w * AbilityInfo.offer_left_frac(_match.state, own), th), ViewUtil.color(_cfg["timer_fill"]))
	var hfs := int(_cfg["line_font_size"])
	HudText.centered(self, _font, _hud_cfg, size.x * 0.5, by + th + float(hfs) + 6.0, str(_cfg["hint"]), hfs, Color.WHITE)

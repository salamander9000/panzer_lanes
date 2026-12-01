class_name EventFeed
extends HudPart
## The one event feed of the HUD (bottom right, above the minimap): the last 4 kills, depot changes and own kills with their
## gold, small, each line on its own plate, names in team colours (the caller passes the colours: the skin's `own` / `ally` /
## `enemy`). The model is [EventFeedModel]; layout: `hud_layout.json` `feed`. The hit log is NOT here (it is on Alt, [AltPanel]).

var _m: EventFeedModel = null
var _cfg: Dictionary = {}
var _bottom_y: float = -1.0
var _widths: Array[float] = []


func setup(layout: Dictionary = {}, p_skin: HudSkin = null) -> void:
	setup_part(layout, p_skin)
	_cfg = layout_data["feed"]
	_m = EventFeedModel.from_config(_cfg)


## The model: [method EventFeedModel.add], [method EventFeedModel.add_kill], [method EventFeedModel.append_to_victim].
func model() -> EventFeedModel:
	return _m


## The y (canvas px) the newest line's plate ends at; default: above the largest minimap on the cluster baseline. The duel passes
## the minimap's top ([method Minimap.canvas_rect]) minus a gap.
func set_bottom_y(y: float) -> void:
	_bottom_y = y
	invalidate()


## Bottom of the feed in canvas px.
func bottom_y() -> float:
	if _bottom_y >= 0.0:
		return _bottom_y
	var cl: Dictionary = layout_data["cluster"]
	return frame.end.y - float(cl["baseline_px"]) - float(_cfg["default_minimap_h_px"]) - float(_cfg["gap_px"])


func clear() -> void:
	_m.clear()


## The x (canvas px) the widest line's plate starts at as of the last poll; the frame's right margin edge while the feed is empty. The
## [AltPanel] keeps left of it, so a long kill line is never hidden behind it.
func left_x() -> float:
	var right := frame.end.x - float(layout_data["frame"]["margin_px"])
	var w := 0.0
	for x in _widths:
		w = maxf(w, x)
	return right - (w + float(_cfg["pad_x_px"]) * 2.0 if w > 0.0 else 0.0)


func _advance(delta: float) -> void:
	_m.advance(delta)


func _signature() -> int:
	var parts: Array = [_m.count()]
	for i in _m.count():
		parts.append(_m.text_of(i))
		parts.append(roundi(_m.alpha_of(i) * 5.0))
	return hash(parts)


func _poll() -> void:
	_widths.resize(_m.count())
	var size_px := int(_cfg["size"])
	for i in _m.count():
		var w := 0.0
		for seg: Dictionary in _m.segments_of(i):
			w += text_w("body", str(seg["text"]), size_px)
		_widths[i] = w


func _draw() -> void:
	var n := _m.count()
	if n == 0 or _widths.size() != n:
		return
	var size_px := int(_cfg["size"])
	var line_h := float(_cfg["line_px"])
	var pad := float(_cfg["pad_x_px"])
	var right := frame.end.x - float(layout_data["frame"]["margin_px"])
	var y := bottom_y() - line_h
	for k in range(n - 1, -1, -1):   # newest at the bottom
		var a := _m.alpha_of(k)
		var w := _widths[k] + pad * 2.0
		var r := Rect2(right - w, y, w, line_h - 2.0)
		box_a(self, "feed", r, a, k)
		var x := r.position.x + pad
		for seg: Dictionary in _m.segments_of(k):
			var col := faded(seg["color"] as Color, a)
			var t := str(seg["text"])
			put(self, "body", Vector2(x, r.position.y + (r.size.y + float(size_px) * 0.7) * 0.5), t, size_px, col)
			x += text_w("body", t, size_px)
		y -= line_h

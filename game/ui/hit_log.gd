class_name HitLog
extends Control
## The hit log: the last few hits dealt and taken as text lines at the right side of the HUD, below the kill feed ("You -> Pz IV G
## hull front PARTIAL 62 % · 54", "M4 -> You turret side PEN 120"), newest at the bottom, old lines fading out. A child of [Hud]
## (it fills the HUD and ignores the mouse); the HUD feeds it lines ([method add]) from the `shell_hit` events. Style, count and
## the on / off switch: `hud.json` `hit_log`. Only draws what it was given; which hits may be shown is the HUD's / [SightView]'s call.

var _cfg: Dictionary = {}
var _hud_cfg: Dictionary = {}
var _lines: Array = []   # of {text, color, ttl}
var _font: Font = ThemeDB.fallback_font
var _acc: float = 0.0
var _sig: int = 0


## [param hud_cfg] = the whole `hud.json` (the text outline is shared), `hit_log` is read from it.
func setup(hud_cfg: Dictionary) -> void:
	_hud_cfg = hud_cfg
	_cfg = hud_cfg["hit_log"]
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## Forgets every line (a new match).
func clear() -> void:
	_lines.clear()


## Adds a line (dropped when the log is switched off in the data); the oldest goes when there are more than `max_lines`.
func add(text: String, color: Color) -> void:
	if not bool(_cfg["enabled"]):
		return
	_lines.append({"text": text, "color": color, "ttl": float(_cfg["duration_s"])})
	while _lines.size() > int(_cfg["max_lines"]):
		_lines.pop_front()


## The lines now `[{text, color, alpha}]`, oldest first; alpha 1 until the last `fade_s`, then falling to 0.
func lines() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var fade := maxf(float(_cfg["fade_s"]), 0.001)
	for l in _lines:
		out.append({"text": l["text"], "color": l["color"], "alpha": clampf(float(l["ttl"]) / fade, 0.0, 1.0)})
	return out


## Ages the lines by [param delta] seconds and drops the expired ones (in place; no allocation).
func advance(delta: float) -> void:
	var i := 0
	while i < _lines.size():
		_lines[i]["ttl"] = float(_lines[i]["ttl"]) - delta
		if float(_lines[i]["ttl"]) <= 0.0:
			_lines.remove_at(i)
		else:
			i += 1


## The number of lines now (a test hook).
func count() -> int:
	return _lines.size()


## A hash of what is shown: the lines and their alpha in steps of a fifth. The control redraws only when it changes.
func signature() -> int:
	var parts: Array = [_lines.size()]
	var fade := maxf(float(_cfg["fade_s"]), 0.001)
	for l in _lines:
		parts.append(l["text"])
		parts.append(roundi(clampf(float(l["ttl"]) / fade, 0.0, 1.0) * 5.0))
	return hash(parts)


func _process(delta: float) -> void:
	advance(delta)
	_acc += delta
	if _acc >= 0.1:   # read at 10 Hz; a fade step or a new line changes the signature
		_acc = 0.0
		var s := signature()
		if s != _sig:
			_sig = s
			queue_redraw()


func _draw() -> void:
	var y := float(_cfg["top_px"]) + float(_cfg["font_size"])
	for l in lines():
		var col: Color = l["color"]
		col.a *= float(l["alpha"])
		HudText.draw(self, _font, _hud_cfg, Vector2(0.0, y), String(l["text"]), int(_cfg["font_size"]), col,
			HORIZONTAL_ALIGNMENT_RIGHT, size.x - float(_cfg["right_px"]))
		y += float(_cfg["line_px"])

class_name MessageSlot
extends HudPart
## The one message slot under the top strip: every toast, refusal, banner and notice of the HUD goes through [method push] and is
## shown one after another on a slip (telegram slip / grey plate / plank plate by theme), never replacing each other
## ([MessageQueue]). Kinds: `info` (plain), `warning` (an amber bar on the slip's left), `banner` (a gold bar, longer).
## Layout: `hud_layout.json` `message`. Redraws only when the shown message changes.

var _q: MessageQueue = null
var _cfg: Dictionary = {}
var _text: String = ""
var _kind: String = ""
var _w: float = 0.0
var _status: String = ""


func setup(layout: Dictionary = {}, p_skin: HudSkin = null) -> void:
	setup_part(layout, p_skin)
	_cfg = layout_data["message"]
	_q = MessageQueue.from_config(_cfg)


## Queues [param text] (shown in capitals) of [param kind] (`info`, `warning`, `banner`).
func push(text: String, kind: String = "info") -> void:
	_q.push(text.to_upper(), kind)


## A standing status line (the respawn countdown): shown, in the warning style, whenever no queued message is; [param text] "" clears it. It updates
## in place (it never queues), so a countdown does not stack messages.
func set_status(text: String) -> void:
	_status = text.to_upper()


## Drops everything (a new match).
func clear() -> void:
	_q.clear()
	_status = ""
	_text = ""


## The queue (tests).
func queue() -> MessageQueue:
	return _q


func _advance(delta: float) -> void:
	_q.advance(delta)


func _poll() -> void:
	var cur := _q.current()
	if cur.is_empty():
		if _status != "":
			if _status != _text:
				_text = _status
				_w = text_w("accent", _text, int(_cfg["size"]))
			_kind = "warning"
			modulate.a = 1.0
			return
		_text = ""
		modulate.a = 0.0
		return
	if str(cur["text"]) != _text:
		_text = str(cur["text"])
		_w = text_w("accent", _text, int(_cfg["size"]))
	_kind = str(cur["kind"])
	modulate.a = _q.alpha()


func _signature() -> int:
	return hash([_text, _kind])


func _draw() -> void:
	if _text == "":
		return
	var h := float(_cfg["size"]) + float(_cfg["pad_y_px"]) * 2.0
	var w := maxf(_w + float(_cfg["pad_x_px"]) * 2.0, float(_cfg["min_w_px"]))
	var r := Rect2(frame.position.x + (frame.size.x - w) * 0.5, frame.position.y + float(_cfg["top_px"]), w, h)
	box(self, "slip", r)
	if _kind == "warning" or _kind == "banner":
		draw_rect(Rect2(r.position.x + 5.0, r.position.y + 6.0, 4.0, r.size.y - 12.0), skin.color("warning" if _kind == "warning" else "gold"))
	put(self, "accent", Vector2(r.position.x, r.position.y + float(_cfg["pad_y_px"]) + float(_cfg["size"]) * 0.82), _text,
			int(_cfg["size"]), skin.color("slip_text"), HORIZONTAL_ALIGNMENT_CENTER, w)

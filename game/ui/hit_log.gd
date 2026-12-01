class_name HitLog
extends Node
## The model of the hit log: the last few hits dealt and taken as text lines ("You -> Pz IV G hull front PARTIAL 62 % · 54", "M4 -> You
## turret side PEN 120"), oldest first, old lines fading out. It draws nothing: the [AltPanel] owns one and shows its lines while Alt is
## held; the HUD feeds it ([method add]) from the `shell_hit` events. Count, times and the on / off switch: `hud.json` `hit_log`.
## Which hits may be shown is the HUD's / [SightView]'s call.

var _cfg: Dictionary = {}
var _hud_cfg: Dictionary = {}
var _lines: Array = []   # of {text, color, ttl}


## [param hud_cfg] = the whole `hud.json`, `hit_log` is read from it.
func setup(hud_cfg: Dictionary) -> void:
	_hud_cfg = hud_cfg
	_cfg = hud_cfg["hit_log"]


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

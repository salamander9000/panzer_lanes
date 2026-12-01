class_name EventFeedModel
extends RefCounted
## The lines of the HUD's one event feed ([EventFeed]): kills, depots, own kills with gold. Each line is a row of coloured
## segments `[{text, color}]`; at most `max_lines` (the oldest goes), each lives `duration_s` and fades over the last `fade_s`.
## A bounty / gold amount is appended to the line of its victim ([method append_to_victim]). Pure: time is passed in.

var max_lines: int = 4
var duration_s: float = 7.0
var fade_s: float = 1.5

var _lines: Array[Dictionary] = []   # {segs: Array, victim: int, ttl: float}


## [param cfg] = `hud_layout.json` `feed`.
static func from_config(cfg: Dictionary) -> EventFeedModel:
	var m := EventFeedModel.new()
	m.max_lines = int(cfg["max_lines"])
	m.duration_s = float(cfg["duration_s"])
	m.fade_s = float(cfg["fade_s"])
	return m


## Adds a line of [param segments] (`[{text, color}]`); [param victim_id] (-1 = none) lets a later gold amount find it.
func add(segments: Array, victim_id: int = -1) -> void:
	_lines.append({"segs": segments, "victim": victim_id, "ttl": duration_s})
	while _lines.size() > max_lines:
		_lines.pop_front()


## A plain one-colour line.
func add_text(text: String, color: Color, victim_id: int = -1) -> void:
	add([{"text": text, "color": color}], victim_id)


## "killer destroyed victim": two names in their team colours around a neutral verb (the colours come from the caller).
func add_kill(killer: String, killer_color: Color, victim: String, victim_color: Color, verb_color: Color, victim_id: int = -1) -> void:
	add([{"text": killer, "color": killer_color}, {"text": " destroyed ", "color": verb_color}, {"text": victim, "color": victim_color}],
			victim_id)


## Appends a segment to the newest line about [param victim_id] (once; the line forgets the victim then); false when there is none.
func append_to_victim(victim_id: int, text: String, color: Color) -> bool:
	for i in range(_lines.size() - 1, -1, -1):
		if int(_lines[i]["victim"]) == victim_id:
			(_lines[i]["segs"] as Array).append({"text": text, "color": color})
			_lines[i]["victim"] = -1
			return true
	return false


## Ages the lines by [param dt] seconds and drops the expired ones.
func advance(dt: float) -> void:
	var i := 0
	while i < _lines.size():
		_lines[i]["ttl"] = float(_lines[i]["ttl"]) - dt
		if float(_lines[i]["ttl"]) <= 0.0:
			_lines.remove_at(i)
		else:
			i += 1


## Number of lines.
func count() -> int:
	return _lines.size()


## Opacity of line [param i] (oldest first): 1 until the last `fade_s`.
func alpha_of(i: int) -> float:
	return clampf(float(_lines[i]["ttl"]) / maxf(fade_s, 0.001), 0.0, 1.0)


## The segments of line [param i].
func segments_of(i: int) -> Array:
	return _lines[i]["segs"]


## The text of line [param i] (segments joined), for tests and the signature.
func text_of(i: int) -> String:
	var s := ""
	for seg: Dictionary in _lines[i]["segs"]:
		s += str(seg["text"])
	return s


func clear() -> void:
	_lines.clear()

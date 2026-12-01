class_name MessageQueue
extends RefCounted
## The queue behind the HUD's one message slot ([MessageSlot]): messages are shown one after another, never replacing each other.
## A message stays for its kind's duration (`hud_layout.json` `message.durations`); while others wait it leaves after `min_s`
## instead. The same text pushed again while it is the last one in the queue only refreshes it (no stack of "Shop: too far"). The
## queue is capped (`max_queue`, the oldest waiting message goes). Pure: time is passed in.

var max_queue: int = 6
var min_s: float = 1.2
var fade_s: float = 0.4
var durations: Dictionary = {"info": 2.5}

var _items: Array[Dictionary] = []   # {text, kind, age, duration}


## [param cfg] = `hud_layout.json` `message`.
static func from_config(cfg: Dictionary) -> MessageQueue:
	var q := MessageQueue.new()
	q.max_queue = int(cfg["max_queue"])
	q.min_s = float(cfg["min_s"])
	q.fade_s = float(cfg["fade_s"])
	q.durations = cfg["durations"]
	return q


## Queues [param text] of [param kind] (`info`, `warning`, `banner`; an unknown kind takes the `info` time). Empty text is ignored.
func push(text: String, kind: String = "info") -> void:
	if text == "":
		return
	if not _items.is_empty():
		var last: Dictionary = _items[_items.size() - 1]
		if last["text"] == text and last["kind"] == kind:
			last["age"] = 0.0
			return
	_items.append({"text": text, "kind": kind, "age": 0.0, "duration": float(durations.get(kind, durations["info"]))})
	while _items.size() > max_queue + 1:   # the shown one plus max_queue waiting
		_items.remove_at(1)


## Moves time on by [param dt] seconds; the shown message ends when its time is up, or after `min_s` while another waits.
func advance(dt: float) -> void:
	if _items.is_empty():
		return
	var cur: Dictionary = _items[0]
	cur["age"] = float(cur["age"]) + dt
	var age := float(cur["age"])
	if age >= float(cur["duration"]) or (_items.size() > 1 and age >= min_s):
		_items.pop_front()


## The shown message `{text, kind, age, duration}`, or an empty dictionary.
func current() -> Dictionary:
	return _items[0] if not _items.is_empty() else {}


## Opacity of the shown message: fades in over `fade_s`, out over its last `fade_s` (or the last of `min_s` while others wait).
func alpha() -> float:
	if _items.is_empty():
		return 0.0
	var cur: Dictionary = _items[0]
	var age := float(cur["age"])
	var end := float(cur["duration"]) if _items.size() == 1 else minf(float(cur["duration"]), min_s)
	var f := maxf(fade_s, 0.001)
	return clampf(minf(age / f, (end - age) / f), 0.0, 1.0)


## Messages in the queue including the shown one.
func count() -> int:
	return _items.size()


func clear() -> void:
	_items.clear()

class_name SceneryAudio
extends RefCounted
## The voice budget of the scenery sounds (crashing trees, collapsing walls and houses, ram thuds): a mass break of 30 trees in a tick must not start 30 sounds.
## Requests ([method queue], from [signal SceneryView.cue] and the `collision` events) wait for their delay (the animation's landing / collapse moment), then
## [method drain] hands out the ones that may play: per window at most `max_per_cue` of one cue and `max_total` of all, the nearest to the listener first, never more than
## `max_voices` alive, and a repeat of the same cue within `dedupe_m` / `dedupe_s` of one just played is dropped. Pure bookkeeping (no nodes, no streams, no clock): the
## caller advances it with the frame time. Numbers: `data/view/audio.json` `scenery`.

var _cfg: Dictionary = {}
var _pending: Array[Dictionary] = []   # {cue, at, delay, gain, pitch}
var _recent: Array[Dictionary] = []    # {cue, at, age} of the plays that set the dedupe window
var _window_left: float = 0.0
var _window_counts: Dictionary = {}    # cue -> plays in this window
var _window_total: int = 0
var voices: int = 0                    # alive now (the caller calls [method voice_started] / [method voice_ended])
## Requests dropped (queue full, over a limit, a duplicate): a test hook.
var dropped: int = 0


## [param cfg] = `audio.json` `scenery`.
func _init(cfg: Dictionary) -> void:
	_cfg = cfg


## Asks for [param cue] at [param at] after [param delay_s] seconds, [param gain_db] / [param pitch] as the caller wants it.
func queue(cue: String, at: Vector2, delay_s: float, gain_db: float = 0.0, pitch: float = 1.0) -> void:
	if _pending.size() >= int(_cfg["max_queue"]):
		dropped += 1
		return
	_pending.append({"cue": cue, "at": at, "delay": minf(maxf(delay_s, 0.0), float(_cfg["max_delay_s"])), "gain": gain_db, "pitch": pitch})


## Pending requests (a test hook).
func pending() -> int:
	return _pending.size()


## Advances by [param dt] seconds and returns the requests that start now (each `{cue, at, gain, pitch}`), nearest to [param listener] first.
func drain(dt: float, listener: Vector2) -> Array[Dictionary]:
	_window_left -= dt
	if _window_left <= 0.0:
		_window_left = float(_cfg["window_s"])
		_window_counts.clear()
		_window_total = 0
	var keep: Array[Dictionary] = []
	for r in _recent:
		r["age"] = float(r["age"]) + dt
		if float(r["age"]) < float(_cfg["dedupe_s"]):
			keep.append(r)
	_recent = keep
	var due: Array[Dictionary] = []
	var wait: Array[Dictionary] = []
	for r in _pending:
		r["delay"] = float(r["delay"]) - dt
		if float(r["delay"]) <= 0.0:
			due.append(r)
		else:
			wait.append(r)
	_pending = wait
	due.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a["at"] as Vector2).distance_squared_to(listener) < (b["at"] as Vector2).distance_squared_to(listener))
	var out: Array[Dictionary] = []
	for r in due:
		var cue := String(r["cue"])
		if _window_total >= int(_cfg["max_total"]) or int(_window_counts.get(cue, 0)) >= int(_cfg["max_per_cue"]) or voices + out.size() >= int(_cfg["max_voices"]):
			dropped += 1
			continue
		var dup := false
		for p in _recent:
			if p["cue"] == cue and (p["at"] as Vector2).distance_to(r["at"]) < float(_cfg["dedupe_m"]):
				dup = true
				break
		if dup:
			dropped += 1
			continue
		_window_total += 1
		_window_counts[cue] = int(_window_counts.get(cue, 0)) + 1
		_recent.append({"cue": cue, "at": r["at"], "age": 0.0})
		out.append(r)
	return out


## A voice of a drained request started playing.
func voice_started() -> void:
	voices += 1


## A voice ended.
func voice_ended() -> void:
	voices = maxi(voices - 1, 0)


## The gain (dB) of a ram thud of [param impact_mps], or NAN when the bump is too soft for one (`thud_min_mps`).
func thud_gain(impact_mps: float) -> float:
	if impact_mps < float(_cfg["thud_min_mps"]):
		return NAN
	return minf((impact_mps - float(_cfg["thud_min_mps"])) * float(_cfg["thud_gain_per_mps"]), float(_cfg["thud_gain_max_db"]))

class_name PerfOverlay
extends Label
## The frame-rate readout (F5 by default, `controls.json` `fps_key`; `data/view/perf.json` `overlay`): fps, the 1 % low of the last few seconds
## and the sim ms of a frame, small, top left. Drawing only: the frame times it keeps are the real time between frames (not Godot's smoothed delta).
## Off by default; the duel feeds it [method note_frame] every frame while it is on.

var _cfg: Dictionary = {}
var _frames_ms: PackedFloat32Array = PackedFloat32Array()   # ring of the last `window_s` seconds of frame times
var _times_s: PackedFloat64Array = PackedFloat64Array()   # when each frame ended, seconds since the overlay was switched on (float64: no precision loss over hours)
var _start_us: int = 0
var _last_us: int = 0
var _since_text_s: float = 0.0
var _sim_ms_sum: float = 0.0
var _sim_n: int = 0


## [param cfg] = `perf.json` `overlay`.
func setup(cfg: Dictionary) -> void:
	_cfg = cfg
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2(float(cfg["x_px"]), float(cfg["y_px"]))
	add_theme_font_size_override(&"font_size", int(cfg["font_size"]))
	add_theme_color_override(&"font_color", ViewUtil.color(cfg["color"]))
	add_theme_color_override(&"font_outline_color", ViewUtil.color(cfg["outline_color"]))
	add_theme_constant_override(&"outline_size", int(cfg["outline_px"]))


## The frame times (ms) kept for the last `window_s` seconds.
func frames_ms() -> PackedFloat32Array:
	return _frames_ms


## Shows or hides it (the history starts fresh when it appears).
func set_on(on: bool) -> void:
	visible = on
	_frames_ms.clear()
	_times_s.clear()
	_last_us = 0
	_start_us = 0
	_since_text_s = 1.0e9
	_sim_ms_sum = 0.0
	_sim_n = 0


## One rendered frame: [param sim_ms] is what its sim ticks took. Nothing happens while the overlay is hidden.
func note_frame(sim_ms: float) -> void:
	note_frame_at(Time.get_ticks_usec(), sim_ms)


## [method note_frame] with the clock reading [param now] (microseconds) given (tests).
func note_frame_at(now: int, sim_ms: float) -> void:
	if not visible:
		return
	if _start_us == 0:
		_start_us = now
	if _last_us > 0:
		var dt := float(now - _last_us) / 1000.0
		if dt <= float(_cfg["max_frame_s"]) * 1000.0:   # a pause or a hitch longer than that is not a frame of the game
			_frames_ms.append(dt)
			var t_s := float(now - _start_us) / 1.0e6
			_times_s.append(t_s)
			_sim_ms_sum += sim_ms
			_sim_n += 1
			var horizon := t_s - float(_cfg["window_s"])
			var drop := 0
			while drop < _times_s.size() and _times_s[drop] < horizon:
				drop += 1
			if drop > 0:
				_frames_ms = _frames_ms.slice(drop)
				_times_s = _times_s.slice(drop)
	_last_us = now
	_since_text_s += float(_frames_ms[_frames_ms.size() - 1]) / 1000.0 if not _frames_ms.is_empty() else 0.0
	if _since_text_s >= 1.0 / float(_cfg["update_hz"]):
		_since_text_s = 0.0
		text = text_for(_frames_ms, _sim_ms_sum / float(maxi(_sim_n, 1)), float(_cfg["low_percent"]))
		_sim_ms_sum = 0.0
		_sim_n = 0


## "60 fps  1% low 52  sim 4.1 ms" for the frame times [param frames_ms] (ms each): the average fps over them, the fps of the slowest
## [param low_percent] % of frames (the mean of that slowest slice) and the mean sim ms [param sim_ms].
static func text_for(frames_ms: PackedFloat32Array, sim_ms: float, low_percent: float = 1.0) -> String:
	if frames_ms.is_empty():
		return "-- fps"
	return "%d fps  %d%% low %d  sim %.1f ms" % [roundi(average_fps(frames_ms)), roundi(low_percent), roundi(low_fps(frames_ms, low_percent)), sim_ms]


## Average frames per second of [param frames_ms] (frames / total time).
static func average_fps(frames_ms: PackedFloat32Array) -> float:
	var total := 0.0
	for f in frames_ms:
		total += f
	return 1000.0 * float(frames_ms.size()) / total if total > 0.0 else 0.0


## The "1 % low": frames per second of the slowest [param percent] % of the frames (at least one frame), i.e. 1000 / the mean of those frame times.
static func low_fps(frames_ms: PackedFloat32Array, percent: float) -> float:
	if frames_ms.is_empty():
		return 0.0
	var sorted := frames_ms.duplicate()
	sorted.sort()
	var n := maxi(int(ceil(float(sorted.size()) * percent / 100.0)), 1)
	var total := 0.0
	for i in n:
		total += sorted[sorted.size() - 1 - i]
	return 1000.0 * float(n) / total if total > 0.0 else 0.0

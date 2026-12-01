extends RefCounted
## The clock side of the perf tools (`tools/perf_match.gd`, `tools/perf_match_game.gd`): the object `Match.profiler`, `MatchBot.profiler`
## and `DuelBot.profiler` call `mark(&"phase")` on. `sim/` itself never reads a clock; this tool class does. `mark(name)` credits the time
## since the previous mark (or since [method reset_clock]) to `name`, so a mark names the phase that has just ended.
##
## Accumulates per name into the current bucket ([method roll] closes it: one bucket per sim minute / per report line) and remembers the
## single longest mark of the current tick ([method tick_begin] / [member worst_name]) to name what made a slow tick slow.

## name -> microseconds, whole run.
var total_us: Dictionary = {}
## name -> number of marks, whole run.
var calls: Dictionary = {}
## Closed buckets: Array of Dictionary name -> microseconds.
var buckets: Array[Dictionary] = []
## Longest single mark since [method tick_begin], its name and length.
var worst_name: StringName = &""
var worst_us: int = 0

var _cur: Dictionary = {}
var _last: int = 0


## Starts the clock at "now" (call right before the code to be timed; the time since the last mark is not credited to anything).
func reset_clock() -> void:
	_last = Time.get_ticks_usec()


## Credits the time since the previous mark to [param phase].
func mark(phase: StringName) -> void:
	var now := Time.get_ticks_usec()
	var dt := now - _last
	_last = now
	if _cur.has(phase):
		_cur[phase] += dt
		total_us[phase] += dt
		calls[phase] += 1
	else:
		_cur[phase] = dt
		if not total_us.has(phase):
			total_us[phase] = 0
			calls[phase] = 0
		total_us[phase] += dt
		calls[phase] += 1
	if dt > worst_us:
		worst_us = dt
		worst_name = phase


## Resets the "longest mark" of the tick.
func tick_begin() -> void:
	worst_us = 0
	worst_name = &""


## Closes the current bucket.
func roll() -> void:
	buckets.append(_cur)
	_cur = {}


## Microseconds of [param phase] in bucket [param i] (0 when absent).
func bucket_us(i: int, phase: StringName) -> int:
	return int(buckets[i].get(phase, 0)) if i >= 0 and i < buckets.size() else 0


## All phase names seen, sorted by total time, longest first.
func names_by_total() -> Array[StringName]:
	var names: Array[StringName] = []
	for k: StringName in total_us:
		names.append(k)
	names.sort_custom(func(a: StringName, b: StringName) -> bool: return int(total_us[a]) > int(total_us[b]))
	return names

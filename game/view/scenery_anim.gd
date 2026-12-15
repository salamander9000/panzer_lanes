class_name SceneryAnim
extends RefCounted
## One animation of the destruction of scenery (design/specs/destructible_scenery.md, round 3): a small timeline of [member duration] seconds with a per-frame
## [member on_update] `(t_s, p)` (p = 0..1 of the duration), timed [method mark]s (a dust puff, a burst of leaves, showing the settled ruin) that fire once as the time
## passes them, and an [member on_done] that frees the stand-in nodes. Pure view bookkeeping: no sim state, no random numbers (what looks random is a hash of the obstacle
## id, chosen by [SceneryView]). The curves are static so tests can check them.

## Obstacle id this animation belongs to.
var id: String = ""
## What it is (`tree`, `shrub`, `fence`, `wall`, `house`, `damage`): a test / debug label.
var kind: StringName = &""
## Seconds the animation takes.
var duration: float = 1.0
## Seconds played so far.
var t: float = 0.0
## `(t_s: float, p: float) -> void`, every step including the last one (p = 1).
var on_update: Callable = Callable()
## `() -> void` once at the end (frees the puppets, shows the settled state).
var on_done: Callable = Callable()
## Marks `[{at: float (s), fn: Callable}]`, sorted by time.
var marks: Array[Dictionary] = []
var _next_mark: int = 0
var done: bool = false


## Adds a mark: [param fn] is called once when the animation time reaches [param at_s].
func mark(at_s: float, fn: Callable) -> SceneryAnim:
	marks.append({"at": at_s, "fn": fn})
	marks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["at"]) < float(b["at"]))
	return self


## Advances by [param dt] seconds; true when the animation has just finished (its `on_done` ran).
func step(dt: float) -> bool:
	if done:
		return false
	t = minf(t + dt, duration)
	if on_update.is_valid():
		on_update.call(t, t / maxf(duration, 1.0e-6))
	while _next_mark < marks.size() and float((marks[_next_mark] as Dictionary)["at"]) <= t:
		var m: Dictionary = marks[_next_mark]
		_next_mark += 1
		(m["fn"] as Callable).call()
	if t >= duration:
		finish()
		return true
	return false


## Runs it to its end state now (the marks that were not reached fire first, so dust and sounds are not lost; `skip_marks` drops them: an offscreen break).
func finish(skip_marks: bool = false) -> void:
	if done:
		return
	if not skip_marks:
		while _next_mark < marks.size():
			var m: Dictionary = marks[_next_mark]
			_next_mark += 1
			(m["fn"] as Callable).call()
	t = duration
	if on_update.is_valid():
		on_update.call(t, 1.0)
	done = true
	if on_done.is_valid():
		on_done.call()


# --- curves ---------------------------------------------------------------------------------------------------------

## How far a felled tree has fallen at [param p] (0..1 of the whole animation): 0 standing, 1 lying. Before [param land] it eases in (`(p / land) ^ ease_pow`: a slow
## start, the crown picking up speed); then it bounces twice, [param bounce] the first rebound's height (as a fraction of the fall), damped to 0 at p = 1.
static func fall_frac(p: float, land: float, ease_pow: float, bounce: float) -> float:
	p = clampf(p, 0.0, 1.0)
	if p <= 0.0:
		return 0.0
	if p < land:
		return pow(p / maxf(land, 1.0e-6), ease_pow)
	var v := (p - land) / maxf(1.0 - land, 1.0e-6)
	return 1.0 - bounce * absf(sin(TAU * v)) * pow(1.0 - v, 1.5)


## A smooth 0..1 step of [param x] between [param a] and [param b].
static func smooth(x: float, a: float, b: float) -> float:
	var u := clampf((x - a) / maxf(b - a, 1.0e-6), 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


## Damped shake of a hit tree / house: `sin(2 pi hz t) * (1 - t/dur)^2`, in -1..1, 0 after [param dur_s].
static func shake(t_s: float, dur_s: float, hz: float) -> float:
	if t_s <= 0.0 or t_s >= dur_s:
		return 0.0
	var u := 1.0 - t_s / dur_s
	return sin(TAU * hz * t_s) * u * u


## The fall duration (s) of a tree of scale [param scale]: [param min_s] for a small one up to [param max_s] for a big one (scale [param s_lo] .. [param s_hi]), times
## [param mult] (a ram falls quicker than a shell-snapped trunk).
static func tree_duration(scale: float, min_s: float, max_s: float, s_lo: float, s_hi: float, mult: float) -> float:
	var u := clampf((scale - s_lo) / maxf(s_hi - s_lo, 1.0e-6), 0.0, 1.0)
	return lerpf(min_s, max_s, u) * mult

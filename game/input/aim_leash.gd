class_name AimLeash
extends RefCounted
## The aim cursor leash (ADR 0048, `data/view/controls.json` `aim_leash`): the aim cursor cannot leave a circle of the current gun's
## max range x `range_factor` around the own tank (world space, on the ground plane), so it never has to be searched for when it is
## needed again. View only; no sim rule.
##
## **Virtual cursor** (`method: "virtual"`, the default): while playing in the follow camera the OS mouse is captured and this object
## keeps the cursor position in viewport px: [method on_motion] adds `InputEventMouseMotion.relative` (1:1 px, viewport units), [method
## leash] pulls it back onto the circle every frame, and the pulled-back value is what is stored, so a reverse movement responds at once
## (no dead travel). The first motion event after [method begin] is dropped (captured mode reports a bogus `relative` equal to the
## position) and so is any single event longer than `max_event_px` (an absolute pointer jump read as a relative move, e.g. a remote
## stream). **Warp** (`method: "warp"`): the OS cursor stays visible; the duel feeds its position in and warps it to [member pos] when
## [method leash] moved it. The maths here is pure (callables stand in for the camera) and is unit-tested.

## The cursor in viewport px (what the aim, the camera look-ahead and the HUD reticle use while [member active]).
var pos: Vector2 = Vector2.ZERO
## True between [method begin] and [method end] (the virtual cursor is in charge of the mouse).
var active: bool = false
## Viewport size in px: [member pos] stays inside it.
var view: Vector2 = Vector2(1920.0, 1080.0)
## An event whose `relative` is longer than this many px is ignored (`aim_leash.max_event_px`).
var max_event_px: float = 400.0
## Metres the clamped point sits inside the circle (`aim_leash.inset_m`), so it never flickers across the edge.
var inset_m: float = 0.3
## Events ignored so far (the first after [method begin] and the over-long ones; a debug counter).
var dropped_events: int = 0

var _drop_first: bool = false


## Takes over the mouse at [param start] (viewport px) in a viewport of [param p_view] px; the next motion event is dropped.
func begin(start: Vector2, p_view: Vector2) -> void:
	view = p_view
	pos = clamp_to_view(start, view)
	active = true
	_drop_first = true


## Gives the mouse back; [member pos] is where the OS cursor should be put.
func end() -> void:
	active = false
	_drop_first = false


## Moves the cursor by [param relative] px (an `InputEventMouseMotion.relative`). False when the event was ignored (inactive, the first
## one after [method begin], or longer than [member max_event_px]).
func on_motion(relative: Vector2) -> bool:
	if not active:
		return false
	if _drop_first:
		_drop_first = false
		dropped_events += 1
		return false
	if relative.length() > max_event_px:
		dropped_events += 1
		return false
	pos = clamp_to_view(pos + relative, view)
	return true


## Pulls [member pos] back inside the leash circle (`centre` and `radius` in metres on the ground) and returns true when it moved.
## [param ground_under] = Callable(Vector2 screen) -> Vector2 ground point (`Vector2.INF` = no hit), [param screen_of] = Callable(Vector2
## ground) -> Vector2 screen position (`Vector2.INF` = none). The cursor ends on the circle, [member inset_m] inside it.
func leash(ground_under: Callable, screen_of: Callable, centre: Vector2, radius: float) -> bool:
	var g: Vector2 = ground_under.call(pos)
	if g.x == INF or g.y == INF or g.distance_to(centre) <= radius:
		return false
	var s: Vector2 = screen_of.call(clamp_to_circle(g, centre, radius - inset_m))
	if s.x == INF or s.y == INF:
		return false
	pos = clamp_to_view(s, view)
	return true


## [param point] itself when it is within [param radius] of [param centre], else the point of the circle in its direction.
static func clamp_to_circle(point: Vector2, centre: Vector2, radius: float) -> Vector2:
	var d := point - centre
	if d.length() <= radius:
		return point
	return centre + d.normalized() * radius


## The leash radius for a gun: its max range x [param factor] (`aim_leash.range_factor`).
static func radius_of(max_range_m: float, factor: float) -> float:
	return max_range_m * factor


## [param p] kept inside the rectangle (0, 0) .. [param p_view].
static func clamp_to_view(p: Vector2, p_view: Vector2) -> Vector2:
	return Vector2(clampf(p.x, 0.0, p_view.x), clampf(p.y, 0.0, p_view.y))


## True when the leash is wanted: [param on] (the setting), the follow camera and a fight in progress (no menu).
static func wanted(on: bool, third_person: bool, playing: bool) -> bool:
	return on and playing and not third_person

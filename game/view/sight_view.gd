class_name SightView
extends RefCounted
## What the player's team sees, as the view needs it (ADR 0016). A thin cache over the sim's [Vision] queries: the duel
## refreshes it once per sim tick and the views (tank meshes, HUD, effects, armour outline) read it. The game never decides
## sight itself; every answer here comes from [Vision].

## The player's team.
var team: int = 0
## Living enemy tank ids the team sees now (sorted, from [method Vision.team_visible_enemies]).
var seen: Array[int] = []

var _before: Array[int] = []
var _rect_on: bool = false
var _rect_focus: Vector2 = Vector2.ZERO
var _rect_size: Vector2 = Vector2.ZERO


func _init(team_id: int = 0) -> void:
	team = team_id


## Re-asks the sim after a tick (or at match start). The previous answer is kept for [method was_seen].
func refresh(state: MatchState) -> void:
	_before = seen
	seen = Vision.team_visible_enemies(state, team)


## Sets the shared world rectangle of this frame (B031, [method CameraMath.world_rect]): [param focus] the camera's
## focus on the ground, [param size] its metres. [param active] false (third-person test camera) = no rectangle, so
## only sight limits what is drawn. The duel calls it every frame after the camera moved.
func set_view_rect(focus: Vector2, size: Vector2, active: bool) -> void:
	_rect_focus = focus
	_rect_size = size
	_rect_on = active


## True when the ground point [param p] is inside the shared world rectangle (always true when there is none).
func in_view(p: Vector2) -> bool:
	return not _rect_on or CameraMath.rect_contains(_rect_focus, _rect_size, p)


## Centre and size of the active shared world rectangle as `[focus, size]`; empty when there is none.
func view_rect() -> Array[Vector2]:
	if not _rect_on:
		return []
	return [_rect_focus, _rect_size]


## True when the tank is drawn: a friendly tank, a wreck (dead tank), or an enemy in sight now **and** inside the shared
## world rectangle. An enemy in sight but outside it is only an edge arrow ([method outside_view]).
func tank_shown(t: TankState) -> bool:
	return t.team == team or not t.alive or (seen.has(t.id) and in_view(t.pos))


## True for a living enemy the team sees that is outside the shared world rectangle: it gets an edge arrow, nothing else.
func outside_view(t: TankState) -> bool:
	return t.alive and t.team != team and seen.has(t.id) and not in_view(t.pos)


## Like [method was_seen] for a tank and the rectangle: true for a friendly tank, or for an enemy that was in sight at the
## start or end of the last tick and is inside the shared world rectangle now (shooters, victims: what its events may draw).
func was_drawn(t: TankState) -> bool:
	return t.team == team or (was_seen(t.id) and in_view(t.pos))


## True when the enemy [param id] was in sight at the start or at the end of the last tick (so a shooter that fired and
## moved out of sight in the same tick, or a victim that died in it, still counts for that tick's events).
func was_seen(id: int) -> bool:
	return seen.has(id) or _before.has(id)


## True when tank [param t] is on the player's team.
func friendly(t: TankState) -> bool:
	return t.team == team


## True when the team sees the ground point [param p] (a shell, an impact): [method Vision.team_sees_point].
func point_seen(state: MatchState, p: Vector2) -> bool:
	return Vision.team_sees_point(state, team, p)


## True when a hit on [param target] by tank [param owner_id] is shown at all: a hit on a friendly tank, a shot by a
## friendly tank (our own fire is always feedback), or an enemy target that was in sight. See [method hit_generic] for the
## blind own-team hits, which are shown with less detail.
func hit_shown(state: MatchState, target: TankState, owner_id: int) -> bool:
	if friendly(target) or was_drawn(target):
		return true
	return owner_id >= 0 and owner_id < state.tanks.size() and friendly(state.tanks[owner_id])


## True for a hit that [method hit_shown] only because the shot was ours: an enemy target the team did not see. It is shown
## as a generic "HIT" marker without result, damage, flash or burst, so a blind shot at the edge of the gun's range does not
## reveal more than "something was hit".
func hit_generic(state: MatchState, target: TankState, owner_id: int) -> bool:
	return not friendly(target) and not was_drawn(target) and hit_shown(state, target, owner_id)

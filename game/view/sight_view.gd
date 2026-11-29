class_name SightView
extends RefCounted
## What the player sees, as the view needs it (ADR 0016). A thin cache over the sim's [Vision] queries: the duel
## refreshes it once per sim tick and the views (tank meshes, HUD, effects, armour outline) read it. The game never decides
## sight itself; every answer here comes from [Vision]. With a viewer tank ([member viewer_id] >= 0) the enemies are the
## **personal** view ([method Vision.visible_enemies_for]: the team's union, masked to the blind range while the viewer is
## blinded); without one the team's union. Points (shells, impacts) are always the team's ([method point_seen]).

## The player's team.
var team: int = 0
## The viewer's tank id (the player's); -1 = no personal view, the whole team's union.
var viewer_id: int = -1
## Living enemy tank ids the player sees now (sorted, from [method Vision.visible_enemies_for], or the team's union without a viewer).
var seen: Array[int] = []

var _before: Array[int] = []


func _init(team_id: int = 0, p_viewer_id: int = -1) -> void:
	team = team_id
	viewer_id = p_viewer_id


## Re-asks the sim after a tick (or at match start). The previous answer is kept for [method was_seen].
func refresh(state: MatchState) -> void:
	_before = seen
	seen = Vision.visible_enemies_for(state, viewer_id) if viewer_id >= 0 else Vision.team_visible_enemies(state, team)


## True when the tank is drawn: a friendly tank, a wreck (dead tank), or an enemy in sight now. Whether it is on the screen
## is the camera's business (an enemy in sight off screen is an edge arrow, B066).
func tank_shown(t: TankState) -> bool:
	return t.team == team or not t.alive or seen.has(t.id)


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
	if friendly(target) or was_seen(target.id):
		return true
	return owner_id >= 0 and owner_id < state.tanks.size() and friendly(state.tanks[owner_id])


## True for a hit that [method hit_shown] only because the shot was ours: an enemy target the team did not see. It is shown
## as a generic "HIT" marker without result, damage, flash or burst, so a blind shot at the edge of the gun's range does not
## reveal more than "something was hit".
func hit_generic(state: MatchState, target: TankState, owner_id: int) -> bool:
	return not friendly(target) and not was_seen(target.id) and hit_shown(state, target, owner_id)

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


func _init(team_id: int = 0) -> void:
	team = team_id


## Re-asks the sim after a tick (or at match start). The previous answer is kept for [method was_seen].
func refresh(state: MatchState) -> void:
	_before = seen
	seen = Vision.team_visible_enemies(state, team)


## True when the tank is drawn: a friendly tank, a wreck (dead tank), or an enemy in sight now.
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


## True when the effects of a hit on [param target] by tank [param owner_id] are shown: a hit on a friendly tank, a shot by
## a friendly tank (our own fire is always feedback), or an enemy target that was in sight.
func hit_shown(state: MatchState, target: TankState, owner_id: int) -> bool:
	if friendly(target) or was_seen(target.id):
		return true
	return owner_id >= 0 and owner_id < state.tanks.size() and friendly(state.tanks[owner_id])

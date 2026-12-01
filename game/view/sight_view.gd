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

## Match mode: ids of the active enemy wave vehicles and structures the team sees now ([method Vision.team_visible_units], sorted);
## empty outside match mode.
var seen_units: Array[int] = []

var _before: Array[int] = []
var _units_before: Array[int] = []
# The same ids as sets: the HUD, minimap and unit views ask "is this one seen" for every unit every frame, an array scan each.
var _seen_set: IdSet = IdSet.new([])
var _before_set: IdSet = IdSet.new([])
var _units_set: IdSet = IdSet.new([])
var _units_before_set: IdSet = IdSet.new([])
var _view_cache: MatchState = null
var _view_key_tick: int = -1
var _view_seen: Array[int] = []


func _init(team_id: int = 0, p_viewer_id: int = -1) -> void:
	team = team_id
	viewer_id = p_viewer_id


## Re-asks the sim after a tick (or at match start). The previous answer is kept for [method was_seen].
func refresh(state: MatchState) -> void:
	_before = seen
	_before_set = _seen_set
	seen = Vision.visible_enemies_for(state, viewer_id) if viewer_id >= 0 else Vision.team_visible_enemies(state, team)
	_seen_set = IdSet.new(seen)
	if state.match_mode:
		_units_before = seen_units
		_units_before_set = _units_set
		seen_units = Vision.team_visible_units(state, team)
		_units_set = IdSet.new(seen_units)
	_view_cache = null


## True when the unit / structure [param u] is drawn: one of the team's own, or an enemy the team sees now. (A unit that died keeps
## the answer it had; the view does not ask again.)
func unit_shown(u: UnitState) -> bool:
	return u.team == team or _units_set.has(seen_units, u.id)


## True when the enemy unit [param id] was in sight at the start or at the end of the last tick (a shooter that fired and died in it).
func unit_was_seen(id: int) -> bool:
	return _units_set.has(seen_units, id) or _units_before_set.has(_units_before, id)


## True when the tank is drawn: a friendly tank, a wreck (dead tank), or an enemy in sight now. Whether it is on the screen
## is the camera's business (an enemy in sight off screen is an edge arrow, B066).
func tank_shown(t: TankState) -> bool:
	return t.team == team or not t.alive or _seen_set.has(seen, t.id)


## True when the enemy [param id] was in sight at the start or at the end of the last tick (so a shooter that fired and
## moved out of sight in the same tick, or a victim that died in it, still counts for that tick's events).
func was_seen(id: int) -> bool:
	return _seen_set.has(seen, id) or _before_set.has(_before, id)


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


## [method ShotPreview.view_state] for the player's team (what the aim line and spread preview see: the team's tanks and units, the enemies in
## [member seen] and the enemy units in [member seen_units]), built from this view's answers: the sim's own version would ask
## [method Vision.team_visible_units] again. Made once per [method refresh] (a refresh in the same tick makes a new one).
func preview_view(state: MatchState) -> MatchState:
	if _view_cache != null and _view_key_tick == state.tick and is_same(_view_seen, seen):
		return _view_cache
	var v := MatchState.new()
	v.tick = state.tick
	v.map = state.map
	v.copy_structure_index(state)   # no wrecks: a shell never reads them (ADR 0043), as ShotPreview.view_state
	for t in state.tanks:
		if t.team == team or _seen_set.has(seen, t.id):
			v.tanks.append(t)
	for u in state.units:   # match mode; the sim's version skips the whole loop for an empty list, same result
		if u.team == team or _units_set.has(seen_units, u.id):
			v.units.append(u)
	_view_cache = v
	_view_key_tick = state.tick
	_view_seen = seen
	return v


## An id array and its lookup table, built together. [method has] answers from the table only while the array it is asked about is that same array
## at the same size (a test that assigns a new array or edits it in place gets the scan).
class IdSet:
	extends RefCounted
	var _src: Array[int]
	var _n: int = 0
	var _table: Dictionary = {}

	func _init(ids: Array[int]) -> void:
		_src = ids
		_n = ids.size()
		for i in ids:
			_table[i] = true

	func has(ids: Array[int], id: int) -> bool:
		return _table.has(id) if is_same(ids, _src) and ids.size() == _n else ids.has(id)

class_name BotViewCache
extends RefCounted
## What a team sees, computed once per tick and team and shared by the bots of one match (a 5v5 match asks "which enemy tanks does my
## team see" ten times a tick, the answer is the same five times). The same values the [Vision] functions give: it only saves the
## repeated work, it knows nothing more (ADR 0016).
##
## One cache per [MatchState] ([method of], kept in `MatchState.bot_scratch`): not state, not hashed. The tank picture is kept for
## `ENEMY_VIEW_TICKS` ticks, the wave-vehicle picture ([method units]) for `UNIT_VIEW_TICKS`: both far below the reaction time of any
## level (5-20 ticks), and the sight computation is the most expensive thing a 5v5 bot match does (1.6 ms for the tanks, 3.6 ms for the
## units late in a match). [method sync] drops the tank picture when a tank moved a long way (a teleport in a test) or died / respawned.

## Ticks a team's picture of the enemy tanks is kept: 2 ticks = 67 ms at 30 Hz.
const ENEMY_VIEW_TICKS: int = 2
## Ticks a team's picture of the enemy wave units and structures is kept: 6 ticks = 0.2 s at 30 Hz.
const UNIT_VIEW_TICKS: int = 6
## A tank that moved farther than this (m) since the picture was made invalidates it (no tank drives 4 m in two ticks).
const JUMP_M: float = 4.0
const KEY: String = "bot_view_cache"

var _tick: int = -1
var _pos: Array[Vector2] = []
var _alive: Array[bool] = []
var _enemies: Dictionary = {}
var _units: Dictionary = {}
var _unit_set: Dictionary = {}
var _units_tick: Dictionary = {}


## The cache of [param state] (made on the first call).
static func of(state: MatchState) -> BotViewCache:
	var c: Variant = state.bot_scratch.get(KEY)
	if c == null:
		c = BotViewCache.new()
		state.bot_scratch[KEY] = c
	return c as BotViewCache


## Drops the tank picture when it is `ENEMY_VIEW_TICKS` old or a tank jumped / died / respawned since. A bot calls it once at the start of
## its tick.
func sync(state: MatchState) -> void:
	var stale := _tick < 0 or state.tick < _tick or state.tick - _tick >= ENEMY_VIEW_TICKS or _pos.size() != state.tanks.size()
	if not stale:
		for t in state.tanks:
			if t.alive != _alive[t.id] or t.pos.distance_to(_pos[t.id]) > JUMP_M:
				stale = true
				break
	if stale:
		_tick = state.tick
		_enemies.clear()
		_pos.clear()
		_alive.clear()
		for t in state.tanks:
			_pos.append(t.pos)
			_alive.append(t.alive)


## The enemy tank ids [param team] sees ([method Vision.team_visible_enemies]); the array is shared: do not change it.
func team_enemies(state: MatchState, team: int) -> Array[int]:
	if not _enemies.has(team):
		_enemies[team] = Vision.team_visible_enemies(state, team)
	return _enemies[team]


## [method Vision.visible_enemies_for] with the team picture from the cache (a blinded viewer keeps only what is within its blind range).
func enemies_for(state: MatchState, viewer_id: int) -> Array[int]:
	if viewer_id < 0 or viewer_id >= state.tanks.size():
		return [] as Array[int]
	var me := state.tanks[viewer_id]
	var union := team_enemies(state, me.team)
	if not me.alive or not Abilities.is_blinded(me) or state.ability_rules == null:
		return union
	var out: Array[int] = []
	var cap := state.ability_rules.blind_sight_m
	for id in union:
		if me.pos.distance_to(state.tanks[id].pos) <= cap:
			out.append(id)
	return out


## The ids of the enemy wave units and structures [param team] sees ([method Vision.team_visible_units]), at most `UNIT_VIEW_TICKS` old;
## shared: do not change it.
func units(state: MatchState, team: int) -> Array[int]:
	if not _units.has(team) or state.tick - int(_units_tick[team]) >= UNIT_VIEW_TICKS or state.tick < int(_units_tick[team]):
		_units[team] = Vision.team_visible_units(state, team)
		var set: Dictionary = {}
		for id: int in _units[team]:
			set[id] = true
		_unit_set[team] = set
		_units_tick[team] = state.tick
	return _units[team]


## [method ShotPreview.view_state] with the unit picture from the cache.
func view_state(state: MatchState, team: int, seen_enemy_ids: Array[int]) -> MatchState:
	var v := MatchState.new()
	v.tick = state.tick
	v.map = state.map
	v.wrecks = state.wrecks
	for t in state.tanks:
		if t.team == team or seen_enemy_ids.has(t.id):
			v.tanks.append(t)
	if not state.units.is_empty():
		units(state, team)
		var seen: Dictionary = _unit_set[team]
		for u in state.units:
			if u.team == team or seen.has(u.id):
				v.units.append(u)
	return v

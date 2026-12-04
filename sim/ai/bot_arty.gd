class_name BotArty
extends RefCounted
## The artillery sense of one [MatchBot] (design/specs/artillery.md "Bots", `data/ai/match.json` brain `arty_*`): it watches the **enemy ground-aimed shells**
## in `state.shells` (a deployed howitzer's shots; bots read no event log) and remembers where each one ended, then answers two questions: did a shell
## land near me ([method scan]), and where may I not stand now ([method avoid]).
##
## Impact = the last position the tracker saw a shell at, once the shell is gone from the state (a tick's flight is 1-3 m: far below the radii).
## Not state, not hashed; deterministic (arrays in shell / id order, Dictionaries only for lookups, no rng). With no ground-aimed enemy shell in the
## state and nothing tracked, [method scan] returns at once.

var _p: MatchProfile = null
var _team: int = 0
## The tracked shells (id, last seen position), in the order they were first seen.
var _ids: Array[int] = []
var _pos: Array[Vector2] = []
## Remembered impacts that landed near the bot, newest first (position, tick the keep-out ends).
var _imp_pos: Array[Vector2] = []
var _imp_until: Array[int] = []
## The newest impact near the bot (valid after [method scan] returned > 0).
var last_impact: Vector2 = Vector2.ZERO
## Impacts near the bot so far (metric).
var impacts_near: int = 0


func _init(p_profile: MatchProfile, p_team: int) -> void:
	_p = p_profile
	_team = p_team


## Forgets the tracked shells and the impacts (the bot died or respawned).
func clear() -> void:
	_ids.clear()
	_pos.clear()
	_imp_pos.clear()
	_imp_until.clear()


## True while an impact is remembered (the keep-out is on).
func keeping_out(tick: int) -> bool:
	for i in _imp_until.size():
		if tick < _imp_until[i]:
			return true
	return false


## Call once per tick before `Match.step` for the live bot at [param me_pos]: updates the tracked shells and records every impact that ended within
## `arty_near_m` of it. Returns how many such impacts this tick (`last_impact` is the newest).
func scan(state: MatchState, me_pos: Vector2, tick: int) -> int:
	if _ids.is_empty() and state.shells.is_empty():
		return 0
	var current: Dictionary = {}   # id -> true (lookups only)
	for s in state.shells:
		if s.gun != null and s.smoke == "" and s.gun.is_ground_aimed() and _team_of(state, s) == 1 - _team:
			current[s.id] = true
	if current.is_empty() and _ids.is_empty():
		return 0
	var known: Dictionary = {}
	var ids: Array[int] = []
	var pos: Array[Vector2] = []
	var near := 0
	for i in _ids.size():
		if current.has(_ids[i]):
			known[_ids[i]] = true
			ids.append(_ids[i])
			pos.append(_pos[i])
		elif _pos[i].distance_to(me_pos) <= _p.arty_near_m:
			_imp_pos.push_front(_pos[i])
			_imp_until.push_front(tick + _p.arty_avoid_ticks)
			last_impact = _pos[i]
			near += 1
	for s in state.shells:   # the positions of the shells still flying, new ones in state order
		if not current.has(s.id):
			continue
		if known.has(s.id):
			pos[ids.find(s.id)] = s.pos
		else:
			ids.append(s.id)
			pos.append(s.pos)
	_ids = ids
	_pos = pos
	if near > 0:
		impacts_near += near
		while _imp_pos.size() > _p.arty_keep_n:
			_imp_pos.pop_back()
			_imp_until.pop_back()
	return near


## [param goal] with the keep-out applied: a goal inside the circle (`arty_avoid_radius_m`) of an impact remembered at [param tick] is moved to the edge
## of the circle (plus [param margin_m], so that a bot arriving at it stands outside) on the side of [param me_pos]. A goal outside every circle is
## returned unchanged. With several circles the edge point of one may land inside another (known limit: the circles are checked once, newest first). The move depends on the bot's position only through its bearing from the impact, so a bot driving to the edge does not flip.
func avoid(me_pos: Vector2, tick: int, goal: Vector2, margin_m: float) -> Vector2:
	var out := goal
	for i in _imp_pos.size():
		if tick >= _imp_until[i]:
			continue
		var c := _imp_pos[i]
		if out.distance_to(c) >= _p.arty_avoid_radius_m:
			continue
		var side := me_pos - c
		if side.length() < 0.1:
			side = goal - c if goal.distance_to(c) >= 0.1 else Vector2.LEFT
		out = c + side.normalized() * (_p.arty_avoid_radius_m + margin_m)
	return out


## Where a bot at [param me_pos] leaves to after a shell ended at [param from]: the point `arty_leave_m` back along its lane toward home (at its lateral
## offset) when that lies outside the circle of the impact, else `arty_leave_m` straight away from the impact.
func leave_goal(me_pos: Vector2, from: Vector2, path: LanePath, lateral: float, sample_m: float) -> Vector2:
	var best_s := 0.0
	var best_d := INF
	var s := 0.0
	while s <= path.length:
		var d := path.pos_at(s).distance_to(me_pos)
		if d < best_d:
			best_d = d
			best_s = s
		s += sample_m
	var back := path.pos_offset(maxf(best_s - _p.arty_leave_m, 0.0), lateral)
	if back.distance_to(from) > _p.arty_avoid_radius_m:
		return back
	var away := me_pos - from
	if away.length() < 0.5:
		away = -path.dir_at(best_s)   # standing on the spot: back along the lane
	return me_pos + away.normalized() * _p.arty_leave_m


## Team of the shooter of [param s] (a tank or a wave unit / bunker), -1 when unknown.
static func _team_of(state: MatchState, s: ShellState) -> int:
	if s.owner_unit >= 0:
		return s.owner_team
	if s.owner >= 0 and s.owner < state.tanks.size():
		return state.tanks[s.owner].team
	return -1

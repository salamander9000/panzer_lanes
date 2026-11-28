class_name BotDriver
extends RefCounted
## Hull control for a bot: goal + detour waypoint -> (throttle, steer) every tick, reversing while keeping the front
## toward a facing heading, probe rays against obstacles and bounds, and a stuck detector that backs off and turns.
## Results are `Vector2(throttle, steer)`.

## Probe rays only steer the hull when it really drives (throttle at least this).
const WHISKER_MIN_THROTTLE: float = 0.3

var stuck_events: int = 0

var _p: BotProfile
var _nav: BotNav
var _def: TankDef
var _rng: RandomNumberGenerator
var _goal: Vector2 = Vector2.ZERO
var _wp: Vector2 = Vector2.ZERO
var _unstick_until: int = -1
var _unstick: Vector2 = Vector2.ZERO
var _win_tick: int = -1
var _win_pos: Vector2 = Vector2.ZERO
var _win_driven: int = 0
var _last_sign: float = 1.0


func _init(p: BotProfile, nav: BotNav, def: TankDef, rng: RandomNumberGenerator) -> void:
	_p = p
	_nav = nav
	_def = def
	_rng = rng


## Sets the final goal and plans the first waypoint from [param me] (call on think ticks).
func set_goal(me: TankState, goal: Vector2) -> void:
	_goal = _nav.clamp_to_bounds(goal)
	_wp = _nav.detour(me.pos, _goal)


## Drives toward the goal. [param keep_front]: when the goal lies in the rear arc, reverse and steer toward
## [param face_heading] instead of turning round. Arriving (within `arrive_m`) holds facing [param face_heading].
func go(me: TankState, keep_front: bool, face_heading: float) -> Vector2:
	var d_goal := me.pos.distance_to(_goal)
	if d_goal <= _p.arrive_m:
		return hold(me, face_heading)
	if _wp != _goal and me.pos.distance_to(_wp) <= _p.waypoint_reach_m:
		_wp = _nav.detour(me.pos, _goal)
	var to := _wp - me.pos
	var bearing := SimMath.heading_of(to)
	var err := SimMath.angle_diff(me.heading, bearing)
	var reversing := keep_front and absf(err) > _p.reverse_arc_rad
	var thr := 0.0
	var turn_to := bearing
	var travel := me.heading
	if reversing:
		turn_to = face_heading
		travel = me.heading + PI
		thr = -_align(SimMath.angle_diff(travel, bearing))
	else:
		thr = _align(err)
	var stop_d := me.speed * me.speed / (2.0 * _def.brake_mps2) * 1.3 + _p.arrive_m
	if d_goal <= stop_d:
		thr = 0.0
	var turn := clampf(SimMath.angle_diff(me.heading, turn_to) * _p.steer_gain, -1.0, 1.0)
	if absf(thr) > WHISKER_MIN_THROTTLE:   # turning on the spot does not travel anywhere
		var length := _p.probe_len_m + absf(me.speed) * 0.5
		var fc := _nav.probe(me.pos, SimMath.dir(travel), length)
		var fl := _nav.probe(me.pos, SimMath.dir(travel - _p.probe_angle_rad), length)
		var fr := _nav.probe(me.pos, SimMath.dir(travel + _p.probe_angle_rad), length)
		if minf(fc, minf(fl, fr)) < 1.0:
			var push := fr - fl   # > 0: the right is clearer, turn right
			if fc < 1.0:
				var side := signf(push) if absf(push) > 0.05 else (signf(turn) if turn != 0.0 else 1.0)
				turn = side
				thr *= clampf(fc * 1.5, 0.25, 1.0)
			else:
				turn = clampf(turn + push * 1.5, -1.0, 1.0)
	_last_sign = signf(thr) if thr != 0.0 else _last_sign
	return Vector2(thr, -turn if (thr < 0.0 and _def.reverse_steer_inverted) else turn)


## Stands still and turns the hull to [param face_heading].
func hold(me: TankState, face_heading: float) -> Vector2:
	var turn := clampf(SimMath.angle_diff(me.heading, face_heading) * _p.steer_gain, -1.0, 1.0)
	if me.speed < -0.1 and _def.reverse_steer_inverted:
		turn = -turn
	return Vector2(0.0, turn)


## Stuck detector: pass the command about to be sent; returns it, or the back-off command while unsticking. A tank
## that was driven (|throttle| > 0.5) for 80 % of `stuck_window_ticks` and moved less than `stuck_move_m` backs
## off in the opposite direction with a random turn for `unstick_ticks`.
func watch(me: TankState, tick: int, cmd: Vector2) -> Vector2:
	if tick < _unstick_until:
		return _unstick
	if _win_tick < 0:
		_win_tick = tick
		_win_pos = me.pos
	if absf(cmd.x) > 0.5:
		_win_driven += 1
	if tick - _win_tick >= _p.stuck_window_ticks:
		var moved := me.pos.distance_to(_win_pos)
		if float(_win_driven) >= 0.8 * float(_p.stuck_window_ticks) and moved < _p.stuck_move_m:
			stuck_events += 1
			_unstick_until = tick + _p.unstick_ticks
			_unstick = Vector2(-_last_sign, 1.0 if _rng.randf() < 0.5 else -1.0)
			_win_tick = tick
			_win_pos = me.pos
			_win_driven = 0
			return _unstick
		_win_tick = tick
		_win_pos = me.pos
		_win_driven = 0
	return cmd


## 1 when the goal is within about 36 degrees of the travel direction, falling to 0 at about 78 degrees.
func _align(err: float) -> float:
	return clampf((cos(err) - 0.2) / 0.6, 0.0, 1.0)

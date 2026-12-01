class_name BotDriver
extends RefCounted
## Hull control for a bot: goal + detour waypoint -> (throttle, steer) every tick, reversing while keeping the front
## toward a facing heading, probe rays against obstacles and bounds, and a stuck detector that backs off and turns.
## Results are `Vector2(throttle, steer)`.

## A left/right clearance difference smaller than this counts as "no preference" (numeric safety for `signf`, not
## tuning).
const PUSH_DEADBAND: float = 0.05
## Below this speed (m/s) a reversing hull is treated as standing (numeric safety for the steer inversion in [method hold]).
const STANDING_SPEED_MPS: float = 0.1

var stuck_events: int = 0
## Where the hull was (hull centre) each time the stuck detector fired, in order.
var stuck_positions: Array[Vector2] = []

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


## Uses [param def] from now on (the tank's def was composed again, e.g. after a crew skill pick).
func set_def(def: TankDef) -> void:
	_def = def


## Sets the final goal and plans the first waypoint from [param me] (call on think ticks).
func set_goal(me: TankState, goal: Vector2) -> void:
	_goal = _nav.clamp_to_bounds(goal)
	_wp = _nav.detour(me.pos, _goal)


## The goal set last (after the bounds clamp).
func goal() -> Vector2:
	return _goal


## Drives toward the goal. [param keep_front]: when the goal lies in the rear arc, reverse and steer toward
## [param face_heading] instead of turning round. Arriving (within `arrive_m`, or [param arrive_m] when it is above 0: a spot that
## has to be exact) holds facing [param face_heading].
func go(me: TankState, keep_front: bool, face_heading: float, arrive_m: float = -1.0) -> Vector2:
	var arrive := arrive_m if arrive_m > 0.0 else _p.arrive_m
	var d_goal := me.pos.distance_to(_goal)
	if d_goal <= arrive:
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
	var stop_d := me.speed * me.speed / (2.0 * _def.brake_mps2) * _p.brake_margin_mult + arrive
	if d_goal <= stop_d:
		thr = 0.0
	var turn := clampf(SimMath.angle_diff(me.heading, turn_to) * _p.steer_gain, -1.0, 1.0)
	if absf(thr) > _p.whisker_min_throttle:   # turning on the spot does not travel anywhere
		var reach := _p.probe_len_m + absf(me.speed) * _p.probe_speed_s
		var fc := _nav.probe(me.pos, SimMath.dir(travel), reach)
		var fl := _nav.probe(me.pos, SimMath.dir(travel - _p.probe_angle_rad), reach)
		var fr := _nav.probe(me.pos, SimMath.dir(travel + _p.probe_angle_rad), reach)
		if minf(fc, minf(fl, fr)) < 1.0:
			var push := fr - fl   # > 0: the right is clearer, turn right
			if fc < 1.0:
				var side := signf(push) if absf(push) > PUSH_DEADBAND else (signf(turn) if turn != 0.0 else 1.0)
				turn = side
				thr *= clampf(fc * _p.probe_slow_gain, _p.probe_slow_min, 1.0)
			else:
				turn = clampf(turn + push * _p.probe_push_gain, -1.0, 1.0)
	_last_sign = signf(thr) if thr != 0.0 else _last_sign
	return Vector2(thr, -turn if (thr < 0.0 and _def.reverse_steer_inverted) else turn)


## Stands still and turns the hull to [param face_heading].
func hold(me: TankState, face_heading: float) -> Vector2:
	var turn := clampf(SimMath.angle_diff(me.heading, face_heading) * _p.steer_gain, -1.0, 1.0)
	if me.speed < -STANDING_SPEED_MPS and _def.reverse_steer_inverted:
		turn = -turn
	return Vector2(0.0, turn)


## Stuck detector: pass the command about to be sent; returns it, or the back-off command while unsticking. A tank
## that was driven (|throttle| > `stuck_driven_throttle`) for `stuck_driven_frac` of `stuck_window_ticks` and moved less than `stuck_move_m` backs
## off in the opposite direction with a random turn for `unstick_ticks`.
func watch(me: TankState, tick: int, cmd: Vector2) -> Vector2:
	if tick < _unstick_until:
		return _unstick
	if _win_tick < 0:
		_win_tick = tick
		_win_pos = me.pos
	if absf(cmd.x) > _p.stuck_driven_throttle:
		_win_driven += 1
	if tick - _win_tick >= _p.stuck_window_ticks:
		var moved := me.pos.distance_to(_win_pos)
		if float(_win_driven) >= _p.stuck_driven_frac * float(_p.stuck_window_ticks) and moved < _p.stuck_move_m:
			stuck_events += 1
			stuck_positions.append(me.pos)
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


## Starts the back-off of the stuck detector now (for a hull the detector missed: wedged against a corner while its throttle stays under
## `stuck_driven_throttle`, so it never counts as "driven"): reverse or forward opposite to the last drive, with a random turn, for `unstick_ticks`.
func kick(tick: int) -> void:
	_unstick_until = tick + _p.unstick_ticks
	_unstick = Vector2(-_last_sign, 1.0 if _rng.randf() < 0.5 else -1.0)
	_win_tick = tick
	_win_pos = Vector2.INF
	_win_driven = 0


## 1 when the goal is within `align_full_deg` of the travel direction, falling (linearly in the cosine) to 0 at
## `align_zero_deg`.
func _align(err: float) -> float:
	var c_zero := cos(_p.align_zero_rad)
	return clampf((cos(err) - c_zero) / (cos(_p.align_full_rad) - c_zero), 0.0, 1.0)

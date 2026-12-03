class_name Movement
extends RefCounted
## Hull movement (design/specs/tank_combat.md "Movement"). Stateless rules over a [TankState].

## One tick: throttle sets a target speed (forward `throttle * max_fwd`, reverse `throttle * max_rev`), speed
## approaches it by `accel` when its magnitude grows in the same direction and by `brake` otherwise (slowing,
## coasting, reversing); the hull turns by `steer * rate` (inverted while reversing when the tank's
## `reverse_steer_inverted` is set), then the position advances along the new heading. Running abilities ([AbilityMods],
## `t.mods`: Sprint, Fighting Withdrawal) scale the top speeds and the acceleration towards the target; Deploy (`no_drive`, `turn_mult`) stops
## the hull and scales its steering.
static func step(t: TankState, rules: SimRules) -> void:
	var def := t.def
	var dt := rules.dt
	var mods := t.mods
	var target := 0.0
	var accel := def.accel_mps2
	if t.throttle > 0.0:
		target = t.throttle * def.max_fwd_mps * mods.speed_mult
		accel *= mods.accel_mult
	elif t.throttle < 0.0:
		target = t.throttle * def.max_rev_mps * mods.rev_speed_mult
		accel *= mods.rev_accel_mult
	if mods.no_drive:   # deploying / deployed / packing (artillery mode): throttle ignored, the hull stands still
		t.speed = 0.0
	else:
		t.speed = approach_speed(t.speed, target, accel, def.brake_mps2, dt)
	var rate := def.turn_rad_s if absf(t.speed) < rules.standing_speed_mps else def.turn_moving_rad_s
	var steer := t.steer
	if mods.turn_mult != 1.0:   # a deployed hull pivots slowly, a deploying / packing one not at all
		steer *= mods.turn_mult
	if t.speed < 0.0 and def.reverse_steer_inverted:
		steer = -steer
	t.heading = SimMath.wrap_angle(t.heading + steer * rate * dt)
	t.pos += SimMath.dir(t.heading) * t.speed * dt


## Speed after one tick of approaching [param target] (accel when the magnitude grows in the target's direction,
## brake otherwise).
static func approach_speed(speed: float, target: float, accel: float, brake: float, dt: float) -> float:
	if target == speed:
		return speed
	var growing := (target > 0.0 and speed >= 0.0 and target > speed) or (target < 0.0 and speed <= 0.0 and target < speed)
	return move_toward(speed, target, (accel if growing else brake) * dt)

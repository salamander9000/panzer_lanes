class_name Gun
extends RefCounted
## Reload, dispersion bloom and firing (design/specs/tank_combat.md "Turret and gun"). Stateless rules.

## A gun counts as loaded when `reload_left_s` is at most this (float noise from counting down by dt).
const RELOAD_EPS: float = 1.0e-6


## One tick for a living tank: reload countdown, bloom update, and the shot when [param fire] is set and the gun
## is loaded. [param turret_step] = |turret traverse| of this tick (rad, from [method Turret.step]). A shot makes
## exactly one draw from [param rng]. Returns the new shell (id and event are set by the caller) or null.
static func update(t: TankState, fire: bool, turret_step: float, rules: SimRules, rng: RandomNumberGenerator) -> ShellState:
	var def := t.def
	var gun := def.gun
	var dt := rules.dt
	t.reload_left_s = maxf(0.0, t.reload_left_s - dt)
	# bloom: target from the current movement and turret turning, decays over recovery_s
	var move_frac := minf(absf(t.speed) / def.max_fwd_mps, 1.0)
	var turn_frac := minf(turret_step / (def.traverse_rad_s * dt), 1.0)
	var target := gun.moving_add_rad * move_frac + gun.turret_turn_add_rad * turn_frac
	var decay := INF
	if gun.recovery_s > 0.0:
		decay = (gun.moving_add_rad + gun.turret_turn_add_rad) / gun.recovery_s * dt
	t.bloom_rad = maxf(0.0, maxf(target, t.bloom_rad - decay))
	if not fire or t.reload_left_s > RELOAD_EPS:
		return null
	t.reload_left_s = gun.reload_s
	var muzzle := t.pivot() + SimMath.dir(t.turret_yaw) * def.barrel_length_m
	var deviation := rng.randf_range(-1.0, 1.0) * (gun.base_disp_rad + t.bloom_rad)
	var shell := ShellState.new()
	shell.owner = t.id
	shell.pos = muzzle
	shell.prev_pos = muzzle
	shell.dir = SimMath.dir(t.turret_yaw + deviation)
	shell.speed = gun.shell_speed_mps
	shell.ammo = "ap"   # Phase 1: AP only
	return shell

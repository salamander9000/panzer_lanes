class_name Gun
extends RefCounted
## Reload, dispersion bloom and firing (design/specs/tank_combat.md "Turret and gun"). Stateless rules.

## A gun counts as loaded when `reload_left_s` is at most this (float noise from counting down by dt).
const RELOAD_EPS: float = 1.0e-6


## One tick for a living tank: reload countdown, bloom update, and the shot when [param fire] is set and the gun
## is loaded. [param turret_step] = |turret traverse| of this tick (rad, from [method Turret.step]). A shot makes
## exactly two draws from [param rng], always in this order: the horizontal deviation, then the vertical error
## (same dispersion cone x `shells.vertical_dispersion_mult`, times `shells.hull_down_vertical_mult` when the intended
## target is hull-down, ADR 0018: the draw is the same, only its factor changes). The vertical error gives the shell its hit height
## (ADR 0015, [ShellAim]); [param state] supplies the tanks and map for the intended target. The aim point is the
## tank's commanded `aim_point`; before its first command (`has_aim` false; [method Match.step] ignores non-finite aim
## points, so it is never NaN) it is the tank's own pivot, which finds no target and gives the default aimed height.
## Returns the new shell (id and event are set by the caller) or null.
static func update(t: TankState, fire: bool, turret_step: float, rules: SimRules, rng: RandomNumberGenerator,
		state: MatchState) -> ShellState:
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
	var muzzle := t.muzzle()
	var cone := gun.base_disp_rad + t.bloom_rad
	var deviation := rng.randf_range(-1.0, 1.0) * cone
	var elevation_draw := rng.randf_range(-1.0, 1.0)
	var aim_point := t.aim_point if t.has_aim else t.pivot()
	var aim := ShellAim.aim_at(state, t, muzzle, aim_point, rules)
	# ADR 0018: a hull-down target is a smaller target, the vertical error is wider (same draw, bigger factor)
	var elevation := elevation_draw * cone * ShellAim.vertical_mult(bool(aim["hull_down"]), rules)
	var shell := ShellState.new()
	shell.owner = t.id
	shell.pos = muzzle
	shell.prev_pos = muzzle
	shell.dir = SimMath.dir(t.turret_yaw + deviation)
	shell.speed = gun.shell_speed_mps
	shell.ammo = "ap"   # Phase 1: AP only
	var intended: TankState = aim["target"]
	shell.aim_target = intended.id if intended != null else -1
	shell.aim_height = float(aim["height"])
	shell.aim_hull_down = bool(aim["hull_down"])
	shell.hit_height = ShellAim.hit_height(float(aim["height"]), float(aim["distance"]), elevation)
	return shell

class_name Gun
extends RefCounted
## Reload, dispersion bloom and firing (design/specs/tank_combat.md "Turret and gun"). Stateless rules.

## A gun counts as loaded when `reload_left_s` is at most this (float noise from counting down by dt).
const RELOAD_EPS: float = 1.0e-6


## Half-width (rad) of the yaw dispersion cone of [param t]'s next shot: the gun's `base` plus the bloom that moving and
## turning the turret have built up (it decays over `recovery_s`, see [method update]), times the next shot's multiplier
## from [AbilityMods] (prepared shots, the first shot from ambush). The yaw error of a shot is uniform
## in `+-` this; the one number [method update], the bots and the HUD spread circle read.
static func cone_rad(t: TankState) -> float:
	return (t.def.gun.base_disp_rad + t.bloom_rad) * t.mods.shot_disp_mult


## Half-width (rad) of the elevation error cone: [method cone_rad] x `shells.vertical_dispersion_mult`.
static func vertical_cone_rad(t: TankState, rules: SimRules) -> float:
	return cone_rad(t) * ShellAim.vertical_mult(rules)


## [method cone_rad] in degrees (HUD).
static func dispersion_deg(t: TankState) -> float:
	return rad_to_deg(cone_rad(t))


## [method vertical_cone_rad] in degrees (HUD).
static func vertical_dispersion_deg(t: TankState, rules: SimRules) -> float:
	return rad_to_deg(vertical_cone_rad(t, rules))


## One tick for a living tank: reload countdown, bloom update, and the shot when [param fire] is set and the gun
## is loaded. [param turret_step] = |turret traverse| of this tick (rad, from [method Turret.step]). A shot makes
## exactly two draws from [param rng], always in this order: the horizontal deviation (yaw error), then the elevation
## error (same dispersion cone x `shells.vertical_dispersion_mult`). The shell leaves the muzzle
## elevated to the low-arc solution ([Ballistics.launch]) through the *aimed point*: the distance from the muzzle to the
## intended target's hull centre (to the aim point with no target) at the aimed height of [ShellAim] (ADR 0015: the
## hull's centre of mass), plus the elevation error (an angle, so the vertical
## spread at the target is what the old hit-height error was, `distance x tan(error)`). [param state] supplies the
## tanks and map for the intended target. The aim point is the tank's commanded `aim_point`; before its first command
## (`has_aim` false; [method Match.step] ignores non-finite aim points, so it is never NaN) it is the tank's own pivot,
## which finds no target and gives the default aimed height. The shell fires the gun's `default_ammo`, or the ammo of the
## pending prepared shot (HVAP) and records that preparation in `shell.prep`.
## **Magazine guns** (ADR 0033, `GunDef.mag_rounds` > 0): with `fire` held, a round goes every `mag_interval_s` while the clip
## has rounds (`TankState.mag_left`); the last round starts the magazine reload `reload_s`, after which the clip is full
## again. A part-used clip is kept (there is no manual reload). Each round is a full shot: two rng draws, bloom, its own
## prepared-shot / ambush consumption ([method Abilities.on_shot]).
## Abilities ([member TankState.mods]): Sprint stops the shot (`no_fire`); Stabilizer / Steady Advance / the crew scale the
## movement part of the bloom (the smallest multiplier, [method AbilityMods.moving_mult]); Quick Lay / Stabilizer / Snap Lay
## shorten the recovery time ([method AbilityMods.recovery_total]).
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
	var mods := t.mods
	var target := gun.moving_add_rad * move_frac * mods.moving_mult(t) + gun.turret_turn_add_rad * turn_frac
	var decay := INF
	if gun.recovery_s > 0.0:
		var floor_mult := state.ability_rules.recovery_floor if state != null and state.ability_rules != null else 0.0
		decay = (gun.moving_add_rad + gun.turret_turn_add_rad) / (gun.recovery_s * mods.recovery_total(t, floor_mult)) * dt
	t.bloom_rad = maxf(0.0, maxf(target, t.bloom_rad - decay))
	var ready := t.reload_left_s <= RELOAD_EPS
	if gun.mag_rounds > 0 and ready and t.mag_left <= 0:
		t.mag_left = gun.mag_rounds   # the magazine reload ran out: a full clip
	if not fire or mods.no_fire or not ready:
		return null
	if gun.mag_rounds > 0:
		t.mag_left -= 1
		# a round of the burst: the next one in `mag_interval_s`; the last one starts the magazine reload (`reload_s`)
		t.reload_left_s = gun.mag_interval_s if t.mag_left > 0 else gun.reload_s
	else:
		t.reload_left_s = gun.reload_s
	var muzzle := t.muzzle()
	var cone := cone_rad(t)
	var deviation := rng.randf_range(-1.0, 1.0) * cone
	var elevation_draw := rng.randf_range(-1.0, 1.0)
	var aim_point := t.aim_point if t.has_aim else t.pivot()
	var aim := ShellAim.aim_at(state, t, muzzle, aim_point, rules)
	var elevation := elevation_draw * cone * ShellAim.vertical_mult(rules)   # = elevation_draw x vertical_cone_rad
	var launch := Ballistics.launch(gun, rules, def.muzzle_height_m, float(aim["distance"]), float(aim["height"]), elevation)
	var shell := ShellState.new()
	shell.owner = t.id
	shell.pos = muzzle
	shell.prev_pos = muzzle
	shell.origin = muzzle
	shell.origin_h = def.muzzle_height_m
	shell.height = def.muzzle_height_m
	shell.prev_height = def.muzzle_height_m
	shell.dir = SimMath.dir(t.turret_yaw + deviation)
	shell.speed = launch["hspeed"]
	shell.vz = launch["vz"]
	shell.gravity = launch["g"]
	shell.ammo = mods.prep_ammo if mods.prep_ammo != "" else gun.default_ammo
	shell.prep = mods.prep
	var intended: TankState = aim["target"]
	shell.aim_target = intended.id if intended != null else -1
	shell.aim_height = float(aim["height"])
	shell.launch_elevation_deg = launch["elevation_deg"]
	shell.reachable = launch["reachable"]
	shell.clamped = launch["clamped"]
	var t_aim := float(aim["distance"]) / shell.speed
	shell.hit_height = shell.origin_h + shell.vz * t_aim - 0.5 * shell.gravity * t_aim * t_aim
	return shell

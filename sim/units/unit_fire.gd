class_name UnitFire
extends RefCounted
## Weapons of wave vehicles and structures (step 5b of [method Match.step]). Stateless rules over [UnitState]; the numbers are the
## unit's `weapon` block (a [GunDef] plus mount data).
##
## Each tick an armed active unit counts its reload down and traverses its weapon toward its target (at `traverse_dps`, kept
## within the arc round the hull heading; without a target a limited-arc weapon returns to the hull heading). It fires when it has a
## target, is loaded, has stood still the `deploy_s` (AT half-tracks), points at the target within `aim_tolerance_deg` and the
## target's near side is within `max_range_m`. A shot makes **two draws from the match rng**, like a tank shot (yaw error, then elevation
## error, both within the gun's dispersion cone: `base` plus `moving_add` while the unit moves), and creates a normal [ShellState]
## (`owner` -1, `owner_unit` the unit, `gun` its gun, `ignore_obstacle` the obstacle of a structure) that [method Shells.step_all] flies:
## the elevation comes from [method Ballistics.launch] through the target's aim height (`aim_hull_frac` x its height).
##
## **Magazine guns** (ADR 0063, `GunDef.mag_rounds` > 0, the tank rule of ADR 0033): a burst of `mag_rounds` rounds, `mag_interval_s` apart, then the magazine
## reload (`reload_s`) and a full clip; a burst continues while the unit has a target, a clip left half full waits for the next target. Every round makes its
## own two draws (per-round scatter), so a rocket salvo spreads by its wide `dispersion` cone. A gun without `magazine` fires one round per `reload_s` as before.
## The shell carries the shooter's `structure_damage_mult`. Event
## `unit_shot {unit, shell, pos, dir, ammo, hit_height, aim_height, elevation_deg, reachable, clamped, target_kind, target}`.


static func step(state: MatchState, rules: SimRules, events: Array[SimEvent]) -> void:
	var tol := state.match_rules.aim_tolerance_rad
	for u in state.units:
		if not u.is_active() or u.def.gun == null:
			continue
		var def := u.def
		var gun := def.gun
		u.reload_left_s = maxf(0.0, u.reload_left_s - rules.dt)
		if gun.mag_rounds > 0 and u.mag_left <= 0 and u.reload_left_s <= Gun.RELOAD_EPS:
			u.mag_left = gun.mag_rounds   # the magazine reload ran out: a full clip
		var tgt := WaveBrain.target_of(state, u)
		var limited := def.arc_rad < TAU - 1.0e-6
		var desired := u.gun_yaw
		if not tgt.is_empty():
			desired = SimMath.heading_of((tgt["pos"] as Vector2) - u.pos)
		elif limited:
			desired = u.heading
		var want := desired
		if limited:
			var half := def.arc_rad * 0.5
			want = u.heading + clampf(SimMath.angle_diff(u.heading, desired), -half, half)
		var turn := def.traverse_rad_s * rules.dt
		u.gun_yaw = SimMath.wrap_angle(u.gun_yaw + clampf(SimMath.angle_diff(u.gun_yaw, want), -turn, turn))
		if tgt.is_empty() or u.reload_left_s > Gun.RELOAD_EPS or u.deploy_left_s > 0.0:
			continue
		if absf(SimMath.angle_diff(u.gun_yaw, desired)) > tol:
			continue
		var muzzle := u.muzzle()
		var tpos: Vector2 = tgt["pos"]
		var dist := muzzle.distance_to(tpos)
		if dist - float(tgt["radius"]) > gun.max_range_m:
			continue
		_fire(state, rules, events, u, tgt, muzzle, dist)


static func _fire(state: MatchState, rules: SimRules, events: Array[SimEvent], u: UnitState, tgt: Dictionary, muzzle: Vector2,
		dist: float) -> void:
	var def := u.def
	var gun := def.gun
	if gun.mag_rounds > 0:
		u.mag_left -= 1
		u.reload_left_s = gun.mag_interval_s if u.mag_left > 0 else gun.reload_s   # the last round starts the magazine reload
	else:
		u.reload_left_s = gun.reload_s
	var cone := gun.base_disp_rad + (gun.moving_add_rad if absf(u.speed) > rules.standing_speed_mps else 0.0)
	var deviation := state.rng.randf_range(-1.0, 1.0) * cone
	var elevation := state.rng.randf_range(-1.0, 1.0) * cone * ShellAim.vertical_mult(rules)
	var aim_h := rules.aim_hull_frac * float(tgt["height"])
	var launch := Ballistics.launch(gun, rules, def.muzzle_height_m, dist, aim_h, elevation)
	var shell := ShellState.new()
	shell.id = state.next_shell_id
	state.next_shell_id += 1
	shell.owner = -1
	shell.owner_unit = u.id
	shell.owner_team = u.team
	shell.gun = gun
	shell.ignore_obstacle = u.objective_id
	shell.damage_mult = u.damage_mult
	shell.structure_damage_mult = def.structure_damage_mult
	shell.pen_mult = u.pen_mult
	shell.pos = muzzle
	shell.prev_pos = muzzle
	shell.origin = muzzle
	shell.origin_h = def.muzzle_height_m
	shell.height = def.muzzle_height_m
	shell.prev_height = def.muzzle_height_m
	shell.dir = SimMath.dir(u.gun_yaw + deviation)
	shell.speed = launch["hspeed"]
	shell.vz = launch["vz"]
	shell.gravity = launch["g"]
	shell.ammo = gun.default_ammo
	shell.aim_height = aim_h
	shell.launch_elevation_deg = launch["elevation_deg"]
	shell.reachable = launch["reachable"]
	shell.clamped = launch["clamped"]
	var t_aim := dist / shell.speed
	shell.hit_height = shell.origin_h + shell.vz * t_aim - 0.5 * shell.gravity * t_aim * t_aim
	state.shells.append(shell)
	events.append(SimEvent.new(state.tick, &"unit_shot", {
		"unit": u.id, "shell": shell.id, "pos": SimEvent.vec(shell.pos), "dir": SimEvent.vec(shell.dir),
		"ammo": shell.ammo, "hit_height": shell.hit_height, "aim_height": aim_h,
		"elevation_deg": shell.launch_elevation_deg, "reachable": shell.reachable, "clamped": shell.clamped,
		"target_kind": String(tgt["kind"]), "target": int(tgt["id"]),
	}))

class_name BotUnitGun
extends RefCounted
## Gunnery of a match bot against what is not a tank: enemy wave vehicles and structures (bunkers, pillboxes, the HQ). The duel brain
## shoots tanks; this one picks a unit target from what the team sees ([BotViewCache.units]), aims with the command fields a player uses
## (`aim_point`, `fire`) and fires only when the gun is loaded, the turret is on the aim point and [ShotPreview] (the team's view) says the
## shell path ends on a target and not on a house (a shell passes through allies and wrecks: no friendly fire, ADR 0034 amendment; wrecks block movement only, ADR 0043).
##
## Target order: `unit_priority` of `ai/match.json` (kinds, e.g. AT half-tracks first, bunkers after the vehicles, the HQ last and only while
## [method Depots.hq_damageable]), then the nearest, then the lower id; a unit is a candidate when its near side is within the bot's fire
## range. A player's shot at a unit is aimed at `default_aim_height_m` ([ShellAim.aim_at] snaps to tanks only), the bot does the same: it
## aims at the unit's centre, with the lead of a moving vehicle and a share (`aim_error_scale`) of the level's aim error.

## Why it is not firing: `no_target`, `reload`, `no_fire`, `aim`, `bloom`, `line`, `short`.
var fire_block: StringName = &"no_target"
## The unit it is working on (-1 = none).
var target_id: int = -1
## Shots commanded.
var shots_commanded: int = 0
## The unit target now (null = none); read by the match brain for its movement.
var target: UnitState = null

var _p: BotProfile = null
var _mp: MatchProfile = null
var _rng: RandomNumberGenerator = null
var _aim_err: float = 0.0
var _aim_err_until: int = 0
var _ready_wait: int = 0


func _init(profile: BotProfile, match_profile: MatchProfile, rng: RandomNumberGenerator) -> void:
	_p = profile
	_mp = match_profile
	_rng = rng


## Damage one hit of [param me]'s gun would do to the structure [param u] from [param dist] m (the front plate, a square impact: how the sim
## resolves a structure hit, [method Shells._structure_hit]); the same `Armour.resolve` the shell uses, no spread.
func structure_hit_damage(me: TankState, u: UnitState, dist: float, rules: SimRules) -> float:
	return hit_damage(me, u, rules)


## [method structure_hit_damage] without an instance (the team-level [GateSiege] asks it for every tank of the team).
static func hit_damage(me: TankState, u: UnitState, rules: SimRules) -> float:
	var gun := me.def.gun
	var ammo := gun.default_ammo
	var res := Armour.resolve(gun.pen_of(ammo), u.def.plate_mm("front"), 0.0, 0.0, gun.base_damage(ammo), rules.armour, "front", gun.kind_of(ammo))
	return float(res["damage"])


## [method hurts] without an instance: [param min_frac] = `struct_min_dmg_frac`.
static func hurts_at(me: TankState, u: UnitState, rules: SimRules, min_frac: float) -> bool:
	return hit_damage(me, u, rules) >= min_frac * me.def.gun.base_damage(me.def.gun.default_ammo)


## True when a hit of [param me]'s gun on the structure [param u] does at least `struct_min_dmg_frac` of the gun's base damage: a gun that only
## chips a bunker's plate leaves it alone (and goes for the HQ, which has a thinner one). A structure's `tank_damage_mult` (the front pillbox
## takes half from tank shells, lanes_03 v2) is **not** applied here on purpose: the question is whether the shell gets through the plate, not
## how long the kill takes (the sim scales the damage after `Armour.resolve`).
func hurts(me: TankState, u: UnitState, dist: float, rules: SimRules) -> bool:
	return hurts_at(me, u, rules, _mp.struct_min_dmg_frac)


## Picks the target (call on think ticks): the best candidate of the team's picture within [param fire_range] m, or none. A bunker or
## pillbox the bot's gun cannot hurt ([method hurts]) is no candidate.
##
## [param siege] (a [GateSiege] attack, null = none): when that structure is a candidate (in range, in the team's view) it is the target whatever the
## priority table says, except while an armed enemy wave vehicle is within `gate_threat_m` of the bot (then the nearest such one is: it threatens
## the bot or blocks the way). Without it the siege would be a shooting match with every wave vehicle that passes.
func pick(state: MatchState, me: TankState, cache: BotViewCache, fire_range: float, rules: SimRules, siege: UnitState = null) -> void:
	var best: UnitState = null
	var best_rank := 1000
	var best_d := INF
	var siege_seen := false
	var threat: UnitState = null
	var threat_d := INF
	for u in cache.unit_objects(state, me.team):
		if not u.is_active():
			continue
		if siege != null:
			if u.id == siege.id:
				siege_seen = d_in_range(me, u, fire_range)
			elif not u.is_structure() and u.def.gun != null:
				var dt := me.pos.distance_to(u.pos)
				if dt <= _mp.gate_threat_m and dt < threat_d:
					threat = u
					threat_d = dt
		if u.def.kind == UnitDef.KIND_HQ and not Depots.hq_damageable(state, u.team):
			continue
		var d := me.pos.distance_to(u.pos)
		if d - 0.5 * minf(u.def.length_m, u.def.width_m) > fire_range:
			continue
		if u.def.kind == UnitDef.KIND_BUNKER and not hurts(me, u, d, rules):
			continue
		var rank := _mp.unit_priority.find(String(u.def.kind))
		if rank < 0:
			rank = _mp.unit_priority.size()
		if rank < best_rank or (rank == best_rank and d < best_d):
			best = u
			best_rank = rank
			best_d = d
	if siege != null and siege_seen:
		best = threat if threat != null else siege
	target = best
	target_id = best.id if best != null else -1


## True when the near side of [param u] is within [param fire_range] of [param me].
static func d_in_range(me: TankState, u: UnitState, fire_range: float) -> bool:
	return me.pos.distance_to(u.pos) - 0.5 * minf(u.def.length_m, u.def.width_m) <= fire_range


## Aims and (when it may) fires at the target on the command [param cmd]; returns true when the target decided `aim_point`. Call every
## tick after [method pick]; [param visible] is the enemy tank ids the bot's player sees (for the shot preview).
func command(m: Match, me: TankState, cmd: TankCommand, cache: BotViewCache, visible: Array[int], fire_range: float) -> bool:
	if target != null and (not target.is_active() or not cache.sees_unit(m.state, me.team, target.id)):
		target = null   # no tracking of what the team no longer sees
		target_id = -1
	if target == null:
		fire_block = &"no_target"
		_ready_wait = 0
		return false
	var u := target
	var gun := me.def.gun
	var pivot := me.pivot()
	var muzzle := me.muzzle()
	var tick := m.state.tick
	var aim_world := u.pos
	var dist := pivot.distance_to(aim_world)
	if u.speed > 0.0:   # lead a moving vehicle by the flight time (iterated from the lead point, as the duel does)
		var vel := SimMath.dir(u.heading) * u.speed
		var pred := aim_world
		for _i in 3:
			var d_pred := muzzle.distance_to(pred)
			var hs := Ballistics.hspeed_of(gun, m.rules, me.def.muzzle_height_m, d_pred, m.rules.default_aim_height_m)
			pred = aim_world + vel * (muzzle.distance_to(pred) / hs)
		aim_world = pred
		dist = pivot.distance_to(aim_world)
	if tick >= _aim_err_until:
		_aim_err = _rng.randf_range(-1.0, 1.0) * _p.aim_error_rad * _mp.aim_error_scale
		_aim_err_until = tick + _p.aim_error_hold_ticks
	var aim_vec := (aim_world - pivot).rotated(_aim_err)
	cmd.aim_point = pivot + aim_vec
	cmd.fire = false
	var mid_burst := gun.is_magazine() and me.mag_left > 0
	if me.reload_left_s > 0.0 and not mid_burst:
		fire_block = &"reload"
		_ready_wait = 0
		return true
	if me.mods.no_fire:
		fire_block = &"no_fire"
		_ready_wait = 0
		return true
	var half_w := 0.5 * minf(u.def.length_m, u.def.width_m)
	if dist - half_w > fire_range:
		fire_block = &"short"
		_ready_wait = 0
		return true
	var off := absf(SimMath.angle_diff(me.turret_yaw, SimMath.heading_of(aim_vec)))
	var tol := clampf(atan2(maxf(half_w, 0.5 * u.def.width_m) * _p.fire_tolerance, dist), _p.fire_tol_min_rad, _p.fire_tol_max_rad)
	if off > tol:
		fire_block = &"aim"
		_ready_wait = 0
		return true
	_ready_wait += 1
	if me.bloom_rad > _p.max_bloom_rad and _ready_wait < _p.bloom_patience_ticks:
		fire_block = &"bloom"
		return true
	var view := cache.view_state(m.state, me.team, visible)
	var pv := ShotPreview.preview(view, me, cmd.aim_point, m.rules)
	if not _path_ok(pv, u, m.state, me):
		fire_block = &"line"
		return true
	fire_block = &"ok"
	cmd.fire = true
	if me.reload_left_s - m.rules.dt > Gun.RELOAD_EPS:
		return true   # mid-burst: the trigger stays held, the sim fires when the interval is up
	shots_commanded += 1
	_ready_wait = 0
	_aim_err_until = tick
	return true


## True when the predicted shell path ends on something worth hitting: the target, another enemy wave vehicle, an enemy tank, or the
## target structure's obstacle; never on a house, the rubble of a structure or the ground short of it.
func _path_ok(pv: Dictionary, u: UnitState, state: MatchState, me: TankState) -> bool:
	match String(pv["end_kind"]):
		"unit":
			var hit := state.unit(int(pv["end_id"]))
			return hit != null and hit.team != me.team
		"tank":
			var tank_id := int(pv["end_id"])
			return tank_id >= 0 and tank_id < state.tanks.size() and state.tanks[tank_id].team != me.team
		"obstacle":
			return u.is_structure() and String(pv["end_id"]) == u.objective_id
	return false

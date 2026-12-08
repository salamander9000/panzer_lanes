class_name ShotPreview
extends RefCounted
## What a shot fired now would do, seen by one team (ADR 0020, 0016): the pure helper behind the HUD aim line and the
## bots' blocked-path rule. It takes the same steps as [method Gun.update] (the intended target and aimed height of
## [ShellAim], the low-arc launch of [Ballistics.launch]) and flies the result through the same per-tick sweep as a live
## shell ([Ballistics.fly]), without dispersion, so the path is the shell's path with a zero error.
##
## **Fair view**: the preview only knows what the team sees. [method view_state] builds a [MatchState] of the team's own
## tanks, the enemies the team sees, the map; an enemy the team does not see is absent: it neither
## blocks the path, nor is it the intended target (so the aimed height is the default one), nor does a path end on it.
##
## [codeblock]
## var view := ShotPreview.view_state(m.state, team, Vision.team_visible_enemies(m.state, team))
## var p := ShotPreview.preview(view, tank, aim_point, m.rules)
## if p["path_blocked"]: ...   # a house is in the way before the aim point (friendly tanks, units and structures never are)
## [/codeblock]


## The state a team knows: [param team]'s tanks, the enemies in [param seen_enemy_ids] (ids from [method
## Vision.team_visible_enemies]), the map. The tanks are the live objects (read only); the
## match's own state is not changed.
static func view_state(state: MatchState, team: int, seen_enemy_ids: Array[int]) -> MatchState:
	var v := MatchState.new()
	v.tick = state.tick
	v.map = state.map
	v.copy_structure_index(state)
	for t in state.tanks:
		if t.team == team or seen_enemy_ids.has(t.id):
			v.tanks.append(t)
	if not state.units.is_empty():   # match mode: the team's own units and the enemy units it sees
		var seen := Vision.team_visible_units(state, team)
		for u in state.units:
			if u.team == team or seen.has(u.id):
				v.units.append(u)
	return v


## The path of a shot of [param shooter] (a living tank in [param view]) commanded at [param aim_point], along its
## present turret yaw, from its muzzle. Returns the dictionary of [method Ballistics.fly] (`path`, `landing_point`,
## `time_of_flight_s`, `end_kind`, `end_id`, `peak_height_m`, ...) plus:
## - `elevation_deg`, `clamped`, `reachable`: the launch ([method Ballistics.launch]);
## - `aim_distance_m`, `aim_height_m`, `target`: the aimed point as the sim would take it ([method
##   ShellAim.aim_at]; `target` the intended tank id or -1);
## - `reach_m`: horizontal distance from the muzzle to where the path ends;
## - `aim_index`: index in `path` of the first point at or beyond the aim distance, -1 when the path ended before it;
## - `path_blocked` (not the `blocked` of [method Ballistics.fly], which is any hit): a `high` obstacle or a tank of the shooter's team stops the shell more than
##   `rules.path_margin_m` short of the aim distance (it would never reach the aim point);
## - `lands_short`: the shell comes down (ground, range, bounds) more than the margin short of the aim distance (the aim
##   point is out of reach of the gun's elevation or range);
## - `blocker`: what blocked it (`obstacle`), else `""`.
## [param view] is normally a [method view_state].
static func preview(view: MatchState, shooter: TankState, aim_point: Vector2, rules: SimRules) -> Dictionary:
	var gun := shooter.def.gun
	var muzzle := shooter.muzzle()
	var aim := ShellAim.aim_at(view, shooter, muzzle, aim_point, rules)
	var aim_dist := float(aim["distance"])
	var l := Ballistics.launch(gun, rules, shooter.def.muzzle_height_m, aim_dist, float(aim["height"]))
	var res := Ballistics.fly(gun, rules, muzzle, shooter.def.muzzle_height_m, SimMath.dir(shooter.turret_yaw), l, view,
			shooter.id)
	var end: Vector3 = res["landing_point"]
	var reach := Vector2(end.x - muzzle.x, end.z - muzzle.y).length()
	var kind: String = res["end_kind"]
	var short := reach < aim_dist - rules.path_margin_m
	var blocker := _blocker(view, shooter, res, aim_dist, rules)
	var aim_index := -1
	var path: Array[Vector3] = res["path"]
	for i in path.size():
		if Vector2(path[i].x - muzzle.x, path[i].z - muzzle.y).length() >= aim_dist:
			aim_index = i
			break
	var target: TankState = aim["target"]
	res["elevation_deg"] = l["elevation_deg"]
	res["clamped"] = l["clamped"]
	res["reachable"] = l["reachable"]
	res["aim_distance_m"] = aim_dist
	res["aim_height_m"] = float(aim["height"])
	res["target"] = target.id if target != null else -1
	res["reach_m"] = reach
	res["aim_index"] = aim_index
	res["blocker"] = blocker
	res["path_blocked"] = blocker != ""
	res["lands_short"] = short and (kind == "ground" or kind == "range" or kind == "bounds")
	return res


## One shell of [param shooter] with the yaw error [param yaw_err] and the elevation error [param elev_err] (rad), as [method
## Gun.update] launches it at the aim point of [param pv] (a [method preview] of the same [param view]) and flown through
## [param view]: the same launch as [method preview] plus the errors, along the turret yaw + [param yaw_err]. Returns
## `{path, end, end_kind, blocked}`; `blocked` is the rule of [method preview] (`path_blocked`: a house stops it
## more than `path_margin_m` short of the aim distance). The spread preview flies its dispersion samples with it.
static func ray(view: MatchState, shooter: TankState, pv: Dictionary, rules: SimRules, yaw_err: float,
		elev_err: float) -> Dictionary:
	var gun := shooter.def.gun
	var aim_dist: float = pv["aim_distance_m"]
	var l := Ballistics.launch(gun, rules, shooter.def.muzzle_height_m, aim_dist, float(pv["aim_height_m"]), elev_err)
	var res := Ballistics.fly(gun, rules, shooter.muzzle(), shooter.def.muzzle_height_m,
			SimMath.dir(shooter.turret_yaw + yaw_err), l, view, shooter.id)
	return {"path": res["path"], "end": res["landing_point"], "end_kind": res["end_kind"],
		"blocked": _blocker(view, shooter, res, aim_dist, rules) != ""}


## What a shot of [param shooter] would do to the tank its path ends on, with the **base** penetration and damage (no
## `pen_spread_frac` / `damage_spread_frac`: those are luck), by the steps of [method Shells._apply_hit]: the part, face and impact
## angle of the end of [param pv]'s flight ([method Ballistics.fly] `hit_*`), the pen at the flight distance for the ammo the shot
## would fire (a prepared shot's, else the gun's loaded round `default_ammo`, a round id, as [method Gun.update]; the armour rule gets its kind), the target's plate for that face, and
## [method Armour.resolve]. [param pv] is [method preview] of [param view] (normally a [method view_state]: an enemy the team
## does not see is absent and cannot be hit, ADR 0016). Applied: the target's stat item `damage_taken` ([member TankDef.damage_taken_mult], `damage` is
## rounded after it). Not applied: the ability effects on the hit (Brace's ricochet points are not part of the preview).
## Returns `{hit: false}` when the path ends on no tank of the other team (ground, obstacle, nothing), else `{hit: true,
## target (tank id), part, face, h, distance, ammo, pen, plate_mm, effective_mm, theta, r, result, damage, face_mult}` ([method
## Armour.resolve]'s `result` / `effective_mm` / `theta` / `r` / `damage` / `face_mult`, and `ricochet_chance`: the chance that the shell bounces off a
## front or glancing face instead, [method Armour.hit_ricochet_chance] with the base pen, the gun's `ricochet_optics` and the target's own chance including
## its Brace points; 0 for a geometric `ricochet`, HE and a square side / rear / roof; `damage` is what the shot does if it does not bounce).
static func predict_hit(view: MatchState, shooter: TankState, pv: Dictionary, rules: SimRules) -> Dictionary:
	if pv.get("end_kind", "") != "tank":
		return {"hit": false}
	var target := _tank(view, int(pv["end_id"]))
	if target == null or target.team == shooter.team:
		return {"hit": false}
	var gun := shooter.def.gun
	var mods := shooter.mods
	var ammo := mods.prep_ammo if mods.prep_ammo != "" else gun.default_ammo
	var face: String = pv["hit_face"]
	var distance: float = pv["hit_distance_m"]
	var pen := gun.pen_of(ammo)
	var plate := target.def.plate(face)
	var kind := gun.kind_of(ammo)
	var res := Armour.resolve(pen, plate.x, plate.y, float(pv["hit_h"]), gun.base_damage(ammo), rules.armour, face, kind)
	if target.def.damage_taken_mult != 1.0:   # the target's stat item `damage_taken`
		res["damage"] = roundi(float(res["damage"]) * target.def.damage_taken_mult)
	var own := Armour.own_ricochet(target.def, rules.armour, target.mods.ricochet_add)   # class + items + Brace, as the hit sees it
	var chance := Armour.hit_ricochet_chance(res, pen, face, float(pv["hit_h"]), kind, own, gun.ricochet_optics, rules.armour)
	return {"hit": true, "target": target.id, "part": pv["hit_part"], "face": face, "h": pv["hit_h"], "distance": distance,
		"ammo": ammo, "pen": pen, "plate_mm": plate.x, "effective_mm": res["effective_mm"], "theta": res["theta"],
		"r": res["r"], "result": res["result"], "damage": res["damage"], "face_mult": res["face_mult"], "ricochet_chance": chance}


## What a shot of [param shooter] would do to the wave vehicle its path ends on (`end_kind` `unit`), by the steps of
## [method Shells._apply_unit_hit]: the face and impact angle of [param pv]'s flight ([method Ballistics.fly] `hit_face` / `hit_h`),
## the unit's flat plate ([method UnitDef.plate_mm], no slope), base pen and damage (no spread, no Brace) and [method Armour.resolve].
## [param view] is normally a [method view_state]: an enemy unit the team does not see is absent and cannot be hit (ADR 0016); a
## unit of the shooter's team is passed through, so it gives `{hit: false}`. Read only. Returns `{hit: false}` or `{hit: true,
## kind: "unit", unit (id), target (id), part: "hull", face, h, distance, ammo, pen, plate_mm, effective_mm, theta, r, result, damage,
## face_mult, ricochet_chance}` (the shape of [method predict_hit]; `ricochet_chance` is always 0.0: units have no class).
static func predict_unit_hit(view: MatchState, shooter: TankState, pv: Dictionary, rules: SimRules) -> Dictionary:
	if pv.get("end_kind", "") != "unit":
		return {"hit": false}
	var u := view.unit(int(pv["end_id"]))
	if u == null or u.team == shooter.team or not u.is_active() or u.is_structure():
		return {"hit": false}
	return _unit_result(u, "unit", str(pv["hit_face"]), float(pv["hit_h"]), "hull", float(pv["hit_distance_m"]), shooter, rules)


## What a shot of [param shooter] would do to the enemy structure (bunker, pillbox, HQ) its path ends on (`end_kind` `obstacle`
## whose obstacle is a structure of [param view]), by the steps of [method Shells._structure_hit]: the flat `front` plate with a
## square impact (`h = 0`), base pen and damage, [method Armour.resolve]. `{hit: false}` when the obstacle is no living enemy structure
## the view holds (an unseen one is absent), and for an HQ whose gate is shut: [param state] (the whole match state; null = skip the
## test) is asked [method Depots.hq_damageable]; that answer is `{hit: false, immune: true, unit: id}`. Result shape of [method
## predict_unit_hit] with `kind: "structure"`, `part: "structure"`.
static func predict_structure_hit(view: MatchState, shooter: TankState, pv: Dictionary, rules: SimRules,
		state: MatchState = null) -> Dictionary:
	if pv.get("end_kind", "") != "obstacle":
		return {"hit": false}
	var u := view.structure_of_obstacle(str(pv["end_id"]))
	if u == null or not u.alive or u.team == shooter.team:
		return {"hit": false}
	if state != null and u.def.kind == UnitDef.KIND_HQ and not Depots.hq_damageable(state, u.team):
		return {"hit": false, "immune": true, "unit": u.id}
	var end: Vector3 = pv["landing_point"]
	var distance := Vector2(end.x - shooter.muzzle().x, end.z - shooter.muzzle().y).length()
	return _unit_result(u, "structure", "front", 0.0, "structure", distance, shooter, rules)


## [method predict_hit], [method predict_unit_hit] or [method predict_structure_hit] by what the path of [param pv] ends on; the result
## carries `kind` (`tank` / `unit` / `structure`). `{hit: false}` when it ends on nothing a shot can hurt. [param state] as for
## [method predict_structure_hit].
static func predict_any(view: MatchState, shooter: TankState, pv: Dictionary, rules: SimRules, state: MatchState = null) -> Dictionary:
	match str(pv.get("end_kind", "")):
		"tank":
			var r := predict_hit(view, shooter, pv, rules)
			if bool(r["hit"]):
				r["kind"] = "tank"
			return r
		"unit":
			return predict_unit_hit(view, shooter, pv, rules)
		"obstacle":
			return predict_structure_hit(view, shooter, pv, rules, state)
	return {"hit": false}


static func _unit_result(u: UnitState, kind: String, face: String, h: float, part: String, distance: float, shooter: TankState,
		rules: SimRules) -> Dictionary:
	var gun := shooter.def.gun
	var mods := shooter.mods
	var ammo := mods.prep_ammo if mods.prep_ammo != "" else gun.default_ammo
	var pen := gun.pen_of(ammo)
	var plate := u.def.plate_mm(face)
	var damage := gun.base_damage(ammo)
	if u.is_structure():   # a tank's shell on a structure with `tank_damage_mult` (as Shells._damage_unit)
		damage *= u.def.tank_damage_mult
	var res := Armour.resolve(pen, plate, 0.0, h, damage, rules.armour, face, gun.kind_of(ammo))
	return {"hit": true, "kind": kind, "unit": u.id, "target": u.id, "part": part, "face": face, "h": h, "distance": distance,
		"ammo": ammo, "pen": pen, "plate_mm": plate, "effective_mm": res["effective_mm"], "theta": res["theta"],
		"r": res["r"], "result": res["result"], "damage": res["damage"], "face_mult": res["face_mult"], "ricochet_chance": 0.0}


## The rule of [member preview]'s `blocker` for a flown [param res] ([method Ballistics.fly]): `obstacle` when the flight ended on
## one (a house, the obstacle of an enemy structure or the rubble of any) more than `path_margin_m` short of [param aim_dist],
## else `""`. An ally is no blocker: a shell passes through friendly tanks, vehicles and structures (ADR 0034 amendment).
static func _blocker(_view: MatchState, shooter: TankState, res: Dictionary, aim_dist: float, rules: SimRules) -> String:
	var end: Vector3 = res["landing_point"]
	var muzzle := shooter.muzzle()
	var reach := Vector2(end.x - muzzle.x, end.z - muzzle.y).length()
	if reach >= aim_dist - rules.path_margin_m:
		return ""
	var kind: String = res["end_kind"]
	if kind == "obstacle":
		return kind
	return ""


static func _tank(view: MatchState, tank_id: int) -> TankState:
	for t in view.tanks:
		if t.id == tank_id:
			return t
	return null

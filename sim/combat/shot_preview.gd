class_name ShotPreview
extends RefCounted
## What a shot fired now would do, seen by one team (ADR 0020, 0016): the pure helper behind the HUD aim line and the
## bots' blocked-path rule. It takes the same steps as [method Gun.update] (the intended target and aimed height of
## [ShellAim], the low-arc launch of [Ballistics.launch]) and flies the result through the same per-tick sweep as a live
## shell ([Ballistics.fly]), without dispersion, so the path is the shell's path with a zero error.
##
## **Fair view**: the preview only knows what the team sees. [method view_state] builds a [MatchState] of the team's own
## tanks, the enemies the team sees, the map and the wrecks; an enemy the team does not see is absent: it neither
## blocks the path, nor is it the intended target (so the aimed height is the default one), nor does a path end on it.
##
## [codeblock]
## var view := ShotPreview.view_state(m.state, team, Vision.team_visible_enemies(m.state, team))
## var p := ShotPreview.preview(view, tank, aim_point, m.rules)
## if p["path_blocked"]: ...   # a wall, house, wreck or ally is in the way before the aim point
## [/codeblock]


## The state a team knows: [param team]'s tanks, the enemies in [param seen_enemy_ids] (ids from [method
## Vision.team_visible_enemies]), the map and the wrecks. The tanks and wrecks are the live objects (read only); the
## match's own state is not changed.
static func view_state(state: MatchState, team: int, seen_enemy_ids: Array[int]) -> MatchState:
	var v := MatchState.new()
	v.tick = state.tick
	v.map = state.map
	v.wrecks = state.wrecks
	for t in state.tanks:
		if t.team == team or seen_enemy_ids.has(t.id):
			v.tanks.append(t)
	return v


## The path of a shot of [param shooter] (a living tank in [param view]) commanded at [param aim_point], along its
## present turret yaw, from its muzzle. Returns the dictionary of [method Ballistics.fly] (`path`, `landing_point`,
## `time_of_flight_s`, `end_kind`, `end_id`, `peak_height_m`, ...) plus:
## - `elevation_deg`, `clamped`, `reachable`: the launch ([method Ballistics.launch]);
## - `aim_distance_m`, `aim_height_m`, `hull_down`, `target`: the aimed point as the sim would take it ([method
##   ShellAim.aim_at]; `target` the intended tank id or -1);
## - `reach_m`: horizontal distance from the muzzle to where the path ends;
## - `aim_index`: index in `path` of the first point at or beyond the aim distance, -1 when the path ended before it;
## - `path_blocked` (not the `blocked` of [method Ballistics.fly], which is any hit): a `low` / `high` obstacle, a wreck or a tank of the shooter's team stops the shell more than
##   `rules.path_margin_m` short of the aim distance (it would never reach the aim point);
## - `lands_short`: the shell comes down (ground, range, bounds) more than the margin short of the aim distance (the aim
##   point is out of reach of the gun's elevation or range);
## - `blocker`: what blocked it (`obstacle` / `low_cover` / `ally`), else `""`.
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
	var blocker := ""
	if short:
		if kind == "obstacle" or kind == "low_cover":
			blocker = kind
		elif kind == "tank":
			var hit := _tank(view, int(res["end_id"]))
			if hit != null and hit.team == shooter.team:
				blocker = "ally"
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
	res["hull_down"] = bool(aim["hull_down"])
	res["target"] = target.id if target != null else -1
	res["reach_m"] = reach
	res["aim_index"] = aim_index
	res["blocker"] = blocker
	res["path_blocked"] = blocker != ""
	res["lands_short"] = short and (kind == "ground" or kind == "range" or kind == "bounds")
	return res


static func _tank(view: MatchState, tank_id: int) -> TankState:
	for t in view.tanks:
		if t.id == tank_id:
			return t
	return null

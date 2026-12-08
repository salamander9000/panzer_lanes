class_name MatchWorld
extends RefCounted
## Builds the match-mode world of a [MatchState] once at the start: rules, unit defs, team sides, lane paths, the structure
## units of the map's `bunker` / `hq` objectives and the depots. Pure; nothing random.


## Problems that make match mode impossible on [param map] with [param db] (empty = fine): `rules/match.json` missing, a
## structure objective without a map obstacle of the same id, a team without an HQ / spawn, no lanes, or (with `hq_needs_depot`)
## a team whose HQ could never be damaged because the map gives it no depot.
static func check(db: DataDB, map_id: String, teams_with_seats: Array[int], skirmish: bool = false, seats_per_team: Array[int] = []) -> PackedStringArray:
	var out := PackedStringArray()
	if skirmish:
		return _check_skirmish(db, map_id, seats_per_team)
	if not db.has_rules("match"):
		out.append("match mode needs data/rules/match.json")
		return out
	var m: Dictionary = db.map(map_id)
	var mr_d: Dictionary = db.rules("match")
	var structures: Dictionary = mr_d["structures"]
	var obstacles: Dictionary = {}
	for o: Dictionary in m["obstacles"]:
		obstacles[o["id"]] = true
	var hq_teams: Dictionary = {}
	var spawn_teams: Dictionary = {}
	var depot_teams: Dictionary = {}
	for e: Dictionary in m.get("objectives", []):
		var kind := str(e["kind"])
		var team: Variant = e["team"]
		if team == null:
			continue
		if kind == "hq":
			hq_teams[int(team)] = true
		elif kind == "depot":
			depot_teams[int(team)] = true
		elif kind == "spawn":
			spawn_teams[int(team)] = true
		if (kind == "hq" or kind == "bunker") and (structures.has(kind) or (structures.get("labels", {}) as Dictionary).has(e["label"])) \
				and not obstacles.has(e["id"]):
			out.append("match mode: structure objective '%s' has no obstacle with the same id" % e["id"])
	if (m.get("lanes", []) as Array).is_empty():
		out.append("match mode: map '%s' has no lanes" % map_id)
	# team 0 walks a lane from its first point: that end must be team 0's side (nearer its HQ than team 1's)
	var hq_pos: Dictionary = {}
	for e: Dictionary in m.get("objectives", []):
		if str(e["kind"]) == "hq" and e["team"] != null and not hq_pos.has(int(e["team"])):
			hq_pos[int(e["team"])] = Vector2(float(e["pos"][0]), float(e["pos"][1]))
	if hq_pos.has(0) and hq_pos.has(1):
		for l: Dictionary in m.get("lanes", []):
			var first := Vector2(float(l["points"][0][0]), float(l["points"][0][1]))
			if first.distance_to(hq_pos[0]) >= first.distance_to(hq_pos[1]):
				out.append("match mode: lane '%s' starts nearer team 1's HQ than team 0's (team 0 walks lanes from their first point)" % l["id"])
	for team in [0, 1]:
		if not hq_teams.has(team):
			out.append("match mode: map '%s' has no hq objective for team %d" % [map_id, team])
		if teams_with_seats.has(team) and not spawn_teams.has(team) and not hq_teams.has(team):
			out.append("match mode: map '%s' has no spawn objective for team %d" % [map_id, team])
		if bool(mr_d["hq_needs_depot"]) and not depot_teams.has(team):
			out.append("match mode: team %d has no depot on map '%s': its HQ could never be damaged (hq_needs_depot)" % [team, map_id])
	return out


## Problems that make a skirmish impossible on [param map_id]: `rules/skirmish.json` missing, or a team whose seats (`seats_per_team[team]`)
## have fewer places in the map's `hq` start than seats (the tanks respawn there, [method Respawn.spawn_point]). Lanes, HQs and depots are
## not needed while the file's features are off; a feature that is on needs what the lane match needs (not supported: the check says so).
static func _check_skirmish(db: DataDB, map_id: String, seats_per_team: Array[int]) -> PackedStringArray:
	var out := PackedStringArray()
	if not db.has_rules("skirmish"):
		out.append("skirmish mode needs data/rules/skirmish.json")
		return out
	var features: Dictionary = db.rules("skirmish")["features"]
	for k: String in features:
		if bool(features[k]):
			out.append("skirmish mode: feature '%s' is on, but only the lane match runs it (use match mode)" % k)
	var places: Dictionary = {}
	for e: Dictionary in (db.map(map_id)["starts"] as Dictionary).get("hq", []):
		places[int(e["team"])] = int(places.get(int(e["team"]), 0)) + 1
	for team in seats_per_team.size():
		if seats_per_team[team] > int(places.get(team, 0)):
			out.append("skirmish mode: map '%s' has %d `hq` start places for team %d, %d seats (tanks respawn there)" % [
					map_id, int(places.get(team, 0)), team, seats_per_team[team]])
	return out


## Fills [param state] (tanks already placed) for match mode.
## A [param skirmish] gets the rules of `rules/skirmish.json` and nothing else: no lane paths, structures or depots (ADR 0043).
## [param waves]: the waves profile of a lane match (`MatchSetup.waves`, ADR 0045).
static func setup(state: MatchState, db: DataDB, rules: SimRules, skirmish: bool = false, waves: String = "normal",
		depot_start: int = -1) -> void:
	state.match_mode = true
	if skirmish:
		state.match_rules = MatchRules.from_skirmish(db.rules("skirmish"), rules.tick_hz)
		for team in 2:
			var side := ""
			for t in state.tanks:
				if t.team == team:
					side = t.def.side
					break
			state.team_sides[team] = side
		var most := 1
		for team in 2:
			var n := 0
			for t in state.tanks:
				if t.team == team:
					n += 1
			most = maxi(most, n)
		state.kill_target = state.match_rules.kills_to_win(most)
		return
	var mr := MatchRules.from_dict(db.rules("match"), rules.tick_hz, waves)
	state.match_rules = mr
	for id in mr.unit_ids():
		state.unit_defs[id] = UnitDef.from_dict(id, db.unit(id), rules)
	for team in 2:
		var side := mr.default_sides[team]
		for t in state.tanks:
			if t.team == team:
				side = t.def.side
				break
		state.team_sides[team] = side
		var paths: Array = []
		for lane in state.map.lanes:
			paths.append(LanePath.from_lane(lane, team == 1))
		state.lane_paths.append(paths)
	var obstacle_polys: Dictionary = {}
	for ob in state.map.obstacles:
		obstacle_polys[ob.id] = ob.poly
	for obj in state.map.objectives:   # the HQ points (the fountain centres)
		if obj.kind == &"hq" and obj.team >= 0 and obj.team < 2 and not state.hq_points[obj.team].is_finite():
			state.hq_points[obj.team] = obj.pos
	for team in 2:   # the fountain centres: the team's own repair objective (heal point, ADR 0055), else its HQ point
		state.fountain_points[team] = state.hq_points[team]
	for obj in state.map.objectives:
		if obj.kind == &"repair" and obj.team >= 0 and obj.team < 2 and state.heal_point_radii[obj.team] <= 0.0:
			state.fountain_points[obj.team] = obj.pos
			state.heal_point_radii[obj.team] = obj.radius_m
	var bunkers: Array[UnitState] = []   # the bunkers a depot may take (a front pillbox, `gates`, is never one: it never flips)
	var gate_units: Dictionary = {}   # depot objective id -> ids of the front pillbox units gating it
	for obj in state.map.objectives:
		if obj.kind != &"hq" and obj.kind != &"bunker":
			continue
		var def_id := mr.structure_def_id(String(obj.kind), obj.label)
		if def_id == "" or obj.team < 0:
			continue
		var poly: ConvexPoly = obstacle_polys[obj.id]
		var u := UnitState.make_structure(state.next_unit_id, obj.team, state.unit_defs[def_id], poly.centroid, obj.id, poly)
		state.next_unit_id += 1
		state.units.append(u)
		state.register_structure(u)
		if obj.is_gate():
			for depot_id in obj.gates:
				var ids: PackedInt32Array = gate_units.get(depot_id, PackedInt32Array())
				ids.append(u.id)   # (a packed array is a value: put it back)
				gate_units[depot_id] = ids
		elif obj.kind == &"bunker":
			bunkers.append(u)
	var taken: Dictionary = {}
	for obj in state.map.objectives:
		if obj.kind != &"depot" or obj.team < 0:
			continue
		var d := DepotState.new()
		d.id = obj.id
		d.pos = obj.pos
		d.radius_m = obj.radius_m
		d.map_team = obj.team
		d.owner = obj.team if depot_start < 0 else depot_start   # depot_start: a test / review aid (MatchSetup)
		if gate_units.has(obj.id):
			d.gate_units = gate_units[obj.id]
		# its bunker: the nearest free bunker of the same team within bunker_max_m (HQ bunkers are too far away)
		var best: UnitState = null
		var best_d := mr.bunker_max_m
		for b in bunkers:
			if b.team != obj.team or taken.has(b.id):
				continue
			var dist := b.pos.distance_to(obj.pos)
			if dist <= best_d and (best == null or dist < best_d):
				best = b
				best_d = dist
		if best != null:
			d.bunker_unit = best.id
			taken[best.id] = true
		state.depots.append(d)

class_name Shells
extends RefCounted
## Shell flight and hits (design/specs/tank_combat.md "Shells"). Stateless rules; the state is the shells in
## [MatchState].
##
## Each tick a shell sweeps the segment `pos -> pos + dir * speed * dt` (cut at the gun's max range) against, and
## the nearest candidate wins:
## - `high` obstacles and wrecks (not the shooter's own wreck): the shell stops (`shell_expired` reason `obstacle`);
##   ties go to the earlier map obstacle, then the wreck list.
## - alive tanks except the shooter, by id: the turret box if the segment crosses it (that part, that entry point),
##   else the hull box. Equal distances: lower tank id first. Obstacles win ties against tanks.
## - the map bounds: leaving them ends the shell (`bounds`).
## `low` obstacles never stop a shell; they only make the shell remember where it last left one
## (`low_exit_travelled`). A hull hit is blocked (`shell_expired` reason `low_cover`, obstacle = that wall's id,
## point = the wall exit point) when the shell entered a low obstacle at or before the hull entry point and left it at
## most `shells.low_cover_m` metres of flight before it (a wall exit later than the hull entry is clamped to it, so a
## hull touching the wall counts). Turret hits are never blocked by low obstacles.
## Every hit stops the shell (ricochets too).

const LEN_EPS: float = 1.0e-9


## Moves every shell one tick (in id order, shells fired this tick included), resolves hits and expiries and
## appends their events. Finished shells are removed from `state.shells`.
static func step_all(state: MatchState, rules: SimRules, events: Array[SimEvent]) -> void:
	var keep: Array[ShellState] = []
	for shell in state.shells:
		if not _advance(shell, state, rules, events):
			keep.append(shell)
	state.shells = keep


## Advances one shell; true when it is finished (hit or expired).
static func _advance(shell: ShellState, state: MatchState, rules: SimRules, events: Array[SimEvent]) -> bool:
	var shooter := state.tanks[shell.owner]
	var gun := shooter.def.gun
	var a := shell.pos
	var travelled0 := shell.travelled
	var remaining := maxf(gun.max_range_m - travelled0, 0.0)
	var full_len := shell.speed * rules.dt
	var range_end := full_len >= remaining - LEN_EPS
	var seg_len := minf(full_len, remaining)
	var b := a + shell.dir * seg_len
	shell.prev_pos = a

	var best_t := INF
	var best_kind := ""
	var best_id := ""          # obstacle / wreck id
	var best_tank := -1
	var best_part := ""
	var best_face: Dictionary = {}

	for ob in state.map.obstacles:
		if not ob.high:
			continue
		var r := Sweep.segment_vs_poly(a, b, ob.poly)
		if r["hit"] and r["t_in"] < best_t:
			best_t = r["t_in"]
			best_kind = "obstacle"
			best_id = ob.id
	for w in state.wrecks:
		if w.tank_id == shell.owner:
			continue
		var r := Sweep.segment_vs_poly(a, b, w.poly)
		if r["hit"] and r["t_in"] < best_t:
			best_t = r["t_in"]
			best_kind = "obstacle"
			best_id = w.id
	for tank in state.tanks:
		if tank.id == shell.owner or not tank.alive:
			continue
		if Sweep.point_segment_distance(tank.pos, a, b) > tank.def.bound_radius_m:
			continue
		var part := "hull"
		var fh: Dictionary = {"hit": false}
		if tank.def.has_turret:
			fh = Armour.face_hit(tank.turret_obb(), a, b)
			part = "turret"
		if not fh["hit"]:
			part = "hull"
			fh = Armour.face_hit(tank.hull_obb(), a, b)
		if fh["hit"] and fh["t"] < best_t:
			best_t = fh["t"]
			best_kind = "tank"
			best_tank = tank.id
			best_part = part
			best_face = fh
	var t_exit := Sweep.rect_exit(a, b, state.map.bounds_min, state.map.bounds_max)
	if t_exit >= 0.0 and t_exit < best_t:
		best_t = t_exit
		best_kind = "bounds"

	# low obstacles crossed by this segment (flight memory for cover)
	var low_hits: Array[Dictionary] = []
	for ob in state.map.obstacles:
		if ob.high:
			continue
		var r := Sweep.segment_vs_poly(a, b, ob.poly)
		if r["hit"]:
			low_hits.append({"id": ob.id, "t_in": r["t_in"], "t_out": r["t_out"]})

	match best_kind:
		"obstacle":
			_expire(shell, state, events, "obstacle", best_id, a + shell.dir * (seg_len * best_t))
			return true
		"bounds":
			_expire(shell, state, events, "bounds", "", a + shell.dir * (seg_len * best_t))
			return true
		"tank":
			if best_part == "hull":
				var cover := _low_cover(shell, a, seg_len, travelled0, best_t, low_hits, rules.low_cover_m)
				if not cover.is_empty():
					_expire(shell, state, events, "low_cover", cover["id"], cover["point"])
					return true
			_hit(shell, state, rules, events, best_tank, best_part, best_face, travelled0 + best_t * seg_len)
			return true
	# nothing hit this tick
	for lw in low_hits:
		if lw["t_out"] < 1.0:
			var exit_d: float = travelled0 + float(lw["t_out"]) * seg_len
			if exit_d > shell.low_exit_travelled:
				shell.low_exit_travelled = exit_d
				shell.low_exit_id = lw["id"]
				shell.low_exit_point = a + shell.dir * (seg_len * float(lw["t_out"]))
	shell.travelled = travelled0 + seg_len
	shell.pos = b
	if range_end:
		_expire(shell, state, events, "range", "", b)
		return true
	return false


## The low obstacle hiding a hull entered at segment fraction [param t_hull]: `{id, point}` or empty. Candidates:
## the flight memory (earlier ticks) and low obstacles of this segment entered at or before the hull entry.
static func _low_cover(shell: ShellState, a: Vector2, seg_len: float, travelled0: float, t_hull: float,
		low_hits: Array[Dictionary], cover_m: float) -> Dictionary:
	var hull_d := travelled0 + t_hull * seg_len
	var best_exit := shell.low_exit_travelled
	var best_id := shell.low_exit_id
	var best_point := shell.low_exit_point
	for lw in low_hits:
		if float(lw["t_in"]) > t_hull:
			continue
		var t_exit := minf(float(lw["t_out"]), t_hull)
		var exit_d := travelled0 + t_exit * seg_len
		if exit_d > best_exit:
			best_exit = exit_d
			best_id = lw["id"]
			best_point = a + shell.dir * (seg_len * t_exit)
	if best_exit >= 0.0 and hull_d - best_exit <= cover_m:
		return {"id": best_id, "point": best_point}
	return {}


static func _expire(shell: ShellState, state: MatchState, events: Array[SimEvent], reason: String, obstacle: String,
		point: Vector2) -> void:
	events.append(SimEvent.new(state.tick, &"shell_expired", {
		"shell": shell.id, "owner": shell.owner, "reason": reason, "obstacle": obstacle, "point": SimEvent.vec(point),
	}))


static func _hit(shell: ShellState, state: MatchState, rules: SimRules, events: Array[SimEvent], target_id: int,
		part: String, fh: Dictionary, distance: float) -> void:
	var shooter := state.tanks[shell.owner]
	var target := state.tanks[target_id]
	var gun := shooter.def.gun
	var plate := target.def.plate(part, fh["face"])
	var res := Armour.resolve(gun.pen_at(distance, shell.ammo), plate.x, plate.y, fh["h"],
		gun.base_damage(shell.ammo), rules.armour)
	var damage: int = res["damage"]
	target.hp = maxi(target.hp - damage, 0)
	events.append(SimEvent.new(state.tick, &"shell_hit", {
		"shell": shell.id, "owner": shell.owner, "target": target_id, "part": part, "face": fh["face"],
		"impact_deg": rad_to_deg(fh["h"]), "theta_deg": rad_to_deg(res["theta"]),
		"effective_mm": res["effective_mm"], "pen": gun.pen_at(distance, shell.ammo), "r": res["r"],
		"result": res["result"], "damage": damage, "hp": target.hp, "point": SimEvent.vec(fh["point"]),
	}))
	if target.hp <= 0:
		target.alive = false
		target.speed = 0.0
		target.killed_by = shell.owner
		var expires := state.tick + rules.wreck_lifetime_ticks if rules.wreck_lifetime_ticks > 0 else -1
		state.wrecks.append(WreckState.from_tank(target, expires))
		events.append(SimEvent.new(state.tick, &"tank_destroyed", {
			"tank": target_id, "by": shell.owner, "point": SimEvent.vec(fh["point"]),
		}))

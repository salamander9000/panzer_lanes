class_name Shells
extends RefCounted
## Shell flight and hits (design/specs/tank_combat.md "Shells"). Stateless rules; the state is the shells in
## [MatchState].
##
## Each tick a shell sweeps the segment `pos -> pos + dir * speed * dt` (cut at the gun's max range) against, and
## the nearest candidate wins:
## - `high` obstacles and wrecks (not the shooter's own wreck): the shell stops (`shell_expired` reason `obstacle`);
##   ties go to the earlier map obstacle, then the wreck list.
## - alive tanks except the shooter, by id, that the shell has not passed over: the part comes from the shell's hit
##   height ([method part_at], ADR 0015). At or below the hull height: the hull box entry (a hull hit; casemates:
##   always while below their height). Above it, up to the turret top: the turret, when the flight line crosses the
##   turret box (looked for along the line one hull diagonal past the segment, within max range, so the tick phase
##   does not matter). Otherwise the shell passes over the tank (`ShellState.over_ids`) and flies on.
##   The ordering distance is the hull entry. Equal distances: lower tank id first. Obstacles win ties against tanks.
## - the map bounds: leaving them ends the shell (`bounds`).
## `low` obstacles never stop a shell; they only make the shell remember where it last left one
## (`low_exit_travelled`). A hull hit is blocked (`shell_expired` reason `low_cover`, obstacle = that wall's id,
## point = the wall exit point) when the shell entered a low obstacle at or before the hull entry point and left it at
## most `shells.low_cover_m` metres of flight before it (a wall exit later than the hull entry is clamped to it, so a
## hull touching the wall counts). Turret hits are never blocked by low obstacles.
## Every hit stops the shell (ricochets too).
##
## **Simultaneous resolution.** All shells of a tick are first swept against the state at the start of the shell
## phase (alive tanks, wrecks as they were; hit points are not touched). Then the results are applied in shell id
## order: every hit counts, even on a tank another shell of this tick already took to 0 (hp clamps at 0); the kill
## credit (`tank_destroyed.by`) goes to the owner of the first shell, in id order, that takes hp to 0; wrecks of the
## tanks killed this tick appear after the phase. A shooter's own wreck is still ignored by its shells: a casemate
## muzzle can start inside its own hull box, so a shell could otherwise hit the wreck of its owner the next tick.

const LEN_EPS: float = 1.0e-9


## Moves every shell one tick (in id order, shells fired this tick included), resolves hits and expiries and
## appends their events. Finished shells are removed from `state.shells`. See the class comment for the order.
static func step_all(state: MatchState, rules: SimRules, events: Array[SimEvent]) -> void:
	var keep: Array[ShellState] = []
	var results: Array[Dictionary] = []
	for shell in state.shells:
		var r := _advance(shell, state, rules)
		if r.is_empty():
			keep.append(shell)
		else:
			results.append(r)
	state.shells = keep
	var killed: Array[TankState] = []
	for r in results:
		var shell: ShellState = r["shell"]
		if r["kind"] == "expire":
			_expire(shell, state, events, r["reason"], r["obstacle"], r["point"])
		else:
			var target := _apply_hit(shell, state, rules, events, r)
			if target != null:
				killed.append(target)
	var expires := state.tick + rules.wreck_lifetime_ticks if rules.wreck_lifetime_ticks > 0 else -1
	for t in killed:
		state.wrecks.append(WreckState.from_tank(t, expires))


## Sweeps one shell for one tick and updates its flight (position, distance, low-wall memory). Returns an empty
## dictionary while it flies on, else the result to apply: `{kind: "expire", shell, reason, obstacle, point}` or
## `{kind: "hit", shell, target, part, fh, distance}`. Reads tanks and wrecks only.
static func _advance(shell: ShellState, state: MatchState, rules: SimRules) -> Dictionary:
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
	var seg_min := Vector2(minf(a.x, b.x), minf(a.y, b.y))
	var seg_max := Vector2(maxf(a.x, b.x), maxf(a.y, b.y))

	var best_t := INF
	var best_kind := ""
	var best_id := ""          # obstacle / wreck id
	var best_tank := -1
	var best_part := ""
	var best_face: Dictionary = {}
	var best_dist := 0.0       # flight distance to the entry point of the best tank hit
	var low_hits: Array[Dictionary] = []   # low obstacles this segment crosses (rare)

	for ob in state.map.obstacles:
		var p := ob.poly
		if p.max_pt.x < seg_min.x or p.min_pt.x > seg_max.x or p.max_pt.y < seg_min.y or p.min_pt.y > seg_max.y:
			continue
		var r := Sweep.segment_vs_poly(a, b, p)
		if not r["hit"]:
			continue
		if ob.high:
			if r["t_in"] < best_t:
				best_t = r["t_in"]
				best_kind = "obstacle"
				best_id = ob.id
		else:
			low_hits.append({"id": ob.id, "t_in": r["t_in"], "t_out": r["t_out"]})
	for w in state.wrecks:
		if w.tank_id == shell.owner:
			continue
		var p := w.poly
		if p.max_pt.x < seg_min.x or p.min_pt.x > seg_max.x or p.max_pt.y < seg_min.y or p.min_pt.y > seg_max.y:
			continue
		var r := Sweep.segment_vs_poly(a, b, p)
		if r["hit"] and r["t_in"] < best_t:
			best_t = r["t_in"]
			best_kind = "obstacle"
			best_id = w.id
	var overs: Array[Dictionary] = []   # tanks this segment passes over: {id, t}
	for tank in state.tanks:
		if tank.id == shell.owner or not tank.alive or shell.over_ids.has(tank.id):
			continue
		if Sweep.point_segment_distance(tank.pos, a, b) > tank.def.bound_radius_m:
			continue
		var def := tank.def
		var fh_hull := Armour.face_hit(tank.hull_obb(), a, b)
		var touches_hull: bool = fh_hull["hit"]
		# the part is decided along the flight line, from the hit height (ADR 0015); the turret is looked for on the
		# line one hull diagonal past this segment, so the tick phase does not matter
		var fh_turret: Dictionary = {"hit": false}
		var turret_len := 0.0
		if def.has_turret and shell.hit_height > def.hull_height_m and shell.hit_height <= def.turret_top_m():
			var hull := tank.hull_obb()
			turret_len = minf(seg_len + maxf(2.0 * sqrt(hull.half_len * hull.half_len + hull.half_wid * hull.half_wid),
					2.0 * def.bound_radius_m), remaining)
			fh_turret = Armour.face_hit(tank.turret_obb(), a, a + shell.dir * turret_len)
		var turret_hit: bool = fh_turret["hit"]
		var crosses_turret := turret_hit and (touches_hull or float(fh_turret["t"]) * turret_len <= seg_len)
		var part := part_at(def, shell.hit_height, crosses_turret)
		if part == "over":
			if touches_hull:
				overs.append({"id": tank.id, "t": fh_hull["t"]})
			continue
		var fh := fh_hull
		var order_t := 0.0
		var dist := 0.0
		if part == "turret":
			fh = fh_turret
			dist = travelled0 + float(fh_turret["t"]) * turret_len
			order_t = fh_hull["t"] if touches_hull else float(fh_turret["t"]) * turret_len / seg_len
		else:
			if not touches_hull:
				continue
			order_t = fh_hull["t"]
			dist = travelled0 + order_t * seg_len
		if order_t < best_t:
			best_t = order_t
			best_kind = "tank"
			best_tank = tank.id
			best_part = part
			best_face = fh
			best_dist = dist
	var t_exit := Sweep.rect_exit(a, b, state.map.bounds_min, state.map.bounds_max)
	if t_exit >= 0.0 and t_exit < best_t:
		best_t = t_exit
		best_kind = "bounds"

	for o in overs:
		if float(o["t"]) < best_t:
			shell.over_ids.append(int(o["id"]))
	match best_kind:
		"obstacle":
			return _expire_result(shell, "obstacle", best_id, a + shell.dir * (seg_len * best_t))
		"bounds":
			return _expire_result(shell, "bounds", "", a + shell.dir * (seg_len * best_t))
		"tank":
			if best_part == "hull":
				var cover := _low_cover(shell, a, seg_len, travelled0, best_t, low_hits, rules.low_cover_m)
				if not cover.is_empty():
					return _expire_result(shell, "low_cover", cover["id"], cover["point"])
			return {"kind": "hit", "shell": shell, "target": best_tank, "part": best_part, "fh": best_face,
				"distance": best_dist}
	# nothing hit this tick: remember where the path last left a low obstacle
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
		return _expire_result(shell, "range", "", b)
	return {}


## The part of [param def] a shell at [param height] hits where its flight line crosses the tank (ADR 0015):
## `hull` at or below the hull height (a casemate's superstructure counts as hull), `turret` above it when the line
## crosses the turret box ([param crosses_turret]) and the height is at most the turret top, else `over`: the shell
## passes above the tank and flies on.
static func part_at(def: TankDef, height: float, crosses_turret: bool) -> String:
	if height <= def.hull_height_m:
		return "hull"
	if def.has_turret and crosses_turret and height <= def.turret_top_m():
		return "turret"
	return "over"


## The ADR 0014 low-cover rule in one place: a hull entered after [param entry_d] metres of flight is hidden by a low
## obstacle the path left after [param exit_d] metres (negative = never left one) when the gap is at most
## [param cover_m] (`shells.low_cover_m`, inclusive). Used by the shell flight, [method ShellAim.hull_down] and the bots.
static func low_cover_hides(entry_d: float, exit_d: float, cover_m: float) -> bool:
	return exit_d >= 0.0 and entry_d - exit_d <= cover_m


## True when a hull hit at [param entry] by a shell flying from [param from] would be stopped by one of the low
## obstacles [param lows]: the straight path crosses a polygon and leaves it at most [param cover_m] of flight before
## the entry point ([method low_cover_hides]). Turret hits are never blocked, so do not call this for them.
static func low_cover_blocks(from: Vector2, entry: Vector2, lows: Array[ConvexPoly], cover_m: float) -> bool:
	var len_m := from.distance_to(entry)
	if len_m < 1.0e-6:
		return false
	var lo := Vector2(minf(from.x, entry.x), minf(from.y, entry.y))
	var hi := Vector2(maxf(from.x, entry.x), maxf(from.y, entry.y))
	for p in lows:
		if p.max_pt.x < lo.x or p.min_pt.x > hi.x or p.max_pt.y < lo.y or p.min_pt.y > hi.y:
			continue
		var r := Sweep.segment_vs_poly(from, entry, p)
		if r["hit"] and low_cover_hides(len_m, float(r["t_out"]) * len_m, cover_m):
			return true
	return false


static func _expire_result(shell: ShellState, reason: String, obstacle: String, point: Vector2) -> Dictionary:
	return {"kind": "expire", "shell": shell, "reason": reason, "obstacle": obstacle, "point": point}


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
	if low_cover_hides(hull_d, best_exit, cover_m):
		return {"id": best_id, "point": best_point}
	return {}


static func _expire(shell: ShellState, state: MatchState, events: Array[SimEvent], reason: String, obstacle: String,
		point: Vector2) -> void:
	events.append(SimEvent.new(state.tick, &"shell_expired", {
		"shell": shell.id, "owner": shell.owner, "reason": reason, "obstacle": obstacle, "point": SimEvent.vec(point),
		"hit_height": shell.hit_height, "over": shell.over_ids.size(), "hull_down": shell.aim_hull_down,
	}))


## Applies one hit; returns the target when this hit took it from alive to 0 hp (kill credit), else null.
static func _apply_hit(shell: ShellState, state: MatchState, rules: SimRules, events: Array[SimEvent],
		r: Dictionary) -> TankState:
	var shooter := state.tanks[shell.owner]
	var target := state.tanks[r["target"]]
	var part: String = r["part"]
	var fh: Dictionary = r["fh"]
	var gun := shooter.def.gun
	var pen := gun.pen_at(r["distance"], shell.ammo)
	var plate := target.def.plate(part, fh["face"])
	var res := Armour.resolve(pen, plate.x, plate.y, fh["h"], gun.base_damage(shell.ammo), rules.armour)
	var damage: int = res["damage"]
	var was_alive := target.hp > 0
	target.hp = maxi(target.hp - damage, 0)
	events.append(SimEvent.new(state.tick, &"shell_hit", {
		"shell": shell.id, "owner": shell.owner, "target": target.id, "part": part, "face": fh["face"],
		"impact_deg": rad_to_deg(fh["h"]), "theta_deg": rad_to_deg(res["theta"]),
		"effective_mm": res["effective_mm"], "pen": pen, "distance": r["distance"], "r": res["r"],
		"result": res["result"], "damage": damage, "hp": target.hp, "point": SimEvent.vec(fh["point"]),
		"hit_height": shell.hit_height, "over": shell.over_ids.size(), "hull_down": shell.aim_hull_down,
	}))
	if not was_alive or target.hp > 0:
		return null
	target.alive = false
	target.speed = 0.0
	target.killed_by = shell.owner
	events.append(SimEvent.new(state.tick, &"tank_destroyed", {
		"tank": target.id, "by": shell.owner, "point": SimEvent.vec(fh["point"]),
	}))
	return target

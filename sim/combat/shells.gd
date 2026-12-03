class_name Shells
extends RefCounted
## Shell flight and hits (design/specs/tank_combat.md "Shells", "Ballistics and HEAT", ADR 0020). Stateless rules; the
## state is the shells in [MatchState].
##
## **Flight.** A shell's position at tick `n` is the closed form of [Ballistics] at `t = n * dt`. Each tick the straight
## 3D segment (x, height, z) between the positions at the start and end of the tick is tested ([method sweep]); the last
## tick is cut where the horizontal distance flown reaches the gun's `max_range_m`.
##
## **What a segment hits.** The nearest entry along the segment wins; equal entries go to the earlier of this fixed
## order: obstacles (map order), alive tanks except the shooter (by id), the ground, the map bounds. **A tank wreck is not
## in the list**: it blocks movement only, a shell flies through it (ADR 0043, amends ADR 0032).
## - a `high` obstacle (any with a `height_m`) is hit when the shell is **below its height**
##   (strictly: exactly at the height clears it, to within [constant Armour.HEIGHT_EPS]) at a point inside its footprint: entering from the side, or coming
##   down through its top. A shell above it flies on and remembers it (`ShellState.over_obstacle`). `shell_expired`
##   reason `obstacle`. `low` obstacles (walls, hedges) block movement only: shells ignore them entirely (ADR 0032).
## - a tank: the hull box (0 .. hull height) and the turret box (ring .. turret top; casemates have none), each a
##   closed box. The first box the segment enters decides the part (a tie goes to the hull); [method Armour.box_hit]
##   gives the face: front / side / rear by the entered side (turret faces follow the turret yaw, the hull's the hull
##   heading), or **roof** when the segment comes down through the top. A segment that crosses a tank's footprint
##   without entering a box has passed over it (`ShellState.over_ids`) and flies on.
## - the ground: height 0 ends the shell (`shell_expired` reason `ground`).
## - the map bounds: leaving them ends the shell (`bounds`).
## Every hit stops the shell (ricochets too). A shell at the end of its range expires (`range`).
## A **smoke shell** (`ShellState.smoke`, the Smoke Shell ability) flies like any shell but does no damage: when it lands on
## the ground, an obstacle or a tank it ends with `shell_expired` reason `smoke` and [method Abilities.land_smoke_shell]
## forms the cloud at that point; at the range cap or the map bounds it just expires.
##
## **Match mode** (units, `MatchState.units`): a wave vehicle is hit like a tank with one box (0 .. its height, faces front /
## side / rear by its heading, `roof` from above; flat plates, no slope, the same [method Armour.resolve]); a **structure**
## is hit through its map obstacle (the obstacle of the same id stops the shell, then the structure takes the hit at
## the flat plate with a square impact; a HQ only while its gate is open, [method Depots.hq_damageable]: otherwise `hq_immune`
## and the shell just expires on the obstacle). Shells of a unit (`ShellState.owner_unit`, `owner` -1) spare the units and tanks of
## their team and the obstacle they were fired from. **No friendly fire** (ADR 0034 amendment, David 2026-12-01): a shell passes through
## every friendly tank, wave vehicle and living structure (its obstacle too: own bunkers, pillboxes and HQ do not stop own shells); it
## still hits enemies, walls, houses and the ground. The rubble of a destroyed structure (its obstacle, still on the map) stops every
## shell as before, own ones too. Events: `shell_hit` with `unit` instead of a tank `target` (`target` -1), `owner_unit` for a
## unit shooter, `tank_destroyed.by_unit`, `unit_destroyed`, `hq_immune`, `hq_destroyed`, `match_ended`.
##
## **Simultaneous resolution.** All shells of a tick are first swept against the state at the start of the shell
## phase (alive tanks as they were; hit points are not touched). Then the results are applied in shell id
## order: every hit counts, even on a tank another shell of this tick already took to 0 (hp clamps at 0); the kill
## credit (`tank_destroyed.by`) goes to the owner of the first shell, in id order, that takes hp to 0; wrecks of the
## tanks killed this tick appear after the phase, then kill and assist XP is paid (every enemy that damaged the victim,
## also with a later shell of the same tick, gets its assist, so the result does not depend on the shell order; damage XP
## is for the HP actually removed). Abilities hook into each hit ([Abilities]): Brace scales the damage of
## `partial` hits, ambush breaks on damage, a prepared Vision Port Shot blinds on a pen / partial front hit, a kill clears the
## target's statuses.
##
## **Spawn protection** (B193, [SpawnProtection]): a shell that reaches a spawn protected tank (a hit result of the sweep) is absorbed:
## `shell_expired` reason `protected` (with `target`), no `shell_hit`, no damage, no armour draws, no blinding, no assist, no combat timer.
##
## **Spread knobs** (`rules/armour.json` `pen_spread_frac`, `damage_spread_frac`; 0 = off, no draw): while applying a
## hit, penetration is scaled by `1 + uniform(-f, f)` then the damage base by `1 + uniform(-f, f)`, two draws from the
## match rng in that order (only for a non-zero knob), after all draws of the shots. The face multiplier is applied
## after the damage draw (inside [method Armour.resolve]).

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
	# structures destroyed before this phase do not take hits; one destroyed in it still does (all hits of a tick are simultaneous)
	var dead_structures: Dictionary = {}
	for u in state.units:
		if u.is_structure() and not u.alive:
			dead_structures[u.id] = true
	for r in results:
		var shell: ShellState = r["shell"]
		if r["kind"] == "expire":
			if not _structure_hit(shell, state, rules, events, r, dead_structures):
				_expire(shell, state, events, r)
		elif r["kind"] == "smoke":
			_expire(shell, state, events, r)   # `shell_expired` reason `smoke`, then the cloud
			Abilities.land_smoke_shell(state, shell, r["point"], events)
		elif r["kind"] == "unit":
			_apply_unit_hit(shell, state, rules, events, r)
		else:
			var target := _apply_hit(shell, state, rules, events, r)
			if target != null:
				killed.append(target)
	var expires := state.tick + rules.wreck_lifetime_ticks if rules.wreck_lifetime_ticks > 0 else -1
	for t in killed:
		state.wrecks.append(WreckState.from_tank(t, expires))
		# kill and assist XP after the whole phase: every damager of this tick counts, whatever the shell order
		if t.killed_by >= 0:
			Crew.on_kill(state, state.tanks[t.killed_by], t, events)


## The time slice of tick number [param ticks] of a flight with horizontal speed [param hspeed] and range cap
## [param max_range_m]: `{dt: seconds of this tick's segment (the tick length, or less when the range runs out),
## range_end: the segment ends at the range cap}`.
static func segment_times(hspeed: float, max_range_m: float, ticks: int, dt: float) -> Dictionary:
	var remaining := maxf(max_range_m - hspeed * (float(ticks) * dt), 0.0)
	var full_len := hspeed * dt
	return {"dt": minf(dt, remaining / hspeed), "range_end": full_len >= remaining - LEN_EPS}


## Sweeps one shell for one tick; returns an empty dictionary while it flies on, else `{kind: "expire", shell, reason,
## obstacle, point (Vector2), height}` or `{kind: "hit", shell, target, part, face, h, point (Vector3), distance}`.
## Updates the flight (position, ticks, over flags). Reads the obstacles, the alive tanks and the wave units; never the wrecks (ADR 0043).
static func _advance(shell: ShellState, state: MatchState, rules: SimRules) -> Dictionary:
	var gun: GunDef = shell.gun if shell.gun != null else state.tanks[shell.owner].def.gun
	var seg := segment_times(shell.speed, gun.max_range_m, shell.ticks, rules.dt)
	var t0 := float(shell.ticks) * rules.dt
	var a := Ballistics.point_at(shell.origin, shell.origin_h, shell.dir, shell.speed, shell.vz, shell.gravity, t0)
	var b := Ballistics.point_at(shell.origin, shell.origin_h, shell.dir, shell.speed, shell.vz, shell.gravity,
			t0 + float(seg["dt"]))
	shell.prev_pos = Vector2(a.x, a.z)
	shell.prev_height = a.y
	var r := sweep(state, shell.owner, a, b, shell.over_ids, shell.owner_team if shell.owner_unit >= 0 else -1,
			shell.ignore_obstacle)
	for o: Dictionary in r["overs"]:
		if float(o["t"]) < (float(r["t"]) if r["kind"] != "" else INF) and not shell.over_ids.has(int(o["id"])):
			shell.over_ids.append(int(o["id"]))
	if r["over_obstacle"]:
		shell.over_obstacle = true
	var travelled0: float = shell.speed * t0
	match r["kind"]:
		"obstacle", "ground", "bounds":
			var p: Vector3 = r["point"]
			if shell.smoke != "" and r["kind"] != "bounds":   # a smoke shell lands: the cloud forms here
				return {"kind": "smoke", "shell": shell, "reason": "smoke", "obstacle": r["id"],
					"point": Vector2(p.x, p.z), "height": p.y}
			return {"kind": "expire", "shell": shell, "reason": r["kind"], "obstacle": r["id"],
				"point": Vector2(p.x, p.z), "height": p.y,
				"distance": travelled0 + float(r["t"]) * shell.speed * float(seg["dt"])}
		"unit":
			if shell.smoke != "":   # lands on a wave vehicle: no damage, the cloud forms at the hit point
				var up: Vector3 = r["point"]
				return {"kind": "smoke", "shell": shell, "reason": "smoke", "obstacle": "",
					"point": Vector2(up.x, up.z), "height": up.y}
			return {"kind": "unit", "shell": shell, "unit": r["unit"], "face": r["face"], "h": r["h"], "point": r["point"],
				"distance": travelled0 + float(r["t"]) * shell.speed * float(seg["dt"])}
		"tank":
			if shell.smoke != "":   # lands on the tank: no damage, the cloud forms at the hit point
				var tp: Vector3 = r["point"]
				return {"kind": "smoke", "shell": shell, "reason": "smoke", "obstacle": "",
					"point": Vector2(tp.x, tp.z), "height": tp.y}
			shell.over_ids.erase(int(r["tank"]))   # an earlier tick's footprint crossing: it was not passed over after all
			return {"kind": "hit", "shell": shell, "target": r["tank"], "part": r["part"], "face": r["face"],
				"h": r["h"], "point": r["point"], "distance": travelled0 + float(r["t"]) * shell.speed * float(seg["dt"])}
	shell.ticks += 1
	shell.travelled = shell.speed * (t0 + float(seg["dt"]))
	shell.pos = Vector2(b.x, b.z)
	shell.height = b.y
	if seg["range_end"]:
		return {"kind": "expire", "shell": shell, "reason": "range", "obstacle": "", "point": Vector2(b.x, b.z),
			"height": b.y}
	return {}


## The one segment test of the shell flight and the prediction ([method Ballistics.predict]): what the straight segment
## `a -> b` (points `Vector3(x, height, z)`) hits first, see the class comment for the rules and the tie order.
## [param over_skip]: ids of tanks already counted as passed over (not reported again). [param state] null tests the
## ground only. Returns `{kind, t, id, point, tank, part, face, h, overs, over_obstacle}`:
## [param unit_team] >= 0 marks a unit's shell (owner -1): it spares the units, tanks and living structures of that team; a tank
## shell (the shooter [param owner], found in `state.tanks` by id) spares those of its owner's team (no friendly fire, ADR 0034
## amendment; a duel has no allies, so nothing changes there). [param ignore_obstacle]: an obstacle id the shell flies through (the
## structure it was fired from).
## - `kind`: `""` nothing hit, `obstacle`, `tank`, `unit` (a wave vehicle; `unit` = its id, with `face`, `h`), `ground`, `bounds`; `t` 0..1 along the segment
##   (meaningless for `""`), `point` the hit point (Vector3);
## - `id`: the obstacle id (`""` otherwise); `tank`, `part`, `face`, `h` for a tank hit (`h` the impact angle,
##   see [method Armour.box_hit]);
## - `overs`: tanks whose footprint the segment crossed without entering a box, `[{id, t}]` (t = footprint entry; the
##   caller keeps those before the hit); `over_obstacle`: the segment crossed an obstacle footprint above it
##   before the hit point.
static func sweep(state: MatchState, owner: int, a: Vector3, b: Vector3, over_skip: Array[int],
		unit_team: int = -1, ignore_obstacle: String = "") -> Dictionary:
	var best_t := INF
	var best_unit := -1
	var my_team := unit_team   # the shooter's team: its tanks, wave vehicles and living structures are passed through
	if my_team < 0 and state != null:
		for t in state.tanks:   # (the tanks of a preview view are not indexed by id)
			if t.id == owner:
				my_team = t.team
				break
	var best_kind := ""
	var best_id := ""
	var best_tank := -1
	var best_part := ""
	var best_face := ""
	var best_h := 0.0
	var best_point := Vector3.ZERO
	var overs: Array[Dictionary] = []
	var cleared: Array[float] = []   # entry t of the footprints the segment crosses above
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	if state != null:
		var seg_min := Vector2(minf(a2.x, b2.x), minf(a2.y, b2.y))
		var seg_max := Vector2(maxf(a2.x, b2.x), maxf(a2.y, b2.y))
		var highs := state.map.high_obstacles()   # low obstacles block movement only (ADR 0032): only the high ones, in map order
		var high_bounds := state.map.high_bounds()
		for i in highs.size():
			var o := i * 4   # the box test first: most obstacles are nowhere near the segment
			if high_bounds[o + 2] < seg_min.x or high_bounds[o] > seg_max.x or high_bounds[o + 3] < seg_min.y or high_bounds[o + 1] > seg_max.y:
				continue
			var ob := highs[i]
			var p := ob.poly
			if ignore_obstacle != "" and ob.id == ignore_obstacle:
				continue
			if my_team >= 0:
				var friendly := state.structure_of_obstacle(ob.id)   # a living friendly structure lets the shell through
				if friendly != null and friendly.alive and friendly.team == my_team:
					continue
			var r := Sweep.segment_vs_poly(a2, b2, p)
			if not r["hit"]:
				continue
			var t := entry_below(a.y, b.y, ob.height_m, r["t_in"], r["t_out"])
			if t < 0.0:
				cleared.append(r["t_in"])
			elif t < best_t:
				best_t = t
				best_kind = "obstacle"
				best_id = ob.id
		for tank in state.tanks:
			if tank.id == owner:
				continue
			if not tank.alive or (my_team >= 0 and tank.team == my_team):
				continue   # a friendly tank is passed through (no friendly fire)
			var reach := tank.def.bound_radius_m
			# the segment lies in its box: a tank farther than the reach from the box is farther from the segment (0.01 m for float rounding)
			if tank.pos.x < seg_min.x - reach - 0.01 or tank.pos.x > seg_max.x + reach + 0.01 \
					or tank.pos.y < seg_min.y - reach - 0.01 or tank.pos.y > seg_max.y + reach + 0.01:
				continue
			if Sweep.point_segment_distance(tank.pos, a2, b2) > reach:
				continue
			var hit := tank_hit(tank, a, b)
			if not hit.is_empty():
				if float(hit["t"]) < best_t:
					best_t = hit["t"]
					best_kind = "tank"
					best_tank = tank.id
					best_part = hit["part"]
					best_face = hit["face"]
					best_h = hit["h"]
					best_point = hit["point"]
					best_id = ""
				continue
			if over_skip.has(tank.id):
				continue
			var f2 := Armour.face_hit(tank.hull_obb(), a2, b2)
			if not f2["hit"] and tank.def.has_turret:
				f2 = Armour.face_hit(tank.turret_obb(), a2, b2)
			if f2["hit"]:
				overs.append({"id": tank.id, "t": f2["t"]})
	if state != null and not state.units.is_empty():
		var seg_lo := Vector2(minf(a2.x, b2.x), minf(a2.y, b2.y))
		var seg_hi := Vector2(maxf(a2.x, b2.x), maxf(a2.y, b2.y))
		for u in state.units:
			var reach := u.def.bound_radius_m
			# as for the tanks: clearly outside the box of the segment grown by the reach = out of reach (the other skips are pure too)
			if u.pos.x < seg_lo.x - reach - 0.01 or u.pos.x > seg_hi.x + reach + 0.01 \
					or u.pos.y < seg_lo.y - reach - 0.01 or u.pos.y > seg_hi.y + reach + 0.01:
				continue
			if not u.is_active() or u.is_structure() or (my_team >= 0 and u.team == my_team):
				continue   # structures are hit through their obstacle
			if Sweep.point_segment_distance(u.pos, a2, b2) > reach:
				continue
			var uh := unit_hit(u, a, b)
			if not uh.is_empty() and float(uh["t"]) < best_t:
				best_t = uh["t"]
				best_kind = "unit"
				best_unit = u.id
				best_face = uh["face"]
				best_h = uh["h"]
				best_point = uh["point"]
				best_id = ""
				best_tank = -1
	if b.y <= 0.0:
		var t_g := 0.0 if a.y <= 0.0 else a.y / (a.y - b.y)
		if t_g < best_t:
			best_t = t_g
			best_kind = "ground"
			best_id = ""
	if state != null:
		var t_exit := Sweep.rect_exit(a2, b2, state.map.bounds_min, state.map.bounds_max)
		if t_exit >= 0.0 and t_exit < best_t:
			best_t = t_exit
			best_kind = "bounds"
			best_id = ""
	var over_obstacle := false
	for tc in cleared:
		if best_kind == "" or tc < best_t:
			over_obstacle = true
	var out := {"kind": best_kind, "t": best_t if best_kind != "" else 1.0, "id": best_id, "tank": best_tank,
		"part": best_part, "face": best_face, "h": best_h, "overs": overs, "over_obstacle": over_obstacle,
		"point": best_point, "unit": best_unit}
	if best_kind != "tank" and best_kind != "unit":
		out["point"] = a.lerp(b, out["t"])
	return out


## Where a segment through a footprint (entered at [param t_in], left at [param t_out], fractions of the segment) first
## is **below** the height [param h_m] (strictly): `t_in` when it enters low, the height crossing when it comes down
## through the top inside the footprint, else -1 (it clears the obstacle). Heights `ha` -> `hb` along the segment.
static func entry_below(ha: float, hb: float, h_m: float, t_in: float, t_out: float) -> float:
	var limit := h_m - Armour.HEIGHT_EPS   # heights are 32-bit: "exactly at the height" clears to within 10 micrometres
	var h_in := ha + (hb - ha) * t_in
	if h_in < limit:
		return t_in
	var h_out := ha + (hb - ha) * t_out
	if h_out < limit:
		return clampf((limit - ha) / (hb - ha), t_in, t_out)
	return -1.0


## What the 3D segment `a -> b` hits of [param tank]: `{}` or `{t, part, face, h, point}` (see [method Armour.box_hit]).
## The hull volume spans 0 .. hull height (a box whose front / rear ends may lean back, `TankDef.hull_front_top_inset_m`),
## the turret box ring .. turret top (none for casemates); the first box entered decides the part, a tie goes to the hull.
static func tank_hit(tank: TankState, a: Vector3, b: Vector3) -> Dictionary:
	var def := tank.def
	var hit := Armour.box_hit(tank.hull_obb(), 0.0, def.hull_height_m, a, b, def.hull_front_inset_from_m,
			def.hull_front_top_inset_m, def.hull_rear_inset_from_m, def.hull_rear_top_inset_m)
	var part := "hull"
	if def.has_turret:
		var th := Armour.box_hit(tank.turret_obb(), def.turret_ring_height_m, def.turret_top_m(), a, b)
		if th["hit"] and (not hit["hit"] or float(th["t"]) < float(hit["t"])):
			hit = th
			part = "turret"
	if not hit["hit"]:
		return {}
	return {"t": hit["t"], "part": part, "face": hit["face"], "h": hit["h"], "point": hit["point"]}


## What the 3D segment `a -> b` hits of the wave vehicle [param u] (one box, 0 .. its height): `{}` or `{t, face, h, point}`
## (see [method Armour.box_hit]).
static func unit_hit(u: UnitState, a: Vector3, b: Vector3) -> Dictionary:
	var hit := Armour.box_hit(u.hull_obb(), 0.0, u.def.height_m, a, b)
	if not hit["hit"]:
		return {}
	return {"t": hit["t"], "face": hit["face"], "h": hit["h"], "point": hit["point"]}


static func _expire(shell: ShellState, state: MatchState, events: Array[SimEvent], r: Dictionary) -> void:
	events.append(SimEvent.new(state.tick, &"shell_expired", {
		"shell": shell.id, "owner": shell.owner, "reason": r["reason"], "obstacle": r["obstacle"],
		"point": SimEvent.vec(r["point"]), "hit_height": r["height"], "over": shell.over_ids.size(),
		"over_obstacle": shell.over_obstacle,
	}))


## Applies one hit; returns the target when this hit took it from alive to 0 hp (kill credit), else null.
static func _apply_hit(shell: ShellState, state: MatchState, rules: SimRules, events: Array[SimEvent],
		r: Dictionary) -> TankState:
	var by_unit := shell.owner_unit >= 0
	var shooter: TankState = null if by_unit else state.tanks[shell.owner]
	var target := state.tanks[r["target"]]
	if SpawnProtection.is_protected(target):   # B193: the shell ends on the protected tank, no damage and no draws
		var pp: Vector3 = r["point"]
		events.append(SimEvent.new(state.tick, &"shell_expired", {
			"shell": shell.id, "owner": shell.owner, "owner_unit": shell.owner_unit, "reason": "protected", "target": target.id,
			"obstacle": "", "point": SimEvent.vec(Vector2(pp.x, pp.z)), "hit_height": pp.y, "over": shell.over_ids.size(),
			"over_obstacle": shell.over_obstacle,
		}))
		return null
	var part: String = r["part"]
	var face: String = r["face"]
	var gun: GunDef = shell.gun if shell.gun != null else shooter.def.gun   # the gun it was fired with (a shell fired deployed keeps its numbers)
	var ar := rules.armour
	var pen := gun.pen_of(shell.ammo)
	if ar.pen_spread_frac > 0.0:
		pen *= 1.0 + state.rng.randf_range(-1.0, 1.0) * ar.pen_spread_frac
	var base_damage := gun.base_damage(shell.ammo) * shell.damage_mult   # a super wave vehicle hits harder (1.0 otherwise)
	if ar.damage_spread_frac > 0.0:
		base_damage *= 1.0 + state.rng.randf_range(-1.0, 1.0) * ar.damage_spread_frac
	var plate := target.def.plate(face)
	var res := Armour.resolve(pen, plate.x, plate.y, r["h"], base_damage, ar, face, shell.ammo)
	var damage: int = Abilities.modify_damage(target, str(res["result"]), int(res["damage"]))   # Brace scales partials
	var was_alive := target.hp > 0
	var hp_before := target.hp
	target.hp = maxi(target.hp - damage, 0)
	var p: Vector3 = r["point"]
	var hit_data := {
		"shell": shell.id, "owner": shell.owner, "target": target.id, "part": part, "face": face,
		"impact_deg": rad_to_deg(r["h"]), "theta_deg": rad_to_deg(res["theta"]),
		"effective_mm": res["effective_mm"], "pen": pen, "distance": r["distance"], "r": res["r"],
		"result": res["result"], "damage": damage, "hp": target.hp, "point": SimEvent.vec(Vector2(p.x, p.z)),
		"hit_height": p.y, "over": shell.over_ids.size(), "over_obstacle": shell.over_obstacle,
		"ammo": shell.ammo,
	}
	if by_unit:
		hit_data["owner_unit"] = shell.owner_unit
	events.append(SimEvent.new(state.tick, &"shell_hit", hit_data))
	Economy.on_hit(state, shooter, target, damage, events)   # match mode: assist record, a running repair kit stops
	if by_unit:
		# a unit shooter has no crew, combat timer or prepared shot: only the target's side of the bookkeeping
		target.last_combat_tick = state.tick
		if damage > 0 and Abilities.has_status(target, Abilities.STATUS_AMBUSH):
			Abilities.end_status(state, target, Abilities.STATUS_AMBUSH, "damaged", events)
	else:
		# abilities / crew: combat timers, ambush break, Vision Port Shot blinding; damage XP (the HP actually removed)
		Abilities.after_hit(state, shooter, target, shell, str(res["result"]), face, damage, target.hp > 0, events)
		# every hit of the phase lands on a tank that was alive at its start, so the assist record is order-independent
		Crew.on_damage(state, shooter, target, damage, hp_before - target.hp, events)
	if not was_alive or target.hp > 0:
		return null
	target.alive = false
	target.speed = 0.0
	target.killed_by = shell.owner
	target.killed_by_unit = shell.owner_unit
	var kill_data := {"tank": target.id, "by": shell.owner, "point": SimEvent.vec(Vector2(p.x, p.z))}
	if by_unit:
		kill_data["by_unit"] = shell.owner_unit
	events.append(SimEvent.new(state.tick, &"tank_destroyed", kill_data))
	Abilities.on_death(state, target, events)
	return target


## The team of the shooter of [param shell] (tank or unit).
static func shooter_team(shell: ShellState, state: MatchState) -> int:
	return shell.owner_team if shell.owner_unit >= 0 else state.tanks[shell.owner].team


## The gun of the shooter of [param shell] (tank or unit).
static func shooter_gun(shell: ShellState, state: MatchState) -> GunDef:
	return shell.gun if shell.gun != null else state.tanks[shell.owner].def.gun


## One hit on a wave vehicle (a unit hit of the sweep). Same armour resolution as a tank (flat plates, no slope), the same
## pen / damage spread draws. A kill goes to [method Units.destroy].
static func _apply_unit_hit(shell: ShellState, state: MatchState, rules: SimRules, events: Array[SimEvent],
		r: Dictionary) -> void:
	var u := state.unit(int(r["unit"]))
	if u == null:
		return
	_damage_unit(shell, u, state, rules, events, str(r["face"]), float(r["h"]), r["point"], float(r["distance"]), "hull")


## Damage of [param shell] to the unit or structure [param u] on [param face] at the impact angle [param h_rad]
## (the shared body of vehicle and structure hits); emits `shell_hit` and, on the killing hit, `unit_destroyed` (and for an HQ
## `hq_destroyed` + `match_ended`).
static func _damage_unit(shell: ShellState, u: UnitState, state: MatchState, rules: SimRules, events: Array[SimEvent],
		face: String, h_rad: float, point: Vector3, distance: float, part: String) -> void:
	var ar := rules.armour
	var gun := shooter_gun(shell, state)
	var pen := gun.pen_of(shell.ammo)
	if ar.pen_spread_frac > 0.0:
		pen *= 1.0 + state.rng.randf_range(-1.0, 1.0) * ar.pen_spread_frac
	var base_damage := gun.base_damage(shell.ammo) * shell.damage_mult   # a super wave vehicle hits harder (1.0 otherwise)
	if ar.damage_spread_frac > 0.0:
		base_damage *= 1.0 + state.rng.randf_range(-1.0, 1.0) * ar.damage_spread_frac
	var res := Armour.resolve(pen, u.def.plate_mm(face), 0.0, h_rad, base_damage, ar, face, shell.ammo)
	var damage := int(res["damage"])
	var was_alive := u.hp > 0
	u.hp = maxi(u.hp - damage, 0)
	var hit_data := {
		"shell": shell.id, "owner": shell.owner, "target": -1, "unit": u.id, "part": part, "face": face,
		"impact_deg": rad_to_deg(h_rad), "theta_deg": rad_to_deg(res["theta"]),
		"effective_mm": res["effective_mm"], "pen": pen, "distance": distance, "r": res["r"],
		"result": res["result"], "damage": damage, "hp": u.hp, "point": SimEvent.vec(Vector2(point.x, point.z)),
		"hit_height": point.y, "over": shell.over_ids.size(), "over_obstacle": shell.over_obstacle,
		"ammo": shell.ammo,
	}
	if shell.owner_unit >= 0:
		hit_data["owner_unit"] = shell.owner_unit
	events.append(SimEvent.new(state.tick, &"shell_hit", hit_data))
	if shell.owner >= 0:
		state.tanks[shell.owner].last_combat_tick = state.tick
	if was_alive and u.hp == 0:
		Units.destroy(state, u, shell.owner, shell.owner_unit, Vector2(point.x, point.z), events)


## A shell that expired on a map obstacle: when the obstacle is a living enemy structure, the structure takes the hit (square
## impact on its flat plate) and no `shell_expired` follows. A structure that was alive when the shell phase began takes every hit of
## the tick (hp clamps at 0, one `unit_destroyed`); only one destroyed in an earlier tick just stops the shell. [param dead_at_start]:
## ids of the structures destroyed before this phase. Returns true when the hit was applied. A HQ behind a closed gate
## ([method Depots.hq_damageable]) takes nothing: `hq_immune` is sent and the shell expires as usual (false).
static func _structure_hit(shell: ShellState, state: MatchState, rules: SimRules, events: Array[SimEvent],
		r: Dictionary, dead_at_start: Dictionary) -> bool:
	if r["reason"] != "obstacle" or not state.match_mode:
		return false
	var u := state.structure_of_obstacle(str(r["obstacle"]))
	if u == null or dead_at_start.has(u.id) or u.team == shooter_team(shell, state):
		return false
	var p: Vector2 = r["point"]
	if u.def.kind == UnitDef.KIND_HQ and not Depots.hq_damageable(state, u.team):
		events.append(SimEvent.new(state.tick, &"hq_immune", {"unit": u.id, "team": u.team, "shell": shell.id,
				"owner": shell.owner, "owner_unit": shell.owner_unit, "point": SimEvent.vec(p)}))
		return false
	_damage_unit(shell, u, state, rules, events, "front", 0.0, Vector3(p.x, float(r["height"]), p.y),
			float(r["distance"]), "structure")
	return true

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
## order: obstacles (map order), wrecks (list order, not the shooter's own), alive tanks except the shooter (by id), the
## ground, the map bounds.
## - an obstacle (`low` or `high`, any with a `height_m`) or a wreck is hit when the shell is **below its height**
##   (strictly: exactly at the height clears it, to within [constant Armour.HEIGHT_EPS]) at a point inside its footprint: entering from the side, or coming
##   down through its top. A shell above it flies on and remembers it (`ShellState.over_obstacle`). `shell_expired`
##   reason `obstacle` (a `high` obstacle or a wreck) or `low_cover` (a `low` obstacle).
## - a tank: the hull box (0 .. hull height) and the turret box (ring .. turret top; casemates have none), each a
##   closed box. The first box the segment enters decides the part (a tie goes to the hull); [method Armour.box_hit]
##   gives the face: front / side / rear by the entered side (turret faces follow the turret yaw, the hull's the hull
##   heading), or **roof** when the segment comes down through the top. A segment that crosses a tank's footprint
##   without entering a box has passed over it (`ShellState.over_ids`) and flies on.
## - the ground: height 0 ends the shell (`shell_expired` reason `ground`).
## - the map bounds: leaving them ends the shell (`bounds`).
## Every hit stops the shell (ricochets too). A shell at the end of its range expires (`range`).
##
## **Simultaneous resolution.** All shells of a tick are first swept against the state at the start of the shell
## phase (alive tanks, wrecks as they were; hit points are not touched). Then the results are applied in shell id
## order: every hit counts, even on a tank another shell of this tick already took to 0 (hp clamps at 0); the kill
## credit (`tank_destroyed.by`) goes to the owner of the first shell, in id order, that takes hp to 0; wrecks of the
## tanks killed this tick appear after the phase, then kill and assist XP is paid (every enemy that damaged the victim,
## also with a later shell of the same tick, gets its assist, so the result does not depend on the shell order; damage XP
## is for the HP actually removed). Abilities hook into each hit ([Abilities]): Brace scales the damage of
## `partial` hits, ambush breaks on damage, a prepared Vision Port Shot blinds on a pen / partial front hit, a kill clears the
## target's statuses. A shooter's own wreck is still ignored by its shells: a casemate
## muzzle can start inside its own hull box, so a shell could otherwise hit the wreck of its owner the next tick.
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
	for r in results:
		var shell: ShellState = r["shell"]
		if r["kind"] == "expire":
			_expire(shell, state, events, r)
		else:
			var target := _apply_hit(shell, state, rules, events, r)
			if target != null:
				killed.append(target)
	var expires := state.tick + rules.wreck_lifetime_ticks if rules.wreck_lifetime_ticks > 0 else -1
	for t in killed:
		state.wrecks.append(WreckState.from_tank(t, expires))
		# kill and assist XP after the whole phase: every damager of this tick counts, whatever the shell order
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
## Updates the flight (position, ticks, over flags). Reads tanks and wrecks only.
static func _advance(shell: ShellState, state: MatchState, rules: SimRules) -> Dictionary:
	var shooter := state.tanks[shell.owner]
	var gun := shooter.def.gun
	var seg := segment_times(shell.speed, gun.max_range_m, shell.ticks, rules.dt)
	var t0 := float(shell.ticks) * rules.dt
	var a := Ballistics.point_at(shell.origin, shell.origin_h, shell.dir, shell.speed, shell.vz, shell.gravity, t0)
	var b := Ballistics.point_at(shell.origin, shell.origin_h, shell.dir, shell.speed, shell.vz, shell.gravity,
			t0 + float(seg["dt"]))
	shell.prev_pos = Vector2(a.x, a.z)
	shell.prev_height = a.y
	var r := sweep(state, shell.owner, a, b, shell.over_ids)
	for o: Dictionary in r["overs"]:
		if float(o["t"]) < (float(r["t"]) if r["kind"] != "" else INF) and not shell.over_ids.has(int(o["id"])):
			shell.over_ids.append(int(o["id"]))
	if r["over_obstacle"]:
		shell.over_obstacle = true
	var travelled0: float = shell.speed * t0
	match r["kind"]:
		"obstacle", "low_cover", "ground", "bounds":
			var p: Vector3 = r["point"]
			return {"kind": "expire", "shell": shell, "reason": r["kind"], "obstacle": r["id"],
				"point": Vector2(p.x, p.z), "height": p.y}
		"tank":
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
## - `kind`: `""` nothing hit, `obstacle`, `low_cover`, `tank`, `ground`, `bounds`; `t` 0..1 along the segment
##   (meaningless for `""`), `point` the hit point (Vector3);
## - `id`: the obstacle or wreck id (`""` otherwise); `tank`, `part`, `face`, `h` for a tank hit (`h` the impact angle,
##   see [method Armour.box_hit]);
## - `overs`: tanks whose footprint the segment crossed without entering a box, `[{id, t}]` (t = footprint entry; the
##   caller keeps those before the hit); `over_obstacle`: the segment crossed an obstacle or wreck footprint above it
##   before the hit point.
static func sweep(state: MatchState, owner: int, a: Vector3, b: Vector3, over_skip: Array[int]) -> Dictionary:
	var best_t := INF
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
		for ob in state.map.obstacles:
			var p := ob.poly
			if p.max_pt.x < seg_min.x or p.min_pt.x > seg_max.x or p.max_pt.y < seg_min.y or p.min_pt.y > seg_max.y:
				continue
			var r := Sweep.segment_vs_poly(a2, b2, p)
			if not r["hit"]:
				continue
			var t := entry_below(a.y, b.y, ob.height_m, r["t_in"], r["t_out"])
			if t < 0.0:
				cleared.append(r["t_in"])
			elif t < best_t:
				best_t = t
				best_kind = "obstacle" if ob.high else "low_cover"
				best_id = ob.id
		for w in state.wrecks:
			if w.tank_id == owner:
				continue
			var p := w.poly
			if p.max_pt.x < seg_min.x or p.min_pt.x > seg_max.x or p.max_pt.y < seg_min.y or p.min_pt.y > seg_max.y:
				continue
			var r := Sweep.segment_vs_poly(a2, b2, p)
			if not r["hit"]:
				continue
			var t := entry_below(a.y, b.y, w.height_m, r["t_in"], r["t_out"])
			if t < 0.0:
				cleared.append(r["t_in"])
			elif t < best_t:
				best_t = t
				best_kind = "obstacle"
				best_id = w.id
		for tank in state.tanks:
			if tank.id == owner or not tank.alive:
				continue
			if Sweep.point_segment_distance(tank.pos, a2, b2) > tank.def.bound_radius_m:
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
		"point": best_point}
	if best_kind != "tank":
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


## The ADR 0014 low-cover rule in one place: a hull entered after [param entry_d] metres of flight is hidden by a low
## obstacle the path left after [param exit_d] metres (negative = never left one) when the gap is at most
## [param cover_m] (`shells.low_cover_m`, inclusive). Used by [method ShellAim.hull_down] and the bots (hull-down
## detection: the aimed point and the bots' cover decisions; the shell flight itself is the 3D test above).
static func low_cover_hides(entry_d: float, exit_d: float, cover_m: float) -> bool:
	return exit_d >= 0.0 and entry_d - exit_d <= cover_m


## True when a hull hit at [param entry] by a shell flying from [param from] would be stopped by one of the low
## obstacles [param lows]: the straight path crosses a polygon and leaves it at most [param cover_m] of flight before
## the entry point ([method low_cover_hides]). Hull-down detection only ([method ShellAim.hull_down], the bots).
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


static func _expire(shell: ShellState, state: MatchState, events: Array[SimEvent], r: Dictionary) -> void:
	events.append(SimEvent.new(state.tick, &"shell_expired", {
		"shell": shell.id, "owner": shell.owner, "reason": r["reason"], "obstacle": r["obstacle"],
		"point": SimEvent.vec(r["point"]), "hit_height": r["height"], "over": shell.over_ids.size(),
		"over_obstacle": shell.over_obstacle, "hull_down": shell.aim_hull_down,
	}))


## Applies one hit; returns the target when this hit took it from alive to 0 hp (kill credit), else null.
static func _apply_hit(shell: ShellState, state: MatchState, rules: SimRules, events: Array[SimEvent],
		r: Dictionary) -> TankState:
	var shooter := state.tanks[shell.owner]
	var target := state.tanks[r["target"]]
	var part: String = r["part"]
	var face: String = r["face"]
	var gun := shooter.def.gun
	var ar := rules.armour
	var pen := gun.pen_at(r["distance"], shell.ammo)
	if ar.pen_spread_frac > 0.0:
		pen *= 1.0 + state.rng.randf_range(-1.0, 1.0) * ar.pen_spread_frac
	var base_damage := gun.base_damage(shell.ammo)
	if ar.damage_spread_frac > 0.0:
		base_damage *= 1.0 + state.rng.randf_range(-1.0, 1.0) * ar.damage_spread_frac
	var plate := target.def.plate(face)
	var res := Armour.resolve(pen, plate.x, plate.y, r["h"], base_damage, ar, face, shell.ammo)
	var damage: int = Abilities.modify_damage(target, str(res["result"]), int(res["damage"]))   # Brace scales partials
	var was_alive := target.hp > 0
	var hp_before := target.hp
	target.hp = maxi(target.hp - damage, 0)
	var p: Vector3 = r["point"]
	events.append(SimEvent.new(state.tick, &"shell_hit", {
		"shell": shell.id, "owner": shell.owner, "target": target.id, "part": part, "face": face,
		"impact_deg": rad_to_deg(r["h"]), "theta_deg": rad_to_deg(res["theta"]),
		"effective_mm": res["effective_mm"], "pen": pen, "distance": r["distance"], "r": res["r"],
		"result": res["result"], "damage": damage, "hp": target.hp, "point": SimEvent.vec(Vector2(p.x, p.z)),
		"hit_height": p.y, "over": shell.over_ids.size(), "over_obstacle": shell.over_obstacle,
		"hull_down": shell.aim_hull_down, "ammo": shell.ammo,
	}))
	# abilities / crew: combat timers, ambush break, Vision Port Shot blinding; damage XP (the HP actually removed)
	Abilities.after_hit(state, shooter, target, shell, str(res["result"]), face, damage, target.hp > 0, events)
	# every hit of the phase lands on a tank that was alive at its start, so the assist record is order-independent
	Crew.on_damage(state, shooter, target, damage, hp_before - target.hp, events)
	if not was_alive or target.hp > 0:
		return null
	target.alive = false
	target.speed = 0.0
	target.killed_by = shell.owner
	events.append(SimEvent.new(state.tick, &"tank_destroyed", {
		"tank": target.id, "by": shell.owner, "point": SimEvent.vec(Vector2(p.x, p.z)),
	}))
	Abilities.on_death(state, target, events)
	return target

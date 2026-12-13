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
## **Splash** (artillery mode, ADR 0051, design/specs/artillery.md "Splash"): a shell whose gun has `splash_radius_m` > 0 (the HE shell of a
## **deployed** howitzer; `ShellState.gun` carries the gun of the shot) also blasts every enemy within that radius of where it ended (ground,
## obstacle, tank, unit, structure or the range end; not the map bounds), except the target it hit directly. Each takes the shell's damage x
## `splash_damage_frac` x `(1 - d / radius)` as an HE hit on its roof plate through the same [method _hit_tank] path as a direct hit
## (`splash_hit` events); no friendly splash, no line of sight, smoke shells never splash.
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
## is for the HP actually removed). Abilities hook into each hit ([Abilities]): Brace adds ricochet points
## (before the armour result), ambush breaks on damage, a prepared Vision Port Shot blinds on a pen / partial front hit, a kill clears the
## target's statuses.
##
## **Spawn protection** (B193, [SpawnProtection]): a shell that reaches a spawn protected tank (a hit result of the sweep) is absorbed:
## `shell_expired` reason `protected` (with `target`), no `shell_hit`, no damage, no armour draws, no blinding, no assist, no combat timer.
##
## **Spread knobs** (`rules/armour.json` `pen_spread_frac`, `damage_spread_frac`; 0 = off, no draw): while applying a
## hit, penetration is scaled by `1 + uniform(-f, f)` then the damage base by `1 + uniform(-f, f)`, two draws from the
## match rng in that order (only for a non-zero knob), after all draws of the shots. The face multiplier is applied
## after the damage draw (inside [method Armour.resolve]).
##
## **Ricochet chance** (ADR 0050, `rules/armour.json` `ricochet_chance_*`): one more conditional draw per direct hit on a tank, after the two spread
## draws, only when the chance is above 0 (see [method _hit_tank]); splash, wave units and structures never draw.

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
	var alive_at_start: Dictionary = {}   # tank ids alive when the phase began: a splash reaches them even after another shell killed them (built only when a shell splashes)
	for r in results:
		if _splashes(r["shell"]):
			for t in state.tanks:
				if t.alive:
					alive_at_start[t.id] = true
			break
	for r in results:
		var shell: ShellState = r["shell"]
		var splash_at := Vector3.INF   # where a splash shell ended (x, height, z); INF = it did not end in an impact
		var skip_tank := -1   # the target the shell hit directly: it takes the direct hit, no splash on top
		var skip_unit := -1
		if r["kind"] == "expire":
			if not _structure_hit(shell, state, rules, events, r, dead_structures):
				_expire(shell, state, events, r)
				if r["reason"] == "obstacle" and not state.scenery_hp.is_empty():   # destructible scenery takes the damage of a shell that stopped on it
					Scenery.on_shell_stop(state, shell, str(r["obstacle"]), r["point"], events)
			if r["reason"] != "bounds":   # leaving the map is no impact
				var ep: Vector2 = r["point"]
				splash_at = Vector3(ep.x, float(r["height"]), ep.y)
				if r["reason"] == "obstacle" and state.match_mode:
					var st := state.structure_of_obstacle(str(r["obstacle"]))
					if st != null:
						skip_unit = st.id   # an enemy structure took (or refused: closed HQ gate) the hit itself
		elif r["kind"] == "smoke":
			_expire(shell, state, events, r)   # `shell_expired` reason `smoke`, then the cloud
			Abilities.land_smoke_shell(state, shell, r["point"], events)
		elif r["kind"] == "unit":
			_apply_unit_hit(shell, state, rules, events, r)
			splash_at = r["point"]
			skip_unit = int(r["unit"])
		else:
			var target := _apply_hit(shell, state, rules, events, r)
			if target != null:
				killed.append(target)
			splash_at = r["point"]
			skip_tank = int(r["target"])
		if splash_at != Vector3.INF and _splashes(shell):
			_splash(shell, state, rules, events, splash_at, skip_tank, skip_unit, alive_at_start, dead_structures, killed)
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


## Applies one direct hit; returns the target when this hit took it from alive to 0 hp (kill credit), else null.
static func _apply_hit(shell: ShellState, state: MatchState, rules: SimRules, events: Array[SimEvent],
		r: Dictionary) -> TankState:
	return _hit_tank(shell, state, rules, events, state.tanks[r["target"]], str(r["part"]), str(r["face"]), float(r["h"]),
			r["point"], float(r["distance"]))


## **The one damage path onto a tank** (a direct hit and a splash share it, so no gate exists twice): spawn protection, the armour
## resolution, hit points, the event, [method Economy.on_hit] (assists, a running repair kit),
## ambush break / combat timers ([method Abilities.after_hit]), crew damage XP, and on the killing hit the kill credit, `tank_destroyed` and
## [method Abilities.on_death]. Returns the target when this hit took it from alive to 0 hp, else null.
## - **Direct** ([param splash_scale] < 0): `shell_hit`; the pen and damage spread draws of the match rng (when the knobs are on);
##   a spawn protected target absorbs the shell (`shell_expired` reason `protected`, no draws). Then, **only when** [method Armour.hit_ricochet_chance]
##   is above 0 (an AP / HEAT front hit that did not already bounce, the ricochet chance rule, ADR 0050), **one more draw**: `rng.randf() < chance` turns the
##   result into a `ricochet` (damage `roundi(base_damage * ricochet_damage_mult * face_mult)`, 0 today). `shell_hit` carries `ricochet_chance` (the chance that
##   applied, 0.0 when none) and, on a ricochet, `cause`: `geometric` (the impact angle, decided by [method Armour.resolve] first) or `chance` (the draw).
## - **Splash** ([param splash_scale] >= 0, the share of the shell's base damage, see [method _splash]): `splash_hit` instead, **no rng draw**,
##   the plate and angle given by the caller (roof, 0); a protected target takes nothing and nothing is sent; a splash that does 0 damage
##   (rounded, after the damage_taken stat item) is dropped without event or bookkeeping.
## [param point] = impact point (x, height, z); [param distance] = flight distance (direct) or distance from the impact to the target (splash).
static func _hit_tank(shell: ShellState, state: MatchState, rules: SimRules, events: Array[SimEvent], target: TankState,
		part: String, face: String, h_rad: float, point: Vector3, distance: float, splash_scale: float = -1.0) -> TankState:
	var splash := splash_scale >= 0.0
	var by_unit := shell.owner_unit >= 0
	var shooter: TankState = null if by_unit else state.tanks[shell.owner]
	if SpawnProtection.is_protected(target):   # B193: the shell ends on the protected tank, no damage and no draws
		if splash:
			return null
		events.append(SimEvent.new(state.tick, &"shell_expired", {
			"shell": shell.id, "owner": shell.owner, "owner_unit": shell.owner_unit, "reason": "protected", "target": target.id,
			"obstacle": "", "point": SimEvent.vec(Vector2(point.x, point.z)), "hit_height": point.y, "over": shell.over_ids.size(),
			"over_obstacle": shell.over_obstacle,
		}))
		return null
	var gun := shooter_gun(shell, state)   # the gun it was fired with (a shell fired deployed keeps its numbers)
	var ar := rules.armour
	var pen := gun.pen_of(shell.ammo) * shell.pen_mult   # a stepped structure's shell penetrates more (1.0 otherwise)
	if not splash and ar.pen_spread_frac > 0.0:
		pen *= 1.0 + state.rng.randf_range(-1.0, 1.0) * ar.pen_spread_frac
	var base_damage := gun.base_damage(shell.ammo) * shell.damage_mult   # a super wave vehicle hits harder (1.0 otherwise)
	if splash:
		base_damage *= splash_scale
	elif ar.damage_spread_frac > 0.0:
		base_damage *= 1.0 + state.rng.randf_range(-1.0, 1.0) * ar.damage_spread_frac
	var plate := target.def.plate(face)
	var kind := gun.kind_of(shell.ammo)   # the shell carries the round id, the armour rule keys on its kind
	var res := Armour.resolve(pen, plate.x, plate.y, h_rad, base_damage, ar, face, kind)
	var ricochet_chance := 0.0   # ricochet chance (ADR 0050): a direct front hit of AP / HEAT that did not already bounce geometrically
	var ricochet_cause := "geometric" if str(res["result"]) == "ricochet" else ""
	if not splash:
		ricochet_chance = Armour.hit_ricochet_chance(res, pen, face, h_rad, kind, Armour.own_ricochet(target.def, ar, target.mods.ricochet_add),
				gun.ricochet_optics, ar)
		if ricochet_chance > 0.0 and state.rng.randf() < ricochet_chance:   # the one conditional draw, after the spread draws and the resolve; none at chance 0
			res["result"] = "ricochet"
			res["damage"] = roundi(base_damage * ar.ricochet_damage_mult * float(res["face_mult"]))
			ricochet_cause = "chance"
	var damage: int = int(res["damage"])
	if target.def.damage_taken_mult != 1.0:   # stat item `damage_taken` (ADR 0040): after the armour result and the face multiplier
		damage = roundi(float(damage) * target.def.damage_taken_mult)
	if splash and damage <= 0:
		return null
	var was_alive := target.hp > 0
	var hp_before := target.hp
	target.hp = maxi(target.hp - damage, 0)
	var hit_data: Dictionary
	if splash:
		hit_data = {
			"shell": shell.id, "owner": shell.owner, "target": target.id, "unit": -1, "target_kind": "tank", "part": part,
			"face": face, "distance": distance, "result": res["result"], "damage": damage, "hp": target.hp,
			"point": SimEvent.vec(Vector2(point.x, point.z)), "hit_height": point.y, "ammo": shell.ammo,
		}
	else:
		hit_data = {
			"shell": shell.id, "owner": shell.owner, "target": target.id, "part": part, "face": face,
			"impact_deg": rad_to_deg(h_rad), "theta_deg": rad_to_deg(res["theta"]),
			"effective_mm": res["effective_mm"], "pen": pen, "distance": distance, "r": res["r"],
			"result": res["result"], "damage": damage, "hp": target.hp, "point": SimEvent.vec(Vector2(point.x, point.z)),
			"hit_height": point.y, "over": shell.over_ids.size(), "over_obstacle": shell.over_obstacle,
			"ammo": shell.ammo, "ricochet_chance": ricochet_chance,
		}
		if str(res["result"]) == "ricochet":
			hit_data["cause"] = ricochet_cause
	if by_unit:
		hit_data["owner_unit"] = shell.owner_unit
	events.append(SimEvent.new(state.tick, &"splash_hit" if splash else &"shell_hit", hit_data))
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
	var kill_data := {"tank": target.id, "by": shell.owner, "point": SimEvent.vec(Vector2(point.x, point.z))}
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
## (the shared body of vehicle and structure hits, direct and splash); emits `shell_hit` (or `splash_hit`) and, on the killing hit,
## `unit_destroyed` (and for an HQ `hq_destroyed` + `match_ended`). [param splash_scale] >= 0 makes it a splash (the share of the base
## damage, no spread draws, 0 damage dropped without event, [param distance] = from the impact; see [method _hit_tank]).
static func _damage_unit(shell: ShellState, u: UnitState, state: MatchState, rules: SimRules, events: Array[SimEvent],
		face: String, h_rad: float, point: Vector3, distance: float, part: String, splash_scale: float = -1.0) -> void:
	var splash := splash_scale >= 0.0
	var ar := rules.armour
	var gun := shooter_gun(shell, state)
	var pen := gun.pen_of(shell.ammo) * shell.pen_mult
	if not splash and ar.pen_spread_frac > 0.0:
		pen *= 1.0 + state.rng.randf_range(-1.0, 1.0) * ar.pen_spread_frac
	var base_damage := gun.base_damage(shell.ammo) * shell.damage_mult   # a super wave vehicle hits harder (1.0 otherwise)
	if shell.owner >= 0:
		if u.def.tank_damage_mult != 1.0:   # a tank's shell (direct or howitzer splash) on a structure with `tank_damage_mult`
			base_damage *= u.def.tank_damage_mult
	elif shell.structure_damage_mult != 1.0 and u.is_structure():   # a unit's shell (direct or splash) on a structure: the shooter's factor, never both (ADR 0063)
		base_damage *= shell.structure_damage_mult
	if splash:
		base_damage *= splash_scale
	elif ar.damage_spread_frac > 0.0:
		base_damage *= 1.0 + state.rng.randf_range(-1.0, 1.0) * ar.damage_spread_frac
	var res := Armour.resolve(pen, u.def.plate_mm(face), 0.0, h_rad, base_damage, ar, face, gun.kind_of(shell.ammo))
	var damage := int(res["damage"])
	if splash and damage <= 0:
		return
	var was_alive := u.hp > 0
	u.hp = maxi(u.hp - damage, 0)
	var hit_data: Dictionary
	if splash:
		hit_data = {
			"shell": shell.id, "owner": shell.owner, "target": -1, "unit": u.id,
			"target_kind": "structure" if u.is_structure() else "unit", "part": part, "face": face, "distance": distance,
			"result": res["result"], "damage": damage, "hp": u.hp, "point": SimEvent.vec(Vector2(point.x, point.z)),
			"hit_height": point.y, "ammo": shell.ammo,
		}
	else:
		hit_data = {
			"shell": shell.id, "owner": shell.owner, "target": -1, "unit": u.id, "part": part, "face": face,
			"impact_deg": rad_to_deg(h_rad), "theta_deg": rad_to_deg(res["theta"]),
			"effective_mm": res["effective_mm"], "pen": pen, "distance": distance, "r": res["r"],
			"result": res["result"], "damage": damage, "hp": u.hp, "point": SimEvent.vec(Vector2(point.x, point.z)),
			"hit_height": point.y, "over": shell.over_ids.size(), "over_obstacle": shell.over_obstacle,
			"ammo": shell.ammo, "ricochet_chance": 0.0,   # wave units and structures have no class: no chance, no draw
		}
		if str(res["result"]) == "ricochet":
			hit_data["cause"] = "geometric"
	if shell.owner_unit >= 0:
		hit_data["owner_unit"] = shell.owner_unit
	events.append(SimEvent.new(state.tick, &"splash_hit" if splash else &"shell_hit", hit_data))
	if shell.owner >= 0:
		state.tanks[shell.owner].last_combat_tick = state.tick
	if was_alive and u.hp == 0:
		Units.destroy(state, u, shell.owner, shell.owner_unit, Vector2(point.x, point.z), events)


## True for a shell whose gun has a blast radius (a deployed howitzer shot, ADR 0051) **and whose round is of kind `he`**: only those splash. A mobile
## howitzer's shell (`splash_radius_m` 0), a smoke shell, every shell without a gun and a non-HE round (HEAT, AP) never do; such a round still makes its
## direct hit with its own kind.
static func _splashes(shell: ShellState) -> bool:
	return shell.smoke == "" and shell.gun != null and shell.gun.splash_radius_m > 0.0 and shell.gun.kind_of(shell.ammo) == "he"


## Splash of [param shell] where it ended ([param impact] = x, height, z; ground, obstacle, tank, unit, structure or the range end), see
## design/specs/artillery.md "Splash". Every **enemy** of the shooter's team within `splash_radius_m` of the impact takes it, **except**
## the target the shell hit directly ([param skip_tank] / [param skip_unit]); no friendly splash. Order: tanks in id order, then wave units
## and structures in id order. The distance is on the **ground plane** (the height of the impact is ignored: a shell bursting on a roof
## still blasts the ground around it) from the impact to the **nearest point of the target's footprint** (the hull box, or a structure's
## obstacle polygon; 0 inside it), so a big target is hit by what bursts beside it. No line of sight: a blast is not stopped by a house.
## Damage on a tank: an HE hit on the **roof plate** at angle 0 ([method _hit_tank]) with the shell's damage x `splash_damage_frac` x
## `(1 - d / radius)`; at d >= radius nothing. A wave vehicle takes it on its roof plate, a structure on its flat front plate like a direct
## hit. Everything goes through the same gates as a direct hit. [param alive_at_start]: tank ids alive when the shell phase began (they are
## hit even when an earlier shell of the tick killed them: simultaneous resolution); [param dead_at_start]: structures destroyed before it.
## A tank this kills is appended to [param killed] (wreck and kill XP after the phase).
static func _splash(shell: ShellState, state: MatchState, rules: SimRules, events: Array[SimEvent], impact: Vector3,
		skip_tank: int, skip_unit: int, alive_at_start: Dictionary, dead_at_start: Dictionary, killed: Array[TankState]) -> void:
	var gun := shell.gun
	var radius := gun.splash_radius_m
	var ground := Vector2(impact.x, impact.z)
	var team := shooter_team(shell, state)
	for t in state.tanks:
		if t.team == team or t.id == skip_tank or not alive_at_start.has(t.id):
			continue
		if t.pos.distance_to(ground) - t.def.bound_radius_m >= radius:
			continue   # clearly out of reach: the box is no nearer than its bounding circle
		var d := Sweep.point_poly_distance(ground, t.hull_obb().to_poly())
		if d >= radius:
			continue
		var scale := gun.splash_damage_frac * (1.0 - d / radius)
		var dead := _hit_tank(shell, state, rules, events, t, "hull", "roof", 0.0, impact, d, scale)
		if dead != null:
			killed.append(dead)
	for u in state.units:
		if u.team == team or u.id == skip_unit:
			continue
		var d := INF
		var face := "front"
		var part := "structure"
		if u.is_structure():
			if dead_at_start.has(u.id) or (u.def.kind == UnitDef.KIND_HQ and not Depots.hq_damageable(state, u.team)):
				continue   # rubble, or an HQ behind its closed gate
			d = Sweep.point_poly_distance(ground, u.own_poly) if u.own_poly != null else u.pos.distance_to(ground)
		else:
			if not (u.is_active() or (not u.alive and u.death_tick == state.tick)):
				continue
			face = "roof"
			part = "hull"
			if u.pos.distance_to(ground) - u.def.bound_radius_m >= radius:
				continue
			d = Sweep.point_poly_distance(ground, u.hull_obb().to_poly())
		if d >= radius:
			continue
		_damage_unit(shell, u, state, rules, events, face, 0.0, impact, d, part, gun.splash_damage_frac * (1.0 - d / radius))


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

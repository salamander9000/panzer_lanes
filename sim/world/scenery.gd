class_name Scenery
extends RefCounted
## Destructible scenery rules (design/specs/destructible_scenery.md): lone trees yield to a tank hull and to a shell that stops on them, wall spans and houses
## take shell damage and break. Stateless; the state is `MatchState.scenery_hp` / `scenery_broken` (per match; the frozen map data is never changed, the
## match's own [MapDef] is: [method MapDef.break_obstacle]).
##
## Only an obstacle with a `breakable` object in the map data takes part; a map without one has no scenery state, no rules lookup and no extra work.
## **Damage** = the damage of a shell that stops on the obstacle (`shell_expired` reason `obstacle`: it was lower than the obstacle's height inside its
## footprint), any shooter: gun damage x round multiplier x the shooter's damage multiplier, x `he_mult` for an HE round. No random draw, no armour. Splash
## never damages scenery. At 0 hp the obstacle breaks (once). **Contact:** a tank hull that overlaps a tree breaks it (tank id order, obstacle map order) and
## is not pushed, slowed or counted as a `collision`.
## A wave vehicle's hull breaks a tree the same way (its hull is let into a tree: [method Collision.unit_hull_clear] ignores a standing tree), cause `contact`,
## `by` -1, `by_unit` the unit id. Several shells breaking one obstacle on the same tick: the lowest shell id takes the hit points to 0 and gets the event.
## Event `scenery_broken` `{id, kind, cause: "shell" | "contact" | "debug", by (tank id, -1 for a unit shooter or a unit hull), by_unit (unit id, only for a unit shot or a unit hull), pos: [x, z]
## (the obstacle's centre), dir_deg (heading in degrees, 0 = north, clockwise: the way the shell flew or the hull moved), point: [x, z] (shell: where it
## stopped; contact: the hull's position), remnants: [obstacle ids that now stand there], also? (the other hulls that took part this tick: `[{by, by_unit?, impact_mps, speed_keep, cause}]`)}`.
##
## **Round 3 (ADR 0070, design/specs/destructible_scenery.md "Round 3")**: an obstacle with a crush class ([CrushClass]) is flattened by hull **momentum** ([method resolve_ram]):
## at the first tick of a contact the hull's approach speed `v_n` into the obstacle and the tank's `weight_t` x `(1 + crush)` decide: solid, chip (shared hit points) or break with a
## speed keep. A crush tree stays in the map's obstacle list and is flagged ([method MapDef.break_tree]); every other obstacle is removed as before. `scenery_broken` gains
## `crush`, `impact_mps` and `speed_keep` (cause `ram` for a momentum break, `contact` for a yield class, a wave vehicle or a tree without class); `scenery_damaged` is new.


## Hit points at or below this (float noise of summed fractional damage) count as 0.
const HP_EPS: float = 1.0e-6


## Sets up the scenery state of a freshly built match: the rules from [param db] (`rules/scenery.json`), the full hit points of every breakable obstacle and
## the tree contact flags. Does nothing for a map without a breakable obstacle; a map **with** one but no `rules/scenery.json` is a data error that
## [DataDB] already rejects: it fails loudly here too (`push_error`, and an assert in a debug build) instead of running with undestroyable scenery.
static func setup(state: MatchState, db: DataDB) -> void:
	var rules: SceneryRules = null
	for ob in state.map.obstacles:
		if ob.breakable_kind == &"":
			continue
		if rules == null:
			if not db.has_rules("scenery"):
				push_error("Scenery.setup: map '%s' has breakable obstacles but the data has no rules/scenery.json" % state.map.id)
				assert(false, "breakable obstacles need rules/scenery.json")
				return
			rules = SceneryRules.from_dict(db.rules("scenery"))
			state.scenery_rules = rules
		state.scenery_hp[ob.id] = rules.hp_of(ob.breakable_kind) * ob.hp_mult
		flag_obstacle(ob, rules)


## The behaviour flags of one breakable obstacle from the rules: its [member ObstacleDef.crush_rule], [member ObstacleDef.contact_break] (yields to any hull: a class with
## `break_momentum` 0, or a tree / fence without a class by `tank_contact`) and [member ObstacleDef.unit_break]. [method setup] does it for a match's map; a tool that builds a
## [MapDef] outside a match (the route drive's clearance questions) calls [method flag_map].
static func flag_obstacle(ob: ObstacleDef, rules: SceneryRules) -> void:
	if ob.breakable_kind == &"":
		return
	if ob.crush_class != &"":   # round 3: the class decides (a class that yields to any hull acts as the round-2 contact trees, with its keep)
		ob.crush_rule = rules.crush_class_of(ob.crush_class)
		assert(ob.crush_rule != null, "obstacle %s names the unknown crush class %s" % [ob.id, ob.crush_class])
		ob.contact_break = ob.crush_rule != null and ob.crush_rule.yields()
	else:
		ob.contact_break = rules.tank_contact_of(ob.breakable_kind)
	ob.unit_break = ob.breakable_kind == &"tree" or ob.breakable_kind == &"fence"


## [method flag_obstacle] for every obstacle of [param map] (no hit points, no match state).
static func flag_map(map: MapDef, rules: SceneryRules) -> void:
	for ob in map.obstacles:
		flag_obstacle(ob, rules)


## True when the obstacle [param obstacle_id] is a destructible one that still stands.
static func is_standing(state: MatchState, obstacle_id: String) -> bool:
	return state.scenery_hp.has(obstacle_id) and not state.scenery_broken.has(obstacle_id)


## A shell of [param shell] stopped on the obstacle [param obstacle_id] at [param point]: when that is a standing destructible obstacle it takes the shell's
## damage, and breaks at 0 hp. Called by [method Shells.step_all] in shell id order after the whole phase was swept.
static func on_shell_stop(state: MatchState, shell: ShellState, obstacle_id: String, point: Vector2, events: Array[SimEvent]) -> void:
	if state.scenery_rules == null or not is_standing(state, obstacle_id):
		return
	var ob := state.map.obstacle_by_id(obstacle_id)
	if ob == null:
		return
	var gun := Shells.shooter_gun(shell, state)
	var damage := gun.base_damage(shell.ammo) * shell.damage_mult
	if gun.kind_of(shell.ammo) == "he":
		damage *= state.scenery_rules.he_mult_of(ob.breakable_kind)
	var hp := float(state.scenery_hp[obstacle_id]) - damage
	state.scenery_hp[obstacle_id] = maxf(hp, 0.0)
	state.scenery_touched[obstacle_id] = true
	var dir_deg := rad_to_deg(SimMath.heading_of(shell.dir))
	if hp <= HP_EPS:   # fractional damage (HE x 1.5 of an odd gun): a sum that is 0 to float noise is 0
		_break(state, ob, "shell", shell.owner, shell.owner_unit, dir_deg, point, events)
	else:
		_damaged(state, ob, "shell", shell.owner, shell.owner_unit, dir_deg, point, 0.0, events)


## A tank hull overlaps the standing obstacle [param ob] that yields to any hull (a tree or fence without a crush class, or with a class that has `break_momentum` 0) this tick
## ([Collision]): remembered, and broken at the end of the collision phase ([method apply_contacts]) so the obstacle lists the phase walks do not change under it. **Every hull that
## touches it takes part, whatever the order** (once per hull and tick): a class gives each its own `keep` (`speed x keep`); a tree without one costs no speed (round 2). [param normal]
## = the push normal of the contact (the way out of the obstacle) for the impact speed of the event.
static func note_contact(state: MatchState, ob: ObstacleDef, t: TankState, normal: Vector2 = Vector2.ZERO) -> void:
	if _contribution(state, ob, t.id, -1) != null:
		return
	var keep := 1.0
	if ob.crush_rule != null:
		keep = ob.crush_rule.keep_for(0.0, t.def.crush_keep)
		t.speed *= keep
	var impact := approach_speed(t, normal) if normal != Vector2.ZERO else 0.0
	_note(state, ob, t.id, -1, _dir_deg(t), t.pos, "contact", keep, impact, t.def.weight_t * impact * (1.0 + t.def.crush), true)


## The same for a wave vehicle [param u] whose hull overlaps the tree (after the tanks, units by id): `by` -1, `by_unit` its id. No speed rule for vehicles, no momentum (a tank
## that touches the same obstacle this tick is the one the event names).
static func note_unit_contact(state: MatchState, ob: ObstacleDef, u: UnitState) -> void:
	if _contribution(state, ob, -1, u.id) != null:
		return
	_note(state, ob, -1, u.id, rad_to_deg(SimMath.wrap_angle(u.heading)), u.pos, "contact", 1.0, 0.0, 0.0, true)


## True when tank [param tank_id] already drives through the obstacle [param ob] this tick (it broke it, or touched one that yields): the collision does not push it, and it does
## not take the keep a second time in the relaxation passes.
static func passes_through(state: MatchState, ob: ObstacleDef, tank_id: int) -> bool:
	if not ob.pending:
		return false
	var c: Variant = _contribution(state, ob, tank_id, -1)
	return c != null and bool(c["passes"])


## Speed (m/s) with which the hull of [param t] moves **into** an obstacle whose push normal (pointing out of it, [method Collision.sat]) is [param normal]: its signed speed along the
## heading projected on the normal, so reversing into it counts. 0 when it moves away or along it.
static func approach_speed(t: TankState, normal: Vector2) -> float:
	return maxf(-(SimMath.dir(t.heading) * t.speed).dot(normal), 0.0)


## The ram of tank [param t] against the standing obstacle [param ob] (a crush class that needs momentum) at the **first tick of the contact**, push normal [param normal]
## (design/specs/destructible_scenery.md "Round 3"). Momentum `M = weight_t x v_n x (1 + crush)`:
## - `v_n` below `min_impact_mps` or the tank lighter than the class's `min_weight_t`: solid, nothing happens (returns false);
## - `M >= break_momentum`: the obstacle is noted to break at the end of the phase (cause `ram`) and the hull drives on with `speed x keep` (returns true: the caller does not push);
##   **several hulls in one tick are order-free**: each is tested with its own momentum (a hull that cannot break it alone is solid against it even if another one does), the
##   obstacle breaks if any hull breaks it, each breaker takes its own keep, and the event names the hull with the highest momentum (ties: the lowest tank id) and lists the others
##   in `also`;
## - `chip_momentum <= M < break_momentum`: it loses `hp x chip_max_frac x (M - chip) / (break - chip)` of its shared hit points (`scenery_damaged`; when the hit points of the tick's chips and shells run
##   out it breaks like a ram, the tank is still stopped once: returns false); below `chip_momentum` nothing. A tank never loses hit points. The caller treats `false` as an ordinary obstacle ([param stop_keep] is the speed factor
##   that stop applies, for the event of a chip that breaks).
static func resolve_ram(state: MatchState, ob: ObstacleDef, t: TankState, normal: Vector2, stop_keep: float, events: Array[SimEvent]) -> bool:
	var rule := ob.crush_rule
	var rules := state.scenery_rules
	if rule == null or rules == null or not is_standing(state, ob.id):
		return false
	if passes_through(state, ob, t.id):   # (a second relaxation pass over the same contact)
		return true
	var v_n := approach_speed(t, normal)
	var weight := t.def.weight_t
	if v_n < rules.min_impact_mps or weight < rule.min_weight_t:
		return false
	var m := weight * v_n * (1.0 + t.def.crush)
	if m >= rule.break_momentum:
		var keep := rule.keep_for(m, t.def.crush_keep)
		t.speed *= keep
		_note(state, ob, t.id, -1, _dir_deg(t), t.pos, "ram", keep, v_n, m, true)
		return true
	if m < rule.chip_momentum:
		return false
	var full := rules.hp_of(ob.breakable_kind) * ob.hp_mult
	var damage := full * rule.chip_frac(m)
	if damage <= 0.0:
		return false   # exactly at the chip momentum: a bump that scratches nothing
	var before := float(state.scenery_hp[ob.id])
	var hp := before - damage
	state.scenery_hp[ob.id] = maxf(hp, 0.0)
	state.scenery_touched[ob.id] = true
	_note(state, ob, t.id, -1, _dir_deg(t), t.pos, "ram", stop_keep, v_n, m, false)   # (a chip is a part of this tick's break too: it names the hull if the hit points run out)
	if before > HP_EPS and hp > HP_EPS:
		_damaged(state, ob, "ram", t.id, -1, _dir_deg(t), t.pos, v_n, events)
	return false


static func _dir_deg(t: TankState) -> float:
	var heading := t.heading if t.speed >= 0.0 else t.heading + PI
	return rad_to_deg(SimMath.wrap_angle(heading))


## Adds a hull's part to the break of [param ob] this tick (the first one creates the entry). [param momentum] ranks the hulls for the event, [param passes]: the hull is not pushed.
static func _note(state: MatchState, ob: ObstacleDef, by: int, by_unit: int, dir_deg: float, point: Vector2, cause: String, keep: float, impact: float, momentum: float,
		passes: bool) -> void:
	var part := {"by": by, "by_unit": by_unit, "dir_deg": dir_deg, "point": point, "cause": cause, "keep": keep, "impact": impact, "momentum": momentum, "passes": passes}
	for c: Dictionary in state.scenery_contacts:
		if c["ob"] == ob:
			(c["parts"] as Array).append(part)
			return
	ob.pending = true
	state.scenery_contacts.append({"ob": ob, "parts": [part]})


## The part of tank [param by] / unit [param by_unit] in the break of [param ob] this tick, null when it has none.
static func _contribution(state: MatchState, ob: ObstacleDef, by: int, by_unit: int) -> Variant:
	if not ob.pending:
		return null
	for c: Dictionary in state.scenery_contacts:
		if c["ob"] == ob:
			for part: Dictionary in c["parts"]:
				if int(part["by"]) == by and int(part["by_unit"]) == by_unit:
					return part
	return null


## Order of the hulls of one break: highest momentum first, ties by the lowest tank id (a tank before a unit, units by id).
static func _part_before(a: Dictionary, b: Dictionary) -> bool:
	if float(a["momentum"]) != float(b["momentum"]):
		return float(a["momentum"]) > float(b["momentum"])
	return _hull_key(a) < _hull_key(b)


static func _hull_key(part: Dictionary) -> int:
	return int(part["by"]) if int(part["by"]) >= 0 else 1000000 + int(part["by_unit"])


## Breaks the obstacles [method note_contact] / [method resolve_ram] collected this tick, in that order, and clears the list.
static func apply_contacts(state: MatchState, events: Array[SimEvent]) -> void:
	var list := state.scenery_contacts
	state.scenery_contacts = []
	for c: Dictionary in list:
		var ob: ObstacleDef = c["ob"]
		ob.pending = false
		if not is_standing(state, ob.id):
			continue
		var parts: Array = c["parts"]
		var broken_by_a_hull := false
		for part: Dictionary in parts:
			broken_by_a_hull = broken_by_a_hull or bool(part["passes"])
		if not broken_by_a_hull and float(state.scenery_hp[ob.id]) > HP_EPS:
			continue   # only chips this tick, and some hit points are left
		parts.sort_custom(_part_before)
		var main: Dictionary = parts[0]
		var also: Array = []
		for k in range(1, parts.size()):
			var o: Dictionary = parts[k]
			var entry := {"by": int(o["by"]), "impact_mps": float(o["impact"]), "speed_keep": float(o["keep"]), "cause": str(o["cause"])}
			if int(o["by_unit"]) >= 0:
				entry["by_unit"] = int(o["by_unit"])
			also.append(entry)
		state.scenery_hp[ob.id] = 0.0
		state.scenery_touched[ob.id] = true
		_break(state, ob, str(main["cause"]), int(main["by"]), int(main["by_unit"]), float(main["dir_deg"]), main["point"], events, float(main["keep"]), float(main["impact"]), also)


## **Debug / look shots only** (`--break-scenery` of the duel scene): breaks the standing obstacle [param ob] now, whatever its hit points (they are set to 0),
## cause `debug`, `by` -1, at its centre, flying/falling towards [param dir_deg]. Same state change, same `scenery_broken` event (returned; the caller feeds the view),
## same caches and nav follow. It is **not a command and is in no event log**: a run that used it cannot be replayed from its commands. Never call it from
## the sim, the bots or a batch.
static func debug_break(state: MatchState, ob: ObstacleDef, dir_deg: float) -> Array[SimEvent]:
	var events: Array[SimEvent] = []
	if is_standing(state, ob.id):
		state.scenery_hp[ob.id] = 0.0
		_break(state, ob, "debug", -1, -1, dir_deg, ob.poly.centroid, events)
	return events


static func _break(state: MatchState, ob: ObstacleDef, cause: String, by: int, by_unit: int, dir_deg: float, point: Vector2,
		events: Array[SimEvent], speed_keep: float = 1.0, impact_mps: float = 0.0, also: Array = []) -> void:
	state.scenery_broken[ob.id] = true
	state.scenery_touched[ob.id] = true
	var centre := ob.poly.centroid
	var ids: Array = []
	if ob.crush_class != &"" and ob.breakable_kind == &"tree":   # a crush tree stays in the list, flagged, and leaves the spatial index only
		state.map.break_tree(ob)
	else:
		for r in state.map.break_obstacle(ob):
			ids.append(r.id)
	var data := {
		"id": ob.id, "kind": String(ob.breakable_kind), "crush": String(ob.crush_class), "cause": cause, "by": by, "pos": SimEvent.vec(centre),
		"dir_deg": dir_deg, "point": SimEvent.vec(point), "remnants": ids, "impact_mps": impact_mps, "speed_keep": speed_keep,
	}
	if by_unit >= 0:
		data["by_unit"] = by_unit
	if not also.is_empty():   # the other hulls that took part this tick (see [method resolve_ram])
		data["also"] = also
	events.append(SimEvent.new(state.tick, &"scenery_broken", data))


## `scenery_damaged {id, kind, crush, cause: "shell" | "ram", by, by_unit?, hp_frac (hit points left / the obstacle's full ones, 0-1), point, dir_deg, impact_mps}`: damage that did
## not break the obstacle (a shell or a chip ram).
static func _damaged(state: MatchState, ob: ObstacleDef, cause: String, by: int, by_unit: int, dir_deg: float, point: Vector2, impact_mps: float,
		events: Array[SimEvent]) -> void:
	var full := state.scenery_rules.hp_of(ob.breakable_kind) * ob.hp_mult
	var data := {
		"id": ob.id, "kind": String(ob.breakable_kind), "crush": String(ob.crush_class), "cause": cause, "by": by,
		"hp_frac": float(state.scenery_hp[ob.id]) / full if full > 0.0 else 0.0, "point": SimEvent.vec(point), "dir_deg": dir_deg, "impact_mps": impact_mps,
	}
	if by_unit >= 0:
		data["by_unit"] = by_unit
	events.append(SimEvent.new(state.tick, &"scenery_damaged", data))

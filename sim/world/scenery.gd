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
## stopped; contact: the hull's position), remnants: [obstacle ids that now stand there]}`.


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
		if ob.crush_class != &"":   # round 3: the class decides (a class that yields to any hull acts as the round-2 contact trees, with its keep)
			ob.crush_rule = rules.crush_class_of(ob.crush_class)
			assert(ob.crush_rule != null, "obstacle %s names the unknown crush class %s" % [ob.id, ob.crush_class])
			ob.contact_break = ob.crush_rule != null and ob.crush_rule.yields()
		else:
			ob.contact_break = rules.tank_contact_of(ob.breakable_kind)
		ob.unit_break = ob.breakable_kind == &"tree" or ob.breakable_kind == &"fence"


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
	if hp <= HP_EPS:   # fractional damage (HE x 1.5 of an odd gun): a sum that is 0 to float noise is 0
		_break(state, ob, "shell", shell.owner, shell.owner_unit, rad_to_deg(SimMath.heading_of(shell.dir)), point, events)


## A tank hull overlaps the standing tree [param ob] this tick ([Collision]): remembered once, in the order of the tanks and the obstacles; the trees are broken
## at the end of the collision phase ([method apply_contacts]) so the obstacle lists the phase walks do not change under it.
static func note_contact(state: MatchState, ob: ObstacleDef, t: TankState) -> void:
	var heading := t.heading if t.speed >= 0.0 else t.heading + PI
	_note(state, ob, t.id, -1, rad_to_deg(SimMath.wrap_angle(heading)), t.pos)


## The same for a wave vehicle [param u] whose hull overlaps the tree (after the tanks, units by id): `by` -1, `by_unit` its id.
static func note_unit_contact(state: MatchState, ob: ObstacleDef, u: UnitState) -> void:
	_note(state, ob, -1, u.id, rad_to_deg(SimMath.wrap_angle(u.heading)), u.pos)


static func _note(state: MatchState, ob: ObstacleDef, by: int, by_unit: int, dir_deg: float, point: Vector2) -> void:
	for c: Dictionary in state.scenery_contacts:
		if c["ob"] == ob:
			return
	state.scenery_contacts.append({"ob": ob, "by": by, "by_unit": by_unit, "dir_deg": dir_deg, "point": point})


## Breaks the trees [method note_contact] collected this tick, in that order, and clears the list.
static func apply_contacts(state: MatchState, events: Array[SimEvent]) -> void:
	var list := state.scenery_contacts
	state.scenery_contacts = []
	for c: Dictionary in list:
		var ob: ObstacleDef = c["ob"]
		if is_standing(state, ob.id):
			state.scenery_hp[ob.id] = 0.0
			_break(state, ob, "contact", int(c["by"]), int(c["by_unit"]), float(c["dir_deg"]), c["point"], events)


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
		events: Array[SimEvent]) -> void:
	state.scenery_broken[ob.id] = true
	var centre := ob.poly.centroid
	var standing := state.map.break_obstacle(ob)
	var ids: Array = []
	for r in standing:
		ids.append(r.id)
	var data := {
		"id": ob.id, "kind": String(ob.breakable_kind), "cause": cause, "by": by, "pos": SimEvent.vec(centre),
		"dir_deg": dir_deg, "point": SimEvent.vec(point), "remnants": ids,
	}
	if by_unit >= 0:
		data["by_unit"] = by_unit
	events.append(SimEvent.new(state.tick, &"scenery_broken", data))

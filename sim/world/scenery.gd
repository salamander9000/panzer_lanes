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
## Event `scenery_broken` `{id, kind, cause: "shell" | "contact", by (tank id, -1 for a unit shooter), by_unit (unit id, only for a unit shot), pos: [x, z]
## (the obstacle's centre), dir_deg (heading in degrees, 0 = north, clockwise: the way the shell flew or the hull moved), point: [x, z] (shell: where it
## stopped; contact: the hull's position), remnants: [obstacle ids that now stand there]}`.


## Sets up the scenery state of a freshly built match: the rules from [param db] (`rules/scenery.json`), the full hit points of every breakable obstacle and
## the tree contact flags. Does nothing for a map without a breakable obstacle.
static func setup(state: MatchState, db: DataDB) -> void:
	var rules: SceneryRules = null
	for ob in state.map.obstacles:
		if ob.breakable_kind == &"":
			continue
		if rules == null:
			if not db.has_rules("scenery"):
				return
			rules = SceneryRules.from_dict(db.rules("scenery"))
			state.scenery_rules = rules
		state.scenery_hp[ob.id] = rules.hp_of(ob.breakable_kind)
		ob.contact_break = rules.tank_contact_of(ob.breakable_kind)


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
	if hp <= 0.0:
		_break(state, ob, "shell", shell.owner, shell.owner_unit, rad_to_deg(SimMath.heading_of(shell.dir)), point, events)


## A tank hull overlaps the standing tree [param ob] this tick ([Collision]): remembered once, in the order of the tanks and the obstacles; the trees are broken
## at the end of the collision phase ([method apply_contacts]) so the obstacle lists the phase walks do not change under it.
static func note_contact(state: MatchState, ob: ObstacleDef, t: TankState) -> void:
	for c: Dictionary in state.scenery_contacts:
		if c["ob"] == ob:
			return
	var heading := t.heading if t.speed >= 0.0 else t.heading + PI
	state.scenery_contacts.append({"ob": ob, "by": t.id, "dir_deg": rad_to_deg(SimMath.wrap_angle(heading)), "point": t.pos})


## Breaks the trees [method note_contact] collected this tick, in that order, and clears the list.
static func apply_contacts(state: MatchState, events: Array[SimEvent]) -> void:
	var list := state.scenery_contacts
	state.scenery_contacts = []
	for c: Dictionary in list:
		var ob: ObstacleDef = c["ob"]
		if is_standing(state, ob.id):
			state.scenery_hp[ob.id] = 0.0
			_break(state, ob, "contact", int(c["by"]), -1, float(c["dir_deg"]), c["point"], events)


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

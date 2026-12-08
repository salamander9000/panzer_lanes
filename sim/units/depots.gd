class_name Depots
extends RefCounted
## Depot capture, depot healing and the HQ gate of match mode (design/specs/progression.md "Depots and HQ"). Stateless
## rules over [member MatchState.depots].
##
## **Capture** (tanks only): the living tanks of the team that does *not* own the depot, standing inside `radius_m` (hull centre,
## `<=`), raise `progress` by `dt / capture_s` per tick while no living tank of the owner stands inside; with both present it is
## paused; with none it falls by `capture_decay_per_s * dt` (to 0). At 1.0 the depot changes owner (`captured`), progress back to 0,
## and its bunker, if still alive, joins the new owner. `capture_progress` is sent when the state changes (capturing /
## contested / decaying / idle) and every `progress_event_s` while it is capturing or decaying.
##
## **Front pillboxes** (lanes_03 v2): a depot with `gate_units` ([member DepotState.gate_units], from the map's `bunker` objectives with `gates`) is
## **locked** ([member DepotState.locked]) while any of those structures lives and belongs to the depot's owner: the enemy tanks in the ring then count
## as nobody (no progress; existing progress decays as with no capturer; the owner's tanks change nothing). `depot_lock {depot, owner, locked,
## gates_alive}` is sent at the first tick for a locked depot and whenever `locked` or `gates_alive` changes. While an enemy tank stands in a locked ring
## `capture_progress` carries `state: "locked"` (sent on the change and every `progress_event_s`, like a moving state); every `capture_progress` has
## `locked` and `gates_alive` fields.

## Progress at or above this counts as complete (float noise from adding `dt / capture_s` 300 times).
const DONE_EPS: float = 1.0e-9


## One tick of every depot (map objective order), after the shell phase; events appended.
static func step(state: MatchState, rules: SimRules, events: Array[SimEvent]) -> void:
	var mr := state.match_rules
	for d in state.depots:
		if not d.gate_units.is_empty():
			_update_lock(state, d, events)
		var capturers: Array[int] = []
		var owner_present := false
		for t in state.tanks:
			if not t.alive or t.pos.distance_to(d.pos) > d.radius_m:
				continue
			if t.team == d.owner:
				owner_present = true
			else:
				capturers.append(t.id)
		var st := DepotState.STATE_IDLE
		var blocked := d.locked and not capturers.is_empty()
		var blockers: Array[int] = []
		if blocked:   # a locked depot: the enemy in the ring counts as nobody (progress decays), reported as "locked"
			blockers = capturers
			capturers = []
		if not capturers.is_empty() and not owner_present:
			d.progress = minf(d.progress + rules.dt / mr.capture_s, 1.0)
			st = DepotState.STATE_CAPTURING
		elif not capturers.is_empty():
			st = DepotState.STATE_CONTESTED
		elif d.progress > 0.0:
			d.progress = maxf(d.progress - mr.capture_decay_per_s * rules.dt, 0.0)
			st = DepotState.STATE_DECAYING if d.progress > 0.0 else DepotState.STATE_IDLE
		if blocked:
			st = DepotState.STATE_LOCKED
		if d.progress >= 1.0 - DONE_EPS:
			_flip(state, d, capturers, events)
			continue
		var moving := st == DepotState.STATE_CAPTURING or st == DepotState.STATE_DECAYING or blocked
		if st != d.report_state or (moving and state.tick - d.report_tick >= mr.progress_event_ticks):
			d.report_state = st
			d.report_tick = state.tick
			events.append(SimEvent.new(state.tick, &"capture_progress", {"depot": d.id, "owner": d.owner,
					"team": 1 - d.owner, "progress": d.progress, "state": st, "tanks": blockers if blocked else capturers,
					"locked": d.locked, "gates_alive": d.gates_alive}))


## Recomputes [member DepotState.locked] / [member DepotState.gates_alive] of [param d] and sends `depot_lock` on a change (and once at the first tick).
static func _update_lock(state: MatchState, d: DepotState, events: Array[SimEvent]) -> void:
	var alive := 0
	for id in d.gate_units:
		var g := state.unit(id)
		if g != null and g.alive and g.team == d.owner:
			alive += 1
	var now := alive > 0
	if d.lock_reported and now == d.locked and alive == d.gates_alive:
		return
	var announce := d.lock_reported or now   # the start: only a locked depot says so
	d.locked = now
	d.gates_alive = alive
	d.lock_reported = true
	if announce:
		events.append(SimEvent.new(state.tick, &"depot_lock", {"depot": d.id, "owner": d.owner, "locked": now, "gates_alive": alive}))


static func _flip(state: MatchState, d: DepotState, by: Array[int], events: Array[SimEvent]) -> void:
	var previous := d.owner
	d.owner = 1 - previous
	d.progress = 0.0
	d.report_state = DepotState.STATE_IDLE
	d.report_tick = state.tick
	var bunker_id := -1
	var b := state.unit(d.bunker_unit) if d.bunker_unit >= 0 else null
	if b != null and b.alive:
		b.team = d.owner
		b.target_kind = UnitState.NO_TARGET
		b.target_id = -1
		bunker_id = b.id
	events.append(SimEvent.new(state.tick, &"captured", {"depot": d.id, "team": d.owner, "previous": previous,
			"tanks": by, "bunker": bunker_id}))
	for id in by:   # crew XP for the capturing tanks inside the ring (only with `crew_xp`), tank XP (only with `tank_xp_on`)
		TankXp.award(state, state.tanks[id], Crew.KIND_DEPOT_CAPTURE, events)
		Crew.add_xp(state, state.tanks[id], Crew.KIND_DEPOT_CAPTURE, events)


## Heal rate (fraction of max hp per second) a living tank gets from a depot: `depot_heal_per_s` inside the ring of a depot its
## team owns, else 0 ([method Abilities._heal] takes it as the `depot` source next to the repair yard).
static func heal_rate(state: MatchState, t: TankState) -> float:
	for d in state.depots:
		if d.owner == t.team and t.pos.distance_to(d.pos) <= d.radius_m:
			return state.match_rules.depot_heal_per_s
	return 0.0


## True when the HQ of [param hq_team] can take damage: always when `hq_needs_depot` is off, else only while the enemy holds
## at least one depot that the map gives to [param hq_team].
static func hq_damageable(state: MatchState, hq_team: int) -> bool:
	if state.match_rules == null or not state.match_rules.hq_needs_depot:
		return true
	for d in state.depots:
		if d.map_team == hq_team and d.owner != hq_team:
			return true
	return false


## Heal rate (fraction of max hp per second) of the fountain (ADR 0042, 0055): `fountain.heal_per_s` for a living tank within
## [method fountain_radius] of its own team's [method fountain_centre] (its heal point, else its `hq` objective) while that team's HQ
## unit still lives and the tank has not been in combat for `combat_delay_s` (0 = heals in combat too); else 0. Enemies and
## structures get nothing. [method Abilities._heal] takes it as the `fountain` source next to the depot.
static func fountain_rate(state: MatchState, t: TankState) -> float:
	var mr := state.match_rules
	if mr == null or not mr.fountain_on() or not t.alive:
		return 0.0
	if state.tick - t.last_combat_tick < mr.fountain_combat_delay_ticks:
		return 0.0
	var centre := fountain_centre(state, t.team)
	if centre.is_finite() and t.pos.distance_to(centre) <= fountain_radius(state, t.team):
		return mr.fountain_heal_per_s
	return 0.0


## Where the fountain of [param team] is, for the HUD ring and the bots: the point of the team's own `repair` objective (its heal
## point, ADR 0055) when the map has one, else its `hq` objective point (the HQ fountain of ADR 0042); `Vector2.INF` when it is off,
## the team has neither or its HQ unit is dead (the heal point stops with the HQ too).
static func fountain_centre(state: MatchState, team: int) -> Vector2:
	var mr := state.match_rules
	if mr == null or not mr.fountain_on() or team < 0 or team > 1:
		return Vector2.INF
	var hq := state.hq_of(team)
	if hq == null or not hq.alive:
		return Vector2.INF
	return state.fountain_points[team]


## True when the fountain of [param team] is a heal point (a team-owned `repair` objective) and not the HQ ring.
static func fountain_is_heal_point(state: MatchState, team: int) -> bool:
	return team >= 0 and team < 2 and state.heal_point_radii[team] > 0.0


## The radius of the fountain of [param team]: the `radius_m` of its heal point objective, or `fountain.radius_m` of the rules
## when its fountain is the HQ ring.
static func fountain_radius(state: MatchState, team: int) -> float:
	if fountain_is_heal_point(state, team):
		return state.heal_point_radii[team]
	return state.match_rules.fountain_radius_m

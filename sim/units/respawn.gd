class_name Respawn
extends RefCounted
## Death and respawn of tanks in match mode (design/specs/progression.md "Death and respawn"). Stateless.
##
## A tank destroyed in tick T gets `respawn_tick = T + respawn_s[tier]` plus the match-clock growth (ADR 0042, `respawn_growth`)
## (ticks; the tier of its def, the last list entry serves higher tiers). In the first step of tick `respawn_tick` ([method step]) it stands again at its team's `spawn` objective (the
## HQ if the map has none) facing the centre of the map: full hp, same def, loadout and crew (level, ranks, XP), statuses,
## cooldowns, bloom and heal buffers reset, gun loaded, spawn protected ([SpawnProtection]); `respawn {tank, pos, heading, hp, tier}`. The wreck stays by the existing
## wreck rule (a tank may leave several wrecks).


## Gives every tank destroyed this tick its respawn time (call after the shell phase).
static func schedule(state: MatchState, rules: SimRules) -> void:
	for t in state.tanks:
		if not t.alive and t.respawn_tick < 0:
			t.respawn_tick = state.tick + state.match_rules.respawn_ticks(t.def.tier, rules.tick_hz, state.tick)


## Respawns the tanks whose time has come (tank id order); call at the start of the tick.
static func step(state: MatchState, events: Array[SimEvent]) -> void:
	for t in state.tanks:
		if t.alive or t.respawn_tick < 0 or state.tick < t.respawn_tick:
			continue
		var pos := spawn_point(state, t, state.match_rules.respawn_ring_m)
		var centre := (state.map.bounds_min + state.map.bounds_max) * 0.5
		var heading := SimMath.heading_of(centre - pos) if centre != pos else 0.0
		t.pos = pos
		t.heading = heading
		t.turret_yaw = heading
		t.prev_pos = pos
		t.prev_heading = heading
		t.prev_turret_yaw = heading
		t.speed = 0.0
		t.hp = t.max_hp
		t.alive = true
		t.killed_by = -1
		t.killed_by_unit = -1
		t.respawn_tick = -1
		t.reload_left_s = 0.0
		t.bloom_rad = 0.0
		t.throttle = 0.0
		t.steer = 0.0
		t.has_aim = false
		t.aim_point = Vector2.ZERO
		t.statuses.clear()
		t.cooldowns.clear()
		t.immune_until.clear()
		t.heal_accum = 0.0
		t.heal_report_hp = 0
		t.heal_report_tick = TankState.NO_COMBAT
		t.heal_report_source = ""
		t.last_combat_tick = TankState.NO_COMBAT
		t.mods = AbilityMods.new()
		SpawnProtection.begin(state, t, pos)
		events.append(SimEvent.new(state.tick, &"respawn", {"tank": t.id, "pos": SimEvent.vec(pos), "heading": heading,
				"hp": t.hp, "tier": t.def.tier}))


## Where tank [param t] respawns, by its seat order in its team (n = the tanks of its team with a lower id): the n-th entry of the
## map's `hq` start list for the team when there is one, else round the team's `spawn` objective (its `hq` without one): the first
## tank on it, the next ones on rings of [param ring_m], six places per ring, so tanks that respawn together do not overlap.
static func spawn_point(state: MatchState, t: TankState, ring_m: float) -> Vector2:
	var n := 0
	for o in state.tanks:
		if o.team == t.team and o.id < t.id:
			n += 1
	var entries: Array[Vector2] = []
	for e: Dictionary in state.map.starts.get("hq", []):
		if e["team"] == t.team:
			entries.append(e["pos"])
	if n < entries.size():
		return entries[n]
	var base := _spawn_objective(state, t.team)
	if n == 0 or ring_m <= 0.0:
		return base
	var k := n - 1
	@warning_ignore("integer_division")
	var ring := 1 + k / 6
	return base + Vector2.from_angle(TAU * float(k % 6) / 6.0) * (ring_m * float(ring))


static func _spawn_objective(state: MatchState, team: int) -> Vector2:
	for kind: StringName in [&"spawn", &"hq"]:
		for o in state.map.objectives_of_kind(kind):
			if o.team == team:
				return o.pos
	return Vector2.ZERO

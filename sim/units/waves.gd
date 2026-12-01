class_name Waves
extends RefCounted
## Wave spawning and release (design/specs/progression.md "Waves"). Stateless; the state is the units of [MatchState].
##
## From `first_wave_s` every `wave_interval_s` each HQ spawns one wave per lane of the map (team 0 walks a lane from its first
## point, team 1 from its last): the composition of [method MatchRules.wave_slots] for the team's side. All units of a wave are
## created at once (`wave_spawned`, ids ascending, `released` false) and leave the spawn one after another every
## `release_spacing_s` (`unit_spawned`): slot by slot, the lanes interleaved, so same-type units of a lane are `lanes x spacing`
## apart.
##
## **Super waves** (ADR 0042, `rules/match.json` `super_waves`): while a team owns a depot the map gives to the enemy
## (`d.map_team == 1 - team and d.owner == team`; a neutral depot does not count) and that depot lies within `lane_reach_m` of a lane's path, the wave of that lane
## spawned in that tick is super ([method super_lane]): the `add` slots are appended to its composition and every unit of it has
## `hp_mult` x hp and `damage_mult` x damage (`UnitState.super_wave`). It is decided once, at the spawn tick: units already made
## keep their state when the depot flips later, and the next wave after a lost depot is normal again. Order in a tick: [Waves] runs
## before [Depots] (step 1c vs 6c of [method Match.step]), so a wave spawning in the tick a depot flips sees the owner of the end of the
## tick before.


## Spawns the waves due this tick (team 0 then team 1, lanes in map order) and releases the units whose time has come.
static func step(state: MatchState, rules: SimRules, events: Array[SimEvent]) -> void:
	var mr := state.match_rules
	if state.tick >= mr.first_wave_ticks and (state.tick - mr.first_wave_ticks) % mr.wave_interval_ticks == 0:
		for team in 2:
			var hq := state.hq_of(team)
			if hq != null and hq.alive and not state.map.lanes.is_empty():
				_spawn_wave(state, team, events)
	for u in state.units:
		if not u.released and state.tick >= u.release_tick:
			u.released = true
			u.prev_pos = u.pos
			events.append(SimEvent.new(state.tick, &"unit_spawned", {"unit": u.id, "def": u.def_id, "kind": String(u.def.kind),
					"team": u.team, "lane": u.lane, "wave": u.wave, "pos": SimEvent.vec(u.pos), "super": u.super_wave}))


## True while the wave [param team] would spawn on [param lane] right now is a super wave: super waves are configured and the team
## owns a depot of the enemy's side (map team `1 - team`) within `lane_reach_m` of that lane's path. The HUD reads it for the lane marker.
static func super_lane(state: MatchState, team: int, lane: int) -> bool:
	var mr := state.match_rules
	if mr == null or not mr.super_on() or lane < 0 or lane >= state.lane_paths[team].size():
		return false
	var path: LanePath = state.lane_paths[team][lane]
	for d in state.depots:
		if d.map_team == 1 - team and d.owner == team and path.distance_to(d.pos) <= mr.super_lane_reach_m:
			return true
	return false


static func _spawn_wave(state: MatchState, team: int, events: Array[SimEvent]) -> void:
	var mr := state.match_rules
	var wave: int = state.next_wave[team]
	state.next_wave[team] = wave + 1
	var base_slots := mr.wave_slots(wave, state.tick)
	var side_units: Dictionary = mr.sides[state.team_sides[team]]
	var lanes := state.map.lanes.size()
	var ids: Array[Array] = []
	var lane_slots: Array[Array] = []   # per lane: the slots of its wave (base + the super extras)
	var is_super: Array[bool] = []
	var most := base_slots.size()
	for i in lanes:
		ids.append([])
		var slots: Array[String] = []
		slots.append_array(base_slots)
		var sup := super_lane(state, team, i)
		if sup:
			for e in mr.super_add:
				for _n in int(e["count"]):
					slots.append(str(e["slot"]))
		is_super.append(sup)
		lane_slots.append(slots)
		most = maxi(most, slots.size())
	for k in most:
		for lane in lanes:
			if k >= lane_slots[lane].size():
				continue
			var def: UnitDef = state.unit_defs[side_units[lane_slots[lane][k]]]
			var path: LanePath = state.lane_paths[team][lane]
			var release := state.tick + (k * lanes + lane) * mr.release_spacing_ticks
			var slot := k % mr.fan_slots
			var u := UnitState.make_vehicle(state.next_unit_id, team, def,
					path.pos_offset(0.0, LanePath.slot_offset(slot, mr.fan_spacing_m)),
					SimMath.heading_of(path.dir_at(0.0)), lane, wave, release, slot)
			if is_super[lane]:
				u.super_wave = true
				u.max_hp = maxi(roundi(float(u.max_hp) * mr.super_hp_mult), 1)
				u.hp = u.max_hp
				u.damage_mult = mr.super_damage_mult
			state.next_unit_id += 1
			state.units.append(u)
			ids[lane].append(u.id)
	for lane in lanes:
		events.append(SimEvent.new(state.tick, &"wave_spawned", {"team": team, "lane": lane,
				"lane_id": state.map.lanes[lane].id, "wave": wave, "units": ids[lane], "super": is_super[lane]}))

class_name Waves
extends RefCounted
## Wave spawning and release (design/specs/progression.md "Waves"). Stateless; the state is the units of [MatchState].
##
## From `first_wave_s` every `wave_interval_s` each HQ spawns one wave per lane of the map (team 0 walks a lane from its first
## point, team 1 from its last): the composition of [method MatchRules.wave_slots] for the team's side. All units of a wave are
## created at once (`wave_spawned`, ids ascending, `released` false) and leave the spawn one after another every
## `release_spacing_s` (`unit_spawned`): slot by slot, the lanes interleaved, so same-type units of a lane are `lanes x spacing`
## apart.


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
					"team": u.team, "lane": u.lane, "wave": u.wave, "pos": SimEvent.vec(u.pos)}))


static func _spawn_wave(state: MatchState, team: int, events: Array[SimEvent]) -> void:
	var mr := state.match_rules
	var wave: int = state.next_wave[team]
	state.next_wave[team] = wave + 1
	var slots := mr.wave_slots(wave, state.tick)
	var side_units: Dictionary = mr.sides[state.team_sides[team]]
	var lanes := state.map.lanes.size()
	var ids: Array = []
	for i in lanes:
		ids.append([])
	for k in slots.size():
		for lane in lanes:
			var def: UnitDef = state.unit_defs[side_units[slots[k]]]
			var path: LanePath = state.lane_paths[team][lane]
			var release := state.tick + (k * lanes + lane) * mr.release_spacing_ticks
			var slot := k % mr.fan_slots
			var u := UnitState.make_vehicle(state.next_unit_id, team, def,
					path.pos_offset(0.0, LanePath.slot_offset(slot, mr.fan_spacing_m)),
					SimMath.heading_of(path.dir_at(0.0)), lane, wave, release, slot)
			state.next_unit_id += 1
			state.units.append(u)
			(ids[lane] as Array).append(u.id)
	for lane in lanes:
		events.append(SimEvent.new(state.tick, &"wave_spawned", {"team": team, "lane": lane,
				"lane_id": state.map.lanes[lane].id, "wave": wave, "units": ids[lane]}))

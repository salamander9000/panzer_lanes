class_name Units
extends RefCounted
## Shared rules of wave vehicles and structures in match mode: destruction and the win condition. Stateless.


## [param u] took its last hp: it is destroyed. [param killer_tank] / [param killer_unit] are the tank / unit whose shell did
## it (-1 = none). Emits `unit_destroyed {unit, def, kind, team, structure, lane, wave, killer_tank, killer_unit, pos}`; a
## destroyed HQ also emits `hq_destroyed {unit, team, killer_tank, killer_unit}`; the winner is decided after the whole shell
## phase by [method decide_winner]. A destroyed wave vehicle
## stays as a wreck (no hit box, no collision) for `wave_wreck_s`, a structure stays for good (its obstacle is the rubble).
static func destroy(state: MatchState, u: UnitState, killer_tank: int, killer_unit: int, point: Vector2,
		events: Array[SimEvent]) -> void:
	u.hp = 0
	u.alive = false
	u.speed = 0.0
	u.death_tick = state.tick
	u.killed_by_tank = killer_tank
	u.killed_by_unit = killer_unit
	u.target_kind = UnitState.NO_TARGET
	u.target_id = -1
	events.append(SimEvent.new(state.tick, &"unit_destroyed", {
		"unit": u.id, "def": u.def_id, "kind": String(u.def.kind), "team": u.team, "structure": u.def.is_structure(),
		"lane": u.lane, "wave": u.wave, "killer_tank": killer_tank, "killer_unit": killer_unit,
		"pos": SimEvent.vec(u.pos),
	}))
	if killer_tank >= 0:   # crew XP for the tank that destroyed it (only with `crew_xp`), tank XP (only with `tank_xp_on`)
		TankXp.award(state, state.tanks[killer_tank], Crew.KIND_WAVE_KILL, events)
		Crew.add_xp(state, state.tanks[killer_tank], Crew.KIND_WAVE_KILL, events)
	if u.def.kind == UnitDef.KIND_HQ:
		events.append(SimEvent.new(state.tick, &"hq_destroyed", {"unit": u.id, "team": u.team,
				"killer_tank": killer_tank, "killer_unit": killer_unit}))


## Decides the match after the shell phase (step 6 of [method Match.step]): a destroyed HQ loses for its team and the other team
## wins; **both HQs destroyed in the same tick is a draw**. Sets [member MatchState.winner] (`0` / `1`, or [constant
## MatchState.DRAW]) and emits `match_ended {winner, draw, reason}` once (`winner` -1 and `draw` true for a draw).
static func decide_winner(state: MatchState, events: Array[SimEvent]) -> void:
	if not state.match_mode or state.winner >= 0:
		return
	var dead: Array[int] = []
	for u in state.units:
		if u.def.kind == UnitDef.KIND_HQ and not u.alive and not dead.has(u.team):
			dead.append(u.team)
	if dead.is_empty():
		return
	var draw := dead.size() > 1
	state.winner = MatchState.DRAW if draw else 1 - dead[0]
	events.append(SimEvent.new(state.tick, &"match_ended", {"winner": -1 if draw else state.winner, "draw": draw,
			"reason": "hq_destroyed"}))

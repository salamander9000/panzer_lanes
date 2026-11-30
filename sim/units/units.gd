class_name Units
extends RefCounted
## Shared rules of wave vehicles and structures in match mode: destruction and the win condition. Stateless.


## [param u] took its last hp: it is destroyed. [param killer_tank] / [param killer_unit] are the tank / unit whose shell did
## it (-1 = none). Emits `unit_destroyed {unit, def, kind, team, structure, lane, wave, killer_tank, killer_unit, pos}`; a
## destroyed HQ also emits `hq_destroyed {unit, team, killer_tank, killer_unit}` and, the first time, `match_ended {winner}`
## and sets [member MatchState.winner] (two HQs destroyed in one tick: the first in shell order wins). A destroyed wave vehicle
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
	if u.def.kind == UnitDef.KIND_HQ:
		events.append(SimEvent.new(state.tick, &"hq_destroyed", {"unit": u.id, "team": u.team,
				"killer_tank": killer_tank, "killer_unit": killer_unit}))
		if state.winner < 0:
			state.winner = 1 - u.team
			events.append(SimEvent.new(state.tick, &"match_ended", {"winner": state.winner, "reason": "hq_destroyed"}))

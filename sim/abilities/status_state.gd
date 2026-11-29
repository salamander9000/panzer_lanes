class_name StatusState
extends RefCounted
## One status on a tank: a self ability running (id = the ability id, e.g. `sprint`, `ambush`, `hvap`) or something done to
## it (`blinded`). A tank never has the same id twice; the list in [member TankState.statuses] is sorted by id.

var id: String = ""
var start_tick: int = 0
## First tick the status is no longer in effect; -1 = until broken (never used by the first ability set).
var end_tick: int = -1
## Tank id that caused it (own id for self abilities).
var source: int = 0
## Ability id behind it (`""` when none).
var ability: String = ""
## Charges left (HVAP shells); 0 for the others.
var charges: int = 0
## Sub-state: ambush `arming` / `active`; `""` otherwise.
var phase: String = ""


static func make(p_id: String, p_start: int, p_end: int, p_source: int, p_ability: String = "", p_charges: int = 0,
		p_phase: String = "") -> StatusState:
	var s := StatusState.new()
	s.id = p_id
	s.start_tick = p_start
	s.end_tick = p_end
	s.source = p_source
	s.ability = p_ability
	s.charges = p_charges
	s.phase = p_phase
	return s


func hash_into(ctx: HashCtx) -> void:
	ctx.put_string(id)
	ctx.put_int(start_tick)
	ctx.put_int(end_tick)
	ctx.put_int(source)
	ctx.put_string(ability)
	ctx.put_int(charges)
	ctx.put_string(phase)

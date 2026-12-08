class_name Structures
extends RefCounted
## Time scaling of the structures of a lane match (lanes_03 v2, design/specs/progression.md "lanes_03 v2 front line and structure scaling (2026-12-08)").
## Stateless rules over [member MatchState.units].
##
## A structure whose unit file has `scaling` {step_s, max_steps, hp_pct, damage_pct, pen_pct} steps up when the match tick is a positive multiple of
## `every_ticks = roundi(step_s * tick_hz)` ([member UnitDef.scale_every_ticks]), while it lives and has taken fewer than `max_steps` steps:
## `step += 1`; `max_hp = roundi(base_hp * (1 + hp_pct / 100 * step))`; `hp` keeps its fraction of max hp (`roundi(hp * new_max / old_max)`, at least 1);
## `damage_mult = 1 + damage_pct / 100 * step` and `pen_mult = 1 + pen_pct / 100 * step` (copied to its shells by [UnitFire]). Percentages are of the **base**
## value, additive per step. No rng, no clock: the step depends on the tick alone. Rubble never steps; a depot pillbox that flipped keeps its step.
## Event `structure_stepped {unit, objective, team, step, max_hp, hp, damage_mult, pen_mult}`.


## One tick (step 5a of [method Match.step], before [method UnitFire.step]); events appended.
static func step(state: MatchState, events: Array[SimEvent]) -> void:
	if state.tick <= 0:
		return
	for u in state.units:
		var def := u.def
		if not u.alive or not def.is_structure() or not def.has_scaling() or u.step >= def.scale_max_steps:
			continue
		if state.tick % def.scale_every_ticks != 0:
			continue
		step_up(u)
		events.append(SimEvent.new(state.tick, &"structure_stepped", {"unit": u.id, "objective": u.objective_id, "team": u.team,
				"step": u.step, "max_hp": u.max_hp, "hp": u.hp, "damage_mult": u.damage_mult, "pen_mult": u.pen_mult}))


## Takes one step on [param u] (no checks: [method step] decides when).
static func step_up(u: UnitState) -> void:
	var def := u.def
	u.step += 1
	var old_max := u.max_hp
	u.max_hp = roundi(float(def.max_hp) * (1.0 + def.scale_hp_pct / 100.0 * float(u.step)))
	u.hp = clampi(roundi(float(u.hp) * float(u.max_hp) / float(old_max)), 1, u.max_hp)
	u.damage_mult = 1.0 + def.scale_damage_pct / 100.0 * float(u.step)
	u.pen_mult = 1.0 + def.scale_pen_pct / 100.0 * float(u.step)

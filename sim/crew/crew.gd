class_name Crew
extends RefCounted
## Crew rules (design/specs/crew_abilities.md "As built", ADR 0021): XP from combat, levels, level-up offers, skill picks.
## Stateless; the state is [member TankState.crew] ([CrewState]) and the numbers are `data/crew.json` ([CrewRules]).
## What a skill changes is applied when the tank's def is composed ([method TankDef.apply_crew]).
##
## **XP** is earned only when the match has `crew_xp` on ([member MatchState.crew_xp]): damage dealt (HP actually removed,
## `xp.damage_per_100` per 100 HP, fractional), a kill (`xp.kill`), an assist (`xp.assist`: damaged the victim within
## `xp.assist_window_s` before *another* tank killed it; enemies only), and the `wave_kill` / `depot_capture` hooks
## ([method add_xp]; no emplacement / wave code calls them yet). Every award sends `crew_xp {tank, amount, reason, xp, level}`
## (`xp` = the XP held after the award, before the level-up step; `level` = the level at that moment).
##
## **Levels.** [method step] (status step 6b of [method Match.step]) turns XP into levels, tanks in id order: while `xp >=
## xp_to_next[level - 1]` the level rises, the remainder carries over; at `max_level` the XP is dropped. Each level-up opens an
## **offer**: `offer_count` skills drawn without replacement from the sorted ids of the implemented skills not at max rank
## (`randi_range` on the remaining list, from the match rng; fewer when fewer qualify) and `crew_level_up {tank, level,
## offers}` is sent. A level-up with no eligible skill still sends it, with empty offers, and opens nothing. One offer is
## open at a time; level-ups meanwhile queue (`pending_levels`) and open, one per step, as soon as the open one is resolved.
## **Picks wait for their owner** (ADR 0048): there is no timeout and no auto-pick. An open offer is drawn once, stored in
## [member CrewState.offers] and stays unchanged until a pick resolves it, however long that takes; several level-ups can be
## pending at once (the open offer plus `pending_levels`) and are taken one after the other, any time. The bots (`DuelBot`) send
## their pick the tick an offer is open (a dead tank's too); a human picks through the HUD's crew menu.
## **Picks.** A `crew_pick` command (handled by [method Match.step] in 1b, also for a dead tank) naming an offered skill raises
## its rank and sends `crew_skill_picked {tank, skill, rank}`; any other id sends `crew_pick_refused {tank,
## skill, reason}` (`no_offer`, `not_offered`).

const KIND_DAMAGE: String = "damage"
const KIND_KILL: String = "kill"
const KIND_ASSIST: String = "assist"
const KIND_WAVE_KILL: String = "wave_kill"
const KIND_DEPOT_CAPTURE: String = "depot_capture"
## Event kinds XP is attributed to -> the `crew.json` `xp` key.
const _XP_KEYS: Dictionary = {
	KIND_DAMAGE: "damage_per_100", KIND_KILL: "kill", KIND_ASSIST: "assist", KIND_WAVE_KILL: "wave_kill",
	KIND_DEPOT_CAPTURE: "depot_capture",
}


## A stable string of a skill -> rank dictionary (sorted by skill id), e.g. for the def cache key of a match.
static func ranks_key(ranks: Dictionary) -> String:
	var keys: Array = ranks.keys()
	keys.sort()
	var parts: PackedStringArray = PackedStringArray()
	for k: String in keys:
		parts.append("%s:%d" % [k, int(ranks[k])])
	return ",".join(parts)


# --- XP --------------------------------------------------------------------------------------------------------

## The `crew.json` `xp` key of the XP source [param kind] (`damage`, `kill`, `assist`, `wave_kill`, `depot_capture`); "" for an
## unknown kind. Tank XP ([TankXp]) uses the same keys and amounts.
static func xp_key(kind: String) -> String:
	return str(_XP_KEYS.get(kind, ""))


## Gives [param t] XP for [param kind] (`damage`, `kill`, `assist`, `wave_kill`, `depot_capture`; `damage` is per 100 HP, so
## pass the HP as [param scale] / 100: `scale` multiplies the data amount) when the match has crew XP on. Level-ups happen in
## [method step]. No-op for a zero amount or an unknown kind.
static func add_xp(state: MatchState, t: TankState, kind: String, events: Array[SimEvent], scale: float = 1.0) -> void:
	var cr := state.crew_rules
	if not state.crew_xp or cr == null or not cr.available or not _XP_KEYS.has(kind):
		return
	var amount := float(cr.xp[_XP_KEYS[kind]]) * scale
	if amount <= 0.0 or t.crew.level >= cr.max_level:
		return
	t.crew.xp += amount
	events.append(SimEvent.new(state.tick, &"crew_xp", {"tank": t.id, "amount": amount, "reason": kind,
			"xp": t.crew.xp, "level": t.crew.level}))


## A shell of [param shooter] dealt [param damage] to [param target], which lost [param hp_removed] HP of it (less than
## `damage` when the target was already at 0 this tick). Enemies only: any damage > 0 enters the assist record (also a hit on
## a tank another shell took to 0 earlier in the same phase, so assists do not depend on the shell order); the damage XP is
## for the HP actually removed.
static func on_damage(state: MatchState, shooter: TankState, target: TankState, damage: int, hp_removed: int,
		events: Array[SimEvent]) -> void:
	TankXp.on_damage(state, shooter, target, hp_removed if damage > 0 else 0, events)   # tank XP: its own switch, not `crew_xp`
	if not state.crew_xp or shooter.team == target.team or damage <= 0:
		return
	target.crew.damagers[shooter.id] = state.tick
	if hp_removed > 0:
		add_xp(state, shooter, KIND_DAMAGE, events, float(hp_removed) / 100.0)


## [param killer] destroyed [param target]: kill XP, and assist XP for every other enemy of the victim that damaged it within
## the assist window (tank id order). The victim's damage record is cleared. Tank XP ([TankXp]) is awarded first and does not
## depend on `crew_xp`.
static func on_kill(state: MatchState, killer: TankState, target: TankState, events: Array[SimEvent]) -> void:
	TankXp.on_kill(state, killer, target, events)   # tank XP: its own switch, not `crew_xp`
	if not state.crew_xp or state.crew_rules == null or killer.team == target.team:
		return
	add_xp(state, killer, KIND_KILL, events)
	var window := state.crew_rules.assist_window_ticks
	var ids: Array = target.crew.damagers.keys()
	ids.sort()
	for id: int in ids:
		if id == killer.id or state.tick - int(target.crew.damagers[id]) > window:
			continue
		add_xp(state, state.tanks[id], KIND_ASSIST, events)   # the record holds enemies of the victim only
	target.crew.damagers.clear()


# --- offers and picks ------------------------------------------------------------------------------------------

## The sorted ids of the skills tank [param t] can still be offered: implemented and below max rank.
static func eligible(cr: CrewRules, t: TankState) -> Array[String]:
	var out: Array[String] = []
	for id in cr.offerable:
		if int(t.crew.ranks.get(id, 0)) < cr.max_rank(id):
			out.append(id)
	return out


## Handles `crew_pick` [param skill] of [param t] (`""` = no pick: ignored). Returns true when a skill was taken (the caller
## recomposes the tank's def).
static func pick(state: MatchState, t: TankState, skill: String, events: Array[SimEvent]) -> bool:
	if skill == "":
		return false
	if t.crew.offers.is_empty():
		events.append(SimEvent.new(state.tick, &"crew_pick_refused", {"tank": t.id, "skill": skill, "reason": "no_offer"}))
		return false
	if not t.crew.offers.has(skill):
		events.append(SimEvent.new(state.tick, &"crew_pick_refused", {"tank": t.id, "skill": skill,
				"reason": "not_offered"}))
		return false
	var rank := int(t.crew.ranks.get(skill, 0)) + 1
	t.crew.ranks[skill] = rank
	t.crew.offers.clear()
	events.append(SimEvent.new(state.tick, &"crew_skill_picked", {"tank": t.id, "skill": skill, "rank": rank}))
	return true


## The crew step (6b): XP -> levels (offers open, queue), queued offers. Tanks in id order; draws from the match rng only
## when an offer is made. Never picks (ADR 0048).
static func step(state: MatchState, events: Array[SimEvent]) -> void:
	var cr := state.crew_rules
	if cr == null or not cr.available:
		return
	for t in state.tanks:
		var c := t.crew
		while c.level < cr.max_level and c.xp >= cr.needed(c.level):
			c.xp -= cr.needed(c.level)
			c.level += 1
			if c.level >= cr.max_level:
				c.xp = 0.0
			if c.offers.is_empty():
				_open(state, t, events)
			else:
				c.pending_levels += 1
		while c.offers.is_empty() and c.pending_levels > 0:
			c.pending_levels -= 1
			_open(state, t, events)


## Opens the offer for the level [param t] reached (`level - pending_levels`): draws it, sends `crew_level_up`.
static func _open(state: MatchState, t: TankState, events: Array[SimEvent]) -> void:
	var cr := state.crew_rules
	var pool := eligible(cr, t)
	var offers: Array[String] = []
	while offers.size() < cr.offer_count and not pool.is_empty():
		offers.append(pool.pop_at(state.rng.randi_range(0, pool.size() - 1)))
	t.crew.offers = offers
	events.append(SimEvent.new(state.tick, &"crew_level_up", {"tank": t.id, "level": t.crew.level - t.crew.pending_levels,
			"offers": offers.duplicate()}))

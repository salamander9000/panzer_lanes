class_name TankXp
extends RefCounted
## Tank XP (progression overhaul, design/specs/progression_overhaul.md "Rules" 1): every owned tank family has its own XP
## ([member OwnedFamily.xp]) that unlocks its upgrades at the HQ ([Shop], reason `xp`). It is earned by the **active** family from
## the same events and with the same amounts as crew XP (`data/crew.json xp`: damage per 100 HP removed, kill, assist, wave kill,
## depot capture) but is a separate pool: it does not depend on `crew_xp` or the crew level cap and never touches crew XP.
##
## **Only when the data has XP costs** ([member EconomyRules.tank_xp_on]): live data without `xp` keys earns nothing, sends no event
## and hashes no XP. Every award sends `tank_xp {tank, family, amount, reason, xp}` (`xp` = the family's total after the award).
## Needs `crew.json` (its `xp` amounts): no crew rules, no tank XP. Called from [Crew] (damage, kill / assist), [Units] (wave kill) and
## [Depots] (capture), next to the crew XP award. Stateless.


## Gives the active family of [param t] XP for [param kind] (`damage`, `kill`, `assist`, `wave_kill`, `depot_capture`; `scale`
## multiplies the data amount, HP / 100 for `damage`). No-op without match economy, with `tank_xp_on` false, without crew rules, for a
## zero amount or an unknown kind.
static func award(state: MatchState, t: TankState, kind: String, events: Array[SimEvent], scale: float = 1.0) -> void:
	var r := state.economy
	var cr := state.crew_rules
	if r == null or not r.tank_xp_on or t.econ == null or cr == null or not cr.available:
		return
	var key := Crew.xp_key(kind)
	if key == "":
		return
	var amount := float(cr.xp[key]) * scale
	if amount <= 0.0:
		return
	var fam := t.econ.family(t.tank_id)
	if fam == null:
		return
	fam.xp += amount
	events.append(SimEvent.new(state.tick, &"tank_xp", {"tank": t.id, "family": t.tank_id, "amount": amount, "reason": kind,
			"xp": fam.xp}))


## A shell of [param shooter] removed [param hp_removed] HP from [param target]: damage XP (enemies only, HP actually removed).
static func on_damage(state: MatchState, shooter: TankState, target: TankState, hp_removed: int, events: Array[SimEvent]) -> void:
	if shooter.team == target.team or hp_removed <= 0:
		return
	award(state, shooter, Crew.KIND_DAMAGE, events, float(hp_removed) / 100.0)


## [param killer] destroyed [param target]: kill XP, and assist XP for every other enemy of the victim in its economy damage record
## ([member TankEconomy.damagers]) within the crew's assist window (tank id order). The record is filled by [method Economy.on_hit]
## before this runs and cleared only after the shell phase ([method Economy._pay_bounty]), so every damager of the tick counts.
static func on_kill(state: MatchState, killer: TankState, target: TankState, events: Array[SimEvent]) -> void:
	var r := state.economy
	if r == null or not r.tank_xp_on or state.crew_rules == null or killer.team == target.team:
		return
	award(state, killer, Crew.KIND_KILL, events)
	if target.econ == null:
		return
	var window := state.crew_rules.assist_window_ticks
	var ids: Array = target.econ.damagers.keys()
	ids.sort()
	for id: int in ids:
		if id == killer.id or state.tick - int(target.econ.damagers[id]) > window:
			continue
		award(state, state.tanks[id], Crew.KIND_ASSIST, events)   # the record holds enemies of the victim only


## True when configuration [param config_id] of tank data [param data] has an `xp` cost (an XP entry: its `price` is not gold).
static func config_has_xp(data: Dictionary, config_id: String) -> bool:
	return TankConfigs.get_config(data, config_id).has("xp")


## True when the gun-line entry of gun [param gun_id] in configuration [param config_id] has an `xp` cost.
static func gun_has_xp(data: Dictionary, config_id: String, gun_id: String) -> bool:
	return Shop.gun_entry(data, config_id, gun_id).has("xp")

class_name Economy
extends RefCounted
## Gold of match mode (ADR 0036, design/specs/progression.md "Gold"): sources, bounty and the clock queries. Stateless; the
## state is [member TankState.econ] ([TankEconomy], whole gold per tank), the numbers are `data/economy.json` ([EconomyRules]).
## Everything here is a no-op while [member MatchState.economy] is null (duel, sandbox).
##
## **Sources**, each paying with a `gold {tank, amount, reason, gold, pos?}` event (`gold` = the total after paying; `pos` = where it
## came from) except the passive income, which is silent:
## - `wave`: an enemy wave vehicle or structure destroyed ([method after_shell_phase]) pays `wave_gold[kind]`, split (rounded down)
##   among the **living** tanks of the killing side (the unit's enemy team) within `wave_share_radius_m` of where it died; nobody near,
##   nobody paid, no last hit, an HQ pays 0;
## - `bounty` / `assist`: a destroyed tank is worth [method bounty_of]; the killer gets all of it, the other enemies that damaged
##   the victim within `assist_window_s` split `assist_share` of it (rounded down, tank id order). Killed by a wave unit: only the
##   assists. A team kill pays nothing. One `bounty {killer, victim, amount, assists}` per tank kill (`killer` -1 for a unit kill,
##   `amount` the victim's bounty) before the `gold` events;
## - `depot`: every `depot_tick_s` each depot pays `depot_income` to every tank (dead ones too) of its owner;
## - passive: every `passive.tick_s` every tank gets [method passive_amount] gold (no event).
## Bounty and wave gold are decided **after the whole shell phase**, from the events of that phase, so they do not depend on the
## order the shells were applied in.


## Gives every tank of [param state] its economy (match mode, [param rules] not null): start gold, the seat's tank with its setup
## loadout owned (and its family's stock configuration and gun), `items.json` `slots` empty slots (6). A seat set up on hull step k owns steps 1..k, one set up
## with a round (`ammo`) owns it and has it loaded. Called by [Match] once at the start.
static func setup_tanks(state: MatchState, rules: EconomyRules) -> void:
	state.economy = rules
	for t in state.tanks:
		setup_tank(state, t)


## Gives one tank its economy (see [method setup_tanks]); [member MatchState.economy] must be set.
static func setup_tank(state: MatchState, t: TankState) -> void:
	var rules := state.economy
	var e := TankEconomy.new()
	e.gold = rules.start_gold
	for i in rules.slots:
		e.slot_item.append("")
		e.slot_count.append(0)
	var data := rules.db.tank(t.tank_id)
	var fam := OwnedFamily.new()
	var stock := TankConfigs.stock_id(data)
	fam.add_config(stock)
	fam.add_gun(stock, TankConfigs.stock_gun_id(data, stock))
	var lo: Dictionary = t.def.loadout
	fam.add_config(str(lo["configuration"]))
	fam.add_gun(str(lo["configuration"]), str(lo["gun"]))
	if str(lo["kit"]) != "":
		fam.add_kit(str(lo["kit"]))
	if str(lo["engine"]) != "":
		fam.add_engine(str(lo["engine"]))
	var hull_idx := TankConfigs.hull_index(data, str(lo.get("hull", "")))
	if hull_idx > 0:
		fam.hull_step = hull_idx   # owning step k means owning 1..k
	var round_id := str(lo.get("ammo", ""))
	if round_id != "" and round_id != str(rules.db.gun(str(lo["gun"])).get("default_ammo", "ap")):
		fam.add_round(str(lo["configuration"]), str(lo["gun"]), round_id)
		fam.remember_round(str(lo["configuration"]), str(lo["gun"]), round_id)
	fam.last = lo.duplicate()
	fam.remember_gun(stock, TankConfigs.stock_gun_id(data, stock))
	fam.remember_gun(str(lo["configuration"]), str(lo["gun"]))
	e.owned[t.tank_id] = fam
	t.econ = e


# --- queries ----------------------------------------------------------------------------------------------------

## The match clock in seconds (`state.tick` / the rules' tick rate); 0 without an economy.
static func time_s(state: MatchState) -> float:
	return float(state.tick) / float(state.economy.tick_hz) if state.economy != null else 0.0


## True when tier [param tier] (0..5) can be bought now: `tier_unlock_min` on the match clock, or always when the data has no tier
## timers ([member EconomyRules.tier_timers]).
static func tier_unlocked(state: MatchState, tier: int) -> bool:
	var r := state.economy
	if r == null or tier < 0 or tier >= r.tier_unlock_ticks.size():
		return false
	if not r.tier_timers:
		return true
	return state.tick >= r.tier_unlock_ticks[tier]


## Seconds until tier [param tier] unlocks (0 when it is unlocked, always without tier timers; -1 for a tier outside 0..5 or
## without an economy).
static func tier_unlock_in_s(state: MatchState, tier: int) -> float:
	var r := state.economy
	if r == null or tier < 0 or tier >= r.tier_unlock_ticks.size():
		return -1.0
	if not r.tier_timers:
		return 0.0
	return maxf(float(r.tier_unlock_ticks[tier] - state.tick) / float(r.tick_hz), 0.0)


## What the active tank of [param t] is worth for its bounty ([method family_worth] of its active family + the **full price** of every stat item it
## carries, [member ItemDef.price]; repair kits and binoculars do not count, as before). 0 without an economy.
static func worth_of(state: MatchState, t: TankState) -> int:
	if state.economy == null or t.econ == null:
		return 0
	var worth := family_worth(state, t, t.tank_id)
	for id in t.econ.slot_item:   # the stat items it carries count with their full price (ADR 0040); the family sale does not include them
		var it := state.economy.item(id) if id != "" else null
		if it != null and it.kind == ItemDef.KIND_STAT:
			worth += it.price
	return worth


## What family [param family_id] owned by [param t] is worth for the **bounty**: the base (the tank's `price`, or `free_tank_price`
## for a price-0 tier 0 starter) + the gold fees paid on its XP upgrades ([member OwnedFamily.fees_paid]) + the prices of every
## old-path upgrade owned in it (configurations, guns, kits, engines **without** `xp`; the stock configuration and gun cost 0).
## 0 without an economy; just the base when the family is not owned. The tank sale uses [method family_sale_worth] instead.
static func family_worth(state: MatchState, t: TankState, family_id: String) -> int:
	return _worth(state, t, family_id, true)


## What family [param family_id] sells for before the fraction ([method Shop.tank_sale_value]): like [method family_worth] but the base
## is the real `price`, so a free starter (price 0) counts only its fees: `free_tank_price` is a bounty / worth base, never money back
## (selling a free tank and buying it again for 0 would otherwise print gold).
static func family_sale_worth(state: MatchState, t: TankState, family_id: String) -> int:
	return _worth(state, t, family_id, false)


static func _worth(state: MatchState, t: TankState, family_id: String, free_base: bool) -> int:
	if state.economy == null or t.econ == null:
		return 0
	var data := state.economy.db.tank(family_id)
	var worth := int(data.get("price", 0))
	if worth == 0 and free_base:
		worth = state.economy.free_tank_price
	var fam := t.econ.family(family_id)
	if fam == null:
		return worth
	worth += fam.fees_paid
	for id in fam.configs:
		if not TankXp.config_has_xp(data, id):
			worth += Shop.config_price(data, id)
	for key in fam.guns:
		var parts := key.split("/")
		if not TankXp.gun_has_xp(data, parts[0], parts[1]):
			worth += Shop.gun_price(data, parts[0], parts[1])
	for id in fam.kits:
		worth += Shop.kit_price(data, id)
	for id in fam.engines:
		worth += Shop.engine_price(data, id)
	return worth


## The bounty of tank [param t] if it were destroyed now: `bounty_base + bounty_worth_mult * worth` ([method worth_of]), rounded to
## whole gold; computed in integers with the per-mille of the multiplier (`(worth * permille + 500) / 1000`). 0 without an economy.
@warning_ignore("integer_division")
static func bounty_of(state: MatchState, t: TankState) -> int:
	if state.economy == null or t.econ == null:
		return 0
	return state.economy.bounty_base + (worth_of(state, t) * state.economy.bounty_worth_permille + 500) / 1000


## Passive gold per payment at the current match time (what each tank gets every `passive.tick_s` seconds).
static func passive_amount(state: MatchState) -> int:
	return state.economy.passive_amount(state.tick) if state.economy != null else 0


# --- paying -----------------------------------------------------------------------------------------------------

## Pays [param amount] (> 0) to [param t] for [param reason] (`wave` / `bounty` / `assist` / `depot`) and sends the `gold` event
## with the position [param pos] it came from.
static func pay(state: MatchState, t: TankState, amount: int, reason: String, pos: Vector2, events: Array[SimEvent]) -> void:
	if t.econ == null or amount <= 0:
		return
	t.econ.gold += amount
	events.append(SimEvent.new(state.tick, &"gold", {"tank": t.id, "amount": amount, "reason": reason, "gold": t.econ.gold,
			"pos": SimEvent.vec(pos)}))


## One shell hit on [param target] (any damage source): damage > 0 stops a running repair kit ([method Items.on_damage]) and, when
## [param shooter] is an enemy tank, enters the economy damage record (shooter id -> this tick) that assists read.
## [param shooter] null = a wave unit's shell.
static func on_hit(state: MatchState, shooter: TankState, target: TankState, damage: int, events: Array[SimEvent]) -> void:
	if target.econ == null or damage <= 0:
		return
	if shooter != null and shooter.team != target.team:
		target.econ.damagers[shooter.id] = state.tick
	Items.on_damage(state, target, events)


## After the shell phase (step 6 of [method Match.step]): pays the wave gold of every unit destroyed and the bounty / assists of
## every tank destroyed in the events [param from_index] .. end (this phase's events), in event order.
static func after_shell_phase(state: MatchState, events: Array[SimEvent], from_index: int) -> void:
	if state.economy == null:
		return
	var n := events.size()
	for i in range(from_index, n):
		var e := events[i]
		if e.type == &"unit_destroyed":
			_pay_wave(state, e, events)
		elif e.type == &"tank_destroyed":
			_pay_bounty(state, e, events)


@warning_ignore("integer_division")
static func _pay_wave(state: MatchState, e: SimEvent, events: Array[SimEvent]) -> void:
	var r := state.economy
	var gold := int(r.wave_gold.get(str(e.data["kind"]), 0))
	if gold <= 0:
		return
	var pos := Vector2(float(e.data["pos"][0]), float(e.data["pos"][1]))
	var team := 1 - int(e.data["team"])
	var near: Array[TankState] = []
	for t in state.tanks:
		if t.team == team and t.alive and t.econ != null and t.pos.distance_to(pos) <= r.wave_share_radius_m:
			near.append(t)
	if near.is_empty():
		return
	var share := gold / near.size()
	for t in near:
		pay(state, t, share, "wave", pos, events)


@warning_ignore("integer_division")
static func _pay_bounty(state: MatchState, e: SimEvent, events: Array[SimEvent]) -> void:
	var r := state.economy
	var victim := state.tanks[int(e.data["tank"])]
	if victim.econ == null:
		return
	var by := int(e.data["by"])
	var damagers := victim.econ.damagers
	victim.econ.damagers = {}
	if by >= 0 and state.tanks[by].team == victim.team:
		return   # a team kill pays nothing
	var amount := bounty_of(state, victim)
	var pos := victim.pos
	var assists: Array[int] = []
	var ids: Array = damagers.keys()
	ids.sort()
	for id: int in ids:
		if id != by and state.tanks[id].team != victim.team and state.tick - int(damagers[id]) <= r.assist_window_ticks:
			assists.append(id)
	events.append(SimEvent.new(state.tick, &"bounty", {"killer": by, "victim": victim.id, "amount": amount, "assists": assists}))
	if by >= 0:
		pay(state, state.tanks[by], amount, "bounty", pos, events)
	if not assists.is_empty():
		var share := (amount * r.assist_share_permille / 1000) / assists.size()
		for id in assists:
			pay(state, state.tanks[id], share, "assist", pos, events)


## Income of this tick (step 6c, before the depot capture): the depot pay every `depot_tick_s`, the silent passive income every
## `passive.tick_s`, never at tick 0.
static func step_income(state: MatchState, events: Array[SimEvent]) -> void:
	var r := state.economy
	if r == null or state.tick <= 0:
		return
	if state.tick % r.depot_tick_ticks == 0:
		for d in state.depots:
			for t in state.tanks:
				if t.team == d.owner:
					pay(state, t, r.depot_income, "depot", d.pos, events)
	if state.tick % r.passive_tick_ticks == 0:
		var amount := r.passive_amount(state.tick)
		for t in state.tanks:
			if t.econ != null:
				t.econ.gold += amount

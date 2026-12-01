class_name Items
extends RefCounted
## Inventory items of match mode (ADR 0035, design/specs/progression.md "Inventory items", `data/items.json`). Stateless; the
## state is [member TankEconomy.slot_item] / `slot_count` / the item statuses, the numbers are [ItemDef]. A tank without an economy
## (duel, sandbox) uses no items.
##
## **Using** (`TankCommand.use_item` = slot 0..3, handled by [method Match.step] in 1b after the shop): refused with `item_refused
## {tank, slot, reason}`, reason one of `not_match`, `dead`, `unknown` (no such slot), `empty_slot`, `passive`, `full_hp`,
## `cooldown`, `running`; otherwise `item_used {tank, slot, item}`. [method check] gives the same reason without acting.
## - **repair_kit**: one is used up (when `consumable`), the tank heals `heal_frac` of its max hp evenly over `duration_s` (whole
##   HP: the total is rounded, the share of tick k is `floor(total * k / n) - floor(total * (k - 1) / n)`, never past max hp),
##   `tank_healed {tank, amount, hp, source: repair_kit}` at most once a second and when it ends; **taking damage > 0 or dying
##   cancels it** (`item_ended {tank, item, reason: hit}`), a shop swap that changes the max hp cancels it too (reason `swap`),
##   and it ends by itself with reason `done`. The item's cooldown starts at
##   use. Refused at full hp, while it is running, or on cooldown.
## - **binoculars** (passive): while carried and the tank stands still (|speed| below `still_speed_mps`, the turret may turn) for
##   `still_delay_s`, its sight grows by `sight_add_m` ([method sight_bonus], read by [method Vision.own_range]) until it moves or
##   dies or the binoculars are sold ([method on_binoculars_removed]); `binoculars {tank, on}` on each change. Using its slot is
##   refused `passive`. A passive item is carried at most once (buying it again is refused `owned`).


## Why tank [param t] cannot use slot [param slot] now, "" = it can.
static func check(state: MatchState, t: TankState, slot: int) -> String:
	var r := state.economy
	if r == null or t.econ == null:
		return "not_match"
	if not t.alive:
		return "dead"
	if slot < 0 or slot >= t.econ.slot_item.size():
		return "unknown"
	var id := t.econ.slot_item[slot]
	if id == "":
		return "empty_slot"
	var it := r.item(id)
	if it == null:
		return "unknown"
	if it.passive:
		return "passive"
	if it.kind == ItemDef.KIND_REPAIR_KIT:
		if t.econ.repair_active():
			return "running"
		if state.tick < int(t.econ.item_ready.get(id, 0)):
			return "cooldown"
		if t.hp >= t.max_hp:
			return "full_hp"
	return ""


## Seconds until [param t] can use [param item_id] again (0 = ready).
static func cooldown_left_s(state: MatchState, t: TankState, item_id: String) -> float:
	if state.economy == null or t.econ == null:
		return 0.0
	return maxf(float(int(t.econ.item_ready.get(item_id, 0)) - state.tick) / float(state.economy.tick_hz), 0.0)


## Sight bonus (m) of the binoculars of [param t] right now (0 unless they are on).
static func sight_bonus(t: TankState) -> float:
	return t.econ.bino_add_m if t.econ != null and t.econ.bino_on else 0.0


## Handles `use_item` [param slot] of [param t] (a request of the command): the refusal or the effect, with its event.
static func use(state: MatchState, t: TankState, slot: int, events: Array[SimEvent]) -> void:
	var reason := check(state, t, slot)
	if reason != "":
		events.append(SimEvent.new(state.tick, &"item_refused", {"tank": t.id, "slot": slot, "reason": reason}))
		return
	var e := t.econ
	var id := e.slot_item[slot]
	var it := state.economy.item(id)
	events.append(SimEvent.new(state.tick, &"item_used", {"tank": t.id, "slot": slot, "item": id}))
	if it.consumable:
		e.slot_count[slot] -= 1
		if e.slot_count[slot] <= 0:
			e.slot_item[slot] = ""
			e.slot_count[slot] = 0
	e.item_ready[id] = state.tick + it.cooldown_ticks
	if it.kind == ItemDef.KIND_REPAIR_KIT:
		e.repair_item = id
		e.repair_start_tick = state.tick
		e.repair_end_tick = state.tick + it.duration_ticks
		e.repair_total = roundi(it.heal_frac * float(t.max_hp))
		e.repair_done = 0
		e.repair_report_hp = 0
		e.repair_report_tick = state.tick


## The tank took damage > 0 (also the killing hit): a running repair kit is cancelled (`item_ended` reason `hit`).
static func on_damage(state: MatchState, t: TankState, events: Array[SimEvent]) -> void:
	if t.econ != null and t.econ.repair_active():
		_end_repair(state, t, "hit", events)


## Ends a running repair kit of [param t] for [param reason] (`item_ended`; `swap` = a def swap changed the max hp). No-op when none runs.
static func cancel_repair(state: MatchState, t: TankState, reason: String, events: Array[SimEvent]) -> void:
	if t.econ != null and t.econ.repair_active():
		_end_repair(state, t, reason, events)


## The binoculars of [param t] are gone (sold): the bonus ends at once (`binoculars {tank, on: false}` when it was on), unless the
## tank still carries binoculars in another slot.
static func on_binoculars_removed(state: MatchState, t: TankState, events: Array[SimEvent]) -> void:
	var e := t.econ
	if e == null or e.carries_kind(state.economy, ItemDef.KIND_BINOCULARS):
		return
	var was_on := e.bino_on
	e.bino_on = false
	e.bino_add_m = 0.0
	e.still_ticks = 0
	if was_on:
		events.append(SimEvent.new(state.tick, &"binoculars", {"tank": t.id, "on": false}))


## Item statuses of this tick (step 6b, after the shell phase): the repair kit heals its share and ends, the binoculars count the
## still time and switch on / off. Tanks in id order.
static func step(state: MatchState, events: Array[SimEvent]) -> void:
	var r := state.economy
	if r == null:
		return
	for t in state.tanks:
		var e := t.econ
		if e == null:
			continue
		if e.repair_active():
			if not t.alive:
				_end_repair(state, t, "hit", events)   # (a death that no hit reported, e.g. a respawn reset)
			else:
				_step_repair(state, t, events)
		var was_on := e.bino_on
		_step_binoculars(state, t, r)
		if e.bino_on != was_on:
			events.append(SimEvent.new(state.tick, &"binoculars", {"tank": t.id, "on": e.bino_on}))


static func _step_repair(state: MatchState, t: TankState, events: Array[SimEvent]) -> void:
	var e := t.econ
	var n := e.repair_end_tick - e.repair_start_tick
	var k := mini(state.tick - e.repair_start_tick + 1, n)
	@warning_ignore("integer_division")
	var due := e.repair_total * k / n
	var heal := mini(due - e.repair_done, t.max_hp - t.hp)
	e.repair_done = due
	if heal > 0:
		t.hp += heal
		e.repair_report_hp += heal
	var done := state.tick + 1 >= e.repair_end_tick
	if e.repair_report_hp > 0 and (done or state.tick - e.repair_report_tick >= state.economy.tick_hz):
		events.append(SimEvent.new(state.tick, &"tank_healed", {"tank": t.id, "amount": e.repair_report_hp, "hp": t.hp,
				"source": "repair_kit"}))
		e.repair_report_hp = 0
		e.repair_report_tick = state.tick
	if done:
		_end_repair(state, t, "done", events)


static func _end_repair(state: MatchState, t: TankState, reason: String, events: Array[SimEvent]) -> void:
	var e := t.econ
	if e.repair_report_hp > 0:
		events.append(SimEvent.new(state.tick, &"tank_healed", {"tank": t.id, "amount": e.repair_report_hp, "hp": t.hp,
				"source": "repair_kit"}))
	events.append(SimEvent.new(state.tick, &"item_ended", {"tank": t.id, "item": e.repair_item, "reason": reason}))
	e.repair_end_tick = -1
	e.repair_item = ""
	e.repair_total = 0
	e.repair_done = 0
	e.repair_report_hp = 0


static func _step_binoculars(state: MatchState, t: TankState, r: EconomyRules) -> void:
	var e := t.econ
	var bino: ItemDef = null
	for id in e.slot_item:
		if id != "" and r.item(id).kind == ItemDef.KIND_BINOCULARS:
			bino = r.item(id)
			break
	if bino == null or not t.alive or absf(t.speed) >= bino.still_speed_mps:
		e.still_ticks = 0
		e.bino_on = false
		e.bino_add_m = 0.0
		return
	e.still_ticks += 1
	if e.still_ticks >= bino.still_delay_ticks:
		e.bino_on = true
		e.bino_add_m = bino.sight_add_m

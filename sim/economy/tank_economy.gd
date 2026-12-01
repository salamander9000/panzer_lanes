class_name TankEconomy
extends RefCounted
## The match economy state of one tank (seat): gold, owned families, inventory, item statuses. Exists only in match mode
## ([member TankState.econ] is null otherwise) and is hashed there. It survives death and respawn. The numbers are
## [EconomyRules]; the rules are [Economy], [Shop], [Items]. The view reads it (and the helpers) and never changes it.

## Whole gold.
var gold: int = 0
## Family id -> [OwnedFamily], in the order bought (the active family is `TankState.tank_id`).
var owned: Dictionary = {}
## Inventory: one entry per slot, the item id (`""` = empty) and how many of it the slot holds.
var slot_item: Array[String] = []
var slot_count: Array[int] = []
## Item id -> tick the item can be used again.
var item_ready: Dictionary = {}
## Repair kit running: end tick (-1 = none), the item id, the total HP it heals, the HP already healed, and the HP healed
## since the last `tank_healed` event (+ the tick it was sent).
var repair_end_tick: int = -1
var repair_start_tick: int = 0
var repair_item: String = ""
var repair_total: int = 0
var repair_done: int = 0
var repair_report_hp: int = 0
var repair_report_tick: int = 0
## Binoculars: ticks the tank has stood still while carrying them, whether the sight bonus is on, and the bonus in m (set when on).
var still_ticks: int = 0
var bino_on: bool = false
var bino_add_m: float = 0.0
## Economy damage record: attacking tank id -> last tick it damaged this tank (for assists; not [member CrewState.damagers]).
var damagers: Dictionary = {}


## True while a repair kit is healing.
func repair_active() -> bool:
	return repair_end_tick >= 0


## The family record of [param family_id], null when not owned.
func family(family_id: String) -> OwnedFamily:
	var f: Variant = owned.get(family_id)
	return f as OwnedFamily


## True when the tank owns the family [param family_id].
func owns_family(family_id: String) -> bool:
	return owned.has(family_id)


## Slot of the first stack of [param item_id] with room (`max_stack`), else the first empty slot, else -1.
func slot_for(item_id: String, max_stack: int) -> int:
	for i in slot_item.size():
		if slot_item[i] == item_id and slot_count[i] < max_stack:
			return i
	for i in slot_item.size():
		if slot_item[i] == "":
			return i
	return -1


## True when a slot holds the item [param item_id].
func carries_item(item_id: String) -> bool:
	return slot_item.has(item_id)


## True when a slot holds the item of kind [param kind] (looked up by [param rules]).
func carries_kind(rules: EconomyRules, kind: String) -> bool:
	for id in slot_item:
		if id != "":
			var it := rules.item(id)
			if it != null and it.kind == kind:
				return true
	return false


func hash_into(ctx: HashCtx) -> void:
	ctx.put_int(gold)
	ctx.put_int(owned.size())
	for fid: String in owned:   # insertion order = purchase order (deterministic)
		ctx.put_string(fid)
		(owned[fid] as OwnedFamily).hash_into(ctx)
	ctx.put_int(slot_item.size())
	for i in slot_item.size():
		ctx.put_string(slot_item[i])
		ctx.put_int(slot_count[i])
	var keys: Array = item_ready.keys()
	keys.sort()
	ctx.put_int(keys.size())
	for k: String in keys:
		ctx.put_string(k)
		ctx.put_int(int(item_ready[k]))
	ctx.put_int(repair_end_tick)
	ctx.put_int(repair_start_tick)
	ctx.put_string(repair_item)
	ctx.put_int(repair_total)
	ctx.put_int(repair_done)
	ctx.put_int(repair_report_hp)
	ctx.put_int(repair_report_tick)
	ctx.put_int(still_ticks)
	ctx.put_bool(bino_on)
	ctx.put_float(bino_add_m)
	var ids: Array = damagers.keys()
	ids.sort()
	ctx.put_int(ids.size())
	for id: int in ids:
		ctx.put_int(id)
		ctx.put_int(int(damagers[id]))

class_name ShopModel
extends RefCounted
## The pure view model of the HQ shop panel ([ShopPanel]) and the economy HUD: how the sim's offers (`Shop.tank_grid`,
## `Shop.upgrade_offers`, `Shop.item_offers`) become cells, states and words, and the small helpers of the gold popups and tier
## notices. **No rules here**: whether something can be bought is the sim's `reason` of the offer ([Shop.check]); this only
## classifies it for colour, turns the reason into text (`hud.json` `shop.reasons`) and lays the grid out. Tested in
## tests/unit/test_shop_view.gd.

const ACTIVE: String = "active"
const OWNED: String = "owned"
const BUYABLE: String = "buyable"
const LOCKED: String = "locked"
const PLANNED: String = "planned"


## The look state of one offer (a tank offer of `Shop.tank_offers` or an upgrade offer of `Shop.upgrade_offers`): `active` (the tank
## you drive / the equipped upgrade), `planned` (not built), `owned` (yours and the sim lets you switch / equip it), `buyable` (the sim
## lets you buy it), else `locked` (greyed, the sim's reason says why).
static func offer_state(o: Dictionary) -> String:
	if bool(o.get("planned", false)):
		return PLANNED
	if bool(o.get("active", false)) or bool(o.get("equipped", false)):
		return ACTIVE
	var ok := str(o.get("reason", "")) == ""
	if bool(o.get("owned", false)):
		return OWNED if ok else LOCKED
	return BUYABLE if ok else LOCKED


## Seconds as "m:ss" (rounded up, never negative).
static func mmss(seconds: float) -> String:
	var s := maxi(int(ceil(seconds)), 0)
	return "%d:%02d" % [s / 60, s % 60]


## [param o] with the artillery refusal ([method Abilities.shop_refusal]: `deployed` while the tank is deploying, deployed or packing) as its
## `reason`, so the button greys out and says why; [param o] itself when it has no refusal, already has a reason, is the active / equipped
## one or is not built. The sim refuses the action all the same (`shop_refused`): this only shows it.
static func with_refusal(o: Dictionary, refusal: String) -> Dictionary:
	if refusal == "" or str(o.get("reason", "")) != "" or bool(o.get("planned", false)) or bool(o.get("active", false)) \
			or bool(o.get("equipped", false)):
		return o
	var out := o.duplicate()
	out["reason"] = refusal
	return out


## The words of a sim reason ([param texts] = `hud.json` `shop.reasons`). [param ctx]: `unlock_in_s` (tier_locked), `need_gold`
## (gold: price minus the gold you have), `requires_name` (requires). "" for no reason; an unknown reason shows itself.
static func reason_text(reason: String, texts: Dictionary, ctx: Dictionary = {}) -> String:
	if reason == "":
		return ""
	var t := str(texts.get(reason, reason))
	match reason:
		"tier_locked":
			return t % mmss(float(ctx.get("unlock_in_s", 0.0)))
		"gold":
			return t % maxi(int(ctx.get("need_gold", 0)), 0)
		"requires":
			return t % str(ctx.get("requires_name", ""))
	return t


## The second line of a shop button for [param o]: the state in words or the price and, when greyed, the reason. [param gold] is the
## gold of the tank, [param lines] = `hud.json` `shop.lines`, [param reasons] = `shop.reasons`, [param ctx] as for [method reason_text]
## (`need_gold` is filled in here from the price when missing).
static func line_for(o: Dictionary, gold: int, lines: Dictionary, reasons: Dictionary, ctx: Dictionary = {}) -> String:
	var state := offer_state(o)
	var price := int(o.get("price", 0))
	match state:
		ACTIVE:
			return str(lines["active"]) if o.has("active") else str(lines["equipped"])
		PLANNED:
			return str(reasons["planned"])
		OWNED:
			return str(lines["owned"]) if o.has("active") else str(lines["owned_short"])
		BUYABLE:
			return str(lines["price"]) % price if price > 0 else str(lines["free"])
	var c := ctx.duplicate()
	if not c.has("need_gold"):
		c["need_gold"] = price - gold
	if not c.has("unlock_in_s"):
		c["unlock_in_s"] = float(o.get("unlock_in_s", 0.0))
	var why := reason_text(str(o.get("reason", "")), reasons, c)
	if bool(o.get("owned", false)) or price <= 0 or str(o.get("reason", "")) in ["gold", "requires"]:
		return why   # the reason says it all ("need 120 more"); an owned one has no price to show
	return "%d - %s" % [price, why]


## The grid for the panel: 6 tier rows, each `{tier, unlock_in_s, cells}` with one cell `{role, offers}` per role of [param roles]
## (an offer with a role the grid has no column for, e.g. "", goes to the first column). [param grid] = `Shop.tank_grid`.
static func grid_rows(grid: Array[Dictionary], roles: Array[String]) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for tier in grid.size():
		var by_role: Dictionary = grid[tier]
		var cells: Array[Dictionary] = []
		for role in roles:
			cells.append({"role": role, "offers": (by_role.get(role, []) as Array).duplicate()})
		var unlock := 0.0
		for key: String in by_role:
			if not roles.has(key) and not (by_role[key] as Array).is_empty():
				(cells[0]["offers"] as Array).append_array(by_role[key])
		for c in cells:
			for o: Dictionary in c["offers"]:
				unlock = float(o.get("unlock_in_s", 0.0))
		rows.append({"tier": tier, "unlock_in_s": unlock, "cells": cells})
	return rows


# --- gold popups -------------------------------------------------------------------------------------------------------

## Adds [param amount] gold of [param reason] at [param pos] (sim plane) at tick [param tick] to [param list] (popups `{reason, amount,
## pos, tick, age}`): it joins the last popup of the same reason that is at most `merge_ticks` old (and, for a world popup, within
## `merge_radius_m`), else it is a new one. [param cfg] = `hud.json` `economy.popup`. Returns the popup it went to.
static func add_popup(list: Array[Dictionary], reason: String, amount: int, pos: Vector2, tick: int, cfg: Dictionary) -> Dictionary:
	var world := is_world(reason, cfg)
	for i in range(list.size() - 1, -1, -1):
		var p := list[i]
		if p["reason"] != reason or tick - int(p["tick"]) > int(cfg["merge_ticks"]):
			continue
		if world and (p["pos"] as Vector2).distance_to(pos) > float(cfg["merge_radius_m"]):
			continue
		p["amount"] = int(p["amount"]) + amount
		p["age"] = 0.0
		return p
	var np := {"reason": reason, "amount": amount, "pos": pos, "tick": tick, "age": 0.0}
	list.append(np)
	return np


## True when gold of [param reason] floats at a world position (`economy.popup.world_reasons`), else it is a line by the counter.
static func is_world(reason: String, cfg: Dictionary) -> bool:
	return (cfg["world_reasons"] as Array).has(reason)


## The text of a popup ("+30", "+10 depot"; an unknown reason is "+N reason").
static func popup_text(p: Dictionary, cfg: Dictionary) -> String:
	var texts: Dictionary = cfg["texts"]
	var reason := str(p["reason"])
	if texts.has(reason):
		return str(texts[reason]) % int(p["amount"])
	return "+%d %s" % [int(p["amount"]), reason]


## Ages the popups by [param delta] seconds and drops the ones older than their life (`world_s` / `line_s`).
static func age_popups(list: Array[Dictionary], delta: float, cfg: Dictionary) -> void:
	for p in list:
		p["age"] = float(p["age"]) + delta
	var keep: Array[Dictionary] = []
	for p in list:
		if float(p["age"]) < float(cfg["world_s" if is_world(str(p["reason"]), cfg) else "line_s"]):
			keep.append(p)
	list.clear()
	list.append_array(keep)


# --- tier notice ----------------------------------------------------------------------------------------------------------

## Tiers that are unlocked in [param now] but were not in [param prev] (both indexed by tier), ascending.
static func newly_unlocked(prev: Array[bool], now: Array[bool]) -> Array[int]:
	var out: Array[int] = []
	for i in now.size():
		if now[i] and not (i < prev.size() and prev[i]):
			out.append(i)
	return out

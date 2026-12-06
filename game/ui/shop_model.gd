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
## Item offer states ([method item_state]): `held` = a passive item you carry, `higher` = a higher level of it is carried.
const HELD: String = "held"
const HIGHER: String = "higher"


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


## The words of a sim reason ([param texts] = `hud.json` `shop.reasons`). [param ctx]: `need_gold`
## (gold: price minus the gold you have), `need_xp` (xp: the XP cost minus the tank's XP), `requires_name` (requires). "" for no reason; an unknown reason shows itself.
static func reason_text(reason: String, texts: Dictionary, ctx: Dictionary = {}) -> String:
	if reason == "":
		return ""
	var t := str(texts.get(reason, reason))
	match reason:
		"gold":
			return t % maxi(int(ctx.get("need_gold", 0)), 0)
		"xp":
			return t % maxi(int(ctx.get("need_xp", 0)), 0)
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
	var why := reason_text(str(o.get("reason", "")), reasons, c)
	if bool(o.get("owned", false)) or price <= 0 or str(o.get("reason", "")) in ["gold", "requires"]:
		return why   # the reason says it all ("need 120 more"); an owned one has no price to show
	return "%d - %s" % [price, why]


## The grid for the panel: 6 tier rows, each `{tier, cells}` with one cell `{role, offers}` per role of [param roles]
## (an offer with a role the grid has no column for, e.g. "", goes to the first column). [param grid] = `Shop.tank_grid`.
static func grid_rows(grid: Array[Dictionary], roles: Array[String]) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for tier in grid.size():
		var by_role: Dictionary = grid[tier]
		var cells: Array[Dictionary] = []
		for role in roles:
			cells.append({"role": role, "offers": (by_role.get(role, []) as Array).duplicate()})
		for key: String in by_role:
			if not roles.has(key) and not (by_role[key] as Array).is_empty():
				(cells[0]["offers"] as Array).append_array(by_role[key])
		rows.append({"tier": tier, "cells": cells})
	return rows


# --- refusals, names, compare deltas (shop drawer) -------------------------------------------------------------------------

## What a refused row says in the drawer's footer (B288), from the sim's [param reason] code only: `{reason, text, detail}`. `text` = the words of
## `hud.json` `shop.reasons` ([method reason_text]), `detail` = what is missing in numbers (`shop.footer`: "gold 1250 / 1300", "Tank XP 45 / 60",
## "HQ 212 m away"), "" for a reason that has none. [param ctx]: `need_gold`, `need_xp`, `requires_name` (as [method reason_text]), `gold` / `price`
## (gold you have / the price), `xp` / `xp_cost` (the tank's XP / the cost), `hq_m` (distance to the HQ, INF = unknown). Pure; no rule of its own.
static func refusal(reason: String, ctx: Dictionary, reasons: Dictionary, footer: Dictionary) -> Dictionary:
	var detail := ""
	match reason:
		"gold":
			detail = str(footer["gold"]) % [int(ctx.get("gold", 0)), int(ctx.get("price", 0))]
		"xp":
			detail = str(footer["xp"]) % [int(ctx.get("xp", 0)), int(ctx.get("xp_cost", 0))]
		"out_of_range":
			var d := float(ctx.get("hq_m", INF))
			if d != INF:
				detail = str(footer["out_of_range"]) % roundi(d)
	return {"reason": reason, "text": reason_text(reason, reasons, ctx), "detail": detail}


## A configuration name split at its arrows (B295): `{title, guns}`. "3.7 cm KwK 36 -> 5 cm KwK 39 L/60" gives the title "3.7 cm KwK 36" and the guns
## `["3.7 cm KwK 36", "5 cm KwK 39 L/60"]`; "M36 Jackson (3-inch -> 90 mm M3)" the title "M36 Jackson" and the guns inside the brackets. A name without an
## arrow is its own title and has no guns. Display only; the data names stay as they are.
static func split_arrow(name: String) -> Dictionary:
	if not name.contains(" -> "):
		return {"title": name, "guns": [] as Array[String]}
	var inner := name
	var title := ""
	var open := name.find("(")
	var close := name.rfind(")")
	if open >= 0 and close > open and name.substr(open, close - open).contains(" -> "):
		title = name.substr(0, open).strip_edges()
		inner = name.substr(open + 1, close - open - 1)
	var guns: Array[String] = []
	for g in inner.split(" -> "):
		guns.append(g.strip_edges())
	return {"title": title if title != "" else guns[0], "guns": guns}


## One compare part `{text, good}`: [param text] and the verdict of the change [param delta]: +1 better, -1 worse, 0 none (a lower value is better when
## [param lower_is_better], e.g. reload).
static func delta_part(text: String, delta: float, lower_is_better: bool = false) -> Dictionary:
	var good := 0
	if not is_zero_approx(snappedf(delta, 0.1)):
		good = 1 if (delta < 0.0) == lower_is_better else -1
	return {"text": text, "good": good}


## [param parts] ([method delta_part]s) as BBCode for a RichTextLabel: better in [param up], worse in [param down] (colours), the rest as it is.
static func parts_bbcode(parts: Array[Dictionary], up: Color, down: Color, gap: String = "  ") -> String:
	var out := PackedStringArray()
	for p in parts:
		var t := str(p["text"]).replace("[", "[lb]")
		match int(p["good"]):
			1:
				out.append("[color=#%s]%s[/color]" % [up.to_html(false), t])
			-1:
				out.append("[color=#%s]%s[/color]" % [down.to_html(false), t])
			_:
				out.append(t)
	return gap.join(out)


## The plain text of [param parts] (what the BBCode of [method parts_bbcode] shows).
static func parts_text(parts: Array[Dictionary], gap: String = "  ") -> String:
	var out := PackedStringArray()
	for p in parts:
		out.append(str(p["text"]))
	return gap.join(out)


# --- items ---------------------------------------------------------------------------------------------------------------

## The look state of an item offer ([Shop.item_offers]): `held` (a passive item you carry), `higher` (a higher level is carried), `buyable`
## (the sim lets you buy it), else `locked` (the sim's reason says why). The sim's reason decides; this only classifies it.
static func item_state(o: Dictionary) -> String:
	var reason := str(o.get("reason", ""))
	if reason == "":
		return BUYABLE
	if reason == "owned":
		return HELD if int(o.get("carried", 0)) > 0 else HIGHER
	return LOCKED


## The button look ([constant ACTIVE] ... [constant LOCKED]) of an [method item_state]: held = the blue "yours" look, buyable = gold, the rest grey.
static func item_look(state: String) -> String:
	return ACTIVE if state == HELD else (BUYABLE if state == BUYABLE else LOCKED)


## A number for an effect text: signed, a whole number without decimals, else one decimal ("+8", "-6", "+6.5", "0").
static func signed_number(v: float) -> String:
	var r := snappedf(v, 0.1)
	if is_zero_approx(r):
		return "0"
	var body := str(int(absf(r))) if is_equal_approx(absf(r), roundf(absf(r))) else "%.1f" % absf(r)
	return ("+" if r > 0.0 else "-") + body


## The effect parts of [param stats] (stat -> `{flat?, pct?}`) as plain texts, e.g. `["+12 % HP", "+12 % armour"]`: per stat its flat part (times the effect's optional `flat_scale`) then its pct
## part (a pct is shown x100), stats in `cfg.stat_order`. [param cfg] = `hud.json` `shop.items` (`effects`, `stat_order`); an unknown stat shows as "{v} stat".
static func effect_parts(stats: Dictionary, cfg: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var order: Array = cfg["stat_order"]
	var keys: Array = stats.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool:
		var ia := order.find(a) if order.has(a) else order.size()
		var ib := order.find(b) if order.has(b) else order.size()
		return ia < ib or (ia == ib and str(a) < str(b)))
	var effects: Dictionary = cfg["effects"]
	for stat: String in keys:
		var d: Dictionary = stats[stat]
		var t: Dictionary = effects.get(stat, {})
		if d.has("flat") and not is_zero_approx(float(d["flat"])):
			# `flat_scale` (optional, default 1): a flat stat stored as a fraction shows x100 (ricochet_own 0.04 -> "+4 % own bounce"); a negative scale
			# flips the sign for a stat that works against the target (ricochet_target 0.04 -> "-4 % target bounce")
			var scale := float(t.get("flat_scale", 1.0))
			out.append(str(t.get("flat", "{v} " + stat)).replace("{v}", signed_number(float(d["flat"]) * scale)))
		if d.has("pct") and not is_zero_approx(float(d["pct"])):
			out.append(str(t.get("pct", "{v} % " + stat)).replace("{v}", signed_number(float(d["pct"]) * 100.0)))
	return out


## [method effect_parts] joined with `cfg.join` ("" for no stats).
static func effect_text(stats: Dictionary, cfg: Dictionary) -> String:
	return str(cfg["join"]).join(effect_parts(stats, cfg))


## The stats of every carried item summed per stat: [param inv] = [Shop.inventory] entries; `{stat: {flat, pct}}` (a stat that sums to nothing is left
## out). It is the plain sum the Alt panel lists; the tank's real value also goes through the sim's caps.
static func sum_stats(inv: Array[Dictionary]) -> Dictionary:
	var out: Dictionary = {}
	for e in inv:
		var stats: Dictionary = e.get("stats", {})
		for stat: String in stats:
			var d: Dictionary = stats[stat]
			var sum: Dictionary = out.get(stat, {"flat": 0.0, "pct": 0.0})
			sum["flat"] = float(sum["flat"]) + float(d.get("flat", 0.0)) * maxi(int(e.get("count", 1)), 1)
			sum["pct"] = float(sum["pct"]) + float(d.get("pct", 0.0)) * maxi(int(e.get("count", 1)), 1)
			out[stat] = sum
	for stat: String in out.keys():
		var sum: Dictionary = out[stat]
		if is_zero_approx(float(sum["flat"])):
			sum.erase("flat")
		if is_zero_approx(float(sum["pct"])):
			sum.erase("pct")
		if sum.is_empty():
			out.erase(stat)
	return out


## The lines of the Alt panel's item section: the summed bonus of what [param inv] carries, one line per effect part ([method effect_parts]).
static func bonus_lines(inv: Array[Dictionary], cfg: Dictionary) -> Array[String]:
	return effect_parts(sum_stats(inv), cfg)


## The slot of the first stack of [param id] in [param inv] ([Shop.inventory]), -1 when it is not carried.
static func slot_of(inv: Array[Dictionary], id: String) -> int:
	for e in inv:
		if str(e["item"]) == id:
			return int(e["slot"])
	return -1


## The names of the items a purchase of [param o] would eat (its `consumes` slots of [param inv]).
static func consumed_names(o: Dictionary, inv: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for i: int in o.get("consumes", []):
		if i >= 0 and i < inv.size() and str(inv[i]["item"]) != "":
			out.append(str(inv[i]["name"]))
	return out


## The footer of an item cell: "in slot 3" for a carried passive item, "higher level owned", the gold you still need, the sim's reason, or the price
## ("350 gold"; "300 gold, uses Sandbags" when the purchase eats a part you hold). The price is what **this tank pays now** (`cost`), not the full
## price. [param texts] = `hud.json` `shop.items.texts`, [param reasons] = `shop.reasons`, [param inv] = [Shop.inventory].
static func item_line(o: Dictionary, gold: int, texts: Dictionary, reasons: Dictionary, inv: Array[Dictionary]) -> String:
	var cost := int(o.get("cost", o.get("price", 0)))
	match item_state(o):
		HELD:
			var slot := slot_of(inv, str(o["id"]))
			return str(texts["held"]) % (slot + 1) if slot >= 0 else str(texts["held_unknown"])
		HIGHER:
			return str(texts["higher"])
		BUYABLE:
			var names := consumed_names(o, inv)
			if names.size() == 1:
				return str(texts["uses"]) % [cost, names[0]]
			if names.size() > 1:
				return str(texts["uses_n"]) % [cost, names.size()]
			if int(o.get("carried", 0)) > 0:
				return str(texts["have"]) % [cost, int(o["carried"])]
			return str(texts["price"]) % cost
	if str(o.get("reason", "")) == "gold":
		return str(texts["gold"]) % maxi(cost - gold, 0)
	return reason_text(str(o.get("reason", "")), reasons)


## The tooltip of an item cell: the item's one-line description, what a purchase uses up, the full price when it differs from [param o]'s cost.
static func item_tip(o: Dictionary, texts: Dictionary, inv: Array[Dictionary]) -> String:
	var parts: Array[String] = [str(o.get("line", ""))]
	var names := consumed_names(o, inv)
	if not names.is_empty():
		parts.append(str(texts["tip_uses"]) % ", ".join(names))
	if int(o.get("full_price", 0)) != int(o.get("cost", 0)):
		parts.append(str(texts["tip_full"]) % int(o["full_price"]))
	return "\n".join(parts)


## The groups of the Items tab from [param offers] ([Shop.item_offers]): `[{id, rows: [[cell, ...], ...]}]` in the order recipes, parts, chains,
## consumables (an empty group is left out); a cell is `{id}` (an offer) or `{op}` (`plus` / `to`, the sign between two cells).
## - `recipes`: one row per combined item (stat item with `components`, no `from`): part + part -> the combined item -> its levels (`next` chain);
## - `parts`: stat items that are no part of a recipe, not combined, not levelled, one row, in the order of their first stat (`cfg.stat_order`);
## - `chains`: a plain item with levels (`next`, e.g. Spall liners): one row I -> II -> III;
## - `consumables`: every item that is not a stat item (repair kit, binoculars).
## Every offer of the list is in exactly one row (a part of two recipes would show in both). Pure; [param cfg] = `hud.json` `shop.items`.
static func item_sections(offers: Array[Dictionary], cfg: Dictionary) -> Array[Dictionary]:
	var by_id: Dictionary = {}
	for o in offers:
		by_id[str(o["id"])] = o
	var in_recipe: Dictionary = {}
	var recipes: Array = []
	var chains: Array = []
	var parts: Array[Dictionary] = []
	var consumables: Array = []
	for o in offers:
		var id := str(o["id"])
		if str(o["kind"]) != "stat":
			consumables.append({"id": id})
			continue
		if str(o["from"]) != "":
			continue   # a level item belongs to the row of its root
		var comps: Array = o["components"]
		if not comps.is_empty():
			var row: Array = []
			for c: String in comps:
				if not row.is_empty():
					row.append({"op": "plus"})
				row.append({"id": c})
				in_recipe[c] = true
			row.append({"op": "to"})
			_append_chain(row, id, by_id)
			recipes.append(row)
		elif str(o["next"]) != "":
			var row: Array = []
			_append_chain(row, id, by_id)
			chains.append(row)
	for o in offers:
		var id := str(o["id"])
		if str(o["kind"]) == "stat" and str(o["from"]) == "" and (o["components"] as Array).is_empty() and str(o["next"]) == "" \
				and not in_recipe.has(id):
			parts.append(o)
	var order: Array = cfg["stat_order"]
	parts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ia := _first_stat_rank(a, order)
		var ib := _first_stat_rank(b, order)
		return ia < ib or (ia == ib and str(a["id"]) < str(b["id"])))
	var part_row: Array = []
	for o in parts:
		part_row.append({"id": str(o["id"])})
	var out: Array[Dictionary] = []
	for pair: Array in [["recipes", recipes], ["parts", [part_row] if not part_row.is_empty() else []], ["chains", chains],
			["consumables", [consumables] if not consumables.is_empty() else []]]:
		if not (pair[1] as Array).is_empty():
			out.append({"id": pair[0], "rows": pair[1]})
	return out


## Appends `id` and the items of its `next` chain to [param row], with a "to" sign between (stops at a missing offer or after 6 steps).
static func _append_chain(row: Array, id: String, by_id: Dictionary) -> void:
	var cur := id
	var guard := 0
	while cur != "" and by_id.has(cur) and guard < 6:
		if guard > 0:
			row.append({"op": "to"})
		row.append({"id": cur})
		cur = str((by_id[cur] as Dictionary)["next"])
		guard += 1


static func _first_stat_rank(o: Dictionary, order: Array) -> int:
	var best := order.size()
	for stat: String in (o["stats"] as Dictionary):
		best = mini(best, order.find(stat) if order.has(stat) else order.size())
	return best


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

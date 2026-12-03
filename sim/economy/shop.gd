class_name Shop
extends RefCounted
## The HQ shop of match mode (ADR 0036, design/specs/progression.md "Buying tanks", "Upgrades inside a tank", "Shop"). Stateless
## rules over [member TankState.econ]; numbers from the tank / roster data and [EconomyRules]. The same API serves the game's panel
## (greyed buttons with the sim's own reason) and the coming match bots: **ask [method check] first, then send the command**.
##
## **Commands** (`TankCommand.shop_action` / `shop_kind` / `shop_id` / `shop_slot`, one per tank per tick, handled in step 1b of
## [method Match.step] by tank id after the abilities; [method execute] does the work, [Match] swaps the tank's def):
## - `buy_tank` (`shop_id` = family): the stock configuration and gun, no kit / engine, **full hp**; the old family stays owned.
## - `switch_tank` (`shop_id` = an owned family): restores that family's last loadout, keeps the hp fraction.
## - `buy_upgrade` (`shop_kind` `configuration` / `gun` / `kit` / `engine` / `hull` / `ammo`, `shop_id` of the active family; a configuration comes
##   with its stock gun): equips at once, keeps the hp fraction. `hull`: `shop_id` = a hull step id of the family's `hulls`, only the next one
##   (owning step k = owning 1..k; the highest owned step is always fitted, no going back). `ammo`: `shop_id` = a round id of the **fitted** gun (it is
##   loaded at once), or `"<gun>/<round>"` for another gun of the active configuration's line (it is only owned, loaded when that gun is
##   fitted); the round must be in that gun-line entry's `ammo` list and its gun owned.
## - `equip_ammo` (`shop_id` = a round id of the fitted gun: its default round, an owned one, or "" = the default): free, loads the round (the loadout's
##   `ammo`, remembered per gun). Swapping a gun or configuration brings back that gun's remembered round while it is owned, else its default.
## - `equip_config` (comes with the last gun used in that configuration when it is owned, else the stock gun), `equip_gun`,
##   `equip_kit` (`shop_id` "" = no kit), `equip_engine` (`shop_id` "" = the stock engine; extra: lets an engine dropped by a
##   configuration that excludes it come back): owned things, free.
## - `sell_tank` (`shop_id` = an owned family that is not the active one; needs `tank_sell_frac` in `economy.json`): gold back =
##   `floor(tank_sell_frac * worth)` ([method tank_sale_value], [method Economy.family_sale_worth]: a free starter counts its fees only);
##   the family, its XP and upgrades are lost
##   (buying it again starts fresh).
## - `buy_item` (`shop_id` = item id; the first stack with room, else the first empty slot; a passive item already carried is
##   refused `owned`) / `sell_item` (`shop_slot`; the **whole stack** sells for `floor(full price * sell_frac)` per item; selling the
##   binoculars switches their bonus off at once, [method Items.on_binoculars_removed]). **Stat items** ([StatMods]; a stat item is carried at most
##   once, and not below a higher level of its own line): a combined or level item is bought DotA style, [method item_plan]: it costs its recipe / level
##   price + the full price of every part the tank does not hold, and the parts it holds are **consumed** (a component held, or the lower level; a missing one
##   is bought along, recursively); it needs `1 - consumed` free slots, so a full inventory can still combine. The lowest consumed slots are
##   emptied first, the new item goes to the lowest empty slot (a freed one counts). `bought` then has `consumed` (slot indices) when something was. [Match]
##   composes the tank's def again after a stat item came or went (the hp keeps its fraction).
## One tank at a time, in the tick-rotated order of [method Match.step] (so two tanks asking for the last slot of a team cap on the
## same tick do not always favour the lower id).
## Every action needs match mode, a living tank within `shop_radius_m` of its own team's HQ objective point.
## **XP path** (progression overhaul): a configuration or gun-line entry with `xp` (and `fee`) costs `xp` tank XP of the active family
## ([member OwnedFamily.xp]) **and** `fee` gold, its `price` is ignored ([method xp_cost], [method price] = the fee); the fee is
## added to [member OwnedFamily.fees_paid]. Entries without `xp` cost their gold `price` as before.
##
## **Reasons** ([method check], `shop_refused`; "" = allowed), in the order they are tested: `not_match`, `dead`, `out_of_range`,
## `unknown` (no such action / kind / thing / slot, a kit or engine the configuration excludes; `sell_tank`: no `tank_sell_frac` in the
## data or no such family; `hull`: no such step or a tank without hulls; `ammo`: not in the gun's `ammo` list), `wrong_side` (a family of the other side), `planned` (not built yet), `owned` (already owned, already the
## equipped one, or a passive item already carried), `not_owned`, `active` (`sell_tank`: the tank you are in), `last` (`sell_tank`: the
## only owned family; a guard only: unreachable in play, the active family is always owned so `active` answers first), `tier_locked`, `xp` (an XP entry without enough tank XP; tested right before `gold`), `gold`, `cap` (team
## composition), `requires` (the gun / engine it builds on is not owned; a hull step that is not the next one; a round of a gun that is not owned), `deployed` (artillery mode:
## a hull / ammo change of the fitted gun while the tank is deploying, deployed or packing; the tank / gun / configuration changes are refused the same way by
## [method Abilities.shop_refusal] in [method Match.step], before everything but `not_match`, `dead` and `out_of_range`), `slots_full`, `empty_slot`. Per action: `buy_upgrade`
## configuration `unknown, planned, owned, xp, gold, cap`; gun `unknown, owned, requires, xp, gold`; `sell_tank` `unknown, not_owned,
## active, last`; hull `unknown, owned, requires, deployed, xp, gold`; ammo `unknown, owned, requires, deployed, xp, gold`; `equip_ammo` `unknown,
## not_owned, owned, deployed`.
## **Events**: `bought {tank, action, kind, id, price, gold}` (`price` is the gold spent, negative for a sale; `slot` and `count` too then)
## on every success, with `{xp, fee, family}` on the tank / upgrade actions (`xp` = tank XP spent, 0 for a gold buy; `fee` = the
## gold fee of an XP entry, 0 otherwise), then `equipped {tank, tank_id, loadout, hp, max_hp}` when the tank's def changed (sent by
## [Match]); `sold {tank, action: "sell_tank", kind: "tank", id, family, gold_gained, gold, xp_lost}` for a tank sale (no `bought`);
## `shop_refused {tank, action, kind, id, reason}`.
## **Team caps**: the table of `economy.json` for the map's `team_size`; the buyer's own current tank is not counted (it is being
## replaced), dead tanks of the team are; a light / medium tank below its `free_below_tier` is neither counted nor checked.

const ACTIONS: Array[String] = ["buy_tank", "switch_tank", "buy_upgrade", "equip_config", "equip_gun", "equip_kit",
		"equip_engine", "equip_ammo", "sell_tank", "buy_item", "sell_item"]
const KINDS: Array[String] = ["configuration", "gun", "kit", "engine", "hull", "ammo"]
## The roles of the tank grid, in column order.
const ROLES: Array[String] = ["light", "medium", "heavy", "td", "support"]


# --- prices (pure lookups in a tank file) ---------------------------------------------------------------------

## Price of the configuration [param config_id] in tank data [param data] (0 when unknown).
static func config_price(data: Dictionary, config_id: String) -> int:
	return int(TankConfigs.get_config(data, config_id).get("price", 0))


## Price of gun [param gun_id] in configuration [param config_id] (0 when unknown or stock).
static func gun_price(data: Dictionary, config_id: String, gun_id: String) -> int:
	return int(_gun_entry(data, config_id, gun_id).get("price", 0))


## Price of kit [param kit_id] in the family's `upgrades.kits` (0 when unknown).
static func kit_price(data: Dictionary, kit_id: String) -> int:
	return int(_family_entry(data, "kit", kit_id).get("price", 0))


## Price of engine [param engine_id] in the family's `upgrades.engines` (0 when unknown).
static func engine_price(data: Dictionary, engine_id: String) -> int:
	return int(_family_entry(data, "engine", engine_id).get("price", 0))


## The gun-line entry of gun [param gun_id] in configuration [param config_id] ({} when unknown).
static func gun_entry(data: Dictionary, config_id: String, gun_id: String) -> Dictionary:
	return _gun_entry(data, config_id, gun_id)


static func _gun_entry(data: Dictionary, config_id: String, gun_id: String) -> Dictionary:
	var cfg := TankConfigs.get_config(data, config_id)
	if cfg.get("guns") is Array:
		for e: Variant in cfg["guns"]:
			if e is Dictionary and str(e.get("gun", "")) == gun_id:
				return e
	return {}


## The `upgrades.kits` / `engines` entry ([param key] `kit` or `engine`) of [param id], {} if none.
static func _family_entry(data: Dictionary, key: String, id: String) -> Dictionary:
	var up: Variant = data.get("upgrades")
	if up is Dictionary and (up as Dictionary).get(key + "s") is Array:
		for e: Variant in (up as Dictionary)[key + "s"]:
			if e is Dictionary and str(e.get(key, "")) == id:
				return e
	return {}


static func _excluded(cfg: Dictionary, key: String, id: String) -> bool:
	return cfg.get("exclude_%ss" % key) is Array and (cfg["exclude_%ss" % key] as Array).has(id)


# --- range and caps -------------------------------------------------------------------------------------------

## Distance (m) from [param t] to its own team's HQ objective point (INF when the map has none).
static func hq_distance(state: MatchState, t: TankState) -> float:
	for o in state.map.objectives_of_kind(&"hq"):
		if o.team == t.team:
			return t.pos.distance_to(o.pos)
	return INF


## True when [param t] is within `shop_radius_m` of its HQ (the shop opens; alive or not, see [method check]).
static func in_range(state: MatchState, t: TankState) -> bool:
	return state.economy != null and hq_distance(state, t) <= state.economy.shop_radius_m


## True when a tank of [param role] and [param tier] (a configuration to be equipped) fits the team caps of [param t]'s team: the
## other tanks of the team (not [param t] itself) are counted, see the class comment.
static func cap_ok(state: MatchState, t: TankState, role: String, tier: int) -> bool:
	var r := state.economy
	if r == null:
		return true
	role = EconomyRules.norm_role(role)
	if _is_free(r, role, tier):
		return true
	var table := r.caps_for(state.map.team_size)
	for lim: Dictionary in table["limits"]:
		if (lim["roles"] as Array).has(role) and _count_roles(state, r, t.team, lim["roles"], t.id) + 1 > int(lim["max"]):
			return false
	for tl: Dictionary in table["tier_limits"]:
		if tier >= int(tl["min_tier"]) and _count_tier(state, r, t.team, int(tl["min_tier"]), t.id) + 1 > int(tl["max"]):
			return false
	return true


## The cap lines of [param t]'s team for the panel: `[{roles: [..], max, used}]` then `[{min_tier, max, used}]` (all tanks of the team
## counted, own tank included; free tanks not).
static func cap_status(state: MatchState, t: TankState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var r := state.economy
	if r == null:
		return out
	var table := r.caps_for(state.map.team_size)
	for lim: Dictionary in table["limits"]:
		out.append({"roles": (lim["roles"] as Array).duplicate(), "max": int(lim["max"]),
				"used": _count_roles(state, r, t.team, lim["roles"], -1)})
	for tl: Dictionary in table["tier_limits"]:
		out.append({"min_tier": int(tl["min_tier"]), "max": int(tl["max"]),
				"used": _count_tier(state, r, t.team, int(tl["min_tier"]), -1)})
	return out


static func _is_free(r: EconomyRules, role: String, tier: int) -> bool:
	return r.free_below_tier.has(role) and tier < int(r.free_below_tier[role])


static func _count_roles(state: MatchState, r: EconomyRules, team: int, roles: Array, skip_id: int) -> int:
	var n := 0
	for o in state.tanks:
		if o.team != team or o.id == skip_id:
			continue
		var role := EconomyRules.norm_role(o.def.role)
		if roles.has(role) and not _is_free(r, role, o.def.tier):
			n += 1
	return n


static func _count_tier(state: MatchState, r: EconomyRules, team: int, min_tier: int, skip_id: int) -> int:
	var n := 0
	for o in state.tanks:
		if o.team == team and o.id != skip_id and o.def.tier >= min_tier \
				and not _is_free(r, EconomyRules.norm_role(o.def.role), o.def.tier):
			n += 1
	return n


# --- roster lookups -------------------------------------------------------------------------------------------

## The roster entry of [param family] on [param side]: `{entry: Dictionary, tier: int}`, {} when the side's roster does not list it.
static func roster_find(db: DataDB, side: String, family: String) -> Dictionary:
	if not db.has_roster(side):
		return {}
	for t: Dictionary in db.roster(side)["tiers"]:
		for f: Dictionary in t["families"]:
			if str(f["id"]) == family:
				return {"entry": f, "tier": int(t["tier"])}
	return {}


## Role of the stock configuration of the built family [param data] (normalised: `scout` = `light`).
static func stock_role(data: Dictionary) -> String:
	return EconomyRules.norm_role(str(TankConfigs.get_config(data, TankConfigs.stock_id(data)).get("role", data.get("role", ""))))


# --- the one rule check ----------------------------------------------------------------------------------------

## Why tank [param t] cannot do this shop action now ("" = it can; reasons in the class comment). Pure: no side effects, the same
## result [method execute] acts on. [param kind] is only used by `buy_upgrade`; [param slot] by `sell_item`; [param id] is what
## the action names (family, configuration, gun, kit, engine or item id).
##
## With [param remote] the range is not tested: "could it buy this if it stood at its HQ" (the match bots plan a shop trip with it; the
## sim's own handling of a command never uses it).
static func check(state: MatchState, db: DataDB, t: TankState, action: String, kind: String, id: String, slot: int = -1,
		remote: bool = false) -> String:
	var r := state.economy
	if r == null or t.econ == null:
		return "not_match"
	if not t.alive:
		return "dead"
	if not remote and hq_distance(state, t) > r.shop_radius_m:
		return "out_of_range"
	match action:
		"buy_tank":
			return _check_buy_tank(state, db, t, id)
		"switch_tank":
			return _check_switch_tank(state, db, t, id)
		"buy_upgrade":
			return _check_buy_upgrade(state, db, t, kind, id)
		"equip_config":
			return _check_equip_config(state, db, t, id)
		"equip_gun":
			return _check_equip_gun(state, db, t, id)
		"equip_kit":
			return _check_equip_kit(state, db, t, id)
		"equip_engine":
			return _check_equip_engine(state, db, t, id)
		"equip_ammo":
			return _check_equip_ammo(db, t, id)
		"sell_tank":
			return _check_sell_tank(state, db, t, id)
		"buy_item":
			return _check_buy_item(state, t, id)
		"sell_item":
			return _check_sell_item(state, t, slot)
	return "unknown"


## Gold the action costs: the price for a buy (the **fee** of an XP entry, see [method xp_cost]), 0 for a switch / equip, **minus** the
## refund for `sell_item` / `sell_tank`, 0 when it is not valid.
static func price(state: MatchState, db: DataDB, t: TankState, action: String, kind: String, id: String, slot: int = -1) -> int:
	var r := state.economy
	if r == null:
		return 0
	match action:
		"buy_tank":
			return int(db.tank(id).get("price", 0)) if db.has_tank(id) else 0
		"buy_upgrade":
			var data := db.tank(t.tank_id)
			match kind:
				"configuration":
					var cfg := TankConfigs.get_config(data, id)
					return int(cfg.get("fee", 0)) if cfg.has("xp") else config_price(data, id)
				"gun":
					var entry := _gun_entry(data, str(t.def.loadout["configuration"]), id)
					return int(entry.get("fee", 0)) if entry.has("xp") else int(entry.get("price", 0))
				"kit":
					return kit_price(data, id)
				"engine":
					return engine_price(data, id)
				"hull":
					return int(_hull_step(data, id).get("fee", 0))
				"ammo":
					return int(_ammo_target(db, t, id)["entry"].get("fee", 0))
		"buy_item":
			var it := r.item(id)
			if it == null:
				return 0
			return int(item_plan(r, t.econ, id)["cost"]) if it.kind == ItemDef.KIND_STAT and t.econ != null else it.price
		"sell_item":
			if t.econ != null and slot >= 0 and slot < t.econ.slot_item.size() and t.econ.slot_item[slot] != "":
				return -sale_value(r, t.econ.slot_item[slot]) * t.econ.slot_count[slot]
		"sell_tank":
			if t.econ != null and r.tank_sell_frac >= 0.0 and t.econ.owns_family(id) and id != t.tank_id:
				return -tank_sale_value(state, t, id)
	return 0


## Tank XP the action costs: the `xp` of the configuration / gun-line entry / hull step / round of a `buy_upgrade` (0 for an entry without `xp`, for
## anything else and for an unknown thing). Pure lookup; the gold side is [method price].
static func xp_cost(state: MatchState, db: DataDB, t: TankState, action: String, kind: String, id: String) -> int:
	if state.economy == null or action != "buy_upgrade" or not db.has_tank(t.tank_id):
		return 0
	var data := db.tank(t.tank_id)
	match kind:
		"configuration":
			return int(TankConfigs.get_config(data, id).get("xp", 0))
		"gun":
			return int(_gun_entry(data, str(t.def.loadout["configuration"]), id).get("xp", 0))
		"hull":
			return int(_hull_step(data, id).get("xp", 0))
		"ammo":
			return int(_ammo_target(db, t, id)["entry"].get("xp", 0))
	return 0


## What family [param family] of [param t] sells for: `floor(tank_sell_frac * worth)` with [method Economy.family_sale_worth] (the real
## `price`, **0 for a free starter, not** `free_tank_price`, + fees paid + old-path upgrade prices), in integers (per-mille of the
## fraction). 0 without `tank_sell_frac`.
@warning_ignore("integer_division")
static func tank_sale_value(state: MatchState, t: TankState, family: String) -> int:
	var r := state.economy
	if r == null or r.tank_sell_frac < 0.0:
		return 0
	return Economy.family_sale_worth(state, t, family) * r.tank_sell_permille / 1000


## Refund for one item of [param item_id]: `floor(price * sell_frac)`.
static func sale_value(r: EconomyRules, item_id: String) -> int:
	var it := r.item(item_id)
	return int(floorf(float(it.price) * r.sell_frac)) if it != null else 0


static func _check_buy_tank(state: MatchState, db: DataDB, t: TankState, family: String) -> String:
	var r := state.economy
	var side := state.team_sides[t.team]
	var info := roster_find(db, side, family)
	if info.is_empty():
		for other in DataDB.SIDES:
			if other != side and not roster_find(db, other, family).is_empty():
				return "wrong_side"
		return "unknown"
	if bool((info["entry"] as Dictionary).get("planned", false)) or not db.has_tank(family):
		return "planned"
	if t.econ.owns_family(family):
		return "owned"
	var data := db.tank(family)
	var tier := int(info["tier"])   # the roster's tier (the validator makes it equal the tank file's)
	if not Economy.tier_unlocked(state, tier):
		return "tier_locked"
	if t.econ.gold < int(data.get("price", 0)):
		return "gold"
	if not cap_ok(state, t, stock_role(data), tier):
		return "cap"
	return ""


static func _check_switch_tank(state: MatchState, db: DataDB, t: TankState, family: String) -> String:
	var fam := t.econ.family(family)
	if fam == null:
		return "not_owned"
	if family == t.tank_id:
		return "owned"
	var data := db.tank(family)
	var role := str(TankConfigs.get_config(data, str(fam.last["configuration"])).get("role", ""))
	if not cap_ok(state, t, role, int(data["tier"])):
		return "cap"
	return ""


static func _active_config(db: DataDB, t: TankState) -> Dictionary:
	return TankConfigs.get_config(db.tank(t.tank_id), str(t.def.loadout["configuration"]))


static func _check_buy_upgrade(state: MatchState, db: DataDB, t: TankState, kind: String, id: String) -> String:
	var data := db.tank(t.tank_id)
	var fam := t.econ.family(t.tank_id)
	var active := _active_config(db, t)
	var gold := t.econ.gold
	match kind:
		"configuration":
			var cfg := TankConfigs.get_config(data, id)
			if cfg.is_empty():
				return "unknown"
			if TankConfigs.is_planned(cfg):
				return "planned"
			if fam.has_config(id):
				return "owned"
			if cfg.has("xp"):
				if not fam.has_xp(int(cfg["xp"])):
					return "xp"
				if gold < int(cfg.get("fee", 0)):
					return "gold"
			elif gold < int(cfg.get("price", 0)):
				return "gold"
			if not cap_ok(state, t, str(cfg.get("role", "")), int(data["tier"])):
				return "cap"
			return ""
		"gun":
			var entry := _gun_entry(data, str(t.def.loadout["configuration"]), id)
			if entry.is_empty():
				return "unknown"
			var cfg_id := str(active.get("id", ""))
			if fam.has_gun(cfg_id, id):
				return "owned"
			if entry.get("requires") is String and not fam.has_gun(cfg_id, str(entry["requires"])):
				return "requires"
			if entry.has("xp"):
				if not fam.has_xp(int(entry["xp"])):
					return "xp"
				if gold < int(entry.get("fee", 0)):
					return "gold"
			elif gold < int(entry.get("price", 0)):
				return "gold"
			return ""
		"kit", "engine":
			var entry := _family_entry(data, kind, id)
			if entry.is_empty() or _excluded(active, kind, id):
				return "unknown"
			if (fam.has_kit(id) if kind == "kit" else fam.has_engine(id)):
				return "owned"
			if kind == "engine" and entry.get("requires") is String and not fam.has_engine(str(entry["requires"])):
				return "requires"
			if gold < int(entry.get("price", 0)):
				return "gold"
			return ""
		"hull":
			var idx := TankConfigs.hull_index(data, id)
			if idx < 0:
				return "unknown"
			if idx <= fam.hull_step:
				return "owned"
			if idx > fam.hull_step + 1:
				return "requires"
			if _deploy_blocked(t):
				return "deployed"
			var step := _hull_step(data, id)
			if not fam.has_xp(int(step.get("xp", 0))):
				return "xp"
			if gold < int(step.get("fee", 0)):
				return "gold"
			return ""
		"ammo":
			var target := _ammo_target(db, t, id)
			var entry: Dictionary = target["entry"]
			var cfg_id := str(active.get("id", ""))
			if _gun_entry(data, cfg_id, str(target["gun"])).is_empty():
				return "unknown"
			if str(target["round"]) == str(target["default"]):
				return "owned"   # the default round is loaded and free, never an unlock
			if entry.is_empty():
				return "unknown"   # not in the gun entry's `ammo` list
			if fam.has_round(cfg_id, str(target["gun"]), str(target["round"])):
				return "owned"
			if not fam.has_gun(cfg_id, str(target["gun"])):
				return "requires"
			if bool(target["fitted"]) and _deploy_blocked(t):
				return "deployed"
			if not fam.has_xp(int(entry.get("xp", 0))):
				return "xp"
			if gold < int(entry.get("fee", 0)):
				return "gold"
			return ""
	return "unknown"


## True while [param t] is deploying, deployed or packing (artillery mode, ADR 0051): a change of its fitted gun or hull is refused `deployed`.
static func _deploy_blocked(t: TankState) -> bool:
	return Abilities.has_status(t, Abilities.STATUS_DEPLOY)


## The hull step [param hull_id] of tank data [param data] ({} when there is none).
static func _hull_step(data: Dictionary, hull_id: String) -> Dictionary:
	var i := TankConfigs.hull_index(data, hull_id)
	return TankConfigs.hulls(data)[i] if i >= 0 else {}


## What the `shop_id` [param id] of a `buy_upgrade` of kind `ammo` / an `equip_ammo` names: `{gun, round, fitted, default, entry}`. `id` is a round id
## of the fitted gun or `"<gun>/<round>"`; `default` the default round id of that gun's file; `entry` the round's `{id, xp, fee}` in the gun-line entry
## of the active configuration ({} when it is not listed or the gun is not in the line).
static func _ammo_target(db: DataDB, t: TankState, id: String) -> Dictionary:
	var gun_id := str(t.def.loadout["gun"])
	var round_id := id
	var slash := id.find("/")
	if slash >= 0:
		gun_id = id.substr(0, slash)
		round_id = id.substr(slash + 1)
	var entry: Dictionary = {}
	for r: Dictionary in TankConfigs.entry_rounds(db.tank(t.tank_id), str(t.def.loadout["configuration"]), gun_id):
		if str(r.get("id", "")) == round_id:
			entry = r
	var default_id := str(db.gun(gun_id).get("default_ammo", "ap")) if db.has_gun(gun_id) else ""
	return {"gun": gun_id, "round": round_id, "fitted": gun_id == str(t.def.loadout["gun"]), "default": default_id, "entry": entry}


## The round id loaded in [param t]'s fitted gun: the loadout's `ammo`, else the gun file's default round.
static func loaded_round(db: DataDB, t: TankState) -> String:
	var r := str(t.def.loadout.get("ammo", ""))
	return r if r != "" else str(db.gun(str(t.def.loadout["gun"])).get("default_ammo", "ap"))


static func _check_equip_ammo(db: DataDB, t: TankState, id: String) -> String:
	var default_id := str(db.gun(str(t.def.loadout["gun"])).get("default_ammo", "ap"))
	var round_id := default_id if id == "" else id
	var cfg_id := str(t.def.loadout["configuration"])
	var gun_id := str(t.def.loadout["gun"])
	var listed := false
	for r: Dictionary in TankConfigs.entry_rounds(db.tank(t.tank_id), cfg_id, gun_id):
		listed = listed or str(r.get("id", "")) == round_id
	if round_id != default_id and not listed:
		return "unknown"
	if round_id != default_id and not t.econ.family(t.tank_id).has_round(cfg_id, gun_id, round_id):
		return "not_owned"
	if round_id == loaded_round(db, t):
		return "owned"
	if _deploy_blocked(t):
		return "deployed"
	return ""


static func _check_equip_config(state: MatchState, db: DataDB, t: TankState, id: String) -> String:
	var data := db.tank(t.tank_id)
	var cfg := TankConfigs.get_config(data, id)
	if cfg.is_empty():
		return "unknown"
	if TankConfigs.is_planned(cfg):
		return "planned"
	if not t.econ.family(t.tank_id).has_config(id):
		return "not_owned"
	if id == str(t.def.loadout["configuration"]):
		return "owned"
	if not cap_ok(state, t, str(cfg.get("role", "")), int(data["tier"])):
		return "cap"
	return ""


static func _check_equip_gun(_state: MatchState, db: DataDB, t: TankState, id: String) -> String:
	var cfg_id := str(t.def.loadout["configuration"])
	if _gun_entry(db.tank(t.tank_id), cfg_id, id).is_empty():
		return "unknown"
	if not t.econ.family(t.tank_id).has_gun(cfg_id, id):
		return "not_owned"
	if id == str(t.def.loadout["gun"]):
		return "owned"
	return ""


static func _check_equip_kit(_state: MatchState, db: DataDB, t: TankState, id: String) -> String:
	if id == "":
		return "owned" if str(t.def.loadout["kit"]) == "" else ""
	if _family_entry(db.tank(t.tank_id), "kit", id).is_empty() or _excluded(_active_config(db, t), "kit", id):
		return "unknown"
	if not t.econ.family(t.tank_id).has_kit(id):
		return "not_owned"
	if id == str(t.def.loadout["kit"]):
		return "owned"
	return ""


static func _check_equip_engine(_state: MatchState, db: DataDB, t: TankState, id: String) -> String:
	if id == "":
		return "owned" if str(t.def.loadout["engine"]) == "" else ""
	if _family_entry(db.tank(t.tank_id), "engine", id).is_empty() or _excluded(_active_config(db, t), "engine", id):
		return "unknown"
	if not t.econ.family(t.tank_id).has_engine(id):
		return "not_owned"
	if id == str(t.def.loadout["engine"]):
		return "owned"
	return ""


static func _check_sell_tank(state: MatchState, db: DataDB, t: TankState, family: String) -> String:
	if state.economy.tank_sell_frac < 0.0 or not db.has_tank(family):
		return "unknown"
	if not t.econ.owns_family(family):
		return "not_owned"
	if family == t.tank_id:
		return "active"
	if t.econ.owned.size() <= 1:
		return "last"
	return ""


static func _check_buy_item(state: MatchState, t: TankState, id: String) -> String:
	var r := state.economy
	var it := r.item(id)
	if it == null:
		return "unknown"
	if (it.passive or it.kind == ItemDef.KIND_STAT) and (t.econ.carries_item(id) or _higher_level_carried(r, t.econ, it)):
		return "owned"
	if it.kind == ItemDef.KIND_STAT:
		var plan := item_plan(r, t.econ, id)
		if t.econ.gold < int(plan["cost"]):
			return "gold"
		if _empty_slots(t.econ) + (plan["consumes"] as Array).size() < 1:
			return "slots_full"
		return ""
	if t.econ.gold < it.price:
		return "gold"
	if t.econ.slot_for(id, it.max_stack) < 0:
		return "slots_full"
	return ""


## What buying stat item [param id] costs [param e] now and which slots it eats (the DotA recipe rule): `{cost, consumes}`. `cost` = the item's own step
## (a component's `price`, a combined item's `recipe_price`, a level item's `level_price`) + for every part (each component; the lower level of a level
## item) the part's cost when the tank does not hold it: a part held in a slot is **consumed** (its slot index goes to `consumes`, ascending, the lowest
## slot of an id first) and costs nothing, a missing one is bought along with its own parts counted the same way, recursively. Any other item: `{cost:
## price, consumes: []}`. Pure; does not look at gold or free slots.
static func item_plan(r: EconomyRules, e: TankEconomy, id: String) -> Dictionary:
	var it := r.item(id)
	if it == null:
		return {"cost": 0, "consumes": []}
	if it.kind != ItemDef.KIND_STAT:
		return {"cost": it.price, "consumes": []}
	var taken: Dictionary = {}
	var cost := _plan_cost(r, e, id, taken, 0)
	var consumes: Array = taken.keys()
	consumes.sort()
	return {"cost": cost, "consumes": consumes}


static func _plan_cost(r: EconomyRules, e: TankEconomy, id: String, taken: Dictionary, depth: int) -> int:
	var it := r.item(id)
	if it == null or depth > ItemDef.MAX_CHAIN_DEPTH:
		return 0
	var cost := it.own_cost
	var parts: Array[String] = it.components.duplicate()
	if it.from_id != "":
		parts.append(it.from_id)
	for part in parts:
		var slot := -1
		for i in e.slot_item.size():
			if e.slot_item[i] == part and not taken.has(i):
				slot = i
				break
		if slot >= 0:
			taken[slot] = true
		else:
			cost += _plan_cost(r, e, part, taken, depth + 1)
	return cost


## True when [param e] carries a higher level of the line of [param it] (`next` chain): the lower level is then refused `owned` (the levels do not stack).
static func _higher_level_carried(r: EconomyRules, e: TankEconomy, it: ItemDef) -> bool:
	var next_id := it.next_id
	var guard := 0
	while next_id != "" and guard < ItemDef.MAX_CHAIN_DEPTH:
		if e.carries_item(next_id):
			return true
		var n := r.item(next_id)
		next_id = n.next_id if n != null else ""
		guard += 1
	return false


static func _empty_slots(e: TankEconomy) -> int:
	var n := 0
	for id in e.slot_item:
		if id == "":
			n += 1
	return n


static func _check_sell_item(_state: MatchState, t: TankState, slot: int) -> String:
	if slot < 0 or slot >= t.econ.slot_item.size():
		return "unknown"
	if t.econ.slot_item[slot] == "":
		return "empty_slot"
	return ""


# --- doing it --------------------------------------------------------------------------------------------------

## Handles one shop command of [param t]: [method check]; on a refusal sends `shop_refused` and returns {}; else pays, records what
## is owned, sends `bought` and returns what [Match] must do with the tank: `{tank_id, loadout, full_hp}` when its def changes (the
## new family / loadout and whether it starts at full hp), {} otherwise (items, or a refusal). Does not touch the tank's def.
static func execute(state: MatchState, db: DataDB, t: TankState, action: String, kind: String, id: String, slot: int,
		events: Array[SimEvent]) -> Dictionary:
	var reason := check(state, db, t, action, kind, id, slot)
	if reason != "":
		events.append(SimEvent.new(state.tick, &"shop_refused", {"tank": t.id, "action": action, "kind": kind, "id": id,
				"reason": reason}))
		return {}
	if action == "sell_tank":
		return _sell_tank(state, t, id, events)
	var e := t.econ
	var cost := price(state, db, t, action, kind, id, slot)
	var xp_spent := 0
	var xp_entry := false
	var bought := {"tank": t.id, "action": action, "kind": kind, "id": id}
	var out: Dictionary = {}
	var sold_binoculars := false
	var cur: Dictionary = t.def.loadout.duplicate()
	var fam := e.family(t.tank_id)
	var data := db.tank(t.tank_id)
	fam.remember_gun(str(cur["configuration"]), str(cur["gun"]))
	match action:
		"buy_tank":
			fam.last = cur.duplicate()
			var nd := db.tank(id)
			var stock := TankConfigs.stock_id(nd)
			var nf := OwnedFamily.new()
			nf.add_config(stock)
			nf.add_gun(stock, TankConfigs.stock_gun_id(nd, stock))
			nf.last = {"configuration": stock, "gun": TankConfigs.stock_gun_id(nd, stock), "kit": "", "engine": "", "hull": "", "ammo": ""}
			nf.remember_gun(stock, TankConfigs.stock_gun_id(nd, stock))
			e.owned[id] = nf
			out = {"tank_id": id, "loadout": nf.last.duplicate(), "full_hp": true}
		"switch_tank":
			fam.last = cur.duplicate()
			out = {"tank_id": id, "loadout": (e.family(id).last as Dictionary).duplicate(), "full_hp": false}
		"buy_upgrade":
			xp_entry = _has_xp_entry(db, t, kind, id)
			if xp_entry:   # XP path: tank XP + the gold fee (the fee counts for the family's worth)
				xp_spent = xp_cost(state, db, t, action, kind, id)
				fam.xp = maxf(fam.xp - float(xp_spent), 0.0)   # the check allowed a float shortfall of XP_EPS: never below 0
				fam.fees_paid += cost
			match kind:
				"configuration":
					fam.add_config(id)
					var stock_gun := TankConfigs.stock_gun_id(data, id)
					fam.add_gun(id, stock_gun)
					out = _with_config(data, cur, id, stock_gun, fam.round_for_gun(id, stock_gun))
				"gun":
					fam.add_gun(str(cur["configuration"]), id)
					cur["gun"] = id
					cur["ammo"] = fam.round_for_gun(str(cur["configuration"]), id)
					out = {"tank_id": t.tank_id, "loadout": cur, "full_hp": false}
				"hull":
					fam.hull_step = TankConfigs.hull_index(data, id)   # the highest owned step is the fitted one
					cur["hull"] = id
					out = {"tank_id": t.tank_id, "loadout": cur, "full_hp": false}
				"ammo":
					var target := _ammo_target(db, t, id)
					fam.add_round(str(cur["configuration"]), str(target["gun"]), str(target["round"]))
					if bool(target["fitted"]):   # a round of the fitted gun is loaded at once; another gun's is only owned
						fam.remember_round(str(cur["configuration"]), str(target["gun"]), str(target["round"]))
						cur["ammo"] = str(target["round"])
						out = {"tank_id": t.tank_id, "loadout": cur, "full_hp": false}
				"kit":
					fam.add_kit(id)
					cur["kit"] = id
					out = {"tank_id": t.tank_id, "loadout": cur, "full_hp": false}
				"engine":
					fam.add_engine(id)
					cur["engine"] = id
					out = {"tank_id": t.tank_id, "loadout": cur, "full_hp": false}
		"equip_config":
			var cfg_gun := fam.gun_for_config(id, TankConfigs.stock_gun_id(data, id))
			out = _with_config(data, cur, id, cfg_gun, fam.round_for_gun(id, cfg_gun))
		"equip_gun":
			cur["gun"] = id
			cur["ammo"] = fam.round_for_gun(str(cur["configuration"]), id)
			out = {"tank_id": t.tank_id, "loadout": cur, "full_hp": false}
		"equip_ammo":
			var default_id := str(db.gun(str(cur["gun"])).get("default_ammo", "ap"))
			var round_id := default_id if id == "" else id
			cur["ammo"] = "" if round_id == default_id else round_id   # the default round is the empty loadout key (the def key stays the plain one)
			fam.remember_round(str(cur["configuration"]), str(cur["gun"]), str(cur["ammo"]))
			out = {"tank_id": t.tank_id, "loadout": cur, "full_hp": false}
		"equip_kit":
			cur["kit"] = id
			out = {"tank_id": t.tank_id, "loadout": cur, "full_hp": false}
		"equip_engine":
			cur["engine"] = id
			out = {"tank_id": t.tank_id, "loadout": cur, "full_hp": false}
		"buy_item":
			var it := state.economy.item(id)
			var s := -1
			if it.kind == ItemDef.KIND_STAT:   # the parts it eats go first, then it takes the lowest empty slot (a freed one counts)
				var consumed: Array = item_plan(state.economy, e, id)["consumes"]
				for c: int in consumed:
					e.slot_item[c] = ""
					e.slot_count[c] = 0
				if not consumed.is_empty():
					bought["consumed"] = consumed
				s = e.slot_item.find("")
			else:
				s = e.slot_for(id, it.max_stack)
			e.slot_item[s] = id
			e.slot_count[s] += 1
			bought["slot"] = s
		"sell_item":
			bought["id"] = e.slot_item[slot]
			bought["slot"] = slot
			bought["count"] = e.slot_count[slot]
			e.slot_item[slot] = ""
			e.slot_count[slot] = 0
			if state.economy.item(str(bought["id"])).kind == ItemDef.KIND_BINOCULARS:
				sold_binoculars = true
	e.gold -= cost
	bought["price"] = cost
	bought["gold"] = e.gold
	if action != "buy_item" and action != "sell_item":
		bought["xp"] = xp_spent
		bought["fee"] = cost if xp_entry else 0
		bought["family"] = id if action == "buy_tank" or action == "switch_tank" else t.tank_id
	events.append(SimEvent.new(state.tick, &"bought", bought))
	if not out.is_empty() and action != "buy_tank" and action != "switch_tank":
		fam.last = (out["loadout"] as Dictionary).duplicate()
		fam.remember_gun(str(fam.last["configuration"]), str(fam.last["gun"]))
	if sold_binoculars:
		Items.on_binoculars_removed(state, t, events)
	return out


## True when the configuration / gun-line entry / hull step / round [param id] of a `buy_upgrade` of [param kind] carries an `xp` cost (the XP path).
static func _has_xp_entry(db: DataDB, t: TankState, kind: String, id: String) -> bool:
	var data := db.tank(t.tank_id)
	match kind:
		"configuration":
			return TankConfigs.get_config(data, id).has("xp")
		"gun":
			return _gun_entry(data, str(t.def.loadout["configuration"]), id).has("xp")
		"hull":
			return _hull_step(data, id).has("xp")
		"ammo":
			return (_ammo_target(db, t, id)["entry"] as Dictionary).has("xp")
	return false


## `sell_tank` of family [param family] ([method check] allowed it): gold back, the family is erased (XP, upgrades and fees are
## lost), `sold` event. The tank's def does not change.
static func _sell_tank(state: MatchState, t: TankState, family: String, events: Array[SimEvent]) -> Dictionary:
	var e := t.econ
	var value := tank_sale_value(state, t, family)
	var lost := (e.family(family) as OwnedFamily).xp
	e.gold += value
	e.owned.erase(family)
	events.append(SimEvent.new(state.tick, &"sold", {"tank": t.id, "action": "sell_tank", "kind": "tank", "id": family,
			"family": family, "gold_gained": value, "gold": e.gold, "xp_lost": lost}))
	return {}


## [param cur] with configuration [param config_id] and [param gun_id] (its remembered round [param ammo] comes with it, "" = the default); a kit /
## engine the configuration excludes is dropped.
static func _with_config(data: Dictionary, cur: Dictionary, config_id: String, gun_id: String, ammo: String = "") -> Dictionary:
	var cfg := TankConfigs.get_config(data, config_id)
	cur["configuration"] = config_id
	cur["gun"] = gun_id
	cur["ammo"] = ammo
	for key: String in ["kit", "engine"]:
		if _excluded(cfg, key, str(cur[key])):
			cur[key] = ""
	return {"tank_id": str(data["id"]), "loadout": cur, "full_hp": false}


# --- offers for the panel ---------------------------------------------------------------------------------------

## The tank offers of [param t]'s side, every roster family in tier then roster order: `{family, name, tier, role, roles, price,
## built, planned, owned, active, action, reason, unlock_in_s}`. `role` is the stock configuration's (planned: its first configuration's),
## `roles` every configuration's (built ones only for a built family, planned entries too as `planned_roles`); `price` -1 for a planned
## family; `action` is what a click sends (`buy_tank`, or `switch_tank` for an owned family) and `reason` its [method check]
## result; `unlock_in_s` seconds until its tier unlocks (0 = open, always 0 without tier timers); `sell_value` the gold [method
## tank_sale_value] gives for it (0 unless it is owned, not the active one and the data has `tank_sell_frac`), `sell_reason` the
## [method check] of `sell_tank` for it ("" = can be sold now, `active` / `not_owned` / `unknown` / ... otherwise).
static func tank_offers(state: MatchState, db: DataDB, t: TankState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if state.economy == null or t.econ == null:
		return out
	var side := state.team_sides[t.team]
	if not db.has_roster(side):
		return out
	for tier_entry: Dictionary in db.roster(side)["tiers"]:
		var tier := int(tier_entry["tier"])
		for f: Dictionary in tier_entry["families"]:
			var id := str(f["id"])
			var planned := bool(f.get("planned", false)) or not db.has_tank(id)
			var owned := t.econ.owns_family(id)
			var action := "switch_tank" if owned else "buy_tank"
			var roles: Array[String] = []
			var planned_roles: Array[String] = []
			var role := ""
			var name := str(f.get("name", id))
			var price := -1
			if planned:
				for c: Dictionary in f.get("configurations", []):
					planned_roles.append(EconomyRules.norm_role(str(c.get("role", ""))))
				role = planned_roles[0] if not planned_roles.is_empty() else ""
			else:
				var data := db.tank(id)
				name = str(data.get("name", id))
				price = int(data.get("price", 0))
				role = stock_role(data)
				for c: Dictionary in TankConfigs.list(data):
					var cr := EconomyRules.norm_role(str(c.get("role", "")))
					if TankConfigs.is_planned(c):
						planned_roles.append(cr)
					elif not roles.has(cr):
						roles.append(cr)
			out.append({"family": id, "name": name, "tier": tier, "role": role, "roles": roles, "planned_roles": planned_roles,
					"price": price, "built": not planned, "planned": planned, "owned": owned, "active": id == t.tank_id,
					"action": action, "reason": check(state, db, t, action, "", id, -1),
					"unlock_in_s": Economy.tier_unlock_in_s(state, tier),
					"sell_value": tank_sale_value(state, t, id) if owned and id != t.tank_id else 0,
					"sell_reason": check(state, db, t, "sell_tank", "", id, -1)})
	return out


## The tank grid: 6 rows (tier 0..5), each a dictionary role -> `Array` of [method tank_offers] entries (every role of [constant ROLES]
## is a key; a planned family with no role sits under "").
static func tank_grid(state: MatchState, db: DataDB, t: TankState) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for tier in 6:
		var row: Dictionary = {}
		for role in ROLES:
			row[role] = []
		rows.append(row)
	for o in tank_offers(state, db, t):
		var row := rows[int(o["tier"])]
		var key := str(o["role"])
		if not row.has(key):
			row[key] = []
		(row[key] as Array).append(o)
	return rows


## The upgrades of [param t]'s active family: `{family, name, configuration, configurations, guns, kits, engines, hulls, hull, ammo, tank_xp}`. Every entry is
## `{kind, id, name, price, owned, equipped, planned, requires, action, reason, xp, fee, slot, tag}`: `price` is the gold it costs
## now (the `fee` of an XP entry), `xp` its tank XP cost (0 = a gold entry), `slot` `stock` / `upgrade` / `option` (data, else `stock` for
## a stock entry and `option` for the rest), `tag` the provenance tag ("" if none); the dictionary also has `tank_xp` (the active
## family's XP). `action` is what a click sends (`buy_upgrade`, or
## the free `equip_*` for an owned one), `reason` its [method check] result (an equipped one says `owned`). `guns` are those of the
## active configuration, `kits` start with the "no kit" entry (`id` ""), kits and engines the configuration excludes are not listed,
## a configuration carries its `role`. The upgrade tree (progression overhaul) adds:
## - `hulls`: `[{kind: "hull", id, name, tag, step (1-based), xp, fee, owned, fitted (the highest owned step), next (the one buyable next), action
##   ("buy_upgrade", "" once owned), reason}]` in step order (empty for a tank without `hulls`); top-level `hull` = the fitted step's id ("" without hulls);
## - on **every gun entry** `rounds`: `[{kind: "ammo", id, shop_id (what `buy_upgrade` / `equip_ammo` sends: the plain round id for the fitted gun,
##   `"<gun>/<round>"` for another gun of the line), name, round_kind (ap / he / heat), pen (the round's `pen_mm`), damage (gun damage x the round's
##   multiplier), xp, fee, owned, loaded (this round is in the gun now: the fitted gun's loaded round, else the round last loaded in it),
##   default (the gun's default round: first in the list, free, always owned), action ("buy_upgrade", "equip_ammo" for the fitted gun's owned rounds, ""
##   for an owned round of a gun that is not fitted), reason}]`; top-level `ammo` = the round id loaded in the fitted gun.
static func upgrade_offers(state: MatchState, db: DataDB, t: TankState) -> Dictionary:
	var out := {"family": t.tank_id, "name": "", "configuration": "", "configurations": [], "guns": [], "kits": [], "engines": [],
			"tank_xp": 0.0, "hulls": [], "hull": "", "ammo": ""}
	if state.economy == null or t.econ == null or not db.has_tank(t.tank_id):
		return out
	var data := db.tank(t.tank_id)
	var fam := t.econ.family(t.tank_id)
	var lo: Dictionary = t.def.loadout
	var cfg_id := str(lo["configuration"])
	var active := TankConfigs.get_config(data, cfg_id)
	out["name"] = str(data.get("name", t.tank_id))
	out["configuration"] = cfg_id
	out["tank_xp"] = fam.xp
	var hull_list := TankConfigs.hulls(data)
	for i in hull_list.size():
		var h: Dictionary = hull_list[i]
		var owned_h := i <= fam.hull_step
		out["hull"] = str(h["id"]) if i == fam.hull_step else out["hull"]
		(out["hulls"] as Array).append({"kind": "hull", "id": str(h["id"]), "name": str(h.get("name", h["id"])), "tag": str(h.get("tag", "")),
				"step": i + 1, "xp": int(h.get("xp", 0)), "fee": int(h.get("fee", 0)), "owned": owned_h, "fitted": i == fam.hull_step,
				"next": i == fam.hull_step + 1, "action": "" if owned_h else "buy_upgrade",
				"reason": check(state, db, t, "buy_upgrade", "hull", str(h["id"]), -1)})
	out["ammo"] = loaded_round(db, t)
	for c: Dictionary in TankConfigs.list(data):
		var id := str(c["id"])
		var owned := fam.has_config(id)
		var entry := _offer("configuration", id, str(c.get("name", id)), _gold_of(c), owned, id == cfg_id,
				TankConfigs.is_planned(c), "", "equip_config" if owned else "buy_upgrade")
		_tree_fields(entry, c)
		entry["role"] = EconomyRules.norm_role(str(c.get("role", "")))
		entry["reason"] = check(state, db, t, str(entry["action"]), "configuration", id, -1)
		(out["configurations"] as Array).append(entry)
	for e: Dictionary in active.get("guns", []):
		var id := str(e["gun"])
		var owned := fam.has_gun(cfg_id, id)
		var gun_name := str(db.gun(id).get("name", id))
		var entry := _offer("gun", id, gun_name, _gold_of(e), owned, id == str(lo["gun"]), false,
				str(e["requires"]) if e.get("requires") is String else "", "equip_gun" if owned else "buy_upgrade")
		_tree_fields(entry, e)
		entry["reason"] = check(state, db, t, str(entry["action"]), "gun", id, -1)
		entry["rounds"] = _round_offers(state, db, t, fam, cfg_id, e)
		(out["guns"] as Array).append(entry)
	var none := _offer("kit", "", "No kit", 0, true, str(lo["kit"]) == "", false, "", "equip_kit")
	none["reason"] = check(state, db, t, "equip_kit", "kit", "", -1)
	(out["kits"] as Array).append(none)
	for key: String in ["kit", "engine"]:
		var list: Array = []
		var up: Variant = data.get("upgrades")
		if up is Dictionary and (up as Dictionary).get(key + "s") is Array:
			list = (up as Dictionary)[key + "s"]
		for e: Dictionary in list:
			var id := str(e[key])
			if _excluded(active, key, id):
				continue
			var owned := fam.has_kit(id) if key == "kit" else fam.has_engine(id)
			var db_entry: Dictionary = db.kit(id) if key == "kit" else db.engine(id)
			var action := "buy_upgrade"
			if owned:
				action = "equip_" + key
			var entry := _offer(key, id, str(db_entry.get("name", id)), int(e.get("price", 0)), owned, id == str(lo[key]), false,
					str(e["requires"]) if e.get("requires") is String else "", action)
			entry["reason"] = check(state, db, t, action, key, id, -1)
			(out[key + "s"] as Array).append(entry)
	return out


## The `rounds` of one gun-line entry [param e] of the active configuration [param cfg_id] (see [method upgrade_offers]).
static func _round_offers(state: MatchState, db: DataDB, t: TankState, fam: OwnedFamily, cfg_id: String, e: Dictionary) -> Array:
	var out: Array = []
	var gun_id := str(e["gun"])
	if not db.has_gun(gun_id):
		return out
	var gun := db.gun(gun_id)
	var fitted := gun_id == str(t.def.loadout["gun"])
	var default_id := str(gun.get("default_ammo", "ap"))
	var loaded_here := loaded_round(db, t) if fitted else str(fam.gun_ammo.get(OwnedFamily.gun_key(cfg_id, gun_id), default_id))
	if not fitted and loaded_here != default_id and not fam.has_round(cfg_id, gun_id, loaded_here):
		loaded_here = default_id
	var rounds: Dictionary = gun["ammo"]
	var listed: Array = [{"id": default_id}]
	listed.append_array(TankConfigs.entry_rounds(db.tank(t.tank_id), cfg_id, gun_id))
	for r: Dictionary in listed:
		var rid := str(r["id"])
		if not rounds.has(rid) or not (rounds[rid] as Dictionary).has("pen_mm"):
			continue
		var src: Dictionary = rounds[rid]
		var is_default := rid == default_id
		var kind := GunDef.round_kind_of_data(rid, src)
		var shop_id := rid if fitted else "%s/%s" % [gun_id, rid]
		var owned := is_default or fam.has_round(cfg_id, gun_id, rid)
		var action := "buy_upgrade"
		var reason := ""
		if owned:
			action = "equip_ammo" if fitted else ""
			reason = check(state, db, t, "equip_ammo", "ammo", rid, -1) if fitted else ""
		else:
			reason = check(state, db, t, "buy_upgrade", "ammo", shop_id, -1)
		out.append({"kind": "ammo", "id": rid, "shop_id": shop_id, "name": str(src.get("name", kind.to_upper())), "round_kind": kind,
				"pen": float(src["pen_mm"]), "damage": float(gun["damage"]) * float(src["damage_mult"]), "xp": int(r.get("xp", 0)),
				"fee": int(r.get("fee", 0)), "owned": owned, "loaded": rid == loaded_here, "default": is_default, "action": action,
				"reason": reason})
	return out


static func _offer(kind: String, id: String, name: String, price: int, owned: bool, equipped: bool, planned: bool,
		requires: String, action: String) -> Dictionary:
	return {"kind": kind, "id": id, "name": name, "price": price, "owned": owned, "equipped": equipped, "planned": planned,
			"requires": requires, "action": action, "reason": "", "xp": 0, "fee": 0, "slot": "option", "tag": ""}


## The gold an entry costs: its `fee` when it has an `xp` cost, else its `price`.
static func _gold_of(entry: Dictionary) -> int:
	return int(entry.get("fee", 0)) if entry.has("xp") else int(entry.get("price", 0))


## Fills `xp`, `fee`, `slot`, `tag` of an offer from the configuration / gun-line entry [param entry].
static func _tree_fields(offer: Dictionary, entry: Dictionary) -> void:
	offer["xp"] = int(entry.get("xp", 0))
	offer["fee"] = int(entry.get("fee", 0))
	var stock := entry.get("stock") is bool and bool(entry["stock"])
	offer["slot"] = str(entry.get("slot", "stock" if stock else "option"))
	offer["tag"] = str(entry.get("tag", ""))


## The items for sale: `{id, name, line, kind, price, max_stack, passive, carried, reason, full_price, cost, consumes, stats, components, from, next, level}`
## for every item of `items.json` (sorted by id); `carried` = how many the tank has, `reason` = [method check] of `buy_item`. `price` = `full_price` =
## the item's worth from scratch (worth, bounty and the sale value use it); `cost` = what this tank pays **now** ([method item_plan], the same as
## [method price]); `consumes` = the slot indices a purchase would eat (stat items), `stats` = stat -> `{flat, pct}` (empty for a non-stat item),
## `components` = ids of the two parts of a combined item, `from` = the lower level, `next` = the next level ("" = none), `level` 1..3 (0 for a non-stat item).
static func item_offers(state: MatchState, db: DataDB, t: TankState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var r := state.economy
	if r == null or t.econ == null:
		return out
	for id in r.item_ids:
		var it := r.item(id)
		var carried := 0
		for i in t.econ.slot_item.size():
			if t.econ.slot_item[i] == id:
				carried += t.econ.slot_count[i]
		var plan := item_plan(r, t.econ, id)
		out.append({"id": id, "name": it.name, "line": it.line, "kind": it.kind, "price": it.price, "max_stack": it.max_stack,
				"passive": it.passive, "carried": carried, "reason": check(state, db, t, "buy_item", "", id, -1),
				"full_price": it.price, "cost": int(plan["cost"]), "consumes": plan["consumes"], "stats": it.stats.duplicate(true),
				"components": it.components.duplicate(), "from": it.from_id, "next": it.next_id,
				"level": it.level if it.kind == ItemDef.KIND_STAT else 0})
	return out


## The inventory of [param t]: one entry per slot `{slot, item, count, name, kind, passive, sell_value (the whole stack, `floor(full price * sell_frac)`
## per item), level (1..3 for a stat item, 0 otherwise), stats (stat -> `{flat, pct}`, empty for a non-stat item), cooldown_left_s, active (a repair kit
## running / binoculars on)}`; an empty slot has `item` "".
static func inventory(state: MatchState, t: TankState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var r := state.economy
	if r == null or t.econ == null:
		return out
	for i in t.econ.slot_item.size():
		var id := t.econ.slot_item[i]
		var it := r.item(id) if id != "" else null
		var entry := {"slot": i, "item": id, "count": t.econ.slot_count[i], "name": "", "kind": "", "passive": false,
				"sell_value": 0, "level": 0, "stats": {}, "cooldown_left_s": 0.0, "active": false}
		if it != null:
			entry["name"] = it.name
			entry["kind"] = it.kind
			entry["passive"] = it.passive
			entry["sell_value"] = sale_value(r, id) * t.econ.slot_count[i]
			if it.kind == ItemDef.KIND_STAT:
				entry["level"] = it.level
				entry["stats"] = it.stats.duplicate(true)
			entry["cooldown_left_s"] = Items.cooldown_left_s(state, t, id)
			entry["active"] = t.econ.repair_active() if it.kind == ItemDef.KIND_REPAIR_KIT else t.econ.bino_on
		out.append(entry)
	return out

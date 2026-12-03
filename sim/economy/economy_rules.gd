class_name EconomyRules
extends RefCounted
## Typed `data/economy.json` + `data/items.json` (seconds -> ticks), built once per match in match mode (ADR 0036). Not state,
## not hashed. See the files' `note` for every key. [member MatchState.economy] holds it; null = no economy (duel, sandbox, or
## a data dir without the two files).

## Number of tiers (0..5) of the tank grid.
const TIERS: int = 6

var start_gold: int = 0
var shop_radius_m: float = 0.0
## Tick at which tier 0..5 can be bought (`tier_unlock_min` x 60 x tick rate). Absent key: [constant TIERS] zeros.
var tier_unlock_ticks: Array[int] = []
## True when the data has tier timers: `tier_unlock_min` present with any value above 0. False = every tier can be bought from the
## start (progression overhaul: the pacing comes from prices and income); [member tier_unlock_ticks] is then not read.
var tier_timers: bool = false
## Fraction of its worth a tank sells for; negative (the key is absent) = tanks cannot be sold.
var tank_sell_frac: float = -1.0
## [member tank_sell_frac] in whole per-mille (the sale value is computed in integers); 0 when tanks cannot be sold.
var tank_sell_permille: int = 0
## What a tier 0 starter (price 0) counts as in its worth for the bounty ([method Economy.family_worth]); 0 = it counts as 0. Not for
## the sale: a free starter sells for its fees only.
var free_tank_price: int = 0
## True when any tank file of the data carries an XP cost (hull steps, configurations, gun-line entries, rounds): tank XP is
## earned and spent only then ([TankXp]; the amounts are `crew.json xp`, so it also needs the crew file). Without it a match plays, hashes and logs exactly as before tank XP existed.
var tank_xp_on: bool = false
var wave_share_radius_m: float = 0.0
## Unit kind -> gold.
var wave_gold: Dictionary = {}
var bounty_base: int = 0
var bounty_worth_mult: float = 0.0
## [member bounty_worth_mult] in whole per-mille (the bounty is computed in integers).
var bounty_worth_permille: int = 0
var assist_window_ticks: int = 0
var assist_share: float = 0.0
## [member assist_share] in whole per-mille.
var assist_share_permille: int = 0
var depot_income: int = 0
var depot_tick_ticks: int = 1
var passive_tick_ticks: int = 1
var passive_base: int = 0
var passive_add: int = 0
var passive_add_every_ticks: int = 1
var passive_max: int = 0
## Caps tables in ascending `max_team_size`: `{max_team_size, limits: [{roles: Array[String], max}], tier_limits: [{min_tier, max}]}`.
var caps: Array[Dictionary] = []
## Role -> tier below which a tank of that role is free (neither counted nor checked by the caps).
var free_below_tier: Dictionary = {}
var slots: int = 6
var sell_frac: float = 0.5
## Item id -> [ItemDef]; ids sorted.
var items: Dictionary = {}
var item_ids: Array[String] = []
## Stat id -> cap (relative change vs the tank's own value; `items.json` `caps`): see [StatMods].
var stat_caps: Dictionary = {}
## The data the rules were built from (prices of families and upgrades are read from it). Not state.
var db: DataDB = null
var tick_hz: int = 30


## Builds the rules from [param db]; null when it has no `economy.json` / `items.json`. [param sight_scale]: the match's sight factor
## ([member SimRules.sight_scale]) for the sight bonus of the binoculars.
static func from_db(p_db: DataDB, p_tick_hz: int, sight_scale: float = 1.0) -> EconomyRules:
	if not p_db.has_economy():
		return null
	var d := p_db.economy()
	var hz := float(p_tick_hz)
	var r := EconomyRules.new()
	r.db = p_db
	r.tick_hz = p_tick_hz
	r.start_gold = int(d["start_gold"])
	r.shop_radius_m = float(d["shop_radius_m"])
	if d.get("tier_unlock_min") is Array:
		for minutes: Variant in d["tier_unlock_min"]:
			var ticks := roundi(float(minutes) * 60.0 * hz)
			r.tier_unlock_ticks.append(ticks)
			if ticks > 0:
				r.tier_timers = true
	if not r.tier_timers:
		r.tier_unlock_ticks.clear()
		for i in TIERS:
			r.tier_unlock_ticks.append(0)
	r.tank_sell_frac = float(d.get("tank_sell_frac", -1.0))
	r.tank_sell_permille = roundi(r.tank_sell_frac * 1000.0) if r.tank_sell_frac >= 0.0 else 0
	r.free_tank_price = int(d.get("free_tank_price", 0))
	r.tank_xp_on = _any_tank_xp(p_db)
	r.wave_share_radius_m = float(d["wave_share_radius_m"])
	for kind: String in d["wave_gold"]:
		r.wave_gold[kind] = int(d["wave_gold"][kind])
	r.bounty_base = int(d["bounty_base"])
	r.bounty_worth_mult = float(d["bounty_worth_mult"])
	r.bounty_worth_permille = roundi(r.bounty_worth_mult * 1000.0)
	r.assist_window_ticks = roundi(float(d["assist_window_s"]) * hz)
	r.assist_share = float(d["assist_share"])
	r.assist_share_permille = roundi(r.assist_share * 1000.0)
	r.depot_income = int(d["depot_income"])
	r.depot_tick_ticks = maxi(roundi(float(d["depot_tick_s"]) * hz), 1)
	var p: Dictionary = d["passive"]
	r.passive_tick_ticks = maxi(roundi(float(p["tick_s"]) * hz), 1)
	r.passive_base = int(p["base"])
	r.passive_add = int(p["add"])
	r.passive_add_every_ticks = maxi(roundi(float(p["add_every_s"]) * hz), 1)
	r.passive_max = int(p["max"])
	for table: Dictionary in d["caps"]:
		var limits: Array[Dictionary] = []
		for lim: Dictionary in table["limits"]:
			var roles: Array[String] = []
			for role: Variant in lim["roles"]:
				roles.append(str(role))
			limits.append({"roles": roles, "max": int(lim["max"])})
		var tier_limits: Array[Dictionary] = []
		for tl: Dictionary in table["tier_limits"]:
			tier_limits.append({"min_tier": int(tl["min_tier"]), "max": int(tl["max"])})
		r.caps.append({"max_team_size": int(table["max_team_size"]), "limits": limits, "tier_limits": tier_limits})
	for role: String in d["free_below_tier"]:
		r.free_below_tier[role] = int(d["free_below_tier"][role])
	var it: Dictionary = p_db.items()
	r.slots = int(it["slots"])
	r.sell_frac = float(it["sell_frac"])
	var ids: Array = (it["items"] as Dictionary).keys()
	ids.sort()
	for id: String in ids:
		r.items[id] = ItemDef.from_dict(id, it["items"][id], p_tick_hz, sight_scale)
		r.item_ids.append(id)
	r._derive_stat_items()
	return r


## True when any tank of [param db] (sorted id order) has an `xp` cost: a hull step, a configuration, a gun-line entry or a round
## of a gun-line entry's `ammo` list (also the legacy `upgrades.guns` line).
static func _any_tank_xp(db: DataDB) -> bool:
	for id in db.tank_ids():
		var data := db.tank(id)
		if data.get("hulls") is Array:
			for h: Variant in data["hulls"]:
				if h is Dictionary and (h as Dictionary).has("xp"):
					return true
		for c: Dictionary in TankConfigs.list(data):
			if c.has("xp"):
				return true
			if c.get("guns") is Array:
				for e: Variant in c["guns"]:
					if e is Dictionary and _entry_has_xp(e):
						return true
	return false


static func _entry_has_xp(entry: Dictionary) -> bool:
	if entry.has("xp"):
		return true
	if entry.get("ammo") is Array:
		for a: Variant in entry["ammo"]:
			if a is Dictionary and (a as Dictionary).has("xp"):
				return true
	return false


## The caps table for a map of [param team_size] seats per team: the first whose `max_team_size` is at least that, else the last.
func caps_for(team_size: int) -> Dictionary:
	for table in caps:
		if team_size <= int(table["max_team_size"]):
			return table
	return caps[caps.size() - 1]


## Gold per passive payment at tick [param tick]: `min(max, base + add * floor(time / add_every))`.
@warning_ignore("integer_division")
func passive_amount(tick: int) -> int:
	return mini(passive_max, passive_base + passive_add * (tick / passive_add_every_ticks))


## Stat items: the full price of every item (component price; recipe price + its components' full prices; level price + the lower level's full
## price), the `next` link of every item that is the `from` of another, and the caps ([member stat_caps]). The validator has refused loops, so the
## recursion ends; a depth guard keeps a hand-built bad dictionary from running away.
func _derive_stat_items() -> void:
	for id in item_ids:
		var it: ItemDef = items[id]
		if it.kind != ItemDef.KIND_STAT:
			continue
		it.price = _full_price(id, 0)
		if it.from_id != "" and items.has(it.from_id) and (items[it.from_id] as ItemDef).next_id == "":
			(items[it.from_id] as ItemDef).next_id = id
	var caps: Variant = db.items().get("caps")
	if caps is Dictionary:
		for stat: String in caps:
			stat_caps[stat] = float(caps[stat])


func _full_price(id: String, depth: int) -> int:
	var it := item(id)
	if it == null or depth > 8:
		return 0
	var total := it.own_cost
	for c in it.components:
		total += _full_price(c, depth + 1)
	if it.from_id != "":
		total += _full_price(it.from_id, depth + 1)
	return total


## The item [param id], null when unknown.
func item(id: String) -> ItemDef:
	var it: Variant = items.get(id)
	return it as ItemDef


## Role name used by the caps: the legacy `scout` counts as `light`.
static func norm_role(role: String) -> String:
	return "light" if role == "scout" else role

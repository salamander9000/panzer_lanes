class_name ItemDef
extends RefCounted
## One inventory item of `data/items.json` (seconds -> ticks). Built once per match by [EconomyRules]; numbers only from data.

const KIND_REPAIR_KIT: String = "repair_kit"
const KIND_BINOCULARS: String = "binoculars"
const KIND_STAT: String = "stat"
## How deep a recipe / level chain is followed (full price, shop plan, bot steps); the validator refuses loops, this only guards a hand-built bad dictionary.
const MAX_CHAIN_DEPTH: int = 8

var id: String = ""
## `repair_kit`, `binoculars` or `stat` (what the sim does with it).
var kind: String = ""
var name: String = ""
## One-line description for the UI.
var line: String = ""
## Gold the item is worth: what it costs from scratch. For a stat item the **full price** ([method EconomyRules.from_db] derives it: a
## component's `price`; a combined item's `recipe_price` + the full price of its components; a level item's `level_price` + the full price
## of the item it is `from`). Worth, bounty and the sale value use it; what a tank pays for it *now* is [method Shop.price].
var price: int = 0
var max_stack: int = 1
## Works while carried and cannot be used (using its slot is refused `passive`).
var passive: bool = false
## One is used up per use.
var consumable: bool = false
## repair_kit: fraction of max hp healed over [member duration_ticks]; cooldown after a use.
var heal_frac: float = 0.0
var duration_ticks: int = 1
var cooldown_ticks: int = 0
## binoculars: ticks standing still before the bonus applies, the bonus (m) and what counts as standing still (|speed| below, m/s).
var still_delay_ticks: int = 0
var sight_add_m: float = 0.0
var still_speed_mps: float = 0.0
## stat: the item's own price step before the derivation: the component's `price`, the combined item's `recipe_price`, the level item's `level_price`.
var own_cost: int = 0
## stat: stat id -> `{flat: float, pct: float}` (absent parts are 0). See [StatMods].
var stats: Dictionary = {}
## stat, combined item: the ids of its two components (data `components`); empty for a component or a level item.
var components: Array[String] = []
## stat, level item: the id of the lower level (data `from`); "" otherwise.
var from_id: String = ""
## stat: the id of the next level (data `next`, or found from another item's `from`); "" = none.
var next_id: String = ""
## stat: 1 for a plain item, 2 / 3 for a level item (data `level`).
var level: int = 1


## [param sight_scale]: the match's sight factor ([member SimRules.sight_scale]), applied to the binoculars' `sight_add_m`.
static func from_dict(item_id: String, d: Dictionary, tick_hz: int, sight_scale: float = 1.0) -> ItemDef:
	var it := ItemDef.new()
	var hz := float(tick_hz)
	it.id = item_id
	it.kind = str(d["kind"])
	it.name = str(d["name"])
	it.line = str(d["line"])
	it.price = int(d.get("price", 0))
	it.max_stack = int(d["max_stack"])
	it.passive = bool(d.get("passive", false))
	it.consumable = bool(d.get("consumable", false))
	if it.kind == KIND_REPAIR_KIT:
		it.heal_frac = float(d["heal_frac"])
		it.duration_ticks = maxi(roundi(float(d["duration_s"]) * hz), 1)
		it.cooldown_ticks = roundi(float(d["cooldown_s"]) * hz)
	elif it.kind == KIND_BINOCULARS:
		it.still_delay_ticks = roundi(float(d["still_delay_s"]) * hz)
		it.sight_add_m = float(d["sight_add_m"]) * sight_scale
		it.still_speed_mps = float(d["still_speed_mps"])
	elif it.kind == KIND_STAT:
		var st: Dictionary = d["stats"]
		for stat: String in st:
			var e: Dictionary = st[stat]
			it.stats[stat] = {"flat": float(e.get("flat", 0.0)), "pct": float(e.get("pct", 0.0))}
		for c: Variant in d.get("components", []):
			it.components.append(str(c))
		it.from_id = str(d.get("from", ""))
		it.next_id = str(d.get("next", ""))
		it.level = int(d.get("level", 1))
		if d.has("price"):
			it.own_cost = int(d["price"])
		elif d.has("recipe_price"):
			it.own_cost = int(d["recipe_price"])
		else:
			it.own_cost = int(d.get("level_price", 0))
		it.price = it.own_cost   # the full price is derived by EconomyRules once every item is loaded
	return it

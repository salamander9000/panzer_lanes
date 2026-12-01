class_name ItemDef
extends RefCounted
## One inventory item of `data/items.json` (seconds -> ticks). Built once per match by [EconomyRules]; numbers only from data.

const KIND_REPAIR_KIT: String = "repair_kit"
const KIND_BINOCULARS: String = "binoculars"

var id: String = ""
## `repair_kit` or `binoculars` (what the sim does with it).
var kind: String = ""
var name: String = ""
## One-line description for the UI.
var line: String = ""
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


## [param sight_scale]: the match's sight factor ([member SimRules.sight_scale]), applied to the binoculars' `sight_add_m`.
static func from_dict(item_id: String, d: Dictionary, tick_hz: int, sight_scale: float = 1.0) -> ItemDef:
	var it := ItemDef.new()
	var hz := float(tick_hz)
	it.id = item_id
	it.kind = str(d["kind"])
	it.name = str(d["name"])
	it.line = str(d["line"])
	it.price = int(d["price"])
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
	return it

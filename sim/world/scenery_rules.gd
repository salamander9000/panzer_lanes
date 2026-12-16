class_name SceneryRules
extends RefCounted
## Typed `data/rules/scenery.json`: the durability of destructible scenery per kind (`tree`, `wall`, `house`, design/specs/destructible_scenery.md) and, from round 3 (ADR 0070),
## the crush classes ([CrushClass]) a tank hull flattens scenery with.

## Kind -> hit points a direct shell hit takes off (a float: HE hits are scaled by `he_mult`).
var _hp: Dictionary = {}
## Kind -> multiplier on the damage of an HE shell that stops on the obstacle.
var _he_mult: Dictionary = {}
## Kind -> true when any tank hull contact breaks it (the tank is not pushed).
var _tank_contact: Dictionary = {}
## The smallest approach speed (m/s) at which a ram counts (`crush.min_impact_mps`); 0 when the file has no crush block.
var min_impact_mps: float = 0.0
## The share of its forward top speed a bot assumes it arrives with at an obstacle (`crush.bot_cruise_frac`): the bots' steering treats what its own tank breaks at that speed as passable.
var bot_cruise_frac: float = 0.0
## A forest group is a steering obstacle for the bots while at least this share of its trees stands (`crush.bot_forest_open_frac`).
var bot_forest_open_frac: float = 0.0
## Class id (StringName) -> [CrushClass]; empty without a `crush` block.
var crush_classes: Dictionary = {}


## Builds the rules from the file's dictionary (`{tree: {hp, he_mult, tank_contact?}, wall: {...}, house: {...}, fence: {...}, crush?: {min_impact_mps, classes}}`; validated by DataDB).
static func from_dict(d: Dictionary) -> SceneryRules:
	var r := SceneryRules.new()
	for kind: String in ["tree", "wall", "house", "fence"]:
		var k: Dictionary = d[kind]
		r._hp[StringName(kind)] = float(k["hp"])
		r._he_mult[StringName(kind)] = float(k["he_mult"])
		r._tank_contact[StringName(kind)] = bool(k.get("tank_contact", kind == "fence"))   # a fence always yields to a hull (absent = true; the validator rejects false)
	if d.get("crush") is Dictionary:
		var cr: Dictionary = d["crush"]
		r.min_impact_mps = float(cr["min_impact_mps"])
		r.bot_cruise_frac = float(cr["bot_cruise_frac"])
		r.bot_forest_open_frac = float(cr["bot_forest_open_frac"])
		var classes: Dictionary = cr["classes"]
		var ids: Array = classes.keys()
		ids.sort()
		for id: String in ids:
			r.crush_classes[StringName(id)] = CrushClass.from_dict(StringName(id), classes[id])
	return r


## Hit points of a fresh obstacle of [param kind].
func hp_of(kind: StringName) -> float:
	return float(_hp.get(kind, 0.0))


## Multiplier on the damage of an HE shell against [param kind].
func he_mult_of(kind: StringName) -> float:
	return float(_he_mult.get(kind, 1.0))


## True when a tank hull touching an obstacle of [param kind] breaks it.
func tank_contact_of(kind: StringName) -> bool:
	return bool(_tank_contact.get(kind, false))


## The [CrushClass] named [param id] in `crush.classes`; null for `&""` (an obstacle without a crush class) and for an id the file does not define.
func crush_class_of(id: StringName) -> CrushClass:
	return crush_classes.get(id) as CrushClass

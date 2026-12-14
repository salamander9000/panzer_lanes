class_name SceneryRules
extends RefCounted
## Typed `data/rules/scenery.json`: the durability of destructible scenery per kind (`tree`, `wall`, `house`, design/specs/destructible_scenery.md).

## Kind -> hit points a direct shell hit takes off (a float: HE hits are scaled by `he_mult`).
var _hp: Dictionary = {}
## Kind -> multiplier on the damage of an HE shell that stops on the obstacle.
var _he_mult: Dictionary = {}
## Kind -> true when any tank hull contact breaks it (the tank is not pushed).
var _tank_contact: Dictionary = {}


## Builds the rules from the file's dictionary (`{tree: {hp, he_mult, tank_contact?}, wall: {...}, house: {...}, fence: {...}}`; validated by DataDB).
static func from_dict(d: Dictionary) -> SceneryRules:
	var r := SceneryRules.new()
	for kind: String in ["tree", "wall", "house", "fence"]:
		var k: Dictionary = d[kind]
		r._hp[StringName(kind)] = float(k["hp"])
		r._he_mult[StringName(kind)] = float(k["he_mult"])
		r._tank_contact[StringName(kind)] = bool(k.get("tank_contact", kind == "fence"))   # a fence always yields to a hull (absent = true; the validator rejects false)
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

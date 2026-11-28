class_name SimRules
extends RefCounted
## Typed `data/rules/sim.json` plus the armour rules, built once per match.

var tick_hz: int = 0
## Seconds per tick (1 / tick_hz).
var dt: float = 0.0
var speed_keep_mult: float = 0.0
var tank_speed_keep_mult: float = 0.0
## Mass class name -> float.
var mass_push_share: Dictionary = {}
var reverse_steer_inverted_default: bool = false
var wreck_lifetime_s: float = 0.0
## Wreck lifetime in ticks (0 = until match end).
var wreck_lifetime_ticks: int = 0
var low_cover_m: float = 0.0
## Below this |speed| (m/s) a tank counts as standing and turns at the standing rate.
var standing_speed_mps: float = 0.0
var armour: ArmourRules = null


static func from_dicts(sim: Dictionary, armour_rules: Dictionary) -> SimRules:
	var r := SimRules.new()
	r.tick_hz = int(sim["tick_hz"])
	r.dt = 1.0 / float(r.tick_hz)
	var col: Dictionary = sim["collision"]
	r.speed_keep_mult = float(col["speed_keep_mult"])
	r.tank_speed_keep_mult = float(col["tank_speed_keep_mult"])
	for k: String in col["mass_push_share"]:
		r.mass_push_share[k] = float(col["mass_push_share"][k])
	r.reverse_steer_inverted_default = bool(sim["reverse_steer_inverted_default"])
	r.wreck_lifetime_s = float(sim["wreck_lifetime_s"])
	r.wreck_lifetime_ticks = roundi(r.wreck_lifetime_s * float(r.tick_hz))
	r.low_cover_m = float(sim["shells"]["low_cover_m"])
	r.standing_speed_mps = float(sim["movement"]["standing_speed_mps"])
	r.armour = ArmourRules.from_dict(armour_rules)
	return r


## How much of a tank-vs-tank overlap a tank of this mass class takes (before normalising per pair).
func push_share(mass_class: String) -> float:
	return float(mass_push_share.get(mass_class, 1.0))

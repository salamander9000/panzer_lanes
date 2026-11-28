class_name ArmourRules
extends RefCounted
## Typed `data/rules/armour.json` (angles in radians), built once per match.

var eff_cap_mult: float = 4.0
var ricochet_rad: float = 0.0
var overmatch_ratio: float = 3.0
var ricochet_damage_mult: float = 0.0
var partial_r_min: float = 0.6
var partial_min_mult: float = 0.25
var chip_mult: float = 0.05


static func from_dict(d: Dictionary) -> ArmourRules:
	var r := ArmourRules.new()
	r.eff_cap_mult = float(d["eff_cap_mult"])
	r.ricochet_rad = deg_to_rad(float(d["ricochet_deg"]))
	r.overmatch_ratio = float(d["overmatch_ratio"])
	r.ricochet_damage_mult = float(d["ricochet_damage_mult"])
	r.partial_r_min = float(d["partial_r_min"])
	r.partial_min_mult = float(d["partial_min_mult"])
	r.chip_mult = float(d["chip_mult"])
	return r

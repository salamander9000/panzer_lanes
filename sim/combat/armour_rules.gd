class_name ArmourRules
extends RefCounted
## Typed `data/rules/armour.json` (angles in radians), built once per match.

var eff_cap_mult: float = 0.0
var ricochet_rad: float = 0.0
## Ricochet angle of HEAT ammo (ADR 0020).
var heat_ricochet_rad: float = 0.0
var overmatch_ratio: float = 0.0
var ricochet_damage_mult: float = 0.0
var partial_r_min: float = 0.0
var partial_min_mult: float = 0.0
var chip_mult: float = 0.0
## Face -> damage multiplier applied after the armour result (ADR 0006 amendment): `front` / `side` / `rear` / `roof`.
var face_damage_mult: Dictionary = {}
## Spread knobs for balance batches (B027): a hit scales penetration / damage by `1 + uniform(-f, f)` drawn from the
## match rng. 0 = off and no draw is made.
var pen_spread_frac: float = 0.0
var damage_spread_frac: float = 0.0


static func from_dict(d: Dictionary) -> ArmourRules:
	var r := ArmourRules.new()
	r.eff_cap_mult = float(d["eff_cap_mult"])
	r.ricochet_rad = deg_to_rad(float(d["ricochet_deg"]))
	r.heat_ricochet_rad = deg_to_rad(float(d["heat_ricochet_deg"]))
	r.overmatch_ratio = float(d["overmatch_ratio"])
	r.ricochet_damage_mult = float(d["ricochet_damage_mult"])
	r.partial_r_min = float(d["partial_r_min"])
	r.partial_min_mult = float(d["partial_min_mult"])
	r.chip_mult = float(d["chip_mult"])
	var fm: Dictionary = d["face_damage_mult"]
	for face: String in ["front", "side", "rear", "roof"]:
		r.face_damage_mult[face] = float(fm[face])
	r.pen_spread_frac = float(d.get("pen_spread_frac", 0.0))
	r.damage_spread_frac = float(d.get("damage_spread_frac", 0.0))
	return r


## Damage multiplier of a face (`front` / `side` / `rear` / `roof`).
func face_mult(face: String) -> float:
	return float(face_damage_mult[face])

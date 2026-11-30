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
## Exponent of the partial curve: `mult = partial_min_mult + (1 - partial_min_mult) * x^exp` with x = 0..1 across the
## partial band (above 1 = steeper drop-off near the lower end).
var partial_curve_exp: float = 1.0
var chip_mult: float = 0.0
## HE on a non-pen (ADR 0020 amendment): share of the gun damage (`he_splash_damage_mult`), reduced by
## `he_armour_factor * effective_mm / he_reference_mm`, clamped to `he_min_mult .. 1`.
var he_splash_damage_mult: float = 0.0
var he_armour_factor: float = 0.0
var he_reference_mm: float = 1.0
var he_min_mult: float = 0.0
## Horizontal impact angle (rad) from which a `side` / `rear` hit counts as glancing: below it the face's damage
## multiplier applies, at or above it the `front` one (ADR 0006 amendment).
var face_bonus_max_angle_rad: float = 0.0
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
	r.partial_curve_exp = float(d["partial_curve_exp"])
	r.chip_mult = float(d["chip_mult"])
	r.he_splash_damage_mult = float(d["he_splash_damage_mult"])
	r.he_armour_factor = float(d["he_armour_factor"])
	r.he_reference_mm = float(d["he_reference_mm"])
	r.he_min_mult = float(d["he_min_mult"])
	r.face_bonus_max_angle_rad = deg_to_rad(float(d["face_bonus_max_angle_deg"]))
	var fm: Dictionary = d["face_damage_mult"]
	for face: String in ["front", "side", "rear", "roof"]:
		r.face_damage_mult[face] = float(fm[face])
	r.pen_spread_frac = float(d.get("pen_spread_frac", 0.0))
	r.damage_spread_frac = float(d.get("damage_spread_frac", 0.0))
	return r


## Damage multiplier of a hit on [param face] (`front` / `side` / `rear` / `roof`) at the impact angle [param h_rad]
## (horizontal angle to the face normal; for the roof the angle from the vertical). The one place of the rule (ADR 0006
## amendment): `side` and `rear` give their bonus only when `h_rad < face_bonus_max_angle_rad`; a glancing hit (at or
## above it) counts like `front`. `front` is always its own multiplier. `roof` keeps its multiplier **always**: its `h`
## is measured from the vertical and a shell that reaches the roof arcs in (always steeper than the limit), so the roof
## is the reward for getting above the tank.
func face_mult(face: String, h_rad: float) -> float:
	if (face == "side" or face == "rear") and h_rad >= face_bonus_max_angle_rad:
		return float(face_damage_mult["front"])
	return float(face_damage_mult[face])

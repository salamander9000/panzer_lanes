class_name ArmourRules
extends RefCounted
## Typed `data/rules/armour.json` (angles in radians), built once per match.

var eff_cap_mult: float = 0.0
var ricochet_rad: float = 0.0
## Ricochet angle of HEAT ammo (ADR 0020).
var heat_ricochet_rad: float = 0.0
var overmatch_ratio: float = 0.0
var ricochet_damage_mult: float = 0.0
## The damage curve (ADR 0032): break points `[r, mult]` with `r` strictly descending from 1.0, linear between them.
## Below the last point a non-HE hit is a chip ([member chip_mult]); HE takes `max(curve, he_min_mult)`.
var damage_curve: Array[Array] = []
var chip_mult: float = 0.0
## HE floor (ADR 0032): HE never ricochets and never chips; its multiplier is `max(curve(r), he_min_mult)`.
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
	for pt: Array in d["damage_curve"]:
		r.damage_curve.append([float(pt[0]), float(pt[1])])
	r.chip_mult = float(d["chip_mult"])
	r.he_min_mult = float(d["he_min_mult"])
	r.face_bonus_max_angle_rad = deg_to_rad(float(d["face_bonus_max_angle_deg"]))
	var fm: Dictionary = d["face_damage_mult"]
	for face: String in ["front", "side", "rear", "roof"]:
		r.face_damage_mult[face] = float(fm[face])
	r.pen_spread_frac = float(d.get("pen_spread_frac", 0.0))
	r.damage_spread_frac = float(d.get("damage_spread_frac", 0.0))
	return r


## The `r` of the last curve point (0.7): below it a hit is a chip (AP / HEAT) or the HE floor. The HUD blends the partial
## colour from here to 1.
func curve_r_min() -> float:
	return float(damage_curve[damage_curve.size() - 1][0])


## The damage multiplier of the curve at penetration ratio [param r] (ADR 0032): 1 at `r >= 1`, piecewise linear between
## the [member damage_curve] points, and below the last point `-1.0` (no curve value: a chip for AP / HEAT, the HE floor).
func curve_mult(r: float) -> float:
	if r >= float(damage_curve[0][0]):
		return float(damage_curve[0][1])
	for i in range(1, damage_curve.size()):
		var lo: Array = damage_curve[i]
		if r >= float(lo[0]):
			var hi: Array = damage_curve[i - 1]
			return float(lo[1]) + (float(hi[1]) - float(lo[1])) * (r - float(lo[0])) / (float(hi[0]) - float(lo[0]))
	return -1.0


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

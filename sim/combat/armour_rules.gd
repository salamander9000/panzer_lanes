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
## Ricochet chance (ADR 0050, progression overhaul section 4): class -> chance (a fraction) that an AP / HEAT shell hitting the front of a tank
## of that class bounces. Keys are roles plus `td_casemate` ([method class_chance]). Empty (data without `ricochet_chance_by_class`) = the feature is off:
## the chance is always 0 and no rng draw is made.
var ricochet_chance_by_class: Dictionary = {}
## The chance never drops below this share of the tank's own chance, whatever the overmatch and the attacker's optics.
var ricochet_chance_floor_frac: float = 0.5
## The chance never rises above this (fraction).
var ricochet_chance_max: float = 0.45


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
	var table: Variant = d.get("ricochet_chance_by_class")
	if table is Dictionary:
		for key: String in (table as Dictionary):
			r.ricochet_chance_by_class[key] = float(table[key])
	r.ricochet_chance_floor_frac = float(d.get("ricochet_chance_floor_frac", 0.5))
	r.ricochet_chance_max = float(d.get("ricochet_chance_max", 0.45))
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
	if counts_as_front(face, h_rad) and face != "front":
		return float(face_damage_mult["front"])
	return float(face_damage_mult[face])


## True when a hit on [param face] at the horizontal impact angle [param h_rad] counts as a **front** hit: the `front` face, or a `side` / `rear`
## hit at or above [member face_bonus_max_angle_rad] (a glancing hit). The roof never does. The one definition shared by the face damage multiplier
## ([method face_mult]) and the ricochet chance ([method Armour.hit_ricochet_chance]).
func counts_as_front(face: String, h_rad: float) -> bool:
	if face == "front":
		return true
	return (face == "side" or face == "rear") and h_rad >= face_bonus_max_angle_rad


## The class chance (fraction) of a tank with [param role] that is a casemate or not ([member ricochet_chance_by_class]): key `<role>_casemate` when
## [param casemate] and the table has that key (the casemate TD, `td_casemate`), else the role; 0 when the table has no such key (also when it is empty).
func class_chance(role: String, casemate: bool) -> float:
	var casemate_key := role + "_casemate"
	if casemate and ricochet_chance_by_class.has(casemate_key):
		return float(ricochet_chance_by_class[casemate_key])
	return float(ricochet_chance_by_class.get(role, 0.0))

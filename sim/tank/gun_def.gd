class_name GunDef
extends RefCounted
## Typed `data/guns/<id>.json` (degrees -> radians). A gun fires its `default_ammo`: `ap`, `heat` (the short 75) or `he`
## (the 105 mm howitzers, ADR 0020 amendment: flat penetration, splash damage on a non-pen, see [method Armour.resolve]);
## `apcr` data is loaded but has no behaviour yet.

## One ammo kind: penetration table (game distance in m -> mm, ascending) or a flat penetration (HEAT, HE), and the
## damage multiplier.
class AmmoDef extends RefCounted:
	var dist: PackedFloat64Array = PackedFloat64Array()
	var pen: PackedFloat64Array = PackedFloat64Array()
	## > 0: the penetration at every distance (`heat`, `he`: `pen_mm_flat`).
	var flat_pen: float = 0.0
	var damage_mult: float = 1.0

var id: String = ""
## Seconds to reload; for a magazine gun ([member mag_rounds] > 0) the **magazine reload** (refilling the whole clip after
## its last round).
var reload_s: float = 1.0
## Magazine gun (ADR 0033, data `magazine`): rounds per clip (0 = a one-shot gun) and seconds between two rounds of a burst.
## `damage` and the penetration table are per round.
var mag_rounds: int = 0
var mag_interval_s: float = 0.0
var shell_speed_mps: float = 1.0
var max_range_m: float = 1.0
var damage: float = 1.0
var base_disp_rad: float = 0.0
var moving_add_rad: float = 0.0
var turret_turn_add_rad: float = 0.0
var recovery_s: float = 0.0
## Ammo kind the gun fires (data `default_ammo`, else `ap`).
var default_ammo: String = "ap"
## Arcing gun (howitzer-like, ADR 0020); informational: the arc itself comes from the ballistics for every gun.
var arcing: bool = false
## Factor on `rules/sim.json ballistics.gravity_mps2` for this gun's shells (estimated per gun, B042).
var gravity_mult: float = 1.0
## Gun elevation limits (rad).
var min_elevation_rad: float = 0.0
var max_elevation_rad: float = 0.0
## Barrel length (m) overriding the tank's `shape.muzzle.barrel_length_m` while this gun is fitted; -1 = none.
var barrel_length_m: float = -1.0
## Scale on every penetration this gun reports (1 = data). A tuning knob for balance batches (`--pen-mult-b`),
## set through [method MatchSetup.set_seat_pen_mult].
var pen_mult: float = 1.0
## Ammo kind ("ap", ...) -> AmmoDef.
var ammo: Dictionary = {}


## [param rules] (required) supplies the default elevation limits of a gun that sets none.
static func from_dict(gun_id: String, d: Dictionary, rules: SimRules) -> GunDef:
	var g := GunDef.new()
	g.id = gun_id
	g.reload_s = float(d["reload_s"])
	if d.get("magazine") is Dictionary:
		g.mag_rounds = int(d["magazine"]["rounds"])
		g.mag_interval_s = float(d["magazine"]["interval_s"])
	g.shell_speed_mps = float(d["shell_speed_mps"])
	g.max_range_m = float(d["max_range_m"]) * rules.range_scale   # ADR 0043: the match's range preset (1.0 = the data)
	g.damage = float(d["damage"])
	var disp: Dictionary = d["dispersion"]
	g.base_disp_rad = deg_to_rad(float(disp["base_deg"]))
	g.moving_add_rad = deg_to_rad(float(disp["moving_add_deg"]))
	g.turret_turn_add_rad = deg_to_rad(float(disp["turret_turn_add_deg"]))
	g.recovery_s = float(disp["recovery_s"])
	g.default_ammo = str(d.get("default_ammo", "ap"))
	g.arcing = bool(d.get("arcing", false))
	g.gravity_mult = float(d.get("gravity_mult", 1.0))
	if g.arcing:
		g.gravity_mult *= rules.arc_gravity_mult   # ADR 0043: a lob at a shorter reach is steeper (1.0 = the data)
	g.barrel_length_m = float(d.get("barrel_length_m", -1.0))
	g.min_elevation_rad = deg_to_rad(float(d["min_elevation_deg"])) if d.has("min_elevation_deg") \
			else rules.default_min_elevation_rad
	g.max_elevation_rad = deg_to_rad(float(d["max_elevation_deg"])) if d.has("max_elevation_deg") \
			else rules.default_max_elevation_rad
	var kinds: Array = (d["ammo"] as Dictionary).keys()
	kinds.sort()
	for kind: String in kinds:
		var src: Dictionary = d["ammo"][kind]
		if not src.has("pen_mm") and not src.has("pen_mm_flat"):
			continue
		var a := AmmoDef.new()
		a.damage_mult = float(src["damage_mult"])
		if src.has("pen_mm_flat"):
			a.flat_pen = float(src["pen_mm_flat"])
			g.ammo[kind] = a
			continue
		var pairs: Array = []
		for key: String in src["pen_mm"]:
			pairs.append([float(key), float(src["pen_mm"][key])])
		pairs.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
		for p: Array in pairs:
			a.dist.append(p[0])
			a.pen.append(p[1])
		g.ammo[kind] = a
	return g


## True for a magazine gun (a burst of [member mag_rounds] rounds, then the magazine reload).
func is_magazine() -> bool:
	return mag_rounds > 0


## Ammo definition of a kind, or null.
func ammo_def(kind: String = "ap") -> AmmoDef:
	return ammo.get(kind) as AmmoDef


## Penetration (mm, vertical plate) after [param distance_m] of flight: linear between table entries, clamped at
## both ends; flat ammo (HEAT) ignores the distance. Times [member pen_mult]. 0 when the gun has no such ammo.
func pen_at(distance_m: float, kind: String = "ap") -> float:
	var a := ammo_def(kind)
	if a == null:
		return 0.0
	if a.flat_pen > 0.0:
		return a.flat_pen * pen_mult
	if a.dist.is_empty():
		return 0.0
	return _table_pen(a, distance_m) * pen_mult


func _table_pen(a: AmmoDef, distance_m: float) -> float:
	var n := a.dist.size()
	if distance_m <= a.dist[0]:
		return a.pen[0]
	if distance_m >= a.dist[n - 1]:
		return a.pen[n - 1]
	for i in range(1, n):
		if distance_m <= a.dist[i]:
			var f := (distance_m - a.dist[i - 1]) / (a.dist[i] - a.dist[i - 1])
			return lerpf(a.pen[i - 1], a.pen[i], f)
	return a.pen[n - 1]


## Damage of one hit before the armour curve (gun damage x ammo multiplier).
func base_damage(kind: String = "ap") -> float:
	var a := ammo_def(kind)
	return damage * (a.damage_mult if a != null else 1.0)

class_name GunDef
extends RefCounted
## Typed `data/guns/<id>.json` (degrees -> radians). Phase 1 fires AP only; other ammo kinds are loaded but have
## no behaviour yet.

## One ammo kind: penetration table (game distance in m -> mm, ascending) and damage multiplier.
class AmmoDef extends RefCounted:
	var dist: PackedFloat64Array = PackedFloat64Array()
	var pen: PackedFloat64Array = PackedFloat64Array()
	var damage_mult: float = 1.0

var id: String = ""
var reload_s: float = 1.0
var shell_speed_mps: float = 1.0
var max_range_m: float = 1.0
var damage: float = 1.0
var base_disp_rad: float = 0.0
var moving_add_rad: float = 0.0
var turret_turn_add_rad: float = 0.0
var recovery_s: float = 0.0
## Ammo kind ("ap", ...) -> AmmoDef.
var ammo: Dictionary = {}


static func from_dict(gun_id: String, d: Dictionary) -> GunDef:
	var g := GunDef.new()
	g.id = gun_id
	g.reload_s = float(d["reload_s"])
	g.shell_speed_mps = float(d["shell_speed_mps"])
	g.max_range_m = float(d["max_range_m"])
	g.damage = float(d["damage"])
	var disp: Dictionary = d["dispersion"]
	g.base_disp_rad = deg_to_rad(float(disp["base_deg"]))
	g.moving_add_rad = deg_to_rad(float(disp["moving_add_deg"]))
	g.turret_turn_add_rad = deg_to_rad(float(disp["turret_turn_add_deg"]))
	g.recovery_s = float(disp["recovery_s"])
	var kinds: Array = (d["ammo"] as Dictionary).keys()
	kinds.sort()
	for kind: String in kinds:
		var src: Dictionary = d["ammo"][kind]
		if not src.has("pen_mm"):
			continue
		var a := AmmoDef.new()
		a.damage_mult = float(src["damage_mult"])
		var pairs: Array = []
		for key: String in src["pen_mm"]:
			pairs.append([float(key), float(src["pen_mm"][key])])
		pairs.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
		for p: Array in pairs:
			a.dist.append(p[0])
			a.pen.append(p[1])
		g.ammo[kind] = a
	return g


## Ammo definition of a kind, or null.
func ammo_def(kind: String = "ap") -> AmmoDef:
	return ammo.get(kind) as AmmoDef


## Penetration (mm, vertical plate) after [param distance_m] of flight: linear between table entries, clamped at
## both ends. 0 when the gun has no such ammo.
func pen_at(distance_m: float, kind: String = "ap") -> float:
	var a := ammo_def(kind)
	if a == null or a.dist.is_empty():
		return 0.0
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

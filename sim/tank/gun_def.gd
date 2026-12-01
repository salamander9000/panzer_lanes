class_name GunDef
extends RefCounted
## Typed `data/guns/<id>.json` (degrees -> radians). A gun fires its `default_ammo`: `ap`, `heat` (the short 75) or `he`
## (the 105 mm howitzers, ADR 0020 amendment: splash damage on a non-pen, see [method Armour.resolve]);
## `apcr` data is loaded but has no behaviour yet. Penetration is flat (ADR 0045): one `pen_mm` number per ammo kind,
## the same at every distance (the old distance tables stay in the data as `pen_mm_table_ref`, unused here).

## One ammo kind: its flat penetration and the damage multiplier.
class AmmoDef extends RefCounted:
	## Penetration in mm of vertical plate, the same at every distance (data `pen_mm`).
	var pen: float = 0.0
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
		if not src.has("pen_mm"):
			continue
		var a := AmmoDef.new()
		a.damage_mult = float(src["damage_mult"])
		a.pen = float(src["pen_mm"])
		g.ammo[kind] = a
	return g


## True for a magazine gun (a burst of [member mag_rounds] rounds, then the magazine reload).
func is_magazine() -> bool:
	return mag_rounds > 0


## Ammo definition of a kind, or null.
func ammo_def(kind: String = "ap") -> AmmoDef:
	return ammo.get(kind) as AmmoDef


## Penetration (mm, vertical plate) of ammo [param kind]: flat, the same at every distance (ADR 0045), times [member pen_mult]. 0 when the gun
## has no such ammo.
func pen_of(kind: String = "ap") -> float:
	var a := ammo_def(kind)
	return 0.0 if a == null else a.pen * pen_mult


## Compatibility for callers that still pass a distance: [method pen_of], [param _distance_m] is ignored (penetration does not fall with distance).
func pen_at(_distance_m: float, kind: String = "ap") -> float:
	return pen_of(kind)


## Damage of one hit before the armour curve (gun damage x ammo multiplier).
func base_damage(kind: String = "ap") -> float:
	var a := ammo_def(kind)
	return damage * (a.damage_mult if a != null else 1.0)

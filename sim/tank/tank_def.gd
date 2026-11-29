class_name TankDef
extends RefCounted
## Typed `data/tanks/<side>/<id>.json` plus its gun (degrees -> radians), built once per match.

var id: String = ""
var side: String = ""
var max_hp: int = 1
var max_fwd_mps: float = 1.0
var max_rev_mps: float = 1.0
var accel_mps2: float = 1.0
var brake_mps2: float = 1.0
## Hull turn rates (rad/s): standing / moving.
var turn_rad_s: float = 1.0
var turn_moving_rad_s: float = 1.0
var mass_class: String = "medium"
var reverse_steer_inverted: bool = false
var hull_length_m: float = 1.0
var hull_width_m: float = 1.0
## Height of the hull box (m). A shell's hit height decides hull vs turret (ADR 0015); a casemate's superstructure
## is part of the hull box, so its height is this one.
var hull_height_m: float = 1.0
## False for casemate tanks: no turret box, hits are hull hits.
var has_turret: bool = true
var turret_length_m: float = 0.0
var turret_width_m: float = 0.0
## Height of the turret box (m) above the ring (`turret_ring_height_m`).
var turret_height_m: float = 0.0
## Height of the turret ring above the ground (m); the turret box spans ring .. ring + turret_height_m.
var turret_ring_height_m: float = 0.0
## Pivot ahead (+) of the hull centre along the hull axis (0 for casemates).
var pivot_offset_m: float = 0.0
## The turret box's centre lies this far ahead (+) / behind (-) of the pivot along the turret axis (`shape.turret.box_offset_m`,
## default 0 = box centred on the pivot; for a turret whose bulk sits behind or in front of its ring, e.g. a bustle).
var turret_box_offset_m: float = 0.0
var casemate: bool = false
var gun_arc_rad: float = 0.0
var traverse_rad_s: float = 1.0
var barrel_length_m: float = 1.0
## For Phase 3 (shell height).
var muzzle_height_m: float = 1.0
## Sight range (m, ADR 0016): tank data `vision_m`, else `rules/sim.json vision.default_m`. See [Vision].
var vision_m: float = 1.0
var gun: GunDef = null
## Radius around the hull centre that contains hull and turret box (cheap shell broad phase).
var bound_radius_m: float = 1.0
## part ("hull" / "turret") -> face ("front" / "side" / "rear") -> Vector2(mm, slope in rad).
var plates: Dictionary = {}
## part -> roof mm (Phase 3: roof hits from above).
var roof_mm: Dictionary = {}


static func from_dicts(tank_id: String, t: Dictionary, g: GunDef, rules: SimRules) -> TankDef:
	var d := TankDef.new()
	d.id = tank_id
	d.side = t["side"]
	d.max_hp = int(t["hp"])
	var m: Dictionary = t["mobility"]
	d.max_fwd_mps = float(m["max_fwd_mps"])
	d.max_rev_mps = float(m["max_rev_mps"])
	d.accel_mps2 = float(m["accel_mps2"])
	d.brake_mps2 = float(m["brake_mps2"])
	d.turn_rad_s = deg_to_rad(float(m["turn_dps"]))
	d.turn_moving_rad_s = deg_to_rad(float(m["turn_dps_moving"]))
	d.mass_class = m["mass_class"]
	d.reverse_steer_inverted = bool(m.get("reverse_steer_inverted", rules.reverse_steer_inverted_default))
	var hull: Dictionary = t["shape"]["hull"]
	d.hull_length_m = float(hull["length_m"])
	d.hull_width_m = float(hull["width_m"])
	d.hull_height_m = float(hull["height_m"])
	var tur: Dictionary = t["turret"]
	d.casemate = bool(tur.get("casemate", false))
	d.traverse_rad_s = deg_to_rad(float(tur["traverse_dps"]))
	d.gun_arc_rad = deg_to_rad(float(tur.get("gun_arc_deg", 0.0)))
	d.has_turret = not d.casemate and t["shape"].has("turret")
	d.bound_radius_m = 0.5 * Vector2(d.hull_length_m, d.hull_width_m).length()
	if d.has_turret:
		var ts: Dictionary = t["shape"]["turret"]
		d.turret_length_m = float(ts["length_m"])
		d.turret_width_m = float(ts["width_m"])
		d.turret_height_m = float(ts["height_m"])
		d.turret_ring_height_m = float(ts["ring_height_m"])
		d.pivot_offset_m = float(ts["pivot_offset_m"])
		d.turret_box_offset_m = float(ts.get("box_offset_m", 0.0))
		d.bound_radius_m = maxf(d.bound_radius_m, absf(d.pivot_offset_m) + absf(d.turret_box_offset_m)
			+ 0.5 * Vector2(d.turret_length_m, d.turret_width_m).length())
	d.barrel_length_m = float(t["shape"]["muzzle"]["barrel_length_m"])
	d.muzzle_height_m = float(t["shape"]["muzzle"]["height_m"])
	d.gun = g
	d.vision_m = float(t.get("vision_m", rules.vision_default_m))
	for part: String in ["hull", "turret"]:
		var block: Dictionary = t["armour"][part]
		d.plates[part] = {}
		for face: String in ["front", "side", "rear"]:
			d.plates[part][face] = Vector2(float(block[face]["mm"]), deg_to_rad(float(block[face]["slope_deg"])))
		d.roof_mm[part] = float(block["roof_mm"])
	return d


## Height of the top of the turret box (m); the hull height for casemates.
func turret_top_m() -> float:
	return turret_ring_height_m + turret_height_m if has_turret else hull_height_m


## Height of the turret's centre (m); the hull's top for casemates.
func turret_centre_m() -> float:
	return turret_ring_height_m + 0.5 * turret_height_m if has_turret else hull_height_m


## Plate of a part and face as `Vector2(mm, slope_rad)`.
func plate(part: String, face: String) -> Vector2:
	return plates[part][face]

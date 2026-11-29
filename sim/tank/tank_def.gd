class_name TankDef
extends RefCounted
## Typed `data/tanks/<side>/<id>.json` plus its gun (degrees -> radians), built once per match. [method compose] builds
## the def of one seat from the base tank and its loadout (gun, kit, engine; ADR 0019).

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
## Height of the hull box (m): the box spans 0 .. this; a casemate's superstructure is part of the hull box, so its
## height is this one.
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
## Height of the muzzle above the ground (m): where a shell starts.
var muzzle_height_m: float = 1.0
## Sight range (m, ADR 0016): tank data `vision_m`, else `rules/sim.json vision.default_m`. See [Vision].
var vision_m: float = 1.0
var gun: GunDef = null
## Radius around the hull centre that contains hull and turret box (cheap shell broad phase).
var bound_radius_m: float = 1.0
## face ("front" / "side" / "rear") -> Vector2(mm, slope in rad): the one armour set of the tank, for hull and turret
## alike (ADR 0023). Kit `armour_add` is already included.
var plates: Dictionary = {}
## Roof armour (mm): hits that enter through the top of a box.
var roof_mm: float = 0.0
## The loadout this def was composed with (ids; `""` = none): `gun` (the fitted gun, the stock one when none was asked
## for), `kit`, `engine`.
var loadout: Dictionary = {"gun": "", "kit": "", "engine": ""}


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
	d.barrel_length_m = g.barrel_length_m if g.barrel_length_m > 0.0 else float(t["shape"]["muzzle"]["barrel_length_m"])
	d.muzzle_height_m = float(t["shape"]["muzzle"]["height_m"])
	d.gun = g
	d.vision_m = float(t.get("vision_m", rules.vision_default_m))
	var armour: Dictionary = t["armour"]
	for face: String in ["front", "side", "rear"]:
		d.plates[face] = Vector2(float(armour[face]["mm"]), deg_to_rad(float(armour[face]["slope_deg"])))
	d.roof_mm = float(armour["roof_mm"])
	d.loadout["gun"] = g.id
	return d


## The id of the stock gun of tank data [param t] (`upgrades.guns` entry with `stock: true`), else its `gun`.
static func stock_gun_id(t: Dictionary) -> String:
	var up: Variant = t.get("upgrades")
	if up is Dictionary and (up as Dictionary).get("guns") is Array:
		for e: Dictionary in (up as Dictionary)["guns"]:
			if bool(e.get("stock", false)):
				return str(e["gun"])
	return str(t["gun"])


## Problems with [param loadout] (`{gun?, kit?, engine?}` ids) for tank [param tank_id] (empty = fine): unknown keys,
## ids that do not exist or are not in the tank's `upgrades` (a tank without `upgrades` only has its own `gun`). The
## shop rules (`requires`, price) are not checked: they are the shop's, not the setup's.
static func check_loadout(db: DataDB, tank_id: String, loadout: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if not db.has_tank(tank_id):
		out.append("unknown tank '%s'" % tank_id)
		return out
	var t := db.tank(tank_id)
	var up: Dictionary = t.get("upgrades", {})
	for key: Variant in loadout:
		if not (key is String) or not ["gun", "kit", "engine"].has(key):
			out.append("tank '%s': unknown loadout key '%s' (only gun, kit, engine)" % [tank_id, str(key)])
	for key: String in ["gun", "kit", "engine"]:
		if not loadout.has(key):
			continue
		var id: Variant = loadout[key]
		if not (id is String) or id == "":
			out.append("tank '%s': loadout %s must be an id string, got %s" % [tank_id, key, str(id)])
			continue
		var list_key := key + "s"
		var listed := false
		if up.get(list_key) is Array:
			for e: Dictionary in up[list_key]:
				if str(e.get(key)) == id:
					listed = true
		elif key == "gun" and str(t["gun"]) == id:
			listed = true
		if not listed:
			out.append("tank '%s': %s '%s' is not in its upgrades.%s" % [tank_id, key, id, list_key])
	return out


## Builds the def of tank [param tank_id] with [param loadout] (`{gun?, kit?, engine?}` ids, see [method check_loadout];
## the caller validates) from [param db]; pure, numbers only from data:
## - gun: the loadout gun, else the stock gun; its `barrel_length_m` replaces the tank's muzzle barrel length;
## - kit: `armour_add` (`front` / `side` mm; the validator refuses other faces, ADR 0023) is added to the tank's plates, `speed_mult` scales the top
##   speeds (forward and reverse), `accel_mult` the acceleration;
## - engine: `speed_mult` (top speeds), `accel_mult`, `turn_mult` (both turn rates);
## - `shape_override` (ADR 0024, optional on the gun and the kit data): `{hull?: {...}, turret?: {...}}` keys replace the
##   same keys of `shape.hull` / `shape.turret` (the gun's first, then the kit's); a turret override on a casemate is
##   ignored. [param pen_mult] scales the gun's penetration (a balance-batch knob, [member GunDef.pen_mult]).
static func compose(db: DataDB, tank_id: String, loadout: Dictionary, rules: SimRules, pen_mult: float = 1.0) -> TankDef:
	var t: Dictionary = db.tank(tank_id).duplicate(true)
	var gun_id: String = str(loadout.get("gun", stock_gun_id(t)))
	var kit_id: String = str(loadout.get("kit", ""))
	var engine_id: String = str(loadout.get("engine", ""))
	var gun_data := db.gun(gun_id)
	var g := GunDef.from_dict(gun_id, gun_data, rules)
	g.pen_mult = pen_mult
	var kit: Dictionary = db.kit(kit_id) if kit_id != "" else {}
	var shape: Dictionary = t["shape"]
	for src: Dictionary in [gun_data, kit]:
		var ov: Dictionary = src.get("shape_override", {})
		for block: String in ov:
			if shape.has(block):
				for key: String in ov[block]:
					(shape[block] as Dictionary)[key] = ov[block][key]
	var d := TankDef.from_dicts(tank_id, t, g, rules)
	d.loadout = {"gun": gun_id, "kit": kit_id, "engine": engine_id}
	if kit_id != "":
		var add: Dictionary = kit["armour_add"]
		for face: String in add:
			if face == "roof":
				d.roof_mm += float(add[face])
			else:
				var p: Vector2 = d.plates[face]
				d.plates[face] = Vector2(p.x + float(add[face]), p.y)
		var sm := float(kit.get("speed_mult", 1.0))
		d.max_fwd_mps *= sm
		d.max_rev_mps *= sm
		d.accel_mps2 *= float(kit.get("accel_mult", 1.0))
	if engine_id != "":
		var eng := db.engine(engine_id)
		d.max_fwd_mps *= float(eng["speed_mult"])
		d.max_rev_mps *= float(eng["speed_mult"])
		d.accel_mps2 *= float(eng["accel_mult"])
		d.turn_rad_s *= float(eng["turn_mult"])
		d.turn_moving_rad_s *= float(eng["turn_mult"])
	return d


## Height of the top of the turret box (m); the hull height for casemates.
func turret_top_m() -> float:
	return turret_ring_height_m + turret_height_m if has_turret else hull_height_m


## Height of the turret's centre (m); the hull's top for casemates.
func turret_centre_m() -> float:
	return turret_ring_height_m + 0.5 * turret_height_m if has_turret else hull_height_m


## Plate of a face (`front` / `side` / `rear` / `roof`) as `Vector2(mm, slope_rad)`; the roof is flat (slope 0).
func plate(face: String) -> Vector2:
	if face == "roof":
		return Vector2(roof_mm, 0.0)
	return plates[face]

class_name UnitDef
extends RefCounted
## Typed `data/units/<id>.json`: a wave vehicle (armoured car, half-track, AT half-track, truck) or a structure (bunker,
## pillbox, HQ), degrees -> radians. Built once per match; numbers only from data.

const KIND_ARMOURED_CAR: StringName = &"armoured_car"
const KIND_HALFTRACK: StringName = &"halftrack"
const KIND_AT_HALFTRACK: StringName = &"at_halftrack"
const KIND_TRUCK: StringName = &"truck"
const KIND_BUNKER: StringName = &"bunker"
const KIND_HQ: StringName = &"hq"

var id: String = ""
var name: String = ""
## `armoured_car`, `halftrack`, `at_halftrack`, `truck`, `bunker` or `hq`.
var kind: StringName = &""
## `germany` / `allies` for a wave unit, "" for a structure (it belongs to the team of its objective).
var side: String = ""
var max_hp: int = 1
## face (`front` / `side` / `rear`) -> flat plate mm (no slope).
var plates: Dictionary = {}
var roof_mm: float = 0.0
var length_m: float = 1.0
var width_m: float = 1.0
var height_m: float = 1.0
## Top speed (m/s) and hull turn rate (rad/s); 0 for a structure.
var speed_mps: float = 0.0
var turn_rad_s: float = 0.0
var sight_m: float = 0.0
## Radius around the centre that contains the footprint (cheap broad phase).
var bound_radius_m: float = 1.0
## The weapon: null = unarmed. `gun` is a [GunDef] typed from the unit's `weapon.gun` block.
var gun: GunDef = null
var muzzle_height_m: float = 0.0
## Muzzle distance ahead of the centre along the gun yaw (m).
var muzzle_offset_m: float = 0.0
## Total arc of the weapon centred on the hull heading (rad); 2 PI or more = all round.
var arc_rad: float = TAU
var traverse_rad_s: float = 0.0
## Seconds the unit must stand still before it may fire (AT half-tracks), 0 = none.
var deploy_s: float = 0.0
## Structures only: factor on the damage a **tank's** shell does to this structure (`tank_damage_mult` of the unit file, in (0, 1]; 1.0 = none). A
## unit's shell (a wave vehicle, `owner` -1) is not scaled. Applied in [method Shells._damage_unit] and mirrored in [method ShotPreview._unit_result].
var tank_damage_mult: float = 1.0
## Structures only: time scaling (the unit file's `scaling`). Every `scale_every_ticks` ticks of the match (0 = no scaling) a living structure steps up,
## at most `scale_max_steps` times; per step `max_hp` grows by `scale_hp_pct`, the damage of its shells by `scale_damage_pct` and their penetration by
## `scale_pen_pct` percent of the **base** value (additive). See [method Structures.step].
var scale_every_ticks: int = 0
var scale_max_steps: int = 0
var scale_hp_pct: float = 0.0
var scale_damage_pct: float = 0.0
var scale_pen_pct: float = 0.0


static func from_dict(unit_id: String, d: Dictionary, rules: SimRules) -> UnitDef:
	var u := UnitDef.new()
	u.id = unit_id
	u.name = str(d["name"])
	u.kind = StringName(d["kind"])
	u.side = str(d.get("side", ""))
	u.max_hp = int(d["hp"])
	var arm: Dictionary = d["armour"]
	for face: String in ["front", "side", "rear"]:
		u.plates[face] = float(arm[face])
	u.roof_mm = float(arm["roof"])
	var shape: Dictionary = d["shape"]
	u.length_m = float(shape["length_m"])
	u.width_m = float(shape["width_m"])
	u.height_m = float(shape["height_m"])
	u.bound_radius_m = 0.5 * Vector2(u.length_m, u.width_m).length()
	u.speed_mps = float(d.get("speed_mps", 0.0))
	u.turn_rad_s = deg_to_rad(float(d.get("turn_dps", 0.0)))
	u.sight_m = float(d["sight_m"]) * rules.sight_scale   # ADR 0045: units scale with the preset like tanks (1.0 at short)
	if d.has("weapon"):
		var w: Dictionary = d["weapon"]
		u.gun = GunDef.from_dict(unit_id, w["gun"], rules)
		u.muzzle_height_m = float(w["muzzle_height_m"])
		u.muzzle_offset_m = float(w["muzzle_offset_m"])
		u.arc_rad = minf(deg_to_rad(float(w["arc_deg"])), TAU)
		u.traverse_rad_s = deg_to_rad(float(w["traverse_dps"]))
		u.deploy_s = float(w.get("deploy_s", 0.0))
	u.tank_damage_mult = float(d.get("tank_damage_mult", 1.0))
	if d.has("scaling"):
		var sc: Dictionary = d["scaling"]
		u.scale_every_ticks = maxi(roundi(float(sc["step_s"]) * float(rules.tick_hz)), 1)
		u.scale_max_steps = int(sc["max_steps"])
		u.scale_hp_pct = float(sc.get("hp_pct", 0.0))
		u.scale_damage_pct = float(sc.get("damage_pct", 0.0))
		u.scale_pen_pct = float(sc.get("pen_pct", 0.0))
	return u


## True for a bunker or the HQ (a structure: fixed, hit through the map obstacle of the same id).
func is_structure() -> bool:
	return kind == KIND_BUNKER or kind == KIND_HQ


## True when the structure scales with match time (`scaling` in its file).
func has_scaling() -> bool:
	return scale_every_ticks > 0 and scale_max_steps > 0


## The plate mm of [param face] (`front` / `side` / `rear` / `roof`).
func plate_mm(face: String) -> float:
	return roof_mm if face == "roof" else float(plates[face])

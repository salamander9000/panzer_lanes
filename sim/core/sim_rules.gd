class_name SimRules
extends RefCounted
## Typed `data/rules/sim.json` plus the armour rules, built once per match.

var tick_hz: int = 0
## Seconds per tick (1 / tick_hz).
var dt: float = 0.0
var speed_keep_mult: float = 0.0
var tank_speed_keep_mult: float = 0.0
## Mass class name -> float.
var mass_push_share: Dictionary = {}
var reverse_steer_inverted_default: bool = false
var wreck_lifetime_s: float = 0.0
## Wreck lifetime in ticks (0 = until match end).
var wreck_lifetime_ticks: int = 0
var low_cover_m: float = 0.0
## Hull-target rule (ADR 0015): aimed height as a fraction of the intended target's hull height, snap radius of the
## intended target around the aim point (m), aimed height with no tank near the aim point (m), and the factor on the
## gun's dispersion cone for the vertical aim error.
var aim_hull_frac: float = 0.0
var aim_snap_m: float = 0.0
var default_aim_height_m: float = 0.0
var vertical_dispersion_mult: float = 0.0
## ADR 0018: extra factor on the vertical aim error of a shot at a hull-down target (a smaller target).
var hull_down_vertical_mult: float = 1.0
## Below this |speed| (m/s) a tank counts as standing and turns at the standing rate.
var standing_speed_mps: float = 0.0
## Sight range (m) of a tank whose data sets no `vision_m` (ADR 0016).
var vision_default_m: float = 0.0
## Ballistics (ADR 0020): gravity (m/s^2, scaled per gun by `gravity_mult`), default obstacle heights (m) of `low` /
## `high` obstacles without a `height_m`, elevation limits (rad) of a gun without its own.
var gravity_mps2: float = 0.0
var obstacle_height_low_m: float = 0.0
var obstacle_height_high_m: float = 0.0
var default_min_elevation_rad: float = 0.0
var default_max_elevation_rad: float = 0.0
## A predicted path that ends this close (m, horizontally) before the aim distance still counts as reaching it
## ([ShotPreview]; HUD aim line and bots).
var path_margin_m: float = 0.0
var armour: ArmourRules = null


static func from_dicts(sim: Dictionary, armour_rules: Dictionary) -> SimRules:
	var r := SimRules.new()
	r.tick_hz = int(sim["tick_hz"])
	r.dt = 1.0 / float(r.tick_hz)
	var col: Dictionary = sim["collision"]
	r.speed_keep_mult = float(col["speed_keep_mult"])
	r.tank_speed_keep_mult = float(col["tank_speed_keep_mult"])
	for k: String in col["mass_push_share"]:
		r.mass_push_share[k] = float(col["mass_push_share"][k])
	r.reverse_steer_inverted_default = bool(sim["reverse_steer_inverted_default"])
	r.wreck_lifetime_s = float(sim["wreck_lifetime_s"])
	r.wreck_lifetime_ticks = roundi(r.wreck_lifetime_s * float(r.tick_hz))
	var shells: Dictionary = sim["shells"]
	r.low_cover_m = float(shells["low_cover_m"])
	r.aim_hull_frac = float(shells["aim_hull_frac"])
	r.aim_snap_m = float(shells["aim_snap_m"])
	r.default_aim_height_m = float(shells["default_aim_height_m"])
	r.vertical_dispersion_mult = float(shells["vertical_dispersion_mult"])
	r.hull_down_vertical_mult = float(shells["hull_down_vertical_mult"])
	var bal: Dictionary = sim["ballistics"]
	r.gravity_mps2 = float(bal["gravity_mps2"])
	r.obstacle_height_low_m = float(bal["obstacle_height_default_m"]["low"])
	r.obstacle_height_high_m = float(bal["obstacle_height_default_m"]["high"])
	r.default_min_elevation_rad = deg_to_rad(float(bal["default_min_elevation_deg"]))
	r.default_max_elevation_rad = deg_to_rad(float(bal["default_max_elevation_deg"]))
	r.path_margin_m = float(bal["path_margin_m"])
	r.standing_speed_mps = float(sim["movement"]["standing_speed_mps"])
	r.vision_default_m = float(sim["vision"]["default_m"])
	r.armour = ArmourRules.from_dict(armour_rules)
	return r


## How much of a tank-vs-tank overlap a tank of this mass class takes (before normalising per pair).
func push_share(mass_class: String) -> float:
	return float(mass_push_share.get(mass_class, 1.0))

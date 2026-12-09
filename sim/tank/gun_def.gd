class_name GunDef
extends RefCounted
## Typed `data/guns/<id>.json` (degrees -> radians). A gun fires its loaded round, a **round id** (the key of `ammo`; the `default_ammo` unless the
## loadout names another): `ap` (most guns) or `he` (the howitzers, ADR 0020 amendment: the damage of a non-pen, see [method Armour.resolve])
## by default, and extra rounds such as `apcr`, `apds`, `ap_hv` or `heat` that the upgrade tree sells ([member ammo]). Every round has a **kind**
## (`ap` / `he` / `heat`, [method kind_of]): the armour rules key on the kind, never on the id. `apcr` (kind `ap`) is also the round the HVAP E
## ability reads. Penetration is flat (ADR 0045): one `pen_mm` number per round, the same at every distance (the old distance tables stay in the
## data as `pen_mm_table_ref`, unused here). **Splash** exists only for a **deployed** gun (ADR 0051, [member splash_radius_m] from the file's
## `deployed` block) or a wave unit's gun with top-level `splash_radius_m` (ADR 0063) firing a round of kind `he` ([method Shells._splash]); a mobile tank gun's shell never splashes (radius 0).

## The kinds a round can have (what [method Armour.resolve] keys on).
const KINDS: Array[String] = ["ap", "he", "heat"]

## One round: its id, kind, name, flat penetration and the damage multiplier.
class AmmoDef extends RefCounted:
	## The round id (the key in the gun file's `ammo`).
	var id: String = ""
	## `ap` / `he` / `heat`: data `kind`, else the id when it is a kind name, `apcr` = `ap`; any other id needs `kind` (the validator enforces it).
	## "" (an AmmoDef built by hand) = [method GunDef.kind_of] falls back to the id.
	var kind: String = ""
	## Display name (data `name`, else the kind in capitals); "" = [method GunDef.round_name] builds it.
	var name: String = ""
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
## The round id the gun fires (data `default_ammo`, else `ap`); a tank's `ammo` loadout key replaces it in [method TankDef.compose].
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
## Stat items ([StatMods], `pen`): a flat bonus (mm) and a percentage added to **every** round's pen, `(pen + pen_add_mm) * (1 + pen_pct)`, then limited to
## `pen * (1 + pen_cap_frac)` when [member pen_capped] (the cap of `items.json` `caps.pen`, checked per round against that round's own pen), then times
## [member pen_mult]. All zero / false = the data's pen exactly. Set once by [method StatMods.apply] on the gun of a freshly composed def, never on a shared one.
var pen_add_mm: float = 0.0
var pen_pct: float = 0.0
var pen_capped: bool = false
var pen_cap_frac: float = 0.0
## Better optics (item stat `ricochet_target`, [StatMods], filled by the match-items stage): points (fraction, 0.05 = 5 points) removed from the ricochet
## chance of the tank this gun hits, never below the floor ([method Armour.ricochet_chance]). 0 = none.
var ricochet_optics: float = 0.0
## Round id ("ap", "ap_tungsten", ...) -> AmmoDef (only rounds with a `pen_mm`).
var ammo: Dictionary = {}
## Artillery mode (ADR 0051, design/specs/artillery.md): the gun file has a `deployed` block, so the tank can deploy (set on the mobile gun;
## [method from_dict_deployed] builds the deployed one).
var has_deployed: bool = false
## True for the gun a **deployed** tank fires ([method from_dict_deployed]); false for every mobile gun.
var deployed: bool = false
## Closest ground point (m) the gun can be aimed at (0 = none): nearer aim points are clamped to it. Scaled by the range preset like `max_range_m`.
var min_range_m: float = 0.0
## Fires the steep solution of the ballistics (the high arc: lands from above, clears cover).
var high_arc: bool = false
## HE splash (ADR 0051): radius (m) and the share of the shell's damage dealt at the centre (falling linearly to 0 at the radius); radius 0 = no
## splash. Not scaled by the range preset (a blast does not shrink).
var splash_radius_m: float = 0.0
var splash_damage_frac: float = 0.0
## Seconds the shooter is revealed to the enemy team after each shot (0 = never).
var reveal_s: float = 0.0
## Landing scatter: metres of radius at the target per 100 m of distance (0 = none; a ground-aimed gun scatters by this instead of the cone).
var landing_disp_m_per_100m: float = 0.0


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
	var round_ids: Array = (d["ammo"] as Dictionary).keys()
	round_ids.sort()
	for round_id: String in round_ids:
		var src: Dictionary = d["ammo"][round_id]
		if not src.has("pen_mm"):
			continue
		var a := AmmoDef.new()
		a.id = round_id
		a.kind = round_kind_of_data(round_id, src)
		a.name = str(src.get("name", a.kind.to_upper()))
		a.damage_mult = float(src["damage_mult"])
		a.pen = float(src["pen_mm"])
		g.ammo[round_id] = a
	g.has_deployed = d.get("deployed") is Dictionary
	# a wave unit's gun has its blast at the top level (ADR 0063); a tank gun file never does (its splash is the `deployed` block)
	g.splash_radius_m = float(d.get("splash_radius_m", 0.0))
	g.splash_damage_frac = float(d.get("splash_damage_frac", 0.0))
	return g


## The kind of round [param round_id] with data [param src]: its `kind`, else the id when that is a kind name, `apcr` = `ap`, else `ap`
## (the validator requires `kind` for any other id).
static func round_kind_of_data(round_id: String, src: Dictionary) -> String:
	var k: Variant = src.get("kind")
	if k is String and KINDS.has(k):
		return str(k)
	if KINDS.has(round_id):
		return round_id
	return "ap"


## The gun of a **deployed** tank (artillery mode): the mobile gun of [param d] ([method from_dict]) with the file's `deployed` block laid over it:
## `max_range_m` / `min_range_m` (both times the range preset), `gravity_mult` (else the gun's; then the arc gravity of the preset applies,
## the deployed gun always lobs), `shell_speed_mps` (optional), `max_elevation_deg`, `high_arc`, `damage` x `damage_mult`, `reload_s` x
## `reload_mult`, `splash_radius_m`, `splash_damage_frac`, `dispersion_m_per_100m` (the landing scatter), `reveal_s`. The cone dispersion is
## zero (the scatter replaces it). The caller has checked that [param d] has the block.
static func from_dict_deployed(gun_id: String, d: Dictionary, rules: SimRules) -> GunDef:
	var g := GunDef.from_dict(gun_id, d, rules)
	var b: Dictionary = d["deployed"]
	g.deployed = true
	g.arcing = true
	g.max_range_m = float(b["max_range_m"]) * rules.range_scale
	g.min_range_m = float(b["min_range_m"]) * rules.range_scale
	g.gravity_mult = float(b.get("gravity_mult", d.get("gravity_mult", 1.0))) * rules.arc_gravity_mult
	g.shell_speed_mps = float(b.get("shell_speed_mps", d["shell_speed_mps"]))
	g.max_elevation_rad = deg_to_rad(float(b["max_elevation_deg"]))
	g.high_arc = bool(b["high_arc"])
	g.damage = float(d["damage"]) * float(b["damage_mult"])
	g.reload_s = float(d["reload_s"]) * float(b["reload_mult"])
	g.splash_radius_m = float(b["splash_radius_m"])
	g.splash_damage_frac = float(b["splash_damage_frac"])
	g.landing_disp_m_per_100m = float(b["dispersion_m_per_100m"])
	g.reveal_s = float(b["reveal_s"])
	g.base_disp_rad = 0.0
	g.moving_add_rad = 0.0
	g.turret_turn_add_rad = 0.0
	g.mag_rounds = 0
	g.mag_interval_s = 0.0
	g.has_deployed = true
	return g


## True for a gun that fires at the aimed **ground point** (a high arc or a minimum range, ADR 0051): no snapping to a tank near the aim point,
## the aim distance clamped to `[min_range_m, max_range_m]`, the scatter of [method landing_radius_m].
func is_ground_aimed() -> bool:
	return high_arc or min_range_m > 0.0


## Radius (m) of the landing scatter of a shot aimed [param dist_m] away: `dispersion_m_per_100m` x distance / 100.
func landing_radius_m(dist_m: float) -> float:
	return landing_disp_m_per_100m * dist_m / 100.0


## True for a magazine gun (a burst of [member mag_rounds] rounds, then the magazine reload).
func is_magazine() -> bool:
	return mag_rounds > 0


## Ammo definition of round [param round_id] ("" = the loaded round, [member default_ammo]), or null.
func ammo_def(round_id: String = "") -> AmmoDef:
	return ammo.get(default_ammo if round_id == "" else round_id) as AmmoDef


## The kind (`ap` / `he` / `heat`) of round [param round_id] ("" = the loaded round): the round's own kind; an id the gun has no
## round for is its own kind when it is a kind name (`he` without `pen_mm`), `smoke` stays `smoke`, anything else is `ap`. **What the
## armour rules ([method Armour.resolve]) are given**, never the round id.
func kind_of(round_id: String = "") -> String:
	var id := default_ammo if round_id == "" else round_id
	var a := ammo.get(id) as AmmoDef
	if a != null and a.kind != "":
		return a.kind
	if KINDS.has(id) or id == "smoke":
		return id
	return "ap"


## Display name of round [param round_id] ("" = the loaded round): its data `name`, else its kind in capitals.
func round_name(round_id: String = "") -> String:
	var id := default_ammo if round_id == "" else round_id
	var a := ammo.get(id) as AmmoDef
	return a.name if a != null and a.name != "" else kind_of(id).to_upper()


## Penetration (mm, vertical plate) of round [param round_id] ("" = the loaded round): flat, the same at every distance (ADR 0045), with the stat
## items' bonus ([member pen_add_mm], [member pen_pct], [member pen_capped]), times [member pen_mult]. 0 when the gun has no such round. **The one place
## that computes a penetration** (shells, previews, bots, HUD all call it).
func pen_of(round_id: String = "") -> float:
	var a := ammo_def(round_id)
	if a == null:
		return 0.0
	if pen_add_mm == 0.0 and pen_pct == 0.0:
		return a.pen * pen_mult
	var v := (a.pen + pen_add_mm) * (1.0 + pen_pct)
	if pen_capped:
		v = minf(v, a.pen * (1.0 + pen_cap_frac))
	return maxf(v, 0.0) * pen_mult


## Damage of one hit before the armour curve (gun damage x round multiplier); [param round_id] "" = the loaded round.
func base_damage(round_id: String = "") -> float:
	var a := ammo_def(round_id)
	return damage * (a.damage_mult if a != null else 1.0)

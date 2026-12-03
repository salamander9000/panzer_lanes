class_name TankDef
extends RefCounted
## Typed `data/tanks/<side>/<id>.json` plus its gun (degrees -> radians), built once per match. [method compose] builds
## the def of one seat from the base tank and its loadout (configuration, gun, hull step, ammunition, kit, engine; ADR 0019).

var id: String = ""
var side: String = ""
## Tier of the tank (data `tier`, 0..5; 0 when the data has none): the respawn time of match mode follows it.
var tier: int = 0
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
## Sloped hull ends of the hit volume (`shape.hull.front_inset_from_m` / `front_top_inset_m` / `rear_inset_from_m` /
## `rear_top_inset_m`; all default 0 = the plain full-height box). In the side profile (u forward from the hull centre, y
## up) the **front** end is vertical at `u = hull_length_m / 2` from the ground up to the height
## [member hull_front_inset_from_m], then leans back in a straight line so that at the hull top (`hull_height_m`) it sits
## [member hull_front_top_inset_m] metres behind the vertical front end (a glacis / nose plate). The **rear** end the
## same with the `rear` pair. The hit volume is the convex prism `|v| <= half width`, `0 <= y <= hull_height_m`, `u` between
## the two ends; the 2D footprint (collision, `face_hit`, `expected_vs_tank`) stays the full rectangle. A top inset of 0
## means a vertical end (the `from` height is then ignored). Measured per tank off the model, not derived from the plate
## slope in `armour` (that one is a game blend, ADR 0023). [method hull_profile] gives the polygon.
var hull_front_inset_from_m: float = 0.0
var hull_front_top_inset_m: float = 0.0
var hull_rear_inset_from_m: float = 0.0
var hull_rear_top_inset_m: float = 0.0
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
## Role of the active configuration (`light` / `medium` / `heavy` / `td` / `support`, or the legacy `scout` of a tank
## without configurations); the team caps will use it.
var role: String = ""
## Id of the configuration's E ability (`abilities.E`, mapped through the `legacy_ids` of `data/abilities.json`); "" = none.
var ability_e: String = ""
## Model variant names of the configuration (`model.hull` / `model.turret`); "" = the base part. View only.
var model_hull: String = ""
var model_turret: String = ""
## Model parts of the fitted kit (`model_parts` of its data; empty = none or no kit). View only; the kit's `model.hull` /
## `model.turret` replace [member model_hull] / [member model_turret] (a kit selects its hull variant, ADR 0025).
var model_parts: PackedStringArray = PackedStringArray()
## The loadout this def was composed with (ids; `""` = none): `configuration` (the used one, the stock one when none was
## asked for; `stock` for a tank without `configurations`), `gun` (the fitted gun, the configuration's stock one when
## none was asked for), `kit`, `engine`.
var loadout: Dictionary = {"configuration": "", "gun": "", "kit": "", "engine": ""}
## Id of the configuration's Q ability (`data/abilities.json` `role_q` of [member role]); `""` = none. Set by [method compose].
var ability_q: String = ""
## Crew modifiers the ability rules need *separately* from the baked gun / speed numbers (the strongest-of rules, ADR 0021):
## total multiplier on the gun's movement dispersion (Smooth Driving) and on its recovery time (Snap Lay). 1 = none. The
## composing code (crew) sets them instead of baking the two skills into [member gun]; [AbilityMods] and [Gun] apply them.
var crew_moving_disp_mult: float = 1.0
var crew_recovery_mult: float = 1.0
## Out-of-combat regeneration (fraction of max HP per second, Field Repairs); 0 = none.
var regen_frac_s: float = 0.0
## Multiplier on the damage this tank takes on a hit (stat item `damage_taken`, [StatMods]); 1 = none. Applied after the armour result and the face
## multiplier, next to Brace ([method Shells._hit_tank], and the damage predictions).
var damage_taken_mult: float = 1.0
## Own ricochet points from stat items (fraction, 0.05 = 5 points; item stat `ricochet_own`, [StatMods], filled by the match-items stage): added to the
## class chance ([method ArmourRules.class_chance]) in [method Armour.own_ricochet]. 0 = none.
var ricochet_add: float = 0.0
## Ability id -> extra seconds of its duration / window from the crew (Drill); see [method Abilities.prep_bonus_s].
var prep_add_s: Dictionary = {}


static func from_dicts(tank_id: String, t: Dictionary, g: GunDef, rules: SimRules) -> TankDef:
	var d := TankDef.new()
	d.id = tank_id
	d.side = t["side"]
	d.tier = int(t.get("tier", 0))
	d.role = str(t.get("role", ""))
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
	d.hull_front_inset_from_m = float(hull.get("front_inset_from_m", 0.0))
	d.hull_front_top_inset_m = float(hull.get("front_top_inset_m", 0.0))
	d.hull_rear_inset_from_m = float(hull.get("rear_inset_from_m", 0.0))
	d.hull_rear_top_inset_m = float(hull.get("rear_top_inset_m", 0.0))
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
	d.vision_m = float(t["vision_m"]) * rules.sight_scale if t.has("vision_m") else rules.vision_default_m
	var armour: Dictionary = t["armour"]
	for face: String in ["front", "side", "rear"]:
		d.plates[face] = Vector2(float(armour[face]["mm"]), deg_to_rad(float(armour[face]["slope_deg"])))
	d.roof_mm = float(armour["roof_mm"])
	d.loadout["gun"] = g.id
	return d


## The id of the stock gun of tank data [param t]: the stock gun of its stock configuration ([TankConfigs]; for a tank
## without `configurations` the `upgrades.guns` entry with `stock: true`, else its `gun`).
static func stock_gun_id(t: Dictionary) -> String:
	return TankConfigs.stock_gun_id(t, TankConfigs.stock_id(t))


## Problems with [param loadout] (`{configuration?, gun?, kit?, engine?, hull?, ammo?}` ids) for tank [param tank_id] (empty = fine):
## see [method TankConfigs.loadout_problems] (unknown keys, an unknown or planned configuration, a gun outside the
## configuration, a kit / engine that is not in the family's `upgrades` or is excluded by the configuration, a hull step the family
## does not have, a round the fitted gun cannot load). The
## shop rules (`requires`, price) are not checked: they are the shop's, not the setup's.
static func check_loadout(db: DataDB, tank_id: String, loadout: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if not db.has_tank(tank_id):
		out.append("unknown tank '%s'" % tank_id)
		return out
	var guns: Dictionary = {}
	if loadout.has("ammo"):   # the default round of a gun comes from its file
		for gun_id in db.gun_ids():
			guns[gun_id] = db.gun(gun_id)
	for problem in TankConfigs.loadout_problems(db.tank(tank_id), loadout, db.tank_ids(), guns):
		out.append("tank '%s': %s" % [tank_id, problem])
	return out


## Builds the def of tank [param tank_id] with [param loadout] (`{configuration?, gun?, kit?, engine?, hull?, ammo?}` ids, see
## [method check_loadout]; the caller validates) from [param db]; pure, numbers only from data. Order: family data ->
## configuration -> gun -> hull step -> kit -> engine -> crew:
## - configuration (`configuration`, else the stock one; ADR 0026): `shape` replaces keys of `shape.hull` /
##   `shape.turret` / `shape.muzzle`; `casemate` true makes the tank a casemate (no turret box) with `gun_arc_deg`;
##   `hp` replaces the tank's hp; `armour` (same form as the tank's `armour`) replaces the whole armour set (a conversion
##   has its own plates), applied before `armour_add` (`front` / `side` / `rear` / `roof` mm), which is added to the plates /
##   roof; `mobility` multiplies the top speeds (`speed_mult`, forward and reverse), `accel_mult`, both turn rates (`turn_mult`) and the turret traverse
##   (`traverse_mult`); `role`, `abilities.E` and `model` are carried as [member role], [member ability_e],
##   [member model_hull], [member model_turret] (the kit's `model` and `model_parts` follow below);
## - gun: the loadout gun, else the configuration's stock gun; its `barrel_length_m` replaces the tank's muzzle barrel
##   length, **unless the configuration sets `shape.muzzle.barrel_length_m`**, which wins (B105: one gun file serves
##   several mounts; precedence configuration > gun file > tank `shape.muzzle`);
## - **hull step** (`hull`, else step 1 of the tank's `hulls`; progression overhaul, takes the kit's place in a tree tank): a step **replaces** the family's
##   values for the keys it sets and **falls back to the family (step 1), never to the step before** (steps are absolute): `armour` (the whole block),
##   `hp`, `mobility` (multipliers on the family's mobility, as a configuration's), `shape` (partial overrides of `shape.hull` / `turret` / `muzzle`, as
##   a configuration's), `model.hull` / `model.turret` and `model_parts` (like a kit's; a kit still fitted comes after). A tank without `hulls` skips this layer;
## - **reload share**: the configuration's `reload_mult`, else the family's, else 1, multiplies the gun's `reload_s` (the magazine reload of a magazine gun);
## - **ammunition** (`ammo`, a round id of the fitted gun): becomes the gun's `default_ammo`, the loaded round (the deployed gun takes it only when it has the round);
## - kit: `armour_add` (`front` / `side` mm; the validator refuses other faces, ADR 0023) is added to the tank's plates, `speed_mult` scales the top
##   speeds (forward and reverse), `accel_mult` the acceleration;
## - engine: `speed_mult` (top speeds), `accel_mult`, `turn_mult` (both turn rates);
## - `shape_override` (ADR 0024, optional on the gun and the kit data): `{hull?: {...}, turret?: {...}}` keys (the hull's
##   sloped-end keys included, [member hull_front_top_inset_m]) replace the
##   same keys of `shape.hull` / `shape.turret` (the gun's first, then the kit's, so the kit wins); a turret override on
##   a casemate is ignored. [param pen_mult] scales the gun's penetration (a balance-batch knob, [member GunDef.pen_mult]).
## - stat items: [param items] (ids of the stat items the seat carries, sorted; [StatMods]) change armour, hp, the gun's pen / damage / reload /
##   shell speed, speeds, traverse, hull turn and [member damage_taken_mult] on the finished copy: flat, then percent, then the cap; after kit and engine,
##   before the crew skills;
## - crew: [param crew_ranks] (skill id -> rank) are applied next, see [method apply_crew].
## - [param ability_rules]: the match's rules for the Q / E ability ids (built from [param db] when null).
## - [param deployed] (artillery mode, ADR 0051): the gun is built from the gun file's `deployed` block ([method GunDef.from_dict_deployed]; a gun
##   without the block stays the mobile one) - the second composed definition a deployed tank uses; everything else is the same, so the crew
##   skills (reload) and the kit / engine apply on top as for the mobile def.
static func compose(db: DataDB, tank_id: String, loadout: Dictionary, rules: SimRules, pen_mult: float = 1.0,
		crew_ranks: Dictionary = {}, ability_rules: AbilityRules = null, deployed: bool = false, items: Array = []) -> TankDef:
	var t: Dictionary = db.tank(tank_id).duplicate(true)
	var config_id: String = str(loadout.get("configuration", TankConfigs.stock_id(t)))
	var cfg: Dictionary = TankConfigs.get_config(t, config_id)
	_apply_configuration(t, cfg)
	var gun_id: String = str(loadout.get("gun", TankConfigs.stock_gun_id(t, config_id)))
	var kit_id: String = str(loadout.get("kit", ""))
	var engine_id: String = str(loadout.get("engine", ""))
	var gun_data := db.gun(gun_id)
	var hull_id: String = str(loadout.get("hull", ""))
	var ammo_id: String = str(loadout.get("ammo", ""))
	var g := GunDef.from_dict_deployed(gun_id, gun_data, rules) if deployed and gun_data.get("deployed") is Dictionary \
			else GunDef.from_dict(gun_id, gun_data, rules)
	g.pen_mult = pen_mult
	var reload_share := float(cfg.get("reload_mult", t.get("reload_mult", 1.0)))
	if reload_share != 1.0:
		g.reload_s *= reload_share
	if ammo_id != "" and g.ammo.has(ammo_id):
		g.default_ammo = ammo_id
	var kit: Dictionary = db.kit(kit_id) if kit_id != "" else {}
	var hull := _hull_step(t, hull_id)
	if not hull.is_empty():
		_apply_hull_step(t, hull)
	var shape: Dictionary = t["shape"]
	var overrides: Array = [gun_data.get("shape_override", {}), hull.get("shape", {}), kit.get("shape_override", {})]   # gun, hull step, kit: the later one wins
	for ov: Dictionary in overrides:
		for block: String in ov:
			if shape.has(block):
				for key: String in ov[block]:
					(shape[block] as Dictionary)[key] = ov[block][key]
	var d := TankDef.from_dicts(tank_id, t, g, rules)
	for src: Dictionary in [cfg, hull]:   # B105: the mount's own barrel beats the shared gun file's (kwk40_l48: Pz IV 4.12, StuG 3.99, Jagdpanzer IV 5.0); a hull step after the configuration
		var src_muzzle: Variant = (src.get("shape", {}) as Dictionary).get("muzzle")
		if src_muzzle is Dictionary and (src_muzzle as Dictionary).has("barrel_length_m"):
			d.barrel_length_m = float(src_muzzle["barrel_length_m"])
	d.loadout = {"configuration": config_id, "gun": gun_id, "kit": kit_id, "engine": engine_id, "hull": hull_id, "ammo": ammo_id}
	d.role = str(cfg.get("role", t.get("role", "")))
	var ar := ability_rules if ability_rules != null else AbilityRules.from_db(db, rules.tick_hz, rules.range_scale, rules.sight_scale)
	d.ability_q = ar.q_for_role(d.role)
	d.ability_e = ar.e_for_config(cfg, t)
	var model: Variant = cfg.get("model")
	if model is Dictionary:
		var mh: Variant = (model as Dictionary).get("hull")
		var mt: Variant = (model as Dictionary).get("turret")
		d.model_hull = str(mh) if mh is String else ""
		d.model_turret = str(mt) if mt is String else ""
	var hull_model: Variant = hull.get("model")
	if hull_model is Dictionary:   # the hull step's variant replaces the configuration's (a kit still fitted comes after)
		if (hull_model as Dictionary).get("hull") is String:
			d.model_hull = str(hull_model["hull"])
		if (hull_model as Dictionary).get("turret") is String:
			d.model_turret = str(hull_model["turret"])
	if hull.get("model_parts") is Array:
		for part: Variant in hull["model_parts"]:
			d.model_parts.append(str(part))
	if kit_id != "":
		var kit_model: Variant = kit.get("model")
		if kit_model is Dictionary:
			if (kit_model as Dictionary).get("hull") is String:
				d.model_hull = str(kit_model["hull"])
			if (kit_model as Dictionary).get("turret") is String:
				d.model_turret = str(kit_model["turret"])
		if kit.get("model_parts") is Array:
			for part: Variant in kit["model_parts"]:
				d.model_parts.append(str(part))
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
	if not items.is_empty():
		StatMods.from_ids(db, items).apply(d)
	apply_crew(d, db, crew_ranks, rules.sight_scale)
	return d


## Applies configuration [param cfg] (see [method compose]) to the writable tank dictionary [param t]: shape overrides,
## casemate, `hp` (replaces the tank's hp), `armour` (a full replacement armour set, then `armour_add` on top), mobility
## multipliers. An empty configuration (an implicit one) changes nothing.
static func _apply_configuration(t: Dictionary, cfg: Dictionary) -> void:
	var shape: Dictionary = t["shape"]
	var shape_ov: Dictionary = cfg.get("shape", {})
	for block: String in shape_ov:
		if shape.has(block):
			for key: String in shape_ov[block]:
				(shape[block] as Dictionary)[key] = shape_ov[block][key]
	if cfg.get("casemate") is bool and bool(cfg["casemate"]):
		var tur: Dictionary = t["turret"]
		tur["casemate"] = true
		tur["gun_arc_deg"] = float(cfg.get("gun_arc_deg", tur.get("gun_arc_deg", 0.0)))
	if cfg.get("hp") is float or cfg.get("hp") is int:
		t["hp"] = int(cfg["hp"])
	if cfg.get("armour") is Dictionary:
		t["armour"] = (cfg["armour"] as Dictionary).duplicate(true)   # a conversion's own plates (armour_add follows)
	var add: Dictionary = cfg.get("armour_add", {})
	var armour: Dictionary = t["armour"]
	for face: String in add:
		if face == "roof":
			armour["roof_mm"] = float(armour["roof_mm"]) + float(add[face])
		else:
			(armour[face] as Dictionary)["mm"] = float((armour[face] as Dictionary)["mm"]) + float(add[face])
	_apply_mobility(t, cfg.get("mobility", {}))


## Multiplies the mobility of tank dictionary [param t] by [param mob] (`speed_mult` on both top speeds, `accel_mult`, `turn_mult` on both turn rates,
## `traverse_mult` on the turret traverse; absent keys = 1): a configuration's `mobility` and a hull step's.
static func _apply_mobility(t: Dictionary, mob: Dictionary) -> void:
	var m: Dictionary = t["mobility"]
	var speed := float(mob.get("speed_mult", 1.0))
	m["max_fwd_mps"] = float(m["max_fwd_mps"]) * speed
	m["max_rev_mps"] = float(m["max_rev_mps"]) * speed
	m["accel_mps2"] = float(m["accel_mps2"]) * float(mob.get("accel_mult", 1.0))
	var turn := float(mob.get("turn_mult", 1.0))
	m["turn_dps"] = float(m["turn_dps"]) * turn
	m["turn_dps_moving"] = float(m["turn_dps_moving"]) * turn
	var tur2: Dictionary = t["turret"]
	tur2["traverse_dps"] = float(tur2["traverse_dps"]) * float(mob.get("traverse_mult", 1.0))


## The hull step of [param t] named [param hull_id] (step 1 for "" or an unknown id); {} for a tank without `hulls`.
static func _hull_step(t: Dictionary, hull_id: String) -> Dictionary:
	var list := TankConfigs.hulls(t)
	if list.is_empty():
		return {}
	var i := TankConfigs.hull_index(t, hull_id)
	return list[maxi(i, 0)]


## Lays hull step [param hull] over the writable tank dictionary [param t]: its `armour` block replaces the whole armour set, `hp` replaces the hp,
## `mobility` multiplies the mobility. Keys the step does not set stay what the family (and the configuration) made them: steps are absolute. The
## `shape`, `model` and `model_parts` of the step are applied by [method compose].
static func _apply_hull_step(t: Dictionary, hull: Dictionary) -> void:
	if hull.get("armour") is Dictionary:
		t["armour"] = (hull["armour"] as Dictionary).duplicate(true)
	if hull.get("hp") is float or hull.get("hp") is int:
		t["hp"] = int(hull["hp"])
	if hull.get("mobility") is Dictionary:
		_apply_mobility(t, hull["mobility"])


## Applies the crew skills [param ranks] (skill id -> rank, validated by the caller) of `crew.json` to [param d]; each rank
## value is the *total* at that rank (not compounding). Several skills on one stat multiply (mults) or add. Stats:
## `reload_mult` (gun reload), `base_disp_mult` (gun base dispersion), `speed_mult` (forward and reverse top speed),
## `turn_mult` (both hull turn rates), `sight_add_m` (`vision_m`, times [param sight_scale] of the range preset), `regen_frac_s`, `prep_add_s` (per ability id of the skill's
## `abilities`), and `recovery_mult` / `moving_disp_mult`, which go to [member crew_recovery_mult] / [member crew_moving_disp_mult]
## (Snap Lay and Smooth Driving join the strongest-of rules of the abilities, so they are not baked into the gun).
## Skills without ranks, unknown or not implemented ones change nothing.
static func apply_crew(d: TankDef, db: DataDB, ranks: Dictionary, sight_scale: float = 1.0) -> void:
	if ranks.is_empty():
		return
	var skills: Dictionary = db.crew().get("skills", {})
	var ids: Array = ranks.keys()
	ids.sort()
	for id: String in ids:
		if not skills.has(id) or not bool((skills[id] as Dictionary).get("implemented", true)):
			continue
		var skill: Dictionary = skills[id]
		var rank := clampi(int(ranks[id]), 0, CrewRules.max_rank_of(skill))
		if rank < 1:
			continue
		var stats: Dictionary = skill["ranks"]
		for stat: String in stats:
			var v := float((stats[stat] as Array)[rank - 1])
			match stat:
				"reload_mult":
					d.gun.reload_s *= v
				"base_disp_mult":
					d.gun.base_disp_rad *= v
				"recovery_mult":
					d.crew_recovery_mult *= v
				"moving_disp_mult":
					d.crew_moving_disp_mult *= v
				"speed_mult":
					d.max_fwd_mps *= v
					d.max_rev_mps *= v
				"turn_mult":
					d.turn_rad_s *= v
					d.turn_moving_rad_s *= v
				"sight_add_m":
					d.vision_m += v * sight_scale
				"regen_frac_s":
					d.regen_frac_s += v
				"prep_add_s":
					for aid: String in skill.get("abilities", []):
						d.prep_add_s[aid] = float(d.prep_add_s.get(aid, 0.0)) + v


## Height of the top of the turret box (m); the hull height for casemates.
func turret_top_m() -> float:
	return turret_ring_height_m + turret_height_m if has_turret else hull_height_m


## The side profile of the hull hit volume ([member hull_front_inset_from_m] & co.) as a closed polygon, for the F4 hit-box
## overlay: points `Vector2(u, y)` with `u` metres **forward** of the hull centre (along the hull axis, negative =
## behind) and `y` the height above the ground, counter-clockwise (u right, y up), the first point not repeated: rear
## bottom `(-L/2, 0)`, front bottom `(L/2, 0)`, then the front end (the break `(L/2, front_from)` when the front leans from above the ground, then
## the top corner `(L/2 - front_top, H)`), the rear top corner `(-L/2 + rear_top, H)` and the rear break
## `(-L/2, rear_from)` when the rear leans from above the ground. Without insets that is the 4-corner rectangle (rear bottom, front bottom,
## front top, rear top). The hull's width is the box width (`hull_width_m`) at every point of the profile.
func hull_profile() -> PackedVector2Array:
	var hl := 0.5 * hull_length_m
	var out := PackedVector2Array([Vector2(-hl, 0.0), Vector2(hl, 0.0)])
	if Armour.end_leans(hull_front_inset_from_m, hull_front_top_inset_m, hull_height_m):
		if hull_front_inset_from_m > 0.0:
			out.append(Vector2(hl, hull_front_inset_from_m))
		out.append(Vector2(hl - hull_front_top_inset_m, hull_height_m))
	else:
		out.append(Vector2(hl, hull_height_m))
	if Armour.end_leans(hull_rear_inset_from_m, hull_rear_top_inset_m, hull_height_m):
		out.append(Vector2(-hl + hull_rear_top_inset_m, hull_height_m))
		if hull_rear_inset_from_m > 0.0:
			out.append(Vector2(-hl, hull_rear_inset_from_m))
	else:
		out.append(Vector2(-hl, hull_height_m))
	return out


## Height of the turret's centre (m); the hull's top for casemates.
func turret_centre_m() -> float:
	return turret_ring_height_m + 0.5 * turret_height_m if has_turret else hull_height_m


## Plate of a face (`front` / `side` / `rear` / `roof`) as `Vector2(mm, slope_rad)`; the roof is flat (slope 0).
func plate(face: String) -> Vector2:
	if face == "roof":
		return Vector2(roof_mm, 0.0)
	return plates[face]

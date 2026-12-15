class_name StatMods
extends RefCounted
## The per-seat stat modifier layer of the stat items (ADR 0040, `data/items.json`, design/specs/progression_overhaul.md section 5): one pure,
## generic module. Built from the ids of the stat items a seat carries ([method from_ids]), applied by [method TankDef.compose] to the freshly
## composed def **after the hull step and before the crew skills** ([method apply]); a def a seat shares with others is never
## changed (compose builds a new copy of the tank data and a new [GunDef] each time).
##
## **Order and caps**, per stat and per value: all flat bonuses of the carried items add, then the percentages (summed) multiply, then the cap
## limits the result against the tank's own value `base`: `new = (base + flat) * (1 + pct)`; a cap `c >= 0` gives `min(new, base * (1 + c))`
## (+0.30 = at most 30 % more), a cap `c < 0` gives `max(new, base * (1 + c))` (-0.20 = at most 20 % less); the result is never below 0. Caps are
## data (`items.json` `caps`); a stat without a cap is not limited.
##
## **Stats** (the unit of a flat bonus in brackets): `armour` (mm; every face plate and the roof), `hp` (max hp; the result is rounded with
## `roundi`, at least 1), `pen` (mm; every round of the gun, see [member GunDef.pen_add_mm]: the cap is checked per round), `damage` (hp; gun damage
## per hit before the round's multiplier), `speed` (m/s on the forward top speed; the reverse top speed and the acceleration scale by the same
## ratio), `traverse` (deg/s of the turret traverse), `hull_turn` (deg/s on the standing turn rate; the moving turn rate scales by the same
## ratio), `reload` (s; a negative pct = faster), `shell_speed` (m/s), `damage_taken` (a multiplier on the damage the tank takes,
## [member TankDef.damage_taken_mult]; pct only, a negative pct = less damage), `ricochet_own` (fraction of ricochet chance, 0.04 = 4 points; flat
## only: added to [member TankDef.ricochet_add], the tank's own chance against front hits) and `ricochet_target` (flat only: added to
## [member GunDef.ricochet_optics], the points removed from the chance of the tank this gun hits).
##
## **The two ricochet stats are the exception to the cap rule** ([constant ABSOLUTE]): the tank's own value is 0, so their cap is an **absolute**
## amount of points, not relative to the base: `new = clamp(base + flat, 0, cap)` (`caps.ricochet_own` 0.15 = at most 15 points). The overall
## maximum chance (`rules/armour.json` `ricochet_chance_max`) and the floor still apply where the chance is drawn ([method Armour.ricochet_chance]).
##
## **The two crush stats** (ADR 0070, `rules/scenery.json crush`) are pct only and start at 0 on a tank: `crush` (the tank's momentum against scenery is
## multiplied by `1 + crush`, [member TankDef.crush]) and `crush_keep` (the share of the speed lost to broken scenery that is given back,
## [member TankDef.crush_keep]). The value is the **sum** of the carried pct, limited by an absolute cap (`caps.crush` 1.0 = at most +100 %): [method summed].

## The stats an item may change.
const STATS: Array[String] = ["armour", "hp", "pen", "damage", "speed", "traverse", "hull_turn", "reload", "shell_speed", "damage_taken",
		"ricochet_own", "ricochet_target", "crush", "crush_keep"]
## Stats with a flat bonus only (a `pct` on them is a validator error): `damage_taken` is pct only (see the validator), these two flat only.
const FLAT_ONLY: Array[String] = ["ricochet_own", "ricochet_target"]
## Stats with a pct only (a `flat` is a validator error), summed from 0 and capped by an absolute number ([method summed]): `crush`, `crush_keep`.
const PCT_SUM: Array[String] = ["crush", "crush_keep"]
## Stats whose cap is an absolute amount (points), not a change relative to the tank's own value.
const ABSOLUTE: Array[String] = ["ricochet_own", "ricochet_target", "crush", "crush_keep"]
## Stats whose cap is a negative number (less is better): `reload`, `damage_taken`.
const NEGATIVE: Array[String] = ["reload", "damage_taken"]

## Stat -> summed flat bonus / summed percentage of the carried items (only the stats an item mentions).
var flat: Dictionary = {}
var pct: Dictionary = {}
## Stat -> cap (`items.json` `caps`).
var caps: Dictionary = {}


## The layer of the stat items [param ids] (item ids of `items.json`; others and unknown ids are ignored) from [param db]. Sums are taken in the
## order of [param ids], which the callers sort, so the float sums are the same everywhere.
static func from_ids(db: DataDB, ids: Array) -> StatMods:
	var m := StatMods.new()
	var data: Dictionary = db.items()
	if ids.is_empty() or not (data.get("items") is Dictionary):
		return m
	var all: Dictionary = data["items"]
	var cap_data: Variant = data.get("caps")
	if cap_data is Dictionary:
		for stat: String in cap_data:
			m.caps[stat] = float(cap_data[stat])
	for id: Variant in ids:
		var it: Variant = all.get(str(id))
		if not (it is Dictionary) or str((it as Dictionary).get("kind", "")) != ItemDef.KIND_STAT:
			continue
		var stats: Dictionary = (it as Dictionary)["stats"]
		for stat: String in stats:
			var e: Dictionary = stats[stat]
			if e.has("flat"):
				m.flat[stat] = float(m.flat.get(stat, 0.0)) + float(e["flat"])
			if e.has("pct"):
				m.pct[stat] = float(m.pct.get(stat, 0.0)) + float(e["pct"])
	return m


## True when no stat is changed.
func is_empty() -> bool:
	return flat.is_empty() and pct.is_empty()


## True when [param stat] is changed.
func has(stat: String) -> bool:
	return flat.has(stat) or pct.has(stat)


## [param base] with the flat bonus, the percentage and the cap of [param stat] applied (see the class comment); [param flat_scale] converts the
## unit of the data's flat bonus into the unit of [param base] (degrees -> radians for the turn rates). [param base] itself when the stat is untouched.
func modified(stat: String, base: float, flat_scale: float = 1.0) -> float:
	if not has(stat):
		return base
	var v := (base + float(flat.get(stat, 0.0)) * flat_scale) * (1.0 + float(pct.get(stat, 0.0)))
	if caps.has(stat):
		var c := float(caps[stat])
		if ABSOLUTE.has(stat):
			v = minf(v, c)
		else:
			v = minf(v, base * (1.0 + c)) if c >= 0.0 else maxf(v, base * (1.0 + c))
	return maxf(v, 0.0)


## The summed pct of a [constant PCT_SUM] stat (0 when no carried item has it), limited by its absolute cap.
func summed(stat: String) -> float:
	var v := float(pct.get(stat, 0.0))
	if caps.has(stat):
		v = minf(v, float(caps[stat]))
	return maxf(v, 0.0)


## Applies the layer to [param d] (a def [method TankDef.compose] has just built: its plates, its gun and its numbers are its own). Does nothing when
## [method is_empty].
func apply(d: TankDef) -> void:
	if is_empty():
		return
	if has("armour"):
		for face: String in d.plates:
			var p: Vector2 = d.plates[face]
			d.plates[face] = Vector2(modified("armour", p.x), p.y)
		d.roof_mm = modified("armour", d.roof_mm)
	if has("hp"):
		d.max_hp = maxi(roundi(modified("hp", float(d.max_hp))), 1)
	if has("speed"):
		var ratio := _ratio(d.max_fwd_mps, modified("speed", d.max_fwd_mps))
		d.max_fwd_mps *= ratio
		d.max_rev_mps *= ratio
		d.accel_mps2 *= ratio
	if has("traverse"):
		d.traverse_rad_s = modified("traverse", d.traverse_rad_s, PI / 180.0)
	if has("hull_turn"):
		var turn := modified("hull_turn", d.turn_rad_s, PI / 180.0)
		var ratio := _ratio(d.turn_rad_s, turn)
		d.turn_rad_s = turn
		d.turn_moving_rad_s *= ratio
	if has("damage_taken"):
		d.damage_taken_mult = modified("damage_taken", d.damage_taken_mult)
	if has("ricochet_own"):
		d.ricochet_add = modified("ricochet_own", d.ricochet_add)
	if has("crush"):
		d.crush = summed("crush")
	if has("crush_keep"):
		d.crush_keep = summed("crush_keep")
	var g := d.gun
	if g == null:
		return
	if has("reload"):
		g.reload_s = modified("reload", g.reload_s)
	if has("damage"):
		g.damage = modified("damage", g.damage)
	if has("shell_speed"):
		g.shell_speed_mps = modified("shell_speed", g.shell_speed_mps)
	if has("ricochet_target"):
		g.ricochet_optics = modified("ricochet_target", g.ricochet_optics)
	if has("pen"):
		g.pen_add_mm = float(flat.get("pen", 0.0))
		g.pen_pct = float(pct.get("pen", 0.0))
		g.pen_capped = caps.has("pen")
		g.pen_cap_frac = float(caps["pen"]) if g.pen_capped else 0.0


static func _ratio(old_value: float, new_value: float) -> float:
	return new_value / old_value if old_value > 0.0 else 1.0

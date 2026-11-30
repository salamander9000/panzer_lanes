class_name StatCards
extends RefCounted
## The ALT stats cards (pure data, no drawing): for a tank the player may see, a small summary of what it is and what your gun
## does to it. Which tanks get a card is the sight rule (an enemy only while [SightView] has it; never a hidden one); every number
## comes from the sim's own functions: the plates from [method TankDef.plate] through [method Armour.expected] (effective
## armour **square-on**: the shell flies at right angles to the face horizontally, `h = 0`, so only the plate's slope counts), the
## penetration from [method GunDef.pen_at], the result colours from the same [method Armour.expected] the armour outline uses.
## Layout and drawing: [StatCardsLayer]. Style: `hud.json` `stat_cards`.

## Verdict of one face of an enemy against your gun: `pen` (a clean penetration at this distance), `partial`, `none` (chip or
## ricochet: no penetration); `""` for the own tank and allies (no verdict).
const VERDICT_PEN: String = "pen"
const VERDICT_PARTIAL: String = "partial"
const VERDICT_NONE: String = "none"

const FACES: Array[String] = ["front", "side", "rear"]


## The card of tank [param tank_id], or `{}` when it gets none: a dead tank, or an enemy [param sight] does not see.
## Otherwise `{id, own, enemy, title, loadout_line, hp, max_hp, armour: [{face, mm, verdict}], gun_name, pen_mm, damage,
## distance_m, magazine, casemate_arc_deg}`:
## - `title` the tank's name, `loadout_line` "configuration · kit · engine" names (the configuration left out when it only repeats the
##   tank's name, kit / engine when none; `""` for a plain stock tank), `gun_name` the composed gun's name;
## - `armour` the three faces, `mm` the effective armour square-on (rounded), `verdict` the result of **your** gun (the own tank's
##   [param own_id], its default ammo or the prepared shot) at the current distance against that face, only for an enemy;
## - `armour` and `hp` are the **composed** ones (the configuration's own armour set and HP included, ADR 0023 / 0028);
## - `magazine` `{rounds, interval_s, reload_s}` for a magazine gun (`damage` is then per round; ADR 0033), `{}` for any other gun;
##   `casemate_arc_deg` the half arc each side of a casemate (no turret), -1 for a turreted tank;
## - `pen_mm` / `damage` the tank's own gun at `distance_m`: for another tank the distance to your tank; for your own card the distance to
##   [param aim_point] (clamped to the gun's range), `pen_mm` -1 and `distance_m` -1 while there is no aim point.
static func card_for(match: Match, own_id: int, tank_id: int, db: DataDB, sight: SightView,
		aim_point: Vector2 = Vector2.INF) -> Dictionary:
	var state := match.state
	var own := state.tanks[own_id]
	var t := state.tanks[tank_id]
	if not t.alive:
		return {}
	var is_own := tank_id == own_id
	var enemy := t.team != own.team
	if enemy and not (sight != null and sight.seen.has(tank_id)):
		return {}
	var distance := -1.0
	if is_own:
		if aim_point != Vector2.INF:
			distance = minf(own.pivot().distance_to(aim_point), t.def.gun.max_range_m)
	else:
		distance = own.pos.distance_to(t.pos)
	var my_ammo: String = own.mods.prep_ammo
	var armour: Array[Dictionary] = []
	for face in FACES:
		# the plate square-on (h = 0); the distance only matters for the verdict
		var e := Armour.expected(own.def.gun, maxf(distance, 0.0), t.def, face, 0.0, match.rules.armour, my_ammo)
		var verdict := ""
		if enemy:
			verdict = VERDICT_PEN if e["result"] == "pen" else (VERDICT_PARTIAL if e["result"] == "partial" else VERDICT_NONE)
		armour.append({"face": face, "mm": roundi(float(e["effective_mm"])), "verdict": verdict})
	var gun := t.def.gun
	# only your own prepared shot counts: another tank's prepared ammo is hidden information, its card uses the gun's default ammo
	var kind: String = t.mods.prep_ammo if is_own and t.mods.prep_ammo != "" else gun.default_ammo
	return {
		"id": tank_id, "own": is_own, "enemy": enemy, "title": str(db.tank(t.tank_id).get("name", t.tank_id)), "loadout_line": loadout_line(db, t),
		"hp": t.hp, "max_hp": t.max_hp, "armour": armour, "gun_name": str(db.gun(gun.id).get("name", gun.id)),
		"pen_mm": gun.pen_at(distance, kind) if distance >= 0.0 else -1.0, "damage": roundi(gun.base_damage(kind)),
		"distance_m": distance,
		"magazine": magazine_of(gun), "casemate_arc_deg": rad_to_deg(t.def.gun_arc_rad) if t.def.casemate else -1.0,
	}


## `{rounds, interval_s, reload_s}` of a magazine gun (`reload_s` = the whole clip's reload), `{}` for a one-shot gun.
static func magazine_of(gun: GunDef) -> Dictionary:
	if gun.mag_rounds <= 0:
		return {}
	return {"rounds": gun.mag_rounds, "interval_s": gun.mag_interval_s, "reload_s": gun.reload_s}


## Cards of every tank that gets one, in tank-id order: the own tank, living allies, enemies in [param sight] (a hidden enemy never).
static func cards(match: Match, own_id: int, db: DataDB, sight: SightView, aim_point: Vector2 = Vector2.INF) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t in match.state.tanks:
		var c := card_for(match, own_id, t.id, db, sight, aim_point)
		if not c.is_empty():
			out.append(c)
	return out


## "configuration · kit · engine" names of the composed loadout: the configuration only when its name differs from the tank's,
## the kit and the engine when the loadout has them; `""` when there is nothing to add.
static func loadout_line(db: DataDB, t: TankState) -> String:
	var parts: PackedStringArray = []
	var tank_data := db.tank(t.tank_id)
	var config_name := str(TankConfigs.get_config(tank_data, str(t.def.loadout["configuration"])).get("name", ""))
	if config_name != "" and config_name != str(tank_data.get("name", "")):
		parts.append(config_name)
	var kit_id := str(t.def.loadout["kit"])
	if kit_id != "":
		parts.append(str(db.kit(kit_id).get("name", kit_id)))
	var engine_id := str(t.def.loadout["engine"])
	if engine_id != "":
		parts.append(str(db.engine(engine_id).get("name", engine_id)))
	return " · ".join(parts)


## Places cards so none overlaps another: [param anchors] are the bottom-centre points the cards want (above their tanks),
## [param sizes] the card sizes; returns one [Rect2] per card (same order), each inside [param bounds] horizontally and not above it.
## The card lowest on the screen stays where it wants to be; a card that would cover an already placed one moves up above it
## (with [param gap] between), so cards stack upward instead of covering each other.
static func separate(anchors: Array[Vector2], sizes: Array[Vector2], gap: float, bounds: Rect2) -> Array[Rect2]:
	var n := anchors.size()
	var rects: Array[Rect2] = []
	rects.resize(n)
	var order: Array[int] = []
	for i in n:
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		return anchors[a].y > anchors[b].y or (anchors[a].y == anchors[b].y and a < b))
	var placed: Array[Rect2] = []
	for i in order:
		var s := sizes[i]
		var x := clampf(anchors[i].x - s.x * 0.5, bounds.position.x, maxf(bounds.end.x - s.x, bounds.position.x))
		var r := Rect2(x, maxf(anchors[i].y - s.y, bounds.position.y), s.x, s.y)
		var moved := true
		var guard := 0
		while moved and guard < 64:
			moved = false
			guard += 1
			for p in placed:
				if r.grow(gap * 0.5).intersects(p.grow(gap * 0.5)):
					r.position.y = p.position.y - gap - s.y
					moved = true
		rects[i] = r
		placed.append(r)
	return rects

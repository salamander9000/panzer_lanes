class_name TankStats
extends RefCounted
## The compact stats of one tank as the HUD shows them (ADR 0048): the Alt plate over a tank and the own stats under the HP bar in
## the tank cluster read the same numbers from here, so the two never disagree. Pure (no drawing, no nodes).
## - armour: the effective mm **square-on** (`h = 0`, only the plate's slope counts) of the composed tank, front / side / rear, from
##   [method Armour.expected]; for an enemy each face also gets the verdict of **your** gun (your prepared shot, else its default ammo);
## - pen / damage: the tank's own gun, flat pen ([method GunDef.pen_of], ADR 0045) and base damage per shot (per round for a magazine
##   gun); the own tank uses its prepared shot, every other tank its gun's default ammo (no leak of hidden information);
## - speed: the composed top forward speed in km/h.
## Fair view is the caller's job: never ask for an enemy the player does not see.

const FACES: Array[String] = ["front", "side", "rear"]
const VERDICT_PEN: String = "pen"
const VERDICT_PARTIAL: String = "partial"
const VERDICT_NONE: String = "none"


## `{armour: [{face, mm, verdict}], pen, damage, speed_kmh, magazine: {rounds} or {}}` of [param t] seen from the own tank
## [param own] (`verdict` "" for the own tank and allies).
static func of(own: TankState, t: TankState, armour_rules: ArmourRules) -> Dictionary:
	var enemy := t.team != own.team
	var armour: Array[Dictionary] = []
	for face in FACES:
		var e := Armour.expected(own.def.gun, 0.0, t.def, face, 0.0, armour_rules, own.mods.prep_ammo)
		var verdict := ""
		if enemy:
			verdict = VERDICT_PEN if e["result"] == "pen" else (VERDICT_PARTIAL if e["result"] == "partial" else VERDICT_NONE)
		armour.append({"face": face, "mm": roundi(float(e["effective_mm"])), "verdict": verdict})
	var gun := t.def.gun
	var kind: String = t.mods.prep_ammo if t.id == own.id and t.mods.prep_ammo != "" else gun.default_ammo
	return {
		"armour": armour, "pen": roundi(gun.pen_of(kind)), "damage": roundi(gun.base_damage(kind)),
		"speed_kmh": roundi(t.def.max_fwd_mps * 3.6),
		"magazine": {"rounds": gun.mag_rounds} if gun.mag_rounds > 0 else {},
	}

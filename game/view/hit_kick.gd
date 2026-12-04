class_name HitKick
extends RefCounted
## The camera kick of a hit on the OWN tank (ADR 0048 "you got hit" cue). Pure: the trauma to add to the camera shake.
## Only enemy tanks kick the camera; wave units and structures do not (ADR 0055, `shake.own_hit_source_mult`).


## Trauma (0..1) for a hit of [param result] (`pen` / `partial` / `chip` / `ricochet`) from a gun of [param caliber_mm] fired by
## [param source] (`tank`, `splash` = the blast of an enemy tank's deployed gun, or `unit` = a wave unit or structure): the larger of the caliber-scaled shake (`hit_taken_per_100mm` x the
## result's `result_mult`) and the floor `own_hit_min[result]`, so a hit by a small gun is still felt, times
## `own_hit_source_mult[source]` (0 = no kick). pen > partial > bounce (chip, ricochet). [param shake] = `effects.json` `shake`.
static func trauma(shake: Dictionary, caliber_mm: float, result: String, source: String = "tank") -> float:
	var scaled := float(shake["hit_taken_per_100mm"]) * caliber_mm / 100.0 * float((shake["result_mult"] as Dictionary)[result])
	var kick := maxf(scaled, float((shake["own_hit_min"] as Dictionary)[result]))
	var mults: Dictionary = shake["own_hit_source_mult"]
	return clampf(kick * float(mults.get(source, mults["tank"])), 0.0, 1.0)   # an optional source key (`splash`) falls back to the tank kick

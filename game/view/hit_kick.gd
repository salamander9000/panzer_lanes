class_name HitKick
extends RefCounted
## The camera kick of a hit on the OWN tank (ADR 0048 "you got hit" cue). Pure: the trauma to add to the camera shake.


## Trauma (0..1) for a hit of [param result] (`pen` / `partial` / `chip` / `ricochet`) from a gun of [param caliber_mm]: the larger of the
## caliber-scaled shake (`hit_taken_per_100mm` x the result's `result_mult`) and the floor `own_hit_min[result]`, so a hit by a small gun is
## still felt. pen > partial > bounce (chip, ricochet). [param shake] = `effects.json` `shake`.
static func trauma(shake: Dictionary, caliber_mm: float, result: String) -> float:
	var scaled := float(shake["hit_taken_per_100mm"]) * caliber_mm / 100.0 * float((shake["result_mult"] as Dictionary)[result])
	return clampf(maxf(scaled, float((shake["own_hit_min"] as Dictionary)[result])), 0.0, 1.0)

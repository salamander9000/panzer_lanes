class_name AudioMath
extends RefCounted
## Pure helpers of the duel audio (cue choice, engine mix).


## Cue name for a gun of [param caliber_mm]: the entry of [param by_caliber] (keys = calibre in mm as strings) with
## the nearest key. Empty string for an empty map.
static func cue_for_caliber(by_caliber: Dictionary, caliber_mm: float) -> String:
	var best := ""
	var best_d := INF
	var keys: Array = by_caliber.keys()
	keys.sort()
	for k: String in keys:
		var d := absf(float(k) - caliber_mm)
		if d < best_d:
			best_d = d
			best = String(by_caliber[k])
	return best


## Engine loop mix at [param speed] (m/s) for a tank with [param max_fwd] m/s: `{idle_db, drive_db, pitch}`. Equal-power
## crossfade from idle to drive, complete at `drive_full_speed_frac` of the top speed; the drive pitch rises linearly
## with speed from `pitch_min` to `pitch_max`. [param engine] = `audio.json` `engine`; [param offset_db] is added to both.
static func engine_mix(speed: float, max_fwd: float, engine: Dictionary, offset_db: float = 0.0) -> Dictionary:
	var frac := clampf(absf(speed) / maxf(max_fwd, 0.001), 0.0, 1.0)
	var t := clampf(frac / float(engine["drive_full_speed_frac"]), 0.0, 1.0)
	var silent := float(engine["silent_db"])
	var idle_amp := cos(t * PI * 0.5)
	var drive_amp := sin(t * PI * 0.5)
	return {
		"idle_db": maxf(float(engine["idle_db"]) + offset_db + linear_to_db(maxf(idle_amp, 1.0e-4)), silent),
		"drive_db": maxf(float(engine["drive_db"]) + offset_db + linear_to_db(maxf(drive_amp, 1.0e-4)), silent),
		"pitch": lerpf(float(engine["pitch_min"]), float(engine["pitch_max"]), frac),
	}


## The flat cue (not positional) a `shell_hit` plays for the OWN tank, or `""` for none (ADR 0048). A shell that hit the own tank
## ([param target_id] == [param own_id], whoever fired it) gives `own_hit.taken[result]`; a shell of the own tank that hit something
## of the other team ([param owner_id] == [param own_id], [param target_team] != [param own_team]; a wave unit or structure has
## [param target_id] -1) gives `own_hit.confirm[result]`; every other hit gives nothing here. [param own_hit] = `audio.json` `own_hit`.
static func own_hit_cue(own_hit: Dictionary, own_id: int, own_team: int, owner_id: int, target_id: int, target_team: int,
		result: String) -> String:
	if target_id == own_id:
		return String((own_hit["taken"] as Dictionary).get(result, ""))
	if owner_id == own_id and target_team != own_team:
		return String((own_hit["confirm"] as Dictionary).get(result, ""))
	return ""

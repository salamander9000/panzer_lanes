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


## Engine load 0..1 of a tank (the engine sound follows this, not the speed alone): the largest of
## - the speed fraction `|speed| / max_fwd` (forward) or `|speed| / max_rev` (reverse),
## - the yaw rate fraction (`|angle between prev_heading and heading|` per tick / (`turn_rad_s` * [param tick_dt])) times `engine.turn_load`
##   (a tank turning on the spot strains the engine without moving),
## - the command `max(|throttle|, |steer|)` times `engine.command_load` (a held key revs the engine even against a wall).
## [param heading] and [param prev_heading] are the hull yaw after and before the last sim tick (the shortest way round, so +-PI wraps
## cleanly). The caller only asks for tanks whose engine is audible anyway (the fair-view rule of [DuelAudio]). [param engine] = `audio.json` `engine`.
static func engine_load(speed: float, max_fwd: float, max_rev: float, heading: float, prev_heading: float, turn_rad_s: float,
		throttle: float, steer: float, tick_dt: float, engine: Dictionary) -> float:
	var top := max_fwd if speed >= 0.0 else max_rev
	var speed_frac := absf(speed) / maxf(top, 0.001)
	var yaw_frac := absf(angle_difference(prev_heading, heading)) / maxf(turn_rad_s * tick_dt, 1.0e-6)
	var turn := clampf(yaw_frac, 0.0, 1.0) * float(engine["turn_load"])
	var command := clampf(maxf(absf(throttle), absf(steer)), 0.0, 1.0) * float(engine["command_load"])
	return clampf(maxf(speed_frac, maxf(turn, command)), 0.0, 1.0)


## One exponential smoothing step of an engine [param current] load towards [param target] over [param dt] seconds with time constant
## [param tau_s] (`engine.load_smooth_s`): frame-rate independent (`1 - exp(-dt / tau)`); `tau_s <= 0` jumps to the target.
static func smooth_load(current: float, target: float, dt: float, tau_s: float) -> float:
	if tau_s <= 0.0:
		return target
	return current + (target - current) * (1.0 - exp(-maxf(dt, 0.0) / tau_s))


## Engine loop mix at engine [param load_frac] (0..1, see [method engine_load]): `{idle_db, drive_db, pitch}`. Equal-power crossfade from
## idle to drive, complete at `drive_full_speed_frac` of the load; the drive pitch rises linearly with the load from `pitch_min` to
## `pitch_max`. [param engine] = `audio.json` `engine`; [param offset_db] is added to both.
static func engine_mix(load_frac: float, engine: Dictionary, offset_db: float = 0.0) -> Dictionary:
	var frac := clampf(load_frac, 0.0, 1.0)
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

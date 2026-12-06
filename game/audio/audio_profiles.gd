class_name AudioProfiles
extends RefCounted
## Opt-in, view-only audio profiles (sound sets): named overlays on the base bank of `data/view/audio.json`
## (`profiles.<name>`). A profile may change `cues` (files / volume_db / pitch of an existing cue, or add a new cue that has
## `files` and `volume_db`), replace `fire_by_caliber_mm` wholesale and overlay `engine` fields. Nothing else. Profiles are
## independent overlays on the base (no inheritance). An invalid overlay or any unloadable stream rejects the WHOLE profile:
## the result is then the complete original bank plus a warning, never a half-applied candidate.

## The reserved name of the base bank (no profile may use it).
const ORIGINAL: String = "original"
const _SECTIONS: Array[String] = ["cues", "fire_by_caliber_mm", "engine"]
const _CUE_FIELDS: Array[String] = ["files", "volume_db", "pitch"]


## Resolves [param requested] against [param base] (the `audio.json` dictionary) without mutating it. Returns
## `{config, name, warning}`: `config` is an independent deep copy, `name` the effective profile ("original" after a fallback),
## `warning` empty unless a fallback happened. `original` and an empty / unknown name give the original bank.
static func resolve(base: Dictionary, requested: String = ORIGINAL) -> Dictionary:
	var original := {"config": base.duplicate(true), "name": ORIGINAL, "warning": ""}
	if requested == ORIGINAL:
		return original
	var profiles: Variant = base.get("profiles", {})
	if not profiles is Dictionary or not (profiles as Dictionary).has(requested):
		original["warning"] = "unknown or missing audio profile '%s'; using original" % requested
		return original
	var overlay: Variant = (profiles as Dictionary)[requested]
	var problem := _check_overlay(base, overlay)
	if problem != "":
		original["warning"] = "audio profile '%s': %s; using original" % [requested, problem]
		return original
	var config := base.duplicate(true)
	var ov: Dictionary = overlay
	if ov.has("cues"):
		for cue: String in ov["cues"]:
			if config["cues"].has(cue):
				for field: String in ov["cues"][cue]:
					config["cues"][cue][field] = _copy(ov["cues"][cue][field])
			else:
				config["cues"][cue] = _copy(ov["cues"][cue])
	if ov.has("fire_by_caliber_mm"):
		config["fire_by_caliber_mm"] = _copy(ov["fire_by_caliber_mm"])
	if ov.has("engine"):
		for key: String in ov["engine"]:
			config["engine"][key] = _copy(ov["engine"][key])
	problem = _check_merged(config)
	if problem == "":
		problem = _check_streams(config)
	if problem != "":
		original["warning"] = "audio profile '%s': %s; using original" % [requested, problem]
		return original
	return {"config": config, "name": requested, "warning": ""}


## The profile names of [param base] in file order (without "original").
static func names(base: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var profiles: Variant = base.get("profiles", {})
	if profiles is Dictionary:
		for n: Variant in profiles:
			out.append(str(n))
	return out


## The choices of the Esc menu's sound-set list: "original" first, then every profile of [param base] as `{id, label}`.
static func choices(base: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = [{"id": ORIGINAL, "label": label(ORIGINAL)}]
	for n in names(base):
		out.append({"id": n, "label": label(n)})
	return out


## Display label of a profile name: words split at `_`, words of up to two letters in capitals ("ai" -> "AI"), others capitalised
## ("original" -> "Original", "ai_alt" -> "AI Alt").
static func label(profile: String) -> String:
	var words := PackedStringArray()
	for w in profile.split("_", false):
		words.append(w.to_upper() if w.length() <= 2 else w.capitalize())
	return " ".join(words)


## Validates every profile of [param base] for the data check tool (runtime selection falls back instead of stopping the game).
## Also checks the profile names and that every stream resolves, the base engine load keys and the global `mix` section ([method AudioMix.validate]).
static func validate(base: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	errors.append_array(_validate_engine_load(base.get("engine", {})))
	if base.has("mix"):
		errors.append_array(AudioMix.validate(base["mix"], (base.get("cues", {}) as Dictionary).keys()))
	var profiles: Variant = base.get("profiles", {})
	if not profiles is Dictionary:
		errors.append("view/audio.json profiles: expected an object")
		return errors
	for name: Variant in profiles:
		if not name is String or name == "" or name == ORIGINAL:
			errors.append("view/audio.json profiles: name must be non-empty and not reserved 'original'")
			continue
		var result := resolve(base, name)
		if result["warning"] != "":
			errors.append("view/audio.json profiles: " + String(result["warning"]))
	return errors


## The engine load keys of the base bank (`turn_load` and `command_load` in 0..1, `load_smooth_s` >= 0), required by [method AudioMath.engine_load].
static func _validate_engine_load(engine: Variant) -> PackedStringArray:
	var errors := PackedStringArray()
	if not engine is Dictionary:
		errors.append("view/audio.json engine: expected an object")
		return errors
	for key: String in ["turn_load", "command_load", "load_smooth_s"]:
		if not (engine as Dictionary).has(key) or not _finite_number(engine[key]):
			errors.append("view/audio.json engine.%s: missing or not a finite number" % key)
	if errors.is_empty() and not _engine_load_ok(engine):
		errors.append("view/audio.json engine: turn_load and command_load must be in 0..1 and load_smooth_s >= 0")
	return errors


static func _engine_load_ok(engine: Dictionary) -> bool:
	return float(engine["turn_load"]) >= 0.0 and float(engine["turn_load"]) <= 1.0 \
		and float(engine["command_load"]) >= 0.0 and float(engine["command_load"]) <= 1.0 and float(engine["load_smooth_s"]) >= 0.0


static func _copy(value: Variant) -> Variant:
	return value.duplicate(true) if value is Array or value is Dictionary else value


static func _check_overlay(base: Dictionary, value: Variant) -> String:
	if not value is Dictionary or (value as Dictionary).is_empty():
		return "expected a non-empty overlay of cues, fire_by_caliber_mm and / or engine"
	var ov: Dictionary = value
	for section: Variant in ov:
		if not section is String or section not in _SECTIONS:
			return "only cues, fire_by_caliber_mm and engine can be overlaid"
		if not ov[section] is Dictionary or (ov[section] as Dictionary).is_empty():
			return "%s must be a non-empty object" % section
	if ov.has("cues"):
		var problem := _check_cues(base, ov["cues"])
		if problem != "":
			return problem
	if ov.has("fire_by_caliber_mm"):
		var by_caliber: Dictionary = ov["fire_by_caliber_mm"]
		for mm: Variant in by_caliber:
			if not mm is String or not (mm as String).is_valid_float():
				return "fire_by_caliber_mm key '%s' must be a caliber in mm" % str(mm)
			if not by_caliber[mm] is String:
				return "fire_by_caliber_mm.%s must name a cue" % mm
	if ov.has("engine"):
		var problem := _check_engine(base, ov["engine"])
		if problem != "":
			return problem
	return ""


static func _check_cues(base: Dictionary, cues: Dictionary) -> String:
	for cue: Variant in cues:
		var entry: Variant = cues[cue]
		var is_new: bool = not (base["cues"] as Dictionary).has(cue)
		if not cue is String or (cue as String) == "":
			return "cue names must be non-empty strings"
		if not entry is Dictionary or (entry as Dictionary).is_empty():
			return "cue '%s' needs files, volume_db and / or pitch" % cue
		var e: Dictionary = entry
		for field: Variant in e:
			if not field is String or field not in _CUE_FIELDS:
				return "cue '%s' only supports files, volume_db and pitch" % cue
		if e.has("files"):
			if not e["files"] is Array or (e["files"] as Array).is_empty():
				return "cue '%s' files must be a non-empty array" % cue
			for path: Variant in e["files"]:
				if not _audio_path(path):
					return "cue '%s' needs res://assets/audio/ audio paths" % cue
		if e.has("volume_db") and not _finite_number(e["volume_db"]):
			return "cue '%s' volume_db must be a finite number" % cue
		if e.has("pitch") and (not _finite_number(e["pitch"]) or float(e["pitch"]) <= 0.0):
			return "cue '%s' pitch must be a finite number > 0" % cue
		if is_new and (not e.has("files") or not e.has("volume_db")):
			return "new cue '%s' needs files and volume_db" % cue
	return ""


static func _check_engine(base: Dictionary, engine: Dictionary) -> String:
	for key: Variant in engine:
		if not (base["engine"] as Dictionary).has(key):
			return "unknown engine key '%s'" % str(key)
		if key in ["idle_file", "drive_file"]:
			if not _audio_path(engine[key]):
				return "engine '%s' needs a res://assets/audio/ audio path" % key
		elif not _finite_number(engine[key]):
			return "engine '%s' needs a finite number" % str(key)
	var merged: Dictionary = (base["engine"] as Dictionary).duplicate(true)
	merged.merge(engine, true)
	var frac := float(merged["drive_full_speed_frac"])
	if frac <= 0.0 or frac > 1.0 or float(merged["pitch_min"]) <= 0.0 or float(merged["idle_pitch"]) <= 0.0 \
			or float(merged["pitch_max"]) < float(merged["pitch_min"]):
		return "invalid engine crossfade fraction or pitch range"
	if merged.has("turn_load") and merged.has("command_load") and merged.has("load_smooth_s") and not _engine_load_ok(merged):
		return "invalid engine load (turn_load / command_load in 0..1, load_smooth_s >= 0)"
	return ""


## The merged bank must still resolve every cue it names: the calibre map and the own-hit cues.
static func _check_merged(config: Dictionary) -> String:
	var cues: Dictionary = config["cues"]
	var by_caliber: Dictionary = config["fire_by_caliber_mm"]
	if by_caliber.is_empty():
		return "fire_by_caliber_mm is empty"
	for mm: String in by_caliber:
		if not cues.has(by_caliber[mm]):
			return "fire_by_caliber_mm.%s names unknown cue '%s'" % [mm, str(by_caliber[mm])]
	var own_hit: Variant = config.get("own_hit", {})
	if own_hit is Dictionary:
		for group: Variant in own_hit:
			for result: Variant in own_hit[group]:
				if not cues.has(own_hit[group][result]):
					return "own_hit.%s.%s names unknown cue '%s'" % [str(group), str(result), str(own_hit[group][result])]
	return ""


static func _finite_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func _audio_path(value: Variant) -> bool:
	return value is String and value.begins_with("res://assets/audio/") \
		and not ".." in value and value.get_extension().to_lower() in ["wav", "ogg", "mp3"]


## Every file of the merged bank (all cues, both engine loops) must load as an [AudioStream].
static func _check_streams(config: Dictionary) -> String:
	var paths: Array = []
	for cue: String in config["cues"]:
		paths.append_array(config["cues"][cue]["files"])
	paths.append(config["engine"]["idle_file"])
	paths.append(config["engine"]["drive_file"])
	for path: String in paths:
		if not ResourceLoader.exists(path) or not ResourceLoader.load(path) is AudioStream:
			return "missing or invalid audio stream '%s' (whole profile rejected)" % path
	return ""

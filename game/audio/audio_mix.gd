class_name AudioMix
extends RefCounted
## The audio mix of the game: Godot buses **Guns**, **Engines** and **Effects**, each sending to **Master**, created at runtime from
## `audio.json` `mix` (there is no `default_bus_layout.tres`), one hard limiter on Master, and the Settings page's volume sliders. A slider
## is the volume of its bus in dB, an offset on top of every cue's own `volume_db`: it acts at once (also on sounds already playing)
## and for every sound set. Pure data helpers (label text, clamp + snap, cue -> bus) and the bus calls live here; the view only plays.
##
## `master` is applied as the limiter's `pre_gain_db` (not the Master bus volume, which is applied after the effects of the bus and
## would bypass the limiter): the loudest setting still cannot clip.

const MASTER_BUS: String = "Master"
## The id of the master entry of `mix.buses`.
const MASTER_ID: String = "master"
## `audio.json` `mix.preview_cue_by_bus` value that means "the own tank's fire cue".
const PREVIEW_FIRE: String = "fire"
## `audio.json` `mix.preview_cue_by_bus` value that means "a crew voice line" (the Voice bus; played by [CrewVoice], not by [DuelAudio]).
const PREVIEW_VOICE: String = "voice"
const _BUS_FIELDS: Array[String] = ["id", "bus", "label", "default_db"]


## Creates the buses of [param mix] (`audio.json` `mix`) that do not exist yet, each sending to Master, and makes sure Master carries
## exactly one [AudioEffectHardLimiter] with `limiter_ceiling_db`. Safe to call again (a new duel, a rebuilt audio): nothing is duplicated.
static func setup_buses(mix: Dictionary) -> void:
	for entry: Dictionary in mix["buses"]:
		var name := String(entry["bus"])
		if name == MASTER_BUS or AudioServer.get_bus_index(name) >= 0:
			continue
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, name)
		AudioServer.set_bus_send(idx, MASTER_BUS)
	var master := AudioServer.get_bus_index(MASTER_BUS)
	var limiter: AudioEffectHardLimiter = null
	for i in range(AudioServer.get_bus_effect_count(master) - 1, -1, -1):
		var fx := AudioServer.get_bus_effect(master, i)
		if fx is AudioEffectHardLimiter:
			if limiter == null:
				limiter = fx
			else:
				AudioServer.remove_bus_effect(master, i)   # a stray duplicate from an earlier setup
	if limiter == null:
		limiter = AudioEffectHardLimiter.new()
		AudioServer.add_bus_effect(master, limiter)
	limiter.ceiling_db = float(mix["limiter_ceiling_db"])


## The limiter of Master, or null before [method setup_buses].
static func limiter() -> AudioEffectHardLimiter:
	var master := AudioServer.get_bus_index(MASTER_BUS)
	for i in AudioServer.get_bus_effect_count(master):
		var fx := AudioServer.get_bus_effect(master, i)
		if fx is AudioEffectHardLimiter:
			return fx
	return null


## Sets the bus volumes from [param levels] (`{id: dB}`; an id without an entry keeps its `default_db`). Values are clamped and snapped to
## the slider range first. Needs [method setup_buses].
static func apply_levels(mix: Dictionary, levels: Dictionary) -> void:
	for entry: Dictionary in mix["buses"]:
		var id := String(entry["id"])
		var db := snap_db(mix, float(levels.get(id, entry["default_db"])))
		if id == MASTER_ID:
			var lim := limiter()
			if lim != null:
				lim.pre_gain_db = db
			continue
		var idx := AudioServer.get_bus_index(String(entry["bus"]))
		if idx >= 0:
			AudioServer.set_bus_volume_db(idx, db)


## `{id: default_db}` of every bus of [param mix].
static func default_levels(mix: Dictionary) -> Dictionary:
	var out := {}
	for entry: Dictionary in mix["buses"]:
		out[String(entry["id"])] = float(entry["default_db"])
	return out


## [param db] clamped to the slider range of [param mix] and snapped to its step (steps count from `slider_min_db`).
static func snap_db(mix: Dictionary, db: float) -> float:
	var lo := float(mix["slider_min_db"])
	var hi := float(mix["slider_max_db"])
	var step := float(mix["slider_step_db"])
	var snapped_db := lo + roundf((clampf(db, lo, hi) - lo) / step) * step
	if snapped_db > hi:   # the last step is below the max when the range is not a multiple of the step
		snapped_db -= step
	return clampf(snapped_db, lo, hi)


## The saved levels of [param mix] (`audio/<id>_db` in the settings file), clamped and snapped; a missing key gives the bus's default.
static func load_levels(mix: Dictionary, path: String = UserSettings.PATH) -> Dictionary:
	var out := {}
	for entry: Dictionary in mix["buses"]:
		var id := String(entry["id"])
		out[id] = snap_db(mix, UserSettings.read_float("audio", level_key(id), float(entry["default_db"]), path))
	return out


## The settings key of a bus level: `<id>_db`.
static func level_key(id: String) -> String:
	return id + "_db"


## "+6 dB", "-3 dB" or "0 dB": the sign is always shown (whole dB; a fraction keeps one decimal).
static func format_db(db: float) -> String:
	var v := snappedf(db, 0.1)
	var text := "%d" % roundi(v) if is_equal_approx(v, roundf(v)) else "%.1f" % v
	if v > 0.0:
		text = "+" + text
	return text + " dB"


## The text of a slider row: `"Guns  +6 dB"`.
static func row_text(label: String, db: float) -> String:
	return "%s  %s" % [label, format_db(db)]


## The bus id of the one-shot cue [param cue]: the first `cue_bus_by_prefix` entry whose prefix the name starts with (every `fire_*`
## cue, so a sound set's own `fire_50` / `fire_128` too), else `default_cue_bus`.
static func cue_bus_id(mix: Dictionary, cue: String) -> String:
	var by_prefix: Dictionary = mix["cue_bus_by_prefix"]
	var prefixes: Array = by_prefix.keys()
	prefixes.sort()
	for prefix: String in prefixes:
		if cue.begins_with(prefix):
			return String(by_prefix[prefix])
	return String(mix["default_cue_bus"])


## The Godot bus name of bus [param id] ("Master" for an unknown id).
static func bus_name(mix: Dictionary, id: String) -> String:
	for entry: Dictionary in mix["buses"]:
		if String(entry["id"]) == id:
			return String(entry["bus"])
	return MASTER_BUS


## The bus a one-shot [param cue] plays on; Master when [param mix] is empty (an audio.json without `mix`).
static func cue_bus(mix: Dictionary, cue: String) -> String:
	return MASTER_BUS if mix.is_empty() else bus_name(mix, cue_bus_id(mix, cue))


## The bus of the engine loops; Master when [param mix] is empty.
static func engine_bus(mix: Dictionary) -> String:
	return MASTER_BUS if mix.is_empty() else bus_name(mix, String(mix["engine_bus"]))


## The cue a slider preview of bus [param id] plays: `mix.preview_cue_by_bus[id]` ([constant PREVIEW_FIRE] = the own tank's fire cue,
## [constant PREVIEW_VOICE] = a crew voice line), empty for the engines (their preview is the drive loop).
static func preview_cue(mix: Dictionary, id: String) -> String:
	if id == String(mix["engine_bus"]):
		return ""
	return String((mix["preview_cue_by_bus"] as Dictionary).get(id, PREVIEW_FIRE))


## Problems of an `audio.json` `mix` section for the data check (empty when valid): every key present and typed, min < max, step > 0,
## every default inside the range, unique non-empty bus ids and Godot names, exactly one `master` entry on "Master", and every routed
## id (`cue_bus_by_prefix`, `default_cue_bus`, `engine_bus`, `preview_cue_by_bus`) an existing non-master bus.
## [param cue_names] = the cues of the bank, for `preview_cue_by_bus`.
static func validate(mix: Variant, cue_names: Array = []) -> PackedStringArray:
	var errors := PackedStringArray()
	var where := "view/audio.json mix"
	if not mix is Dictionary:
		errors.append(where + ": expected an object")
		return errors
	var m: Dictionary = mix
	for key: String in ["limiter_ceiling_db", "slider_min_db", "slider_max_db", "slider_step_db", "preview_engine_s"]:
		if not m.has(key) or not _num(m[key]):
			errors.append("%s.%s: expected a finite number" % [where, key])
	for key: String in ["buses", "cue_bus_by_prefix", "default_cue_bus", "engine_bus", "preview_cue_by_bus"]:
		if not m.has(key):
			errors.append("%s.%s: missing" % [where, key])
	if not errors.is_empty():
		return errors
	var lo := float(m["slider_min_db"])
	var hi := float(m["slider_max_db"])
	if lo >= hi:
		errors.append("%s: slider_min_db must be below slider_max_db" % where)
	if float(m["slider_step_db"]) <= 0.0:
		errors.append("%s: slider_step_db must be > 0" % where)
	if float(m["limiter_ceiling_db"]) > 0.0:
		errors.append("%s: limiter_ceiling_db must be <= 0" % where)
	if float(m["preview_engine_s"]) <= 0.0:
		errors.append("%s: preview_engine_s must be > 0" % where)
	var ids := {}
	var names := {}
	var masters := 0
	if not m["buses"] is Array or (m["buses"] as Array).is_empty():
		errors.append("%s.buses: expected a non-empty array" % where)
		return errors
	for entry: Variant in m["buses"]:
		if not entry is Dictionary:
			errors.append("%s.buses: every entry must be an object" % where)
			continue
		var e: Dictionary = entry
		var ok := true
		for field: String in _BUS_FIELDS:
			if not e.has(field):
				errors.append("%s.buses: entry without '%s'" % [where, field])
				ok = false
		if not ok:
			continue
		if not (e["id"] is String and e["bus"] is String and e["label"] is String) or e["id"] == "" or e["bus"] == "" or e["label"] == "":
			errors.append("%s.buses: id, bus and label must be non-empty strings" % where)
			continue
		if not _num(e["default_db"]) or float(e["default_db"]) < lo or float(e["default_db"]) > hi:
			errors.append("%s.buses.%s: default_db must be a number inside the slider range" % [where, e["id"]])
		if ids.has(e["id"]):
			errors.append("%s.buses: duplicate id '%s'" % [where, e["id"]])
		if names.has(e["bus"]):
			errors.append("%s.buses: duplicate bus name '%s'" % [where, e["bus"]])
		ids[e["id"]] = true
		names[e["bus"]] = true
		if e["id"] == MASTER_ID:
			masters += 1
			if e["bus"] != MASTER_BUS:
				errors.append("%s.buses: the 'master' entry must use the bus 'Master'" % where)
		elif e["bus"] == MASTER_BUS:
			errors.append("%s.buses: only the 'master' entry may use the bus 'Master'" % where)
	if masters != 1:
		errors.append("%s.buses: exactly one entry with id 'master' is required" % where)
	var routed: Array = []
	if m["cue_bus_by_prefix"] is Dictionary:
		for prefix: Variant in m["cue_bus_by_prefix"]:
			if not prefix is String or prefix == "":
				errors.append("%s.cue_bus_by_prefix: prefixes must be non-empty strings" % where)
			routed.append(m["cue_bus_by_prefix"][prefix])
	else:
		errors.append("%s.cue_bus_by_prefix: expected an object" % where)
	routed.append(m["default_cue_bus"])
	routed.append(m["engine_bus"])
	for id: Variant in routed:
		if not id is String or not ids.has(id) or id == MASTER_ID:
			errors.append("%s: routed bus id '%s' is not a bus of buses (or is master)" % [where, str(id)])
	if m["preview_cue_by_bus"] is Dictionary:
		for id: Variant in m["preview_cue_by_bus"]:
			var cue: Variant = m["preview_cue_by_bus"][id]
			if not id is String or not ids.has(id):
				errors.append("%s.preview_cue_by_bus: unknown bus id '%s'" % [where, str(id)])
			if not cue is String or (cue != PREVIEW_FIRE and cue != PREVIEW_VOICE and not cue_names.is_empty() and cue not in cue_names):
				errors.append("%s.preview_cue_by_bus.%s: must be 'fire', 'voice' or a cue of the bank" % [where, str(id)])
	else:
		errors.append("%s.preview_cue_by_bus: expected an object" % where)
	return errors


static func _num(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

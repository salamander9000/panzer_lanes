class_name CrewVoiceBanks
extends RefCounted
## Crew voice banks and voice sets (view only, `data/view/crew_voice.json`, spec design/specs/crew_voice.md): finding the banks on disk,
## which sets are offered, which language a tank gets, and loading a clip file into an [AudioStream].
##
## A **bank** is one folder = one language of one set: clips (Ogg Vorbis, WAV) and a `manifest.json`
## `{"bank_id", "language", "label", "callouts": {callout: [file, ...]}, "clips": {...}, "notes"}`; files are flat, relative to the folder.
## `res` banks live in the repo (`res_dir`); `local` banks are **local-only reference audio** that is never committed: they are read at
## runtime from absolute paths under the local dir (`PL_LOCAL_AUDIO_DIR`, else `local_dir_default`) and never through `res://` import.
## A missing dir, a missing / unreadable manifest or a bank without any existing clip simply is not there, and a set without any bank is
## not listed ("off" always is), so the game, the tests and the data check run on a machine that has none of them.

## The environment variable that overrides the dir of the local-only banks (the dir that holds `<bank_id>/`).
const ENV_LOCAL_DIR: String = "PL_LOCAL_AUDIO_DIR"
## The set that plays nothing; always listed, first.
const OFF: String = "off"
## Every callout id of the crew (the keys of `crew_voice.json` `callouts`).
const CALLOUT_IDS: Array[String] = ["spotted", "target", "fire", "loaded", "hit_dealt", "miss", "ricochet", "hit_taken", "engine_hit",
	"on_fire", "bailout", "reloading", "kill", "move_out", "halt", "reverse"]
const _WHERE: Array[String] = ["none", "res", "local"]


## The dir that holds the local-only banks: the environment variable [constant ENV_LOCAL_DIR] when set, else `local_dir_default` of
## [param cfg] (`crew_voice.json`).
static func local_dir(cfg: Dictionary) -> String:
	var env := OS.get_environment(ENV_LOCAL_DIR)
	return env if env != "" else String(cfg.get("local_dir_default", ""))


## The bank folder [param bank_id] of [param base_dir], read: `{bank_id, language, label, dir, callouts: {callout: Array[String] of
## absolute-or-res paths of the existing clips}, clip_count}`. Empty when the folder, its manifest or every clip is missing or the
## manifest is unreadable. Unknown callouts, non-flat file names and missing files are dropped (a clip that exists is the only thing that counts).
static func read_bank(base_dir: String, bank_id: String) -> Dictionary:
	if base_dir == "" or bank_id == "" or bank_id.contains("/") or bank_id.contains(".."):
		return {}
	var dir := base_dir.path_join(bank_id)
	var manifest_path := dir.path_join("manifest.json")
	if not FileAccess.file_exists(manifest_path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(manifest_path)) != OK or not json.data is Dictionary:   # (parse, not parse_string: no engine error for a bad file)
		return {}
	var manifest: Dictionary = json.data
	var raw: Variant = manifest.get("callouts", {})
	if not raw is Dictionary:
		return {}
	var callouts := {}
	var count := 0
	for callout: Variant in (raw as Dictionary):
		if not callout is String or callout not in CALLOUT_IDS or not (raw as Dictionary)[callout] is Array:
			continue
		var files: Array[String] = []
		for f: Variant in (raw as Dictionary)[callout]:
			if f is String and _flat(f) and _exists(dir.path_join(f)):
				files.append(dir.path_join(f))
		if not files.is_empty():
			callouts[callout] = files
			count += files.size()
	if count == 0:
		return {}
	return {"bank_id": bank_id, "language": String(manifest.get("language", "")), "label": String(manifest.get("label", bank_id)),
		"dir": dir, "callouts": callouts, "clip_count": count}


## The voice sets to offer, in the order of `voice_sets` (`crew_voice.json`): `[{id, label, where, volume_db, banks: [bank, ...],
## languages: Array[String]}]` with `off` always first and only the sets that have at least one readable bank. [param local_dir_override] /
## [param res_dir_override] replace [method local_dir] / `res_dir` (tests, tools).
static func discover(cfg: Dictionary, local_dir_override: String = "", res_dir_override: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var local_base := local_dir_override if local_dir_override != "" else local_dir(cfg)
	var res_base := res_dir_override if res_dir_override != "" else String(cfg.get("res_dir", ""))
	for entry: Variant in cfg.get("voice_sets", []):
		if not entry is Dictionary:
			continue
		var s: Dictionary = entry
		var id := String(s.get("id", ""))
		if id == OFF:
			out.append({"id": OFF, "label": String(s.get("label", "Off")), "where": "none", "volume_db": 0.0, "banks": [], "languages": []})
			continue
		var where := String(s.get("where", ""))
		if where != "res" and where != "local":
			continue
		var banks: Array[Dictionary] = []
		var languages: Array[String] = []
		for bank_id: Variant in s.get("banks", []):
			var bank := read_bank(res_base if where == "res" else local_base, String(bank_id))
			if bank.is_empty():
				continue
			banks.append(bank)
			if String(bank["language"]) not in languages:
				languages.append(String(bank["language"]))
		if banks.is_empty():
			continue
		out.append({"id": id, "label": String(s.get("label", id)), "where": where, "volume_db": float(s.get("volume_db", 0.0)),
			"banks": banks, "languages": languages})
	if out.is_empty() or String(out[0]["id"]) != OFF:   # the data always lists "off"; a broken file still gets it
		out.push_front({"id": OFF, "label": "Off", "where": "none", "volume_db": 0.0, "banks": [], "languages": []})
	return out


## The ids of [param sets] ([method discover]) in order.
static func set_ids(sets: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for s in sets:
		out.append(String(s["id"]))
	return out


## The set to use for [param requested]: itself when it is offered, else [param default_id] when that is, else "off".
static func resolve_set(sets: Array[Dictionary], requested: String, default_id: String) -> String:
	var ids := set_ids(sets)
	if requested in ids:
		return requested
	if default_id in ids:
		return default_id
	return OFF


## The set dictionary with [param id] (empty for an unknown id).
static func set_by_id(sets: Array[Dictionary], id: String) -> Dictionary:
	for s in sets:
		if String(s["id"]) == id:
			return s
	return {}


## The language of the set [param vset] for a tank of [param nation]: the first of `language_by_nation[nation]` the set has, else any
## language it has (the first bank's), so every set can be compared on every tank. "" for a set without banks (off).
static func choose_language(vset: Dictionary, nation: String, language_by_nation: Dictionary) -> String:
	var have: Array = vset.get("languages", [])
	if have.is_empty():
		return ""
	var prefs: Variant = language_by_nation.get(nation, [])
	if prefs is Array:
		for lang: Variant in prefs:
			if String(lang) in have:
				return String(lang)
	return String(have[0])


## The bank of [param vset] that speaks [param language] (the first one; empty when none).
static func bank_for_language(vset: Dictionary, language: String) -> Dictionary:
	for b: Variant in vset.get("banks", []):
		if String((b as Dictionary)["language"]) == language:
			return b
	return {}


## A take of [param count] clips: a random one that is not [param last] (the one played the time before), so a line never repeats back to back
## when there is another; -1 for no clips. Uses the view [param rng].
static func choose_take(count: int, last: int, rng: RandomNumberGenerator) -> int:
	if count <= 0:
		return -1
	if count == 1:
		return 0
	var i := rng.randi_range(0, count - 2)
	if last >= 0 and last < count and i >= last:
		i += 1
	return i


## Loads the clip at [param path] (an absolute path, `user://`, or `res://`) as an [AudioStream]: Ogg Vorbis and WAV (PCM, 8 / 16 bit) are
## recognised by their first bytes, not by the extension; a `res://` file that is imported goes through [ResourceLoader]. Null when the file
## is missing, empty or in another format.
static func load_stream(path: String) -> AudioStream:
	if path.begins_with("res://") and ResourceLoader.exists(path):
		var imported := ResourceLoader.load(path) as AudioStream
		if imported != null:
			return imported
	if not FileAccess.file_exists(path):
		return null
	return stream_from_bytes(FileAccess.get_file_as_bytes(path))


## An [AudioStream] from the bytes of an Ogg Vorbis or a WAV file (null for anything else).
static func stream_from_bytes(bytes: PackedByteArray) -> AudioStream:
	if bytes.size() < 12:
		return null
	if bytes.slice(0, 4).get_string_from_ascii() == "OggS":
		return AudioStreamOggVorbis.load_from_buffer(bytes)
	if bytes.slice(0, 4).get_string_from_ascii() == "RIFF" and bytes.slice(8, 12).get_string_from_ascii() == "WAVE":
		return _wav_from_bytes(bytes)
	return null


## Problems of `crew_voice.json` ([param cfg]) for the data check (empty when valid): the shape and ranges of every key, known callout ids,
## known sets / banks, the `bus` is a bus of [param mix] (`audio.json` `mix`, skipped when empty). Files on disk are NOT checked (local banks may be absent).
static func validate(cfg: Dictionary, mix: Dictionary = {}) -> PackedStringArray:
	var e := PackedStringArray()
	var w := "view/crew_voice.json"
	for key: String in ["res_dir", "local_dir_default", "bus", "default_set"]:
		if not cfg.get(key) is String or cfg[key] == "":
			e.append("%s.%s: expected a non-empty string" % [w, key])
	if cfg.get("res_dir") is String and not String(cfg["res_dir"]).begins_with("res://assets/audio/"):
		e.append("%s.res_dir: must be under res://assets/audio/" % w)
	if cfg.get("local_dir_default") is String and String(cfg["local_dir_default"]).begins_with("res://"):
		e.append("%s.local_dir_default: local-only banks must be outside the project (never res://)" % w)
	if not mix.is_empty() and cfg.get("bus") is String:
		var found := false
		for b: Variant in mix.get("buses", []):
			if b is Dictionary and b.get("id") == cfg["bus"] and cfg["bus"] != "master":
				found = true
		if not found:
			e.append("%s.bus: '%s' is not a bus id of audio.json mix.buses" % [w, str(cfg["bus"])])
	var ids := {}
	var banks_seen := {}
	if not cfg.get("voice_sets") is Array or (cfg["voice_sets"] as Array).is_empty():
		e.append("%s.voice_sets: expected a non-empty array" % w)
	else:
		for s: Variant in cfg["voice_sets"]:
			if not s is Dictionary:
				e.append("%s.voice_sets: every entry must be an object" % w)
				continue
			var sid: Variant = s.get("id")
			if not sid is String or sid == "" or ids.has(sid):
				e.append("%s.voice_sets: id must be a unique non-empty string (got %s)" % [w, str(sid)])
				continue
			ids[sid] = true
			if not s.get("label") is String or s["label"] == "":
				e.append("%s.voice_sets.%s: label must be a non-empty string" % [w, sid])
			if not s.get("where") is String or s["where"] not in _WHERE:
				e.append("%s.voice_sets.%s: where must be none, res or local" % [w, sid])
				continue
			if not s.get("banks") is Array:
				e.append("%s.voice_sets.%s: banks must be an array" % [w, sid])
				continue
			if (s["where"] == "none") != (s["banks"] as Array).is_empty():
				e.append("%s.voice_sets.%s: banks are empty exactly for where 'none'" % [w, sid])
			for b: Variant in s["banks"]:
				if not b is String or not _bank_id_ok(b, s["where"]):
					e.append("%s.voice_sets.%s: bank id %s is not valid (a res bank is ours_*, a local bank is ref_*, lower case)" % [w, sid, str(b)])
				elif banks_seen.has(b):
					e.append("%s.voice_sets.%s: bank '%s' is in another set too" % [w, sid, b])
				else:
					banks_seen[b] = true
			if s.has("volume_db") and not _num(s["volume_db"]):
				e.append("%s.voice_sets.%s.volume_db: expected a finite number" % [w, sid])
		if not ids.has(OFF):
			e.append("%s.voice_sets: needs the set 'off'" % w)
		elif String((cfg["voice_sets"] as Array)[0].get("id", "")) != OFF:
			e.append("%s.voice_sets: 'off' must come first" % w)
	if cfg.get("default_set") is String and not ids.has(cfg["default_set"]):
		e.append("%s.default_set: '%s' is not a voice set" % [w, str(cfg["default_set"])])
	var by_nation: Variant = cfg.get("language_by_nation")
	if not by_nation is Dictionary or (by_nation as Dictionary).is_empty():
		e.append("%s.language_by_nation: expected a non-empty object" % w)
	else:
		for nation: Variant in by_nation:
			var langs: Variant = by_nation[nation]
			if not nation is String or nation not in ["germany", "usa", "uk", "ussr"]:
				e.append("%s.language_by_nation: unknown nation %s" % [w, str(nation)])
			if not langs is Array or (langs as Array).is_empty():
				e.append("%s.language_by_nation.%s: expected a non-empty array of language codes" % [w, str(nation)])
				continue
			for l: Variant in langs:
				if not l is String or (l as String).length() != 2 or (l as String) != (l as String).to_lower():
					e.append("%s.language_by_nation.%s: language codes are two lower-case letters (got %s)" % [w, str(nation), str(l)])
	_validate_cap(cfg.get("cap"), e)
	_validate_callouts(cfg, e)
	_validate_rest(cfg, e)
	return e


static func _validate_cap(cap: Variant, e: PackedStringArray) -> void:
	var w := "view/crew_voice.json cap"
	if not cap is Dictionary:
		e.append(w + ": expected an object")
		return
	var c: Dictionary = cap
	if not (c.get("max_concurrent") is int or c.get("max_concurrent") is float) or int(c["max_concurrent"]) < 1:
		e.append(w + ".max_concurrent: expected an integer >= 1")
	if not _num(c.get("min_gap_s")) or float(c["min_gap_s"]) < 0.0:
		e.append(w + ".min_gap_s: expected a number >= 0")
	if not _num(c.get("interrupt_min_priority_delta")) or float(c["interrupt_min_priority_delta"]) <= 0.0:
		e.append(w + ".interrupt_min_priority_delta: expected a number > 0")


static func _validate_callouts(cfg: Dictionary, e: PackedStringArray) -> void:
	var w := "view/crew_voice.json callouts"
	var callouts: Variant = cfg.get("callouts")
	if not callouts is Dictionary:
		e.append(w + ": expected an object")
		return
	for id in CALLOUT_IDS:
		if not (callouts as Dictionary).has(id):
			e.append("%s: missing callout '%s'" % [w, id])
	for id: Variant in callouts:
		if not id is String or id not in CALLOUT_IDS:
			e.append("%s: unknown callout %s" % [w, str(id)])
			continue
		var c: Variant = callouts[id]
		if not c is Dictionary:
			e.append("%s.%s: expected an object" % [w, id])
			continue
		if not _num(c.get("cooldown_s")) or float(c["cooldown_s"]) < 0.0:
			e.append("%s.%s.cooldown_s: expected a number >= 0" % [w, id])
		if not _num(c.get("priority")):
			e.append("%s.%s.priority: expected a number" % [w, id])
		if not _num(c.get("chance")) or float(c["chance"]) < 0.0 or float(c["chance"]) > 1.0:
			e.append("%s.%s.chance: expected a number in 0..1" % [w, id])
		if c.has("plays_when_dead") and not c["plays_when_dead"] is bool:
			e.append("%s.%s.plays_when_dead: expected a bool" % [w, id])


static func _validate_rest(cfg: Dictionary, e: PackedStringArray) -> void:
	var w := "view/crew_voice.json"
	var hits: Variant = cfg.get("hit_results")
	if not hits is Dictionary:
		e.append(w + ".hit_results: expected an object")
	else:
		for group: String in ["taken", "dealt"]:
			if not (hits as Dictionary).get(group) is Dictionary:
				e.append("%s.hit_results.%s: expected an object" % [w, group])
				continue
			for result: Variant in hits[group]:
				if not result is String or result not in ["pen", "partial", "chip", "ricochet"]:
					e.append("%s.hit_results.%s: unknown result %s" % [w, group, str(result)])
				var callout: Variant = hits[group][result]
				if not callout is String or callout not in CALLOUT_IDS:
					e.append("%s.hit_results.%s.%s: unknown callout %s" % [w, group, str(result), str(callout)])
	var reasons: Variant = cfg.get("miss_reasons")
	if not reasons is Array:
		e.append(w + ".miss_reasons: expected an array of shell_expired reasons")
	else:
		for r: Variant in reasons:
			if not r is String or r not in ["obstacle", "ground", "range", "smoke", "protected", "bounds"]:
				e.append("%s.miss_reasons: unknown reason %s" % [w, str(r)])
	var thresholds: Variant = cfg.get("hp_thresholds")
	if not thresholds is Array:
		e.append(w + ".hp_thresholds: expected an array")
	else:
		for t: Variant in thresholds:
			if not t is Dictionary or not _num(t.get("below_frac")) or float(t["below_frac"]) <= 0.0 or float(t["below_frac"]) >= 1.0 \
					or not t.get("callout") is String or t["callout"] not in CALLOUT_IDS:
				e.append("%s.hp_thresholds: every entry needs below_frac in 0..1 (exclusive) and a callout" % w)
	var drive: Variant = cfg.get("drive")
	if not drive is Dictionary:
		e.append(w + ".drive: expected an object")
	else:
		var numbers_ok := true
		for key: String in ["reverse_throttle", "forward_throttle", "halt_throttle", "halt_min_speed_mps"]:
			if not _num((drive as Dictionary).get(key)):
				e.append("%s.drive.%s: expected a number" % [w, key])
				numbers_ok = false
		if numbers_ok and (float(drive["reverse_throttle"]) >= 0.0 or float(drive["forward_throttle"]) <= 0.0 or float(drive["halt_throttle"]) < 0.0):
			e.append(w + ".drive: reverse_throttle < 0 < forward_throttle and halt_throttle >= 0")


static func _bank_id_ok(id: String, where: String) -> bool:
	if id == "" or id != id.to_lower() or id.contains("/") or id.contains(".."):
		return false
	return id.begins_with("ours_") if where == "res" else (id.begins_with("ref_") if where == "local" else false)


static func _flat(file: String) -> bool:
	return file != "" and not file.contains("/") and not file.contains("\\") and not file.contains("..")


static func _exists(path: String) -> bool:
	return FileAccess.file_exists(path) or (path.begins_with("res://") and ResourceLoader.exists(path))


static func _num(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


## PCM WAV (8 or 16 bit, mono or stereo) -> [AudioStreamWAV]; null for another format.
static func _wav_from_bytes(bytes: PackedByteArray) -> AudioStreamWAV:
	var pos := 12
	var channels := 0
	var rate := 0
	var bits := 0
	var fmt_tag := 0
	while pos + 8 <= bytes.size():
		var id := bytes.slice(pos, pos + 4).get_string_from_ascii()
		var size := bytes.decode_u32(pos + 4)
		var body := pos + 8
		if id == "fmt " and body + 16 <= bytes.size():
			fmt_tag = bytes.decode_u16(body)
			channels = bytes.decode_u16(body + 2)
			rate = bytes.decode_u32(body + 4)
			bits = bytes.decode_u16(body + 14)
		elif id == "data":
			if fmt_tag != 1 or channels < 1 or channels > 2 or rate <= 0 or bits not in [8, 16]:
				return null
			var data := bytes.slice(body, mini(body + size, bytes.size()))
			var wav := AudioStreamWAV.new()
			wav.mix_rate = rate
			wav.stereo = channels == 2
			if bits == 16:
				wav.format = AudioStreamWAV.FORMAT_16_BITS
			else:
				wav.format = AudioStreamWAV.FORMAT_8_BITS
				for i in data.size():   # a WAV's 8-bit samples are unsigned, the stream's signed
					data[i] = (data[i] - 128) & 0xFF
			wav.data = data
			return wav
		pos = body + size + (size & 1)
	return null

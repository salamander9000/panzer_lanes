extends SceneTree
## Headless AI-vs-AI batch tool (design/specs/ai_and_balance.md#batch-tool). Run via tools/batch.sh.
## `duel` runs bot-vs-bot duels ([DuelBatch]); `match` is not implemented yet (roadmap Phase 2, exits 2).

const USAGE := """usage:
  tools/batch.sh duel --a <tank> --b <tank> [--runs N=200] [--seed N=1] [--map ID=duel_arena] [--start NAME|random=headon]
        [--level easy|normal|hard=normal] [--level-a L] [--level-b L] [--max-s N=180] [--swap on|off=on]
        [--loadout-a configuration=ID,gun=ID,kit=ID,engine=ID] [--loadout-b ...] [--pen-mult-b F] [--pen-spread F] [--damage-spread F]
        [--abilities on|off=off] [--crew-level N=1] [--crew-xp on|off=off] [--out path] [--print-lines]
        (--map / --start: a map id of data/maps/ and one of its start names, e.g. `--map front_01 --start bridge_duel`;
         `random` = the match rng picks one of the map's starts per run.)
        (abilities on: the sim allows Q / E and the bots use them per data/ai/abilities.json; E unlocks at crew level 3.
         crew-level N: both crews start at level N with N-1 skill picks from data/ai/builds.json (1..10).
         crew-xp on: crews earn XP in the fight, level up and the bots pick skills. Any of the three adds the ability / crew
         lines to the summary and keys to the JSON lines; none = the old output.)
  tools/batch.sh match [--runs N] [--seed N] [--roster mirror|sides] [--bots 3v3]"""

## mode -> option -> allowed values ("int" = integer >= 0, "id" = lowercase id, "bots" = NvN, else a list)
const OPTIONS := {
	"duel": {
		"a": "id", "b": "id", "runs": "int", "seed": "int",
		"start": "id", "map": "id", "level": ["easy", "normal", "hard"],
		"level-a": ["easy", "normal", "hard"], "level-b": ["easy", "normal", "hard"],
		"max-s": "pos", "swap": ["on", "off"], "out": "path", "print-lines": "flag",
		"loadout-a": "loadout", "loadout-b": "loadout", "pen-mult-b": "posfloat", "pen-spread": "frac",
		"damage-spread": "frac", "abilities": ["on", "off"], "crew-level": "pos", "crew-xp": ["on", "off"],
	},
	"match": {
		"runs": "int", "seed": "int", "roster": ["mirror", "sides"], "bots": "bots",
	},
}
const REQUIRED := {"duel": ["a", "b"], "match": []}


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var parsed := parse(args)
	if parsed.has("error"):
		printerr("batch: " + str(parsed["error"]))
		printerr(USAGE)
		quit(1)
		return
	if parsed["mode"] == "duel":
		quit(_duel(parsed["opts"]))
		return
	print("batch %s %s: not implemented yet (roadmap Phase 2)" % [parsed["mode"], JSON.stringify(parsed["opts"])])
	quit(2)


## Runs the duel batch; returns the exit code (0 ok, 1 bad usage / data problems).
func _duel(o: Dictionary) -> int:
	var opts := duel_options(o)
	var runs := int(o.get("runs", "200"))
	if runs < 1:
		printerr("batch: --runs must be at least 1")
		return 1
	var db := DataDB.new()
	var errs := db.load_dir("res://data")
	if errs.is_empty():
		errs = DuelBatch.check(db, opts)
	if not errs.is_empty():
		for e in errs:
			printerr("batch: " + e)
		return 1
	return _run_duels(db, o, opts, runs)


## The [DuelBatch] options of parsed duel options ([method parse] `opts`).
static func duel_options(o: Dictionary) -> Dictionary:
	var opts := {
		"a": o["a"], "b": o["b"], "seed": int(o.get("seed", "1")), "start": o.get("start", "headon"),
		"level_a": o.get("level-a", o.get("level", "normal")), "level_b": o.get("level-b", o.get("level", "normal")),
		"max_s": int(o.get("max-s", "180")), "swap": o.get("swap", "on") == "on",
		"loadout_a": parse_loadout(str(o.get("loadout-a", ""))), "loadout_b": parse_loadout(str(o.get("loadout-b", ""))),
		"pen_mult_b": float(o.get("pen-mult-b", "1")),
	}
	if o.has("map"):
		opts["map"] = o["map"]
	if o.has("abilities"):
		opts["abilities"] = o["abilities"] == "on"
	if o.has("crew-level"):
		opts["crew_level"] = int(o["crew-level"])
	if o.has("crew-xp"):
		opts["crew_xp"] = o["crew-xp"] == "on"
	if o.has("pen-spread"):
		opts["pen_spread"] = float(o["pen-spread"])
	if o.has("damage-spread"):
		opts["damage_spread"] = float(o["damage-spread"])
	return opts


func _run_duels(db: DataDB, o: Dictionary, opts: Dictionary, runs: int) -> int:
	var tick_hz := int(db.rules("sim")["tick_hz"])
	var path := str(o.get("out", ""))
	if path.is_empty():
		var stamp := Time.get_datetime_string_from_system().replace("-", "").replace(":", "").replace("T", "-")
		path = "out/batch/%s_duel_%s_%s.jsonl" % [stamp, opts["a"], opts["b"]]
	if path.is_relative_path():
		path = ProjectSettings.globalize_path("res://").path_join(path)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		printerr("batch: cannot write %s (error %d)" % [path, FileAccess.get_open_error()])
		return 1
	var print_lines := o.has("print-lines")
	var results: Array[Dictionary] = []
	var t0 := Time.get_ticks_usec()
	var sim_ticks := 0
	for i in runs:
		var r := DuelBatch.run_one(db, opts, i)
		results.append(r)
		var text := DuelBatch.line(r)
		file.store_line(text)
		if print_lines:
			print(text)
		sim_ticks += roundi((float(r["ttk_s"]) if r["ttk_s"] != null else float(opts["max_s"])) * float(tick_hz))
	file.close()
	var wall := float(Time.get_ticks_usec() - t0) / 1.0e6
	print("")
	for line in DuelBatch.summary(results):
		print(line)
	print("")
	print("perf: wall %.2f s, simulated %.0f s (%d ticks), %.0f ticks per wall second" % [
		wall, float(sim_ticks) / float(tick_hz), sim_ticks, float(sim_ticks) / maxf(wall, 0.001)])
	print("lines: " + path)
	return 0


## Returns {mode, opts} or {error}.
static func parse(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return {"error": "missing mode (duel or match)"}
	var mode := args[0]
	if not OPTIONS.has(mode):
		return {"error": "unknown mode '%s' (duel or match)" % mode}
	var allowed: Dictionary = OPTIONS[mode]
	var opts := {}
	var i := 1
	while i < args.size():
		var arg := args[i]
		if not arg.begins_with("--"):
			return {"error": "unexpected argument '%s'" % arg}
		var key := arg.substr(2)
		if not allowed.has(key):
			return {"error": "unknown option '%s' for %s" % [arg, mode]}
		if allowed[key] is String and allowed[key] == "flag":
			if opts.has(key):
				return {"error": "option %s given twice" % arg}
			opts[key] = "on"
			i += 1
			continue
		if i + 1 >= args.size():
			return {"error": "option %s needs a value" % arg}
		var value := args[i + 1]
		var spec: Variant = allowed[key]
		if spec is Array:
			if not (spec as Array).has(value):
				return {"error": "%s must be one of %s, got '%s'" % [arg, ", ".join(spec), value]}
		elif spec == "int":
			if not value.is_valid_int() or value.to_int() < 0:
				return {"error": "%s must be a whole number >= 0, got '%s'" % [arg, value]}
		elif spec == "pos":
			if not value.is_valid_int() or value.to_int() < 1:
				return {"error": "%s must be a whole number >= 1, got '%s'" % [arg, value]}
		elif spec == "posfloat":
			if not value.is_valid_float() or value.to_float() <= 0.0:
				return {"error": "%s must be a number above 0, got '%s'" % [arg, value]}
		elif spec == "frac":
			if not value.is_valid_float() or value.to_float() < 0.0 or value.to_float() > 1.0:
				return {"error": "%s must be a number from 0 to 1, got '%s'" % [arg, value]}
		elif spec == "loadout":
			var bad := _loadout_error(value)
			if bad != "":
				return {"error": "%s: %s" % [arg, bad]}
		elif spec == "path":
			if value.is_empty() or value.begins_with("--"):
				return {"error": "%s needs a file path, got '%s'" % [arg, value]}
		elif spec == "id":
			if not _is_id(value):
				return {"error": "%s must be a lowercase id, got '%s'" % [arg, value]}
		elif spec == "bots":
			var parts := value.split("v")
			if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
				return {"error": "%s must look like 3v3, got '%s'" % [arg, value]}
		if opts.has(key):
			return {"error": "option %s given twice" % arg}
		opts[key] = value
		i += 2
	for key: String in REQUIRED[mode]:
		if not opts.has(key):
			return {"error": "%s needs --%s" % [mode, key]}
	return {"mode": mode, "opts": opts}


## `configuration=a,gun=b,kit=c,engine=d` -> `{configuration, gun, kit, engine}` (only the keys given); "" -> {}. Use [method _loadout_error] first.
static func parse_loadout(text: String) -> Dictionary:
	var out := {}
	if text.is_empty():
		return out
	for part in text.split(","):
		var kv := part.split("=")
		if kv.size() == 2:
			out[kv[0]] = kv[1]
	return out


## "" when [param text] looks like `configuration=id,gun=id,kit=id,engine=id` (any subset), else what is wrong. Whether the
## ids exist and belong to the tank is checked against the data by [method DuelBatch.check] ([method TankDef.check_loadout]).
static func _loadout_error(text: String) -> String:
	if text.is_empty():
		return "empty loadout"
	var seen := {}
	for part in text.split(","):
		var kv := part.split("=")
		if kv.size() != 2 or kv[1].is_empty():
			return "expected key=id pairs like configuration=long_75,gun=kwk40_l48,kit=pz4_schuerzen, got '%s'" % part
		if not TankConfigs.LOADOUT_KEYS.has(kv[0]):
			return "unknown key '%s' (%s)" % [kv[0], ", ".join(TankConfigs.LOADOUT_KEYS)]
		if seen.has(kv[0]):
			return "'%s' given twice" % kv[0]
		seen[kv[0]] = true
	return ""


static func _is_id(s: String) -> bool:
	if s.is_empty():
		return false
	for c in s:
		if not (c >= "a" and c <= "z") and not (c >= "0" and c <= "9") and c != "_":
			return false
	return true

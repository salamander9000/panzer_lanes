extends SceneTree
## Headless AI-vs-AI batch tool (design/specs/ai_and_balance.md#batch-tool). Run via tools/batch.sh.
## `duel` runs bot-vs-bot duels ([DuelBatch]); `match` runs bot-vs-bot NvN matches ([MatchBatch], ROADMAP 3.8 tool half);
## `waves` runs lane against lane with no tanks ([WaveBatch], ROADMAP 3.21); `match-summary <files...>` rebuilds the match summary from `.jsonl` files (merging parallel pieces by hand).

const USAGE := """usage:
  tools/batch.sh duel --a <tank> --b <tank> [--runs N=200] [--seed N=1] [--map ID=duel_arena] [--start NAME|random=headon]
        [--level easy|normal|hard=normal] [--level-a L] [--level-b L] [--max-s N=180] [--swap on|off=on]
        [--loadout-a configuration=ID,gun=ID,hull=ID,ammo=ID | full[,key=ID...] | fresh] [--loadout-b ...] [--pen-mult-b F] [--pen-spread F] [--damage-spread F]
        [--abilities on|off=off] [--crew-level N=1] [--crew-xp on|off=off] [--range short|medium|long=short]
        [--jitter off|on|M,DEG=off] [--pairs on|off=off] [--out path] [--print-lines]
        (--loadout-a / -b: keys configuration, gun, hull (a hull step id: the tank owns the steps up to it), ammo (a round of the fitted gun).
         `full` = the tank fully upgraded: last hull step + the line's upgrade gun (configuration or gun entry with slot "upgrade", else the stock gun)
         + the gun's default round; `full,ammo=apcr` lets explicit keys win over it. `fresh` = no loadout (as bought). The lines show the resolved loadout.)
        (--jitter: every start place moves by a seeded offset of up to M metres (x and z) and DEG degrees of heading, one offset per place of the
         map's start list; `on` = 8 m, 20 deg (DuelBatch.DEFAULT_JITTER_M / _DEG); the lines get `jitter`, `start_a`, `start_b`. Without --pairs
         the jitter seed is a fixed mix of the run's seed (DuelBatch.jitter_seed_of).
         --pairs on: runs 2k and 2k+1 share the seed S+k (match, jitter, scenario) = the same layout, tank a in seat 0 / team 0 in the even
         run and seat 1 / team 1 in the odd one (pairs imply --swap on); the summary counts the pairs (a won both / split / b won both).
         The duel batch also writes its summary to <lines name>.summary.json: win shares with a Wilson 95 % interval, seat 0 win share, pairs.)
        (--range: the engagement-range preset (ADR 0043, 0045, data/rules/ranges.json: short = the data / game scale / medium / long); the lane match batch takes it too.)
        (--map / --start: a map id of data/maps/ and one of its start names, e.g. `--map front_01 --start bridge_duel`;
         `random` = the match rng picks one of the map's starts per run.)
        (abilities on: the sim allows Q / E and the bots use them per data/ai/abilities.json; E unlocks at crew level 3.
         crew-level N: both crews start at level N with N-1 skill picks from data/ai/builds.json (1..10).
         crew-xp on: crews earn XP in the fight, level up and the bots pick skills. Any of the three adds the ability / crew
         lines to the summary and keys to the JSON lines; none = the old output.)
  tools/batch.sh match [--runs N=20] [--seed N=1] [--map ID=lanes_01] [--bots NvN=5v5] [--level easy|normal|hard=normal]
        [--level-a L] [--level-b L] [--minutes M=30 (MatchBatch.DEFAULT_MINUTES)] [--roster sides|mirror=sides] [--mirror-side germany|allies=germany]
        [--swap on|off=on] [--abilities on|off=on] [--waves off|light|normal=normal] [--range short|medium|long=short] [--jobs N=1] [--first-run K=0] [--out path] [--print-lines] [--quiet]
        (every seat is a MatchBot; seats interleave the teams, tier 0 stock tanks of the team's side. Run i uses seed S+i.
         --roster sides: team 0 = germany vs team 1 = allies; with --swap on the odd runs swap which team plays which side.
         a = germany (sides) / the group that plays team 0 in the even runs (mirror); --level-a / --level-b are per side a / b.
         --minutes is the time-out; a match normally ends when an HQ falls. One JSON line per run in
         out/batch/<stamp>_match_<map>_<bots>.jsonl plus <same name>.summary.json (the summary also goes to stdout).
         --jobs N (at most the number of cores) runs N headless Godot processes, one run each at a time, and merges the lines in run order (same file as
         --jobs 1). --first-run K starts at run K (run indices K .. K+runs-1, seed S+index; --quiet = no progress / summary).)
  tools/batch.sh skirmish [--runs N=10] [--seed N=1] [--map ID=skirmish_01] [--teams NvN=2v2] [--tier 0..5=2] [--level easy|normal|hard=normal]
        [--level-a L] [--level-b L] [--minutes M=10 (SkirmishBatch.DEFAULT_MINUTES)] [--swap on|off=on] [--abilities on|off=on] [--range short|medium|long (default: short, rules/ranges.json)] [--out path] [--print-lines]
        (ADR 0043: every seat is a SkirmishBot, role-mixed stock tanks of the tier from each side's roster, picked from the run's seed; no waves, no
         gold; the first team to the kill score of data/rules/skirmish.json wins, respawn after a fixed time. Run i uses seed S+i; with --swap on the
         odd runs swap the sides of the two groups (a = germany in the even runs). One progress line per run (winner, score, length, stuck, bot
         errors), JSON lines in out/batch/<stamp>_skirmish_<map>_<teams>.jsonl, then the summary.)
  tools/batch.sh waves [--runs N=20] [--seed N=1] [--map ID=lanes_03] [--waves light|normal=normal] [--minutes M=15 (WaveBatch.DEFAULT_MINUTES)] [--range short|medium|long=short]
        [--structures off|front|all=off] [--roster sides|mirror=sides] [--mirror-side germany|allies=germany] [--swap on|off=on] [--rules-override file.json]
        [--defender TANK_ID] [--level easy|normal|hard=normal] [--hq-open on|off=off] [--no-parity on|off=off] [--jobs N=1] [--first-run K=0] [--out path] [--print-lines] [--quiet]
        (ROADMAP 3.21, ADR 0063: the waves of both teams fight each other on the lanes with **no tanks**; one JSON line per run in
         out/batch/<stamp>_waves_<map>_<waves>_<structures>.jsonl plus <same name>.summary.json. Metrics: push distance over time (the front of each team per lane every 30 s,
         m past the lane midpoint), wave-vs-wave pairing wins (team 0 / Germany share, Wilson 95 % CI, mirror check), time to the first front pillbox, gold on offer per wave by unit kind,
         kills / losses by kind. --structures off removes every structure but the HQs, front keeps the HQs and the front pillboxes, all = the map as it is. Run i uses seed S+i;
         --swap on swaps which team plays which side in the odd runs. --rules-override: a JSON object deep-merged over data/rules/match.json (objects by key, arrays replace;
         `wave_profiles.<id>` keys for light), with the optional top-level `units` {id: partial unit json} and `economy` {...}; the merged data is checked like data/ (unknown slots / unit ids, wrong kinds, missing wave_gold, slot parity) and the batch is refused on any problem; a relative path is relative to the project. --no-parity on writes identical_slots false into the override (for an experiment that makes the two sides' units of a slot differ). Every line records override {path, hash}, hq_open, range, level. --defender: one stock
         MatchBot tank of that tank's side (team 0 in a mirror roster) plays normally; its deaths, kills by unit kind and time alive are reported. Without tanks both HQs are immune
         (hq_needs_depot): --hq-open on (writes hq_needs_depot false into the override) lets the waves destroy them. --jobs / --first-run / --quiet as in match.)
  tools/batch.sh match-summary <file.jsonl...> [--out summary.json]      (the summary of existing match lines)"""

## `--range` takes an id; which ids exist is data (data/rules/ranges.json, ADR 0043: `RangePresets.ids`), the setup check refuses an unknown one.
## mode -> option -> allowed values ("int" = integer >= 0, "id" = lowercase id, "bots" = NvN, else a list)
const OPTIONS := {
	"duel": {
		"a": "id", "b": "id", "runs": "int", "seed": "int",
		"start": "id", "map": "id", "level": ["easy", "normal", "hard"],
		"level-a": ["easy", "normal", "hard"], "level-b": ["easy", "normal", "hard"],
		"max-s": "pos", "swap": ["on", "off"], "out": "path", "print-lines": "flag",
		"loadout-a": "loadout", "loadout-b": "loadout", "pen-mult-b": "posfloat", "pen-spread": "frac",
		"damage-spread": "frac", "abilities": ["on", "off"], "crew-level": "pos", "crew-xp": ["on", "off"],
		"range": "id", "jitter": "jitter", "pairs": ["on", "off"],
	},
	"match": {
		"runs": "int", "seed": "int", "roster": ["mirror", "sides"], "mirror-side": ["germany", "allies"], "bots": "bots",
		"map": "id", "level": ["easy", "normal", "hard"], "level-a": ["easy", "normal", "hard"],
		"level-b": ["easy", "normal", "hard"], "minutes": "posfloat", "swap": ["on", "off"], "abilities": ["on", "off"],
		"waves": "id", "range": "id", "jobs": "pos", "first-run": "int", "out": "path", "print-lines": "flag", "quiet": "flag",
	},
	"skirmish": {
		"runs": "int", "seed": "int", "map": "id", "teams": "bots", "tier": "tier", "level": ["easy", "normal", "hard"],
		"level-a": ["easy", "normal", "hard"], "level-b": ["easy", "normal", "hard"], "minutes": "posfloat", "swap": ["on", "off"],
		"abilities": ["on", "off"], "out": "path", "print-lines": "flag", "range": "id",
	},
	"waves": {
		"runs": "int", "seed": "int", "map": "id", "waves": "id", "minutes": "posfloat", "range": "id", "structures": ["off", "front", "all"],
		"roster": ["mirror", "sides"], "mirror-side": ["germany", "allies"], "swap": ["on", "off"], "rules-override": "path", "defender": "id",
		"level": ["easy", "normal", "hard"], "hq-open": ["on", "off"], "no-parity": ["on", "off"], "jobs": "pos", "first-run": "int", "out": "path", "print-lines": "flag", "quiet": "flag",
	},
	"match-summary": {"out": "path"},
}
const REQUIRED := {"duel": ["a", "b"], "match": [], "skirmish": [], "waves": [], "match-summary": []}
const MATCH_MAX_PER_TEAM := 10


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
	elif parsed["mode"] == "match":
		quit(_match(parsed["opts"]))
	elif parsed["mode"] == "skirmish":
		quit(_skirmish(parsed["opts"]))
	elif parsed["mode"] == "waves":
		quit(_waves(parsed["opts"]))
	else:
		quit(_match_summary(parsed["files"], parsed["opts"]))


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
	if o.has("range"):
		opts["range"] = o["range"]
	if o.has("jitter"):
		var j := _jitter_of(str(o["jitter"]))
		if not j.is_empty() and (j[0] > 0.0 or j[1] > 0.0):
			opts["jitter_m"] = j[0]
			opts["jitter_deg"] = j[1]
	if o.get("pairs", "off") == "on":
		opts["pairs"] = true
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


## `--jitter` value -> `[metres, degrees]`: `off` = [0, 0], `on` = the [DuelBatch] defaults, `M,DEG` = two numbers >= 0; `[]` when it is none of them.
static func _jitter_of(value: String) -> Array[float]:
	if value == "off":
		return [0.0, 0.0]
	if value == "on":
		return [DuelBatch.DEFAULT_JITTER_M, DuelBatch.DEFAULT_JITTER_DEG]
	var parts := value.split(",")
	if parts.size() != 2 or not parts[0].is_valid_float() or not parts[1].is_valid_float():
		return []
	var m := parts[0].to_float()
	var d := parts[1].to_float()
	if m < 0.0 or d < 0.0 or is_inf(m) or is_inf(d):
		return []
	return [m, d]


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
	var summary_path := path.get_basename() + ".summary.json"
	var sfile := FileAccess.open(summary_path, FileAccess.WRITE)
	if sfile != null:
		sfile.store_string(JSON.stringify(DuelBatch.summarise(results), "  ", true) + "\n")
		sfile.close()
		print("summary: " + summary_path)
	return 0


## The [SkirmishBatch] options of parsed skirmish options ([method parse] `opts`).
static func skirmish_options(o: Dictionary) -> Dictionary:
	return {
		"per_team": int(str(o.get("teams", "%dv%d" % [SkirmishBatch.DEFAULT_PER_TEAM, SkirmishBatch.DEFAULT_PER_TEAM])).split("v")[0]),
		"seed": int(o.get("seed", "1")), "map": o.get("map", SkirmishBatch.DEFAULT_MAP_ID), "tier": int(o.get("tier", str(SkirmishBatch.DEFAULT_TIER))),
		"level_a": o.get("level-a", o.get("level", "normal")), "level_b": o.get("level-b", o.get("level", "normal")),
		"minutes": float(o.get("minutes", str(SkirmishBatch.DEFAULT_MINUTES))), "swap": o.get("swap", "on") == "on",
		"abilities": o.get("abilities", "on") == "on", "range": o.get("range", ""),   # "" = the data's default of the mode (rules/ranges.json)
	}


## Runs the skirmish batch; returns the exit code (0 ok, 1 bad usage / data problems).
func _skirmish(o: Dictionary) -> int:
	var opts := skirmish_options(o)
	var runs := int(o.get("runs", "10"))
	if runs < 1:
		printerr("batch: --runs must be at least 1")
		return 1
	var db := DataDB.new()
	var errs := db.load_dir("res://data")
	if errs.is_empty():
		errs = SkirmishBatch.check(db, opts)
	if not errs.is_empty():
		for e in errs:
			printerr("batch: " + e)
		return 1
	var path := str(o.get("out", ""))
	if path.is_empty():
		var stamp := Time.get_datetime_string_from_system().replace("-", "").replace(":", "").replace("T", "-")
		path = "out/batch/%s_skirmish_%s_%s.jsonl" % [stamp, opts["map"], o.get("teams", "2v2")]
	if path.is_relative_path():
		path = ProjectSettings.globalize_path("res://").path_join(path)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		printerr("batch: cannot write %s (error %d)" % [path, FileAccess.get_open_error()])
		return 1
	var results: Array[Dictionary] = []
	var t0 := Time.get_ticks_usec()
	var ticks := 0
	for i in runs:
		var r := SkirmishBatch.run_one(db, opts, i)
		results.append(r)
		ticks += int(r["ticks"])
		file.store_line(SkirmishBatch.line(r))
		print(SkirmishBatch.line(r) if o.has("print-lines") else SkirmishBatch.progress(r))
	file.close()
	var wall := float(Time.get_ticks_usec() - t0) / 1.0e6
	print("")
	for line in SkirmishBatch.summary_lines(results):
		print(line)
	print("")
	print("perf: wall %.2f s, simulated %.0f s (%d ticks), %d ticks per wall second" % [wall, float(ticks) / float(db.rules("sim")["tick_hz"]),
		ticks, roundi(float(ticks) / maxf(wall, 0.001))])
	print("lines: " + path)
	return 0


## The [WaveBatch] options of parsed waves options ([method parse] `opts`).
static func waves_options(o: Dictionary) -> Dictionary:
	return {
		"seed": int(o.get("seed", "1")), "map": o.get("map", WaveBatch.DEFAULT_MAP_ID), "waves": o.get("waves", "normal"),
		"minutes": float(o.get("minutes", str(WaveBatch.DEFAULT_MINUTES))), "range": o.get("range", RangePresets.DEFAULT),
		"structures": o.get("structures", "off"), "roster": o.get("roster", "sides"), "mirror_side": o.get("mirror-side", "germany"),
		"swap": o.get("swap", "on") == "on", "defender": o.get("defender", ""), "level": o.get("level", "normal"), "hq_open": o.get("hq-open", "off") == "on",
	}


## Builds the batch's override (`--rules-override` file, `--hq-open on` = `hq_needs_depot` false, `--no-parity on` = `identical_slots` false), has the data check and
## swap it in ([method WaveBatch.apply_override]) and puts `{path, hash}` into [param opts] `override` (null without any override). A relative path is relative to the
## project. Returns the problems, empty = fine.
func _waves_override(db: DataDB, o: Dictionary, opts: Dictionary) -> PackedStringArray:
	var errs := PackedStringArray()
	var file_override := {}
	var path := ""
	if o.has("rules-override"):
		path = str(o["rules-override"])
		if path.is_relative_path():
			path = ProjectSettings.globalize_path("res://").path_join(path)
		if not FileAccess.file_exists(path):
			errs.append("no such file %s (--rules-override)" % path)
			return errs
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not parsed is Dictionary:
			errs.append("%s is not a JSON object (--rules-override)" % path)
			return errs
		file_override = parsed
	var ov := WaveBatch.build_override(file_override, o.get("hq-open", "off") == "on", o.get("no-parity", "off") == "on")
	opts["override"] = null
	if ov.is_empty():
		return errs
	errs = WaveBatch.apply_override(db, ov)
	if errs.is_empty():
		opts["override"] = {"path": str(o.get("rules-override", "")), "hash": WaveBatch.override_hash(db, ov)}
	return errs


## Runs the waves batch; returns the exit code (0 ok, 1 bad usage / data problems / a failed job / a run with errors).
func _waves(o: Dictionary) -> int:
	var opts := waves_options(o)
	var runs := int(o.get("runs", "20"))
	if runs < 1:
		printerr("batch: --runs must be at least 1")
		return 1
	var db := DataDB.new()
	var errs := db.load_dir("res://data")
	if errs.is_empty():
		errs = _waves_override(db, o, opts)
	if errs.is_empty():
		errs = WaveBatch.check(db, opts)
	if not errs.is_empty():
		for e in errs:
			printerr("batch: " + e)
		return 1
	opts["hq_open"] = not bool(db.rules("match")["hq_needs_depot"])   # what the data says now (the flag or the override file wrote it)
	var path := str(o.get("out", ""))
	if path.is_empty():
		var stamp := Time.get_datetime_string_from_system().replace("-", "").replace(":", "").replace("T", "-")
		path = "out/batch/%s_waves_%s_%s_%s.jsonl" % [stamp, opts["map"], opts["waves"], opts["structures"]]
	if path.is_relative_path():
		path = ProjectSettings.globalize_path("res://").path_join(path)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var first_run := int(o.get("first-run", "0"))
	var jobs := maxi(mini(mini(int(o.get("jobs", "1")), runs), OS.get_processor_count()), 1)
	var quiet := o.has("quiet")
	var t0 := Time.get_ticks_usec()
	var lines := PackedStringArray()
	if jobs > 1:
		var got := _match_jobs(o, path, first_run, runs, jobs, "waves")
		if got.is_empty():
			return 1
		lines = got
	else:
		for i in runs:
			var text := WaveBatch.line(WaveBatch.run_one(db, opts, first_run + i))
			lines.append(text)
			if o.has("print-lines"):
				print(text)
			elif not quiet:
				print(_waves_progress(text, i + 1, runs))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		printerr("batch: cannot write %s (error %d)" % [path, FileAccess.get_open_error()])
		return 1
	for text in lines:
		file.store_line(text)
	file.close()
	var parsed := WaveBatch.parse_lines(lines)
	var failed := 0
	for r in parsed:
		if not (r.get("errors", []) as Array).is_empty():
			failed += 1
			printerr("batch: run %d has errors: %s" % [int(r["run"]), str(r["errors"])])
	if quiet:
		return 1 if failed > 0 else 0
	var summary := WaveBatch.summarise(parsed)
	var wall := float(Time.get_ticks_usec() - t0) / 1.0e6
	print("")
	for line in WaveBatch.summary_lines(summary):
		print(line)
	var ticks := 0
	for r in parsed:
		ticks += int(r.get("ticks", 0))
	var tick_hz := int(db.rules("sim")["tick_hz"])
	summary["perf"] = {"wall_s": snappedf(wall, 0.01), "ticks": ticks, "ticks_per_wall_s": roundi(float(ticks) / maxf(wall, 0.001)), "tick_hz": tick_hz}
	print("")
	print("perf: wall %.2f s, simulated %.0f s (%d ticks), %d ticks per wall second" % [wall, float(ticks) / float(tick_hz), ticks, roundi(float(ticks) / maxf(wall, 0.001))])
	var summary_path := path.get_basename() + ".summary.json"
	var sfile := FileAccess.open(summary_path, FileAccess.WRITE)
	if sfile == null:
		printerr("batch: cannot write %s (error %d)" % [summary_path, FileAccess.get_open_error()])
		return 1
	sfile.store_string(JSON.stringify(summary, "  ", true) + "\n")
	sfile.close()
	print("lines: " + path)
	print("summary: " + summary_path)
	return 1 if failed > 0 else 0


## One progress line for a waves run line (`run 3 (4/20): 12 pairings decided, 1 front pillbox fell, 360.0 s`).
static func _waves_progress(text: String, done: int, total: int) -> String:
	var r: Variant = JSON.parse_string(text)
	if not r is Dictionary or not (r as Dictionary).has("pairs"):
		return "run %d/%d" % [done, total]
	var d: Dictionary = r
	var decided := 0
	for p: Array in d["pairs"]:
		if p[2] != null:
			decided += 1
	return "run %d (%d/%d): %d pairings decided of %d, %d structures fell, HQ fell %d, %.1f s" % [int(d["run"]), done, total, decided,
		(d["pairs"] as Array).size(), (d["structures_fell"] as Array).size(), (d["hq_fell"] as Array).size(), float(d["length_s"])]


## The [MatchBatch] options of parsed match options ([method parse] `opts`).
static func match_options(o: Dictionary) -> Dictionary:
	var per_team := int(str(o.get("bots", "5v5")).split("v")[0])
	return {
		"per_team": per_team, "seed": int(o.get("seed", "1")), "map": o.get("map", MatchBatch.DEFAULT_MAP_ID),
		"roster": o.get("roster", "sides"), "mirror_side": o.get("mirror-side", "germany"),
		"level_a": o.get("level-a", o.get("level", "normal")), "level_b": o.get("level-b", o.get("level", "normal")),
		"minutes": float(o.get("minutes", str(MatchBatch.DEFAULT_MINUTES))), "swap": o.get("swap", "on") == "on",
		"abilities": o.get("abilities", "on") == "on", "waves": o.get("waves", "normal"), "range": o.get("range", RangePresets.DEFAULT),
	}


## Runs the match batch; returns the exit code (0 ok, 1 bad usage / data problems / a failed job).
func _match(o: Dictionary) -> int:
	var opts := match_options(o)
	var runs := int(o.get("runs", "20"))
	if runs < 1:
		printerr("batch: --runs must be at least 1")
		return 1
	var db := DataDB.new()
	var errs := db.load_dir("res://data")
	if errs.is_empty():
		errs = MatchBatch.check(db, opts)
	if not errs.is_empty():
		for e in errs:
			printerr("batch: " + e)
		return 1
	var path := str(o.get("out", ""))
	if path.is_empty():
		var stamp := Time.get_datetime_string_from_system().replace("-", "").replace(":", "").replace("T", "-")
		path = "out/batch/%s_match_%s_%s.jsonl" % [stamp, opts["map"], o.get("bots", "5v5")]
	if path.is_relative_path():
		path = ProjectSettings.globalize_path("res://").path_join(path)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var first_run := int(o.get("first-run", "0"))
	var jobs := maxi(mini(mini(int(o.get("jobs", "1")), runs), OS.get_processor_count()), 1)   # never more processes than cores
	var quiet := o.has("quiet")
	var t0 := Time.get_ticks_usec()
	var lines := PackedStringArray()
	if jobs > 1:
		var got := _match_jobs(o, path, first_run, runs, jobs)
		if got.is_empty():
			return 1
		lines = got
	else:
		for i in runs:
			var text := MatchBatch.line(MatchBatch.run_one(db, opts, first_run + i))
			lines.append(text)
			if o.has("print-lines"):
				print(text)
			elif not quiet:
				print(_progress(text, i + 1, runs))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		printerr("batch: cannot write %s (error %d)" % [path, FileAccess.get_open_error()])
		return 1
	for text in lines:
		file.store_line(text)
	file.close()
	if quiet:
		return 0
	return _match_report(lines, path, float(Time.get_ticks_usec() - t0) / 1.0e6, int(db.rules("sim")["tick_hz"]))


## Runs the global runs [param first_run] .. +[param runs]-1 in up to [param jobs] headless Godot processes, one run per process (a
## free slot takes the next run, so long matches do not leave processes idle). Returns the lines in run order, empty when a run failed;
## **a failed job's own output is lost** (it runs headless with `--quiet`; rerun it with `--jobs 1 --first-run K --runs 1` to see it).
func _match_jobs(o: Dictionary, path: String, first_run: int, runs: int, jobs: int, mode: String = "match") -> PackedStringArray:
	var passthrough: Array[String] = [mode]
	for key: String in o:
		if key in ["runs", "first-run", "out", "jobs", "print-lines", "quiet"]:
			continue
		passthrough.append("--" + key)
		passthrough.append(str(o[key]))
	var project := ProjectSettings.globalize_path("res://")
	var parts: Dictionary = {}   # run index -> part file
	var running: Dictionary = {}   # pid -> run index
	var next := first_run
	var done := 0
	var failed := false
	while (next < first_run + runs and not failed) or not running.is_empty():
		while running.size() < jobs and next < first_run + runs and not failed:
			var part := "%s.part%d" % [path, next]
			var args: Array[String] = ["--headless", "--quiet", "--path", project, "--script", "res://tools/batch.gd", "--"]
			args.append_array(passthrough)
			args.append_array(["--first-run", str(next), "--runs", "1", "--out", part, "--quiet"])
			var pid := OS.create_process(OS.get_executable_path(), PackedStringArray(args))
			if pid < 0:
				printerr("batch: cannot start a Godot process")
				failed = true
				break
			parts[next] = part
			running[pid] = next
			next += 1
		OS.delay_msec(250)
		for pid: int in running.keys():
			if OS.is_process_running(pid):
				continue
			var index: int = running[pid]
			running.erase(pid)
			done += 1
			var text := FileAccess.get_file_as_string(parts[index]).strip_edges()
			if text.is_empty():
				printerr("batch: run %d produced no line (see the job's output with --jobs 1 --first-run %d --runs 1)" % [index, index])
				failed = true
			elif not o.has("print-lines"):
				print(_progress(text, done, runs) if mode == "match" else _waves_progress(text, done, runs))
			else:
				print(text)
	var lines := PackedStringArray()
	if not failed:
		for index in range(first_run, first_run + runs):
			lines.append(FileAccess.get_file_as_string(parts[index]).strip_edges())
	for index: int in parts:
		DirAccess.remove_absolute(parts[index])
	return PackedStringArray() if failed else lines


## One progress line for a run line (`run 3 (4/20): team 1 (allies) won hq_destroyed at 812.3 s`).
static func _progress(text: String, done: int, total: int) -> String:
	var r: Variant = JSON.parse_string(text)
	if not r is Dictionary:
		return "run %d/%d" % [done, total]
	var d: Dictionary = r
	var what := "time-out" if d["outcome"] == "timeout" else ("draw" if d["outcome"] == "draw" else
		"team %d (%s) won" % [int(d["winner_team"]), d["winner_side"]])
	return "run %d (%d/%d): %s, %s, %.1f s" % [int(d["run"]), done, total, what, d["end_reason"], float(d["length_s"])]


## Summary of [param lines] (JSON lines of [MatchBatch.run_one]) on stdout and in `<path without .jsonl>.summary.json` (plus perf there).
func _match_report(lines: PackedStringArray, path: String, wall: float, tick_hz: int) -> int:
	var runs := parse_lines(lines)
	var summary := MatchBatch.summarise(runs)
	var perf := {"wall_s": snappedf(wall, 0.01), "ticks": int(summary["ticks"]),
		"ticks_per_wall_s": roundi(float(summary["ticks"]) / maxf(wall, 0.001)), "tick_hz": tick_hz}
	summary["perf"] = perf
	print("")
	for line in MatchBatch.summary_lines(summary):
		print(line)
	print("")
	print("perf: wall %.2f s, simulated %.0f s (%d ticks), %d ticks per wall second" % [
		wall, float(perf["ticks"]) / float(tick_hz), perf["ticks"], perf["ticks_per_wall_s"]])
	var summary_path := path.get_basename() + ".summary.json"
	var file := FileAccess.open(summary_path, FileAccess.WRITE)
	if file == null:
		printerr("batch: cannot write %s (error %d)" % [summary_path, FileAccess.get_open_error()])
		return 1
	file.store_string(JSON.stringify(summary, "  ", true) + "\n")
	file.close()
	print("lines: " + path)
	print("summary: " + summary_path)
	return 0


## `match-summary`: the summary of the lines of [param files].
func _match_summary(files: Array, o: Dictionary) -> int:
	var lines := PackedStringArray()
	for f: String in files:
		if not FileAccess.file_exists(f):
			printerr("batch: no such file %s" % f)
			return 1
		for text in FileAccess.get_file_as_string(f).split("\n", false):
			lines.append(text)
	if lines.is_empty():
		printerr("batch: no lines in the files")
		return 1
	var runs := parse_lines(lines)
	if runs.size() != lines.size():
		printerr("batch: %d of %d lines are not match run lines" % [lines.size() - runs.size(), lines.size()])
		return 1
	var summary := MatchBatch.summarise(runs)
	print("")
	for line in MatchBatch.summary_lines(summary):
		print(line)
	var summary_path := str(o.get("out", ""))
	if summary_path.is_empty():
		summary_path = str(files[0]).get_basename() + (".merged" if files.size() > 1 else "") + ".summary.json"
	var file := FileAccess.open(summary_path, FileAccess.WRITE)
	if file == null:
		printerr("batch: cannot write %s" % summary_path)
		return 1
	file.store_string(JSON.stringify(summary, "  ", true) + "\n")
	file.close()
	print("")
	print("summary: %s (%d runs)" % [summary_path, runs.size()])
	return 0


## The run dictionaries of JSON [param lines] (anything that is not a JSON object is skipped).
static func parse_lines(lines: PackedStringArray) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for text in lines:
		if not text.strip_edges().begins_with("{"):
			continue
		var r: Variant = JSON.parse_string(text)
		if r is Dictionary and (r as Dictionary).has("seats"):
			out.append(r)
	return out


## Returns {mode, opts, files} or {error}.
static func parse(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return {"error": "missing mode (duel, match, skirmish, waves or match-summary)"}
	var mode := args[0]
	if not OPTIONS.has(mode):
		return {"error": "unknown mode '%s' (duel, match, skirmish, waves or match-summary)" % mode}
	var allowed: Dictionary = OPTIONS[mode]
	var opts := {}
	var files: Array[String] = []
	var i := 1
	while i < args.size():
		var arg := args[i]
		if not arg.begins_with("--"):
			if mode == "match-summary":
				files.append(arg)
				i += 1
				continue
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
		elif spec == "tier":
			if not value.is_valid_int() or value.to_int() < 0 or value.to_int() > 5:
				return {"error": "%s must be a tier 0 to 5, got '%s'" % [arg, value]}
		elif spec == "frac":
			if not value.is_valid_float() or value.to_float() < 0.0 or value.to_float() > 1.0:
				return {"error": "%s must be a number from 0 to 1, got '%s'" % [arg, value]}
		elif spec == "jitter":
			if _jitter_of(value).is_empty():
				return {"error": "%s must be off, on or M,DEG (metres and degrees, both >= 0), got '%s'" % [arg, value]}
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
			if parts[0].to_int() != parts[1].to_int() or parts[0].to_int() < 1 or parts[0].to_int() > MATCH_MAX_PER_TEAM:
				return {"error": "%s must be NvN with the same N on both sides, 1 to %d, got '%s'" % [arg, MATCH_MAX_PER_TEAM, value]}
		if opts.has(key):
			return {"error": "option %s given twice" % arg}
		opts[key] = value
		i += 2
	for key: String in REQUIRED[mode]:
		if not opts.has(key):
			return {"error": "%s needs --%s" % [mode, key]}
	if mode == "match-summary" and files.is_empty():
		return {"error": "match-summary needs at least one .jsonl file"}
	return {"mode": mode, "opts": opts, "files": files}


## `configuration=a,gun=b,hull=c,ammo=d` -> the keys given (any of [constant TankConfigs.LOADOUT_KEYS]); "" -> {}. The word `full` becomes the
## marker `{"full": true}` ([method DuelBatch.resolve_loadout] expands it per tank: last hull step + upgrade gun + default round, explicit keys win);
## the word `fresh` adds nothing (= {}: the tank as bought). Use [method _loadout_error] first.
static func parse_loadout(text: String) -> Dictionary:
	var out := {}
	if text.is_empty():
		return out
	for part in text.split(","):
		if part == "full":
			out["full"] = true
			continue
		var kv := part.split("=")
		if kv.size() == 2:
			out[kv[0]] = kv[1]
	return out


## "" when [param text] looks like `configuration=id,gun=id,hull=id,ammo=id` (any subset), `full` or `fresh` (alone or, `full`,
## in front of explicit keys), else what is wrong. Whether the ids exist and belong to the tank is checked against the data by
## [method DuelBatch.check] ([method TankDef.check_loadout]).
static func _loadout_error(text: String) -> String:
	if text.is_empty():
		return "empty loadout"
	var seen := {}
	for part in text.split(","):
		if part == "full" or part == "fresh":
			if seen.has("full") or seen.has("fresh") or (part == "fresh" and not seen.is_empty()):
				return "'%s' must be given once and 'fresh' alone (full[,key=id...] or fresh)" % part
			seen[part] = true
			continue
		if seen.has("fresh"):
			return "'fresh' takes no other keys, got '%s'" % part
		var kv := part.split("=")
		if kv.size() != 2 or kv[1].is_empty():
			return "expected key=id pairs like configuration=long_75,gun=kwk40_l48,hull=ID,ammo=ID, or full / fresh, got '%s'" % part
		if TankConfigs.RETIRED_KEYS.has(kv[0]):
			return "key '%s' is retired (%s: use hull=)" % [kv[0], TankConfigs.RETIRED_KITS_ENGINES]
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

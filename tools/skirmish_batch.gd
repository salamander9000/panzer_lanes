class_name SkirmishBatch
extends RefCounted
## The pure part of `tools/batch.sh skirmish` (ADR 0043, design/specs/ai_and_balance.md "Skirmish bots"): runs one bot-vs-bot NvN skirmish
## ([SkirmishBot] on every seat, tanks of the chosen tier, stock loadouts), turns it into a JSON-able result and builds the summary of many.
## No clock, no output: `tools/batch.gd` does the printing and the files. Every number comes from the event log and the state of the sim.
##
## Options (dictionary): `map` (default `skirmish_01`), `per_team` (N of NvN, default 2), `tier` (default 2), `seed` (run i uses `seed + i`),
## `level_a` / `level_b` (`easy|normal|hard`; **a** plays germany in the even runs), `minutes` (time-out), `swap` (true: odd runs swap the sides
## of the two groups, the map is point-symmetric but the tank pools are not), `abilities` (bots use Q / E, default true).
##
## Option `range`: the engagement-range preset (`short` / `medium` / `long`; absent = the skirmish default of `rules/ranges.json`, `short`).
## Result keys: `run, seed, map, range, teams, tier, swapped, sides [side of team 0, 1], levels, tanks [tank id per seat], outcome` (`win` / `draw` /
## `timeout`), `winner_team` (-1 none), `winner_side`, `end_reason` (`kill_score` / `timeout`), `score [kills of team 0, team 1]`, `target`,
## `length_s`, `ticks`, `deaths` (per seat), `kills` (per seat), `shots` (per seat), `stuck` (per seat), `errors` (bot data problems, all seats), `protection_end` (spawn protections ended by `fired` / `left` / `time`, B193),
## `protected_blocks` (shells absorbed by a protected tank).

const DEFAULT_MAP_ID := "skirmish_01"
const DEFAULT_PER_TEAM := 2
const DEFAULT_TIER := 2
## Time-out (minutes) when `--minutes` is not given.
const DEFAULT_MINUTES := 10.0
const SIDES: Array[String] = ["germany", "allies"]


## Problems with the options against [param db] (unknown map / level, a tier without tanks, a map without `hq` places); empty = fine.
static func check(db: DataDB, opts: Dictionary) -> PackedStringArray:
	var errs := PackedStringArray()
	if not db.has_rules("sim"):
		errs.append("no rules/sim.json loaded")
		return errs
	if int(opts.get("per_team", DEFAULT_PER_TEAM)) < 1:
		errs.append("--teams needs at least 1 tank per team")
		return errs
	for side in SIDES:
		if SkirmishSeats.tier_families(db, side, int(opts.get("tier", DEFAULT_TIER))).is_empty():
			errs.append("no built tier %d tank of side '%s'" % [int(opts.get("tier", DEFAULT_TIER)), side])
	if errs.is_empty():
		errs = Match.check_setup(db, _setup(db, opts, false, int(opts.get("seed", 1))))
	var tick_hz := int(db.rules("sim")["tick_hz"])
	for key: String in ["level_a", "level_b"]:
		var p := BotProfile.from_dict(db.ai("difficulty"), str(opts.get(key, "normal")), tick_hz)
		if not p.valid:
			errs.append_array(p.errors)
	return errs


## The sides of teams 0 / 1: germany / allies, swapped in the odd runs.
static func _sides(swapped: bool) -> Array[String]:
	var out: Array[String] = []
	out.append(SIDES[1] if swapped else SIDES[0])
	out.append(SIDES[0] if swapped else SIDES[1])
	return out


static func _setup(db: DataDB, opts: Dictionary, swapped: bool, run_seed: int) -> MatchSetup:
	var sides := _sides(swapped)
	var setup := SkirmishSeats.make_setup(db, str(opts.get("map", DEFAULT_MAP_ID)), int(opts.get("per_team", DEFAULT_PER_TEAM)), sides, "",
			int(opts.get("tier", DEFAULT_TIER)), run_seed)
	setup.abilities_enabled = bool(opts.get("abilities", true))
	setup.range_preset = range_of(db, opts)
	return setup


## The range preset of the options (`range`; absent or "" = the skirmish default of `rules/ranges.json`).
static func range_of(db: DataDB, opts: Dictionary) -> String:
	var r := str(opts.get("range", ""))
	return r if r != "" else RangePresets.default_for(db, "skirmish")


## Runs skirmish number [param run_index] (0-based, global: seed and swap follow it) and returns its result dictionary (see the class doc).
static func run_one(db: DataDB, opts: Dictionary, run_index: int) -> Dictionary:
	var swapped: bool = bool(opts.get("swap", true)) and run_index % 2 == 1
	var run_seed := int(opts.get("seed", 1)) + run_index
	var a_team := 1 if swapped else 0   # group a plays germany: team 0 in the even runs
	var levels: Array[String] = ["", ""]
	levels[a_team] = str(opts.get("level_a", opts.get("level", "normal")))
	levels[1 - a_team] = str(opts.get("level_b", opts.get("level", "normal")))
	var setup := _setup(db, opts, swapped, run_seed)
	var m := Match.new(db, setup, run_seed, false)
	var state := m.state
	var tick_hz := m.rules.tick_hz
	var max_ticks := roundi(float(opts.get("minutes", DEFAULT_MINUTES)) * 60.0 * float(tick_hz))
	var n := state.tanks.size()
	var bots: Array[SkirmishBot] = []
	var tanks: Array[String] = []
	for seat in n:
		bots.append(SkirmishBot.new(db, m, seat, levels[state.tanks[seat].team], bool(opts.get("abilities", true))))
		tanks.append(state.tanks[seat].tank_id)
	var kills: Array[int] = []
	var deaths: Array[int] = []
	var shots: Array[int] = []
	for seat in n:
		kills.append(0)
		deaths.append(0)
		shots.append(0)
	var protection_end := {"fired": 0, "left": 0, "time": 0}   # B193: how spawn protection ended, and the shells it absorbed
	var protected_blocks := 0
	var end_reason := "timeout"
	var outcome := "timeout"
	while state.tick < max_ticks and state.winner < 0:
		var cmds := {}
		for seat in n:
			cmds[seat] = bots[seat].command_for_tick(m)
		for e in m.step(cmds):
			match e.type:
				&"shot_fired":
					shots[int(e.data["tank"])] += 1
				&"tank_destroyed":
					deaths[int(e.data["tank"])] += 1
					var by := int(e.data["by"])
					if by >= 0 and state.tanks[by].team != state.tanks[int(e.data["tank"])].team:
						kills[by] += 1
				&"spawn_protection_end":
					protection_end[str(e.data["reason"])] = int(protection_end[str(e.data["reason"])]) + 1
				&"shell_expired":
					if str(e.data["reason"]) == "protected":
						protected_blocks += 1
				&"match_ended":
					end_reason = str(e.data["reason"])
					outcome = "draw" if bool(e.data["draw"]) else "win"
	var stuck: Array[int] = []
	var errors := 0
	for b in bots:
		stuck.append(b.stuck_events())
		errors += b.errors.size()
	var sides := _sides(swapped)
	var winner := state.winner if state.winner >= 0 and state.winner < 2 else -1
	return {
		"run": run_index, "seed": run_seed, "map": state.map.id, "range": setup.range_preset, "teams": "%dv%d" % [int(opts.get("per_team", DEFAULT_PER_TEAM)),
		int(opts.get("per_team", DEFAULT_PER_TEAM))], "tier": int(opts.get("tier", DEFAULT_TIER)), "swapped": swapped, "sides": sides,
		"levels": levels, "tanks": tanks, "outcome": outcome, "winner_team": winner, "winner_side": sides[winner] if winner >= 0 else "",
		"end_reason": end_reason, "score": [state.kills[0], state.kills[1]], "target": state.kill_target,
		"length_s": snappedf(float(state.tick) / float(tick_hz), 0.001), "ticks": state.tick, "deaths": deaths, "kills": kills,
		"shots": shots, "stuck": stuck, "errors": errors, "protection_end": protection_end, "protected_blocks": protected_blocks,
	}


## One JSON line of a result.
static func line(r: Dictionary) -> String:
	return JSON.stringify(r, "", true)


## One progress line: `run 1 (seed 2): team 1 (allies) won 3:10 (to 10) by kill_score in 143.2 s, stuck 3, errors 0`.
static func progress(r: Dictionary) -> String:
	var what := "time-out" if r["outcome"] == "timeout" else ("draw" if r["outcome"] == "draw" else
		"team %d (%s) won" % [int(r["winner_team"]), r["winner_side"]])
	return "run %d (seed %d, %s tier %d, %s range): %s %d:%d (to %d) by %s in %.1f s, stuck %d, errors %d" % [int(r["run"]), int(r["seed"]), r["teams"],
		int(r["tier"]), r.get("range", RangePresets.DEFAULT), what, int(r["score"][0]), int(r["score"][1]), int(r["target"]), r["end_reason"], float(r["length_s"]),
		_sum(r["stuck"]), int(r["errors"])]


## The summary lines of [param results]: outcomes, wins by side, length, kills, stuck and errors.
static func summary_lines(results: Array[Dictionary]) -> PackedStringArray:
	var out := PackedStringArray()
	var n := results.size()
	if n == 0:
		return out
	var wins: Dictionary = {}
	var timeouts := 0
	var draws := 0
	var length := 0.0
	var longest := 0.0
	var kills := 0
	var stuck := 0
	var errors := 0
	var ended := {"fired": 0, "left": 0, "time": 0}
	var blocks := 0
	for r in results:
		for k: String in ended:
			ended[k] = int(ended[k]) + int((r.get("protection_end", {}) as Dictionary).get(k, 0))
		blocks += int(r.get("protected_blocks", 0))
		if r["outcome"] == "timeout":
			timeouts += 1
		elif r["outcome"] == "draw":
			draws += 1
		else:
			wins[r["winner_side"]] = int(wins.get(r["winner_side"], 0)) + 1
		length += float(r["length_s"])
		longest = maxf(longest, float(r["length_s"]))
		kills += int(r["score"][0]) + int(r["score"][1])
		stuck += _sum(r["stuck"])
		errors += int(r["errors"])
	out.append("skirmish %s, %s, tier %d, %d runs" % [results[0]["map"], results[0]["teams"], int(results[0]["tier"]), n])
	var sides: Array = wins.keys()
	sides.sort()
	var parts: Array[String] = []
	for s: String in sides:
		parts.append("%s %d" % [s, int(wins[s])])
	out.append("wins: %s | draws %d | time-outs %d" % [", ".join(parts) if not parts.is_empty() else "-", draws, timeouts])
	out.append("length: mean %.1f s, longest %.1f s | kills per run %.1f | stuck %d | bot errors %d" % [length / float(n), longest,
		float(kills) / float(n), stuck, errors])
	if int(ended["fired"]) + int(ended["left"]) + int(ended["time"]) > 0:
		out.append("spawn protection ended: fired %d, left %d, time %d | shells absorbed %d" % [int(ended["fired"]), int(ended["left"]), int(ended["time"]), blocks])
	return out


static func _sum(a: Variant) -> int:
	var total := 0
	for v: Variant in a:
		total += int(v)
	return total

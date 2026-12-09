class_name WaveBatch
extends RefCounted
## The pure part of `tools/batch.sh waves` (design/specs/ai_and_balance.md "Waves mode"): lane against lane, **no tanks** (unless `--defender`): the
## waves of both teams spawn, walk their lanes and fight with their normal brains ([WaveBrain], [UnitFire], the structures of the map), and the
## run is read through its event log and the state: how far each front pushes, who wins a wave pairing, when a front pillbox falls, what gold the
## units put on offer. No clock, no output (`tools/batch.gd` prints and writes). No rules here: every number comes from the sim and the data.
##
## **No tanks**: [method Match.check_setup] refuses a match without seats, so the match is built with one dummy tier 0 seat per team and the tanks are
## taken out of the state before the first tick (`state.tanks` and `match.defs` emptied). With `--defender` one stock [MatchBot] tank of that tank's side plays
## for the team that plays the side (team 0 in a mirror roster) and nothing is removed. The sides of the teams are set on the state after the build
## (the sim takes them from the first tank of a team; without tanks it would use `default_sides`).
## **HQ**: without tanks no enemy ever holds a depot, so `hq_needs_depot` keeps both HQs immune and the time-out ends every run: `--hq-open on` writes
## `hq_needs_depot: false` into the override ([method build_override]; the run itself changes nothing), so the waves can destroy the HQs.
## **Structures** (`--structures`): `off` = every structure except the two HQs is destroyed silently before tick 0 (no event, no gold; its obstacle stays as
## rubble, like after a fight), `front` = HQs and the front pillboxes (objectives of the kind `bunker` with `gates`, or labelled [constant FRONT_LABEL]) stay,
## `all` = the map as built.
##
## Options (dictionary): `map` (default `lanes_03`), `seed` (run i uses `seed + i`), `waves` (a profile of `rules/match.json`, `normal` / `light`; not `off`),
## `minutes` (the time-out, default 15), `range`, `structures` (`off|front|all`, default `off`), `roster` (`sides` | `mirror`), `mirror_side`, `swap` (odd runs swap
## which team plays which side), `defender` (tank id or ""), `level` (the defender's bot level), and what the lines record about the data: `override` (`{path, hash}` from
## [method override_hash], or null = the data as loaded; the caller applies the override to the db first) and `hq_open` (bool; only recorded, the override carries the rule).
##
## Result keys of one run (sorted by the JSON writer): `run, seed, map, waves, structures, roster, swapped, sides [side of team 0, 1], minutes, defender, override, hq_open, range, level,
## outcome` (`win` / `draw` / `timeout`), `winner_team`, `end_reason`, `length_s, ticks, errors [string], hq_fell [[team, s]], waves_spawned [n0, n1]`
## (distinct wave numbers), `push {lane id: [[s, front of team 0, front of team 1], ...]}` (every [constant SAMPLE_S] s; a front = the farthest `path_s` of a living
## released wave vehicle of the team on that lane minus half the lane's length = signed m past the midpoint toward the enemy, null = none alive),
## `contact {lane id: m or null}` (the last sample with both fronts: where they meet = `(front0 - front1) / 2`, + = toward team 1's HQ), `pairs [[lane id, wave,
## winner (0 / 1 / -1 draw / null undecided), s]]` (wave k of team 0 against wave k of team 1 on one lane: the winner has living units of the wave when the other wave
## is all dead), `structures_fell [{label, objective, def, team, s, killer_wave, killer_kind, enemy_waves_alive}]` (HQs excluded), `kills {team: {kind: n}}`
## (units of that team destroyed), `gold_offered {team: {kind: gold}}` (the `wave_gold` of those units: what the enemy could earn), `killed_by {victim kind: {killer: n}}`
## (killer = the kind of the killing unit, `tank` or `none`), `alive_end {team: {kind: n}}`, and `defender_stats` (`{team, tank, deaths, kills {kind: n}, alive_s, errors}` or null).

const DEFAULT_MAP_ID := "lanes_03"
const DEFAULT_MINUTES := 15.0
## Seconds of match time between two samples of the push distance.
const SAMPLE_S := 30
const FRONT_LABEL := "Front pillbox"
const STRUCTURE_MODES: Array[String] = ["off", "front", "all"]


## Problems with [param opts] against [param db] (empty = fine); [method apply_override] has been called before.
static func check(db: DataDB, opts: Dictionary) -> PackedStringArray:
	var errs := PackedStringArray()
	if not db.has_rules("sim") or not db.has_rules("match"):
		errs.append("no rules/sim.json / rules/match.json loaded")
		return errs
	if not db.has_economy():
		errs.append("waves mode needs the economy data (wave_gold)")
		return errs
	var waves := str(opts.get("waves", "normal"))
	if waves == "off" or not MatchRules.wave_profile_ids(db.rules("match")).has(waves):
		errs.append("--waves must be one of %s (not off), got '%s'" % [", ".join(MatchRules.wave_profile_ids(db.rules("match")).filter(func(s: String) -> bool: return s != "off")), waves])
		return errs
	if not STRUCTURE_MODES.has(str(opts.get("structures", "off"))):
		errs.append("--structures must be one of %s" % ", ".join(STRUCTURE_MODES))
	var defender := str(opts.get("defender", ""))
	var sides := _sides(opts, false)
	if defender != "":
		if not db.has_tank(defender):
			errs.append("unknown --defender tank '%s'" % defender)
		elif not sides.has(str(db.tank(defender).get("side", ""))):
			errs.append("--defender '%s' is a %s tank but the roster plays %s" % [defender, db.tank(defender).get("side", ""), " / ".join(PackedStringArray(sides))])
	if not errs.is_empty():
		return errs
	errs.append_array(_check_rules(db, waves, sides))
	if not errs.is_empty():
		return errs
	var setup := _setup(db, opts, sides)
	if setup.seats.is_empty():
		errs.append("no tier 0 tank to stand in for a seat")
		return errs
	errs.append_array(Match.check_setup(db, setup))
	if defender != "":
		var tick_hz := int(db.rules("sim")["tick_hz"])
		var p := BotProfile.from_dict(db.ai("difficulty"), str(opts.get("level", "normal")), tick_hz)
		if not p.valid:
			errs.append_array(p.errors)
	return errs


## The wave composition of [param waves] must name slots both sides have and units that exist (an override may have broken it).
static func _check_rules(db: DataDB, waves: String, sides: Array[String]) -> PackedStringArray:
	var errs := PackedStringArray()
	var mr := MatchRules.from_dict(db.rules("match"), int(db.rules("sim")["tick_hz"]), waves)
	var slots: Array[String] = []
	for e in mr.composition:
		slots.append(str(e["slot"]))
	for e in mr.super_add:
		slots.append(str(e["slot"]))
	if mr.growth_slot != "":
		slots.append(mr.growth_slot)
	for side in sides:
		if not mr.sides.has(side):
			errs.append("rules/match.json has no sides.%s" % side)
			continue
		var units: Dictionary = mr.sides[side]
		for slot in slots:
			if not units.has(slot):
				errs.append("composition slot '%s' has no unit in sides.%s" % [slot, side])
		for slot: String in units:
			if not db.has_unit(str(units[slot])):
				errs.append("sides.%s.%s names unknown unit '%s'" % [side, slot, units[slot]])
	for id in mr.unit_ids():
		if not db.has_unit(id):
			errs.append("unknown unit '%s' in rules/match.json" % id)
	return errs


## The override of a batch: the object of `--rules-override` ([param file_override], may be empty) plus what the flags write into it: [param hq_open] sets
## `hq_needs_depot` false, [param no_parity] sets `identical_slots` false (the slot parity check of ADR 0063 is then off for this batch). Empty = no override.
static func build_override(file_override: Dictionary, hq_open: bool = false, no_parity: bool = false) -> Dictionary:
	var ov := file_override.duplicate(true)
	if hq_open:
		ov["hq_needs_depot"] = false
	if no_parity:
		ov["identical_slots"] = false
	return ov


## Deep-merges the batch override [param ov] (see [method build_override]) over the data of [param db] and has [method DataDB.with_overrides] check the result: the
## top-level keys over `rules/match.json`, `units` {id: partial unit json} over the unit files (a new id needs a complete unit), `economy` over `economy.json`. Objects
## merge by key, arrays and numbers replace. Returns the problems (a part that is not an object, then everything the data checks say about the merged files: unknown
## slots / unit ids, wrong kinds, missing `wave_gold`, slot parity); with any problem the data of [param db] is unchanged.
static func apply_override(db: DataDB, ov: Dictionary) -> PackedStringArray:
	var errs := PackedStringArray()
	var match_part := ov.duplicate(true)
	match_part.erase("units")
	match_part.erase("economy")
	var merged_economy := {}
	var merged_units := {}
	if ov.has("economy"):
		if ov["economy"] is Dictionary:
			merged_economy = db.economy().duplicate(true)
			deep_merge(merged_economy, ov["economy"])
		else:
			errs.append("override.economy must be an object")
	if ov.has("units"):
		if not ov["units"] is Dictionary:
			errs.append("override.units must be an object {unit id: partial unit json}")
		else:
			var units: Dictionary = ov["units"]
			for id: String in units:
				if not units[id] is Dictionary:
					errs.append("override.units.%s must be an object" % id)
				elif db.has_unit(id):
					var merged_unit: Dictionary = db.unit(id).duplicate(true)
					deep_merge(merged_unit, units[id])
					merged_units[id] = merged_unit
				else:
					merged_units[id] = (units[id] as Dictionary).duplicate(true)   # a new unit: the file must be complete
	if not errs.is_empty():
		return errs
	var merged_match: Dictionary = db.rules("match").duplicate(true)
	deep_merge(merged_match, match_part)
	return db.with_overrides(merged_match, merged_economy, merged_units)


## The first 12 hex digits of the SHA-256 of the merged data the override [param ov] produced in [param db] (`rules/match.json`, `economy.json` and the units the override
## names, keys sorted): the lines of two batches with the same hash ran on the same numbers. Call after [method apply_override].
static func override_hash(db: DataDB, ov: Dictionary) -> String:
	var units := {}
	if ov.get("units") is Dictionary:
		for id: String in ov["units"]:
			units[id] = db.unit(id)
	return JSON.stringify({"match": db.rules("match"), "economy": db.economy(), "units": units}, "", true).sha256_text().substr(0, 12)


## Merges [param over] into [param base]: objects by key (recursively), everything else (numbers, strings, arrays) replaces.
static func deep_merge(base: Dictionary, over: Dictionary) -> void:
	for k: Variant in over:
		var v: Variant = over[k]
		if base.get(k) is Dictionary and v is Dictionary:
			deep_merge(base[k], v)
		elif v is Dictionary or v is Array:
			base[k] = v.duplicate(true)
		else:
			base[k] = v


## The sides of teams 0 / 1 for a run (`sides`: germany against allies, odd runs swapped with `swapped`; `mirror`: both the mirror side).
static func _sides(opts: Dictionary, swapped: bool) -> Array[String]:
	var first := "germany"
	var second := "allies"
	if str(opts.get("roster", "sides")) == "mirror":
		first = str(opts.get("mirror_side", "germany"))
		second = first
	var out: Array[String] = [first, second]
	if swapped:
		out = [second, first]
	return out


## The setup: the map's `hq` places, the waves profile and range of the options; the seats are the defender alone, else one dummy tier 0 tank per team.
static func _setup(db: DataDB, opts: Dictionary, sides: Array[String]) -> MatchSetup:
	var setup := MatchSetup.new()
	setup.map_id = str(opts.get("map", DEFAULT_MAP_ID))
	setup.start = "hq"
	setup.match_rules = true
	setup.crew_xp = true
	setup.waves = str(opts.get("waves", "normal"))
	setup.range_preset = str(opts.get("range", RangePresets.DEFAULT))
	var defender := str(opts.get("defender", ""))
	if defender != "":
		setup.add_seat(_defender_team(db, defender, sides), defender)
	else:
		for team in 2:
			var fams := MatchSeats.tier0_families(db, sides[team])
			if not fams.is_empty():
				setup.add_seat(team, fams[0])
	return setup


## The team the defender plays for: the first team whose side is the tank's side.
static func _defender_team(db: DataDB, tank_id: String, sides: Array[String]) -> int:
	return 0 if sides[0] == str(db.tank(tank_id).get("side", "")) else 1


## Runs wave batch number [param run_index] (0-based, global: seed and swap follow it) and returns its result dictionary (see the class doc).
static func run_one(db: DataDB, opts: Dictionary, run_index: int) -> Dictionary:
	var swapped: bool = bool(opts.get("swap", true)) and run_index % 2 == 1
	var run_seed := int(opts.get("seed", 1)) + run_index
	var sides := _sides(opts, swapped)
	var defender := str(opts.get("defender", ""))
	var setup := _setup(db, opts, sides)
	var m := Match.new(db, setup, run_seed, false)
	var out := {
		"run": run_index, "seed": run_seed, "map": str(opts.get("map", DEFAULT_MAP_ID)), "waves": str(opts.get("waves", "normal")),
		"structures": str(opts.get("structures", "off")), "roster": str(opts.get("roster", "sides")), "swapped": swapped,
		"sides": sides, "minutes": float(opts.get("minutes", DEFAULT_MINUTES)), "defender": defender,
		"override": opts.get("override", null), "hq_open": bool(opts.get("hq_open", false)), "range": str(opts.get("range", RangePresets.DEFAULT)),
		"level": str(opts.get("level", "normal")),
	}
	if not m.errors.is_empty():
		out["errors"] = Array(m.errors)
		return out
	var state := m.state
	var hz := m.rules.tick_hz
	state.team_sides[0] = sides[0]
	state.team_sides[1] = sides[1]
	var bot: MatchBot = null
	var def_team := -1
	if defender != "":
		def_team = state.tanks[0].team
		bot = MatchBot.new(db, m, 0, str(opts.get("level", "normal")), true)
	else:
		state.tanks.clear()   # no tanks: the dummy seats only got the match built
		m.defs.clear()
	var structure_mode := str(opts.get("structures", "off"))
	var label_of: Dictionary = {}   # objective id -> label
	for obj in state.map.objectives:
		label_of[obj.id] = obj.label
	var front_ids: Dictionary = {}
	for obj in state.map.objectives:
		if obj.is_gate() or obj.label == FRONT_LABEL:
			front_ids[obj.id] = true
	if structure_mode != "all":
		for u in state.units:
			if not u.is_structure() or u.def.kind == UnitDef.KIND_HQ:
				continue
			if structure_mode == "front" and front_ids.has(u.objective_id):
				continue
			u.alive = false   # gone before tick 0: silent (no event, no gold); the obstacle stays as rubble
			u.hp = 0
	var wave_gold: Dictionary = db.economy().get("wave_gold", {})
	var minute_ticks := 60 * hz
	var max_ticks := roundi(float(out["minutes"]) * float(minute_ticks))
	var sample_ticks := SAMPLE_S * hz

	var lanes := state.map.lanes.size()
	var push: Dictionary = {}   # lane id -> [[s, f0, f1], ...]
	for l in lanes:
		push[state.map.lanes[l].id] = []
	var alive_wave: Dictionary = {}   # "team:lane:wave" -> living units
	var seen_wave: Dictionary = {}   # "team:lane:wave" -> true (spawned)
	var waves_seen: Array[Dictionary] = [{}, {}]   # per team: wave number -> true
	var pair_result: Dictionary = {}   # "lane:wave" -> [winner, tick]
	var pairs: Array = []
	var kills: Array[Dictionary] = [{}, {}]
	var gold: Array[Dictionary] = [{}, {}]
	var killed_by: Dictionary = {}
	var fell: Array = []
	var hq_fell: Array = []
	var end_reason := "timeout"
	var outcome := "timeout"
	var d_deaths := 0
	var d_kills: Dictionary = {}
	var d_alive_ticks := 0

	while state.tick < max_ticks and state.winner < 0:
		var cmds := {}
		if bot != null:
			cmds[0] = bot.command_for_tick(m)
		var events := m.step(cmds)
		var touched: Dictionary = {}   # "lane:wave" pairings whose unit counts changed this tick
		for e in events:
			var d := e.data
			match e.type:
				&"wave_spawned":
					var key := "%d:%d:%d" % [int(d["team"]), int(d["lane"]), int(d["wave"])]
					alive_wave[key] = (d["units"] as Array).size()
					seen_wave[key] = true
					waves_seen[int(d["team"])][int(d["wave"])] = true
				&"unit_destroyed":
					var team := int(d["team"])
					var kind := str(d["kind"])
					if bool(d["structure"]):
						if kind == String(UnitDef.KIND_HQ):
							continue
						var killer_u := state.unit(int(d["killer_unit"])) if int(d["killer_unit"]) >= 0 else null
						var oid := state.unit(int(d["unit"])).objective_id
						fell.append({"label": str(label_of.get(oid, "")), "objective": oid, "def": str(d["def"]), "team": team,
								"s": _r3(float(e.tick) / float(hz)), "killer_wave": killer_u.wave if killer_u != null else -1,
								"killer_kind": String(killer_u.def.kind) if killer_u != null else "none", "enemy_waves_alive": _waves_alive(state, 1 - team)})
						continue
					var key := "%d:%d:%d" % [team, int(d["lane"]), int(d["wave"])]
					alive_wave[key] = int(alive_wave.get(key, 1)) - 1
					touched["%d:%d" % [int(d["lane"]), int(d["wave"])]] = true
					kills[team][kind] = int(kills[team].get(kind, 0)) + 1
					gold[team][kind] = int(gold[team].get(kind, 0)) + int(wave_gold.get(kind, 0))
					var killer := "none"
					if int(d["killer_unit"]) >= 0:
						var ku := state.unit(int(d["killer_unit"]))
						killer = String(ku.def.kind) if ku != null else "none"
					elif int(d["killer_tank"]) >= 0:
						killer = "tank"
					if not killed_by.has(kind):
						killed_by[kind] = {}
					killed_by[kind][killer] = int(killed_by[kind].get(killer, 0)) + 1
					if bot != null and int(d["killer_tank"]) == 0:
						d_kills[kind] = int(d_kills.get(kind, 0)) + 1
				&"tank_destroyed":
					if bot != null and int(d["tank"]) == 0:
						d_deaths += 1
				&"hq_destroyed":
					hq_fell.append([int(d["team"]), _r3(float(e.tick) / float(hz))])
				&"match_ended":
					end_reason = str(d["reason"])
					outcome = "draw" if bool(d["draw"]) else "win"
		for pk: String in touched:   # a pairing is decided when one of its waves is all dead
			if pair_result.has(pk):
				continue
			var parts := pk.split(":")
			var a0 := int(alive_wave.get("0:" + pk, -1))
			var a1 := int(alive_wave.get("1:" + pk, -1))
			var winner: Variant = pair_winner(a0, a1)
			if winner == null:
				continue
			pair_result[pk] = [winner, state.tick]
			pairs.append([state.map.lanes[int(parts[0])].id, int(parts[1]), winner, _r3(float(state.tick) / float(hz))])
		if bot != null and state.tanks[0].alive:
			d_alive_ticks += 1
		if state.tick % sample_ticks == 0:
			var t_s := _r3(float(state.tick) / float(hz))
			for l in lanes:
				push[state.map.lanes[l].id].append([t_s, _front(state, 0, l), _front(state, 1, l)])

	for key: String in seen_wave:   # pairings never decided: both waves spawned and at least one still alive (null = undecided)
		var parts := key.split(":")
		if int(parts[0]) != 0:
			continue
		var pk := "%s:%s" % [parts[1], parts[2]]
		if pair_result.has(pk) or not seen_wave.has("1:" + pk):
			continue
		pairs.append([state.map.lanes[int(parts[1])].id, int(parts[2]), null, null])
	pairs.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) < int(b[1]) or (int(a[1]) == int(b[1]) and str(a[0]) < str(b[0])))
	var contact: Dictionary = {}
	for lane_id: String in push:
		contact[lane_id] = null
		for sample: Array in push[lane_id]:
			if sample[1] != null and sample[2] != null:
				contact[lane_id] = _r1((float(sample[1]) - float(sample[2])) / 2.0)
	var alive_end: Array[Dictionary] = [{}, {}]
	for u in state.units:
		if u.alive and not u.is_structure():
			var kn := String(u.def.kind)
			alive_end[u.team][kn] = int(alive_end[u.team].get(kn, 0)) + 1
	out["errors"] = Array(bot.errors) if bot != null else []
	out["outcome"] = outcome
	out["winner_team"] = state.winner if outcome == "win" else -1
	out["end_reason"] = end_reason
	out["length_s"] = _r3(float(state.tick) / float(hz))
	out["ticks"] = state.tick
	out["hq_fell"] = hq_fell
	out["waves_spawned"] = [waves_seen[0].size(), waves_seen[1].size()]
	out["push"] = push
	out["contact"] = contact
	out["pairs"] = pairs
	out["structures_fell"] = fell
	out["kills"] = {"0": kills[0], "1": kills[1]}
	out["gold_offered"] = {"0": gold[0], "1": gold[1]}
	out["killed_by"] = killed_by
	out["alive_end"] = {"0": alive_end[0], "1": alive_end[1]}
	out["defender_stats"] = null if bot == null else {"team": def_team, "tank": defender, "deaths": d_deaths, "kills": d_kills,
			"alive_s": _r3(float(d_alive_ticks) / float(hz)), "errors": bot.errors.size()}
	return out


## The winner of a wave pairing from the living units of team 0's wave ([param alive0]) and team 1's wave ([param alive1]): the side with units left when the other
## wave is all dead (0 / 1), -1 = both all dead (a draw), null = undecided (both still alive, or a wave that never spawned: a count below 0).
static func pair_winner(alive0: int, alive1: int) -> Variant:
	if alive0 < 0 or alive1 < 0 or (alive0 > 0 and alive1 > 0):
		return null
	if alive0 == 0 and alive1 == 0:
		return -1
	return 1 if alive0 == 0 else 0


## The front of [param team] on lane [param lane] (index): metres past the lane's midpoint toward the enemy of its farthest living released wave vehicle, null = none.
static func _front(state: MatchState, team: int, lane: int) -> Variant:
	var best := -INF
	for u in state.units:
		if u.team == team and u.lane == lane and u.alive and u.released and not u.is_structure():
			best = maxf(best, u.path_s)
	if best == -INF:
		return null
	return _r1(best - (state.lane_paths[team][lane] as LanePath).length / 2.0)


## Wave numbers (ascending) of the living wave vehicles of [param team].
static func _waves_alive(state: MatchState, team: int) -> Array:
	var seen: Dictionary = {}
	for u in state.units:
		if u.team == team and u.alive and not u.is_structure():
			seen[u.wave] = true
	var out: Array = seen.keys()
	out.sort()
	return out


## One JSON line (keys sorted, no timing fields) for a [method run_one] result.
static func line(run: Dictionary) -> String:
	return JSON.stringify(run, "", true)


static func _r3(x: float) -> float:
	return snappedf(x, 0.001)


static func _r1(x: float) -> float:
	return snappedf(x, 0.1)


# ---- summary -------------------------------------------------------------------------------------------------------------------------------

## The run dictionaries of JSON [param lines] (lines that are not run objects are skipped).
static func parse_lines(lines: PackedStringArray) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for text in lines:
		if not text.strip_edges().begins_with("{"):
			continue
		var r: Variant = JSON.parse_string(text)
		if r is Dictionary and (r as Dictionary).has("sides") and (r as Dictionary).has("structures"):
			out.append(r)
	return out


## The summary of [param runs] (see the class doc for the line keys): `runs, map, waves, structures, roster, minutes, override, hq_open, range, level` (of the first line), `ends {outcome: n}, hq_fell {team: n}, errors, push_by_min {team0 / team1 / germany /
## allies: {minute: {n, mean, median}}}` (a sample at second t is in minute ceil(t / 60), fronts of all lanes pooled), `contact {n, mean, median, min, max, by_lane}`,
## `pairs {decided, draws, undecided, team0_wins, team1_wins, team0_share, team0_ci95, mirror_check, germany_wins, allies_wins, germany_share, germany_ci95, side_check, by_lane {lane id: the same keys without by_wave},
## by_wave {k: {t0, t1, draw, open}}}`, `front_pillbox {first_fall {team: {n, none, median, min, max}}, killer_wave {k: n}, falls_by_label {label: n}}`, `by_side {side:
## {waves_spawned, lost_by_kind, killed_by_kind, gold_on_offer_per_wave {kind: gold}, gold_on_offer_total_per_wave}}`, `kill_matrix`, `alive_end_mean {side: {kind: mean}}`,
## `defender` (when used).
static func summarise(runs: Array[Dictionary]) -> Dictionary:
	var s := {"runs": runs.size()}
	if runs.is_empty():
		return s
	var first := runs[0]
	s["map"] = first["map"]
	s["waves"] = first["waves"]
	s["structures"] = first["structures"]
	s["roster"] = first["roster"]
	s["minutes"] = first["minutes"]
	s["override"] = first.get("override")
	s["hq_open"] = first.get("hq_open", false)
	s["range"] = first.get("range", RangePresets.DEFAULT)
	s["level"] = first.get("level", "normal")
	var ends := {}
	var hq := {"0": 0, "1": 0}
	var errors := 0
	var length: Array[float] = []
	for r in runs:
		ends[str(r["outcome"])] = int(ends.get(str(r["outcome"]), 0)) + 1
		for f: Array in r.get("hq_fell", []):
			hq[str(int(f[0]))] = int(hq[str(int(f[0]))]) + 1
		if not (r.get("errors", []) as Array).is_empty():
			errors += 1
		length.append(float(r.get("length_s", 0.0)))
	s["ends"] = ends
	s["hq_fell"] = hq
	s["errors"] = errors
	s["length_s"] = MatchBatch.stats(length)
	s["push_by_min"] = _push_summary(runs)
	s["contact"] = _contact_summary(runs)
	s["pairs"] = _pairs_summary(runs)
	s["front_pillbox"] = _pillbox_summary(runs)
	s["by_side"] = _side_summary(runs)
	s["kill_matrix"] = _kill_matrix(runs)
	var def := _defender_summary(runs)
	if not def.is_empty():
		s["defender"] = def
	return s


static func _push_summary(runs: Array[Dictionary]) -> Dictionary:
	var buckets := {}   # series name -> minute -> Array[float]
	for r in runs:
		var sides: Array = r["sides"]
		for lane_id: String in r.get("push", {}):
			for sample: Array in r["push"][lane_id]:
				var minute := int(ceil(float(sample[0]) / 60.0))
				for team in 2:
					if sample[1 + team] == null:
						continue
					for name in ["team%d" % team, str(sides[team])]:
						if not buckets.has(name):
							buckets[name] = {}
						if not buckets[name].has(minute):
							buckets[name][minute] = [] as Array[float]
						(buckets[name][minute] as Array[float]).append(float(sample[1 + team]))
	var out := {}
	for name: String in buckets:
		var row := {}
		var minutes: Array = buckets[name].keys()
		minutes.sort()
		for minute: int in minutes:
			var st := MatchBatch.stats(buckets[name][minute])
			row[str(minute)] = {"n": st["n"], "mean": MatchBatch._r3(_mean(buckets[name][minute])), "median": st["median"]}
		out[name] = row
	return out


static func _contact_summary(runs: Array[Dictionary]) -> Dictionary:
	var all: Array[float] = []
	var by_lane := {}
	for r in runs:
		for lane_id: String in r.get("contact", {}):
			if r["contact"][lane_id] == null:
				continue
			all.append(float(r["contact"][lane_id]))
			if not by_lane.has(lane_id):
				by_lane[lane_id] = [] as Array[float]
			(by_lane[lane_id] as Array[float]).append(float(r["contact"][lane_id]))
	var out := MatchBatch.stats(all)
	if not all.is_empty():
		out["mean"] = MatchBatch._r3(_mean(all))
	var lanes := {}
	for lane_id: String in by_lane:
		var st := MatchBatch.stats(by_lane[lane_id])
		st["mean"] = MatchBatch._r3(_mean(by_lane[lane_id]))
		lanes[lane_id] = st
	out["by_lane"] = lanes
	return out


static func _pairs_summary(runs: Array[Dictionary]) -> Dictionary:
	var by_wave := {}
	var all: Array = []   # [winner (0 / 1 / -1 / null), sides] per pairing
	var per_lane := {}   # lane id -> the same
	for r in runs:
		for p: Array in r.get("pairs", []):
			var k := str(int(p[1]))
			if not by_wave.has(k):
				by_wave[k] = {"t0": 0, "t1": 0, "draw": 0, "open": 0}
			var row: Dictionary = by_wave[k]
			var key := "open" if p[2] == null else ("draw" if int(p[2]) < 0 else ("t0" if int(p[2]) == 0 else "t1"))
			row[key] = int(row[key]) + 1
			all.append([p[2], r["sides"]])
			if not per_lane.has(str(p[0])):
				per_lane[str(p[0])] = []
			per_lane[str(p[0])].append([p[2], r["sides"]])
	var out := _pair_block(all)
	out["by_wave"] = by_wave
	var lanes := {}
	var lane_ids: Array = per_lane.keys()
	lane_ids.sort()
	for lane_id: String in lane_ids:
		lanes[lane_id] = _pair_block(per_lane[lane_id])
	out["by_lane"] = lanes
	return out


## The counts, shares and verdicts of pairings [param entries] (`[winner, sides of the run]`): `decided, draws, undecided, team0_wins, team1_wins` and, with a decided
## pairing, `team0_share, team0_ci95, mirror_check` (+ `germany_wins, allies_wins, germany_share, germany_ci95, side_check` when the run's sides differ).
static func _pair_block(entries: Array) -> Dictionary:
	var t0 := 0
	var t1 := 0
	var draws := 0
	var undecided := 0
	var ger := 0
	var sides_differ := false
	for e: Array in entries:
		var sides: Array = e[1]
		if sides[0] != sides[1]:
			sides_differ = true
		if e[0] == null:
			undecided += 1
		elif int(e[0]) < 0:
			draws += 1
		else:
			if int(e[0]) == 0:
				t0 += 1
			else:
				t1 += 1
			if str(sides[int(e[0])]) == "germany":
				ger += 1
	var decided := t0 + t1
	var out := {"decided": decided, "draws": draws, "undecided": undecided, "team0_wins": t0, "team1_wins": t1}
	if decided > 0:
		var ci := DuelBatch.wilson(t0, decided)
		out["team0_share"] = MatchBatch._r3(float(t0) / float(decided))
		out["team0_ci95"] = [MatchBatch._r3(ci[0]), MatchBatch._r3(ci[1])]
		out["mirror_check"] = _verdict(ci)
		if sides_differ:
			var sci := DuelBatch.wilson(ger, decided)
			out["germany_wins"] = ger
			out["allies_wins"] = decided - ger
			out["germany_share"] = MatchBatch._r3(float(ger) / float(decided))
			out["germany_ci95"] = [MatchBatch._r3(sci[0]), MatchBatch._r3(sci[1])]
			out["side_check"] = _verdict(sci)
	return out


static func _verdict(ci: Array) -> String:
	return "PASS: 0.5 inside the CI" if float(ci[0]) <= 0.5 and float(ci[1]) >= 0.5 else "FAIL: 0.5 outside the CI"


static func _pillbox_summary(runs: Array[Dictionary]) -> Dictionary:
	var firsts: Array[Array] = [[], []]   # per team: first-fall time of a front pillbox in each run (null = none fell)
	var killer_wave := {}
	var by_label := {}
	var any := false
	for r in runs:
		var first_s: Array = [null, null]
		for f: Dictionary in r.get("structures_fell", []):
			by_label[str(f["label"])] = int(by_label.get(str(f["label"]), 0)) + 1
			if str(f["label"]) != FRONT_LABEL:
				continue
			any = true
			var team := int(f["team"])
			if first_s[team] == null:
				first_s[team] = float(f["s"])
				var kw := str(int(f["killer_wave"]))
				killer_wave[kw] = int(killer_wave.get(kw, 0)) + 1
		for team in 2:
			firsts[team].append(first_s[team])
	if not any and by_label.is_empty() and str(runs[0]["structures"]) == "off":
		return {}
	var out := {"falls_by_label": by_label, "killer_wave": killer_wave}
	var first := {}
	for team in 2:
		var times: Array[float] = []
		var none := 0
		for v: Variant in firsts[team]:
			if v == null:
				none += 1
			else:
				times.append(float(v))
		var st := MatchBatch.stats(times)
		st["none"] = none
		first["team%d" % team] = st
	out["first_fall"] = first
	return out


## Per side: waves spawned (summed over the runs' teams of that side), units lost / killed by kind, the gold the enemy could earn per wave by kind.
static func _side_summary(runs: Array[Dictionary]) -> Dictionary:
	var acc := {}   # side -> {waves, lost {kind: n}, gold {kind: g}}
	for r in runs:
		var sides: Array = r["sides"]
		for team in 2:
			var side := str(sides[team])
			if not acc.has(side):
				acc[side] = {"waves": 0, "lost": {}, "gold": {}, "killed": {}, "runs": 0}
			var a: Dictionary = acc[side]
			a["waves"] = int(a["waves"]) + int((r["waves_spawned"] as Array)[team])
			var lost: Dictionary = r["kills"][str(team)]
			for k: String in lost:
				a["lost"][k] = int(a["lost"].get(k, 0)) + int(lost[k])
			var offered: Dictionary = r["gold_offered"][str(team)]
			for k: String in offered:
				a["gold"][k] = int(a["gold"].get(k, 0)) + int(offered[k])
			var theirs: Dictionary = r["kills"][str(1 - team)]   # the enemy units this team's side destroyed
			for k: String in theirs:
				a["killed"][k] = int(a["killed"].get(k, 0)) + int(theirs[k])
	var out := {}
	for side: String in acc:
		var a: Dictionary = acc[side]
		var waves := maxi(int(a["waves"]), 1)
		var per_wave := {}
		var total := 0.0
		for k: String in a["gold"]:
			per_wave[k] = MatchBatch._r3(float(a["gold"][k]) / float(waves))
			total += float(a["gold"][k]) / float(waves)
		out[side] = {"waves_spawned": int(a["waves"]), "lost_by_kind": a["lost"], "killed_by_kind": a["killed"],
				"gold_on_offer_per_wave": per_wave, "gold_on_offer_total_per_wave": MatchBatch._r3(total)}
	return out


static func _kill_matrix(runs: Array[Dictionary]) -> Dictionary:
	var out := {}
	for r in runs:
		for victim: String in r.get("killed_by", {}):
			if not out.has(victim):
				out[victim] = {}
			for killer: String in r["killed_by"][victim]:
				out[victim][killer] = int(out[victim].get(killer, 0)) + int(r["killed_by"][victim][killer])
	return out


static func _defender_summary(runs: Array[Dictionary]) -> Dictionary:
	var n := 0
	var deaths := 0
	var kills := {}
	var alive := 0.0
	var length := 0.0
	for r in runs:
		if r.get("defender_stats") == null:
			continue
		var d: Dictionary = r["defender_stats"]
		n += 1
		deaths += int(d["deaths"])
		alive += float(d["alive_s"])
		length += float(r["length_s"])
		for k: String in d["kills"]:
			kills[k] = int(kills.get(k, 0)) + int(d["kills"][k])
	if n == 0:
		return {}
	return {"tank": str(runs[0]["defender"]), "runs": n, "deaths": deaths, "deaths_per_run": MatchBatch._r3(float(deaths) / float(n)),
			"kills_by_kind": kills, "alive_share": MatchBatch._r3(alive / maxf(length, 0.001)), "alive_s_mean": MatchBatch._r3(alive / float(n))}


static func _mean(values: Array[float]) -> float:
	var sum := 0.0
	for v in values:
		sum += v
	return sum / float(maxi(values.size(), 1))


## The summary text of a [method summarise] dictionary.
static func summary_lines(s: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	out.append("waves batch: %d runs on %s, waves %s, structures %s, roster %s, %s min, range %s" % [int(s["runs"]), s["map"], s["waves"], s["structures"], s["roster"], str(s["minutes"]), str(s.get("range", "short"))])
	var ov: Variant = s.get("override")
	out.append("  override: %s; hq open: %s; defender level: %s" % [("none" if ov == null else "%s (hash %s)" % [("flags only" if str((ov as Dictionary)["path"]) == "" else str((ov as Dictionary)["path"])), (ov as Dictionary)["hash"]]), str(s.get("hq_open", false)), str(s.get("level", "normal"))])
	out.append("ends: %s; HQ fell: team 0 %d, team 1 %d; runs with errors: %d; length %s s" % [_kv(s["ends"]), int(s["hq_fell"]["0"]), int(s["hq_fell"]["1"]), int(s["errors"]), _med(s["length_s"])])
	out.append("push (m past the lane midpoint toward the enemy, mean / median per minute; samples every %d s):" % SAMPLE_S)
	for name: String in s["push_by_min"]:
		var parts := PackedStringArray()
		for minute: String in s["push_by_min"][name]:
			var c: Dictionary = s["push_by_min"][name][minute]
			parts.append("%s: %.0f/%.0f" % [minute, float(c["mean"]), float(c["median"])])
		out.append("  %-8s %s" % [name, "  ".join(parts)])
	var c: Dictionary = s["contact"]
	if int(c.get("n", 0)) > 0:
		out.append("final contact point (m from the lane centre, + = toward team 1's HQ): n %d, mean %.1f, median %.1f, min %.1f, max %.1f" % [int(c["n"]), float(c["mean"]), float(c["median"]), float(c["min"]), float(c["max"])])
		for lane_id: String in c["by_lane"]:
			out.append("  %s: n %d, mean %.1f, median %.1f" % [lane_id, int(c["by_lane"][lane_id]["n"]), float(c["by_lane"][lane_id]["mean"]), float(c["by_lane"][lane_id]["median"])])
	else:
		out.append("final contact point: the fronts never met")
	var p: Dictionary = s["pairs"]
	out.append("wave pairings: %d decided, %d draws, %d undecided at the time-out" % [int(p["decided"]), int(p["draws"]), int(p["undecided"])])
	if p.has("team0_share"):
		var mirror_roster := str(s["roster"]) == "mirror"
		out.append("  team 0 wins %d / team 1 wins %d: team 0 share %.1f %% (95 %% CI %.1f-%.1f); mirror check%s: %s" % [int(p["team0_wins"]), int(p["team1_wins"]),
				100.0 * float(p["team0_share"]), 100.0 * float(p["team0_ci95"][0]), 100.0 * float(p["team0_ci95"][1]),
				"" if mirror_roster else " (informational: the roster is not a mirror)", p["mirror_check"]])
	if p.has("germany_share"):
		out.append("  germany wins %d / allies wins %d: germany share %.1f %% (95 %% CI %.1f-%.1f); side check: %s" % [int(p["germany_wins"]), int(p["allies_wins"]),
				100.0 * float(p["germany_share"]), 100.0 * float(p["germany_ci95"][0]), 100.0 * float(p["germany_ci95"][1]), p["side_check"]])
	var by_lane: Dictionary = p.get("by_lane", {})
	for lane_id: String in by_lane:
		var lp: Dictionary = by_lane[lane_id]
		var line := "  %s: %d decided, %d draws" % [lane_id, int(lp["decided"]), int(lp["draws"])]
		if lp.has("team0_share"):
			line += "; team 0 %d-%d: share %.1f %% (CI %.1f-%.1f) %s" % [int(lp["team0_wins"]), int(lp["team1_wins"]), 100.0 * float(lp["team0_share"]),
					100.0 * float(lp["team0_ci95"][0]), 100.0 * float(lp["team0_ci95"][1]), str(lp["mirror_check"]).get_slice(":", 0)]
		if lp.has("germany_share"):
			line += "; germany %.1f %% (CI %.1f-%.1f) %s" % [100.0 * float(lp["germany_share"]), 100.0 * float(lp["germany_ci95"][0]), 100.0 * float(lp["germany_ci95"][1]), str(lp["side_check"]).get_slice(":", 0)]
		if c.get("by_lane", {}).has(lane_id):
			line += "; contact mean %.1f m" % float(c["by_lane"][lane_id]["mean"])
		out.append(line)
	var waves: Array = (p["by_wave"] as Dictionary).keys()
	waves.sort_custom(func(a: String, b: String) -> bool: return int(a) < int(b))
	var rows := PackedStringArray()
	for k: String in waves.slice(0, 12):
		var w: Dictionary = p["by_wave"][k]
		rows.append("w%d %d-%d-%d" % [int(k) + 1, int(w["t0"]), int(w["t1"]), int(w["draw"])])
	if not rows.is_empty():
		out.append("  by wave (team 0 - team 1 - draw): " + "  ".join(rows))
	if s.has("front_pillbox") and not (s["front_pillbox"] as Dictionary).is_empty():
		var f: Dictionary = s["front_pillbox"]
		out.append("structures destroyed by label: %s" % _kv(f["falls_by_label"]))
		for team in 2:
			var st: Dictionary = f["first_fall"]["team%d" % team]
			if int(st["n"]) > 0:
				out.append("  first front pillbox of team %d falls: median %.0f s (min %.0f, max %.0f), in %d of the runs; none fell in %d" % [team, float(st["median"]), float(st["min"]), float(st["max"]), int(st["n"]), int(st["none"])])
			else:
				out.append("  first front pillbox of team %d: never fell (%d runs)" % [team, int(st["none"])])
		out.append("  wave of the unit that made the first fall (0-based wave: runs): %s" % _kv(f["killer_wave"]))
	for side: String in s["by_side"]:
		var b: Dictionary = s["by_side"][side]
		out.append("%s: %d waves spawned; gold on offer per wave %.0f (%s); units lost %s; enemy units killed %s" % [side, int(b["waves_spawned"]),
				float(b["gold_on_offer_total_per_wave"]), _kv(b["gold_on_offer_per_wave"]), _kv(b["lost_by_kind"]), _kv(b["killed_by_kind"])])
	var km: Dictionary = s["kill_matrix"]
	for victim: String in km:
		out.append("  %s killed by: %s" % [victim, _kv(km[victim])])
	if s.has("defender"):
		var d: Dictionary = s["defender"]
		out.append("defender %s: %d deaths in %d runs (%.2f per run), alive %.0f %% of the time (%.0f s per run), kills %s" % [d["tank"], int(d["deaths"]), int(d["runs"]),
				float(d["deaths_per_run"]), 100.0 * float(d["alive_share"]), float(d["alive_s_mean"]), _kv(d["kills_by_kind"])])
	return out


static func _kv(d: Dictionary) -> String:
	if d.is_empty():
		return "-"
	var keys: Array = d.keys()
	keys.sort()
	var parts := PackedStringArray()
	for k: Variant in keys:
		parts.append("%s %s" % [str(k), str(d[k])])
	return ", ".join(parts)


static func _med(st: Dictionary) -> String:
	return "-" if int(st.get("n", 0)) == 0 else "median %.0f (min %.0f, max %.0f)" % [float(st["median"]), float(st["min"]), float(st["max"])]

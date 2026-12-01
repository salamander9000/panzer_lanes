class_name MatchBatch
extends RefCounted
## The pure part of `tools/batch.sh match` (design/specs/ai_and_balance.md "Match metrics", progression.md "Batch metrics"): runs one bot-vs-bot
## NvN match ([MatchBot] on every seat), turns it into a JSON-able result dictionary and builds the summary from many results.
## No clock, no output: `tools/batch.gd` does the printing, the files, the processes and the wall-time perf numbers. No rules here: every number
## comes from the event log and the state of the sim.
##
## Options (dictionary): `map` (default `lanes_01`), `per_team` (N of NvN, default 5), `roster` (`sides`: germany vs allies; `mirror`: both
## teams the same side, `mirror_side` germany by default), `seed` (run i uses `seed + i`), `level_a` / `level_b` (`easy|normal|hard`; **a** = the
## first side of the roster, germany in `sides`; in `mirror` a is the group that plays team 0 in the even runs), `minutes` (time-out), `swap`
## (true: odd runs put group a on team 1 and group b on team 0, because the map is not symmetric), `abilities` (bots use Q / E, default true),
## `waves` (`normal` | `light` | `off`, ADR 0045; default `normal`), `range` (the range preset, default `short`).
##
## Result keys (all about one run; sorted by the JSON writer): `run, seed, map, bots, roster, swapped, a_team, sides [side of team 0, 1],
## levels [level of team 0, 1], abilities, minutes, outcome` (`win` / `draw` = both HQs fell in the same tick / `timeout`), `winner_team`
## (-1 none), `winner_side`, `end_reason` (`hq_destroyed` / `timeout`), `length_s`, `ticks`, `hq_hp_by_min` (per team, HP at every whole minute),
## `waves` / `range` (the options, ADR 0045), `first_shot_s` (the first shot of any tank), `first_tank_hit_s` (the first hit of a tank on an enemy tank), `first_unit_hit_s`
## (the first hit of a tank on a wave vehicle; all null = none), `hq_destroyed_s` (per team, null = stood), `captures` (`[[s, depot, team], ...]`), `first_capture_s`, `depot_hold_s` (per team, summed over depots),
## `gold_lead_8min` (team 0's gold earned minus team 1's at minute 8, null when the match ended before), `seats` and `teams` (see below).
## Per seat (index = seat = tank id): `team, side, role, lane, tank_start, tank_end, tier_end, crew_level, earned_by_min` (gold earned so far at every
## whole minute: gold now + gold spent so far - start gold; passive income is silent, so earned = total beyond the `gold` events), `earned_end,
## gold_end, gold_reasons {wave, bounty, assist, depot, passive}, tanks_bought [[s, tank, tier]], tier_up_s {tier: first s of a bought tank of that
## tier}, upgrades [[s, kind, id]], items [[s, id]], kills` (enemy tanks), `deaths, assists, unit_kills, structure_kills, team_kills,
## deaths_to_units, damage_dealt` (on enemy tanks), `damage_units` (on wave units and structures), `shots, hits, mode_shares {mode: share of ticks},
## stuck, shop_sent, shop_refused, shop_refused_reasons, bot_errors`. Per team: `kills_by_family`, `deaths_by_family` (family active at the time of
## the kill / death), `ttk_s` (every tank death: from the first damaging hit of that life to the death), `waves_alive_by_min` (living wave vehicles at
## every whole minute), `wave_units_destroyed` (enemy wave vehicles this team destroyed), `wave_units_lost`, `structures_lost`,
## `gold {wave, bounty, assist, depot, passive, total}` (earned by its tanks).

const DEFAULT_MAP_ID := "lanes_01"
const DEFAULT_PER_TEAM := 5
const GOLD_REASONS: Array[String] = ["wave", "bounty", "assist", "depot"]
## The minute the snowball metric reads the gold lead at.
const SNOWBALL_MIN := 8
## Minutes the summary reports the gold earned at.
const EARNED_MINUTES: Array[int] = [5, 10, 15]
## Lead buckets of the snowball table (lead in % of what the trailing team earned): lower edges.
const LEAD_EDGES: Array[float] = [0.0, 5.0, 10.0, 20.0]
## Every mode a [MatchBot] reports (`mode_shares` sum to 1 over them).
const MODES: Array[String] = ["advance", "fight", "units", "capture", "assault", "defend", "recall", "heal", "shop", "trip", "dead"]
## Match length cap (minutes) when `--minutes` is not given: the one source (`tools/batch.gd` reads it too).
const DEFAULT_MINUTES := 30.0


## Problems with the options against [param db] (unknown map / level, a map without match support, too many seats); empty = fine.
static func check(db: DataDB, opts: Dictionary) -> PackedStringArray:
	var errs := PackedStringArray()
	if not db.has_rules("sim"):
		errs.append("no rules/sim.json loaded")
		return errs
	var per_team := int(opts.get("per_team", DEFAULT_PER_TEAM))
	if per_team < 1:
		errs.append("--bots needs at least 1 tank per team")
		return errs
	var setup := _setup(db, opts, false)
	var sides := _sides(opts, false)
	for team in 2:
		if MatchSeats.tier0_families(db, sides[team]).is_empty():
			errs.append("no tier 0 tank of side '%s' to start in" % sides[team])
	if errs.is_empty():
		errs = Match.check_setup(db, setup)
	var tick_hz := int(db.rules("sim")["tick_hz"])
	for key: String in ["level_a", "level_b"]:
		var p := BotProfile.from_dict(db.ai("difficulty"), str(opts.get(key, "normal")), tick_hz)
		if not p.valid:
			errs.append_array(p.errors)
	return errs


## Runs match number [param run_index] (0-based, global: seed and swap follow it) and returns its result dictionary (see the class doc).
static func run_one(db: DataDB, opts: Dictionary, run_index: int) -> Dictionary:
	var swapped: bool = bool(opts.get("swap", true)) and run_index % 2 == 1
	var run_seed := int(opts.get("seed", 1)) + run_index
	var per_team := int(opts.get("per_team", DEFAULT_PER_TEAM))
	var a_team := 1 if swapped else 0
	var sides := _sides(opts, swapped)
	var levels: Array[String] = ["", ""]
	levels[a_team] = str(opts.get("level_a", opts.get("level", "normal")))
	levels[1 - a_team] = str(opts.get("level_b", opts.get("level", "normal")))
	var use_abilities := bool(opts.get("abilities", true))
	var setup := _setup(db, opts, swapped)
	setup.abilities_enabled = use_abilities
	var m := Match.new(db, setup, run_seed, false)
	var state := m.state
	var tick_hz := m.rules.tick_hz
	var minute_ticks := 60 * tick_hz
	var max_ticks := roundi(float(opts.get("minutes", DEFAULT_MINUTES)) * float(minute_ticks))
	var n := state.tanks.size()
	var bots: Array[MatchBot] = []
	for seat in n:
		bots.append(MatchBot.new(db, m, seat, levels[state.tanks[seat].team], use_abilities))
	var start_gold := state.economy.start_gold if state.economy != null else 0

	var seats: Array[Dictionary] = []
	var spent: Array[int] = []
	var first_hit: Array[int] = []
	for seat in n:
		seats.append(_new_seat())
		spent.append(0)
		first_hit.append(-1)
	var teams: Array[Dictionary] = [_new_team(), _new_team()]
	var hq_hp_by_min: Array = [[], []]
	var hq_destroyed_s: Array = [null, null]
	var captures: Array = []
	var depot_owner: Dictionary = {}   # depot id -> [owner, since tick]
	for d in state.depots:
		depot_owner[d.id] = [d.owner, 0]
	var hold_ticks: Array[int] = [0, 0]
	var first_shot_tick := -1        # first contact (ADR 0045): the first shot of any tank, the first hit of a tank on an enemy tank, on a wave vehicle
	var first_tank_hit_tick := -1
	var first_unit_hit_tick := -1
	var end_reason := "timeout"
	var outcome := "timeout"

	while state.tick < max_ticks and state.winner < 0:
		var cmds := {}
		for seat in n:
			cmds[seat] = bots[seat].command_for_tick(m)
		var events := m.step(cmds)
		for e in events:
			var d := e.data
			var t_s := _r3(float(e.tick) / float(tick_hz))
			match e.type:
				&"shot_fired":
					_bump(seats[int(d["tank"])], "shots")
					if first_shot_tick < 0:
						first_shot_tick = e.tick
				&"shell_hit":
					var owner := int(d["owner"])
					var target := int(d["target"])
					var damage := int(d["damage"])
					if target >= 0:
						if damage > 0 and first_hit[target] < 0:
							first_hit[target] = e.tick
						if owner >= 0 and state.tanks[owner].team != state.tanks[target].team:
							if first_tank_hit_tick < 0:
								first_tank_hit_tick = e.tick
							_bump(seats[owner], "hits")
							seats[owner]["damage_dealt"] = int(seats[owner]["damage_dealt"]) + damage
					elif owner >= 0:
						seats[owner]["damage_units"] = int(seats[owner]["damage_units"]) + damage
						var hit_unit := state.unit(int(d.get("unit", -1)))
						if first_unit_hit_tick < 0 and hit_unit != null and not hit_unit.is_structure():
							first_unit_hit_tick = e.tick
				&"tank_destroyed":
					var victim := int(d["tank"])
					var by := int(d["by"])
					var vt := state.tanks[victim]
					_bump(seats[victim], "deaths")
					_count(teams[vt.team]["deaths_by_family"], vt.tank_id)
					if d.has("by_unit"):
						_bump(seats[victim], "deaths_to_units")
					if by >= 0:
						var kt := state.tanks[by]
						if kt.team != vt.team:
							_bump(seats[by], "kills")
							_count(teams[kt.team]["kills_by_family"], kt.tank_id)
						else:
							_bump(seats[by], "team_kills")
					if first_hit[victim] >= 0:
						(teams[vt.team]["ttk_s"] as Array).append(_r3(float(e.tick - first_hit[victim]) / float(tick_hz)))
					first_hit[victim] = -1
				&"respawn":
					first_hit[int(d["tank"])] = -1
				&"bounty":
					for a: Variant in d["assists"]:
						_bump(seats[int(a)], "assists")
				&"gold":
					var reasons: Dictionary = seats[int(d["tank"])]["gold_reasons"]
					var reason := str(d["reason"])
					reasons[reason] = int(reasons.get(reason, 0)) + int(d["amount"])
				&"bought":
					var tank := int(d["tank"])
					spent[tank] += int(d["price"])
					match str(d["action"]):
						"buy_tank":
							var tier := int(db.tank(str(d["id"])).get("tier", 0))
							(seats[tank]["tanks_bought"] as Array).append([t_s, str(d["id"]), tier])
							var ups: Dictionary = seats[tank]["tier_up_s"]
							if tier > 0 and not ups.has(str(tier)):
								ups[str(tier)] = t_s
						"buy_upgrade":
							(seats[tank]["upgrades"] as Array).append([t_s, str(d["kind"]), str(d["id"])])
						"buy_item":
							(seats[tank]["items"] as Array).append([t_s, str(d["id"])])
				&"shop_refused":
					var s: Dictionary = seats[int(d["tank"])]
					_bump(s, "shop_refused")
					_count(s["shop_refused_reasons"], str(d["reason"]))
				&"unit_destroyed":
					var ut := int(d["team"])
					var killer := int(d["killer_tank"])
					if bool(d["structure"]):
						teams[ut]["structures_lost"] = int(teams[ut]["structures_lost"]) + 1
						if killer >= 0:
							_bump(seats[killer], "structure_kills")
					else:
						teams[ut]["wave_units_lost"] = int(teams[ut]["wave_units_lost"]) + 1
						teams[1 - ut]["wave_units_destroyed"] = int(teams[1 - ut]["wave_units_destroyed"]) + 1
						if killer >= 0:
							_bump(seats[killer], "unit_kills")
				&"hq_destroyed":
					hq_destroyed_s[int(d["team"])] = t_s
				&"captured":
					captures.append([t_s, str(d["depot"]), int(d["team"])])
					var prev: Array = depot_owner[str(d["depot"])]
					if int(prev[0]) >= 0:
						hold_ticks[int(prev[0])] += e.tick - int(prev[1])
					depot_owner[str(d["depot"])] = [int(d["team"]), e.tick]
				&"match_ended":
					end_reason = str(d["reason"])
					outcome = "draw" if bool(d["draw"]) else "win"
		if state.tick % minute_ticks == 0:
			for seat in n:
				(seats[seat]["earned_by_min"] as Array).append(_earned(state.tanks[seat], spent[seat], start_gold))
			for team in 2:
				var hq := state.hq_of(team)
				(hq_hp_by_min[team] as Array).append(hq.hp if hq != null else 0)
				(teams[team]["waves_alive_by_min"] as Array).append(_waves_alive(state, team))
	for id: String in depot_owner:
		var cur: Array = depot_owner[id]
		if int(cur[0]) >= 0:
			hold_ticks[int(cur[0])] += state.tick - int(cur[1])

	var winner_team := -1
	if outcome == "win":
		winner_team = state.winner
	var out := {
		"run": run_index, "seed": run_seed, "map": str(opts.get("map", DEFAULT_MAP_ID)), "bots": "%dv%d" % [per_team, per_team],
		"roster": str(opts.get("roster", "sides")), "swapped": swapped, "a_team": a_team, "sides": sides, "levels": levels,
		"abilities": use_abilities, "minutes": float(opts.get("minutes", DEFAULT_MINUTES)),
		"outcome": outcome, "winner_team": winner_team, "winner_side": sides[winner_team] if winner_team >= 0 else "",
		"end_reason": end_reason, "length_s": _r3(float(state.tick) / float(tick_hz)), "ticks": state.tick,
		"hq_hp_by_min": hq_hp_by_min, "hq_destroyed_s": hq_destroyed_s, "captures": captures,
		"first_capture_s": captures[0][0] if not captures.is_empty() else null,
		"waves": str(opts.get("waves", "normal")), "range": str(opts.get("range", RangePresets.DEFAULT)),
		"first_shot_s": _r3(float(first_shot_tick) / float(tick_hz)) if first_shot_tick >= 0 else null,
		"first_tank_hit_s": _r3(float(first_tank_hit_tick) / float(tick_hz)) if first_tank_hit_tick >= 0 else null,
		"first_unit_hit_s": _r3(float(first_unit_hit_tick) / float(tick_hz)) if first_unit_hit_tick >= 0 else null,
		"depot_hold_s": [_r3(float(hold_ticks[0]) / float(tick_hz)), _r3(float(hold_ticks[1]) / float(tick_hz))],
	}
	var team_earned: Array[int] = [0, 0]
	var team_at_lead: Array[int] = [0, 0]
	for seat in n:
		var t := state.tanks[seat]
		var bot := bots[seat]
		var s := seats[seat]
		var earned_end := _earned(t, spent[seat], start_gold)
		var reasons: Dictionary = s["gold_reasons"]
		var evented := 0
		for r in GOLD_REASONS:
			reasons[r] = int(reasons.get(r, 0))
			evented += int(reasons[r])
		reasons["passive"] = earned_end - evented
		var total_ticks := 0
		for k: Variant in bot.mode_ticks:
			total_ticks += int(bot.mode_ticks[k])
		var shares := {}
		for mode in MODES:
			shares[mode] = _r3(float(int(bot.mode_ticks.get(StringName(mode), 0))) / float(maxi(total_ticks, 1)))
		s["mode_shares"] = shares
		s["team"] = t.team
		s["side"] = sides[t.team]
		s["role"] = bot.role
		s["lane"] = bot.lane
		s["tank_start"] = str(setup.seats[seat]["tank_id"])
		s["tank_end"] = t.tank_id
		s["tier_end"] = t.def.tier
		s["crew_level"] = t.crew.level
		s["earned_end"] = earned_end
		s["gold_end"] = t.econ.gold if t.econ != null else 0
		s["stuck"] = bot.duel.stuck_events() if bot.duel != null else 0
		s["shop_sent"] = bot.shop_sent
		s["bot_errors"] = bot.errors.size()
		team_earned[t.team] += earned_end
		var by_min: Array = s["earned_by_min"]
		if by_min.size() >= SNOWBALL_MIN:
			team_at_lead[t.team] += int(by_min[SNOWBALL_MIN - 1])
		for r in GOLD_REASONS:
			var g: Dictionary = teams[t.team]["gold"]
			g[r] = int(g.get(r, 0)) + int(reasons[r])
		var tg: Dictionary = teams[t.team]["gold"]
		tg["passive"] = int(tg.get("passive", 0)) + int(reasons["passive"])
		tg["total"] = int(tg.get("total", 0)) + earned_end
	for team in 2:
		var tm: Dictionary = teams[team]
		var g: Dictionary = tm["gold"]
		for r: String in ["wave", "bounty", "assist", "depot", "passive", "total"]:
			g[r] = int(g.get(r, 0))
	out["seats"] = seats
	out["teams"] = teams
	out["gold_lead_8min"] = (team_at_lead[0] - team_at_lead[1]) if state.tick >= SNOWBALL_MIN * minute_ticks else null
	return out


## One JSON line (keys sorted, no timing fields) for a [method run_one] result.
static func line(run: Dictionary) -> String:
	return JSON.stringify(run, "", true)


## The sides of teams 0 / 1 for a run.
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


static func _setup(db: DataDB, opts: Dictionary, swapped: bool) -> MatchSetup:
	var setup := MatchSeats.make_setup(db, str(opts.get("map", DEFAULT_MAP_ID)), int(opts.get("per_team", DEFAULT_PER_TEAM)),
		_sides(opts, swapped), {}, "hq")
	setup.waves = str(opts.get("waves", "normal"))   # ADR 0045: off | light | normal (`--waves`)
	setup.range_preset = str(opts.get("range", RangePresets.DEFAULT))
	return setup


static func _new_seat() -> Dictionary:
	return {
		"kills": 0, "deaths": 0, "assists": 0, "unit_kills": 0, "structure_kills": 0, "team_kills": 0, "deaths_to_units": 0,
		"damage_dealt": 0, "damage_units": 0, "shots": 0, "hits": 0, "shop_refused": 0, "shop_refused_reasons": {},
		"gold_reasons": {}, "earned_by_min": [], "tanks_bought": [], "tier_up_s": {}, "upgrades": [], "items": [],
	}


static func _new_team() -> Dictionary:
	return {
		"kills_by_family": {}, "deaths_by_family": {}, "ttk_s": [], "waves_alive_by_min": [], "wave_units_destroyed": 0,
		"wave_units_lost": 0, "structures_lost": 0, "gold": {},
	}


static func _earned(t: TankState, spent: int, start_gold: int) -> int:
	return (t.econ.gold if t.econ != null else 0) + spent - start_gold


static func _waves_alive(state: MatchState, team: int) -> int:
	var n := 0
	for u in state.units:
		if u.team == team and not u.is_structure() and u.is_active():
			n += 1
	return n


static func _bump(d: Dictionary, key: String) -> void:
	d[key] = int(d.get(key, 0)) + 1


static func _count(d: Dictionary, key: String) -> void:
	d[key] = int(d.get(key, 0)) + 1


static func _r3(x: float) -> float:
	return snappedf(x, 0.001)


# --- summary ---------------------------------------------------------------------------------------------------------

## The summary of [param runs] (result dictionaries, or the same read back from JSON lines: numbers may then be floats) as one dictionary
## (written to `<name>.summary.json`; [method summary_lines] prints it). No timing: `tools/batch.gd` adds `perf`.
static func summarise(runs: Array[Dictionary]) -> Dictionary:
	var n := runs.size()
	var out := {"runs": n}
	if n == 0:
		return out
	var first := runs[0]
	out["map"] = str(first.get("map", ""))
	out["bots"] = str(first.get("bots", ""))
	out["roster"] = str(first.get("roster", ""))
	out["levels"] = first.get("levels", [])
	out["minutes"] = float(first.get("minutes", 0.0))
	out["abilities"] = bool(first.get("abilities", true))
	var team_wins := [0, 0]
	var side_wins := {}
	var group_wins := {"a": 0, "b": 0}
	var draws := 0
	var timeouts := 0
	var reasons := {}
	var lengths: Array[float] = []
	var first_caps: Array[float] = []
	var first_shots: Array[float] = []
	var first_tank_hits: Array[float] = []
	var first_unit_hits: Array[float] = []
	var hq_kills: Array[float] = []
	var hold := [0.0, 0.0]
	var earned_at := {}      # minute -> role -> Array[float]
	var tier_ups := {}       # "team0" / "side:x" -> tier -> Array[float]
	var tier_seats := {}     # group -> seats counted
	var bought_role := {}    # role -> family -> n
	var bought_family := {}
	var kills_f := {}
	var deaths_f := {}
	var ttks: Array[float] = []
	var waves_sum := {}      # "team0" -> Array[float sum], count by minute
	var waves_n := {}
	var modes := {}          # role -> mode -> sum
	var role_seats := {}     # role -> seats
	var stuck := 0
	var refused := 0
	var shop_sent := 0
	var bot_errors := 0
	var gold_sum := {"wave": 0, "bounty": 0, "assist": 0, "depot": 0, "passive": 0, "total": 0}
	var kills_total := 0
	var units_destroyed := 0
	var snow: Array[Dictionary] = []
	for i in LEAD_EDGES.size():
		snow.append({"min_pct": LEAD_EDGES[i], "runs": 0, "leader_won": 0, "trailer_won": 0, "undecided": 0})
	var snow_runs := 0
	var snow_leader_won := 0
	var snow_decided := 0
	var total_ticks := 0
	for r in runs:
		total_ticks += int(r.get("ticks", 0))
		var outcome := str(r.get("outcome", ""))
		var sides: Array = r.get("sides", ["", ""])
		var a_team := int(r.get("a_team", 0))
		if outcome == "win":
			var w := int(r["winner_team"])
			team_wins[w] = int(team_wins[w]) + 1
			side_wins[str(sides[w])] = int(side_wins.get(str(sides[w]), 0)) + 1
			group_wins["a" if w == a_team else "b"] = int(group_wins["a" if w == a_team else "b"]) + 1
		elif outcome == "draw":
			draws += 1
		else:
			timeouts += 1
		reasons[str(r.get("end_reason", ""))] = int(reasons.get(str(r.get("end_reason", "")), 0)) + 1
		lengths.append(float(r.get("length_s", 0.0)))
		if r.get("first_capture_s") != null:
			first_caps.append(float(r["first_capture_s"]))
		if r.get("first_shot_s") != null:
			first_shots.append(float(r["first_shot_s"]))
		if r.get("first_tank_hit_s") != null:
			first_tank_hits.append(float(r["first_tank_hit_s"]))
		if r.get("first_unit_hit_s") != null:
			first_unit_hits.append(float(r["first_unit_hit_s"]))
		for kill_s: Variant in r.get("hq_destroyed_s", [null, null]):
			if kill_s != null:
				hq_kills.append(float(kill_s))
		for team in 2:
			hold[team] = float(hold[team]) + float((r.get("depot_hold_s", [0, 0]) as Array)[team])
		for seat: Dictionary in r.get("seats", []):
			var role := str(seat.get("role", ""))
			if role == "":
				role = "-"
			role_seats[role] = int(role_seats.get(role, 0)) + 1
			var by_min: Array = seat.get("earned_by_min", [])
			for minute in EARNED_MINUTES:
				if by_min.size() >= minute:
					var key := str(minute)
					var per_role: Dictionary = earned_at.get(key, {})
					for rk: String in ["all", role]:
						var arr: Array = per_role.get(rk, [])
						arr.append(float(by_min[minute - 1]))
						per_role[rk] = arr
					earned_at[key] = per_role
			var team := int(seat.get("team", 0))
			for group: String in ["team%d" % team, "side:%s" % str(seat.get("side", ""))]:
				tier_seats[group] = int(tier_seats.get(group, 0)) + 1
				var per_tier: Dictionary = tier_ups.get(group, {})
				var ups: Dictionary = seat.get("tier_up_s", {})
				for tier: String in ups:
					var arr: Array = per_tier.get(tier, [])
					arr.append(float(ups[tier]))
					per_tier[tier] = arr
				tier_ups[group] = per_tier
			for b: Array in seat.get("tanks_bought", []):
				var fam := str(b[1])
				var rr: Dictionary = bought_role.get(role, {})
				rr[fam] = int(rr.get(fam, 0)) + 1
				bought_role[role] = rr
				bought_family[fam] = int(bought_family.get(fam, 0)) + 1
			var shares: Dictionary = seat.get("mode_shares", {})
			var per_mode: Dictionary = modes.get(role, {})
			for mode: String in shares:
				per_mode[mode] = float(per_mode.get(mode, 0.0)) + float(shares[mode])
			modes[role] = per_mode
			stuck += int(seat.get("stuck", 0))
			refused += int(seat.get("shop_refused", 0))
			shop_sent += int(seat.get("shop_sent", 0))
			bot_errors += int(seat.get("bot_errors", 0))
			kills_total += int(seat.get("kills", 0))
			units_destroyed += int(seat.get("unit_kills", 0))
		var team_tm: Array = r.get("teams", [])
		for team in team_tm.size():
			var tm: Dictionary = team_tm[team]
			for f: String in tm.get("kills_by_family", {}):
				kills_f[f] = int(kills_f.get(f, 0)) + int(tm["kills_by_family"][f])
			for f: String in tm.get("deaths_by_family", {}):
				deaths_f[f] = int(deaths_f.get(f, 0)) + int(tm["deaths_by_family"][f])
			for v: Variant in tm.get("ttk_s", []):
				ttks.append(float(v))
			var wave: Array = tm.get("waves_alive_by_min", [])
			for key: String in ["team%d" % team, "side:%s" % str(sides[team])]:
				var sums: Array = waves_sum.get(key, [])
				var counts: Array = waves_n.get(key, [])
				for minute in wave.size():
					if sums.size() <= minute:
						sums.append(0.0)
						counts.append(0)
					sums[minute] = float(sums[minute]) + float(wave[minute])
					counts[minute] = int(counts[minute]) + 1
				waves_sum[key] = sums
				waves_n[key] = counts
			var g: Dictionary = tm.get("gold", {})
			for k: String in gold_sum:
				gold_sum[k] = int(gold_sum[k]) + int(g.get(k, 0))
		if r.get("gold_lead_8min") != null:
			var lead := float(r["gold_lead_8min"])
			var earned := [0.0, 0.0]
			for seat: Dictionary in r.get("seats", []):
				var by_min: Array = seat.get("earned_by_min", [])
				if by_min.size() >= SNOWBALL_MIN:
					earned[int(seat["team"])] = float(earned[int(seat["team"])]) + float(by_min[SNOWBALL_MIN - 1])
			var leader := 0 if lead > 0.0 else (1 if lead < 0.0 else -1)
			if leader >= 0:
				var trail := maxf(float(earned[1 - leader]), 1.0)
				var pct := 100.0 * absf(lead) / trail
				var bucket := 0
				for j in LEAD_EDGES.size():
					if pct >= LEAD_EDGES[j]:
						bucket = j
				var row := snow[bucket]
				row["runs"] = int(row["runs"]) + 1
				snow_runs += 1
				if outcome == "win":
					snow_decided += 1
					if int(r["winner_team"]) == leader:
						row["leader_won"] = int(row["leader_won"]) + 1
						snow_leader_won += 1
					else:
						row["trailer_won"] = int(row["trailer_won"]) + 1
				else:
					row["undecided"] = int(row["undecided"]) + 1
	out["wins"] = {"by_team": team_wins, "by_side": side_wins, "by_group": group_wins, "draws": draws, "timeouts": timeouts}
	out["end_reasons"] = reasons
	out["length_s"] = stats(lengths)
	out["first_capture_s"] = stats(first_caps)
	out["first_shot_s"] = stats(first_shots)
	out["first_tank_hit_s"] = stats(first_tank_hits)
	out["first_unit_hit_s"] = stats(first_unit_hits)
	out["waves"] = str(first.get("waves", "normal"))
	out["range"] = str(first.get("range", RangePresets.DEFAULT))
	out["hq_kill_s"] = stats(hq_kills)
	out["depot_hold_s_mean"] = [_r3(float(hold[0]) / float(n)), _r3(float(hold[1]) / float(n))]
	var earned_out := {}
	for minute: String in earned_at:
		var per_role: Dictionary = earned_at[minute]
		var row := {}
		for role: String in per_role:
			row[role] = stats(_floats(per_role[role]))
		earned_out[minute] = row
	out["earned_at_min"] = earned_out
	var tier_out := {}
	for group: String in tier_ups:
		var per_tier: Dictionary = tier_ups[group]
		var row := {"seats": int(tier_seats.get(group, 0))}
		for tier: String in per_tier:
			var st := stats(_floats(per_tier[tier]))
			row[tier] = st
		tier_out[group] = row
	out["tier_up_s"] = tier_out
	out["tanks_bought_by_role"] = bought_role
	out["tanks_bought_by_family"] = bought_family
	out["kills_by_family"] = kills_f
	out["deaths_by_family"] = deaths_f
	out["ttk_s"] = stats(ttks)
	var waves_out := {}
	for key: String in waves_sum:
		var means: Array = []
		for minute in (waves_sum[key] as Array).size():
			means.append(_r3(float(waves_sum[key][minute]) / float(maxi(int(waves_n[key][minute]), 1))))
		waves_out[key] = means
	out["waves_alive_by_min"] = waves_out
	var modes_out := {}
	for role: String in modes:
		var row := {}
		for mode: String in modes[role]:
			row[mode] = _r3(float(modes[role][mode]) / float(maxi(int(role_seats.get(role, 1)), 1)))
		modes_out[role] = row
	out["mode_shares_by_role"] = modes_out
	out["seats_by_role"] = role_seats
	out["stuck"] = stuck
	out["shop_refused"] = refused
	out["shop_sent"] = shop_sent
	out["bot_errors"] = bot_errors
	out["tank_kills"] = kills_total
	out["wave_units_killed_by_tanks"] = units_destroyed
	var gold_mean := {}
	for k: String in gold_sum:
		gold_mean[k] = _r3(float(gold_sum[k]) / float(n))
	out["gold_per_run"] = gold_mean
	out["snowball"] = {"minute": SNOWBALL_MIN, "runs": snow_runs, "decided": snow_decided, "leader_won": snow_leader_won, "buckets": snow}
	out["ticks"] = total_ticks
	return out


## {n, median, p25, p75, min, max} (3 decimals) of [param values]; just {n: 0} for none.
static func stats(values: Array[float]) -> Dictionary:
	if values.is_empty():
		return {"n": 0}
	var s: Array[float] = values.duplicate()
	s.sort()
	return {"n": s.size(), "median": _r3(DuelBatch.percentile(s, 0.5)), "p25": _r3(DuelBatch.percentile(s, 0.25)),
		"p75": _r3(DuelBatch.percentile(s, 0.75)), "min": _r3(s[0]), "max": _r3(s[s.size() - 1])}


static func _floats(a: Array) -> Array[float]:
	var out: Array[float] = []
	for v: Variant in a:
		out.append(float(v))
	return out


## The summary text for a [method summarise] dictionary.
static func summary_lines(s: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if int(s["runs"]) == 0:
		return out
	var n := int(s["runs"])
	out.append("match %s %s (%s): %d runs, levels team0 / team1 of run 0: %s, time-out %.1f min, abilities %s" % [
		s["map"], s["bots"], s["roster"], n, " / ".join(PackedStringArray(s["levels"])), float(s["minutes"]),
		"on" if bool(s["abilities"]) else "off"])
	var w: Dictionary = s["wins"]
	var tw: Array = w["by_team"]
	var decided := int(tw[0]) + int(tw[1])
	out.append("win rate by team: team 0 %d (%.1f %%), team 1 %d (%.1f %%); draws %d, time-outs %d (of %d runs)" % [
		tw[0], _pct(int(tw[0]), n), tw[1], _pct(int(tw[1]), n), w["draws"], w["timeouts"], n])
	var sides: Array[String] = []
	for side: String in (w["by_side"] as Dictionary).keys():
		sides.append("%s %d (%.1f %%)" % [side, w["by_side"][side], _pct(int(w["by_side"][side]), n)])
	sides.sort()
	out.append("win rate by side: %s; group a / b: %d / %d (decided %d)" % [
		", ".join(sides) if not sides.is_empty() else "-", w["by_group"]["a"], w["by_group"]["b"], decided])
	out.append("end reasons: " + _kv(s["end_reasons"]))
	out.append("match length s: " + _stat_text(s["length_s"]))
	out.append("first contact s (waves %s, range %s): first shot of a tank %s; first tank hit on an enemy tank %s; first tank hit on a wave vehicle %s" % [
		str(s.get("waves", "normal")), str(s.get("range", "short")), _stat_text(s["first_shot_s"]), _stat_text(s["first_tank_hit_s"]), _stat_text(s["first_unit_hit_s"])])
	out.append("first depot capture s: " + _stat_text(s["first_capture_s"]) + "; HQ kill s: " + _stat_text(s["hq_kill_s"])
		+ "; depot holding s per run: team 0 %.0f, team 1 %.0f" % [float(s["depot_hold_s_mean"][0]), float(s["depot_hold_s_mean"][1])])
	out.append("")
	out.append("gold earned (since the start, median per seat) by role:")
	for minute: String in s["earned_at_min"]:
		var per_role: Dictionary = s["earned_at_min"][minute]
		var parts: Array[String] = []
		var roles: Array = per_role.keys()
		roles.sort()
		for role: String in roles:
			parts.append("%s %.0f (n %d)" % [role, float(per_role[role]["median"]), int(per_role[role]["n"])])
		out.append("  min %s: %s" % [minute, ", ".join(parts)])
	out.append("tier-up times (first tank of that tier bought, median s; reached / seats):")
	var groups: Array = (s["tier_up_s"] as Dictionary).keys()
	groups.sort()
	for g: String in groups:
		var row: Dictionary = s["tier_up_s"][g]
		var parts: Array[String] = []
		var tiers: Array = row.keys()
		tiers.sort()
		for tier: String in tiers:
			if tier == "seats":
				continue
			parts.append("T%s %.0f (%d / %d)" % [tier, float(row[tier]["median"]), int(row[tier]["n"]), int(row["seats"])])
		out.append("  %s: %s" % [g, ", ".join(parts) if not parts.is_empty() else "none reached"])
	out.append("tanks bought by role: " + _nested_kv(s["tanks_bought_by_role"]))
	out.append("tanks bought by family: " + _kv(s["tanks_bought_by_family"]))
	out.append("tank kills by family: " + _kv(s["kills_by_family"]))
	out.append("tank deaths by family: " + _kv(s["deaths_by_family"]))
	out.append("time to kill s (first damaging hit of a life to its death): " + _stat_text(s["ttk_s"]))
	var wk: Array = (s["waves_alive_by_min"] as Dictionary).keys()
	wk.sort()
	for k: String in wk:
		var arr: Array = s["waves_alive_by_min"][k]
		var shown: Array[String] = []
		for i in arr.size():
			if (i + 1) % 5 == 0 or i == 0 or i == arr.size() - 1:
				shown.append("%d: %.1f" % [i + 1, float(arr[i])])
		out.append("wave vehicles alive (mean) %s, minute %s" % [k, ", ".join(shown)])
	out.append("mode shares by role:")
	var mroles: Array = (s["mode_shares_by_role"] as Dictionary).keys()
	mroles.sort()
	for role: String in mroles:
		var row: Dictionary = s["mode_shares_by_role"][role]
		var parts: Array[String] = []
		for mode in MODES:
			parts.append("%s %.0f %%" % [mode, 100.0 * float(row.get(mode, 0.0))])
		out.append("  %s (%d seats): %s" % [role, int(s["seats_by_role"][role]), ", ".join(parts)])
	var g: Dictionary = s["gold_per_run"]
	out.append("gold earned per run (both teams): wave %.0f, bounty %.0f, assist %.0f, depot %.0f, passive %.0f, total %.0f" % [
		g["wave"], g["bounty"], g["assist"], g["depot"], g["passive"], g["total"]])
	out.append("stuck events %d, shop_refused %d (bots must have 0), shop commands sent %d, bot errors %d" % [
		int(s["stuck"]), int(s["shop_refused"]), int(s["shop_sent"]), int(s["bot_errors"])])
	var sb: Dictionary = s["snowball"]
	out.append("snowball: gold-earned lead at minute %d (lead in %% of the trailing team's gold) vs the winner; %d runs reached it, %d decided, the leader won %d" % [
		int(sb["minute"]), int(sb["runs"]), int(sb["decided"]), int(sb["leader_won"])])
	for row: Dictionary in sb["buckets"]:
		out.append("  lead >= %.0f %%: %d runs, leader won %d, trailer won %d, undecided %d" % [
			float(row["min_pct"]), int(row["runs"]), int(row["leader_won"]), int(row["trailer_won"]), int(row["undecided"])])
	return out


static func _pct(a: int, b: int) -> float:
	return 100.0 * float(a) / float(maxi(b, 1))


static func _stat_text(st: Dictionary) -> String:
	if int(st["n"]) == 0:
		return "none"
	return "median %.1f  p25 %.1f  p75 %.1f  min %.1f  max %.1f (n %d)" % [float(st["median"]), float(st["p25"]), float(st["p75"]),
		float(st["min"]), float(st["max"]), int(st["n"])]


static func _kv(d: Dictionary) -> String:
	if d.is_empty():
		return "-"
	var keys: Array = d.keys()
	keys.sort()
	var parts: Array[String] = []
	for k: String in keys:
		parts.append("%s %d" % [k, int(d[k])])
	return ", ".join(parts)


static func _nested_kv(d: Dictionary) -> String:
	if d.is_empty():
		return "-"
	var keys: Array = d.keys()
	keys.sort()
	var parts: Array[String] = []
	for k: String in keys:
		parts.append("%s {%s}" % [k, _kv(d[k])])
	return ", ".join(parts)

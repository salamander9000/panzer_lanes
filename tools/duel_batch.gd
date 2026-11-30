class_name DuelBatch
extends RefCounted
## The pure part of `tools/batch.sh duel` (design/specs/ai_and_balance.md "Batch tool"): runs one bot-vs-bot duel
## on `duel_arena`, turns it into a JSON-able result dictionary, and builds the summary table from many results.
## No clock, no output: `tools/batch.gd` does the printing, the file and the wall-time perf numbers.
##
## Options (dictionary, all keys optional except a / b): `a`, `b` tank ids; `loadout_a`, `loadout_b` (`{configuration?, gun?, kit?, engine?}`,
## ADR 0019; none = the stock gun, no kit or engine); `pen_mult_b` (scales the penetration of tank b's gun, the B027 cliff
## test); `pen_spread`, `damage_spread` (override `rules/armour.json pen_spread_frac` / `damage_spread_frac` for the
## batch); `seed` (run i uses `seed + i`); `start`
## `headon|flank|random` or any start name of the map (random: the match rng picks per run, recorded as the actual scenario); `map`
## (a map id, default `duel_arena`: `front_01` with `bridge_duel`, `lanes_01` with `mid_duel` also work); `level_a`,
## `level_b` (`easy|normal|hard`); `max_s` (timeout, seconds); `swap` (true: odd runs seat tank b in seat 0 / team 0).
## Ability and crew options (roadmap 2.4; all absent = the old duel, same lines): `abilities` (true: the sim allows abilities and the
## bots use them, [member DuelBot.use_abilities]; false: they are disabled), `crew_level` (1..max, both seats; ranks =
## [method BotBuilds.build_ranks] of the tank's role with `crew_level - 1` picks), `crew_xp` (true: [member MatchSetup.crew_xp], the crews
## level up in the fight and the bots pick from `ai/builds.json`). With any of the three set, each side's result
## also has `ability_uses` (ability id -> uses, from `ability_used`), `ability_refused`, `blinds_applied` (`status_applied` blinded
## with the side's tank as the source), `level_ups` (`crew_level_up`), `picks` (`crew_skill_picked`), `crew_level` and `crew_ranks`
## at the end; the result has `abilities`, `crew_level_opt` and `crew_xp`.
##
## Result keys `tank_a` / `tank_b` are the tank ids; the per-tank numbers live under `a` / `b` and are all about what
## that tank DID: `hits`, `results`, `hits_by` (`<part>_<face>` of hits it dealt), `front_impact_deg_sum` / `front_hits`
## (|impact_deg| of the front-face hits it dealt), `hull_front_impact_deg_sum` / `hull_front_hits` (the same for hull
## front hits only, ADR 0015), `unsnapped` (its shots with no enemy within `shells.aim_snap_m` of the aim point while the enemy lived, so they got the
## default aim height, e.g. a lead point too far ahead of a fast crosser), `over` (its shells that passed over a tank without hitting it, counted per tank and
## shell; from the `over` field of the shell events), `hit_range_sum` (metres the shells of its hits had flown, summed),
## `damage_dealt`, `damage_by_result` (result -> damage it dealt with hits of that result; with `results` the mean damage per hit by
## result, e.g. how much a partial really hurts), `low_cover` (its shells stopped by a low obstacle), `kills`; ADR 0020 metrics: `roof_hits` (its hits through a
## roof), `over_obstacle_hits` (its hits by shells that had flown over an obstacle), `ground_misses` (its shells that ended on the ground); ADR 0016 sight metrics: `shot_dist_sum` (metres
## to the enemy at the moment of each of its shots, summed; `shots_near` / `shots_band` / `shots_far` count them below 40 m, 40-70 m, above 70 m) and `shots_unseen` (its shots while it could not see the enemy
## by [Vision], must be 0 for bots); ADR 0018 hull-down metrics: `shots_hd` (its shots at a hull-down target, `shot_fired.hull_down`), `hits_hd` (its hits that were such shots), `hits_hd_turret` (of those, turret hits), `low_cover_hd` (such shells stopped by the wall), `over_hd` (such shells that passed over), `hull_down_share` (share of the ticks it was alive in which a low wall hid its hull from the enemy's pivot, [method ShellAim.hull_down]); top level `first_sight_s` (first moment either tank sees the other, null if never); plus its own `hp_left`, `stuck` events with
## `stuck_at` (`[[x, z], ...]`, one decimal) and `behaviour` shares (of the ticks the bot was alive).

const DEFAULT_MAP_ID := "duel_arena"
## Kept for old callers: the default map.
const MAP_ID := DEFAULT_MAP_ID
const RESULTS: Array[String] = ["pen", "partial", "chip", "ricochet"]
## Edges (m) of the fight-band report (ADR 0016): shots below the first, between, above the second.
const BAND_NEAR_M: float = 40.0
const BAND_FAR_M: float = 70.0
const BEHAVIOURS: Array[StringName] = [&"engage", &"flank", &"cover", &"retreat", &"search", &"hull_down", &"push"]


## Problems with the options against [param db] (unknown tank, start, level); empty = fine.
static func check(db: DataDB, opts: Dictionary) -> PackedStringArray:
	var setup := _setup(db, opts, false)
	var errs := Match.check_setup(db, setup)
	if errs.is_empty() and setup.start == "random":
		var starts: Array = (db.map(setup.map_id).get("starts", {}) as Dictionary).keys()
		starts.sort()
		setup.start = str(starts[0]) if not starts.is_empty() else "headon"
		errs = Match.check_setup(db, setup)
	if not db.has_rules("sim"):
		errs.append("no rules/sim.json loaded")
		return errs
	var tick_hz := int(db.rules("sim")["tick_hz"])
	for key: String in ["level_a", "level_b"]:
		var p := BotProfile.from_dict(db.ai("difficulty"), str(opts.get(key, "normal")), tick_hz)
		if not p.valid:
			errs.append_array(p.errors)
	return errs


## Runs duel number [param run_index] (0-based) and returns its result dictionary (see the class doc).
static func run_one(db: DataDB, opts: Dictionary, run_index: int) -> Dictionary:
	var swapped: bool = bool(opts.get("swap", true)) and run_index % 2 == 1
	var run_seed: int = int(opts.get("seed", 1)) + run_index
	var tanks: Array[String] = [str(opts["a"]), str(opts["b"])]
	var levels: Array[String] = [str(opts.get("level_a", "normal")), str(opts.get("level_b", "normal"))]
	var seat_of: Array[int] = [0, 0]
	seat_of[0] = 1 if swapped else 0
	seat_of[1] = 1 - seat_of[0]   # [seat of a, seat of b]
	var setup := _setup(db, opts, swapped)
	var extras := _has_extras(opts)
	var m := Match.new(db, setup, run_seed, false)
	if opts.has("pen_spread"):
		m.rules.armour.pen_spread_frac = float(opts["pen_spread"])
	if opts.has("damage_spread"):
		m.rules.armour.damage_spread_frac = float(opts["damage_spread"])
	var bots: Array[DuelBot] = []
	bots.resize(2)
	for who in 2:
		bots[seat_of[who]] = DuelBot.new(db, m, seat_of[who], levels[who])
		bots[seat_of[who]].use_abilities = bool(opts.get("abilities", false))
	var tick_hz := m.rules.tick_hz
	var max_ticks := roundi(float(opts.get("max_s", 180)) * float(tick_hz))
	var acc: Array[Dictionary] = [_new_acc(extras), _new_acc(extras)]   # by seat
	var ended_tick := -1
	var dead: Array[bool] = [false, false]
	var first_sight_tick := -1
	while m.state.tick < max_ticks:
		var cmds := {}
		for seat in 2:
			cmds[seat] = bots[seat].command_for_tick(m)
		var tick := m.state.tick
		# sight and distance as the shooters see them when they decide (before the step moves anybody)
		var sees: Array[bool] = [Vision.can_see(m.state, 0, 1), Vision.can_see(m.state, 1, 0)]
		var gap := m.state.tanks[0].pos.distance_to(m.state.tanks[1].pos)
		if first_sight_tick < 0 and (sees[0] or sees[1]):
			first_sight_tick = tick
		for seat in 2:
			var me := m.state.tanks[seat]
			if me.alive:
				acc[seat]["alive_ticks"] = int(acc[seat]["alive_ticks"]) + 1
				if ShellAim.hull_down(m.state.map, m.state.tanks[1 - seat].pivot(), me, m.rules):
					acc[seat]["hull_down_ticks"] = int(acc[seat]["hull_down_ticks"]) + 1
		var events := m.step(cmds)
		for e in events:
			_tally(e, acc, dead, sees, gap)
		if dead[0] or dead[1]:
			ended_tick = tick + 1
			break
	var winner := "draw"
	var end_reason := "timeout"
	if dead[0] and dead[1]:
		end_reason = "mutual"
	elif dead[0] or dead[1]:
		end_reason = "kill"
		winner = "b" if dead[seat_of[0]] else "a"
	var out := {
		"run": run_index, "seed": run_seed, "start": m.state.start_name, "tank_a": tanks[0], "tank_b": tanks[1],
		"level_a": levels[0], "level_b": levels[1], "seat_of_a": seat_of[0], "winner": winner,
		"loadout_a": m.defs[seat_of[0]].loadout, "loadout_b": m.defs[seat_of[1]].loadout,
		"pen_mult_b": float(opts.get("pen_mult_b", 1.0)),
		"end_reason": end_reason,
		"ttk_s": _r3(float(ended_tick) / float(tick_hz)) if end_reason != "timeout" else null,
		"first_sight_s": _r3(float(first_sight_tick) / float(tick_hz)) if first_sight_tick >= 0 else null,
	}
	if opts.has("map"):
		out["map"] = str(opts["map"])
	if opts.has("pen_spread"):
		out["pen_spread"] = float(opts["pen_spread"])
	if opts.has("damage_spread"):
		out["damage_spread"] = float(opts["damage_spread"])
	if extras:
		out["abilities"] = bool(opts.get("abilities", false))
		out["crew_level_opt"] = int(opts.get("crew_level", 1))
		out["crew_xp"] = bool(opts.get("crew_xp", false))
	for who in 2:
		var seat := seat_of[who]
		var a := acc[seat]
		var bot := bots[seat]
		var total := 0
		for b: StringName in BEHAVIOURS:
			total += int(bot.behaviour_ticks.get(b, 0))
		var shares := {}
		for b: StringName in BEHAVIOURS:
			shares[String(b)] = _r3(float(bot.behaviour_ticks.get(b, 0)) / float(maxi(total, 1)))
		a["behaviour"] = shares
		a["hull_down_share"] = _r3(float(a["hull_down_ticks"]) / float(maxi(int(a["alive_ticks"]), 1)))
		a.erase("hull_down_ticks")
		a.erase("alive_ticks")
		a["stuck"] = bot.stuck_events()
		a["cover_entries"] = bot.cover_entries
		a["arc_shots_over_cover"] = bot.arc_shots_over_cover
		var at: Array = []
		for pos in bot.stuck_positions():
			at.append([snappedf(pos.x, 0.1), snappedf(pos.y, 0.1)])
		a["stuck_at"] = at
		a["hp_left"] = m.state.tanks[seat].hp
		if extras:
			a["crew_level"] = m.state.tanks[seat].crew.level
			a["crew_ranks"] = m.state.tanks[seat].crew.ranks.duplicate()
		a["damage_dealt"] = int(a["damage_dealt"])
		a["front_impact_deg_sum"] = _r3(float(a["front_impact_deg_sum"]))
		a["hull_front_impact_deg_sum"] = _r3(float(a["hull_front_impact_deg_sum"]))
		a["hit_range_sum"] = _r3(float(a["hit_range_sum"]))
		a["shot_dist_sum"] = _r3(float(a["shot_dist_sum"]))
		out["a" if who == 0 else "b"] = a
	return out


## One JSON line (keys sorted, no timing fields) for a [method run_one] result.
static func line(run: Dictionary) -> String:
	return JSON.stringify(run, "", true)


## Summary table lines for a list of [method run_one] results (win rates, TTK, hit results, behaviour, ...).
static func summary(runs: Array[Dictionary]) -> PackedStringArray:
	var out := PackedStringArray()
	if runs.is_empty():
		return out
	var n := runs.size()
	var first := runs[0]
	var names := [str(first["tank_a"]), str(first["tank_b"])]
	var labels := ["a", "b"]
	out.append("duel %s (a) vs %s (b): %d runs, levels %s / %s, map %s" % [
		names[0], names[1], n, first["level_a"], first["level_b"], first.get("map", DEFAULT_MAP_ID)])
	out.append("loadouts: a %s, b %s, pen mult b %s, spread: pen %s damage %s (rules value when not set)" % [
		JSON.stringify(first.get("loadout_a", {})), JSON.stringify(first.get("loadout_b", {})),
		str(first.get("pen_mult_b", 1.0)), str(first.get("pen_spread", "-")), str(first.get("damage_spread", "-"))])
	var wins := {"a": 0, "b": 0}
	var timeouts := 0
	var mutual := 0
	var seat0_wins := 0
	var seat0_decided := 0
	var by_start := {}   # start -> {a, b, draw, n}
	var ttks: Array[float] = []
	var sights: Array[float] = []
	var never_seen := 0
	for r in runs:
		if r.get("first_sight_s") != null:
			sights.append(float(r["first_sight_s"]))
		else:
			never_seen += 1
		var st: Dictionary = by_start.get(r["start"], {"a": 0, "b": 0, "draw": 0, "n": 0})
		st["n"] = int(st["n"]) + 1
		st[r["winner"]] = int(st[r["winner"]]) + 1
		by_start[r["start"]] = st
		if r["winner"] != "draw":
			wins[r["winner"]] = int(wins[r["winner"]]) + 1
			seat0_decided += 1
			var seat_of_winner: int = int(r["seat_of_a"]) if r["winner"] == "a" else 1 - int(r["seat_of_a"])
			if seat_of_winner == 0:
				seat0_wins += 1
		if r["end_reason"] == "timeout":
			timeouts += 1
		elif r["end_reason"] == "mutual":
			mutual += 1
		if r["ttk_s"] != null:
			ttks.append(float(r["ttk_s"]))
	out.append("draws: %d (timeout %d, mutual kill %d)" % [timeouts + mutual, timeouts, mutual])
	if ttks.is_empty():
		out.append("TTK: no kills")
	else:
		ttks.sort()
		out.append("TTK s (%d kills): median %.1f  p25 %.1f  p75 %.1f" % [
			ttks.size(), percentile(ttks, 0.5), percentile(ttks, 0.25), percentile(ttks, 0.75)])
	if not sights.is_empty():
		sights.sort()
		out.append("first sight s: median %.1f  p25 %.1f  p75 %.1f%s" % [percentile(sights, 0.5), percentile(sights, 0.25),
			percentile(sights, 0.75), ("  (never in %d runs)" % never_seen) if never_seen > 0 else ""])
	elif never_seen > 0:
		out.append("first sight: never")
	if seat0_decided > 0:
		out.append("seat 0 wins: %d / %d decided (%.1f %%)" % [
			seat0_wins, seat0_decided, 100.0 * seat0_wins / seat0_decided])
	for who in 2:
		var key: String = labels[who]
		var shots := 0
		var hits := 0
		var kills := 0
		var dmg := 0
		var lowc := 0
		var stuck := 0
		var res := {}
		var dmg_res := {}
		var parts := {}
		var fsum := 0.0
		var fcnt := 0
		var hsum := 0.0
		var hcnt := 0
		var over := 0
		var unsnapped := 0
		var range_sum := 0.0
		var shot_dist_sum := 0.0
		var unseen := 0
		var bands := [0, 0, 0]
		var roof := 0
		var over_ob := 0
		var ground := 0
		var hd := {"shots_hd": 0, "hits_hd": 0, "hits_hd_turret": 0, "low_cover_hd": 0, "over_hd": 0}
		var hd_share := 0.0
		var cover_entries := 0
		var arc_over := 0
		var beh := {}
		for r in runs:
			var t: Dictionary = r[key]
			shots += int(t["shots"])
			hits += int(t["hits"])
			kills += int(t["kills"])
			dmg += int(t["damage_dealt"])
			lowc += int(t["low_cover"])
			stuck += int(t["stuck"])
			roof += int(t.get("roof_hits", 0))
			over_ob += int(t.get("over_obstacle_hits", 0))
			ground += int(t.get("ground_misses", 0))
			fsum += float(t["front_impact_deg_sum"])
			fcnt += int(t["front_hits"])
			hsum += float(t["hull_front_impact_deg_sum"])
			hcnt += int(t["hull_front_hits"])
			over += int(t["over"])
			unsnapped += int(t["unsnapped"])
			range_sum += float(t["hit_range_sum"])
			shot_dist_sum += float(t.get("shot_dist_sum", 0.0))
			unseen += int(t.get("shots_unseen", 0))
			bands[0] += int(t.get("shots_near", 0))
			bands[1] += int(t.get("shots_band", 0))
			bands[2] += int(t.get("shots_far", 0))
			for k: String in hd:
				hd[k] = int(hd[k]) + int(t.get(k, 0))
			hd_share += float(t.get("hull_down_share", 0.0))
			cover_entries += int(t.get("cover_entries", 0))
			arc_over += int(t.get("arc_shots_over_cover", 0))
			for k: String in t["results"]:
				res[k] = int(res.get(k, 0)) + int(t["results"][k])
			for k: String in t.get("damage_by_result", {}):
				dmg_res[k] = int(dmg_res.get(k, 0)) + int(t["damage_by_result"][k])
			for k: String in t["hits_by"]:
				parts[k] = int(parts.get(k, 0)) + int(t["hits_by"][k])
			for k: String in t["behaviour"]:
				beh[k] = float(beh.get(k, 0.0)) + float(t["behaviour"][k])
		out.append("")
		out.append("%s (%s): wins %d (%.1f %%), kills %d" % [labels[who], names[who], wins[key], 100.0 * int(wins[key]) / n, kills])
		out.append("  shots %d, hits %d (hit rate %.1f %%), shots per kill %s, damage dealt %d, low-cover blocks %d, stuck %d" % [
			shots, hits, 100.0 * hits / maxi(shots, 1), ("%.1f" % (float(shots) / kills)) if kills > 0 else "-", dmg, lowc, stuck])
		var rs: Array[String] = []
		for k in RESULTS:
			rs.append("%s %.1f %%" % [k, 100.0 * int(res.get(k, 0)) / maxi(hits, 1)])
		out.append("  results (of hits dealt): " + ", ".join(rs))
		var ms: Array[String] = []
		for k in RESULTS:
			ms.append("%s %s" % [k, ("%.1f" % (float(dmg_res.get(k, 0)) / int(res[k]))) if int(res.get(k, 0)) > 0 else "-"])
		out.append("  mean damage per hit by result: " + ", ".join(ms))
		var keys: Array = parts.keys()
		keys.sort_custom(func(x: String, y: String) -> bool:
			return int(parts[x]) > int(parts[y]) or (int(parts[x]) == int(parts[y]) and x < y))
		var ps: Array[String] = []
		for k: String in keys.slice(0, 6):
			ps.append("%s %.1f %%" % [k, 100.0 * int(parts[k]) / maxi(hits, 1)])
		out.append("  hits dealt by part/face: " + (", ".join(ps) if not ps.is_empty() else "-"))
		out.append("  mean impact angle on front hits dealt: %s (%d hits)" % [
			("%.1f deg" % (fsum / fcnt)) if fcnt > 0 else "-", fcnt])
		var hull_hits := 0
		var turret_hits := 0
		for k: String in parts:
			if k.begins_with("hull_"):
				hull_hits += int(parts[k])
			elif k.begins_with("turret_"):
				turret_hits += int(parts[k])
		out.append("  hits dealt on hull %.1f %%, turret %.1f %%; mean impact angle on hull front hits: %s (%d hits)" % [
			100.0 * hull_hits / maxi(hits, 1), 100.0 * turret_hits / maxi(hits, 1),
			("%.1f deg" % (hsum / hcnt)) if hcnt > 0 else "-", hcnt])
		out.append("  roof hits %d (%.1f %% of hits), hits after flying over an obstacle %d (%.1f %% of hits), ground misses %d (%.1f %% of shots)" % [
			roof, 100.0 * roof / maxi(hits, 1), over_ob, 100.0 * over_ob / maxi(hits, 1), ground, 100.0 * ground / maxi(shots, 1)])
		out.append("  shells passed over a tank: %d (%.1f %% of shots); unsnapped shots (no enemy near the aim point): %d (%.1f %%)" % [
			over, 100.0 * over / maxi(shots, 1), unsnapped, 100.0 * unsnapped / maxi(shots, 1)])
		out.append("  mean hit range: %s; mean distance of shots: %s; shots while the target was unseen: %d" % [
			("%.1f m" % (range_sum / hits)) if hits > 0 else "-",
			("%.1f m" % (shot_dist_sum / shots)) if shots > 0 else "-", unseen])
		out.append("  shots by distance: < %.0f m %.1f %%, %.0f-%.0f m %.1f %%, > %.0f m %.1f %%" % [
			BAND_NEAR_M, 100.0 * bands[0] / maxi(shots, 1), BAND_NEAR_M, BAND_FAR_M, 100.0 * bands[1] / maxi(shots, 1),
			BAND_FAR_M, 100.0 * bands[2] / maxi(shots, 1)])
		out.append("  vs hull-down targets: shots %d (%.1f %% of shots), hit rate %.1f %%, of the hits %.1f %% on the turret; shells walled %d (%.1f %%), flew over %d (%.1f %%)" % [
			hd["shots_hd"], 100.0 * int(hd["shots_hd"]) / maxi(shots, 1), 100.0 * int(hd["hits_hd"]) / maxi(int(hd["shots_hd"]), 1),
			100.0 * int(hd["hits_hd_turret"]) / maxi(int(hd["hits_hd"]), 1), hd["low_cover_hd"],
			100.0 * int(hd["low_cover_hd"]) / maxi(int(hd["shots_hd"]), 1), hd["over_hd"],
			100.0 * int(hd["over_hd"]) / maxi(int(hd["shots_hd"]), 1)])
		out.append("  own time hull-down (share of alive ticks, mean of runs): %.1f %%" % (100.0 * hd_share / n))
		out.append("  cover entries on reload: %d (%.2f per run); arc shots over cover (a low wall on the flat line, the lob clear): %d" % [
			cover_entries, float(cover_entries) / n, arc_over])
		var bs: Array[String] = []
		for b: StringName in BEHAVIOURS:
			bs.append("%s %.0f %%" % [b, 100.0 * float(beh.get(String(b), 0.0)) / n])
		out.append("  behaviour: " + ", ".join(bs))
	if first.has("crew_level_opt"):
		out.append_array(_extras_summary(runs, names))
	if by_start.size() > 1:
		out.append("")
		var starts: Array = by_start.keys()
		starts.sort()
		for s: String in starts:
			var st: Dictionary = by_start[s]
			out.append("start %s: %d runs, a wins %d, b wins %d, draws %d" % [s, st["n"], st["a"], st["b"], st["draw"]])
	return out


## Linear-interpolated percentile ([param q] 0..1) of an already sorted array.
static func percentile(sorted: Array[float], q: float) -> float:
	if sorted.is_empty():
		return 0.0
	var pos := q * float(sorted.size() - 1)
	var lo := int(floor(pos))
	var hi := mini(lo + 1, sorted.size() - 1)
	return lerpf(sorted[lo], sorted[hi], pos - float(lo))


## True when any ability / crew option is given (the lines and the summary then carry the extra metrics).
static func _has_extras(opts: Dictionary) -> bool:
	return opts.has("abilities") or opts.has("crew_level") or opts.has("crew_xp")


static func _setup(db: DataDB, opts: Dictionary, swapped: bool) -> MatchSetup:
	var setup := MatchSetup.new()
	setup.map_id = str(opts.get("map", DEFAULT_MAP_ID))
	setup.start = str(opts.get("start", "headon"))
	var a := str(opts["a"])
	var b := str(opts["b"])
	var la: Dictionary = opts.get("loadout_a", {})
	var lb: Dictionary = opts.get("loadout_b", {})
	if swapped:
		setup.add_seat(0, b, lb)
		setup.add_seat(1, a, la)
		setup.set_seat_pen_mult(0, float(opts.get("pen_mult_b", 1.0)))
	else:
		setup.add_seat(0, a, la)
		setup.add_seat(1, b, lb)
		setup.set_seat_pen_mult(1, float(opts.get("pen_mult_b", 1.0)))
	if _has_extras(opts):
		setup.abilities_enabled = bool(opts.get("abilities", false))
		setup.crew_xp = bool(opts.get("crew_xp", false))
		if opts.has("crew_level"):
			var level := int(opts["crew_level"])
			for i in setup.seats.size():
				# the role of the seat's configuration (the stock one when the loadout names none), see TankConfigs
				var t := db.tank(str(setup.seats[i]["tank_id"]))
				var cfg_id := str((setup.seats[i].get("loadout", {}) as Dictionary).get("configuration", TankConfigs.stock_id(t)))
				var role := str(TankConfigs.get_config(t, cfg_id).get("role", t.get("role", "medium")))
				setup.set_seat_crew(i, level, BotBuilds.build_ranks(db, role, level - 1))
	return setup


static func _new_acc(extras: bool = false) -> Dictionary:
	var acc := {
		"shots": 0, "hits": 0, "kills": 0, "damage_dealt": 0, "low_cover": 0,
		"results": {"pen": 0, "partial": 0, "chip": 0, "ricochet": 0}, "hits_by": {},
		"damage_by_result": {"pen": 0, "partial": 0, "chip": 0, "ricochet": 0},
		"front_impact_deg_sum": 0.0, "front_hits": 0, "hit_range_sum": 0.0,
		"hull_front_impact_deg_sum": 0.0, "hull_front_hits": 0, "over": 0, "unsnapped": 0,
		"shot_dist_sum": 0.0, "shots_unseen": 0, "shots_near": 0, "shots_band": 0, "shots_far": 0,
		"shots_hd": 0, "hits_hd": 0, "hits_hd_turret": 0, "low_cover_hd": 0, "over_hd": 0, "hull_down_ticks": 0,
		"roof_hits": 0, "over_obstacle_hits": 0, "ground_misses": 0,
		"alive_ticks": 0,
	}
	if extras:
		acc["ability_uses"] = {}
		acc["ability_refused"] = 0
		acc["blinds_applied"] = 0
		acc["level_ups"] = 0
		acc["picks"] = 0
	return acc


## Adds one event to the per-seat accumulators; `dead[seat]` is set on `tank_destroyed`. [param sees] (seat -> sees the
## other tank) and [param gap] (m between the tanks) are as they were before the step that made the event.
static func _tally(e: SimEvent, acc: Array[Dictionary], dead: Array[bool], sees: Array[bool], gap: float) -> void:
	var d := e.data
	match e.type:
		&"shot_fired":
			var a := acc[int(d["tank"])]
			a["shots"] = int(a["shots"]) + 1
			a["shot_dist_sum"] = float(a["shot_dist_sum"]) + gap
			var band := "shots_near" if gap < BAND_NEAR_M else ("shots_band" if gap <= BAND_FAR_M else "shots_far")
			a[band] = int(a[band]) + 1
			if not sees[int(d["tank"])]:
				a["shots_unseen"] = int(a["shots_unseen"]) + 1
			if int(d.get("aim_target", 0)) == -1:
				a["unsnapped"] = int(a["unsnapped"]) + 1
			if bool(d.get("hull_down", false)):
				a["shots_hd"] = int(a["shots_hd"]) + 1
		&"shell_hit":
			var a := acc[int(d["owner"])]
			a["hits"] = int(a["hits"]) + 1
			a["damage_dealt"] = int(a["damage_dealt"]) + int(d["damage"])
			var res: Dictionary = a["results"]
			a["hit_range_sum"] = float(a["hit_range_sum"]) + float(d["distance"])
			var rk := str(d["result"])
			res[rk] = int(res.get(rk, 0)) + 1
			var dbr: Dictionary = a["damage_by_result"]
			dbr[rk] = int(dbr.get(rk, 0)) + int(d["damage"])
			var pk := "%s_%s" % [d["part"], d["face"]]
			var hb: Dictionary = a["hits_by"]
			hb[pk] = int(hb.get(pk, 0)) + 1
			if str(d["face"]) == "front":
				a["front_impact_deg_sum"] = float(a["front_impact_deg_sum"]) + absf(float(d["impact_deg"]))
				a["front_hits"] = int(a["front_hits"]) + 1
				if str(d["part"]) == "hull":
					a["hull_front_impact_deg_sum"] = float(a["hull_front_impact_deg_sum"]) + absf(float(d["impact_deg"]))
					a["hull_front_hits"] = int(a["hull_front_hits"]) + 1
			a["over"] = int(a["over"]) + int(d.get("over", 0))
			if str(d["face"]) == "roof":
				a["roof_hits"] = int(a["roof_hits"]) + 1
			if bool(d.get("over_obstacle", false)):
				a["over_obstacle_hits"] = int(a["over_obstacle_hits"]) + 1
			if bool(d.get("hull_down", false)):
				a["hits_hd"] = int(a["hits_hd"]) + 1
				a["over_hd"] = int(a["over_hd"]) + int(d.get("over", 0))
				if str(d["part"]) == "turret":
					a["hits_hd_turret"] = int(a["hits_hd_turret"]) + 1
		&"shell_expired":
			var a := acc[int(d["owner"])]
			a["over"] = int(a["over"]) + int(d.get("over", 0))
			var hd := bool(d.get("hull_down", false))
			if hd:
				a["over_hd"] = int(a["over_hd"]) + int(d.get("over", 0))
			if str(d["reason"]) == "ground":
				a["ground_misses"] = int(a["ground_misses"]) + 1
			if str(d["reason"]) == "low_cover":
				a["low_cover"] = int(a["low_cover"]) + 1
				if hd:
					a["low_cover_hd"] = int(a["low_cover_hd"]) + 1
		&"ability_used":
			var a := acc[int(d["tank"])]
			if a.has("ability_uses"):
				var uses: Dictionary = a["ability_uses"]
				var id := str(d["ability"])
				uses[id] = int(uses.get(id, 0)) + 1
		&"ability_refused":
			_bump(acc[int(d["tank"])], "ability_refused")
		&"status_applied":
			if str(d["status"]) == "blinded":
				_bump(acc[int(d["source"])], "blinds_applied")
		&"crew_level_up":
			_bump(acc[int(d["tank"])], "level_ups")
		&"crew_skill_picked":
			_bump(acc[int(d["tank"])], "picks")
		&"tank_destroyed":
			dead[int(d["tank"])] = true
			var a := acc[int(d["by"])]
			a["kills"] = int(a["kills"]) + 1


static func _bump(a: Dictionary, key: String) -> void:
	if a.has(key):
		a[key] = int(a[key]) + 1


## The ability / crew block of the summary: per side the uses per ability, refusals, blinds applied, level-ups, picks.
static func _extras_summary(runs: Array[Dictionary], names: Array) -> PackedStringArray:
	var out := PackedStringArray()
	var first := runs[0]
	out.append("")
	out.append("abilities %s, crew level %d, crew xp %s" % ["on" if first["abilities"] else "off", int(first["crew_level_opt"]),
		"on" if first["crew_xp"] else "off"])
	for who in 2:
		var key := "a" if who == 0 else "b"
		var uses := {}
		var totals := {"ability_refused": 0, "blinds_applied": 0, "level_ups": 0, "picks": 0}
		var end_level := 0
		for r in runs:
			var t: Dictionary = r[key]
			for id: String in t["ability_uses"]:
				uses[id] = int(uses.get(id, 0)) + int(t["ability_uses"][id])
			for k: String in totals:
				totals[k] = int(totals[k]) + int(t[k])
			end_level += int(t["crew_level"])
		var ids: Array = uses.keys()
		ids.sort()
		var us: Array[String] = []
		for id: String in ids:
			us.append("%s %d" % [id, uses[id]])
		out.append("  %s (%s): ability uses: %s; refused %d; blinds applied %d; level-ups %d; picks %d; mean crew level at the end %.1f" % [
			key, names[who], ", ".join(us) if not us.is_empty() else "-", totals["ability_refused"], totals["blinds_applied"],
			totals["level_ups"], totals["picks"], float(end_level) / float(runs.size())])
	return out


static func _r3(x: float) -> float:
	return snappedf(x, 0.001)

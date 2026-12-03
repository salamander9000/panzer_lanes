extends SceneTree
## Headless smoke run of match mode (no bots, no tanks or idle tanks): waves fight each other, structures shoot.
## Run via tools/match_smoke.sh [--map lanes_01] [--minutes 3] [--seed 1] [--tanks 0|1|2] [--print-events] [--report N]
## [--gold-curve] [--park mid]
## Prints waves spawned, units destroyed, depot owners, the winner, the state hash and the speed.
## `--gold-curve`: per tank, the gold earned so far by reason (wave / bounty / assist / depot / passive) at every whole minute, from the
## `gold` events (passive = what the gold total shows beyond them; nothing is bought here).
## `--park mid`: tank 0 drives to the middle of its team's main lane (the first lane) and sits there (back to it after a respawn);
## the other tanks idle at their HQ.
## `--stuck-list`: with `--bots`, also one `stuck_at seat X Z` line per stuck event.
## `--human-idle`: seat 0 has no bot (an idle tank parked at its HQ, like a player who stands still); `--levels`... see `--level`.
## `--bots NvN` (e.g. 5v5): every seat is a [MatchBot] (Germany vs Allies, `--sides a,b` to change), `--level easy|normal|hard`,
## `--minutes M` (the match ends earlier when an HQ falls). Prints the result and per seat: role, lane, tanks bought (minute), mode
## shares, kills / deaths, gold, `shop_refused`, stuck events, ticks per second; `--timeline` also prints the captures, bought tanks and
## HQ events as they happen.


func _init() -> void:
	var map_id := "lanes_01"
	var minutes := 3.0
	var seed_value := 1
	var tanks := 0
	var print_events := false
	var report_min := 0.0
	var gold_curve := false
	var park_mid := false
	var bots := ""
	var level := "normal"
	var sides: Array = ["germany", "allies"]
	var timeline := false
	var human_idle := false
	var stuck_list := false
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		match args[i]:
			"--map":
				i += 1
				map_id = args[i]
			"--minutes":
				i += 1
				minutes = float(args[i])
			"--seed":
				i += 1
				seed_value = int(args[i])
			"--tanks":
				i += 1
				tanks = int(args[i])
			"--print-events":
				print_events = true
			"--report":
				i += 1
				report_min = float(args[i])
			"--gold-curve":
				gold_curve = true
			"--bots":
				i += 1
				bots = args[i]
			"--level":
				i += 1
				level = args[i]   # one level, or `a,b`: team 0 plays a, team 1 plays b
			"--sides":
				i += 1
				sides = Array(args[i].split(","))
			"--timeline":
				timeline = true
			"--human-idle":
				human_idle = true
			"--stuck-list":
				stuck_list = true
			"--park":
				i += 1
				park_mid = args[i] == "mid"
				if args[i] != "mid":
					printerr("--park takes: mid")
					quit(1)
					return
		i += 1
	var db := DataDB.new()
	var errors := db.load_dir("res://data")
	if not errors.is_empty():
		printerr("data problems: ", errors)
		quit(1)
		return
	if bots != "":
		_run_bots(db, map_id, bots, level, sides, minutes, seed_value, timeline, human_idle, stuck_list)
		return
	var setup := MatchSetup.new()
	setup.map_id = map_id
	setup.start = "hq"
	setup.match_rules = true
	if tanks >= 1:
		setup.add_seat(0, "pz4g")
	if tanks >= 2:
		setup.add_seat(1, "m4_75")
	if tanks == 0:
		setup.add_seat(0, "pz4g")   # a match needs a seat; it never moves
		setup.add_seat(1, "m4_75")
	var m := Match.new(db, setup, seed_value, false)
	if not m.errors.is_empty():
		printerr("setup problems: ", m.errors)
		quit(1)
		return
	if tanks == 0:   # parked out of the way (top / bottom edge): the waves fight alone
		m.state.tanks[0].pos = Vector2(0, -140)
		m.state.tanks[1].pos = Vector2(0, 140)
	var counts: Dictionary = {}
	var start := Time.get_ticks_msec()
	var ticks := int(minutes * 60.0 * float(m.rules.tick_hz))
	var report_ticks := int(report_min * 60.0 * float(m.rules.tick_hz))
	var spawned := 0
	var destroyed := 0
	var earned: Array[Dictionary] = []   # per tank: reason -> gold earned (events)
	for _t in m.state.tanks:
		earned.append({})
	var minute_ticks := 60 * m.rules.tick_hz
	if gold_curve:
		print("-- gold earned (cumulative) by minute; passive = the rest of the total")
		_print_curve(m, earned, 0)
	for _n in ticks:
		if report_ticks > 0 and m.state.tick > 0 and m.state.tick % report_ticks == 0:
			_report(m)
		var commands: Dictionary = {}
		if park_mid and tanks >= 1:
			commands[0] = _park_command(m, m.state.tanks[0])
		var step_events := m.step(commands)
		if gold_curve:
			for e in step_events:
				if e.type == &"gold":
					var d: Dictionary = earned[int(e.data["tank"])]
					d[e.data["reason"]] = int(d.get(e.data["reason"], 0)) + int(e.data["amount"])
			if m.state.tick % minute_ticks == 0:
				_print_curve(m, earned, m.state.tick / minute_ticks)
		for e in step_events:
			if e.type == &"unit_spawned":
				spawned += 1
			elif e.type == &"unit_destroyed" and not e.data["structure"]:
				destroyed += 1
			counts[String(e.type)] = int(counts.get(String(e.type), 0)) + 1
			if print_events and not (e.type in [&"shell_hit", &"unit_shot", &"shell_expired", &"capture_progress"]):
				print(JSON.stringify(e.to_dict()))
		if m.state.winner >= 0:   # a finished match no longer steps (no events, the tick stays): stop looping
			break
	var ms := maxi(Time.get_ticks_msec() - start, 1)
	if report_ticks > 0 and m.state.tick % report_ticks == 0:
		_report(m)
	var keys: Array = counts.keys()
	keys.sort()
	print("map %s seed %d: %d ticks (%.1f s sim) in %d ms (%.0f ticks/s)" % [map_id, seed_value, m.state.tick,
			float(m.state.tick) / float(m.rules.tick_hz), ms, float(m.state.tick) * 1000.0 / float(ms)])
	for k: String in keys:
		print("  %-18s %d" % [k, counts[k]])
	for d in m.state.depots:
		print("  depot %s owner %d progress %.2f" % [d.id, d.owner, d.progress])
	var alive := 0
	for u in m.state.units:
		if u.alive and not u.is_structure():
			alive += 1
	print("  vehicles spawned %d, destroyed %d" % [spawned, destroyed])
	print("  units now %d (alive vehicles %d), winner %d (%d = draw), hash %d" % [m.state.units.size(), alive, m.state.winner, MatchState.DRAW, m.state_hash()])
	quit(0)


## `--report N`: every N sim minutes the living wave vehicles per team / lane: count, how many stand (have a target), the path range.
func _report(m: Match) -> void:
	var rows: Dictionary = {}
	var by_def: Dictionary = {}
	var alive := 0
	var front := [0.0, 0.0]
	var fighting := [0, 0]
	for u in m.state.units:
		if u.is_structure() or not u.is_active():
			continue
		alive += 1
		if u.target_id >= 0:
			front[u.team] += u.pos.x
			fighting[u.team] += 1
		by_def[u.def_id] = int(by_def.get(u.def_id, 0)) + 1
		var key := "t%d lane%d" % [u.team, u.lane]
		if not rows.has(key):
			rows[key] = {"n": 0, "target": 0, "idle_end": 0, "x_min": INF, "x_max": -INF}
		var r: Dictionary = rows[key]
		r["n"] += 1
		if u.target_id >= 0:
			r["target"] += 1
		r["x_min"] = minf(r["x_min"], u.pos.x)
		r["x_max"] = maxf(r["x_max"], u.pos.x)
	var keys: Array = rows.keys()
	keys.sort()
	print("-- %.1f min: %d vehicles alive %s; fighting: team 0 %d (mean x %.0f), team 1 %d (mean x %.0f)" % [
			float(m.state.tick) / float(m.rules.tick_hz) / 60.0, alive, by_def, fighting[0],
			front[0] / maxf(float(fighting[0]), 1.0), fighting[1], front[1] / maxf(float(fighting[1]), 1.0)])
	for k: String in keys:
		var r: Dictionary = rows[k]
		print("   %s: %d alive, %d with a target, x %.0f .. %.0f" % [k, r["n"], r["target"], r["x_min"], r["x_max"]])


## Steering of the `--park mid` tank: turn towards the middle of its team's first lane, drive when roughly pointing there, stop within 4 m.
func _park_command(m: Match, t: TankState) -> TankCommand:
	var path: LanePath = m.state.lane_paths[t.team][0]
	var target := path.pos_at(path.length * 0.5)
	var to := target - t.pos
	var c := TankCommand.new()
	c.aim_point = target
	if not t.alive or to.length() < 4.0:
		return c
	var diff := SimMath.angle_diff(t.heading, SimMath.heading_of(to))
	c.steer = clampf(diff * 2.0, -1.0, 1.0)
	c.throttle = 1.0 if absf(diff) < 0.5 else 0.0
	return c


## `--gold-curve` row: the cumulative gold earned per reason of every tank at [param minute].
func _print_curve(m: Match, earned: Array[Dictionary], minute: int) -> void:
	for t in m.state.tanks:
		var d: Dictionary = earned[t.id]
		var evented := 0
		for k: String in d:
			evented += int(d[k])
		var passive := t.econ.gold - m.state.economy.start_gold - evented
		print("min %2d tank %d: wave %5d bounty %4d assist %4d depot %4d passive %5d | total %6d | gold %6d%s" % [minute, t.id,
				int(d.get("wave", 0)), int(d.get("bounty", 0)), int(d.get("assist", 0)), int(d.get("depot", 0)), passive,
				evented + passive, t.econ.gold, "" if t.alive else " (dead)"])


## `--bots NvN`: an all-bot match, then the report (see the header).
func _run_bots(db: DataDB, map_id: String, bots: String, level: String, sides: Array, minutes: float, seed_value: int, timeline: bool,
		human_idle: bool = false, stuck_list: bool = false) -> void:
	var parts := bots.split("v")
	if parts.size() != 2 or int(parts[0]) < 1 or int(parts[0]) != int(parts[1]):
		printerr("--bots takes NvN with equal sizes, e.g. 5v5")
		quit(1)
		return
	var n := int(parts[0])
	var setup := MatchSeats.make_setup(db, map_id, n, sides)
	var m := Match.new(db, setup, seed_value, false)
	if not m.errors.is_empty():
		printerr("setup problems: ", m.errors)
		quit(1)
		return
	var brains: Array[MatchBot] = []
	for seat in m.state.tanks.size():
		if human_idle and seat == 0:
			continue   # no bot: the tank stands at its HQ
		var lv := level.split(",")
		var b := MatchBot.new(db, m, seat, lv[seat % 2] if lv.size() > 1 else lv[0])
		if not b.errors.is_empty():
			printerr("bot %d: %s" % [seat, b.errors])
			quit(1)
			return
		brains.append(b)
	var hz := m.rules.tick_hz
	var ticks := int(minutes * 60.0 * float(hz))
	var kills: Array[int] = []
	var deaths: Array[int] = []
	var refused: Array[int] = []
	var bought: Array[Array] = []
	for _s in m.state.tanks.size():
		kills.append(0)
		deaths.append(0)
		refused.append(0)
		bought.append([])
	var captured: Array[String] = []
	var end_reason := "time"
	var start := Time.get_ticks_msec()
	for _n in ticks:
		var commands: Dictionary = {}
		for b in brains:
			commands[b.seat_id] = b.command_for_tick(m)
		for e in m.step(commands):
			match e.type:
				&"tank_destroyed":
					deaths[int(e.data["tank"])] += 1
					if int(e.data["by"]) >= 0:
						kills[int(e.data["by"])] += 1
				&"shop_refused":
					refused[int(e.data["tank"])] += 1
					print("  [%s] shop_refused %s" % [_clock(e.tick, hz), JSON.stringify(e.to_dict())])
				&"bought":
					if str(e.data["action"]) in ["buy_tank", "buy_upgrade"] and str(e.data["kind"]) != "engine":
						bought[int(e.data["tank"])].append("%s %s%s" % [_clock(e.tick, hz), str(e.data["id"]), "" if str(e.data["action"]) == "buy_tank" else "*"])
						if timeline:
							print("  [%s] seat %d bought %s %s" % [_clock(e.tick, hz), int(e.data["tank"]), e.data["action"], e.data["id"]])
				&"captured":
					captured.append("%s %s -> team %d" % [_clock(e.tick, hz), e.data["depot"], int(e.data["team"])])
					if timeline:
						print("  [%s] captured %s by team %d" % [_clock(e.tick, hz), e.data["depot"], int(e.data["team"])])
				&"hq_destroyed", &"match_ended":
					print("  [%s] %s %s" % [_clock(e.tick, hz), e.type, JSON.stringify(e.data)])
		if m.state.winner >= 0:
			end_reason = "hq"
			break
	var ms := maxi(Time.get_ticks_msec() - start, 1)
	print("map %s seed %d level %s %s: %d ticks (%.1f min sim) in %d ms (%.0f ticks/s)" % [map_id, seed_value, level, bots,
			m.state.tick, float(m.state.tick) / float(hz) / 60.0, ms, float(m.state.tick) * 1000.0 / float(ms)])
	print("  winner %d (2 = draw, -1 = none) by %s at %s, hash %d" % [m.state.winner, end_reason, _clock(m.state.tick, hz), m.state_hash()])
	for c in captured:
		print("  captured %s" % c)
	print("  HQ hp: team 0 %d / %d, team 1 %d / %d; depots: %s" % [m.state.hq_of(0).hp, m.state.hq_of(0).max_hp, m.state.hq_of(1).hp,
			m.state.hq_of(1).max_hp, ", ".join(m.state.depots.map(func(d: DepotState) -> String: return "%s owner %d" % [d.id, d.owner]))])
	var stuck_total := 0
	var refused_total := 0
	for b in brains:
		var t := m.state.tanks[b.seat_id]
		var shares := PackedStringArray()
		var total := 0.0
		for k: StringName in b.mode_ticks:
			total += float(b.mode_ticks[k])
		for k: StringName in b.mode_ticks:
			if int(b.mode_ticks[k]) > 0:
				shares.append("%s %d%%" % [k, roundi(100.0 * float(b.mode_ticks[k]) / maxf(total, 1.0))])
		stuck_total += b.stuck_events()
		refused_total += refused[b.seat_id]
		print("  seat %d team %d %s/%s lane %d now %s (%s): kills %d deaths %d gold %d refused %d stuck %d recalls %d trips %d stalls %d | %s | bought: %s" % [
				b.seat_id, t.team, b.target_role, b.role, b.lane, t.tank_id, t.def.loadout.get("configuration", ""), kills[b.seat_id],
				deaths[b.seat_id], t.econ.gold, refused[b.seat_id], b.stuck_events(), b.recalls, b.trips, b.stalls, ", ".join(shares),
				", ".join(bought[b.seat_id])])
	print("  stuck events %d, shop_refused %d" % [stuck_total, refused_total])
	var at: Dictionary = {}   # stuck spots rounded to 10 m cells, all seats: where the bots get stuck
	for b in brains:
		for p in b.duel.stuck_positions():
			var key := "(%d, %d)" % [roundi(p.x / 10.0) * 10, roundi(p.y / 10.0) * 10]
			at[key] = int(at.get(key, 0)) + 1
	var cells: Array = at.keys()
	cells.sort_custom(func(a: String, b: String) -> bool: return int(at[a]) > int(at[b]))
	var shown := PackedStringArray()
	for c: String in cells.slice(0, 8):
		shown.append("%s x%d" % [c, int(at[c])])
	print("  stuck spots: %s" % ", ".join(shown))
	if stuck_list:   # every stuck event (seat, x, z), for clustering by place
		for b in brains:
			for p in b.duel.stuck_positions():
				print("  stuck_at seat %d %.1f %.1f" % [b.seat_id, p.x, p.y])
	quit(0)


func _clock(tick: int, hz: int) -> String:
	var s := tick / hz
	return "%d:%02d" % [s / 60, s % 60]

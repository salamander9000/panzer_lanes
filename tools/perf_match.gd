extends SceneTree
## Headless perf check of a bot match (see tools/perf_match.sh): a fixed-seed NvN bot match steps as fast as it can; the tool times every tick
## (bot commands + `Match.step`) and reports ticks per second overall and per sim minute (does it slow down late?), the mean / p99 / max
## milliseconds per tick, counts (tanks, wave vehicles, shells, wrecks, events) per minute and the final state hash (it must equal
## `tools/match_smoke.sh --bots NvN --seed S` of the same length: the hooks never change the sim). `--profile` adds the per-phase breakdown
## through the optional `profiler` hooks of `Match`, `MatchBot` and `DuelBot` (the clock is in tools/perf_profiler.gd, not in `sim/`).
##
## Options (after `--`): `--minutes M` (15) `--seed S` (1) `--bots NvN` (5v5) `--map ID` (lanes_01) `--level easy|normal|hard` (normal)
## `--sides a,b` (germany,allies) `--profile` `--keep-log` (the game keeps the whole event log; match_smoke does not) `--csv PATH`
## (default out/perf/match_<map>_<bots>_s<seed>_<M>m.csv; `--no-csv`) `--slices N` (5; columns of the phase table).
## `--mode match|skirmish` (match): skirmish = ADR 0043 (skirmish_01 unless `--map`, no waves, all seats bots of `--tier` (2), range preset of the
## mode unless `--range short|medium|long`; the match ends at the kill score); `--range` also sets the lane match's preset (default long);
## `--endless` (skirmish): the kill target is raised out of reach so the run lasts the whole `--minutes` (a measurement option, the rules stay).

const Prof := preload("res://tools/perf_profiler.gd")


func _init() -> void:
	var map_id := ""
	var mode := "match"
	var range_id := ""
	var tier := 2
	var endless := false
	var minutes := 15.0
	var seed_value := 1
	var bots := "5v5"
	var level := "normal"
	var sides: Array = ["germany", "allies"]
	var profile := false
	var keep_log := false
	var csv_path := ""
	var write_csv := true
	var slices := 5
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		match args[i]:
			"--map":
				i += 1
				map_id = args[i]
			"--mode":
				i += 1
				mode = args[i]
			"--range":
				i += 1
				range_id = args[i]
			"--tier":
				i += 1
				tier = int(args[i])
			"--endless":
				endless = true
			"--minutes":
				i += 1
				minutes = float(args[i])
			"--seed":
				i += 1
				seed_value = int(args[i])
			"--bots":
				i += 1
				bots = args[i]
			"--level":
				i += 1
				level = args[i]
			"--sides":
				i += 1
				sides = Array(args[i].split(","))
			"--profile":
				profile = true
			"--keep-log":
				keep_log = true
			"--csv":
				i += 1
				csv_path = args[i]
			"--no-csv":
				write_csv = false
			"--slices":
				i += 1
				slices = maxi(int(args[i]), 1)
			_:
				printerr("unknown option %s" % args[i])
				quit(2)
				return
		i += 1
	var db := DataDB.new()
	var errors := db.load_dir("res://data")
	if not errors.is_empty():
		printerr("data problems: ", errors)
		quit(1)
		return
	var parts := bots.split("v")
	if parts.size() != 2 or int(parts[0]) < 1 or int(parts[0]) != int(parts[1]):
		printerr("--bots takes NvN with equal sizes, e.g. 5v5")
		quit(2)
		return
	if mode != "match" and mode != "skirmish":
		printerr("--mode takes match or skirmish")
		quit(2)
		return
	if map_id == "":
		map_id = "skirmish_01" if mode == "skirmish" else "lanes_01"
	var setup: MatchSetup = null
	if mode == "skirmish":
		setup = SkirmishSeats.make_setup(db, map_id, int(parts[0]), sides, "", tier, seed_value)   # every seat a bot, as tools/batch.sh skirmish
		setup.range_preset = range_id if range_id != "" else RangePresets.default_for(db, "skirmish")
	else:
		setup = MatchSeats.make_setup(db, map_id, int(parts[0]), sides)
		if range_id != "":
			setup.range_preset = range_id
	var m := Match.new(db, setup, seed_value, keep_log)
	if not m.errors.is_empty():
		printerr("setup problems: ", m.errors)
		quit(1)
		return
	if endless:
		m.state.kill_target = 1000000
	var brains: Array[MatchBot] = []
	for seat in m.state.tanks.size():
		var lv := level.split(",")
		var b := MatchBot.new(db, m, seat, lv[seat % 2] if lv.size() > 1 else lv[0])
		if not b.errors.is_empty():
			printerr("bot %d: %s" % [seat, b.errors])
			quit(1)
			return
		brains.append(b)
	var prof: Prof = null
	if profile:
		prof = Prof.new()
		m.profiler = prof
		for b in brains:
			b.profiler = prof
	var hz := m.rules.tick_hz
	var ticks := int(minutes * 60.0 * float(hz))
	var minute_ticks := 60 * hz
	var n_seats := brains.size()
	var seat_us := PackedInt64Array()
	seat_us.resize(n_seats)
	var tick_us := PackedInt32Array()      # per tick: bots + step
	var bots_us := PackedInt32Array()
	var step_us := PackedInt32Array()
	var worst_of := PackedStringArray()   # per tick: the longest mark (--profile)
	tick_us.resize(ticks)
	bots_us.resize(ticks)
	step_us.resize(ticks)
	worst_of.resize(ticks)
	var fighting_n := PackedInt32Array()   # per tick: seats whose mode is `fight` (an enemy tank in sight: the duel brain drives)
	fighting_n.resize(ticks)
	var rows: Array[Dictionary] = []     # one per sim minute (and a last partial one)
	var events_in_minute := 0
	var minute_start_us := Time.get_ticks_usec()
	var minute_first_tick := 0
	var run_start_us := minute_start_us
	var load_start := _loadavg()
	var cpu_start := _cpu_s()
	var done := 0
	for n in ticks:
		var t0 := Time.get_ticks_usec()
		if prof != null:
			prof.tick_begin()
			prof.reset_clock()
		var commands: Dictionary = {}
		for b in brains:
			var s0 := Time.get_ticks_usec()
			commands[b.seat_id] = b.command_for_tick(m)
			seat_us[b.seat_id] += Time.get_ticks_usec() - s0
		var t1 := Time.get_ticks_usec()
		var nf := 0
		for b in brains:
			if b.mode == MatchBot.FIGHT:
				nf += 1
		fighting_n[n] = nf
		if prof != null:
			prof.mark(&"tool.loop")
		var events := m.step(commands)
		var t2 := Time.get_ticks_usec()
		events_in_minute += events.size()
		bots_us[n] = t1 - t0
		step_us[n] = t2 - t1
		tick_us[n] = t2 - t0
		if prof != null:
			worst_of[n] = String(prof.worst_name)
		done = n + 1
		if m.state.winner >= 0:
			break
		if done % minute_ticks == 0:
			var now := Time.get_ticks_usec()
			rows.append(_row(m, done - minute_first_tick, now - minute_start_us, events_in_minute, minute_first_tick, done, tick_us, bots_us,
					step_us, rows.size() + 1))
			if prof != null:
				prof.roll()
			minute_start_us = now
			minute_first_tick = done
			events_in_minute = 0
	var end_us := Time.get_ticks_usec()
	if done > minute_first_tick:
		rows.append(_row(m, done - minute_first_tick, end_us - minute_start_us, events_in_minute, minute_first_tick, done, tick_us, bots_us,
				step_us, rows.size() + 1))
		if prof != null:
			prof.roll()
	var wall_s := float(end_us - run_start_us) / 1.0e6
	print("== perf_match: %s map %s %s level %s seed %d range %s, %d ticks (%.1f min sim), profile %s, keep_log %s" % [mode, map_id, bots, level, seed_value,
			setup.range_preset, done, float(done) / float(hz) / 60.0, "on" if profile else "off", keep_log])
	print("   load average at start %s, at end %s (other agents' tests share the 4 cores: noisy)" % [load_start, _loadavg()])
	var cpu_s := _cpu_s() - cpu_start
	print("   process CPU time %.1f s (utime + stime; wall %.1f s): %.0f ticks per CPU-second (what the speed would be without the other load)" % [cpu_s, float(end_us - run_start_us) / 1.0e6, float(done) / maxf(cpu_s, 0.001)])
	print("   %d ticks in %.1f s = %.0f ticks/s average; state hash %d; winner %d" % [done, wall_s, float(done) / wall_s, m.state_hash(), m.state.winner])
	_print_minutes(rows)
	_print_distribution(tick_us, bots_us, step_us, done, hz)
	_print_fight_split(tick_us, bots_us, step_us, fighting_n, done)
	_print_slowest(tick_us, bots_us, step_us, worst_of, done)
	var seat_line := PackedStringArray()
	var bots_total := 0
	for s in n_seats:
		seat_line.append("seat %d %.2f" % [s, float(seat_us[s]) / 1000.0 / float(done)])
		bots_total += seat_us[s]
	print("-- bot command_for_tick, ms per tick per seat (sum %.2f ms/tick = %.0f%% of the tick): %s" % [float(bots_total) / 1000.0 / float(done),
			100.0 * float(bots_total) / float(maxi(_sum(tick_us, done), 1)), ", ".join(seat_line)])
	if prof != null:
		_print_phases(prof, rows, done, slices)
	if write_csv:
		if csv_path == "":
			csv_path = "res://out/perf/match_%s_%s_s%d_%dm%s%s.csv" % [map_id, bots, seed_value, int(minutes), "_profile" if profile else "",
					"" if mode == "match" else "_" + mode]
		_write_csv(csv_path, rows, prof)
	quit(0)


## One minute (or the partial last one) of the run: speed, tick time distribution of its ticks and what exists in the match now.
func _row(m: Match, n_ticks: int, us: int, events: int, from_tick: int, to_tick: int, tick_us: PackedInt32Array, bots_us: PackedInt32Array,
		step_us: PackedInt32Array, minute: int) -> Dictionary:
	var slice := tick_us.slice(from_tick, to_tick)
	var sorted := slice.duplicate()
	sorted.sort()
	var alive := 0
	for t in m.state.tanks:
		if t.alive:
			alive += 1
	var vehicles := 0
	var structures := 0
	for u in m.state.units:
		if u.is_structure():
			structures += 1
		elif u.is_active():
			vehicles += 1
	var bsum := 0
	var ssum := 0
	for k in range(from_tick, to_tick):
		bsum += bots_us[k]
		ssum += step_us[k]
	return {
		"minute": minute, "ticks": n_ticks, "wall_us": us, "tps": float(n_ticks) * 1.0e6 / float(maxi(us, 1)),
		"ms_avg": float(us) / 1000.0 / float(n_ticks), "ms_p99": float(sorted[mini(int(float(sorted.size()) * 0.99), sorted.size() - 1)]) / 1000.0,
		"ms_max": float(sorted[sorted.size() - 1]) / 1000.0, "bots_ms": float(bsum) / 1000.0 / float(n_ticks),
		"step_ms": float(ssum) / 1000.0 / float(n_ticks), "tanks_alive": alive, "vehicles": vehicles, "structures": structures,
		"units_total": m.state.units.size(), "shells": m.state.shells.size(), "wrecks": m.state.wrecks.size(), "events_per_tick": float(events) / float(n_ticks),
		"log": m.event_log.size(),
	}


func _print_minutes(rows: Array[Dictionary]) -> void:
	print("-- per sim minute (counts at the end of the minute; bots / step = mean ms per tick)")
	print("   min  ticks/s  ms/tick   p99    max   | bots   step | tanks veh units shells wrecks ev/tick  log")
	for r in rows:
		print("   %3d  %7.0f  %7.2f %6.2f %6.2f  | %5.2f  %5.2f | %5d %3d %5d %6d %6d %7.1f %6d" % [r["minute"], r["tps"], r["ms_avg"], r["ms_p99"],
				r["ms_max"], r["bots_ms"], r["step_ms"], r["tanks_alive"], r["vehicles"], r["units_total"], r["shells"], r["wrecks"], r["events_per_tick"], r["log"]])


func _print_distribution(tick_us: PackedInt32Array, bots_us: PackedInt32Array, step_us: PackedInt32Array, n: int, hz: int) -> void:
	print("-- ms per tick over the whole run (budget at %d Hz = %.1f ms; at 60 fps one frame = 16.7 ms)" % [hz, 1000.0 / float(hz)])
	for pair: Array in [["bots + step", tick_us], ["bots only", bots_us], ["step only", step_us]]:
		var a: PackedInt32Array = (pair[1] as PackedInt32Array).slice(0, n)
		var total := _sum(a, n)
		a.sort()
		print("   %-12s mean %6.2f  p50 %6.2f  p90 %6.2f  p99 %6.2f  p99.9 %6.2f  max %6.2f" % [pair[0], float(total) / 1000.0 / float(n),
				float(a[n / 2]) / 1000.0, float(a[int(float(n) * 0.9)]) / 1000.0, float(a[int(float(n) * 0.99)]) / 1000.0,
				float(a[mini(int(float(n) * 0.999), n - 1)]) / 1000.0, float(a[n - 1]) / 1000.0])
	var over := 0
	var over_budget := 0
	var limit_us := int(1.0e6 / float(hz))
	for k in n:
		if tick_us[k] > 16667:
			over += 1
		if tick_us[k] > limit_us:
			over_budget += 1
	print("   ticks over 16.7 ms: %d (%.2f%%); over %.1f ms: %d" % [over, 100.0 * float(over) / float(n), 1000.0 / float(hz), over_budget])


## Tick cost by how many seats were in `fight` mode that tick (the tank-vs-tank fights are the expensive part of the bots).
func _print_fight_split(tick_us: PackedInt32Array, bots_us: PackedInt32Array, step_us: PackedInt32Array, fighting_n: PackedInt32Array, n: int) -> void:
	print("-- tick cost by seats in `fight` mode (an enemy tank in sight within the fight radius)")
	print("   seats    ticks   share |  mean   p99    max | bots   step")
	for range_pair: Array in [[0, 0], [1, 2], [3, 5], [6, 99]]:
		var sel := PackedInt32Array()
		var b := 0.0
		var st := 0.0
		for k in n:
			if fighting_n[k] >= int(range_pair[0]) and fighting_n[k] <= int(range_pair[1]):
				sel.append(tick_us[k])
				b += bots_us[k]
				st += step_us[k]
		if sel.is_empty():
			continue
		var total := 0.0
		for v in sel:
			total += v
		sel.sort()
		print("   %-6s %7d  %5.1f%% | %5.2f %5.2f %6.2f | %5.2f %5.2f" % ["%d..%d" % [range_pair[0], range_pair[1]] if range_pair[1] < 99 else "%d+" % range_pair[0], sel.size(),
				100.0 * float(sel.size()) / float(n), total / 1000.0 / float(sel.size()), float(sel[int(float(sel.size()) * 0.99)]) / 1000.0,
				float(sel[sel.size() - 1]) / 1000.0, b / 1000.0 / float(sel.size()), st / 1000.0 / float(sel.size())])


func _print_slowest(tick_us: PackedInt32Array, bots_us: PackedInt32Array, step_us: PackedInt32Array, worst_of: PackedStringArray, n: int) -> void:
	var order: Array[int] = []
	for k in n:
		order.append(k)
	order.sort_custom(func(a: int, b: int) -> bool: return tick_us[a] > tick_us[b])
	print("-- slowest ticks (tick: total ms = bots + step; longest single phase with --profile)")
	for k in mini(8, n):
		var t := order[k]
		print("   tick %5d (min %4.1f): %6.2f ms = %5.2f + %5.2f   %s" % [t, float(t) / 1800.0, float(tick_us[t]) / 1000.0, float(bots_us[t]) / 1000.0,
				float(step_us[t]) / 1000.0, worst_of[t]])


## The phase table: total, share and mean ms per tick of every mark, and the mean ms per tick per slice of the run.
func _print_phases(prof: Prof, rows: Array[Dictionary], n: int, slices: int) -> void:
	var total_all := 0
	for k: StringName in prof.total_us:
		total_all += int(prof.total_us[k])
	var n_buckets := prof.buckets.size()
	var per := maxi(int(ceil(float(n_buckets) / float(slices))), 1)
	var cols: Array[Array] = []   # [first bucket, last bucket (exclusive)]
	var b := 0
	while b < n_buckets:
		cols.append([b, mini(b + per, n_buckets)])
		b += per
	var head := PackedStringArray()
	for c in cols:
		head.append("min %d-%d" % [int(c[0]) + 1, int(c[1])])
	print("-- phases (marks; ms/tick = total / ticks; slice columns = mean ms/tick in those minutes)")
	print("   %-22s %9s %6s %8s %9s | %s" % ["phase", "total ms", "%", "ms/tick", "calls", " ".join(head)])
	var groups: Array = [["Match.step", "m."], ["MatchBot", "b."], ["DuelBot (inside command_for_tick)", "d."], ["tool", "tool."]]
	var names: Array[StringName] = prof.names_by_total()
	for g: Array in groups:
		var gsum := 0
		for nm in names:
			if String(nm).begins_with(g[1]):
				gsum += int(prof.total_us[nm])
		print("  [%s] %.1f ms total, %.1f%% of timed, %.2f ms/tick" % [g[0], float(gsum) / 1000.0, 100.0 * float(gsum) / float(maxi(total_all, 1)),
				float(gsum) / 1000.0 / float(n)])
		for nm in names:
			if not String(nm).begins_with(g[1]):
				continue
			var cells := PackedStringArray()
			for c in cols:
				var us := 0
				var ticks_in := 0
				for bi in range(int(c[0]), int(c[1])):
					us += prof.bucket_us(bi, nm)
					ticks_in += int(rows[bi]["ticks"])
				cells.append("%7.3f" % (float(us) / 1000.0 / float(maxi(ticks_in, 1))))
			print("   %-22s %9.1f %5.1f%% %8.3f %9d | %s" % [nm, float(prof.total_us[nm]) / 1000.0, 100.0 * float(prof.total_us[nm]) / float(maxi(total_all, 1)),
					float(prof.total_us[nm]) / 1000.0 / float(n), prof.calls[nm], " ".join(cells)])


func _write_csv(path: String, rows: Array[Dictionary], prof: Prof) -> void:
	var dir := path.get_base_dir()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	if path.begins_with("res://out/") and not FileAccess.file_exists("res://out/.gdignore"):
		FileAccess.open("res://out/.gdignore", FileAccess.WRITE).close()   # Godot would import the CSVs of out/ as translations
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		printerr("cannot write %s" % path)
		return
	var keys: Array[String] = ["minute", "ticks", "tps", "ms_avg", "ms_p99", "ms_max", "bots_ms", "step_ms", "tanks_alive", "vehicles", "structures",
			"units_total", "shells", "wrecks", "events_per_tick", "log"]
	var names: Array[StringName] = []
	if prof != null:
		names = prof.names_by_total()
	var head := PackedStringArray(keys)
	for nm in names:
		head.append("ms_tick:" + String(nm))
	f.store_line(",".join(head))
	for i in rows.size():
		var cells := PackedStringArray()
		for k in keys:
			cells.append(str(rows[i][k]))
		for nm in names:
			cells.append("%.4f" % (float(prof.bucket_us(i, nm)) / 1000.0 / float(rows[i]["ticks"])))
		f.store_line(",".join(cells))
	f.close()
	print("   csv: %s" % ProjectSettings.globalize_path(path))


static func _sum(a: PackedInt32Array, n: int) -> int:
	var s := 0
	for k in n:
		s += a[k]
	return s


## "1.2 3.4 5.6" (1 / 5 / 15 min load average of the machine).
static func _loadavg() -> String:
	var f := FileAccess.open("/proc/loadavg", FileAccess.READ)
	if f == null:
		return "?"
	return " ".join(f.get_line().split(" ").slice(0, 3))


## CPU seconds of this process so far (utime + stime from /proc/self/stat; 100 clock ticks per second).
static func _cpu_s() -> float:
	var f := FileAccess.open("/proc/self/stat", FileAccess.READ)
	if f == null:
		return 0.0
	var line := f.get_line()
	var fields := line.substr(line.rfind(")") + 2).split(" ")   # after "pid (comm) ": field 3 is state; utime / stime are fields 14 / 15
	return (float(fields[11]) + float(fields[12])) / 100.0

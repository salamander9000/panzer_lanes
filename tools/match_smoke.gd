extends SceneTree
## Headless smoke run of match mode (no bots, no tanks or idle tanks): waves fight each other, structures shoot.
## Run via tools/match_smoke.sh [--map lanes_01] [--minutes 3] [--seed 1] [--tanks 0|1|2] [--print-events]
## Prints waves spawned, units destroyed, depot owners, the winner, the state hash and the speed.


func _init() -> void:
	var map_id := "lanes_01"
	var minutes := 3.0
	var seed_value := 1
	var tanks := 0
	var print_events := false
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
		i += 1
	var db := DataDB.new()
	var errors := db.load_dir("res://data")
	if not errors.is_empty():
		printerr("data problems: ", errors)
		quit(1)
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
	for _n in ticks:
		for e in m.step({}):
			counts[String(e.type)] = int(counts.get(String(e.type), 0)) + 1
			if print_events and not (e.type in [&"shell_hit", &"unit_shot", &"shell_expired", &"capture_progress"]):
				print(JSON.stringify(e.to_dict()))
		if m.state.winner >= 0:   # a finished match no longer steps (no events, the tick stays): stop looping
			break
	var ms := maxi(Time.get_ticks_msec() - start, 1)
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
	print("  units now %d (alive vehicles %d), winner %d (%d = draw), hash %d" % [m.state.units.size(), alive, m.state.winner, MatchState.DRAW, m.state_hash()])
	quit(0)

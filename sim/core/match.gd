class_name Match
extends RefCounted
## One deterministic match: builds the typed defs once, owns the [MatchState] and steps it one tick at a time.
##
## [codeblock]
## var setup := MatchSetup.new()
## setup.map_id = "duel_arena"
## setup.start = "headon"
## setup.add_seat(0, "pz4h")
## setup.add_seat(1, "m4_75", {"gun": "m3_75"})   # optional loadout: configuration, gun, kit, engine ids
## var m := Match.new(db, setup, 1234)
## var events: Array[SimEvent] = m.step({0: TankCommand.make(1.0), 1: cmd1})
## [/codeblock]
##
## Same data + setup + seed + command stream always gives the same events and [method state_hash].

## Problems found while setting the match up (unknown map / tank / start, not enough starts); empty = ok. With
## errors the match has no tanks.
var errors: PackedStringArray = PackedStringArray()
var rules: SimRules = null
## Tank defs by seat index (= tank id in the match), each composed from the tank data and the seat loadout.
var defs: Array[TankDef] = []
var state: MatchState = MatchState.new()
## Every event since tick 0.
var event_log: Array[SimEvent] = []
var seed_value: int = 0
## False: [member event_log] is not appended to (long batches); [method step] still returns the events.
var keep_log: bool = true


## [param db] must be loaded and valid. [param seed] seeds the match's only random stream (also when the setup has
## errors). [param p_keep_log] false skips the event log.
func _init(db: DataDB, setup: MatchSetup, p_seed: int, p_keep_log: bool = true) -> void:
	seed_value = p_seed
	keep_log = p_keep_log
	state.rng.seed = p_seed
	errors = Match.check_setup(db, setup)
	if not errors.is_empty():
		return
	rules = SimRules.from_dicts(db.rules("sim"), db.rules("armour"))
	state.map = MapDef.from_dict(setup.map_id, db.map(setup.map_id), rules)
	var tank_defs: Dictionary = {}
	var scenario := setup.start
	if scenario == "random":
		var names := state.map.start_names()
		scenario = names[state.rng.randi_range(0, names.size() - 1)]
	state.start_name = scenario
	var used: Dictionary = {}   # team -> number of seats placed
	for i in setup.seats.size():
		var seat: Dictionary = setup.seats[i]
		var tank_id: String = seat["tank_id"]
		var loadout: Dictionary = seat.get("loadout", {})
		var pen_mult := float(seat.get("pen_mult", 1.0))
		# one def per distinct (tank, loadout, pen_mult); seats that match share it
		var def_key := "%s|%s|%s|%s|%s|%s" % [tank_id, loadout.get("configuration", ""), loadout.get("gun", ""),
				loadout.get("kit", ""), loadout.get("engine", ""), str(pen_mult)]
		if not tank_defs.has(def_key):
			var composed := TankDef.compose(db, tank_id, loadout, rules, pen_mult)
			if setup.reverse_steer_inverted_override >= 0:
				composed.reverse_steer_inverted = setup.reverse_steer_inverted_override == 1
			tank_defs[def_key] = composed
		var team: int = seat["team"]
		var k: int = used.get(team, 0)
		used[team] = k + 1
		var entry := Match._nth_start(state.map.starts[scenario], team, k)
		var def: TankDef = tank_defs[def_key]
		defs.append(def)
		state.tanks.append(TankState.spawn(i, team, def, entry["pos"], entry["heading"]))


## Problems with [param setup] against [param db] (empty = fine): unknown map, tank or start scenario, no seats, a seat
## team that is not the integer 0 or 1, an invalid seat loadout ([method TankDef.check_loadout]), a pen multiplier
## that is not positive, a reverse-steering override outside -1..1,
## or fewer start entries in the scenario than seats of a team.
static func check_setup(db: DataDB, setup: MatchSetup) -> PackedStringArray:
	var out := PackedStringArray()
	if not db.has_map(setup.map_id):
		out.append("unknown map '%s'" % setup.map_id)
		return out
	if setup.seats.is_empty():
		out.append("no seats")
	if setup.reverse_steer_inverted_override < -1 or setup.reverse_steer_inverted_override > 1:
		out.append("reverse_steer_inverted_override must be -1, 0 or 1, got %d" % setup.reverse_steer_inverted_override)
	for seat in setup.seats:
		if not db.has_tank(seat["tank_id"]):
			out.append("unknown tank '%s'" % seat["tank_id"])
		else:
			out.append_array(TankDef.check_loadout(db, seat["tank_id"], seat.get("loadout", {})))
		if float(seat.get("pen_mult", 1.0)) <= 0.0:
			out.append("seat pen multiplier must be above 0, got %s" % str(seat.get("pen_mult")))
		var team: Variant = seat["team"]
		if typeof(team) != TYPE_INT or (team != 0 and team != 1):
			out.append("seat team must be the integer 0 or 1, got %s" % str(team))
	if not out.is_empty():
		return out
	var starts: Dictionary = db.map(setup.map_id)["starts"]
	var scenarios: Array[String] = []
	if setup.start == "random":
		for k: String in starts:
			scenarios.append(k)
	elif starts.has(setup.start):
		scenarios.append(setup.start)
	else:
		out.append("map '%s' has no start '%s'" % [setup.map_id, setup.start])
	for scenario in scenarios:
		for team in [0, 1]:
			var need := 0
			for seat in setup.seats:
				if seat["team"] == team:
					need += 1
			var have := 0
			for entry: Dictionary in starts[scenario]:
				if int(entry["team"]) == team:
					have += 1
			if need > have:
				out.append("start '%s' has %d places for team %d, %d seats" % [scenario, have, team, need])
	return out


static func _nth_start(entries: Array, team: int, k: int) -> Dictionary:
	var n := 0
	for e: Dictionary in entries:
		if e["team"] == team:
			if n == k:
				return e
			n += 1
	return {}


## Advances the match by one tick and returns that tick's events (also appended to [member event_log]).
## [param commands]: tank id -> [TankCommand]; a tank without an entry keeps its throttle, steer and aim and does
## not fire. Dead tanks ignore commands. Non-finite throttle / steer count as 0, a non-finite aim point is ignored
## (the previous aim stays).
##
## Tick order:
## 1. store `prev_*` (interpolation), apply commands (clamp throttle / steer);
## 2. movement of every living tank (by id);
## 3. collision: tank vs obstacle / wreck / bounds, then tank pairs i < j, [constant Collision.ITERATIONS] passes;
## 4. turret traverse (hull carry first);
## 5. reload, dispersion bloom, fire (by id; two rng draws per shot: yaw error, then elevation error; the shell starts
##    at the muzzle, elevated through the aimed point of [ShellAim], see [Gun.update]);
## 6. every shell in id order (new ones too) sweeps its 3D tick segment: hits, damage at once (plus the spread draws of
##    the armour rules, when on), kills create wrecks;
## 7. wrecks past their lifetime are removed (`wreck_expired`);
## 8. `tick += 1`. Events carry the tick they happened in.
func step(commands: Dictionary = {}) -> Array[SimEvent]:
	var events: Array[SimEvent] = []
	if not errors.is_empty():
		return events
	var fire_cmd: Array[bool] = []
	# 1
	for t in state.tanks:
		t.prev_pos = t.pos
		t.prev_heading = t.heading
		t.prev_turret_yaw = t.turret_yaw
		var fire := false
		var cmd: Variant = commands.get(t.id)
		if t.alive and cmd is TankCommand:
			# non-finite input (NaN / inf from a buggy bot) must never reach the state
			var c: TankCommand = cmd
			t.throttle = clampf(c.throttle, -1.0, 1.0) if is_finite(c.throttle) else 0.0
			t.steer = clampf(c.steer, -1.0, 1.0) if is_finite(c.steer) else 0.0
			if is_finite(c.aim_point.x) and is_finite(c.aim_point.y):
				t.aim_point = c.aim_point
				t.has_aim = true
			fire = c.fire
		fire_cmd.append(fire)
	# 2
	for t in state.tanks:
		if t.alive:
			Movement.step(t, rules)
	# 3
	Collision.resolve_all(state, rules, events)
	# 4, 5
	var turret_steps: Array[float] = []
	for t in state.tanks:
		turret_steps.append(Turret.step(t, rules) if t.alive else 0.0)
	for t in state.tanks:
		if not t.alive:
			continue
		var shell := Gun.update(t, fire_cmd[t.id], turret_steps[t.id], rules, state.rng, state)
		if shell != null:
			shell.id = state.next_shell_id
			state.next_shell_id += 1
			state.shells.append(shell)
			events.append(SimEvent.new(state.tick, &"shot_fired", {
				"tank": t.id, "shell": shell.id, "pos": SimEvent.vec(shell.pos), "dir": SimEvent.vec(shell.dir),
				"ammo": shell.ammo, "hit_height": shell.hit_height, "aim_target": shell.aim_target,
				"aim_height": shell.aim_height, "hull_down": shell.aim_hull_down,
				"elevation_deg": shell.launch_elevation_deg, "reachable": shell.reachable, "clamped": shell.clamped,
			}))
	# 6
	Shells.step_all(state, rules, events)
	# 7
	var kept: Array[WreckState] = []
	for w in state.wrecks:
		if w.expires_tick >= 0 and state.tick >= w.expires_tick:
			events.append(SimEvent.new(state.tick, &"wreck_expired", {"tank": w.tank_id, "obstacle": w.id}))
		else:
			kept.append(w)
	state.wrecks = kept
	# 8
	state.tick += 1
	if keep_log:
		event_log.append_array(events)
	return events


## Hash over every state field (tick, rng, tanks, shells, wrecks, contacts), for determinism tests and desync checks.
func state_hash() -> int:
	var ctx := HashCtx.new()
	state.hash_into(ctx)
	return ctx.digest()

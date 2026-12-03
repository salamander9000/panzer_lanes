extends GutTest
## Match setup, events, hashing, determinism on the real data (pz4h vs m4_75 on duel_arena) and smoke tests.

var _db: DataDB


func before_all() -> void:
	_db = DataDB.new()
	var errors := _db.load_dir("res://data")
	assert_eq(errors, PackedStringArray(), "res://data must validate")


func after_each() -> void:
	SimTestUtil.cleanup()


func _setup(start: String = "headon", a: String = "pz4h", b: String = "m4_75") -> MatchSetup:
	var s := MatchSetup.new()
	s.map_id = "duel_arena"
	s.start = start
	s.add_seat(0, a)
	s.add_seat(1, b)
	return s


## Scripted commands for tick `tick`: both tanks drive, weave and aim at each other; tank 0 fires whenever loaded, tank 1
## on a 2 s cycle.
func _script(m: Match, tick: int) -> Dictionary:
	var a := m.state.tanks[0]
	var b := m.state.tanks[1]
	var t := float(tick) / 30.0
	var c0 := TankCommand.make(1.0 if tick % 400 < 300 else -0.5, sin(t * 0.7), b.pos, true)
	var c1 := TankCommand.make(0.4 if tick % 300 < 200 else 0.0, cos(t * 0.5), a.pos, tick % 60 < 30)
	return {0: c0, 1: c1}


## The headon starts are 120 m apart, beyond the guns' `max_range_m` (35-50 m, ADR 0016 / 0045): move both tanks onto the
## corridor (40 m apart) so that scripted shots can hit.
func _close_in(m: Match) -> void:
	SimTestUtil.place(m, 0, Vector2(0, 20), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -20), 180.0)


func _run_script(seed: int, ticks: int = 1800) -> Match:
	var m := Match.new(_db, _setup(), seed)
	_close_in(m)
	for i in ticks:
		m.step(_script(m, i))
	return m


func _log_dicts(m: Match) -> Array:
	var out: Array = []
	for e in m.event_log:
		out.append(e.to_dict())
	return out


# --- setup ----------------------------------------------------------------------------------------------------

func test_setup_places_tanks_on_their_starts() -> void:
	var m := Match.new(_db, _setup("headon"), 1)
	assert_eq(m.errors, PackedStringArray())
	assert_eq(m.state.tanks.size(), 2)
	assert_eq(m.state.tanks[0].tank_id, "pz4h")
	assert_eq(m.state.tanks[0].team, 0)
	assert_eq(m.state.tanks[0].pos, Vector2(0, 60))
	assert_eq(m.state.tanks[0].heading, 0.0)
	assert_eq(m.state.tanks[1].pos, Vector2(0, -60))
	assert_almost_eq(m.state.tanks[1].heading, PI, 1e-9)
	assert_gt(m.defs[1].max_hp, 0)
	assert_eq(m.state.tanks[1].hp, m.defs[1].max_hp, "a tank spawns at its full hp")
	assert_eq(m.state.tanks[0].turret_yaw, m.state.tanks[0].heading)
	assert_eq(m.state.start_name, "headon")


func test_seat_takes_kth_start_of_its_team() -> void:
	var opts := {"map_mut": func(d: Dictionary) -> void:
		d["starts"]["a"] = [
			{"team": 1, "pos": [10, 0], "heading_deg": 0},
			{"team": 0, "pos": [20, 0], "heading_deg": 0},
			{"team": 0, "pos": [30, 0], "heading_deg": 0},
			{"team": 1, "pos": [40, 0], "heading_deg": 0},
		]}
	var m := SimTestUtil.new_match(opts, [[0, "t_med"], [1, "t_med"], [0, "t_heavy"], [1, "t_med"]])
	assert_eq(m.errors, PackedStringArray())
	assert_eq(m.state.tanks[0].pos.x, 20.0, "first team-0 seat -> first team-0 entry")
	assert_eq(m.state.tanks[1].pos.x, 10.0)
	assert_eq(m.state.tanks[2].pos.x, 30.0, "second team-0 seat -> second team-0 entry")
	assert_eq(m.state.tanks[3].pos.x, 40.0)


func test_setup_errors() -> void:
	var s := _setup()
	s.add_seat(0, "pz4h")   # three seats, but the scenario has one entry per team
	var m := Match.new(_db, s, 1)
	assert_false(m.errors.is_empty(), "not enough starts for team 0")
	assert_eq(m.state.tanks.size(), 0)
	assert_eq(m.step({}).size(), 0, "a match with errors does nothing")
	var s2 := _setup("nope")
	assert_false(Match.new(_db, s2, 1).errors.is_empty(), "unknown start")
	var s3 := _setup()
	s3.map_id = "nope"
	assert_false(Match.new(_db, s3, 1).errors.is_empty(), "unknown map")
	var s4 := _setup("headon", "pz4h", "nope")
	assert_false(Match.new(_db, s4, 1).errors.is_empty(), "unknown tank")
	assert_false(Match.new(_db, MatchSetup.new(), 1).errors.is_empty())


func test_random_start_uses_the_match_rng() -> void:
	var seen: Dictionary = {}
	for seed in 12:
		var m := Match.new(_db, _setup("random"), seed)
		assert_eq(m.errors, PackedStringArray())
		seen[m.state.start_name] = true
		var again := Match.new(_db, _setup("random"), seed)
		assert_eq(again.state.start_name, m.state.start_name, "same seed, same scenario")
		assert_eq(again.state_hash(), m.state_hash())
	assert_eq(seen.size(), 2, "both scenarios of duel_arena show up over 12 seeds")


# --- events ----------------------------------------------------------------------------------------------------

func test_events_are_plain_data_with_sorted_keys() -> void:
	var m := _run_script(5, 600)
	assert_gt(m.event_log.size(), 0)
	for e in m.event_log:
		var d := e.to_dict()
		assert_eq(d.keys(), ["tick", "type", "data"])
		var keys: Array = (d["data"] as Dictionary).keys()
		var sorted := keys.duplicate()
		sorted.sort()
		assert_eq(keys, sorted, "sorted data keys (%s)" % d["type"])
		for k: String in d["data"]:
			assert_true(_plain(d["data"][k]), "%s.%s is ints / floats / strings / bools / arrays of those" % [d["type"], k])


func _plain(v: Variant) -> bool:
	match typeof(v):
		TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_BOOL:
			return true
		TYPE_ARRAY:
			for item: Variant in v:
				if not _plain(item):
					return false
			return true
	return false


func test_event_payloads_of_a_shot_and_a_hit() -> void:
	var m := _run_script(3, 900)
	var shots := SimTestUtil.of_type(m.event_log, &"shot_fired")
	var hits := SimTestUtil.of_type(m.event_log, &"shell_hit")
	assert_gt(shots.size(), 0)
	assert_gt(hits.size(), 0, "the scripted duel produces hits")
	for key in ["tank", "shell", "pos", "dir", "ammo"]:
		assert_true(shots[0].data.has(key), "shot_fired.%s" % key)
	for key in ["shell", "owner", "target", "part", "face", "impact_deg", "effective_mm", "pen", "result", "damage", "point"]:
		assert_true(hits[0].data.has(key), "shell_hit.%s" % key)


# --- hashing and determinism --------------------------------------------------------------------------------

func test_same_seed_and_commands_give_identical_log_and_hash_60s() -> void:
	var a := _run_script(1234)
	var b := _run_script(1234)
	assert_eq(a.state.tick, 1800)
	assert_gt(SimTestUtil.of_type(a.event_log, &"shell_hit").size(), 0, "the script makes hits")
	assert_gt(SimTestUtil.of_type(a.event_log, &"shot_fired").size(), 10, "both tanks keep shooting")
	assert_ne(a.state_hash(), Match.new(_db, _setup(), 1234).state_hash(), "state moved on")
	assert_eq(_log_dicts(a), _log_dicts(b), "identical event log")
	assert_eq(a.state_hash(), b.state_hash(), "identical state hash")


func test_different_seed_changes_shots() -> void:
	var a := _run_script(1, 300)
	var b := _run_script(2, 300)
	var sa := SimTestUtil.of_type(a.event_log, &"shot_fired")
	var sb := SimTestUtil.of_type(b.event_log, &"shot_fired")
	assert_gt(sa.size(), 0)
	var differs := sa.size() != sb.size()
	for i in mini(sa.size(), sb.size()):
		if sa[i].data["dir"] != sb[i].data["dir"]:
			differs = true
	assert_true(differs, "a different seed changes at least one shot direction")
	assert_ne(a.state_hash(), b.state_hash())


func test_hash_follows_every_kind_of_state() -> void:
	var m := Match.new(_db, _setup(), 1)
	var base := m.state_hash()
	assert_eq(Match.new(_db, _setup(), 1).state_hash(), base, "equal state, equal hash")
	var t := m.state.tanks[0]
	var orig := t.pos
	t.pos.x += 0.001
	assert_ne(m.state_hash(), base, "position")
	t.pos = orig
	assert_eq(m.state_hash(), base)
	t.hp -= 1
	assert_ne(m.state_hash(), base, "hp")
	t.hp += 1
	m.state.rng.randf()
	assert_ne(m.state_hash(), base, "rng state")
	var m2 := Match.new(_db, _setup(), 1)
	m2.step({0: TankCommand.make(0.0, 0.0, Vector2(0, -1000), true)})
	var with_shell := m2.state_hash()
	m2.state.shells[0].travelled += 0.5
	assert_ne(m2.state_hash(), with_shell, "shell")
	var m3 := Match.new(_db, _setup(), 1)
	m3.state.contacts.append("o:0:x")
	assert_ne(m3.state_hash(), base, "contacts")


func test_commands_do_not_leak_between_matches() -> void:
	var a := _run_script(9, 200)
	var other := _run_script(77, 200)   # a second match in between changes nothing about the first
	var b := _run_script(9, 200)
	assert_eq(a.state_hash(), b.state_hash())
	assert_ne(a.state_hash(), other.state_hash())


# --- smoke and speed ---------------------------------------------------------------------------------------

func test_every_real_tank_spawns_and_fires_one_shell() -> void:
	for id in _db.tank_ids():
		var s := MatchSetup.new()
		s.map_id = "duel_arena"
		s.start = "headon"
		s.add_seat(0, id)
		s.add_seat(1, "pz4h")
		var m := Match.new(_db, s, 1)
		assert_eq(m.errors, PackedStringArray(), id)
		var events := m.step({0: TankCommand.make(0.0, 0.0, Vector2(0, -1000), true)})
		var shots := SimTestUtil.of_type(events, &"shot_fired")
		assert_eq(shots.size(), 1, "%s fires" % id)
		assert_eq(m.state.shells.size() + SimTestUtil.of_type(events, &"shell_hit").size(), 1, id)
		for i in 60:
			m.step({})
		var gun := m.state.tanks[0].def.gun
		if gun.is_magazine():
			# a magazine gun is not reloading after one round: the pause to the next round is over, one round is gone
			assert_eq(m.state.tanks[0].mag_left, gun.mag_rounds - 1, "%s: one round of the clip fired" % id)
			assert_false(m.state.tanks[0].mag_reloading(), "%s is not reloading the magazine" % id)
		else:
			# 1 tick of the shot + 60 ticks later: the reload has run down by that much (still > 0 for a long reload)
			assert_almost_eq(m.state.tanks[0].reload_left_s, maxf(0.0, gun.reload_s - 60.0 * m.rules.dt), 1e-6, "%s reload" % id)


func test_real_tanks_hit_each_other_head_on() -> void:
	# Pz IV vs M4 at 40 m, both standing, each aiming at the other: at least one real pen / partial / chip hit
	var m := Match.new(_db, _setup(), 7)
	_close_in(m)
	var hits := 0
	for i in 600:
		var ev := m.step({
			0: TankCommand.make(0.0, 0.0, m.state.tanks[1].pos, true),
			1: TankCommand.make(0.0, 0.0, m.state.tanks[0].pos, true),
		})
		hits += SimTestUtil.of_type(ev, &"shell_hit").size()
	assert_gt(hits, 0)
	assert_lt(m.state.tanks[0].hp + m.state.tanks[1].hp, 1200)


func test_speed_of_a_60s_duel() -> void:
	var started := Time.get_ticks_usec()
	var m := _run_script(11)
	var secs := float(Time.get_ticks_usec() - started) / 1.0e6
	gut.p("1800 ticks of a two-tank duel: %.3f s = %d ticks/s" % [secs, int(1800.0 / maxf(secs, 1.0e-6))])
	assert_eq(m.state.tick, 1800)
	assert_lt(secs, 10.0, "very loose bound against CI noise; the real number is printed above")


func test_duel_arena_start_lines_are_clear() -> void:
	var map := MapDef.from_dict("duel_arena", _db.map("duel_arena"), SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	for name in map.start_names():
		var entries: Array = map.starts[name]
		var p0: Vector2 = entries[0]["pos"]
		var p1: Vector2 = entries[1]["pos"]
		for ob in map.obstacles:
			# widen the line to the tank width by testing three parallel lines
			var side := (p1 - p0).orthogonal().normalized() * 1.5
			for off in [-side, Vector2.ZERO, side]:
				assert_false(Sweep.segment_vs_poly(p0 + off, p1 + off, ob.poly)["hit"], "%s: %s blocks the line" % [name, ob.id])
		assert_between(p0.distance_to(p1), 70.0, 125.0, "%s distance" % name)


func test_seat_team_must_be_integer_zero_or_one() -> void:
	for bad: Variant in [2, -1, 0.5, "0"]:
		var s := _setup()
		s.seats[0]["team"] = bad
		var m := Match.new(_db, s, 1)
		assert_false(m.errors.is_empty(), "team %s rejected" % str(bad))
		assert_eq(m.state.tanks.size(), 0)


func test_rng_is_seeded_even_when_the_setup_has_errors() -> void:
	var s := _setup("nope")
	var m := Match.new(_db, s, 4242)
	assert_false(m.errors.is_empty())
	assert_eq(m.state.rng.seed, 4242)


func test_non_finite_commands_are_sanitised() -> void:
	var m := Match.new(_db, _setup(), 1)
	var t := m.state.tanks[0]
	m.step({0: TankCommand.make(1.0, 0.5, Vector2(0, -100))})
	var aim := t.aim_point
	m.step({0: TankCommand.make(NAN, INF, Vector2(NAN, 5.0))})
	assert_eq(t.throttle, 0.0, "NaN throttle -> 0")
	assert_eq(t.steer, 0.0, "inf steer -> 0")
	assert_eq(t.aim_point, aim, "non-finite aim point keeps the previous aim")
	for i in 20:
		m.step({0: TankCommand.make(NAN, NAN, Vector2(INF, NAN), true)})
	assert_true(is_finite(t.pos.x) and is_finite(t.pos.y) and is_finite(t.heading) and is_finite(t.speed))
	assert_true(is_finite(t.turret_yaw))


func test_keep_log_false_skips_the_log_but_not_the_events() -> void:
	var a := Match.new(_db, _setup(), 5, false)
	var b := Match.new(_db, _setup(), 5, true)
	var events := 0
	for i in 300:
		events += a.step(_script(a, i)).size()
		b.step(_script(b, i))
	assert_eq(a.event_log.size(), 0)
	assert_eq(events, b.event_log.size(), "step still returns the events")
	assert_gt(events, 0)
	assert_eq(a.state_hash(), b.state_hash(), "the log does not change the sim")

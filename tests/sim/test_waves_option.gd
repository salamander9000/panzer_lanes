extends GutTest
## The Waves option of the lane match (ADR 0045; `MatchSetup.waves`, `data/rules/match.json` `wave_profiles`): `off` spawns nothing, `light` the light
## composition at its interval, `normal` the file's own waves (the default); an unknown profile is a setup error; the bots do not wait for a wave that never
## comes; and the match runs at the default `short` range preset.

var _db: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.load_db()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _setup(waves: String = "normal", per_team: int = 1) -> MatchSetup:
	var s := MatchSeats.make_setup(_db, "lanes_01", per_team, ["germany", "allies"])
	s.waves = waves
	return s


## The `wave_spawned` events of [param ticks] ticks of a match with [param waves].
func _wave_events(waves: String, ticks: int) -> Array[SimEvent]:
	var m := Match.new(_db, _setup(waves), 1)
	assert_eq(m.errors, PackedStringArray(), "setup " + waves)
	var out: Array[SimEvent] = []
	for i in ticks:
		out.append_array(SimTestUtil.of_type(m.step({}), &"wave_spawned"))
	return out


func test_the_default_is_normal_and_the_range_is_short() -> void:
	var s := MatchSetup.new()
	assert_eq(s.waves, "normal")
	assert_eq(s.range_preset, "short", "the match runs at the game scale by default (ADR 0045)")
	var m := Match.new(_db, _setup(), 1)
	assert_eq(m.rules.range_scale, 1.0)
	assert_eq(m.rules.vision_default_m, 50.0)
	assert_true(m.state.match_rules.waves_on)
	assert_eq(m.state.match_rules.waves_profile, "normal")


func test_off_spawns_no_wave_at_all() -> void:
	var m := Match.new(_db, _setup("off"), 1)
	assert_false(m.state.match_rules.waves_on)
	var vehicles := 0
	for i in 5400:   # 3 minutes: the first wave of every other profile comes at 30 s
		for e in m.step({}):
			assert_ne(e.type, &"wave_spawned")
			assert_ne(e.type, &"unit_spawned")
	for u in m.state.units:
		vehicles += 0 if u.is_structure() else 1
	assert_eq(vehicles, 0, "only the structures stand on the map")
	assert_true(m.state.hq_of(0) != null and m.state.hq_of(1) != null)
	assert_eq(MatchHud.next_wave_tick(m.state, 0), -1, "no wave countdown")


func test_normal_is_the_waves_of_the_file() -> void:
	var evs := _wave_events("normal", 181 * 30)   # waves at 30, 60 .. 180 s; lanes_01 has 2 lanes: one `wave_spawned` per team and lane
	assert_eq(evs.size(), 6 * 2 * 2)
	assert_eq(evs[0].tick, 30 * 30)
	assert_eq(evs[4].tick, 60 * 30, "interval 30 s")
	assert_eq((evs[0].data["units"] as Array).size(), 4, "fast + armoured car + 2 autocannons per lane")
	assert_eq((evs[8].data["units"] as Array).size(), 5, "the 3rd wave adds an AT half-track")
	var mr := MatchRules.from_dict(_db.rules("match"), 30)
	assert_eq(mr.wave_slots(0, 0), ["fast", "armoured_car", "autocannon", "autocannon"] as Array[String])
	assert_eq(mr.wave_slots(2, 0).size(), 5)
	assert_eq(mr.waves_profile, "normal")


func test_light_spawns_the_light_composition_at_its_interval() -> void:
	var evs := _wave_events("light", 181 * 30)   # waves at 30, 80, 130, 180 s
	assert_eq(evs.size(), 4 * 2 * 2)
	assert_eq(evs[0].tick, 30 * 30, "the first wave at 30 s")
	assert_eq(evs[4].tick, 80 * 30, "then every 50 s")
	assert_eq(evs[8].tick, 130 * 30)
	assert_eq((evs[0].data["units"] as Array).size(), 3, "fast + armoured car + 1 autocannon per lane")
	assert_eq((evs[4].data["units"] as Array).size(), 4, "the 2nd wave adds a light siege")
	assert_eq((evs[8].data["units"] as Array).size(), 4, "the 3rd wave adds an AT half-track")
	var mr := MatchRules.from_dict(_db.rules("match"), 30, "light")
	assert_eq(mr.wave_slots(0, 0), ["fast", "armoured_car", "autocannon"] as Array[String])
	assert_eq(mr.wave_slots(2, 0), ["fast", "armoured_car", "autocannon", "at_halftrack"] as Array[String])
	assert_eq(mr.wave_slots(1, 600 * 30 - 1), ["fast", "armoured_car", "autocannon", "light_siege"] as Array[String])
	assert_eq(mr.wave_slots(2, 600 * 30), ["fast", "armoured_car", "autocannon", "autocannon", "at_halftrack"] as Array[String], "+1 autocannon after 600 s")
	assert_eq(mr.wave_slots(2, 1800 * 30).size(), 5, "growth is capped at +1")
	assert_eq(mr.super_add, [{"slot": "autocannon", "count": 1}] as Array[Dictionary], "a super wave adds one autocannon")
	assert_eq(mr.super_hp_mult, 2.0, "the multipliers of the file stay")
	assert_eq(mr.wave_interval_ticks, 50 * 30)
	assert_eq(mr.first_wave_ticks, 30 * 30)


func test_unknown_waves_are_a_setup_error_and_the_ids_are_data() -> void:
	var s := _setup("huge")
	var errs := Match.check_setup(_db, s)
	assert_eq(errs.size(), 1)
	assert_string_contains(errs[0], "unknown waves 'huge'")
	assert_eq(MatchRules.wave_profile_ids(_db.rules("match")), ["off", "normal", "light"] as Array[String])
	for id in MatchRules.wave_profile_ids(_db.rules("match")):
		assert_eq(Match.check_setup(_db, _setup(id)), PackedStringArray(), id)
	var sk := SkirmishSeats.make_setup(_db, "skirmish_01", 1, ["germany", "allies"], "pz4g", 2, 1)
	sk.waves = "huge"
	assert_eq(Match.check_setup(_db, sk), PackedStringArray(), "a skirmish has no waves: the option is not read")


func test_the_light_match_has_fewer_wave_vehicles_than_the_normal_one() -> void:
	var counts := {}
	for waves in ["light", "normal"]:
		var m := Match.new(_db, _setup(waves), 1)
		var n := 0
		for i in 30 * 30 * 3:
			for e in m.step({}):
				if e.type == &"unit_spawned":
					n += 1
		counts[waves] = n
	assert_gt(int(counts["light"]), 0)
	assert_lt(int(counts["light"]), int(counts["normal"]))


func test_a_strong_team_does_not_wait_for_a_wave_that_never_comes() -> void:
	# waves off: the capture gate is open for a strong team, so the bots go for the enemy depot; with a stream of waves they would hold at the rally spot
	var m := Match.new(_db, MatchSeats.make_setup(_db, "lanes_01", 3, ["germany", "allies"]), 1, false)
	var setup_off := MatchSeats.make_setup(_db, "lanes_01", 3, ["germany", "allies"])
	setup_off.waves = "off"
	var m_off := Match.new(_db, setup_off, 1, false)
	var modes := {}
	for mm: Match in [m, m_off]:
		for u in mm.state.units:
			u.reload_left_s = 1.0e9
		for t in mm.state.tanks:
			if t.team == 0:   # team 0 sits (alive, no bot) in a corner of the map: no push (the advantage rule), nobody fights team 1
				SimTestUtil.place(mm, t.id, Vector2(-280.0, 140.0 - 4.0 * float(t.id)), 90.0)
		var bots: Array[MatchBot] = []
		for seat in mm.state.tanks.size():
			if mm.state.tanks[seat].team == 1:
				bots.append(MatchBot.new(_db, mm, seat, "normal"))
		var capture_ticks := 0
		for i in 30 * 40:
			var cmds := {}
			for b in bots:
				cmds[b.seat_id] = b.command_for_tick(mm)
			mm.step(cmds)
			for b in bots:
				capture_ticks += 1 if b.mode == MatchBot.CAPTURE else 0
		modes[mm] = capture_ticks
	assert_gt(int(modes[m_off]), 0, "with no waves the bots head for the enemy depot")
	assert_lt(int(modes[m]), int(modes[m_off]), "with waves they wait for the wave front first (%d vs %d think ticks of capture)" % [modes[m], modes[m_off]])


func test_a_team_below_push_strength_still_goes_for_the_objectives_with_no_waves() -> void:
	# 2v2, waves off: `_strong` (push_min_alive 3) is never true, but with no wave front to wait for the capture gate and the assault do not need it
	var setup := MatchSeats.make_setup(_db, "lanes_01", 2, ["germany", "allies"])
	setup.waves = "off"
	var m := Match.new(_db, setup, 1, false)
	for u in m.state.units:
		u.reload_left_s = 1.0e9
	for t in m.state.tanks:
		if t.team == 0:   # team 0 sits (alive, no bot) in a corner: no push, nobody fights team 1
			SimTestUtil.place(m, t.id, Vector2(-280.0, 140.0 - 4.0 * float(t.id)), 90.0)
	var bots: Array[MatchBot] = []
	for seat in m.state.tanks.size():
		if m.state.tanks[seat].team == 1:
			bots.append(MatchBot.new(_db, m, seat, "normal"))
	assert_lt(2, bots[0]._p.push_min_alive, "a 2v2 team is never 'strong'")
	var capture_ticks := 0
	for i in 30 * 40:
		var cmds := {}
		for b in bots:
			cmds[b.seat_id] = b.command_for_tick(m)
		m.step(cmds)
		for b in bots:
			capture_ticks += 1 if b.mode == MatchBot.CAPTURE else 0
	assert_gt(capture_ticks, 0, "a 2v2 with no waves heads for the enemy depot")
	# once it holds the depot the assault goes for the bunkers / HQ (no `_strong` needed either)
	m.state.depots[0].owner = 1
	var me := m.state.tanks[bots[0].seat_id]
	bots[0]._update_push(m.state, m.state.tick)
	assert_false(bots[0]._strong)
	assert_eq(bots[0]._objective_goal(m.state, me)["mode"], MatchBot.ASSAULT)

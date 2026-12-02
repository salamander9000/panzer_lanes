extends GutTest
## Crew (sim/crew/, data/crew.json): XP from damage / kills / assists, levels with carry-over and the max-level cap, level-up
## offers (deterministic draw from the match rng), the pick command, refused picks, no pick timeout (ADR 0048: picks wait, stay
## pending and are taken in order), queued level-ups, every
## skill's stat modifier per rank (totals, not compounding), the strongest-of rules with abilities, Field Repairs, set_seat_crew
## at start, determinism. Fixture: 3 seats (`t_med` 0 and 1 vs `t_heavy` 2) on `m_test`, 600 hp, sight 100 m; crew numbers are
## the fixture copy of data/crew.json (levels need 100, 150, 200 ... XP, damage 10 XP per 100 HP, kill 50, assist 25 within 10 s,
## offers of 3). Tick = 1/30 s.

const POOL: Array[String] = ["drill", "eagle_eye", "fast_loader", "field_repairs", "mobility", "smooth_driving", "snap_lay",
		"steady_aim"]   # the implemented skills, sorted


func after_each() -> void:
	SimTestUtil.cleanup()


## `extra` keys: `crew_mut`, `abilities_mut`, `gun_mut`, `roles` (tank id -> [role, E ability id or ""]).
func _opts(extra: Dictionary = {}) -> Dictionary:
	var roles: Dictionary = extra.get("roles", {})
	var tank_mut := func(id: String, d: Dictionary) -> void:
		if roles.has(id):
			d["role"] = roles[id][0]
			if roles[id][1] != "":
				d["abilities"] = {"E": roles[id][1]}
	var map_mut := func(m: Dictionary) -> void:
		m["starts"]["a"] = [
			{"team": 0, "pos": [0, 50], "heading_deg": 0}, {"team": 0, "pos": [20, 50], "heading_deg": 0},
			{"team": 1, "pos": [0, -50], "heading_deg": 180},
		]
	var o: Dictionary = {"tank_mut": tank_mut, "map_mut": map_mut}
	for k in ["crew_mut", "abilities_mut", "gun_mut"]:
		if extra.has(k):
			o[k] = extra[k]
	return o


## Seats 0, 1 (team 0) and 2 (team 1) parked far apart. `crews`: seat -> [level, ranks] (set_seat_crew).
func _m(extra: Dictionary = {}, crew_xp: bool = true, crews: Dictionary = {}, seed: int = 1) -> Match:
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.crew_xp = crew_xp
	setup.add_seat(0, "t_med")
	setup.add_seat(0, "t_med")
	setup.add_seat(1, "t_heavy")
	for i: int in crews:
		setup.set_seat_crew(i, crews[i][0], crews[i][1])
	var m := Match.new(SimTestUtil.new_db(_opts(extra)), setup, seed)
	assert_eq(m.errors.size(), 0, str(m.errors))
	SimTestUtil.place(m, 0, Vector2(-90, 90), 0.0)
	SimTestUtil.place(m, 1, Vector2(90, 90), 0.0)
	SimTestUtil.place(m, 2, Vector2(0, -90), 180.0)
	return m


func _run(m: Match, ticks: int, commands: Dictionary = {}) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for i in ticks:
		out.append_array(m.step(commands))
	return out


## Gives tank [param id] `xp` XP (as depot captures: 40 each x scale) without a step.
func _xp(m: Match, id: int, xp: float) -> Array[SimEvent]:
	var ev: Array[SimEvent] = []
	Crew.add_xp(m.state, m.state.tanks[id], "depot_capture", ev, xp / 40.0)
	return ev


func _pick(skill: String) -> TankCommand:
	var c := TankCommand.new()
	c.crew_pick = skill
	return c


## One flat shell of tank [param owner] into the front of tank [param target] from 5 m; steps one tick, returns the events.
func _hit(m: Match, owner: int, target: int) -> Array[SimEvent]:
	var t := m.state.tanks[target]
	var approach := SimMath.dir(t.heading)
	var s := ShellState.make(owner, t.pos + approach * 5.0, 1.0, -approach, 300.0)
	s.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	m.state.shells.append(s)
	return m.step({})


func _of(events: Array[SimEvent], type: StringName) -> Array[SimEvent]:
	return SimTestUtil.of_type(events, type)


func _level_up(m: Match, id: int, xp: float = 100.0) -> Array[SimEvent]:
	_xp(m, id, xp)
	return m.step({})


# --- XP and levels ---------------------------------------------------------------------------------------------

func test_level_up_at_the_threshold_carries_the_remainder_over() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	_xp(m, 0, 99.9)
	m.step({})
	assert_eq(t.crew.level, 1, "99.9 of 100 XP: not yet")
	_xp(m, 0, 0.1)
	var ev := m.step({})
	assert_eq(t.crew.level, 2, "exactly 100 XP")
	assert_almost_eq(t.crew.xp, 0.0, 0.0001)
	assert_eq(_of(ev, &"crew_level_up").size(), 1)
	assert_eq(_of(ev, &"crew_level_up")[0].data["level"], 2)
	var m2 := _m()
	_xp(m2, 0, 110.0)
	m2.step({})
	assert_eq(m2.state.tanks[0].crew.level, 2)
	assert_almost_eq(m2.state.tanks[0].crew.xp, 10.0, 0.0001, "the 10 over the threshold carry over")


func test_xp_events_tell_amount_reason_and_totals() -> void:
	var m := _m()
	var ev := _xp(m, 0, 40.0)
	assert_eq(ev.size(), 1)
	assert_eq(ev[0].type, &"crew_xp")
	assert_eq(ev[0].data["tank"], 0)
	assert_eq(ev[0].data["reason"], "depot_capture")
	assert_almost_eq(float(ev[0].data["amount"]), 40.0, 0.0001)
	assert_almost_eq(float(ev[0].data["xp"]), 40.0, 0.0001)
	assert_eq(ev[0].data["level"], 1)
	var wave: Array[SimEvent] = []
	Crew.add_xp(m.state, m.state.tanks[0], "wave_kill", wave)
	assert_almost_eq(float(wave[0].data["amount"]), 5.0, 0.0001, "the wave kill hook")
	var none: Array[SimEvent] = []
	Crew.add_xp(m.state, m.state.tanks[0], "nonsense", none)
	assert_true(none.is_empty(), "an unknown kind gives nothing")


func test_several_level_ups_in_one_step_queue_behind_one_open_offer() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	var ev := _level_up(m, 0, 257.0)   # 100 + 150 + 7
	assert_eq(t.crew.level, 3)
	assert_almost_eq(t.crew.xp, 7.0, 0.0001)
	assert_eq(t.crew.pending_levels, 1, "the second level-up waits")
	assert_eq(_of(ev, &"crew_level_up").size(), 1, "one offer at a time")
	assert_eq(_of(ev, &"crew_level_up")[0].data["level"], 2)
	var first: Array = t.crew.offers.duplicate()
	var ev2 := m.step({0: _pick(first[0])})
	assert_eq(_of(ev2, &"crew_skill_picked").size(), 1)
	var next := _of(ev2, &"crew_level_up")
	assert_eq(next.size(), 1, "the queued offer opens in the same tick")
	assert_eq(next[0].data["level"], 3)
	assert_eq(t.crew.pending_levels, 0)
	assert_eq(t.crew.offers.size(), 3)


func test_max_level_caps_the_level_and_drops_the_xp() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	var ev := _level_up(m, 0, 2777.0)   # 2700 for 1 -> 10, 77 over
	assert_eq(t.crew.level, 10)
	assert_almost_eq(t.crew.xp, 0.0, 0.0001, "no XP is kept at the cap")
	assert_eq(t.crew.pending_levels, 8, "nine level-ups, one offer open")
	assert_eq(_of(ev, &"crew_level_up").size(), 1)
	var picks := 0
	for i in 12:
		var out := m.step({0: _pick(t.crew.offers[0])} if not t.crew.offers.is_empty() else {})
		picks += _of(out, &"crew_skill_picked").size()
	assert_eq(picks, 9, "every queued level-up got its offer and pick")
	assert_eq(t.crew.pending_levels, 0)
	assert_true(t.crew.offers.is_empty())
	assert_true(_xp(m, 0, 500.0).is_empty(), "no XP at the max level")
	m.step({})
	assert_eq(t.crew.level, 10)


func test_no_xp_when_the_match_has_crew_xp_off() -> void:
	var m := _m({}, false)
	assert_true(_xp(m, 0, 100.0).is_empty())
	assert_eq(m.state.tanks[0].crew.xp, 0.0)
	var ev := _hit(m, 0, 2)
	assert_eq(_of(ev, &"shell_hit").size(), 1, "the shell hit")
	assert_true(_of(ev, &"crew_xp").is_empty())
	assert_eq(m.state.tanks[0].crew.xp, 0.0)
	assert_true(m.state.tanks[2].crew.damagers.is_empty(), "no assist record either")


func test_damage_xp_is_per_hundred_hp_actually_removed() -> void:
	var m := _m()
	var ev := _hit(m, 0, 2)
	var dmg := int(_of(ev, &"shell_hit")[0].data["damage"])
	assert_gt(dmg, 0)
	var xp := _of(ev, &"crew_xp")
	assert_eq(xp.size(), 1)
	assert_eq(xp[0].data["reason"], "damage")
	assert_eq(xp[0].data["tank"], 0)
	assert_almost_eq(float(xp[0].data["amount"]), float(dmg) / 10.0, 0.0001, "10 XP per 100 HP")
	assert_almost_eq(m.state.tanks[0].crew.xp, float(dmg) / 10.0, 0.0001, "fractions are kept")
	# a hit that is clamped by the hp left only pays for what was removed
	var m2 := _m()
	m2.state.tanks[2].hp = 30
	var ev2 := _hit(m2, 0, 2)
	var amounts := _of(ev2, &"crew_xp").filter(func(e: SimEvent) -> bool: return e.data["reason"] == "damage")
	assert_almost_eq(float(amounts[0].data["amount"]), 3.0, 0.0001, "30 HP removed = 3 XP")


func test_kill_and_assist_xp() -> void:
	var m := _m()
	var victim := m.state.tanks[2]
	victim.hp = 150
	var a := _hit(m, 1, 2)   # tank 1 damages: assist later
	var dmg := int(_of(a, &"shell_hit")[0].data["damage"])
	assert_lt(dmg, 150, "the first hit does not kill")
	var b := _hit(m, 0, 2)   # tank 0 kills
	assert_eq(_of(b, &"tank_destroyed").size(), 1)
	var by_tank: Dictionary = {}
	for e in _of(b, &"crew_xp"):
		by_tank[[e.data["tank"], e.data["reason"]]] = float(e.data["amount"])
	assert_almost_eq(float(by_tank[[0, "kill"]]), 50.0, 0.0001, "kill XP")
	assert_almost_eq(float(by_tank[[1, "assist"]]), 25.0, 0.0001, "assist XP for the earlier damage")
	assert_false(by_tank.has([0, "assist"]), "the killer gets no assist")
	assert_true(victim.crew.damagers.is_empty(), "the record is cleared on death")
	assert_almost_eq(m.state.tanks[0].crew.xp, 50.0 + float(150 - dmg) / 10.0, 0.0001, "kill + the damage that was removed")


func test_an_assist_needs_damage_inside_the_window_and_an_enemy_victim() -> void:
	var m := _m()
	var victim := m.state.tanks[2]
	victim.hp = 150
	_hit(m, 1, 2)
	m.state.tick += 299   # the damage was at tick 0: exactly 300 ticks (the 10 s window) later still counts
	var ev: Array[SimEvent] = []
	Crew.on_kill(m.state, m.state.tanks[0], victim, ev)
	assert_eq(_of(ev, &"crew_xp").filter(func(e: SimEvent) -> bool: return e.data["reason"] == "assist").size(), 1)
	var m2 := _m()
	m2.state.tanks[2].hp = 150
	_hit(m2, 1, 2)
	m2.state.tick += 300   # 301 ticks after the damage: one tick late
	var ev2: Array[SimEvent] = []
	Crew.on_kill(m2.state, m2.state.tanks[0], m2.state.tanks[2], ev2)
	assert_eq(_of(ev2, &"crew_xp").filter(func(e: SimEvent) -> bool: return e.data["reason"] == "assist").size(), 0)
	assert_eq(_of(ev2, &"crew_xp").size(), 1, "only the kill")
	# friendly fire earns nothing
	var m3 := _m()
	var ev3 := _hit(m3, 0, 1)
	assert_true(_of(ev3, &"crew_xp").is_empty())
	assert_true(m3.state.tanks[1].crew.damagers.is_empty())


func test_two_tanks_killing_each_other_on_one_tick_both_get_kill_xp() -> void:
	var m := _m()
	m.state.tanks[0].hp = 10
	m.state.tanks[2].hp = 10
	SimTestUtil.place(m, 0, Vector2(0, 0), 0.0)
	SimTestUtil.place(m, 2, Vector2(0, -30), 180.0)
	for pair: Array in [[0, 2], [2, 0]]:
		var t := m.state.tanks[pair[1]]
		var approach := SimMath.dir(t.heading)
		var s := ShellState.make(pair[0], t.pos + approach * 5.0, 1.0, -approach, 300.0)
		s.id = m.state.next_shell_id
		m.state.next_shell_id += 1
		m.state.shells.append(s)
	var ev := m.step({})
	assert_eq(_of(ev, &"tank_destroyed").size(), 2)
	assert_gte(m.state.tanks[0].crew.xp, 50.0)
	assert_gte(m.state.tanks[2].crew.xp, 50.0)


func test_assist_xp_does_not_depend_on_the_shell_order_of_one_tick() -> void:
	# tanks 0 and 1 (team 0) both hit tank 2 in one tick; the first shell in id order kills it, the other lands on a tank
	# already at 0 hp: it still earns the assist (before the fix it did only when its shell came first)
	for order: Array in [[0, 1], [1, 0]]:
		var m := _m()
		m.state.tanks[2].hp = 5
		var approach := SimMath.dir(m.state.tanks[2].heading)
		for owner: int in order:
			var s := ShellState.make(owner, m.state.tanks[2].pos + approach * 5.0, 1.0, -approach, 300.0)
			s.id = m.state.next_shell_id
			m.state.next_shell_id += 1
			m.state.shells.append(s)
		var ev := m.step({})
		var killer: int = order[0]
		var helper: int = order[1]
		assert_eq(_of(ev, &"tank_destroyed")[0].data["by"], killer, "order %s: the first shell kills" % str(order))
		var by: Dictionary = {}
		for e in _of(ev, &"crew_xp"):
			by[[e.data["tank"], e.data["reason"]]] = float(e.data["amount"])
		assert_almost_eq(float(by.get([helper, "assist"], 0.0)), 25.0, 0.0001, "order %s: the other shooter's assist" % str(order))
		assert_false(by.has([killer, "assist"]))
		assert_almost_eq(float(by.get([killer, "kill"], 0.0)), 50.0, 0.0001)
		assert_false(by.has([helper, "damage"]), "no HP was left to remove for the second shell")
		assert_almost_eq(float(by.get([killer, "damage"], 0.0)), 0.5, 0.0001, "damage XP stays the HP removed (5 HP)")
		assert_true(m.state.tanks[2].crew.damagers.is_empty(), "the record is cleared on death")


# --- offers ----------------------------------------------------------------------------------------------------

func test_offers_are_three_distinct_eligible_skills_drawn_from_the_sorted_pool_with_the_match_rng() -> void:
	for seed in [1, 2, 3, 7, 99]:
		var m := _m({}, true, {}, seed)
		var ev := _level_up(m, 0)
		var offers: Array = _of(ev, &"crew_level_up")[0].data["offers"]
		assert_eq(offers.size(), 3)
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		var pool: Array = POOL.duplicate()
		var expect: Array = []
		for i in 3:
			expect.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
		assert_eq(offers, expect, "seed %d: sequential draw without replacement on the sorted list" % seed)
		assert_eq(m.state.tanks[0].crew.offers, expect)


func test_same_seed_same_offers_and_seeds_differ() -> void:
	var seen: Dictionary = {}
	for seed in range(1, 9):
		var a: Array = _of(_level_up(_m({}, true, {}, seed), 0), &"crew_level_up")[0].data["offers"]
		var b: Array = _of(_level_up(_m({}, true, {}, seed), 0), &"crew_level_up")[0].data["offers"]
		assert_eq(a, b)
		seen[str(a)] = true
	assert_gt(seen.size(), 1, "different seeds give different offers")


func test_maxed_and_unimplemented_skills_are_never_offered() -> void:
	var m := _m({"crew_mut": func(c: Dictionary) -> void: c["offer_count"] = 20})
	var t := m.state.tanks[0]
	t.crew.ranks["fast_loader"] = 3
	t.crew.ranks["drill"] = 3
	t.crew.ranks["snap_lay"] = 2   # below max: still offered
	var offers: Array = _of(_level_up(m, 0), &"crew_level_up")[0].data["offers"]
	var want: Array = POOL.duplicate()
	want.erase("fast_loader")
	want.erase("drill")
	var got := offers.duplicate()
	got.sort()
	assert_eq(got, want, "the whole eligible pool when fewer qualify than offer_count; relay / signal_discipline absent")
	assert_false(offers.has("relay") or offers.has("signal_discipline"))


func test_a_level_up_without_eligible_skills_sends_empty_offers_and_opens_nothing() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	for id in POOL:
		t.crew.ranks[id] = 3
	var ev := _level_up(m, 0)
	assert_eq(_of(ev, &"crew_level_up").size(), 1)
	assert_eq(_of(ev, &"crew_level_up")[0].data["offers"], [])
	assert_true(t.crew.offers.is_empty())
	assert_eq(t.crew.pending_levels, 0)
	assert_true(_of(_run(m, 400), &"crew_skill_picked").is_empty(), "nothing was picked")


# --- picks -----------------------------------------------------------------------------------------------------

func test_a_pick_raises_the_rank_recomposes_the_def_and_keeps_the_hp() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	_level_up(m, 0)
	var offers: Array = t.crew.offers.duplicate()
	var hp_before := t.hp
	t.hp -= 100
	var old_def := t.def
	var ev := m.step({0: _pick(offers[1])})
	var picked := _of(ev, &"crew_skill_picked")
	assert_eq(picked.size(), 1)
	assert_eq(picked[0].data["skill"], offers[1])
	assert_eq(picked[0].data["rank"], 1)
	assert_false(picked[0].data.has("timeout"), "no timeout field (ADR 0048)")
	assert_eq(t.crew.ranks[offers[1]], 1)
	assert_true(t.crew.offers.is_empty())
	assert_eq(t.hp, hp_before - 100, "hp is unchanged by the recomposition")
	assert_ne(t.def, old_def, "the def was composed again")
	assert_eq(m.defs[0], t.def)
	assert_eq(t.def.max_hp, old_def.max_hp)
	# the same skill again: rank 2
	t.crew.offers = [offers[1]]
	var ev2 := m.step({0: _pick(offers[1])})
	assert_eq(_of(ev2, &"crew_skill_picked")[0].data["rank"], 2)


func test_a_picked_skill_changes_the_tank_stats_at_once() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	_level_up(m, 0)
	t.crew.offers = ["fast_loader"]
	assert_almost_eq(t.def.gun.reload_s, 3.0, 0.0001)
	m.step({0: _pick("fast_loader")})
	assert_almost_eq(t.def.gun.reload_s, 3.0 * 0.96, 0.0001)
	assert_almost_eq(m.defs[1].gun.reload_s, 3.0, 0.0001, "the other tank is unaffected")


func test_refused_picks_keep_the_offer_open() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	var ev := m.step({0: _pick("fast_loader")})
	var r := _of(ev, &"crew_pick_refused")
	assert_eq(r.size(), 1)
	assert_eq(r[0].data["reason"], "no_offer")
	assert_eq(r[0].data["skill"], "fast_loader")
	_level_up(m, 0)
	var offers: Array = t.crew.offers.duplicate()
	var other: String = POOL.filter(func(s: String) -> bool: return not offers.has(s))[0]
	for bad: String in [other, "relay", "nonsense"]:
		var r2 := _of(m.step({0: _pick(bad)}), &"crew_pick_refused")
		assert_eq(r2.size(), 1, bad)
		assert_eq(r2[0].data["reason"], "not_offered", bad)
	assert_eq(t.crew.offers, offers, "the offer stays open")
	assert_true(t.crew.ranks.is_empty())
	assert_true(_of(m.step({0: _pick("")}), &"crew_pick_refused").is_empty(), "an empty pick is no request")


func test_an_open_offer_is_never_taken_for_the_player() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	_level_up(m, 0)
	var offers: Array = t.crew.offers.duplicate()
	var ev := _run(m, 1800)   # 60 s, five times the old 12 s timeout
	assert_true(_of(ev, &"crew_skill_picked").is_empty(), "no auto-pick (ADR 0048)")
	assert_true(t.crew.ranks.is_empty())
	assert_eq(t.crew.offers, offers, "the offer is stored once and does not change while it waits")
	assert_true(_of(ev, &"crew_level_up").is_empty(), "and is not re-drawn or re-sent")
	# still takeable after the wait
	var ev2 := m.step({0: _pick(offers[2])})
	assert_eq(_of(ev2, &"crew_skill_picked")[0].data["skill"], offers[2])
	assert_eq(t.crew.ranks[offers[2]], 1)


func test_pending_picks_wait_and_are_taken_later_in_order() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	_level_up(m, 0, 257.0)   # levels 2 and 3 with no pick in between
	assert_eq(t.crew.pending_levels, 1)
	var first: Array = t.crew.offers.duplicate()
	var ev := _run(m, 900)
	assert_true(_of(ev, &"crew_skill_picked").is_empty() and _of(ev, &"crew_level_up").is_empty(), "nothing moves while waiting")
	assert_eq(t.crew.offers, first)
	assert_eq(t.crew.pending_levels, 1)
	var ev2 := m.step({0: _pick(first[1])})
	assert_eq(_of(ev2, &"crew_skill_picked")[0].data["skill"], first[1], "the first pick resolves the first offer")
	var next := _of(ev2, &"crew_level_up")
	assert_eq(next.size(), 1, "the second offer opens when the first is resolved")
	assert_eq(next[0].data["level"], 3, "in level order")
	var second: Array = t.crew.offers.duplicate()
	_run(m, 900)
	assert_eq(t.crew.offers, second, "the second offer waits as well")
	var ev3 := m.step({0: _pick(second[0])})
	assert_eq(_of(ev3, &"crew_skill_picked")[0].data["skill"], second[0])
	assert_true(t.crew.offers.is_empty())
	assert_eq(t.crew.pending_levels, 0)
	assert_eq(t.crew.ranks.size(), 2 if first[1] != second[0] else 1)


func test_a_further_level_up_while_waiting_queues_and_the_offer_stays_the_same() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	_level_up(m, 0)
	var open: Array = t.crew.offers.duplicate()
	_run(m, 300)
	var ev := _level_up(m, 0, 150.0)   # level 3 while the offer of level 2 is open
	assert_true(_of(ev, &"crew_level_up").is_empty(), "no second offer opens")
	assert_eq(t.crew.pending_levels, 1)
	assert_eq(t.crew.offers, open)


func test_the_same_seed_and_commands_give_the_same_waiting_and_later_offers() -> void:
	var logs: Array = []
	for r in 2:
		var m := _m({}, true, {}, 11)
		_level_up(m, 0, 257.0)
		_run(m, 600)
		var first: Array = m.state.tanks[0].crew.offers.duplicate()
		m.step({0: _pick(first[0])})
		logs.append([first, m.state.tanks[0].crew.offers.duplicate(), m.state_hash()])
	assert_eq(logs[0], logs[1])


func test_the_crew_state_has_no_deadline() -> void:
	var c := CrewState.new()
	assert_false("offer_deadline_tick" in c, "removed with the timeout (ADR 0048)")


# --- skills as def modifiers -----------------------------------------------------------------------------------

func _rank_value(m: Match, skill: String, stat: String, rank: int) -> float:
	return float(((m.state.crew_rules.skills[skill] as Dictionary)["ranks"][stat] as Array)[rank - 1])


func _def_with(skill: String, rank: int, extra: Dictionary = {}) -> TankDef:
	return _m(extra, true, {0: [10, {skill: rank}]}).defs[0]


func test_fast_loader_and_steady_aim_scale_the_gun_by_the_rank_total() -> void:
	var gun_mut := func(g: Dictionary) -> void: g["dispersion"]["base_deg"] = 2.0
	var base := _def_with("fast_loader", 1, {"gun_mut": gun_mut})
	var m0 := _m({"gun_mut": gun_mut})
	assert_almost_eq(m0.defs[0].gun.reload_s, 3.0, 0.0001)
	for r in [1, 2, 3]:
		var d := _def_with("fast_loader", r)
		assert_almost_eq(d.gun.reload_s, 3.0 * [0.96, 0.92, 0.88][r - 1], 0.0001, "rank %d is the total, not compounding" % r)
		var s := _def_with("steady_aim", r, {"gun_mut": gun_mut})
		assert_almost_eq(s.gun.base_disp_rad, deg_to_rad(2.0) * [0.95, 0.90, 0.85][r - 1], 0.00001)
		assert_almost_eq(s.gun.reload_s, 3.0, 0.0001, "other stats untouched")
	assert_almost_eq(base.gun.base_disp_rad, deg_to_rad(2.0), 0.00001)


func test_snap_lay_and_smooth_driving_go_to_the_def_fields_not_into_the_gun() -> void:
	var gun_mut := func(g: Dictionary) -> void:
		g["dispersion"]["moving_add_deg"] = 3.0
	for r in [1, 2, 3]:
		var d := _def_with("snap_lay", r, {"gun_mut": gun_mut})
		assert_almost_eq(d.crew_recovery_mult, [0.92, 0.84, 0.76][r - 1], 0.0001)
		assert_almost_eq(d.gun.recovery_s, 1.5, 0.0001, "the gun's recovery is not baked")
		var s := _def_with("smooth_driving", r, {"gun_mut": gun_mut})
		assert_almost_eq(s.crew_moving_disp_mult, [0.95, 0.90, 0.85][r - 1], 0.0001)
		assert_almost_eq(s.gun.moving_add_rad, deg_to_rad(3.0), 0.00001, "the gun's moving dispersion is not baked")
		assert_almost_eq(s.crew_recovery_mult, 1.0, 0.0001)


func test_mobility_scales_speeds_and_both_turn_rates() -> void:
	var base := _m().defs[0]
	for r in [1, 2, 3]:
		var d := _def_with("mobility", r)
		var sp: float = [1.02, 1.04, 1.06][r - 1]
		var tn: float = [1.03, 1.06, 1.09][r - 1]
		assert_almost_eq(d.max_fwd_mps, base.max_fwd_mps * sp, 0.0001)
		assert_almost_eq(d.max_rev_mps, base.max_rev_mps * sp, 0.0001)
		assert_almost_eq(d.turn_rad_s, base.turn_rad_s * tn, 0.00001)
		assert_almost_eq(d.turn_moving_rad_s, base.turn_moving_rad_s * tn, 0.00001)
		assert_almost_eq(d.accel_mps2, base.accel_mps2, 0.0001, "acceleration is not part of it")


func test_eagle_eye_adds_sight_and_field_repairs_the_regen_rate() -> void:
	for r in [1, 2, 3]:
		var d := _def_with("eagle_eye", r)
		assert_almost_eq(d.vision_m, 100.0 + [4.0, 8.0, 12.0][r - 1], 0.0001)
		var f := _def_with("field_repairs", r)
		assert_almost_eq(f.regen_frac_s, [0.0015, 0.003, 0.0045][r - 1], 0.000001)
		assert_almost_eq(f.vision_m, 100.0, 0.0001)
	assert_almost_eq(_m().defs[0].regen_frac_s, 0.0, 0.0000001)


func test_drill_adds_seconds_to_its_listed_abilities_only() -> void:
	var d := _def_with("drill", 2)
	assert_almost_eq(float(d.prep_add_s["quick_lay"]), 2.0, 0.0001)
	assert_almost_eq(float(d.prep_add_s["precision_shot"]), 2.0, 0.0001)
	assert_eq(d.prep_add_s.size(), 2)
	var t := _m().state.tanks[0]
	assert_almost_eq(Abilities.prep_bonus_s(t, "quick_lay"), 0.0, 0.0001, "no drill, no bonus")
	var m := _m({}, true, {0: [10, {"drill": 3}]})
	assert_almost_eq(Abilities.prep_bonus_s(m.state.tanks[0], "precision_shot"), 3.0, 0.0001)
	assert_almost_eq(Abilities.prep_bonus_s(m.state.tanks[0], "brace"), 0.0, 0.0001)


func test_drill_extends_quick_lay_and_the_precision_shot_window() -> void:
	var m := _m({"roles": {"t_med": ["medium", "quick_lay"]}}, true, {0: [10, {"drill": 2}]})
	var cmd := TankCommand.new()
	cmd.ability = "E"
	var ev := m.step({0: cmd})
	var applied := _of(ev, &"status_applied")[0]
	assert_eq(applied.data["status"], "quick_lay")
	assert_eq(int(applied.data["end_tick"]) - m.state.tick + 1, 210, "5 s + 2 s at 30 Hz")
	var plain := _m({"roles": {"t_med": ["medium", "quick_lay"]}}, true, {0: [10, {}]})
	var ev0 := plain.step({0: cmd})
	assert_eq(int(_of(ev0, &"status_applied")[0].data["end_tick"]) - plain.state.tick + 1, 150)
	var p := _m({"roles": {"t_med": ["medium", "precision_shot"]}}, true, {0: [10, {"drill": 3}]})
	var evp := p.step({0: cmd})
	assert_eq(int(_of(evp, &"status_applied")[0].data["end_tick"]) - p.state.tick + 1, 270, "6 s + 3 s window")


func test_smooth_driving_and_stabilizer_take_the_strongest_not_the_product() -> void:
	var cmd := TankCommand.new()
	cmd.ability = "E"
	var m := _m({"roles": {"t_med": ["medium", "stabilizer"]}}, true, {0: [10, {"smooth_driving": 3}]})
	var t := m.state.tanks[0]
	assert_almost_eq(t.mods.moving_mult(t), 0.85, 0.0001, "smooth driving alone")
	m.step({0: cmd})
	assert_almost_eq(t.mods.moving_mult(t), 0.25, 0.0001, "stabilizer is stronger: its 0.25, not 0.25 x 0.85")
	assert_almost_eq(m.defs[0].crew_moving_disp_mult, 0.85, 0.0001)


func test_snap_lay_with_quick_lay_is_floored_at_forty_percent() -> void:
	var cmd := TankCommand.new()
	cmd.ability = "E"
	var m := _m({"roles": {"t_med": ["medium", "quick_lay"]}}, true, {0: [10, {"snap_lay": 3}]})
	var t := m.state.tanks[0]
	assert_almost_eq(t.mods.recovery_total(t, 0.40), 0.76, 0.0001, "snap lay alone is not floored")
	m.step({0: cmd})
	assert_almost_eq(t.mods.recovery_total(t, 0.40), 0.40, 0.0001, "0.76 x 0.5 = 0.38, floored")
	var weak := _m({"roles": {"t_med": ["medium", "quick_lay"]}}, true, {0: [10, {"snap_lay": 1}]})
	weak.step({0: cmd})
	assert_almost_eq(weak.state.tanks[0].mods.recovery_total(weak.state.tanks[0], 0.40), 0.46, 0.0001, "0.92 x 0.5 is above the floor")


func test_eagle_eye_extends_the_vision_range_to_the_exact_metre() -> void:
	var plain := _m()
	SimTestUtil.place(plain, 0, Vector2(0, 52), 0.0)
	SimTestUtil.place(plain, 2, Vector2(0, -52), 180.0)   # 104 m apart
	assert_false(Vision.can_see(plain.state, 0, 2), "104 m is beyond the 100 m sight")
	var eye := _m({}, true, {0: [10, {"eagle_eye": 1}]})   # +4 m
	SimTestUtil.place(eye, 0, Vector2(0, 52), 0.0)
	SimTestUtil.place(eye, 2, Vector2(0, -52), 180.0)
	assert_true(Vision.can_see(eye.state, 0, 2), "100 + 4 m reaches exactly 104 m")
	assert_false(Vision.can_see(eye.state, 2, 0), "the other tank's sight is unchanged")
	SimTestUtil.place(eye, 2, Vector2(0, -52.1), 180.0)
	assert_false(Vision.can_see(eye.state, 0, 2), "just beyond")


# --- Field Repairs ---------------------------------------------------------------------------------------------

func test_field_repairs_heal_only_out_of_combat() -> void:
	var m := _m({}, true, {0: [10, {"field_repairs": 3}]})   # 0.0045 x 600 = 2.7 HP/s
	var t := m.state.tanks[0]
	t.hp = 300
	t.last_combat_tick = 0
	_run(m, 239)
	assert_eq(t.hp, 300, "8 s after the last combat: not yet")
	var ev := _run(m, 90)
	assert_gt(t.hp, 300)
	assert_lte(t.hp, 308, "about 2.7 HP/s for 3 s")
	var healed := _of(ev, &"tank_healed")
	assert_false(healed.is_empty())
	assert_eq(healed[0].data["source"], "field_repairs")
	# being hit restarts the delay
	var hp_now := t.hp
	_hit(m, 2, 0)
	assert_eq(t.last_combat_tick, m.state.tick - 1)
	var hp_hit := t.hp
	_run(m, 100)
	assert_eq(t.hp, hp_hit, "no regeneration right after combat")
	assert_lt(hp_hit, hp_now + 1)


func test_field_repairs_and_a_repair_aura_do_not_add_up() -> void:
	var m := _m({"roles": {"t_med": ["support", ""]}}, true, {0: [10, {"field_repairs": 3}]})
	var t := m.state.tanks[0]
	t.hp = 300
	var cmd := TankCommand.new()
	cmd.ability = "Q"
	m.step({0: cmd})   # aura: 0.01 x 600 = 6 HP/s, field repairs 2.7 HP/s: only the aura counts
	var start := t.hp
	_run(m, 59)
	var gain := t.hp - start
	assert_gte(gain, 11, "about 6 HP/s for 2 s")
	assert_lte(gain, 13, "17 HP would mean the two were summed")


func test_the_stronger_field_repairs_win_over_a_weaker_aura() -> void:
	var m := _m({"roles": {"t_med": ["support", ""]},
			"abilities_mut": func(a: Dictionary) -> void: a["abilities"]["repair_aura"]["params"]["heal_frac_s"] = 0.001},
			true, {0: [10, {"field_repairs": 3}]})
	var t := m.state.tanks[0]
	t.hp = 300
	var cmd := TankCommand.new()
	cmd.ability = "Q"
	var ev := m.step({0: cmd})
	var start := t.hp
	ev.append_array(_run(m, 59))
	var gain := t.hp - start
	assert_gte(gain, 4, "2.7 HP/s for 2 s ~ 5, not the aura's 0.6 x 2")
	assert_lte(gain, 6)
	var srcs := _of(ev, &"tank_healed").map(func(e: SimEvent) -> String: return e.data["source"])
	assert_true(srcs.has("field_repairs"))
	assert_false(srcs.has("repair_aura"))


# --- setup -----------------------------------------------------------------------------------------------------

func test_set_seat_crew_applies_at_the_start_and_seats_with_other_ranks_get_their_own_def() -> void:
	var m := _m({}, false, {0: [5, {"fast_loader": 2, "eagle_eye": 1}], 1: [5, {"fast_loader": 2, "eagle_eye": 1}]})
	var t := m.state.tanks[0]
	assert_eq(t.crew.level, 5)
	assert_eq(t.crew.ranks["fast_loader"], 2)
	assert_almost_eq(t.def.gun.reload_s, 3.0 * 0.92, 0.0001)
	assert_almost_eq(t.def.vision_m, 104.0, 0.0001)
	assert_same(m.defs[0], m.defs[1], "seats with the same tank, loadout and ranks share a def")
	assert_not_same(m.defs[0], m.defs[2])
	var m2 := _m({}, false, {0: [5, {"fast_loader": 2}], 1: [5, {"fast_loader": 1}]})
	assert_not_same(m2.defs[0], m2.defs[1], "different ranks, different defs")
	assert_almost_eq(m2.defs[1].gun.reload_s, 3.0 * 0.96, 0.0001)
	assert_almost_eq(_m({}, false).defs[1].gun.reload_s, 3.0, 0.0001)


func test_a_pick_of_one_seat_leaves_the_def_it_shared_with_another_seat_alone() -> void:
	var m := _m({}, true, {0: [5, {"fast_loader": 1}], 1: [5, {"fast_loader": 1}]})
	assert_same(m.defs[0], m.defs[1], "same tank, same ranks: one shared def")
	var shared := m.defs[1]
	var reload := shared.gun.reload_s
	var t := m.state.tanks[0]
	t.crew.offers = ["fast_loader"]
	var ev := m.step({0: _pick("fast_loader")})
	assert_eq(_of(ev, &"crew_skill_picked").size(), 1)
	assert_eq(t.crew.ranks["fast_loader"], 2)
	assert_almost_eq(t.def.gun.reload_s, 3.0 * 0.92, 0.0001, "seat 0 has rank 2")
	assert_not_same(m.defs[0], shared)
	assert_same(m.defs[1], shared, "seat 1's def object is untouched")
	assert_same(m.state.tanks[1].def, shared)
	assert_almost_eq(m.state.tanks[1].def.gun.reload_s, reload, 0.0001)
	assert_almost_eq(reload, 3.0 * 0.96, 0.0001, "still rank 1")


func test_crew_state_is_part_of_the_state_hash() -> void:
	var a := _m()
	var b := _m()
	assert_eq(a.state_hash(), b.state_hash())
	b.state.tanks[0].crew.damagers[2] = 5
	assert_ne(a.state_hash(), b.state_hash(), "the assist record is hashed")
	var c := _m()
	_xp(c, 0, 10.0)
	assert_ne(a.state_hash(), c.state_hash())


# --- determinism -----------------------------------------------------------------------------------------------

func _duel(seed: int, ticks: int) -> Array:
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.crew_xp = true
	setup.add_seat(0, "t_med")
	setup.add_seat(1, "t_heavy")
	setup.set_seat_crew(0, 4, {"fast_loader": 1, "mobility": 2})
	var crew_mut := func(c: Dictionary) -> void:
		c["xp"]["damage_per_100"] = 100
		c["xp"]["kill"] = 120
	var gun_mut := func(g: Dictionary) -> void:
		g["dispersion"]["base_deg"] = 1.0
	var m := Match.new(SimTestUtil.new_db(_opts({"crew_mut": crew_mut, "gun_mut": gun_mut})), setup, seed)
	assert_eq(m.errors.size(), 0, str(m.errors))
	var level_ups := 0
	var picks := 0
	for i in ticks:
		var cmds: Dictionary = {}
		for t in m.state.tanks:
			var c := TankCommand.make(0.0, 0.0, m.state.tanks[1 - t.id].pos, true)
			if not t.crew.offers.is_empty():
				c.crew_pick = t.crew.offers[0]
			cmds[t.id] = c
		for e in m.step(cmds):
			level_ups += 1 if e.type == &"crew_level_up" else 0
			picks += 1 if e.type == &"crew_skill_picked" else 0
	var log: Array = m.event_log.map(func(e: SimEvent) -> Dictionary: return e.to_dict())
	return [m.state_hash(), JSON.stringify(log), level_ups, picks]


func test_a_duel_with_crew_xp_is_deterministic() -> void:
	var a := _duel(5, 700)
	var b := _duel(5, 700)
	assert_eq(a[0], b[0], "state hash")
	assert_eq(a[1], b[1], "event log")
	assert_gt(int(a[2]), 0, "level-ups happened")
	assert_gt(int(a[3]), 0, "picks happened")
	var c := _duel(6, 700)
	assert_ne(a[1], c[1], "another seed, another log")

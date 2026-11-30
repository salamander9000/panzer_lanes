extends GutTest
## Abilities (sim/abilities/, data/abilities.json): validation and refusal reasons, cooldowns and lock groups, every
## implemented ability's effect and its status start / end events, prepared shots, determinism.
## Fixture: `t_med` / `t_heavy` / `t_case` on `m_test` (see sim_test_util.gd): accel 5, brake 10, top speed 10 fwd / 4 rev,
## gun reload 3 s (90 ticks), range 200. Roles and E abilities are set per tank id with [method _opts]; the numbers
## are the fixture copy of data/abilities.json (sprint 5 s, smoke 6 s, ...). Tick = 1/30 s.


func after_each() -> void:
	SimTestUtil.cleanup()


## `roles`: tank id -> `[role, E ability id or ""]`. `extra` keys: `gun_mut`, `abilities_mut`, `three` (a 2 + 1 seat map),
## `obstacles` (array of `[id, height, centre, w, d]`).
func _opts(roles: Dictionary = {}, extra: Dictionary = {}) -> Dictionary:
	var o: Dictionary = {"tank_mut": func(id: String, d: Dictionary) -> void:
		if roles.has(id):
			d["role"] = roles[id][0]
			if roles[id][1] != "":
				d["abilities"] = {"E": roles[id][1]}
			else:
				d.erase("abilities"),
	"map_mut": func(m: Dictionary) -> void:
		for ob: Array in extra.get("obstacles", []):
			(m["obstacles"] as Array).append(SimTestUtil.box(ob[0], ob[1], ob[2], ob[3], ob[4]))
		if extra.get("three", false):
			m["starts"]["a"] = [
				{"team": 0, "pos": [0, 50], "heading_deg": 0}, {"team": 0, "pos": [20, 50], "heading_deg": 0},
				{"team": 1, "pos": [0, -50], "heading_deg": 180},
			]}
	for k in ["gun_mut", "abilities_mut"]:
		if extra.has(k):
			o[k] = extra[k]
	return o


## A match: tank 0 `t_med` (team 0) vs tank 1 `t_heavy` (team 1), placed 100 m apart facing each other. Roles default to
## t_med = medium, t_heavy = heavy.
func _m(roles: Dictionary = {}, extra: Dictionary = {}, abilities_on: bool = true) -> Match:
	var r := {"t_med": ["medium", ""], "t_heavy": ["heavy", ""], "t_case": ["td", ""]}
	r.merge(roles, true)
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.abilities_enabled = abilities_on
	setup.add_seat(0, "t_med")
	if extra.get("three", false):
		setup.add_seat(0, "t_heavy")
		setup.add_seat(1, "t_case")
	else:
		setup.add_seat(1, "t_heavy")
	var m := Match.new(SimTestUtil.new_db(_opts(r, extra)), setup, 1)
	assert_eq(m.errors.size(), 0, str(m.errors))
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -50), 180.0)
	if extra.get("three", false):
		SimTestUtil.place(m, 1, Vector2(20, 50), 0.0)
		SimTestUtil.place(m, 2, Vector2(0, -50), 180.0)
	return m


func _cmd(ability: String = "", throttle: float = 0.0, steer: float = 0.0, aim: Vector2 = Vector2.ZERO,
		fire: bool = false) -> TankCommand:
	var c := TankCommand.make(throttle, steer, aim, fire)
	c.ability = ability
	return c


func _use(m: Match, id: int, slot: String) -> Array[SimEvent]:
	return m.step({id: _cmd(slot)})


func _run(m: Match, ticks: int, commands: Dictionary = {}) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for i in ticks:
		out.append_array(m.step(commands))
	return out


func _level(m: Match, id: int, level: int) -> void:
	m.state.tanks[id].crew.level = level


func _refused(events: Array[SimEvent]) -> String:
	var e := SimTestUtil.of_type(events, &"ability_refused")
	return "" if e.is_empty() else str(e[0].data["reason"])


func _has(m: Match, id: int, status: String) -> bool:
	return Abilities.has_status(m.state.tanks[id], status)


## Aim point of tank [param to] for a shot from tank 0.
func _aim(m: Match, to: int = 1) -> Vector2:
	return m.state.tanks[to].pos


# --- roles and slots -------------------------------------------------------------------------------------------

func test_q_comes_from_the_role_and_e_from_the_tank_data() -> void:
	var m := _m({"t_med": ["light", "apcr_burst"], "t_heavy": ["heavy", ""]})
	assert_eq(m.defs[0].ability_q, "sprint")
	assert_eq(m.defs[0].ability_e, "hvap", "the old id apcr_burst maps to hvap")
	assert_eq(m.defs[1].ability_q, "brace")
	assert_eq(m.defs[1].ability_e, "", "no E in the data")
	for pair: Array in [["medium", "smoke_screen"], ["td", "ambush"], ["support", "repair_aura"], ["scout", "sprint"]]:
		var mm := _m({"t_med": [pair[0], ""]})
		assert_eq(mm.defs[0].ability_q, pair[1], "role %s" % pair[0])


# --- refusals --------------------------------------------------------------------------------------------------

func test_refusals_cost_nothing_and_name_the_reason() -> void:
	var m := _m({"t_med": ["medium", "smoke_shell"]})
	_level(m, 0, 3)
	var ev := _use(m, 0, "E")
	assert_eq(_refused(ev), "not_implemented")
	assert_eq(SimTestUtil.of_type(ev, &"ability_refused")[0].data["ability"], "smoke_shell")
	assert_true(m.state.tanks[0].cooldowns.is_empty(), "a refusal starts no cooldown")
	assert_true(m.state.tanks[0].statuses.is_empty())
	assert_eq(_refused(_use(m, 0, "X")), "no_ability", "an unknown slot")
	var none := _m()
	_level(none, 0, 3)
	assert_eq(_refused(_use(none, 0, "E")), "no_ability", "a tank without an E")


func test_dead_and_disabled_refusals() -> void:
	var m := _m()
	m.state.tanks[0].alive = false
	assert_eq(_refused(_use(m, 0, "Q")), "dead")
	var off := _m({}, {}, false)
	assert_eq(_refused(_use(off, 0, "Q")), "disabled")
	assert_true(off.state.tanks[0].statuses.is_empty())


func test_e_is_locked_until_crew_level_3_and_q_is_not() -> void:
	var m := _m({"t_med": ["medium", "quick_lay"]})
	assert_eq(_refused(_use(m, 0, "E")), "locked", "level 1")
	_level(m, 0, 2)
	assert_eq(_refused(_use(m, 0, "E")), "locked", "level 2")
	_level(m, 0, 3)
	assert_eq(_refused(_use(m, 0, "E")), "", "level 3")
	assert_true(_has(m, 0, "quick_lay"))
	assert_eq(_refused(_use(m, 0, "Q")), "", "Q at level 1 needs no level (a locked E does not touch it)")


func test_cooldown_blocks_until_the_exact_tick_then_the_ability_is_ready() -> void:
	var m := _m({"t_med": ["light", ""]})   # sprint: cooldown 24 s = 720 ticks, used in tick 0
	assert_eq(_refused(_use(m, 0, "Q")), "")
	assert_eq(m.state.tanks[0].cooldowns["sprint"], 720)
	_run(m, 600)   # tick 601 next: the sprint (150 ticks) is long over
	assert_false(_has(m, 0, "sprint"))
	assert_eq(m.state.tick, 601)
	assert_eq(_refused(_use(m, 0, "Q")), "cooldown", "tick 601")
	_run(m, 718 - m.state.tick)   # next step is tick 718
	assert_eq(_refused(_use(m, 0, "Q")), "cooldown", "tick 718")
	assert_eq(_refused(_use(m, 0, "Q")), "cooldown", "tick 719")
	assert_eq(_refused(_use(m, 0, "Q")), "", "tick 720: ready")
	assert_true(_has(m, 0, "sprint"))


func test_a_lock_group_shares_one_cooldown() -> void:
	var m := _m({"t_med": ["medium", "smoke_dischargers"]})
	_level(m, 0, 3)
	assert_eq(_refused(_use(m, 0, "Q")), "", "Smoke Screen")
	assert_eq(_refused(_use(m, 0, "E")), "cooldown", "Smoke Dischargers share the smoke group's cooldown")
	var ar := m.state.ability_rules
	assert_eq(ar.cooldown_key("stabilizer"), ar.cooldown_key("moving_fire"))
	assert_ne(ar.cooldown_key("sprint"), ar.cooldown_key("brace"))


func test_a_running_status_refuses_a_second_use_and_a_pending_prepared_shot_another_preparation() -> void:
	var m := _m({"t_med": ["heavy", ""]})
	_use(m, 0, "Q")
	m.state.tanks[0].cooldowns.clear()
	assert_eq(_refused(_use(m, 0, "Q")), "active", "the same effect does not refresh")
	var p := _m({"t_med": ["medium", "precision_shot"]})
	_level(p, 0, 3)
	p.state.tanks[0].statuses.append(StatusState.make("vision_port_shot", 0, 100, 0, "vision_port_shot"))
	assert_eq(_refused(_use(p, 0, "E")), "prepared", "another prepared shot is pending")


func test_moving_tanks_cannot_ambush_or_observe_but_a_stopped_one_can() -> void:
	var m := _m({"t_med": ["td", "observe"]})
	_level(m, 0, 3)
	m.state.tanks[0].speed = 5.0
	assert_eq(_refused(_use(m, 0, "Q")), "moving")
	assert_eq(_refused(_use(m, 0, "E")), "moving")
	var turning := _m({"t_med": ["td", ""]})
	assert_eq(_refused(turning.step({0: _cmd("Q", 0.0, 1.0)})), "moving", "turning on the spot is not standing still either")
	var still := _m({"t_med": ["td", "observe"]})
	_level(still, 0, 3)
	assert_eq(_refused(_use(still, 0, "Q")), "")
	var limit := _m({"t_med": ["td", "observe"]})
	_level(limit, 0, 3)
	limit.state.tanks[0].speed = 0.2   # exactly at the limit still counts as stationary
	assert_eq(_refused(_use(limit, 0, "E")), "")
	limit.state.tanks[0].cooldowns.clear()


func test_hvap_needs_an_apcr_table() -> void:
	var m := _m({"t_med": ["medium", "apcr_burst"]})
	_level(m, 0, 3)
	assert_eq(_refused(_use(m, 0, "E")), "no_ammo", "the fixture gun has no apcr")
	assert_true(m.state.tanks[0].cooldowns.is_empty())
	var ok := _m({"t_med": ["medium", "hvap"]}, {"gun_mut": _apcr_gun})
	_level(ok, 0, 3)
	assert_eq(_refused(_use(ok, 0, "E")), "")


func _apcr_gun(g: Dictionary) -> void:
	g["ammo"]["apcr"] = {"pen_mm": {"0": 250, "100": 200, "200": 150}, "damage_mult": 1.0}


# --- events and statuses ---------------------------------------------------------------------------------------

func test_activation_events_and_expiry() -> void:
	var m := _m({"t_med": ["heavy", ""]})   # brace: 4 s = 120 ticks
	var ev := _use(m, 0, "Q")
	var used := SimTestUtil.of_type(ev, &"ability_used")
	assert_eq(used.size(), 1)
	assert_eq(used[0].data["ability"], "brace")
	assert_eq(used[0].data["slot"], "Q")
	var applied := SimTestUtil.of_type(ev, &"status_applied")
	assert_eq(applied.size(), 1)
	assert_eq(applied[0].data["status"], "brace")
	assert_eq(applied[0].data["end_tick"], 120)
	assert_eq(applied[0].data["source"], 0)
	var rest := _run(m, 118)   # ticks 1..118
	assert_true(_has(m, 0, "brace"), "in effect through tick 119")
	assert_eq(SimTestUtil.of_type(rest, &"status_ended").size(), 0)
	var last := m.step({})   # tick 119 = the last effective tick, it expires at its status step
	var ended := SimTestUtil.of_type(last, &"status_ended")
	assert_eq(ended.size(), 1)
	assert_eq(ended[0].data["reason"], "expired")
	assert_eq(ended[0].tick, 119)
	assert_false(_has(m, 0, "brace"))


func test_death_clears_statuses_but_cooldowns_keep_running() -> void:
	var m := _m({"t_med": ["heavy", ""]})
	_use(m, 0, "Q")
	m.state.tanks[0].hp = 1
	var s := ShellState.make(1, Vector2(0, 40), 1.0, Vector2(0, 1), 300.0)   # a shell from the north onto tank 0's rear/front
	s.id = 0
	m.state.next_shell_id = 1
	m.state.shells.append(s)
	var ev := _run(m, 3)
	assert_false(m.state.tanks[0].alive, "killed")
	var ended := SimTestUtil.of_type(ev, &"status_ended")
	assert_eq(ended.size(), 1)
	assert_eq(ended[0].data["reason"], "death")
	assert_true(m.state.tanks[0].statuses.is_empty())
	assert_true(m.state.tanks[0].cooldowns.has("brace"), "the cooldown stays")


# --- Sprint, Fighting Withdrawal -------------------------------------------------------------------------------

func test_sprint_raises_top_speed_and_acceleration_and_blocks_fire() -> void:
	var plain := _m({"t_med": ["light", ""]})
	var sprint := _m({"t_med": ["light", ""]})
	SimTestUtil.place(plain, 0, Vector2(0, 90), 0.0)
	SimTestUtil.place(sprint, 0, Vector2(0, 90), 0.0)
	sprint.step({0: _cmd("Q", 1.0)})
	plain.step({0: _cmd("", 1.0)})
	assert_almost_eq(plain.state.tanks[0].speed, 5.0 / 30.0, 1.0e-9)
	assert_almost_eq(sprint.state.tanks[0].speed, 7.0 / 30.0, 1.0e-9, "accel x1.40")
	_run(plain, 100, {0: _cmd("", 1.0)})
	_run(sprint, 100, {0: _cmd("", 1.0)})
	assert_almost_eq(plain.state.tanks[0].speed, 10.0, 1.0e-9)
	assert_almost_eq(sprint.state.tanks[0].speed, 12.5, 1.0e-9, "top speed x1.25")
	# reverse takes the same multiplier
	var back := _m({"t_med": ["light", ""]})
	back.step({0: _cmd("Q", -1.0)})
	_run(back, 60, {0: _cmd("", -1.0)})
	assert_almost_eq(back.state.tanks[0].speed, -5.0, 1.0e-9, "4 m/s reverse x1.25")
	# the gun stays silent while it runs, then fires
	var f := _m({"t_med": ["light", ""]})
	var shots := SimTestUtil.of_type(f.step({0: _cmd("Q", 0.0, 0.0, _aim(f), true)}), &"shot_fired")
	assert_eq(shots.size(), 0, "no fire during Sprint")
	assert_eq(SimTestUtil.of_type(_run(f, 100, {0: _cmd("", 0.0, 0.0, _aim(f), true)}), &"shot_fired").size(), 0)
	var after := _run(f, 60, {0: _cmd("", 0.0, 0.0, _aim(f), true)})   # Sprint is over at tick 150
	assert_eq(SimTestUtil.of_type(after, &"shot_fired").size(), 1, "fires once the buff ended")


func test_fighting_withdrawal_reverses_faster_up_to_the_forward_top_speed() -> void:
	var m := _m({"t_med": ["medium", "fighting_withdrawal"]})
	_level(m, 0, 3)
	SimTestUtil.place(m, 0, Vector2(0, 0), 0.0)
	var c := _cmd("E", -1.0)
	m.step({0: c})
	assert_almost_eq(m.state.tanks[0].speed, -7.5 / 30.0, 1.0e-9, "reverse accel x1.5")
	_run(m, 40, {0: _cmd("", -1.0)})
	assert_almost_eq(m.state.tanks[0].speed, -6.0, 1.0e-9, "4 x 1.5 = 6, below the forward top speed of 10")
	# a tank whose reverse top speed is already near its forward one is capped at it
	var cap := _m({"t_med": ["medium", "fighting_withdrawal"]}, {}, true)
	cap.state.tanks[0].def.max_rev_mps = 8.0
	_level(cap, 0, 3)
	cap.step({0: _cmd("E", -1.0)})
	_run(cap, 60, {0: _cmd("", -1.0)})
	assert_almost_eq(cap.state.tanks[0].speed, -10.0, 1.0e-9, "8 x 1.5 = 12 is capped at the forward 10")
	assert_true(Abilities.has_status(cap.state.tanks[0], "fighting_withdrawal"))
	# fire still works
	var fire := _m({"t_med": ["medium", "fighting_withdrawal"]})
	_level(fire, 0, 3)
	fire.step({0: _cmd("E")})
	assert_eq(SimTestUtil.of_type(fire.step({0: _cmd("", 0.0, 0.0, _aim(fire), true)}), &"shot_fired").size(), 1)


func test_sprint_and_fighting_withdrawal_take_the_larger_reverse_not_the_product() -> void:
	var m := _m({"t_med": ["light", "fighting_withdrawal"]})
	_level(m, 0, 3)
	m.step({0: _cmd("Q")})
	m.step({0: _cmd("E")})
	var mods := m.state.tanks[0].mods
	assert_almost_eq(mods.rev_speed_mult, 1.5, 1.0e-9, "max(1.25, 1.5), not 1.875")
	assert_almost_eq(mods.speed_mult, 1.25, 1.0e-9)
	assert_almost_eq(mods.rev_accel_mult, 1.5, 1.0e-9)


# --- smoke -----------------------------------------------------------------------------------------------------

func test_smoke_screen_makes_a_cloud_that_forms_and_ends() -> void:
	var m := _m()
	SimTestUtil.place(m, 0, Vector2(10, 20), 0.0)
	var ev := _use(m, 0, "Q")
	var sp := SimTestUtil.of_type(ev, &"smoke_spawned")
	assert_eq(sp.size(), 1)
	assert_eq(sp[0].data["radius_m"], 12.0)
	assert_eq(sp[0].data["form_tick"], 15, "0.5 s")
	assert_eq(sp[0].data["end_tick"], 15 + 180, "6 s after forming")
	assert_eq(sp[0].data["pos"], [10.0, 20.0], "at the tank (offset 0)")
	assert_eq(m.state.smokes.size(), 1)
	assert_eq(m.state.next_smoke_id, 1)
	assert_false(m.state.smokes[0].blocks_at(14))
	assert_true(m.state.smokes[0].blocks_at(15))
	assert_true(m.state.smokes[0].blocks_at(194))
	assert_false(m.state.smokes[0].blocks_at(195))
	var rest := _run(m, 194)   # through tick 194
	assert_eq(m.state.smokes.size(), 0)
	var ended := SimTestUtil.of_type(rest, &"smoke_ended")
	assert_eq(ended.size(), 1)
	assert_eq(ended[0].data["id"], 0)
	assert_eq(ended[0].tick, 194)


func test_smoke_dischargers_are_smaller_and_quicker() -> void:
	var m := _m({"t_med": ["heavy", "smoke_dischargers"]})
	_level(m, 0, 3)
	var sp := SimTestUtil.of_type(_use(m, 0, "E"), &"smoke_spawned")
	assert_eq(sp[0].data["radius_m"], 9.0)
	assert_eq(sp[0].data["form_tick"], 9)
	assert_eq(sp[0].data["end_tick"], 9 + 150)


# --- Brace -----------------------------------------------------------------------------------------------------

## A flat shell of tank 0 fired from (0, -20) heading north at tank 1 (at (0, -40) facing south): a front hit.
func _hit_tank1(m: Match, prep: String = "") -> Array[SimEvent]:
	SimTestUtil.place(m, 1, Vector2(0, -40), 180.0)
	var s := ShellState.make(0, Vector2(0, -20), 1.0, Vector2(0, -1), 300.0)
	s.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	s.prep = prep
	m.state.shells.append(s)
	return _run(m, 4)   # the shell flies 10 m a tick and reaches the hull in the second


func test_brace_scales_partial_hits_only() -> void:
	var results: Dictionary = {}
	for k: Array in [["pen", 1.0], ["partial", 0.6], ["chip", 0.25]]:
		for braced in [false, true]:
			var m := _m()
			m.state.tanks[0].def.gun.pen_mult = k[1]
			if braced:
				_use(m, 1, "Q")
			var hit := SimTestUtil.of_type(_hit_tank1(m), &"shell_hit")
			assert_eq(hit.size(), 1)
			assert_eq(hit[0].data["result"], k[0])
			results["%s_%s" % [k[0], braced]] = hit[0].data["damage"]
	assert_eq(results["pen_true"], results["pen_false"], "pens unchanged")
	assert_eq(results["chip_true"], results["chip_false"], "chips unchanged")
	assert_eq(results["partial_true"], roundi(results["partial_false"] * 0.75), "partials x0.75")
	assert_lt(results["partial_true"], results["partial_false"])


func test_brace_ends_and_partials_hurt_fully_again() -> void:
	var m := _m()
	m.state.tanks[0].def.gun.pen_mult = 0.6
	_use(m, 1, "Q")
	_run(m, 120)
	assert_false(_has(m, 1, "brace"))
	var dmg := int(SimTestUtil.of_type(_hit_tank1(m), &"shell_hit")[0].data["damage"])
	var m2 := _m()
	m2.state.tanks[0].def.gun.pen_mult = 0.6
	assert_eq(dmg, int(SimTestUtil.of_type(_hit_tank1(m2), &"shell_hit")[0].data["damage"]))


# --- Ambush ----------------------------------------------------------------------------------------------------

func test_ambush_arms_then_is_active_then_expires() -> void:
	var m := _m({"t_med": ["td", ""]})
	_use(m, 0, "Q")
	var st := Abilities.status(m.state.tanks[0], "ambush")
	assert_eq(st.phase, "arming")
	assert_false(Abilities.is_ambushed(m.state.tanks[0]))
	var ev := _run(m, 58)   # ticks 1..58
	assert_eq(st.phase, "arming")
	ev = m.step({})   # tick 59: arming (60 ticks) done
	var ph := SimTestUtil.of_type(ev, &"status_phase")
	assert_eq(ph.size(), 1)
	assert_eq(ph[0].data["phase"], "active")
	assert_true(Abilities.is_ambushed(m.state.tanks[0]))
	assert_eq(st.end_tick, 60 + 300, "10 s of active ambush")
	_run(m, 299)   # through tick 358
	assert_true(_has(m, 0, "ambush"))
	ev = m.step({})   # tick 359
	assert_eq(SimTestUtil.of_type(ev, &"status_ended")[0].data["reason"], "expired")


func test_ambush_breaks_on_hull_movement_and_hull_turn_but_not_turret_aim() -> void:
	var aim := _m({"t_med": ["td", ""]})
	_use(aim, 0, "Q")
	_run(aim, 80, {0: _cmd("", 0.0, 0.0, Vector2(50, 0))})
	assert_true(Abilities.is_ambushed(aim.state.tanks[0]), "turret aim is allowed")
	var drive := _m({"t_med": ["td", ""]})
	_use(drive, 0, "Q")
	var ev := _run(drive, 4, {0: _cmd("", 1.0)})
	var ended := SimTestUtil.of_type(ev, &"status_ended")
	assert_eq(ended.size(), 1)
	assert_eq(ended[0].data["reason"], "moved")
	assert_false(_has(drive, 0, "ambush"))
	var turn := _m({"t_med": ["td", ""]})
	_use(turn, 0, "Q")
	ev = turn.step({0: _cmd("", 0.0, 1.0)})
	assert_eq(SimTestUtil.of_type(ev, &"status_ended")[0].data["reason"], "moved", "a hull turn breaks it in the same tick")
	var arming := _m({"t_med": ["td", ""]})
	_use(arming, 0, "Q")
	arming.step({0: _cmd("", 0.0, 1.0)})
	assert_false(_has(arming, 0, "ambush"), "moving while arming cancels it too")


func test_ambush_breaks_on_firing_and_the_first_shot_is_more_accurate() -> void:
	var gun_mut := func(g: Dictionary) -> void:
		g["dispersion"] = {"base_deg": 1.0, "moving_add_deg": 0, "turret_turn_add_deg": 0, "recovery_s": 1.5}
	var m := _m({"t_med": ["td", ""]}, {"gun_mut": gun_mut})
	var t := m.state.tanks[0]
	_use(m, 0, "Q")
	assert_almost_eq(Gun.cone_rad(t), deg_to_rad(1.0), 1.0e-9, "arming: no bonus yet")
	_run(m, 70)
	assert_almost_eq(Gun.cone_rad(t), deg_to_rad(1.0) * 0.8, 1.0e-9, "active: first shot x0.8")
	var ev := m.step({0: _cmd("", 0.0, 0.0, _aim(m), true)})
	assert_eq(SimTestUtil.of_type(ev, &"shot_fired").size(), 1)
	var ended := SimTestUtil.of_type(ev, &"status_ended")
	assert_eq(ended[0].data["reason"], "fired")
	assert_almost_eq(Gun.cone_rad(t), deg_to_rad(1.0), 1.0e-9, "back to normal for the next shot")
	var arm := _m({"t_med": ["td", ""]})
	_use(arm, 0, "Q")
	arm.step({0: _cmd("", 0.0, 0.0, _aim(arm), true)})
	assert_false(_has(arm, 0, "ambush"), "firing while arming breaks it too")


func test_ambush_breaks_on_damage() -> void:
	var b := _m({"t_heavy": ["td", ""]})   # tank 1 is the one _hit_tank1 shoots at
	_use(b, 1, "Q")
	assert_true(_has(b, 1, "ambush"))
	var ev := _hit_tank1(b)
	assert_eq(SimTestUtil.of_type(ev, &"shell_hit").size(), 1)
	var ended := SimTestUtil.of_type(ev, &"status_ended")
	assert_eq(ended.size(), 1)
	assert_eq(ended[0].data["reason"], "damaged")
	assert_false(_has(b, 1, "ambush"))


# --- Repair Aura -----------------------------------------------------------------------------------------------

func _aura(extra: Dictionary = {}) -> Match:
	# tank 0 (support, aura) and tank 1 (its ally, heavy) on team 0, tank 2 the enemy; the ally 10 m away
	var m := _m({"t_med": ["support", ""]}, extra.merged({"three": true}))
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(m, 1, Vector2(10, 50), 0.0)
	m.state.tanks[1].hp = 300
	return m


func test_repair_aura_heals_allies_in_range_with_a_clear_line_not_beyond_the_radius_and_not_the_enemy() -> void:
	var m := _aura()
	m.state.tanks[0].hp = 300
	m.state.tanks[2].hp = 300
	var ev := _use(m, 0, "Q")
	assert_eq(SimTestUtil.of_type(ev, &"status_applied")[0].data["status"], "repair_aura")
	ev.append_array(_run(m, 181))   # 6 s = 180 ticks of 0.2 hp (1 % of 600 hp per s); the last events flush after
	assert_between(m.state.tanks[1].hp, 335, 336, "ally: +36")
	assert_between(m.state.tanks[0].hp, 335, 336, "the user heals itself too")
	assert_eq(m.state.tanks[2].hp, 300, "the enemy not")
	assert_false(_has(m, 0, "repair_aura"), "over")
	var healed := SimTestUtil.of_type(ev, &"tank_healed")
	var sum := 0
	for h in healed:
		if h.data["tank"] == 1:
			sum += int(h.data["amount"])
			assert_eq(h.data["source"], "repair_aura")
	assert_eq(sum, m.state.tanks[1].hp - 300, "the events add up to the healing")
	assert_lte(healed.size(), 2 * 6 + 2, "at most one event per second per tank")
	var far := _aura()
	SimTestUtil.place(far, 1, Vector2(18.5, 50), 0.0)
	_use(far, 0, "Q")
	_run(far, 60)
	assert_eq(far.state.tanks[1].hp, 300, "beyond 18 m")
	SimTestUtil.place(far, 1, Vector2(17.5, 50), 0.0)
	_run(far, 30)
	assert_gt(far.state.tanks[1].hp, 300, "inside 18 m")


func test_repair_aura_does_not_overheal_and_is_stopped_by_walls_and_smoke() -> void:
	var m := _aura()
	m.state.tanks[1].hp = 599
	_use(m, 0, "Q")
	_run(m, 60)
	assert_eq(m.state.tanks[1].hp, 600, "no overheal")
	assert_eq(m.state.tanks[1].heal_accum, 0.0)
	var wall := _aura({"obstacles": [["wall", "high", Vector2(5, 50), 1.0, 8.0]]})
	_use(wall, 0, "Q")
	_run(wall, 90)
	assert_eq(wall.state.tanks[1].hp, 300, "a high wall between: no line")
	assert_between(wall.state.tanks[0].hp, 600, 600, "the user is not affected by its own blocked line")
	var low := _aura({"obstacles": [["wall", "low", Vector2(5, 50), 1.0, 8.0]]})
	_use(low, 0, "Q")
	_run(low, 30)
	assert_gt(low.state.tanks[1].hp, 300, "a low wall does not block")
	var smoke := _aura()
	smoke.state.smokes.append(SmokeArea.make(0, 2, 1, Vector2(5, 50), 3.0, 0, 1000))
	_use(smoke, 0, "Q")
	_run(smoke, 60)
	assert_eq(smoke.state.tanks[1].hp, 300, "smoke between blocks the aura")


func test_the_strongest_heal_source_applies_not_the_sum() -> void:
	var weak := _aura()
	weak.state.tanks[1].def.regen_frac_s = 0.003   # Field Repairs rank 2, weaker than the aura's 0.01
	_use(weak, 0, "Q")
	_run(weak, 59)
	var plain := _aura()
	_use(plain, 0, "Q")
	_run(plain, 59)
	assert_eq(weak.state.tanks[1].hp, plain.state.tanks[1].hp, "aura 1 %/s wins over 0.3 %/s")
	var strong := _aura()
	strong.state.tanks[1].def.regen_frac_s = 0.02
	_use(strong, 0, "Q")
	_run(strong, 59)
	assert_gt(strong.state.tanks[1].hp, plain.state.tanks[1].hp, "regen 2 %/s beats the aura")
	assert_between(strong.state.tanks[1].hp - 300, 23, 24, "60 ticks x 0.4 hp (not 0.6)")
	# Field Repairs only out of combat
	var combat := _aura()
	combat.state.tanks[1].def.regen_frac_s = 0.02
	combat.state.tanks[1].last_combat_tick = 0
	_run(combat, 200)
	assert_eq(combat.state.tanks[1].hp, 300, "within 8 s of combat: no regeneration")
	_run(combat, 100)   # tick 300 > 0 + 240
	assert_gt(combat.state.tanks[1].hp, 300)
	var ev := _run(combat, 60)
	var healed := SimTestUtil.of_type(ev, &"tank_healed")
	assert_gt(healed.size(), 0)
	assert_eq(healed[0].data["source"], "field_repairs")


# --- Observe, stabilizer, quick lay, steady advance ------------------------------------------------------------

func test_observe_extends_sight_while_standing_and_ends_on_movement() -> void:
	var m := _m({"t_med": ["medium", "observe"]})
	_level(m, 0, 3)
	SimTestUtil.place(m, 1, Vector2(0, 50 - 120), 180.0)   # 120 m ahead: beyond the 100 m sight
	assert_false(Vision.can_see(m.state, 0, 1))
	var ev := _use(m, 0, "E")
	assert_eq(SimTestUtil.of_type(ev, &"status_applied")[0].data["end_tick"], 240, "8 s")
	assert_true(Vision.can_see(m.state, 0, 1), "125 m")
	SimTestUtil.place(m, 1, Vector2(0, 50 - 126), 180.0)
	assert_false(Vision.can_see(m.state, 0, 1), "126 m is beyond 100 + 25")
	SimTestUtil.place(m, 1, Vector2(0, 50 - 125), 180.0)
	assert_true(Vision.can_see(m.state, 0, 1), "exactly 125 m: <=")
	var moved := _run(m, 6, {0: _cmd("", 1.0)})
	assert_eq(SimTestUtil.of_type(moved, &"status_ended")[0].data["reason"], "moved")
	assert_false(_has(m, 0, "observe"))
	var e := _m({"t_med": ["medium", "observe"]})
	_level(e, 0, 3)
	_use(e, 0, "E")
	var expired := _run(e, 239)
	assert_eq(SimTestUtil.of_type(expired, &"status_ended")[0].data["reason"], "expired")


func _moving_gun(g: Dictionary) -> void:
	g["dispersion"] = {"base_deg": 1.0, "moving_add_deg": 4.0, "turret_turn_add_deg": 2.0, "recovery_s": 2.0}


## Bloom (rad) of tank 0 after driving at full throttle for [param ticks] with the given E ability used first.
func _bloom_driving(e: String, ticks: int, throttle: float = 1.0) -> float:
	var m := _m({"t_med": ["medium", e]}, {"gun_mut": _moving_gun})
	_level(m, 0, 3)
	SimTestUtil.place(m, 0, Vector2(0, 90), 0.0)
	m.step({0: _cmd("E" if e != "" else "", throttle)})
	_run(m, ticks - 1, {0: _cmd("", throttle)})
	return m.state.tanks[0].bloom_rad


func test_stabilizer_and_moving_fire_cut_movement_bloom_to_a_quarter() -> void:
	var base := _bloom_driving("", 100)
	assert_almost_eq(base, deg_to_rad(4.0), 1.0e-9, "full speed: the whole moving add")
	for id in ["stabilizer", "moving_fire"]:
		assert_almost_eq(_bloom_driving(id, 100), deg_to_rad(4.0) * 0.25, 1.0e-9, id)


func test_stabilizer_shortens_the_recovery_time() -> void:
	var m := _m({"t_med": ["medium", "stabilizer"]}, {"gun_mut": _moving_gun})
	_level(m, 0, 3)
	var plain := _m({"t_med": ["medium", ""]}, {"gun_mut": _moving_gun})
	m.state.tanks[0].bloom_rad = deg_to_rad(3.0)
	plain.state.tanks[0].bloom_rad = deg_to_rad(3.0)
	m.step({0: _cmd("E")})
	plain.step({})
	var rate := (deg_to_rad(4.0) + deg_to_rad(2.0)) / 2.0 / 30.0   # per tick, recovery_s 2
	assert_almost_eq(plain.state.tanks[0].bloom_rad, deg_to_rad(3.0) - rate, 1.0e-9)
	assert_almost_eq(m.state.tanks[0].bloom_rad, deg_to_rad(3.0) - rate / 0.75, 1.0e-9, "recovery time x0.75")


func test_quick_lay_halves_the_recovery_time_with_a_floor_with_snap_lay() -> void:
	var m := _m({"t_med": ["medium", "quick_lay"]}, {"gun_mut": _moving_gun})
	_level(m, 0, 3)
	m.state.tanks[0].bloom_rad = deg_to_rad(3.0)
	m.step({0: _cmd("E")})
	var rate := (deg_to_rad(4.0) + deg_to_rad(2.0)) / 2.0 / 30.0
	assert_almost_eq(m.state.tanks[0].bloom_rad, deg_to_rad(3.0) - rate / 0.5, 1.0e-9)
	# with a strong Snap Lay the total never goes below 0.40
	var f := _m({"t_med": ["medium", "quick_lay"]}, {"gun_mut": _moving_gun})
	_level(f, 0, 3)
	f.state.tanks[0].def.crew_recovery_mult = 0.6   # 0.6 x 0.5 = 0.3 -> floored to 0.4
	f.state.tanks[0].bloom_rad = deg_to_rad(3.0)
	f.step({0: _cmd("E")})
	assert_almost_eq(f.state.tanks[0].bloom_rad, deg_to_rad(3.0) - rate / 0.4, 1.0e-9)
	assert_almost_eq(f.state.tanks[0].mods.recovery_total(f.state.tanks[0], 0.4), 0.4, 1.0e-9)
	# the crew's own Snap Lay is not floored
	var c := _m({"t_med": ["medium", ""]})
	c.state.tanks[0].def.crew_recovery_mult = 0.3
	assert_almost_eq(c.state.tanks[0].mods.recovery_total(c.state.tanks[0], 0.4), 0.3, 1.0e-9)


func test_steady_advance_works_only_while_creeping_and_the_smallest_multiplier_wins() -> void:
	var slow := _m({"t_med": ["medium", "steady_advance"]}, {"gun_mut": _moving_gun})
	_level(slow, 0, 3)
	SimTestUtil.place(slow, 0, Vector2(0, 90), 0.0)
	slow.step({0: _cmd("E", 0.3)})   # target speed 3 m/s = 0.3 x top: creeping
	_run(slow, 40, {0: _cmd("", 0.3)})
	assert_almost_eq(slow.state.tanks[0].speed, 3.0, 1.0e-9)
	assert_almost_eq(slow.state.tanks[0].bloom_rad, deg_to_rad(4.0) * 0.3 * 0.35, 1.0e-9, "x0.35 up to 0.4 x top speed")
	var fast := _m({"t_med": ["medium", "steady_advance"]}, {"gun_mut": _moving_gun})
	_level(fast, 0, 3)
	SimTestUtil.place(fast, 0, Vector2(0, 90), 0.0)
	fast.step({0: _cmd("E", 0.6)})
	_run(fast, 40, {0: _cmd("", 0.6)})
	assert_almost_eq(fast.state.tanks[0].speed, 6.0, 1.0e-9)
	assert_almost_eq(fast.state.tanks[0].bloom_rad, deg_to_rad(4.0) * 0.6, 1.0e-9, "above 0.4 x top speed: no bonus")
	# strongest of crew / stabilizer / steady advance: the smallest only
	var t := _m({"t_med": ["medium", "steady_advance"]})
	_level(t, 0, 3)
	t.state.tanks[0].def.crew_moving_disp_mult = 0.5
	t.step({0: _cmd("E")})
	assert_almost_eq(t.state.tanks[0].mods.moving_mult(t.state.tanks[0]), 0.35, 1.0e-9, "not 0.5 x 0.35")
	t.state.tanks[0].def.crew_moving_disp_mult = 0.2
	assert_almost_eq(t.state.tanks[0].mods.moving_mult(t.state.tanks[0]), 0.2, 1.0e-9)


# --- prepared shots --------------------------------------------------------------------------------------------

func _disp_gun(g: Dictionary) -> void:
	g["dispersion"] = {"base_deg": 1.0, "moving_add_deg": 0, "turret_turn_add_deg": 0, "recovery_s": 1.5}
	_apcr_gun(g)


func test_precision_shot_tightens_only_the_next_shot_even_a_miss() -> void:
	var m := _m({"t_med": ["medium", "precision_shot"]}, {"gun_mut": _disp_gun})
	_level(m, 0, 3)
	var t := m.state.tanks[0]
	_use(m, 0, "E")
	assert_almost_eq(Gun.cone_rad(t), deg_to_rad(1.0) * 0.6, 1.0e-9)
	var ev := m.step({0: _cmd("", 0.0, 0.0, Vector2(80, 50), true)})   # aimed at nothing: it misses
	var shot := SimTestUtil.of_type(ev, &"shot_fired")
	assert_eq(shot.size(), 1)
	assert_eq(shot[0].data["prep"], "precision_shot")
	var ended := SimTestUtil.of_type(ev, &"status_ended")
	assert_eq(ended[0].data["reason"], "consumed")
	assert_almost_eq(Gun.cone_rad(t), deg_to_rad(1.0), 1.0e-9)
	var later := _run(m, 100, {0: _cmd("", 0.0, 0.0, Vector2(80, 50), true)})
	assert_eq(SimTestUtil.of_type(later, &"shot_fired")[0].data["prep"], "", "the next shell is a plain one")


func test_a_prepared_shot_expires_after_its_window() -> void:
	var m := _m({"t_med": ["medium", "precision_shot"]}, {"gun_mut": _disp_gun})
	_level(m, 0, 3)
	_use(m, 0, "E")
	var ev := _run(m, 179)   # window 6 s = 180 ticks
	assert_eq(SimTestUtil.of_type(ev, &"status_ended")[0].data["reason"], "expired")
	var shot := SimTestUtil.of_type(m.step({0: _cmd("", 0.0, 0.0, _aim(m), true)}), &"shot_fired")
	assert_eq(shot[0].data["prep"], "")


func test_hvap_fires_apcr_for_two_shells_then_ap() -> void:
	var m := _m({"t_med": ["medium", "apcr_burst"]}, {"gun_mut": _apcr_gun})
	_level(m, 0, 3)
	_use(m, 0, "E")
	assert_eq(Abilities.status(m.state.tanks[0], "hvap").charges, 2)
	var fire := {0: _cmd("", 0.0, 0.0, _aim(m), true)}
	var ev := _run(m, 100, fire)   # reload 90 ticks: shots in ticks 1 and 91
	var shots := SimTestUtil.of_type(ev, &"shot_fired")
	assert_eq(shots.size(), 2)
	assert_eq(shots[0].data["ammo"], "apcr")
	assert_eq(shots[0].data["prep"], "hvap")
	assert_eq(shots[1].data["ammo"], "apcr")
	assert_false(_has(m, 0, "hvap"), "both charges used")
	assert_eq(SimTestUtil.of_type(ev, &"status_ended")[0].data["reason"], "consumed")
	assert_eq(SimTestUtil.of_type(ev, &"status_ended").size(), 1, "ended once, after the second shell")
	var third := SimTestUtil.of_type(_run(m, 100, fire), &"shot_fired")
	assert_eq(third[0].data["ammo"], "ap")
	# the apcr shell hits with the apcr table (more pen than ap at the same range)
	var hits := SimTestUtil.of_type(ev, &"shell_hit")
	assert_gt(hits.size(), 0)
	assert_eq(hits[0].data["ammo"], "apcr")
	assert_gt(float(hits[0].data["pen"]), 150.0, "apcr pen table 250 at 0 m")


func test_hvap_charges_also_expire_with_the_window() -> void:
	var m := _m({"t_med": ["medium", "hvap"]}, {"gun_mut": _apcr_gun})
	_level(m, 0, 3)
	_use(m, 0, "E")
	var ev := _run(m, 299)   # window 10 s = 300 ticks
	assert_eq(SimTestUtil.of_type(ev, &"status_ended")[0].data["reason"], "expired")


func test_demolition_shot_is_consumed_and_does_nothing_to_tanks() -> void:
	var plain := _m({"t_med": ["medium", ""]})
	var dem := _m({"t_med": ["medium", "demolition_shot"]})
	_level(dem, 0, 3)
	_use(dem, 0, "E")
	var a := _run(dem, 30, {0: _cmd("", 0.0, 0.0, _aim(dem), true)})
	var b := _run(plain, 31, {0: _cmd("", 0.0, 0.0, _aim(plain), true)})
	assert_eq(SimTestUtil.of_type(a, &"status_ended")[0].data["reason"], "consumed")
	var da := SimTestUtil.of_type(a, &"shell_hit")
	var db_ := SimTestUtil.of_type(b, &"shell_hit")
	assert_gt(da.size(), 0)
	assert_eq(da[0].data["damage"], db_[0].data["damage"], "no extra damage to a tank")


# --- determinism -----------------------------------------------------------------------------------------------

func _scripted(seed_value: int) -> Match:
	var gun_mut := func(g: Dictionary) -> void:
		_disp_gun(g)
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.add_seat(0, "t_med")
	setup.add_seat(1, "t_heavy")
	var roles := {"t_med": ["medium", "vision_port_shot"], "t_heavy": ["heavy", "hvap"]}
	var m := Match.new(SimTestUtil.new_db(_opts(roles, {"gun_mut": gun_mut})), setup, seed_value)
	m.state.tanks[0].crew.level = 3
	m.state.tanks[1].crew.level = 3
	for tick in 400:
		var c0 := _cmd("", 0.2, 0.0, m.state.tanks[1].pos, true)
		var c1 := _cmd("", 0.0, 0.0, m.state.tanks[0].pos, true)
		if tick == 5:
			c0.ability = "E"
		if tick == 10:
			c1.ability = "E"
		if tick == 40:
			c0.ability = "Q"
			c1.ability = "Q"
		if tick == 200:
			c0.ability = "E"
			c1.ability = "Q"
		m.step({0: c0, 1: c1})
	return m


func test_a_scripted_duel_with_abilities_is_deterministic() -> void:
	var a := _scripted(7)
	var b := _scripted(7)
	assert_gte(SimTestUtil.of_type(a.event_log, &"ability_used").size(), 4, "sanity: the abilities ran")
	assert_gt(SimTestUtil.of_type(a.event_log, &"ability_refused").size(), 0, "and some were refused")
	assert_gt(SimTestUtil.of_type(a.event_log, &"shot_fired").size(), 4)
	var ja := a.event_log.map(func(e: SimEvent) -> Dictionary: return e.to_dict())
	var jb := b.event_log.map(func(e: SimEvent) -> Dictionary: return e.to_dict())
	assert_eq(JSON.stringify(ja), JSON.stringify(jb), "identical event log")
	assert_eq(a.state_hash(), b.state_hash(), "identical state hash")
	assert_ne(_scripted(8).state_hash(), a.state_hash(), "another seed differs")


func test_every_new_state_field_is_part_of_the_state_hash() -> void:
	var base := _m().state_hash()
	assert_eq(_m().state_hash(), base, "sanity: same setup, same hash")
	var muts: Dictionary = {
		"a status": func(m: Match) -> void:
			m.state.tanks[0].statuses.append(StatusState.make("sprint", 0, 150, 0, "sprint")),
		"a cooldown": func(m: Match) -> void:
			m.state.tanks[0].cooldowns["sprint"] = 99,
		"immune_until": func(m: Match) -> void:
			m.state.tanks[0].immune_until["blinded"] = 99,
		"heal_accum": func(m: Match) -> void:
			m.state.tanks[0].heal_accum = 0.5,
		"a smoke area": func(m: Match) -> void:
			m.state.smokes.append(SmokeArea.make(0, 0, 0, Vector2(1, 2), 10.0, 5, 50)),
	}
	for what: String in muts:
		var m := _m()
		(muts[what] as Callable).call(m)
		assert_ne(m.state_hash(), base, "%s changes the hash" % what)
	# the preparation a shell carries
	var s0 := _m()
	var s1 := _m()
	for m in [s0, s1]:
		var shell := ShellState.make(0, Vector2(0, 40), 1.0, Vector2(0, -1), 300.0)
		shell.id = 0
		(m as Match).state.shells.append(shell)
	assert_eq(s0.state_hash(), s1.state_hash())
	s1.state.shells[0].prep = "vision_port_shot"
	assert_ne(s0.state_hash(), s1.state_hash(), "shell.prep changes the hash")

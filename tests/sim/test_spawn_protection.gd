extends GutTest
## Spawn protection (B193; sim/units/spawn_protection.gd, `spawn_protection` of data/rules/skirmish.json and match.json): a respawned tank takes no
## damage until it fires, leaves its spawn zone or the time is up; never at the match start. Real data on `skirmish_01` (`hq` place 0 of team 1 is (72, 0)).

var _db: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.load_db()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


# --- helpers -------------------------------------------------------------------------------------------------------

func _skirmish(seed: int = 1) -> Match:
	var setup := SkirmishSeats.make_setup(_db, "skirmish_01", 1, ["germany", "allies"], "pz4g", 2, seed)
	var m := Match.new(_db, setup, seed)
	assert_eq(m.errors, PackedStringArray(), "skirmish setup")
	return m


func _run(m: Match, ticks: int) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for i in ticks:
		out.append_array(m.step({}))
	return out


## Tank [param id] dies without a shot and respawns in the next step (so it is a respawn, not the match start); returns that step's events.
func _respawn(m: Match, id: int) -> Array[SimEvent]:
	var t := m.state.tanks[id]
	t.alive = false
	t.hp = 0
	t.respawn_tick = m.state.tick
	return m.step({})


## A shell of tank [param owner] that starts 3 m beside tank [param target] and hits it in the next tick.
func _shell_at(m: Match, owner: int, target: int) -> void:
	var t := m.state.tanks[target]
	var shell := ShellState.make(owner, t.pos + Vector2(0, 3), 1.0, Vector2(0, -1), m.defs[owner].gun.shell_speed_mps)
	shell.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	m.state.shells.append(shell)


func _fire_cmd(m: Match, id: int) -> TankCommand:
	var t := m.state.tanks[id]
	var c := TankCommand.new()
	c.fire = true
	c.aim_point = t.pos + SimMath.dir(t.heading) * 40.0
	return c


func _protected_events(events: Array[SimEvent]) -> Array[SimEvent]:
	return SimTestUtil.of_type(events, &"spawn_protection_end")


# --- data ----------------------------------------------------------------------------------------------------------

func test_both_rule_files_carry_the_block_and_the_rules_read_it() -> void:
	for id in ["skirmish", "match"]:
		var sp: Dictionary = _db.rules(id)["spawn_protection"]
		var r := MatchRules.from_skirmish(_db.rules(id), 30) if id == "skirmish" else MatchRules.from_dict(_db.rules(id), 30)
		assert_true(r.spawn_protection_on(), id)
		assert_eq(r.spawn_protect_ticks, roundi(float(sp["duration_s"]) * 30.0), id)
		assert_eq(r.spawn_protect_leave_m, float(sp["leave_radius_m"]), id)
	var none := MatchRules.new()
	assert_false(none.spawn_protection_on(), "off by default")


func test_the_validator_checks_the_block_and_takes_it_absent() -> void:
	var bad := EconomyTestUtil.edited_load(func(files: Dictionary) -> void:
		files["rules/skirmish.json"]["spawn_protection"] = {"duration_s": 0, "leave_radius_m": "far"})
	var text := "\n".join(bad["errors"])
	assert_string_contains(text, "spawn_protection.duration_s")
	assert_string_contains(text, "spawn_protection.leave_radius_m")
	var missing := EconomyTestUtil.edited_load(func(files: Dictionary) -> void:
		files["rules/skirmish.json"].erase("spawn_protection")
		files["rules/match.json"].erase("spawn_protection"))
	assert_eq(missing["errors"].size(), 0, "the key is optional (absent = off)")


# --- the rule ------------------------------------------------------------------------------------------------------

func test_a_respawned_tank_is_protected_and_the_match_start_is_not() -> void:
	var m := _skirmish()
	for t in m.state.tanks:
		assert_false(SpawnProtection.is_protected(t), "tank %d at the match start" % t.id)
	var events := _respawn(m, 1)
	var t1 := m.state.tanks[1]
	assert_eq(SimTestUtil.of_type(events, &"respawn").size(), 1)
	assert_true(SpawnProtection.is_protected(t1))
	assert_eq(t1.spawn_protect_until_tick, 0 + m.state.match_rules.spawn_protect_ticks)
	assert_eq(t1.spawn_protect_pos, t1.pos, "the spawn point")
	assert_false(SpawnProtection.is_protected(m.state.tanks[0]), "the other tank never died")
	assert_true(_protected_events(events).is_empty(), "nothing ended yet")


func test_a_shell_on_a_protected_tank_does_no_damage_and_is_absorbed() -> void:
	var m := _skirmish()
	_respawn(m, 1)
	var t1 := m.state.tanks[1]
	_shell_at(m, 0, 1)
	var events := _run(m, 2)
	assert_true(SimTestUtil.of_type(events, &"shell_hit").is_empty(), "no hit")
	var gone := SimTestUtil.of_type(events, &"shell_expired")
	assert_eq(gone.size(), 1)
	assert_eq(str(gone[0].data["reason"]), "protected")
	assert_eq(int(gone[0].data["target"]), 1)
	assert_eq(t1.hp, t1.max_hp)
	assert_true(m.state.shells.is_empty(), "the shell is gone, it does not fly on")
	assert_true(t1.alive)
	assert_eq(t1.last_combat_tick, TankState.NO_COMBAT, "no combat timer either")


func test_an_unprotected_tank_takes_the_same_shell() -> void:
	var m := _skirmish()
	_shell_at(m, 0, 1)   # tank 1 never died: the match start is not protected
	var events := _run(m, 2)
	assert_eq(SimTestUtil.of_type(events, &"shell_hit").size(), 1)
	assert_lt(m.state.tanks[1].hp, m.state.tanks[1].max_hp)


func test_without_the_data_block_nothing_is_protected() -> void:
	var m := _skirmish()
	m.state.match_rules.spawn_protect_ticks = 0
	_respawn(m, 1)
	assert_false(SpawnProtection.is_protected(m.state.tanks[1]))
	_shell_at(m, 0, 1)
	assert_eq(SimTestUtil.of_type(_run(m, 2), &"shell_hit").size(), 1)


func test_the_protection_ends_when_the_tank_fires() -> void:
	var m := _skirmish()
	_respawn(m, 1)
	var events := m.step({1: _fire_cmd(m, 1)})
	assert_eq(SimTestUtil.of_type(events, &"shot_fired").size(), 1, "it fired")
	var ended := _protected_events(events)
	assert_eq(ended.size(), 1)
	assert_eq(str(ended[0].data["reason"]), "fired")
	assert_eq(int(ended[0].data["tank"]), 1)
	assert_false(SpawnProtection.is_protected(m.state.tanks[1]))
	_shell_at(m, 0, 1)
	assert_eq(SimTestUtil.of_type(_run(m, 2), &"shell_hit").size(), 1, "now it can be hit")


func test_the_protection_ends_when_the_tank_leaves_the_zone_and_not_at_the_exact_radius() -> void:
	var m := _skirmish()
	_respawn(m, 1)
	var t1 := m.state.tanks[1]
	var leave := m.state.match_rules.spawn_protect_leave_m
	SimTestUtil.place(m, 1, t1.spawn_protect_pos + Vector2(-leave, 0.0), 270.0)
	assert_true(_protected_events(m.step({})).is_empty(), "exactly on the radius: still inside")
	assert_true(SpawnProtection.is_protected(t1))
	SimTestUtil.place(m, 1, t1.spawn_protect_pos + Vector2(-leave - 0.25, 0.0), 270.0)
	var ended := _protected_events(m.step({}))
	assert_eq(ended.size(), 1)
	assert_eq(str(ended[0].data["reason"]), "left")
	assert_false(SpawnProtection.is_protected(t1))


func test_the_protection_lasts_exactly_the_duration() -> void:
	var m := _skirmish()
	_respawn(m, 1)
	var t1 := m.state.tanks[1]
	var until := t1.spawn_protect_until_tick
	assert_eq(m.state.tick, 1)
	_run(m, until - 2 - m.state.tick + 1)   # state.tick is now until - 1: the last protected tick
	assert_eq(m.state.tick, until - 1)
	_shell_at(m, 0, 1)
	var last := m.step({})
	assert_eq(SimTestUtil.of_type(last, &"shell_hit").size(), 0, "the last protected tick blocks the shell")
	assert_eq(str(SimTestUtil.of_type(last, &"shell_expired")[0].data["reason"]), "protected")
	assert_true(SpawnProtection.is_protected(t1))
	_shell_at(m, 0, 1)
	var first := m.step({})   # tick == until
	var ended := _protected_events(first)
	assert_eq(ended.size(), 1)
	assert_eq(str(ended[0].data["reason"]), "time")
	assert_eq(ended[0].tick, until)
	assert_eq(SimTestUtil.of_type(first, &"shell_hit").size(), 1, "the first tick without protection hits")


func test_a_second_death_and_respawn_protects_again() -> void:
	var m := _skirmish()
	_respawn(m, 1)
	m.step({1: _fire_cmd(m, 1)})
	assert_false(SpawnProtection.is_protected(m.state.tanks[1]))
	_respawn(m, 1)
	assert_true(SpawnProtection.is_protected(m.state.tanks[1]))
	assert_eq(m.state.tanks[1].spawn_protect_until_tick, m.state.tick - 1 + m.state.match_rules.spawn_protect_ticks)


func test_a_lane_match_protects_respawned_tanks_too() -> void:
	var s := MatchSetup.new()
	s.map_id = "lanes_01"
	s.start = "hq"
	s.match_rules = true
	s.add_seat(0, "pz4h")
	s.add_seat(1, "m4_75")
	var m := Match.new(_db, s, 1)
	assert_true(m.state.match_rules.spawn_protection_on())
	var t := m.state.tanks[0]
	t.alive = false
	t.hp = 0
	t.respawn_tick = m.state.tick
	m.step({})
	assert_true(SpawnProtection.is_protected(t))


# --- determinism ---------------------------------------------------------------------------------------------------

func _scripted(seed: int, protected: bool) -> Dictionary:
	var m := _skirmish(seed)
	if not protected:
		m.state.match_rules.spawn_protect_ticks = 0
	_respawn(m, 1)
	for i in 400:
		var cmds: Dictionary = {}
		if i % 40 == 5:
			cmds[0] = _fire_cmd(m, 0)
		if i == 100:
			SimTestUtil.place(m, 1, m.state.tanks[1].pos + Vector2(-20, 0), 270.0)
		m.step(cmds)
		if i % 90 == 0:
			_shell_at(m, 0, 1)
	return {"hash": m.state_hash(), "log": m.event_log.size()}


func test_same_seed_same_state_and_the_protection_is_part_of_it() -> void:
	assert_eq(_scripted(3, true), _scripted(3, true), "same data, seed and inputs: same hash and log")
	assert_ne(_scripted(3, true)["hash"], _scripted(3, false)["hash"], "the protection changes the match")


# --- the bot -------------------------------------------------------------------------------------------------------

## Tank 0 respawns (or not) on its place, stands on its place 22 m from the bot of tank 1, which is stepped alone; returns the shots of tank 1
## in the first 140 ticks (inside the protection) and the shots in the next 150, and the last fire block seen inside the protection.
func _bot_shots(protected: bool) -> Dictionary:
	var m := _skirmish()
	m.state.kill_target = 99
	if not protected:
		m.state.match_rules.spawn_protect_ticks = 0
	var bot := SkirmishBot.new(_db, m, 1, "normal", false)
	_respawn(m, 0)
	SimTestUtil.place(m, 0, Vector2(-72, 0), 90.0)
	SimTestUtil.place(m, 1, Vector2(-50, 0), 270.0)
	var early := 0
	var late := 0
	var blocks: Dictionary = {}
	for i in 290:
		var events := m.step({1: bot.command_for_tick(m)})
		var shots := SimTestUtil.of_type(events, &"shot_fired").size()
		if i < 140:
			early += shots
			blocks[bot.duel.fire_block] = true
		else:
			late += shots
	return {"early": early, "late": late, "blocks": blocks}


func test_a_bot_holds_its_fire_on_a_protected_enemy_and_shoots_when_it_ends() -> void:
	var control := _bot_shots(false)
	assert_gt(int(control["early"]), 0, "without protection the bot shoots a visible enemy at once")
	var held := _bot_shots(true)
	assert_eq(int(held["early"]), 0, "no shot into the shield")
	assert_true((held["blocks"] as Dictionary).has(&"protected"), "it knows why: %s" % str(held["blocks"].keys()))
	assert_gt(int(held["late"]), 0, "and it fires once the protection is over")

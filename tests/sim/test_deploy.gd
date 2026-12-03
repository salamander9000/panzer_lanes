extends GutTest
## Artillery mode, the Deploy status (design/specs/artillery.md, ADR 0051; sim/abilities/abilities.gd, ability_mods.gd, sim/core/match.gd):
## E while standing still deploys (3 s = 90 ticks), E while deployed packs up (2 s = 60 ticks); no driving in any phase, a pivot only when
## deployed, no fire while deploying / packing; the deployed gun is a second composed def; death ends it; no tank / gun change at the HQ.
## Real data: the Brummbär (stuh43_150, `deployed` block) on `duel_arena` (tank 0 at (0, 60) facing north, tank 1 an m4_75 far away).

const DEPLOY_TICKS := 90
const PACK_TICKS := 60

var _db: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.load_db()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _m(seed: int = 1) -> Match:
	var setup := MatchSetup.new()
	setup.map_id = "duel_arena"
	setup.start = "headon"
	setup.add_seat(0, "brummbaer")
	setup.add_seat(1, "m4_75")
	var m := Match.new(_db, setup, seed)
	assert_eq(m.errors, PackedStringArray(), "setup")
	SimTestUtil.place(m, 0, Vector2(0, 60), 0.0)
	SimTestUtil.place(m, 1, Vector2(100, 100), 0.0)
	return m


func _cmd(ability: String = "", throttle: float = 0.0, steer: float = 0.0, aim: Vector2 = Vector2.ZERO, fire: bool = false) -> TankCommand:
	var c := TankCommand.make(throttle, steer, aim, fire)
	c.ability = ability
	return c


func _step(m: Match, c: TankCommand = null) -> Array[SimEvent]:
	return m.step({0: c if c != null else _cmd()})


func _run(m: Match, ticks: int, c: TankCommand = null) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for i in ticks:
		out.append_array(_step(m, c))
	return out


func _deploy(m: Match) -> void:
	_step(m, _cmd("E"))
	_run(m, DEPLOY_TICKS - 1)
	assert_eq(Abilities.deploy_phase(m.state.tanks[0]), "deployed")


func test_the_brummbaer_carries_deploy_from_level_one() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	assert_eq(t.def.ability_e, "deploy")
	assert_eq(t.crew.level, 1)
	assert_eq(m.state.ability_rules.unlock_of("deploy", "E"), 1, "a per-ability unlock beats the slot's 3")
	assert_eq(m.state.ability_rules.unlock_of("sprint", "Q"), 1)
	assert_eq(Abilities.refusal(m.state, t, "E"), "", "usable at crew level 1, standing still")
	assert_false(t.def.gun.deployed)
	assert_true(t.def.gun.has_deployed)


func test_refused_while_moving_and_costs_nothing() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	t.speed = 3.0
	var ev := _step(m, _cmd("E"))
	var refused := SimTestUtil.of_type(ev, &"ability_refused")
	assert_eq(refused.size(), 1)
	assert_eq(refused[0].data["reason"], "moving")
	assert_eq(Abilities.deploy_phase(t), "")
	assert_eq(t.statuses.size(), 0)
	# turning counts as moving too (commanded turn above the stationary limit)
	var m2 := _m()
	var ev2 := _step(m2, _cmd("E", 0.0, 1.0))
	assert_eq(SimTestUtil.of_type(ev2, &"ability_refused")[0].data["reason"], "moving")


func test_phases_and_times() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	var ev := _step(m, _cmd("E"))
	assert_eq(SimTestUtil.of_type(ev, &"ability_used").size(), 1)
	assert_eq(SimTestUtil.of_type(ev, &"status_applied")[0].data["status"], "deploy")
	assert_eq(Abilities.deploy_phase(t), "deploying")
	assert_false(Abilities.is_deployed(t))
	_run(m, DEPLOY_TICKS - 2)   # E tick + 88 = 89 ticks in: still deploying
	assert_eq(Abilities.deploy_phase(t), "deploying", "89 ticks in")
	assert_almost_eq(Abilities.deploy_progress(m.state, t), 89.0 / 90.0, 0.02)
	var ev2 := _step(m)   # the 90th tick: deployed
	assert_eq(Abilities.deploy_phase(t), "deployed")
	var ph := SimTestUtil.of_type(ev2, &"status_phase")
	assert_eq(ph.size(), 1)
	assert_eq(ph[0].data["phase"], "deployed")
	assert_eq(Abilities.deploy_progress(m.state, t), 1.0)
	# a second E in the middle of deploying is refused `active`
	var m2 := _m()
	_step(m2, _cmd("E"))
	_run(m2, 10)
	assert_eq(SimTestUtil.of_type(_step(m2, _cmd("E")), &"ability_refused")[0].data["reason"], "active")


func test_the_deployed_def_is_used_only_while_deployed() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	var mobile_def := t.def
	_step(m, _cmd("E"))
	_run(m, DEPLOY_TICKS - 2)
	assert_same(t.def, mobile_def, "deploying uses the mobile def")
	_step(m)
	assert_true(t.def.gun.deployed, "deployed: the second def")
	assert_not_same(t.def, mobile_def)
	assert_same(m.defs[0], t.def)
	assert_eq(t.def.gun.max_range_m, 100.0)
	_step(m, _cmd("E"))   # packing starts: mobile gun again
	assert_eq(Abilities.deploy_phase(t), "packing")
	assert_false(t.def.gun.deployed, "packing uses the mobile def")
	assert_eq(t.def.gun.max_range_m, 40.0)


func test_no_driving_in_any_phase() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	var start := t.pos
	_step(m, _cmd("E"))
	_run(m, 20, _cmd("", 1.0))   # deploying, full throttle
	assert_eq(t.speed, 0.0)
	assert_eq(t.pos, start, "deploying: no driving")
	_run(m, DEPLOY_TICKS, _cmd("", 1.0))   # into deployed
	assert_true(Abilities.is_deployed(t))
	_run(m, 20, _cmd("", -1.0))
	assert_eq(t.speed, 0.0)
	assert_eq(t.pos, start, "deployed: no driving")
	_step(m, _cmd("E", 1.0))   # packing
	_run(m, 20, _cmd("", 1.0))
	assert_eq(Abilities.deploy_phase(t), "packing")
	assert_eq(t.pos, start, "packing: no driving")
	_run(m, PACK_TICKS, _cmd("", 1.0))   # packed up and still holding the throttle: it drives
	assert_eq(Abilities.deploy_phase(t), "")
	assert_gt(t.speed, 0.0, "mobile again")
	assert_ne(t.pos, start)


func test_the_hull_pivots_only_when_deployed() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	var h0 := t.heading
	_step(m, _cmd("E"))
	_run(m, 20, _cmd("", 0.0, 1.0))
	assert_eq(t.heading, h0, "deploying: no pivot")
	_run(m, DEPLOY_TICKS, _cmd("", 0.0, 1.0))
	assert_true(Abilities.is_deployed(t))
	var h1 := t.heading
	_step(m, _cmd("", 0.0, 1.0))
	var per_tick := absf(SimMath.angle_diff(h1, t.heading))
	var expected := t.def.turn_rad_s * 0.35 * m.rules.dt
	assert_almost_eq(per_tick, expected, 1e-6, "deployed: deployed_turn_mult 0.35 of the standing turn rate")
	assert_gt(per_tick, 0.0)
	_step(m, _cmd("E"))
	var h2 := t.heading
	_run(m, 20, _cmd("", 0.0, 1.0))
	assert_eq(t.heading, h2, "packing: no pivot")


func test_no_fire_while_deploying_or_packing_but_deployed_fires_its_gun() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	var mobile_reload := t.def.gun.reload_s   # live data on purpose: the gun's reload x the tank's share, whatever the numbers are
	var deployed_mult := float(_db.gun("stuh43_150")["deployed"]["reload_mult"])
	var aim := Vector2(0, 0)
	var shots := 0
	_step(m, _cmd("E", 0.0, 0.0, aim, true))
	for i in DEPLOY_TICKS - 2:
		shots += SimTestUtil.of_type(_step(m, _cmd("", 0.0, 0.0, aim, true)), &"shot_fired").size()
	assert_eq(shots, 0, "deploying: no fire")
	assert_eq(t.reload_left_s, 0.0, "(the gun was loaded the whole time)")
	var ev := _step(m, _cmd("", 0.0, 0.0, aim, true))   # the tick it becomes deployed: the gun fires from the next one
	assert_eq(SimTestUtil.of_type(ev, &"shot_fired").size(), 0)
	var fired := SimTestUtil.of_type(_step(m, _cmd("", 0.0, 0.0, aim, true)), &"shot_fired")
	assert_eq(fired.size(), 1, "deployed: it fires")
	var shell: ShellState = m.state.shells[0]
	assert_true(shell.gun.deployed, "the shell carries the deployed gun")
	assert_same(shell.gun, t.def.gun)
	assert_almost_eq(t.reload_left_s, mobile_reload * deployed_mult, 0.05, "the deployed reload is the block's multiple of the mobile one")
	# packing: loaded again, still no fire
	t.reload_left_s = 0.0
	_step(m, _cmd("E", 0.0, 0.0, aim, true))
	for i in PACK_TICKS - 2:
		shots += SimTestUtil.of_type(_step(m, _cmd("", 0.0, 0.0, aim, true)), &"shot_fired").size()
	assert_eq(shots, 0, "packing: no fire")
	_run(m, 3, _cmd("", 0.0, 0.0, aim, true))
	assert_eq(Abilities.deploy_phase(t), "")
	assert_gt(SimTestUtil.of_type(m.event_log, &"shot_fired").size(), 1, "packed up: the mobile gun fires again")


func test_e_packs_up_and_takes_the_pack_time() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	_deploy(m)
	assert_eq(Abilities.refusal(m.state, t, "E"), "", "E is allowed while deployed")
	var ev := _step(m, _cmd("E"))
	assert_eq(SimTestUtil.of_type(ev, &"status_phase")[0].data["phase"], "packing")
	assert_eq(Abilities.deploy_phase(t), "packing")
	_run(m, PACK_TICKS - 2)
	assert_eq(Abilities.deploy_phase(t), "packing", "59 ticks in")
	var ev2 := _step(m)
	assert_eq(Abilities.deploy_phase(t), "", "60 ticks: mobile")
	var ended := SimTestUtil.of_type(ev2, &"status_ended")
	assert_eq(ended.size(), 1)
	assert_eq(ended[0].data["reason"], "packed")
	assert_eq(t.statuses.size(), 0)
	assert_false(t.def.gun.deployed)
	# and it can deploy again right away
	assert_eq(Abilities.refusal(m.state, t, "E"), "")


func test_damage_does_not_break_it_but_death_ends_it() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	_deploy(m)
	# a hit (from the side) that does not kill
	var s1 := ShellState.make(1, t.pos + Vector2(-8, 0), 1.0, Vector2(1, 0), 100.0)
	s1.id = 90
	m.state.shells.append(s1)
	var ev := _run(m, 5)
	assert_gt(SimTestUtil.of_type(ev, &"shell_hit").size(), 0, "hit")
	assert_lt(t.hp, t.max_hp)
	assert_true(Abilities.is_deployed(t), "damage does not break the mode")
	# a killing hit
	t.hp = 1
	var s2 := ShellState.make(1, t.pos + Vector2(-8, 0), 1.0, Vector2(1, 0), 100.0)
	s2.id = 91
	m.state.shells.append(s2)
	var ev2 := _run(m, 5)
	assert_false(t.alive)
	var ended := SimTestUtil.of_type(ev2, &"status_ended")
	assert_eq(ended.size(), 1)
	assert_eq(ended[0].data["reason"], "death")
	assert_eq(t.statuses.size(), 0)
	assert_false(t.def.gun.deployed, "dead: the mobile def")


func test_a_respawned_tank_is_mobile() -> void:
	var m := EconomyTestUtil.new_match(_db, [[0, "brummbaer"], [1, "m4_75"]])
	var t := m.state.tanks[0]
	EconomyTestUtil.run(m, 5, {0: _cmd()})
	_step(m, _cmd("E"))
	EconomyTestUtil.run(m, DEPLOY_TICKS, {0: _cmd()})
	assert_true(Abilities.is_deployed(t))
	t.hp = 1
	var shell := ShellState.make(1, t.pos + Vector2(-8, 0), 1.0, Vector2(1, 0), 100.0)
	shell.id = 90
	m.state.shells.append(shell)
	EconomyTestUtil.run(m, 5, {0: _cmd()})
	assert_false(t.alive, "killed")
	var died_at := m.state.tick
	for i in 3000:
		if t.alive:
			break
		m.step({0: _cmd()})
	assert_true(t.alive, "respawned (tick %d, died by %d)" % [m.state.tick, died_at])
	assert_eq(Abilities.deploy_phase(t), "")
	assert_false(t.def.gun.deployed)
	assert_eq(t.def.gun.max_range_m, 40.0)


func test_a_reload_in_progress_carries_over_as_a_fraction() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	var r := t.def.gun.reload_s   # the mobile reload (live data on purpose: any number > 3 s)
	var k := float(_db.gun("stuh43_150")["deployed"]["reload_mult"])
	assert_gt(r, 3.5, "the case needs a reload longer than the 3 s of deploying")
	t.reload_left_s = r   # a fresh reload of the mobile gun
	_step(m, _cmd("E"))
	_run(m, DEPLOY_TICKS - 1)
	assert_true(Abilities.is_deployed(t))
	# 90 ticks (3 s) of counting down happened: (r - 3) / r of the reload is left, now of the deployed r x k
	assert_almost_eq(t.reload_left_s, (r - 3.0) / r * r * k, 0.01)
	# and back: the fraction of the deployed reload left becomes that of the mobile one
	t.reload_left_s = 0.5 * r * k
	_step(m, _cmd("E"))
	assert_almost_eq(t.reload_left_s, 0.5 * r, 0.05, "packing: half of the deployed reload = half of the mobile one")


func test_the_hq_refuses_a_tank_change_while_not_mobile() -> void:
	var m := EconomyTestUtil.new_match(_db, [[0, "brummbaer"], [1, "m4_75"]])
	var t := m.state.tanks[0]
	t.econ.gold = 5000
	_step(m, _cmd("E"))
	assert_eq(Abilities.deploy_phase(t), "deploying")
	var ev := EconomyTestUtil.step_cmd(m, 0, EconomyTestUtil.shop_cmd("buy_tank", "", "pz4g"))
	var refused := SimTestUtil.of_type(ev, &"shop_refused")
	assert_eq(refused.size(), 1)
	assert_eq(refused[0].data["reason"], "deployed", "deploying: refused")
	assert_eq(t.tank_id, "brummbaer")
	EconomyTestUtil.run(m, DEPLOY_TICKS, {0: _cmd()})
	assert_true(Abilities.is_deployed(t))
	for action: Array in [["buy_tank", "", "pz4g"], ["switch_tank", "", "pz4g"], ["equip_gun", "", "stuh43_150"],
			["equip_config", "", "howitzer_150"], ["buy_upgrade", "gun", "stuh43_150"], ["buy_upgrade", "configuration", "howitzer_150"]]:
		var ev2 := EconomyTestUtil.step_cmd(m, 0, EconomyTestUtil.shop_cmd(action[0], action[1], action[2]))
		var r2 := SimTestUtil.of_type(ev2, &"shop_refused")
		assert_eq(r2.size(), 1, str(action))
		assert_eq(r2[0].data["reason"], "deployed", str(action))
	assert_eq(t.tank_id, "brummbaer")
	assert_true(Abilities.is_deployed(t))
	# a kit action is not a tank / gun change: not refused for being deployed
	var ev3 := EconomyTestUtil.step_cmd(m, 0, EconomyTestUtil.shop_cmd("equip_kit", "", "pz4_schuerzen"))
	for e in SimTestUtil.of_type(ev3, &"shop_refused"):
		assert_ne(e.data["reason"], "deployed")
	# packed up: the same request is judged by the shop (it buys it: gold 5000)
	_step(m, _cmd("E"))
	EconomyTestUtil.run(m, PACK_TICKS, {0: _cmd()})
	assert_eq(Abilities.deploy_phase(t), "")
	var ev4 := EconomyTestUtil.step_cmd(m, 0, EconomyTestUtil.shop_cmd("buy_tank", "", "pz4g"))
	for e in SimTestUtil.of_type(ev4, &"shop_refused"):
		assert_ne(e.data["reason"], "deployed", "mobile again: not refused as deployed")
	assert_eq(Abilities.shop_refusal(t, "buy_tank"), "")


func test_away_from_the_hq_the_shop_says_out_of_range_before_deployed() -> void:
	var m := EconomyTestUtil.new_match(_db, [[0, "brummbaer"], [1, "m4_75"]])
	var t := m.state.tanks[0]
	t.econ.gold = 5000
	_step(m, _cmd("E"))
	EconomyTestUtil.run(m, DEPLOY_TICKS, {0: _cmd()})
	assert_true(Abilities.is_deployed(t))
	SimTestUtil.place(m, 0, Vector2.ZERO, 0.0)   # the middle of the map, far from the HQ
	assert_gt(Shop.hq_distance(m.state, t), m.state.economy.shop_radius_m, "out of the shop's reach")
	var ev := EconomyTestUtil.step_cmd(m, 0, EconomyTestUtil.shop_cmd("buy_tank", "", "pz4g"))
	var refused := SimTestUtil.of_type(ev, &"shop_refused")
	assert_eq(refused.size(), 1)
	assert_eq(refused[0].data["reason"], "out_of_range", "the shop's own range check comes first")
	assert_true(Abilities.is_deployed(t))


func test_a_kit_change_keeps_the_deployed_def() -> void:
	var m := EconomyTestUtil.new_match(_db, [[0, "brummbaer"], [1, "m4_75"]])
	var t := m.state.tanks[0]
	t.econ.gold = 5000
	_step(m, _cmd("E"))
	EconomyTestUtil.run(m, DEPLOY_TICKS, {0: _cmd()})
	assert_true(Abilities.is_deployed(t))
	EconomyTestUtil.step_cmd(m, 0, EconomyTestUtil.shop_cmd("buy_upgrade", "kit", "pz4_schuerzen"))
	if t.def.loadout["kit"] == "pz4_schuerzen":
		assert_true(t.def.gun.deployed, "a kit swap recomposes the deployed def, not the mobile one")


func test_a_deployed_tank_can_be_pushed() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	_deploy(m)
	t.pos += Vector2(1, 0)   # a collision moves it like any standing tank; the mode stays
	_run(m, 5)
	assert_true(Abilities.is_deployed(t))


func test_a_match_where_nobody_deploys_keeps_its_hash_inputs() -> void:
	# a shell fired by a mobile gun hashes as before: carrying `gun` does not change it (only a deployed gun adds to the hash)
	var m := _m()
	var a := ShellState.make(0, Vector2(1, 2), 1.0, Vector2(0, -1), 80.0, 3.0, 20.0)
	var b := ShellState.make(0, Vector2(1, 2), 1.0, Vector2(0, -1), 80.0, 3.0, 20.0)
	b.gun = m.state.tanks[0].def.gun
	var ca := HashCtx.new()
	var cb := HashCtx.new()
	a.hash_into(ca)
	b.hash_into(cb)
	assert_eq(ca.digest(), cb.digest(), "a mobile gun on the shell changes no hash")
	var c := ShellState.make(0, Vector2(1, 2), 1.0, Vector2(0, -1), 80.0, 3.0, 20.0)
	c.gun = GunDef.from_dict_deployed("stuh43_150", _db.gun("stuh43_150"), m.rules)
	var cc := HashCtx.new()
	c.hash_into(cc)
	assert_ne(ca.digest(), cc.digest(), "a deployed shell is hashed")
	# and no deploy status = the state hash does not depend on the mode being there
	var m1 := _m(3)
	var m2 := _m(3)
	_run(m1, 40)
	_run(m2, 40)
	assert_eq(m1.state_hash(), m2.state_hash())
	_deploy(m2)
	_run(m1, DEPLOY_TICKS)
	assert_ne(m1.state_hash(), m2.state_hash(), "a deployed tank hashes differently")


func test_deploy_is_deterministic() -> void:
	var hashes: Array[int] = []
	for i in 2:
		var m := _m(7)
		_step(m, _cmd("E"))
		_run(m, DEPLOY_TICKS, _cmd("", 0.0, 1.0, Vector2(0, -30), true))
		_run(m, 120, _cmd("", 0.0, 0.0, Vector2(0, -30), true))
		hashes.append(m.state_hash())
	assert_eq(hashes[0], hashes[1])

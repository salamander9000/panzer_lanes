extends GutTest
## Artillery mode, reveal (design/specs/artillery.md "Reveal", ADR 0051 / ADR 0016 amendment; sim/world/vision.gd `is_revealed`, `reveal_shooter`,
## TankState.revealed_until_tick): each **deployed** shot shows the shooter to every enemy for `reveal_s` (5 s = 150 ticks), whatever the range, line
## of sight, smoke or Ambush; `Vision` is the one place that says so (so the bots, the minimap and the world view follow); the state is hashed only while
## set; death clears it. Real data: Brummbär (deployed: reveal 5 s) vs an m4_75 on `duel_arena` (houses of 6 m).

const REVEAL_TICKS := 150

var _db: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.load_db()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


## Tank 0 (Brummbär) at [param shooter], tank 1 (m4_75) at [param enemy]; tank 0 deployed when [param deploy].
func _m(shooter: Vector2, enemy: Vector2, deploy: bool = true, seed: int = 1) -> Match:
	var setup := MatchSetup.new()
	setup.map_id = "duel_arena"
	setup.start = "headon"
	setup.add_seat(0, "brummbaer")
	setup.add_seat(1, "m4_75")
	var m := Match.new(_db, setup, seed)
	assert_eq(m.errors, PackedStringArray(), "setup")
	SimTestUtil.place(m, 0, shooter, 0.0)
	SimTestUtil.place(m, 1, enemy, 0.0)
	if deploy:
		var c := TankCommand.make()
		c.ability = "E"
		m.step({0: c})
		for i in 89:
			m.step({0: TankCommand.make()})
		assert_true(Abilities.is_deployed(m.state.tanks[0]), "deployed")
	return m


func _fire(m: Match, aim: Vector2) -> Array[SimEvent]:
	return m.step({0: TankCommand.make(0.0, 0.0, aim, true)})


func _idle(m: Match, ticks: int = 1) -> void:
	for i in ticks:
		m.step({0: TankCommand.make()})


# --- set by a deployed shot only ---------------------------------------------------------------------------------------------

func test_a_deployed_shot_reveals_the_shooter_for_reveal_s() -> void:
	var m := _m(Vector2(0, 60), Vector2(100, 100))
	var t := m.state.tanks[0]
	assert_eq(t.revealed_until_tick, 0)
	assert_false(Vision.is_revealed(m.state, t))
	var fired_at := m.state.tick
	var ev := _fire(m, Vector2(0, 0))
	assert_eq(SimTestUtil.of_type(ev, &"shot_fired").size(), 1)
	assert_eq(t.revealed_until_tick, fired_at + 1 + REVEAL_TICKS)
	var re := SimTestUtil.of_type(ev, &"revealed")
	assert_eq(re.size(), 1)
	assert_eq(int(re[0].data["tank"]), 0)
	assert_eq(int(re[0].data["until_tick"]), t.revealed_until_tick)
	assert_eq(float(re[0].data["reveal_s"]), 5.0)
	# revealed for exactly 150 states after the shot, then not
	var revealed_states := 0
	for i in 300:
		if Vision.is_revealed(m.state, t):
			revealed_states += 1
		_idle(m)
	assert_eq(revealed_states, REVEAL_TICKS, "5 s at 30 Hz")


func test_a_mobile_shot_does_not_reveal() -> void:
	var m := _m(Vector2(0, 60), Vector2(100, 100), false)
	var ev := _fire(m, Vector2(0, 30))
	assert_eq(SimTestUtil.of_type(ev, &"shot_fired").size(), 1)
	assert_eq(m.state.tanks[0].revealed_until_tick, 0)
	assert_true(SimTestUtil.of_type(ev, &"revealed").is_empty())
	assert_false(Vision.is_revealed(m.state, m.state.tanks[0]))
	# and the other tank's mobile shot neither
	var c := TankCommand.make(0.0, 0.0, Vector2(0, 30), true)
	var ev2 := m.step({1: c})
	assert_eq(m.state.tanks[1].revealed_until_tick, 0)
	assert_true(SimTestUtil.of_type(ev2, &"revealed").is_empty())


func test_a_second_shot_renews_the_reveal() -> void:
	var m := _m(Vector2(0, 60), Vector2(100, 100))
	var t := m.state.tanks[0]
	_fire(m, Vector2(0, 0))
	var first := t.revealed_until_tick
	_idle(m, int(ceil(t.reload_left_s * 30.0)) + 1)   # the deployed reload (the data's numbers, whatever they are)
	assert_false(Vision.is_revealed(m.state, t))
	_fire(m, Vector2(0, 0))
	assert_gt(t.revealed_until_tick, first)
	assert_true(Vision.is_revealed(m.state, t))


# --- what the enemy sees -----------------------------------------------------------------------------------------------------------

func test_enemies_see_a_revealed_gun_through_a_house_for_reveal_s_then_not() -> void:
	# house_w (6 m high, 10 x 9 m at (-13, 5)) stands between the gun at (-13, 22) and the tank at (-13, -12): 34 m apart, inside sight
	var m := _m(Vector2(-13, 22), Vector2(-13, -12))
	assert_lt(m.state.tanks[0].pos.distance_to(m.state.tanks[1].pos), Vision.own_range(m.state, m.state.tanks[1]), "inside sight range")
	assert_false(Vision.can_see(m.state, 1, 0), "the house hides it")
	assert_false(Vision.can_see(m.state, 0, 1))
	_fire(m, Vector2(-13, 0))
	assert_true(Vision.can_see(m.state, 1, 0), "revealed: seen through the house")
	assert_true(Vision.visible_enemies(m.state, 1).has(0))
	assert_true(Vision.team_visible_enemies(m.state, 1).has(0))
	assert_true(Vision.visible_enemies_for(m.state, 1).has(0))
	assert_false(Vision.can_see(m.state, 0, 1), "the gun does not see more: the reveal is one way")
	assert_false(Vision.team_visible_enemies(m.state, 0).has(1))
	var seen_for := 0
	for i in 300:
		if Vision.can_see(m.state, 1, 0):
			seen_for += 1
		_idle(m)
	assert_eq(seen_for, REVEAL_TICKS)
	assert_false(Vision.can_see(m.state, 1, 0), "hidden again")
	assert_false(Vision.team_visible_enemies(m.state, 1).has(0))


func test_enemies_see_a_revealed_gun_past_their_sight_range() -> void:
	var m := _m(Vector2(0, 60), Vector2(0, -60))   # 120 m apart
	var range_m := Vision.own_range(m.state, m.state.tanks[1])
	assert_gt(120.0, range_m)
	assert_false(Vision.can_see(m.state, 1, 0))
	_fire(m, Vector2(0, 0))
	assert_true(Vision.can_see(m.state, 1, 0), "seen at 120 m, past the sight range %s" % range_m)
	assert_true(Vision.visible_enemies_for(m.state, 1).has(0))
	_idle(m, REVEAL_TICKS + 2)
	assert_false(Vision.can_see(m.state, 1, 0))


func test_the_reveal_pierces_smoke() -> void:
	var m := _m(Vector2(0, 60), Vector2(0, 30))
	m.state.smokes.append(SmokeArea.make(1, 1, 1, Vector2(0, 45), 8.0, 0, 100000))
	assert_false(Vision.can_see(m.state, 1, 0), "smoke between them")
	_fire(m, Vector2(0, 20))
	assert_true(Vision.can_see(m.state, 1, 0))


func test_ambush_does_not_hide_a_revealed_tank() -> void:
	var m := _m(Vector2(0, 60), Vector2(0, 20), false)   # 40 m: inside the sight range, outside the ambush cap (30 m)
	var t := m.state.tanks[0]
	assert_gt(Vision.own_range(m.state, m.state.tanks[1]), 40.0)
	assert_true(Vision.can_see(m.state, 1, 0), "seen without ambush")
	t.statuses.append(StatusState.make(Abilities.STATUS_AMBUSH, m.state.tick, m.state.tick + 1000, 0, "ambush", 0, "active"))
	assert_true(Abilities.is_ambushed(t))
	assert_false(Vision.can_see(m.state, 1, 0), "ambushed: only within the cap")
	assert_false(Vision.team_visible_enemies(m.state, 1).has(0))
	t.revealed_until_tick = m.state.tick + 10
	assert_true(Vision.can_see(m.state, 1, 0), "ambushed and revealed: seen")
	assert_true(Vision.team_visible_enemies(m.state, 1).has(0))
	assert_true(Vision.visible_enemies_for(m.state, 1).has(0))


func test_a_wave_unit_sees_a_revealed_tank_too() -> void:
	var m := EconomyTestUtil.new_match(_db, [[0, "brummbaer"], [1, "m4_75"]])
	SimTestUtil.place(m, 0, Vector2(0, -140), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, 140), 0.0)
	var u := EconomyTestUtil.add_unit(m, "m3_halftrack", 1, Vector2(0, 100))
	u.reload_left_s = 1.0e9
	u.def.speed_mps = 0.0
	var t := m.state.tanks[0]
	assert_false(Vision.unit_sees_tank(m.state, u, t), "240 m away")
	t.revealed_until_tick = m.state.tick + 10
	assert_true(Vision.unit_sees_tank(m.state, u, t))
	assert_true(Vision.team_visible_enemies(m.state, 1).has(0))
	m.state.tick += 10
	assert_false(Vision.unit_sees_tank(m.state, u, t), "and not once it ran out")


# --- the bots' view -------------------------------------------------------------------------------------------------------------------

func test_the_bot_view_cache_follows_a_reveal_within_its_refresh_and_drops_it_after() -> void:
	var m := _m(Vector2(0, 60), Vector2(0, -60))
	var cache := BotViewCache.of(m.state)
	cache.configure(2, 6, 4.0)   # data/ai/match.json brain.view_*
	cache.sync(m.state)
	assert_false(cache.enemies_for(m.state, 1).has(0))
	_fire(m, Vector2(0, 0))
	var until := m.state.tanks[0].revealed_until_tick   # (cleared when it runs out)
	var shown := -1
	for i in 6:
		cache.sync(m.state)   # a bot does this once a tick
		if cache.enemies_for(m.state, 1).has(0):
			shown = i
			break
		_idle(m)
	assert_between(shown, 0, 2, "the picture is made again within enemy_ticks (2) of the shot")
	# runs on to the end of the reveal
	var gone := -1
	for i in 400:
		_idle(m)
		cache.sync(m.state)
		if not cache.enemies_for(m.state, 1).has(0):
			gone = i
			break
	assert_gt(gone, 100, "kept for the reveal")
	assert_true(m.state.tick - until <= 2, "and dropped within enemy_ticks of its end: tick %d, until %d" % [m.state.tick, until])


func test_a_duel_bot_sees_the_revealed_gun_it_could_not_see() -> void:
	var m := _m(Vector2(0, 60), Vector2(0, -60))   # bot = tank 1 (the m4_75), the gun is 120 m away
	var bot := DuelBot.new(_db, m, 1, "normal")
	for i in 3:
		bot.command_for_tick(m)
		_idle(m)
	assert_false(bot._visible.has(0), "unseen before the shot")
	_fire(m, Vector2(0, 0))
	bot.command_for_tick(m)
	assert_true(bot._visible.has(0), "the bot's picture has the revealed gun")


# --- death and hash ------------------------------------------------------------------------------------------------------------------------

func test_the_reveal_ends_with_the_tank() -> void:
	var m := _m(Vector2(0, 60), Vector2(0, 30))
	var t := m.state.tanks[0]
	_fire(m, Vector2(0, 20))
	assert_true(Vision.is_revealed(m.state, t))
	t.hp = 1
	# tank 1's shell comes down on tank 0's roof
	var s := ShellState.make(1, t.pos, 6.0, Vector2(0, -1), 0.001, -30.0, 20.0)
	s.gun = m.state.tanks[1].def.gun
	s.ammo = s.gun.default_ammo
	s.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	m.state.shells.append(s)
	for i in 20:
		m.step({})
	assert_false(t.alive, "destroyed")
	assert_eq(t.revealed_until_tick, 0, "cleared on death")
	assert_false(Vision.is_revealed(m.state, t))
	t.alive = true   # (what a respawn does to it)
	assert_false(Vision.is_revealed(m.state, t), "a respawned tank is not revealed")


func test_a_dead_tank_is_never_revealed() -> void:
	var m := _m(Vector2(0, 60), Vector2(100, 100), false)
	var t := m.state.tanks[0]
	t.revealed_until_tick = m.state.tick + 100
	assert_true(Vision.is_revealed(m.state, t))
	t.alive = false
	assert_false(Vision.is_revealed(m.state, t))


func test_the_reveal_is_hashed_only_while_set() -> void:
	var m := _m(Vector2(0, 60), Vector2(100, 100), false)
	var h0 := m.state_hash()
	m.state.tanks[0].revealed_until_tick = 500
	assert_ne(m.state_hash(), h0, "a set reveal changes the hash")
	m.state.tanks[0].revealed_until_tick = 0
	assert_eq(m.state_hash(), h0, "unset: the hash of a match where nobody deployed")


func test_the_reveal_is_cleared_when_it_runs_out_and_the_hash_goes_back() -> void:
	var m := _m(Vector2(0, 60), Vector2(100, 100), false)
	var t := m.state.tanks[0]
	t.revealed_until_tick = m.state.tick + 5
	var until := t.revealed_until_tick
	while m.state.tick < until - 1:
		m.step({})
	assert_eq(t.revealed_until_tick, until, "still set the tick before it runs out")
	m.step({})   # the tick it reads as not revealed (state.tick == until in this step)
	m.step({})
	assert_false(Vision.is_revealed(m.state, t))
	assert_eq(t.revealed_until_tick, 0, "cleared once past its end")
	var twin := _m(Vector2(0, 60), Vector2(100, 100), false)
	while twin.state.tick < m.state.tick:
		twin.step({})
	assert_eq(m.state_hash(), twin.state_hash(), "same as a match where nobody was ever revealed")

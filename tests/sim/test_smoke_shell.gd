extends GutTest
## Smoke Shell (E ability `smoke_shell`; sim/abilities/abilities.gd `_launch_smoke_shell`, sim/combat/shells.gd): a smoke round leaves the
## muzzle along the turret and comes down at the command's aim point (at most `range_m` away) on the gun's normal ballistic arc;
## where it lands (ground, obstacle, tank) the cloud forms; no damage, no rng draw, the gun's reload untouched, its own cooldown;
## and the bot rule (`screening`, BotAbilities.target_for).
## Fixture: `t_med` (E smoke_shell, crew level 3) at (0, 50) facing north (-z), `t_heavy` at (0, -50); gun 300 m/s, gravity 20; the
## muzzle is 3.5 m ahead of the hull centre, so (0, 46.5). Ability numbers: the fixture copy of data/abilities.json (range 70, radius 10,
## form 0.5 s = 15 ticks, duration 6 s = 180 ticks, cooldown 32 s = 960 ticks).

const MUZZLE := Vector2(0, 46.5)


func after_each() -> void:
	SimTestUtil.cleanup()


func _m(extra_map: Callable = Callable(), heavy_at: Vector2 = Vector2(0, -50), gun_mut: Callable = Callable()) -> Match:
	var db := SimTestUtil.new_db({
		"gun_mut": func(g: Dictionary) -> void:
			if gun_mut.is_valid():
				gun_mut.call(g),
		"abilities_mut": func(a: Dictionary) -> void:
			a["abilities"]["smoke_shell"]["implemented"] = true,
		"tank_mut": func(id: String, d: Dictionary) -> void:
			d["hp"] = 1000000
			if id == "t_med":
				d["abilities"] = {"E": "smoke_shell"},
		"map_mut": func(mp: Dictionary) -> void:
			if extra_map.is_valid():
				extra_map.call(mp),
	})
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.add_seat(0, "t_med")
	setup.add_seat(1, "t_heavy")
	var m := Match.new(db, setup, 1)
	assert_eq(m.errors.size(), 0, str(m.errors))
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(m, 1, heavy_at, 180.0)
	m.state.tanks[0].crew.level = 3
	return m


## The command that throws the smoke at [param at] (the aim point is the ability target as the game sends it).
func _throw(at: Vector2) -> TankCommand:
	var c := TankCommand.make(0.0, 0.0, at)
	c.ability = "E"
	c.ability_target = at
	return c


## Throws at [param at] and steps until the cloud exists (at most 60 ticks); returns its `smoke_spawned` event (null if none).
func _land(m: Match, at: Vector2) -> SimEvent:
	var out: SimEvent = null
	var first := true
	for i in 60:
		var evs := m.step({0: _throw(at)} if first else {0: TankCommand.make(0.0, 0.0, at)})
		first = false
		var sp := SimTestUtil.of_type(evs, &"smoke_spawned")
		if not sp.is_empty():
			out = sp[0]
			break
	return out


func _pos(e: SimEvent) -> Vector2:
	return Vector2(float(e.data["pos"][0]), float(e.data["pos"][1]))


func test_the_cloud_forms_at_the_aim_point() -> void:
	var m := _m()
	var landed := m.state.tick
	var e := _land(m, Vector2(0, 10))
	assert_not_null(e, "a cloud formed")
	assert_almost_eq(_pos(e).x, 0.0, 0.05)
	assert_almost_eq(_pos(e).y, 10.0, 0.3, "the shell comes down on the aim point")
	assert_eq(float(e.data["radius_m"]), 10.0)
	assert_eq(int(e.data["owner"]), 0)
	assert_eq(int(e.data["end_tick"]) - int(e.data["form_tick"]), 180, "duration 6 s")
	assert_eq(int(e.data["form_tick"]) - e.tick, 15, "forms 0.5 s after the landing")
	assert_gt(e.tick, landed, "after a flight (36 m at 300 m/s takes a few ticks)")
	assert_eq(m.state.smokes.size(), 1)
	assert_eq(m.state.smokes[0].team, 0)
	assert_true(m.state.shells.is_empty(), "the smoke shell is gone")


func test_the_cloud_blocks_sight_once_formed() -> void:
	var m := _m()
	var a := m.state.tanks[0]
	var b := m.state.tanks[1]
	assert_true(Vision.line_clear(m.state, a, b), "open ground first")
	var e := _land(m, Vector2(0, 10))
	assert_true(Vision.line_clear(m.state, a, b), "not before the cloud has formed")
	while m.state.tick < int(e.data["form_tick"]):
		m.step({})
	assert_false(Vision.line_clear(m.state, a, b), "a cloud between the tanks blocks the line")
	while m.state.tick < int(e.data["end_tick"]):
		m.step({})
	assert_true(Vision.line_clear(m.state, a, b), "and clears when it ends")


func test_the_aim_is_clamped_to_the_range() -> void:
	var m := _m()
	var e := _land(m, Vector2(0, -40))   # 86.5 m from the muzzle, range_m 70
	assert_not_null(e)
	assert_almost_eq(_pos(e).y, MUZZLE.y - 70.0, 0.5, "70 m from the muzzle, not at the aim point")
	var near := _m()
	var e2 := _land(near, Vector2(0, 46.5 - 70.0))   # exactly at the range
	assert_almost_eq(_pos(e2).y, MUZZLE.y - 70.0, 0.5, "the limit itself is allowed")


func test_the_range_is_also_limited_by_the_guns_own_range() -> void:
	var m := _m(Callable(), Vector2(0, -50), func(g: Dictionary) -> void: g["max_range_m"] = 40.0)   # shorter than range_m 70
	var e := _land(m, Vector2(0, -40))   # 86.5 m from the muzzle
	assert_not_null(e, "a short-range gun still forms its cloud")
	assert_almost_eq(_pos(e).y, MUZZLE.y - 40.0, 1.0, "40 m from the muzzle: the gun's range, not the ability's 70")


func test_a_shell_that_leaves_the_map_forms_no_cloud() -> void:
	var m := _m(Callable(), Vector2(0, 80))
	SimTestUtil.place(m, 0, Vector2(0, -85), 0.0)   # facing north, the map edge (z = -100) is 11.5 m past the muzzle
	var events: Array[SimEvent] = []
	events.append_array(m.step({0: _throw(Vector2(0, -150))}))   # clamped to 70 m: lands beyond the edge
	for i in 40:
		events.append_array(m.step({0: TankCommand.make(0.0, 0.0, Vector2(0, -150))}))
	assert_true(SimTestUtil.of_type(events, &"smoke_spawned").is_empty(), "nothing forms outside the map")
	var expired := SimTestUtil.of_type(events, &"shell_expired")
	assert_eq(expired.size(), 1)
	assert_eq(str(expired[0].data["reason"]), "bounds")
	assert_true(m.state.smokes.is_empty())


func test_it_does_no_damage_spends_no_reload_draws_no_rng_and_is_no_gun_shot() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	t.reload_left_s = 2.0
	var rng_before := m.state.rng.state
	var events: Array[SimEvent] = []
	events.append_array(m.step({0: _throw(Vector2(0, 10))}))
	for i in 70:
		events.append_array(m.step({0: TankCommand.make(0.0, 0.0, Vector2(0, 10))}))
	assert_eq(m.state.rng.state, rng_before, "no rng draw")
	assert_true(SimTestUtil.of_type(events, &"shot_fired").is_empty(), "not a gun shot (no recoil, no flash)")
	assert_true(SimTestUtil.of_type(events, &"shell_hit").is_empty())
	assert_eq(m.state.tanks[1].hp, 1000000, "no damage")
	assert_almost_eq(t.reload_left_s, 0.0, 1e-6, "the gun's reload ran down as usual (2 s = 60 ticks, not reset)")
	var expired := SimTestUtil.of_type(events, &"shell_expired")
	assert_eq(expired.size(), 1)
	assert_eq(str(expired[0].data["reason"]), "smoke")
	assert_eq(SimTestUtil.of_type(events, &"ability_used").size(), 1)


func test_it_can_be_fired_while_the_gun_reloads_and_the_gun_still_fires_after() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	m.step({0: TankCommand.make(0.0, 0.0, Vector2(0, -50), true)})   # a real shot: reload 3 s starts
	assert_gt(t.reload_left_s, 2.9)
	var evs := m.step({0: _throw(Vector2(0, 10))})
	assert_true(SimTestUtil.of_type(evs, &"ability_refused").is_empty(), "no refusal for a reloading gun")
	assert_eq(SimTestUtil.of_type(evs, &"ability_used").size(), 1)
	assert_gt(t.reload_left_s, 2.8, "the reload did not restart or stop")


func test_the_ability_has_its_own_cooldown() -> void:
	var m := _m()
	m.step({0: _throw(Vector2(0, 10))})
	var again := m.step({0: _throw(Vector2(0, 10))})
	var refused := SimTestUtil.of_type(again, &"ability_refused")
	assert_eq(str(refused[0].data["reason"]), "cooldown")
	for i in 958:
		m.step({})
	var ok := m.step({0: _throw(Vector2(0, 10))})   # 960 ticks after the first use
	assert_true(SimTestUtil.of_type(ok, &"ability_refused").is_empty(), "ready again after 32 s")
	assert_eq(m.state.shells.size(), 1, "a second shell is on its way")


func test_it_comes_down_on_a_tank_in_the_way_without_hurting_it() -> void:
	var m := _m(Callable(), Vector2(0, 20))
	var e := _land(m, Vector2(0, -40))   # clamped to 70 m (y = -23.5): the tank at y = 20 is in the path
	assert_not_null(e)
	assert_between(_pos(e).y, 17.0, 23.5, "the cloud forms at the tank it hit")
	assert_eq(m.state.tanks[1].hp, 1000000, "no damage")
	assert_true(m.state.tanks[1].alive)


func test_it_comes_down_on_an_obstacle() -> void:
	var m := _m(func(mp: Dictionary) -> void:
		(mp["obstacles"] as Array).append(SimTestUtil.box("wall", "high", Vector2(0, 30), 30.0, 2.0)))
	var e := _land(m, Vector2(0, 10))
	assert_not_null(e)
	assert_almost_eq(_pos(e).y, 31.0, 0.6, "the cloud forms on the near face of the wall (z 29..31)")


func test_a_run_is_deterministic() -> void:
	var hashes: Array[int] = []
	for run in 2:
		var m := _m()
		_land(m, Vector2(0, 10))
		for i in 100:
			m.step({})
		hashes.append(m.state_hash())
	assert_eq(hashes[0], hashes[1])


# --- bot rule ----------------------------------------------------------------------------------------------------

const RULE := {"smoke_shell": {"when": "screening", "hp_frac": 0.4, "recent_s": 2.0, "reload_min_s": 1.5, "place_frac": 0.5}}


func _ba(m: Match) -> BotAbilities:
	return BotAbilities.new(RULE)


func _upd(ba: BotAbilities, m: Match, behaviour: StringName = &"engage", see: bool = true) -> void:
	var visible: Array[int] = []
	if see:
		visible.append(1)
	ba.update(m.state, m.state.tanks[0], visible, behaviour, 150.0)


func test_the_bot_screens_when_losing_or_hit_and_reloading() -> void:
	var m := _m()
	var me := m.state.tanks[0]
	me.hp = me.max_hp
	var ba := _ba(m)
	_upd(ba, m)
	assert_false(ba.holds("smoke_shell"), "healthy, engaging, not hit")
	_upd(ba, m, &"retreat")
	assert_true(ba.holds("smoke_shell"), "retreating with an enemy in sight")
	_upd(ba, m, &"retreat", false)
	assert_false(ba.holds("smoke_shell"), "nobody in sight: nothing to screen from")
	me.hp = int(me.max_hp * 0.39)
	_upd(ba, m)
	assert_true(ba.holds("smoke_shell"), "hp below 0.4")
	me.hp = me.max_hp
	_upd(ba, m)
	me.hp -= 1000
	me.reload_left_s = 1.5
	_upd(ba, m)
	assert_false(ba.holds("smoke_shell"), "hit, but the gun is nearly loaded (reload left at the limit)")
	me.reload_left_s = 1.6
	assert_true(ba.holds("smoke_shell"), "hit and still reloading: it cannot answer")
	m.state.tick += m.state.ability_rules.ticks(2.0) + 1
	assert_false(ba.holds("smoke_shell"), "recent_s has passed")


func test_the_bot_aims_between_itself_and_the_enemy() -> void:
	var m := _m()
	var ba := _ba(m)
	_upd(ba, m)
	assert_eq(ba.target_for("smoke_shell"), Vector2(0, 0), "half way between (0, 50) and (0, -50)")
	_upd(ba, m, &"engage", false)
	assert_eq(ba.target_for("smoke_shell"), m.state.tanks[0].pos, "no enemy: its own position")
	assert_eq(ba.target_for("sprint"), m.state.tanks[0].pos, "an ability without a target")

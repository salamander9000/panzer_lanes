extends GutTest
## Magazine guns (ADR 0033; sim/tank/gun.gd, gun_def.gd, tank_state.gd): holding fire shoots a round every `interval_s`
## until the clip is empty, then the magazine reload `reload_s` refills it; a part-used clip is kept; the crew's
## `reload_mult` scales the magazine reload only; every round is a full shot (two rng draws, its own prepared-shot
## consumption); one-shot guns are unchanged; the state is deterministic.
## Fixture: `t_med` (team 0) vs `t_heavy` (team 1) on `m_test`, 100 m apart; gun `g_test` made a magazine gun of 4 rounds,
## 0.2 s (6 ticks) apart, magazine reload 3 s (90 ticks). Both tanks get a huge hp so nobody dies of the test shots.

const ROUNDS := 4
const INTERVAL_TICKS := 6
const RELOAD_TICKS := 90

var _db: DataDB


func after_each() -> void:
	SimTestUtil.cleanup()


func _opts(mag: bool = true, extra_gun: Callable = Callable(), e_ability: String = "") -> Dictionary:
	return {
		"gun_mut": func(g: Dictionary) -> void:
			if mag:
				g["magazine"] = {"rounds": ROUNDS, "interval_s": 0.2}
			if extra_gun.is_valid():
				extra_gun.call(g),
		"tank_mut": func(id: String, d: Dictionary) -> void:
			d["hp"] = 1000000
			if id == "t_med" and e_ability != "":
				d["abilities"] = {"E": e_ability},
	}


## Tank 0 at (0, 50), tank 1 at (0, -50), facing each other.
func _m(mag: bool = true, extra_gun: Callable = Callable(), e_ability: String = "") -> Match:
	_db = SimTestUtil.new_db(_opts(mag, extra_gun, e_ability))
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.add_seat(0, "t_med")
	setup.add_seat(1, "t_heavy")
	var m := Match.new(_db, setup, 1)
	assert_eq(m.errors.size(), 0, str(m.errors))
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -50), 180.0)
	return m


func _cmd(m: Match, fire: bool) -> TankCommand:
	return TankCommand.make(0.0, 0.0, m.state.tanks[1].pos, fire)


## Runs [param ticks] ticks with the trigger held per [param fire_at] (a Callable(tick index) -> bool); returns the ticks of
## tank 0's shots.
func _shots(m: Match, ticks: int, fire_at: Callable) -> Array[int]:
	var out: Array[int] = []
	for i in ticks:
		var t0 := m.state.tick
		for e in m.step({0: _cmd(m, bool(fire_at.call(i)))}):
			if e.type == &"shot_fired" and int(e.data["tank"]) == 0:
				out.append(t0)
	return out


func test_a_held_trigger_fires_the_clip_then_reloads_the_magazine() -> void:
	var m := _m()
	var shots := _shots(m, 220, func(_i: int) -> bool: return true)
	var expected: Array[int] = [0, 6, 12, 18, 108, 114, 120, 126, 216]
	assert_eq(shots, expected, "N rounds an interval apart, then the magazine reload, then the clip again")
	assert_eq(INTERVAL_TICKS * (ROUNDS - 1) + RELOAD_TICKS, 108)


func test_rounds_left_and_the_reload_state_follow_the_clip() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	assert_eq(t.mag_left, ROUNDS, "a full clip at spawn")
	assert_false(t.mag_reloading())
	m.step({0: _cmd(m, true)})
	assert_eq(t.mag_left, ROUNDS - 1)
	assert_almost_eq(t.reload_left_s, 0.2, 1e-6, "the pause to the next round")
	assert_false(t.mag_reloading(), "between rounds is not a reload")
	for i in INTERVAL_TICKS * (ROUNDS - 2):
		m.step({0: _cmd(m, true)})
	assert_eq(t.mag_left, 1, "one round left")
	for i in INTERVAL_TICKS:
		m.step({0: _cmd(m, true)})
	assert_eq(t.mag_left, 0, "the last round went")
	assert_true(t.mag_reloading())
	assert_almost_eq(t.reload_left_s, 3.0, 1e-6, "the magazine reload runs")
	for i in RELOAD_TICKS - 1:
		m.step({0: _cmd(m, false)})
	assert_true(t.mag_reloading(), "one tick short")
	m.step({0: _cmd(m, false)})
	assert_false(t.mag_reloading(), "the clip is full as soon as the reload ends, shot or not")
	assert_eq(t.mag_left, ROUNDS)
	assert_lte(t.reload_left_s, Gun.RELOAD_EPS)


func test_a_part_used_clip_is_kept() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	# the trigger is held for ticks 0..7 (rounds at 0 and 6), released for a long pause, held again from tick 200
	var shots := _shots(m, 300, func(i: int) -> bool: return i < 8 or (i >= 200 and i < 230))
	assert_eq(shots, [0, 6, 200, 206] as Array[int], "2 + 2 rounds: the clip was kept, not refilled and not reloaded in the pause")
	assert_eq(t.mag_left, ROUNDS, "the 4th round (tick 206) emptied the clip; the magazine reload ran out by tick 296")
	var m2 := _m()
	_shots(m2, 150, func(i: int) -> bool: return i < 8)
	assert_eq(m2.state.tanks[0].mag_left, ROUNDS - 2, "no manual reload: 2 rounds fired, 2 left a long time later")
	assert_lte(m2.state.tanks[0].reload_left_s, Gun.RELOAD_EPS)


func test_crew_reload_mult_scales_the_magazine_reload_not_the_interval() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	TankDef.apply_crew(t.def, _db, {"fast_loader": 3})   # fixture crew.json: reload x0.88 at rank 3
	assert_almost_eq(t.def.gun.reload_s, 3.0 * 0.88, 1e-9)
	assert_eq(t.def.gun.mag_interval_s, 0.2, "the interval is not scaled")
	var shots := _shots(m, 200, func(_i: int) -> bool: return true)
	assert_eq(shots.slice(0, 5), [0, 6, 12, 18, 18 + 80] as Array[int], "2.64 s = 80 ticks reload, 6 ticks between rounds")


func test_every_round_makes_exactly_two_rng_draws_and_the_run_is_deterministic() -> void:
	var spread := func(g: Dictionary) -> void: g["dispersion"]["base_deg"] = 1.0
	var a := _m(true, spread)
	var b := _m(true, spread)
	# the enemy is out of the way and nothing is aimed at: no hit, so only the shots draw from the rng
	for m: Match in [a, b]:
		SimTestUtil.place(m, 1, Vector2(80, 80), 0.0)
	var aim := Vector2(0, -60)
	var rounds := 0
	for i in 130:
		var ea := a.step({0: TankCommand.make(0.0, 0.0, aim, true)})
		b.step({0: TankCommand.make(0.0, 0.0, aim, true)})
		rounds += SimTestUtil.of_type(ea, &"shot_fired").size()
	assert_eq(rounds, 2 * ROUNDS, "two clips in 130 ticks (rounds at 0..18 and 108..126)")
	assert_eq(a.state_hash(), b.state_hash(), "same data, seed and commands: the same state")
	assert_eq(a.event_log.size(), b.event_log.size())
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	for i in rounds * 2:
		rng.randf_range(-1.0, 1.0)
	assert_eq(a.state.rng.state, rng.state, "exactly two draws per round, none for the pauses")
	var before := a.state_hash()
	a.state.tanks[0].mag_left -= 1
	assert_ne(a.state_hash(), before, "mag_left is part of the state hash of a magazine gun")


func test_a_one_shot_guns_hash_does_not_include_the_clip() -> void:
	var a := _m(false)
	var h := a.state_hash()
	a.state.tanks[0].mag_left = 3   # meaningless for a one-shot gun: not hashed
	assert_eq(a.state_hash(), h)


func test_a_prepared_shot_goes_with_the_next_round_only() -> void:
	var m := _m(true, Callable(), "precision_shot")
	m.state.tanks[0].crew.level = 3
	var cmd := _cmd(m, false)
	cmd.ability = "E"
	m.step({0: cmd})
	assert_true(Abilities.has_status(m.state.tanks[0], "precision_shot"), "the shot is prepared")
	var preps: Array[String] = []
	for i in 30:
		for e in m.step({0: _cmd(m, true)}):
			if e.type == &"shot_fired":
				preps.append(str(e.data["prep"]))
	assert_eq(preps, ["precision_shot", "", "", ""] as Array[String], "the first round of the burst only")
	assert_false(Abilities.has_status(m.state.tanks[0], "precision_shot"), "consumed by the first round")


func test_a_one_shot_gun_is_unchanged() -> void:
	var m := _m(false)
	var t := m.state.tanks[0]
	assert_false(t.def.gun.is_magazine())
	assert_eq(t.mag_left, 0)
	assert_false(t.mag_reloading())
	var shots := _shots(m, 200, func(_i: int) -> bool: return true)
	assert_eq(shots, [0, 90, 180] as Array[int], "one round per reload")
	assert_eq(t.mag_left, 0, "never touched")


func test_no_fire_holds_the_trigger_without_spending_a_round() -> void:
	var m := _m()
	var t := m.state.tanks[0]
	t.mods.no_fire = true   # what Sprint does
	var s := Gun.update(t, true, 0.0, m.rules, m.state.rng, m.state)
	assert_null(s, "no_fire stops the round")
	assert_eq(t.mag_left, ROUNDS, "and does not spend one")

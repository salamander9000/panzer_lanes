extends GutTest
## The duel bot (sim/ai): determinism, perception (line of sight, reaction delay), firing rules, retreat, angling, steering
## helpers. Fixture tanks `t_med` / map `m_test` come from SimTestUtil (with the shipped ai/difficulty.json); the
## determinism test runs the real pz4h vs m4_75 on duel_arena.

var _real: DataDB


func before_all() -> void:
	_real = DataDB.new()
	var errors := _real.load_dir("res://data")
	assert_eq(errors, PackedStringArray(), "res://data must validate")


func after_each() -> void:
	SimTestUtil.cleanup()


## `[db, match]` on `m_test` start `a` (t_med vs t_med by default): tank 0 at (0, 50) north-facing, tank 1 at (0, -50).
func _duel(opts: Dictionary = {}, seats: Array = [[0, "t_med"], [1, "t_med"]], seed: int = 1) -> Array:
	var db := SimTestUtil.new_db(opts)
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	for s: Array in seats:
		setup.add_seat(s[0], s[1])
	return [db, Match.new(db, setup, seed)]


## Map mutation: a high wall (`w` wide, 2 deep) across the middle.
func _wall_opts(w: float) -> Dictionary:
	return {"map_mut": func(m: Dictionary) -> void:
		(m["obstacles"] as Array).append(SimTestUtil.box("wall", "high", Vector2(0, 0), w, 2.0))}


func _real_match(seed: int, a: String = "pz4h", b: String = "m4_75", start: String = "headon") -> Match:
	var s := MatchSetup.new()
	s.map_id = "duel_arena"
	s.start = start
	s.add_seat(0, a)
	s.add_seat(1, b)
	return Match.new(_real, s, seed)


## Runs a real duel with two bots; returns `[state hash, command digest, event count]`.
func _run_real(seed: int, ticks: int, la: String = "normal", lb: String = "normal") -> Array:
	var m := _real_match(seed)
	var b0 := DuelBot.new(_real, m, 0, la)
	var b1 := DuelBot.new(_real, m, 1, lb)
	var digest := HashCtx.new()
	for i in ticks:
		var c0 := b0.command_for_tick(m)
		var c1 := b1.command_for_tick(m)
		for c in [c0, c1]:
			digest.put_float(c.throttle)
			digest.put_float(c.steer)
			digest.put_vec2(c.aim_point)
			digest.put_bool(c.fire)
		m.step({0: c0, 1: c1})
	return [m.state_hash(), digest.digest(), m.event_log.size()]


# --- data ------------------------------------------------------------------------------------------------------

func test_levels_load_and_get_better() -> void:
	var tick_hz := 30
	var easy := BotProfile.from_dict(_real.ai("difficulty"), "easy", tick_hz)
	var normal := BotProfile.from_dict(_real.ai("difficulty"), "normal", tick_hz)
	var hard := BotProfile.from_dict(_real.ai("difficulty"), "hard", tick_hz)
	for p in [easy, normal, hard]:
		assert_true(p.valid, "profile %s valid: %s" % [p.level, p.errors])
	assert_true(hard.reaction_ticks < normal.reaction_ticks and normal.reaction_ticks < easy.reaction_ticks)
	assert_true(hard.think_interval_ticks < normal.think_interval_ticks)
	assert_true(hard.aim_error_rad < normal.aim_error_rad and normal.aim_error_rad < easy.aim_error_rad)
	assert_true(hard.lead_accuracy > normal.lead_accuracy and normal.lead_accuracy > easy.lead_accuracy)
	assert_eq(easy.angling_skill, 0.0, "easy does not angle")


func test_partial_difficulty_data_gives_an_invalid_profile_not_a_crash() -> void:
	var partial := {"levels": {"normal": {"think_interval_ticks": 3}}, "brain": {"steer_gain": 2.5}}
	var p := BotProfile.from_dict(partial, "normal", 30)
	assert_false(p.valid, "missing keys leave the profile invalid")
	assert_false(p.errors.is_empty())
	assert_true("\n".join(p.errors).contains("levels.normal.reaction_ticks"), str(p.errors))
	assert_true("\n".join(p.errors).contains("brain.velocity_ema"), str(p.errors))
	assert_false(BotProfile.from_dict({"levels": {"normal": 5}, "brain": {}}, "normal", 30).valid, "level is not a dictionary")
	assert_true(BotProfile.from_dict(_real.ai("difficulty"), "normal", 30).valid)


func test_unknown_level_or_bad_seat_gives_an_inert_bot() -> void:
	var d := _duel()
	var bot := DuelBot.new(d[0], d[1], 0, "godlike")
	assert_false(bot.errors.is_empty())
	var cmd := bot.command_for_tick(d[1])
	assert_false(cmd.fire)
	assert_eq(cmd.throttle, 0.0)
	var bad := DuelBot.new(d[0], d[1], 5, "normal")
	assert_false(bad.errors.is_empty(), "no such seat")


# --- determinism -----------------------------------------------------------------------------------------------

func test_same_seed_same_commands_and_state() -> void:
	var a := _run_real(77, 1800)
	var b := _run_real(77, 1800)
	assert_eq(a[0], b[0], "state hash after 60 s")
	assert_eq(a[1], b[1], "command stream digest")
	assert_eq(a[2], b[2], "event count")
	assert_gt(int(a[2]), 0, "the bots shot at each other")


func test_other_seed_gives_another_fight() -> void:
	var a := _run_real(77, 1200)
	var b := _run_real(78, 1200)
	assert_ne(a[0], b[0], "different seed, different state")


func test_bots_fight_and_someone_dies() -> void:
	var m := _real_match(5)
	var b0 := DuelBot.new(_real, m, 0, "normal")
	var b1 := DuelBot.new(_real, m, 1, "normal")
	for i in 5400:
		m.step({0: b0.command_for_tick(m), 1: b1.command_for_tick(m)})
		if not m.state.tanks[0].alive or not m.state.tanks[1].alive:
			break
	assert_true(not m.state.tanks[0].alive or not m.state.tanks[1].alive, "a tank was destroyed within 180 s")
	assert_gt(b0.shots_commanded, 0)
	assert_gt(b1.shots_commanded, 0)


# --- perception ------------------------------------------------------------------------------------------------

func test_hidden_enemy_is_not_fired_at_and_its_movement_is_not_read() -> void:
	# the enemy is seen from (50, -20) (clear of the 60 m wall, within 100 m), then teleported behind the wall; two identical worlds
	# differ only in where the hidden enemy is, so the bot's commands must be identical
	var cmds: Array = []
	for hidden_at in [Vector2(0, -50), Vector2(-20, -50)]:
		var d := _duel(_wall_opts(60.0))
		var m: Match = d[1]
		SimTestUtil.place(m, 1, Vector2(50, -20), 180.0)
		var bot := DuelBot.new(d[0], m, 0, "hard")
		for i in 40:
			m.step({0: bot.command_for_tick(m)})
		assert_eq(bot.target_id, 1, "it has seen the enemy")
		SimTestUtil.place(m, 1, hidden_at, 180.0)
		var seen: Array[TankCommand] = []
		for i in 90:
			var c := bot.command_for_tick(m)
			assert_false(c.fire, "no fire at an enemy behind a wall (tick %d)" % i)
			seen.append(c)
			m.step({0: c})
		cmds.append(seen)
	for i in 90:
		var c0: TankCommand = cmds[0][i]
		var c1: TankCommand = cmds[1][i]
		assert_eq([c0.throttle, c0.steer, c0.aim_point], [c1.throttle, c1.steer, c1.aim_point],
			"the hidden enemy's position changed nothing (tick %d)" % i)


## Holds a tank on its spot (the bot would drive off), keeping its heading and turret.
func _pin(m: Match, id: int, pos: Vector2) -> void:
	var t := m.state.tanks[id]
	t.pos = pos
	t.prev_pos = pos
	t.speed = 0.0


## Runs the bot for [param ticks] with both tanks pinned; returns `[fired, targeted, blocks]` (shots asked for, ticks it had a
## target, the set of `fire_block` reasons seen).
func _watch(d: Array, bot_pos: Vector2, enemy_pos: Vector2, ticks: int) -> Array:
	var m: Match = d[1]
	var bot: DuelBot = d[2]
	var fired := 0
	var targeted := 0
	var blocks := {}
	for i in ticks:
		_pin(m, 0, bot_pos)
		_pin(m, 1, enemy_pos)
		var c := bot.command_for_tick(m)
		if c.fire:
			fired += 1
		if bot.target_id == 1:
			targeted += 1
		blocks[bot.fire_block] = true
		m.step({0: c})
	return [fired, targeted, blocks]


func _sight_duel(opts: Dictionary = {}) -> Array:
	var d := _duel(opts)
	var m: Match = d[1]
	SimTestUtil.place(m, 0, Vector2(0, 60), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -70), 180.0)
	return [d[0], m, DuelBot.new(d[0], m, 0, "hard")]


func test_enemy_beyond_vision_range_in_a_clear_line_is_never_fired_at() -> void:
	var d := _sight_duel()
	var r := _watch(d, Vector2(0, 60), Vector2(0, -70), 120)   # 130 m apart, vision_m 100, nothing in between
	assert_eq(r[0], 0, "no shot at an enemy 130 m away")
	assert_eq(r[1], 0, "it never saw it")
	assert_false((r[2] as Dictionary).has(&"ok"), "fire_block never ok: %s" % str(r[2].keys()))
	assert_true((r[2] as Dictionary).has(&"no_target"), "nothing to shoot at")
	# in range (95 m): it engages
	var r2 := _watch(d, Vector2(0, 60), Vector2(0, -35), 200)
	assert_gt(r2[1], 0, "now it sees the enemy")
	assert_gt(r2[0], 0, "and fires")


func test_enemy_in_range_behind_a_house_is_never_fired_at() -> void:
	var d := _sight_duel(_wall_opts(30.0))   # house across the middle (z = 0)
	var r := _watch(d, Vector2(0, 60), Vector2(0, -30), 150)   # 90 m apart, in range but behind the house
	assert_eq(r[0], 0, "no shot at an enemy behind a house")
	assert_eq(r[1], 0, "not seen")
	for reason: StringName in (r[2] as Dictionary):
		assert_true(reason in [&"no_target", &"hidden"], "fire_block %s while it cannot see" % reason)
	# it steps out from behind the house (still within 100 m): now it is seen and engaged
	var r2 := _watch(d, Vector2(0, 60), Vector2(40, -30), 200)
	assert_gt(r2[1], 0, "seen past the house's edge")
	assert_gt(r2[0], 0, "and engaged")


func test_a_kill_out_of_sight_is_not_known_until_the_wreck_is_seen() -> void:
	var d := _duel(_wall_opts(60.0))
	var m: Match = d[1]
	SimTestUtil.place(m, 1, Vector2(50, -20), 180.0)
	var bot := DuelBot.new(d[0], m, 0, "hard")
	for i in 40:
		m.step({0: bot.command_for_tick(m)})
	assert_eq(bot.target_id, 1, "it has seen the enemy")
	# the enemy dies behind the wall (no ally, no event: the bot cannot tell)
	SimTestUtil.place(m, 1, Vector2(-20, -50), 180.0)
	m.state.tanks[1].hp = 0
	m.state.tanks[1].alive = false
	for i in 60:
		m.step({0: bot.command_for_tick(m)})
	assert_eq(bot.target_id, 1, "still hunting an enemy it believes alive")
	# the dead tank comes into view: now it knows
	var me := m.state.tanks[0]
	SimTestUtil.place(m, 1, me.pos + Vector2(25, 0), 180.0)
	for i in 30:
		m.step({0: bot.command_for_tick(m)})
	assert_eq(bot.target_id, -1, "it sees the wreck and stops hunting")


func test_low_obstacles_do_not_block_sight() -> void:
	var d := _duel({"map_mut": func(m: Dictionary) -> void:
		(m["obstacles"] as Array).append(SimTestUtil.box("hedge", "low", Vector2(0, 0), 60.0, 2.0))})
	var m: Match = d[1]
	var bot := DuelBot.new(d[0], m, 0, "hard")
	for i in 30:
		m.step({0: bot.command_for_tick(m)})
	assert_eq(bot.target_id, 1, "seen over the hedge")


func test_reaction_delay_before_the_aim_follows_a_new_sighting() -> void:
	# easy: reaction 20 ticks. The enemy is hidden behind the wall, then steps out of cover at a known tick.
	var d := _duel(_wall_opts(60.0))
	var m: Match = d[1]
	SimTestUtil.place(m, 1, Vector2(0, -50), 180.0)
	var bot := DuelBot.new(d[0], m, 0, "easy")
	var p := bot.profile
	for i in 30:
		m.step({0: bot.command_for_tick(m)})
	assert_eq(bot.target_id, -1, "nothing seen yet")
	SimTestUtil.place(m, 1, Vector2(50, -20), 180.0)
	var seen_at := -1
	for i in 80:
		var c := bot.command_for_tick(m)
		if seen_at < 0 and bot.target_id == 1:
			seen_at = i
		if seen_at < 0:
			assert_eq(bot.fire_block, &"no_target", "not aiming at anything yet (tick %d)" % i)
			assert_false(c.fire)
		m.step({0: c})
	assert_gte(seen_at, p.reaction_ticks, "the brain knows about it only after the reaction time (%d)" % seen_at)
	assert_lte(seen_at, p.reaction_ticks + p.think_interval_ticks, "and at the next think (%d)" % seen_at)


# --- firing ----------------------------------------------------------------------------------------------------

func test_fires_only_when_loaded_and_aimed() -> void:
	var m := _real_match(3)
	var b0 := DuelBot.new(_real, m, 0, "normal")
	var b1 := DuelBot.new(_real, m, 1, "hard")
	var fired := 0
	for i in 1500:
		var cmds := {}
		for pair: Array in [[b0, 0], [b1, 1]]:
			var bot: DuelBot = pair[0]
			var me := m.state.tanks[pair[1]]
			var c := bot.command_for_tick(m)
			if c.fire:
				fired += 1
				assert_lte(me.reload_left_s, 0.0, "tank %d fired while reloading (tick %d)" % [me.id, i])
				var off := absf(SimMath.angle_diff(me.turret_yaw, SimMath.heading_of(c.aim_point - me.pivot())))
				assert_lt(rad_to_deg(off), 3.01, "tank %d fired with the turret %.1f deg off (tick %d)" % [me.id, rad_to_deg(off), i])
			cmds[me.id] = c
		m.step(cmds)
		if not m.state.tanks[0].alive or not m.state.tanks[1].alive:
			break
	assert_gt(fired, 0, "and it does fire")


func test_does_not_fire_with_the_turret_pointing_the_wrong_way() -> void:
	var d := _duel()
	var m: Match = d[1]
	var me := m.state.tanks[0]
	me.turret_yaw = deg_to_rad(180.0)   # turret backwards; 45 deg/s needs 4 s to come round
	var bot := DuelBot.new(d[0], m, 0, "hard")
	var first_fire := -1
	for i in 300:
		var c := bot.command_for_tick(m)
		if c.fire and first_fire < 0:
			first_fire = i
		m.step({0: c})
	assert_gt(first_fire, 100, "the turret needs ~120 ticks to turn round, no shot before that (%d)" % first_fire)


func test_no_shot_at_a_ricochet() -> void:
	# a plate so oblique that the shell would ricochet: slope 80 deg on every hull and turret front, gun pen 150 < 3x mm
	var d := _duel({"tank_mut": func(id: String, t: Dictionary) -> void:
		if id == "t_med":
			for part: String in ["hull", "turret"]:
				t["armour"][part]["front"] = {"mm": 100, "slope_deg": 80}})
	var m: Match = d[1]
	var bot := DuelBot.new(d[0], m, 0, "hard")
	var shots := 0
	for i in 200:
		var c := bot.command_for_tick(m)
		if c.fire:
			shots += 1
		m.step({0: c})
	assert_eq(shots, 0, "it holds fire against a ricochet (block: %s)" % bot.fire_block)


# --- behaviours ------------------------------------------------------------------------------------------------

func test_retreats_below_the_hp_threshold_keeping_the_front_to_the_enemy() -> void:
	var d := _duel()
	var m: Match = d[1]
	var me := m.state.tanks[0]
	me.hp = int(float(me.max_hp) * 0.15)   # normal retreats below 25 %
	var bot := DuelBot.new(d[0], m, 0, "normal")
	var start_dist := me.pos.distance_to(m.state.tanks[1].pos)
	var reversed := 0
	for i in 120:
		var c := bot.command_for_tick(m)
		if c.throttle < -0.1:
			reversed += 1
		m.step({0: c})
	assert_eq(bot.last_behaviour, DuelBot.RETREAT)
	assert_gt(reversed, 20, "it drives backwards")
	assert_gt(me.pos.distance_to(m.state.tanks[1].pos), start_dist + 5.0, "and gets further away")
	var to_enemy := SimMath.heading_of(m.state.tanks[1].pos - me.pos)
	assert_lt(rad_to_deg(absf(SimMath.angle_diff(me.heading, to_enemy))), 60.0, "with the front still toward the enemy")


func test_healthy_tank_does_not_retreat() -> void:
	var d := _duel()
	var m: Match = d[1]
	var bot := DuelBot.new(d[0], m, 0, "normal")
	for i in 60:
		m.step({0: bot.command_for_tick(m)})
	assert_ne(bot.last_behaviour, DuelBot.RETREAT)


func test_search_heads_for_the_enemy_start_when_nothing_is_seen() -> void:
	var d := _duel(_wall_opts(60.0))
	var m: Match = d[1]
	var bot := DuelBot.new(d[0], m, 0, "normal")
	var start := m.state.tanks[0].pos
	for i in 60:
		m.step({0: bot.command_for_tick(m)})
	assert_eq(bot.last_behaviour, DuelBot.SEARCH)
	assert_ne(m.state.tanks[0].pos, start, "it moves")


func test_search_goes_toward_the_last_seen_spot_only_as_far_as_the_fighting_distance() -> void:
	# seen at (50, -20), 94 m away, then the enemy slips behind the wall: the bot does not drive onto the spot but stops
	# `engage_range_m * approach_stop_frac` (85 * 0.9 in the fixture profile) short of it
	var d := _duel(_wall_opts(60.0))
	var m: Match = d[1]
	SimTestUtil.place(m, 0, Vector2(0, 60), 0.0)
	SimTestUtil.place(m, 1, Vector2(50, -20), 180.0)
	var bot := DuelBot.new(d[0], m, 0, "normal")
	for i in 40:
		_pin(m, 0, Vector2(0, 60))
		m.step({0: bot.command_for_tick(m)})
	assert_eq(bot.target_id, 1, "seen")
	_pin(m, 1, Vector2(0, -30))   # behind the wall
	for i in 60:
		_pin(m, 0, Vector2(0, 60))
		m.step({0: bot.command_for_tick(m)})
	assert_eq(bot.last_behaviour, DuelBot.SEARCH)
	var stand := bot.profile.engage_range_m * bot.profile.approach_stop_frac
	assert_almost_eq(bot._driver._goal.distance_to(Vector2(50, -20)), stand, 4.0, "the goal is a fighting distance from the last sighting")
	# already inside that distance and the enemy is gone: no pointless drive onto the spot, it looks elsewhere
	var near := _duel(_wall_opts(30.0))
	var m2: Match = near[1]
	SimTestUtil.place(m2, 0, Vector2(0, 30), 0.0)
	SimTestUtil.place(m2, 1, Vector2(30, -20), 180.0)
	var bot2 := DuelBot.new(near[0], m2, 0, "normal")
	for i in 40:
		_pin(m2, 0, Vector2(0, 30))
		m2.step({0: bot2.command_for_tick(m2)})
	assert_eq(bot2.target_id, 1, "seen at 58 m")
	_pin(m2, 1, Vector2(0, -30))
	for i in 60:
		_pin(m2, 0, Vector2(0, 30))
		m2.step({0: bot2.command_for_tick(m2)})
	assert_true(bot2._pursued, "within the fighting distance of the last sighting: considered pursued")


# --- fire range, minimum range -----------------------------------------------------------------------------------

func _level_opts(level: String, key: String, value: float) -> Dictionary:
	return {"ai_mut": func(d: Dictionary) -> void: d["levels"][level][key] = value}


func test_bot_never_fires_beyond_its_levels_fire_range() -> void:
	# standing at 85 m with a sight range of 100 and a gun range of 200: only `fire_range_m` stops the shot
	for cap: float in [70.0, 200.0]:
		var d := _duel(_level_opts("normal", "fire_range_m", cap))
		var m: Match = d[1]
		SimTestUtil.place(m, 0, Vector2(0, 40), 0.0)
		SimTestUtil.place(m, 1, Vector2(0, -45), 180.0)
		var bot := DuelBot.new(d[0], m, 0, "normal")
		var fired := 0
		for i in 150:
			_pin(m, 0, Vector2(0, 40))
			_pin(m, 1, Vector2(0, -45))
			var c := bot.command_for_tick(m)
			if c.fire:
				fired += 1
			m.step({0: c})
		if cap < 100.0:
			assert_eq(fired, 0, "85 m is beyond a 70 m fire range")
			assert_eq(bot.fire_block, &"range")
		else:
			assert_gt(fired, 0, "with a long enough fire range it shoots")


func test_closing_in_bot_does_not_stop_to_fire_beyond_fire_range_m() -> void:
	# approach path: it wants to stand 40 m away, would stop to fire as soon as the gun's range allows, but the level caps it
	var opts := {"ai_mut": func(d: Dictionary) -> void:
		d["levels"]["normal"]["fire_range_m"] = 70.0
		d["levels"]["normal"]["engage_range_m"] = 40.0}
	var d := _duel(opts)
	var m: Match = d[1]
	SimTestUtil.place(m, 0, Vector2(0, 45), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -45), 180.0)
	var bot := DuelBot.new(d[0], m, 0, "normal")
	var shots: Array[float] = []
	for i in 400:
		_pin(m, 1, Vector2(0, -45))
		var c := bot.command_for_tick(m)
		if c.fire:
			shots.append(m.state.tanks[0].pos.distance_to(m.state.tanks[1].pos))
		m.step({0: c})
	assert_gt(shots.size(), 0, "it fires once it is close enough")
	for dist in shots:
		assert_lte(dist, 71.0, "a shot from %.1f m" % dist)


func test_bot_backs_off_with_its_front_to_an_enemy_inside_min_range() -> void:
	# fixture normal: engage 85 m, min_range_frac 0.7 -> 59.5 m; the enemy stands 40 m away
	var reversed := {}
	for frac: float in [0.7, 0.0]:
		var d := _duel({"ai_mut": func(dd: Dictionary) -> void: dd["brain"]["min_range_frac"] = frac})
		var m: Match = d[1]
		SimTestUtil.place(m, 0, Vector2(0, 10), 0.0)
		SimTestUtil.place(m, 1, Vector2(0, -30), 180.0)
		var bot := DuelBot.new(d[0], m, 0, "normal")
		var back := 0
		for i in 150:
			_pin(m, 1, Vector2(0, -30))
			var c := bot.command_for_tick(m)
			if c.throttle < -0.1:
				back += 1
			m.step({0: c})
		reversed[frac] = back
		if frac > 0.0:
			assert_gt(m.state.tanks[0].pos.distance_to(m.state.tanks[1].pos), 45.0, "it opened the distance")
			var to_enemy := SimMath.heading_of(m.state.tanks[1].pos - m.state.tanks[0].pos)
			assert_lt(rad_to_deg(absf(SimMath.angle_diff(m.state.tanks[0].heading, to_enemy))), 45.0, "front still to the enemy")
	assert_gt(reversed[0.7], 20, "reverses inside the minimum range")
	assert_eq(reversed[0.0], 0, "min_range_frac 0 = it just holds")


# --- flanking (P4) ---------------------------------------------------------------------------------------------

## The bot is `t_med` with a 40 mm front; the enemy `t_heavy` has a 100 mm front and [param side_mm] side / rear plates; the
## shared gun only part-penetrates 100 mm at 50 m (pen 75 mm: r = 0.75, a partial hit) but defeats 50 mm and 40 mm. So the
## bot cannot penetrate the plate it faces while the enemy penetrates it.
func _flank_opts(side_mm: int = 50, my_front_mm: int = 40) -> Dictionary:
	return {
		"gun_mut": func(g: Dictionary) -> void:
			g["ammo"]["ap"]["pen_mm"] = {"0": 80, "100": 70, "200": 60},
		"tank_mut": func(id: String, t: Dictionary) -> void:
			if id == "t_heavy":
				t["armour"]["hull"]["front"] = {"mm": 100, "slope_deg": 0}
				t["armour"]["hull"]["side"] = {"mm": side_mm, "slope_deg": 0}
				t["armour"]["hull"]["rear"] = {"mm": side_mm, "slope_deg": 0}
			elif id == "t_med":
				t["armour"]["hull"]["front"] = {"mm": my_front_mm, "slope_deg": 0},
	}


const _FLANK_SEATS: Array = [[0, "t_med"], [1, "t_heavy"]]


## The behaviours a "normal" bot at (0, 10) shows over 90 ticks against an enemy 50 m ahead whose heading is
## [param enemy_heading_deg] (180 = its front plate toward the bot, 90 = its side).
func _behaviours_vs(opts: Dictionary, enemy_heading_deg: float) -> Dictionary:
	var d := _duel(opts, _FLANK_SEATS)
	var m: Match = d[1]
	SimTestUtil.place(m, 0, Vector2(0, 10), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -40), enemy_heading_deg)
	var bot := DuelBot.new(d[0], m, 0, "normal")
	var seen := {}
	for i in 90:
		_pin(m, 1, Vector2(0, -40))
		m.step({0: bot.command_for_tick(m)})
		seen[bot.last_behaviour] = true
	return seen


func test_flanks_when_the_front_is_only_a_partial_hit_and_the_side_penetrates() -> void:
	var seen := _behaviours_vs(_flank_opts(), 180.0)
	assert_true(seen.has(DuelBot.FLANK), "a partial hit on the front plate and a penetration from the side: flank (%s)" % str(seen.keys()))


func test_engages_when_it_penetrates_the_facing_plate() -> void:
	var seen := _behaviours_vs(_flank_opts(), 90.0)   # the enemy shows its 50 mm side
	assert_false(seen.has(DuelBot.FLANK), "it can penetrate what it sees: no flank (%s)" % str(seen.keys()))
	assert_true(seen.has(DuelBot.ENGAGE))


func test_does_not_flank_when_it_is_not_losing_the_exchange() -> void:
	# the same partial hit on the front, but its own front is as thick as the enemy's: the enemy only part-penetrates it too
	var seen := _behaviours_vs(_flank_opts(50, 100), 180.0)
	assert_false(seen.has(DuelBot.FLANK), "an even exchange is not worth leaving position for (%s)" % str(seen.keys()))


func test_does_not_flank_when_no_flank_position_is_clearly_better() -> void:
	# side and rear are as thick as the front: partial everywhere, nothing to gain by going round
	var seen := _behaviours_vs(_flank_opts(100), 180.0)
	assert_false(seen.has(DuelBot.FLANK), "a flank would hit the same 100 mm (%s)" % str(seen.keys()))


func test_a_flank_under_way_is_not_dropped_when_the_better_position_is_no_longer_better() -> void:
	var d := _duel(_flank_opts(), _FLANK_SEATS)
	var m: Match = d[1]
	SimTestUtil.place(m, 0, Vector2(0, 10), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -40), 180.0)
	var bot := DuelBot.new(d[0], m, 0, "normal")
	var started := -1
	for i in 120:
		_pin(m, 1, Vector2(0, -40))
		m.step({0: bot.command_for_tick(m)})
		if bot.last_behaviour == DuelBot.FLANK:
			started = i
			break
	assert_gte(started, 0, "it starts to flank")
	# the enemy's side is now as thick as its front: a fresh judgement would say "no flank"
	var enemy := m.state.tanks[1]
	enemy.def.plates["hull"]["side"] = Vector2(100.0, 0.0)
	enemy.def.plates["hull"]["rear"] = Vector2(100.0, 0.0)
	var flipped := 0
	for i in 60:
		_pin(m, 1, Vector2(0, -40))
		m.step({0: bot.command_for_tick(m)})
		if bot.last_behaviour != DuelBot.FLANK:
			flipped += 1
	assert_eq(flipped, 0, "the flank is carried on while the shot from here is still no penetration")


func test_easy_never_flanks() -> void:
	var d := _duel(_flank_opts(), _FLANK_SEATS)
	var m: Match = d[1]
	SimTestUtil.place(m, 0, Vector2(0, 10), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -40), 180.0)
	var bot := DuelBot.new(d[0], m, 0, "easy")
	for i in 90:
		_pin(m, 1, Vector2(0, -40))
		m.step({0: bot.command_for_tick(m)})
		assert_ne(bot.last_behaviour, DuelBot.FLANK, "flank_trigger_frac 0 = never (tick %d)" % i)


func test_flank_goes_round_the_enemy_not_straight_past_it() -> void:
	var d := _duel(_flank_opts(), _FLANK_SEATS)
	var m: Match = d[1]
	SimTestUtil.place(m, 0, Vector2(0, 10), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -40), 180.0)
	var bot := DuelBot.new(d[0], m, 0, "normal")
	var closest := INF
	for i in 400:
		_pin(m, 1, Vector2(0, -40))
		m.step({0: bot.command_for_tick(m)})
		closest = minf(closest, m.state.tanks[0].pos.distance_to(Vector2(0, -40)))
	assert_gt(closest, 30.0, "it kept a fighting distance on the way round (closest %.1f m)" % closest)


# --- angling ---------------------------------------------------------------------------------------------------

## Square hull with equal plates and a turret nothing can hurt: the enemy shoots the hull (ADR 0015), and a turned
## hull takes less damage.
func _angling_opts() -> Dictionary:
	return {
		"gun_mut": func(g: Dictionary) -> void:
			g["ammo"]["ap"]["pen_mm"] = {"0": 100, "100": 100, "200": 100},
		"tank_mut": func(id: String, t: Dictionary) -> void:
			t["shape"]["hull"]["length_m"] = 4
			t["shape"]["hull"]["width_m"] = 4
			for face: String in ["front", "side", "rear"]:
				t["armour"]["hull"][face] = {"mm": 100, "slope_deg": 0}
				t["armour"]["turret"][face] = {"mm": 600, "slope_deg": 0},
	}


func test_hard_bot_angles_its_hull_to_cut_expected_damage() -> void:
	var d := _duel(_angling_opts())
	var m: Match = d[1]
	var me := m.state.tanks[0]
	var enemy := m.state.tanks[1]
	var hard := DuelBot.new(d[0], m, 0, "hard")
	var square := hard.damage_at_offset(me, enemy, enemy.pos, 0.0, m.rules)
	assert_gt(square, 50.0, "square-on the enemy gun does real damage")
	var best := hard.best_angle_offset(me, enemy, enemy.pos, m.rules)
	assert_ne(best, 0.0, "it turns the hull")
	assert_lte(absf(best), hard.profile.max_angle_rad + 1e-6, "never beyond max_angle")
	var angled := hard.damage_at_offset(me, enemy, enemy.pos, best, m.rules)
	assert_lt(angled, square, "expected damage %.0f angled < %.0f square-on" % [angled, square])


func test_angling_skill_scales_the_angle_and_easy_does_not_angle() -> void:
	var d := _duel(_angling_opts())
	var m: Match = d[1]
	var me := m.state.tanks[0]
	var enemy := m.state.tanks[1]
	var hard := DuelBot.new(d[0], m, 0, "hard").best_angle_offset(me, enemy, enemy.pos, m.rules)
	var normal := DuelBot.new(d[0], m, 0, "normal").best_angle_offset(me, enemy, enemy.pos, m.rules)
	var easy := DuelBot.new(d[0], m, 0, "easy").best_angle_offset(me, enemy, enemy.pos, m.rules)
	assert_eq(easy, 0.0)
	assert_gt(absf(normal), 0.0)
	assert_lt(absf(normal), absf(hard), "normal turns less than hard")


func test_no_angling_when_no_angle_can_help() -> void:
	# the gun pens everything however the hull is turned (no ricochet, full damage): turning gains nothing
	var d := _duel({"gun_mut": func(g: Dictionary) -> void:
		g["ammo"]["ap"]["pen_mm"] = {"0": 2000, "100": 2000, "200": 2000}})
	var m: Match = d[1]
	var hard := DuelBot.new(d[0], m, 0, "hard")
	assert_eq(hard.best_angle_offset(m.state.tanks[0], m.state.tanks[1], m.state.tanks[1].pos, m.rules), 0.0)


func test_bot_angles_against_the_hull_not_a_strong_turret() -> void:
	# ADR 0015: the enemy shoots the hull, so a hull that gains from angling is turned even when the turret is as weak
	# as the hull (the old rule would have said "the turret is the weak point")
	var d := _duel()
	var m: Match = d[1]
	var hard := DuelBot.new(d[0], m, 0, "hard")
	var best := hard.best_angle_offset(m.state.tanks[0], m.state.tanks[1], m.state.tanks[1].pos, m.rules)
	assert_ne(best, 0.0)


# --- geometry and steering helpers -----------------------------------------------------------------------------

func test_low_cover_distance_matches_the_sim_rule() -> void:
	# wall across x at z = 0 (1 m thick: exits at z = -0.5 going north); the hull entry is `d` metres beyond the exit
	var lows: Array[ConvexPoly] = [Obb.make(Vector2(0, 0), 0.0, 1.0, 20.0).to_poly()]
	var from := Vector2(0, 40)
	assert_true(BotLos.low_cover_blocks(from, Vector2(0, -0.5 - 5.0), lows, 12.0), "5 m behind the wall: covered")
	assert_true(BotLos.low_cover_blocks(from, Vector2(0, -0.5 - 12.0), lows, 12.0), "exactly 12 m: still covered")
	assert_false(BotLos.low_cover_blocks(from, Vector2(0, -0.5 - 12.5), lows, 12.0), "12.5 m: exposed")
	assert_false(BotLos.low_cover_blocks(from, Vector2(30, -20), lows, 12.0), "path misses the wall")


func test_sight_lines_stop_at_high_obstacles_and_wrecks() -> void:
	var high: Array[ConvexPoly] = [Obb.make(Vector2(0, 0), 0.0, 2.0, 20.0).to_poly()]
	var none: Array[WreckState] = []
	assert_true(BotLos.segment_blocked(Vector2(0, 40), Vector2(0, -40), high, none))
	assert_false(BotLos.segment_blocked(Vector2(30, 40), Vector2(30, -40), high, none))
	var m: Match = _duel()[1]
	m.state.tanks[1].alive = false
	var wreck := WreckState.from_tank(m.state.tanks[1], -1)
	var wrecks: Array[WreckState] = [wreck]
	var no_polys: Array[ConvexPoly] = []
	assert_true(BotLos.segment_blocked(Vector2(0, 0), Vector2(0, -90), no_polys, wrecks), "a wreck blocks sight")


func test_detour_goes_around_a_wall() -> void:
	var d := _duel(_wall_opts(20.0))
	var m: Match = d[1]
	var p := BotProfile.from_dict(d[0].ai("difficulty"), "normal", 30)
	var nav := BotNav.new(m.state.map, p)
	assert_eq(nav.detour(Vector2(40, 50), Vector2(40, -50)), Vector2(40, -50), "open ground: straight on")
	var wp := nav.detour(Vector2(0, 50), Vector2(0, -50))
	assert_gt(absf(wp.x), 10.0, "around the wall's end, not through it: %s" % wp)
	assert_true(nav.first_block(Vector2(0, 50), wp) < 0, "and the way to the corner is clear")


func test_stuck_detector_backs_off() -> void:
	var d := _duel()
	var m: Match = d[1]
	var p := BotProfile.from_dict(d[0].ai("difficulty"), "normal", 30)
	var me := m.state.tanks[0]
	var driver := BotDriver.new(p, BotNav.new(m.state.map, p), me.def, RandomNumberGenerator.new())
	var out := Vector2(1.0, 0.0)
	for tick in range(0, p.stuck_window_ticks + 2):
		out = driver.watch(me, tick, Vector2(1.0, 0.0))   # full throttle, never moving
	assert_eq(driver.stuck_events, 1)
	assert_lt(out.x, 0.0, "it reverses out")
	assert_ne(out.y, 0.0, "and turns")


# --- hull-down (ADR 0018) ----------------------------------------------------------------------------------------

## Map with a low hedge just in front of the enemy tank (at (0, -40)), and a gun with a real spread.
func _hd_opts(wall: bool) -> Dictionary:
	return {
		"gun_mut": func(g: Dictionary) -> void: g["dispersion"]["base_deg"] = 3.0,
		"map_mut": func(m: Dictionary) -> void:
			if wall:
				(m["obstacles"] as Array).append(SimTestUtil.box("hedge", "low", Vector2(0, -35), 20.0, 1.0)),
	}


## Hard bot at (0, 10) facing an enemy 50 m ahead; `[db, match, bot]`.
func _hd_duel(wall: bool, level: String = "hard") -> Array:
	var d := _duel(_hd_opts(wall))
	var m: Match = d[1]
	SimTestUtil.place(m, 0, Vector2(0, 10), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -40), 180.0)
	return [d[0], m, DuelBot.new(d[0], m, 0, level)]


func _hd_run(d: Array, ticks: int) -> Dictionary:
	var m: Match = d[1]
	var bot: DuelBot = d[2]
	var seen := {}
	for i in ticks:
		_pin(m, 1, Vector2(0, -40))
		m.step({0: bot.command_for_tick(m)})
		seen[bot.last_behaviour] = true
	return seen


func test_hull_down_profile_keys_load_and_easy_ignores_hull_down() -> void:
	var easy := BotProfile.from_dict(_real.ai("difficulty"), "easy", 30)
	var normal := BotProfile.from_dict(_real.ai("difficulty"), "normal", 30)
	var hard := BotProfile.from_dict(_real.ai("difficulty"), "hard", 30)
	assert_eq(easy.hull_down_engage_mult, 1.0, "easy does not change its stand-off")
	for p in [normal, hard]:
		assert_true(p.valid, str(p.errors))
		assert_gt(p.hull_down_engage_mult, 0.0)
		assert_lt(p.hull_down_engage_mult, 1.0, "%s closes in on a hull-down enemy" % p.level)
		assert_gt(p.hull_down_flank_chance, 0.0)
		assert_gt(p.cover_seek_m, 0.0)
	var broken := (_real.ai("difficulty") as Dictionary).duplicate(true)
	(broken["levels"]["hard"] as Dictionary).erase("hull_down_engage_mult")
	assert_false(BotProfile.from_dict(broken, "hard", 30).valid)
	broken = (_real.ai("difficulty") as Dictionary).duplicate(true)
	(broken["brain"] as Dictionary).erase("hull_down_flank_chance")
	var p := BotProfile.from_dict(broken, "hard", 30)
	assert_false(p.valid)
	assert_true(" ".join(p.errors).contains("hull_down_flank_chance"))


func test_expected_damage_is_multiplied_by_the_hit_chance() -> void:
	var down := _hd_duel(true)
	var open := _hd_duel(false)
	var results: Array[Dictionary] = []
	for d: Array in [down, open]:
		var m: Match = d[1]
		var bot: DuelBot = d[2]
		var me := m.state.tanks[0]
		results.append(bot._evaluate(me.muzzle(), m.state.tanks[1], m.rules, me.def.gun, bot._low))
	assert_true(results[0]["hull_down"], "the hedge hides the hull: the turret is evaluated")
	assert_eq(results[0]["part"], "turret")
	assert_false(results[1]["hull_down"])
	assert_eq(results[1]["part"], "hull")
	for r in results:
		assert_almost_eq(float(r["dmg"]), float(r["hit_dmg"]) * float(r["chance"]), 1e-9)
		assert_gt(float(r["hit_dmg"]), 0.0)
	assert_lt(float(results[0]["chance"]), 0.5, "3 deg dispersion at 50 m: a hull-down tank is a small target")
	assert_gt(float(results[1]["chance"]), 0.9, "the open hull is hit nearly always")
	assert_lt(float(results[0]["dmg"]), 0.5 * float(results[1]["dmg"]))
	# the helper the bot uses is the sim's one
	var me2: TankState = (down[1] as Match).state.tanks[0]
	var e := (down[1] as Match).state.tanks[1]
	assert_almost_eq(float(results[0]["chance"]),
			ShellAim.hit_chance(e.def, me2.muzzle().distance_to(e.pos), me2.def.gun.base_disp_rad, true, (down[1] as Match).rules), 1e-9)


func test_bot_stands_closer_against_a_hull_down_enemy() -> void:
	var down := _hd_duel(true)
	_hd_run(down, 60)
	var bot: DuelBot = down[2]
	assert_true(bot._enemy_hull_down)
	assert_almost_eq(bot._engage_range(), bot.profile.engage_range_m * bot.profile.hull_down_engage_mult, 1e-9)
	var open := _hd_duel(false)
	_hd_run(open, 60)
	var bot2: DuelBot = open[2]
	assert_false(bot2._enemy_hull_down)
	assert_almost_eq(bot2._engage_range(), bot2.profile.engage_range_m, 1e-9)
	var easy := _hd_duel(true, "easy")
	_hd_run(easy, 60)
	assert_almost_eq((easy[2] as DuelBot)._engage_range(), (easy[2] as DuelBot).profile.engage_range_m, 1e-9, "easy ignores it")


func test_bot_flanks_a_hull_down_enemy_it_can_hardly_hit_and_not_an_open_one() -> void:
	var seen := _hd_run(_hd_duel(true), 90)
	assert_true(seen.has(DuelBot.FLANK), "hull-down enemy, chance well below hull_down_flank_chance: goes round the wall")
	seen = _hd_run(_hd_duel(false), 90)
	assert_false(seen.has(DuelBot.FLANK), "an open enemy that the shot penetrates: no flank")
	seen = _hd_run(_hd_duel(true, "easy"), 90)
	assert_false(seen.has(DuelBot.FLANK), "easy never flanks")


func test_hull_down_duel_is_deterministic() -> void:
	var logs: Array[String] = []
	for k in 2:
		var d := _hd_duel(true)
		var m: Match = d[1]
		var bot: DuelBot = d[2]
		for i in 400:
			m.step({0: bot.command_for_tick(m)})
		var parts: Array[String] = []
		for e in m.event_log:
			parts.append(JSON.stringify(e.to_dict(), "", true))
		logs.append("\n".join(parts) + str(m.state_hash()))
	assert_eq(logs[0], logs[1])


func test_fire_gate_looks_at_the_damage_of_a_hit_not_the_chance_to_hit() -> void:
	# a hull-down enemy with a hit chance far below min_fire_dmg_frac (0.12): the shot is still worth taking
	var d := _hd_duel(true)
	var m: Match = d[1]
	var bot: DuelBot = d[2]
	var me := m.state.tanks[0]
	var ev := bot._evaluate(me.muzzle(), m.state.tanks[1], m.rules, me.def.gun, bot._low)
	assert_true(float(ev["dmg"]) < bot.profile.min_fire_dmg_frac * me.def.gun.base_damage() or float(ev["chance"]) < 0.5)
	assert_gt(float(ev["hit_dmg"]), bot.profile.min_fire_dmg_frac * me.def.gun.base_damage())
	var fired := 0
	for i in 150:
		_pin(m, 0, Vector2(0, 10))
		_pin(m, 1, Vector2(0, -40))
		var c := bot.command_for_tick(m)
		if c.fire:
			fired += 1
		m.step({0: c})
	assert_gt(fired, 0, "the bot fires at a hull-down enemy it can hardly hit")

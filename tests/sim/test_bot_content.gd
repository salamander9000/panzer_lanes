extends GutTest
## Duel bot with the tier 0-2 content (sim/ai/duel_bot.gd): a magazine gun fires its clip as a burst and holds fire when a shot
## is not worth it; a casemate tank turns its hull to bring the target into the gun arc, fires inside it and never angles
## beyond it. Fixture: `t_med` / `t_case` (casemate, arc 10 deg, traverse 30 deg/s, hull turn 60 deg/s) on `m_test`, the bot at
## level `hard`; the target gets no commands.

const ROUNDS := 4
const INTERVAL_TICKS := 6


func after_each() -> void:
	SimTestUtil.cleanup()


func _mag(g: Dictionary) -> void:
	g["magazine"] = {"rounds": ROUNDS, "interval_s": 0.2}


## `[db, match]`: seat 0 `mine`, seat 1 `t_med` (huge hp) at [param foe_pos]; the bot's tank at (0, 50) facing north.
func _duel(mine: String, opts: Dictionary, foe_pos: Vector2, foe_heading: float = 180.0) -> Array:
	var user_tank_mut: Callable = opts.get("tank_mut", Callable())
	opts["tank_mut"] = func(id: String, d: Dictionary) -> void:
		d["hp"] = 1000000
		if user_tank_mut.is_valid():
			user_tank_mut.call(id, d)
	var db := SimTestUtil.new_db(opts)
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.add_seat(0, mine)
	setup.add_seat(1, "t_med")
	var m := Match.new(db, setup, 1)
	assert_eq(m.errors.size(), 0, str(m.errors))
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(m, 1, foe_pos, foe_heading)
	return [db, m]


## Runs the bot for [param ticks]; returns the ticks of its shots.
func _run(db: DataDB, m: Match, ticks: int) -> Array[int]:
	var bot := DuelBot.new(db, m, 0, "hard")
	var shots: Array[int] = []
	for i in ticks:
		var t0 := m.state.tick
		var c := bot.command_for_tick(m)
		for e in m.step({0: c}):
			if e.type == &"shot_fired" and int(e.data["tank"]) == 0:
				shots.append(t0)
	return shots


func test_a_bot_fires_a_magazine_gun_as_a_burst() -> void:
	var d := _duel("t_med", {"gun_mut": _mag}, Vector2(0, -10))   # 60 m: the 150 -> 100 mm table penetrates 100 mm
	var shots := _run(d[0], d[1], 400)
	assert_gte(shots.size(), ROUNDS, "it fires (shots: %s)" % [shots])
	var burst := 0
	var longest := 0
	for i in range(1, shots.size()):
		if shots[i] - shots[i - 1] == INTERVAL_TICKS:
			burst += 1
			longest = maxi(longest, burst)
		else:
			assert_gt(shots[i] - shots[i - 1], INTERVAL_TICKS, "a pause is never shorter than the interval")
			burst = 0
	assert_eq(longest, ROUNDS - 1, "a whole clip goes out at the gun's own rate (%d rounds, %d ticks apart): %s" % [ROUNDS, INTERVAL_TICKS, shots])
	var rounds_per_clip := 0
	for i in range(1, shots.size()):
		if shots[i] - shots[i - 1] >= 90:   # the magazine reload
			break
		rounds_per_clip += 1
	assert_eq(rounds_per_clip, ROUNDS - 1, "the burst ends with the clip, then the magazine reload (>= 90 ticks)")


func test_a_bot_does_not_waste_a_clip_on_a_shot_that_cannot_hurt() -> void:
	# the target's front is so oblique the round ricochets: the bot's existing result gate holds the whole clip back
	var d := _duel("t_med", {"gun_mut": _mag, "tank_mut": func(id: String, t: Dictionary) -> void:
		if id == "t_med":
			t["armour"]["front"] = {"mm": 100, "slope_deg": 80}}, Vector2(0, -10))
	# (both seats are t_med: the bot's own front is the same plate; the target faces the bot)
	var shots := _run(d[0], d[1], 300)
	assert_eq(shots.size(), 0, "no round at a ricochet")


func test_a_burst_stops_when_the_target_leaves_the_aim() -> void:
	var d := _duel("t_med", {"gun_mut": _mag}, Vector2(0, -10))
	var m: Match = d[1]
	var bot := DuelBot.new(d[0], m, 0, "hard")
	var fired_before := 0
	var fired_after := 0
	for i in 60:
		if i == 20:
			m.state.tanks[0].turret_yaw += deg_to_rad(40.0)   # knocked off the target mid-fight; 1.5 deg/tick traverse needs 26 ticks back
		var c := bot.command_for_tick(m)
		if c.fire and i < 20:
			fired_before += 1
		if c.fire and i >= 20 and i < 45:
			fired_after += 1
		m.step({0: c})
	assert_gt(fired_before, 0, "it was firing")
	assert_eq(fired_after, 0, "no trigger while the turret is far off the target")


func test_a_casemate_bot_turns_the_hull_to_a_target_outside_its_arc_and_fires() -> void:
	# the enemy stands due east of the bot, 90 deg off the gun's axis (the arc is +-10 deg)
	var d := _duel("t_case", {}, Vector2(60, 50), 270.0)
	var m: Match = d[1]
	var me := m.state.tanks[0]
	var shots := _run(d[0], m, 600)
	assert_gt(shots.size(), 0, "it brings the gun to bear and fires")
	assert_lt(shots[0], 400, "within a few seconds (first shot at tick %d)" % shots[0])
	var bearing := SimMath.heading_of(m.state.tanks[1].pos - me.pos)
	var off := absf(SimMath.angle_diff(me.heading, bearing))
	assert_lte(rad_to_deg(off), 10.5, "the hull ended up pointing within the arc of the target (%.1f deg)" % rad_to_deg(off))
	var gun_off := absf(SimMath.angle_diff(me.heading, me.turret_yaw))
	assert_lte(gun_off, me.def.gun_arc_rad + 1e-6, "the gun never leaves its arc")


func test_a_casemate_bot_fires_at_a_target_inside_its_arc_without_turning() -> void:
	var d := _duel("t_case", {}, Vector2(4, -10))
	var m: Match = d[1]
	var heading0 := m.state.tanks[0].heading
	var shots := _run(d[0], m, 200)
	assert_gt(shots.size(), 0)
	assert_lt(shots[0], 120)
	assert_lt(rad_to_deg(absf(SimMath.angle_diff(heading0, m.state.tanks[0].heading))), 15.0, "no big turn for a target almost ahead")


func test_a_casemate_bot_never_angles_beyond_half_its_arc() -> void:
	# the enemy's gun hurts the bot's front a lot and its side little (front 100 mm vs a heavy gun): the bot of a turreted tank
	# angles its hull; a casemate's angle stays inside its arc (arc 10 deg: at most 5)
	var opts := {"tank_mut": func(id: String, t: Dictionary) -> void:
		t["armour"]["front"] = {"mm": 400, "slope_deg": 0}
		t["armour"]["side"] = {"mm": 20, "slope_deg": 0}
		t["armour"]["rear"] = {"mm": 20, "slope_deg": 0}}
	var turreted := _duel("t_med", opts.duplicate(), Vector2(0, -10))
	var tm: Match = turreted[1]
	var free := DuelBot.new(turreted[0], tm, 0, "hard").best_angle_offset(tm.state.tanks[0], tm.state.tanks[1], tm.state.tanks[1].pos, tm.rules)
	var case := _duel("t_case", opts.duplicate(), Vector2(0, -10))
	var cm: Match = case[1]
	var capped := DuelBot.new(case[0], cm, 0, "hard").best_angle_offset(cm.state.tanks[0], cm.state.tanks[1], cm.state.tanks[1].pos, cm.rules)
	assert_lte(absf(capped), deg_to_rad(5.0) + 1e-9, "a casemate with a +-10 deg arc angles at most 5 deg (%.1f)" % rad_to_deg(capped))
	assert_gte(absf(free), absf(capped), "a turreted tank is not held to the arc (%.1f vs %.1f deg)" % [rad_to_deg(free), rad_to_deg(capped)])

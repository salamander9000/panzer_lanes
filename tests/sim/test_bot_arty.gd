extends GutTest
## The match bots against artillery (design/specs/artillery.md "Bots", sim/ai/bot_arty.gd, arty_hunts.gd, match_bot.gd modes `evade` / `hunt`,
## data/ai/match.json brain `arty_*`): a bot that an enemy ground-aimed shell lands near and that is not fighting leaves and keeps out of the circle
## round the impact for a while (and so holds at its edge, also at a depot it is capturing); the nearest light / medium bot hunts a revealed deployed gun
## (one hunter per gun, never a heavy / TD, never a human seat, it gives up); nothing changes when nobody shells; bots never deploy.
## Real data on `lanes_01` (live data on purpose: the shooter is the Brummbär, the only carrier of Deploy that every data state has). Seat 0 (team 0)
## is a **human** Brummbär driven here by commands (deploy, then fire at a point); the bots are the seats of team 1 on the east side of the map
## (lane 0 = the road along z = 0, team 1's home at x = +245; a lone bot's lane goal is at x = 185). Waves are silenced.

const DEPLOY_TICKS := 95

var _db: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.load_db()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


# --- helpers -----------------------------------------------------------------------------------------------------

## `{m, bots}`: a lanes_01 match, per_team seats a team (seat n is team n % 2), tank ids by seat from [param overrides], seat 0 not a bot; a [MatchBot]
## for each of [param bot_seats]. Every other seat but those of [param extra_alive] is taken out for good. Wave units and structures are silenced.
func _world(per_team: int, overrides: Dictionary, bot_seats: Array[int], extra_alive: Array[int] = []) -> Dictionary:
	var setup := MatchSeats.make_setup(_db, "lanes_01", per_team, ["germany", "allies"], overrides)
	var m := Match.new(_db, setup, 1, true)
	assert_eq(m.errors, PackedStringArray(), "match setup")
	for u in m.state.units:
		u.reload_left_s = 1.0e9
	m.state.match_rules.first_wave_ticks = 1000000000   # no wave: the lane goal of a bot stays where it is
	var bots: Array[MatchBot] = []
	for t in m.state.tanks:
		if t.id == 0 or bot_seats.has(t.id) or extra_alive.has(t.id):
			continue
		t.alive = false
		t.hp = 0
		t.respawn_tick = 1000000000
	for seat in bot_seats:
		var b := MatchBot.new(_db, m, seat, "normal")
		assert_eq(b.errors, PackedStringArray(), "bot %d" % seat)
		b._was_dead = false   # these tests place the tanks by hand and are not about the spawn visit
		b._visit_on = false
		bots.append(b)
	return {"m": m, "bots": bots}


## One tick: the bots' commands plus [param cmd0] for the human seat 0.
func _step(m: Match, bots: Array[MatchBot], cmd0: TankCommand = null) -> Array[SimEvent]:
	var cmds: Dictionary = {0: cmd0 if cmd0 != null else TankCommand.make()}
	for b in bots:
		cmds[b.seat_id] = b.command_for_tick(m)
	return m.step(cmds)


func _run(m: Match, bots: Array[MatchBot], ticks: int) -> void:
	for i in ticks:
		_step(m, bots)


## Seat 0 faces [param aim_at] from [param pos], deploys (the bots do not run meanwhile) and has no scatter: the shells land where aimed.
func _deploy(m: Match, pos: Vector2, aim_at: Vector2) -> void:
	SimTestUtil.place(m, 0, pos, rad_to_deg(SimMath.heading_of(aim_at - pos)))
	var none: Array[MatchBot] = []
	var c := TankCommand.make()
	c.ability = "E"
	_step(m, none, c)
	for i in DEPLOY_TICKS:
		_step(m, none)
	assert_true(Abilities.is_deployed(m.state.tanks[0]), "the Brummbär is deployed")
	m.state.tanks[0].def.gun.landing_disp_m_per_100m = 0.0


## Fires one shell at [param aim] (seat 0 holds the trigger until it is out; the bots run); the id of the shell.
func _fire(m: Match, bots: Array[MatchBot], aim: Vector2) -> int:
	for i in 300:
		for e in _step(m, bots, TankCommand.make(0.0, 0.0, aim, true)):
			if e.type == &"shot_fired" and int(e.data["tank"]) == 0:
				return int(e.data["shell"])
	fail_test("the gun did not fire")
	return -1


## Runs until the bot has recorded an impact near it (at most [param max_ticks]); the tick count, -1 when none.
func _until_impact(m: Match, bots: Array[MatchBot], b: MatchBot, max_ticks: int = 200) -> int:
	for i in max_ticks:
		_step(m, bots)
		if b._arty.impacts_near > 0:
			return i + 1
	return -1


## A lone bot (seat 1, a medium on lane 0) settled at its lane goal, the Brummbär deployed 70 m north of it. Returns `{m, bots, b, station}`.
func _leave_world(extra_bots: Array[int] = [], overrides: Dictionary = {0: "brummbaer"}, extra_alive: Array[int] = [], per_team: int = 1) -> Dictionary:
	var seats: Array[int] = [1]
	seats.append_array(extra_bots)
	var r := _world(per_team, overrides, seats, extra_alive)
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	var b := bots[0]
	b._p.arty_hunt_roles = PackedStringArray()   # these are about leaving, not hunting
	_deploy(m, Vector2(185, -70), Vector2(185, 0))
	SimTestUtil.place(m, 1, Vector2(185, 0), 90.0)
	_run(m, bots, 150)
	return {"m": m, "bots": bots, "b": b, "station": m.state.tanks[1].pos}


# --- leave and keep out --------------------------------------------------------------------------------------------

func test_a_bot_that_a_deployed_shell_lands_near_leaves_the_spot_and_keeps_out_of_it_for_a_while() -> void:
	var r := _leave_world()
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	var b: MatchBot = r["b"]
	var me := m.state.tanks[1]
	var station: Vector2 = r["station"]
	var p := b._p
	assert_lt(station.distance_to(Vector2(185, 0)), 20.0, "settled near its lane goal")
	_fire(m, bots, station)
	assert_gt(_until_impact(m, bots, b), 0, "the shell landed near the bot (seen from the state: it was in flight, then gone)")
	var impact := b._arty.last_impact
	var t_impact := m.state.tick
	assert_lt(impact.distance_to(station), p.arty_near_m, "the impact is where it was aimed")
	# leaves: past the circle within the leave time plus a little
	var left_at := -1
	var changes := 0
	var last_mode := b.mode
	var min_after := INF
	for i in p.arty_avoid_ticks + 120:
		_step(m, bots)
		if b.mode != last_mode:
			changes += 1
			last_mode = b.mode
		var d := me.pos.distance_to(impact)
		if left_at < 0 and d > p.arty_avoid_radius_m:
			left_at = i
		if left_at >= 0:
			min_after = minf(min_after, d)
		if m.state.tick - t_impact >= p.arty_avoid_ticks - 30:
			break
	assert_gt(left_at, -1, "it got outside the circle")
	assert_lt(left_at, p.arty_leave_max_ticks + 60, "within the leave time (+ 2 s)")
	assert_eq(b.arty_leaves, 1, "one leave")
	assert_gt(int(b.mode_ticks[MatchBot.EVADE]), 0)
	assert_gt(min_after, p.arty_avoid_radius_m - 2.5, "it did not come back inside the circle while the keep-out lasts (its lane goal lies inside it)")
	assert_lt(changes, 5, "no oscillation: a few mode changes (advance, evade, advance)")
	# after the timer it goes back to its goal
	for i in p.arty_avoid_ticks + 400:
		_step(m, bots)
	assert_lt(me.pos.distance_to(station), 10.0, "the keep-out is over: back at its lane goal")


func test_a_bot_in_a_fight_does_not_leave() -> void:
	# seat 2 (team 0) is an enemy tank 30 m from the bot, in sight: the fight is on
	var r := _leave_world([], {0: "brummbaer", 2: "pz3"}, [2], 2)
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	var b: MatchBot = r["b"]
	var station: Vector2 = r["station"]
	var foe := m.state.tanks[2]
	foe.hp = 100000
	foe.max_hp = 100000
	SimTestUtil.place(m, 2, station + Vector2(-30, 0), 90.0)
	b._next_think = m.state.tick
	_run(m, bots, 30)
	assert_eq(b.mode, MatchBot.FIGHT, "the bot fights the tank")
	_fire(m, bots, station)
	assert_gt(_until_impact(m, bots, b), 0, "a shell landed near it")
	_run(m, bots, 150)
	assert_eq(int(b.mode_ticks[MatchBot.EVADE]), 0, "it never left")
	assert_eq(b.arty_leaves, 0)
	assert_eq(b.mode, MatchBot.FIGHT)


func test_a_shell_far_from_the_bot_changes_nothing() -> void:
	var r := _leave_world()
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	var b: MatchBot = r["b"]
	var station: Vector2 = r["station"]
	_fire(m, bots, station + Vector2(0, -45))   # 45 m from the bot (the Brummbär shoots 25-100 m)
	_run(m, bots, 200)
	assert_eq(b._arty.impacts_near, 0, "not near")
	assert_eq(int(b.mode_ticks[MatchBot.EVADE]), 0)
	assert_false(b._arty.keeping_out(m.state.tick), "no keep-out")


func test_a_depot_under_fire_is_held_at_the_edge_and_the_capture_resumes_after_the_timer() -> void:
	var r := _world(1, {0: "brummbaer"}, [1])
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	var b := bots[0]
	b._p.arty_hunt_roles = PackedStringArray()
	m.state.match_rules.waves_on = false   # no wave front to wait for: the bot goes for the enemy depot at once
	m.state.match_rules.capture_s = 100000.0   # the depot must not flip in the middle of the test
	var depot := m.state.depots[0]   # depot_w at (-130, 0), the Germans'
	assert_eq(depot.owner, 0)
	_deploy(m, Vector2(-200, -7), Vector2(-130, -7))
	SimTestUtil.place(m, 1, Vector2(-100, 0), 270.0)
	b._next_think = m.state.tick
	var me := m.state.tanks[1]
	var arrived := false
	for i in 600:
		_step(m, bots)
		if me.pos.distance_to(depot.pos) < depot.radius_m * 0.5 and b.mode == MatchBot.CAPTURE:
			arrived = true
			break
	assert_true(arrived, "the bot stands in the depot ring, capturing")
	_run(m, bots, 60)
	var spot := me.pos
	_fire(m, bots, spot)
	assert_gt(_until_impact(m, bots, b), 0, "a shell landed near it")
	var impact := b._arty.last_impact
	var t_impact := m.state.tick
	var p := b._p
	var held := 0
	var min_after := INF
	var left := false
	for i in p.arty_avoid_ticks - 60:
		_step(m, bots)
		var d := me.pos.distance_to(impact)
		left = left or d > p.arty_avoid_radius_m
		if left:
			min_after = minf(min_after, d)
			if b.mode == MatchBot.CAPTURE:
				held += 1
	assert_true(left, "it left the circle")
	assert_gt(held, 60, "and holds at its edge in capture mode (the depot is inside the circle)")
	assert_gt(min_after, p.arty_avoid_radius_m - 2.5, "never back inside the circle during the keep-out")
	_run(m, bots, (p.arty_avoid_ticks - (m.state.tick - t_impact)) + 400)
	assert_lt(me.pos.distance_to(depot.pos), depot.radius_m, "the keep-out is over: it is back in the ring")
	assert_eq(b.mode, MatchBot.CAPTURE, "capturing again")


func test_the_keep_out_moves_only_goals_inside_the_circle_to_its_edge_on_the_bots_side() -> void:
	var r := _world(1, {0: "brummbaer"}, [1])
	var b: MatchBot = (r["bots"] as Array)[0]
	var a := BotArty.new(b._p, 1)
	var rad := b._p.arty_avoid_radius_m
	a._imp_pos.append(Vector2(100, 0))
	a._imp_until.append(1000)
	var me := Vector2(130, 0)
	assert_eq(a.avoid(me, 10, Vector2(130, 5), 4.0), Vector2(130, 5), "a goal outside the circle stays")
	var moved := a.avoid(me, 10, Vector2(105, 3), 4.0)
	assert_almost_eq(moved.distance_to(Vector2(100, 0)), rad + 4.0, 0.001, "inside: the edge (+ margin)")
	assert_almost_eq(moved.y, 0.0, 0.001, "on the bot's side (east)")
	assert_gt(moved.x, 100.0)
	assert_eq(a.avoid(me, 1000, Vector2(105, 3), 4.0), Vector2(105, 3), "after the timer: as before")
	# a bot at the same bearing keeps the same goal as it moves along the ray: no flip
	var g1 := a.avoid(Vector2(130, 0), 10, Vector2(101, 0), 4.0)
	var g2 := a.avoid(Vector2(124, 0), 10, Vector2(101, 0), 4.0)
	assert_eq(g1, g2)


# --- the hunt --------------------------------------------------------------------------------------------------------

## Team 1: seat 1 a heavy 44 m from the gun, seat 3 a light 60 m, seat 5 a medium 80 m (all in a row east of it, the gun at (60, 30) and deployed). The gun
## fires west. [param bot_seats] are the bots among 1 / 3 / 5. Returns `{m, bots, g}` right after the shot.
func _hunt_world(bot_seats: Array[int], visiting: Array[int] = []) -> Dictionary:
	var r := _world(3, {0: "brummbaer", 1: "churchill", 3: "stuart", 5: "m4_75"}, bot_seats)
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	_deploy(m, Vector2(60, 30), Vector2(-10, 30))
	SimTestUtil.place(m, 1, Vector2(104, 30), 270.0)
	SimTestUtil.place(m, 3, Vector2(120, 30), 270.0)
	SimTestUtil.place(m, 5, Vector2(140, 30), 270.0)
	for b in bots:
		b._next_think = m.state.tick
		b._visit_on = visiting.has(b.seat_id)   # a bot on a shop visit is busy
	_fire(m, bots, Vector2(-10, 30))
	return {"m": m, "bots": bots, "g": m.state.tanks[0]}


func _bot(bots: Array[MatchBot], seat: int) -> MatchBot:
	for b in bots:
		if b.seat_id == seat:
			return b
	return null


func test_the_nearest_light_or_medium_bot_hunts_a_revealed_gun_and_a_heavy_does_not() -> void:
	var seats: Array[int] = [1, 3, 5]
	var r := _hunt_world(seats)
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	var g: TankState = r["g"]
	assert_true(Vision.is_revealed(m.state, g), "the shot revealed the gun")
	var heavy := _bot(bots, 1)
	var light := _bot(bots, 3)
	var medium := _bot(bots, 5)
	assert_eq(m.state.tanks[1].def.role, "heavy")
	assert_eq(m.state.tanks[3].def.role, "light")
	var fought := false
	var dist_min := INF
	for i in 450:
		_step(m, bots)
		fought = fought or light.mode == MatchBot.FIGHT
		dist_min = minf(dist_min, m.state.tanks[3].pos.distance_to(g.pos))
		if i == 20:
			assert_eq(ArtyHunts.of(m.state).chosen_gun(m.state, 3), 0, "the light bot is the chosen hunter")
			assert_eq(ArtyHunts.of(m.state).chosen_gun(m.state, 5), -1, "the medium farther away is not")
			assert_eq(ArtyHunts.of(m.state).chosen_gun(m.state, 1), -1, "nor the heavy")
	assert_eq(light.arty_hunts, 1, "the light bot hunted")
	assert_gt(int(light.mode_ticks[MatchBot.HUNT]), 0)
	assert_eq(medium.arty_hunts, 0, "one hunter for one gun")
	assert_eq(int(medium.mode_ticks[MatchBot.HUNT]), 0)
	assert_eq(heavy.arty_hunts, 0, "a heavy never hunts, though it is the nearest")
	assert_eq(int(heavy.mode_ticks[MatchBot.HUNT]), 0)
	assert_true(fought or dist_min < light._p.fight_m, "it came into fight range / engaged the gun (closest %.1f m)" % dist_min)


func test_a_human_seat_is_never_the_hunter() -> void:
	var seats: Array[int] = [1, 5]   # seat 3 (the light, nearer) is played by a human
	var r := _hunt_world(seats)
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	assert_false(ArtyHunts.of(m.state).is_bot(3))
	assert_true(ArtyHunts.of(m.state).is_bot(5))
	_run(m, bots, 20)
	assert_eq(ArtyHunts.of(m.state).chosen_gun(m.state, 5), 0, "the bot medium is chosen")
	assert_eq(ArtyHunts.of(m.state).chosen_gun(m.state, 3), -1)
	assert_eq(_bot(bots, 5).arty_hunts, 1)


func test_the_hunt_is_given_up_after_its_time_and_not_taken_up_again() -> void:
	var seats: Array[int] = [3]   # the only bot that may hunt; the gun is 90 m away and never seen
	var r := _world(2, {0: "brummbaer", 1: "churchill", 3: "stuart"}, seats)
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	var b := bots[0]
	b._p.arty_hunt_max_ticks = 60
	_deploy(m, Vector2(60, 60), Vector2(-10, 60))
	SimTestUtil.place(m, 3, Vector2(150, 60), 270.0)
	b._next_think = m.state.tick
	_fire(m, bots, Vector2(-10, 60))
	var hunting := 0
	var last_hunt_tick := -1
	for i in 140:   # the reveal lasts 150 ticks
		_step(m, bots)
		if b.mode == MatchBot.HUNT:
			hunting += 1
			last_hunt_tick = i
	assert_eq(b.arty_hunts, 1)
	assert_gt(hunting, 20, "it hunted")
	assert_lt(last_hunt_tick, 60 + 12, "and stopped after its time (+ a think or two)")
	assert_ne(b.mode, MatchBot.HUNT)
	assert_true(Vision.is_revealed(m.state, m.state.tanks[0]) or m.state.tick - m.state.tanks[0].revealed_until_tick < 30, "(the gun was still revealed when it gave up)")


func test_the_hunt_ends_when_the_gun_is_dead() -> void:
	var seats: Array[int] = [3]
	var r := _world(2, {0: "brummbaer", 1: "churchill", 3: "stuart"}, seats)
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	var b := bots[0]
	_deploy(m, Vector2(60, 60), Vector2(-10, 60))
	SimTestUtil.place(m, 3, Vector2(150, 60), 270.0)
	b._next_think = m.state.tick
	_fire(m, bots, Vector2(-10, 60))
	_run(m, bots, 30)
	assert_eq(b.mode, MatchBot.HUNT)
	var gun := m.state.tanks[0]
	gun.hp = 0
	gun.alive = false
	gun.respawn_tick = 1000000000
	_run(m, bots, 20)
	assert_ne(b.mode, MatchBot.HUNT, "the gun is dead: the hunt is over")


# --- nothing happens without artillery, bots never deploy, determinism ---------------------------------------------------

func test_without_artillery_the_reactions_change_nothing() -> void:
	var hashes: Array[int] = []
	var modes := 0
	for inert in [false, true]:
		var setup := MatchSeats.make_setup(_db, "lanes_01", 3, ["germany", "allies"])
		var m := Match.new(_db, setup, 7)
		var bots: Array[MatchBot] = []
		for seat in m.state.tanks.size():
			var b := MatchBot.new(_db, m, seat, "normal")
			if inert:   # the reaction switched off the way a profile without the keys is
				b._arty = null
				b._p.arty_hunt_roles = PackedStringArray()
			bots.append(b)
		for i in 600:
			var cmds: Dictionary = {}
			for b in bots:
				cmds[b.seat_id] = b.command_for_tick(m)
			m.step(cmds)
		hashes.append(m.state_hash())
		for b in bots:
			modes += int(b.mode_ticks[MatchBot.EVADE]) + int(b.mode_ticks[MatchBot.HUNT])
			assert_eq(b.arty_leaves + b.arty_hunts, 0)
	assert_eq(hashes[0], hashes[1], "the same match with and without the reactions")
	assert_eq(modes, 0, "no evade / hunt ticks")


func test_a_profile_without_the_arty_keys_is_inert() -> void:
	var d := _db.ai("match").duplicate(true)
	for k: String in ["arty_near_m", "arty_leave_m", "arty_avoid_radius_m", "arty_leave_max_s", "arty_avoid_s", "arty_keep_n", "arty_hunt_roles",
			"arty_hunt_max_s", "arty_hunt_arrive_m"]:
		(d["brain"] as Dictionary).erase(k)
	var p := MatchProfile.from_dict(d, "normal", 30)
	assert_true(p.valid)
	assert_eq(p.arty_near_m, 0.0, "no leave reaction")
	assert_true(p.arty_hunt_roles.is_empty(), "no hunting")
	var live := MatchProfile.from_dict(_db.ai("match"), "normal", 30)
	assert_gt(live.arty_near_m, 0.0)
	assert_eq(live.arty_hunt_roles, PackedStringArray(["light", "medium"]))
	assert_gt(live.arty_avoid_radius_m, live.arty_near_m)


func test_bots_never_deploy_carriers_of_the_deploy_ability() -> void:
	var setup := MatchSetup.new()
	setup.map_id = "lanes_01"
	setup.start = "hq"
	setup.match_rules = true
	setup.crew_xp = true
	setup.add_seat(0, "brummbaer")
	setup.add_seat(1, "m4_75")
	setup.add_seat(0, "pz4g", {"configuration": "howitzer_105"})
	setup.add_seat(1, "churchill")
	var m := Match.new(_db, setup, 3, true)
	assert_eq(m.errors, PackedStringArray(), "match setup")
	assert_eq(m.state.tanks[0].def.ability_e, "deploy", "the Brummbär carries Deploy")
	var bots: Array[MatchBot] = []
	for seat in m.state.tanks.size():
		bots.append(MatchBot.new(_db, m, seat, "normal"))
	var phases := 0
	for i in 1500:
		var cmds: Dictionary = {}
		for b in bots:
			cmds[b.seat_id] = b.command_for_tick(m)
		m.step(cmds)
		for t in m.state.tanks:
			if Abilities.deploy_phase(t) != "":
				phases += 1
	assert_eq(phases, 0, "no tank ever had a deploy status")
	for e in m.event_log:
		assert_false(e.type == &"revealed", "nobody fired a deployed shot")


func test_the_same_scripted_artillery_gives_the_same_state_hash() -> void:
	var hashes: Array[int] = []
	for run in 2:
		var r := _leave_world()
		var m: Match = r["m"]
		var bots: Array[MatchBot] = []
		bots.assign(r["bots"])
		_fire(m, bots, r["station"])
		_run(m, bots, 400)
		hashes.append(m.state_hash())
		assert_gt((r["b"] as MatchBot).arty_leaves, 0, "it left (the run is about the reaction)")
	assert_eq(hashes[0], hashes[1], "same data + commands: same hash")


# --- review round: priorities, busy hunters, re-picks, arrival, geometry, trimming, per-match state -------------------------

## Seat 1 (a bot) at its lane goal with a leave under way (forced: the priority tests are not about the shell).
func _evading_bot(at: Vector2 = Vector2(185, 0)) -> Dictionary:
	var r := _world(1, {0: "brummbaer"}, [1])
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	var b := bots[0]
	b._p.arty_hunt_roles = PackedStringArray()
	SimTestUtil.place(m, 1, at, 90.0)
	var me := m.state.tanks[1]
	_run(m, bots, 40)
	b._leave_from = me.pos + Vector2(5, 0)
	b._leave_goal = me.pos + Vector2(25, 0)
	b._leave_on = true
	b._leave_until = m.state.tick + 600
	return {"m": m, "bots": bots, "b": b, "me": me}


func test_recall_and_a_shop_visit_come_before_evade() -> void:
	var r := _evading_bot()
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	var b: MatchBot = r["b"]
	_run(m, bots, 12)
	assert_eq(b.mode, MatchBot.EVADE, "(control) the leave runs")
	(r["me"] as TankState).hp = int(0.2 * (r["me"] as TankState).max_hp)
	_run(m, bots, 12)
	assert_eq(b.mode, MatchBot.RECALL, "hurt: the recall comes first")
	# a spawn / shop visit on the way to the HQ (the trip drive)
	var r2 := _evading_bot()
	var m2: Match = r2["m"]
	var bots2: Array[MatchBot] = []
	bots2.assign(r2["bots"])
	(r2["b"] as MatchBot)._visit_on = true
	_run(m2, bots2, 12)
	assert_eq((r2["b"] as MatchBot).mode, MatchBot.TRIP, "a shop visit under way: the drive to the HQ comes first")
	# at the HQ with the shop in reach
	var r3 := _evading_bot()
	var m3: Match = r3["m"]
	SimTestUtil.place(m3, 1, Vector2(258, 0), 90.0)   # at the HQ: the shop is in reach
	assert_true(Shop.in_range(m3.state, m3.state.tanks[1]), "(the shop is in reach)")
	(r3["b"] as MatchBot)._leave_from = Vector2(250, 0)
	(r3["b"] as MatchBot)._leave_goal = Vector2(220, 0)
	(r3["b"] as MatchBot)._next_think = m3.state.tick
	var bots3: Array[MatchBot] = []
	bots3.assign(r3["bots"])
	(r3["b"] as MatchBot)._visit_on = true
	var shopped := false   # with nothing to buy the visit ends after a moment: the shop mode must have come first
	for i in 12:
		_step(m3, bots3)
		shopped = shopped or (r3["b"] as MatchBot).mode == MatchBot.SHOP
		if shopped:
			break
	assert_true(shopped, "in the shop: the shop visit comes first")


## Seat 3 (a bot, a light) hunting the gun 90 m away; returns `{m, bots, b, me}` with the hunt under way.
func _hunting_bot() -> Dictionary:
	var r := _world(2, {0: "brummbaer", 1: "churchill", 3: "stuart"}, [3])
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	_deploy(m, Vector2(60, 60), Vector2(-10, 60))
	SimTestUtil.place(m, 3, Vector2(150, 60), 270.0)
	bots[0]._next_think = m.state.tick
	_fire(m, bots, Vector2(-10, 60))
	_run(m, bots, 30)
	assert_eq(bots[0].mode, MatchBot.HUNT, "(control) the hunt is on")
	return {"m": m, "bots": bots, "b": bots[0], "me": m.state.tanks[3]}


func test_recall_and_a_shop_visit_come_before_the_hunt() -> void:
	var r := _hunting_bot()
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	(r["me"] as TankState).hp = int(0.2 * (r["me"] as TankState).max_hp)
	_run(m, bots, 12)
	assert_eq((r["b"] as MatchBot).mode, MatchBot.RECALL, "hurt: the recall comes first")
	var r2 := _hunting_bot()
	var bots2: Array[MatchBot] = []
	bots2.assign(r2["bots"])
	(r2["b"] as MatchBot)._visit_on = true
	_run(r2["m"], bots2, 12)
	assert_eq((r2["b"] as MatchBot).mode, MatchBot.TRIP, "a shop visit under way comes first")


func test_the_hunt_ends_on_arrival_within_the_arrive_distance_without_seeing_the_gun() -> void:
	var r := _hunting_bot()
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	var b: MatchBot = r["b"]
	var me: TankState = r["me"]
	# the gun packed up and left (nobody sees it, the reveal is over): the last seen position is all the bot has
	SimTestUtil.place(m, 0, Vector2(-280, 100), 0.0)
	m.state.tanks[0].revealed_until_tick = 0
	var ended := -1
	for i in b._p.arty_hunt_max_ticks:
		_step(m, bots)
		if b.mode != MatchBot.HUNT:
			ended = i
			break
	assert_gt(ended, 0, "the hunt ended")
	assert_lt(ended, b._p.arty_hunt_max_ticks - 100, "by arriving, not by the time limit")
	assert_lt(me.pos.distance_to(Vector2(60, 60)), b._p.arty_hunt_arrive_m + 6.0, "at the last seen position")
	_run(m, bots, 60)
	assert_ne(b.mode, MatchBot.HUNT)
	assert_eq(b.arty_hunts, 1, "and does not start again")


func test_a_new_reveal_picks_again_and_the_old_hunter_stops() -> void:
	var seats: Array[int] = [3, 5]
	var r := _hunt_world(seats)
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	var g: TankState = r["g"]
	var light := _bot(bots, 3)
	var medium := _bot(bots, 5)
	_run(m, bots, 20)
	assert_eq(light.mode, MatchBot.HUNT)
	# the medium is nearer now and the gun shoots again (a new stamp)
	SimTestUtil.place(m, 5, Vector2(115, 30), 270.0)
	SimTestUtil.place(m, 3, Vector2(170, 30), 270.0)
	g.revealed_until_tick = m.state.tick + 120
	_run(m, bots, 20)
	var hunters := 0
	for b in bots:
		if b.mode == MatchBot.HUNT:
			hunters += 1
	assert_eq(hunters, 1, "one hunter for the one gun")
	assert_eq(medium.mode, MatchBot.HUNT, "the nearer bot took over")
	assert_ne(light.mode, MatchBot.HUNT, "the old hunter stopped")
	assert_eq(ArtyHunts.of(m.state).chosen_gun(m.state, 3), -1)
	assert_eq(ArtyHunts.of(m.state).chosen_gun(m.state, 5), 0)


func test_a_busy_bot_is_not_picked_and_a_picked_hunter_that_turns_busy_hands_over() -> void:
	var seats: Array[int] = [3, 5]
	var busy_world := _hunt_world(seats, [3])   # the light is on a shop visit
	var m: Match = busy_world["m"]
	var bots: Array[MatchBot] = []
	bots.assign(busy_world["bots"])
	_run(m, bots, 20)
	assert_eq(ArtyHunts.of(m.state).chosen_gun(m.state, 3), -1, "the busy light is not the hunter")
	assert_eq(ArtyHunts.of(m.state).chosen_gun(m.state, 5), 0, "the medium is")
	assert_eq(_bot(bots, 5).mode, MatchBot.HUNT)
	# the picked one turns busy after the choice
	var r := _hunt_world(seats)
	var m2: Match = r["m"]
	var bots2: Array[MatchBot] = []
	bots2.assign(r["bots"])
	_run(m2, bots2, 20)
	assert_eq(_bot(bots2, 3).mode, MatchBot.HUNT)
	_bot(bots2, 3)._visit_on = true
	_run(m2, bots2, 20)
	assert_eq(_bot(bots2, 5).mode, MatchBot.HUNT, "the medium took the hunt over without waiting for the next shot")
	assert_ne(_bot(bots2, 3).mode, MatchBot.HUNT)
	assert_eq(ArtyHunts.of(m2.state).chosen_gun(m2.state, 3), -1)


func test_a_dead_gun_drops_out_of_the_hunts() -> void:
	var seats: Array[int] = [3]
	var r := _hunt_world(seats)
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	_run(m, bots, 20)
	var hunts := ArtyHunts.of(m.state)
	assert_eq(hunts.chosen_gun(m.state, 3), 0)
	var gun := m.state.tanks[0]
	gun.hp = 0
	gun.alive = false
	gun.respawn_tick = 1000000000
	hunts.refresh(m.state, BotViewCache.of(m.state), 1, PackedStringArray(["light"]), 0.3)
	assert_eq(hunts.chosen_gun(m.state, 3), -1, "its entry is gone")


func test_two_matches_in_one_process_keep_separate_hunts() -> void:
	var a := _world(1, {0: "brummbaer"}, [1])
	var b := _world(1, {0: "brummbaer"}, [])
	var ha := ArtyHunts.of((a["m"] as Match).state)
	var hb := ArtyHunts.of((b["m"] as Match).state)
	assert_ne(ha, hb)
	assert_true(ha.is_bot(1))
	assert_false(hb.is_bot(1), "the other match has no bot there")


func test_leave_goal_goes_back_along_the_lane_else_straight_away_else_back_along_the_lane_from_the_spot() -> void:
	var r := _world(1, {0: "brummbaer"}, [1])
	var b: MatchBot = (r["bots"] as Array)[0]
	var path := b._path
	var p := b._p
	var a := BotArty.new(p, 1)
	var me := path.pos_at(100.0)
	# a shell ahead of the bot: back along the lane (s - arty_leave_m, at its lateral offset)
	var ahead := path.pos_at(112.0)
	var back := a.leave_goal(me, ahead, path, b._lateral, p.stall_sample_m)
	assert_lt(back.distance_to(path.pos_offset(100.0 - p.arty_leave_m, b._lateral)), p.stall_sample_m + 0.1, "back along the lane")
	# a shell behind it on the lane: the lane point lies inside the circle: straight away from the impact
	var behind := path.pos_at(88.0)
	var away := a.leave_goal(me, behind, path, b._lateral, p.stall_sample_m)
	assert_almost_eq(away.distance_to(me), p.arty_leave_m, 0.001, "arty_leave_m")
	assert_gt(away.distance_to(behind), me.distance_to(behind), "farther from the impact")
	assert_almost_eq((away - me).normalized().dot((me - behind).normalized()), 1.0, 0.001, "straight away")
	# standing on the spot near home: back along the lane (past home)
	var home_me := path.pos_at(5.0)
	var spot := a.leave_goal(home_me, home_me, path, 0.0, p.stall_sample_m)
	assert_almost_eq(spot.distance_to(home_me), p.arty_leave_m, 0.001)
	assert_lt((spot - home_me).normalized().dot(path.dir_at(5.0)), -0.99, "toward home")


func test_the_leave_goal_stays_inside_the_map() -> void:
	var r := _world(1, {0: "brummbaer"}, [1])
	var m: Match = r["m"]
	var b: MatchBot = (r["bots"] as Array)[0]
	SimTestUtil.place(m, 1, Vector2(290, 0), 0.0)
	b._arty.last_impact = Vector2(255, 0)   # the lane point behind the bot lies within the circle: straight away = out of the map
	b._arm_leave(m.state, m.state.tanks[1], m.state.tick)
	assert_lt(b._leave_goal.x, m.state.map.bounds_max.x, "inside the bounds")
	assert_almost_eq(b._leave_goal.x, m.state.map.bounds_max.x - b._p.goal_arrive_m, 0.001, "clamped to the edge (less the arrive distance)")


func test_the_tracker_keeps_only_the_newest_impacts_and_only_enemy_ground_aimed_shells() -> void:
	var r := _leave_world()
	var m: Match = r["m"]
	var b: MatchBot = r["b"]
	var a := BotArty.new(b._p, 1)
	var me_pos := Vector2(185, 0)
	var deployed_gun: GunDef = m.state.tanks[0].def.gun
	var mobile_gun: GunDef = m.state.tanks[1].def.gun
	assert_true(deployed_gun.is_ground_aimed())
	assert_false(mobile_gun.is_ground_aimed())
	var shell := func(id: int, owner: int, gun: GunDef, pos: Vector2) -> ShellState:
		var s := ShellState.new()
		s.id = id
		s.owner = owner
		s.gun = gun
		s.pos = pos
		return s
	m.state.shells.clear()
	# a mobile shell and an own-team shell are not tracked: their end is no impact
	m.state.shells.append(shell.call(900, 0, mobile_gun, me_pos))
	m.state.shells.append(shell.call(901, 1, deployed_gun, me_pos))
	a.scan(m.state, me_pos, 100)
	m.state.shells.clear()
	assert_eq(a.scan(m.state, me_pos, 101), 0, "nothing landed that counts")
	var keep := b._p.arty_keep_n
	for k in keep + 2:
		var at := me_pos + Vector2(float(k), 0.0)
		m.state.shells.append(shell.call(k, 0, deployed_gun, at))
		a.scan(m.state, me_pos, 200 + 2 * k)
		m.state.shells.clear()
		assert_eq(a.scan(m.state, me_pos, 201 + 2 * k), 1, "impact %d near the bot" % k)
		assert_eq(a.last_impact, at, "the newest")
	assert_eq(a._imp_pos.size(), keep, "only the newest %d are kept" % keep)
	assert_eq(a._imp_pos[0], me_pos + Vector2(float(keep + 1), 0.0), "newest first")
	assert_eq(a.impacts_near, keep + 2, "(all counted)")
	# a shell that ends beyond arty_near_m is no impact
	m.state.shells.append(shell.call(77, 0, deployed_gun, me_pos + Vector2(b._p.arty_near_m + 5.0, 0.0)))
	a.scan(m.state, me_pos, 300)
	m.state.shells.clear()
	assert_eq(a.scan(m.state, me_pos, 301), 0, "too far")



# --- the validator ----------------------------------------------------------------------------------------------------

func test_the_validator_checks_the_arty_keys() -> void:
	var bare := func(files: Dictionary) -> void:   # the snapshot's brain without any arty key
		var br: Dictionary = files["ai/match.json"]["brain"]
		for k: String in br.keys():
			if k.begins_with("arty_"):
				br.erase(k)
	var none := EconomyTestUtil.snapshot_edited_load(bare)
	assert_eq(none["errors"], PackedStringArray(), "without the arty keys the data validates (they are optional)")
	var partial := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		bare.call(files)
		files["ai/match.json"]["brain"]["arty_near_m"] = 12)
	assert_true(_has(partial["errors"], "come all together"), str(partial["errors"]))
	var all := func(files: Dictionary) -> void:
		var br: Dictionary = files["ai/match.json"]["brain"]
		br["arty_near_m"] = 12
		br["arty_leave_m"] = 25
		br["arty_avoid_radius_m"] = 20
		br["arty_leave_max_s"] = 6
		br["arty_avoid_s"] = 20
		br["arty_keep_n"] = 3
		br["arty_hunt_roles"] = ["light"]
		br["arty_hunt_max_s"] = 45
		br["arty_hunt_arrive_m"] = 8
	var ok := EconomyTestUtil.snapshot_edited_load(all)
	assert_eq(ok["errors"], PackedStringArray(), "all keys: valid")
	var tight := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		all.call(files)
		files["ai/match.json"]["brain"]["arty_avoid_radius_m"] = 12)
	assert_true(_has(tight["errors"], "must be above arty_near_m"), str(tight["errors"]))
	var role := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		all.call(files)
		files["ai/match.json"]["brain"]["arty_hunt_roles"] = ["pilot"])
	assert_true(_has(role["errors"], "unknown role"), str(role["errors"]))


func _has(errors: PackedStringArray, needle: String) -> bool:
	for e in errors:
		if e.contains(needle):
			return true
	return false

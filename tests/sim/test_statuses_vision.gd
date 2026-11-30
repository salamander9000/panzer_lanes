extends GutTest
## Statuses that change sight (data/abilities.json `statuses`): blinded (Vision Port Shot on a pen / partial front hit,
## duration, personal mask, immunity, status_resisted), smoke (blocks lines both ways, same-cloud allowance, shells pass),
## ambushed (sight cap) and Observe's range bonus. Fixture: 4 seats `t_med` (team 0: tanks 0, 1) vs `t_heavy` (team 1: tanks
## 2, 3) on `m_test`, sight range 100 m; blinded 3 s = 90 ticks, blind sight 20 m, immunity 6 s = 180 ticks, smoke inside
## sight 6 m, ambush cap 60 m. Heading 0 = -z.


func after_each() -> void:
	SimTestUtil.cleanup()


func _opts() -> Dictionary:
	return {"map_mut": func(m: Dictionary) -> void:
		m["starts"]["a"] = [
			{"team": 0, "pos": [0, 50], "heading_deg": 0}, {"team": 0, "pos": [20, 50], "heading_deg": 0},
			{"team": 1, "pos": [0, -50], "heading_deg": 180}, {"team": 1, "pos": [20, -50], "heading_deg": 180},
		]}


## Tanks 0, 1 (team 0) and 2, 3 (team 1) parked far apart; tests place what they need.
func _m(seats: Array = [[0, "t_med"], [0, "t_med"], [1, "t_heavy"], [1, "t_heavy"]]) -> Match:
	var m := SimTestUtil.new_match(_opts(), seats)
	assert_eq(m.errors.size(), 0, str(m.errors))
	SimTestUtil.place(m, 0, Vector2(-90, 90), 0.0)
	SimTestUtil.place(m, 1, Vector2(90, 90), 0.0)
	SimTestUtil.place(m, 2, Vector2(-90, -90), 180.0)
	SimTestUtil.place(m, 3, Vector2(90, -90), 180.0)
	for t in m.state.tanks:
		t.hp = 100000
		t.max_hp = 100000
	return m


func _run(m: Match, ticks: int) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for i in ticks:
		out.append_array(m.step({}))
	return out


func _blind(m: Match, id: int, at_tick_offset: int = 0) -> void:
	m.state.tanks[id].statuses.append(StatusState.make("blinded", m.state.tick, m.state.tick + 90 + at_tick_offset, 2, "vision_port_shot"))


## One flat shell of tank [param owner] fired at tank [param target] from [param approach_deg] off its front (0 = head on,
## 90 = its right side), 5 m from its centre, at [param height]; steps one tick and returns the events.
func _hit(m: Match, owner: int, target: int, approach_deg: float = 0.0, height: float = 1.0,
		prep: String = "vision_port_shot") -> Array[SimEvent]:
	var t := m.state.tanks[target]
	var approach := SimMath.dir(t.heading + deg_to_rad(approach_deg))
	var s := ShellState.make(owner, t.pos + approach * 5.0, height, -approach, 300.0)
	s.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	s.prep = prep
	m.state.shells.append(s)
	return m.step({})


func _blinded_applied(events: Array[SimEvent]) -> Array[SimEvent]:
	return SimTestUtil.of_type(events, &"status_applied").filter(func(e: SimEvent) -> bool: return e.data["status"] == "blinded")


# --- blinding --------------------------------------------------------------------------------------------------

func test_a_prepared_front_penetration_blinds_for_three_seconds() -> void:
	var m := _m()
	_run(m, 5)
	var ev := _hit(m, 2, 0)
	var hit := SimTestUtil.of_type(ev, &"shell_hit")[0]
	assert_eq(hit.data["face"], "front")
	assert_eq(hit.data["result"], "pen")
	var applied := _blinded_applied(ev)
	assert_eq(applied.size(), 1)
	assert_eq(applied[0].data["tank"], 0)
	assert_eq(applied[0].data["source"], 2)
	assert_eq(applied[0].data["end_tick"], 5 + 1 + 90, "applied in step 6 of tick 5: the 90 ticks are 6..95")
	assert_true(Abilities.is_blinded(m.state.tanks[0]))
	var blind_ticks := 0   # observable states: after the steps of ticks 5 .. 94 = 90 of them
	var rest: Array[SimEvent] = []
	for i in 91:
		rest.append_array(m.step({}))
		blind_ticks += 1 if Abilities.is_blinded(m.state.tanks[0]) else 0
	assert_eq(blind_ticks + 1, 90, "blinded after the steps of ticks 5..94 (tick 5 itself counts)")
	var ended := SimTestUtil.of_type(rest, &"status_ended")
	assert_eq(ended.size(), 1)
	assert_eq(ended[0].data["reason"], "expired")
	assert_eq(ended[0].tick, 5 + 90, "it ends at the status step of tick T + D")
	assert_false(Abilities.is_blinded(m.state.tanks[0]))


func test_a_front_partial_and_a_turret_front_hit_blind_too() -> void:
	var p := _m()
	p.state.tanks[2].def.gun.pen_mult = 0.6
	var ev := _hit(p, 2, 0)
	assert_eq(SimTestUtil.of_type(ev, &"shell_hit")[0].data["result"], "partial")
	assert_eq(_blinded_applied(ev).size(), 1, "partial front hit")
	var t := _m()
	var tev := _hit(t, 2, 0, 0.0, 1.8)
	assert_eq(SimTestUtil.of_type(tev, &"shell_hit")[0].data["part"], "turret")
	assert_eq(_blinded_applied(tev).size(), 1, "turret front hit")


func test_no_blind_on_side_rear_chip_unprepared_or_ricochet() -> void:
	var side := _m()
	var ev := _hit(side, 2, 0, 90.0)
	assert_eq(SimTestUtil.of_type(ev, &"shell_hit")[0].data["face"], "side")
	assert_eq(_blinded_applied(ev).size(), 0, "side")
	var rear := _m()
	ev = _hit(rear, 2, 0, 180.0)
	assert_eq(SimTestUtil.of_type(ev, &"shell_hit")[0].data["face"], "rear")
	assert_eq(_blinded_applied(ev).size(), 0, "rear")
	var chip := _m()
	chip.state.tanks[2].def.gun.pen_mult = 0.25   # r below the last curve point (0.7)
	ev = _hit(chip, 2, 0)
	assert_eq(SimTestUtil.of_type(ev, &"shell_hit")[0].data["result"], "chip")
	assert_eq(_blinded_applied(ev).size(), 0, "chip")
	var plain := _m()
	ev = _hit(plain, 2, 0, 0.0, 1.0, "")
	assert_eq(_blinded_applied(plain.step({})).size() + _blinded_applied(ev).size(), 0, "a plain shell")
	# a ricochet on a front face (rule level: such a hit is geometrically rare in the fixture)
	var ric := _m()
	var shell := ShellState.make(2, Vector2.ZERO, 1.0, Vector2(0, -1), 300.0)
	shell.prep = "vision_port_shot"
	var events: Array[SimEvent] = []
	Abilities.after_hit(ric.state, ric.state.tanks[2], ric.state.tanks[0], shell, "ricochet", "front", 0, true, events)
	assert_eq(events.size(), 0)
	Abilities.after_hit(ric.state, ric.state.tanks[2], ric.state.tanks[0], shell, "pen", "front", 10, true, events)
	assert_eq(events.size(), 1, "the same call with a pen blinds")


func test_a_killing_hit_does_not_blind_and_death_clears_blindness() -> void:
	var m := _m()
	m.state.tanks[0].hp = 1
	var ev := _hit(m, 2, 0)
	assert_false(m.state.tanks[0].alive)
	assert_eq(_blinded_applied(ev).size(), 0)
	_blind(m, 1)
	m.state.tanks[1].hp = 1
	var kill := _hit(m, 2, 1, 90.0)
	assert_false(m.state.tanks[1].alive)
	assert_eq(SimTestUtil.of_type(kill, &"status_ended")[0].data["reason"], "death")
	assert_false(m.state.tanks[1].immune_until.has("blinded"), "no immunity from a death")


func test_blind_immunity_active_and_recovery_rules() -> void:
	var m := _m()
	_hit(m, 2, 0)   # tick 0: blinded until tick 91, expires in tick 90
	assert_true(Abilities.is_blinded(m.state.tanks[0]))
	_run(m, 49)   # now tick 50
	var again := _hit(m, 3, 0)   # tick 50: blinded already
	var res := SimTestUtil.of_type(again, &"status_resisted")
	assert_eq(res.size(), 1)
	assert_eq(res[0].data["reason"], "active")
	assert_eq(res[0].data["status"], "blinded")
	assert_eq(Abilities.status(m.state.tanks[0], "blinded").end_tick, 91, "no refresh")
	_run(m, 40)   # ticks 51..90
	assert_false(Abilities.is_blinded(m.state.tanks[0]))
	assert_eq(m.state.tanks[0].immune_until["blinded"], 91 + 180, "immunity starts when it ends")
	_run(m, 179)   # now tick 270
	assert_eq(m.state.tick, 270)
	var imm := _hit(m, 2, 0)
	assert_eq(SimTestUtil.of_type(imm, &"status_resisted")[0].data["reason"], "immune")
	assert_eq(_blinded_applied(imm).size(), 0)
	assert_eq(m.state.tick, 271)
	var ok := _hit(m, 2, 0)   # tick 271: immunity is over
	assert_eq(_blinded_applied(ok).size(), 1, "blinded again")


# --- sight under blindness -------------------------------------------------------------------------------------

func test_a_blinded_tank_sees_only_within_the_blind_range() -> void:
	var m := _m()
	SimTestUtil.place(m, 0, Vector2(0, 0), 0.0)
	SimTestUtil.place(m, 2, Vector2(0, -20), 180.0)
	assert_true(Vision.can_see(m.state, 0, 2))
	_blind(m, 0)
	assert_true(Vision.can_see(m.state, 0, 2), "20 m exactly: <=")
	SimTestUtil.place(m, 2, Vector2(0, -20.5), 180.0)
	assert_false(Vision.can_see(m.state, 0, 2), "20.5 m")
	assert_true(Vision.can_see(m.state, 2, 0), "the enemy still sees the blinded tank (its own range)")
	m.state.tanks[0].statuses.clear()
	assert_true(Vision.can_see(m.state, 0, 2), "recovered")


func test_blindness_is_personal_the_teammate_and_the_team_view_are_not_blinded() -> void:
	var m := _m()
	SimTestUtil.place(m, 0, Vector2(0, 0), 0.0)
	SimTestUtil.place(m, 1, Vector2(10, 0), 0.0)
	SimTestUtil.place(m, 2, Vector2(0, -60), 180.0)   # a far enemy both see
	SimTestUtil.place(m, 3, Vector2(8, -12), 180.0)   # a near one (inside 20 m of tank 0)
	assert_eq(Vision.visible_enemies_for(m.state, 0), [2, 3] as Array[int])
	_blind(m, 0)
	assert_eq(Vision.visible_enemies_for(m.state, 0), [3] as Array[int], "the blinded player loses the far enemy")
	assert_eq(Vision.visible_enemies_for(m.state, 1), [2, 3] as Array[int], "the teammate keeps its view")
	assert_eq(Vision.team_visible_enemies(m.state, 0), [2, 3] as Array[int], "the team union is unchanged")
	assert_false(Vision.can_see(m.state, 0, 2), "tank 0 itself does not see it")
	assert_true(Vision.can_see(m.state, 1, 2), "tank 1 does")
	assert_eq(Vision.visible_enemies(m.state, 0), [3] as Array[int], "the single-viewer query follows the viewer's own sight")
	# a dead blinded viewer gets the team union (spectating)
	m.state.tanks[0].alive = false
	assert_eq(Vision.visible_enemies_for(m.state, 0), [2, 3] as Array[int])


func test_a_blinded_lone_spotter_stops_spotting_far_enemies_for_the_team() -> void:
	var m := _m()
	SimTestUtil.place(m, 0, Vector2(0, 0), 0.0)
	m.state.tanks[1].alive = false
	SimTestUtil.place(m, 2, Vector2(0, -60), 180.0)
	assert_eq(Vision.team_visible_enemies(m.state, 0), [2] as Array[int])
	_blind(m, 0)
	assert_eq(Vision.team_visible_enemies(m.state, 0), [] as Array[int], "the only spotter is blinded")
	assert_false(Vision.team_sees_point(m.state, 0, Vector2(0, -60)))
	assert_true(Vision.team_sees_point(m.state, 0, Vector2(0, -19)))


func test_observe_cannot_lift_a_blinded_tank_above_the_blind_range() -> void:
	var m := _m()
	SimTestUtil.place(m, 0, Vector2(0, 0), 0.0)
	SimTestUtil.place(m, 2, Vector2(0, -60), 180.0)
	m.state.tanks[0].statuses.append(StatusState.make("observe", 0, 240, 0, "observe"))
	assert_true(Vision.can_see(m.state, 0, 2), "100 + 25")
	_blind(m, 0)
	assert_false(Vision.can_see(m.state, 0, 2))


# --- smoke -----------------------------------------------------------------------------------------------------

func _smoke(m: Match, pos: Vector2, radius: float, form: int = 0, end: int = 1000) -> void:
	var s := SmokeArea.make(m.state.next_smoke_id, 0, 0, pos, radius, form, end)
	m.state.next_smoke_id += 1
	m.state.smokes.append(s)


func test_smoke_blocks_sight_in_both_directions_and_only_while_formed() -> void:
	var m := _m()
	SimTestUtil.place(m, 0, Vector2(0, 0), 0.0)
	SimTestUtil.place(m, 2, Vector2(0, -50), 180.0)
	assert_true(Vision.can_see(m.state, 0, 2))
	_smoke(m, Vector2(0, -25), 5.0, 3, 20)
	assert_true(Vision.can_see(m.state, 0, 2), "not formed yet (tick 0, forms in 3)")
	_run(m, 3)
	assert_false(Vision.can_see(m.state, 0, 2), "formed: blocked")
	assert_false(Vision.can_see(m.state, 2, 0), "and the other way round")
	assert_eq(Vision.visible_enemies_for(m.state, 0), [] as Array[int])
	assert_false(Vision.team_sees_point(m.state, 0, Vector2(0, -50)), "a point behind the cloud")
	assert_true(Vision.team_sees_point(m.state, 0, Vector2(0, -15)), "a point in front of it")
	_run(m, 17)   # tick 20: gone
	assert_eq(m.state.smokes.size(), 0)
	assert_true(Vision.can_see(m.state, 0, 2), "the cloud has ended")


func test_smoke_off_the_line_does_not_block_and_shells_pass_through() -> void:
	var m := _m()
	SimTestUtil.place(m, 0, Vector2(0, 0), 0.0)
	SimTestUtil.place(m, 2, Vector2(0, -50), 180.0)
	_smoke(m, Vector2(20, -25), 5.0)
	assert_true(Vision.can_see(m.state, 0, 2), "a cloud beside the line")
	_smoke(m, Vector2(0, -25), 5.0)
	assert_false(Vision.can_see(m.state, 0, 2))
	var s := ShellState.make(0, Vector2(0, -30), 1.0, Vector2(0, -1), 300.0)
	s.id = 0
	m.state.next_shell_id = 1
	m.state.shells.append(s)
	var ev := _run(m, 3)
	assert_eq(SimTestUtil.of_type(ev, &"shell_hit").size(), 1, "a shell flies through the smoke")


func test_two_tanks_in_the_same_cloud_see_each_other_only_within_the_inside_range() -> void:
	var near := _m()
	SimTestUtil.place(near, 0, Vector2(0, 0), 0.0)
	SimTestUtil.place(near, 2, Vector2(0, -5), 180.0)
	_smoke(near, Vector2(0, -2.5), 20.0)
	assert_true(Vision.can_see(near.state, 0, 2), "5 m apart inside one cloud")
	assert_true(Vision.can_see(near.state, 2, 0))
	var far := _m()
	SimTestUtil.place(far, 0, Vector2(0, 0), 0.0)
	SimTestUtil.place(far, 2, Vector2(0, -12), 180.0)
	_smoke(far, Vector2(0, -6), 20.0)
	assert_false(Vision.can_see(far.state, 0, 2), "12 m apart in one cloud: beyond the 6 m allowance")
	assert_false(Vision.can_see(far.state, 2, 0), "symmetric")
	var one_in := _m()
	SimTestUtil.place(one_in, 0, Vector2(0, 0), 0.0)
	SimTestUtil.place(one_in, 2, Vector2(0, -12), 180.0)
	_smoke(one_in, Vector2(0, 0), 5.0)
	assert_false(Vision.can_see(one_in.state, 0, 2), "one inside, one outside: blocked")
	assert_false(Vision.can_see(one_in.state, 2, 0))


# --- ambush ----------------------------------------------------------------------------------------------------

func test_an_ambushing_tank_is_seen_only_within_the_sight_cap() -> void:
	var m := _m()
	SimTestUtil.place(m, 0, Vector2(0, 0), 0.0)
	SimTestUtil.place(m, 2, Vector2(0, -80), 180.0)
	m.state.tanks[2].statuses.append(StatusState.make("ambush", 0, 100, 2, "ambush", 0, "arming"))
	assert_true(Vision.can_see(m.state, 0, 2), "arming: not hidden yet")
	m.state.tanks[2].statuses[0].phase = "active"
	assert_false(Vision.can_see(m.state, 0, 2), "80 m: beyond the 60 m cap")
	assert_true(Vision.can_see(m.state, 2, 0), "the ambusher itself sees normally")
	SimTestUtil.place(m, 2, Vector2(0, -60), 180.0)
	assert_true(Vision.can_see(m.state, 0, 2), "exactly 60 m: seen")
	SimTestUtil.place(m, 2, Vector2(0, -60.5), 180.0)
	assert_false(Vision.can_see(m.state, 0, 2), "60.5 m")
	assert_eq(Vision.visible_enemies_for(m.state, 0), [] as Array[int])
	assert_eq(Vision.team_visible_enemies(m.state, 0), [] as Array[int])
	# the cap also works when the viewer's own range is shorter than the cap
	m.state.tanks[0].def.vision_m = 40.0
	SimTestUtil.place(m, 2, Vector2(0, -50), 180.0)
	assert_false(Vision.can_see(m.state, 0, 2), "min(40, 60)")


func test_ambush_through_the_real_match_hides_the_tank_until_it_fires() -> void:
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.add_seat(0, "t_med")
	setup.add_seat(1, "t_heavy")
	var m := Match.new(SimTestUtil.new_db({"tank_mut": func(id: String, d: Dictionary) -> void:
		if id == "t_heavy":
			d["role"] = "td"}), setup, 3)
	SimTestUtil.place(m, 0, Vector2(0, 40), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -40), 180.0)   # 80 m apart
	assert_true(Vision.can_see(m.state, 0, 1))
	var use := TankCommand.make()
	use.ability = "Q"
	m.step({1: use})
	for i in 70:
		m.step({})
	assert_true(Abilities.is_ambushed(m.state.tanks[1]))
	assert_false(Vision.can_see(m.state, 0, 1), "hidden at 80 m")
	assert_true(Vision.can_see(m.state, 1, 0))
	m.step({1: TankCommand.make(0.0, 0.0, m.state.tanks[0].pos, true)})
	assert_false(Abilities.is_ambushed(m.state.tanks[1]))
	assert_true(Vision.can_see(m.state, 0, 1), "seen again after firing")

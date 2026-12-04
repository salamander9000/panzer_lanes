extends GutTest
## Tank XP (progression overhaul 1b-1d, part A; sim/economy/tank_xp.gd): each owned family has its own XP, earned by the active
## family from the crew XP events and amounts (crew.json `xp`), independent of `crew_xp` and the crew level cap, only when the data
## has XP costs (`EconomyRules.tank_xp_on`), kept on a tank switch, lost on a sale, hashed.
##
## Runs on the frozen data SNAPSHOT edited to a "tree" data set: `pz2` gets XP entries (so `tank_xp_on` is true), no tier timers.
## Crew amounts of the snapshot: damage 10 per 100 HP, kill 50, assist 25 (window 10 s = 300 ticks), wave kill 5, depot capture 40.

var _db: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.tree_db()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _match(db: DataDB = _db, seats: Array = [[0, "pz2"], [1, "stuart"]]) -> Match:
	return EconomyTestUtil.new_match(db, seats, 1, true)


func _xp_events(events: Array[SimEvent]) -> Array[SimEvent]:
	return EconomyTestUtil.of(events, &"tank_xp")


func _kill_unit(m: Match, u: UnitState, killer: int) -> Array[SimEvent]:
	var events: Array[SimEvent] = []
	Units.destroy(m.state, u, killer, -1 if killer >= 0 else 99, u.pos, events)
	Economy.after_shell_phase(m.state, events, 0)
	return events


# --- the switch --------------------------------------------------------------------------------------------------

func test_the_switch_is_on_when_a_tank_file_carries_an_xp_cost() -> void:
	assert_true(_match().state.economy.tank_xp_on, "pz2 has XP entries")


## The snapshot without any tank XP cost (no hull steps, no rounds, no `xp` / `fee`), so that `EconomyRules.tank_xp_on` is false until a test puts
## an XP cost back in exactly one place. The validator rejects such data (every non-stock entry needs `xp` + `fee`): the test loads it with
## `snapshot_edited_load` and does not look at the errors, because it only tests the compat gate `EconomyRules.tank_xp_on` (data without any XP).
func _no_xp(files: Dictionary) -> void:
	for rel: String in files:
		if not rel.begins_with("tanks/"):
			continue
		var tank: Dictionary = files[rel]
		tank.erase("hulls")
		for c: Dictionary in tank.get("configurations", []):
			c.erase("xp")
			c.erase("fee")
			for e: Dictionary in c.get("guns", []):
				e.erase("xp")
				e.erase("fee")
				e.erase("ammo")


func test_each_xp_place_switches_it_on() -> void:
	var rules := func(place: String) -> EconomyRules:
		var db: DataDB = EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
			_no_xp(files)
			var d: Dictionary = files["tanks/allies/stuart.json"]
			match place:
				"hull":
					d["hulls"] = [{"id": "h1", "name": "H1", "tag": "real"}, {"id": "h2", "name": "H2", "tag": "real", "xp": 10, "fee": 5}]
				"config":
					(d["configurations"][1] as Dictionary).merge({"xp": 10, "fee": 5})
				"gun":
					(d["configurations"][0]["guns"] as Array).append({"gun": "m2hb_twin", "xp": 10, "fee": 5})
				"round":
					(d["configurations"][0]["guns"][0] as Dictionary)["ammo"] = [{"id": "apc", "xp": 10, "fee": 5}]
		)["db"]
		return EconomyRules.from_db(db, 30)
	assert_false(rules.call("none").tank_xp_on, "no XP cost anywhere")
	for place in ["hull", "config", "gun", "round"]:
		assert_true(rules.call(place).tank_xp_on, place)


# --- awards ------------------------------------------------------------------------------------------------------

func test_damage_xp_is_per_100_hp_removed_enemies_only() -> void:
	var m := _match()
	var shooter := m.state.tanks[0]
	var victim := m.state.tanks[1]
	var events: Array[SimEvent] = []
	Crew.on_damage(m.state, shooter, victim, 50, 50, events)
	var x := _xp_events(events)
	assert_eq(x.size(), 1)
	assert_eq(x[0].data, {"tank": 0, "family": "pz2", "amount": 5.0, "reason": "damage", "xp": 5.0})
	assert_eq(shooter.econ.family("pz2").xp, 5.0)
	Crew.on_damage(m.state, shooter, victim, 30, 20, events)   # only 20 HP were left to remove
	assert_almost_eq(shooter.econ.family("pz2").xp, 7.0, 0.0001)
	var n := events.size()
	Crew.on_damage(m.state, shooter, victim, 30, 0, events)   # a hit on a tank already at 0 HP: nothing removed
	Crew.on_damage(m.state, shooter, victim, 0, 0, events)   # a bounce
	var mate := EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(0, 0))
	Crew.on_damage(m.state, shooter, mate, 50, 50, events)   # friendly fire
	assert_eq(events.size(), n, "no award")
	assert_eq(victim.econ.family("stuart").xp, 0.0, "the victim earns nothing")


func test_kill_xp_and_assist_xp_within_the_crew_window() -> void:
	var m := _match()
	var a := EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(0, 0))   # tank 2: exactly at the window
	var b := EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(0, 0))   # tank 3: one tick too late
	m.state.tick = 2000
	var victim := m.state.tanks[1]
	victim.econ.damagers = {0: 1990, a.id: 2000 - 300, b.id: 2000 - 301}
	victim.crew.damagers = {}   # the economy record is the one that counts, not the crew record
	var events: Array[SimEvent] = []
	Crew.on_kill(m.state, m.state.tanks[0], victim, events)
	var x := _xp_events(events)
	assert_eq(x.size(), 2, "kill + one assist")
	assert_eq(x[0].data["reason"], "kill")
	assert_eq(x[0].data["tank"], 0)
	assert_eq(x[0].data["amount"], 50.0)
	assert_eq(x[1].data["reason"], "assist")
	assert_eq(x[1].data["tank"], a.id)
	assert_eq(x[1].data["amount"], 25.0)
	assert_eq(b.econ.family("pz2").xp, 0.0)
	assert_eq(m.state.tanks[0].econ.family("pz2").xp, 50.0, "the killer is no assistant")


func test_assists_in_tank_id_order_and_team_kills_award_nothing() -> void:
	var m := _match()
	var a := EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(0, 0))
	var b := EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(0, 0))
	m.state.tick = 1000
	var victim := m.state.tanks[1]
	victim.econ.damagers = {b.id: 995, a.id: 990}
	var events: Array[SimEvent] = []
	Crew.on_kill(m.state, m.state.tanks[0], victim, events)
	var who: Array = []
	for e in _xp_events(events):
		who.append(int(e.data["tank"]))
	assert_eq(who, [0, a.id, b.id], "kill, then the assists in id order")
	var mate := EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(0, 0))
	var n := events.size()
	Crew.on_kill(m.state, m.state.tanks[0], mate, events)   # a team kill
	assert_eq(events.size(), n)


func test_wave_kill_and_depot_capture_xp() -> void:
	var m := _match()
	var u := EconomyTestUtil.add_unit(m, "m3_halftrack", 1, Vector2(0, 0))
	var wave := _xp_events(_kill_unit(m, u, 0))
	assert_eq(wave.size(), 1)
	assert_eq(wave[0].data["reason"], "wave_kill")
	assert_eq(wave[0].data["amount"], 5.0)
	var u2 := EconomyTestUtil.add_unit(m, "m3_halftrack", 1, Vector2(0, 0))
	assert_eq(_xp_events(_kill_unit(m, u2, -1)).size(), 0, "killed by a unit: nobody")
	var buddy := EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(0, 0))
	var depot := m.state.depot("depot_e")
	SimTestUtil.place(m, 0, depot.pos + Vector2(5, 0), 90.0)
	SimTestUtil.place(m, 1, Vector2(250, 100), 0.0)
	SimTestUtil.place(m, buddy.id, depot.pos + Vector2(-5, 3), 90.0)
	depot.progress = 0.99999
	var who: Array = []
	for e in _xp_events(EconomyTestUtil.run(m, 20)):
		if e.data["reason"] == "depot_capture":
			who.append(int(e.data["tank"]))
			assert_eq(e.data["amount"], 40.0)
	assert_eq(who, [0, buddy.id])
	assert_eq(m.state.tanks[0].econ.family("pz2").xp, 45.0, "5 + 40")


func test_a_real_kill_earns_damage_kill_and_assist_xp_in_the_shell_phase() -> void:
	var m := _match(_db, [[0, "pz4g"], [1, "stuart"]])
	var buddy := EconomyTestUtil.add_tank(m, 0, "pz2", Vector2(-200, 100))
	SimTestUtil.place(m, 0, Vector2(-20, 0), 90.0)
	SimTestUtil.place(m, 1, Vector2(20, 0), 90.0)   # its rear faces the shooter
	m.state.tanks[1].hp = 1
	m.state.tick = 100
	m.state.tanks[1].econ.damagers = {buddy.id: 95}   # the economy record Economy.on_hit fills; Crew.on_kill must still see it
	var cmd := TankCommand.make(0.0, 0.0, Vector2(20, 0), true)
	var events: Array[SimEvent] = []
	for i in 150:
		events.append_array(m.step({0: cmd}))
		if not m.state.tanks[1].alive:
			break
	assert_false(m.state.tanks[1].alive, "the stuart was destroyed")
	var reasons: Array = []
	for e in _xp_events(events):
		reasons.append("%s:%d" % [e.data["reason"], int(e.data["tank"])])
	assert_eq(reasons, ["damage:0", "kill:0", "assist:%d" % buddy.id])
	assert_almost_eq(m.state.tanks[0].econ.family("pz4g").xp, 50.1, 0.0001, "1 HP = 0.1 XP, plus 50")
	assert_eq(buddy.econ.family("pz2").xp, 25.0)


# --- independent of crew XP --------------------------------------------------------------------------------------

func test_tank_xp_is_earned_with_crew_xp_off() -> void:
	var m := _match()
	m.state.crew_xp = false
	var shooter := m.state.tanks[0]
	var events: Array[SimEvent] = []
	Crew.on_damage(m.state, shooter, m.state.tanks[1], 100, 100, events)
	Crew.on_kill(m.state, shooter, m.state.tanks[1], events)
	assert_eq(EconomyTestUtil.of(events, &"crew_xp").size(), 0)
	assert_eq(_xp_events(events).size(), 2)
	assert_eq(shooter.econ.family("pz2").xp, 60.0)
	assert_eq(shooter.crew.xp, 0.0)


func test_tank_xp_is_earned_at_the_crew_level_cap_and_never_touches_crew_xp() -> void:
	var m := _match()
	var shooter := m.state.tanks[0]
	var u := EconomyTestUtil.add_unit(m, "m3_halftrack", 1, Vector2(0, 0))
	var before := shooter.crew.xp
	var events := _kill_unit(m, u, 0)
	assert_eq(EconomyTestUtil.of(events, &"crew_xp").size(), 1, "below the cap both are paid")
	assert_eq(shooter.crew.xp, before + 5.0)
	assert_eq(shooter.econ.family("pz2").xp, 5.0)
	shooter.crew.level = m.state.crew_rules.max_level
	var u2 := EconomyTestUtil.add_unit(m, "m3_halftrack", 1, Vector2(0, 0))
	var events2 := _kill_unit(m, u2, 0)
	assert_eq(EconomyTestUtil.of(events2, &"crew_xp").size(), 0, "at the cap: no crew XP")
	assert_eq(_xp_events(events2).size(), 1)
	assert_eq(shooter.econ.family("pz2").xp, 10.0)
	assert_eq(shooter.crew.xp, before + 5.0, "the crew pool did not move")


func test_with_the_switch_off_no_tank_xp_is_earned_and_no_event_sent() -> void:
	var m := _match()
	m.state.economy.tank_xp_on = false   # data without any XP cost (tests/unit/test_economy_rules_tree: the derived switch)
	var shooter := m.state.tanks[0]
	var events: Array[SimEvent] = []
	Crew.on_damage(m.state, shooter, m.state.tanks[1], 100, 100, events)
	Crew.on_kill(m.state, shooter, m.state.tanks[1], events)
	var u := EconomyTestUtil.add_unit(m, "m3_halftrack", 1, Vector2(0, 0))
	events.append_array(_kill_unit(m, u, 0))
	assert_eq(_xp_events(events).size(), 0)
	assert_eq(shooter.econ.family("pz2").xp, 0.0)
	assert_eq(EconomyTestUtil.of(events, &"crew_xp").size(), 3, "crew XP as before")


func test_no_award_without_an_economy() -> void:
	var m := SimTestUtil.new_match()   # a duel: no economy
	var events: Array[SimEvent] = []
	TankXp.award(m.state, m.state.tanks[0], Crew.KIND_KILL, events)
	assert_eq(events.size(), 0)


# --- kept, lost, hashed --------------------------------------------------------------------------------------------

func test_xp_belongs_to_the_family_kept_when_switching_and_lost_on_a_sale() -> void:
	var m := _match()
	var t := m.state.tanks[0]
	t.econ.gold = 5000
	var events: Array[SimEvent] = []
	TankXp.award(m.state, t, Crew.KIND_KILL, events)
	assert_eq(t.econ.family("pz2").xp, 50.0)
	m.step({0: EconomyTestUtil.shop_cmd("buy_tank", "", "pz3")})
	assert_eq(t.tank_id, "pz3")
	assert_eq(t.econ.family("pz3").xp, 0.0, "a new tank starts at 0")
	TankXp.award(m.state, t, Crew.KIND_ASSIST, events)
	assert_eq(t.econ.family("pz3").xp, 25.0)
	assert_eq(t.econ.family("pz2").xp, 50.0, "the old tank keeps its XP")
	m.step({0: EconomyTestUtil.shop_cmd("switch_tank", "", "pz2")})
	assert_eq(t.tank_id, "pz2")
	assert_eq(t.econ.family("pz2").xp, 50.0)
	assert_eq(t.econ.family("pz3").xp, 25.0)
	TankXp.award(m.state, t, Crew.KIND_KILL, events)
	assert_eq(t.econ.family("pz2").xp, 100.0)
	assert_eq(t.econ.family("pz3").xp, 25.0, "only the active family earns")
	m.step({0: EconomyTestUtil.shop_cmd("sell_tank", "", "pz3")})
	assert_false(t.econ.owns_family("pz3"))
	m.step({0: EconomyTestUtil.shop_cmd("buy_tank", "", "pz3")})
	assert_eq(t.econ.family("pz3").xp, 0.0, "bought again: fresh")


func test_tank_xp_is_hashed() -> void:
	var a := _match()
	var b := _match()
	assert_eq(a.state_hash(), b.state_hash())
	b.state.tanks[0].econ.family("pz2").xp = 0.5
	assert_ne(a.state_hash(), b.state_hash(), "tank XP alone changes the hash")
	var c := _match()
	c.state.tanks[0].econ.family("pz2").fees_paid = 10
	assert_ne(a.state_hash(), c.state_hash(), "fees paid alone change the hash")
	var d := _match()
	d.state.tanks[0].econ.family("pz2").hull_step = 1
	assert_ne(a.state_hash(), d.state_hash(), "the hull step placeholder is hashed once set")
	var e := _match()
	e.state.tanks[0].econ.family("pz2").gun_ammo["gun_20/kwk38_l55_20"] = "apcr"
	assert_ne(a.state_hash(), e.state_hash())

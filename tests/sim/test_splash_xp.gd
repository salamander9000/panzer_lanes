extends GutTest
## Splash gives tank XP (progression overhaul 1b-1d part B; sim/combat/shells.gd `_hit_tank` -> `Crew.on_damage` / `Crew.on_kill` -> `TankXp`): the blast of a deployed shell
## goes through the same path as a direct hit, so the shooter's active family earns damage XP for the HP the splash removes and kill XP for a tank it destroys.
## # live data on purpose: the deployed Brummbär (stuh43_150) is the one splash gun; a hull step with XP is added to its file so the tank XP switch is on.

const AT := Vector2(0, 140)

var _db: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.edited_db(func(files: Dictionary) -> void:
		var b: Dictionary = files["tanks/germany/brummbaer.json"]
		b["hulls"] = [{"id": "h1", "name": "H1", "tag": "real"}, {"id": "h2", "name": "H2", "tag": "real", "xp": 10, "fee": 20}])


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _m() -> Match:
	var m := EconomyTestUtil.new_match(_db, [[0, "brummbaer"], [1, "m4_75"]], 1, true)
	assert_true(m.state.economy.tank_xp_on, "the tank XP switch is on")
	m.rules.armour.pen_spread_frac = 0.0
	m.rules.armour.damage_spread_frac = 0.0
	SimTestUtil.place(m, 0, Vector2(0, -140), 0.0)
	SimTestUtil.place(m, 1, AT, 0.0)
	return m


## A deployed-gun shell that lands on the ground [param d] m east of tank 1's hull on the next tick; steps until it is gone.
func _splash_beside(m: Match, d: float) -> Array[SimEvent]:
	var t := m.state.tanks[1]
	var gun := TankDef.compose(_db, "brummbaer", {}, m.rules, 1.0, {}, null, true).gun
	var at := t.pos + Vector2(t.def.hull_width_m * 0.5 + d, 0.0)
	var s := ShellState.make(0, at, 0.01, Vector2(0, -1), 0.001, 0.0, 20.0)
	s.gun = gun
	s.ammo = gun.default_ammo
	s.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	m.state.shells.append(s)
	var out: Array[SimEvent] = []
	for i in 60:
		out.append_array(m.step({}))
		if m.state.shells.is_empty():
			break
	return out


func test_splash_damage_gives_the_shooters_active_family_tank_xp() -> void:
	var m := _m()
	var fam := m.state.tanks[0].econ.family("brummbaer")
	assert_eq(fam.xp, 0.0)
	var ev := _splash_beside(m, 2.0)
	var splash := SimTestUtil.of_type(ev, &"splash_hit")
	assert_eq(splash.size(), 1, "one splash hit on tank 1")
	var dmg := int(splash[0].data["damage"])
	assert_gt(dmg, 0)
	var xp := SimTestUtil.of_type(ev, &"tank_xp")
	assert_eq(xp.size(), 1, "one tank XP award, for the damage")
	assert_eq(xp[0].data["reason"], "damage")
	assert_eq(int(xp[0].data["tank"]), 0)
	assert_eq(xp[0].data["family"], "brummbaer")
	var expected := float(_db.crew()["xp"]["damage_per_100"]) * float(dmg) / 100.0
	assert_almost_eq(float(xp[0].data["amount"]), expected, 1e-9, "the crew XP formula, for the HP the splash removed")
	assert_almost_eq(fam.xp, expected, 1e-9)
	assert_eq(m.state.tanks[1].econ.family("m4_75").xp, 0.0, "the victim earns nothing")


func test_a_splash_kill_gives_kill_xp() -> void:
	var m := _m()
	m.state.tanks[1].hp = 5
	var ev := _splash_beside(m, 2.0)
	assert_false(m.state.tanks[1].alive, "the blast killed it")
	var reasons := SimTestUtil.of_type(ev, &"tank_xp").map(func(e: SimEvent) -> String: return str(e.data["reason"]))
	assert_true(reasons.has("damage"), "damage XP for the last 5 HP")
	assert_true(reasons.has("kill"), "kill XP")
	var fam := m.state.tanks[0].econ.family("brummbaer")
	assert_almost_eq(fam.xp, float(_db.crew()["xp"]["damage_per_100"]) * 5.0 / 100.0 + float(_db.crew()["xp"]["kill"]), 1e-6)


func test_splash_that_does_no_damage_gives_no_xp() -> void:
	var m := _m()
	var ev := _splash_beside(m, 40.0)   # far outside the radius
	assert_eq(SimTestUtil.of_type(ev, &"splash_hit").size(), 0)
	assert_eq(SimTestUtil.of_type(ev, &"tank_xp").size(), 0)

extends GutTest
## Artillery mode on the five carriers (ADR 0051, design/specs/artillery.md "Carriers"; arty-match): StuG III `stuh_42`, Panzer IV `howitzer_105`,
## Brummbär `howitzer_150`, Sherman `howitzer_105`, Churchill `cs_95`. E is `deploy` on each; deployed, the gun reaches 100 m, clamps to 25 m, flies
## 2-3 s, splashes an enemy next to the impact and reveals the shooter; a turreted carrier's turret still traverses while deployed; no configuration
## has the Demolition shot any more; the bots never deploy.
## Live data on purpose (pins the shipped content: which configurations carry Deploy); the rules themselves are tested in test_deploy.gd /
## test_deployed_gun.gd / test_splash.gd / test_reveal.gd on the Brummbär. `duel_arena`: the carrier at (0, 60) facing north, an m4_75 as the enemy.

const DEPLOY_TICKS := 90
const REVEAL_TICKS := 150

## tank id, configuration id, gun id, casemate (the hull aims)
const CARRIERS: Array = [
	["stug3", "stuh_42", "stuh42_105", true],
	["pz4g", "howitzer_105", "kwk_105_pz4", false],
	["brummbaer", "howitzer_150", "stuh43_150", true],
	["m4_75", "howitzer_105", "m4_105", false],
	["churchill", "cs_95", "qf95_how", false],
]

var _db: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.load_db()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _setup(c: Array, enemy: String = "m4_75") -> MatchSetup:
	var setup := MatchSetup.new()
	setup.map_id = "duel_arena"
	setup.start = "headon"
	setup.add_seat(0, str(c[0]), {"configuration": str(c[1])})
	setup.add_seat(1, enemy)
	return setup


## A match with the carrier [param c] at (0, 60) facing north and the enemy at [param enemy_at]; deployed when [param deploy]; the scatter is 0
## (the dispersion draws are tested in test_deployed_gun.gd) unless [param keep_scatter].
func _m(c: Array, deploy: bool = true, enemy_at: Vector2 = Vector2(110, 110), keep_scatter: bool = false) -> Match:
	var m := Match.new(_db, _setup(c), 1)
	assert_eq(m.errors, PackedStringArray(), "setup %s" % c[0])
	SimTestUtil.place(m, 0, Vector2(0, 60), 0.0)
	SimTestUtil.place(m, 1, enemy_at, 0.0)
	if deploy:
		m.step({0: _cmd("E")})
		for i in DEPLOY_TICKS - 1:
			m.step({0: TankCommand.make()})
		assert_true(Abilities.is_deployed(m.state.tanks[0]), "%s deployed" % c[0])
		if not keep_scatter:
			m.state.tanks[0].def.gun.landing_disp_m_per_100m = 0.0
	return m


func _cmd(ability: String = "", aim: Vector2 = Vector2.ZERO, fire: bool = false) -> TankCommand:
	var cmd := TankCommand.make(0.0, 0.0, aim, fire)
	cmd.ability = ability
	return cmd


## Fires at [param aim] (the turret already points that way: it faces north and the aim is on the axis) and returns the events of the shot tick.
func _fire(m: Match, aim: Vector2) -> Array[SimEvent]:
	return m.step({0: _cmd("", aim, true)})


## Steps until the shell [param id] ends; returns {point, event, ticks} (empty after [param max_ticks]).
func _land(m: Match, id: int, max_ticks: int = 400) -> Dictionary:
	for i in max_ticks:
		for e in m.step({0: TankCommand.make()}):
			if (e.type == &"shell_expired" or e.type == &"shell_hit") and int(e.data["shell"]) == id:
				var p: Variant = e.data["point"]
				return {"point": Vector2(p[0], p[1]), "event": e, "ticks": i + 1}
	return {}


func _shell_id_of(events: Array[SimEvent]) -> int:
	var shots := SimTestUtil.of_type(events, &"shot_fired")
	assert_eq(shots.size(), 1, "one shot")
	return int(shots[0].data["shell"])


# --- the data ----------------------------------------------------------------------------------------------------------------------------

func test_every_carriers_e_is_deploy_and_its_gun_has_the_block() -> void:
	var rules := SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"))
	for c: Array in CARRIERS:
		var d := TankDef.compose(_db, str(c[0]), {"configuration": str(c[1])}, rules)
		assert_eq(d.ability_e, "deploy", "%s %s: E is Deploy" % [c[0], c[1]])
		assert_eq(d.gun.id, str(c[2]), "%s %s: the gun" % [c[0], c[1]])
		assert_eq(d.casemate, bool(c[3]), "%s: casemate" % c[0])
		assert_true(d.gun.has_deployed, "%s: the gun has a deployed block" % c[2])
		var dd := TankDef.compose(_db, str(c[0]), {"configuration": str(c[1])}, rules, 1.0, {}, null, true)
		assert_true(dd.gun.deployed)
		assert_eq(dd.gun.max_range_m, 100.0, c[2])
		assert_eq(dd.gun.min_range_m, 25.0, c[2])
		assert_true(dd.gun.high_arc, c[2])
		assert_gt(dd.gun.splash_radius_m, 0.0, c[2])


func test_the_deployed_blocks_hold_the_derived_numbers() -> void:
	for gun_id in ["stuh42_105", "qf95_how", "kwk_105_pz4", "m4_105"]:
		var g := _db.gun(gun_id)
		var b: Dictionary = g["deployed"]
		assert_eq(float(b["gravity_mult"]), 3.4 if float(g["shell_speed_mps"]) == 95.0 else 3.2, gun_id)
		for k: String in ["max_range_m", "min_range_m", "max_elevation_deg", "damage_mult", "reload_mult", "splash_damage_frac", "dispersion_m_per_100m", "reveal_s"]:
			var want: float = {"max_range_m": 100.0, "min_range_m": 25.0, "max_elevation_deg": 85.0, "damage_mult": 0.6, "reload_mult": 1.5,
					"splash_damage_frac": 0.5, "dispersion_m_per_100m": 4.0, "reveal_s": 5.0}[k]
			assert_eq(float(b[k]), want, "%s %s" % [gun_id, k])
		assert_eq(float(b["splash_radius_m"]), 5.0, "%s: the 105s splash 5 m" % gun_id)
		assert_true(bool(b["high_arc"]))
		assert_true((g["estimated"] as Array).has("deployed"), "%s: marked estimated" % gun_id)
	assert_eq(float(_db.gun("stuh43_150")["deployed"]["splash_radius_m"]), 6.0, "the 150 mm keeps 6 m")


func test_no_tank_configuration_has_the_demolition_shot_and_the_churchill_lost_smoke_shell() -> void:
	var seen_deploy := 0
	for id in _db.tank_ids():
		var tank: Dictionary = _db.tank(id)
		var es: Array = []
		if tank.has("configurations"):
			for cfg: Dictionary in tank["configurations"]:
				es.append([str(cfg.get("id", "")), str(cfg.get("abilities", {}).get("E", ""))])
		else:
			es.append(["stock", str(tank.get("abilities", {}).get("E", ""))])
		for e: Array in es:
			assert_ne(e[1], "demo_shot", "%s %s" % [id, e[0]])
			assert_ne(e[1], "demolition_shot", "%s %s" % [id, e[0]])
			if e[1] == "deploy":
				seen_deploy += 1
				var is_carrier := false
				for c: Array in CARRIERS:
					is_carrier = is_carrier or (c[0] == id and c[1] == e[0])
				assert_true(is_carrier, "%s %s carries Deploy but is not one of the five" % [id, e[0]])
	assert_eq(seen_deploy, CARRIERS.size(), "five carriers")
	var churchill: Dictionary = {}
	for cfg: Dictionary in _db.tank("churchill")["configurations"]:
		if cfg["id"] == "cs_95":
			churchill = cfg
	assert_eq(churchill["abilities"]["E"], "deploy")
	var abilities: Dictionary = _db.abilities()["abilities"]
	assert_false(abilities.has("demolition_shot"))
	assert_false((_db.abilities()["legacy_ids"] as Dictionary).has("demo_shot"))
	assert_true(abilities.has("smoke_shell"), "the Smoke Shell stays: the Matilda CS uses it")
	var matilda := TankDef.compose(_db, "matilda2", {"configuration": "cs_3in"}, SimRules.from_dicts(_db.rules("sim"), _db.rules("armour")))
	assert_eq(matilda.ability_e, "smoke_shell")


# --- deploy and the deployed gun, per carrier ------------------------------------------------------------------------------------

func test_each_carrier_deploys_after_deploy_s_and_packs_up() -> void:
	for c: Array in CARRIERS:
		var m := _m(c, false)
		var t := m.state.tanks[0]
		assert_eq(t.def.ability_e, "deploy", str(c[0]))
		assert_eq(Abilities.refusal(m.state, t, "E"), "", "%s: usable standing still at crew level 1" % c[0])
		assert_false(t.def.gun.deployed)
		m.step({0: _cmd("E")})
		assert_eq(Abilities.deploy_phase(t), "deploying", str(c[0]))
		for i in DEPLOY_TICKS - 2:
			m.step({0: TankCommand.make()})
		assert_eq(Abilities.deploy_phase(t), "deploying", "%s: still deploying a tick before the end" % c[0])
		assert_false(t.def.gun.deployed)
		m.step({0: TankCommand.make()})
		assert_eq(Abilities.deploy_phase(t), "deployed", "%s: deployed after deploy_s" % c[0])
		assert_true(t.def.gun.deployed, "%s: the deployed gun is in" % c[0])
		m.step({0: _cmd("E")})
		assert_eq(Abilities.deploy_phase(t), "packing", str(c[0]))
		assert_false(t.def.gun.deployed, "%s: packing uses the mobile gun" % c[0])


func test_the_deployed_gun_reaches_100_m_and_clamps_to_25_m() -> void:
	for c: Array in CARRIERS:
		var m := _m(c)
		var t := m.state.tanks[0]
		var muzzle := t.muzzle()
		var far := _land(m, _shell_id_of(_fire(m, muzzle + Vector2(0, -400.0))))
		assert_almost_eq(muzzle.distance_to(far["point"]), 100.0, 0.4, "%s: aimed 400 m away lands at 100 m" % c[0])
		t.reload_left_s = 0.0
		var near := _land(m, _shell_id_of(_fire(m, muzzle + Vector2(0, -8.0))))
		assert_almost_eq(muzzle.distance_to(near["point"]), 25.0, 0.4, "%s: aimed 8 m away lands at 25 m" % c[0])
		assert_eq(ShellAim.aim_at(m.state, t, muzzle, muzzle + Vector2(0, -3), m.rules)["distance"], 25.0, str(c[0]))
		assert_eq(ShellAim.aim_at(m.state, t, muzzle, muzzle + Vector2(0, -250), m.rules)["distance"], 100.0, str(c[0]))


func test_the_flight_takes_2_to_3_seconds_from_25_to_100_m() -> void:
	for c: Array in CARRIERS:
		var m := _m(c)
		var t := m.state.tanks[0]
		var muzzle := t.muzzle()
		for dist: float in [25.0, 50.0, 75.0, 100.0]:
			t.reload_left_s = 0.0
			var shell := _shell_id_of(_fire(m, muzzle + Vector2(0, -dist)))
			var land := _land(m, shell)
			assert_false(land.is_empty(), "%s %s m: it lands" % [c[0], dist])
			assert_between(float(land["ticks"]) / 30.0, 2.0, 3.0, "%s: flight time at %s m" % [c[0], dist])
			assert_almost_eq(muzzle.distance_to(land["point"]), dist, 0.4, "%s: lands on the aim point at %s m" % [c[0], dist])


func test_a_deployed_shot_splashes_an_enemy_next_to_the_impact() -> void:
	for c: Array in CARRIERS:
		var m := _m(c, true, Vector2(0, -100))   # parked out of the way first
		var t := m.state.tanks[0]
		var aim := t.muzzle() + Vector2(0, -60.0)
		var enemy := m.state.tanks[1]
		SimTestUtil.place(m, 1, aim + Vector2(enemy.def.hull_width_m * 0.5 + 2.0, 0.0), 0.0)   # 2 m from the impact to its hull side
		var hp0 := enemy.hp
		var shell := _shell_id_of(_fire(m, aim))
		var splashes: Array[SimEvent] = []
		var direct := 0
		for i in 120:
			var ev := m.step({0: TankCommand.make()})
			splashes.append_array(SimTestUtil.of_type(ev, &"splash_hit"))
			direct += SimTestUtil.of_type(ev, &"shell_hit").size()
		assert_eq(direct, 0, "%s: no direct hit" % c[0])
		assert_eq(splashes.size(), 1, "%s: one splash" % c[0])
		var e := splashes[0].data
		assert_eq(int(e["target"]), 1)
		assert_eq(int(e["shell"]), shell)
		assert_gt(int(e["damage"]), 0, "%s: it hurts" % c[0])
		assert_lt(float(e["distance"]), t.def.gun.splash_radius_m, "%s: inside the radius" % c[0])
		assert_eq(enemy.hp, hp0 - int(e["damage"]), "%s: the splash took the hp" % c[0])


func test_a_deployed_shot_reveals_the_shooter_and_a_mobile_one_does_not() -> void:
	for c: Array in CARRIERS:
		var m := _m(c)
		var t := m.state.tanks[0]
		assert_false(Vision.is_revealed(m.state, t), "%s: not before the shot" % c[0])
		var ev := _fire(m, t.muzzle() + Vector2(0, -50.0))
		assert_eq(SimTestUtil.of_type(ev, &"revealed").size(), 1, "%s: a `revealed` event" % c[0])
		assert_true(Vision.is_revealed(m.state, t), str(c[0]))
		assert_eq(t.revealed_until_tick, m.state.tick + REVEAL_TICKS, "%s: 5 s" % c[0])
		var mobile := _m(c, false)
		var ev2 := _fire(mobile, mobile.state.tanks[0].muzzle() + Vector2(0, -30.0))
		assert_eq(SimTestUtil.of_type(ev2, &"shot_fired").size(), 1, "%s: the mobile gun fires" % c[0])
		assert_true(SimTestUtil.of_type(ev2, &"revealed").is_empty(), "%s: a mobile shot reveals nobody" % c[0])
		assert_false(Vision.is_revealed(mobile.state, mobile.state.tanks[0]))


# --- turret and hull while deployed -----------------------------------------------------------------------------------------------

func test_a_deployed_turreted_carrier_still_traverses_its_turret() -> void:
	var tried := 0
	for c: Array in CARRIERS:
		if bool(c[3]):
			continue
		tried += 1
		var m := _m(c)
		var t := m.state.tanks[0]
		assert_true(t.def.has_turret, str(c[0]))
		var heading0 := t.heading
		var aim := t.pivot() + Vector2(60.0, -20.0)   # east-north-east: well off the hull axis
		var want := SimMath.heading_of(aim - t.pivot())
		assert_gt(absf(SimMath.angle_diff(heading0, want)), deg_to_rad(60.0), "off the hull axis")
		for i in 240:
			m.step({0: _cmd("", aim)})
		assert_almost_eq(absf(SimMath.angle_diff(t.turret_yaw, want)), 0.0, 1e-6, "%s: the turret points at the aim point" % c[0])
		assert_true(Abilities.is_deployed(t), "still deployed")
		assert_eq(t.heading, heading0, "the hull did not turn")
		assert_eq(t.pos, Vector2(0, 60), "and did not move")
	assert_eq(tried, 3, "Pz IV, Sherman and Churchill are turreted")


func test_a_deployed_casemate_carrier_pivots_with_the_hull_and_does_not_drive() -> void:
	var tried := 0
	for c: Array in CARRIERS:
		if not bool(c[3]):
			continue
		tried += 1
		var m := _m(c)
		var t := m.state.tanks[0]
		var heading0 := t.heading
		for i in 30:
			m.step({0: TankCommand.make(1.0, 1.0)})
		assert_ne(t.heading, heading0, "%s: the hull pivots while deployed" % c[0])
		assert_eq(t.pos, Vector2(0, 60), "%s: throttle is ignored" % c[0])
		assert_eq(t.speed, 0.0)
	assert_eq(tried, 2, "StuG III and Brummbär are casemates")


# --- bots never deploy ------------------------------------------------------------------------------------------------------------------

func test_bots_have_no_deploy_rule_and_a_bot_driven_carrier_never_deploys() -> void:
	assert_false((_db.ai("abilities")["rules"] as Dictionary).has("deploy"), "no `deploy` rule in data/ai/abilities.json")
	assert_false((_db.ai("abilities")["rules"] as Dictionary).has("demolition_shot"), "nor the old Demolition shot rule")
	for c: Array in CARRIERS:
		var m := Match.new(_db, _setup(c), 1)
		assert_eq(m.errors, PackedStringArray(), str(c[0]))
		var bots: Array[DuelBot] = [DuelBot.new(_db, m, 0, "normal"), DuelBot.new(_db, m, 1, "normal")]
		for b in bots:
			b.use_abilities = true
		var sent_e := 0
		for i in 600:
			var cmds := {}
			for b in bots:
				var cmd := b.command_for_tick(m)
				if b.seat_id == 0 and cmd.ability == "E":
					sent_e += 1
				cmds[b.seat_id] = cmd
			m.step(cmds)
			assert_false(Abilities.has_status(m.state.tanks[0], Abilities.STATUS_DEPLOY), "%s: tick %d, no deploy status" % [c[0], i])
		assert_eq(sent_e, 0, "%s: the bot never presses E" % c[0])

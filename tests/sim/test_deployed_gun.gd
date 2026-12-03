extends GutTest
## Artillery mode, the deployed gun (design/specs/artillery.md, ADR 0051; sim/tank/gun_def.gd `from_dict_deployed`, tank_def.gd `compose`,
## sim/combat/ballistics.gd high arc, shell_aim.gd, gun.gd): the second composed def has the `deployed` block's numbers (range presets
## apply), a shell keeps the gun it was fired with, the shot goes to the aimed ground point (clamped to min / max range, no snapping to a
## tank), the high arc clears a 10 m obstacle the low arc hits, the landing scatter is a radius from the match rng.
## Real data (live data on purpose; the damage / reload are read from the files, the block holds multipliers): Brummbär (stuh43_150: reach 25-100 m, gravity 20 x 2.8, 80 m/s, damage x 0.6, reload x 1.5, scatter 4 m per 100 m)
## on `duel_arena`: tank 0 at (0, 60) facing north (-z), its muzzle 2.42 m ahead; tank 1 an m4_75 parked away.

const MUZZLE_Z := 60.0 - 2.42
const DEPLOY_TICKS := 90

var _db: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.load_db()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _rules(preset: String = "short") -> SimRules:
	return SimRules.from_dicts(_db.rules("sim"), _db.rules("armour"), RangePresets.scale_of(_db, preset), RangePresets.arc_gravity_mult_of(_db, preset), RangePresets.sight_scale_of(_db, preset))


## The Brummbär's mobile reload: the gun file's x the tank's reload share.
func _mobile_reload() -> float:
	return float(_db.gun("stuh43_150")["reload_s"]) * float(_db.tank("brummbaer").get("reload_mult", 1.0))


func _deployed_def(preset: String = "short") -> TankDef:
	return TankDef.compose(_db, "brummbaer", {}, _rules(preset), 1.0, {}, null, true)


## A match with tank 0 deployed (scatter 0 unless [param keep_scatter]), enemy tank 1 at [param enemy_at].
func _deployed_match(seed: int = 1, keep_scatter: bool = false, enemy_at: Vector2 = Vector2(110, 110), db: DataDB = null) -> Match:
	var setup := MatchSetup.new()
	setup.map_id = "duel_arena"
	setup.start = "headon"
	setup.add_seat(0, "brummbaer")
	setup.add_seat(1, "m4_75")
	var m := Match.new(db if db != null else _db, setup, seed)
	assert_eq(m.errors, PackedStringArray(), "setup")
	SimTestUtil.place(m, 0, Vector2(0, 60), 0.0)
	SimTestUtil.place(m, 1, enemy_at, 0.0)
	var c := TankCommand.make()
	c.ability = "E"
	m.step({0: c})
	for i in DEPLOY_TICKS - 1:
		m.step({0: TankCommand.make()})
	assert_true(Abilities.is_deployed(m.state.tanks[0]), "deployed")
	if not keep_scatter:
		m.state.tanks[0].def.gun.landing_disp_m_per_100m = 0.0
	return m


func _fire(m: Match, aim: Vector2, ability: String = "") -> Array[SimEvent]:
	var c := TankCommand.make(0.0, 0.0, aim, true)
	c.ability = ability
	return m.step({0: c})


## Steps (no fire) until shell [param id] is gone; returns its landing point (the point of its `shell_expired` / `shell_hit`).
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


# --- the composed definition ---------------------------------------------------------------------------------------

func test_the_composed_def_has_the_blocks_values() -> void:
	var d := _deployed_def()
	var mobile := TankDef.compose(_db, "brummbaer", {}, _rules(), 1.0, {}, null, false)
	var b: Dictionary = _db.gun("stuh43_150")["deployed"]
	var g := d.gun
	assert_true(g.deployed)
	assert_false(mobile.gun.deployed)
	assert_eq(g.id, "stuh43_150", "the same gun id")
	assert_eq(g.max_range_m, float(b["max_range_m"]))
	assert_eq(g.min_range_m, float(b["min_range_m"]))
	assert_eq(g.high_arc, true)
	assert_almost_eq(g.damage, float(_db.gun("stuh43_150")["damage"]) * float(b["damage_mult"]), 1e-9)
	assert_almost_eq(g.reload_s, _mobile_reload() * float(b["reload_mult"]), 1e-9)
	assert_eq(g.splash_radius_m, float(b["splash_radius_m"]))
	assert_eq(g.splash_damage_frac, float(b["splash_damage_frac"]))
	assert_eq(g.reveal_s, float(b["reveal_s"]))
	assert_eq(g.landing_disp_m_per_100m, float(b["dispersion_m_per_100m"]))
	assert_almost_eq(rad_to_deg(g.max_elevation_rad), float(b["max_elevation_deg"]), 1e-9)
	assert_eq(g.gravity_mult, float(b["gravity_mult"]))
	assert_eq(g.base_disp_rad, 0.0, "the scatter radius replaces the cone")
	assert_true(g.is_ground_aimed())
	assert_almost_eq(g.landing_radius_m(80.0), 3.2, 1e-9)
	assert_eq(g.pen_of("he"), mobile.gun.pen_of("he"), "same ammo")
	# everything but the gun is the mobile tank
	assert_eq(d.max_hp, mobile.max_hp)
	assert_eq(d.plates["front"], mobile.plates["front"])
	assert_eq(d.ability_e, "deploy")
	assert_eq(d.barrel_length_m, mobile.barrel_length_m)
	# the mobile gun is untouched
	assert_eq(mobile.gun.max_range_m, 40.0)
	assert_eq(mobile.gun.min_range_m, 0.0)
	assert_false(mobile.gun.high_arc)
	assert_false(mobile.gun.is_ground_aimed())
	assert_eq(mobile.gun.splash_radius_m, 0.0)
	assert_true(mobile.gun.has_deployed)


func test_a_gun_without_the_block_stays_mobile_when_asked_deployed() -> void:
	var d := TankDef.compose(_db, "m4_75", {}, _rules(), 1.0, {}, null, true)
	assert_false(d.gun.deployed)
	assert_false(d.gun.has_deployed)


func test_the_crew_reload_skill_applies_to_the_deployed_gun() -> void:
	var d := TankDef.compose(_db, "brummbaer", {}, _rules(), 1.0, {"fast_loader": 1}, null, true)
	assert_almost_eq(d.gun.reload_s, _mobile_reload() * float(_db.gun("stuh43_150")["deployed"]["reload_mult"]) * 0.96, 1e-9)


func test_range_presets_scale_the_deployed_range() -> void:
	for preset: Array in [["short", 1.0], ["medium", 1.4], ["long", 2.0]]:
		var g := _deployed_def(preset[0]).gun
		var k: float = preset[1]
		assert_almost_eq(g.max_range_m, 100.0 * k, 1e-9, "%s max" % preset[0])
		assert_almost_eq(g.min_range_m, 25.0 * k, 1e-9, "%s min" % preset[0])
		assert_eq(g.splash_radius_m, 6.0, "a blast does not shrink")
		assert_almost_eq(g.landing_disp_m_per_100m, 4.0, 1e-9, "the scatter per 100 m is a ratio")
		assert_almost_eq(g.gravity_mult, 2.8 / k, 1e-9, "%s: the lob keeps its shape" % preset[0])
		# the scaled reach is still flown: a shot at the scaled max range lands there
		var rules := _rules(preset[0])
		var l := Ballistics.launch(g, rules, 2.0, g.max_range_m, 0.0)
		assert_true(l["reachable"], "%s: reachable" % preset[0])
		assert_false(l["clamped"], "%s: inside the elevation limit" % preset[0])
		var l_min := Ballistics.launch(g, rules, 2.0, g.min_range_m, 0.0)
		assert_true(l_min["reachable"], "%s: the min range too" % preset[0])


func test_the_preset_applies_in_a_match() -> void:
	var setup := MatchSetup.new()
	setup.map_id = "duel_arena"
	setup.start = "headon"
	setup.range_preset = "medium"
	setup.add_seat(0, "brummbaer")
	setup.add_seat(1, "m4_75")
	var m := Match.new(_db, setup, 1)
	assert_eq(m.state.tanks[0].def.gun.max_range_m, 56.0, "mobile 40 x 1.4")
	SimTestUtil.place(m, 0, Vector2(0, 60), 0.0)
	var c := TankCommand.make()
	c.ability = "E"
	m.step({0: c})
	for i in DEPLOY_TICKS - 1:
		m.step({0: TankCommand.make()})
	assert_eq(m.state.tanks[0].def.gun.max_range_m, 140.0, "deployed 100 x 1.4")


# --- ballistics: the high arc ---------------------------------------------------------------------------------------

func test_the_high_root_is_the_steep_one_and_hits_the_point() -> void:
	var rules := _rules()
	var g := _deployed_def().gun
	var gl := Ballistics.gravity_of(g, rules)
	for d: float in [25.0, 50.0, 75.0, 100.0]:
		var high := Ballistics.launch(g, rules, 2.0, d, 0.0)
		assert_true(high["reachable"], "%s reachable" % d)
		assert_gt(float(high["elevation_deg"]), 45.0, "the steep root at %s m" % d)
		assert_lt(float(high["elevation_deg"]), 85.0)
		# the path really comes down on the ground point: height 0 at the flight time of that distance
		var t := d / float(high["hspeed"])
		assert_almost_eq(2.0 + float(high["vz"]) * t - 0.5 * gl * t * t, 0.0, 1e-6, "%s m: lands on the ground point" % d)
		g.high_arc = false
		var low := Ballistics.launch(g, rules, 2.0, d, 0.0)
		g.high_arc = true
		assert_lt(float(low["elevation_deg"]), 45.0, "the flat root at %s m" % d)
		assert_gt(float(high["elevation_deg"]), float(low["elevation_deg"]))
		# flight time of the aimed distances: the spec target, 2-3 s
		assert_gt(t, 2.0, "%s m: flight time" % d)
		assert_lt(t, 3.0, "%s m: flight time" % d)
	# below the minimum range the elevation limit bites (clamped)
	var near := Ballistics.launch(g, rules, 2.0, 5.0, 0.0)
	assert_true(near["clamped"])
	assert_almost_eq(float(near["elevation_deg"]), 85.0, 1e-9)
	# out of reach: the farthest throw, flagged
	var far := Ballistics.launch(g, rules, 2.0, 300.0, 0.0)
	assert_false(far["reachable"])


func test_high_arc_off_is_the_old_solution_to_the_bit() -> void:
	var rules := _rules()
	var g := TankDef.compose(_db, "brummbaer", {}, rules).gun
	var l := Ballistics.launch(g, rules, 2.0, 30.0, 0.9)
	var sol := Ballistics.solve_elevation_flat(g.shell_speed_mps, Ballistics.gravity_of(g, rules), 30.0, 0.9 - 2.0, rad_to_deg(g.min_elevation_rad), rad_to_deg(g.max_elevation_rad))
	assert_eq(l["elevation_rad"], sol["elevation_rad"])
	assert_lt(float(l["elevation_deg"]), 45.0)


# --- aim --------------------------------------------------------------------------------------------------------------

func test_the_shot_lands_on_the_aimed_ground_point() -> void:
	var m := _deployed_match()
	var aim := Vector2(0, MUZZLE_Z - 70.0)
	var ev := _fire(m, aim)
	var shot := SimTestUtil.of_type(ev, &"shot_fired")[0]
	assert_eq(int(shot.data["aim_target"]), -1)
	assert_gt(float(shot.data["elevation_deg"]), 45.0)
	var land := _land(m, int(shot.data["shell"]))
	assert_eq(land["event"].data["reason"], "ground")
	var p: Vector2 = land["point"]
	assert_almost_eq(p.x, aim.x, 0.05)
	assert_almost_eq(p.y, aim.y, 0.2)
	assert_between(float(land["ticks"]) / 30.0, 2.0, 3.0, "flight time at 70 m")


func test_the_aim_distance_is_clamped_to_min_and_max_range() -> void:
	var m := _deployed_match()
	var near := _land(m, _shell_id_of(_fire(m, Vector2(0, MUZZLE_Z - 8.0))))
	assert_almost_eq(Vector2(0, MUZZLE_Z).distance_to(near["point"]), 25.0, 0.3, "aimed 8 m away: lands at the minimum range 25 m")
	m.state.tanks[0].reload_left_s = 0.0
	var far := _land(m, _shell_id_of(_fire(m, Vector2(0, MUZZLE_Z - 400.0))))
	assert_almost_eq(Vector2(0, MUZZLE_Z).distance_to(far["point"]), 100.0, 0.3, "aimed 400 m away: lands at the maximum range 100 m")
	# the aim helper says the same
	var t := m.state.tanks[0]
	assert_eq(ShellAim.aim_at(m.state, t, t.muzzle(), t.muzzle() + Vector2(0, -3), m.rules)["distance"], 25.0)
	assert_eq(ShellAim.aim_at(m.state, t, t.muzzle(), t.muzzle() + Vector2(0, -250), m.rules)["distance"], 100.0)
	assert_almost_eq(float(ShellAim.aim_at(m.state, t, t.muzzle(), t.muzzle() + Vector2(0, -61), m.rules)["distance"]), 61.0, 1e-9)


func test_a_deployed_shot_does_not_snap_to_a_tank_near_the_aim_point() -> void:
	var aim := Vector2(0, MUZZLE_Z - 70.0)
	var m := _deployed_match(1, false, aim + Vector2(5.0, 0.0))   # the enemy stands 5 m from the aim point (the snap radius is 6 m)
	var t := m.state.tanks[0]
	assert_eq(ShellAim.intended_target(m.state, t, aim, m.rules), m.state.tanks[1], "(a flat shot would snap to it)")
	var aimed := ShellAim.aim_at(m.state, t, t.muzzle(), aim, m.rules)
	assert_null(aimed["target"], "a deployed shot has no intended target")
	assert_eq(aimed["height"], 0.0, "it aims at the ground")
	var ev := _fire(m, aim)
	var shot := SimTestUtil.of_type(ev, &"shot_fired")[0]
	assert_eq(int(shot.data["aim_target"]), -1)
	var land := _land(m, int(shot.data["shell"]))
	assert_eq(land["event"].type, &"shell_expired", "it lands on the ground, not on the tank")
	assert_almost_eq((land["point"] as Vector2).distance_to(aim), 0.0, 0.3)


func test_the_steep_arc_clears_a_10_m_obstacle_the_flat_arc_hits() -> void:
	var db := EconomyTestUtil.edited_db(func(files: Dictionary) -> void:
		(files["maps/duel_arena.json"]["obstacles"] as Array).append({"id": "tower", "kind": "box", "height": "high", "height_m": 10,
				"center": [100, 90], "size": [8, 8], "heading_deg": 0}))
	var m := _deployed_match(1, false, Vector2(110, 110), db)
	var g := m.state.tanks[0].def.gun
	var from := Vector2(100, 120)   # the muzzle: 30 m south of the tower's centre
	var to := Vector2(100, 60)      # the ground point 60 m north of it: the tower is half way (yaw 0 = north)
	var steep := Ballistics.predict(g, m.rules, from, 2.0, 0.0, to, 0.0, m.state, 0)
	assert_ne(steep["end_kind"], "obstacle", "the high arc passes over the 10 m tower")
	assert_true(steep["over_obstacle"], "and crosses it above")
	assert_almost_eq((steep["landing_point"] as Vector3).z, to.y, 0.3)
	g.high_arc = false
	var flat := Ballistics.predict(g, m.rules, from, 2.0, 0.0, to, 0.0, m.state, 0)
	g.high_arc = true
	assert_eq(flat["end_kind"], "obstacle", "the flat arc hits the tower on the way")
	assert_eq(flat["end_id"], "tower")


func test_the_prediction_clamps_a_ground_aim_like_the_shot_does() -> void:
	var m := _deployed_match()
	var g := m.state.tanks[0].def.gun
	var from := Vector2(0, 100)
	var p_far := Ballistics.predict(g, m.rules, from, 2.0, 0.0, from + Vector2(0, -400), 0.0)   # far past the maximum range
	var p_max := Ballistics.predict(g, m.rules, from, 2.0, 0.0, from + Vector2(0, -g.max_range_m), 0.0)
	assert_eq(p_far["elevation_deg"], p_max["elevation_deg"], "aimed past the range: the elevation of the maximum range")
	assert_almost_eq((p_far["landing_point"] as Vector3).z, (p_max["landing_point"] as Vector3).z, 1.0e-6)
	var p_near := Ballistics.predict(g, m.rules, from, 2.0, 0.0, from + Vector2(0, -3), 0.0)   # inside the minimum range
	var p_min := Ballistics.predict(g, m.rules, from, 2.0, 0.0, from + Vector2(0, -g.min_range_m), 0.0)
	assert_eq(p_near["elevation_deg"], p_min["elevation_deg"], "aimed inside the minimum range: that of the minimum range")
	assert_almost_eq((p_near["landing_point"] as Vector3).z, (p_min["landing_point"] as Vector3).z, 1.0e-6)
	# and it is what the shot does: the same elevation as Gun.update with no scatter
	_fire(m, Vector2(0, MUZZLE_Z - 400.0))
	var shell: ShellState = m.state.shells[0]
	var pred := Ballistics.predict(g, m.rules, shell.origin, shell.origin_h, m.state.tanks[0].turret_yaw, Vector2(0, MUZZLE_Z - 400.0), 0.0)
	assert_almost_eq(shell.launch_elevation_deg, float(pred["elevation_deg"]), 1.0e-6)


func test_a_smoke_shell_carries_the_gun_it_left_and_never_splashes() -> void:
	var m := _deployed_match(1, false, Vector2(4, MUZZLE_Z - 30.0))   # an enemy 4 m from where the round lands: inside the 6 m blast radius
	var t := m.state.tanks[0]
	var aim := Vector2(0, MUZZLE_Z - 30.0)
	Abilities._launch_smoke_shell(m.state, t, "smoke_shell", {"range_m": 32.0}, aim, m.rules)
	var shell: ShellState = m.state.shells[0]
	assert_same(shell.gun, t.def.gun, "the gun of the shot")
	assert_gt(t.def.gun.splash_radius_m, 0.0)
	var splash := 0
	var cloud := false
	for i in 400:
		for e in m.step({0: TankCommand.make()}):
			if e.type == &"splash_hit":
				splash += 1
			if e.type == &"smoke_spawned":
				cloud = true
	assert_true(cloud, "the cloud formed")
	assert_eq(m.state.tanks[1].hp, m.state.tanks[1].def.max_hp, "and the enemy beside it is untouched")
	assert_eq(splash, 0, "a smoke shell does no damage even from a deployed gun")


func test_the_shell_keeps_its_gun_and_range_after_the_shooter_packs_up() -> void:
	var m := _deployed_match()
	var t := m.state.tanks[0]
	var deployed_gun := t.def.gun
	var aim := Vector2(0, MUZZLE_Z - 85.0)
	var ev := _fire(m, aim)
	var id := _shell_id_of(ev)
	assert_same((m.state.shells[0] as ShellState).gun, deployed_gun)
	# E: packing up at once; the mobile gun (40 m) is the tank's now
	var c := TankCommand.make()
	c.ability = "E"
	m.step({0: c})
	assert_false(t.def.gun.deployed)
	assert_eq(t.def.gun.max_range_m, 40.0)
	assert_eq(m.state.shells.size(), 1, "the shell is still flying (85 m is past the mobile range)")
	assert_same((m.state.shells[0] as ShellState).gun, deployed_gun, "it still carries the deployed gun")
	var land := _land(m, id)
	assert_eq(land["event"].data["reason"], "ground", "it lands (not capped at 40 m)")
	assert_almost_eq(Vector2(0, MUZZLE_Z).distance_to(land["point"]), 85.0, 0.5)


func test_a_shell_hit_uses_the_shells_gun_for_damage() -> void:
	# a shell fired deployed (168 per hit) and the shooter packed up (mobile 280): the hit reads the shell's gun
	var m := _deployed_match(1, false, Vector2(0, MUZZLE_Z - 60.0))   # the enemy is the target: its roof takes the shell
	var enemy := m.state.tanks[1]
	var hp0 := enemy.hp
	m.rules.armour.pen_spread_frac = 0.0
	m.rules.armour.damage_spread_frac = 0.0
	var ev := _fire(m, enemy.pos)
	var id := _shell_id_of(ev)
	var c := TankCommand.make()
	c.ability = "E"
	m.step({0: c})
	var hit := {}
	for i in 200:
		for e in m.step({0: TankCommand.make()}):
			if e.type == &"shell_hit" and int(e.data["shell"]) == id:
				hit = e.data
		if not hit.is_empty():
			break
	assert_false(hit.is_empty(), "the shell hit the tank")
	assert_eq(hit["target"], 1)
	var g := _deployed_def().gun
	var expect := Armour.resolve(g.pen_of("he"), enemy.def.plate(str(hit["face"])).x, enemy.def.plate(str(hit["face"])).y, float(hit["impact_deg"]) * PI / 180.0,
			g.base_damage("he"), m.rules.armour, str(hit["face"]), "he")
	assert_eq(int(hit["damage"]), int(expect["damage"]), "damage by the deployed gun, not the mobile one")
	assert_eq(hp0 - enemy.hp, int(hit["damage"]))


# --- the scatter -------------------------------------------------------------------------------------------------------

func _volley(m: Match, aim: Vector2, n: int) -> Array[Vector2]:
	var ids: Array[int] = []
	var t := m.state.tanks[0]
	for i in n:
		t.reload_left_s = 0.0
		var ev := _fire(m, aim)
		for e in SimTestUtil.of_type(ev, &"shot_fired"):
			ids.append(int(e.data["shell"]))
	var points: Dictionary = {}
	for i in 400:
		for e in m.step({0: TankCommand.make()}):
			if e.type == &"shell_expired" or e.type == &"shell_hit":
				var p: Array = e.data["point"]
				points[int(e.data["shell"])] = Vector2(p[0], p[1])
		if points.size() >= n:
			break
	var out: Array[Vector2] = []
	for id in ids:
		assert_true(points.has(id), "shell %d landed" % id)
		out.append(points.get(id, Vector2.ZERO))
	return out


func test_the_shots_land_within_the_dispersion_radius() -> void:
	var m := _deployed_match(5, true)
	var aim := Vector2(0, MUZZLE_Z - 80.0)
	var points := _volley(m, aim, 40)
	assert_eq(points.size(), 40)
	var radius := 3.2   # 4 m per 100 m x 80 m
	var far := 0.0
	var spread := 0
	for p in points:
		var d := p.distance_to(aim)
		far = maxf(far, d)
		if d > 0.3:
			spread += 1
		assert_lte(d, radius + 0.05, "inside the scatter radius")
	assert_gt(spread, 30, "the shots do scatter")
	assert_gt(far, 0.6 * radius, "and use the disc")


func test_the_same_seed_gives_the_same_landing_points() -> void:
	var a := _volley(_deployed_match(9, true), Vector2(0, MUZZLE_Z - 60.0), 12)
	var b := _volley(_deployed_match(9, true), Vector2(0, MUZZLE_Z - 60.0), 12)
	var c := _volley(_deployed_match(10, true), Vector2(0, MUZZLE_Z - 60.0), 12)
	assert_eq(a, b)
	assert_ne(a, c)


func test_a_shot_costs_two_rng_draws() -> void:
	var m := _deployed_match(3, true)
	var twin := RandomNumberGenerator.new()
	twin.seed = 3
	# the match rng has been used by nothing before the shot (the duel has no draws): replay it
	var before := m.state.rng.state
	twin.state = before
	_fire(m, Vector2(0, MUZZLE_Z - 60.0))
	twin.randf_range(-1.0, 1.0)
	twin.randf_range(-1.0, 1.0)
	assert_eq(m.state.rng.state, twin.state, "exactly two draws, as for every shot")


func test_landing_offset_maths() -> void:
	var g := _deployed_def().gun
	# no radial draw (-1): lands on the aim point; the full draw (1): at the edge of the disc
	var centre := Gun.landing_offset(g, 50.0, 0.3, -1.0)
	assert_almost_eq(float(centre["distance"]), 50.0, 1e-9)
	assert_almost_eq(float(centre["yaw_error"]), 0.0, 1e-9)
	var edge := Gun.landing_offset(g, 50.0, 0.0, 1.0)   # bearing 0: straight past the aim point
	assert_almost_eq(float(edge["distance"]), 52.0, 1e-9, "radius 2 m at 50 m")
	var side := Gun.landing_offset(g, 50.0, 0.5, 1.0)   # bearing 90 deg: sideways
	assert_almost_eq(float(side["distance"]), sqrt(50.0 * 50.0 + 4.0), 1e-4)
	assert_almost_eq(float(side["yaw_error"]), atan2(2.0, 50.0), 1e-5)
	# the result stays inside the gun's reach: a draw that would land short of the minimum range is clamped to it
	assert_eq(Gun.landing_offset(g, 25.0, 1.0, 1.0)["distance"], 25.0)
	assert_eq(Gun.landing_offset(g, 100.0, 0.0, 1.0)["distance"], 100.0)


func test_the_shot_preview_follows_the_deployed_gun() -> void:
	var m := _deployed_match()
	var t := m.state.tanks[0]
	var aim := Vector2(0, MUZZLE_Z - 75.0)
	var seen: Array[int] = []
	var view := ShotPreview.view_state(m.state, t.team, seen)
	var pv := ShotPreview.preview(view, t, aim, m.rules)
	assert_eq(pv["end_kind"], "ground")
	assert_almost_eq((pv["landing_point"] as Vector3).z, aim.y, 0.3)
	assert_gt(float(pv["elevation_deg"]), 45.0, "the steep solution")
	assert_between(float(pv["time_of_flight_s"]), 2.0, 3.0)

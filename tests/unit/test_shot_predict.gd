extends GutTest
## ShotPreview.predict_hit (the armour result a shot would have, base pen and damage), ShotPreview.ray (B085) and the hit
## details Ballistics.fly returns. Fixture tanks / map from SimTestUtil: `t_med` (muzzle height 2 m, armour front 100 / side 50 /
## rear 20 mm, slope 0), gun `g_test` (pen 150 / 100 / 50 mm at 0 / 100 / 200 m, damage 100, no dispersion), map `m_test`
## (north is -z; a tank at heading 0 looks toward -z). Shooter = tank 0 at (0, 50); the target is straight ahead on x = 0.

var _seen: Array[int] = [1]


func after_each() -> void:
	SimTestUtil.cleanup()


## A match; `plate_mm` / `slope_deg` replace the front plate of every test tank, `gun_mut` / `armour_mut` as in SimTestUtil.
func _match(plate_mm: float = 100.0, slope_deg: float = 0.0, gun_mut: Callable = Callable(),
		armour_mut: Callable = Callable(), obstacles: Array = []) -> Match:
	var opts: Dictionary = {
		"tank_mut": func(_id: String, d: Dictionary) -> void:
			d["armour"]["front"] = {"mm": plate_mm, "slope_deg": slope_deg},
		"map_mut": func(m: Dictionary) -> void:
			for o: Dictionary in obstacles:
				(m["obstacles"] as Array).append(o),
	}
	if gun_mut.is_valid():
		opts["gun_mut"] = gun_mut
	if armour_mut.is_valid():
		opts["armour_mut"] = armour_mut
	return SimTestUtil.new_match(opts)


## Target `dist` m ahead of the shooter's muzzle-line, heading `target_heading` deg (180 = its front faces the shooter).
func _place(m: Match, dist: float, target_heading: float = 180.0) -> void:
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, 50.0 - dist), target_heading)


func _predict(m: Match, seen: Array[int] = [1]) -> Dictionary:
	var view := ShotPreview.view_state(m.state, 0, seen)
	var shooter := m.state.tanks[0]
	var pv := ShotPreview.preview(view, shooter, m.state.tanks[1].pos, m.rules)
	return ShotPreview.predict_hit(view, shooter, pv, m.rules)


func _he(pen: float = 50.0) -> Callable:
	return func(g: Dictionary) -> void:
		g["ammo"] = {"he": {"pen_mm": pen, "damage_mult": 1.0}}
		g["default_ammo"] = "he"


func _heat(pen: float = 120.0) -> Callable:
	return func(g: Dictionary) -> void:
		g["ammo"] = {"heat": {"pen_mm": pen, "damage_mult": 1.0}}
		g["default_ammo"] = "heat"


# --- result classes ---------------------------------------------------------------------------------------------------------

func test_pen_partial_chip_and_ricochet() -> void:
	# pen at 20 m flight is about 140 mm; plate 100 / 150 / 400 mm at slope 0 give r about 1.4 / 0.93 / 0.35
	var m := _match(100.0)
	_place(m, 20.0)
	var p := _predict(m)
	assert_true(p["hit"])
	assert_eq(p["result"], "pen")
	assert_gte(float(p["r"]), 1.0)
	assert_eq(p["target"], 1)
	assert_eq(p["face"], "front")
	assert_eq(p["part"], "hull")
	assert_eq(p["ammo"], "ap")
	assert_eq(p["damage"], 80, "100 x front 0.8")
	var m2 := _match(150.0)
	_place(m2, 20.0)
	var part := _predict(m2)
	assert_eq(part["result"], "partial")
	assert_between(float(part["r"]), 0.5, 1.0)
	var m3 := _match(400.0)
	_place(m3, 20.0)
	var chip := _predict(m3)
	assert_eq(chip["result"], "chip")
	assert_lt(float(chip["r"]), 0.5)
	assert_eq(chip["damage"], roundi(100.0 * m3.rules.armour.chip_mult * 0.8))
	var m4 := _match(100.0, 80.0)   # 80 degrees of slope: over the 70 degree ricochet angle, pen 140 < 3 x 100 mm
	_place(m4, 20.0)
	var ric := _predict(m4)
	assert_eq(ric["result"], "ricochet")
	assert_gt(float(ric["theta"]), deg_to_rad(70.0))
	assert_eq(ric["damage"], 0)


func test_armour_exactly_at_the_pen_is_a_pen() -> void:
	# HE has a flat pen of 50 mm at every range: a 50 mm plate square-on is r = 1 exactly (a pen), 51 mm is a partial
	var m := _match(50.0, 0.0, _he(50.0))
	_place(m, 20.0)
	var p := _predict(m)
	assert_eq(p["r"], 1.0)
	assert_eq(p["result"], "pen")
	var m2 := _match(51.0, 0.0, _he(50.0))
	_place(m2, 20.0)
	assert_eq(_predict(m2)["result"], "partial")


func test_he_on_a_thick_front_is_the_floor_partial_never_a_ricochet() -> void:
	var m := _match(100.0, 0.0, _he())
	_place(m, 20.0)
	var p := _predict(m)
	assert_eq(p["ammo"], "he")
	assert_eq(p["pen"], 50.0, "flat pen at every range")
	assert_eq(p["result"], "partial")
	assert_eq(p["damage"], 24, "r 0.5 is below the curve: HE floor 0.30 x 100 x front 0.8")
	var steep := _match(100.0, 80.0, _he(), func(d: Dictionary) -> void: d["ricochet_deg"] = 50)
	_place(steep, 20.0)
	var s := _predict(steep)
	assert_ne(s["result"], "ricochet", "HE bursts on impact")
	assert_eq(s["result"], "partial")
	var thin := _match(20.0, 0.0, _he())
	_place(thin, 20.0)
	assert_eq(_predict(thin)["result"], "pen", "HE over its pen on thin plate")


func test_heat_uses_its_own_ricochet_angle() -> void:
	var lowered := func(d: Dictionary) -> void: d["heat_ricochet_deg"] = 50
	var m := _match(100.0, 60.0, _heat(), lowered)
	_place(m, 20.0)
	var h := _predict(m)
	assert_eq(h["ammo"], "heat")
	assert_eq(h["result"], "ricochet", "60 degrees is over the HEAT angle 50")
	var ap := _match(100.0, 60.0, Callable(), lowered)
	_place(ap, 20.0)
	assert_ne(_predict(ap)["result"], "ricochet", "AP keeps its 70 degrees")


func test_a_prepared_shot_uses_its_ammo() -> void:
	var m := _match(100.0, 0.0, func(g: Dictionary) -> void:
		g["ammo"]["apcr"] = {"pen_mm": 300, "damage_mult": 1.0})
	_place(m, 20.0)
	assert_eq(_predict(m)["ammo"], "ap")
	m.state.tanks[0].mods.prep_ammo = "apcr"
	var p := _predict(m)
	assert_eq(p["ammo"], "apcr")
	assert_gt(float(p["pen"]), 250.0)


func test_face_bonus_needs_a_square_hit() -> void:
	# sweep the target's heading: every side / rear hit follows ArmourRules.face_mult; both a square and a glancing case exist
	var square := false
	var glancing := false
	for deg in range(0, 360, 5):
		var m := _match()
		_place(m, 20.0, float(deg))
		var p := _predict(m)
		if not p["hit"]:
			continue
		assert_eq(p["face_mult"], m.rules.armour.face_mult(p["face"], p["h"]), "heading %d" % deg)
		if p["face"] == "side" or p["face"] == "rear":
			if float(p["h"]) < m.rules.armour.face_bonus_max_angle_rad:
				square = true
				assert_gt(float(p["face_mult"]), 1.0, "a square %s hit keeps its bonus" % p["face"])
			else:
				glancing = true
				assert_eq(p["face_mult"], 0.8, "a glancing %s hit counts as front" % p["face"])
	assert_true(square, "found a square side / rear hit")
	assert_true(glancing, "found a glancing side / rear hit")


func test_a_low_wall_in_front_does_not_change_the_hit() -> void:
	# ADR 0032: a low wall 6 m in front of the target neither hides its hull nor moves the aim to the turret
	var wall := SimTestUtil.box("cover", "low", Vector2(0, 24), 12.0, 1.0)
	var m := _match(100.0, 0.0, Callable(), Callable(), [wall])
	_place(m, 30.0)   # target at z = 20: 4 m behind the wall
	var view := ShotPreview.view_state(m.state, 0, _seen)
	var pv := ShotPreview.preview(view, m.state.tanks[0], m.state.tanks[1].pos, m.rules)
	assert_false(pv.has("hull_down"))
	assert_false(pv["path_blocked"])
	var p := ShotPreview.predict_hit(view, m.state.tanks[0], pv, m.rules)
	assert_true(p["hit"], str(pv["end_kind"]))
	assert_eq(p["part"], "hull")
	var open := _match()
	_place(open, 30.0)
	var q := _predict(open)
	assert_eq(p["damage"], q["damage"], "the same hit as without the wall")
	assert_eq(p["r"], q["r"])


func test_predict_matches_armour_resolve_for_every_ammo_and_class() -> void:
	# the preview is Armour.resolve on the flight's own numbers: same r (no spread) gives the same class and the same damage
	var cases := [[100.0, 0.0, Callable()], [120.0, 0.0, Callable()], [140.0, 0.0, Callable()], [400.0, 0.0, Callable()],
		[100.0, 80.0, Callable()], [100.0, 0.0, _he(50.0)], [60.0, 0.0, _he(50.0)], [400.0, 0.0, _he(50.0)],
		[100.0, 80.0, _he(50.0)], [100.0, 0.0, _heat(120.0)], [100.0, 80.0, _heat(60.0)]]
	for c: Array in cases:
		var m := _match(float(c[0]), float(c[1]), c[2])
		_place(m, 20.0)
		var view := ShotPreview.view_state(m.state, 0, _seen)
		var shooter := m.state.tanks[0]
		var pv := ShotPreview.preview(view, shooter, m.state.tanks[1].pos, m.rules)
		var p := ShotPreview.predict_hit(view, shooter, pv, m.rules)
		assert_true(p["hit"])
		var gun := shooter.def.gun
		var ammo := gun.default_ammo
		var plate := m.state.tanks[1].def.plate(str(p["face"]))
		var direct := Armour.resolve(gun.pen_of(ammo), plate.x, plate.y, float(pv["hit_h"]),
				gun.base_damage(ammo), m.rules.armour, str(p["face"]), ammo)
		assert_eq(p["result"], direct["result"], "case %s" % str(c))
		assert_eq(p["damage"], direct["damage"], "case %s" % str(c))
		assert_eq(p["r"], direct["r"], "case %s" % str(c))
		# and the sim's own hit with the pen spread off lands on the same numbers
		assert_true(p["result"] in ["pen", "partial", "chip", "ricochet"])


# --- what is not a target ---------------------------------------------------------------------------------------------------

func test_a_hidden_enemy_is_not_hit_and_the_path_goes_past() -> void:
	var m := _match()
	_place(m, 20.0)
	var p := _predict(m, [] as Array[int])
	assert_eq(p, {"hit": false})
	var view := ShotPreview.view_state(m.state, 0, [] as Array[int])
	var pv := ShotPreview.preview(view, m.state.tanks[0], m.state.tanks[1].pos, m.rules)
	assert_ne(pv["end_kind"], "tank", "an unseen enemy neither stops the path nor ends it")
	assert_gt(float(pv["reach_m"]), 20.0, "it flies through")


func test_nothing_obstacle_ground_and_ally_are_no_hit() -> void:
	var wall := SimTestUtil.box("wall", "high", Vector2(0, 30), 10.0, 2.0)
	var blocked := _match(100.0, 0.0, Callable(), Callable(), [wall])
	_place(blocked, 40.0)
	assert_eq(_predict(blocked), {"hit": false}, "a wall in the way")
	var m := _match()
	_place(m, 40.0)
	SimTestUtil.place(m, 1, Vector2(60, 50), 180.0)   # the enemy is far to the side: the path ends elsewhere
	var view := ShotPreview.view_state(m.state, 0, _seen)
	var pv := ShotPreview.preview(view, m.state.tanks[0], Vector2(0, -20), m.rules)
	assert_eq(ShotPreview.predict_hit(view, m.state.tanks[0], pv, m.rules), {"hit": false}, "the ground / range end")
	# an ally in the line of fire is passed through (no friendly fire): the path ends on the enemy behind it
	var opts := {"map_mut": func(d: Dictionary) -> void:
		d["starts"]["a"].append({"team": 0, "pos": [-50, 50], "heading_deg": 0})}
	var three := SimTestUtil.new_match(opts, [[0, "t_med"], [1, "t_med"], [0, "t_med"]])
	SimTestUtil.place(three, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(three, 1, Vector2(0, -20), 180.0)
	SimTestUtil.place(three, 2, Vector2(0, 20), 0.0)
	var v3 := ShotPreview.view_state(three.state, 0, _seen)
	var pv3 := ShotPreview.preview(v3, three.state.tanks[0], Vector2(0, -20), three.rules)
	assert_eq(pv3["end_kind"], "tank")
	assert_eq(pv3["end_id"], "1", "through the ally into the enemy")
	assert_false(pv3["path_blocked"], "an ally does not stop it")
	assert_true(ShotPreview.predict_hit(v3, three.state.tanks[0], pv3, three.rules)["hit"])


# --- parity with the live shell ---------------------------------------------------------------------------------------------

## Fires a real shell at the target (no dispersion, no pen / damage spread in the fixtures) and compares its `shell_hit`.
func _assert_live_parity(m: Match, what: String) -> void:
	var shooter := m.state.tanks[0]
	assert_eq(shooter.def.gun.base_disp_rad, 0.0, "no dispersion")
	assert_eq(m.rules.armour.pen_spread_frac, 0.0)
	assert_eq(m.rules.armour.damage_spread_frac, 0.0)
	var p := _predict(m)
	assert_true(p["hit"], what)
	var hit: SimEvent = null
	var events := m.step({0: TankCommand.make(0.0, 0.0, m.state.tanks[1].pos, true)})
	for i in 60:
		for e in SimTestUtil.of_type(events, &"shell_hit"):
			hit = e
		if hit != null:
			break
		events = m.step({})
	assert_not_null(hit, what)
	var d := hit.data
	assert_eq(d["part"], p["part"], what)
	assert_eq(d["face"], p["face"], what)
	assert_eq(d["result"], p["result"], what)
	assert_eq(d["damage"], p["damage"], what)
	assert_eq(d["distance"], p["distance"], "%s: the same flight distance, bit for bit" % what)
	assert_eq(d["pen"], p["pen"], what)
	assert_eq(d["r"], p["r"], what)
	assert_eq(d["effective_mm"], p["effective_mm"], what)
	assert_eq(d["ammo"], p["ammo"], what)
	assert_almost_eq(float(d["impact_deg"]), rad_to_deg(float(p["h"])), 1e-9, what)


func test_prediction_equals_the_live_shell() -> void:
	var cases: Array = [
		["pen front", 100.0, 0.0, 20.0, 180.0],
		["partial front", 150.0, 0.0, 30.0, 180.0],
		["chip front", 400.0, 0.0, 30.0, 180.0],
		["ricochet front", 100.0, 80.0, 30.0, 180.0],
		["square side", 100.0, 0.0, 30.0, 90.0],
		["rear", 100.0, 0.0, 30.0, 0.0],
		["angled", 100.0, 30.0, 45.0, 140.0],
		["far", 100.0, 0.0, 95.0, 180.0],
	]
	for c: Array in cases:
		var m := _match(float(c[1]), float(c[2]))
		_place(m, float(c[3]), float(c[4]))
		_assert_live_parity(m, str(c[0]))


func test_prediction_equals_the_live_shell_for_he_and_heat() -> void:
	for gun_mut: Callable in [_he(), _heat()]:
		var m := _match(100.0, 0.0, gun_mut)
		_place(m, 30.0)
		_assert_live_parity(m, "ammo %s" % m.state.tanks[0].def.gun.default_ammo)


# --- the fly details ----------------------------------------------------------------------------------------------------------

func test_fly_reports_the_hit_details_only_for_a_tank() -> void:
	var m := _match()
	_place(m, 20.0)
	var view := ShotPreview.view_state(m.state, 0, _seen)
	var pv := ShotPreview.preview(view, m.state.tanks[0], m.state.tanks[1].pos, m.rules)
	assert_eq(pv["end_kind"], "tank")
	assert_eq(pv["hit_part"], "hull")
	assert_eq(pv["hit_face"], "front")
	assert_gt(float(pv["hit_distance_m"]), 10.0)
	assert_lt(float(pv["hit_distance_m"]), 30.0)
	var open := ShotPreview.preview(ShotPreview.view_state(m.state, 0, [] as Array[int]), m.state.tanks[0], Vector2(0, -20), m.rules)
	assert_eq(open["hit_part"], "")
	assert_eq(open["hit_face"], "")
	assert_eq(open["hit_h"], 0.0)
	assert_eq(open["hit_distance_m"], 0.0)


func test_predict_hit_is_deterministic() -> void:
	var m := _match(150.0)
	_place(m, 25.0, 120.0)
	assert_eq(str(_predict(m)), str(_predict(m)))


# --- the shipped guns -------------------------------------------------------------------------------------------------------

## A real-data match on duel_arena: seat 0 tank `a` (loadout `la`) at (0, 60) heading 0 -> seat 1 tank `b` at (0, 20) facing it.
## [param db] = the data set; the live `res://data` when null.
func _real(a: String, la: Dictionary, b: String, lb: Dictionary, db: DataDB = null) -> Match:
	if db == null:
		db = DataDB.new()
		assert_eq(db.load_dir("res://data"), PackedStringArray())
	var setup := MatchSetup.new()
	setup.map_id = "duel_arena"
	setup.start = "headon"
	setup.add_seat(0, a, la)
	setup.add_seat(1, b, lb)
	var m := Match.new(db, setup, 1)
	SimTestUtil.place(m, 0, Vector2(0, 60), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, 20), 180.0)
	return m


## Rule: the preview names the ammo the gun fires (the frozen snapshot: the L/24 fires HEAT, the 105 howitzer HE).
func test_shipped_guns_name_their_ammo() -> void:
	var snap := EconomyTestUtil.snapshot_db()
	var heat := _real("pz4g", {"configuration": "short_75", "gun": "kwk37_l24"}, "m4_75", {"configuration": "gun_75"}, snap)
	var p := _predict(heat)
	assert_true(p["hit"])
	assert_eq(p["ammo"], "heat", "the L/24 fires HEAT")
	assert_eq(p["result"], Armour.expected(heat.defs[0].gun, float(p["distance"]), heat.defs[1], p["face"], float(p["h"]),
			heat.rules.armour, "heat")["result"], "the same as the HUD / bot helper")
	var he := _real("m4_75", {"configuration": "howitzer_105"}, "pz4g", {"configuration": "long_75", "gun": "kwk40_l48"}, snap)
	var q := _predict(he)
	assert_true(q["hit"])
	assert_eq(q["ammo"], "he")
	assert_ne(q["result"], "ricochet", "HE never ricochets")
	assert_eq(q["damage"], Armour.expected(he.defs[0].gun, float(q["distance"]), he.defs[1], q["face"], float(q["h"]),
			he.rules.armour, "he")["damage"])


# live data on purpose: whatever ammo the shipped guns fire (their `default_ammo`), the preview names it and rates it like the HUD / bot helper
func test_shipped_guns_name_their_default_ammo() -> void:
	for pair: Array in [
			[["pz4g", {"configuration": "short_75", "gun": "kwk37_l24"}], ["m4_75", {"configuration": "gun_75"}]],
			[["m4_75", {"configuration": "howitzer_105"}], ["pz4g", {"configuration": "long_75", "gun": "kwk40_l48"}]]]:
		var m := _real(pair[0][0], pair[0][1], pair[1][0], pair[1][1])
		var gun := m.defs[0].gun
		var p := _predict(m)
		assert_true(p["hit"], gun.id)
		assert_eq(p["ammo"], gun.default_ammo, "%s: the preview names the gun's default ammo" % gun.id)
		assert_eq(p["result"], Armour.expected(gun, float(p["distance"]), m.defs[1], p["face"], float(p["h"]), m.rules.armour,
				gun.default_ammo)["result"], "%s: the same as the HUD / bot helper" % gun.id)
		if gun.default_ammo == "he":
			assert_ne(p["result"], "ricochet", "HE never ricochets")

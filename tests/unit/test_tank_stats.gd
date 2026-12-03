extends GutTest
## [TankStats] (ADR 0048), the numbers of the Alt plate and the own stats: the effective armour square-on, the verdicts of your gun against
## an enemy face (pen / partial / none), pen and damage of the tank's own gun, the top speed, the magazine. Fixture tanks / map from SimTestUtil:
## `t_med` (plates 100 / 50 / 20 mm, slope 0), a gun with flat pen `pen` mm (ADR 0045), sight 400 m; tank 0 at the origin (team 0), the other
## `gap` m ahead.

var _db: DataDB


func after_each() -> void:
	SimTestUtil.cleanup()


## Fixture match: t_med (plates 100 / 50 / 20 mm, slope 0), gun with the flat pen `pen` mm (ADR 0045), sight 400 m; tank 0 at the
## origin (team 0), tank 1 `gap` m ahead (team 1).
func _pair(gap: float, front_slope_deg: float = 0.0, four_seats: bool = false, pen: float = 140.0) -> Dictionary:
	var opts := {
		"gun_mut": func(g: Dictionary) -> void: g["ammo"]["ap"]["pen_mm"] = pen,
		"sim_mut": func(d: Dictionary) -> void: d["vision"]["default_m"] = 400,
		"tank_mut": func(_id: String, t: Dictionary) -> void: t["armour"]["front"]["slope_deg"] = front_slope_deg,
		"map_mut": func(m: Dictionary) -> void:
			if four_seats:
				m["starts"]["a"] = [
					{"team": 0, "pos": [0, 50], "heading_deg": 0}, {"team": 0, "pos": [20, 50], "heading_deg": 0},
					{"team": 1, "pos": [0, -50], "heading_deg": 180}, {"team": 1, "pos": [20, -50], "heading_deg": 180}],
	}
	var db := SimTestUtil.new_db(opts)
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.add_seat(0, "t_med")
	if four_seats:
		setup.add_seat(0, "t_med")
	setup.add_seat(1, "t_med")
	if four_seats:
		setup.add_seat(1, "t_med")
	var m := Match.new(db, setup, 1)
	SimTestUtil.place(m, 0, Vector2.ZERO, 0.0)
	var enemy := 3 if four_seats else 1
	SimTestUtil.place(m, enemy, Vector2(0, -gap), 180.0)
	var sight := SightView.new(0, 0)
	sight.refresh(m.state)
	return {"db": db, "match": m, "sight": sight, "enemy": enemy}


func _verdicts(stats: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for a: Dictionary in stats["armour"]:
		out.append(str(a["verdict"]))
	return out


func _stats(p: Dictionary, id: int) -> Dictionary:
	var m: Match = p["match"]
	return TankStats.of(m.state.tanks[0], m.state.tanks[id], m.rules.armour)


func test_enemy_verdicts_follow_what_your_gun_does_to_each_face() -> void:
	var p := _pair(50.0, 0.0, false, 125.0)   # pen 125 mm: pens the 100 mm front
	var c := _stats(p, p["enemy"])
	assert_eq(_verdicts(c), ["pen", "pen", "pen"] as Array[String])
	assert_eq([c["armour"][0]["mm"], c["armour"][1]["mm"], c["armour"][2]["mm"]], [100, 50, 20], "square-on, no slope")
	assert_eq(c["armour"][0]["face"], "front")
	p = _pair(130.0, 0.0, false, 85.0)   # pen 85 mm: partial on the front (r 0.85), pen on the side
	assert_eq(_verdicts(_stats(p, p["enemy"])), ["partial", "pen", "pen"] as Array[String])
	p = _pair(190.0, 60.0, false, 55.0)   # front sloped 60 deg = 200 mm effective: r 0.275, below the last curve point = no pen
	assert_eq(_verdicts(_stats(p, p["enemy"])), ["none", "pen", "pen"] as Array[String])


func test_the_verdict_at_the_exact_penetration_border() -> void:
	var p := _pair(100.0, 0.0, false, 100.0)   # pen exactly 100 mm against 100 mm: r = 1 is a pen
	assert_eq(_stats(p, p["enemy"])["armour"][0]["verdict"], "pen")
	p = _pair(200.0, 0.0, false, 50.0)   # r = 0.5: below the real curve's last point 0.7
	assert_eq(_stats(p, p["enemy"])["armour"][0]["verdict"], "none")
	p["match"].rules.armour.damage_curve.assign([[1.0, 1.0], [0.5, 0.2]])   # r = 0.5 is now the last point: still a partial
	assert_eq(_stats(p, p["enemy"])["armour"][0]["verdict"], "partial")
	p = _pair(200.0, 0.0, false, 50.0)
	p["match"].rules.armour.damage_curve.assign([[1.0, 1.0], [0.5000001, 0.2]])   # just above: below the curve
	assert_eq(_stats(p, p["enemy"])["armour"][0]["verdict"], "none")


func test_armour_is_the_effective_value_square_on() -> void:
	var p := _pair(50.0, 60.0, false, 125.0)   # front plate 100 mm sloped 60 deg: 200 mm effective
	var c := _stats(p, p["enemy"])
	assert_eq(c["armour"][0]["mm"], 200)
	assert_eq(c["armour"][0]["verdict"], "none", "pen 125 against 200 mm: r 0.625")
	assert_eq(c["armour"][1]["mm"], 50, "the side is not sloped")


func test_every_verdict_is_what_armour_expected_says() -> void:
	var p := _pair(190.0, 60.0, false, 55.0)
	var m: Match = p["match"]
	var foe := m.state.tanks[p["enemy"]]
	var c := _stats(p, p["enemy"])
	var faces: Array[String] = ["front", "side", "rear"]
	for i in 3:
		var e := Armour.expected(m.state.tanks[0].def.gun, 0.0, foe.def, faces[i], 0.0, m.rules.armour)
		assert_eq(c["armour"][i]["verdict"], "pen" if e["result"] == "pen" else ("partial" if e["result"] == "partial" else "none"), faces[i])
		assert_eq(c["armour"][i]["mm"], roundi(float(e["effective_mm"])), faces[i])


func test_the_own_tank_and_an_ally_have_no_verdict_and_show_their_own_gun() -> void:
	var p := _pair(50.0, 0.0, false, 100.0)
	var own := _stats(p, 0)
	assert_eq(_verdicts(own), ["", "", ""] as Array[String], "no colouring on your own plates")
	assert_eq(own["pen"], 100, "the gun's flat pen, no aim point needed (ADR 0045)")
	assert_eq(own["damage"], 100)
	var p2 := _pair(50.0, 0.0, true)
	SimTestUtil.place(p2["match"], 1, Vector2(20, 0), 0.0)
	var ally := _stats(p2, 1)
	assert_eq(_verdicts(ally), ["", "", ""] as Array[String])
	assert_eq(ally["pen"], 140, "its own gun's flat pen")


func test_another_tanks_prepared_ammo_is_hidden_but_your_own_counts() -> void:
	var p := _pair(50.0)
	var m: Match = p["match"]
	var before := _stats(p, p["enemy"])
	m.state.tanks[p["enemy"]].mods.prep_ammo = "apcr"   # hidden information
	var after := _stats(p, p["enemy"])
	assert_eq(after["pen"], before["pen"], "the enemy's pen is its default ammo's")
	assert_eq(after["damage"], before["damage"])
	m.state.tanks[0].mods.prep_ammo = "apcr"   # your own prepared shot does count (own gun fires it)
	assert_eq(_stats(p, 0)["pen"], roundi(m.state.tanks[0].def.gun.pen_of("apcr")))


func test_speed_and_magazine() -> void:
	var p := _pair(50.0)
	var m: Match = p["match"]
	var c := _stats(p, 0)
	assert_eq(c["speed_kmh"], roundi(m.state.tanks[0].def.max_fwd_mps * 3.6), "the composed top forward speed in km/h")
	assert_eq(c["magazine"], {}, "a one-shot gun has no magazine")
	m.state.tanks[0].def.gun.mag_rounds = 8
	assert_eq(_stats(p, 0)["magazine"], {"rounds": 8})

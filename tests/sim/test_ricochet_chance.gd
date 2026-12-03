extends GutTest
## Ricochet chance (ADR 0050, progression overhaul section 4, "Step 2 ricochet-chance"): a flat chance by tank class that an AP / HEAT shell hitting the
## front of a tank bounces. Pure helpers (`ArmourRules.counts_as_front` / `class_chance`, `Armour.ricochet_chance` / `own_ricochet` / `hit_ricochet_chance`),
## the one conditional draw in `Shells._hit_tank`, the `shell_hit` fields, the predictions (`Armour.expected*`, `ShotPreview.predict_hit`) and the data keys.
## Code-built data (`SimTestUtil`): test tanks front 100 / side 50 / rear 20 mm, role `medium`; the test gun's `ap` round has pen 100 (= the front plate, so the overmatch
## factor is 1), damage 100; the fixture's face multipliers are front 0.8 / side, rear, roof 1.15, the face bonus angle 45 deg, ricochet angle 70 deg.

const TABLE: Dictionary = {"heavy": 0.20, "td_casemate": 0.15, "medium": 0.10, "light": 0.05, "td": 0.05, "support": 0.10}

var _snap: DataDB


func before_all() -> void:
	_snap = EconomyTestUtil.snapshot_db()


func after_each() -> void:
	SimTestUtil.cleanup()
	EconomyTestUtil.cleanup()


# --- helpers ------------------------------------------------------------------------------------------------------------

func _rules(table: Dictionary = TABLE, floor_frac: float = 0.5, cap: float = 0.45) -> ArmourRules:
	var r := ArmourRules.from_dict(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/data_valid/rules/armour.json")))
	r.ricochet_chance_by_class = table.duplicate()
	r.ricochet_chance_floor_frac = floor_frac
	r.ricochet_chance_max = cap
	return r


## A match of the test data: tank 0 shoots, tank 1 (medium, or [param target_mut] edits its data) is the target; the ricochet table is [param table].
func _match(table: Dictionary = {"medium": 0.20}, cap: float = 0.45, seed_value: int = 1, pen: float = 100.0, tank_mut: Callable = Callable()) -> Match:
	var opts := {
		"gun_mut": func(g: Dictionary) -> void:
			g["ammo"]["ap"]["pen_mm"] = pen
			g["ammo"]["he"] = {"pen_mm": pen, "damage_mult": 1.0}
			g["ammo"]["heat"] = {"pen_mm": pen, "damage_mult": 1.0},
	}
	if tank_mut.is_valid():
		opts["tank_mut"] = tank_mut
	var m := SimTestUtil.new_match(opts, [[0, "t_med"], [1, "t_heavy"]], seed_value)
	m.rules.armour.ricochet_chance_by_class = table.duplicate()
	m.rules.armour.ricochet_chance_max = cap
	SimTestUtil.place(m, 0, Vector2(0, 30), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -30), 180.0)
	return m


## One direct hit of tank 0's gun with round [param ammo] on tank 1 at [param face] with the horizontal angle [param h_deg]; returns the `shell_hit` data.
func _hit(m: Match, face: String, h_deg: float, ammo: String = "ap", target_id: int = 1) -> Dictionary:
	var target := m.state.tanks[target_id]
	target.hp = target.def.max_hp
	var s := ShellState.make(0, target.pos, 1.0, Vector2(0, -1), 100.0)
	s.gun = m.state.tanks[0].def.gun
	s.ammo = ammo
	s.id = 900
	var ev: Array[SimEvent] = []
	Shells._hit_tank(s, m.state, m.rules, ev, target, "hull", face, deg_to_rad(h_deg), Vector3(target.pos.x, 1.0, target.pos.y), 10.0)
	var hits := SimTestUtil.of_type(ev, &"shell_hit")
	assert_eq(hits.size(), 1, "one shell_hit")
	return hits[0].data


## True when [param m]'s rng is at the same state after [param action] as before (no draw).
func _no_draw(m: Match, action: Callable) -> bool:
	var before := m.state.rng.state
	action.call()
	return m.state.rng.state == before


# --- the pure rule ------------------------------------------------------------------------------------------------------

func test_counts_as_front_is_the_face_bonus_rule() -> void:
	var r := _rules()
	var limit := r.face_bonus_max_angle_rad
	assert_true(r.counts_as_front("front", 0.0), "the front face")
	assert_true(r.counts_as_front("front", 1.4), "the front face at any angle")
	assert_false(r.counts_as_front("side", 0.0), "a square side")
	assert_false(r.counts_as_front("rear", limit - 1e-6), "just below the limit")
	assert_true(r.counts_as_front("side", limit), "a side hit exactly at the limit is glancing")
	assert_true(r.counts_as_front("rear", limit + 0.1), "a glancing rear hit")
	assert_false(r.counts_as_front("roof", 0.0), "the roof never")
	assert_false(r.counts_as_front("roof", 1.5), "the roof never, whatever the angle")


func test_face_mult_is_unchanged_by_the_refactor() -> void:
	var r := _rules()
	var limit := r.face_bonus_max_angle_rad
	assert_eq(r.face_mult("front", 0.0), 0.8)
	assert_eq(r.face_mult("side", 0.0), 1.15)
	assert_eq(r.face_mult("side", limit), 0.8, "glancing = the front multiplier")
	assert_eq(r.face_mult("rear", limit - 1e-6), 1.15)
	assert_eq(r.face_mult("roof", 1.5), 1.15)


func test_class_chance_lookup() -> void:
	var r := _rules()
	assert_eq(r.class_chance("heavy", false), 0.20)
	assert_eq(r.class_chance("heavy", true), 0.20, "a casemate heavy (Brummbaer) is a heavy")
	assert_eq(r.class_chance("td", true), 0.15, "a casemate TD")
	assert_eq(r.class_chance("td", false), 0.05, "a turreted TD")
	assert_eq(r.class_chance("medium", false), 0.10)
	assert_eq(r.class_chance("light", false), 0.05)
	assert_eq(r.class_chance("support", false), 0.10)
	assert_eq(r.class_chance("scout", false), 0.0, "a class the table does not list")
	assert_eq(_rules({}).class_chance("heavy", false), 0.0, "an empty table: the feature is off")
	assert_eq(_rules({"td": 0.05}).class_chance("td", true), 0.05, "no td_casemate key: the role's value")


func test_own_ricochet_adds_class_items_and_extra() -> void:
	var r := _rules()
	var d := TankDef.new()
	d.role = "td"
	d.casemate = true
	assert_almost_eq(Armour.own_ricochet(d, r), 0.15, 1e-9)
	d.ricochet_add = 0.05
	assert_almost_eq(Armour.own_ricochet(d, r), 0.20, 1e-9, "item points")
	assert_almost_eq(Armour.own_ricochet(d, r, 0.25), 0.45, 1e-9, "Brace")
	assert_eq(Armour.own_ricochet(TankDef.new(), _rules({})), 0.0, "no table, nothing added")


func test_chance_scales_with_overmatch_and_has_a_half_floor() -> void:
	var r := _rules()
	assert_almost_eq(Armour.ricochet_chance(0.20, 100.0, 100.0, 0.0, r), 0.20, 1e-9, "pen = armour: the whole chance")
	assert_almost_eq(Armour.ricochet_chance(0.20, 100.0, 50.0, 0.0, r), 0.20, 1e-9, "under-penetrating: never above own")
	assert_almost_eq(Armour.ricochet_chance(0.20, 100.0, 200.0, 0.0, r), 0.10, 1e-9, "twice the pen: half (also the floor)")
	assert_almost_eq(Armour.ricochet_chance(0.20, 100.0, 150.0, 0.0, r), 0.20 * 100.0 / 150.0, 1e-9, "1.5 x the pen")
	assert_almost_eq(Armour.ricochet_chance(0.20, 100.0, 300.0, 0.0, r), 0.10, 1e-9, "three times the pen: the half floor")
	assert_almost_eq(Armour.ricochet_chance(0.20, 100.0, 0.0, 0.0, r), 0.20, 1e-9, "pen 0: no overmatch")


func test_optics_subtract_but_never_below_the_floor() -> void:
	var r := _rules()
	assert_almost_eq(Armour.ricochet_chance(0.20, 100.0, 100.0, 0.05, r), 0.15, 1e-9)
	assert_almost_eq(Armour.ricochet_chance(0.20, 100.0, 100.0, 0.10, r), 0.10, 1e-9, "down to the floor")
	assert_almost_eq(Armour.ricochet_chance(0.20, 100.0, 100.0, 0.50, r), 0.10, 1e-9, "never below own / 2")
	assert_almost_eq(Armour.ricochet_chance(0.20, 100.0, 100.0, 0.0, _rules(TABLE, 0.25)), 0.20, 1e-9, "the floor fraction is data")
	assert_almost_eq(Armour.ricochet_chance(0.20, 100.0, 100.0, 0.5, _rules(TABLE, 0.25)), 0.05, 1e-9)


func test_chance_is_capped_and_zero_without_own() -> void:
	var r := _rules()
	assert_almost_eq(Armour.ricochet_chance(0.60, 100.0, 100.0, 0.0, r), 0.45, 1e-9, "own 0.6 -> the cap")
	assert_almost_eq(Armour.ricochet_chance(0.60, 100.0, 100.0, 0.0, _rules(TABLE, 0.5, 0.30)), 0.30, 1e-9, "the cap is data")
	assert_eq(Armour.ricochet_chance(0.0, 100.0, 100.0, 0.0, r), 0.0)
	assert_eq(Armour.ricochet_chance(-0.1, 100.0, 100.0, 0.0, r), 0.0, "a negative own chance is none")


func test_hit_ricochet_chance_front_only_he_never_geometric_never() -> void:
	var r := _rules()
	var limit := r.face_bonus_max_angle_rad
	var pen_res := {"result": "pen", "effective_mm": 100.0}
	assert_almost_eq(Armour.hit_ricochet_chance(pen_res, 100.0, "front", 0.0, "ap", 0.2, 0.0, r), 0.20, 1e-9, "front")
	assert_almost_eq(Armour.hit_ricochet_chance(pen_res, 100.0, "front", 0.0, "heat", 0.2, 0.0, r), 0.20, 1e-9, "HEAT too")
	assert_almost_eq(Armour.hit_ricochet_chance(pen_res, 100.0, "side", limit, "ap", 0.2, 0.0, r), 0.20, 1e-9, "a glancing side hit, exactly at the limit")
	assert_almost_eq(Armour.hit_ricochet_chance(pen_res, 100.0, "rear", limit + 0.2, "ap", 0.2, 0.0, r), 0.20, 1e-9, "a glancing rear hit")
	assert_eq(Armour.hit_ricochet_chance(pen_res, 100.0, "side", limit - 1e-6, "ap", 0.2, 0.0, r), 0.0, "a side hit just below the limit")
	assert_eq(Armour.hit_ricochet_chance(pen_res, 100.0, "side", 0.0, "ap", 0.2, 0.0, r), 0.0, "square side")
	assert_eq(Armour.hit_ricochet_chance(pen_res, 100.0, "rear", 0.0, "ap", 0.2, 0.0, r), 0.0, "square rear")
	assert_eq(Armour.hit_ricochet_chance(pen_res, 100.0, "roof", 1.2, "ap", 0.2, 0.0, r), 0.0, "roof")
	assert_eq(Armour.hit_ricochet_chance(pen_res, 100.0, "front", 0.0, "he", 0.2, 0.0, r), 0.0, "HE never")
	assert_eq(Armour.hit_ricochet_chance({"result": "ricochet", "effective_mm": 100.0}, 100.0, "front", 0.0, "ap", 0.2, 0.0, r), 0.0, "already a geometric ricochet")


# --- the draw in Shells._hit_tank -----------------------------------------------------------------------------------------

func test_no_keys_means_no_draw_and_no_chance() -> void:
	var m := _match({})
	var before := m.state.rng.state
	var e := _hit(m, "front", 0.0)
	assert_eq(m.state.rng.state, before, "no rng draw")
	assert_eq(e["result"], "pen")
	assert_eq(e["ricochet_chance"], 0.0)
	assert_false(e.has("cause"), "no cause on a non-ricochet")
	var plain := SimTestUtil.new_match({}, [[0, "t_med"], [1, "t_med"]])
	assert_true(plain.rules.armour.ricochet_chance_by_class.is_empty(), "data without the keys: empty table")
	assert_eq(plain.rules.armour.ricochet_chance_floor_frac, 0.5)
	assert_eq(plain.rules.armour.ricochet_chance_max, 0.45)


func test_a_front_hit_with_a_chance_draws_exactly_once() -> void:
	var m := _match({"medium": 0.20})
	var ref := RandomNumberGenerator.new()
	ref.state = m.state.rng.state
	ref.randf()
	var e := _hit(m, "front", 0.0)
	assert_eq(m.state.rng.state, ref.state, "exactly one randf")
	assert_almost_eq(float(e["ricochet_chance"]), 0.20, 1e-9, "the chance of the event")


func test_a_drawn_bounce_does_no_damage_and_says_why() -> void:
	var m := _match({"medium": 1.0}, 1.0)   # chance 1: the draw always succeeds
	var e := _hit(m, "front", 0.0)
	assert_eq(e["result"], "ricochet")
	assert_eq(e["cause"], "chance")
	assert_eq(e["damage"], 0)
	assert_eq(m.state.tanks[1].hp, m.state.tanks[1].def.max_hp, "no damage taken")
	assert_eq(e["ricochet_chance"], 1.0)


func test_a_chance_that_does_not_come_up_is_a_normal_hit() -> void:
	var m := _match({"medium": 0.20})
	var none := 0
	var bounce := 0
	for i in 60:
		var e := _hit(m, "front", 0.0)
		if e["result"] == "ricochet":
			bounce += 1
		else:
			none += 1
			assert_eq(e["result"], "pen")
			assert_eq(e["damage"], 80, "100 x the front multiplier 0.8")
			assert_false(e.has("cause"))
	assert_gt(none, 0)
	assert_gt(bounce, 0, "with 60 hits at 20 % both happen (fixed seed)")


func test_statistical_rate_follows_the_chance() -> void:
	var m := _match({"medium": 0.20})
	var n := 2000
	var bounces := 0
	for i in n:
		if _hit(m, "front", 0.0)["result"] == "ricochet":
			bounces += 1
	assert_between(float(bounces) / float(n), 0.16, 0.24, "20 %% of 2000 hits (generous bound), got %d" % bounces)


func test_same_seed_same_bounces() -> void:
	var seqs: Array[String] = []
	for seed_value in [7, 7, 8]:
		var m := _match({"medium": 0.30}, 0.45, seed_value)
		var s := ""
		for i in 80:
			s += "r" if _hit(m, "front", 0.0)["result"] == "ricochet" else "p"
		seqs.append(s)
	assert_eq(seqs[0], seqs[1], "same seed, same bounces")
	assert_ne(seqs[0], seqs[2], "another seed, another sequence")


func test_overmatch_lowers_the_chance_in_a_hit() -> void:
	var m := _match({"medium": 0.20}, 0.45, 1, 200.0)   # pen 200 against 100 mm
	var e := _hit(m, "front", 0.0)
	assert_almost_eq(float(e["ricochet_chance"]), 0.10, 1e-9, "twice the pen: half the chance")
	m = _match({"medium": 0.20}, 0.45, 1, 600.0)
	assert_almost_eq(float(_hit(m, "front", 0.0)["ricochet_chance"]), 0.10, 1e-9, "the half floor")


func test_face_cases_in_a_hit() -> void:
	var m := _match({"medium": 0.20})
	assert_almost_eq(float(_hit(m, "front", 0.0)["ricochet_chance"]), 0.20 * minf(1.0, 100.0 / 100.0), 1e-9, "front")
	# side plate 50 mm: a glancing hit at 50 deg has effective 50 / cos 50 = 77.8 mm, pen 100: still above the effective mm
	assert_gt(float(_hit(m, "side", 50.0)["ricochet_chance"]), 0.0, "glancing side")
	assert_gt(float(_hit(m, "rear", 50.0)["ricochet_chance"]), 0.0, "glancing rear")
	assert_eq(float(_hit(m, "side", 10.0)["ricochet_chance"]), 0.0, "square side")
	assert_eq(float(_hit(m, "rear", 0.0)["ricochet_chance"]), 0.0, "square rear")
	assert_eq(float(_hit(m, "roof", 0.0)["ricochet_chance"]), 0.0, "roof")
	var before := m.state.rng.state
	_hit(m, "side", 10.0)
	_hit(m, "roof", 0.0)
	assert_eq(m.state.rng.state, before, "no draw where the chance is 0")


func test_the_exact_face_border_counts_as_front() -> void:
	var m := _match({"medium": 0.20})
	var limit_deg := rad_to_deg(m.rules.armour.face_bonus_max_angle_rad)
	assert_gt(float(_hit(m, "side", limit_deg)["ricochet_chance"]), 0.0, "exactly 45 deg: glancing")
	assert_eq(float(_hit(m, "side", limit_deg - 0.01)["ricochet_chance"]), 0.0, "just below it: square enough")


func test_he_never_bounces_and_never_draws() -> void:
	var m := _match({"medium": 1.0}, 1.0)
	var before := m.state.rng.state
	var e := _hit(m, "front", 0.0, "he")
	assert_eq(m.state.rng.state, before, "no draw for HE")
	assert_eq(e["ricochet_chance"], 0.0)
	assert_ne(e["result"], "ricochet")


func test_heat_can_bounce_like_ap() -> void:
	var m := _match({"medium": 1.0}, 1.0)
	var e := _hit(m, "front", 0.0, "heat")
	assert_eq(e["result"], "ricochet")
	assert_eq(e["cause"], "chance")


func test_a_geometric_ricochet_keeps_its_cause_and_makes_no_draw() -> void:
	var m := _match({"medium": 1.0}, 1.0)
	var before := m.state.rng.state
	var e := _hit(m, "side", 80.0)   # theta 80 deg > 70, pen 100 < 3 x 50 mm: the old ricochet, decided first
	assert_eq(e["result"], "ricochet")
	assert_eq(e["cause"], "geometric")
	assert_eq(e["ricochet_chance"], 0.0, "no chance applied")
	assert_eq(m.state.rng.state, before, "no draw")


func test_items_brace_and_optics_change_the_chance_of_a_hit() -> void:
	var m := _match({"medium": 0.20})
	var target := m.state.tanks[1]
	target.def.ricochet_add = 0.05
	assert_almost_eq(float(_hit(m, "front", 0.0)["ricochet_chance"]), 0.25, 1e-9, "item points")
	target.mods.ricochet_add = 0.25
	assert_almost_eq(float(_hit(m, "front", 0.0)["ricochet_chance"]), 0.45, 1e-9, "Brace: 0.5 capped to 0.45")
	target.mods.ricochet_add = 0.0
	target.def.ricochet_add = 0.0
	m.state.tanks[0].def.gun.ricochet_optics = 0.05
	assert_almost_eq(float(_hit(m, "front", 0.0)["ricochet_chance"]), 0.15, 1e-9, "optics")
	m.state.tanks[0].def.gun.ricochet_optics = 0.5
	assert_almost_eq(float(_hit(m, "front", 0.0)["ricochet_chance"]), 0.10, 1e-9, "optics never below the half floor")


func test_class_by_role_in_a_hit() -> void:
	var m := _match(TABLE, 0.45, 1, 100.0, func(id: String, d: Dictionary) -> void:
		if id == "t_heavy":
			d["role"] = "heavy"
		elif id == "t_case":
			d["role"] = "td")
	assert_almost_eq(float(_hit(m, "front", 0.0)["ricochet_chance"]), 0.20, 1e-9, "heavy")
	var c := SimTestUtil.new_match({"tank_mut": func(id: String, d: Dictionary) -> void:
		if id == "t_case":
			d["role"] = "td"}, [[0, "t_med"], [1, "t_case"]])
	c.rules.armour.ricochet_chance_by_class = TABLE.duplicate()
	assert_almost_eq(float(_hit(c, "front", 0.0)["ricochet_chance"]), 0.15 * minf(1.0, 100.0 / 140.0), 1e-9, "casemate TD 15 % x overmatch (pen 140)")


func test_a_bounced_hit_deals_no_damage_and_no_kill() -> void:
	# the result string handed on to Abilities.modify_damage / after_hit is the final one (`ricochet`): nothing is taken, nobody dies
	var m := _match({"medium": 1.0}, 1.0)
	m.state.tanks[1].hp = 1
	var s := ShellState.make(0, m.state.tanks[1].pos, 1.0, Vector2(0, -1), 100.0)
	s.gun = m.state.tanks[0].def.gun
	s.ammo = "ap"
	s.id = 903
	var ev: Array[SimEvent] = []
	var dead := Shells._hit_tank(s, m.state, m.rules, ev, m.state.tanks[1], "hull", "front", 0.0, Vector3(0.0, 1.0, -30.0), 10.0)
	assert_null(dead, "a bounce does not kill")
	assert_eq(m.state.tanks[1].hp, 1)
	assert_true(m.state.tanks[1].alive)


func test_splash_never_draws_and_keeps_its_event_shape() -> void:
	var m := _match({"medium": 1.0}, 1.0)
	var target := m.state.tanks[1]
	var s := ShellState.make(0, target.pos, 1.0, Vector2(0, -1), 100.0)
	s.gun = m.state.tanks[0].def.gun
	s.ammo = "he"
	s.id = 901
	var ev: Array[SimEvent] = []
	var before := m.state.rng.state
	Shells._hit_tank(s, m.state, m.rules, ev, target, "hull", "roof", 0.0, Vector3(target.pos.x, 1.0, target.pos.y), 2.0, 0.5)
	assert_eq(m.state.rng.state, before, "a splash makes no draws")
	var sp := SimTestUtil.of_type(ev, &"splash_hit")
	assert_eq(sp.size(), 1)
	assert_false(sp[0].data.has("ricochet_chance"), "the splash event is unchanged")
	assert_false(sp[0].data.has("cause"))


# --- wave units and structures ------------------------------------------------------------------------------------------

func _unit_match() -> Match:
	var m := EconomyTestUtil.new_match(_snap, [[0, "pz2"], [1, "stuart"]])
	m.rules.armour.ricochet_chance_by_class = TABLE.duplicate()
	m.rules.armour.ricochet_chance_max = 1.0
	m.rules.armour.pen_spread_frac = 0.0
	m.rules.armour.damage_spread_frac = 0.0
	return m


func _shell(m: Match) -> ShellState:
	var s := ShellState.make(0, Vector2.ZERO, 1.0, Vector2(1, 0), 100.0)
	s.gun = m.state.tanks[0].def.gun
	s.ammo = s.gun.default_ammo
	s.id = 902
	return s


func test_wave_units_and_structures_never_get_a_chance_or_a_draw() -> void:
	var m := _unit_match()
	var u := EconomyTestUtil.add_unit(m, "m3_halftrack", 1, Vector2(0, 140))
	var b := m.state.structure_of_obstacle("bunker_hq_e_s")
	for target: UnitState in [u, b]:
		var ev: Array[SimEvent] = []
		var before := m.state.rng.state
		Shells._damage_unit(_shell(m), target, m.state, m.rules, ev, "front", 0.0, Vector3(target.pos.x, 1.0, target.pos.y), 10.0, "hull")
		assert_eq(m.state.rng.state, before, "no draw (%s)" % ("structure" if target.is_structure() else "unit"))
		var hits := SimTestUtil.of_type(ev, &"shell_hit")
		assert_eq(hits.size(), 1)
		assert_eq(hits[0].data["ricochet_chance"], 0.0)
		assert_ne(hits[0].data["result"], "ricochet")
		assert_false(hits[0].data.has("cause"))


func test_a_geometric_ricochet_on_a_wave_unit_has_cause_geometric() -> void:
	var m := _unit_match()
	m.rules.armour.overmatch_ratio = 1000.0   # the angle rule alone decides
	var u := EconomyTestUtil.add_unit(m, "m3_halftrack", 1, Vector2(0, 140))
	var ev: Array[SimEvent] = []
	Shells._damage_unit(_shell(m), u, m.state, m.rules, ev, "front", deg_to_rad(80.0), Vector3(u.pos.x, 1.0, u.pos.y), 10.0, "hull")
	var e := SimTestUtil.of_type(ev, &"shell_hit")[0].data
	assert_eq(e["result"], "ricochet")
	assert_eq(e["cause"], "geometric")
	assert_eq(e["ricochet_chance"], 0.0)


# --- predictions --------------------------------------------------------------------------------------------------------

func test_expected_shows_the_chance_front_only() -> void:
	var m := _match({"medium": 0.20})
	var gun := m.state.tanks[0].def.gun
	var tank := m.state.tanks[1].def
	var r := m.rules.armour
	var front := Armour.expected(gun, 30.0, tank, "front", 0.0, r)
	assert_almost_eq(float(front["ricochet_chance"]), 0.20, 1e-9)
	assert_eq(front["damage"], 80, "damage = what it does if it does not bounce")
	assert_eq(float(Armour.expected(gun, 30.0, tank, "side", 0.0, r)["ricochet_chance"]), 0.0, "square side")
	assert_gt(float(Armour.expected(gun, 30.0, tank, "side", deg_to_rad(50.0), r)["ricochet_chance"]), 0.0, "glancing side")
	assert_eq(float(Armour.expected(gun, 30.0, tank, "roof", 0.0, r)["ricochet_chance"]), 0.0)
	assert_almost_eq(float(Armour.expected(gun, 30.0, tank, "front", 0.0, r, "", 0.10)["ricochet_chance"]), 0.30, 1e-9, "own_extra")
	assert_eq(float(Armour.expected(gun, 30.0, tank, "front", 0.0, _rules({}))["ricochet_chance"]), 0.0, "off without the table")


func test_expected_vs_tank_includes_the_targets_brace_points() -> void:
	var m := _match({"medium": 0.20})
	var gun := m.state.tanks[0].def.gun
	var shooter := m.state.tanks[0]
	var target := m.state.tanks[1]
	var plain := Armour.expected_vs_tank(gun, shooter.muzzle(), target, m.rules.armour)
	assert_eq(plain["face"], "front")
	assert_almost_eq(float(plain["ricochet_chance"]), 0.20, 1e-9)
	target.mods.ricochet_add = 0.15
	var braced := Armour.expected_vs_tank(gun, shooter.muzzle(), target, m.rules.armour)
	assert_almost_eq(float(braced["ricochet_chance"]), 0.35, 1e-9, "Brace shows")


func test_expected_per_face_shows_front_and_zero_for_a_face_turned_away() -> void:
	var m := _match({"medium": 0.20})
	var gun := m.state.tanks[0].def.gun
	var per := Armour.expected_per_face(gun, m.state.tanks[0].muzzle(), m.state.tanks[1], m.rules.armour)
	assert_almost_eq(float(per["hull"]["front"]["ricochet_chance"]), 0.20, 1e-9)
	assert_eq(float(per["hull"]["side"]["ricochet_chance"]), 0.0, "head on, the side is not seen")
	assert_eq(float(per["hull"]["rear"]["ricochet_chance"]), 0.0)
	m.state.tanks[1].mods.ricochet_add = 0.10
	per = Armour.expected_per_face(gun, m.state.tanks[0].muzzle(), m.state.tanks[1], m.rules.armour)
	assert_almost_eq(float(per["hull"]["front"]["ricochet_chance"]), 0.30, 1e-9, "Brace per face")
	# seen from the front-side: the front at 26.6 deg and the side at 63.4 deg (glancing, at or above 45: like the front)
	SimTestUtil.place(m, 0, Vector2(30, 30), 0.0)
	per = Armour.expected_per_face(gun, m.state.tanks[0].muzzle(), m.state.tanks[1], m.rules.armour)
	assert_true(per["hull"]["side"]["visible"])
	assert_gt(float(per["hull"]["side"]["ricochet_chance"]), 0.0, "a glancing side")
	assert_eq(float(per["hull"]["rear"]["ricochet_chance"]), 0.0, "the rear is turned away")


func test_predict_hit_reports_the_chance() -> void:
	var m := _match({"medium": 0.20})
	var shooter := m.state.tanks[0]
	var pv := {"end_kind": "tank", "end_id": 1, "hit_face": "front", "hit_h": 0.0, "hit_distance_m": 30.0, "hit_part": "hull"}
	var p := ShotPreview.predict_hit(m.state, shooter, pv, m.rules)
	assert_true(p["hit"])
	assert_almost_eq(float(p["ricochet_chance"]), 0.20, 1e-9)
	assert_eq(p["damage"], 80)
	m.state.tanks[1].mods.ricochet_add = 0.10
	assert_almost_eq(float(ShotPreview.predict_hit(m.state, shooter, pv, m.rules)["ricochet_chance"]), 0.30, 1e-9, "target mods included")
	shooter.def.gun.ricochet_optics = 0.05
	assert_almost_eq(float(ShotPreview.predict_hit(m.state, shooter, pv, m.rules)["ricochet_chance"]), 0.25, 1e-9, "the shooter's optics")
	pv["hit_face"] = "side"
	assert_eq(float(ShotPreview.predict_hit(m.state, shooter, pv, m.rules)["ricochet_chance"]), 0.0, "square side")
	pv["hit_face"] = "front"
	shooter.mods.prep_ammo = "he"
	assert_eq(float(ShotPreview.predict_hit(m.state, shooter, pv, m.rules)["ricochet_chance"]), 0.0, "HE (a prepared round)")


func test_unit_and_structure_predictions_have_chance_zero() -> void:
	var m := _unit_match()
	var u := EconomyTestUtil.add_unit(m, "m3_halftrack", 1, Vector2(0, 140))
	var r := ShotPreview._unit_result(u, "unit", "front", 0.0, "hull", 20.0, m.state.tanks[0], m.rules)
	assert_eq(r["ricochet_chance"], 0.0)


# --- data ---------------------------------------------------------------------------------------------------------------

func test_the_shipped_data_has_the_keys_and_the_loader_reads_them() -> void:
	# live data on purpose: the shipped table is the point of this test; asserts structure and the values David decided
	var db := EconomyTestUtil.load_db()
	var d: Dictionary = db.rules("armour")
	assert_true(d.has("ricochet_chance_by_class"))
	var r := ArmourRules.from_dict(d)
	assert_eq(r.class_chance("heavy", false), 0.20)
	assert_eq(r.class_chance("td", true), 0.15)
	assert_eq(r.class_chance("medium", false), 0.10)
	assert_eq(r.class_chance("light", false), 0.05)
	assert_eq(r.class_chance("td", false), 0.05)
	assert_eq(r.ricochet_chance_floor_frac, 0.5)
	assert_eq(r.ricochet_chance_max, 0.45)
	assert_true((d["estimated"] as Array).has("ricochet_chance_by_class"))


func test_the_validator_checks_the_keys() -> void:
	var bad_class := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		files["rules/armour.json"]["ricochet_chance_by_class"] = {"heavy": 0.2, "wizard": 0.1})
	assert_false((bad_class["errors"] as PackedStringArray).is_empty(), "an unknown class")
	assert_true(str(bad_class["errors"]).contains("ricochet_chance_by_class.wizard"))
	var too_big := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		files["rules/armour.json"]["ricochet_chance_by_class"] = {"heavy": 20})
	assert_true(str(too_big["errors"]).contains("ricochet_chance_by_class.heavy"), "20 is a percent, not a fraction")
	var bad_max := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		files["rules/armour.json"]["ricochet_chance_max"] = 1.5)
	assert_true(str(bad_max["errors"]).contains("ricochet_chance_max"))
	var ok := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		files["rules/armour.json"]["ricochet_chance_by_class"] = TABLE.duplicate()
		files["rules/armour.json"]["ricochet_chance_floor_frac"] = 0.5
		files["rules/armour.json"]["ricochet_chance_max"] = 0.45)
	assert_true((ok["errors"] as PackedStringArray).is_empty(), str(ok["errors"]))

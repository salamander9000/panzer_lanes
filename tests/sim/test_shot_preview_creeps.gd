extends GutTest
## ShotPreview.predict_unit_hit / predict_structure_hit / predict_any (ADR 0048 point 10): what a shot would do to a wave vehicle or an enemy
## structure, by the sim's own steps, must equal what a real shell then does (same result, damage, effective armour). Real data on lanes_01
## (team 0 west, heading 90 = east); the pen spread is turned off so the real shell has the base pen the prediction uses.

var _db: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.load_db()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


func _match() -> Match:
	var m := EconomyTestUtil.new_match(_db, [[0, "m4_75"], [1, "m4_75"]])
	m.rules.armour.pen_spread_frac = 0.0
	m.rules.armour.damage_spread_frac = 0.0
	SimTestUtil.place(m, 0, Vector2(0, -140), 0.0)   # parked out of the way
	SimTestUtil.place(m, 1, Vector2(0, 140), 180.0)
	return m


## `{view, pv}` of tank 0 aiming at [param aim], the team's view (fair: an unseen enemy is absent).
func _aim(m: Match, aim: Vector2, shooter_id: int = 0) -> Dictionary:
	var shooter := m.state.tanks[shooter_id]
	var seen: Array[int] = []
	var view := ShotPreview.view_state(m.state, shooter.team, seen)
	return {"view": view, "pv": ShotPreview.preview(view, shooter, aim, m.rules)}


func _shell_hits(m: Match, aim: Vector2, shooter_id: int = 0) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for i in 40:
		for e in m.step({shooter_id: TankCommand.make(0.0, 0.0, aim, true)}):
			if e.type == &"shell_hit":
				out.append(e)
	return out


func _enemy_unit(m: Match, at: Vector2, heading_deg: float) -> UnitState:
	var u := EconomyTestUtil.add_unit(m, "m3_halftrack", 1, at)
	u.def.speed_mps = 0.0
	u.reload_left_s = 1.0e9
	u.heading = deg_to_rad(heading_deg)
	u.gun_yaw = u.heading
	return u


func test_a_unit_prediction_equals_the_real_shell() -> void:
	for facing in [270.0, 0.0]:   # its front towards us, then its side
		var m := _match()
		SimTestUtil.place(m, 0, Vector2(-100, 0), 90.0)
		var u := _enemy_unit(m, Vector2(-65, 0), facing)
		var a := _aim(m, u.pos)
		var pv: Dictionary = a["pv"]
		assert_eq(pv["end_kind"], "unit", "the line ends on the unit (facing %s)" % facing)
		var p := ShotPreview.predict_unit_hit(a["view"], m.state.tanks[0], pv, m.rules)
		assert_true(p["hit"])
		assert_eq(p["kind"], "unit")
		assert_eq(p["unit"], u.id)
		var hits := _shell_hits(m, u.pos)
		assert_gt(hits.size(), 0, "the real shell hit")
		var d := hits[0].data
		assert_eq(int(d["unit"]), u.id)
		assert_eq(p["result"], d["result"], "same result (facing %s)" % facing)
		assert_eq(int(p["damage"]), int(d["damage"]), "same damage")
		assert_almost_eq(float(p["effective_mm"]), float(d["effective_mm"]), 0.001)
		assert_almost_eq(float(p["r"]), float(d["r"]), 0.0001)
		assert_eq(p["face"], d["face"])


func test_an_unseen_or_friendly_unit_has_no_prediction() -> void:
	var m := _match()
	SimTestUtil.place(m, 0, Vector2(-100, 0), 90.0)
	var u := _enemy_unit(m, Vector2(-65, 0), 270.0)
	var a := _aim(m, u.pos)
	# the same flight against a view that does not hold the unit: the fair view has nothing to hit (the unit is absent)
	var empty := MatchState.new()
	assert_false(ShotPreview.predict_unit_hit(empty, m.state.tanks[0], a["pv"], m.rules)["hit"], "an unseen unit is absent")
	# a unit of the shooter's own team is passed through
	var ally := EconomyTestUtil.add_unit(m, "m3_halftrack", 0, Vector2(-80, 0))
	var pv_fake: Dictionary = (a["pv"] as Dictionary).duplicate()
	pv_fake["end_id"] = str(ally.id)
	assert_false(ShotPreview.predict_unit_hit(a["view"], m.state.tanks[0], pv_fake, m.rules)["hit"], "an ally gives nothing")
	# a path that ends on the ground is no hit
	var m2 := _match()
	SimTestUtil.place(m2, 0, Vector2(-100, 0), 90.0)
	var ground := _aim(m2, Vector2(-70, 0))
	assert_ne(ground["pv"]["end_kind"], "unit")
	assert_false(ShotPreview.predict_any(ground["view"], m2.state.tanks[0], ground["pv"], m2.rules)["hit"])


func test_a_structure_prediction_equals_the_real_shell() -> void:
	var m := _match()
	var bunker := m.state.structure_of_obstacle("bunker_hq_w_n")   # team 0's: seat 1 (team 1) shoots it
	assert_not_null(bunker)
	SimTestUtil.place(m, 1, bunker.pos + Vector2(34, 0), 270.0)
	var a := _aim(m, bunker.pos, 1)
	var pv: Dictionary = a["pv"]
	assert_eq(pv["end_kind"], "obstacle", "the line ends on the bunker's obstacle")
	var p := ShotPreview.predict_structure_hit(a["view"], m.state.tanks[1], pv, m.rules, m.state)
	if not p["hit"]:   # the bunker is out of the team's sight at this spot: nothing to compare
		fail_test("the structure was not in the fair view: %s" % str(p))
		return
	assert_eq(p["kind"], "structure")
	assert_eq(p["unit"], bunker.id)
	var hits := _shell_hits(m, bunker.pos, 1)
	assert_gt(hits.size(), 0, "the real shell hit the bunker")
	var d := hits[0].data
	assert_eq(int(d["unit"]), bunker.id)
	assert_eq(p["result"], d["result"])
	assert_eq(int(p["damage"]), int(d["damage"]))
	assert_almost_eq(float(p["effective_mm"]), float(d["effective_mm"]), 0.001)
	var any := ShotPreview.predict_any(a["view"], m.state.tanks[1], pv, m.rules, m.state)
	assert_eq(any["kind"], "structure", "predict_any dispatches on the end")


func test_a_friendly_structure_is_passed_and_a_shut_hq_is_immune() -> void:
	var m := _match()
	var bunker := m.state.structure_of_obstacle("bunker_hq_w_n")
	SimTestUtil.place(m, 1, bunker.pos + Vector2(34, 0), 270.0)
	var a := _aim(m, bunker.pos, 1)
	# its own team's bunker: no prediction (a shell flies through it)
	assert_false(ShotPreview.predict_structure_hit(a["view"], m.state.tanks[0], a["pv"], m.rules, m.state)["hit"], "own team")
	# the enemy HQ, held in a hand-made view and a made-up path end (the HQ is far from this spot)
	var hq := m.state.hq_of(0)
	var view := MatchState.new()
	view.copy_structure_index(m.state)
	view.units.append(hq)
	var pv: Dictionary = (a["pv"] as Dictionary).duplicate()
	pv["end_kind"] = "obstacle"
	pv["end_id"] = hq.objective_id
	m.state.match_rules.hq_needs_depot = true
	for dep in m.state.depots:
		dep.owner = dep.map_team   # nobody has taken one of its depots: the gate is shut
	var shut := ShotPreview.predict_structure_hit(view, m.state.tanks[1], pv, m.rules, m.state)
	assert_false(shut["hit"], "a shut HQ takes no damage")
	assert_true(shut["immune"], "and the answer says why")
	assert_eq(shut["unit"], hq.id)
	for dep in m.state.depots:
		if dep.map_team == 0:
			dep.owner = 1   # the enemy holds one: the gate opens
			break
	var open := ShotPreview.predict_structure_hit(view, m.state.tanks[1], pv, m.rules, m.state)
	assert_true(open["hit"], "an open HQ takes the shot")
	assert_eq(open["unit"], hq.id)
	for dep in m.state.depots:
		dep.owner = dep.map_team   # shut again
	assert_true(ShotPreview.predict_structure_hit(view, m.state.tanks[1], pv, m.rules)["hit"], "without the match state the gate is not asked")
	hq.alive = false
	assert_false(ShotPreview.predict_structure_hit(view, m.state.tanks[1], pv, m.rules, m.state)["hit"], "a destroyed structure is no target")

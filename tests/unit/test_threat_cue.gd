extends GutTest
## The threat cue's rules (ADR 0043): a visible enemy gun bears on the own tank when it is in range, points at it within the data tolerance
## plus the hull's angular size, and its shell flight is not stopped by a house; the colour is what its gun does to the face it hits.
## Fixture: SimTestUtil `t_med` (hull 6 x 3 m, bound radius 3.35 m, armour front 100 / side 50 / rear 20 mm), gun `g_test` (pen 150 / 100 / 50 mm
## at 0 / 100 / 200 m, damage 100, range 200 m). Own tank = 0 at (0, 50), the enemy = 1 on x = 0 to the north (north is -z).

var _cfg: Dictionary


func before_all() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	_cfg = db.view("hud")["threat_cue"]


func after_each() -> void:
	SimTestUtil.cleanup()


## Own front 400 / side 150 / rear 20 mm so the three results differ (flat pen 140 mm): front no pen, side partial, rear pen.
func _match(obstacles: Array = [], seats: Array = [[0, "t_med"], [1, "t_med"]]) -> Match:
	return SimTestUtil.new_match({
		"tank_mut": func(_id: String, d: Dictionary) -> void:
			d["armour"]["front"] = {"mm": 400, "slope_deg": 0}
			d["armour"]["side"] = {"mm": 150, "slope_deg": 0},
		"map_mut": func(m: Dictionary) -> void:
			for o: Dictionary in obstacles:
				(m["obstacles"] as Array).append(o)
			if seats.size() > 2:   # a second start for the team of the ally
				(m["starts"]["a"] as Array).append({"team": 0, "pos": [10, 50], "heading_deg": 0}),
	}, seats)


## Own tank at (0, 50) looking [param own_heading] degrees; the enemy [param dist] m to the north, its gun pointing [param aim_off_deg] off the
## line to the own tank.
func _place(m: Match, dist: float = 100.0, aim_off_deg: float = 0.0, own_heading: float = 0.0) -> void:
	SimTestUtil.place(m, 0, Vector2(0, 50), own_heading)
	SimTestUtil.place(m, 1, Vector2(0, 50.0 - dist), 180.0)
	var e := m.state.tanks[1]
	e.turret_yaw = deg_to_rad(180.0 + aim_off_deg)


func _eval(m: Match, seen: Array[int] = [1]) -> Array[Dictionary]:
	return ThreatCue.evaluate(m, m.state.tanks[0], seen, null, _cfg)


# --- bearing -----------------------------------------------------------------------------------------------------------------

func test_a_gun_pointing_at_you_bears() -> void:
	var m := _match()
	_place(m)
	var th := _eval(m)
	assert_eq(th.size(), 1)
	assert_eq(th[0]["id"], 1)


func test_the_bearing_tolerance_is_the_data_one_plus_the_hull_size() -> void:
	var m := _match()
	_place(m)
	var e := m.state.tanks[1]
	var me := m.state.tanks[0]
	var half := rad_to_deg(atan2(me.def.bound_radius_m, e.pivot().distance_to(me.pos)))
	var edge := float(_cfg["bearing_tol_deg"]) + half
	_place(m, 100.0, edge - 0.3)
	assert_true(ThreatCue.bears_on(m.state.tanks[1], me, deg_to_rad(float(_cfg["bearing_tol_deg"]))), "just inside the tolerance")
	assert_eq(_eval(m).size(), 1)
	_place(m, 100.0, edge + 0.3)
	assert_false(ThreatCue.bears_on(m.state.tanks[1], me, deg_to_rad(float(_cfg["bearing_tol_deg"]))), "just outside")
	assert_eq(_eval(m).size(), 0)
	_place(m, 100.0, -(edge + 0.3))
	assert_eq(_eval(m).size(), 0, "the other side too")
	_place(m, 100.0, 90.0)
	assert_eq(_eval(m).size(), 0, "a gun pointing across is no threat")


func test_a_gun_pointing_away_is_no_threat() -> void:
	var m := _match()
	_place(m, 100.0, 180.0)
	assert_eq(_eval(m).size(), 0)


# --- range, sight, line of fire ----------------------------------------------------------------------------------------------

func test_out_of_range_is_no_threat_and_the_range_edge_counts() -> void:
	var m := _match()
	_place(m, 100.0)
	var e := m.state.tanks[1]
	# the range is measured from the muzzle (3 m barrel + 0.5 m pivot offset ahead of the tank centre)
	var reach := e.def.gun.max_range_m
	var d_in := reach + e.pos.distance_to(e.muzzle()) - 0.5   # own centre 0.5 m inside the range
	SimTestUtil.place(m, 1, Vector2(0, 50.0 - d_in), 180.0)
	assert_eq(_eval(m).size(), 1, "inside the gun range")
	SimTestUtil.place(m, 1, Vector2(0, 50.0 - d_in - 1.0), 180.0)
	assert_eq(_eval(m).size(), 0, "past the gun range")


func test_an_enemy_the_team_does_not_see_is_never_looked_at() -> void:
	var m := _match()
	_place(m)
	assert_eq(_eval(m, []).size(), 0, "a gun on you that you cannot see is not drawn (fair view, ADR 0016)")
	assert_eq(_eval(m, [1]).size(), 1)


func test_a_house_in_the_line_of_fire_hides_the_threat_a_low_wall_does_not() -> void:
	var house := SimTestUtil.box("house", "high", Vector2(0, 0), 20.0, 4.0)
	var m := _match([house])
	_place(m)
	assert_eq(_eval(m).size(), 0, "the shell would hit the house")
	var wall := SimTestUtil.box("wall", "low", Vector2(0, 0), 20.0, 1.0)
	var m2 := _match([wall])
	_place(m2)
	assert_eq(_eval(m2).size(), 1, "a low wall does not stop the flat shot")


func test_with_the_culled_map_the_answer_is_the_same() -> void:
	var house := SimTestUtil.box("house", "high", Vector2(0, 0), 20.0, 4.0)
	var m := _match([house])
	_place(m)
	var cull := PreviewCull.new(m.state.map)
	assert_eq(ThreatCue.evaluate(m, m.state.tanks[0], [1] as Array[int], cull, _cfg).size(), 0)


func test_allies_and_the_dead_are_not_threats() -> void:
	var m := _match([], [[0, "t_med"], [0, "t_med"], [1, "t_med"]])
	_place(m)
	assert_eq(_eval(m, [1]).size(), 0, "tank 1 is an ally: never a threat, even listed")
	m = _match()
	_place(m)
	m.state.tanks[1].alive = false
	assert_eq(_eval(m).size(), 0)
	m = _match()
	_place(m)
	m.state.tanks[0].alive = false
	assert_eq(_eval(m).size(), 0, "no cue while your own tank is dead")


# --- the colour: what its gun does to the face it hits ---------------------------------------------------------------------

func test_the_colour_is_the_verdict_on_the_face_the_shell_hits() -> void:
	var m := _match()
	# the enemy is north; own heading 0 = its front faces the enemy: 400 mm against 140 mm of pen
	_place(m, 100.0, 0.0, 0.0)
	var th := _eval(m)
	assert_eq(th[0]["face"], "front")
	assert_eq(th[0]["verdict"], ThreatCue.NONE, "cannot hurt that face: grey")
	_place(m, 100.0, 0.0, 180.0)   # own back to the enemy: the 20 mm rear
	th = _eval(m)
	assert_eq(th[0]["face"], "rear")
	assert_eq(th[0]["verdict"], ThreatCue.PEN, "red")
	_place(m, 100.0, 0.0, 90.0)   # own side to the enemy: 150 mm against 140 mm: partial
	th = _eval(m)
	assert_eq(th[0]["face"], "side")
	assert_eq(th[0]["verdict"], ThreatCue.PARTIAL, "yellow")


func test_the_face_is_the_one_most_square_to_the_shooter() -> void:
	var m := _match()
	_place(m, 100.0, 0.0, 20.0)   # own turned 20 deg: the front is still nearer to square than the side
	assert_eq(ThreatCue.verdict_for(m.state.tanks[1], m.state.tanks[0], m.rules.armour)["face"], "front")
	_place(m, 100.0, 0.0, 60.0)   # 60 deg: the side (30 deg off square) beats the front (60 deg off)
	assert_eq(ThreatCue.verdict_for(m.state.tanks[1], m.state.tanks[0], m.rules.armour)["face"], "side")


func test_a_longer_range_does_not_change_the_verdict_flat_pen() -> void:
	var m := _match()
	_place(m, 30.0, 0.0, 90.0)   # the side (150 mm) against the flat 140 mm of pen (ADR 0045): partial near ...
	assert_eq(_eval(m)[0]["verdict"], ThreatCue.PARTIAL)
	_place(m, 90.0, 0.0, 90.0)   # ... and far (inside the 100 m gun range of this fixture)
	assert_eq(_eval(m)[0]["verdict"], ThreatCue.PARTIAL, "the same: penetration does not fall with the distance")


# --- stacking chevrons ---------------------------------------------------------------------------------------------------

func test_close_chevrons_move_outward_and_far_ones_do_not() -> void:
	var angles: Array[float] = [0.0, 0.1, 0.15, 1.5]
	var levels := ThreatCue.stack_levels(angles, 0.25)
	assert_eq(levels, [0, 1, 2, 0], "three within 0.25 rad stack, the far one stays on the ring")
	assert_eq(ThreatCue.stack_levels([] as Array[float], 0.25), [] as Array[int])


func test_chevrons_across_the_wrap_around_stack_too() -> void:
	var angles: Array[float] = [PI - 0.05, -PI + 0.05]
	assert_eq(ThreatCue.stack_levels(angles, 0.25), [0, 1], "3.09 and -3.09 rad are 0.1 rad apart")


# --- settings parsing ------------------------------------------------------------------------------------------------------

func test_the_cli_values_of_the_threat_cue_setting() -> void:
	assert_true(Duel.parse_on_off("on", false))
	assert_false(Duel.parse_on_off("OFF", true))
	assert_true(Duel.parse_on_off("maybe", true), "an unknown value keeps the current setting")
	assert_true(bool(_cfg["default_on"]), "the default is on")


# --- clear of the forward marker -------------------------------------------------------------------------------------------

func test_an_arrowhead_near_the_hulls_forward_direction_is_pushed_out() -> void:
	var clear := deg_to_rad(float(_cfg["forward_clear_deg"]))
	assert_true(ThreatCue.near_forward(-PI * 0.5, -PI * 0.5, clear), "straight ahead")
	assert_true(ThreatCue.near_forward(-PI * 0.5 + clear, -PI * 0.5, clear), "exactly at the limit")
	assert_false(ThreatCue.near_forward(-PI * 0.5 + clear + 0.02, -PI * 0.5, clear), "just past it")
	assert_true(ThreatCue.near_forward(PI - 0.1, -PI + 0.1, clear), "across the wrap-around")
	assert_false(ThreatCue.near_forward(PI * 0.5, -PI * 0.5, clear), "behind the hull")


func test_the_cannot_hurt_arrowhead_is_dark_and_outlined_unlike_the_white_forward_marker_in_every_theme() -> void:
	var db := DataDB.new()
	db.load_dir("res://data")
	var marker := ViewUtil.color(db.view("hud")["forward_marker"]["color"])
	var skin := HudSkin.new()
	skin.load_data(HudSkin.read_data())
	for id in ["map_table", "faction_german", "faction_allied"]:
		skin.force_theme(id)
		var none := skin.color("ink")
		assert_lt(none.v, 0.3, "%s: dark fill" % id)
		assert_gt(marker.v - none.v, 0.6, "%s: far from the white marker" % id)
		assert_gt(skin.color("text_dim").v, 0.5, "%s: light outline: reads hollow" % id)

extends GutTest
## The shot preview (ShotPreview: the path a shot would fly, as one team sees it), the dispersion cone accessors of Gun, and
## the bot's use of both with an arcing gun (roadmap 2.2, ballistics part 2). Fixture tanks / map from SimTestUtil: `t_med`
## (muzzle height 2 m), map `m_test` (north is -z; a tank at heading 0 looks toward -z).


var _db: DataDB


func after_each() -> void:
	SimTestUtil.cleanup()


## Gun mutation: a lobbing gun like the L/24 (110 m/s, arcing, gravity x3.5 = 70 m/s^2, 20 deg max elevation, range 110 m).
func _lob_gun() -> Callable:
	return func(g: Dictionary) -> void:
		g["shell_speed_mps"] = 110
		g["max_range_m"] = 110
		g["arcing"] = true
		g["gravity_mult"] = 3.5
		g["max_elevation_deg"] = 20
		g["min_elevation_deg"] = -10


## `{match, opts}` with the obstacles added to the map and an optional gun mutation.
func _match(obstacles: Array, gun_mut: Callable = Callable(), spotter: bool = false) -> Match:
	var opts: Dictionary = {"map_mut": func(m: Dictionary) -> void:
		for o: Dictionary in obstacles:
			(m["obstacles"] as Array).append(o)
		if spotter:
			(m["starts"]["a"] as Array).append({"team": 0, "pos": [40, -10], "heading_deg": 0})}
	if gun_mut.is_valid():
		opts["gun_mut"] = gun_mut
	_db = SimTestUtil.new_db(opts)
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.add_seat(0, "t_med")
	setup.add_seat(1, "t_med")
	if spotter:
		setup.add_seat(0, "t_med")   # an ally with a clear view of the enemy: the high wall between the bot and it blocks sight
	return Match.new(_db, setup, 1)


func _view(m: Match, seen: Array[int]) -> MatchState:
	return ShotPreview.view_state(m.state, 0, seen)


# --- the preview ----------------------------------------------------------------------------------------------------

func test_preview_of_a_clear_shot_reaches_the_aim_point() -> void:
	var m := _match([])
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -10), 180.0)
	var p := ShotPreview.preview(_view(m, [1]), m.state.tanks[0], Vector2(0, -10), m.rules)
	assert_false(p["path_blocked"])
	assert_false(p["lands_short"])
	assert_eq(p["end_kind"], "tank", "the visible enemy is what the shell hits")
	assert_eq(p["end_id"], "1")
	assert_eq(p["target"], 1)
	assert_between(float(p["reach_m"]), 50.0, 60.0, "it ends at the tank front plate, a little before the hull centre")


func test_preview_and_the_live_shell_agree() -> void:
	# zero dispersion: the shell fired at the aim point flies exactly the previewed path
	var m := _match([], _lob_gun())
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -20), 180.0)
	var t0 := m.state.tanks[0]
	var cmd := TankCommand.new()
	cmd.aim_point = Vector2(0, -20)
	cmd.fire = true
	var p := ShotPreview.preview(_view(m, [1]), t0, cmd.aim_point, m.rules)
	var events := m.step({0: cmd})
	var fired: SimEvent = null
	for e in events:
		if e.type == &"shot_fired":
			fired = e
	assert_not_null(fired)
	assert_almost_eq(float(fired.data["elevation_deg"]), float(p["elevation_deg"]), 1e-4, "the same launch")
	var hit_tick := -1
	for i in 120:
		for e in m.step({}):
			if e.type == &"shell_hit" and hit_tick < 0:
				hit_tick = i + 1
	assert_gt(hit_tick, 0, "the lob hits the tank")
	assert_eq(p["end_kind"], "tank")
	assert_almost_eq(float(p["time_of_flight_s"]), float(hit_tick) / 30.0, 1.0 / 30.0 + 1e-4, "same flight time (to a tick)")


func test_a_high_obstacle_on_the_path_blocks_it() -> void:
	# 'high' class, 5 m tall: a flat shot cannot clear it
	var wall := SimTestUtil.box("tall", "high", Vector2(0, 20), 12.0, 2.0)
	wall["height_m"] = 5.0
	var m := _match([wall])
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -10), 180.0)
	var p := ShotPreview.preview(_view(m, [1]), m.state.tanks[0], Vector2(0, -10), m.rules)
	assert_true(p["path_blocked"])
	assert_eq(p["blocker"], "obstacle")
	assert_eq(p["end_kind"], "obstacle")
	assert_lt(float(p["reach_m"]), 31.0, "it ends at the wall (30 m away), well short of the target")


func test_a_low_wall_does_not_block_the_preview() -> void:
	# ADR 0032: low walls block movement only, whatever their height_m: the path flies through the wall's footprint
	var wall := SimTestUtil.box("hedge", "low", Vector2(0, 20), 12.0, 2.0)
	wall["height_m"] = 5.0
	var m := _match([wall])
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -10), 180.0)
	var p := ShotPreview.preview(_view(m, [1]), m.state.tanks[0], Vector2(0, -10), m.rules)
	assert_false(p["path_blocked"])
	assert_eq(p["blocker"], "")
	assert_eq(p["end_kind"], "tank")
	assert_false(p["over_obstacle"], "a low wall is not even counted as flown over")
	assert_false(p.has("hull_down"), "no hull-down field in the preview")


func test_a_lob_clears_a_wall_a_flat_shot_does_not() -> void:
	var wall := SimTestUtil.box("tall", "high", Vector2(0, 20), 12.0, 2.0)
	wall["height_m"] = 3.0
	var flat := _match([wall])
	var lob := _match([wall], _lob_gun())
	for m in [flat, lob]:
		SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
		SimTestUtil.place(m, 1, Vector2(0, -10), 180.0)
	var pf := ShotPreview.preview(_view(flat, [1]), flat.state.tanks[0], Vector2(0, -10), flat.rules)
	var pl := ShotPreview.preview(_view(lob, [1]), lob.state.tanks[0], Vector2(0, -10), lob.rules)
	assert_true(pf["path_blocked"], "the flat gun cannot shoot over a 3 m wall")
	assert_false(pl["path_blocked"], "the lob peaks above it (about 4 m at 30 m)")
	assert_true(pl["over_obstacle"], "it flew over the wall's footprint")
	assert_eq(pl["end_kind"], "tank")


func test_the_exact_margin_counts_as_reaching_the_aim_point() -> void:
	# a wall just in front of the target: path ends at it, `path_margin_m` (1.5 m) from the aim distance
	var wall := SimTestUtil.box("tall", "high", Vector2(0, 0), 12.0, 2.0)   # y from -1 to +1: front face 1 m before z = 0
	wall["height_m"] = 5.0
	var m := _match([wall])
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	var t0 := m.state.tanks[0]
	var muzzle := t0.muzzle()
	var near := ShotPreview.preview(_view(m, []), t0, Vector2(0, 0.5), m.rules)   # aim point inside the wall: ends 1.5 m short? no: at the face
	assert_eq(near["end_kind"], "obstacle")
	var margin := m.rules.path_margin_m
	var face_dist := muzzle.y - 1.0
	var aim_dist := face_dist + margin   # the wall face is exactly the margin before the aim distance
	var at := ShotPreview.preview(_view(m, []), t0, Vector2(0, muzzle.y - aim_dist), m.rules)
	assert_false(at["path_blocked"], "ending exactly `path_margin_m` before the aim distance still counts as arrived")
	var past := ShotPreview.preview(_view(m, []), t0, Vector2(0, muzzle.y - aim_dist - 0.05), m.rules)
	assert_true(past["path_blocked"], "just beyond the margin it is blocked")


func test_a_tank_the_team_does_not_see_is_absent() -> void:
	var m := _match([])
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -10), 180.0)
	var hidden := ShotPreview.preview(_view(m, []), m.state.tanks[0], Vector2(0, -10), m.rules)
	assert_ne(hidden["end_kind"], "tank", "an unseen enemy is not hit, nothing about it is revealed")
	assert_eq(hidden["target"], -1, "and it is not the intended target either: no snap, default aimed height")
	assert_almost_eq(float(hidden["aim_height_m"]), m.rules.default_aim_height_m, 1e-6)
	var seen := ShotPreview.preview(_view(m, [1]), m.state.tanks[0], Vector2(0, -10), m.rules)
	assert_eq(seen["end_kind"], "tank")
	assert_eq(seen["target"], 1)
	var same := ShotPreview.preview(_view(m, []), m.state.tanks[0], Vector2(0, -10), m.rules)
	assert_eq(hidden["path"], same["path"], "deterministic")


func test_an_ally_in_the_way_does_not_block() -> void:
	var opts := {"map_mut": func(d: Dictionary) -> void:
		d["starts"]["a"].append({"team": 0, "pos": [20, 50], "heading_deg": 0})}
	var m := SimTestUtil.new_match(opts, [[0, "t_med"], [1, "t_med"], [0, "t_med"]])
	SimTestUtil.place(m, 0, Vector2(0, 80), 0.0)
	SimTestUtil.place(m, 2, Vector2(0, 40), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -10), 180.0)
	var p := ShotPreview.preview(ShotPreview.view_state(m.state, 0, [1]), m.state.tanks[0], Vector2(0, -10), m.rules)
	assert_false(p["path_blocked"], "tank 2 (an ally) stands in the line of fire: a shell passes through it (ADR 0034 amendment)")
	assert_eq(p["blocker"], "")
	assert_eq(p["end_kind"], "tank")
	assert_eq(p["end_id"], "1", "the path ends on the enemy behind the ally")


func test_out_of_reach_aim_lands_short() -> void:
	var m := _match([], _lob_gun())
	SimTestUtil.place(m, 0, Vector2(0, 90), 0.0)
	var p := ShotPreview.preview(_view(m, []), m.state.tanks[0], Vector2(0, -100), m.rules)   # 190 m away, range 110
	assert_true(p["lands_short"])
	assert_false(p["path_blocked"])
	assert_eq(p["aim_index"], -1, "the path ends before the aim distance")
	assert_false(p["reachable"])


func test_fly_reports_the_tank_id_of_a_tank_hit() -> void:
	var m := _match([])
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -10), 180.0)
	var p := ShotPreview.preview(_view(m, [1]), m.state.tanks[0], Vector2(0, -10), m.rules)
	assert_eq(p["end_kind"], "tank")
	assert_eq(p["end_id"], "1")


# --- dispersion cone -----------------------------------------------------------------------------------------------

func _disp_gun(g: Dictionary) -> void:
	g["dispersion"] = {"base_deg": 0.5, "moving_add_deg": 2.5, "turret_turn_add_deg": 1.2, "recovery_s": 2.0}


func test_the_cone_grows_when_moving_and_decays_over_the_recovery_time() -> void:
	var m := SimTestUtil.new_match({"gun_mut": _disp_gun})
	var t := m.state.tanks[0]
	assert_almost_eq(Gun.dispersion_deg(t), 0.5, 1e-9, "standing still: the base cone")
	t.speed = t.def.max_fwd_mps
	Gun.update(t, false, 0.0, m.rules, m.state.rng, m.state)
	assert_almost_eq(Gun.dispersion_deg(t), 3.0, 1e-6, "base 0.5 + moving 2.5 at full speed")
	var vert := Gun.vertical_dispersion_deg(t, m.rules)
	assert_almost_eq(vert, 3.0 * m.rules.vertical_dispersion_mult, 1e-6, "elevation cone = cone x vertical_dispersion_mult")
	t.speed = 0.0
	var prev := Gun.dispersion_deg(t)
	# the extra decays at (moving_add + turret_turn_add) / recovery_s = 1.85 deg/s: 2.5 deg of bloom is gone after 41 ticks
	for i in 40:
		Gun.update(t, false, 0.0, m.rules, m.state.rng, m.state)
		assert_lte(Gun.dispersion_deg(t), prev + 1e-9, "it only shrinks while standing")
		prev = Gun.dispersion_deg(t)
	assert_gt(prev, 0.5, "not yet back to the base after 40 ticks")
	assert_lt(prev, 0.6)
	Gun.update(t, false, 0.0, m.rules, m.state.rng, m.state)
	assert_almost_eq(Gun.dispersion_deg(t), 0.5, 1e-6, "back to the base after about recovery_s")


func test_turning_the_turret_adds_to_the_cone() -> void:
	var m := SimTestUtil.new_match({"gun_mut": _disp_gun})
	var t := m.state.tanks[0]
	Gun.update(t, false, t.def.traverse_rad_s * m.rules.dt, m.rules, m.state.rng, m.state)   # a full-rate traverse step
	assert_almost_eq(Gun.dispersion_deg(t), 0.5 + 1.2, 1e-6)


func test_the_accessor_is_the_cone_the_shot_uses() -> void:
	# a shot's yaw error is uniform in +- cone: over many shots no error exceeds it, and the extremes come close
	var m := SimTestUtil.new_match({"gun_mut": _disp_gun})
	var t := m.state.tanks[0]
	t.speed = t.def.max_fwd_mps
	var cone := 0.0
	var worst := 0.0
	for i in 200:
		var s := Gun.update(t, true, 0.0, m.rules, m.state.rng, m.state)
		t.reload_left_s = 0.0
		cone = Gun.cone_rad(t)
		var err := absf(SimMath.angle_diff(t.turret_yaw, SimMath.heading_of(s.dir)))
		worst = maxf(worst, err)
		assert_lte(err, cone + 1e-9)
	assert_gt(worst, cone * 0.9, "the largest of 200 draws is close to the cone itself")


# --- the bot ---------------------------------------------------------------------------------------------------------

func _pin(m: Match, id: int, pos: Vector2) -> void:
	var t := m.state.tanks[id]
	t.pos = pos
	t.prev_pos = pos
	t.speed = 0.0


## Runs a bot on seat 0 (both tanks pinned) for [param ticks]; returns `{fired, blocks, events}`.
func _run_bot(m: Match, bot_pos: Vector2, enemy_pos: Vector2, ticks: int) -> Dictionary:
	var bot := DuelBot.new(_db, m, 0, "hard")
	var fired := 0
	var blocks := {}
	var events: Array[SimEvent] = []
	for i in ticks:
		_pin(m, 0, bot_pos)
		_pin(m, 1, enemy_pos)
		var c := bot.command_for_tick(m)
		if c.fire:
			fired += 1
		blocks[bot.fire_block] = true
		events.append_array(m.step({0: c}))
	return {"fired": fired, "blocks": blocks, "events": events, "bot": bot}


func test_a_bot_with_a_lobbing_gun_shoots_over_a_house_and_lands_on_the_target() -> void:
	var wall := SimTestUtil.box("wall", "high", Vector2(0, 20), 14.0, 1.0, 0.0, 1.0)   # 1 m tall house wall, 30 m in front of the bot
	var m := _match([wall], _lob_gun(), true)
	SimTestUtil.place(m, 2, Vector2(40, -10), 0.0)
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -10), 180.0)
	m.state.tanks[0].reload_left_s = 0.0
	var r := _run_bot(m, Vector2(0, 50), Vector2(0, -10), 240)
	assert_gt(int(r["fired"]), 0, "it fires (blocks: %s)" % str(r["blocks"].keys()))
	var near := 0
	var shots := 0
	for e: SimEvent in r["events"]:
		if e.type == &"shot_fired":
			shots += 1
		elif e.type == &"shell_hit" and int(e.data["target"]) == 1:
			near += 1
		elif e.type == &"shell_expired" and e.data["reason"] == "ground":
			var p := Vector2(float(e.data["point"][0]), float(e.data["point"][1]))
			if p.distance_to(Vector2(0, -10)) < 6.0:
				near += 1
			assert_ne(e.data["reason"], "obstacle", "no lob ends in the wall")
		assert_false(e.type == &"shell_expired" and e.data["reason"] == "obstacle", "no shell ends in the wall")
	assert_gt(shots, 0)
	assert_gt(near, 0, "a lob lands on or next to the target (a hit, or the ground within 6 m)")


func test_a_flat_gun_does_not_fire_into_a_wall_it_cannot_clear() -> void:
	var wall := SimTestUtil.box("tall", "high", Vector2(0, 20), 14.0, 1.0)
	wall["height_m"] = 5.0
	var m := _match([wall], Callable(), true)   # the flat fixture gun
	SimTestUtil.place(m, 2, Vector2(40, -10), 0.0)
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -10), 180.0)
	var r := _run_bot(m, Vector2(0, 50), Vector2(0, -10), 240)
	assert_eq(int(r["fired"]), 0, "the predicted path ends in the wall: no shot")
	assert_eq((r["bot"] as DuelBot).fire_block, &"line")
	# control: the same fight without the wall fires
	var c := _match([])
	SimTestUtil.place(c, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(c, 1, Vector2(0, -10), 180.0)
	assert_gt(int(_run_bot(c, Vector2(0, 50), Vector2(0, -10), 240)["fired"]), 0)


func test_a_lobbing_bot_does_not_fire_into_a_wall_taller_than_its_arc() -> void:
	var wall := SimTestUtil.box("huge", "high", Vector2(0, 20), 14.0, 1.0)
	wall["height_m"] = 30.0
	var m := _match([wall], _lob_gun(), true)
	SimTestUtil.place(m, 2, Vector2(40, -10), 0.0)
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -10), 180.0)
	var r := _run_bot(m, Vector2(0, 50), Vector2(0, -10), 240)
	assert_eq(int(r["fired"]), 0)
	assert_eq((r["bot"] as DuelBot).fire_block, &"line")


func test_a_bot_does_not_fire_at_a_target_out_of_the_guns_reach() -> void:
	# lobbing gun with a 20 deg limit and a range of only 60 m: an enemy 70 m away is in sight (100 m) but out of reach
	var m := _match([], func(g: Dictionary) -> void:
		_lob_gun().call(g)
		g["max_range_m"] = 60)
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -20), 180.0)
	var r := _run_bot(m, Vector2(0, 50), Vector2(0, -20), 200)
	assert_eq(int(r["fired"]), 0, "blocks: %s" % str(r["blocks"].keys()))


## Bot at (0, 60), a target crossing at 6 m/s along z = -30; returns `{lead_m, expected_m}`: how far ahead of the believed
## position the bot aims and what speed x the ballistic time of flight to that point says.
func _lead(gun_mut: Callable) -> Dictionary:
	var opts := {"ai_mut": func(d: Dictionary) -> void:
		d["levels"]["hard"]["aim_error_deg"] = 0.0
		d["levels"]["hard"]["lead_accuracy"] = 1.0}
	if gun_mut.is_valid():
		opts["gun_mut"] = gun_mut
	_db = SimTestUtil.new_db(opts)
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.add_seat(0, "t_med")
	setup.add_seat(1, "t_med")
	var m := Match.new(_db, setup, 1)
	var bot := DuelBot.new(_db, m, 0, "hard")
	SimTestUtil.place(m, 0, Vector2(0, 60), 0.0)
	var cmd: TankCommand = null
	for i in 90:
		_pin(m, 0, Vector2(0, 60))
		_pin(m, 1, Vector2(-20.0 + 6.0 * float(i) / 30.0, -30))
		m.state.tanks[1].heading = deg_to_rad(90.0)
		cmd = bot.command_for_tick(m)
		m.step({0: cmd})
	var me := m.state.tanks[0]
	var ghost: TankState = bot._target.ghost
	var vel: Vector2 = bot._target.vel
	var aim: Vector2 = bot.aim_point
	var pred := aim   # no aim error: the aim point is pivot + (pred - pivot), i.e. the lead point
	var d := me.muzzle().distance_to(pred)
	var l := Ballistics.launch(me.def.gun, m.rules, me.def.muzzle_height_m, d, m.rules.aim_hull_frac * me.def.hull_height_m)
	return {"lead_m": pred.x - ghost.pos.x, "expected_m": vel.x * d / float(l["hspeed"]), "vel": vel.x}


func test_the_bots_lead_uses_the_ballistic_flight_time() -> void:
	var flat := _lead(Callable())
	var lob := _lead(_lob_gun())
	assert_gt(float(flat["vel"]), 4.0, "it tracks the crossing target")
	assert_almost_eq(float(lob["lead_m"]), float(lob["expected_m"]), absf(float(lob["expected_m"])) * 0.06,
			"the lead is speed x the ballistic flight time of the lob (about 0.85 s at 90 m)")
	assert_almost_eq(float(flat["lead_m"]), float(flat["expected_m"]), absf(float(flat["expected_m"])) * 0.06)
	assert_gt(float(lob["lead_m"]), 2.0 * float(flat["lead_m"]), "the slow lob needs a much bigger lead than the 300 m/s gun")

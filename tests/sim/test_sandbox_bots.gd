extends GutTest
## Sandbox bots (roadmap 2.6, sim/ai/duel_bot.gd): cover by the share of the gun's own reload left, holding a hull-down spot,
## arcing guns (a lob over a wall, the roof, the sweet spot, the HE fire gate), the passive-player push, the angling search under the
## new face rule, determinism. Synthetic maps on the fixture data (`m_test`, `t_med`, the pinned `ai/difficulty.json`, no live tuning).
## Seat 0 is the (idle) enemy, seat 1 the bot at level `normal`; north is -z, heading 180 faces +z.

func after_each() -> void:
	SimTestUtil.cleanup()


## Fixture `ai/difficulty.json` overrides: `levels` keys for `normal`, `brain` keys.
func _ai(levels: Dictionary = {}, brain: Dictionary = {}) -> Callable:
	return func(d: Dictionary) -> void:
		for k: String in levels:
			d["levels"]["normal"][k] = levels[k]
		for k: String in brain:
			d["brain"][k] = brain[k]


## Gun mutation for an arcing HE gun: 90 m/s, gravity x3, reload `reload_s`, damage 200, elevation up to 60 deg.
static func _lobber(speed: float = 90.0, gravity_mult: float = 3.0, reload_s: float = 7.0) -> Callable:
	return func(g: Dictionary) -> void:
		g["reload_s"] = reload_s
		g["shell_speed_mps"] = speed
		g["gravity_mult"] = gravity_mult
		g["max_range_m"] = 110
		g["damage"] = 200
		g["min_elevation_deg"] = -10
		g["max_elevation_deg"] = 60
		g["default_ammo"] = "he"
		g["ammo"]["he"] = {"pen_mm_flat": 50, "damage_mult": 1.0}


## `[match, bot]`: the enemy (seat 0, team 0) at [param foe_at], the bot (seat 1, team 1) at [param bot_at]; both with 100000 hp so the
## fight does not end; [param walls] are map obstacles (`SimTestUtil.box`).
func _scene(walls: Array, bot_at: Vector2, foe_at: Vector2, ai: Callable = _ai(), gun_mut: Callable = Callable(),
		tank_mut: Callable = Callable(), foe_heading: float = NAN, level: String = "normal", bot_tank: String = "t_med",
		extra_guns: Dictionary = {}) -> Array:
	var opts := {"ai_mut": ai, "tank_mut": func(id: String, d: Dictionary) -> void:
			d["hp"] = 100000
			if tank_mut.is_valid():
				tank_mut.call(id, d),
		"map_mut": func(m: Dictionary) -> void:
			for w: Dictionary in walls:
				(m["obstacles"] as Array).append(w)}
	if gun_mut.is_valid():
		opts["gun_mut"] = gun_mut
	if not extra_guns.is_empty():
		opts["extra_guns"] = extra_guns
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.add_seat(0, "t_med")
	setup.add_seat(1, bot_tank)
	var db := SimTestUtil.new_db(opts)
	var m := Match.new(db, setup, 1)
	assert_eq(m.errors.size(), 0, str(m.errors))
	var to_bot := SimMath.heading_of(bot_at - foe_at)
	SimTestUtil.place(m, 0, foe_at, rad_to_deg(to_bot if is_nan(foe_heading) else deg_to_rad(foe_heading)))
	SimTestUtil.place(m, 1, bot_at, rad_to_deg(to_bot + PI))
	return [m, DuelBot.new(db, m, 1, level)]


## Steps the match with the bot for [param ticks]; [param pin_reload] >= 0 sets the bot's reload left before every command.
## Returns the behaviours seen at the end of each tick.
func _run(m: Match, bot: DuelBot, ticks: int, pin_reload: float = -1.0) -> Array[StringName]:
	var seen: Array[StringName] = []
	for i in ticks:
		if pin_reload >= 0.0:
			m.state.tanks[1].reload_left_s = pin_reload
		m.step({1: bot.command_for_tick(m)})
		seen.append(bot.last_behaviour)
	return seen


static func _wall(id: String, center: Vector2, w: float = 12.0, d: float = 1.2, height_m: float = 0.0) -> Dictionary:
	return SimTestUtil.box(id, "low", center, w, d, 0.0, height_m)


# --- cover by the share of the reload left (B058) --------------------------------------------------------------------

func _cover_scene(reload_s: float) -> Array:
	# the wall stands behind the bot as seen from the enemy: the spot behind it is about 11 m from the bot
	return _scene([_wall("w", Vector2(0, -37))], Vector2(0, -30), Vector2(0, 30), _ai({}, {"cover_hp_score": 1.2}), func(g: Dictionary) -> void:
		g["reload_s"] = reload_s)


func test_a_7_s_gun_that_just_fired_takes_cover_and_one_at_30_percent_does_not() -> void:
	var fresh := _cover_scene(7.0)
	_run(fresh[0], fresh[1], 40, 7.0)
	assert_eq(fresh[1].last_behaviour, DuelBot.COVER, "all of the reload is left: hide behind the wall")
	assert_eq(fresh[1].cover_entries, 1, "counted once")
	var late := _cover_scene(7.0)
	_run(late[0], late[1], 40, 2.1)
	assert_ne(late[1].last_behaviour, DuelBot.COVER, "30 % of 7 s left: keep fighting")
	assert_eq(late[1].cover_entries, 0)


func test_the_fraction_is_the_guns_own_so_a_3_5_s_gun_follows_the_same_rule() -> void:
	var fresh := _cover_scene(3.5)
	_run(fresh[0], fresh[1], 40, 3.5)
	assert_eq(fresh[1].last_behaviour, DuelBot.COVER, "a 3.5 s gun that just fired hides too (the old 4 s rule never did)")
	var edge := _cover_scene(3.5)
	_run(edge[0], edge[1], 40, 3.5 * 0.66)
	assert_ne(edge[1].last_behaviour, DuelBot.COVER, "exactly the fraction left is not above it")
	var below := _cover_scene(3.5)
	_run(below[0], below[1], 40, 3.5 * 0.5)
	assert_ne(below[1].last_behaviour, DuelBot.COVER, "half the reload left: keep fighting")


func test_no_wall_in_reach_means_no_cover_and_easy_never_hides() -> void:
	var open := _scene([], Vector2(0, -30), Vector2(0, 30), _ai(), func(g: Dictionary) -> void: g["reload_s"] = 7.0)
	_run(open[0], open[1], 40, 7.0)
	assert_eq(open[1].last_behaviour, DuelBot.ENGAGE, "no wall: keep engaging")
	var far := _scene([_wall("w", Vector2(0, -60))], Vector2(0, -30), Vector2(0, 30), _ai(), func(g: Dictionary) -> void: g["reload_s"] = 7.0)
	_run(far[0], far[1], 40, 7.0)
	assert_ne(far[1].last_behaviour, DuelBot.COVER, "the wall is beyond cover_seek_m")
	var easy := _scene([_wall("w", Vector2(0, -37))], Vector2(0, -30), Vector2(0, 30), _ai(), func(g: Dictionary) -> void: g["reload_s"] = 7.0,
			Callable(), NAN, "easy")
	_run(easy[0], easy[1], 60, 7.0)
	assert_ne(easy[1].last_behaviour, DuelBot.COVER, "easy never covers for the reload")


func test_in_cover_it_stays_while_the_gun_is_still_reloading_and_goes_out_when_nearly_loaded() -> void:
	var s := _cover_scene(7.0)
	_run(s[0], s[1], 300, 7.0)   # the trip round the wall (commit 5 s: it is kept on, and the target spot may move) and arrival
	var bot: DuelBot = s[1]
	assert_eq(bot.last_behaviour, DuelBot.COVER)
	assert_lt(s[0].state.tanks[1].pos.distance_to(bot._cover_pos), bot.profile.arrive_m * bot.profile.cover_arrive_mult + 0.5, "there")
	_run(s[0], bot, 40, 3.0)   # 43 % of 7 s left: below the trigger fraction, but not nearly loaded
	assert_eq(bot.last_behaviour, DuelBot.COVER, "still reloading: stays behind the wall")
	_run(s[0], bot, 40, 0.5)   # under stop_to_fire_s
	assert_eq(bot.last_behaviour, DuelBot.ENGAGE, "nearly loaded: out to fight")


func test_the_hp_trigger_still_works() -> void:
	var s := _cover_scene(3.0)
	s[0].state.tanks[1].hp = 30000   # 30 % of 100000, below cover_hp_frac 0.5; the gun is loaded
	_run(s[0], s[1], 40, 0.0)
	assert_eq(s[1].last_behaviour, DuelBot.COVER, "hurt: cover although the gun is loaded")
	assert_eq(s[1].cover_entries, 0, "not a reload entry")
	var both := _cover_scene(7.0)
	both[0].state.tanks[1].hp = 30000
	_run(both[0], both[1], 40, 7.0)
	assert_eq(both[1].last_behaviour, DuelBot.COVER)
	assert_eq(both[1].cover_entries, 0, "hurt and reloading: the reload is not the only reason, so it is not counted as a reload entry")


# --- hold a hull-down spot (B050) ------------------------------------------------------------------------------------

## The enemy at (0, 20); a 12 m wall at (0, -50) hides a hull standing at about z = -55.6 (75 m from the enemy: inside the 59-110 m
## band of the fixture's 85 m fighting distance). The bot starts to the side at (-20, -65).
func _hold_scene(hold: bool = true, extra: Dictionary = {}) -> Array:
	var lv := {"hold_hp_frac": 0.7 if hold else 99, "aim_error_deg": 0.0}
	lv.merge(extra, true)
	return _scene([_wall("w", Vector2(0, -50))], Vector2(-20, -65), Vector2(0, 20), _ai(lv))


func test_a_healthy_loaded_bot_drives_behind_the_wall_stays_there_and_fires_from_it() -> void:
	var s := _hold_scene()
	var m: Match = s[0]
	var bot: DuelBot = s[1]
	var seen := _run(m, bot, 240)
	assert_true(seen.has(DuelBot.HULL_DOWN), "the new behaviour")
	var me := m.state.tanks[1]
	var foe := m.state.tanks[0]
	assert_eq(bot.last_behaviour, DuelBot.HULL_DOWN)
	assert_true(ShellAim.hull_down(m.state.map, foe.muzzle(), me, m.rules), "the sim's own test: the wall hides the hull")
	assert_true(me.pos.y < -52.0 and me.pos.y > -64.0 and absf(me.pos.x) < 8.0, "stands behind the wall (%s)" % me.pos)
	var at := me.pos
	_run(m, bot, 120)
	assert_lt(me.pos.distance_to(at), 1.0, "and stays")
	assert_gt(bot.shots_commanded, 0, "fires from the spot")
	assert_gt(m.state.tanks[0].max_hp - m.state.tanks[0].hp, 0, "and hits the enemy from there")


func test_without_a_hold_hp_fraction_the_bot_does_not_hold_and_a_hurt_one_does_not_either() -> void:
	var off := _hold_scene(false)
	assert_false(_run(off[0], off[1], 240).has(DuelBot.HULL_DOWN), "easy-style data (99): never")
	var hurt := _hold_scene()
	hurt[0].state.tanks[1].hp = 50000   # 50 % < 0.7
	assert_false(_run(hurt[0], hurt[1], 240).has(DuelBot.HULL_DOWN), "below hold_hp_frac: the usual cover / retreat rules")


func test_the_hold_is_dropped_when_the_enemy_moves_so_the_wall_no_longer_hides_the_hull() -> void:
	var s := _hold_scene()
	var m: Match = s[0]
	var bot: DuelBot = s[1]
	_run(m, bot, 240)
	assert_eq(bot.last_behaviour, DuelBot.HULL_DOWN)
	# the enemy goes round to the far side of the wall (95 m north of it): the bot stands in the open on its line now, and no
	# spot behind the wall is at a fighting distance from there (the near ones are 56 m away, inside the band's 59 m)
	SimTestUtil.place(m, 0, Vector2(0, -95), 0.0)
	var seen := _run(m, bot, 60)
	assert_true(seen.any(func(b: StringName) -> bool: return b != DuelBot.HULL_DOWN), "within 2 s it is no longer holding: %s" % str(seen.slice(0, 20)))
	assert_ne(seen[seen.size() - 1], DuelBot.HULL_DOWN)


func test_a_bot_hurt_below_the_hold_fraction_goes_to_cover_and_is_reported_as_holding_once_loaded_and_still_hidden() -> void:
	var s := _scene([_wall("w", Vector2(0, -50))], Vector2(-20, -65), Vector2(0, 20),
		_ai({"hold_hp_frac": 0.7, "aim_error_deg": 0.0}, {"cover_seek_m": 30}))
	s[0].state.tanks[1].hp = 60000   # 60 %: above cover_hp_frac 0.5, below hold_hp_frac 0.7
	var m: Match = s[0]
	var bot: DuelBot = s[1]
	var seen: Array[StringName] = []
	for i in 420:
		m.state.tanks[1].reload_left_s = 3.0 if i < 200 else m.state.tanks[1].reload_left_s   # just fired for the first 200 ticks
		m.step({1: bot.command_for_tick(m)})
		seen.append(bot.last_behaviour)
	assert_true(seen.has(DuelBot.COVER), "reloading and hurt: behind the wall as cover")
	assert_eq(seen[seen.size() - 1], DuelBot.HULL_DOWN, "loaded again and still hidden at a fighting distance: it is holding that spot")
	assert_true(ShellAim.hull_down(m.state.map, m.state.tanks[0].muzzle(), m.state.tanks[1], m.rules))


func test_a_flat_bot_does_not_hold_a_spot_it_cannot_shoot_from() -> void:
	# a 6 m tall low-class wall: a hull behind it is hidden, but the flat shot from there hits the wall
	var s := _scene([_wall("w", Vector2(0, -50), 12.0, 1.2, 6.0)], Vector2(-20, -65), Vector2(0, 20), _ai({"hold_hp_frac": 0.7}))
	assert_false(_run(s[0], s[1], 240).has(DuelBot.HULL_DOWN), "no spot from which the gun reaches the enemy")


# --- arcing guns -----------------------------------------------------------------------------------------------------

func test_the_arc_class_comes_from_the_gun_speed() -> void:
	var db := SimTestUtil.new_db({"ai_mut": _ai()})
	var p := BotProfile.from_dict(db.ai("difficulty"), "normal", 30)
	var g := GunDef.from_dict("t", {"reload_s": 5, "shell_speed_mps": 90, "max_range_m": 100, "damage": 100,
		"dispersion": {"base_deg": 0, "moving_add_deg": 0, "turret_turn_add_deg": 0, "recovery_s": 1}, "ammo": {"ap": {"pen_mm": {"0": 10}, "damage_mult": 1.0}}},
		SimRules.from_dicts(db.rules("sim"), db.rules("armour")))
	assert_eq(p.arc_class_of(g)["id"], "howitzer")
	g.shell_speed_mps = 110.0
	assert_eq(p.arc_class_of(g)["id"], "lob", "the L/24 class")
	g.shell_speed_mps = 150.0
	assert_eq(p.arc_class_of(g)["id"], "lob", "at the threshold")
	g.shell_speed_mps = 235.0
	assert_true(p.arc_class_of(g).is_empty(), "a flat gun has none")


## Enemy at (0, -45) behind a 2.2 m wall at (0, -39) (low class, taller than a flat shot from a 2 m muzzle can clear), the bot 44 m away.
func _lob_scene(gun_mut: Callable, with_wall: bool = true, ai: Callable = _ai({"aim_error_deg": 0.0, "angling_skill": 0.0})) -> Array:
	var walls := [_wall("w", Vector2(0, -39), 8.0, 1.2, 2.2)] if with_wall else []
	return _scene(walls, Vector2(0, -1), Vector2(0, -45), ai, gun_mut)


## The bot shoots until the first shot is fired; returns `[preview, shot event or null, hit event or null]`: the preview of the shot as
## commanded on the tick it fired, the shot and what the shell did.
func _first_shot(s: Array, ticks: int = 400) -> Array:
	var m: Match = s[0]
	var bot: DuelBot = s[1]
	var preview: Dictionary = {}
	var shot: SimEvent = null
	var hit: SimEvent = null
	for i in ticks:
		var c := bot.command_for_tick(m)
		if c.fire and shot == null:
			var view := ShotPreview.view_state(m.state, 1, [0] as Array[int])
			preview = ShotPreview.preview(view, m.state.tanks[1], c.aim_point, m.rules)
		for e in m.step({1: c}):
			if e.type == &"shot_fired" and shot == null and int(e.data["tank"]) == 1:
				shot = e
			elif e.type == &"shell_hit" and hit == null and int(e.data["owner"]) == 1:
				hit = e
		if hit != null:
			break
	return [preview, shot, hit]


func test_a_lobbing_bot_fires_over_a_wall_a_flat_shot_would_hit_and_the_lob_lands_on_the_target() -> void:
	var s := _lob_scene(_lobber())
	var bot: DuelBot = s[1]
	var r := _first_shot(s)
	assert_not_null(r[1], "it fired at the enemy behind the wall")
	var preview: Dictionary = r[0]
	assert_eq(preview["end_kind"], "tank", "the predicted path ends on the tank")
	assert_eq(preview["end_id"], "0")
	assert_false(preview["path_blocked"])
	assert_true(preview["hull_down"], "the sim aims at the turret of a hull-down tank")
	assert_gt(float(preview["peak_height_m"]), 2.2, "the path goes over the wall")
	assert_not_null(r[2], "the shell hit")
	assert_eq(int(r[2].data["target"]), 0)
	assert_gt(bot.arc_shots_over_cover, 0, "counted as a shot over cover")
	# the same gun as a flat one: a 300 m/s shell is stopped by that wall, the bot holds fire on `line`
	var flat := _lob_scene(Callable())
	var lines := 0
	for i in 150:
		var c: TankCommand = flat[1].command_for_tick(flat[0])
		assert_false(c.fire, "a flat gun does not fire into the wall (tick %d)" % i)
		if flat[1].fire_block == &"line":
			lines += 1
		flat[0].step({1: c})
	assert_gt(lines, 0, "it knows why: the line is blocked")


func test_the_believed_shot_is_forgotten_when_the_enemy_is_out_of_sight() -> void:
	var wall := SimTestUtil.box("hw", "high", Vector2(-30, 0), 20.0, 2.0)
	var s := _scene([wall], Vector2(0, 30), Vector2(0, -30), _ai({"aim_error_deg": 0.0}), _lobber())
	var m: Match = s[0]
	var bot: DuelBot = s[1]
	_run(m, bot, 60)
	assert_false(bot._shot_eval.is_empty(), "in sight: it has a shot evaluation")
	assert_false(bot._lob.is_empty())
	SimTestUtil.place(m, 0, Vector2(-60, -30), 0.0)   # behind the wall
	_run(m, bot, 60)
	assert_true(bot._shot_eval.is_empty() and bot._lob.is_empty() and bot._apcr_result == "", "nothing of it outlives the sighting")


func test_a_lobbing_bot_does_not_go_round_a_hull_down_enemy_it_can_lob_over() -> void:
	var s := _lob_scene(_lobber(), true, _ai({"aim_error_deg": 0.0, "angling_skill": 0.0, "hull_down_engage_mult": 1.0}))
	var seen := _run(s[0], s[1], 150)
	assert_true(s[1]._enemy_hull_down, "the enemy is hull-down")
	assert_true(s[1]._lob["hits"], "and the lob lands on it")
	assert_false(seen.has(DuelBot.FLANK), "no flank round the wall: the shell goes over it")


func test_the_bot_evaluates_the_face_the_lob_comes_down_on_and_it_is_the_sim_face() -> void:
	# a steep lob (60 m/s, gravity x4: about 39 deg at 44 m) comes down on the turret roof of the tank behind the wall
	var s := _lob_scene(_lobber(60.0, 4.0))
	var bot: DuelBot = s[1]
	var r := _first_shot(s)
	assert_not_null(r[2], "it hit")
	assert_true(bot._lob.get("hits", false))
	assert_eq(str(bot._lob["face"]), "roof", "the prediction: the roof")
	assert_eq(str(r[2].data["face"]), str(bot._lob["face"]), "the shell did what the prediction said")
	assert_eq(str(bot._shot_eval["face"]), "roof", "and the bot's evaluation uses it (a thin roof plate: a penetration)")
	assert_eq(bot._shot_eval["result"], "pen")


func test_a_lobbing_bot_stands_in_its_sweet_spot_not_at_the_levels_fighting_distance() -> void:
	var s := _scene([], Vector2(0, 40), Vector2(0, -45), _ai({"aim_error_deg": 0.0}), _lobber())   # 85 m: the level would hold here
	var bot: DuelBot = s[1]
	_run(s[0], bot, 420)
	var d: float = s[0].state.tanks[1].pos.distance_to(s[0].state.tanks[0].pos)
	assert_gt(d, 35.0, "not inside the near limit of the class")
	assert_lt(d, 50.0, "closed in to the class's stand-off (48 m), far under the 85 m of the level")
	var flat := _scene([], Vector2(0, 40), Vector2(0, -45), _ai({"aim_error_deg": 0.0}))
	_run(flat[0], flat[1], 420)
	assert_gt(flat[0].state.tanks[1].pos.distance_to(flat[0].state.tanks[0].pos), 70.0, "a flat gun holds the level's distance")


func test_a_slower_arc_gun_takes_the_wall_spot_first_instead_of_trading_in_the_open() -> void:
	# the enemy fires every 3 s, the lobber (a t_heavy with the g_lob gun) every 7 s: 7 > 3 x 1.3. A wall hides a hull at about
	# z = 0.6, 45.6 m from the enemy: inside the arc band (35-62 m) and outside the flat gun's (59-110 m)
	var ai := _ai({"hold_hp_frac": 0.7, "aim_error_deg": 0.0, "angling_skill": 0.0})
	var guns := {"g_lob": _lobber()}
	var swap := func(id: String, d: Dictionary) -> void:
		if id == "t_heavy":
			d["gun"] = "g_lob"
	var s := _scene([_wall("w", Vector2(0, -5))], Vector2(-12, 5), Vector2(0, -45), ai, Callable(), swap, NAN, "normal", "t_heavy", guns)
	var bot: DuelBot = s[1]
	var seen := _run(s[0], bot, 240)
	assert_true(seen.has(DuelBot.HULL_DOWN), "an arc position exists: go there")
	assert_true(bot._arc_in_the_open(s[0].state.tanks[0]), "slower than the enemy gun")
	assert_true(ShellAim.hull_down(s[0].state.map, s[0].state.tanks[0].muzzle(), s[0].state.tanks[1], s[0].rules))
	assert_gt(bot.shots_commanded, 0, "and it lobs from there")
	var flat := _scene([_wall("w", Vector2(0, -5))], Vector2(-12, 5), Vector2(0, -45), ai)
	assert_false(_run(flat[0], flat[1], 240).has(DuelBot.HULL_DOWN), "the flat gun's band does not reach that spot")
	# an arc gun that is not slower (both 7 s) does not count as "trading in the open"
	var even := _scene([], Vector2(-12, 5), Vector2(0, -45), ai, _lobber())
	assert_false(even[1]._arc_in_the_open(even[0].state.tanks[0]))


func test_he_is_not_held_as_a_pointless_chip_the_flat_gun_is() -> void:
	# a 300 mm front: AP (150 mm pen) is a chip (pointless, held); HE splash does 0.1 of the damage: still above the HE gate
	var armour := func(id: String, d: Dictionary) -> void:
		d["armour"]["front"]["mm"] = 300
		d["armour"]["side"]["mm"] = 300
	var ap := _scene([], Vector2(0, 20), Vector2(0, -30), _ai({"aim_error_deg": 0.0}), Callable(), armour)
	var seen_ap := false
	for i in 120:
		var c: TankCommand = ap[1].command_for_tick(ap[0])
		seen_ap = seen_ap or c.fire
		ap[0].step({1: c})
	assert_false(seen_ap, "AP on a 300 mm plate: held")
	assert_eq(ap[1].fire_block, &"result")
	var he := _scene([], Vector2(0, 20), Vector2(0, -30), _ai({"aim_error_deg": 0.0}), _lobber(), armour)
	var fired := false
	for i in 200:
		var c: TankCommand = he[1].command_for_tick(he[0])
		fired = fired or c.fire
		he[0].step({1: c})
	assert_true(fired, "HE does splash damage on a non-penetration: it fires")


# --- flanking (2.6 fix round: the 105 that spun) -----------------------------------------------------------------------

## The behaviours of a bot at (0, 10) over 90 ticks against an enemy 50 m ahead showing its 100 mm front plate: the bot's front is
## 40 mm, its gun penetrates 80 mm (a partial on the front, a penetration of the 50 mm side): the P4 flank case.
func _flank_case(gun_mut: Callable) -> Dictionary:
	var tank := func(id: String, d: Dictionary) -> void:
		if id == "t_heavy":
			d["armour"]["front"] = {"mm": 40, "slope_deg": 0}
	var s := _scene([], Vector2(0, 10), Vector2(0, -40), _ai({"aim_error_deg": 0.0}), gun_mut, tank, NAN, "normal", "t_heavy")
	var seen := {}
	for b in _run(s[0], s[1], 90):
		seen[b] = true
	return seen


func test_an_ap_bot_flanks_a_front_it_cannot_penetrate_an_he_bot_does_not() -> void:
	var ap := _flank_case(func(g: Dictionary) -> void: g["ammo"]["ap"]["pen_mm"] = {"0": 80, "100": 70, "200": 60})
	assert_true(ap.has(DuelBot.FLANK), "control: a partial hit on the front and a penetration from the side: flank")
	var he := _flank_case(func(g: Dictionary) -> void:
		g["default_ammo"] = "he"
		g["ammo"]["he"] = {"pen_mm_flat": 50, "damage_mult": 1.0})
	assert_false(he.has(DuelBot.FLANK), "HE does damage on a non-penetration: judged by its damage, not by the penetration (%s)" % str(he.keys()))


func test_a_lobbing_bot_does_not_go_round_a_hull_down_enemy_its_lob_cannot_reach() -> void:
	# a 6 m wall: the 90 m/s lob does not clear it from 44 m. A flat bot would go round the wall; the arc bot stands in its sweet spot
	var s := _lob_scene(_lobber(), false)
	var tall := _scene([_wall("w", Vector2(0, -39), 8.0, 1.2, 6.0)], Vector2(0, -1), Vector2(0, -45),
		_ai({"aim_error_deg": 0.0, "angling_skill": 0.0}), _lobber())
	assert_false(_run(tall[0], tall[1], 240).has(DuelBot.FLANK), "arc guns hold or stand in the sweet spot, they do not flank round walls")
	assert_not_null(s)


func test_a_flank_keeps_its_side_while_it_lasts() -> void:
	var s := _scene([], Vector2(0, 30), Vector2(0, -20), _ai({"aim_error_deg": 0.0}))
	var bot: DuelBot = s[1]
	var me: TankState = s[0].state.tanks[1]
	var foe: TankState = s[0].state.tanks[0]
	var p := bot.profile
	var a := foe.pos + SimMath.dir(foe.heading + p.flank_angle_rad) * p.flank_radius_m
	var b := foe.pos + SimMath.dir(foe.heading - p.flank_angle_rad) * p.flank_radius_m
	bot.last_behaviour = DuelBot.FLANK
	me.pos = a + Vector2(1, 1)
	assert_eq(bot._flank_goal(me, foe), a, "the nearer side when the flank starts")
	me.pos = b + Vector2(1, 1)   # now b is the nearer one, e.g. after the enemy's heading wobbled
	assert_eq(bot._flank_goal(me, foe), a, "a flank under way keeps its side (no flip every think: that was the spin)")
	bot.last_behaviour = DuelBot.ENGAGE
	bot._flank_side = 0
	assert_eq(bot._flank_goal(me, foe), b, "not flanking: the nearer side again")


# --- the passive player (B014) ---------------------------------------------------------------------------------------

func test_a_bot_pushes_in_when_the_enemy_never_shoots() -> void:
	var s := _scene([], Vector2(0, 40), Vector2(0, -40), _ai({"passive_push_s": 6, "aim_error_deg": 0.0}))   # 80 m: outside the stand-off, bot fires
	var m: Match = s[0]
	var bot: DuelBot = s[1]
	var before := _run(m, bot, 150)   # 5 s: not yet
	assert_false(before.has(DuelBot.PUSH), "the timer has not run out")
	var stand := m.state.tanks[1].pos.distance_to(m.state.tanks[0].pos)
	assert_gt(stand, 70.0, "standing off at the level's distance")
	var seen := _run(m, bot, 360)
	assert_true(seen.has(DuelBot.PUSH), "after 6 s of calm: push")
	var d := m.state.tanks[1].pos.distance_to(m.state.tanks[0].pos)
	assert_lt(d, stand - 15.0, "the distance shrank")
	assert_lt(d, 60.0, "toward 0.6 x the fighting distance (51 m)")


## The behaviour trace of the bot (80 m from an idle enemy, `passive_push_s` 6) over 600 ticks while [param event] happens at ticks
## 80, 170 and 260: `flash` the enemy's reload jumps up (it fired), `hit` the bot loses hp, `none` nothing.
func _push_trace(event: String) -> Array[StringName]:
	var s := _scene([], Vector2(0, 40), Vector2(0, -40), _ai({"passive_push_s": 6, "aim_error_deg": 0.0}))
	var m: Match = s[0]
	var bot: DuelBot = s[1]
	var seen: Array[StringName] = []
	for i in 600:
		if i % 90 == 80 and i < 300:
			if event == "flash":
				m.state.tanks[0].reload_left_s = 3.0
			elif event == "hit":
				m.state.tanks[1].hp -= 10
		m.step({1: bot.command_for_tick(m)})
		seen.append(bot.last_behaviour)
	return seen


func test_no_push_while_shots_keep_coming_and_push_once_they_stop() -> void:
	for event in ["flash", "hit"]:
		var seen := _push_trace(event)
		assert_false(seen.slice(0, 300).has(DuelBot.PUSH), "%s every 3 s until tick 260: not passive (no push before tick 300)" % event)
		assert_true(seen.slice(300).has(DuelBot.PUSH), "%s: 6 s after the last one, the bot pushes in" % event)
	var quiet := _push_trace("none")
	assert_true(quiet.slice(0, 300).has(DuelBot.PUSH), "control: with nothing happening the push starts inside the first 10 s")


func test_calm_only_counts_an_enemy_within_the_fire_range() -> void:
	# 80 m: seen (sight 100 m) but beyond a 60 m fire range, and the bot stands off at 76 m: nobody is "passive" at that distance
	for cap: float in [60.0, 190.0]:
		var s := _scene([], Vector2(0, 40), Vector2(0, -40), _ai({"passive_push_s": 4, "aim_error_deg": 0.0, "fire_range_m": cap}))
		var seen := _run(s[0], s[1], 600)
		if cap < 70.0:
			assert_false(seen.has(DuelBot.PUSH), "out of fire range: no push however long it looks")
		else:
			assert_true(seen.has(DuelBot.PUSH), "in fire range and calm: push")


func test_losing_sight_resets_the_calm_timer() -> void:
	# enemy in the open 5 s, hidden behind a high wall 2 s, in the open 5 s again: 10 s in sight but never 6 s in a row
	var wall := SimTestUtil.box("hw", "high", Vector2(-30, 0), 20.0, 2.0)
	var s := _scene([wall], Vector2(0, 40), Vector2(0, -40), _ai({"passive_push_s": 6, "aim_error_deg": 0.0}))
	var m: Match = s[0]
	var bot: DuelBot = s[1]
	var seen: Array[StringName] = []
	for i in 360:
		if i == 150:
			SimTestUtil.place(m, 0, Vector2(-60, -40), 0.0)
		elif i == 210:
			SimTestUtil.place(m, 0, Vector2(0, -40), 0.0)
		m.step({1: bot.command_for_tick(m)})
		seen.append(bot.last_behaviour)
	assert_false(seen.has(DuelBot.PUSH), "the 2 s out of sight started the count again")
	var straight := _scene([wall], Vector2(0, 40), Vector2(0, -40), _ai({"passive_push_s": 6, "aim_error_deg": 0.0}))
	assert_true(_run(straight[0], straight[1], 360).has(DuelBot.PUSH), "control: 12 s in sight in a row")


func test_the_flash_reaches_the_brain_after_the_reaction_delay() -> void:
	var s := _scene([], Vector2(0, 40), Vector2(0, -40), _ai({"aim_error_deg": 0.0}))
	var m: Match = s[0]
	var bot: DuelBot = s[1]
	_run(m, bot, 30)
	var fired_at: int = m.state.tick
	m.state.tanks[0].reload_left_s = 3.0
	for i in 20:
		m.step({1: bot.command_for_tick(m)})
	assert_eq(bot._last_flash_tick, fired_at + bot.profile.reaction_ticks, "news of the flash arrives reaction_ticks (10) later")


func test_a_push_goes_via_a_hull_down_spot_nearer_the_enemy_when_there_is_one() -> void:
	# the wall at z = -30 hides a hull at about z = -35.6: 55.6 m from the enemy (the push distance is 51 m, the bot stands at 85 m)
	var s := _scene([_wall("w", Vector2(0, -30))], Vector2(0, -65), Vector2(0, 20), _ai({"passive_push_s": 4, "aim_error_deg": 0.0}))
	var m: Match = s[0]
	var bot: DuelBot = s[1]
	var seen := _run(m, bot, 420)
	assert_true(seen.has(DuelBot.PUSH))
	var goal := bot._driver.goal()
	assert_true(goal.y < -31.0 and goal.y > -42.0 and absf(goal.x) < 8.0, "the push goal is a spot behind the wall (%s)" % goal)
	assert_true(ShellAim.hull_down(m.state.map, m.state.tanks[0].muzzle(), m.state.tanks[1], m.rules), "and the bot ends up hull-down there")


func test_hull_down_holders_that_nobody_shoots_at_leave_their_spots() -> void:
	var s := _scene([_wall("w", Vector2(0, -50))], Vector2(-20, -65), Vector2(0, 20),
		_ai({"hold_hp_frac": 0.7, "passive_push_s": 5, "aim_error_deg": 0.0}))
	var seen := _run(s[0], s[1], 300)
	assert_true(seen.has(DuelBot.HULL_DOWN))
	var late := seen.slice(150)
	assert_true(late.has(DuelBot.PUSH) or late.has(DuelBot.FLANK), "the same timer sends the holder in or round")
	var first_out := late.find(DuelBot.PUSH)
	if first_out >= 0:
		assert_false(late.slice(first_out, first_out + 150).has(DuelBot.HULL_DOWN), "and it does not jump straight back (hold_cooldown_s 10)")


# --- angling under the new face rule ---------------------------------------------------------------------------------

func test_the_angling_search_takes_the_lowest_expected_damage_under_the_angle_limited_face_bonus() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	for pair: Array in [["pz4h", "m4_75"], ["m4_75", "pz4h"], ["pz4g", "m4_75"]]:
		var setup := MatchSetup.new()
		setup.map_id = "duel_arena"
		setup.start = "headon"
		setup.add_seat(0, pair[0])
		setup.add_seat(1, pair[1])
		var m := Match.new(db, setup, 3)
		var bot := DuelBot.new(db, m, 1, "hard")
		var me := m.state.tanks[1]
		var foe := m.state.tanks[0]
		me.pos = Vector2(0, -50)
		foe.pos = Vector2(0, 0)
		var est := foe.pos
		var offset := bot.best_angle_offset(me, foe, est, m.rules)
		var p := bot.profile
		assert_lte(absf(offset), p.max_angle_rad + 1.0e-9, "%s vs %s: within the level's limit" % pair)
		var chosen := bot.damage_at_offset(me, foe, est, offset, m.rules)
		var best := INF
		var square := bot.damage_at_offset(me, foe, est, 0.0, m.rules)
		for k in range(-p.angle_samples, p.angle_samples + 1):
			var phi := p.max_angle_rad * float(k) / float(p.angle_samples)
			best = minf(best, bot.damage_at_offset(me, foe, est, phi, m.rules))
		var slack := p.angle_switch_gain_frac * foe.def.gun.base_damage() + 1.0e-6
		assert_lte(chosen, best + slack, "%s vs %s: the chosen offset is the minimum of the model (%.1f vs %.1f)" % [pair[0], pair[1], chosen, best])
		assert_lte(chosen, square + 1.0e-6, "never worse than square-on")
		# the rule the model prices: a side hit at 45 deg or more counts as a front hit (no bonus)
		var rules := m.rules.armour
		assert_eq(rules.face_mult("side", deg_to_rad(44.0)), rules.face_damage_mult["side"])
		assert_eq(rules.face_mult("side", deg_to_rad(45.0)), rules.face_damage_mult["front"])


# --- determinism -----------------------------------------------------------------------------------------------------

func test_the_new_behaviours_are_deterministic_on_the_arena() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	var runs: Array = []
	for _r in 2:
		var setup := MatchSetup.new()
		setup.map_id = "duel_arena"
		setup.start = "headon"
		setup.add_seat(0, "pz4g")
		setup.add_seat(1, "m4_75")
		var m := Match.new(db, setup, 41)
		var b0 := DuelBot.new(db, m, 0, "normal")
		var b1 := DuelBot.new(db, m, 1, "normal")
		b0.use_abilities = true
		b1.use_abilities = true
		var digest := HashCtx.new()
		for i in 1500:
			var c0 := b0.command_for_tick(m)
			var c1 := b1.command_for_tick(m)
			digest.put_vec2(c0.aim_point)
			digest.put_float(c0.throttle)
			digest.put_bool(c1.fire)
			digest.put_string(String(b1.last_behaviour))
			m.step({0: c0, 1: c1})
		runs.append([m.state_hash(), digest.digest(), b0.cover_entries, b1.cover_entries, b0.arc_shots_over_cover])
	assert_eq(runs[0], runs[1], "same seed, same state hash, same commands and counters")


## A lobbing bot on a map with a wall, hold on and a short passive timer, the enemy idle: `[state hash, command digest, behaviours seen,
## shots commanded]`.
func _hold_push_lob_run() -> Array:
	var ai := _ai({"hold_hp_frac": 0.7, "passive_push_s": 4, "aim_error_deg": 1.0})
	var s := _scene([_wall("w", Vector2(0, -20))], Vector2(-15, 30), Vector2(0, -45), ai, _lobber())
	var m: Match = s[0]
	var bot: DuelBot = s[1]
	var digest := HashCtx.new()
	var seen := {}
	for i in 900:
		var c := bot.command_for_tick(m)
		digest.put_vec2(c.aim_point)
		digest.put_float(c.throttle)
		digest.put_float(c.steer)
		digest.put_bool(c.fire)
		digest.put_string(String(bot.last_behaviour))
		m.step({1: c})
		seen[bot.last_behaviour] = true
	var kinds: Array = seen.keys()
	kinds.sort()
	return [m.state_hash(), digest.digest(), kinds, bot.shots_commanded]


func test_hold_push_and_lob_are_deterministic() -> void:
	var a := _hold_push_lob_run()
	var b := _hold_push_lob_run()
	assert_eq(a, b, "same seed, same everything")
	assert_true((a[2] as Array).has(&"hull_down") or (a[2] as Array).has(&"push"), "the run used the new behaviours: %s" % str(a[2]))
	assert_gt(int(a[3]), 0, "and the lob fired")

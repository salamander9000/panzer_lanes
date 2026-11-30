extends GutTest
## The 2.6 ability conditions of `BotAbilities` (data/ai/abilities.json `when`): `withdrawing`, `hit_recently`, `holding_spot`,
## `front_shot` (lined up, frontal pen / partial, the enemy can be blinded), `hvap_needed`, `precise_shot`, `advancing`; each true
## and false. Fixture: `t_med` (team 0) at (0, 50) facing `t_heavy` (team 1) at (0, -50), 100 m apart, sight 100 m; the rules are
## written here (not the live tuning).

const FIRE_RANGE := 150.0
const RULES := {
	"smoke_screen": {"when": "withdrawing", "hp_frac": 0.4, "recent_s": 2.0, "min_goal_m": 15},
	"brace": {"when": "hit_recently", "recent_s": 2.0},
	"ambush": {"when": "holding_spot"},
	"vision_port_shot": {"when": "front_shot", "reload_left_s": 0.5, "front_arc_deg": 40},
	"hvap": {"when": "hvap_needed", "reload_left_s": 0.5},
	"precision_shot": {"when": "precise_shot", "reload_left_s": 0.5, "min_range_m": 55},
	"steady_advance": {"when": "advancing", "reload_left_s": 0.5},
}


func after_each() -> void:
	SimTestUtil.cleanup()


func _m() -> Match:
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.add_seat(0, "t_med")
	setup.add_seat(1, "t_heavy")
	var db := SimTestUtil.new_db()
	var m := Match.new(db, setup, 1)
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -50), 180.0)
	return m


func _upd(ba: BotAbilities, m: Match, behaviour: StringName, pic: BotAbilities.Picture = null, seen: bool = true) -> void:
	ba.update(m.state, m.state.tanks[0], [1] as Array[int] if seen else ([] as Array[int]), behaviour, FIRE_RANGE, pic)


func _pic(goal_dist: float = 30.0, ticks_since_flash: int = 1000000) -> BotAbilities.Picture:
	var p := BotAbilities.Picture.new()
	p.goal_dist = goal_dist
	p.ticks_since_flash = ticks_since_flash
	return p


# --- withdrawing -----------------------------------------------------------------------------------------------------

func test_withdrawing_when_retreating_or_badly_hurt() -> void:
	var m := _m()
	var ba := BotAbilities.new(RULES)
	_upd(ba, m, &"engage", _pic())
	assert_false(ba.holds("smoke_screen"), "healthy, engaging")
	_upd(ba, m, &"retreat", _pic())
	assert_true(ba.holds("smoke_screen"), "retreating")
	m.state.tanks[0].hp = int(m.state.tanks[0].max_hp * 0.39)
	_upd(ba, m, &"engage", _pic())
	assert_true(ba.holds("smoke_screen"), "hp below 0.4")


func test_crossing_open_ground_under_fire_to_a_spot_pops_smoke() -> void:
	var m := _m()
	var me := m.state.tanks[0]
	var ba := BotAbilities.new(RULES)
	me.speed = 6.0   # the hull moves
	for b: StringName in [&"cover", &"hull_down", &"push"]:
		_upd(ba, m, b, _pic(30.0, 30))
		assert_true(ba.holds("smoke_screen"), "%s: moving toward a spot, the enemy fired 1 s ago" % b)
	_upd(ba, m, &"engage", _pic(30.0, 30))
	assert_false(ba.holds("smoke_screen"), "plain engaging is not a crossing (no smoke at first sight)")
	_upd(ba, m, &"flank", _pic(30.0, 30))
	assert_false(ba.holds("smoke_screen"))
	_upd(ba, m, &"cover", _pic(14.0, 30))
	assert_false(ba.holds("smoke_screen"), "14 m to go is not worth a cloud")
	_upd(ba, m, &"cover", _pic(15.0, 30))
	assert_true(ba.holds("smoke_screen"), "exactly min_goal_m")
	me.speed = 0.0
	_upd(ba, m, &"cover", _pic(30.0, 30))
	assert_false(ba.holds("smoke_screen"), "standing still: nothing is being crossed")
	me.speed = 6.0
	ba.update(m.state, me, [] as Array[int], &"cover", FIRE_RANGE, _pic(30.0, 30))
	assert_false(ba.holds("smoke_screen"), "nobody in sight: no flash to have seen")


func test_an_enemy_in_range_that_does_not_shoot_is_not_fire() -> void:
	# the playtester's case: a bot pushing a passive player popped smoke at once because the enemy was "in range"
	var m := _m()
	var me := m.state.tanks[0]
	var ba := BotAbilities.new(RULES)
	me.speed = 6.0
	for b: StringName in [&"cover", &"hull_down", &"push"]:
		_upd(ba, m, b, _pic(30.0))   # in sight, in range, no wall between, but nobody fired
		assert_false(ba.holds("smoke_screen"), "%s: no hit, no flash: no smoke" % b)
	_upd(ba, m, &"push", _pic(30.0, 60))
	assert_true(ba.holds("smoke_screen"), "the flash was exactly recent_s ago (2 s)")
	_upd(ba, m, &"push", _pic(30.0, 61))
	assert_false(ba.holds("smoke_screen"), "older than recent_s")


func test_a_hit_counts_as_fire_while_crossing_until_it_is_no_longer_recent() -> void:
	var m := _m()
	var me := m.state.tanks[0]
	var ba := BotAbilities.new(RULES)
	me.speed = 6.0
	_upd(ba, m, &"cover", _pic(30.0))
	assert_false(ba.holds("smoke_screen"))
	me.hp -= 20
	_upd(ba, m, &"cover", _pic(30.0))
	assert_true(ba.holds("smoke_screen"), "hit within recent_s while crossing")
	m.state.tick += m.state.ability_rules.ticks(2.0) + 1
	_upd(ba, m, &"cover", _pic(30.0))
	assert_false(ba.holds("smoke_screen"), "the hit is no longer recent")


# --- hit_recently, holding_spot ---------------------------------------------------------------------------------------

func test_brace_waits_for_a_hit_not_for_first_sight() -> void:
	var m := _m()
	var ba := BotAbilities.new(RULES)
	_upd(ba, m, &"engage", _pic())
	assert_false(ba.holds("brace"), "an enemy in range alone is not enough")
	m.state.tanks[0].hp -= 5
	_upd(ba, m, &"engage", _pic())
	assert_true(ba.holds("brace"), "hp dropped")
	m.state.tick += m.state.ability_rules.ticks(2.0)
	assert_true(ba.holds("brace"), "exactly recent_s")
	m.state.tick += 1
	assert_false(ba.holds("brace"), "past it")


func test_ambush_needs_a_held_spot() -> void:
	var m := _m()
	var me := m.state.tanks[0]
	var ba := BotAbilities.new(RULES)
	for b: StringName in [&"hull_down", &"cover"]:
		_upd(ba, m, b, _pic())
		assert_true(ba.holds("ambush"), "%s, standing" % b)
	_upd(ba, m, &"engage", _pic())
	assert_false(ba.holds("ambush"), "standing in the open")
	me.speed = 4.0
	_upd(ba, m, &"hull_down", _pic())
	assert_false(ba.holds("ambush"), "still on the way to the spot")


# --- front_shot (Vision Port Shot) ---------------------------------------------------------------------------------------

func _lined(face: String = "front", result: String = "pen", dist: float = 50.0) -> BotAbilities.Picture:
	var p := _pic()
	p.lined_up = true
	p.shot_face = face
	p.shot_result = result
	p.target_dist = dist
	return p


func test_vision_port_shot_needs_a_lined_up_frontal_hit_on_an_enemy_that_can_be_blinded() -> void:
	var m := _m()
	var foe := m.state.tanks[1]
	var ba := BotAbilities.new(RULES)
	_upd(ba, m, &"engage", _lined())
	assert_true(ba.holds("vision_port_shot"), "in the enemy's front arc, lined up, a front pen")
	_upd(ba, m, &"engage", _lined("front", "partial"))
	assert_true(ba.holds("vision_port_shot"), "a partial blinds too")
	_upd(ba, m, &"engage", _lined("front", "chip"))
	assert_false(ba.holds("vision_port_shot"), "a chip does not blind")
	_upd(ba, m, &"engage", _lined("side", "pen"))
	assert_false(ba.holds("vision_port_shot"), "not the front face")
	var p := _lined()
	p.lined_up = false
	_upd(ba, m, &"engage", p)
	assert_false(ba.holds("vision_port_shot"), "not aimed yet")
	m.state.tanks[0].reload_left_s = 0.51
	_upd(ba, m, &"engage", _lined())
	assert_false(ba.holds("vision_port_shot"), "not loaded")
	m.state.tanks[0].reload_left_s = 0.0
	# the enemy blinded already, then in its recovery immunity, then free again
	foe.statuses.append(StatusState.make("blinded", m.state.tick, m.state.tick + 90, 0))
	_upd(ba, m, &"engage", _lined())
	assert_false(ba.holds("vision_port_shot"), "already blinded")
	foe.statuses.clear()
	foe.immune_until["blinded"] = m.state.tick + 100
	_upd(ba, m, &"engage", _lined())
	assert_false(ba.holds("vision_port_shot"), "immune to blinding for now")
	m.state.tick += 100
	_upd(ba, m, &"engage", _lined())
	assert_true(ba.holds("vision_port_shot"), "the immunity is over")
	# the bot at the enemy's side: not in the front arc (the enemy faces +z, the bot stands at +x)
	m.state.tanks[0].pos = Vector2(60, -50)
	_upd(ba, m, &"engage", _lined())
	assert_false(ba.holds("vision_port_shot"), "outside the front arc")


# --- hvap_needed -----------------------------------------------------------------------------------------------------------

func test_hvap_only_when_the_normal_round_cannot_penetrate_but_the_apcr_can() -> void:
	var m := _m()
	var ba := BotAbilities.new(RULES)
	var p := _pic()
	p.has_apcr = true
	p.shot_result = "partial"
	p.apcr_result = "pen"
	_upd(ba, m, &"engage", p)
	assert_true(ba.holds("hvap"), "AP partial, HVAP pen")
	p.shot_result = "pen"
	_upd(ba, m, &"engage", p)
	assert_false(ba.holds("hvap"), "the normal round penetrates anyway")
	p.shot_result = "chip"
	p.apcr_result = "partial"
	_upd(ba, m, &"engage", p)
	assert_false(ba.holds("hvap"), "HVAP would not penetrate either")
	p.apcr_result = "pen"
	p.has_apcr = false
	_upd(ba, m, &"engage", p)
	assert_false(ba.holds("hvap"), "no apcr table")
	p.has_apcr = true
	m.state.tanks[0].reload_left_s = 2.0
	_upd(ba, m, &"engage", p)
	assert_false(ba.holds("hvap"), "not loaded")


# --- precise_shot, advancing -------------------------------------------------------------------------------------------------

func test_precision_shot_at_range_or_at_a_hull_down_target_when_lined_up() -> void:
	var m := _m()
	var ba := BotAbilities.new(RULES)
	_upd(ba, m, &"engage", _lined("front", "pen", 60.0))
	assert_true(ba.holds("precision_shot"), "60 m, lined up")
	_upd(ba, m, &"engage", _lined("front", "pen", 55.0))
	assert_true(ba.holds("precision_shot"), "exactly min_range_m")
	_upd(ba, m, &"engage", _lined("front", "pen", 40.0))
	assert_false(ba.holds("precision_shot"), "close and open: no need")
	var small := _lined("front", "pen", 40.0)
	small.enemy_hull_down = true
	_upd(ba, m, &"engage", small)
	assert_true(ba.holds("precision_shot"), "a small hull-down target")
	small.lined_up = false
	_upd(ba, m, &"engage", small)
	assert_false(ba.holds("precision_shot"), "not lined up")


func test_steady_advance_only_while_pushing_and_moving() -> void:
	var m := _m()
	var me := m.state.tanks[0]
	var ba := BotAbilities.new(RULES)
	me.speed = 3.0
	_upd(ba, m, &"push", _pic())
	assert_true(ba.holds("steady_advance"))
	_upd(ba, m, &"engage", _pic())
	assert_false(ba.holds("steady_advance"), "only for a push")
	me.speed = 0.0
	_upd(ba, m, &"push", _pic())
	assert_false(ba.holds("steady_advance"), "standing")
	me.speed = 3.0
	me.reload_left_s = 2.0
	_upd(ba, m, &"push", _pic())
	assert_false(ba.holds("steady_advance"), "no shot soon")


func test_a_pushing_bot_creeps_while_steady_advance_runs() -> void:
	var m := _m()
	var db := SimTestUtil.new_db()
	var bot := DuelBot.new(db, m, 0, "normal")
	var me := m.state.tanks[0]
	me.mods.steady_speed_frac = 0.4
	assert_eq(bot._creep(me, Vector2(1.0, 0.3)), Vector2(0.4, 0.3), "throttle capped, steering kept")
	me.mods.steady_speed_frac = 0.0
	assert_eq(bot._creep(me, Vector2(1.0, 0.3)), Vector2(1.0, 0.3), "no ability: untouched")


# --- the bot fills the picture --------------------------------------------------------------------------------------------

func test_the_bot_reports_what_hvap_would_do_from_the_armour_model() -> void:
	# AP 150 / 100 / 50 mm at 0 / 100 / 200 m against a 200 mm front: not a penetration; the gun's apcr 400 mm flat is
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.add_seat(0, "t_med")
	setup.add_seat(1, "t_heavy")
	var db := SimTestUtil.new_db({
		"gun_mut": func(g: Dictionary) -> void:
			g["ammo"]["apcr"] = {"pen_mm": {"0": 400, "100": 380, "200": 360}, "damage_mult": 1.0},
		"tank_mut": func(_id: String, d: Dictionary) -> void:
			d["armour"]["front"]["mm"] = 200})
	var m := Match.new(db, setup, 1)
	SimTestUtil.place(m, 0, Vector2(0, -60), 180.0)   # the bot's seat 0
	SimTestUtil.place(m, 1, Vector2(0, -10), 0.0)   # facing it, 50 m
	var bot := DuelBot.new(db, m, 0, "hard")
	bot.use_abilities = true
	for i in 60:
		m.step({0: bot.command_for_tick(m)})
	assert_ne(bot._shot_eval.get("result", ""), "pen", "the normal round does not penetrate 200 mm at 50 m")
	assert_eq(bot._apcr_result, "pen", "the apcr round would")
	bot._fill_picture(m.state.tanks[0])
	assert_true(bot._picture.has_apcr)
	assert_eq(bot._picture.apcr_result, "pen")
	assert_eq(bot._picture.shot_face, "front")

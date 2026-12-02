extends GutTest
## Bot ability use and crew picks (sim/ai/bot_abilities.gd, bot_builds.gd, DuelBot): every condition of
## `data/ai/abilities.json` true and false in a constructed state, the bot sends Q / E only when usable and never with
## `use_abilities` off, a blinded bot loses a far target, the crew pick preference, the round-robin build ranks.
## Fixture: `t_med` (team 0, medium) at (0, 50) facing `t_heavy` (team 1) at (0, -50): 100 m apart, sight 100 m, gun reload
## 3 s, range 200 (see sim_test_util.gd). The rules used are the fixture copy of ai/abilities.json.

const FIRE_RANGE := 150.0

## The data the last [method _m] match was built from.
var _used_db: DataDB


func after_each() -> void:
	SimTestUtil.cleanup()


func _db(roles: Dictionary = {"t_med": ["medium", ""]}, three: bool = false) -> DataDB:
	return SimTestUtil.new_db({"tank_mut": func(id: String, d: Dictionary) -> void:
		if roles.has(id):
			d["role"] = roles[id][0]
			if roles[id][1] != "":
				d["abilities"] = {"E": roles[id][1]},
		"map_mut": func(m: Dictionary) -> void:
			if three:
				m["starts"]["a"] = [
					{"team": 0, "pos": [0, 50], "heading_deg": 0}, {"team": 0, "pos": [12, 50], "heading_deg": 0},
					{"team": 1, "pos": [0, -50], "heading_deg": 180},
				]})


## Seats: t_med (team 0) vs t_heavy (team 1), plus with [param three] an ally t_heavy of team 0 at (20, 50).
func _m(three: bool = false, roles: Dictionary = {"t_med": ["medium", ""]}) -> Match:
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.add_seat(0, "t_med")
	if three:
		setup.add_seat(0, "t_heavy")
	setup.add_seat(1, "t_heavy")
	_used_db = _db(roles, three)
	var m := Match.new(_used_db, setup, 1)
	assert_eq(m.errors.size(), 0, str(m.errors))
	SimTestUtil.place(m, 0, Vector2(0, 50), 0.0)
	if three:
		SimTestUtil.place(m, 1, Vector2(12, 50), 0.0)
		SimTestUtil.place(m, 2, Vector2(0, -50), 180.0)
	else:
		SimTestUtil.place(m, 1, Vector2(0, -50), 180.0)
	return m


func _foe(m: Match) -> int:
	return m.state.tanks.size() - 1


func _ba(m: Match) -> BotAbilities:
	return BotAbilities.new(_used_db.ai("abilities")["rules"])


func _upd(ba: BotAbilities, m: Match, visible: Array[int], behaviour: StringName = &"engage", range_m: float = FIRE_RANGE,
		pic: BotAbilities.Picture = null) -> void:
	ba.update(m.state, m.state.tanks[0], visible, behaviour, range_m, pic)


func _see(m: Match) -> Array[int]:
	return [_foe(m)] as Array[int]


func _none() -> Array[int]:
	return [] as Array[int]


# --- conditions -------------------------------------------------------------------------------------------------

func test_retreating() -> void:
	var m := _m()
	var ba := _ba(m)
	_upd(ba, m, _see(m))
	assert_false(ba.holds("sprint"), "healthy and engaging")
	_upd(ba, m, _see(m), &"retreat")
	assert_true(ba.holds("sprint"), "behaviour retreat")
	_upd(ba, m, _see(m))
	m.state.tanks[0].hp = int(m.state.tanks[0].max_hp * 0.4)
	_upd(ba, m, _see(m))
	assert_true(ba.holds("fighting_withdrawal"), "hp below hp_frac 0.5")
	m.state.tanks[0].hp = int(m.state.tanks[0].max_hp * 0.5)
	_upd(ba, m, _see(m))
	assert_false(ba.holds("sprint"), "exactly at hp_frac is not below")


func test_taking_fire_by_hp_drop_or_enemy_in_range() -> void:
	var m := _m()
	var ba := _ba(m)
	_upd(ba, m, _none())
	assert_false(ba.holds("brace"), "quiet")
	m.state.tanks[0].hp -= 10
	_upd(ba, m, _none())
	assert_true(ba.holds("brace"), "hit just now (hp dropped)")
	m.state.tick += m.state.ability_rules.ticks(1.5)   # recent_s 1.5: still within
	assert_true(ba.holds("brace"))
	m.state.tick += 1
	assert_false(ba.holds("brace"), "recent_s passed")
	_upd(ba, m, _see(m))
	assert_true(ba.holds("brace"), "a visible enemy within fire range")
	_upd(ba, m, _see(m), &"engage", 50.0)
	assert_false(ba.holds("brace"), "visible but out of fire range, no recent hit")
	m.state.tanks[0].hp += 5   # healing is no hit
	_upd(ba, m, _none())
	m.state.tick += 100
	assert_false(ba.holds("brace"))


func test_smoke_is_a_retreat_ability() -> void:
	var m := _m()
	var ba := _ba(m)
	var me := m.state.tanks[0]
	_upd(ba, m, _see(m))   # an enemy in range alone does not pop smoke (it would blind the bot itself)
	for id in ["smoke_screen", "smoke_dischargers"]:
		assert_false(ba.holds(id), "%s: healthy, engaging" % id)
	_upd(ba, m, _see(m), &"retreat")
	assert_true(ba.holds("smoke_screen"))
	assert_true(ba.holds("smoke_dischargers"))
	me.hp = int(me.max_hp * 0.39)
	_upd(ba, m, _see(m))
	assert_true(ba.holds("smoke_screen"), "hp below 0.4")
	me.hp = int(me.max_hp * 0.4)
	_upd(ba, m, _see(m))
	assert_false(ba.holds("smoke_screen"), "exactly 0.4 is not below")


func test_holding_still_and_watching() -> void:
	var m := _m()
	var ba := _ba(m)
	_upd(ba, m, _none())
	assert_true(ba.holds("ambush"), "stationary, nobody in sight")
	assert_true(ba.holds("observe"), "watching: stationary, nobody in sight")
	_upd(ba, m, _see(m))
	assert_false(ba.holds("ambush"), "an enemy in sight, in the open")
	assert_false(ba.holds("observe"))
	_upd(ba, m, _see(m), &"cover")
	assert_true(ba.holds("ambush"), "in cover with an enemy in sight")
	assert_false(ba.holds("observe"), "watching needs nobody in sight")
	m.state.tanks[0].speed = 5.0
	_upd(ba, m, _none())
	assert_false(ba.holds("ambush"), "moving")
	assert_false(ba.holds("observe"))


func test_allies_hurt() -> void:
	var m := _m(true, {"t_med": ["support", ""]})
	var ba := _ba(m)
	var ally := m.state.tanks[1]
	_upd(ba, m, [2] as Array[int])
	assert_false(ba.holds("repair_aura"), "everybody healthy")
	ally.hp = ally.max_hp - int(m.state.tanks[0].max_hp * 0.1)
	_upd(ba, m, [2] as Array[int])
	assert_false(ba.holds("repair_aura"), "10 % of my max HP missing < 25 %")
	ally.hp = ally.max_hp - int(m.state.tanks[0].max_hp * 0.3)
	_upd(ba, m, [2] as Array[int])
	assert_true(ba.holds("repair_aura"), "30 % missing on an ally in range")
	ally.pos = Vector2(0, 50 + 18.5)   # the aura's radius is 18 m
	_upd(ba, m, [2] as Array[int])
	assert_false(ba.holds("repair_aura"), "the ally is out of the aura's range")
	ally.pos = Vector2(12, 50)
	ally.alive = false
	_upd(ba, m, [2] as Array[int])
	assert_false(ba.holds("repair_aura"), "a dead ally is not healed")
	ally.alive = true
	ally.hp = ally.max_hp
	m.state.tanks[0].hp = m.state.tanks[0].max_hp - int(m.state.tanks[0].max_hp * 0.3)
	_upd(ba, m, [2] as Array[int])
	assert_true(ba.holds("repair_aura"), "self counts")


func test_shot_conditions_need_an_enemy_in_range_and_a_nearly_loaded_gun() -> void:
	var m := _m()
	var me := m.state.tanks[0]
	var ba := _ba(m)
	me.reload_left_s = 0.0
	_upd(ba, m, _none())
	assert_false(ba.holds("precision_shot"), "no enemy in sight")
	_upd(ba, m, _see(m))
	assert_true(ba.holds("precision_shot"), "enemy in range, loaded")
	assert_true(ba.holds("hvap"))
	me.reload_left_s = 0.5
	_upd(ba, m, _see(m))
	assert_true(ba.holds("precision_shot"), "reload left exactly at the limit")
	me.reload_left_s = 0.51
	_upd(ba, m, _see(m))
	assert_false(ba.holds("precision_shot"), "reloading")
	me.reload_left_s = 0.0
	_upd(ba, m, _see(m), &"engage", 50.0)
	assert_false(ba.holds("precision_shot"), "the enemy is beyond fire range")


func test_moving_shot() -> void:
	var m := _m()
	var me := m.state.tanks[0]
	var ba := _ba(m)
	me.reload_left_s = 0.0
	_upd(ba, m, _see(m))
	assert_false(ba.holds("stabilizer"), "standing")
	me.speed = 4.0
	_upd(ba, m, _see(m))
	assert_true(ba.holds("stabilizer"))
	assert_true(ba.holds("moving_fire"))
	assert_true(ba.holds("steady_advance"))
	_upd(ba, m, _none())
	assert_false(ba.holds("stabilizer"), "moving but nobody in sight")
	me.reload_left_s = 2.0
	_upd(ba, m, _see(m))
	assert_false(ba.holds("stabilizer"), "reloading")


func test_front_shot_needs_the_enemy_to_face_the_bot() -> void:
	var m := _m()
	var foe := m.state.tanks[_foe(m)]
	var me := m.state.tanks[0]
	var ba := _ba(m)
	me.reload_left_s = 0.0
	var pic := BotAbilities.Picture.new()   # the bot is lined up and its shot would be a front penetration (2.6: see test_sandbox_bot_abilities)
	pic.lined_up = true
	pic.shot_face = "front"
	pic.shot_result = "pen"
	_upd(ba, m, _see(m), &"engage", FIRE_RANGE, pic)
	assert_true(ba.holds("vision_port_shot"), "the enemy faces me")
	foe.heading = deg_to_rad(180.0 - 39.0)   # 39 deg off: inside the 40 deg arc
	_upd(ba, m, _see(m), &"engage", FIRE_RANGE, pic)
	assert_true(ba.holds("vision_port_shot"), "inside the front arc")
	foe.heading = deg_to_rad(180.0 - 41.0)
	_upd(ba, m, _see(m), &"engage", FIRE_RANGE, pic)
	assert_false(ba.holds("vision_port_shot"), "just outside the arc")
	foe.heading = deg_to_rad(0.0)   # its back to me
	_upd(ba, m, _see(m), &"engage", FIRE_RANGE, pic)
	assert_false(ba.holds("vision_port_shot"), "I am behind it")
	foe.heading = deg_to_rad(180.0)
	me.reload_left_s = 2.0
	_upd(ba, m, _see(m), &"engage", FIRE_RANGE, pic)
	assert_false(ba.holds("vision_port_shot"), "gun not nearly loaded")


func test_after_turn() -> void:
	var m := _m()
	var me := m.state.tanks[0]
	var ba := _ba(m)
	me.reload_left_s = 0.5
	_upd(ba, m, _see(m))   # first sample: no heading history yet
	assert_false(ba.holds("quick_lay"))
	for i in 20:   # 3 deg per tick = 60 deg in 20 ticks, inside the 1.5 s window
		me.heading += deg_to_rad(3.0)
		_upd(ba, m, _see(m))
	assert_true(ba.holds("quick_lay"), "turned 60 deg >= 45 within the window")
	me.reload_left_s = 1.5
	_upd(ba, m, _see(m))
	assert_false(ba.holds("quick_lay"), "reload left above reload_left_s 1.0")
	me.reload_left_s = 0.5
	for i in 50:   # standing still: the turn leaves the 45-tick window
		_upd(ba, m, _see(m))
	assert_false(ba.holds("quick_lay"), "the turn is older than window_s")
	for i in 20:   # swerving left and right nets nothing
		me.heading += deg_to_rad(3.0 if i < 10 else -3.0)
		_upd(ba, m, _see(m))
	assert_false(ba.holds("quick_lay"), "no net turn")
	for i in 10:   # a small turn
		me.heading += deg_to_rad(3.0)
		_upd(ba, m, _see(m))
	assert_false(ba.holds("quick_lay"), "30 deg < 45")


func test_never_and_unknown_rules() -> void:
	var m := _m()
	var ba := _ba(m)
	me_ready(m)
	_upd(ba, m, _see(m))
	assert_false(ba.holds("demolition_shot"), "when: never")
	assert_false(ba.holds("no_such_ability"), "no rule")
	var empty := BotAbilities.new()
	empty.update(m.state, m.state.tanks[0], _see(m), &"engage", FIRE_RANGE)
	assert_eq(empty.choose(m.state, m.state.tanks[0]), "", "no rules: never")


func me_ready(m: Match) -> void:
	m.state.tanks[0].reload_left_s = 0.0


# --- choose and the bot -----------------------------------------------------------------------------------------

func test_choose_returns_only_usable_slots_in_q_then_e_order() -> void:
	var m := _m(false, {"t_med": ["medium", "precision_shot"]})
	var me := m.state.tanks[0]
	me_ready(m)
	var ba := _ba(m)
	_upd(ba, m, _see(m), &"retreat")   # retreating -> smoke_screen (Q); enemy in range, loaded -> precision_shot (E)
	assert_eq(ba.choose(m.state, me), "Q")
	me.crew.level = 3
	_upd(ba, m, _see(m), &"retreat")
	assert_eq(ba.choose(m.state, me), "Q", "Q first")
	me.cooldowns["smoke"] = m.state.tick + 100
	assert_eq(ba.choose(m.state, me), "E", "Q on cooldown, E unlocked and ready")
	me.crew.level = 1
	assert_eq(ba.choose(m.state, me), "", "E locked at crew level 1")
	me.crew.level = 3
	me.cooldowns["precision_shot"] = m.state.tick + 100
	assert_eq(ba.choose(m.state, me), "", "both on cooldown")
	me.cooldowns.clear()
	m.state.abilities_enabled = false
	assert_eq(ba.choose(m.state, me), "", "abilities disabled")


func _bot_duel(use: bool, level: int, roles: Dictionary) -> Array:
	var m := _m(false, roles)
	m.state.tanks[0].crew.level = level
	m.state.tanks[1].crew.level = level
	var bots: Array[DuelBot] = [DuelBot.new(_used_db, m, 0, "normal"), DuelBot.new(_used_db, m, 1, "normal")]
	for b in bots:
		b.use_abilities = use
	return [m, bots]


func test_bot_sends_abilities_only_when_usable_and_never_with_the_switch_off() -> void:
	var roles := {"t_med": ["medium", "precision_shot"], "t_heavy": ["heavy", ""]}
	for use in [false, true]:
		var pair := _bot_duel(use, 3, roles)
		var m: Match = pair[0]
		var bots: Array[DuelBot] = pair[1]
		var sent := 0
		var refused := 0
		var used := 0
		for i in 900:
			var cmds := {}
			for b in bots:
				var c := b.command_for_tick(m)
				if c.ability != "":
					sent += 1
					assert_eq(Abilities.refusal(m.state, m.state.tanks[b.seat_id], c.ability), "",
							"tick %d: the bot only asks for what is usable" % i)
				cmds[b.seat_id] = c
			var ev := m.step(cmds)
			refused += SimTestUtil.of_type(ev, &"ability_refused").size()
			used += SimTestUtil.of_type(ev, &"ability_used").size()
		assert_eq(refused, 0, "no refused requests (use=%s)" % use)
		assert_eq(used, sent, "every request was used (use=%s)" % use)
		if use:
			assert_gt(sent, 0, "the bots use abilities when they may")
			assert_eq(bots[0].abilities_sent["Q"] + bots[0].abilities_sent["E"] + bots[1].abilities_sent["Q"] + bots[1].abilities_sent["E"], sent)
		else:
			assert_eq(sent, 0, "use_abilities off: never")


func test_bot_does_not_fire_while_sprinting() -> void:
	var pair := _bot_duel(false, 1, {"t_med": ["light", ""], "t_heavy": ["heavy", ""]})
	var m: Match = pair[0]
	var bot: DuelBot = pair[1][0]
	var me := m.state.tanks[0]
	me.statuses.append(StatusState.make("sprint", 0, 300, 0, "sprint"))
	Abilities.refresh_mods(m.state)
	assert_true(me.mods.no_fire)
	for i in 120:
		var c := bot.command_for_tick(m)
		assert_false(c.fire, "no shot is asked for while sprinting")
		m.step({0: c, 1: TankCommand.new()})
		me.statuses.clear()
		me.statuses.append(StatusState.make("sprint", 0, 300, 0, "sprint"))


func test_a_blinded_bot_loses_a_far_target() -> void:
	var pair := _bot_duel(false, 1, {"t_med": ["medium", ""], "t_heavy": ["heavy", ""]})
	var m: Match = pair[0]
	var seeing: DuelBot = pair[1][0]
	for i in 30:
		seeing.command_for_tick(m)
		m.step({})
	assert_eq(seeing.target_id, 1, "unblinded: the enemy at exactly 100 m is seen")
	var pair2 := _bot_duel(false, 1, {"t_med": ["medium", ""], "t_heavy": ["heavy", ""]})
	var m2: Match = pair2[0]
	var blind: DuelBot = pair2[1][0]
	for i in 30:
		m2.state.tanks[0].statuses.clear()
		m2.state.tanks[0].statuses.append(StatusState.make("blinded", m2.state.tick, m2.state.tick + 90, 1, "vision_port_shot"))
		blind.command_for_tick(m2)
		m2.step({})
	assert_eq(blind.target_id, -1, "blinded (20 m): the enemy 100 m away is not seen")
	m2.state.tanks[1].pos = Vector2(0, 50 - 15)   # 15 m: inside the blind range
	for i in 40:
		m2.state.tanks[0].statuses.clear()
		m2.state.tanks[0].statuses.append(StatusState.make("blinded", m2.state.tick, m2.state.tick + 90, 1, "vision_port_shot"))
		blind.command_for_tick(m2)
		m2.step({})
	assert_eq(blind.target_id, 1, "blinded but the enemy is within the blind range")


# --- crew picks ---------------------------------------------------------------------------------------------------

func test_crew_pick_takes_the_best_ranked_offer_else_the_first() -> void:
	var pair := _bot_duel(false, 1, {"t_med": ["medium", ""], "t_heavy": ["heavy", ""]})
	var m: Match = pair[0]
	var bot: DuelBot = pair[1][0]
	var me := m.state.tanks[0]
	assert_eq(bot.command_for_tick(m).crew_pick, "", "no offer: no pick")
	me.crew.offers = ["mobility", "snap_lay", "eagle_eye"] as Array[String]
	assert_eq(bot.command_for_tick(m).crew_pick, "snap_lay", "medium build: snap_lay comes before mobility")
	me.crew.offers = ["field_repairs", "eagle_eye", "mobility"] as Array[String]
	assert_eq(bot.command_for_tick(m).crew_pick, "mobility", "the only offered skill that is in the medium build")
	me.crew.offers = ["field_repairs", "eagle_eye"] as Array[String]
	assert_eq(bot.command_for_tick(m).crew_pick, "field_repairs", "none in the build: the first offer")
	assert_false(bot.use_abilities, "picks do not need use_abilities")


## ADR 0048: picks never time out, so a bot must pick on its own, also while its tank is dead (a respawn wait).
func test_a_bot_picks_at_once_also_while_dead() -> void:
	var pair := _bot_duel(false, 1, {"t_med": ["medium", ""], "t_heavy": ["heavy", ""]})
	var m: Match = pair[0]
	var bot: DuelBot = pair[1][0]
	var me := m.state.tanks[0]
	me.crew.offers = ["mobility", "snap_lay", "eagle_eye"] as Array[String]
	me.alive = false
	var cmd := bot.command_for_tick(m)
	assert_eq(cmd.crew_pick, "snap_lay", "a dead bot's pick goes out too")
	var ev := m.step({0: cmd})
	assert_eq(SimTestUtil.of_type(ev, &"crew_skill_picked").size(), 1, "the sim takes a dead tank's pick")
	assert_true(me.crew.offers.is_empty())


func test_pick_helper_and_scout_counts_as_light() -> void:
	var builds := {"light": ["mobility", "eagle_eye"], "medium": ["fast_loader"]}
	assert_eq(BotBuilds.pick(builds, "scout", ["eagle_eye", "mobility"] as Array[String]), "mobility")
	assert_eq(BotBuilds.pick(builds, "td", ["eagle_eye", "mobility"] as Array[String]), "eagle_eye", "unknown role: first offer")
	assert_eq(BotBuilds.pick(builds, "medium", [] as Array[String]), "")


# --- build ranks --------------------------------------------------------------------------------------------------

class FakeDB extends DataDB:
	var _crew_data: Dictionary
	var _builds: Dictionary

	func _init(p_crew: Dictionary, p_builds: Dictionary) -> void:
		_crew_data = p_crew
		_builds = p_builds

	func crew() -> Dictionary:
		return _crew_data

	func ai(name: String) -> Dictionary:
		return {"builds": _builds} if name == "builds" else {}


func _fake() -> FakeDB:
	var crew := {"skills": {
		"fl": {"ranks": {"reload_mult": [0.9, 0.8, 0.7]}},
		"ai": {"ranks": {"x": [1, 2, 3]}},
		"sn": {"ranks": {"x": [1, 2, 3]}},
		"lo": {"ranks": {"x": [1, 2]}},
		"nope": {"implemented": false, "ranks": {"x": [1, 2, 3]}},
	}}
	return FakeDB.new(crew, {"medium": ["fl", "nope", "ai", "sn"], "light": ["lo"]})


func test_build_ranks_round_robin() -> void:
	var db := _fake()
	assert_eq(BotBuilds.build_ranks(db, "medium", 0), {})
	assert_eq(BotBuilds.build_ranks(db, "medium", 1), {"fl": 1})
	assert_eq(BotBuilds.build_ranks(db, "medium", 2), {"fl": 1, "ai": 1}, "the unimplemented skill is skipped")
	assert_eq(BotBuilds.build_ranks(db, "medium", 5), {"fl": 2, "ai": 2, "sn": 1})
	assert_eq(BotBuilds.build_ranks(db, "medium", 7), {"fl": 3, "ai": 2, "sn": 2})


func test_build_ranks_respect_caps_and_run_out() -> void:
	var db := _fake()
	assert_eq(BotBuilds.build_ranks(db, "medium", 9), {"fl": 3, "ai": 3, "sn": 3})
	assert_eq(BotBuilds.build_ranks(db, "medium", 50), {"fl": 3, "ai": 3, "sn": 3}, "more picks than ranks: all capped")
	assert_eq(BotBuilds.build_ranks(db, "light", 5), {"lo": 2}, "cap = rank array length 2")
	assert_eq(BotBuilds.build_ranks(db, "scout", 1), {"lo": 1}, "scout is light")
	assert_eq(BotBuilds.build_ranks(db, "td", 3), {}, "no build for the role")
	var skills: Dictionary = db.crew()["skills"]
	assert_eq(CrewRules.max_rank_of(skills["fl"]), 3)
	assert_eq(CrewRules.max_rank_of(skills["lo"]), 2)
	assert_eq(CrewRules.max_rank_of({}), 0)


func test_build_ranks_of_the_real_data_pass_the_match_check() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	var medium := BotBuilds.build_ranks(db, "medium", 5)
	assert_eq(medium, {"fast_loader": 1, "steady_aim": 1, "snap_lay": 1, "smooth_driving": 1, "mobility": 1})
	for level in [1, 5, 10]:
		var setup := MatchSetup.new()
		setup.map_id = "duel_arena"
		setup.start = "headon"
		setup.add_seat(0, "pz4g")
		setup.add_seat(1, "m4_75")
		for i in 2:
			setup.set_seat_crew(i, level, BotBuilds.build_ranks(db, "medium", level - 1))
		assert_eq(Match.check_setup(db, setup), PackedStringArray(), "level %d" % level)

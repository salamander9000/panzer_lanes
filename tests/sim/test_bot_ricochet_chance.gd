extends GutTest
## Bots and the ricochet chance (progression overhaul "Step 2 ricochet-chance", Bots): the duel bot scores a shot on a tank at
## `damage x (1 - ricochet_chance)`, the fire gate compares that with its threshold (a chance bounce alone refuses nothing, a
## geometric ricochet still does), the target's Brace shows in the numbers, and the ability condition `front_threat` (Brace).
## Fixture: `t_med` (team 0) at (0, 10) facing `t_heavy` (team 1, role medium) at (0, -40), the gun's AP pen set to 100: its front plate is 100 mm, the face
## multiplier 0.8 (see test_ricochet_chance.gd); the bot's gun is the fixture's.

const FIRE_RANGE := 150.0

var _used_db: DataDB


func after_each() -> void:
	SimTestUtil.cleanup()


# --- the duel bot: scoring ---------------------------------------------------------------------------------------------

## `[db, match, bot]`: t_med (bot, seat 0) vs t_heavy; the ricochet table gives the target [param chance] (0 = table off).
func _duel(chance: float, level: String = "hard", opts: Dictionary = {}) -> Array:
	var o := {"gun_mut": func(g: Dictionary) -> void:
		g["ammo"]["ap"]["pen_mm"] = 100.0}   # pen = the front plate: no overmatch scaling, the chance is the table's
	o.merge(opts)
	var db := SimTestUtil.new_db(o)
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.add_seat(0, "t_med")
	setup.add_seat(1, "t_heavy")
	var m := Match.new(db, setup, 1)
	if chance > 0.0:
		m.rules.armour.ricochet_chance_by_class = {"medium": chance}
		m.rules.armour.ricochet_chance_max = 0.45
	SimTestUtil.place(m, 0, Vector2(0, 10), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, -40), 180.0)
	return [db, m, DuelBot.new(db, m, 0, level)]


func _pin(m: Match, id: int, pos: Vector2) -> void:
	var t := m.state.tanks[id]
	t.pos = pos
	t.prev_pos = pos
	t.speed = 0.0


## Runs the bot [param ticks] with both tanks pinned; returns the number of ticks it asked to fire.
func _shots(d: Array, ticks: int = 150) -> int:
	var m: Match = d[1]
	var bot: DuelBot = d[2]
	var fired := 0
	for i in ticks:
		_pin(m, 0, Vector2(0, 10))
		_pin(m, 1, Vector2(0, -40))
		var c := bot.command_for_tick(m)
		if c.fire:
			fired += 1
		m.step({0: c})
	return fired


func test_a_front_shot_is_scored_at_damage_times_one_minus_the_chance() -> void:
	var off := _duel(0.0)
	var on := _duel(0.30)
	var ev_off: Dictionary = (off[2] as DuelBot)._evaluate((off[1] as Match).state.tanks[0].muzzle(), (off[1] as Match).state.tanks[1],
			(off[1] as Match).rules, (off[1] as Match).state.tanks[0].def.gun)
	var me: TankState = (on[1] as Match).state.tanks[0]
	var ev: Dictionary = (on[2] as DuelBot)._evaluate(me.muzzle(), (on[1] as Match).state.tanks[1], (on[1] as Match).rules, me.def.gun)
	assert_eq(ev["face"], "front")
	assert_eq(ev["result"], "pen", "a chance bounce is no result")
	assert_almost_eq(float(ev["ricochet_chance"]), 0.30, 1e-9)
	assert_gt(float(ev_off["hit_dmg"]), 0.0)
	assert_eq(float(ev_off["ricochet_chance"]), 0.0)
	assert_almost_eq(float(ev["hit_dmg"]), float(ev_off["hit_dmg"]) * 0.70, 1e-9, "damage x (1 - chance)")
	assert_almost_eq(float(ev["dmg"]), float(ev["hit_dmg"]) * float(ev["chance"]), 1e-9, "x the hit chance as before")


func test_the_targets_brace_points_count_in_the_score() -> void:
	var d := _duel(0.10)
	var m: Match = d[1]
	var bot: DuelBot = d[2]
	var me := m.state.tanks[0]
	var plain: Dictionary = bot._evaluate(me.muzzle(), m.state.tanks[1], m.rules, me.def.gun)
	m.state.tanks[1].mods.ricochet_add = 0.25   # the foe braces: 10 + 25 points
	var braced: Dictionary = bot._evaluate(me.muzzle(), m.state.tanks[1], m.rules, me.def.gun)
	assert_almost_eq(float(braced["ricochet_chance"]), 0.35, 1e-9)
	assert_almost_eq(float(braced["hit_dmg"]), float(plain["hit_dmg"]) / 0.90 * 0.65, 1e-6)


func test_the_bot_sees_the_foes_brace_on_its_ghost_while_it_is_in_sight() -> void:
	var d := _duel(0.10)
	var m: Match = d[1]
	var bot: DuelBot = d[2]
	_shots(d, 60)   # it has seen the foe
	var ghost: TankState = (bot._target as BotTrack).ghost
	assert_true(bot._target.visible_now)
	m.state.tanks[1].mods.ricochet_add = 0.25   # the foe braces
	bot._see_target_mods(m, ghost)
	assert_almost_eq(ghost.mods.ricochet_add, 0.25, 1e-9, "read from the visible foe")
	var ev: Dictionary = bot._evaluate(m.state.tanks[0].muzzle(), ghost, m.rules, m.state.tanks[0].def.gun)
	assert_almost_eq(float(ev["ricochet_chance"]), 0.35, 1e-9, "the ghost scores with it")
	bot._target.visible_now = false
	m.state.tanks[1].mods.ricochet_add = 0.0
	bot._see_target_mods(m, ghost)
	assert_almost_eq(ghost.mods.ricochet_add, 0.25, 1e-9, "out of sight: the last seen value stays")


func test_a_geometric_ricochet_has_no_chance_weighting_and_stays_refused() -> void:
	var d := _duel(0.30, "hard", {"tank_mut": func(id: String, t: Dictionary) -> void:
		if id == "t_heavy":
			t["armour"]["front"] = {"mm": 100, "slope_deg": 80}})
	assert_eq(_shots(d), 0, "a predicted geometric ricochet is refused (block: %s)" % (d[2] as DuelBot).fire_block)
	assert_eq((d[2] as DuelBot).fire_block, &"result")


func test_the_fire_gate_compares_the_weighted_damage_with_its_threshold() -> void:
	# front hit = 80 % of the gun's damage; gate 0.60: 0.8 x (1 - 0.10) = 0.72 fires, 0.8 x (1 - 0.40) = 0.48 does not
	var low := _duel(0.10)
	(low[2] as DuelBot).profile.min_fire_dmg_frac = 0.60
	assert_gt(_shots(low), 0, "a small chance: the weighted damage is above the gate (block: %s)" % (low[2] as DuelBot).fire_block)
	var high := _duel(0.40)
	(high[2] as DuelBot).profile.min_fire_dmg_frac = 0.60
	assert_eq(_shots(high), 0, "a high chance drops it below the gate")
	assert_eq((high[2] as DuelBot).fire_block, &"result")
	var off := _duel(0.0)
	(off[2] as DuelBot).profile.min_fire_dmg_frac = 0.60
	assert_gt(_shots(off), 0, "feature off: the unweighted 0.8 fires")


func test_a_chance_alone_refuses_nothing_at_the_shipped_gate() -> void:
	var d := _duel(0.45)   # the cap: 0.8 x 0.55 = 0.44, far above the shipped gate
	assert_gt(_shots(d), 0, "fires (block: %s)" % (d[2] as DuelBot).fire_block)


func test_weighted_flank_score_follows_the_chance() -> void:
	# the flank scoring reads the same `hit_dmg`: a front shot with a chance scores lower than without
	var off := _duel(0.0)
	var on := _duel(0.40)
	for d: Array in [off, on]:
		_shots(d, 40)
	assert_almost_eq((on[2] as DuelBot)._best_frac, (off[2] as DuelBot)._best_frac * 0.60, 1e-6)


func test_without_the_chance_keys_the_decisions_are_unchanged() -> void:
	var a := _duel(0.0)
	var b := _duel(0.0)
	var logs: Array[String] = []
	for d: Array in [a, b]:
		var m: Match = d[1]
		var bot: DuelBot = d[2]
		var digest := HashCtx.new()
		for i in 200:
			var c := bot.command_for_tick(m)
			digest.put_vec2(c.aim_point)
			digest.put_bool(c.fire)
			m.step({0: c})
		logs.append("%d %d" % [digest.digest(), m.state_hash()])
	assert_eq(logs[0], logs[1], "deterministic")
	var me: TankState = a[1].state.tanks[0]
	var ev: Dictionary = (a[2] as DuelBot)._evaluate(me.muzzle(), a[1].state.tanks[1], a[1].rules, me.def.gun)
	assert_eq(float(ev["ricochet_chance"]), 0.0)
	var e := Armour.expected_vs_tank(me.def.gun, me.muzzle(), a[1].state.tanks[1], a[1].rules.armour)
	assert_eq(float(ev["hit_dmg"]), float(e["damage"]), "hit_dmg is the plain damage")


# --- BotAbilities: front_threat ------------------------------------------------------------------------------------------

func _am(heading_deg: float = 0.0) -> Match:
	var db := SimTestUtil.new_db()
	_used_db = db
	var setup := MatchSetup.new()
	setup.map_id = "m_test"
	setup.start = "a"
	setup.add_seat(0, "t_med")
	setup.add_seat(1, "t_heavy")
	var m := Match.new(db, setup, 1)
	SimTestUtil.place(m, 0, Vector2(0, 50), heading_deg)
	SimTestUtil.place(m, 1, Vector2(0, -50), 180.0)
	return m


func _ba() -> BotAbilities:
	return BotAbilities.new({"brace": {"when": "front_threat", "recent_s": 2.0, "front_arc_deg": 35}})


func _upd(ba: BotAbilities, m: Match, visible: Array[int], pic: BotAbilities.Picture = null, range_m: float = FIRE_RANGE) -> void:
	ba.update(m.state, m.state.tanks[0], visible, &"engage", range_m, pic)


func _see() -> Array[int]:
	return [1] as Array[int]


func _flash(ticks_ago: int) -> BotAbilities.Picture:
	var pic := BotAbilities.Picture.new()
	pic.ticks_since_flash = ticks_ago
	return pic


func test_front_threat_needs_an_enemy_ahead_that_just_fired() -> void:
	var m := _am()
	var ba := _ba()
	_upd(ba, m, _see(), _flash(1000000))
	assert_false(ba.holds("brace"), "in front but quiet: no flash, not hit")
	_upd(ba, m, _see(), _flash(30))
	assert_true(ba.holds("brace"), "in front, fired 1 s ago")
	_upd(ba, m, _see(), _flash(61))
	assert_false(ba.holds("brace"), "fired more than recent_s ago")
	_upd(ba, m, _see(), _flash(60))
	assert_true(ba.holds("brace"), "exactly recent_s ago")


func test_front_threat_after_a_hit() -> void:
	var m := _am()
	var ba := _ba()
	_upd(ba, m, _see(), _flash(1000000))
	m.state.tanks[0].hp -= 10   # hit just now
	_upd(ba, m, _see(), _flash(1000000))
	assert_true(ba.holds("brace"), "hit within recent_s with the enemy ahead")
	for i in 70:
		m.state.tick += 1
		_upd(ba, m, _see(), _flash(1000000))
	assert_false(ba.holds("brace"), "the hit is more than 2 s old")


func test_front_threat_arc_behind_and_range() -> void:
	var m := _am()
	var me := m.state.tanks[0]
	var ba := _ba()
	me.heading = deg_to_rad(34.0)
	_upd(ba, m, _see(), _flash(0))
	assert_true(ba.holds("brace"), "34 deg off the bow: inside the 35 deg arc")
	me.heading = deg_to_rad(36.0)
	_upd(ba, m, _see(), _flash(0))
	assert_false(ba.holds("brace"), "36 deg: outside")
	me.heading = deg_to_rad(-34.0)
	_upd(ba, m, _see(), _flash(0))
	assert_true(ba.holds("brace"), "either side")
	me.heading = deg_to_rad(180.0)   # the enemy is behind
	_upd(ba, m, _see(), _flash(0))
	assert_false(ba.holds("brace"), "the enemy is behind the bot")
	me.heading = 0.0
	_upd(ba, m, _see(), _flash(0), 60.0)
	assert_false(ba.holds("brace"), "out of fire range (100 m away, range 60)")
	_upd(ba, m, [] as Array[int], _flash(0))
	assert_false(ba.holds("brace"), "nobody in sight")

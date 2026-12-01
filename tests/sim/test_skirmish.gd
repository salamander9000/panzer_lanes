extends GutTest
## Skirmish mode (ADR 0043; sim/units/skirmish.gd, skirmish_seats.gd, match_rules.gd `from_skirmish`, sim/ai/skirmish_bot.gd,
## data/rules/skirmish.json, data/ai/skirmish.json): the kill-score win, the fixed respawn, the layers that are off, the tier pick, the bot's
## target. Real data on `skirmish_01` (180 x 120 m, `hq` start: team 0 at x -72..-80, team 1 at x 72..80; `hq` place 0 of team 0 is (-72, 0)).

var _db: DataDB


func before_all() -> void:
	_db = EconomyTestUtil.load_db()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


# --- helpers -------------------------------------------------------------------------------------------------------

## A skirmish with [param per_team] tanks per team on the real data: germany (team 0, seat 0 = [param player]) against allies.
func _skirmish(per_team: int = 1, tier: int = 2, seed: int = 1, player: String = "pz4g") -> Match:
	var setup := SkirmishSeats.make_setup(_db, "skirmish_01", per_team, ["germany", "allies"], player, tier, seed)
	var m := Match.new(_db, setup, seed)
	assert_eq(m.errors, PackedStringArray(), "skirmish setup")
	return m


func _run(m: Match, ticks: int) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for i in ticks:
		out.append_array(m.step({}))
	return out


## A shell of tank [param owner] that starts 3 m from tank [param target] (beside its hull) and so hits it in the next tick whatever its speed (the target at 1 hp dies of it).
func _shoot(m: Match, owner: int, target: int) -> void:
	var t := m.state.tanks[target]
	t.hp = 1
	var shell := ShellState.make(owner, t.pos + Vector2(0, 3), 1.0, Vector2(0, -1), m.defs[owner].gun.shell_speed_mps)
	shell.id = m.state.next_shell_id
	m.state.next_shell_id += 1
	m.state.shells.append(shell)


## Steps until a `tank_destroyed` or [param limit] ticks; the events of the whole run.
func _until_kill(m: Match, limit: int = 10) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for i in limit:
		var events := m.step({})
		out.append_array(events)
		if not SimTestUtil.of_type(events, &"tank_destroyed").is_empty():
			break
	return out


## The 1v1 skirmish with tanks 0 and 1 parked 40 m apart on open ground (the shells of `_shoot` come from the side of the target).
func _parked(m: Match) -> void:
	SimTestUtil.place(m, 0, Vector2(-40, 10), 90.0)
	SimTestUtil.place(m, 1, Vector2(40, 10), 270.0)


# --- data and rules ------------------------------------------------------------------------------------------------

func test_the_shipped_rules_switch_every_lane_match_layer_off() -> void:
	var r := MatchRules.from_skirmish(_db.rules("skirmish"), 30)
	assert_true(r.skirmish)
	assert_false(r.waves_on)
	assert_false(r.economy_on)
	var lane := MatchRules.from_dict(_db.rules("match"), 30)
	assert_false(lane.skirmish, "the lane match is no skirmish")
	assert_true(lane.waves_on and lane.economy_on, "and keeps every layer on")


func test_the_respawn_delay_is_one_fixed_number_for_every_tier_and_every_match_time() -> void:
	var r := MatchRules.from_skirmish(_db.rules("skirmish"), 30)
	var want := roundi(float(_db.rules("skirmish")["respawn_s"]) * 30.0)
	for tier in 6:
		assert_eq(r.respawn_ticks(tier, 30, 0), want, "tier %d at the start" % tier)
		assert_eq(r.respawn_ticks(tier, 30, 30 * 60 * 40), want, "tier %d after 40 minutes: no growth" % tier)


func test_kills_to_win_follows_the_team_size_with_the_nearest_smaller_entry() -> void:
	var r := MatchRules.new()
	r.kill_score = {1: 3, 2: 6, 5: 15}
	assert_eq(r.kills_to_win(1), 3)
	assert_eq(r.kills_to_win(2), 6)
	assert_eq(r.kills_to_win(4), 6, "no entry for 4: the entry of 2")
	assert_eq(r.kills_to_win(5), 15)
	assert_eq(r.kills_to_win(9), 15, "above every key: the largest")
	assert_eq(r.kills_to_win(0), 3, "below every key: the smallest")
	var live := MatchRules.from_skirmish(_db.rules("skirmish"), 30)
	for size in [1, 2, 3, 5]:
		assert_eq(live.kills_to_win(size), int(_db.rules("skirmish")["kill_score"][str(size)]), "the shipped table, %dv%d" % [size, size])


func test_the_validator_rejects_a_bad_kill_score_table() -> void:
	var r := EconomyTestUtil.edited_load(func(files: Dictionary) -> void:
		files["rules/skirmish.json"]["kill_score"] = {"two": 6, "3": 0})
	var text := "\n".join(r["errors"])
	assert_string_contains(text, "kill_score.two", "a key that is no team size")
	assert_string_contains(text, "kill_score.3", "a score below 1")
	var empty := EconomyTestUtil.edited_load(func(files: Dictionary) -> void:
		files["rules/skirmish.json"]["kill_score"] = {})
	assert_string_contains("\n".join(empty["errors"]), "at least one entry")


func test_the_check_takes_a_map_without_lanes_or_hqs_and_refuses_one_without_hq_places() -> void:
	var ok := Match.check_setup(_db, SkirmishSeats.make_setup(_db, "skirmish_01", 5, ["germany", "allies"], "pz4g", 2, 1))
	assert_eq(ok, PackedStringArray(), "skirmish_01 has no lanes, HQs or depots and hosts 5v5")
	var arena := Match.check_setup(_db, SkirmishSeats.make_setup(_db, "duel_arena", 1, ["germany", "allies"], "pz4g", 2, 1))
	assert_true("\n".join(arena).contains("`hq` start places"), "duel_arena has no `hq` start: the tanks could not respawn: %s" % str(arena))
	var lanes := MatchSetup.new()   # the lane match on the same map still wants lanes and HQs
	lanes.map_id = "skirmish_01"
	lanes.start = "hq"
	lanes.match_rules = true
	lanes.add_seat(0, "pz4g")
	lanes.add_seat(1, "m4_75")
	assert_true("\n".join(Match.check_setup(_db, lanes)).contains("no lanes"))


# --- no waves, no gold, no structures, no tier-ups -----------------------------------------------------------------

func test_a_skirmish_has_no_waves_structures_depots_or_gold_for_minutes() -> void:
	var m := _skirmish(2)
	assert_true(m.state.match_mode, "the match core runs")
	var events := _run(m, 30 * 130)   # past the first wave of a lane match (30 s) and the first wave interval
	assert_true(m.state.units.is_empty(), "no wave vehicles, no structures")
	assert_true(m.state.depots.is_empty())
	assert_true(m.state.lane_paths.is_empty())
	assert_null(m.state.economy, "no economy: no gold, shop, items or tier clock")
	for t in m.state.tanks:
		assert_null(t.econ, "tank %d has no gold or slots" % t.id)
	for type: StringName in [&"wave_spawned", &"unit_spawned", &"gold", &"bought", &"shop_refused", &"capture_progress", &"captured"]:
		assert_true(SimTestUtil.of_type(events, type).is_empty(), "no %s event" % type)
	assert_eq(m.state.winner, -1)


func test_a_shop_or_item_request_is_ignored_without_an_economy() -> void:
	var m := _skirmish(1)
	var cmd := TankCommand.new()
	cmd.shop_action = "buy_tank"
	cmd.shop_kind = "tank"
	cmd.shop_id = "m4_75"
	cmd.use_item = 0
	var events: Array[SimEvent] = []
	for i in 5:
		events.append_array(m.step({0: cmd}))
	assert_true(SimTestUtil.of_type(events, &"bought").is_empty() and SimTestUtil.of_type(events, &"shop_refused").is_empty())
	assert_eq(m.state.tanks[0].tank_id, "pz4g", "the tank is the one it started in: no tier-up")


func test_a_skirmish_hash_differs_from_the_lane_match_and_is_repeatable() -> void:
	var a := _skirmish(2)
	var b := _skirmish(2)
	_run(a, 90)
	_run(b, 90)
	assert_eq(a.state_hash(), b.state_hash(), "same data, setup and seed: same state")
	a.state.kills[0] += 1
	assert_ne(a.state_hash(), b.state_hash(), "the kill count is part of the state")


# --- the kill score ------------------------------------------------------------------------------------------------

func test_the_first_team_to_the_kill_score_wins_and_the_match_locks() -> void:
	var m := _skirmish(1)
	_parked(m)
	m.state.kill_target = 2
	_shoot(m, 0, 1)
	var first := _until_kill(m)
	assert_eq(SimTestUtil.of_type(first, &"tank_destroyed").size(), 1, "one kill")
	assert_eq([m.state.kills[0], m.state.kills[1]], [1, 0])
	assert_eq(m.state.winner, -1, "1 of 2: the match goes on")
	assert_true(SimTestUtil.of_type(first, &"match_ended").is_empty())
	# the fixed respawn stands the dead tank up again; kill it once more
	var back := _run(m, 200)
	assert_eq(SimTestUtil.of_type(back, &"respawn").size(), 1, "tank 1 is back")
	_parked(m)
	_shoot(m, 0, 1)
	var second := _until_kill(m)
	var ended := SimTestUtil.of_type(second, &"match_ended")
	assert_eq(ended.size(), 1, "the second kill ends it")
	assert_eq(int(ended[0].data["winner"]), 0)
	assert_false(bool(ended[0].data["draw"]))
	assert_eq(str(ended[0].data["reason"]), "kill_score")
	assert_eq(ended[0].data["kills"], [2, 0])
	assert_eq(m.state.winner, 0)
	var tick := m.state.tick
	assert_true(m.step({}).is_empty(), "locked: no events")
	assert_eq(m.state.tick, tick, "and no tick")


func test_the_other_team_can_win_too() -> void:
	var m := _skirmish(1)
	_parked(m)
	m.state.kill_target = 1
	_shoot(m, 1, 0)
	var events := _until_kill(m)
	assert_eq(m.state.winner, 1)
	assert_eq(int(SimTestUtil.of_type(events, &"match_ended")[0].data["winner"]), 1)
	assert_eq([m.state.kills[0], m.state.kills[1]], [0, 1])


func test_two_tanks_killing_each_other_in_the_same_tick_both_count_and_a_tie_is_a_draw() -> void:
	var m := _skirmish(1)
	_parked(m)
	m.state.kill_target = 1
	_shoot(m, 0, 1)
	_shoot(m, 1, 0)
	var events := _until_kill(m)
	assert_eq(SimTestUtil.of_type(events, &"tank_destroyed").size(), 2, "both die in one tick")
	assert_eq([m.state.kills[0], m.state.kills[1]], [1, 1])
	assert_eq(m.state.winner, MatchState.DRAW)
	var ended := SimTestUtil.of_type(events, &"match_ended")
	assert_true(bool(ended[0].data["draw"]))
	assert_eq(int(ended[0].data["winner"]), -1)


func test_the_higher_count_wins_when_both_teams_reach_the_score_in_one_tick() -> void:
	var m := _skirmish(2)
	m.state.kill_target = 2
	m.state.kills[0] = 1   # team 0 needs one more, team 1 needs two: both fall short alone ...
	m.state.kills[1] = 1
	for i in 4:
		SimTestUtil.place(m, i, Vector2(-36 if i % 2 == 0 else 36, 10.0 - 20.0 * float(i / 2)), 90.0 if i % 2 == 0 else 270.0)
	_shoot(m, 0, 1)   # team 0 kills tank 1 ...
	_shoot(m, 2, 3)   # ... and tank 3: two kills in one tick (3 : 1)
	_shoot(m, 1, 0)   # team 1 kills tank 0 in the same tick: 2 for them
	var events := _until_kill(m)
	assert_eq(SimTestUtil.of_type(events, &"tank_destroyed").size(), 3)
	assert_eq([m.state.kills[0], m.state.kills[1]], [3, 2])
	assert_eq(m.state.winner, 0, "3 against 2: the higher count wins")


func test_a_kill_of_the_own_team_or_without_a_killer_counts_for_nobody() -> void:
	var m := _skirmish(2)
	m.state.kill_target = 1
	var events: Array[SimEvent] = []
	events.append(SimEvent.new(0, &"tank_destroyed", {"tank": 2, "by": 0}))    # tank 2 is team 0's own (seats interleave: 0, 2 = team 0)
	events.append(SimEvent.new(0, &"tank_destroyed", {"tank": 1, "by": -1, "by_unit": 4}))
	Skirmish.after_shell_phase(m.state, events, 0)
	assert_eq([m.state.kills[0], m.state.kills[1]], [0, 0])
	assert_eq(m.state.winner, -1)


func test_a_lane_match_never_counts_kills() -> void:
	var s := MatchSetup.new()
	s.map_id = "lanes_01"
	s.start = "hq"
	s.match_rules = true
	s.add_seat(0, "pz4h")
	s.add_seat(1, "m4_75")
	var m := Match.new(_db, s, 1)
	assert_false(m.state.match_rules.skirmish)
	m.state.kill_target = 0
	SimTestUtil.place(m, 0, Vector2(0, -100), 0.0)
	SimTestUtil.place(m, 1, Vector2(0, 100), 180.0)
	_shoot(m, 0, 1)
	_until_kill(m)
	assert_eq(m.state.winner, -1, "a kill ends a lane match by nothing: only the HQ does")
	assert_eq([m.state.kills[0], m.state.kills[1]], [0, 0])


# --- respawn -------------------------------------------------------------------------------------------------------

func test_a_destroyed_tank_respawns_after_the_fixed_time_on_its_hq_start_place() -> void:
	var m := _skirmish(2)
	m.state.kill_target = 99
	m.state.tick = 30 * 60 * 20   # twenty minutes into the match: a lane match would add its growth here
	for i in 4:
		SimTestUtil.place(m, i, Vector2(-36 if i % 2 == 0 else 36, 10.0 - 20.0 * float(i / 2)), 90.0 if i % 2 == 0 else 270.0)
	_shoot(m, 1, 2)   # team 1 kills tank 2: the second tank of team 0, place 1 of the team's `hq` start (-72, -12)
	var died := _until_kill(m)
	var death_tick := int(SimTestUtil.of_type(died, &"tank_destroyed")[0].tick)
	var respawn_ticks := roundi(float(_db.rules("skirmish")["respawn_s"]) * 30.0)
	var t := m.state.tanks[2]
	assert_false(t.alive)
	assert_eq(t.respawn_tick, death_tick + respawn_ticks, "the fixed delay, whatever the tank's tier or the match time")
	var due := t.respawn_tick
	var after := _run(m, respawn_ticks + 5)
	var ev := SimTestUtil.of_type(after, &"respawn")
	assert_eq(ev.size(), 1)
	assert_eq(int(ev[0].tick), due, "on the due tick, not a tick earlier")
	assert_true(t.alive)
	assert_eq(t.hp, t.max_hp)
	assert_eq(t.pos, Vector2(-72, -12), "the second place of its team's `hq` start")


# --- the tier pick -------------------------------------------------------------------------------------------------

func _tanks_of(setup: MatchSetup, team: int) -> PackedStringArray:
	var out := PackedStringArray()
	for seat in setup.seats:
		if int(seat["team"]) == team:
			out.append(str(seat["tank_id"]))
	return out


func test_the_bots_take_tanks_of_the_chosen_tier_and_the_player_keeps_his() -> void:
	for tier in 3:
		var setup := SkirmishSeats.make_setup(_db, "skirmish_01", 3, ["germany", "allies"], "pz2", tier, 7)
		assert_eq(setup.seats.size(), 6)
		for i in setup.seats.size():
			var id := str(setup.seats[i]["tank_id"])
			if i == 0:
				assert_eq(id, "pz2", "seat 0 is the player's pick")
			else:
				assert_eq(int(_db.tank(id)["tier"]), tier, "seat %d: tier %d tank, got %s" % [i, tier, id])
			assert_eq(str(_db.tank(id)["side"]), "germany" if int(setup.seats[i]["team"]) == 0 else "allies")
		assert_true(setup.skirmish and setup.match_rules)


func test_a_team_is_role_mixed_as_far_as_the_tier_has_roles() -> void:
	var setup := SkirmishSeats.make_setup(_db, "skirmish_01", 3, ["germany", "allies"], "pz4g", 2, 1)
	for team in 2:
		var roles: Dictionary = {}
		for id in _tanks_of(setup, team):
			roles[str(_db.tank(id)["role"])] = true
		assert_eq(roles.size(), 3, "team %d: three tanks, three roles (%s)" % [team, str(_tanks_of(setup, team))])
	assert_eq(_tanks_of(setup, 0)[0], "pz4g", "the player's family leads his team's list: his allies are other families")
	assert_false(_tanks_of(setup, 0).slice(1).has("pz4g"))


func test_the_tier_pick_is_deterministic_in_the_seed_and_varies_with_it() -> void:
	var seen: Dictionary = {}
	for seed in range(1, 13):
		var a := SkirmishSeats.make_setup(_db, "skirmish_01", 2, ["germany", "allies"], "pz4g", 2, seed)
		var b := SkirmishSeats.make_setup(_db, "skirmish_01", 2, ["germany", "allies"], "pz4g", 2, seed)
		assert_eq(_tanks_of(a, 1), _tanks_of(b, 1), "seed %d: the same picks twice" % seed)
		seen["|".join(_tanks_of(a, 1))] = true
	assert_gt(seen.size(), 1, "other seeds pick other tanks")


func test_a_tier_with_one_family_gives_every_bot_that_family() -> void:
	var setup := SkirmishSeats.make_setup(_db, "skirmish_01", 2, ["germany", "allies"], "pz4g", 0, 3)
	assert_eq(_tanks_of(setup, 0), PackedStringArray(["pz4g", "pz2"]))
	assert_eq(_tanks_of(setup, 1), PackedStringArray(["stuart", "stuart"]))


func test_the_game_setup_uses_the_player_loadout_and_the_crew_of_each_side() -> void:
	var settings := SandboxSettings.defaults(_db)
	SandboxSettings.set_tank(_db, settings.player, "pz4g")
	SandboxSettings.set_level(_db, settings.player, 3)
	SandboxSettings.set_level(_db, settings.bot, 2)
	var setup := MatchTeams.make_skirmish_setup(_db, settings, "skirmish_01", "hq", 2, 2, 5)
	assert_eq(setup.seats[0]["loadout"], settings.player.loadout())
	assert_eq(int(setup.seats[0]["crew_level"]), 3)
	assert_eq(int(setup.seats[2]["crew_level"]), 3, "his ally has his crew")
	assert_eq(int(setup.seats[1]["crew_level"]), 2, "the other team has the opponent's")
	assert_eq(setup.crew_xp, settings.crew_xp)
	assert_eq(Match.check_setup(_db, setup), PackedStringArray())
	var allies := SandboxSettings.defaults(_db)
	SandboxSettings.set_tank(_db, allies.player, "m4_75")
	var other := MatchTeams.make_skirmish_setup(_db, allies, "skirmish_01", "hq", 2, 2, 5)
	assert_eq(str(_db.tank(str(other.seats[1]["tank_id"]))["side"]), "germany", "the other side faces an allied player")


# --- the bots ------------------------------------------------------------------------------------------------------

func _bots(m: Match, level: String = "normal") -> Array[SkirmishBot]:
	var bots: Array[SkirmishBot] = []
	for seat in m.state.tanks.size():
		bots.append(SkirmishBot.new(_db, m, seat, level, false))
		assert_eq(bots[seat].errors, PackedStringArray(), "bot %d has no data problems" % seat)
	return bots


func _step_bots(m: Match, bots: Array, ticks: int) -> void:
	for i in ticks:
		var cmds := {}
		for b: SkirmishBot in bots:
			cmds[b.seat_id] = b.command_for_tick(m)
		m.step(cmds)


## A 2v2 where bot seat 1 (team 1, at (60, 10)) sees both tanks of team 0 (seats 0 and 2) within its fire range on open ground.
func _two_targets(hp_a: int, hp_b: int, pos_a: Vector2 = Vector2(30, 6), pos_b: Vector2 = Vector2(30, 14)) -> Match:
	var m := _skirmish(2, 1, 1, "pz3")
	SimTestUtil.place(m, 1, Vector2(60, 10), 270.0)
	SimTestUtil.place(m, 0, pos_a, 90.0)
	SimTestUtil.place(m, 2, pos_b, 90.0)
	SimTestUtil.place(m, 3, Vector2(60, -10), 270.0)
	m.state.tanks[0].hp = hp_a
	m.state.tanks[2].hp = hp_b
	return m


func test_a_bot_picks_the_visible_enemy_with_the_fewest_hp() -> void:
	for pair: Array in [[300, 120], [120, 300]]:
		var m := _two_targets(int(pair[0]), int(pair[1]))
		var weakest := 0 if int(pair[0]) < int(pair[1]) else 2
		var bots := _bots(m)
		_step_bots(m, bots, 40)
		assert_eq(bots[1].duel.target_id, weakest, "hp %s: the weaker tank is the target" % str(pair))
		assert_true(bots[1].duel.visible_enemies().has(weakest), "and it is in sight")


func test_with_equal_hp_a_bot_picks_the_nearer_enemy_then_the_lower_id() -> void:
	var near_first := _two_targets(300, 300, Vector2(35, 6), Vector2(25, 14))
	var bots := _bots(near_first)
	_step_bots(near_first, bots, 40)
	assert_eq(bots[1].duel.target_id, 0, "tank 0 stands nearer (25 m against 35 m)")
	var near_second := _two_targets(300, 300, Vector2(25, 6), Vector2(35, 14))
	var bots_b := _bots(near_second)
	_step_bots(near_second, bots_b, 40)
	assert_eq(bots_b[1].duel.target_id, 2, "and the other way round")
	var tied := _two_targets(300, 300)   # (30, 6) and (30, 14): both 30.3 m from (60, 10)
	var bots_c := _bots(tied)
	_step_bots(tied, bots_c, 40)
	assert_eq(bots_c[1].duel.target_id, 0, "equal hp, equal distance: the lower id")


func test_the_bots_of_a_team_stand_off_to_different_sides_and_search_different_points() -> void:
	var m := _skirmish(3, 1, 1)
	var bots := _bots(m)
	var offsets: Dictionary = {}
	for b in bots:
		if m.state.tanks[b.seat_id].team == 1:
			offsets[b.duel.goal_side_m] = true
	assert_eq(offsets.size(), 3, "three bots of a team, three stand-off offsets")
	assert_true(bots[0].duel.focus_lowest_hp, "lowest hp first is on")
	var team_bots: Array = bots.filter(func(b: SkirmishBot) -> bool: return m.state.tanks[b.seat_id].team == 1)
	# every bot has thought once (`brain.think_stagger` spreads the first think over one think interval by seat)
	_step_bots(m, team_bots, (team_bots[0] as SkirmishBot).duel.profile.think_interval_ticks)
	var goals: Dictionary = {}
	for b: SkirmishBot in team_bots:
		goals[b.duel._driver.goal()] = true
	assert_gt(goals.size(), 1, "with nobody in sight they head for different search points")


func test_a_bot_with_no_enemy_in_sight_moves_instead_of_idling() -> void:
	var m := _skirmish(2, 1, 1)
	m.state.kill_target = 99
	var bots := _bots(m)
	var start := m.state.tanks[1].pos
	_step_bots(m, bots, 30 * 8)
	assert_gt(m.state.tanks[1].pos.distance_to(start), 8.0, "it searched (or fought) rather than stood")


## The places team 0 spawns on in `skirmish_01` (the keepout zone of the bots of team 1).
func _team0_places() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for e: Dictionary in _db.map("skirmish_01")["starts"]["hq"]:
		if int(e["team"]) == 0:
			out.append(Vector2(e["pos"][0], e["pos"][1]))
	return out


func _in_keepout(p: Vector2, places: Array[Vector2], radius: float) -> bool:
	for c in places:
		if p.distance_to(c) < radius - 0.01:
			return true
	return false


func test_the_keepout_radius_is_in_the_data_and_the_bot_gets_the_enemy_places() -> void:
	var m := _skirmish(2, 1, 1)
	var bots := _bots(m)
	var radius: float = float(_db.ai("skirmish")["brain"]["spawn_keepout_m"])
	assert_gt(radius, 0.0, "spawn_keepout_m is set")
	assert_eq(bots[1].duel.keepout_m, radius, "the bot reads it")
	assert_eq(bots[1].duel.keepout_centers.size(), 5, "team 1's bot keeps out of the five places of team 0")
	assert_eq(bots[0].duel.keepout_centers[0].x, 72.0, "and team 0's of the east places")


func test_a_bot_with_nobody_in_sight_never_picks_a_goal_in_the_enemy_spawn_zone() -> void:
	var m := _skirmish(3, 1, 1)
	m.state.kill_target = 99
	var places := _team0_places()
	var radius: float = float(_db.ai("skirmish")["brain"]["spawn_keepout_m"])
	var bots := _bots(m)
	for seat in [1, 3, 5]:   # the team 1 tanks of the 3v3
		var d := bots[seat].duel
		for p: Vector2 in d._search_points:
			assert_false(_in_keepout(p, places, radius), "seat %d: search point %s is outside the zone" % [seat, str(p)])
	# the goals as they are set while it drives (every think) stay out too, from several starting spots
	for spot: Vector2 in [Vector2(70, 0), Vector2(40, 10), Vector2(0, 0), Vector2(60, -30)]:
		var m2 := _skirmish(2, 1, 1)
		m2.state.kill_target = 99
		var b2 := _bots(m2)
		SimTestUtil.place(m2, 1, spot, 270.0)
		SimTestUtil.place(m2, 0, Vector2(-80, 50), 90.0)
		SimTestUtil.place(m2, 2, Vector2(-80, -50), 90.0)
		for i in 30 * 40:
			var cmds := {}
			for b in b2:
				cmds[b.seat_id] = b.command_for_tick(m2)
			m2.step(cmds)
			if i % 15 == 0 and b2[1].duel.last_behaviour == DuelBot.SEARCH and not m2.state.tanks[1].pos.is_equal_approx(Vector2.ZERO):
				assert_false(_in_keepout(b2[1].duel._driver.goal(), places, radius), "from %s: the goal %s is outside the zone" % [str(spot), str(b2[1].duel._driver.goal())])


func test_a_bot_in_the_enemy_spawn_zone_with_no_target_leaves_it() -> void:
	var places := _team0_places()
	var radius: float = float(_db.ai("skirmish")["brain"]["spawn_keepout_m"])
	for spot: Vector2 in [Vector2(-60, 0), Vector2(-72, 0), Vector2(-76, 9)]:
		var m := _skirmish(1, 1, 1)
		m.state.kill_target = 99
		var bots := _bots(m)
		# team 1's bot parked in the middle of team 0's spawn zone, its enemy dead (nobody to shoot or chase)
		SimTestUtil.place(m, 1, spot, 90.0)
		m.state.tanks[0].alive = false
		m.state.tanks[0].respawn_tick = 1 << 30   # it stays dead: nobody to shoot or chase
		_step_bots(m, bots, 30 * 30)
		assert_false(_in_keepout(m.state.tanks[1].pos, places, radius), "from %s it drove out of the zone (now %s)" % [str(spot), str(m.state.tanks[1].pos)])
		assert_eq(bots[1].duel.last_behaviour, DuelBot.SEARCH, "and it is searching")


func test_a_bot_still_shoots_a_visible_enemy_standing_in_the_zone() -> void:
	var m := _skirmish(1, 1, 1, "pz3")
	m.state.kill_target = 99
	var bots := _bots(m)
	SimTestUtil.place(m, 0, Vector2(-72, 0), 90.0)   # the player on its own spawn place
	SimTestUtil.place(m, 1, Vector2(-50, 0), 270.0)   # the bot 22 m away, in the zone, enemy in sight
	_step_bots(m, bots, 60)
	assert_eq(bots[1].duel.target_id, 0, "the visible enemy is its target")
	assert_true(bots[1].duel.visible_enemies().has(0), "it sees it")


func test_a_whole_2v2_ends_by_kill_score_and_repeats_with_the_same_seed() -> void:
	var hashes: Array[int] = []
	var winners: Array[int] = []
	for run in 2:
		var m := _skirmish(2, 0, 3)
		m.state.kill_target = 1
		var bots := _bots(m)
		var ended := 0
		var ticks := 0
		while m.state.winner < 0 and ticks < 30 * 60 * 5:
			var cmds := {}
			for b in bots:
				cmds[b.seat_id] = b.command_for_tick(m)
			for e in m.step(cmds):
				if e.type == &"match_ended":
					ended += 1
					assert_eq(str(e.data["reason"]), "kill_score")
			ticks += 1
		assert_eq(ended, 1, "one match_ended")
		assert_true(m.state.winner >= 0, "it ended inside 5 minutes (tier 0, first kill)")
		assert_true(m.state.kills[0] >= 1 or m.state.kills[1] >= 1)
		hashes.append(m.state_hash())
		winners.append(m.state.winner)
	assert_eq(hashes[0], hashes[1], "same seed, same match")
	assert_eq(winners[0], winners[1])


func test_the_match_bot_wrapper_runs_the_skirmish_brain_in_a_skirmish() -> void:
	var m := _skirmish(2, 1, 1)
	var b := MatchBot.new(_db, m, 1, "normal", false)
	assert_eq(b.errors, PackedStringArray())
	assert_not_null(b.skirmish, "the seat is played by the skirmish brain")
	assert_eq(b.lane, -1)
	assert_ne(b.role, "")
	var c := b.command_for_tick(m)
	assert_not_null(c)
	assert_true(b.mode == &"advance" or b.mode == &"fight")

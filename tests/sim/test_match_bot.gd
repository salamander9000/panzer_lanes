extends GutTest
## The match brain (roadmap 3.7; sim/ai/match_bot.gd, bot_shopper.gd, bot_unit_gun.gd, bot_view_cache.gd, data/ai/match.json, ai/builds.json
## "shop"): determinism and a pinned match-mode hash, roles and lanes, leaving the HQ, recall and heal, the shop plan and the caps, target
## choice, the ally-in-the-line rule, unit gunnery, respawn, the validator. Real data on lanes_01 (600 x 300 m, lane 0 = the road along
## z = 0, team 0 west); the pinned hash is of the live data (like the other match tests, a data edit that changes the bots' play re-pins it).
## Which data (progression overhaul 1.0, see [EconomyTestUtil]): most tests run on the live `_db`; `test_pinned_match_hash` stays on it on
## purpose. The tests of the shop plan / gold / tier timers and the think-stagger tests run on the frozen snapshot
## (`EconomyTestUtil.snapshot_db()`, per test), so tuning prices, income or tanks does not break them.

## Pinned state hash of a 5v5 all-bot match (Germany vs Allies, normal, seed 1) after 1800 ticks (60 s), **on the live `res://data`** (B127): a tank,
## gun, economy or bot-data edit that changes how the bots play changes it, and the test then needs a re-pin with the reason named.
## Re-pinned 2026-12-01 (match pacing levers, ADR 0042): was 6932551395298510829. UnitState now hashes `super_wave` / `damage_mult` (and unit
## shells `damage_mult`), and the HQ fountain heals the bots near their HQ in the first minute.
## Checked again with the final ADR 0042 tuning (respawn growth 2 / min, super hp x2, fountain unchanged): the first 60 s are before
## any of the growth / super wave effects (waves reach the depots later), so the value did not move.
## Re-pinned 2026-12-01 (ADR 0043 fixes: wrecks pass shells, units can't push tanks, no trucks): was 1884733412672529048.
## Re-pinned 2026-12-01 (think phase stagger per seat, perf-60fps): was -5581797463829114953.
## Re-pinned 2026-12-01 (ADR 0045: game scale data, flat pen; the test runs the lane match at the `long` preset): was 6678003092133268730 (stagger off: -5581797463829114953 -> -5607789632230987775).
## Re-pinned 2026-12-02 (ADR 0045 match scale: the lane match runs at the default `short` preset, the bot / unit / economy distances of the match at the 50 m scale): was -4813500587664042227.
## Re-pinned 2026-12-02 (perf-60fps: `brain.think_stagger` off in the data, it shifted duel and match outcomes, ADR 0046): was 888667602893829077,
## now the stagger-off value; the stagger-on hash of the same match is STAGGER_ON_HASH below.
## Re-pinned 2026-12-02 (ADR 0048: wave units steer round / pass through tanks; the crew changes of the same task also moved it): was 1192445951986364458.
## Re-pinned 2026-12-03 (ADR 0052: face damage 100 / 120 / 150 %, depots do not heal, bots heal at the HQ): was -8807847427141650324.
## Re-pinned 2026-12-03 (match-items: the live data has 6 inventory slots, the slot list is hashed): was 537107773170766188.
## Re-pinned 2026-12-03 (tu-flip: the data flipped to the upgrade trees and the draft numbers, bots buy hull / gun / round upgrades): was -9199138395688246768.
## Re-pinned 2026-12-04 (lanes03, B275 + B300: `lane_by_role.td` 0 -> 1 so a 3v3 team splits 2 + 1 and the 5v5 td goes to lane 1; `brain.home_via_m` 40, a drive from farther than that follows the lane path (recall, trip, lane goal) instead of a straight line through the cliffs): was -8700885221322307137.
const PINNED_HASH: int = 3484419293910717575

var _db: DataDB
## One shared 60 s all-bot match (the slowest thing here): hash, event log text, positions after 20 s, bots.
var _run: Dictionary = {}


func before_all() -> void:
	_db = EconomyTestUtil.load_db()


func after_each() -> void:
	EconomyTestUtil.cleanup()
	SimTestUtil.cleanup()


# --- helpers -----------------------------------------------------------------------------------------------------

## An NvN match with every seat a [MatchBot] (returned as `{m, bots}`).
func _bots_match(per_team: int, seed: int, db: DataDB = null, level: String = "normal", keep_log: bool = true, map_id: String = "lanes_01") -> Dictionary:
	var d := db if db != null else _db
	var setup := MatchSeats.make_setup(d, map_id, per_team, ["germany", "allies"])
	var m := Match.new(d, setup, seed, keep_log)
	assert_eq(m.errors, PackedStringArray(), "match setup")
	var bots: Array[MatchBot] = []
	for seat in m.state.tanks.size():
		var b := MatchBot.new(d, m, seat, level)
		assert_eq(b.errors, PackedStringArray(), "bot %d" % seat)
		bots.append(b)
	return {"m": m, "bots": bots}


func _tick(m: Match, bots: Array[MatchBot], only: Array[int] = []) -> Array[SimEvent]:
	var cmds: Dictionary = {}
	for b in bots:
		if only.is_empty() or only.has(b.seat_id):
			cmds[b.seat_id] = b.command_for_tick(m)
	return m.step(cmds)


func _run_ticks(m: Match, bots: Array[MatchBot], ticks: int, only: Array[int] = []) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for i in ticks:
		out.append_array(_tick(m, bots, only))
	return out


func _log_text(m: Match) -> String:
	var parts := PackedStringArray()
	for e in m.event_log:
		parts.append(JSON.stringify(e.to_dict()))
	return "\n".join(parts)


func _shared_run() -> Dictionary:
	if not _run.is_empty():
		return _run
	var r := _bots_match(5, 1)
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	var at20: Array[Vector2] = []
	var starts: Array[Vector2] = []
	for t in m.state.tanks:
		starts.append(t.pos)
	for i in 1800:
		_tick(m, bots)
		if i == 599:
			for t in m.state.tanks:
				at20.append(t.pos)
	_run = {"m": m, "bots": bots, "hash": m.state_hash(), "log": _log_text(m), "at20": at20, "starts": starts}
	return _run


func _of(events: Array[SimEvent], type: StringName) -> Array[SimEvent]:
	return SimTestUtil.of_type(events, type)


## A quiet released wave vehicle on lane 0 (its gun does not fire: tests are about the tank).
func _unit(m: Match, def_id: String, team: int, pos: Vector2) -> UnitState:
	var u := EconomyTestUtil.add_unit(m, def_id, team, pos)
	u.reload_left_s = 1.0e9
	return u


## Clears the wave out of the way and silences the structures: tests place their own things.
func _quiet(m: Match) -> void:
	for u in m.state.units:
		u.reload_left_s = 1.0e9


# --- determinism, pinned hash, leaving the HQ ----------------------------------------------------------------------

func test_all_bot_match_is_deterministic() -> void:
	var a := _shared_run()
	var r := _bots_match(5, 1)
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	_run_ticks(m, bots, 1800)
	assert_eq(m.state_hash(), a["hash"], "same seed: same state hash")
	assert_eq(_log_text(m), a["log"], "same seed: same event log")
	var other := _bots_match(5, 2)
	var m2: Match = other["m"]
	var bots2: Array[MatchBot] = []
	bots2.assign(other["bots"])
	_run_ticks(m2, bots2, 1800)
	assert_ne(m2.state_hash(), a["hash"], "another seed differs")


func test_pinned_match_hash() -> void:
	# live data, not the fixture dir: a match needs units, economy, rules/match.json and the lanes map, which the fixtures do not carry
	assert_eq(int(_shared_run()["hash"]), PINNED_HASH, "5v5 normal seed 1, 1800 ticks (re-pin after a data / bot change that moves it)")


## The same match with `brain.think_stagger` on, **on the frozen data snapshot** (a data retune must not move it; a sim / bot code change that
## changes how the bots play does, like [constant PINNED_HASH]).
## Re-pinned 2026-12-02 (ADR 0048: wave units steer round / pass through tanks; crew changes of the same task): was 888667602893829077.
const STAGGER_ON_HASH: int = 6627891626692320157
## The same match with the stagger off on the snapshot (equal to PINNED_HASH on 2026-12-03, when the snapshot was taken; PINNED_HASH follows
## the live data from now on, this one only the sim / bot code).
const STAGGER_OFF_HASH: int = -8807847427141650324


func _stagger_db(on: bool) -> DataDB:
	return EconomyTestUtil.snapshot_edited_db(func(files: Dictionary) -> void:
		files["ai/difficulty.json"]["brain"]["think_stagger"] = on)


func test_think_stagger_spreads_the_first_think_by_seat() -> void:
	var r := _bots_match(5, 1, _stagger_db(true))
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	_tick(m, bots)
	var interval: int = (bots[0].duel.profile as BotProfile).think_interval_ticks
	assert_gt(interval, 1, "normal thinks every few ticks")
	assert_true((bots[0].duel.profile as BotProfile).think_stagger, "stagger on")
	var phases := {}
	for b in bots:
		var offset := b.seat_id % interval   # offset 0 thinks on the first tick, and its next think is a full interval later
		assert_eq(b.duel._next_think, m.state.tick - 1 + (offset if offset > 0 else interval), "seat %d first think waits seat mod interval" % b.seat_id)
		phases[b.duel._next_think] = true
	assert_gt(phases.size(), 1, "the seats do not all think on the same first tick")
	assert_eq(phases.size(), mini(bots.size(), interval), "the phases cover the interval")
	_run_ticks(m, bots, 1799)
	assert_eq(m.state_hash(), STAGGER_ON_HASH, "stagger on: deterministic, its own hash")


func test_think_stagger_off_is_the_old_behaviour() -> void:
	var r := _bots_match(5, 1, _stagger_db(false))
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	_tick(m, bots)
	for b in bots:
		assert_false((b.duel.profile as BotProfile).think_stagger)
		assert_eq(b.duel._next_think, m.state.tick - 1 + (b.duel.profile as BotProfile).think_interval_ticks, "seat %d thinks on the first tick" % b.seat_id)
	_run_ticks(m, bots, 1799)
	var shipped := JSON.parse_string(FileAccess.get_file_as_string(EconomyTestUtil.SNAPSHOT + "/ai/difficulty.json")) as Dictionary
	assert_false(bool(shipped["brain"]["think_stagger"]), "the data ships with the stagger off, so this is the default match")
	assert_eq(m.state_hash(), STAGGER_OFF_HASH, "stagger off = the match as before the stagger (on the snapshot)")
	assert_ne(m.state_hash(), STAGGER_ON_HASH, "and the stagger changes the match")


func test_bots_leave_the_hq_and_reach_their_lanes() -> void:
	var run := _shared_run()
	var m: Match = run["m"]
	var bots: Array[MatchBot] = []
	bots.assign(run["bots"])
	for b in bots:
		var t := m.state.tanks[b.seat_id]
		var at20: Vector2 = (run["at20"] as Array)[b.seat_id]
		var moved := at20.distance_to((run["starts"] as Array)[b.seat_id])
		assert_gt(moved, 15.0, "seat %d left its HQ spot within 20 s (moved %.0f m)" % [b.seat_id, moved])
		assert_true(t.econ.gold >= 0, "gold sane")
		assert_gt(int(b.mode_ticks[MatchBot.ADVANCE]) + int(b.mode_ticks[MatchBot.FIGHT]), 600, "seat %d advanced or fought" % b.seat_id)
	# the lane goal of a team 0 bot lies on its lane path (z ~ 0 on the road)
	var road: MatchBot = bots[0]
	assert_eq(road.lane, 0)
	assert_lt(absf(road.goal.y), 40.0, "the road bot's goal is near the road")


## B275 (lanes03): a team of three splits two on one lane and one on the other, a team of five three and two (the human is seat 0 = slot 0,
## counted in). Every shipped lanes map has two lanes.
func test_lane_split_is_two_one_in_3v3_and_three_two_in_5v5() -> void:
	for map_id in ["lanes_01", "lanes_02", "lanes_03"]:
		for per_team in [3, 5]:
			var r := _bots_match(per_team, 1, null, "normal", false, map_id)
			var bots: Array[MatchBot] = []
			bots.assign(r["bots"])
			for team in 2:
				var counts: Array[int] = [0, 0]
				for b in bots:
					if (r["m"] as Match).state.tanks[b.seat_id].team == team:
						counts[b.lane] += 1
				var big := maxi(counts[0], counts[1])
				var small := mini(counts[0], counts[1])
				assert_eq([big, small], [(per_team + 1) / 2, per_team / 2], "%s %dv%d team %d lane counts %s" % [map_id, per_team, per_team, team, str(counts)])
			SimTestUtil.cleanup()


## lanes_03: the two lanes leave each HQ as one stem, so the start place of a bot lies on the side of its lane (lane 0 = north = z <= 0,
## lane 1 = south = z >= 0) for both teams: no bot crosses its neighbours in the stem (the stuck cluster of the first batch, B277).
func test_lanes_03_start_places_lie_on_the_side_of_the_bots_lane() -> void:
	for per_team in [3, 5]:
		var r := _bots_match(per_team, 1, null, "normal", false, "lanes_03")
		var m: Match = r["m"]
		for b: MatchBot in r["bots"]:
			var z := m.state.tanks[b.seat_id].pos.y
			if b.lane == 0:
				assert_true(z <= 0.0, "%dv%d seat %d (lane 0) starts at z %.0f: north side" % [per_team, per_team, b.seat_id, z])
			else:
				assert_true(z >= 0.0, "%dv%d seat %d (lane 1) starts at z %.0f: south side" % [per_team, per_team, b.seat_id, z])
		SimTestUtil.cleanup()


## The first batch on lanes_03 had 5 stuck events in a 3v3, all in the HQ stem (|x| > 236, two bots of team 1 crossing each other); with the start
## places ordered by lane side the first 30 s of the same match have none there (seed 1 had them at 5 to 20 s).
func test_lanes_03_the_bots_leave_the_hq_stem_without_getting_stuck() -> void:
	var r := _bots_match(3, 1, null, "normal", false, "lanes_03")
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	_run_ticks(m, bots, 900)
	var in_stem := 0
	for b in bots:
		for p in b.duel.stuck_positions():
			if absf(p.x) > 236.0:
				in_stem += 1
	assert_eq(in_stem, 0, "no stuck event in the HQ stem")


## A hurt bot on the east north lane, east of the centre, goes home to the heal point (350, 27) along the lane path and the stem, not in a straight
## line through the island chain (the first lanes_03 batch had its stuck cluster at the x +-70 openings: 12 + 11 events in 12 matches).
func test_lanes_03_a_recall_follows_the_lane_home_and_arrives() -> void:
	var r := _bots_match(3, 1, null, "normal", false, "lanes_03")
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	var b := bots[1]   # team 1, slot 0
	assert_eq(m.state.tanks[1].team, 1)
	SimTestUtil.place(m, 1, Vector2(74, -96), 180.0)
	var t := m.state.tanks[1]
	t.hp = int(0.25 * t.max_hp)
	var healed_at := -1
	for i in 1800:
		_tick(m, bots, [1])
		if b.mode == MatchBot.HEAL:
			healed_at = i
			break
	assert_gt(healed_at, 0, "reached the heal ring (ended at %s, mode %s)" % [str(t.pos), b.mode])
	assert_eq(b.stuck_events(), 0, "never stuck on the way home (at %s)" % str(b.duel.stuck_positions()))


## A bot far forward of its rally spot with no wave in front (the lane goal is its rally spot at the HQ stem) drives back along the lane, not in a
## straight line over the islands: from (60, -78), east of the centre, it gets home without a stuck event.
func test_lanes_03_a_lane_goal_far_behind_is_reached_along_the_lane() -> void:
	var r := _bots_match(3, 1, null, "normal", false, "lanes_03")
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	var b := bots[1]   # team 1, slot 0, lane 0
	SimTestUtil.place(m, 1, Vector2(60, -78), 0.0)
	var arrived := -1
	for i in 1800:
		_tick(m, bots, [1])
		if i > 60 and m.state.tanks[1].pos.x > 205.0:
			arrived = i
			break
	assert_gt(arrived, 0, "back at its rally spot (ended at %s, mode %s)" % [str(m.state.tanks[1].pos), b.mode])
	assert_eq(b.stuck_events(), 0, "never stuck on the way (at %s)" % str(b.duel.stuck_positions()))


func test_lane_split_by_role() -> void:
	var r := _bots_match(5, 1)
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	# seats interleave: team 0 = 0, 2, 4, 6, 8; slot order medium, heavy, td, medium, light; two mediums spread over both lanes
	var roles: Array[String] = ["medium", "heavy", "td", "medium", "light"]
	var lanes: Array[int] = [0, 0, 1, 1, 1]
	for team in 2:
		for slot in 5:
			var b := bots[slot * 2 + team]
			assert_eq(b.target_role, roles[slot], "team %d slot %d role" % [team, slot])
			assert_eq(b.lane, lanes[slot], "team %d slot %d lane" % [team, slot])
	assert_ne(bots[0].goal, Vector2.ZERO)
	# the bots of one lane do not share one spot: lateral offsets differ (seats 0, 2 on lane 0; 4, 6, 8 on lane 1)
	assert_ne(bots[0]._lateral, bots[2]._lateral)
	assert_ne(bots[4]._lateral, bots[6]._lateral)
	assert_ne(bots[6]._lateral, bots[8]._lateral)
	assert_ne(bots[4]._lateral, bots[8]._lateral)


func test_view_cache_matches_vision() -> void:
	var run := _shared_run()
	var m: Match = run["m"]
	var cache := BotViewCache.of(m.state)
	cache.sync(m.state)
	for seat in m.state.tanks.size():
		assert_eq(cache.enemies_for(m.state, seat), Vision.visible_enemies_for(m.state, seat), "seat %d" % seat)
	for team in 2:
		assert_eq(cache.units(m.state, team), Vision.team_visible_units(m.state, team), "units of team %d" % team)


# --- recall and heal ----------------------------------------------------------------------------------------------

func _solo(seed: int = 1, per_team: int = 2, db: DataDB = null) -> Dictionary:
	var r := _bots_match(per_team, seed, db)
	_quiet(r["m"])
	for b: MatchBot in r["bots"]:   # a spawn is a shop visit: these tests place the tanks by hand and are not about it
		b._was_dead = false
		b._visit_on = false
	return r


func test_recall_below_the_fraction_goes_to_the_own_depot_then_heals() -> void:
	var r := _solo()
	var m: Match = r["m"]
	m.state.match_rules.depot_heal_per_s = 0.03   # live data has depots off (ADR 0052): this is the path for when they heal
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	var b := bots[0]
	var t := m.state.tanks[0]
	SimTestUtil.place(m, 0, Vector2(-60, 12), 90.0)
	t.hp = int(0.3 * t.max_hp)
	_run_ticks(m, bots, 20, [0])
	assert_eq(b.mode, MatchBot.RECALL, "hurt below the recall fraction: recall")
	assert_lt(b.goal.distance_to(Vector2(-130, 0)), 25.0, "the goal is the own depot (it holds depot_w)")
	assert_true(b.recalling())
	# inside the ring: it holds and heals until the heal fraction
	SimTestUtil.place(m, 0, Vector2(-128, 4), 270.0)
	_run_ticks(m, bots, 20, [0])
	assert_eq(b.mode, MatchBot.HEAL, "in the ring: heal")
	t.hp = int(0.95 * t.max_hp)
	_run_ticks(m, bots, 20, [0])
	assert_ne(b.mode, MatchBot.HEAL, "healed: goes out again")
	assert_false(b.recalling())


func test_recall_goes_to_the_hq_not_the_depot_while_depots_do_not_heal() -> void:
	var r := _solo()
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	var b := bots[0]
	assert_eq(m.state.match_rules.depot_heal_per_s, 0.0, "shipped data: depots do not heal (ADR 0052)")
	assert_eq(m.state.depots[0].owner, 0, "depot_w is ours")
	SimTestUtil.place(m, 0, Vector2(-60, 12), 90.0)   # the own depot (-130, 0) is the nearest heal spot of the old rule
	var t := m.state.tanks[0]
	t.hp = int(0.3 * t.max_hp)
	_run_ticks(m, bots, 20, [0])
	assert_ne(b._heal_spot(m.state, t)["kind"], "depot", "the heal spot is not a depot")
	assert_eq(b.mode, MatchBot.RECALL, "hurt below the recall fraction: recall")
	assert_lt(b.goal.distance_to(Vector2(-245, 0)), 40.0, "to the HQ (spawn spot), not the depot")
	assert_gt(b.goal.distance_to(Vector2(-130, 0)), 60.0)
	# with depot heal switched on the depot is the heal spot again
	m.state.match_rules.depot_heal_per_s = 0.03
	assert_eq(b._heal_spot(m.state, t)["kind"], "depot")


func test_recall_goes_to_the_hq_when_the_depot_is_lost() -> void:
	var r := _solo()
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	m.state.depots[0].owner = 1   # depot_w is the enemy's now
	var t := m.state.tanks[0]
	SimTestUtil.place(m, 0, Vector2(-60, 12), 90.0)
	t.hp = int(0.3 * t.max_hp)
	_run_ticks(m, bots, 20, [0])
	assert_eq(bots[0].mode, MatchBot.RECALL)
	assert_lt(bots[0].goal.distance_to(Vector2(-245, 0)), 40.0, "no depot to heal at: back to the HQ (spawn spot)")


func test_hq_recall_does_not_repeat_at_once() -> void:
	var r := _solo()
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	m.state.depots[0].owner = 1
	m.state.match_rules.fountain_radius_m = 0.0   # the old HQ without a heal rule (ADR 0042: with the fountain on, test_match_pacing covers it)
	var t := m.state.tanks[0]
	t.hp = int(0.3 * t.max_hp)
	SimTestUtil.place(m, 0, Vector2(-240, 4), 90.0)
	bots[0]._on_spawn(m.state, t)
	bots[0]._recall_on = true
	_run_ticks(m, bots, 600, [0])   # the HQ has no heal rule: it shops, waits `hq_wait_s`, goes out, and does not come back for the cooldown
	assert_false(bots[0].recalling(), "the HQ recall ended (no heal rule there)")
	assert_ne(bots[0].mode, MatchBot.HEAL)
	assert_eq(bots[0].recalls, 0 + (1 if bots[0].recalls > 0 else 0), "no second recall started")


# --- shopping ----------------------------------------------------------------------------------------------------

func test_shop_buys_the_planned_tank_with_gold_and_tier() -> void:
	var r := _solo(1, 2, EconomyTestUtil.snapshot_db())
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	EconomyTestUtil.unlock_all(m)
	m.state.tanks[0].econ.gold = 1000
	bots[0]._visit_on = true   # the spawn visit
	var events := _run_ticks(m, bots, 60, [0])
	var bought := _of(events, &"bought")
	assert_false(bought.is_empty(), "it bought something")
	assert_eq(str(bought[0].data["action"]), "buy_tank")
	assert_eq(str(bought[0].data["id"]), "pz3", "the first medium step of the German plan")
	assert_eq(m.state.tanks[0].tank_id, "pz3")
	assert_true(_of(events, &"shop_refused").is_empty(), "no refused request")
	assert_gt(bots[0].shop_sent, 0)


func test_the_plans_reach_a_conversion_by_buying_the_tank() -> void:
	# ADR 0026 amendment 2026-12-01: the plan steps `{brummbaer}`, `{jagdpanzer_iv}`, `{m10}` are families of their own: the bot reaches them with
	# `buy_tank` (no parent family bought on the way, no `buy_upgrade configuration`)
	var snap := EconomyTestUtil.snapshot_db()
	var plans: Dictionary = snap.ai("builds")["shop"]["plans"]
	assert_eq(plans["germany"]["heavy"], [{"family": "pz3"}, {"family": "brummbaer"}, {"family": "tiger1"}])
	assert_eq((plans["germany"]["td"] as Array)[-2], {"family": "jagdpanzer_iv"})
	assert_eq(plans["allies"]["td"], [{"family": "crusader"}, {"family": "m10"}, {"family": "m36"}])
	# tier 3 (2026-12-02): every role but light ends with its tier 3 tank
	for pair: Array in [["germany", "medium", "panther"], ["germany", "heavy", "tiger1"], ["germany", "td", "jagdpanther"],
			["allies", "medium", "comet"], ["allies", "heavy", "pershing"], ["allies", "td", "m36"]]:
		assert_eq((plans[pair[0]][pair[1]] as Array).back(), {"family": pair[2]}, "%s %s ends with the tier 3 tank" % [pair[0], pair[1]])
	var db := EconomyTestUtil.snapshot_edited_db(func(files: Dictionary) -> void:
		files["ai/match.json"]["roles_by_slot"] = ["heavy", "heavy"])
	var r := _bots_match(2, 1, db, "normal", false)
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	_quiet(m)
	EconomyTestUtil.unlock_all(m)
	m.state.tanks[0].econ.gold = 3000   # germany, slot 0: heavy: the Brummbär (2300) is the furthest step it can afford, not the Tiger I (3200)
	var bought: Array[String] = []
	var refused := 0
	for i in 600:
		var ev := _tick(m, bots, [0])
		refused += _of(ev, &"shop_refused").size()
		for e in _of(ev, &"bought"):
			bought.append("%s:%s" % [str(e.data["action"]), str(e.data["id"])])
	assert_eq(refused, 0)
	assert_eq(m.state.tanks[0].tank_id, "brummbaer", "the heavy plan stops at the Brummbär tank with this gold")
	assert_true(bought.has("buy_tank:brummbaer"), str(bought))
	assert_false(bought.has("buy_tank:pz4g"), "no Pz IV bought on the way: the conversion is not inside it")
	assert_eq(m.state.tanks[0].def.role, "heavy")
	assert_false(m.state.tanks[0].econ.owns_family("pz4g"))


func test_no_gold_buys_nothing_and_raises_no_error() -> void:
	var r := _solo(1, 2, EconomyTestUtil.snapshot_db())
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	EconomyTestUtil.unlock_all(m)
	for t in m.state.tanks:
		t.econ.gold = 0
	var events := _run_ticks(m, bots, 90, [0, 2])
	assert_true(_of(events, &"bought").is_empty(), "nothing bought with 0 gold")
	assert_true(_of(events, &"shop_refused").is_empty(), "and nothing refused")
	assert_eq(bots[0].shop_sent, 0)


func test_a_whole_rich_match_start_has_no_refused_shop_requests_and_keeps_the_caps() -> void:
	var r := _bots_match(5, 3, EconomyTestUtil.snapshot_db(), "normal", false)
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	_quiet(m)
	EconomyTestUtil.unlock_all(m)
	for t in m.state.tanks:
		t.econ.gold = 6000
	var refused := 0
	var bought := 0
	for i in 900:
		var ev := _tick(m, bots)
		refused += _of(ev, &"shop_refused").size()
		bought += _of(ev, &"bought").size()
	assert_eq(refused, 0, "the bots send only what Shop.check accepts")
	assert_gt(bought, 10, "they bought several things")
	for team in 2:
		var heavy := 0
		var td := 0
		for t in m.state.tanks:
			if t.team != team:
				continue
			var role := EconomyRules.norm_role(t.def.role)
			heavy += 1 if role == "heavy" else 0
			td += 1 if role == "td" else 0
		assert_lte(heavy, 1, "team %d: at most one heavy" % team)
		assert_lte(td, 1, "team %d: at most one TD" % team)


func test_two_bots_wanting_the_one_heavy_slot_one_falls_back() -> void:
	var db := EconomyTestUtil.snapshot_edited_db(func(files: Dictionary) -> void:
		files["ai/match.json"]["roles_by_slot"] = ["heavy", "heavy"])
	var r := _bots_match(2, 1, db, "normal", false)
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	_quiet(m)
	EconomyTestUtil.unlock_all(m)
	m.state.tanks[0].econ.gold = 9000
	m.state.tanks[2].econ.gold = 9000
	var refused := 0
	for i in 900:
		refused += _of(_tick(m, bots, [0, 2]), &"shop_refused").size()
	assert_eq(refused, 0, "no refused request even in the race")
	var heavy := 0
	for id in [0, 2]:
		heavy += 1 if EconomyRules.norm_role(m.state.tanks[id].def.role) == "heavy" else 0
	assert_eq(heavy, 1, "exactly one of them got the heavy slot")
	var fell_back := 0
	for id in [0, 2]:
		fell_back += 1 if bots[id].shopper.role != "heavy" else 0
	assert_eq(fell_back, 1, "the other remembers a fallback role")


func test_shop_trip_when_gold_reaches_the_next_tank() -> void:
	var r := _solo(1, 2, EconomyTestUtil.snapshot_db())
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	_run_ticks(m, bots, 5, [0])
	var t := m.state.tanks[0]
	SimTestUtil.place(m, 0, Vector2(-100, 0), 90.0)
	EconomyTestUtil.unlock_all(m)
	t.econ.gold = 1200
	bots[0]._visit_on = false
	_run_ticks(m, bots, 30, [0])
	assert_eq(bots[0].mode, MatchBot.TRIP, "gold, tier open, no enemy in sight: heads for the HQ")
	assert_eq(bots[0].trips, 1)
	assert_true(bots[0].visiting())


func test_an_hq_dying_while_a_bot_shops_freezes_the_match_without_a_crash() -> void:
	var r := _solo()
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	_run_ticks(m, bots, 10, [0, 1])
	bots[0]._visit_on = true
	var hq := m.state.hq_of(1)
	hq.hp = 0
	hq.alive = false
	var events: Array[SimEvent] = []
	Units.decide_winner(m.state, events)
	assert_eq(m.state.winner, 0, "team 0 won")
	var tick := m.state.tick
	for i in 30:
		var ev := _tick(m, bots, [0, 1])
		assert_true(ev.is_empty(), "a finished match returns no events")
	assert_eq(m.state.tick, tick, "frozen")


# --- targets and the line of fire --------------------------------------------------------------------------------

func _open_duel(m: Match, from: Vector2, to: Vector2) -> bool:
	return Vision.segment_blocked(from, to, Vision.high_polys(m.state), [] as Array[WreckState]) == false   # wrecks block no shot (ADR 0043)


func test_focus_the_lowest_hp_enemy_tank_in_range() -> void:
	var r := _solo()
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	SimTestUtil.place(m, 0, Vector2(-60, 0), 90.0)
	SimTestUtil.place(m, 1, Vector2(-40, -8), 270.0)   # nearer, healthy
	SimTestUtil.place(m, 3, Vector2(-32, 8), 270.0)    # farther, hurt (29 m: inside the sight and the 35 m of the Pz II's 20 mm, with room for the bot's own movement)
	SimTestUtil.place(m, 2, Vector2(-100, 140), 90.0)
	m.state.tanks[3].hp = int(0.25 * m.state.tanks[3].max_hp)
	# freeze the enemies (no commands) and let the bot look for 60 ticks
	_run_ticks(m, bots, 60, [0])
	assert_true(bots[0].duel.visible_enemies().has(3) and bots[0].duel.visible_enemies().has(1), "it sees both")
	assert_eq(bots[0].duel.target_id, 3, "the weakest in range, not the nearest")
	# with focus off (the duel's rule) the nearest is the target
	bots[0].duel.focus_lowest_hp = false
	_run_ticks(m, bots, 30, [0])
	assert_eq(bots[0].duel.target_id, 1, "nearest first when focus is off")


func test_an_ally_in_the_line_no_longer_holds_the_fire_at_a_tank_or_a_unit() -> void:
	# no friendly fire (ADR 0034 amendment): the shells pass through the ally, so the bots fire through it
	var r := _solo()
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	# (the bot stands on its lane's rally spot, so it holds there) an ally (tank 2, team 0) stands right in front of the muzzle on the line to the enemy tank 1
	SimTestUtil.place(m, 0, Vector2(-185, 0), 90.0)
	SimTestUtil.place(m, 2, Vector2(-170, 0), 90.0)
	SimTestUtil.place(m, 1, Vector2(-152, 0), 270.0)   # 33 m from the bot (the guns reach 35-50 m, ADR 0045)
	SimTestUtil.place(m, 3, Vector2(0, 140), 270.0)
	var shots := 0
	var ally_hits := 0
	var enemy_hits := 0
	for i in 150:
		var ev := _tick(m, bots, [0])
		shots += _of(ev, &"shot_fired").size()
		for e in _of(ev, &"shell_hit"):
			ally_hits += 1 if int(e.data.get("target", -1)) == 2 else 0
			enemy_hits += 1 if int(e.data.get("target", -1)) == 1 else 0
	assert_gt(shots, 0, "it fires through the ally")
	assert_eq(ally_hits, 0, "the ally is never hit")
	assert_gt(enemy_hits, 0, "the enemy tank behind it is")
	assert_ne(bots[0].duel.fire_block, &"line", "the ally is no blocker")
	# the same for a wave vehicle behind the ally (a loaded gun again: how long the first part took to empty the clip depends on the reload number)
	m.state.tanks[0].reload_left_s = 0.0
	m.state.tanks[0].mag_left = m.state.tanks[0].def.gun.mag_rounds
	SimTestUtil.place(m, 0, Vector2(-185, 0), 90.0)
	SimTestUtil.place(m, 2, Vector2(-170, 0), 90.0)
	SimTestUtil.place(m, 1, Vector2(0, 140), 270.0)
	var u := _unit(m, "m8_greyhound", 1, Vector2(-152, 0))
	var hp0 := u.hp
	m.state.tanks[0].econ.gold = 0   # the XP of the first part could pay a hull step and send the bot to the shop (an upgrade trip): this part is about gunnery
	_run_ticks(m, bots, 5, [0])
	var unit_shots := _of(_run_ticks(m, bots, 200, [0]), &"shot_fired").size()
	assert_gt(unit_shots, 0, "it fires at the unit through the ally")
	assert_lt(u.hp, hp0, "and hits it")
	assert_eq(m.state.tanks[2].hp, m.state.tanks[2].max_hp, "the ally took nothing")


func test_unit_gunnery_fires_at_a_wave_vehicle_in_sight_and_range() -> void:
	var r := _solo()
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	SimTestUtil.place(m, 0, Vector2(-80, 0), 90.0)
	for id in [1, 2, 3]:
		SimTestUtil.place(m, id, Vector2(0, 140), 270.0)
	var u := _unit(m, "sdkfz251_1", 1, Vector2(-55, 0))
	u.max_hp = 1000000   # (25 m: the bot would kill it within the run)
	u.hp = u.max_hp
	var hp0 := u.hp
	var events := _run_ticks(m, bots, 90, [0])
	assert_gt(_of(events, &"shot_fired").size(), 0, "fired at the half-track")
	assert_lt(u.hp, hp0, "and hit it")
	assert_eq(bots[0].unit_gun.target_id, u.id)
	assert_true(bots[0].mode == MatchBot.UNITS or bots[0].mode == MatchBot.ADVANCE)


func test_unit_gunnery_never_fires_at_a_unit_out_of_range() -> void:
	var r := _solo()
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	SimTestUtil.place(m, 0, Vector2(-140, 0), 90.0)
	for id in [1, 2, 3]:
		SimTestUtil.place(m, id, Vector2(0, 140), 270.0)
	var u := _unit(m, "sdkfz251_1", 1, Vector2(40, 0))
	u.speed = 0.0
	var shots := _of(_run_ticks(m, bots, 90, [0]), &"shot_fired").size()
	assert_eq(shots, 0, "180 m away: nothing to shoot")
	assert_eq(bots[0].unit_gun.target_id, -1)


# --- objectives --------------------------------------------------------------------------------------------------

func test_a_team_that_holds_the_enemy_depot_with_the_enemy_gone_destroys_the_hq() -> void:
	var r := _bots_match(3, 1, null, "normal", false)
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	var team1: Array[int] = []
	for t in m.state.tanks:
		if t.team == 0:   # the Germans are gone for good (no respawn)
			t.alive = false
			t.hp = 0
			t.respawn_tick = 1000000000
		else:
			team1.append(t.id)
	m.state.depots[0].owner = 1   # depot_w is the Allies'
	for u in m.state.units:
		if u.team == 0 and u.def.kind == UnitDef.KIND_BUNKER:
			u.alive = false
			u.hp = 0
		elif u.team == 0 and u.def.kind == UnitDef.KIND_HQ:
			u.hp = 400
	for id in team1:
		SimTestUtil.place(m, id, Vector2(-120, -8.0 + 8.0 * float(id % 3)), 270.0)
	var ended := false
	for i in 7200:
		var cmds: Dictionary = {}
		for b in bots:
			if team1.has(b.seat_id):
				cmds[b.seat_id] = b.command_for_tick(m)
		for e in m.step(cmds):
			ended = ended or e.type == &"match_ended"
		if m.state.winner >= 0:
			break
	assert_true(ended, "the HQ fell within 4 minutes")
	assert_eq(m.state.winner, 1, "the Allies won")


# retires with tier timers (progression overhaul 1): the idle-human shop trip is gated by the tier 1 unlock timer here; the rule to re-home is "a bot beside an idle human still goes shopping"
func test_bots_beside_an_idle_human_seat_still_go_shopping_when_their_team_pushes_and_holds_a_depot() -> void:
	# playtest: the player stood idle at the HQ, his team counted him alive, kept "pushing" and holding the enemy depot, and the bots of that team
	# (no shop trips then) sat on 2000+ gold at tier 0; now a trip only needs its own window and no enemy close
	var snap := EconomyTestUtil.snapshot_db()
	var setup := MatchSeats.make_setup(snap, "lanes_01", 3, ["allies", "germany"])
	var m := Match.new(snap, setup, 1, false)
	_quiet(m)
	var bots: Array[MatchBot] = []
	for seat in range(1, m.state.tanks.size()):   # seat 0 = the human: no bot, an idle tank
		bots.append(MatchBot.new(snap, m, seat, "normal"))
	var unlock := 60 * m.rules.tick_hz
	m.state.economy.tier_unlock_ticks[1] = unlock
	for t in m.state.tanks:
		t.econ.gold = 1500
	m.state.depots[1].owner = 0   # depot_e is held by the human's team
	for id in [1, 3, 5]:   # team 1's tanks gone for good: the human's team is far ahead, its push is open and nobody respawns the bots
		m.state.tanks[id].alive = false
		m.state.tanks[id].hp = 0
		m.state.tanks[id].respawn_tick = 1000000000
	var bought_at: Dictionary = {}
	for i in unlock + 230 * m.rules.tick_hz:
		if i % 600 == 0:
			print("DBG ", i / 30, " ", bots.map(func(b: MatchBot) -> String: return "%d:%s%s %s hp%d g%d" % [b.seat_id, str(b.mode), "" if m.state.tanks[b.seat_id].alive else "x", m.state.tanks[b.seat_id].pos.snapped(Vector2(1,1)), m.state.tanks[b.seat_id].hp, m.state.tanks[b.seat_id].econ.gold]))
		for e in _tick(m, bots):
			if e.type == &"bought" and e.data["action"] == "buy_tank" and not bought_at.has(int(e.data["tank"])):
				bought_at[int(e.data["tank"])] = m.state.tick
	for seat in [2, 4]:   # the human's team: heavy (matilda2) and TD (crusader)
		assert_true(bought_at.has(seat), "seat %d (beside the idle human) bought its tier 1 tank" % seat)
		assert_lt(int(bought_at.get(seat, 1 << 30)), unlock + 230 * m.rules.tick_hz)
	assert_false(bought_at.has(0), "the human's tank bought nothing")


func test_the_siege_goes_past_the_front_when_the_lane_is_clear_and_an_ally_is_near() -> void:
	var r := _bots_match(3, 1, null, "normal", false)
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	_quiet(m)
	for b in bots:
		b._was_dead = false
		b._visit_on = false
		b._p.siege_after_ticks = 0   # (the opening is no rush in the data: siege_after_s)
	for id in [1, 3, 5]:   # the enemy is far away (the corner of the map), nothing seen
		SimTestUtil.place(m, id, Vector2(250.0 + 5.0 * id, 140), 270.0)
	SimTestUtil.place(m, 0, Vector2(-100, -10), 90.0)
	SimTestUtil.place(m, 2, Vector2(-90, 10), 90.0)
	SimTestUtil.place(m, 4, Vector2(-250, 100), 90.0)   # the third German is far from the first two
	var team: Array[int] = [0, 2, 4]
	var start := m.state.tick
	# before the clear time has run out nothing happens; the wave front is not near the enemy depot, so the bot would only advance
	_run_ticks(m, bots, 60, team)
	assert_false(bots[0]._siege_on, "not yet: the lane has been clear for 2 s only")
	assert_eq(bots[0].mode, MatchBot.ADVANCE)
	_run_ticks(m, bots, 150, team)
	assert_true(bots[0]._siege_on, "clear for the siege time with an ally near: the siege is on")
	assert_eq(bots[0].mode, MatchBot.CAPTURE, "it goes for the enemy depot past the wave front")
	assert_lt(bots[0].goal.distance_to(Vector2(130, 0)), 30.0)
	# the third, with no ally within the group distance, stays with its lane
	assert_true(bots[2]._siege_on, "its ally goes with it")
	assert_false(bots[4]._siege_on, "a bot alone (no ally within the group distance) does not go in")
	# an enemy tank within the fight radius ends it (the duel takes over)
	SimTestUtil.place(m, 1, m.state.tanks[0].pos + Vector2(25, 0), 270.0)   # 25 m ahead of it: inside the fight radius
	_run_ticks(m, bots, 20, team)
	assert_false(bots[0]._siege_on)
	assert_eq(bots[0].mode, MatchBot.FIGHT)
	assert_gt(m.state.tick, start)


func test_the_assault_goes_for_the_nearest_hq_bunker_then_the_hq_and_leaves_a_bunker_a_gun_only_chips() -> void:
	var setup := MatchSeats.make_setup(_db, "lanes_01", 3, ["germany", "allies"], {1: "m4_75"})   # seat 1: a 75 mm that hurts an 80 mm plate
	var m := Match.new(_db, setup, 1, false)
	_quiet(m)
	var bots: Array[MatchBot] = []
	for seat in m.state.tanks.size():
		bots.append(MatchBot.new(_db, m, seat, "normal"))
	var b: MatchBot = bots[1]   # team 1 (Allies): the enemy is team 0 with its HQ at (-266, 0)
	var me := m.state.tanks[1]
	SimTestUtil.place(m, 1, Vector2(-170, -30), 270.0)   # nearer the north bunker (-224, -22) than the south one (-232, 27)
	assert_true(b.unit_gun.hurts(me, m.state.structure_of_obstacle("bunker_hq_w_n"), 70.0, m.rules), "an M4 75 mm hurts an AT bunker")
	var first := b._assault_target(m.state, me)
	assert_eq(first.objective_id, "bunker_hq_w_n", "the nearest HQ bunker first (not the depot pillbox, which is no HQ guard)")
	m.state.structure_of_obstacle("bunker_hq_w_n").alive = false
	var second := b._assault_target(m.state, me)
	assert_eq(second.objective_id, "bunker_hq_w_s", "then the other one")
	m.state.structure_of_obstacle("bunker_hq_w_s").alive = false
	var third := b._assault_target(m.state, me)
	assert_eq(third.def.kind, UnitDef.KIND_HQ, "then the HQ")
	# with the enemy depot ours (the HQ can be damaged) and nothing in the way, the objective is an assault on it, standing off on the centre side
	m.state.depots[0].owner = 1
	for t in [0, 2, 4]:
		m.state.tanks[t].alive = false
	b._update_push(m.state, m.state.tick)
	var obj := b._objective_goal(m.state, me)
	assert_eq(obj["mode"], MatchBot.ASSAULT)
	var stand: Vector2 = obj["pos"]
	assert_almost_eq(stand.distance_to(third.pos), 32.0, 1.0, "struct_stand_m from the target")
	assert_gt(stand.x, third.pos.x, "on the centre side of the HQ")
	# a Pz II (20 mm) only chips an 80 mm plate: it leaves the living bunkers alone and shoots the HQ (team 0's enemy HQ is the east one)
	var small: MatchBot = bots[0]
	var pz2 := m.state.tanks[0]
	pz2.alive = true
	SimTestUtil.place(m, 0, Vector2(170, 25), 90.0)
	var east_bunker := m.state.structure_of_obstacle("bunker_hq_e_s")
	assert_false(small.unit_gun.hurts(pz2, east_bunker, 70.0, m.rules), "a 20 mm only chips it")
	assert_eq(small._assault_target(m.state, pz2).def.kind, UnitDef.KIND_HQ, "the HQ then")


func test_a_standing_bot_with_a_far_goal_goes_round_via_the_lane_and_is_kicked() -> void:
	var r := _solo()
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	var b: MatchBot = bots[0]
	var me := m.state.tanks[0]
	SimTestUtil.place(m, 0, Vector2(-60, 25), 90.0)   # off the road, far from the spawn spot
	b.goal = Vector2(100, 25)
	b.mode = MatchBot.ADVANCE
	var tick := m.state.tick
	b._check_stall(m.state, me, tick)   # the first look only remembers where it stands
	assert_eq(b.stalls, 0)
	b._check_stall(m.state, me, tick + b._p.stall_ticks + 1)
	assert_eq(b.stalls, 1, "not moved for stall_s with a far goal: the rule fires")
	assert_gt(b._via_until, tick + b._p.stall_ticks)
	var on_road := b.lane_path().pos_at(0.0)
	var best := INF
	var s := 0.0
	while s <= b.lane_path().length:
		best = minf(best, b.lane_path().pos_at(s).distance_to(b._via_goal))
		s += 5.0
	assert_lt(best, 1.0, "the via point lies on the lane path (%s)" % str(on_road))
	m.state.tick = tick + b._p.stall_ticks + 1
	var cmd := b.duel.command_for_tick(m)
	assert_eq(absf(cmd.throttle), 1.0, "the kick: the stuck detector's back-off manoeuvre")
	assert_eq(absf(cmd.steer), 1.0)
	# near the spawn spot, or at a goal it waits at on purpose, the rule stays quiet
	SimTestUtil.place(m, 0, Vector2(-240, 0), 90.0)
	b._via_until = -1
	b._stall_pos = me.pos
	b._stall_tick = 0
	b.goal = Vector2(100, 0)
	b._check_stall(m.state, me, 100000)
	assert_eq(b.stalls, 1, "no stall rule at the HQ exit")
	SimTestUtil.place(m, 0, Vector2(-60, 25), 90.0)
	b._stall_pos = me.pos
	b.goal = me.pos + Vector2(2, 0)
	b._check_stall(m.state, me, 100000)
	assert_eq(b.stalls, 1, "a goal it has reached is no stall")


# --- respawn -----------------------------------------------------------------------------------------------------

func test_all_bots_dead_at_once_respawn_and_go_out_again() -> void:
	var r := _bots_match(2, 1, null, "normal", false)
	var m: Match = r["m"]
	var bots: Array[MatchBot] = []
	bots.assign(r["bots"])
	_quiet(m)
	_run_ticks(m, bots, 120)
	for t in m.state.tanks:
		t.hp = 0
		t.alive = false
		t.respawn_tick = m.state.tick + 90
	_run_ticks(m, bots, 10)
	for b in bots:
		assert_eq(b.mode, MatchBot.DEAD)
	_run_ticks(m, bots, 90 + 400)
	for b in bots:
		var t := m.state.tanks[b.seat_id]
		assert_true(t.alive, "respawned")
		assert_ne(b.mode, MatchBot.DEAD)
		assert_gt(b.visits, 0, "looked at the shop first")
		var spawn := Respawn.spawn_point(m.state, t, m.state.match_rules.respawn_ring_m)
		assert_gt(t.pos.distance_to(spawn), 8.0, "seat %d went out again" % b.seat_id)


# --- the data and the validator ----------------------------------------------------------------------------------

func test_the_validator_rejects_bad_shop_plans_and_match_keys() -> void:
	var bad_family := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		files["ai/builds.json"]["shop"]["plans"]["germany"]["medium"] = [{"family": "no_such_tank"}])
	assert_true(_has(bad_family["errors"], "not in the germany roster"), str(bad_family["errors"]))
	var planned_family := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		files["ai/builds.json"]["shop"]["plans"]["germany"]["medium"] = [{"family": "bergepanther"}])
	assert_true(_has(planned_family["errors"], "planned"), str(planned_family["errors"]))
	var planned_config := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		files["ai/builds.json"]["shop"]["plans"]["germany"]["medium"] = [{"family": "pz4g", "config": "engineer"}])
	assert_true(_has(planned_config["errors"], "is planned"), str(planned_config["errors"]))
	var unknown_config := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		files["ai/builds.json"]["shop"]["plans"]["allies"]["medium"] = [{"family": "m4_75", "config": "nope"}])
	assert_true(_has(unknown_config["errors"], "no configuration"), str(unknown_config["errors"]))
	var bad_recall := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		files["ai/match.json"]["levels"]["normal"]["recall_hp_frac"] = 0.1)
	assert_true(_has(bad_recall["errors"], "retreat_hp_frac"), str(bad_recall["errors"]))
	var bad_role := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		files["ai/match.json"]["roles_by_slot"] = ["medium", "pilot"])
	assert_true(_has(bad_role["errors"], "unknown role"), str(bad_role["errors"]))
	var bad_kind := EconomyTestUtil.snapshot_edited_load(func(files: Dictionary) -> void:
		files["ai/match.json"]["unit_priority"] = ["truck", "tank"])
	assert_true(_has(bad_kind["errors"], "unknown unit kind"), str(bad_kind["errors"]))


# live data on purpose: the shipped data (bot plans, match keys, rosters) passes the validator
func test_the_live_data_validates_with_the_bot_plans() -> void:
	var live := EconomyTestUtil.edited_load(func(_files: Dictionary) -> void: pass)
	assert_eq(live["errors"], PackedStringArray(), "the live data validates")


func _has(errors: PackedStringArray, needle: String) -> bool:
	for e in errors:
		if e.contains(needle):
			return true
	return false


func test_bot_without_a_match_has_errors_not_crashes() -> void:
	var s := MatchSetup.new()
	s.map_id = "duel_arena"
	s.start = "headon"
	s.add_seat(0, "pz4h")
	s.add_seat(1, "m4_75")
	var m := Match.new(_db, s, 1)
	var b := MatchBot.new(_db, m, 0, "normal")
	assert_false(b.errors.is_empty(), "no match mode: errors")
	assert_not_null(b.command_for_tick(m), "neutral command")
	var bad := MatchBot.new(_db, _bots_match(1, 1)["m"], 0, "godlike")
	assert_false(bad.errors.is_empty(), "bad level")

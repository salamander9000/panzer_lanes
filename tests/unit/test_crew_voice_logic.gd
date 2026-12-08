extends GutTest
## CrewVoiceLogic: the mapping of sim events and own-tank state changes to callouts (own tank only), and the cooldown / chance / cap /
## priority / interrupt / dead-tank decisions. Pure: time and the RNG are passed in.

const OWN := 0
const ALLY := 1
const ENEMY := 2

var _cfg: Dictionary
var _logic: CrewVoiceLogic
var _rng := RandomNumberGenerator.new()


func before_each() -> void:
	var db := DataDB.new()
	assert_eq(db.load_dir("res://data"), PackedStringArray())
	_cfg = db.view("crew_voice").duplicate(true)
	_rng.seed = 5
	_logic = CrewVoiceLogic.new(_cfg)


## A config where every callout is certain (chance 1), so a decision test is about the cap and the cooldown, not the dice.
func _sure() -> CrewVoiceLogic:
	var c: Dictionary = _cfg.duplicate(true)
	for id: String in c["callouts"]:
		c["callouts"][id]["chance"] = 1.0
	return CrewVoiceLogic.new(c)


## Tanks 0 (own, team 0), 1 (ally, team 0), 2 (enemy, team 1); units 10 (enemy vehicle) and 11 (friendly), team of anything else -1.
func _team_of_tank(id: int) -> int:
	return {0: 0, 1: 0, 2: 1}.get(id, -1)


func _team_of_unit(id: int) -> int:
	return {10: 1, 11: 0}.get(id, -1)


func _callouts(events: Array[SimEvent]) -> Array[String]:
	return _logic.event_callouts(events, OWN, 0, _team_of_tank, _team_of_unit)


func _ev(type: StringName, data: Dictionary) -> SimEvent:
	return SimEvent.new(1, type, data)


func _hit(owner: int, target: int, result: String, extra: Dictionary = {}) -> SimEvent:
	var d := {"shell": 1, "owner": owner, "target": target, "result": result, "unit": -1}
	d.merge(extra, true)
	return _ev(&"shell_hit", d)


func _sample(over: Dictionary = {}) -> Dictionary:
	var s := {"alive": true, "clip_ready": true, "reload_left_s": 0.0, "hp": 100, "max_hp": 100, "throttle": 0.0, "speed": 0.0,
		"seen": [] as Array[int]}
	s.merge(over, true)
	return s


# --- events -> callouts --------------------------------------------------------------------------------------------------------------

func test_own_shot_is_fire_and_another_tanks_is_not() -> void:
	assert_eq(_callouts([_ev(&"shot_fired", {"tank": OWN})]), ["fire"] as Array[String])
	assert_eq(_callouts([_ev(&"shot_fired", {"tank": ENEMY})]), [] as Array[String])
	assert_eq(_callouts([_ev(&"shot_fired", {"tank": ALLY})]), [] as Array[String])


func test_own_shell_hits_on_the_other_team() -> void:
	assert_eq(_callouts([_hit(OWN, ENEMY, "pen")]), ["hit_dealt"] as Array[String])
	assert_eq(_callouts([_hit(OWN, ENEMY, "partial")]), ["hit_dealt"] as Array[String])
	assert_eq(_callouts([_hit(OWN, ENEMY, "ricochet")]), ["ricochet"] as Array[String])
	assert_eq(_callouts([_hit(OWN, ENEMY, "chip")]), ["ricochet"] as Array[String], "a chip is a bounce for the gunner")
	assert_eq(_callouts([_ev(&"splash_hit", {"owner": OWN, "target": ENEMY, "result": "partial", "unit": -1})]), ["hit_dealt"] as Array[String])
	assert_eq(_callouts([_hit(OWN, ALLY, "pen")]), [] as Array[String], "friendly fire is not a hit to cheer")
	assert_eq(_callouts([_hit(ALLY, ENEMY, "pen")]), [] as Array[String], "another tank's hit")
	assert_eq(_callouts([_hit(OWN, ENEMY, "weird")]), [] as Array[String], "an unmapped result is silent")


func test_own_shell_hits_on_wave_units() -> void:
	assert_eq(_callouts([_hit(OWN, -1, "pen", {"unit": 10})]), ["hit_dealt"] as Array[String], "an enemy unit")
	assert_eq(_callouts([_hit(OWN, -1, "pen", {"unit": 11})]), [] as Array[String], "an own-team unit")
	assert_eq(_callouts([_hit(OWN, -1, "pen", {"unit": 99})]), [] as Array[String], "an unknown unit is never an enemy")
	assert_eq(_callouts([_hit(-1, -1, "pen", {"unit": 10, "owner_unit": 3})]), [] as Array[String], "a unit's shell")


func test_a_hit_on_the_own_tank_is_hit_taken_only_when_it_hurt() -> void:
	assert_eq(_callouts([_hit(ENEMY, OWN, "pen")]), ["hit_taken"] as Array[String])
	assert_eq(_callouts([_hit(ENEMY, OWN, "partial")]), ["hit_taken"] as Array[String])
	assert_eq(_callouts([_hit(ENEMY, OWN, "ricochet")]), [] as Array[String], "the bounce ting of DuelAudio is enough")
	assert_eq(_callouts([_hit(ENEMY, OWN, "chip")]), [] as Array[String])
	assert_eq(_callouts([_hit(-1, OWN, "pen", {"owner_unit": 7})]), ["hit_taken"] as Array[String], "a wave unit's shell")
	assert_eq(_callouts([_ev(&"splash_hit", {"owner": ENEMY, "target": OWN, "result": "partial", "unit": -1})]), ["hit_taken"] as Array[String])
	assert_eq(_callouts([_hit(ENEMY, ALLY, "pen")]), [] as Array[String], "an ally is hit: not our crew's business")


func test_an_own_shell_that_ends_on_the_ground_is_a_miss() -> void:
	for reason in ["ground", "obstacle", "range"]:
		assert_eq(_callouts([_ev(&"shell_expired", {"owner": OWN, "reason": reason})]), ["miss"] as Array[String], reason)
	for reason in ["smoke", "protected", "bounds"]:
		assert_eq(_callouts([_ev(&"shell_expired", {"owner": OWN, "reason": reason})]), [] as Array[String], reason)
	assert_eq(_callouts([_ev(&"shell_expired", {"owner": ENEMY, "reason": "ground"})]), [] as Array[String])
	assert_eq(_callouts([_ev(&"shell_expired", {"owner": -1, "owner_unit": 4, "reason": "ground"})]), [] as Array[String])


func test_own_destruction_is_bailout_and_an_own_kill_is_kill() -> void:
	assert_eq(_callouts([_ev(&"tank_destroyed", {"tank": OWN, "by": ENEMY})]), ["bailout"] as Array[String])
	assert_eq(_callouts([_ev(&"tank_destroyed", {"tank": OWN, "by": OWN})]), ["bailout"] as Array[String], "never also a kill")
	assert_eq(_callouts([_ev(&"tank_destroyed", {"tank": ENEMY, "by": OWN})]), ["kill"] as Array[String])
	assert_eq(_callouts([_ev(&"tank_destroyed", {"tank": ALLY, "by": OWN})]), [] as Array[String], "a friendly kill is no cheer")
	assert_eq(_callouts([_ev(&"tank_destroyed", {"tank": ENEMY, "by": ALLY})]), [] as Array[String], "somebody else's kill")
	assert_eq(_callouts([_ev(&"tank_destroyed", {"tank": ENEMY, "by": OWN, "by_unit": 3})]), [] as Array[String])
	var unit := {"killer_tank": OWN, "structure": false, "team": 1}
	assert_eq(_callouts([_ev(&"unit_destroyed", unit)]), ["kill"] as Array[String], "a wave vehicle")
	assert_eq(_callouts([_ev(&"unit_destroyed", {"killer_tank": OWN, "structure": true, "team": 1})]), [] as Array[String], "a structure")
	assert_eq(_callouts([_ev(&"unit_destroyed", {"killer_tank": ENEMY, "structure": false, "team": 1})]), [] as Array[String])
	assert_eq(_callouts([_ev(&"unit_destroyed", {"killer_tank": OWN, "structure": false, "team": 0})]), [] as Array[String], "own team's unit")


func test_events_keep_their_order_and_unrelated_events_are_ignored() -> void:
	var out := _callouts([_ev(&"gold", {}), _ev(&"shot_fired", {"tank": OWN}), _hit(OWN, ENEMY, "pen"), _ev(&"collision", {})])
	assert_eq(out, ["fire", "hit_dealt"] as Array[String])


# --- state changes -> callouts -------------------------------------------------------------------------------------------------------

func test_the_first_sample_is_move_out_and_a_respawn_is_too() -> void:
	assert_eq(_logic.sample_callouts(_sample()), ["move_out"] as Array[String])
	assert_eq(_logic.sample_callouts(_sample()), [] as Array[String], "once")
	assert_eq(_logic.sample_callouts(_sample({"alive": false, "hp": 0})), [] as Array[String], "dead: silent")
	assert_eq(_logic.sample_callouts(_sample({"alive": false, "hp": 0})), [] as Array[String])
	assert_eq(_logic.sample_callouts(_sample()), ["move_out"] as Array[String], "alive again: respawn")
	var dead_start := CrewVoiceLogic.new(_cfg)
	assert_eq(dead_start.sample_callouts(_sample({"alive": false})), [] as Array[String], "a match that starts with the tank dead")


func test_reload_done_is_loaded_once_and_not_between_magazine_rounds() -> void:
	_logic.sample_callouts(_sample({"reload_left_s": 3.0}))
	assert_eq(_logic.sample_callouts(_sample({"reload_left_s": 1.0})), [] as Array[String], "still loading")
	assert_eq(_logic.sample_callouts(_sample({"reload_left_s": 0.0})), ["loaded"] as Array[String])
	assert_eq(_logic.sample_callouts(_sample({"reload_left_s": 0.0})), [] as Array[String], "only the tick it ends")
	_logic.sample_callouts(_sample({"reload_left_s": 0.5, "clip_ready": false}))
	assert_eq(_logic.sample_callouts(_sample({"reload_left_s": 0.0, "clip_ready": false})), [] as Array[String], "a burst round, the clip is not full")
	_logic.sample_callouts(_sample({"reload_left_s": 4.0, "clip_ready": false}))
	assert_eq(_logic.sample_callouts(_sample({"reload_left_s": 0.0, "clip_ready": true})), ["loaded"] as Array[String], "the clip is full")


func test_a_newly_seen_enemy_is_spotted_once() -> void:
	_logic.sample_callouts(_sample({"seen": [2] as Array[int]}))   # in sight at the start: not "new"
	assert_eq(_logic.sample_callouts(_sample({"seen": [2] as Array[int]})), [] as Array[String])
	assert_eq(_logic.sample_callouts(_sample({"seen": [2, 5] as Array[int]})), ["spotted"] as Array[String])
	assert_eq(_logic.sample_callouts(_sample({"seen": [2, 5] as Array[int]})), [] as Array[String], "still in sight")
	assert_eq(_logic.sample_callouts(_sample({"seen": [] as Array[int]})), [] as Array[String], "lost sight: nothing")
	assert_eq(_logic.sample_callouts(_sample({"seen": [2, 5, 6] as Array[int]})), ["spotted"] as Array[String], "two at once: still one callout")


func test_hp_falling_below_a_threshold_calls_engine_hit_then_on_fire() -> void:
	_logic.sample_callouts(_sample())
	assert_eq(_logic.sample_callouts(_sample({"hp": 60})), [] as Array[String])
	assert_eq(_logic.sample_callouts(_sample({"hp": 45})), ["engine_hit"] as Array[String], "below 50 %")
	assert_eq(_logic.sample_callouts(_sample({"hp": 40})), [] as Array[String], "once per crossing")
	assert_eq(_logic.sample_callouts(_sample({"hp": 15})), ["on_fire"] as Array[String], "below 20 %")
	assert_eq(_logic.sample_callouts(_sample({"hp": 10})), [] as Array[String])
	var heavy := CrewVoiceLogic.new(_cfg)
	heavy.sample_callouts(_sample())
	assert_eq(heavy.sample_callouts(_sample({"hp": 12})), ["on_fire"] as Array[String], "one hit through both: the most severe only")
	var edge := CrewVoiceLogic.new(_cfg)
	edge.sample_callouts(_sample())
	assert_eq(edge.sample_callouts(_sample({"hp": 50})), [] as Array[String], "exactly 50 % is not below it")
	assert_eq(edge.sample_callouts(_sample({"hp": 49})), ["engine_hit"] as Array[String])
	var dying := CrewVoiceLogic.new(_cfg)
	dying.sample_callouts(_sample())
	assert_eq(dying.sample_callouts(_sample({"hp": 0, "alive": false})), [] as Array[String], "the death is the bailout event")


func test_driving_orders_follow_the_throttle() -> void:
	_logic.sample_callouts(_sample())
	assert_eq(_logic.sample_callouts(_sample({"throttle": 1.0, "speed": 5.0})), [] as Array[String], "driving off is not an order")
	assert_eq(_logic.sample_callouts(_sample({"throttle": 0.0, "speed": 5.0})), ["halt"] as Array[String], "forward drive released at speed")
	assert_eq(_logic.sample_callouts(_sample({"throttle": 0.0, "speed": 4.0})), [] as Array[String])
	assert_eq(_logic.sample_callouts(_sample({"throttle": -1.0, "speed": 1.0})), ["reverse"] as Array[String])
	assert_eq(_logic.sample_callouts(_sample({"throttle": -1.0, "speed": -1.0})), [] as Array[String], "reversing already")
	assert_eq(_logic.sample_callouts(_sample({"throttle": 0.0, "speed": -2.0})), [] as Array[String], "release of a reverse is no halt")
	var slow := CrewVoiceLogic.new(_cfg)
	slow.sample_callouts(_sample({"throttle": 1.0}))
	assert_eq(slow.sample_callouts(_sample({"throttle": 0.0, "speed": 1.0})), [] as Array[String], "a tap on the key at a crawl")
	var edge := CrewVoiceLogic.new(_cfg)
	edge.sample_callouts(_sample({"throttle": 1.0}))
	assert_eq(edge.sample_callouts(_sample({"throttle": 0.0, "speed": float(_cfg["drive"]["halt_min_speed_mps"])})), ["halt"] as Array[String], "exactly the minimum speed")


func test_order_is_by_priority_without_duplicates() -> void:
	var out := _logic.order(["fire", "hit_dealt", "kill", "fire", "hit_taken"] as Array[String])
	assert_eq(out, ["kill", "hit_taken", "hit_dealt", "fire"] as Array[String])
	assert_eq(_logic.order(["loaded", "fire"] as Array[String]), ["loaded", "fire"] as Array[String], "same priority: arrival order")
	assert_eq(_logic.priority_of("nonsense"), -INF)


# --- decisions -----------------------------------------------------------------------------------------------------------------------

func test_a_callout_waits_for_its_cooldown() -> void:
	var l := _sure()
	assert_true(l.decide("kill", 0.0, _rng)["play"])
	l.commit("kill", 0.0, 0.5)
	var held := l.decide("kill", 3.0, _rng)
	assert_false(held["play"])
	assert_eq(held["reason"], "cooldown")
	assert_eq(l.decide("kill", 4.99, _rng)["reason"], "cooldown", "just before")
	assert_true(l.decide("kill", 5.0, _rng)["play"], "exactly at the cooldown")
	assert_eq(l.suppressed["cooldown"], 2)


func test_the_cap_holds_back_a_line_while_another_plays() -> void:
	var l := _sure()
	var id := l.commit("spotted", 0.0, 3.0)
	assert_eq(l.decide("kill", 0.1, _rng)["reason"], "busy", "70 is not 30 above 50")
	assert_eq(l.decide("fire", 0.1, _rng)["reason"], "busy")
	assert_eq(l.playing_callouts(), ["spotted"] as Array[String])
	l.finish(id)
	assert_eq(l.decide("loaded", 0.5, _rng)["reason"], "gap", "free, but the min gap since the last start has not passed")
	assert_true(l.decide("loaded", 1.5, _rng)["play"], "exactly min_gap_s later")


func test_a_clip_that_has_ended_frees_the_slot_by_its_length() -> void:
	var l := _sure()
	l.commit("spotted", 0.0, 1.0)
	assert_eq(l.decide("hit_dealt", 0.9, _rng)["reason"], "busy")
	assert_true(l.decide("hit_dealt", 1.6, _rng)["play"], "ended at 1.0, gap passed at 1.5")


func test_a_much_higher_priority_line_interrupts() -> void:
	var l := _sure()
	var id := l.commit("spotted", 0.0, 3.0)
	var d := l.decide("bailout", 0.2, _rng)
	assert_true(d["play"], "100 is 50 above 50")
	assert_eq(d["interrupt"], [id], "it cuts the playing line")
	var on_fire := l.decide("on_fire", 0.2, _rng)   # 90 - 50 = 40 >= 30
	assert_true(on_fire["play"])
	l.commit("bailout", 0.2, 2.0, d["interrupt"])
	assert_eq(l.playing_callouts(), ["bailout"] as Array[String], "the cut line is gone")
	assert_eq(l.decide("hit_taken", 0.3, _rng)["reason"], "busy", "nothing under the bailout gets through")


func test_the_interrupt_threshold_is_exact() -> void:
	var l := _sure()
	l.commit("hit_dealt", 0.0, 3.0)   # 40; hit_taken 60 is 20 above, engine_hit 80 is 40 above
	assert_eq(l.decide("hit_taken", 0.2, _rng)["reason"], "busy")
	assert_true(l.decide("engine_hit", 0.2, _rng)["play"])
	var c: Dictionary = _cfg.duplicate(true)
	for id: String in c["callouts"]:
		c["callouts"][id]["chance"] = 1.0
	c["cap"]["interrupt_min_priority_delta"] = 20
	var exact := CrewVoiceLogic.new(c)
	exact.commit("hit_dealt", 0.0, 3.0)
	assert_true(exact.decide("hit_taken", 0.2, _rng)["play"], "a difference equal to the delta interrupts")


func test_a_higher_priority_line_skips_the_min_gap() -> void:
	var l := _sure()
	l.commit("spotted", 0.0, 0.2)   # ends before the next decision
	assert_eq(l.decide("hit_taken", 0.5, _rng)["reason"], "gap", "60 is only 10 above the last start")
	assert_true(l.decide("on_fire", 0.5, _rng)["play"], "90 is 40 above")


func test_several_concurrent_lines_when_the_data_allows() -> void:
	var c: Dictionary = _cfg.duplicate(true)
	for id: String in c["callouts"]:
		c["callouts"][id]["chance"] = 1.0
	c["cap"]["max_concurrent"] = 2
	c["cap"]["min_gap_s"] = 0.0
	var l := CrewVoiceLogic.new(c)
	l.commit("spotted", 0.0, 3.0)
	assert_true(l.decide("kill", 0.1, _rng)["play"], "a second slot")
	l.commit("kill", 0.1, 3.0)
	assert_eq(l.decide("miss", 0.2, _rng)["reason"], "busy", "both slots taken")
	var d := l.decide("bailout", 0.2, _rng)
	assert_eq(d["interrupt"].size(), 1, "it cuts the lowest")
	assert_eq(l.playing_callouts().size(), 2)
	l.commit("bailout", 0.2, 3.0, d["interrupt"])
	assert_eq(l.playing_callouts(), ["kill", "bailout"] as Array[String], "the spotted line (50) was the lowest")


func test_a_dead_tank_only_says_its_bailout() -> void:
	var l := _sure()
	l.alive = false
	assert_eq(l.decide("hit_taken", 0.0, _rng)["reason"], "dead")
	assert_eq(l.decide("spotted", 0.0, _rng)["reason"], "dead")
	assert_true(l.decide("bailout", 0.0, _rng)["play"], "the line of the death itself")
	l.alive = true
	assert_true(l.decide("hit_taken", 0.0, _rng)["play"])


func test_nothing_plays_when_the_set_is_off_or_the_callout_unknown() -> void:
	var l := _sure()
	l.enabled = false
	assert_eq(l.decide("kill", 0.0, _rng)["reason"], "off")
	l.enabled = true
	assert_eq(l.decide("dance", 0.0, _rng)["reason"], "unknown")


func test_chance_is_rolled_last_with_the_given_rng() -> void:
	var c: Dictionary = _cfg.duplicate(true)
	for id: String in c["callouts"]:
		c["callouts"][id]["chance"] = 1.0
		c["callouts"][id]["cooldown_s"] = 0.0
	c["callouts"]["kill"]["chance"] = 0.5
	c["cap"]["min_gap_s"] = 0.0
	var plays: Array[int] = []
	for run in 2:
		var l := CrewVoiceLogic.new(c)
		var rng := RandomNumberGenerator.new()
		rng.seed = 1234
		var n := 0
		var seq := 0
		for i in 400:
			if l.decide("kill", float(i) * 10.0, rng)["play"]:
				n += 1
				seq = seq * 31 + i
		plays.append(n)
		plays.append(seq)
	assert_between(plays[0], 150, 250, "about half of 400")
	assert_eq(plays[0], plays[2], "same seed: same count")
	assert_eq(plays[1], plays[3], "and the same lines")
	var never: Dictionary = c.duplicate(true)
	never["callouts"]["kill"]["chance"] = 0.0
	var l0 := CrewVoiceLogic.new(never)
	assert_eq(l0.decide("kill", 0.0, _rng)["reason"], "chance", "chance 0 never plays")


func test_a_refused_callout_does_not_use_the_rng() -> void:
	var l := _sure()
	l.commit("spotted", 0.0, 3.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var probe := RandomNumberGenerator.new()
	probe.seed = 77
	l.decide("fire", 0.1, rng)   # busy: refused before the dice
	assert_eq(rng.randf(), probe.randf(), "the RNG stayed where it was")


func test_reset_forgets_everything() -> void:
	var l := _sure()
	l.commit("kill", 0.0, 3.0)
	l.sample_callouts(_sample())
	l.alive = false
	l.reset()
	assert_true(l.alive)
	assert_eq(l.played, 0)
	assert_true(l.decide("kill", 0.0, _rng)["play"], "no cooldown, nothing playing")
	assert_eq(l.sample_callouts(_sample()), ["move_out"] as Array[String], "the next sample is a start again")
	l.commit("kill", 1.0, 3.0)
	l.reset_timers()
	assert_true(l.decide("kill", 1.1, _rng)["play"], "reset_timers clears the cooldowns and the playing lines")
